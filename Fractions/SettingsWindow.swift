import AppKit
import SwiftUI

/// The settings window: a pane per toolbar tab, like the system's own settings windows.
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let recorder: Recorder

    init(
        settings: AppSettings, shortcuts: ShortcutStore, recorder: Recorder, hotKeys: HotKeyCenter,
        login: LoginItem, access: AccessibilityStatus
    ) {
        self.recorder = recorder
        let tabs = Tabs()
        tabs.tabStyle = .toolbar
        tabs.onSelect = { [weak recorder] in recorder?.stop() }
        for pane in SettingsPane.allCases {
            let view = SettingsPaneView(pane: pane)
                .environmentObject(settings)
                .environmentObject(shortcuts)
                .environmentObject(recorder)
                .environmentObject(hotKeys)
                .environmentObject(login)
                .environmentObject(access)
            let controller = NSHostingController(rootView: view)
            controller.preferredContentSize = NSSize(width: SettingsPane.width, height: pane.height)
            let item = NSTabViewItem(viewController: controller)
            item.label = pane.title
            item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: nil)
            tabs.addTabViewItem(item)
        }

        // A window takes its title from its content view controller, so that is where the
        // pane's name goes: set on the window alone, it's gone once the window is shown.
        tabs.title = SettingsPane.allCases[0].title
        window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.toolbarStyle = .preference
        super.init()
        window.delegate = self
        window.center()
    }

    func show() {
        // The app has no Dock icon and is never in front on its own.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    // Recording must not outlive the window being in front: the global shortcuts are off
    // while it lasts.
    func windowDidResignKey(_ notification: Notification) {
        recorder.stop()
    }

    func windowWillClose(_ notification: Notification) {
        recorder.stop()
    }
}

/// Resizes the window to each pane and titles it after it, as settings windows do.
private final class Tabs: NSTabViewController {
    var onSelect: (() -> Void)?

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        onSelect?()
        title = tabViewItem?.label
        guard let window = view.window, let size = tabViewItem?.viewController?.preferredContentSize else { return }
        // Grow downwards, keeping the title bar where it is.
        let frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        var next = window.frame
        next.origin.y += next.height - frame.height
        next.size = frame.size
        window.setFrame(next, display: true, animate: window.isVisible)
    }
}
