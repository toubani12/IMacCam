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
        static let gestures = "handGestures"
    }

    struct GestureHold: Equatable {
        let gesture: HandGesture
        let progress: Double
    }

    @ObservationIgnored let service = CaptureService()

    private(set) var devices: [CameraDevice] = []
    private(set) var selectedDeviceID: String?
    private(set) var cameraAccess: Access = .unknown
    private(set) var isRunning = false
    private(set) var isRecording = false
    private(set) var isStartingRecording = false
    private(set) var recordingStartedAt: Date?
    private(set) var isCapturingPhoto = false
    private(set) var flashCount = 0
    private(set) var recentCaptures: [CaptureItem] = []
    private(set) var toast: String?
    /// The gesture currently being held, with how far along the hold is (0...1).
    private(set) var gestureHold: GestureHold?
    /// Seconds left before a gesture-triggered photo.
    private(set) var countdown: Int?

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
    var gesturesEnabled: Bool = UserDefaults.standard.bool(forKey: Keys.gestures) {
        didSet {
            guard gesturesEnabled != oldValue else { return }
            UserDefaults.standard.set(gesturesEnabled, forKey: Keys.gestures)
            resetGestures()
            let enabled = gesturesEnabled && isRunning
            Task { await service.setGestureAnalysisEnabled(enabled) }
            if gesturesEnabled {
                showToast("Gestures on: ✌️ photo · 👌 video · ✋ stop")
            }
        }
    }

    var selectedDevice: CameraDevice? {
        devices.first { $0.id == selectedDeviceID }
    }

    @ObservationIgnored private var wantsRunning = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var toastToken = 0
    @ObservationIgnored private var trigger = GestureTrigger()
    @ObservationIgnored private var countdownTask: Task<Void, Never>?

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
        service.onHandGesture = { [weak self] gesture, time in
            Task { @MainActor in self?.handleGesture(gesture, at: time) }
        }
    }

    // MARK: - Lifecycle

    func start() {
        wantsRunning = true
        Task { await bootstrap() }
    }

    func stop() {
        wantsRunning = false
        resetGestures()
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
        if gesturesEnabled { await service.setGestureAnalysisEnabled(true) }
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
        Task { await beginRecording() }
    }

    private func beginRecording() async {
        guard isRunning, !isRecording, !isStartingRecording else { return }
        // The recorder needs about a second to start; the timer starts with the file.
        isStartingRecording = true
        defer { isStartingRecording = false }
        do {
            try await service.startRecording()
            isRecording = true
            recordingStartedAt = .now
        } catch {
            showToast(error.localizedDescription)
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

    // MARK: - Hand gestures

    func toggleGestures() {
        gesturesEnabled.toggle()
    }

    private func handleGesture(_ gesture: HandGesture?, at time: TimeInterval) {
        guard gesturesEnabled, isRunning else {
            gestureHold = nil
            return
        }
        switch trigger.update(gesture, at: time) {
        case .idle:
            gestureHold = nil
        case .holding(let held, let progress):
            gestureHold = GestureHold(gesture: held, progress: progress)
        case .fired(let fired):
            gestureHold = nil
            perform(fired)
        }
    }

    private func perform(_ gesture: HandGesture) {
        switch gesture {
        case .victory:
            guard !isRecording, countdown == nil, !isCapturingPhoto else { return }
            setMode(.photo)
            startPhotoCountdown()
        case .okSign:
            guard countdown == nil else { return }
            if isRecording {
                stopRecording()
            } else {
                Task {
                    if mode != .video {
                        mode = .video
                        await attachMicrophone()
                    }
                    await beginRecording()
                }
            }
        case .openPalm:
            if countdown != nil {
                cancelCountdown()
                showToast("Photo cancelled")
            } else if isRecording {
                stopRecording()
            }
        }
    }

    /// 3, 2, 1, then the photo, so there's time to pose.
    private func startPhotoCountdown() {
        countdownTask?.cancel()
        countdownTask = Task {
            for second in stride(from: 3, through: 1, by: -1) {
                countdown = second
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            countdown = nil
            takePhoto()
        }
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        countdown = nil
    }

    private func resetGestures() {
        cancelCountdown()
        trigger.reset()
        gestureHold = nil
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
