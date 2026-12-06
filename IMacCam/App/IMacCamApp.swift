import SwiftUI

@main
struct IMacCamApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            SettingsView(notch: appDelegate.notch, camera: appDelegate.camera)
        }
    }
}
