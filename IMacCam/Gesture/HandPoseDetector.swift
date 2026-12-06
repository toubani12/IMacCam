import CoreVideo
import Vision

/// Runs Vision's hand pose request on camera frames. Not thread-safe: use it from one queue.
final class HandPoseDetector {
    private let request: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 2
        return request
    }()

    private let minimumConfidence: Float = 0.3

    private let jointNames: [(VNHumanHandPoseObservation.JointName, HandJoint)] = [
        (.wrist, .wrist),
        (.thumbCMC, .thumbCMC), (.thumbMP, .thumbMP), (.thumbIP, .thumbIP), (.thumbTip, .thumbTip),
        (.indexMCP, .indexMCP), (.indexPIP, .indexPIP), (.indexDIP, .indexDIP), (.indexTip, .indexTip),
        (.middleMCP, .middleMCP), (.middlePIP, .middlePIP), (.middleDIP, .middleDIP), (.middleTip, .middleTip),
        (.ringMCP, .ringMCP), (.ringPIP, .ringPIP), (.ringDIP, .ringDIP), (.ringTip, .ringTip),
        (.littleMCP, .littleMCP), (.littlePIP, .littlePIP), (.littleDIP, .littleDIP), (.littleTip, .littleTip),
    ]

    /// The first recognized gesture among the hands in the frame, if any.
    func gesture(in pixelBuffer: CVPixelBuffer) -> HandGesture? {
        hands(in: pixelBuffer).lazy.compactMap(GestureClassifier.classify).first
    }

    func hands(in pixelBuffer: CVPixelBuffer) -> [HandPose] {
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        let width = CGFloat(CVPixelBufferGetWidth(pixelBuffer))
        let height = CGFloat(CVPixelBufferGetHeight(pixelBuffer))
        let aspect = height > 0 ? width / height : 1

        return (request.results ?? []).compactMap { observation in
            guard let points = try? observation.recognizedPoints(.all) else { return nil }
            var joints: [HandJoint: CGPoint] = [:]
            for (name, joint) in jointNames {
                guard let point = points[name], point.confidence >= minimumConfidence else { continue }
                joints[joint] = CGPoint(x: point.location.x * aspect, y: point.location.y)
            }
            return joints.isEmpty ? nil : HandPose(joints: joints)
        }
    }
}
