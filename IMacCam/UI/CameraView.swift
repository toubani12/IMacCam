import SwiftUI

struct CameraView: View {
    @Bindable var model: CameraModel
    @Bindable var notch: NotchMonitor

    @AppStorage("hideAccessibilityHint") private var hideAccessibilityHint = false
    @State private var flashOpacity = 0.0

    var body: some View {
        ZStack {
            Color.black

            CameraPreview(
                session: model.service.session,
                deviceID: model.selectedDeviceID,
                mirrored: model.isMirrored,
                fill: model.fillsWindow
            )
            .opacity(model.isRunning ? 1 : 0)
            .animation(.easeIn(duration: 0.25), value: model.isRunning)

            placeholder

            if let countdown = model.countdown {
                Text("\(countdown)")
                    .font(.system(size: 120, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 12)
                    .id(countdown)
                    .transition(.scale(scale: 1.6).combined(with: .opacity))
                    .allowsHitTesting(false)
            }

            Color.white
                .opacity(flashOpacity)
                .allowsHitTesting(false)

            VStack(spacing: 0) {
                TopBar(model: model)
                if !notch.isTrusted && !hideAccessibilityHint {
                    AccessibilityHint(
                        onAllow: { notch.requestTrust() },
                        onDismiss: { hideAccessibilityHint = true }
                    )
                    .padding(.top, 6)
                }
                if let hold = model.gestureHold {
                    GestureHoldIndicator(hold: hold)
                        .padding(.top, 6)
                        .transition(.opacity)
                }
                Spacer()
                if let toast = model.toast {
                    Text(toast)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(.black.opacity(0.65), in: Capsule())
                        .padding(.bottom, 10)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                BottomHUD(model: model)
            }
            .animation(.easeInOut(duration: 0.2), value: model.toast)
            .animation(.easeInOut(duration: 0.15), value: model.gestureHold?.gesture)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: model.countdown)
        .ignoresSafeArea()
        .frame(minWidth: 640, minHeight: 480)
        .preferredColorScheme(.dark)
        .onChange(of: model.flashCount) {
            flashOpacity = 0.9
            withAnimation(.easeOut(duration: 0.35)) { flashOpacity = 0 }
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if model.cameraAccess == .denied {
            VStack(spacing: 12) {
                Image(systemName: "video.slash")
                    .font(.system(size: 36))
                Text("Camera access is off")
                    .font(.headline)
                Text("Allow IMacCam in System Settings › Privacy & Security › Camera.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Open Camera Settings") { model.openCameraPrivacySettings() }
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(40)
        } else if !model.isRunning {
            ProgressView()
                .controlSize(.large)
                .tint(.white)
        }
    }
}

private struct GestureHoldIndicator: View {
    let hold: CameraModel.GestureHold

    private var label: String {
        switch hold.gesture {
        case .victory: "Photo"
        case .okSign: "Video"
        case .openPalm: "Stop"
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().stroke(.white.opacity(0.25), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: min(1, hold.progress))
                    .stroke(Color.yellow, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(hold.gesture.emoji).font(.system(size: 14))
            }
            .frame(width: 28, height: 28)
            Text(label)
                .font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(.white)
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .padding(.vertical, 5)
        .background(.black.opacity(0.55), in: Capsule())
    }
}

private struct AccessibilityHint: View {
    let onAllow: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.tap")
            Text("Allow Accessibility access so a click on the notch always opens IMacCam.")
                .font(.system(size: 12))
                .lineLimit(2)
            Button("Allow…", action: onAllow)
                .controlSize(.small)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
            }
            .buttonStyle(.plain)
            .help("Don't Show Again")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 20)
    }
}
