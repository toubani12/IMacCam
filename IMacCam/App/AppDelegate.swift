import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let camera = CameraModel()
    let notch = NotchMonitor()

    private var window: NSWindow?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // When the app only hosts the unit tests, don't open the camera.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        notch.onNotchClick = { [weak self] in
            self?.handleNotchClick()
        }
        notch.start()
        setUpStatusItem()
        showCameraWindow()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        notch.refreshTrust()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showCameraWindow(forceActivation: false)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        notch.stop()
    }

    // MARK: - Window

    private func handleNotchClick() {
        if let window, window.isVisible, window.isKeyWindow, NSApp.isActive {
            window.performClose(nil)
        } else {
            showCameraWindow()
        }
    }

    func showCameraWindow(forceActivation: Bool = true) {
        let window = self.window ?? makeWindow()
        self.window = window

        NSApp.setActivationPolicy(.regular)
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        NSApp.activate()
        if forceActivation && !NSApp.isActive {
            // Since macOS 14 activation is cooperative, so NSApp.activate() alone is
            // usually refused when another app is frontmost. Asking LaunchServices to
            // open the running app (what `open -a` does) brings it forward reliably.
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
        }
        camera.start()
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: CameraView(model: camera, notch: notch))
        hosting.sizingOptions = []

        let window = NSWindow(contentViewController: hosting)
        window.title = "IMacCam"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 640, height: 480)
        window.setContentSize(NSSize(width: 960, height: 640))
        window.delegate = self

        if !window.setFrameUsingName("IMacCamMainWindow") {
            placeBelowMenuBar(window)
        }
        window.setFrameAutosaveName("IMacCamMainWindow")
        return window
    }

    /// First launch: drop the window straight down from the notch.
    private func placeBelowMenuBar(_ window: NSWindow) {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else {
            window.center()
            return
        }
        let visible = screen.visibleFrame
        let size = window.frame.size
        let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.maxY - size.height - 8)
        window.setFrameOrigin(origin)
    }

    func windowWillClose(_ notification: Notification) {
        camera.stop()
        NSApp.setActivationPolicy(.accessory)
    }

    // MARK: - Status item

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "camera.aperture", accessibilityDescription: "IMacCam")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let open = NSMenuItem(title: "Open Camera", action: #selector(openCameraFromMenu), keyEquivalent: "")
        open.target = self
        menu.addItem(open)

        menu.addItem(.separator())

        let toggle = NSMenuItem(title: "Open on Notch Click", action: #selector(toggleNotchTrigger), keyEquivalent: "")
        toggle.target = self
        toggle.state = notch.isEnabled ? .on : .off
        menu.addItem(toggle)

        if notch.isTrusted {
            let ok = NSMenuItem(title: "Accessibility: Allowed", action: nil, keyEquivalent: "")
            ok.isEnabled = false
            menu.addItem(ok)
        } else {
            let ask = NSMenuItem(title: "Allow Accessibility Access…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
            ask.target = self
            menu.addItem(ask)
        }

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit IMacCam", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    @objc private func openCameraFromMenu() {
        showCameraWindow()
    }

    @objc private func toggleNotchTrigger() {
        notch.isEnabled.toggle()
    }

    @objc private func openAccessibilitySettings() {
        notch.requestTrust()
    }
}
