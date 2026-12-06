import AppKit
import AVFoundation
import Observation

struct CaptureItem: Identifiable {
    enum Kind { case photo, video }

    let id = UUID()
    let kind: Kind
    let thumbnail: NSImage
    let location: SaveLocation
}

/// UI-facing camera state. Talks to `CaptureService`, which does the actual AVFoundation work.
@MainActor
@Observable
final class CameraModel {
    enum Mode: String, CaseIterable, Identifiable {
        case photo = "PHOTO"
        case video = "VIDEO"
        var id: String { rawValue }
    }

    enum Access { case unknown, granted, denied }

    private enum Keys {
        static let device = "selectedCameraID"
        static let mirrored = "mirrorPreview"
        static let fill = "fillWindow"
    }

    @ObservationIgnored let service = CaptureService()

    private(set) var devices: [CameraDevice] = []
    private(set) var selectedDeviceID: String?
    private(set) var cameraAccess: Access = .unknown
    private(set) var isRunning = false
    private(set) var isRecording = false
    private(set) var recordingStartedAt: Date?
    private(set) var isCapturingPhoto = false
    private(set) var flashCount = 0
    private(set) var recentCaptures: [CaptureItem] = []
    private(set) var toast: String?

    var mode: Mode = .photo
    var isMirrored: Bool = UserDefaults.standard.object(forKey: Keys.mirrored) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isMirrored, forKey: Keys.mirrored)
            let value = isMirrored
            Task { await service.setMirrored(value) }
        }
    }
    var fillsWindow: Bool = UserDefaults.standard.object(forKey: Keys.fill) as? Bool ?? true {
        didSet { UserDefaults.standard.set(fillsWindow, forKey: Keys.fill) }
    }

    var selectedDevice: CameraDevice? {
        devices.first { $0.id == selectedDeviceID }
    }

    @ObservationIgnored private var wantsRunning = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var toastToken = 0

    init() {
        let center = NotificationCenter.default
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.devicesChanged() }
            }
            observers.append(token)
        }
        service.onUnexpectedRecordingEnd = { [weak self] url in
            Task { @MainActor in self?.recordingEndedUnexpectedly(url) }
        }
    }

    // MARK: - Lifecycle

    func start() {
        wantsRunning = true
        Task { await bootstrap() }
    }

    func stop() {
        wantsRunning = false
        Task {
            if isRecording { await finishRecording() }
            guard !wantsRunning else { return }
            await service.stopRunning()
            isRunning = false
        }
    }

    private func bootstrap() async {
        guard await ensureCameraAccess(), wantsRunning else { return }
        devices = CameraDevice.all()
        if selectedDeviceID == nil {
            await switchCamera(to: UserDefaults.standard.string(forKey: Keys.device))
        }
        guard wantsRunning, selectedDeviceID != nil else { return }
        await service.startRunning()
        isRunning = wantsRunning
        if mode == .video { await attachMicrophone() }
    }

    private func ensureCameraAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            cameraAccess = .granted
        case .notDetermined:
            cameraAccess = await AVCaptureDevice.requestAccess(for: .video) ? .granted : .denied
        default:
            cameraAccess = .denied
        }
        return cameraAccess == .granted
    }

    func openCameraPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Devices

    func selectCamera(_ device: CameraDevice) {
        guard !isRecording, device.id != selectedDeviceID else { return }
        Task { await switchCamera(to: device.id) }
    }

    private func switchCamera(to id: String?) async {
        do {
            let used = try await service.useCamera(id: id, mirrored: isMirrored)
            selectedDeviceID = used
            UserDefaults.standard.set(used, forKey: Keys.device)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func devicesChanged() {
        guard cameraAccess == .granted else { return }
        devices = CameraDevice.all()
        if let selectedDeviceID, !devices.contains(where: { $0.id == selectedDeviceID }) {
            self.selectedDeviceID = nil
            Task {
                await switchCamera(to: nil)
                if wantsRunning { await service.startRunning() }
            }
        }
    }

    // MARK: - Capture

    func setMode(_ newMode: Mode) {
        guard !isRecording, newMode != mode else { return }
        mode = newMode
        if newMode == .video {
            Task { await attachMicrophone() }
        }
    }

    func shutterPressed() {
        switch mode {
        case .photo: takePhoto()
        case .video: isRecording ? stopRecording() : startRecording()
        }
    }

    private func takePhoto() {
        guard isRunning, !isCapturingPhoto else { return }
        isCapturingPhoto = true
        flashCount += 1
        Task {
            defer { isCapturingPhoto = false }
            do {
                let data = try await service.capturePhoto()
                let location = try await MediaSaver.savePhoto(data)
                if let image = NSImage(data: data) {
                    addRecent(CaptureItem(kind: .photo, thumbnail: image, location: location))
                }
                announce(location)
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    private func startRecording() {
        guard isRunning, !isRecording else { return }
        Task {
            do {
                try await service.startRecording()
                isRecording = true
                recordingStartedAt = .now
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    private func stopRecording() {
        Task { await finishRecording() }
    }

    private func finishRecording() async {
        guard isRecording else { return }
        do {
            let url = try await service.stopRecording()
            resetRecordingState()
            await store(videoAt: url)
        } catch {
            resetRecordingState()
            showToast(error.localizedDescription)
        }
    }

    private func recordingEndedUnexpectedly(_ url: URL?) {
        guard isRecording else { return }
        resetRecordingState()
        if let url {
            Task { await store(videoAt: url) }
        } else {
            showToast("Recording stopped unexpectedly.")
        }
    }

    private func resetRecordingState() {
        isRecording = false
        recordingStartedAt = nil
    }

    private func store(videoAt url: URL) async {
        let frame = await MediaSaver.thumbnail(forVideoAt: url)
        do {
            let location = try await MediaSaver.saveVideo(at: url)
            if let frame {
                let image = NSImage(cgImage: frame, size: NSSize(width: frame.width, height: frame.height))
                addRecent(CaptureItem(kind: .video, thumbnail: image, location: location))
            }
            announce(location)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func attachMicrophone() async {
        var granted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            granted = await AVCaptureDevice.requestAccess(for: .audio)
        }
        if granted {
            _ = await service.setAudioEnabled(true)
        } else {
            showToast("Microphone access is off, videos will be silent.")
        }
    }

    // MARK: - Recent captures

    private func addRecent(_ item: CaptureItem) {
        recentCaptures.insert(item, at: 0)
        if recentCaptures.count > 8 {
            recentCaptures.removeLast(recentCaptures.count - 8)
        }
    }

    func open(_ item: CaptureItem) {
        switch item.location {
        case .photos: openPhotos()
        case .file(let url): NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    func openPhotos() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Photos.app"))
    }

    // MARK: - Toasts

    private func announce(_ location: SaveLocation) {
        switch location {
        case .photos: showToast("Saved to Photos")
        case .file: showToast("Saved to Pictures › IMacCam")
        }
    }

    func showToast(_ message: String) {
        toastToken += 1
        let token = toastToken
        toast = message
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            if toastToken == token { toast = nil }
        }
    }
}
