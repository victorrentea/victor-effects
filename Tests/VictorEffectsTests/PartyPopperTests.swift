import XCTest
@testable import VictorEffects

/// 🎉 The party popper's geometry: it fires INTO the screen from whichever edge
/// it was held at, and every piece comes back down (the self-termination rule —
/// a piece that never lands would hold its shot's layer up for `maxLife`).
final class PartyPopperTests: XCTestCase {

    let screen = CGRect(x: 0, y: 0, width: 1512, height: 945)

    func testEveryShotAimsIntoTheScreen() {
        for _ in 0..<500 {
            let shot = PartyPopper.Shot.random()
            let o = shot.origin(in: screen)
            XCTAssertEqual(o.x, shot.side == .left ? 0 : screen.width)
            XCTAssertGreaterThanOrEqual(cos(shot.angle) * (shot.side == .left ? 1 : -1), 0,
                                        "a \(shot.side) popper must point inward")
            XCTAssertGreaterThan(sin(shot.angle), 0, "and upward")
        }
    }

    func testAPieceRisesStallsAndFallsAtItsTerminalSpeed() {
        let p0 = CGPoint(x: 0, y: 0)
        let v0 = CGVector(dx: 1500, dy: 1500)
        let k: CGFloat = 2.2, vt: CGFloat = 200
        let early = PartyPopper.position(at: 0.3, from: p0, v0: v0, k: k, vt: vt)
        XCTAssertGreaterThan(early.x, 0); XCTAssertGreaterThan(early.y, 0)
        // Drag: the horizontal run is bounded by v0/k, however long it flies.
        let late = PartyPopper.position(at: 6, from: p0, v0: v0, k: k, vt: vt)
        XCTAssertLessThan(late.x, v0.dx / k + 1)
        // Late in the flight it falls at ~vt, not faster and faster like a stone.
        let a = PartyPopper.position(at: 4, from: p0, v0: v0, k: k, vt: vt)
        let b = PartyPopper.position(at: 5, from: p0, v0: v0, k: k, vt: vt)
        XCTAssertEqual(a.y - b.y, vt, accuracy: vt * 0.05)
    }

    func testEveryPieceLandsBeforeMaxLife() {
        // The slowest-falling piece, thrown as high as the ceiling lets it,
        // still lands in time.
        let k = PartyPopper.drag.lowerBound
        let vy = screen.height * PartyPopper.ceiling * k
        let life = PartyPopper.lifetime(from: CGPoint(x: 0, y: 0), v0: CGVector(dx: 300, dy: vy),
                                        k: k, vt: PartyPopper.terminalFall.lowerBound, floor: -30)
        XCTAssertLessThan(life, PartyPopper.maxLife)
    }
}

/// 🎉 Hammered presses queue up and go off spaced, never on top of each other.
final class PopperPacerTests: XCTestCase {
    func testAnIdlePopperFiresAtOnce() {
        var p = PopperPacer()
        XCTAssertEqual(p.slot(at: 100, jitter: 0.1), 0)
    }

    func testTapsPileUpAtLeastMinGapApart() {
        var p = PopperPacer()
        var slots: [TimeInterval] = []
        for i in 0..<5 { if let d = p.slot(at: 100 + Double(i) * 0.02) { slots.append(100 + Double(i) * 0.02 + d) } }
        XCTAssertEqual(slots.count, 5, "five quick taps are five shots")
        for (a, b) in zip(slots, slots.dropFirst()) {
            XCTAssertGreaterThanOrEqual(b - a, PopperPacer.minGap - 0.000_1)
            XCTAssertLessThanOrEqual(b - a, PopperPacer.minGap + PopperPacer.jitter.upperBound + 0.000_1)
        }
    }

    func testAFullQueueDropsThePress() {
        var p = PopperPacer()
        var fired = 0
        for _ in 0..<30 where p.slot(at: 100) != nil { fired += 1 }
        XCTAssertLessThan(fired, 30)
        XCTAssertGreaterThanOrEqual(fired, PopperPacer.maxQueued)
    }
}
