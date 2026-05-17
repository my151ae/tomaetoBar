import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

#if canImport(AppKit)
@MainActor
final class SettingsWindowController: NSObject {
    private var window: NSWindow?

    private func activateAppAndFront(_ window: NSWindow) {
        _ = NSRunningApplication.current.activate(options: [.activateIgnoringOtherApps])
        NSApp.activate(ignoringOtherApps: true)
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
    }

    func show(settingsStore: SettingsStore) {
        if let window {
            activateAppAndFront(window)
            return
        }

        let root = SettingsView(settingsStore: settingsStore)
        let hosting = NSHostingController(rootView: root)
        let newWindow = NSWindow(contentViewController: hosting)
        newWindow.title = "Settings"
        newWindow.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        newWindow.isReleasedWhenClosed = false
        newWindow.level = .floating
        newWindow.setContentSize(NSSize(width: 480, height: 420))
        newWindow.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        newWindow.center()
        activateAppAndFront(newWindow)

        self.window = newWindow
    }
}
#else
@MainActor
final class SettingsWindowController: NSObject {
    func show(settingsStore: SettingsStore) {}
}
#endif
