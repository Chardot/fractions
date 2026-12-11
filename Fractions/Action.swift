import AppKit
import Carbon.HIToolbox

/// Everything a keyboard shortcut or a menu item can do.
enum Action: Hashable, Identifiable {
    /// Divide the display into this many columns (2…6).
    case divide(Int)
    /// Put the window in this column (from 1) of however many the display is divided into.
    case column(Int)
    /// Widen the window until it also covers this column.
    case extend(Int)
    case leftHalf, rightHalf, centerHalf, topHalf, bottomHalf, maximize
    case nextDisplay, previousDisplay
    /// A fixed fraction, whatever the display is divided into: part 1…count of `of` equal ones.
    case part(Int, of: Int)

    /// What the action is stored under in the settings.
    var id: String {
        switch self {
        case .divide(let count): return "divide.\(count)"
        case .column(let index): return "column.\(index)"
        case .extend(let index): return "extend.\(index)"
        case .leftHalf: return "half.left"
        case .rightHalf: return "half.right"
        case .centerHalf: return "half.center"
        case .topHalf: return "half.top"
        case .bottomHalf: return "half.bottom"
        case .maximize: return "maximize"
        case .nextDisplay: return "display.next"
        case .previousDisplay: return "display.previous"
        case .part(let index, let count): return "part.\(index).\(count)"
        }
    }

    var title: String {
        switch self {
        case .divide(let count): return "\(count) Columns"
        case .column(let index): return "Column \(index)"
        case .extend(let index): return "Stretch to Column \(index)"
        case .leftHalf: return "Left Half"
        case .rightHalf: return "Right Half"
        case .centerHalf: return "Center Half"
        case .topHalf: return "Top Half"
        case .bottomHalf: return "Bottom Half"
        case .maximize: return "Maximize"
        case .nextDisplay: return "Move to Next Display"
        case .previousDisplay: return "Move to Previous Display"
        case .part(let index, let count):
            let fraction = ["", "", "Half", "Third", "Fourth", "Fifth", "Sixth"][count]
            if count == 3 { return ["Left", "Center", "Right"][index - 1] + " Third" }
            let position = index == count ? "Last" : ["First", "Second", "Third", "Fourth", "Fifth"][index - 1]
            return "\(position) \(fraction)"
        }
    }

    static let divisions: [Action] = (2...Geometry.maximumColumns).map { .divide($0) }
    static let columns: [Action] = (1...Geometry.maximumColumns).map { .column($0) }
    static let extensions: [Action] = (1...Geometry.maximumColumns).map { .extend($0) }
    static let halves: [Action] = [.leftHalf, .rightHalf, .centerHalf, .topHalf, .bottomHalf, .maximize]
    static let displays: [Action] = [.nextDisplay, .previousDisplay]
    /// The fractions that have fixed shortcuts of their own: thirds to sixths.
    static let fixedFractions = 3...Geometry.maximumColumns

    static func parts(of count: Int) -> [Action] {
        (1...count).map { .part($0, of: count) }
    }

    static let all: [Action] = divisions + columns + extensions + halves + displays + fixedFractions.flatMap(parts)

    /// The shortcut an action has until the user changes it. The number of columns goes
    /// with ⌃⌥⌘, the column with ⌥⌘, stretching with ⇧⌥⌘; fixed fractions start without one.
    var defaultShortcut: Shortcut? {
        let digits = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6]
        switch self {
        case .divide(let count): return Shortcut(keyCode: digits[count - 1], modifiers: [.control, .option, .command])
        case .column(let index): return Shortcut(keyCode: digits[index - 1], modifiers: [.option, .command])
        case .extend(let index): return Shortcut(keyCode: digits[index - 1], modifiers: [.shift, .option, .command])
        case .leftHalf: return Shortcut(keyCode: kVK_LeftArrow, modifiers: [.option, .command])
        case .rightHalf: return Shortcut(keyCode: kVK_RightArrow, modifiers: [.option, .command])
        case .centerHalf: return Shortcut(keyCode: kVK_ANSI_C, modifiers: [.option, .command])
        case .topHalf: return Shortcut(keyCode: kVK_UpArrow, modifiers: [.option, .command])
        case .bottomHalf: return Shortcut(keyCode: kVK_DownArrow, modifiers: [.option, .command])
        case .maximize: return Shortcut(keyCode: kVK_UpArrow, modifiers: [.control, .option, .command])
        case .nextDisplay: return Shortcut(keyCode: kVK_RightArrow, modifiers: [.control, .option, .command])
        case .previousDisplay: return Shortcut(keyCode: kVK_LeftArrow, modifiers: [.control, .option, .command])
        case .part: return nil
        }
    }
}
