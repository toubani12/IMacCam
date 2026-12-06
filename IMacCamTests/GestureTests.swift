import CoreGraphics
import Testing
@testable import IMacCam

/// Builds hands pointing up, palm facing the camera: wrist at the bottom, fingers above it.
/// The hand size (wrist to the base of the middle finger) is 0.2.
private enum FingerShape {
    case up(degrees: CGFloat = 0)
    case folded
}

private func hand(
    index: FingerShape,
    middle: FingerShape,
    ring: FingerShape,
    little: FingerShape,
    thumbTip: CGPoint = CGPoint(x: 0.30, y: 0.38),
    scale: CGFloat = 1,
    pinchIndex: Bool = false
) -> HandPose {
    var joints: [HandJoint: CGPoint] = [:]
    let wrist = CGPoint(x: 0.5, y: 0.2)
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: wrist.x + (x - wrist.x) * scale, y: wrist.y + (y - wrist.y) * scale)
    }
    joints[.wrist] = wrist

    func finger(_ base: CGPoint, _ shape: FingerShape, _ names: [HandJoint]) {
        joints[names[0]] = p(base.x, base.y)
        switch shape {
        case .up(let degrees):
            let angle = degrees * .pi / 180
            let dx = sin(angle), dy = cos(angle)
            var point = base
            for (name, length) in zip(names.dropFirst(), [0.09, 0.05, 0.04] as [CGFloat]) {
                point = CGPoint(x: point.x + dx * length, y: point.y + dy * length)
                joints[name] = p(point.x, point.y)
            }
        case .folded:
            joints[names[1]] = p(base.x, base.y + 0.06)
            joints[names[2]] = p(base.x, base.y + 0.03)
            joints[names[3]] = p(base.x, base.y - 0.02)
        }
    }

    finger(CGPoint(x: 0.44, y: 0.39), index, [.indexMCP, .indexPIP, .indexDIP, .indexTip])
    finger(CGPoint(x: 0.50, y: 0.40), middle, [.middleMCP, .middlePIP, .middleDIP, .middleTip])
    finger(CGPoint(x: 0.56, y: 0.39), ring, [.ringMCP, .ringPIP, .ringDIP, .ringTip])
    finger(CGPoint(x: 0.61, y: 0.37), little, [.littleMCP, .littlePIP, .littleDIP, .littleTip])

    if pinchIndex {
        // Index curled over to meet the thumb.
        joints[.indexPIP] = p(0.43, 0.47)
        joints[.indexDIP] = p(0.40, 0.48)
        joints[.indexTip] = p(0.385, 0.455)
    }

    joints[.thumbCMC] = p(0.44, 0.24)
    joints[.thumbMP] = p(0.40, 0.29)
    joints[.thumbIP] = p(0.36, 0.33)
    joints[.thumbTip] = p(thumbTip.x, thumbTip.y)
    return HandPose(joints: joints)
}

struct GestureClassifierTests {
    @Test func victorySign() {
        let pose = hand(index: .up(degrees: -14), middle: .up(degrees: 14), ring: .folded, little: .folded,
                        thumbTip: CGPoint(x: 0.53, y: 0.36))
        #expect(GestureClassifier.classify(pose) == .victory)
    }

    @Test func twoFingersTogetherAreNotAVictorySign() {
        let pose = hand(index: .up(), middle: .up(), ring: .folded, little: .folded,
                        thumbTip: CGPoint(x: 0.53, y: 0.36))
        #expect(GestureClassifier.classify(pose) == nil)
    }

    @Test func okSign() {
        let pose = hand(index: .folded, middle: .up(), ring: .up(), little: .up(degrees: 8),
                        thumbTip: CGPoint(x: 0.38, y: 0.45), pinchIndex: true)
        #expect(GestureClassifier.classify(pose) == .okSign)
    }

    @Test func openPalm() {
        let pose = hand(index: .up(degrees: -12), middle: .up(), ring: .up(degrees: 8), little: .up(degrees: 16))
        #expect(GestureClassifier.classify(pose) == .openPalm)
    }

    @Test func fistAndPointingAreIgnored() {
        let fist = hand(index: .folded, middle: .folded, ring: .folded, little: .folded,
                        thumbTip: CGPoint(x: 0.47, y: 0.41))
        let pointing = hand(index: .up(), middle: .folded, ring: .folded, little: .folded,
                            thumbTip: CGPoint(x: 0.53, y: 0.36))
        #expect(GestureClassifier.classify(fist) == nil)
        #expect(GestureClassifier.classify(pointing) == nil)
    }

    @Test func worksAtAnyDistanceButIgnoresTinyHands() {
        let near = hand(index: .up(degrees: -14), middle: .up(degrees: 14), ring: .folded, little: .folded,
                        thumbTip: CGPoint(x: 0.53, y: 0.36), scale: 1.8)
        let tiny = hand(index: .up(degrees: -14), middle: .up(degrees: 14), ring: .folded, little: .folded,
                        thumbTip: CGPoint(x: 0.53, y: 0.36), scale: 0.2)
        #expect(GestureClassifier.classify(near) == .victory)
        #expect(GestureClassifier.classify(tiny) == nil)
    }

    @Test func missingJointsGiveNoGesture() {
        var pose = hand(index: .up(), middle: .up(), ring: .up(), little: .up())
        pose.joints[.middleMCP] = nil
        #expect(GestureClassifier.classify(pose) == nil)
    }
}

struct GestureTriggerTests {
    @Test func firesOnceAfterTheHold() {
        var trigger = GestureTrigger()
        #expect(trigger.update(.victory, at: 0) == .holding(.victory, progress: 0))
        #expect(trigger.update(.victory, at: 0.25) == .holding(.victory, progress: 0.5))
        #expect(trigger.update(.victory, at: 0.5) == .fired(.victory))
        // Still holding the same sign: nothing more.
        #expect(trigger.update(.victory, at: 0.6) == .idle)
        #expect(trigger.update(.victory, at: 5) == .idle)
    }

    @Test func aMissedFrameDoesNotBreakTheHold() {
        var trigger = GestureTrigger()
        _ = trigger.update(.okSign, at: 0)
        _ = trigger.update(nil, at: 0.2)
        #expect(trigger.update(.okSign, at: 0.5) == .fired(.okSign))
    }

    @Test func lettingGoResetsTheHold() {
        var trigger = GestureTrigger()
        _ = trigger.update(.okSign, at: 0)
        _ = trigger.update(nil, at: 0.1)
        _ = trigger.update(nil, at: 0.2)
        _ = trigger.update(nil, at: 0.3)
        #expect(trigger.update(.okSign, at: 0.4) == .holding(.okSign, progress: 0))
    }

    @Test func sameSignFiresAgainAfterReleaseAndCooldown() {
        var trigger = GestureTrigger()
        _ = trigger.update(.okSign, at: 0)
        #expect(trigger.update(.okSign, at: 0.5) == .fired(.okSign))
        for time in stride(from: 0.6, through: 1.0, by: 0.1) {
            _ = trigger.update(nil, at: time)
        }
        // Shown again but still in the cooldown.
        #expect(trigger.update(.okSign, at: 1.2) == .idle)
        #expect(trigger.update(.okSign, at: 2.0) == .fired(.okSign))
    }

    @Test func anotherSignWaitsForTheCooldown() {
        var trigger = GestureTrigger()
        _ = trigger.update(.victory, at: 0)
        _ = trigger.update(.victory, at: 0.5)
        #expect(trigger.update(.openPalm, at: 0.7) == .idle)
        #expect(trigger.update(.openPalm, at: 1.3) == .idle)
        #expect(trigger.update(.openPalm, at: 2.0) == .fired(.openPalm))
    }
}
