import XCTest
@testable import VictorEffects

/// 🤠 The posse (2026-12-01): one man per click up to seven, each crack once
/// per lash, everyone at once when full.
final class PosseCrewTests: XCTestCase {
    let bounds = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let target = CGPoint(x: 756, y: 491)

    func testOneManPerClickUpToSeven() {
        var crew = PosseCrew()
        for i in 1...PosseCrew.maxMen {
            XCTAssertNotNil(crew.summon(nowMs: 0, target: target, bounds: bounds))
            XCTAssertEqual(crew.men.count, i)
        }
        XCTAssertNil(crew.summon(nowMs: 0, target: target, bounds: bounds), "the eighth click is a strike, not a man")
        XCTAssertEqual(crew.men.count, 7)
        XCTAssertEqual(Set(crew.men.map(\.hat)).count, 7, "every man his own hat")
        XCTAssertEqual(crew.men.first?.hat, .fedora)
    }

    func testTheyWalkOnScreenAndCrackOncePerLash() {
        var crew = PosseCrew()
        _ = crew.summon(nowMs: 0, target: target, bounds: bounds)
        XCTAssertFalse(bounds.contains(crew.men[0].pos), "he walks in from off-screen")
        var cracks = 0, t = 0.0
        while t < 6000 {
            t += 1000.0 / 60
            cracks += crew.step(nowMs: t, dtMs: 1000.0 / 60, target: target, bounds: bounds)
        }
        XCTAssertNotNil(crew.men[0].arrivedMs)
        XCTAssertTrue(bounds.contains(crew.men[0].pos))
        let lashing = 6000 - crew.men[0].arrivedMs!
        let expected = Int((lashing / crew.men[0].periodMs - PosseCrew.crackAt).rounded(.down)) + 1
        XCTAssertEqual(cracks, expected)
    }

    func testStrikeAllCracksEveryoneNow() {
        var crew = PosseCrew()
        for _ in 0..<3 { _ = crew.summon(nowMs: 0, target: target, bounds: bounds) }
        var t = 0.0
        for _ in 0..<240 { t += 1000.0 / 60; _ = crew.step(nowMs: t, dtMs: 1000.0 / 60, target: target, bounds: bounds) }
        crew.strikeAll(nowMs: t)
        var cracks = 0
        for _ in 0..<4 { t += 1000.0 / 60; cracks += crew.step(nowMs: t, dtMs: 1000.0 / 60, target: target, bounds: bounds) }
        XCTAssertEqual(cracks, 3)
    }

    func testStationsStayOnScreen() {
        let corner = CGPoint(x: 5, y: 5)
        for a in PosseCrew.slotAngles {
            let s = PosseCrew.station(target: corner, angle: a, radius: 330, bounds: bounds)
            XCTAssertTrue(bounds.contains(s))
        }
    }
}
