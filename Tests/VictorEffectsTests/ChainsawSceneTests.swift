import XCTest
@testable import VictorEffects

/// 🪚 The windows as sheets: the saw cuts what is on top at each cell, a window
/// is held up by its largest piece, and a hole shows what is beneath it.
final class ChainsawSceneTests: XCTestCase {

    private let size = CGSize(width: 300, height: 200)
    private let kerf: CGFloat = 7
    private let red = (r: UInt8(220), g: UInt8(30), b: UInt8(30))
    private let blue = (r: UInt8(30), g: UInt8(40), b: UInt8(220))
    private let green = (r: UInt8(30), g: UInt8(200), b: UInt8(60))

    private func solid(_ c: (r: UInt8, g: UInt8, b: UInt8), _ w: Int, _ h: Int) -> CGImage {
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()!
    }

    /// RGB of the pixel at `point` (points from the image's bottom-left) of an image `rect` big.
    private func pixel(_ image: CGImage, at point: CGPoint, scale: CGFloat) -> (r: Int, g: Int, b: Int, a: Int) {
        var px = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(image, in: CGRect(x: -point.x * scale, y: -point.y * scale,
                                   width: CGFloat(image.width), height: CGFloat(image.height)))
        return (Int(px[0]), Int(px[1]), Int(px[2]), Int(px[3]))
    }

    private func isNear(_ p: (r: Int, g: Int, b: Int, a: Int), _ c: (r: UInt8, g: UInt8, b: UInt8)) -> Bool {
        // DeviceRGB vs sRGB shifts a channel by a few tens: compare loosely, the colours are far apart.
        abs(p.r - Int(c.r)) < 45 && abs(p.g - Int(c.g)) < 45 && abs(p.b - Int(c.b)) < 45 && p.a > 240
    }

    private func scene(windows: [CGRect] = [CGRect(x: 60, y: 40, width: 180, height: 120)]) -> ChainsawScene {
        let s = ChainsawScene(size: size, cellSize: 3, minPieceCells: 24, desktop: solid(blue, 600, 400))
        for w in windows { s.addWindow(frame: w, image: solid(red, Int(w.width * 2), Int(w.height * 2))) }
        return s
    }

    private func saw(_ s: ChainsawScene, _ points: [CGPoint]) {
        s.beginStroke()
        for (a, b) in zip(points, points.dropFirst()) { s.saw(from: a, to: b, radius: kerf) }
    }

    // MARK: A corner of a window falls

    func testOneDiagonalStrokeAcrossAWindowsCornerDropsTheCorner() {
        let s = scene()
        // The window's lower-left corner is (60,40): cut off a 60 × 60 triangle of it.
        saw(s, [CGPoint(x: 50, y: 110), CGPoint(x: 130, y: 30)])
        let drops = s.sweep()
        XCTAssertEqual(drops.count, 1)
        guard let drop = drops.first else { return }
        XCTAssertEqual(drop.surface, 1, "it is the window that loses a corner")
        let rect = s.rect(ofCells: drop.cells)
        XCTAssertLessThan(rect.midX, 120)
        XCTAssertLessThan(rect.midY, 100)
        XCTAssertGreaterThan(rect.width, 30)
        XCTAssertTrue(drop.newOwner.allSatisfy { $0 == 0 }, "what shows through it is the desktop")
    }

    /// The same stroke on the DESKTOP's corner drops nothing: the screen hangs from
    /// its border, a window from its largest piece — that is the whole difference.
    func testTheSameCutOnTheDesktopAloneDropsNothing() {
        let s = scene(windows: [])
        saw(s, [CGPoint(x: -10, y: 60), CGPoint(x: 60, y: -10)])
        XCTAssertTrue(s.sweep().isEmpty)
    }

    func testTheHoleShowsTheDesktopAndTheFallingPieceIsTheWindow() {
        let s = scene()
        saw(s, [CGPoint(x: 50, y: 110), CGPoint(x: 130, y: 30)])
        guard let drop = s.sweep().first, let art = s.render(drop, pixelScale: 2),
              let patch = art.patch, let sprite = art.sprite else { return XCTFail("nothing to draw") }
        let inside = CGPoint(x: 72 - art.rect.minX, y: 52 - art.rect.minY)   // well inside the corner
        XCTAssertTrue(isNear(pixel(patch, at: inside, scale: 2), blue), "the hole is the desktop")
        XCTAssertTrue(isNear(pixel(sprite, at: inside, scale: 2), red), "the piece is the window")
    }

    // MARK: What is on top is what is cut

    func testTheSawCutsTheTopWindowAndLeavesTheOneUnderIt() {
        let top = CGRect(x: 100, y: 60, width: 120, height: 100)
        let under = CGRect(x: 40, y: 30, width: 200, height: 140)
        let s = scene(windows: [under, top])           // back to front
        saw(s, [CGPoint(x: 110, y: 110), CGPoint(x: 210, y: 110)])
        let mid = Int(110 / 3) * s.surfaces[0].mask.cols + Int(150 / 3)
        XCTAssertEqual(s.surfaces[2].mask.cells[mid], ChainsawCutMask.cut, "the top window is cut")
        XCTAssertEqual(s.surfaces[1].mask.cells[mid], ChainsawCutMask.intact, "the one under it is not")
        XCTAssertEqual(s.owner(ofCell: mid), 1, "and now shows through the kerf")
    }

    func testOnePressNeverDigsThroughTwoWindows() {
        let s = scene(windows: [CGRect(x: 40, y: 30, width: 200, height: 140),
                                CGRect(x: 40, y: 30, width: 200, height: 140)])
        // Back and forth over the same line in ONE stroke.
        s.beginStroke()
        for _ in 0..<4 {
            s.saw(from: CGPoint(x: 60, y: 100), to: CGPoint(x: 220, y: 100), radius: kerf)
            s.saw(from: CGPoint(x: 220, y: 100), to: CGPoint(x: 60, y: 100), radius: kerf)
        }
        let cell = Int(100 / 3) * s.surfaces[0].mask.cols + Int(150 / 3)
        XCTAssertEqual(s.surfaces[2].mask.cells[cell], ChainsawCutMask.cut)
        XCTAssertEqual(s.surfaces[1].mask.cells[cell], ChainsawCutMask.intact, "same press: the window under is safe")
        // A second press over the same kerf does go deeper.
        s.beginStroke()
        s.saw(from: CGPoint(x: 60, y: 100), to: CGPoint(x: 220, y: 100), radius: kerf)
        XCTAssertEqual(s.surfaces[1].mask.cells[cell], ChainsawCutMask.cut, "a new press cuts the next window")
    }

    func testAPieceOfAWindowFallsUnseenWhereAnotherWindowCoversItAndTheHoleIsThereWhenUncovered() {
        let lower = CGRect(x: 60, y: 40, width: 180, height: 120)
        let upper = CGRect(x: 0, y: 0, width: 170, height: 150)       // covers lower's lower-left corner
        let s = ChainsawScene(size: size, cellSize: 3, minPieceCells: 24, desktop: solid(blue, 600, 400))
        s.addWindow(frame: lower, image: solid(green, 360, 240))
        s.addWindow(frame: upper, image: solid(red, 340, 300))
        // An earlier press severed lower's corner: cut its band directly in its own sheet.
        let m = s.surfaces[1].mask
        for row in 0..<m.rows { for col in 0..<m.cols {
            let x = (CGFloat(col) + 0.5) * 3, y = (CGFloat(row) + 0.5) * 3
            if abs((x + y) - 200) < 7, lower.contains(CGPoint(x: x, y: y)) { m.cutCell(row * m.cols + col) }
        } }
        let first = s.sweep()
        XCTAssertTrue(first.isEmpty, "the corner of the lower window fell behind the upper one: nothing to see")
        XCTAssertGreaterThan(m.cells.filter { $0 == ChainsawCutMask.fallen }.count, 20, "but it did fall")

        // Now a loop round a patch of the upper window over that corner.
        saw(s, [CGPoint(x: 65, y: 45), CGPoint(x: 110, y: 45), CGPoint(x: 110, y: 75),
                CGPoint(x: 65, y: 75), CGPoint(x: 65, y: 45)])
        guard let drop = s.sweep().first(where: { $0.surface == 2 }) else { return XCTFail("the loop fell nothing") }
        XCTAssertTrue(drop.newOwner.allSatisfy { $0 == 0 },
                      "under the upper window the lower one is gone there: the desktop shows")
    }

    // MARK: Holes that reach through

    func testCuttingOutTheWindowsHoleOnTheDesktopWhereItIsExposedFallsTheDesktop() {
        let s = scene()
        // A loop on the desktop, outside the window: it falls, black underneath.
        saw(s, [CGPoint(x: 10, y: 10), CGPoint(x: 50, y: 10), CGPoint(x: 50, y: 50),
                CGPoint(x: 10, y: 50), CGPoint(x: 10, y: 10)])
        // (window starts at x 60, so the loop is clear of it)
        let drops = s.sweep()
        XCTAssertEqual(drops.count, 1)
        XCTAssertEqual(drops.first?.surface, 0)
        XCTAssertTrue(drops.first?.newOwner.allSatisfy { $0 == nil } ?? false, "nothing under the desktop: black")
        if let d = drops.first, let art = s.render(d, pixelScale: 2), let patch = art.patch {
            let c = pixel(patch, at: CGPoint(x: 30 - art.rect.minX, y: 30 - art.rect.minY), scale: 2)
            XCTAssertTrue(c.r < 10 && c.g < 10 && c.b < 10 && c.a > 240, "the hole is black")
        }
    }

    func testAWindowFallingOverAnotherRevealsTheOtherInTheHole() {
        let lower = CGRect(x: 30, y: 20, width: 240, height: 160)
        let upper = CGRect(x: 60, y: 40, width: 180, height: 120)
        let s = ChainsawScene(size: size, cellSize: 3, minPieceCells: 24, desktop: solid(blue, 600, 400))
        s.addWindow(frame: lower, image: solid(green, 480, 320))
        s.addWindow(frame: upper, image: solid(red, 360, 240))
        saw(s, [CGPoint(x: 50, y: 110), CGPoint(x: 130, y: 30)])
        guard let drop = s.sweep().first(where: { $0.surface == 2 }),
              let art = s.render(drop, pixelScale: 2), let patch = art.patch else { return XCTFail("no drop") }
        let c = pixel(patch, at: CGPoint(x: 72 - art.rect.minX, y: 52 - art.rect.minY), scale: 2)
        XCTAssertTrue(isNear(c, green), "through the upper window's hole: the lower window, not the desktop")
    }

    // MARK: The largest piece holds a window up

    func testHalvingAWindowDropsTheSmallerHalf() {
        let s = scene()
        // A vertical cut at x = 100: 40 pt on the left, 140 on the right.
        saw(s, [CGPoint(x: 100, y: 30), CGPoint(x: 100, y: 170)])
        let drops = s.sweep()
        XCTAssertEqual(drops.count, 1)
        let rect = s.rect(ofCells: drops[0].cells)
        XCTAssertLessThan(rect.maxX, 100)
    }

    func testACutAcrossTheWholeScreenStillHoldsTheDesktopByItsBorder() {
        let s = scene(windows: [])
        saw(s, [CGPoint(x: -10, y: 100), CGPoint(x: 310, y: 100)])
        XCTAssertTrue(s.sweep().isEmpty)
    }

    func testMaskOutsideAWindowIsNotMaterial() {
        let m = ChainsawCutMask(size: size, cellSize: 3, window: CGRect(x: 60, y: 40, width: 180, height: 120))
        XCTAssertEqual(m.state(col: 0, row: 0), ChainsawCutMask.outside)
        XCTAssertEqual(m.state(col: 50, row: 30), ChainsawCutMask.intact)
        XCTAssertEqual(m.intactCount, 60 * 40, "180 × 120 pt at 3 pt a cell")
    }

    func testTheWindowListFlipsToTheHostsYUp() {
        let r = ChainsawWindows.hostRect(global: CGRect(x: 1728 + 100, y: 40, width: 500, height: 300),
                                         display: CGRect(x: 1728, y: 0, width: 1920, height: 1080),
                                         hostHeight: 1080)
        XCTAssertEqual(r, CGRect(x: 100, y: 1080 - 40 - 300, width: 500, height: 300))
    }
}
