import XCTest
import Foundation
@testable import WalkCore

final class WalkTests: XCTestCase {
    private let zero = Date(timeIntervalSince1970: 1_700_000_000)
    private func point(_ east: Double, _ north: Double, _ seconds: Double, gap: Bool = false) -> Fix {
        Fix(north / 111_195, east / 111_195, at: zero.addingTimeInterval(seconds), breakBefore: gap)
    }
    private func straight() -> Walk {
        var w = Walk(started: zero)
        w.fixes = [point(0,0,0), point(50,0,30), point(100,0,60)]
        w.arrived = true
        return w
    }

    func testHaversineAndDistanceAcrossDateLine() {
        XCTAssertEqual(straight().distance, 100, accuracy: 0.1)
        let a = Fix(0, 179.999, at: zero)
        let b = Fix(0, -179.999, at: zero)
        XCTAssertEqual(a.distance(to: b), 222.39, accuracy: 0.1)
        XCTAssertEqual(b.offset(from: a).x, 222.39, accuracy: 0.1)
        XCTAssertEqual(a.distance(to: a), 0)
    }

    func testDrawingIsTranslatedAndScaledButNotRotated() throws {
        var w = straight()
        w.drawing = [Dot(0.2,0.3), Dot(0.28,0.3), Dot(0.6,0.3)]
        let exact = Comparison(w)
        XCTAssertEqual(try XCTUnwrap(exact.average), 0, accuracy: 0.001)
        XCTAssertEqual(exact.errors.count, 3)
        XCTAssertTrue(exact.candidates.isEmpty)
        w.drawing = [Dot(0.5,0.5), Dot(0.5,0)]
        let off = Comparison(w)
        XCTAssertEqual(try XCTUnwrap(off.average), 70.71, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(off.errors.last), 141.42, accuracy: 0.1)
        XCTAssertEqual(off.candidates, [2])
    }

    func testLostPointThresholdAndMerging() {
        XCTAssertEqual(Comparison.lostPoints(errors: [0,39,3,81,6,56,8],
                                             lengths: [0,20,40,70,90,170,200]), [3,5])
        XCTAssertEqual(Comparison.lostPoints(errors: [0,34,20], lengths: [0,50,100]), [])
        XCTAssertEqual(Comparison.lostPoints(errors: [0,35,20], lengths: [0,50,100]), [1])
        XCTAssertTrue(Comparison.lostPoints(errors: [0,50,0], lengths: [0,500,1000]).isEmpty)
        XCTAssertTrue(Comparison.lostPoints(errors: [0,60], lengths: []).isEmpty)
    }

    func testNoGuessForDegenerateOrEmptyLines() {
        var w = straight()
        XCTAssertNil(Comparison(w).average)
        w.drawing = [Dot(0.1,0.1), Dot(0.1,0.1)]
        XCTAssertNil(Comparison(w).average)
        XCTAssertEqual(w.direction, 2)
        w.fixes.append(point(3,0,90))
        XCTAssertNil(w.direction)
        XCTAssertNil(Comparison(Walk()).average)
    }

    func testAccuracyJumpsAndGaps() {
        var w = Walk(started: zero)
        func add(_ east: Double, _ sec: Double, _ accuracy: Double = 8) {
            w.accept(lat: 0, lon: east / 111_195, time: zero.addingTimeInterval(sec), accuracy: accuracy)
        }
        add(1,-1)
        add(1,0,100)
        add(0,0)
        add(1,1)
        add(500,2)
        add(20,20)
        add(25,15)
        add(400,200)
        XCTAssertEqual(w.fixes.count, 3)
        XCTAssertEqual(w.segments.map(\.count), [2,1])
        XCTAssertEqual(w.distance, 20, accuracy: 0.1)
        w.drawing = [Dot(0,0),Dot(1,0)]
        XCTAssertNil(Comparison(w).average)
        XCTAssertTrue(Comparison(w).candidates.isEmpty)
    }

    func testDemoAndUndoOnlyLastPin() {
        var w = Walk(card: 29, demo: true, started: zero)
        w.advance(to: 16)
        w.mark(15)
        w.mark(15)
        w.mark(-1)
        w.mark(16)
        w.advance(to: 1000)
        w.mark(40)
        w.undoMark()
        XCTAssertEqual(w.marks, [15])
        XCTAssertEqual(w.fixes.count, 61)
        XCTAssertEqual(w.elapsed, 1200)
        XCTAssertGreaterThan(w.distance, 1400)
        XCTAssertEqual(w.direction, 1)
        XCTAssertTrue(w.isValid)
        XCTAssertFalse(w.redacted().isEmpty)
        XCTAssertFalse(Archive(walks: [w]).earned.contains(true))
    }

    func testShareNeverReconnectsReentryOrCrossingChords() {
        var w = Walk(started: zero)
        let xs: [Double] = [0,250,310,50,300,380,-310,-410,1000,1250]
        w.fixes = xs.enumerated().map { point($0.element, 0, Double($0.offset)) }
        let runs = w.redacted()
        XCTAssertEqual(runs.map(\.count), [2,2,2])
        for pt in runs.flatMap({ $0 }) {
            XCTAssertGreaterThan(pt.length, 200)
            XCTAssertGreaterThan(pt.minus(Dot(1250,0)).length, 200)
        }
        XCTAssertTrue(straight().redacted().isEmpty)
    }

    func testBackupRoundTripAndRejectInvalidImports() throws {
        var w = straight()
        w.mark(1)
        w.guess = 2
        w.drawing = [Dot(0,0),Dot(0.9,0.1)]
        let book = Archive(walks: [w], selected: 28)
        XCTAssertEqual(try Archive.restore(book.encoded()), book)
        XCTAssertEqual(book.earned, [true,true,true,true,false,false])
        XCTAssertThrowsError(try Archive.restore(Data("{}".utf8)))
        XCTAssertThrowsError(try Archive.restore(Archive(walks: [w,w]).encoded()))
        XCTAssertThrowsError(try Archive.restore(Archive(selected: 30).encoded()))
        w.marks = [99]
        XCTAssertThrowsError(try Archive.restore(Archive(walks: [w]).encoded()))
        w.marks = []
        w.fixes[0] = Fix(94, 0, at: zero)
        XCTAssertThrowsError(try Archive.restore(Archive(walks: [w]).encoded()))
    }

    func testFullLengthWalkAndPeerPointCount() throws {
        for count in [159, 3601] {
            var w = Walk(started: zero)
            w.fixes = (0..<count).map { point(Double($0) * 2, 0, Double($0)) }
            w.arrived = true
            w.drawing = [Dot(0,0), Dot(1,0)]
            if count == 3601 {
                for i in 1...12 { w.mark(i * 300) }
                XCTAssertEqual(w.marks.count, 12)
                XCTAssertGreaterThan(w.distance, 2150)
            }
            let checked = try Archive.restore(Archive(walks: [w]).encoded())
            let comparison = Comparison(try XCTUnwrap(checked.walks.first))
            XCTAssertEqual(comparison.errors.count, count)
            XCTAssertEqual(try XCTUnwrap(comparison.average), 0, accuracy: 0.001)
        }
    }
}
