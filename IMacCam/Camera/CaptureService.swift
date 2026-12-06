import AVFoundation

enum CaptureError: LocalizedError {
    case noCamera
    case cannotUseCamera
    case notReady
    case noPhotoData
    case notRecording
    case recordingFailed

    var errorDescription: String? {
        switch self {
        case .noCamera: "No camera found."
        case .cannotUseCamera: "This camera can't be used right now."
        case .notReady: "The camera isn't ready yet."
        case .noPhotoData: "The photo couldn't be read."
        case .notRecording: "Nothing is being recorded."
        case .recordingFailed: "The recording failed."
        }
    }
}

/// Owns the AVCaptureSession. Every session change happens on `queue`; the class is only
/// marked Sendable because of that rule, so keep new mutable state behind the queue too.
final class CaptureService: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()

    private let queue = DispatchQueue(label: "dev.wadouz.IMacCam.capture", qos: .userInitiated)
    private let photoOutput = AVCapturePhotoOutput()
    private let movieOutput = AVCaptureMovieFileOutput()

    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var outputsAdded = false
    private var mirrored = true
    private var photoDelegates: [Int64: PhotoCaptureDelegate] = [:]
    private var stopContinuation: CheckedContinuation<URL, Error>?

    /// Called when a recording ends without `stopRecording()` (camera unplugged, disk full…).
    var onUnexpectedRecordingEnd: (@Sendable (URL?) -> Void)?

    // MARK: - Session

    /// Switches to the camera with `id` (or the system default) and returns the id in use.
    func useCamera(id: String?, mirrored: Bool) async throws -> String {
        try await run {
            self.mirrored = mirrored
            let devices = CameraDevice.discoverySession().devices
            guard let device = devices.first(where: { $0.uniqueID == id })
                    ?? AVCaptureDevice.default(for: .video)
                    ?? devices.first else {
                throw CaptureError.noCamera
            }
            if let current = self.videoInput, current.device.uniqueID == device.uniqueID {
                return device.uniqueID
            }

            let newInput = try AVCaptureDeviceInput(device: device)
            self.session.beginConfiguration()
            defer { self.session.commitConfiguration() }

            let oldInput = self.videoInput
            if let oldInput { self.session.removeInput(oldInput) }
            guard self.session.canAddInput(newInput) else {
                if let oldInput, self.session.canAddInput(oldInput) { self.session.addInput(oldInput) }
                throw CaptureError.cannotUseCamera
            }
            self.session.addInput(newInput)
            self.videoInput = newInput

            if !self.outputsAdded {
                if self.session.canAddOutput(self.photoOutput) { self.session.addOutput(self.photoOutput) }
                if self.session.canAddOutput(self.movieOutput) { self.session.addOutput(self.movieOutput) }
                self.outputsAdded = true
            }
            if self.session.canSetSessionPreset(.high) {
                self.session.sessionPreset = .high
            }
            self.applyMirroring()
            return device.uniqueID
        }
    }

    func startRunning() async {
        try? await run {
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func stopRunning() async {
        try? await run {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func setMirrored(_ value: Bool) async {
        try? await run {
            self.mirrored = value
            self.applyMirroring()
        }
    }

    /// Adds or removes the default microphone. Returns whether audio is now attached.
    func setAudioEnabled(_ enabled: Bool) async -> Bool {
        (try? await run { () -> Bool in
            if enabled {
                if self.audioInput != nil { return true }
                guard let mic = AVCaptureDevice.default(for: .audio),
                      let input = try? AVCaptureDeviceInput(device: mic),
                      self.session.canAddInput(input) else { return false }
                self.session.beginConfiguration()
                self.session.addInput(input)
                self.session.commitConfiguration()
                self.audioInput = input
                return true
            } else {
                if let input = self.audioInput {
                    self.session.beginConfiguration()
                    self.session.removeInput(input)
                    self.session.commitConfiguration()
                    self.audioInput = nil
                }
                return false
            }
        }) ?? false
    }

    private func applyMirroring() {
        for connection in [photoOutput.connection(with: .video), movieOutput.connection(with: .video)] {
            guard let connection, connection.isVideoMirroringSupported else { continue }
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirrored
        }
    }

    // MARK: - Photo

    func capturePhoto() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard self.session.isRunning, self.photoOutput.connection(with: .video) != nil else {
                    continuation.resume(throwing: CaptureError.notReady)
                    return
                }
                self.applyMirroring()
                let settings: AVCapturePhotoSettings
                if self.photoOutput.availablePhotoCodecTypes.contains(.jpeg) {
                    settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                } else {
                    settings = AVCapturePhotoSettings()
                }
                let id = settings.uniqueID
                let delegate = PhotoCaptureDelegate { result in
                    self.queue.async { self.photoDelegates[id] = nil }
                    continuation.resume(with: result)
                }
                self.photoDelegates[id] = delegate
                self.photoOutput.capturePhoto(with: settings, delegate: delegate)
            }
        }
    }

    // MARK: - Movie

    func startRecording() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("IMacCam-\(UUID().uuidString)")
            .appendingPathExtension("mov")
        try await run {
            guard self.session.isRunning, self.movieOutput.connection(with: .video) != nil else {
                throw CaptureError.notReady
            }
            guard !self.movieOutput.isRecording else { return }
            self.applyMirroring()
            self.movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    func stopRecording() async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard self.movieOutput.isRecording else {
                    continuation.resume(throwing: CaptureError.notRecording)
                    return
                }
                self.stopContinuation = continuation
                self.movieOutput.stopRecording()
            }
        }
    }

    // MARK: - Helpers

    private func run<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                continuation.resume(with: Result { try work() })
            }
        }
    }
}

extension CaptureService: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: (any Error)?
    ) {
        // AVFoundation reports some successful recordings with an error attached.
        let finishedAnyway = (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool == true
        let succeeded = error == nil || finishedAnyway
        queue.async {
            let continuation = self.stopContinuation
            self.stopContinuation = nil
            if let continuation {
                if succeeded {
                    continuation.resume(returning: outputFileURL)
                } else {
                    continuation.resume(throwing: error ?? CaptureError.recordingFailed)
                }
            } else {
                self.onUnexpectedRecordingEnd?(succeeded ? outputFileURL : nil)
            }
        }
    }
}

private final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let completion: @Sendable (Result<Data, Error>) -> Void

    init(completion: @escaping @Sendable (Result<Data, Error>) -> Void) {
        self.completion = completion
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        if let error {
            completion(.failure(error))
        } else if let data = photo.fileDataRepresentation() {
            completion(.success(data))
        } else {
            completion(.failure(CaptureError.noPhotoData))
        }
    }
}
