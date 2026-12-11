import AppKit

/// The menu bar item: its icon shows how many columns the display has, and its menu does
/// with the mouse everything the shortcuts do.
final class StatusMenu: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()

    private let settings: AppSettings
    private let shortcuts: ShortcutStore
    private let manager: WindowManager
    private let login: LoginItem
    private let openSettings: () -> Void

    init(
        settings: AppSettings, shortcuts: ShortcutStore, manager: WindowManager, login: LoginItem,
        openSettings: @escaping () -> Void
    ) {
        self.settings = settings
        self.shortcuts = shortcuts
        self.manager = manager
        self.login = login
        self.openSettings = openSettings
        super.init()
        statusItem.autosaveName = "Fractions"
        statusItem.menu = menu
        menu.delegate = self
        menu.autoenablesItems = false
        refreshIcon()
    }

    /// The display the next action would land on, going by the window in front.
    private func currentDisplay() -> Display? {
        // Asked on every app switch: don't wait long for an app that isn't answering.
        manager.destination(for: Accessibility.isTrusted ? AXWindow.focused(timeout: 0.25)?.frame : nil)
    }

    func refreshIcon() {
        guard let button = statusItem.button else { return }
        button.toolTip = "Fractions"
        guard Accessibility.isTrusted else {
            button.image = NSImage(
                systemSymbolName: "exclamationmark.triangle",
                accessibilityDescription: "Fractions needs Accessibility access")
            return
        }
        let columns = currentDisplay().map(settings.division(for:)) ?? AppSettings.defaultDivision
        let icon = Glyphs.statusIcon(columns: columns)
        icon.accessibilityDescription = "Fractions, \(columns) columns"
        button.image = icon
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !Accessibility.isTrusted {
            menu.addItem(plain("Allow Fractions to Move Windows…", #selector(openAccessibility)))
            menu.addItem(.separator())
        }

        let display = currentDisplay()
        let columns = display.map(settings.division(for:)) ?? AppSettings.defaultDivision

        if let display {
            menu.addItem(.sectionHeader(title: display.name))
        }
        for action in Action.divisions {
            let item = self.item(action, columns: columns)
            item.state = action == .divide(columns) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())
        for index in 1...columns {
            menu.addItem(item(.column(index), columns: columns))
        }
        let stretch = NSMenuItem(title: "Stretch to", action: nil, keyEquivalent: "")
        stretch.submenu = NSMenu()
        for index in 1...columns {
            stretch.submenu?.addItem(item(.extend(index), title: "Column \(index)", columns: columns))
        }
        menu.addItem(stretch)

        menu.addItem(.separator())
        for action in Action.halves {
            menu.addItem(item(action, columns: columns))
        }
        let fractions = NSMenuItem(title: "Fixed Fractions", action: nil, keyEquivalent: "")
        fractions.submenu = NSMenu()
        for count in Action.fixedFractions {
            if count != Action.fixedFractions.lowerBound { fractions.submenu?.addItem(.separator()) }
            for action in Action.parts(of: count) {
                fractions.submenu?.addItem(item(action, columns: columns))
            }
        }
        menu.addItem(fractions)

        menu.addItem(.separator())
        let displays = Displays.all
        for action in Action.displays {
            let item = self.item(action, columns: columns)
            item.isEnabled = displays.count > 1
            menu.addItem(item)
        }
        menu.addItem(targetItem(displays))

        menu.addItem(.separator())
        let settingsItem = plain("Settings…", #selector(showSettings))
        settingsItem.keyEquivalent = ","
        menu.addItem(settingsItem)
        login.refresh()
        let loginItem = plain("Open at Login", #selector(toggleLogin))
        loginItem.state = login.isEnabled ? .on : .off
        menu.addItem(loginItem)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Fractions", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    private func item(_ action: Action, title: String? = nil, columns: Int) -> NSMenuItem {
        let item = NSMenuItem(title: title ?? action.title, action: #selector(performAction(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = action.id
        item.image = Glyphs.picture(for: action, columns: columns)
        // Shown so the shortcut can be learned from the menu; it also works while the menu is open.
        if let shortcut = shortcuts.shortcut(for: action), let key = shortcut.menuKeyEquivalent {
            item.keyEquivalent = key
            item.keyEquivalentModifierMask = shortcut.modifiers
        }
        return item
    }

    private func plain(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    /// The submenu that chooses which display windows are sent to.
    private func targetItem(_ displays: [Display]) -> NSMenuItem {
        let item = NSMenuItem(title: "Place Windows On", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        let own = plain("The Display the Window Is On", #selector(chooseTarget(_:)))
        own.state = settings.targetDisplayID == nil ? .on : .off
        submenu.addItem(own)
        submenu.addItem(.separator())
        for display in displays {
            let choice = plain(display.name, #selector(chooseTarget(_:)))
            choice.representedObject = display.id
            choice.state = settings.targetDisplayID == display.id ? .on : .off
            submenu.addItem(choice)
        }
        // The chosen display, kept while it's unplugged.
        if let id = settings.targetDisplayID, !displays.contains(where: { $0.id == id }) {
            let missing = NSMenuItem(
                title: "\(settings.targetDisplayName ?? "Chosen Display") (Not Connected)", action: nil, keyEquivalent: "")
            missing.state = .on
            missing.isEnabled = false
            submenu.addItem(missing)
        }
        item.submenu = submenu
        return item
    }

    // MARK: Actions

    @objc private func performAction(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let action = Action.all.first(where: { $0.id == id }) else { return }
        manager.perform(action)
    }

    @objc private func chooseTarget(_ sender: NSMenuItem) {
        let id = sender.representedObject as? String
        settings.setTarget(id.flatMap(Displays.with(id:)))
        refreshIcon()
    }

    @objc private func showSettings() {
        openSettings()
    }

    @objc private func toggleLogin() {
        login.set(!login.isEnabled)
    }

    @objc private func openAccessibility() {
        Accessibility.openSettings()
    }
}
