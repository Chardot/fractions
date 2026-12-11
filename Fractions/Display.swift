import AppKit

/// A connected display, described in the coordinates windows are moved in.
struct Display: Identifiable, Equatable {
    /// The display's UUID: the same after it is unplugged and connected again.
    let id: String
    let name: String
    /// What windows can use, without the menu bar and the Dock. Top-left origin, as the
    /// accessibility API wants it.
    let area: CGRect
    /// The whole display, in the same coordinates.
    let bounds: CGRect
    /// The usable area as AppKit gives it (bottom-left origin), for placing our own windows.
    let screenArea: CGRect

    static func == (a: Display, b: Display) -> Bool { a.id == b.id }
}

enum Displays {
    /// Connected displays, from left to right (and top to bottom where they stack).
    static var all: [Display] {
        let screens = NSScreen.screens
        // The first screen is the primary one: its top left is the origin of the
        // coordinates the accessibility API uses.
        guard let primary = screens.first else { return [] }
        let height = primary.frame.height
        func flipped(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
        }
        return screens
            .map { screen in
                Display(
                    id: identifier(of: screen),
                    name: screen.localizedName,
                    area: flipped(screen.visibleFrame),
                    bounds: flipped(screen.frame),
                    screenArea: screen.visibleFrame)
            }
            .sorted { ($0.bounds.minX, $0.bounds.minY) < ($1.bounds.minX, $1.bounds.minY) }
    }

    static func with(id: String) -> Display? {
        all.first { $0.id == id }
    }

    /// The display a window is on: the one holding most of it, or the closest one for a
    /// window that has ended up outside all of them. `displays` is for whoever isn't on the
    /// main thread, where `all` has to be asked: a list taken there earlier.
    static func containing(_ frame: CGRect, among displays: [Display] = all) -> Display? {
        func overlap(_ display: Display) -> CGFloat {
            let common = display.bounds.intersection(frame)
            return common.isNull ? 0 : common.width * common.height
        }
        if let best = displays.max(by: { overlap($0) < overlap($1) }), overlap(best) > 0 {
            return best
        }
        func distance(_ display: Display) -> CGFloat {
            hypot(display.bounds.midX - frame.midX, display.bounds.midY - frame.midY)
        }
        return displays.min { distance($0) < distance($1) }
    }

    /// The display the pointer is on.
    static var underPointer: Display? {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) else {
            return all.first
        }
        return with(id: identifier(of: screen))
    }

    private static func identifier(of screen: NSScreen) -> String {
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0
        if let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue() {
            return CFUUIDCreateString(nil, uuid) as String
        }
        return "display-\(number)"
    }
}
