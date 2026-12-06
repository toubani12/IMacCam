import AVFoundation
import Photos

/// Where a capture ended up.
enum SaveLocation: Sendable, Equatable {
    case photos
    case file(URL)
}

/// Saves captures to Apple Photos, or to ~/Pictures/IMacCam when Photos access is off.
enum MediaSaver {
    static func savePhoto(_ data: Data, takenAt date: Date = .now) async throws -> SaveLocation {
        if await canAddToPhotos() {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
            return .photos
        }
        let url = try fallbackFolder().appendingPathComponent(fileName(for: .photo, date: date))
        try data.write(to: url, options: .atomic)
        return .file(url)
    }

    static func saveVideo(at source: URL, recordedAt date: Date = .now) async throws -> SaveLocation {
        if await canAddToPhotos() {
            try await PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.shouldMoveFile = true
                PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: source, options: options)
            }
            return .photos
        }
        let url = try fallbackFolder().appendingPathComponent(fileName(for: .video, date: date))
        try FileManager.default.moveItem(at: source, to: url)
        return .file(url)
    }

    enum Kind: Sendable {
        case photo, video
    }

    static func fileName(for kind: Kind, date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let ext = kind == .photo ? "jpg" : "mov"
        return "IMacCam-\(formatter.string(from: date)).\(ext)"
    }

    private static func canAddToPhotos() async -> Bool {
        var status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        }
        return status == .authorized || status == .limited
    }

    private static func fallbackFolder() throws -> URL {
        let pictures = try FileManager.default.url(for: .picturesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let folder = pictures.appendingPathComponent("IMacCam", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// A small preview frame for the thumbnail strip.
    static func thumbnail(forVideoAt url: URL) async -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 240, height: 240)
        return try? await generator.image(at: .zero).image
    }
}
