import AppKit

/// Small drawings of a display and the part of it a window takes: the menu bar icon and
/// the pictures next to each action. Drawn on whole pixels, so they stay sharp at 1×.
enum Glyphs {
    private static let height: CGFloat = 15
    /// The width every picture in a list is drawn on, so their titles line up.
    private static let listWidth: CGFloat = 25

    /// The menu bar icon: a display divided into `columns`.
    static func statusIcon(columns: Int) -> NSImage {
        picture(columns: columns, filled: nil, dividers: true, width: nil)
    }

    /// The picture for an action. `columns` is how many the display has, for the actions
    /// that depend on it.
    static func picture(for action: Action, columns: Int = Geometry.maximumColumns) -> NSImage {
        switch action {
        case .divide(let count):
            return picture(columns: count, filled: nil, dividers: true)
        case .column(let index):
            let count = max(columns, index)
            return picture(columns: count, filled: .column(index - 1, of: count), dividers: true)
        case .extend(let index):
            // The column and the one before it: a window that has grown as far as there.
            let count = max(columns, index, 2)
            let span = index == 1 ? Span(0, 1, of: count) : Span(index - 2, index - 1, of: count)
            return picture(columns: count, filled: span, dividers: true)
        case .leftHalf:
            return picture(columns: 2, filled: .column(0, of: 2), dividers: false)
        case .rightHalf:
            return picture(columns: 2, filled: .column(1, of: 2), dividers: false)
        case .centerHalf:
            return picture(columns: 4, filled: Span(1, 2, of: 4), dividers: false)
        case .topHalf:
            return picture(columns: 1, filled: .whole, band: .top, dividers: false)
        case .bottomHalf:
            return picture(columns: 1, filled: .whole, band: .bottom, dividers: false)
        case .maximize:
            return picture(columns: 1, filled: .whole, dividers: false)
        case .part(let index, let count):
            return picture(columns: count, filled: .column(index - 1, of: count), dividers: true)
        case .nextDisplay:
            return symbol("arrow.right.square")
        case .previousDisplay:
            return symbol("arrow.left.square")
        }
    }

    private static func symbol(_ name: String) -> NSImage {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
        return image.withSymbolConfiguration(.init(pointSize: 14, weight: .regular)) ?? image
    }

    /// Points a column is wide, so that `count` of them with their dividers and the frame
    /// come to about 22.
    private static func cell(_ count: Int) -> CGFloat {
        max(3, ((20 - CGFloat(count - 1)) / CGFloat(count)).rounded(.down))
    }

    private static func picture(
        columns count: Int, filled: Span?, band: Band = .full, dividers: Bool, width: CGFloat? = listWidth
    ) -> NSImage {
        let cell = cell(count)
        // A point of frame on each side, the columns, and a point between each two.
        let drawn = 2 + CGFloat(count) * cell + CGFloat(count - 1)
        let size = NSSize(width: width ?? drawn, height: height)
        let image = NSImage(size: size, flipped: true) { bounds in
            let left = ((bounds.width - drawn) / 2).rounded(.down)
            let box = NSRect(x: left, y: 0, width: drawn, height: height)
            NSColor.black.set()

            let frame = NSBezierPath(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), xRadius: 2.5, yRadius: 2.5)
            frame.lineWidth = 1
            frame.stroke()

            func start(_ column: Int) -> CGFloat { left + 1 + CGFloat(column) * (cell + 1) }

            if dividers, count > 1 {
                for column in 1..<count {
                    NSRect(x: start(column) - 1, y: 1, width: 1, height: height - 2).fill()
                }
            }

            if let filled {
                let inner = height - 2
                let half = (inner / 2).rounded()
                var area = NSRect(x: start(filled.first), y: 1, width: 0, height: inner)
                area.size.width = start(filled.last) + cell - area.minX
                switch band {
                case .full: break
                case .top: area.size.height = half
                case .bottom:
                    area.origin.y += half
                    area.size.height = inner - half
                }
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect: box.insetBy(dx: 1, dy: 1), xRadius: 1.5, yRadius: 1.5).addClip()
                area.fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
