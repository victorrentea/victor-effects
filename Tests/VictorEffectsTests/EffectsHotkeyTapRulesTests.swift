import XCTest
@testable import VictorEffects

/// The tap itself needs Accessibility, a window server and a run loop, so the
/// rules were split out as a pure function. These are the assertions that
/// matter: a tap that swallows one key too many breaks typing system-wide, and
/// nobody notices from a unit test suite that only exercises the happy key.
final class EffectsHotkeyTapRulesTests: XCTestCase {
    private typealias Tap = EffectsHotkeyTap
    private let VK_W: CGKeyCode = 0x0D
    private let VK_RETURN: CGKeyCode = 0x24
    private let VK_KEYPAD_ENTER: CGKeyCode = 0x4C
    private let VK_A: CGKeyCode = 0x00

    func testControlWTogglesTheSelectedModeAndIsSwallowed() {
        XCTAssertEqual(Tap.decideKey(keyCode: VK_W, flags: [.maskControl], whipShowing: false),
                       .swallowToggleMode)
        // Also while the whip is up: the same key puts it away.
        XCTAssertEqual(Tap.decideKey(keyCode: VK_W, flags: [.maskControl], whipShowing: true),
                       .swallowToggleMode)
    }

    func testCommandControlWIsLeftAlone() {
        // ⌘⌃W belongs to a dictation app's paste. The `!hasCmd` clause is the
        // only reason both can live on this keyboard, so it gets its own test.
        XCTAssertEqual(Tap.decideKey(keyCode: VK_W, flags: [.maskControl, .maskCommand], whipShowing: false),
                       .pass)
    }

    func testControlShiftWPicksTheNextMode() {
        // ⌃⇧W toggled 🙏 pray for a day (2026-10-19), was nobody's for another
        // (2026-10-20, when ⌃W cycled), and steps whip → pray → snap since
        // 2026-10-21. Still swallowed: it is ours now.
        XCTAssertEqual(Tap.decideKey(keyCode: VK_W, flags: [.maskControl, .maskShift], whipShowing: false),
                       .swallowNextMode)
        XCTAssertEqual(Tap.decideKey(keyCode: VK_W, flags: [.maskControl, .maskShift], whipShowing: true),
                       .swallowNextMode)
        // …but ⌘ on top still makes it somebody else's chord.
        XCTAssertEqual(Tap.decideKey(keyCode: VK_W, flags: [.maskControl, .maskShift, .maskCommand],
                                     whipShowing: false), .pass)
    }

    func testCommandControlEffectKeysAreSwallowedHere() {
        // Moved from Victor Mac on 2026-11-25; Victor Mac's ⌘⌃ sheet still shows them.
        let expected: [CGKeyCode: String] = [12: "claude-peek", 32: "elephant", 34: "panda", 31: "opus", 33: "bear",
                                             29: "fable", 25: "bug", 28: "grilled", 26: "eye",
                                             22: "power", 23: "penguin", 27: "inarius"]
        XCTAssertEqual(Tap.desktopEffectKeys, expected)
        for (code, name) in expected {
            XCTAssertEqual(Tap.decideKey(keyCode: code, flags: [.maskCommand, .maskControl], whipShowing: false),
                           .swallowEffect(name))
            // ⌥ on top is somebody else's chord; one modifier alone is typing.
            XCTAssertEqual(Tap.decideKey(keyCode: code, flags: [.maskCommand, .maskControl, .maskAlternate],
                                         whipShowing: false), .pass)
            XCTAssertEqual(Tap.decideKey(keyCode: code, flags: [.maskControl], whipShowing: false), .pass)
            XCTAssertEqual(Tap.decideKey(keyCode: code, flags: [.maskCommand], whipShowing: false), .pass)
        }
        // Every key names a case of the engine's effect switch (read from the source,
        // like SoundEffectMapDriftTests: a renamed effect fails here, not in front of a room).
        let engine = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/VictorEffects/EffectsEngine.swift")
        let swift = (try? String(contentsOf: engine, encoding: .utf8)) ?? ""
        for name in expected.values {
            XCTAssertTrue(swift.contains("case \"\(name)\":"), "no `case \"\(name)\":` in EffectsEngine.fireEffect")
        }
        // A ⌘⌃ key with no effect behind it is not ours.
        XCTAssertEqual(Tap.decideKey(keyCode: VK_A, flags: [.maskCommand, .maskControl], whipShowing: false), .pass)
    }

    func testTheModesCycleWhipSnapPosse() {
        XCTAssertEqual(PointerMode.whip.next, .snap)
        XCTAssertEqual(PointerMode.snap.next, .posse)
        XCTAssertEqual(PointerMode.posse.next, .whip)
    }

    func testOtherModifiersOnWAreLeftAlone() {
        XCTAssertEqual(Tap.decideKey(keyCode: VK_W, flags: [.maskControl, .maskAlternate], whipShowing: false), .pass)
        XCTAssertEqual(Tap.decideKey(keyCode: VK_W, flags: [.maskCommand], whipShowing: false), .pass)
        XCTAssertEqual(Tap.decideKey(keyCode: VK_W, flags: [], whipShowing: false), .pass)
    }

    func testReturnCracksOnlyWhileTheWhipIsShowing() {
        XCTAssertEqual(Tap.decideKey(keyCode: VK_RETURN, flags: [], whipShowing: true), .crack)
        XCTAssertEqual(Tap.decideKey(keyCode: VK_KEYPAD_ENTER, flags: [], whipShowing: true), .crack)
        // With the whip hidden, Return is just Return — the tap must be inert.
        XCTAssertEqual(Tap.decideKey(keyCode: VK_RETURN, flags: [], whipShowing: false), .pass)
        XCTAssertEqual(Tap.decideKey(keyCode: VK_KEYPAD_ENTER, flags: [], whipShowing: false), .pass)
    }

    func testACrackNeverSwallows() {
        // The Return that cracks the whip is usually also the Return submitting
        // the prompt being interrupted. `.crack` means "act AND pass through";
        // only the two `.swallow…Mode` decisions eat an event.
        for showing in [true, false] {
            let d = Tap.decideKey(keyCode: VK_RETURN, flags: [], whipShowing: showing)
            XCTAssertNotEqual(d, .swallowToggleMode)
            XCTAssertNotEqual(d, .swallowNextMode)
        }
    }

    func testUnrelatedKeysPassThrough() {
        XCTAssertEqual(Tap.decideKey(keyCode: VK_A, flags: [.maskCommand], whipShowing: true), .pass)
        XCTAssertEqual(Tap.decideKey(keyCode: VK_A, flags: [.maskControl], whipShowing: true), .pass)
    }

    func testSideButtonsCrackOnlyWhileShowing() {
        XCTAssertEqual(Tap.decideMouse(button: 5, whipShowing: true), .crack)
        XCTAssertEqual(Tap.decideMouse(button: 6, whipShowing: true), .crack)
        XCTAssertEqual(Tap.decideMouse(button: 5, whipShowing: false), .pass)
        XCTAssertEqual(Tap.decideMouse(button: 6, whipShowing: false), .pass)
        // Button 4 is another app's push-to-talk; it must never be touched.
        XCTAssertEqual(Tap.decideMouse(button: 4, whipShowing: true), .pass)
        XCTAssertEqual(Tap.decideMouse(button: 2, whipShowing: true), .pass)
    }

    // MARK: - The panel modifier (right ⌘, alone)

    private static let VK_RIGHT_COMMAND: CGKeyCode = 54
    private static let VK_LEFT_COMMAND: CGKeyCode = 55
    private static let VK_RIGHT_SHIFT: CGKeyCode = 60
    private static let VK_LEFT_SHIFT: CGKeyCode = 56
    private static let VK_RIGHT_OPTION: CGKeyCode = 61

    func testRightCommandKeycodeIsNotLeftCommand() {
        // 54 vs 55 is the whole difference between "hold right ⌘ for the panel"
        // and "every ⌘C opens a grid over the screen".
        XCTAssertEqual(EffectsHotkeyTap.VK_RIGHT_COMMAND, 54)
    }

    func testRightShiftKeycodeIsNotLeftShift() {
        // 60 vs 56, the same distinction one row down: the right key is the
        // page switch, the left one is half of every ⌘⇧ shortcut.
        XCTAssertEqual(EffectsHotkeyTap.VK_RIGHT_SHIFT, 60)
    }

    func testRightCommandAloneArmsThePanel() {
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_COMMAND,
                                          flags: [.maskCommand],
                                          rightCommandHeld: false), .rightCommandDown)
    }

    func testDroppingTheFlagReleasesIt() {
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_COMMAND,
                                          flags: [],
                                          rightCommandHeld: true), .rightCommandUp)
    }

    func testRightOptionNoLongerTriggersThePanel() {
        // The trigger spent a day on 61. Holding it must now be as uneventful
        // as holding any other key — nothing armed, nothing shown — so the
        // emoji cheat-sheet layers of the 💬 app get the key back.
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_OPTION,
                                          flags: [.maskAlternate],
                                          rightCommandHeld: false), .ignore)
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_OPTION,
                                          flags: [],
                                          rightCommandHeld: false), .ignore)
    }

    func testLeftCommandIsNeverTheTrigger() {
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_LEFT_COMMAND,
                                          flags: [.maskCommand],
                                          rightCommandHeld: false), .ignore)
    }

    func testCommandWithAnotherModifierIsSomebodyElsesShortcut() {
        // ⌃⌘, ⌘⇧ and ⌘⌥ are shortcut layers other apps own. None of them may
        // raise the soundboard. (A bare `.maskShift` with no device bit is
        // ambiguous, and ambiguous reads as the left key — see below.)
        for extra: CGEventFlags in [.maskControl, .maskShift, .maskAlternate] {
            XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_COMMAND,
                                              flags: [.maskCommand, extra],
                                              rightCommandHeld: false), .ignore)
        }
    }

    func testAModifierJoiningAHeldCommandCancels() {
        // ⌘ first, left ⇧ second: the user is reaching for ⌘⇧, not the panel.
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_LEFT_SHIFT,
                                          flags: [.maskCommand, .maskShift],
                                          rightCommandHeld: true), .cancel)
    }

    func testModifierTrafficWhileNothingIsHeldIsIgnored() {
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_LEFT_SHIFT,
                                          flags: [.maskShift],
                                          rightCommandHeld: false), .ignore)
    }

    func testKeyRepeatOnTheModifierIsNotASecondPress() {
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_COMMAND,
                                          flags: [.maskCommand],
                                          rightCommandHeld: true), .ignore)
    }

    // MARK: - 🎬 Right ⇧ as the second page

    /// `.maskShift` cannot say WHICH ⇧ — only the device-dependent bits can,
    /// and the whole feature is the difference between them.
    private func flags(_ base: CGEventFlags, device: UInt64) -> CGEventFlags {
        CGEventFlags(rawValue: base.rawValue | device)
    }
    private var rightShift: UInt64 { Tap.DEVICE_RIGHT_SHIFT }
    private var leftShift: UInt64 { Tap.DEVICE_LEFT_SHIFT }

    func testRightShiftUnderAHeldCommandIsThePageSwitch() {
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_SHIFT,
                                          flags: flags([.maskCommand, .maskShift], device: rightShift),
                                          rightCommandHeld: true,
                                          rightShiftHeld: false), .rightShiftDown)
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_SHIFT,
                                          flags: [.maskCommand],
                                          rightCommandHeld: true,
                                          rightShiftHeld: true), .rightShiftUp)
    }

    func testRightShiftRepeatIsNotASecondPage() {
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_SHIFT,
                                          flags: flags([.maskCommand, .maskShift], device: rightShift),
                                          rightCommandHeld: true,
                                          rightShiftHeld: true), .ignore)
    }

    func testLeftShiftStillCancelsEvenWhereTheRightOneWouldNot() {
        // The one asymmetry worth a test of its own: 60 opens the videos, 56 is
        // half of ⌘⇧ and belongs to whoever else is listening.
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_LEFT_SHIFT,
                                          flags: flags([.maskCommand, .maskShift], device: leftShift),
                                          rightCommandHeld: true), .cancel)
        // …and a left ⇧ joining a right ⇧ that is already there cancels too:
        // the chord stopped being this feature's the moment it grew a third key.
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_SHIFT,
                                          flags: flags([.maskCommand, .maskShift],
                                                       device: leftShift | rightShift),
                                          rightCommandHeld: true,
                                          rightShiftHeld: true), .cancel)
    }

    /// **Wispr Flow's push-to-talk is right ⌘ + right ⌥**, which is why the
    /// page moved off ⌥ the same afternoon it landed there: every dictation
    /// raised a soundboard over the screen. Right ⌥ now cancels like ⌃ and the
    /// left ⇧ do, in both orders.
    func testWisprPushToTalkNeverOpensThePanel() {
        // `NX_DEVICERALTKEYMASK` — the right ⌥'s own device bit. Named here
        // and nowhere in the app, because ⌥ no longer needs telling apart:
        // either hand cancels.
        let rightOptionDevice: UInt64 = 0x00000040
        // ⌘ first, ⌥ second — the panel is cancelled, never shown.
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_OPTION,
                                          flags: flags([.maskCommand, .maskAlternate],
                                                       device: rightOptionDevice),
                                          rightCommandHeld: true), .cancel)
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_OPTION,
                                          flags: [.maskCommand, .maskAlternate],
                                          rightCommandHeld: true), .cancel)
        // …and ⌥ first, ⌘ second — nothing arms in the first place.
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_COMMAND,
                                          flags: flags([.maskCommand, .maskAlternate],
                                                       device: rightOptionDevice),
                                          rightCommandHeld: false), .ignore)
    }

    func testRightCommandArrivingSecondStillArms() {
        // Either order. ⇧ first, then ⌘ — the flags on the ⌘ event carry the
        // right-⇧ device bit, and `commandIsAlone` has to let that one through
        // while still refusing every other modifier.
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_COMMAND,
                                          flags: flags([.maskCommand, .maskShift], device: rightShift),
                                          rightCommandHeld: false), .rightCommandDown)
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_COMMAND,
                                          flags: flags([.maskCommand, .maskShift], device: leftShift),
                                          rightCommandHeld: false), .ignore)
    }

    func testAnAmbiguousShiftIsTreatedAsTheLeftOne() {
        // `.maskShift` with NEITHER device bit — a synthesised event, a
        // remapped key. The safe answer is the behaviour this feature already
        // had (⌘⇧ cancels), never a board appearing under somebody's chord.
        XCTAssertFalse(Tap.rightShiftOnly([.maskShift]))
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_COMMAND,
                                          flags: [.maskCommand, .maskShift],
                                          rightCommandHeld: false), .ignore)
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_SHIFT,
                                          flags: [.maskCommand, .maskShift],
                                          rightCommandHeld: true), .cancel)
    }

    func testControlOrOptionStillCancelEvenAlongsideTheRightShift() {
        for extra: CGEventFlags in [.maskControl, .maskAlternate] {
            XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_COMMAND,
                                              flags: flags([.maskCommand, .maskShift, extra],
                                                           device: rightShift),
                                              rightCommandHeld: false), .ignore)
        }
    }

    func testRightShiftWithoutCommandIsStillNobodysBusiness() {
        // A ⇧ held with no right ⌘ under it is just a capital letter.
        XCTAssertEqual(Tap.decideModifier(keyCode: Self.VK_RIGHT_SHIFT,
                                          flags: flags([.maskShift], device: rightShift),
                                          rightCommandHeld: false), .ignore)
    }
}
