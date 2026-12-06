import AVFoundation

/// A camera the user can pick, detached from the AVFoundation object.
struct CameraDevice: Identifiable, Hashable, Sendable {
    enum Kind: Int, Sendable, Comparable {
        case builtIn, continuity, deskView, external

        static func < (lhs: Kind, rhs: Kind) -> Bool { lhs.rawValue < rhs.rawValue }

        var symbolName: String {
            switch self {
            case .builtIn: "laptopcomputer"
            case .continuity: "iphone"
            case .deskView: "rectangle.and.pencil.and.ellipsis"
            case .external: "web.camera"
            }
        }
    }

    let id: String
    let name: String
    let kind: Kind

    init(_ device: AVCaptureDevice) {
        id = device.uniqueID
        name = device.localizedName
        switch device.deviceType {
        case .builtInWideAngleCamera: kind = .builtIn
        case .continuityCamera: kind = .continuity
        case .deskViewCamera: kind = .deskView
        default: kind = .external
        }
    }

    static func discoverySession() -> AVCaptureDevice.DiscoverySession {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .continuityCamera, .deskViewCamera, .external],
            mediaType: .video,
            position: .unspecified
        )
    }

    static func all() -> [CameraDevice] {
        discoverySession().devices
            .map(CameraDevice.init)
            .sorted { ($0.kind, $0.name) < ($1.kind, $1.name) }
    }
}
