import CoreGraphics

// The arithmetic of where windows go, free of AppKit so it can be tested on its own.
//
// Every rectangle here is in the coordinates the accessibility API uses: points, with the
// origin at the top left of the primary display and y growing downwards.

/// A run of adjacent columns out of `count` equal ones. Columns are numbered from 0.
struct Span: Equatable {
    var first: Int
    var last: Int
    var count: Int

    init(_ first: Int, _ last: Int, of count: Int) {
        self.first = first
        self.last = last
        self.count = count
    }

    static func column(_ index: Int, of count: Int) -> Span {
        Span(index, index, of: count)
    }

    /// The whole width.
    static let whole = Span(0, 0, of: 1)
}

/// Which part of the display's height a window takes.
enum Band: Equatable {
    case full, top, bottom
}

enum Geometry {
    /// How far a window's edge may be from a column boundary and still count as on it.
    /// Windows that resize in steps (a terminal, by characters) stop a little short.
    static let tolerance: CGFloat = 24

    /// The most columns a display is divided into.
    static let maximumColumns = 6

    /// Where boundary `index` of `count` equal parts falls, on a whole point. Neighbouring
    /// parts share it, so they neither overlap nor leave a gap.
    static func edge(_ index: Int, of count: Int, from origin: CGFloat, length: CGFloat) -> CGFloat {
        (origin + length * CGFloat(index) / CGFloat(count)).rounded()
    }

    /// The rectangle of `span`, cut to `band`, within a display's usable `area`.
    static func frame(_ span: Span, _ band: Band = .full, in area: CGRect) -> CGRect {
        let left = edge(span.first, of: span.count, from: area.minX, length: area.width)
        let right = edge(span.last + 1, of: span.count, from: area.minX, length: area.width)
        let rows = self.rows(band, in: area)
        return CGRect(x: left, y: rows.lowerBound, width: right - left, height: rows.upperBound - rows.lowerBound)
    }

    /// The top and bottom of `band` within `area`.
    static func rows(_ band: Band, in area: CGRect) -> ClosedRange<CGFloat> {
        let middle = edge(1, of: 2, from: area.minY, length: area.height)
        switch band {
        case .full: return area.minY...area.maxY
        case .top: return area.minY...middle
        case .bottom: return middle...area.maxY
        }
    }

    /// The columns a window is closest to covering when `area` is divided into `count`.
    /// Always at least one column, and always inside the display.
    static func nearestSpan(of frame: CGRect, in area: CGRect, count: Int) -> Span {
        let cell = area.width / CGFloat(count)
        guard cell > 0 else { return .column(0, of: count) }
        var first = Int(((frame.minX - area.minX) / cell).rounded())
        var last = Int(((frame.maxX - area.minX) / cell).rounded()) - 1
        first = min(max(first, 0), count - 1)
        last = min(max(last, first), count - 1)
        return Span(first, last, of: count)
    }

    /// The left and right edges of a window that was put in columns: both have to sit on a
    /// boundary of some division into 1…6 columns. Nil for a window placed freely.
    static func alignedExtent(of frame: CGRect, in area: CGRect) -> ClosedRange<CGFloat>? {
        var boundaries: [CGFloat] = []
        for count in 1...maximumColumns {
            for index in 0...count {
                boundaries.append(edge(index, of: count, from: area.minX, length: area.width))
            }
        }
        func snapped(_ x: CGFloat) -> CGFloat? {
            guard let nearest = boundaries.min(by: { abs($0 - x) < abs($1 - x) }),
                  abs(nearest - x) <= tolerance else { return nil }
            return nearest
        }
        guard let left = snapped(frame.minX), let right = snapped(frame.maxX), right > left else { return nil }
        return left...right
    }

    /// The columns a window takes, in the fewest equal columns (1…6) that have both its
    /// edges on a boundary: a left half reads as column 1 of 2, not as columns 1–2 of 4.
    /// Nil for a window placed freely.
    static func alignedSpan(of frame: CGRect, in area: CGRect) -> Span? {
        for count in 1...maximumColumns {
            func boundary(near x: CGFloat) -> Int? {
                (0...count).first { abs(edge($0, of: count, from: area.minX, length: area.width) - x) <= tolerance }
            }
            if let first = boundary(near: frame.minX), let end = boundary(near: frame.maxX), end > first {
                return Span(first, end - 1, of: count)
            }
        }
        return nil
    }

    /// Whether a window takes the whole height, the top half or the bottom half. Nil if
    /// none of them.
    static func alignedBand(of frame: CGRect, in area: CGRect) -> Band? {
        func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) <= tolerance }
        for band in [Band.full, .top, .bottom] {
            let rows = self.rows(band, in: area)
            if near(frame.minY, rows.lowerBound), near(frame.maxY, rows.upperBound) { return band }
        }
        return nil
    }

    /// Whether a window takes the top half, the bottom half, or neither.
    static func band(of frame: CGRect, in area: CGRect) -> Band {
        func near(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) <= tolerance }
        let top = rows(.top, in: area)
        let bottom = rows(.bottom, in: area)
        if near(frame.minY, top.lowerBound), near(frame.maxY, top.upperBound) { return .top }
        if near(frame.minY, bottom.lowerBound), near(frame.maxY, bottom.upperBound) { return .bottom }
        return .full
    }

    /// The same share of `destination` that `frame` takes of `source`: what a window keeps
    /// when it moves to another display.
    static func transfer(_ frame: CGRect, from source: CGRect, to destination: CGRect) -> CGRect {
        guard source.width > 0, source.height > 0 else { return destination }
        let scaleX = destination.width / source.width
        let scaleY = destination.height / source.height
        let left = (destination.minX + (frame.minX - source.minX) * scaleX).rounded()
        let right = (destination.minX + (frame.maxX - source.minX) * scaleX).rounded()
        let top = (destination.minY + (frame.minY - source.minY) * scaleY).rounded()
        let bottom = (destination.minY + (frame.maxY - source.minY) * scaleY).rounded()
        let moved = CGRect(
            x: left, y: top,
            width: min(right - left, destination.width),
            height: min(bottom - top, destination.height))
        return kept(moved, inside: destination)
    }

    /// `frame` moved, not resized, so that it doesn't hang off `area`. A window too big
    /// for the display starts at its top left.
    static func kept(_ frame: CGRect, inside area: CGRect) -> CGRect {
        var result = frame
        if result.maxX > area.maxX { result.origin.x = area.maxX - result.width }
        if result.maxY > area.maxY { result.origin.y = area.maxY - result.height }
        if result.minX < area.minX { result.origin.x = area.minX }
        if result.minY < area.minY { result.origin.y = area.minY }
        return result
    }
}
