import Foundation

/// What the user has chosen, apart from shortcuts: which display windows go to and how
/// many columns each display has.
final class AppSettings: ObservableObject {
    /// Columns a display has until told otherwise.
    static let defaultDivision = 4

    private enum Key {
        static let target = "targetDisplayID"
        static let targetName = "targetDisplayName"
        static let divisions = "divisions"
    }

    private let defaults: UserDefaults

    /// The display every window is sent to, or nil to keep each window on the display it
    /// is on. Kept while the display is disconnected, and used again when it comes back.
    @Published private(set) var targetDisplayID: String?
    /// The chosen display's name, to show it while it isn't connected.
    @Published private(set) var targetDisplayName: String?
    /// Number of columns by display id.
    @Published private(set) var divisions: [String: Int]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        targetDisplayID = defaults.string(forKey: Key.target)
        targetDisplayName = defaults.string(forKey: Key.targetName)
        divisions = defaults.dictionary(forKey: Key.divisions) as? [String: Int] ?? [:]
    }

    func setTarget(_ display: Display?) {
        targetDisplayID = display?.id
        targetDisplayName = display?.name
        defaults.set(display?.id, forKey: Key.target)
        defaults.set(display?.name, forKey: Key.targetName)
    }

    func division(for display: Display) -> Int {
        let count = divisions[display.id] ?? Self.defaultDivision
        return min(max(count, 2), Geometry.maximumColumns)
    }

    func setDivision(_ count: Int, for display: Display) {
        divisions[display.id] = min(max(count, 2), Geometry.maximumColumns)
        defaults.set(divisions, forKey: Key.divisions)
    }
}
