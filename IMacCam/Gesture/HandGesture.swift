import CoreGraphics
import Foundation

/// The hand signs IMacCam reacts to.
enum HandGesture: String, Sendable, CaseIterable {
    /// ✌️ Index and middle fingers up and apart: take a photo.
    case victory
    /// 👌 Thumb and index touching in a circle: start or stop a video.
    case okSign
    /// ✋ All fingers open: stop recording or cancel the countdown.
    case openPalm

    var emoji: String {
        switch self {
        case .victory: "✌️"
        case .okSign: "👌"
        case .openPalm: "✋"
        }
    }
}

enum HandJoint: CaseIterable, Sendable {
    case wrist
    case thumbCMC, thumbMP, thumbIP, thumbTip
    case indexMCP, indexPIP, indexDIP, indexTip
    case middleMCP, middlePIP, middleDIP, middleTip
    case ringMCP, ringPIP, ringDIP, ringTip
    case littleMCP, littlePIP, littleDIP, littleTip
}

/// One detected hand. Points use the image's normalized coordinates with x scaled by the
/// aspect ratio, so distances along x and y are comparable.
struct HandPose: Sendable {
    var joints: [HandJoint: CGPoint]

    subscript(_ joint: HandJoint) -> CGPoint? { joints[joint] }
}

/// Recognizes a gesture from the joint positions of one hand with plain geometry.
///
/// Every distance is divided by the hand's size (wrist to the base of the middle finger),
/// so the rules work the same whether the hand is close to the camera or far from it.
enum GestureClassifier {
    /// Hands smaller than this (relative to the frame height) are too far away to trust.
    static let minimumHandSize: CGFloat = 0.05
    /// A finger counts as straight when its tip is this much farther from the wrist than its middle joint.
    static let extendedRatio: CGFloat = 1.12
    /// Thumb and index tips closer than this (in hand sizes) are touching.
    static let touchingDistance: CGFloat = 0.3
    /// For a V, the index and middle tips must be this many times farther apart than their knuckles.
    static let victorySpread: CGFloat = 1.6
    /// Thumb and index tips farther apart than this for an open palm.
    static let openThumbDistance: CGFloat = 0.6

    private enum Finger { case index, middle, ring, little }

    static func classify(_ pose: HandPose) -> HandGesture? {
        guard let wrist = pose[.wrist], let middleBase = pose[.middleMCP] else { return nil }
        let size = wrist.distance(to: middleBase)
        guard size >= minimumHandSize else { return nil }

        /// `nil` when the joints weren't seen clearly enough to tell.
        func isExtended(_ finger: Finger) -> Bool? {
            let (pip, tip): (HandJoint, HandJoint) = switch finger {
            case .index: (.indexPIP, .indexTip)
            case .middle: (.middlePIP, .middleTip)
            case .ring: (.ringPIP, .ringTip)
            case .little: (.littlePIP, .littleTip)
            }
            guard let pipPoint = pose[pip], let tipPoint = pose[tip] else { return nil }
            return wrist.distance(to: tipPoint) > extendedRatio * wrist.distance(to: pipPoint)
        }

        guard let thumbTip = pose[.thumbTip], let indexTip = pose[.indexTip] else { return nil }
        let index = isExtended(.index)
        let middle = isExtended(.middle)
        let ring = isExtended(.ring)
        let little = isExtended(.little)
        let thumbToIndex = thumbTip.distance(to: indexTip) / size

        // 👌 thumb and index closed in a circle, at least two of the other fingers up.
        let othersUp = [middle, ring, little].filter { $0 == true }.count
        if thumbToIndex < touchingDistance && othersUp >= 2 {
            return .okSign
        }

        // ✌️ index and middle up and spread, ring and little not up.
        if index == true, middle == true, ring != true, little != true,
           let middleTip = pose[.middleTip],
           let indexBase = pose[.indexMCP] {
            let knuckleGap = max(indexBase.distance(to: middleBase), 0.15 * size)
            if indexTip.distance(to: middleTip) > victorySpread * knuckleGap {
                return .victory
            }
        }

        // ✋ every finger up and the thumb away from the index.
        if index == true, middle == true, ring == true, little == true, thumbToIndex > openThumbDistance {
            return .openPalm
        }

        return nil
    }
}

/// Turns the stream of per-frame detections into deliberate actions: a gesture has to be
/// held for a moment before it fires, the same gesture won't fire twice in a row, and
/// nothing fires during a short cooldown after an action.
struct GestureTrigger: Sendable {
    enum Output: Equatable, Sendable {
        case idle
        case holding(HandGesture, progress: Double)
        case fired(HandGesture)
    }

    var holdDuration: TimeInterval = 0.5
    var cooldown: TimeInterval = 1.5
    /// Missed detections tolerated before a held gesture counts as released.
    var maxMissedFrames = 2

    private var candidate: HandGesture?
    private var candidateSince: TimeInterval = 0
    private var missedFrames = 0
    private var lastFired: TimeInterval = -.infinity
    /// The gesture that last fired. It can't fire again until the hand shows something else.
    private var latched: HandGesture?

    mutating func update(_ gesture: HandGesture?, at time: TimeInterval) -> Output {
        if gesture == candidate {
            missedFrames = 0
        } else if gesture == nil, candidate != nil, missedFrames < maxMissedFrames {
            // A frame or two without a detection doesn't break a hold.
            missedFrames += 1
        } else {
            candidate = gesture
            candidateSince = time
            missedFrames = 0
            if gesture != latched { latched = nil }
        }

        guard let current = candidate, current != latched else { return .idle }
        guard time - lastFired >= cooldown else { return .idle }

        let progress = (time - candidateSince) / holdDuration
        if progress >= 1 {
            lastFired = time
            latched = current
            return .fired(current)
        }
        return .holding(current, progress: max(0, progress))
    }

    mutating func reset() {
        self = GestureTrigger(holdDuration: holdDuration, cooldown: cooldown, maxMissedFrames: maxMissedFrames)
    }
}

extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        hypot(x - other.x, y - other.y)
    }
}
