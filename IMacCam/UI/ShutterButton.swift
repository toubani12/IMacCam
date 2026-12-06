import SwiftUI

struct ShutterButton: View {
    let mode: CameraModel.Mode
    let isRecording: Bool
    let isEnabled: Bool
    let action: () -> Void

    private var innerSize: CGFloat { isRecording ? 28 : 58 }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .strokeBorder(.white, lineWidth: 4)
                    .frame(width: 72, height: 72)
                RoundedRectangle(cornerRadius: isRecording ? 6 : innerSize / 2, style: .continuous)
                    .fill(mode == .video ? Color.red : Color.white)
                    .frame(width: innerSize, height: innerSize)
            }
            .contentShape(Circle())
        }
        .buttonStyle(ShutterPressStyle())
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.5)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isRecording)
        .animation(.easeInOut(duration: 0.2), value: mode)
        .keyboardShortcut(.space, modifiers: [])
        .help(mode == .photo ? "Take Photo (Space)" : (isRecording ? "Stop Recording (Space)" : "Record Video (Space)"))
    }
}

private struct ShutterPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
