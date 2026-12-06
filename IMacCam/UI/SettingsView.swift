import SwiftUI

struct SettingsView: View {
    @Bindable var notch: NotchMonitor
    @Bindable var camera: CameraModel

    var body: some View {
        Form {
            Section("Notch") {
                Toggle("Open the camera with a click on the notch", isOn: $notch.isEnabled)
                LabeledContent("Accessibility") {
                    if notch.isTrusted {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Allow…") { notch.requestTrust() }
                    }
                }
            }
            Section("Camera") {
                Toggle("Mirror the image", isOn: $camera.isMirrored)
                Toggle("Fill the window (crop edges)", isOn: $camera.fillsWindow)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .onAppear { notch.refreshTrust() }
    }
}
