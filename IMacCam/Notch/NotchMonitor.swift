import AppKit
import ApplicationServices
import Observation

/// Watches for left clicks on the notch (or the top-center of the menu bar on
/// displays without one) and calls `onNotchClick`.
@MainActor
@Observable
final class NotchMonitor {
    private static let enabledKey = "notchTriggerEnabled"
    private static let minimumInterval: TimeInterval = 0.4

    @ObservationIgnored var onNotchClick: (@MainActor () -> Void)?

    private(set) var isTrusted = AXIsProcessTrusted()
    private(set) var isMonitoring = false

    var isEnabled: Bool = UserDefaults.standard.object(forKey: NotchMonitor.enabledKey) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
            isEnabled ? start() : stop()
        }
    }

    @ObservationIgnored private var globalMonitor: Any?
    @ObservationIgnored private var localMonitor: Any?
    @ObservationIgnored private var lastTrigger = Date.distantPast

    func start() {
        guard isEnabled, globalMonitor == nil else { return }

        // Clicks that land in other apps (the usual case: the menu bar belongs to the front app).
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleClick(at: NSEvent.mouseLocation)
            }
        }
        // Clicks while IMacCam itself is frontmost.
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleClick(at: NSEvent.mouseLocation)
            }
            return event
        }
        isMonitoring = globalMonitor != nil
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        isMonitoring = false
    }

    func refreshTrust() {
        isTrusted = AXIsProcessTrusted()
    }

    /// Shows the system prompt and opens the Accessibility pane in System Settings.
    func requestTrust() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        isTrusted = AXIsProcessTrustedWithOptions(options)
        if !isTrusted,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func handleClick(at point: CGPoint) {
        guard isEnabled, Self.geometry(containing: point) != nil else { return }
        let now = Date()
        guard now.timeIntervalSince(lastTrigger) > Self.minimumInterval else { return }
        lastTrigger = now
        onNotchClick?()
    }

    /// The notch region of whichever screen `point` is on, if the point is inside it.
    static func geometry(containing point: CGPoint) -> NotchGeometry? {
        for screen in NSScreen.screens {
            let frame = screen.frame
            // Inclusive top edge, see NotchGeometry.contains.
            guard point.x >= frame.minX, point.x <= frame.maxX,
                  point.y >= frame.minY, point.y <= frame.maxY else { continue }
            let geometry = NotchGeometry(
                screenFrame: frame,
                topInset: screen.safeAreaInsets.top,
                leftAuxWidth: screen.auxiliaryTopLeftArea?.width,
                rightAuxWidth: screen.auxiliaryTopRightArea?.width,
                menuBarHeight: frame.maxY - screen.visibleFrame.maxY
            )
            return geometry.contains(point) ? geometry : nil
        }
        return nil
    }
}
