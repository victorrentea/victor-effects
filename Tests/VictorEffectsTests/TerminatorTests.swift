import XCTest
@testable import VictorEffects

/// 🤖 55b: the video ends with the clip, rises from nothing, is whole before the end.
final class TerminatorTests: XCTestCase {
    func testTheVideoStartsLateSoItEndsWithTheClip() {
        let r = Terminator.run(clip: 30, video: 21.46)
        XCTAssertEqual(r.videoStart, 8.54, accuracy: 1e-9)
        XCTAssertEqual(r.life, 30)
    }

    func testItIsInvisibleUntilTheVideoStartsAndWholeEightSecondsBeforeTheEnd() {
        let k = Terminator.run(clip: 30, video: 21.46).keyTimes
        XCTAssertEqual(k.count, 5)
        XCTAssertEqual(k[0], 0)
        XCTAssertEqual(k[1] * 30, 8.54, accuracy: 1e-9)
        XCTAssertEqual(k[2] * 30, 22, accuracy: 1e-9)
        XCTAssertEqual(k[3] * 30, 30 - Terminator.fadeOut, accuracy: 1e-9)
        XCTAssertEqual(k[4], 1)
    }

    func testKeyTimesStayInOrderForAClipShorterThanTheVideo() {
        let r = Terminator.run(clip: 5, video: 21.46)
        XCTAssertEqual(r.videoStart, 0)
        XCTAssertEqual(r.keyTimes, r.keyTimes.sorted())
        XCTAssertEqual(r.keyTimes.last, 1)
    }

    func testUnreadableFilesFallBackToTheKnownLengths() {
        let r = Terminator.run(clip: nil, video: 0)
        XCTAssertEqual(r.life, Terminator.fallbackClip)
        XCTAssertEqual(r.videoStart, Terminator.fallbackClip - Terminator.fallbackVideo, accuracy: 1e-9)
    }

    func testTheVideoFillsTheScreenCentred() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let f = Terminator.frame(in: screen, video: CGSize(width: 1920, height: 800))
        XCTAssertEqual(f.height, 982, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(f.width, 1512)
        XCTAssertEqual(f.midX, screen.midX, accuracy: 0.01)
        XCTAssertEqual(Terminator.frame(in: screen, video: .zero), .zero)
    }

    func testThePressFiresItAndTheStopTakesItDown() {
        XCTAssertEqual(SoundEffectMap.onPress[Terminator.sound], Terminator.effectName)
        XCTAssertEqual(SoundEffectMap.onStop[Terminator.sound], "\(Terminator.effectName)/stop")
    }
}
