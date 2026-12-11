import AppKit

/// Carries out actions on the window the user is working in.
final class WindowManager {
    private let settings: AppSettings
    private let hud = HUD()

    /// Whether the user is told what happened: the panel with the number of columns, and
    /// a beep when there's nothing to do. Off for tests.
    var givesFeedback = true

    /// Called after a window moved or a display's number of columns changed.
    var onChange: (() -> Void)?

    init(settings: AppSettings) {
        self.settings = settings
    }

    /// The display an action lands on for a window at `frame`: the one the user chose, if
    /// it's connected, and otherwise the one the window is on.
    func destination(for frame: CGRect?) -> Display? {
        if let id = settings.targetDisplayID, let chosen = Displays.with(id: id) { return chosen }
        if let frame, let current = Displays.containing(frame) { return current }
        return Displays.underPointer ?? Displays.all.first
    }

    /// Does `action` to `window`, or to the focused window of the app in front.
    func perform(_ action: Action, on window: AXWindow? = nil) {
        guard Accessibility.isTrusted else {
            Accessibility.openSettings()
            return
        }
        let window = window ?? AXWindow.focused()
        let frame = window?.frame

        if case .divide(let count) = action {
            // Needs no window: it's the display that changes.
            guard let display = destination(for: frame) else { return }
            settings.setDivision(count, for: display)
            if givesFeedback { hud.show(columns: count, on: display) }
            onChange?()
            return
        }

        guard let window, let frame, !window.isFullScreen,
              let current = Displays.containing(frame),
              var display = destination(for: frame) else {
            beep()
            return
        }
        let area = display.area
        let count = settings.division(for: display)
        // Reading where the window is only makes sense on the display it's going to.
        let isThere = current == display

        let target: CGRect
        switch action {
        case .divide:
            return

        case .column(let index):
            guard index <= count else { return refuse(count, on: display) }
            target = Geometry.frame(.column(index - 1, of: count), in: area)

        case .extend(let index):
            guard index <= count else { return refuse(count, on: display) }
            var span = Span.column(index - 1, of: count)
            var band = Band.full
            if isThere {
                let now = Geometry.nearestSpan(of: frame, in: area, count: count)
                span = Span(min(now.first, index - 1), max(now.last, index - 1), of: count)
                band = Geometry.band(of: frame, in: area)
            }
            target = Geometry.frame(span, band, in: area)

        case .leftHalf:
            target = Geometry.frame(.column(0, of: 2), in: area)
        case .rightHalf:
            target = Geometry.frame(.column(1, of: 2), in: area)
        case .centerHalf:
            target = Geometry.frame(Span(1, 2, of: 4), in: area)
        case .maximize:
            target = Geometry.frame(.whole, in: area)

        case .topHalf, .bottomHalf:
            // A window already in columns keeps them and loses half its height, which is
            // how quarters and sixths in two rows are made. Any other takes the whole width.
            var half = Geometry.frame(.whole, action == .topHalf ? .top : .bottom, in: area)
            if isThere, let columns = Geometry.alignedExtent(of: frame, in: area) {
                half.origin.x = columns.lowerBound
                half.size.width = columns.upperBound - columns.lowerBound
            }
            target = half

        case .part(let index, let parts):
            target = Geometry.frame(.column(index - 1, of: parts), in: area)

        case .nextDisplay, .previousDisplay:
            // Relative to where the window is, whatever display is chosen for the rest.
            let displays = Displays.all
            guard displays.count > 1, let index = displays.firstIndex(of: current) else {
                beep()
                return
            }
            let step = action == .nextDisplay ? 1 : displays.count - 1
            display = displays[(index + step) % displays.count]
            target = Geometry.transfer(frame, from: current.area, to: display.area)
        }

        window.setFrame(target, keepingInside: display.area, changingDisplay: current != display)
        onChange?()
    }

    /// Puts `window` in `span` of `display`, cut to `band`, whatever number of columns the
    /// display is set to: what an agent asks for through MCP. Returns where it ended up.
    @discardableResult
    func place(_ window: AXWindow, in span: Span, _ band: Band, on display: Display) -> CGRect? {
        guard let frame = window.frame else { return nil }
        let result = window.setFrame(
            Geometry.frame(span, band, in: display.area), keepingInside: display.area,
            changingDisplay: Displays.containing(frame) != display)
        onChange?()
        return result
    }

    /// A column the display doesn't have: say so, and show how many it does.
    private func refuse(_ count: Int, on display: Display) {
        beep()
        if givesFeedback { hud.show(columns: count, on: display) }
    }

    private func beep() {
        if givesFeedback { NSSound.beep() }
    }
}
