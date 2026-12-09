import XCTest
@testable import VictorEffects

final class CantTouchThisTests: XCTestCase {
    typealias S = CantTouchThisSession

    /// Lit through each of the three "Can't touch this", whatever the beat does.
    func testTheHandIsLitWhileHammerSingsTheLine() {
        for w in S.phraseWindows {
            for f in stride(from: 0.0, through: 1.0, by: 0.05) {
                let t = w.lowerBound + f * (w.upperBound - w.lowerBound)
                XCTAssertTrue(S.isLit(at: t), "dark at \(t) s, inside \(w)")
            }
        }
    }

    /// The windows really cover the words the captions time.
    func testThePhraseWindowsCoverTheTimedWords() {
        let words: [(Double, Double)] = [(0.06, 0.47), (3.71, 4.17), (7.33, 7.78)]
        for (w, (first, last)) in zip(S.phraseWindows, words) {
            XCTAssertLessThanOrEqual(w.lowerBound, first)
            XCTAssertGreaterThan(w.upperBound, last)
        }
    }

    /// Between the phrases it blinks on the heavy beats: lit on the odd beats
    /// (0.81, 1.71 … s), dark on the light ones in between.
    func testBetweenThePhrasesItBlinksOnTheHeavyBeats() {
        let p = S.beatPeriod
        for k in 0..<6 {
            let beatStart = S.heavyFirstBeat + Double(k) * p
            let t = beatStart + p / 2
            XCTAssertTrue(S.phraseWindows.allSatisfy { !$0.contains(t) }, "pick a beat clear of a phrase")
            XCTAssertEqual(S.isLit(at: t), k % 2 == 0, "beat \(k) at \(t) s")
        }
    }

    /// The schedule starts at 0, strictly increases, alternates, and its last
    /// run ends inside the clip.
    func testTheScheduleIsAStrictAlternation() {
        let schedule = S.litSchedule(duration: 8.9)
        XCTAssertEqual(schedule.first?.start, 0)
        XCTAssertEqual(schedule.first?.lit, true, "the opening phrase")
        for (a, b) in zip(schedule, schedule.dropFirst()) {
            XCTAssertLessThan(a.start, b.start)
            XCTAssertNotEqual(a.lit, b.lit)
        }
        XCTAssertLessThan(schedule.last!.start, 8.9)
    }

    /// One discrete keyframe animation over the whole clip, one more key time
    /// than values, anchored to the absolute begin time.
    func testTheBlinkIsOneDiscreteAnimationOverTheClip() {
        let blink = S.beatAnimation(beginTime: 42, duration: 8.9)
        XCTAssertEqual(blink.calculationMode, .discrete)
        XCTAssertEqual(blink.keyTimes?.count, (blink.values?.count ?? 0) + 1)
        XCTAssertEqual(blink.keyTimes?.first?.doubleValue, 0)
        XCTAssertEqual(blink.keyTimes?.last?.doubleValue, 1)
        XCTAssertEqual(blink.duration, 8.9, accuracy: 1e-9)
        XCTAssertEqual(blink.beginTime, 42)
        XCTAssertEqual(blink.repeatCount, 0)
        XCTAssertEqual(Set((blink.values as? [Float]) ?? []), [1, S.darkOpacity])
    }

    /// The wheel's range: never below the drawn size, never above 3×.
    func testTheWheelStaysBetweenTheDrawnSizeAndThreeTimes() {
        XCTAssertEqual(S.clampScale(0.2), 1)
        XCTAssertEqual(S.clampScale(1.7), 1.7)
        XCTAssertEqual(S.clampScale(9), 3)
        XCTAssertEqual(S.minScale, 1)
        XCTAssertEqual(S.maxScale, 3)
        // ~12 notches cross the range: a sweep of the wheel, not a marathon.
        let notches = log(Double(S.maxScale)) / log(Double(S.scaleStep))
        XCTAssertLessThan(notches, 15)
        XCTAssertGreaterThan(notches, 8)
    }

    /// 133 BPM is the song; a grid far off it means someone typed a wrong number.
    func testTheGridIsHammersTempo() {
        XCTAssertEqual(60 / S.beatPeriod, 133, accuracy: 1)
    }

    func testTheStopHandShipsWithTheApp() {
        XCTAssertNotNil(EffectsResources.url("stop-hand", "png"))
    }

    func testTile35FiresItAndItsStopPutsItAway() {
        XCTAssertEqual(SoundEffectMap.onPress["35_cant_touch_this.mp3"], "cant-touch-this")
        XCTAssertEqual(SoundEffectMap.onStop["35_cant_touch_this.mp3"], "cant-touch-this/stop")
    }
}
