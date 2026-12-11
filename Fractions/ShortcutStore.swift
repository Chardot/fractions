import Foundation

/// Which shortcut each action has: the default, unless the user changed or removed it.
final class ShortcutStore: ObservableObject {
    private static let key = "shortcuts"
    private let defaults: UserDefaults

    /// Only what differs from the defaults, by action id. A removed shortcut is kept as
    /// nil, so that it doesn't come back as the default.
    @Published private var changes: [String: Shortcut?] = [:]

    /// Called after any shortcut changes.
    var onChange: (() -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.dictionary(forKey: Self.key) as? [String: [String: Int]] ?? [:]
        for (id, value) in stored {
            changes[id] = .some(Shortcut(stored: value))
        }
    }

    func shortcut(for action: Action) -> Shortcut? {
        if let change = changes[action.id] { return change }
        return action.defaultShortcut
    }

    /// The action a shortcut is assigned to, if any.
    func action(using shortcut: Shortcut) -> Action? {
        Action.all.first { self.shortcut(for: $0) == shortcut }
    }

    /// Every action that has a shortcut, with it.
    var bindings: [(Action, Shortcut)] {
        Action.all.compactMap { action in shortcut(for: action).map { (action, $0) } }
    }

    /// Gives `action` a shortcut, or none. A shortcut does one thing: whatever had it loses it.
    func set(_ shortcut: Shortcut?, for action: Action) {
        if let shortcut {
            for other in Action.all where other != action && self.shortcut(for: other) == shortcut {
                assign(nil, to: other)
            }
        }
        assign(shortcut, to: action)
        save()
        onChange?()
    }

    func restoreDefaults() {
        changes = [:]
        save()
        onChange?()
    }

    var isDefault: Bool { changes.isEmpty }

    private func assign(_ shortcut: Shortcut?, to action: Action) {
        if shortcut == action.defaultShortcut {
            changes[action.id] = nil
        } else {
            changes[action.id] = .some(shortcut)
        }
    }

    private func save() {
        // A removed shortcut is stored as an empty dictionary.
        defaults.set(changes.mapValues { $0?.stored ?? [:] }, forKey: Self.key)
    }
}
