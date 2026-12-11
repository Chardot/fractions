import AppKit

/// What Fractions does for its MCP server, and through it for an AI agent the user is working
/// with: say which windows there are and where, and put one of them in a fraction of a
/// display. Questions come in from `MCPSocket`, each on a thread of its own; what the tools
/// are called, and what a model is told about them, is in `FractionsMCP/MCPTool.swift`.
final class MCPTools {
    private let settings: AppSettings
    private let manager: WindowManager

    /// How long an app gets to say which windows it has, in seconds. One that has hung isn't
    /// waited for.
    private static let patience: Float = 0.5

    init(settings: AppSettings, manager: WindowManager) {
        self.settings = settings
        self.manager = manager
    }

    /// Answers a question — a line of JSON with a tool's name and its arguments — with that
    /// call's result as MCP has it. Not to be called on the main thread while it's needed
    /// elsewhere: other apps are asked about their windows on the way, and that waits on them.
    func answer(_ question: Data) -> Data {
        guard let asked = (try? JSONSerialization.jsonObject(with: question)) as? [String: Any],
              let name = asked["name"] as? String else {
            return Reply.failure("Fractions couldn't read that question.").data
        }
        let arguments = asked["arguments"] as? [String: Any] ?? [:]
        guard Accessibility.isTrusted else {
            return Reply.failure("Fractions doesn't have the Accessibility permission, which seeing and moving other apps' windows takes. Ask the user to turn Fractions on in System Settings › Privacy & Security › Accessibility, and try again.").data
        }
        do {
            switch name {
            case "list_windows": return try listWindows().data
            case "place_window": return try placeWindow(arguments).data
            default: return Reply.failure("Fractions has no tool called \(name).").data
            }
        } catch let refusal as Refusal {
            return Reply.failure(refusal.message).data
        } catch {
            return Reply.failure("Fractions couldn't do that.").data
        }
    }

    // MARK: - list_windows

    private func listWindows() throws -> Reply {
        let scene = try scene()
        var lines = ["Displays, from left to right:"]
        for (index, display) in scene.displays.enumerated() {
            lines.append("\(index + 1). \"\(display.name)\": \(Self.words(display.area.size)) points for windows; the user has it divided into \(scene.divisions[index]) columns")
        }
        if let chosen = scene.chosen {
            lines.append("The user has chosen display \(scene.number(of: chosen)) to place windows on: a window placed without `display` goes there.")
        } else if scene.displays.count > 1 {
            lines.append("A window placed without `display` stays on the display it's on.")
        }

        // The app in front first; the rest by name, those with a Dock icon before the others.
        let apps = scene.apps.sorted { a, b in
            if a.isInFront != b.isInFront { return a.isInFront }
            if a.hasDockIcon != b.hasDockIcon { return a.hasDockIcon }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
        let windows = windows(of: apps)
        lines.append("")
        if windows.isEmpty {
            lines.append("No app has a window open.")
        } else {
            lines.append("Windows, the app in front first, and each app's from front to back:")
            for window in windows {
                var line = "- \(window.label): "
                if window.isMinimized {
                    line += "minimized"
                } else if let display = Displays.containing(window.frame, among: scene.displays) {
                    line += "display \(scene.number(of: display)), "
                    line += window.isFullScreen ? "full screen" : Self.place(of: window.frame, on: display)
                }
                if window.isInFront {
                    line += " — the window in front"
                }
                lines.append(line)
            }
        }
        return Reply(text: lines.joined(separator: "\n"))
    }

    // MARK: - place_window

    private func placeWindow(_ arguments: [String: Any]) throws -> Reply {
        let placement = try placement(arguments)
        let window = placement.label
        let display = placement.display
        let target = Geometry.frame(placement.span, placement.band, in: display.area)
        // Windows are moved on the main thread, like the shortcuts do: one at a time.
        guard let result = onMain({ manager.place(placement.window, in: placement.span, placement.band, on: display) }) else {
            throw Refusal("\(window) didn't answer: it may have just been closed. list_windows says which windows there are.")
        }

        let place = "\(Self.words(placement.span)), \(Self.words(placement.band))"
        let destination = "display \(placement.displayNumber) \"\(display.name)\""
        func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) <= 2 }
        if near(result.minX, target.minX), near(result.maxX, target.maxX), near(result.minY, target.minY), near(result.maxY, target.maxY) {
            return Reply(text: "Placed \(window) on \(destination): \(place) — \(Self.words(result.size)) points.")
        }
        // A window with a size of its own, or a smallest one, ends up as close as it lets.
        return Reply(text: "Moved \(window) to \(destination), but it didn't take \(place) exactly: that is \(Self.words(target.size)) points, and the window is \(Self.words(result.size)) — it has a size of its own, or a smallest one. It's now \(Self.place(of: result, on: display)).")
    }

    /// What a call to place_window comes to: which window, and where it goes.
    struct Placement {
        let window: AXWindow
        /// The window in words: its number, its app, its title.
        let label: String
        let display: Display
        /// The display's number, from 1 at the left.
        let displayNumber: Int
        let span: Span
        let band: Band
    }

    /// Works out what a call to place_window means, or throws why it can't be. Nothing is
    /// moved by it.
    func placement(_ arguments: [String: Any]) throws -> Placement {
        let known = ["window", "app", "title", "display", "columns", "first", "last", "rows"]
        if let stray = arguments.keys.sorted().first(where: { !known.contains($0) }) {
            throw Refusal("place_window has no argument called `\(stray)`. It takes \(known.map { "`\($0)`" }.joined(separator: ", ")).")
        }
        guard arguments.has("first") else {
            throw Refusal("Say where the window goes: `first` is the column it starts at, counted from 1 at the left, and `columns` how many equal columns the display is thought of as having. The left third is columns 3, first 1.")
        }
        let band = try Self.band(arguments)

        let scene = try scene()
        let window = try window(arguments, in: scene)
        if window.isFullScreen {
            throw Refusal("\(window.label) is in full screen, where it can't be placed. Ask the user to take it out of full screen first.")
        }
        if window.isMinimized {
            throw Refusal("\(window.label) is minimized. Ask the user to bring it back from the Dock first.")
        }
        let display = try display(arguments, for: window, in: scene)
        let number = scene.number(of: display)

        // Without `columns`, the columns are the user's own: the ones their shortcuts go by.
        var columns = scene.divisions[number - 1]
        if arguments.has("columns") {
            guard let given = Self.integer(arguments["columns"]), (1...Geometry.maximumColumns).contains(given) else {
                throw Refusal("`columns` is a whole number from 1 to \(Geometry.maximumColumns): how many equal columns to think of the display as having.")
            }
            columns = given
        }
        guard let first = Self.integer(arguments["first"]) else {
            throw Refusal("`first` is a whole number: the column the window starts at, from 1 at the left.")
        }
        var last = first
        if arguments.has("last") {
            guard let given = Self.integer(arguments["last"]) else {
                throw Refusal("`last` is a whole number: the column the window ends at.")
            }
            last = given
        }
        guard first >= 1, last >= first, last <= columns else {
            let whose = arguments.has("columns") ? "" : " (the number the user has display \(number) divided into, since `columns` was left out)"
            throw Refusal("With \(columns) columns\(whose), `first` and `last` go from 1 to \(columns) and `last` isn't before `first`: first \(first), last \(last) can't be.")
        }
        return Placement(
            window: window.window, label: window.label, display: display, displayNumber: number,
            span: Span(first - 1, last - 1, of: columns), band: band)
    }

    /// The window a call means: the one with the number given; or one of the app named, the
    /// one with `title` in its title if that's given too and the app's front one if not; or
    /// with nothing said, the window the user is working in.
    private func window(_ arguments: [String: Any], in scene: Scene) throws -> Found {
        let title = try Self.text(arguments, "title")
        let appName = try Self.text(arguments, "app")

        if arguments.has("window") {
            guard let number = Self.integer(arguments["window"]) else {
                throw Refusal("`window` is a window's number, as list_windows gives it.")
            }
            guard let found = windows(of: scene.apps).first(where: { $0.number.map(Int.init) == number }) else {
                throw Refusal("There's no window \(number) now: it may have been closed. list_windows says which windows there are.")
            }
            return found
        }

        guard appName != nil || title != nil else {
            guard let app = scene.apps.first(where: \.isInFront),
                  let focused = AXWindow.focused(in: app.pid, timeout: Self.patience),
                  let found = Found(focused, of: app, isAppsFront: true) else {
                throw Refusal("There's no window in front right now. Say which one with `window` or `app`: list_windows says which there are.")
            }
            return found
        }

        let candidates: [Found]
        var whose = "No window"
        if let appName {
            let apps = try Self.apps(named: appName, in: scene)
            candidates = windows(of: apps)
            guard !candidates.isEmpty else {
                throw Refusal("\(apps[0].name) is running but has no window open.")
            }
            whose = "No window of \(apps[0].name)"
        } else {
            candidates = windows(of: scene.apps)
        }

        guard let title else {
            // The app's front window, or failing that one that's on screen.
            return candidates.first(where: \.isAppsFront) ?? candidates.first(where: { !$0.isMinimized }) ?? candidates[0]
        }
        let wanted = Self.folded(title)
        let exact = candidates.filter { Self.folded($0.title) == wanted }
        let matching = exact.isEmpty ? candidates.filter { Self.folded($0.title).contains(wanted) } : exact
        guard !matching.isEmpty else {
            throw Refusal("\(whose) has \"\(title)\" in its title. list_windows says which windows there are.")
        }
        guard matching.count == 1 else {
            throw Refusal("\(matching.count) windows have \"\(title)\" in their title: \(matching.map(\.label).joined(separator: "; ")). Say which with `window`.")
        }
        return matching[0]
    }

    private static func apps(named name: String, in scene: Scene) throws -> [Scene.App] {
        let wanted = folded(name)
        var matching = scene.apps.filter { folded($0.name) == wanted || $0.bundleIdentifier?.lowercased() == wanted }
        if matching.isEmpty {
            // Part of the name will do ("Chrome"), if it's only one app's.
            matching = scene.apps.filter { folded($0.name).contains(wanted) }
            if Set(matching.map(\.name)).count > 1, matching.contains(where: \.hasDockIcon) {
                matching = matching.filter(\.hasDockIcon)
            }
        }
        guard !matching.isEmpty else {
            throw Refusal("No app called \"\(name)\" is running. list_windows says which apps have windows.")
        }
        let names = Set(matching.map(\.name)).sorted()
        guard names.count == 1 else {
            throw Refusal("\"\(name)\" could be any of \(names.joined(separator: ", ")). Give the app's whole name.")
        }
        return matching
    }

    /// The display a call means: by its number or its name, or the one the shortcuts would
    /// use — the display the user has chosen to place windows on, or else the one the window
    /// is on.
    private func display(_ arguments: [String: Any], for window: Found, in scene: Scene) throws -> Display {
        guard arguments.has("display") else {
            return scene.chosen ?? Displays.containing(window.frame, among: scene.displays) ?? scene.displays[0]
        }
        let count = scene.displays.count
        let which = count == 1 ? "There's one display, number 1." : "There are \(count), numbered from the left."
        if let number = Self.integer(arguments["display"]) {
            guard scene.displays.indices.contains(number - 1) else {
                throw Refusal("There's no display \(number). \(which)")
            }
            return scene.displays[number - 1]
        }
        guard let name = arguments["display"] as? String else {
            throw Refusal("`display` is a display's number or its name, as list_windows gives them.")
        }
        let wanted = Self.folded(name)
        let exact = scene.displays.filter { Self.folded($0.name) == wanted }
        let matching = exact.isEmpty ? scene.displays.filter { Self.folded($0.name).contains(wanted) } : exact
        guard !matching.isEmpty else {
            throw Refusal("No display is called \"\(name)\". \(which) list_windows gives their names.")
        }
        guard matching.count == 1 else {
            throw Refusal("\(matching.count) displays are called \"\(name)\". Say which by its number: \(matching.map { "\(scene.number(of: $0))" }.joined(separator: " or ")).")
        }
        return matching[0]
    }

    // MARK: - What's there

    /// What's needed from the main thread, taken there in one go.
    private struct Scene {
        struct App {
            let pid: pid_t
            let name: String
            let bundleIdentifier: String?
            let hasDockIcon: Bool
            let isInFront: Bool
        }

        /// From left to right: a display's number is its place here, from 1.
        let displays: [Display]
        /// How many columns the user has each display divided into.
        let divisions: [Int]
        /// The display the user has chosen to place windows on, if it's connected.
        let chosen: Display?
        /// The apps that may have windows.
        let apps: [App]

        func number(of display: Display) -> Int {
            (displays.firstIndex(of: display) ?? 0) + 1
        }
    }

    private func scene() throws -> Scene {
        let scene: Scene = onMain {
            let displays = Displays.all
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            return Scene(
                displays: displays,
                divisions: displays.map { settings.division(for: $0) },
                chosen: settings.targetDisplayID.flatMap { id in displays.first { $0.id == id } },
                apps: NSWorkspace.shared.runningApplications
                    .filter { $0.activationPolicy != .prohibited && !$0.isTerminated }
                    .map { app in
                        Scene.App(
                            pid: app.processIdentifier,
                            name: app.localizedName ?? app.bundleIdentifier ?? "An app",
                            bundleIdentifier: app.bundleIdentifier,
                            hasDockIcon: app.activationPolicy == .regular,
                            isInFront: app.processIdentifier == front)
                    })
        }
        guard !scene.displays.isEmpty else { throw Refusal("No display is connected.") }
        return scene
    }

    /// A window as these tools tell of it.
    private struct Found {
        let window: AXWindow
        let app: Scene.App
        /// What `window` is in a call: the window server's number for it.
        let number: CGWindowID?
        let title: String
        let frame: CGRect
        let isMinimized: Bool
        let isFullScreen: Bool
        /// Whether it's the one its app has in front.
        let isAppsFront: Bool

        init?(_ window: AXWindow, of app: Scene.App, isAppsFront: Bool) {
            guard let frame = window.frame, frame.width >= 1, frame.height >= 1 else { return nil }
            self.window = window
            self.app = app
            self.frame = frame
            self.isAppsFront = isAppsFront
            number = window.number
            title = window.title
            isMinimized = window.isMinimized
            isFullScreen = window.isFullScreen
        }

        /// The window the user is working in.
        var isInFront: Bool {
            isAppsFront && app.isInFront
        }

        var label: String {
            var label = number.map { "window \($0), " } ?? ""
            label += app.name
            if !title.isEmpty, title != app.name {
                label += " \"\(title)\""
            }
            return label
        }
    }

    /// The windows of `apps`, in that order, each app's from front to back. Windows in the
    /// everyday sense only: a dialog counts if it has a title or its app has a Dock icon
    /// (the menu bar itself is an untitled dialog of an app without one), and palettes,
    /// panels and the other pieces of the system's own interface never do.
    private func windows(of apps: [Scene.App]) -> [Found] {
        var found = [[Found]](repeating: [], count: apps.count)
        let lock = NSLock()
        // All at once: an app that's slow to answer then costs its own wait and no more.
        DispatchQueue.concurrentPerform(iterations: apps.count) { index in
            let app = apps[index]
            let all = AXWindow.all(in: app.pid, timeout: Self.patience)
            guard !all.isEmpty else { return }
            let focused = AXWindow.focused(in: app.pid, timeout: Self.patience)
            let windows = all.compactMap { window -> Found? in
                let subrole = window.subrole
                guard subrole == kAXStandardWindowSubrole || subrole == kAXDialogSubrole,
                      let found = Found(window, of: app, isAppsFront: focused.map { window.isSame(as: $0) } ?? false),
                      subrole == kAXStandardWindowSubrole || app.hasDockIcon || !found.title.isEmpty else { return nil }
                return found
            }
            lock.withLock { found[index] = windows }
        }
        return found.flatMap { $0 }
    }

    private func onMain<T>(_ work: () -> T) -> T {
        Thread.isMainThread ? work() : DispatchQueue.main.sync(execute: work)
    }

    // MARK: - Words

    /// Where a window is on its display, in the terms `place_window` takes.
    private static func place(of frame: CGRect, on display: Display) -> String {
        let area = display.area
        if let span = Geometry.alignedSpan(of: frame, in: area), let band = Geometry.alignedBand(of: frame, in: area) {
            return "\(words(span)), \(words(band))"
        }
        return "placed freely: \(words(frame.size)) points, \(Int((frame.minX - area.minX).rounded())) from the left and \(Int((frame.minY - area.minY).rounded())) from the top of what windows can use there"
    }

    private static func words(_ span: Span) -> String {
        if span.count == 1 { return "the whole width" }
        if span.first == span.last { return "column \(span.first + 1) of \(span.count)" }
        return "columns \(span.first + 1)–\(span.last + 1) of \(span.count)"
    }

    private static func words(_ band: Band) -> String {
        switch band {
        case .full: return "full height"
        case .top: return "top half"
        case .bottom: return "bottom half"
        }
    }

    private static func words(_ size: CGSize) -> String {
        "\(Int(size.width.rounded())) × \(Int(size.height.rounded()))"
    }

    // MARK: - Arguments

    private static func band(_ arguments: [String: Any]) throws -> Band {
        guard arguments.has("rows") else { return .full }
        switch (arguments["rows"] as? String).map(folded) {
        case "full": return .full
        case "top": return .top
        case "bottom": return .bottom
        default: throw Refusal("`rows` is \"full\", \"top\" or \"bottom\": the display's whole height, or its top or bottom half.")
        }
    }

    /// A whole number, however a client wrote it: 3, 3.0 or "3".
    private static func integer(_ value: Any?) -> Int? {
        switch value {
        case let number as NSNumber where CFGetTypeID(number) != CFBooleanGetTypeID():
            let double = number.doubleValue
            return double == double.rounded() && abs(double) < 1e9 ? Int(double) : nil
        case let text as String:
            return Int(text.trimmingCharacters(in: .whitespaces))
        default:
            return nil
        }
    }

    /// A text argument: nil if it was left out or left empty.
    private static func text(_ arguments: [String: Any], _ name: String) throws -> String? {
        guard arguments.has(name) else { return nil }
        guard let text = arguments[name] as? String else {
            throw Refusal("`\(name)` is text.")
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Text as it's compared: without regard for case, accents or the space around it.
    private static func folded(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    // MARK: - Answers

    /// Why a call can't be carried out, in words for the model that made it.
    private struct Refusal: Error {
        let message: String

        init(_ message: String) {
            self.message = message
        }
    }

    /// The result of a call, as MCP has it.
    private struct Reply {
        var text: String
        var isError = false

        static func failure(_ text: String) -> Reply {
            Reply(text: text, isError: true)
        }

        var data: Data {
            let result: [String: Any] = ["content": [["type": "text", "text": text]], "isError": isError]
            return (try? JSONSerialization.data(withJSONObject: result))
                ?? Data(#"{"content":[{"type":"text","text":"Fractions couldn't put its answer together."}],"isError":true}"#.utf8)
        }
    }
}

private extension Dictionary where Key == String, Value == Any {
    /// Whether an argument was given: one that's there as `null` wasn't.
    func has(_ name: String) -> Bool {
        guard let value = self[name] else { return false }
        return !(value is NSNull)
    }
}
