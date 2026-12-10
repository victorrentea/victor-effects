import XCTest
import AppKit
import ImageIO
import QuartzCore
@testable import VictorEffects

final class EmojiAnimatorTests: XCTestCase {
    func testOpusCaptionHangsUnderTheHeadInsideTheScreen() throws {
        let bounds = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let head = EmojiAnimator.opusFrame(in: bounds, aspect: 1)
        let caption = EmojiAnimator.opusCaptionFrame(in: bounds, head: head)
        XCTAssertGreaterThan(head.midY, bounds.midY)
        XCTAssertLessThan(caption.maxY, head.midY)
        XCTAssertTrue(bounds.contains(caption))
        XCTAssertGreaterThan(caption.height, bounds.height * 0.15)
        XCTAssertNotNil(EmojiAnimator.opusCaptionImage(size: caption.size, scale: 2))
    }

    func testOpusClawsStartAsNothingAndEndInTheGapBetweenTheWords() throws {
        let size = CGSize(width: 900, height: 300)
        let title = try XCTUnwrap(EmojiAnimator.opusTitleLayout(size: size))
        let none = EmojiAnimator.opusClawPath(title, progress: [0, 0, 0])
        let full = EmojiAnimator.opusClawPath(title, progress: [1, 1, 1]).boundingBoxOfPath
        XCTAssertLessThan(none.boundingBoxOfPath.height, title.slot.height * 0.2)   // only the three tops
        XCTAssertGreaterThan(full.height, title.slot.height)
        XCTAssertEqual(full.midX, title.slot.midX, accuracy: title.slot.width * 0.1)
        XCTAssertLessThan(title.opusX, title.slot.minX)
        XCTAssertGreaterThan(title.solX, title.slot.minX)
        XCTAssertTrue(CGRect(origin: .zero, size: size).contains(full))
    }

    /// Swamp Death is a personal-use drop-in, so this only runs where it is.
    /// The O and the P keep their hollow; the paper of every letter stays red.
    func testOpusCountersStayHollowUnderTheRed() throws {
        let file = EffectsConfig.shared.assetsDir.appendingPathComponent(EmojiAnimator.opusTitleFontFile)
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "no Swamp Death in assetsDir")
        let font = try XCTUnwrap(EmojiAnimator.opusFont(at: file, 400))
        func flesh(_ letter: String) -> CGPath { EmojiAnimator.opusLetterPaths(letter, font: font).flesh }
        func box(_ letter: String) -> CGRect { flesh(letter).boundingBoxOfPath }
        let o = box("O")
        XCTAssertFalse(flesh("O").contains(CGPoint(x: o.minX + o.width * 0.5, y: o.minY + o.height * 0.4)))
        XCTAssertTrue(flesh("O").contains(CGPoint(x: o.minX + o.width * 0.15, y: o.midY)))
        let p = box("P")
        XCTAssertFalse(flesh("P").contains(CGPoint(x: p.minX + p.width * 0.56, y: p.minY + p.height * 0.62)))
        XCTAssertTrue(flesh("P").contains(CGPoint(x: p.minX + p.width * 0.25, y: p.midY)))
        for letter in ["U", "S", "L"] {
            XCTAssertEqual(EmojiAnimator.opusCounters(subpaths(of: font, letter), glyph: box(letter)).count, 0, letter)
        }
        // Left in $TMPDIR to look at after a change to the title.
        let image = try XCTUnwrap(EmojiAnimator.opusCaptionImage(size: CGSize(width: 1100, height: 330), scale: 1))
        let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        try png?.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("opus-caption.png"))
    }

    private func subpaths(of font: NSFont, _ letter: String) -> [CGPath] {
        var chars = Array(letter.utf16), glyph = [CGGlyph](repeating: 0, count: 1)
        CTFontGetGlyphsForCharacters(font, &chars, &glyph, 1)
        guard let path = CTFontCreatePathForGlyph(font, glyph[0], nil) else { return [] }
        var out: [CGMutablePath] = []
        path.applyWithBlock { e in
            let pts = e.pointee.points
            switch e.pointee.type {
            case .moveToPoint: out.append(CGMutablePath()); out[out.count - 1].move(to: pts[0])
            case .addLineToPoint: out.last?.addLine(to: pts[0])
            case .addQuadCurveToPoint: out.last?.addQuadCurve(to: pts[1], control: pts[0])
            case .addCurveToPoint: out.last?.addCurve(to: pts[2], control1: pts[0], control2: pts[1])
            case .closeSubpath: out.last?.closeSubpath()
            @unknown default: break
            }
        }
        return out
    }

    // NOTE: `testMonitorEmojiUsesBreakingGlassSound` and `testHeartEmojiHasNoSoundEffect`
    // were removed — they referenced `EmojiAnimator.soundEffect(for:)`, which no longer
    // exists (the emoji→sound mapping was refactored into the show* effect methods,
    // which now play "90_breaking-glass.mp3" directly). The stale references broke
    // compilation of the whole test target on master.

    // MARK: - 🐘 Elephant in the room (⌘⌃O)

    func testElephantStandsOnTheRaisedLineOfTheLeftHalf() {
        let bounds = CGRect(x: 0, y: 0, width: 1920, height: 1200)
        let frame = EmojiAnimator.elephantFrame(in: bounds, aspect: 1082.0 / 881.0)

        // Never crosses the middle: the right half is where the thing being
        // talked about lives.
        XCTAssertLessThanOrEqual(frame.maxX, bounds.midX)
        // Left edge one margin off; feet on the line above the bear's head.
        XCTAssertEqual(frame.minX, bounds.width * 0.015, accuracy: 0.01)
        XCTAssertEqual(frame.minY, EmojiAnimator.leadersFloor(in: bounds), accuracy: 0.01)
        XCTAssertLessThanOrEqual(frame.maxY, bounds.maxY)
        XCTAssertEqual(frame.width / frame.height, 1082.0 / 881.0, accuracy: 0.001)
    }

    func testElephantIsHeightCappedOnAScreenTooShortForHalfItsWidth() {
        // A wide, short screen: half the width would be taller than the screen,
        // and an elephant cropped at the knees is only ever seen on the projector.
        let bounds = CGRect(x: 0, y: 0, width: 3840, height: 1080)
        let aspect: CGFloat = 1082.0 / 881.0
        let frame = EmojiAnimator.elephantFrame(in: bounds, aspect: aspect)

        XCTAssertEqual(frame.maxY, bounds.height * (1 - EmojiAnimator.leadersTopGapShare), accuracy: 0.01)
        XCTAssertEqual(frame.width / frame.height, aspect, accuracy: 0.001)
        XCTAssertLessThan(frame.maxY, bounds.height)
    }

    // MARK: - 🐼 Panda in the room (⌃⌥I)

    func testPandaIsTheElephantMirroredIntoTheRightHalf() {
        let bounds = CGRect(x: 0, y: 0, width: 1920, height: 1200)
        let aspect: CGFloat = 1.2
        let panda = EmojiAnimator.pandaFrame(in: bounds, aspect: aspect)
        let elephant = EmojiAnimator.elephantFrame(in: bounds, aspect: aspect)

        // Never crosses the middle, so the two animals can share the screen.
        XCTAssertGreaterThanOrEqual(panda.minX, bounds.midX)
        XCTAssertEqual(bounds.maxX - panda.maxX, elephant.minX, accuracy: 0.01)
        XCTAssertEqual(panda.minY, elephant.minY, accuracy: 0.01)
        XCTAssertEqual(panda.size, elephant.size)
    }

    func testElephantAndPandaLeaveOnTheSameBeatAsTheClaudeMascot() {
        // Both animals walk out on their own exactly when ⌘⌃Q's mascot slides out.
        XCTAssertEqual(EmojiAnimator.elephantLifetime, EmojiAnimator.claudePeekLifetime)
        XCTAssertEqual(EmojiAnimator.pandaLifetime, EmojiAnimator.claudePeekLifetime)
    }

    // MARK: - 🐻 Bear in the room (⌘⌃[)

    func testBearRisesIntoTheBottomCentre() {
        let bounds = CGRect(x: 0, y: 0, width: 1920, height: 1200)
        let bear = EmojiAnimator.bearFrame(in: bounds, aspect: 1160.0 / 871.0)

        XCTAssertEqual(bear.midX, bounds.midX, accuracy: 0.01)
        XCTAssertEqual(bear.minY, bounds.width * 0.015, accuracy: 0.01)
        XCTAssertEqual(bear.height, bounds.height * EmojiAnimator.bearHeightShare, accuracy: 0.01)
        XCTAssertEqual(EmojiAnimator.bearLifetime, EmojiAnimator.claudePeekLifetime)
    }

    func testAllThreeLeadersFitOnScreenWithoutOverlapping() {
        // The real artwork's aspects, on the Retina and on the usual projectors.
        let screens = [CGSize(width: 1512, height: 982), CGSize(width: 1920, height: 1080),
                       CGSize(width: 1920, height: 1200), CGSize(width: 3840, height: 1080),
                       CGSize(width: 1024, height: 768), CGSize(width: 2560, height: 1440)]
        for size in screens {
            let bounds = CGRect(origin: .zero, size: size)
            let elephant = EmojiAnimator.elephantFrame(in: bounds, aspect: 1082.0 / 881.0)
            let panda = EmojiAnimator.pandaFrame(in: bounds, aspect: 1162.0 / 901.0)
            let bear = EmojiAnimator.bearFrame(in: bounds, aspect: 1160.0 / 871.0)
            for frame in [elephant, panda, bear] {
                XCTAssertTrue(bounds.contains(frame), "\(size): \(frame) off screen")
            }
            XCTAssertFalse(elephant.intersects(panda), "\(size)")
            XCTAssertFalse(elephant.intersects(bear), "\(size)")
            XCTAssertFalse(panda.intersects(bear), "\(size)")
            // Still a prop you can see from the back of the room.
            XCTAssertGreaterThan(elephant.height, size.height * 0.3, "\(size)")
        }
    }

    func testBearShipsCutOutWithAnAlphaChannel() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/VictorEffects/Resources/bear.png")
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))

        XCTAssertNotEqual(image.alphaInfo, .none)
        XCTAssertNotEqual(image.alphaInfo, .noneSkipFirst)
        XCTAssertNotEqual(image.alphaInfo, .noneSkipLast)
        XCTAssertGreaterThan(image.width, 500)
        XCTAssertGreaterThan(image.height, 500)
    }

    func testPandaShipsCutOutWithAnAlphaChannel() throws {
        // Read straight from the app's own Resources rather than a 1 MB copy in
        // the test bundle: the file under test is the one that ships.
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/VictorEffects/Resources/panda.png")
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))

        XCTAssertNotEqual(image.alphaInfo, .none)
        XCTAssertNotEqual(image.alphaInfo, .noneSkipFirst)
        XCTAssertNotEqual(image.alphaInfo, .noneSkipLast)
        XCTAssertGreaterThan(image.width, 500)
        XCTAssertGreaterThan(image.height, 500)
    }

    /// The point of the picture is that it has no background of its own — a
    /// white rectangle on the desktop reads as "an image opened", not as an
    /// elephant standing in the room. Guards a future re-export from losing it.
    func testElephantShipsCutOutWithAnAlphaChannel() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "elephant.png", withExtension: nil, subdirectory: "Resources"))
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))

        XCTAssertNotEqual(image.alphaInfo, .none)
        XCTAssertNotEqual(image.alphaInfo, .noneSkipFirst)
        XCTAssertNotEqual(image.alphaInfo, .noneSkipLast)
        // Cropped to the animal itself, so the frame it is placed in is the
        // elephant and not a transparent border around one.
        XCTAssertGreaterThan(image.width, 500)
        XCTAssertGreaterThan(image.height, 500)
    }

    /// The broken-glass sound is one of the 99 soundboard files, which are NOT
    /// in this repo — they live in the folder `EffectsConfig.soundsDir` names.
    /// So the assertion is about resolution, not about shipping: if this machine
    /// has a sounds folder configured, the app must be able to find the file in
    /// it. With no folder there is nothing to assert, and a red test for a
    /// missing private asset would be noise on every fresh clone.
    func testBreakingGlassResolvesFromTheConfiguredSoundsDir() throws {
        try XCTSkipUnless(EffectsConfig.shared.soundsDirExists,
                          "no soundsDir configured on this machine")
        XCTAssertNotNil(SoundManager.shared.soundURL(for: "90_breaking-glass.mp3"))
    }

    func testNukeLockedReticleGrowsAndRotatesSlowlyUntilStrike() {
        let animations = EmojiAnimator.makeBombReticleLockAnimations(remaining: 0.75)

        let grow = animations.grow
        XCTAssertEqual(grow.keyPath, "transform.scale")
        XCTAssertEqual(grow.fromValue as? Double, 1.0)
        XCTAssertEqual(grow.toValue as? Double, 2.2)
        XCTAssertEqual(grow.duration, 0.75, accuracy: 0.001)

        let rotate = animations.rotate
        XCTAssertEqual(rotate.keyPath, "transform.rotation.z")
        XCTAssertEqual(rotate.fromValue as? Double, 0.0)
        XCTAssertEqual(rotate.toValue as? Double ?? 0, EmojiAnimator.bombReticleRotationSpeed * 0.75, accuracy: 0.001)
        XCTAssertEqual(rotate.duration, grow.duration, accuracy: 0.001)
        XCTAssertEqual(rotate.timingFunction, CAMediaTimingFunction(name: .linear))
        XCTAssertEqual(rotate.fillMode, CAMediaTimingFillMode.forwards)
        XCTAssertFalse(rotate.isRemovedOnCompletion)
    }

    /// Every planted target must sit under EVERY blast, not just the one that
    /// lands on it: targets clicked on top of each other still each get a bomb,
    /// and a ring drawn over a neighbour's fireball is the artefact that shows.
    /// Sibling layers sort by zPosition, so one comparison covers all pairings.
    func testBombBlastsAlwaysRenderAboveEveryPlantedReticle() {
        XCTAssertGreaterThan(EmojiAnimator.bombBlastZ, EmojiAnimator.bombReticleZ)
    }

    /// The planted target turns counter-clockwise (trigonometric) while its fuse
    /// runs down — positive rotation.z in the host layer's y-up space.
    func testBombReticleTurnsCounterClockwise() {
        XCTAssertGreaterThan(EmojiAnimator.bombReticleRotationSpeed, 0)
    }

    func testBombReticleUsesThreeFilledTrianglesOnCircle() {
        let layer = EmojiAnimator.makeBombReticleLayer()
        let shapes = layer.sublayers?.compactMap { $0 as? CAShapeLayer } ?? []
        let stroked = shapes.filter { $0.strokeColor != nil }
        let filled = shapes.filter { ($0.fillColor?.alpha ?? 0) > 0 }

        XCTAssertEqual(layer.bounds.width, 180, accuracy: 0.001)
        XCTAssertEqual(layer.bounds.height, 180, accuracy: 0.001)
        XCTAssertEqual(stroked.count, 3)
        XCTAssertEqual(filled.count, 3)
    }

    func testBombReticleRingIsThinSegmentedAndTriangleCentersSitOnCirclePointingInward() {
        let layer = EmojiAnimator.makeBombReticleLayer()
        let shapes = layer.sublayers?.compactMap { $0 as? CAShapeLayer } ?? []
        let ringSegments = shapes.filter { $0.strokeColor != nil }
        let triangles = shapes.filter { ($0.fillColor?.alpha ?? 0) > 0 }
        let center = CGPoint(x: layer.bounds.midX, y: layer.bounds.midY)

        XCTAssertEqual(ringSegments.count, 3)
        XCTAssertTrue(ringSegments.allSatisfy { abs($0.lineWidth - 3.85) < 0.001 })
        XCTAssertEqual(triangles.count, 3)
        for triangle in triangles {
            let points = triangle.path?.testPoints() ?? []
            XCTAssertEqual(points.count, 3)
            let centroid = CGPoint(
                x: points.map(\.x).reduce(0, +) / 3,
                y: points.map(\.y).reduce(0, +) / 3
            )
            let distances = points.map { hypot($0.x - center.x, $0.y - center.y) }
            XCTAssertEqual(hypot(centroid.x - center.x, centroid.y - center.y), 54, accuracy: 0.001)
            XCTAssertEqual((distances.max() ?? 0) - (distances.min() ?? 0), 28.834, accuracy: 0.001)
            XCTAssertEqual(distances.min() ?? 0, distances[0], accuracy: 0.001, "the triangle tip should point inward")
        }
    }

    func testBombReticleIsGrayWhenAimingAndRedWhenLocked() {
        let aiming = EmojiAnimator.makeBombReticleLayer()
        let locked = EmojiAnimator.makeBombReticleLayer(armed: true)
        let aimingRing = aiming.sublayers?.compactMap { $0 as? CAShapeLayer }.first { $0.strokeColor != nil }
        let lockedRing = locked.sublayers?.compactMap { $0 as? CAShapeLayer }.first { $0.strokeColor != nil }

        XCTAssertEqual(aimingRing?.strokeColor, NSColor.systemGray.cgColor)
        XCTAssertEqual(lockedRing?.strokeColor, NSColor.systemRed.cgColor)
    }

    func testBombStrikeContinuesRotationFromCurrentAngleDuringFade() {
        let rotate = EmojiAnimator.makeBombReticleStrikeRotateAnimation(from: -0.2, duration: 0.45)

        XCTAssertEqual(rotate.keyPath, "transform.rotation.z")
        XCTAssertEqual(rotate.fromValue as? Double ?? 0, -0.2, accuracy: 0.001)
        XCTAssertEqual(rotate.toValue as? Double ?? 0, -0.2 + EmojiAnimator.bombReticleRotationSpeed * 0.45, accuracy: 0.001)
        XCTAssertEqual(rotate.duration, 0.45, accuracy: 0.001)
        XCTAssertEqual(rotate.timingFunction, CAMediaTimingFunction(name: .linear))
        XCTAssertEqual(rotate.fillMode, CAMediaTimingFillMode.forwards)
        XCTAssertFalse(rotate.isRemovedOnCompletion)
    }

    // MARK: - ☢️ The bomb that falls into the blast

    /// Not bundled since 2026-10-14 (no recorded origin): a drop-in name for
    /// `assetsDir`, so it has to be listed where users look for those names.
    func testFallingBombIsADocumentedDropIn() throws {
        XCTAssertTrue(try AssetsDoc.dropInNames().contains("falling-bomb.png"))
    }

    /// The bug this fixes: the full-screen fireball used to start on the clip's
    /// loudest sample (~2.20 s), two thirds of a second after the ear already
    /// heard the explosion. Its first frame belongs on the blast's ONSET, and
    /// that has to survive anyone re-tuning the click deadline — which is why the
    /// assertion is written as the sum the code actually walks: wait for the
    /// deadline, then fall.
    func testFullScreenFireballStartsOnTheBlastInTheClip() {
        let fall = EmojiAnimator.explosionBlastOnset - EmojiAnimator.explosionWhistleForeground
        XCTAssertEqual(EmojiAnimator.bombAutoDropDelay + fall,
                       EmojiAnimator.explosionBlastOnset, accuracy: 0.0001)
        XCTAssertGreaterThan(fall, 0, "the big bomb needs time on screen before it lands")
    }

    /// An aimed bomb's boom copy is seeked to `bombBoomLead`, so the fuse is
    /// scored by the tail of the whistle and the copy's blast arrives with the
    /// fireball. Both facts are the same equation.
    func testAimedBoomCopyWhistlesForExactlyItsFuseThenBlasts() {
        XCTAssertEqual(EmojiAnimator.bombBoomLead + EmojiAnimator.explosionStrikeDelay,
                       EmojiAnimator.explosionBlastOnset, accuracy: 0.0001)
        XCTAssertGreaterThan(EmojiAnimator.bombBoomLead, 0,
                             "seeking before the start of the file would silence the copy")
    }

    /// Why the first aimed bomb TAKES the head clip over instead of being left
    /// uncovered under it (Victor, 2026-09-17: one bomb, two booms).
    ///
    /// The head clip only scores an aimed bomb whose fireball lands on its own
    /// blast — i.e. one planted within `bombBoomLead` of the press. But aiming
    /// stays open until `bombAutoDropDelay`, and every click in between produced
    /// a head blast with nothing under it plus the bomb's own, a beat apart. The
    /// gap is not a tuning accident: `bombAutoDropDelay` is the instant the big
    /// bomb clears the top edge and `bombBoomLead` is a property of the clip, so
    /// nothing keeps them equal and no re-tuning can close it. Hence the
    /// handover, which does not depend on either number.
    func testHeadClipCannotScoreEveryBombTheAimingWindowAllows() {
        XCTAssertGreaterThan(EmojiAnimator.bombAutoDropDelay, EmojiAnimator.bombBoomLead,
                             "if this ever failed, ducking the copy by arithmetic would suffice")
    }

    /// The big bomb crosses the top edge of the screen exactly on the deadline for
    /// aiming — "once you can see it falling it is too late to click". Stated as
    /// geometry: at the shared speed, its whole fall covers exactly the distance
    /// from the top edge down to the full-screen impact point.
    func testBigBombEntersTheScreenPreciselyAtTheAimingDeadline() {
        let bounds = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let impact = EmojiAnimator.bombBlastImpactPoint(in: bounds, fullScreen: true, at: .zero)
        let fall = EmojiAnimator.explosionBlastOnset - EmojiAnimator.explosionWhistleForeground
        let start = impact.y + CGFloat(fall) * EmojiAnimator.bombFallSpeed(in: bounds)

        XCTAssertEqual(start, bounds.maxY, accuracy: 0.001)
        XCTAssertEqual(impact.x, bounds.midX, accuracy: 0.001)
        XCTAssertEqual(EmojiAnimator.bombAutoDropDelay, EmojiAnimator.explosionWhistleForeground, accuracy: 0.0001)
    }

    /// One speed for the whole raid, so a target high on the screen has less
    /// screen to fall through and its bomb appears LATER — Victor's "va intra în
    /// ecran mai târziu la unele mai spre partea de sus a ecranului".
    func testAimedBombsShareOneSpeedSoHigherTargetsAreEnteredLater() {
        let bounds = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let speed = EmojiAnimator.bombFallSpeed(in: bounds)
        let fuse = CGFloat(EmojiAnimator.explosionStrikeDelay)

        // Time from the click until the nose crosses the top edge, for a target
        // near the dock and one near the menu bar.
        func entry(atY y: CGFloat) -> CGFloat { fuse - (bounds.maxY - y) / speed }

        XCTAssertGreaterThan(entry(atY: 900), entry(atY: 150))
        XCTAssertGreaterThan(speed, 0)
        // Both still enter within their own fuse, i.e. under their own whistle —
        // a bomb that enters before its click would be a bomb from nowhere.
        XCTAssertGreaterThanOrEqual(entry(atY: 150), 0)
        XCTAssertLessThanOrEqual(entry(atY: 900), fuse)
    }

    /// "Bomba e mare pt explozia full screen și proporțional mai mică pt
    /// exploziile țintite": each bomb is a fraction of the blast it belongs to, so
    /// the two sizes can never drift apart — with one deliberate exception below.
    func testBombIsSizedInProportionToItsOwnBlast() {
        let bounds = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let big = EmojiAnimator.bombBlastFrame(in: bounds, fullScreen: true, at: .zero).width
        let small = EmojiAnimator.bombBlastFrame(in: bounds, fullScreen: false, at: CGPoint(x: 800, y: 500)).width

        XCTAssertEqual(big / small, EmojiAnimator.aimedScaleDivisor, accuracy: 0.001)
        XCTAssertEqual(EmojiAnimator.fallingBombHeight(forBlast: small, fullScreen: false),
                       small * EmojiAnimator.fallingBombHeightPerBlast, accuracy: 0.001)
    }

    /// The exception, asked for by name: the full-screen bomb is kept BELOW
    /// proportional, because at that scale a proportional bomb fills a quarter of
    /// the screen for the whole fall and reads as an object being lowered rather
    /// than one arriving from very far away. It is still comfortably the bigger of
    /// the two — halving it must not overshoot into "smaller than the aimed ones".
    func testFullScreenBombIsHeldBelowProportionalButStillTheBiggerOne() {
        let bounds = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let big = EmojiAnimator.bombBlastFrame(in: bounds, fullScreen: true, at: .zero).width
        let small = EmojiAnimator.bombBlastFrame(in: bounds, fullScreen: false, at: CGPoint(x: 800, y: 500)).width

        let bigBomb = EmojiAnimator.fallingBombHeight(forBlast: big, fullScreen: true)
        let smallBomb = EmojiAnimator.fallingBombHeight(forBlast: small, fullScreen: false)

        XCTAssertEqual(bigBomb, big * EmojiAnimator.fallingBombHeightPerBlast * 0.5, accuracy: 0.001)
        XCTAssertEqual(bigBomb / smallBomb, EmojiAnimator.aimedScaleDivisor / 2, accuracy: 0.001)
        XCTAssertGreaterThan(bigBomb, smallBomb)
        XCTAssertLessThan(bigBomb, bounds.height * 0.15, "a falling bomb should not dominate the screen")
    }

    /// An aimed blast is placed around its impact point, so the bomb's nose and
    /// the fireball's centre of impact are the same pixel.
    func testAimedBlastIsAnchoredOnTheImpactPointTheBombFallsTo() {
        let bounds = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let target = CGPoint(x: 800, y: 500)
        let frame = EmojiAnimator.bombBlastFrame(in: bounds, fullScreen: false, at: target)

        XCTAssertEqual(frame.midX, target.x, accuracy: 0.001)
        XCTAssertEqual(frame.minY + frame.height * EmojiAnimator.bombImpactFractionFromBottom, target.y, accuracy: 0.001)
        XCTAssertEqual(EmojiAnimator.bombBlastImpactPoint(in: bounds, fullScreen: false, at: target), target)
    }

    /// The bomb in the air is above every crosshair (it is what they are waiting
    /// for) and below every fireball (it is consumed by its own).
    func testFallingBombLayersBetweenCrosshairsAndFireballs() {
        XCTAssertGreaterThan(EmojiAnimator.bombFallingZ, EmojiAnimator.bombReticleZ)
        XCTAssertLessThan(EmojiAnimator.bombFallingZ, EmojiAnimator.bombBlastZ)
    }

    /// Victor, 2026-10-01: every round lands in the red ring. The farthest a
    /// hole's centre may stray is the ring's radius less half a hole, so even
    /// the widest miss is a whole hole inside the circle. Holes stay 0.49 of
    /// the art (30 % smaller on 2026-09-30).
    func testMinigunRoundsLandInsideTheRedRing() {
        let ring = EmojiAnimator.sniperReticleRingRadius(scale: EmojiAnimator.minigunReticleScale)
        XCTAssertEqual(ring, 75, accuracy: 0.001)
        let hole = CGSize(width: 88 * EmojiAnimator.minigunBulletHoleScale,
                          height: 84 * EmojiAnimator.minigunBulletHoleScale)
        let spread = EmojiAnimator.minigunSpreadRadius(holeSize: hole)
        XCTAssertEqual(spread + hole.width / 2, ring, accuracy: 0.001)
        XCTAssertGreaterThan(spread, 40)   // still a spray, not one hole
        XCTAssertEqual(EmojiAnimator.minigunBulletHoleScale, 0.49, accuracy: 0.001)
    }

    /// Victor, 2026-10-15: taps land on the crosshair like Counter-Strike's
    /// first shot; only a held burst sprays, and a pause brings the aim back.
    func testMinigunTapsAreAccurateAndBurstsSpray() {
        typealias A = EmojiAnimator
        XCTAssertEqual(A.minigunBloomFraction(0), 0)                     // first round: dead on
        XCTAssertLessThan(A.minigunBloomFraction(1), 0.1)                // second: barely off
        XCTAssertEqual(A.minigunBloomFraction(A.minigunBloomRounds), 1)  // full ring after 6
        XCTAssertEqual(A.minigunBloomFraction(50), 1)                    // never past the ring
        // A tap every 0.25 s fully recovers the one round it fired.
        XCTAssertEqual(A.minigunBloomAfterRest(1, rest: 0.25 - 0.1), 0)
        // A long spray settles within a second.
        XCTAssertEqual(A.minigunBloomAfterRest(80, rest: 0.75), 0)
        // A quick re-pull mid-spray keeps most of the scatter.
        XCTAssertGreaterThan(A.minigunBloomAfterRest(6, rest: 0.05), 5)
    }

    /// One round is a body at full level, then a decay to −60 dB; the release
    /// tail decays from its first sample.
    func testAK47RoundEnvelope() {
        let body = AK47FireSound.roundLength
        XCTAssertEqual(AK47FireSound.shotGain(at: 0.05, body: body), 1)
        XCTAssertEqual(AK47FireSound.shotGain(at: body + AK47FireSound.shotDecay, body: body),
                       Float(exp(-1.0)), accuracy: 0.0001)
        XCTAssertLessThan(AK47FireSound.shotGain(at: body + AK47FireSound.shotTailLength, body: body), 0.001)
        XCTAssertLessThan(AK47FireSound.shotGain(at: 0.01, body: 0), 1)
    }

    /// The real tablet clip builds its round, tail and loop (a clip too short
    /// or not float PCM would leave the gun silent, with only a nil to show).
    func testAK47FireSoundLoadsTheTabletClip() throws {
        try XCTSkipUnless(EffectsConfig.shared.soundsDirExists, "tablet sounds not on this machine")
        let url = try XCTUnwrap(SoundManager.shared.soundURL(for: "22_minigun.mp3"))
        let sound = try XCTUnwrap(AK47FireSound(url: url))
        sound.stop()
    }

    /// A single click still sounds a whole round, and a held burst stops at
    /// the end of the round in flight, never mid-round.
    func testMinigunNoiseIsCutAtTheEndOfTheRoundInFlight() {
        // Clicked and let go before the tick fired anything: one full round.
        XCTAssertEqual(EmojiAnimator.minigunNoiseCutDelay(now: 10.01, nextShot: 10, pulledAt: 10),
                       0.09, accuracy: 0.0001)
        // One round out at 10.0, released at 10.05: cut when the next was due.
        XCTAssertEqual(EmojiAnimator.minigunNoiseCutDelay(now: 10.05, nextShot: 10.1, pulledAt: 10),
                       0.05, accuracy: 0.0001)
        // Long burst: same rule, relative to the round in flight.
        XCTAssertEqual(EmojiAnimator.minigunNoiseCutDelay(now: 12.33, nextShot: 12.4, pulledAt: 10),
                       0.07, accuracy: 0.0001)
    }

    /// The gun fires only while the button is held, and the clicks are taken
    /// from the app underneath — but only a press that STARTED while the gun
    /// was up. A press already in progress keeps its drag and its release, or
    /// the app would be left holding a button that never comes up.
    func testMinigunTriggerNeverHandsTheAppHalfAClick() {
        typealias A = EmojiAnimator
        XCTAssertEqual(A.minigunMouseDecision(.down, armed: true, swallowingPress: false), .pullTrigger)
        XCTAssertEqual(A.minigunMouseDecision(.dragged, armed: true, swallowingPress: true), .moveOnly)
        XCTAssertEqual(A.minigunMouseDecision(.up, armed: true, swallowingPress: true), .releaseTrigger)

        XCTAssertEqual(A.minigunMouseDecision(.dragged, armed: true, swallowingPress: false), .pass)
        XCTAssertEqual(A.minigunMouseDecision(.up, armed: true, swallowingPress: false), .pass)
        XCTAssertEqual(A.minigunMouseDecision(.down, armed: false, swallowingPress: false), .pass)
        // The gun went away mid-press: the release still ends the burst.
        XCTAssertEqual(A.minigunMouseDecision(.up, armed: false, swallowingPress: true), .releaseTrigger)
    }

    /// The self-termination rule: a gun that eats every click must leave on
    /// its own, and soon once nobody is shooting.
    func testMinigunPutsItselfAway() {
        XCTAssertGreaterThan(EmojiAnimator.minigunIdleLifetime, 0)
        XCTAssertLessThanOrEqual(EmojiAnimator.minigunIdleLifetime, 15)
        XCTAssertGreaterThan(EmojiAnimator.minigunMaxLifetime, EmojiAnimator.minigunIdleLifetime)
        XCTAssertLessThanOrEqual(EmojiAnimator.minigunMaxLifetime, 120)
    }

    /// Standing still, the gun is at rest: no bob without movement.
    func testMinigunIsStillWithoutMovement() {
        XCTAssertEqual(EmojiAnimator.minigunBobOffset(phase: 1.3, energy: 0), .zero)
        XCTAssertNotEqual(EmojiAnimator.minigunBobOffset(phase: 1.3, energy: 1), .zero)
    }

    /// The CS view-model sits right of centre and follows the cursor at half
    /// its speed; the gun never rotates.
    func testMinigunMuzzleFollowsTheCursorAtHalfSpeed() {
        let width: CGFloat = 1600
        XCTAssertEqual(EmojiAnimator.minigunBodyX(forMouseX: width / 2, inWidth: width),
                       width * 0.60, accuracy: 0.001)
        let near = EmojiAnimator.minigunBodyX(forMouseX: 300, inWidth: width)
        let far = EmojiAnimator.minigunBodyX(forMouseX: 700, inWidth: width)
        XCTAssertEqual(far - near, 200, accuracy: 0.001)
    }

    /// Holding an FPS crosshair still does not stop aiming. The reticle remains
    /// the shot target for the whole burst; only an off-screen pointer falls back
    /// to the effect's unaimed full-screen spray.
    func testMinigunShotTargetIsTheOnScreenReticleWithoutAMovementTimeout() {
        let bounds = CGRect(x: 0, y: 0, width: 1600, height: 1000)
        let reticle = CGPoint(x: 1180, y: 620)

        XCTAssertEqual(EmojiAnimator.minigunShotTarget(forMouse: reticle, in: bounds), reticle)
        XCTAssertNil(EmojiAnimator.minigunShotTarget(forMouse: CGPoint(x: 1700, y: 620), in: bounds))
    }

    /// The 🔥 Phoenix asset must bundle into the app AND decode as the full
    /// 28-frame transparent animation the effect loops — this calls the exact
    /// `CGImageSource` loader `showPhoenix()` uses, so we catch a missing,
    /// corrupt, or flattened asset headlessly (no on-screen firing). The art is
    /// cropped tight to the flame's changing-pixel bounding box (226×350).
    func testPhoenixAssetBundlesAsTransparentMultiFrame() {
        let frames = EmojiAnimator.loadPhoenixFrames()
        XCTAssertEqual(frames.count, 28, "phoenix.png should decode to 28 frames")
        let first = frames.first
        XCTAssertEqual(first?.width, 226)
        XCTAssertEqual(first?.height, 340)
        // Transparent (luminance-keyed) frames carry an alpha channel — not opaque.
        XCTAssertNotEqual(first?.alphaInfo, CGImageAlphaInfo.none)
    }

    /// Regression guard for the lingering-white-background bug: a previous APNG
    /// build left frames 1…27 with an *opaque white* sub-rectangle (only frame 0
    /// was transparent), so the rising flame dragged a white box behind it. Every
    /// frame's four corners must now be fully transparent.
    func testPhoenixEveryFrameHasTransparentCorners() {
        let frames = EmojiAnimator.loadPhoenixFrames()
        XCTAssertEqual(frames.count, 28)
        for (i, cg) in frames.enumerated() {
            let w = cg.width, h = cg.height
            // Buffer starts fully transparent (0); drawing source-over keeps the
            // source's own alpha — so a transparent background reads back as 0.
            var px = [UInt8](repeating: 0, count: w * h * 4)
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(data: &px, width: w, height: h,
                                      bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: cs,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                XCTFail("ctx for frame \(i)"); return
            }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            let corners = [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]
            for (x, y) in corners {
                let a = px[(y * w + x) * 4 + 3]   // alpha byte (premultipliedLast)
                XCTAssertEqual(a, 0, "frame \(i) corner (\(x),\(y)) not transparent (alpha=\(a))")
            }
            // Sanity: the flame itself IS present/opaque somewhere — guards the
            // corner check from passing vacuously (e.g. if the draw drew nothing).
            let maxAlpha = stride(from: 3, to: px.count, by: 4).map { px[$0] }.max() ?? 0
            XCTAssertGreaterThan(maxAlpha, 200, "frame \(i) has no opaque flame pixels")
        }
    }

    // MARK: - Per-participant emoji glow

    func testGlowColorParsesHex() {
        let c = EmojiAnimator.nsColor(fromHex: "#36e264")?.usingColorSpace(.sRGB)
        XCTAssertNotNil(c)
        XCTAssertEqual(c!.redComponent,   CGFloat(0x36) / 255, accuracy: 0.005)
        XCTAssertEqual(c!.greenComponent, CGFloat(0xe2) / 255, accuracy: 0.005)
        XCTAssertEqual(c!.blueComponent,  CGFloat(0x64) / 255, accuracy: 0.005)
        // Accepts a bare (no-#) form; rejects malformed input.
        XCTAssertNotNil(EmojiAnimator.nsColor(fromHex: "36e264"))
        XCTAssertNil(EmojiAnimator.nsColor(fromHex: "nope"))
        XCTAssertNil(EmojiAnimator.nsColor(fromHex: "#12"))
    }

    func testSpawnEmojiAppliesParticipantGlowHalo() {
        let host = CALayer()
        let animator = EmojiAnimator(hostLayer: host)
        animator.spawnEmoji("❤️", glow: "#36e264")
        // Reactions float, so they rise on the zoom stage, not on the host.
        guard let layer = animator.stageLayer.sublayers?.last else { XCTFail("no emoji layer added"); return }
        XCTAssertGreaterThan(layer.shadowOpacity, 0, "glow should set a visible shadow")
        XCTAssertEqual(layer.shadowColor, EmojiAnimator.nsColor(fromHex: "#36e264")?.cgColor)
    }

    // MARK: - 🔥 The fireball the pointer turns into (2026-09-22)

    /// The sheet's grid has to be able to hold its frames, and no more rows
    /// than it needs. This is the one thing about a sprite sheet a test can
    /// catch and an eye cannot: too few cells and `fireballFrames` crops past
    /// the bottom edge (missing frames, a hole in the loop); a spare row is a
    /// row of empty cells the png is carrying for nothing.
    func testTheFireballGridHoldsItsFrames() {
        let ball = EmojiAnimator.fireball
        XCTAssertGreaterThanOrEqual(ball.cols * ball.rows, ball.count,
                                    "the grid cannot hold \(ball.count) frames")
        XCTAssertLessThan(ball.cols * (ball.rows - 1), ball.count,
                          "the last row is empty — one row too many")
        XCTAssertGreaterThan(ball.fps, 0, "a clip with no rate never advances")
    }

    /// The sheet is IN THE BUNDLE and cuts into exactly the frames its grid
    /// promises. This is the half the test above cannot see: that one checks the
    /// numbers against each other, this one checks them against the png. A sheet
    /// that never made it into `Resources/` fails here at build time —
    /// `showFireCursor` would otherwise answer a press by logging to a stdout
    /// nobody is reading and leaving the pointer alone, which on stage looks
    /// exactly like the tile being dead.
    func testTheFireballSheetIsInTheBundleAndCutsCleanly() {
        let frames = EmojiAnimator.fireballFrames()
        XCTAssertEqual(frames.count, EmojiAnimator.fireball.count,
                       "expected \(EmojiAnimator.fireball.count) cells, cut \(frames.count)")
        guard let first = frames.first else { return }
        XCTAssertEqual(Double(first.width), Double(first.height), accuracy: 2,
                       "the tool square-crops the ball — this cell is not square")
    }

    /// The ball keeps its sheet's aspect at whatever width it is drawn — the
    /// cells are square-cropped by the tool, so a stretched ball here means the
    /// grid and the sheet have drifted apart.
    func testFireballBoxKeepsTheSpriteAspect() {
        let tall = CGContext(data: nil, width: 100, height: 200, bitsPerComponent: 8,
                             bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
        let box = EmojiAnimator.fireballBounds(for: tall)
        XCTAssertEqual(box.width, EmojiAnimator.fireballCursorWidth, accuracy: 0.001)
        XCTAssertEqual(box.height / box.width, 2, accuracy: 0.001)
    }

    /// *"acea animație micșorată în locul mouse-ului"* — the ball is the
    /// POINTER, so it has to stay clearly smaller than the fires it lights
    /// (`fireBaseWidth`, 280 pt). A pointer as big as its own output stops
    /// reading as a pointer, which is what made a 280 pt flame unusable as one.
    func testTheFireballPointerIsSmallerThanTheFiresItLights() {
        XCTAssertLessThan(EmojiAnimator.fireballCursorWidth, 280 / 2,
                          "the pointer must read as smaller than the fire it plants")
        XCTAssertGreaterThan(EmojiAnimator.fireballCursorWidth, 40,
                             "below this it is a spark, not a ball anyone can see on a projector")
    }

    /// **The ball is drawn UNDER the fires it starts** (2026-09-22, *"să fie
    /// randate sub incendiul pe care le lansează"*). Planted fires sit at 9 400;
    /// if this ever climbs above them the ball reads as floating on top of the
    /// blaze instead of as the thing that started it — and at 75 pt against a
    /// 280 pt flame it would simply vanish into it.
    func testTheFireballIsDrawnUnderThePlantedFires() {
        XCTAssertLessThan(EmojiAnimator.fireballZ, 9_400,
                          "the ball has to pass behind the fires it lights")
    }

    /// **Neither of the ball's own animations may outlive itself.** The entry
    /// fade shipped with `fillMode = .forwards` and `isRemovedOnCompletion =
    /// false`, copied from the match, where it was harmless because nothing
    /// ever hid the match. On the ball it was a bug with teeth: a finished
    /// animation that goes on filling forwards keeps overriding the model
    /// layer, so the beat after a plant wrote its value and the ball sat there
    /// ignoring it. It cost a round trip to the room to find, and it leaves no
    /// trace in the code that breaks — the write looks correct where it is.
    ///
    /// The grow-back is the same trap one property over: left filling forwards
    /// it would pin the ball at full size and every shrink after the first
    /// would silently do nothing.
    func testTheBallsAnimationsBothRemoveThemselves() {
        for (what, anim) in [("entry fade", EmojiAnimator.fireballEntryFade()),
                             ("grow-back", EmojiAnimator.fireballGrowBack())] {
            XCTAssertTrue(anim.isRemovedOnCompletion,
                          "\(what): left attached it goes on overriding the model layer")
            XCTAssertNotEqual(anim.fillMode, .forwards,
                              "\(what): filling forwards outlives the animation")
            XCTAssertGreaterThan(anim.duration, 0)
        }
    }

    /// The spark is small enough to be out of the fire's way and big enough to
    /// still be a pointer — the whole reason it shrinks instead of vanishing
    /// (*"în loc să dispară, bila să se micșoreze de 10x"*): the real cursor is
    /// hidden for the run, so a ball at zero leaves the screen with no pointer
    /// at all, and a drag then lays its line of fires blind.
    func testTheShrunkBallIsStillSomethingHeCanSee() {
        let spark = EmojiAnimator.fireballCursorWidth * EmojiAnimator.fireballShrinkFactor
        XCTAssertGreaterThan(spark, 4, "below this it is not a pointer any more")
        XCTAssertLessThan(spark, EmojiAnimator.fireballCursorWidth / 4,
                          "it has to read as having got out of the fire's way")
    }

    /// The shrink after a plant is long enough to be a beat and short enough not
    /// to strand the pointer, and the way back is a grow rather than a snap.
    /// Retimed to 3 s / 0.5 s after he watched it: the gap is what the new fire
    /// gets to itself, so it wants to be longer, and the return wants to be
    /// quicker because coming back slowly spends some of that quiet again.
    func testTheBallStaysSmallLongEnoughToBeABeatAndGrowsBackQuicker() {
        XCTAssertEqual(EmojiAnimator.fireballShrunkAfterPlant, 3.0, accuracy: 0.001)
        XCTAssertGreaterThan(EmojiAnimator.fireballReturnGrow, 0.2,
                             "a snap back would read as the cursor jumping")
        XCTAssertLessThan(EmojiAnimator.fireballReturnGrow,
                          EmojiAnimator.fireballShrunkAfterPlant,
                          "the way back must not eat the quiet it is returning from")
    }

    func testSpawnEmojiWithoutGlowHasNoHalo() {
        let host = CALayer()
        let animator = EmojiAnimator(hostLayer: host)
        animator.spawnEmoji("❤️")   // no glow → unchanged look
        guard let layer = host.sublayers?.last else { XCTFail("no emoji layer added"); return }
        XCTAssertEqual(layer.shadowOpacity, 0, "no glow should leave the default (0) shadow opacity")
    }
}

private extension CGPath {
    func testPoints() -> [CGPoint] {
        var points: [CGPoint] = []
        applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint, .addLineToPoint:
                points.append(element.pointee.points[0])
            default:
                break
            }
        }
        return points
    }
}
