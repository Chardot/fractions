import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = AppSettings()
    private let shortcuts = ShortcutStore()
    private let hotKeys = HotKeyCenter()
    private let login = LoginItem()
    private let access = AccessibilityStatus()
    private lazy var manager = WindowManager(settings: settings)
    private lazy var recorder = Recorder(shortcuts: shortcuts)
    private lazy var settingsWindow = SettingsWindow(
        settings: settings, shortcuts: shortcuts, recorder: recorder, hotKeys: hotKeys, login: login, access: access)
    private var statusMenu: StatusMenu?
    private var mcpSocket: MCPSocket?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.mainMenu()

        let statusMenu = StatusMenu(
            settings: settings, shortcuts: shortcuts, manager: manager, login: login,
            openSettings: { [weak self] in self?.settingsWindow.show() })
        self.statusMenu = statusMenu

        hotKeys.onPress = { [weak self] action in self?.manager.perform(action) }
        shortcuts.onChange = { [weak self] in self?.registerHotKeys() }
        recorder.onActiveChange = { [weak self] recording in
            if recording {
                self?.hotKeys.unregisterAll()
            } else {
                self?.registerHotKeys()
            }
        }
        manager.onChange = { [weak statusMenu] in statusMenu?.refreshIcon() }
        access.onChange = { [weak self, weak statusMenu] in
            self?.registerHotKeys()
            statusMenu?.refreshIcon()
        }
        registerHotKeys()
        listenForMCP()

        // The icon follows the display of the window in front.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak statusMenu] _ in statusMenu?.refreshIcon() }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak statusMenu] _ in statusMenu?.refreshIcon() }

        if !Accessibility.isTrusted {
            Accessibility.prompt()
        }
        // The first time, show what there is: otherwise all that happens is one more icon
        // in the menu bar.
        let launched = "hasLaunchedBefore"
        if !UserDefaults.standard.bool(forKey: launched) {
            UserDefaults.standard.set(true, forKey: launched)
            settingsWindow.show()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        mcpSocket?.close()
    }

    /// Lets Fractions' MCP server — and through it, an AI agent the user is working with —
    /// ask which windows there are and have one placed: see `MCPTools` for what it can ask.
    private func listenForMCP() {
        guard let identifier = Bundle.main.bundleIdentifier else { return }
        let tools = MCPTools(settings: settings, manager: manager)
        let socket = MCPSocket(path: MCPChannel.socketPath(forBundle: identifier)) { question in
            tools.answer(question)
        }
        socket.open()
        mcpSocket = socket
    }

    /// Opening the app again while it's running (from Finder, Spotlight) shows its settings:
    /// there is no Dock icon to click.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settingsWindow.show()
        return true
    }

    private func registerHotKeys() {
        // While a shortcut is being recorded they stay off; they come back when it ends.
        guard recorder.target == nil else { return }
        // Without the permission to move windows the shortcuts would only take keys away
        // from the app in front: they come on when it's granted.
        guard access.isTrusted else {
            hotKeys.unregisterAll()
            return
        }
        hotKeys.register(shortcuts.bindings)
    }

    /// Never shown, since the app has no menu bar of its own, but it's what makes ⌘W and
    /// ⌘Q work in the settings window.
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        let app = NSMenuItem()
        app.submenu = NSMenu()
        app.submenu?.addItem(withTitle: "Quit Fractions", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(app)
        let file = NSMenuItem()
        file.submenu = NSMenu(title: "File")
        file.submenu?.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(file)
        return main
    }
}
