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
            Section {
                Toggle("Control the camera with hand gestures", isOn: $camera.gesturesEnabled)
            } header: {
                Text("Gestures")
            } footer: {
                Text("✌️ takes a photo after a 3 second countdown. 👌 starts or stops a video. ✋ stops a recording or cancels the countdown. Hold the sign for half a second. Everything runs on your Mac.")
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
