import SwiftUI

struct TopBar: View {
    @Bindable var model: CameraModel

    var body: some View {
        HStack(spacing: 10) {
            cameraMenu
            Spacer()
            if let started = model.recordingStartedAt {
                RecordingTimer(startedAt: started)
            }
            Spacer()
            CircleIconButton(
                symbol: model.gesturesEnabled ? "hand.raised.fill" : "hand.raised",
                isOn: model.gesturesEnabled,
                help: model.gesturesEnabled ? "Turn Hand Gestures Off" : "Control with Hand Gestures (✌️ photo, 👌 video, ✋ stop)"
            ) {
                model.toggleGestures()
            }
            CircleIconButton(
                symbol: model.fillsWindow ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                help: model.fillsWindow ? "Fit Whole Frame" : "Fill Window"
            ) {
                model.fillsWindow.toggle()
            }
            CircleIconButton(
                symbol: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                isOn: model.isMirrored,
                help: model.isMirrored ? "Turn Mirroring Off" : "Mirror Image"
            ) {
                model.isMirrored.toggle()
            }
        }
        .padding(.leading, 78) // clear the traffic lights
        .padding(.trailing, 14)
        .frame(height: 40)
    }

    private var cameraMenu: some View {
        Menu {
            if model.devices.isEmpty {
                Text("No Cameras")
            }
            ForEach(model.devices) { device in
                Button {
                    model.selectCamera(device)
                } label: {
                    if device.id == model.selectedDeviceID {
                        Label(device.name, systemImage: "checkmark")
                    } else {
                        Label(device.name, systemImage: device.kind.symbolName)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: model.selectedDevice?.kind.symbolName ?? "camera")
                Text(model.selectedDevice?.name ?? "Camera")
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.black.opacity(0.45), in: Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(model.isRecording)
        .help("Choose Camera")
    }
}

private struct RecordingTimer: View {
    let startedAt: Date

    var body: some View {
        TimelineView(.periodic(from: startedAt, by: 1)) { context in
            HStack(spacing: 6) {
                Circle().fill(.red).frame(width: 8, height: 8)
                Text(Self.format(context.date.timeIntervalSince(startedAt)))
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.red.opacity(0.35), in: Capsule())
        }
    }

    static func format(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        return String(format: "%02d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60)
    }
}

struct CircleIconButton: View {
    let symbol: String
    var isOn = false
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isOn ? .yellow : .white)
                .frame(width: 30, height: 30)
                .background(.black.opacity(0.45), in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
