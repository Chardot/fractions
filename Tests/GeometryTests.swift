import XCTest

final class GeometryTests: XCTestCase {
    /// A 32:9 display sitting above and to the left of the primary one, where every
    /// coordinate is negative or crosses zero.
    private let wide = CGRect(x: -1697, y: -1440, width: 5120, height: 1440)
    /// A laptop display without its menu bar and Dock: an odd height, an origin off zero.
    private let laptop = CGRect(x: 0, y: 33, width: 1728, height: 1006)

    func testColumnsTileTheDisplayExactly() {
        for area in [wide, laptop] {
            for count in 1...Geometry.maximumColumns {
                let frames = (0..<count).map { Geometry.frame(.column($0, of: count), in: area) }
                XCTAssertEqual(frames.first?.minX, area.minX)
                XCTAssertEqual(frames.last?.maxX, area.maxX)
                for (left, right) in zip(frames, frames.dropFirst()) {
                    XCTAssertEqual(left.maxX, right.minX, "\(count) columns leave a gap or overlap")
                }
                for frame in frames {
                    XCTAssertEqual(frame.minY, area.minY)
                    XCTAssertEqual(frame.height, area.height)
                    XCTAssertEqual(frame.width, area.width / CGFloat(count), accuracy: 1)
                    XCTAssertEqual(frame.minX, frame.minX.rounded())
                    XCTAssertEqual(frame.width, frame.width.rounded())
                }
            }
        }
    }

    func testFifthsOfTheWideDisplay() {
        XCTAssertEqual(Geometry.frame(.column(0, of: 5), in: wide), CGRect(x: -1697, y: -1440, width: 1024, height: 1440))
        XCTAssertEqual(Geometry.frame(.column(2, of: 5), in: wide), CGRect(x: 351, y: -1440, width: 1024, height: 1440))
        XCTAssertEqual(Geometry.frame(.column(4, of: 5), in: wide), CGRect(x: 2399, y: -1440, width: 1024, height: 1440))
    }

    func testSpansOfSeveralColumns() {
        XCTAssertEqual(Geometry.frame(Span(1, 2, of: 4), in: wide), CGRect(x: -417, y: -1440, width: 2560, height: 1440))
        XCTAssertEqual(Geometry.frame(Span(1, 3, of: 5), in: wide), CGRect(x: -673, y: -1440, width: 3072, height: 1440))
        XCTAssertEqual(Geometry.frame(.whole, in: laptop), laptop)
    }

    func testTopAndBottomMeetInTheMiddle() {
        for area in [wide, laptop, CGRect(x: 0, y: 25, width: 1440, height: 875)] {
            let top = Geometry.frame(.column(1, of: 3), .top, in: area)
            let bottom = Geometry.frame(.column(1, of: 3), .bottom, in: area)
            XCTAssertEqual(top.minY, area.minY)
            XCTAssertEqual(top.maxY, bottom.minY)
            XCTAssertEqual(bottom.maxY, area.maxY)
            XCTAssertEqual(top.minX, bottom.minX)
            XCTAssertEqual(top.width, bottom.width)
        }
    }

    func testNearestSpanReadsBackWhatWasPlaced() {
        for area in [wide, laptop] {
            for count in 2...Geometry.maximumColumns {
                for first in 0..<count {
                    for last in first..<count {
                        let span = Span(first, last, of: count)
                        let frame = Geometry.frame(span, in: area)
                        XCTAssertEqual(Geometry.nearestSpan(of: frame, in: area, count: count), span)
                        // A terminal stops a few points short of the column.
                        let short = CGRect(x: frame.minX, y: frame.minY, width: frame.width - 9, height: frame.height - 14)
                        XCTAssertEqual(Geometry.nearestSpan(of: short, in: area, count: count), span)
                    }
                }
            }
        }
    }

    func testNearestSpanOfAStrayWindowStaysOnTheDisplay() {
        let sliver = CGRect(x: -1697, y: -1000, width: 120, height: 300)
        XCTAssertEqual(Geometry.nearestSpan(of: sliver, in: wide, count: 5), .column(0, of: 5))
        let elsewhere = CGRect(x: 200, y: 100, width: 800, height: 600)
        XCTAssertEqual(Geometry.nearestSpan(of: elsewhere, in: CGRect(x: 2000, y: 0, width: 1000, height: 800), count: 4), .column(0, of: 4))
        let beyond = CGRect(x: 5000, y: 100, width: 800, height: 600)
        XCTAssertEqual(Geometry.nearestSpan(of: beyond, in: laptop, count: 4), .column(3, of: 4))
    }

    func testAlignedExtent() {
        // The left half is on a boundary whatever number of columns the display is set to.
        let leftHalf = Geometry.frame(.column(0, of: 2), in: wide)
        XCTAssertEqual(Geometry.alignedExtent(of: leftHalf, in: wide), -1697...863)
        // Two fifths, a little short on the right.
        var twoFifths = Geometry.frame(Span(1, 2, of: 5), in: wide)
        twoFifths.size.width -= 10
        XCTAssertEqual(Geometry.alignedExtent(of: twoFifths, in: wide), -673...1375)
        // A window dropped anywhere isn't in columns.
        XCTAssertNil(Geometry.alignedExtent(of: CGRect(x: -1500, y: -1300, width: 900, height: 700), in: wide))
        XCTAssertNil(Geometry.alignedExtent(of: CGRect(x: 100, y: 100, width: 700, height: 500), in: laptop))
        // The whole width is.
        XCTAssertEqual(Geometry.alignedExtent(of: laptop, in: laptop), 0...1728)
    }

    func testAlignedSpanUsesTheFewestColumns() {
        for area in [wide, laptop] {
            XCTAssertEqual(Geometry.alignedSpan(of: Geometry.frame(.column(0, of: 2), in: area), in: area), .column(0, of: 2))
            XCTAssertEqual(Geometry.alignedSpan(of: Geometry.frame(Span(2, 3, of: 4), in: area), in: area), .column(1, of: 2))
            XCTAssertEqual(Geometry.alignedSpan(of: Geometry.frame(Span(1, 2, of: 4), in: area), in: area), Span(1, 2, of: 4))
            XCTAssertEqual(Geometry.alignedSpan(of: Geometry.frame(Span(0, 3, of: 6), in: area), in: area), Span(0, 1, of: 3))
            XCTAssertEqual(Geometry.alignedSpan(of: Geometry.frame(Span(1, 2, of: 5), in: area), in: area), Span(1, 2, of: 5))
            XCTAssertEqual(Geometry.alignedSpan(of: area, in: area), .whole)
            // Every placement reads back as itself, or as the same place in fewer columns.
            for count in 1...Geometry.maximumColumns {
                for first in 0..<count {
                    for last in first..<count {
                        let frame = Geometry.frame(Span(first, last, of: count), in: area)
                        guard let read = Geometry.alignedSpan(of: frame, in: area) else {
                            XCTFail("\(first)–\(last) of \(count) doesn't read back")
                            continue
                        }
                        XCTAssertLessThanOrEqual(read.count, count)
                        XCTAssertEqual(Geometry.frame(read, in: area), frame)
                    }
                }
            }
        }
        XCTAssertNil(Geometry.alignedSpan(of: CGRect(x: -1500, y: -1300, width: 900, height: 700), in: wide))
        XCTAssertNil(Geometry.alignedSpan(of: CGRect(x: 100, y: 100, width: 700, height: 500), in: laptop))
    }

    func testAlignedBand() {
        for area in [wide, laptop] {
            XCTAssertEqual(Geometry.alignedBand(of: Geometry.frame(.column(0, of: 3), in: area), in: area), .full)
            XCTAssertEqual(Geometry.alignedBand(of: Geometry.frame(.column(0, of: 3), .top, in: area), in: area), .top)
            XCTAssertEqual(Geometry.alignedBand(of: Geometry.frame(.column(0, of: 3), .bottom, in: area), in: area), .bottom)
            XCTAssertNil(Geometry.alignedBand(of: area.insetBy(dx: 200, dy: 200), in: area))
        }
    }

    func testBand() {
        for area in [wide, laptop] {
            XCTAssertEqual(Geometry.band(of: Geometry.frame(.column(0, of: 3), .top, in: area), in: area), .top)
            XCTAssertEqual(Geometry.band(of: Geometry.frame(.column(2, of: 3), .bottom, in: area), in: area), .bottom)
            XCTAssertEqual(Geometry.band(of: Geometry.frame(.column(1, of: 3), in: area), in: area), .full)
            XCTAssertEqual(Geometry.band(of: area.insetBy(dx: 200, dy: 200), in: area), .full)
        }
    }

    func testTransferKeepsTheShare() {
        let column = Geometry.frame(.column(1, of: 4), in: wide)
        XCTAssertEqual(Geometry.transfer(column, from: wide, to: laptop), Geometry.frame(.column(1, of: 4), in: laptop))
        let corner = Geometry.frame(.column(1, of: 2), .bottom, in: laptop)
        XCTAssertEqual(Geometry.transfer(corner, from: laptop, to: wide), Geometry.frame(.column(1, of: 2), .bottom, in: wide))
        // A window hanging off its display lands whole on the other one.
        let hanging = CGRect(x: 1500, y: 800, width: 600, height: 500)
        let moved = Geometry.transfer(hanging, from: laptop, to: wide)
        XCTAssertTrue(wide.contains(moved), "\(moved)")
    }

    func testKeptInside() {
        let wideWindow = CGRect(x: 1400, y: 500, width: 500, height: 700)
        XCTAssertEqual(Geometry.kept(wideWindow, inside: laptop), CGRect(x: 1228, y: 339, width: 500, height: 700))
        let inside = CGRect(x: 100, y: 100, width: 500, height: 700)
        XCTAssertEqual(Geometry.kept(inside, inside: laptop), inside)
        let tooBig = CGRect(x: 300, y: 300, width: 2000, height: 1200)
        XCTAssertEqual(Geometry.kept(tooBig, inside: laptop).origin, laptop.origin)
    }
}
