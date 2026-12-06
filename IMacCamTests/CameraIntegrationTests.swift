import AVFoundation
import Foundation
import Testing
@testable import IMacCam

/// Uses the real camera, so it only runs when asked:
///
///     TEST_RUNNER_IMACCAM_CAMERA_TESTS=1 xcodebuild -project IMacCam.xcodeproj -scheme IMacCam test
@Suite(.enabled(if: ProcessInfo.processInfo.environment["IMACCAM_CAMERA_TESTS"] == "1"))
struct CameraIntegrationTests {
    private final class FrameCounter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func increment() { lock.withLock { count += 1 } }
        var value: Int { lock.withLock { count } }
    }

    @Test(.timeLimit(.minutes(1)))
    func gestureAnalysisKeepsRunningWhileRecording() async throws {
        var authorized = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            authorized = await AVCaptureDevice.requestAccess(for: .video)
        }
        try #require(authorized, "camera access is needed")

        let service = CaptureService()
        let frames = FrameCounter()
        service.onHandGesture = { _, _ in frames.increment() }

        _ = try await service.useCamera(id: nil, mirrored: true)
        #expect(await service.setGestureAnalysisEnabled(true))
        await service.startRunning()
        // A cold camera can take a few seconds to deliver its first frame.
        for _ in 0..<80 where frames.value == 0 {
            try await Task.sleep(for: .milliseconds(100))
        }
        let firstFrames = frames.value
        try await Task.sleep(for: .seconds(1))
        #expect(frames.value - firstFrames >= 6, "gesture frames per second before recording")

        let requested = Date()
        try await service.startRecording()
        print("Recording started \(Int(Date().timeIntervalSince(requested) * 1000)) ms after the request")
        let beforeRecording = frames.value
        try await Task.sleep(for: .seconds(2))
        let url = try await service.stopRecording()
        let duringRecording = frames.value - beforeRecording
        await service.stopRunning()
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(duringRecording > 10, "gesture frames while recording: \(duringRecording)")
        let duration = try await AVURLAsset(url: url).load(.duration).seconds
        #expect(duration > 1.5, "movie length: \(duration)")
    }
}
