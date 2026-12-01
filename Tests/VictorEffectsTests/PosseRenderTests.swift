import AppKit
import XCTest
@testable import VictorEffects

/// 🤠 Draws the posse mid-lash over a light and a dark desktop and leaves
/// `posse-{light,dark}-<ms>.png` in `$TMPDIR` — look at them after touching the drawing.
final class PosseRenderTests: XCTestCase {
    func testRenderFrames() throws {
        let size = CGSize(width: 1200, height: 800)
        let bounds = CGRect(origin: .zero, size: size)
        let target = CGPoint(x: 600, y: 420)
        var crew = PosseCrew()
        for _ in 0..<PosseCrew.maxMen { _ = crew.summon(nowMs: 0, target: target, bounds: bounds) }
        var t = 0.0
        var shots: [Double] = [300, 1600, 2400, 3000]
        for (bg, name) in [(NSColor(white: 0.95, alpha: 1), "light"), (NSColor(white: 0.12, alpha: 1), "dark")] {
            var c = crew; t = 0; var s = shots
            while let next = s.first {
                t += 1000.0 / 60
                _ = c.step(nowMs: t, dtMs: 1000.0 / 60, target: target, bounds: bounds)
                guard t >= next else { continue }
                s.removeFirst()
                let view = PosseView(frame: bounds)
                view.crew = c; view.target = target; view.nowMs = t
                let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: bounds))
                let img = NSImage(size: size)
                img.lockFocus()
                bg.setFill(); bounds.fill()
                img.unlockFocus()
                view.cacheDisplay(in: bounds, to: rep)
                img.lockFocus()
                rep.draw(in: bounds)
                // The pointer.
                NSColor.red.setFill()
                NSBezierPath(ovalIn: CGRect(x: target.x - 4, y: size.height - target.y - 4, width: 8, height: 8)).fill()
                img.unlockFocus()
                let out = try XCTUnwrap(NSBitmapImageRep(data: XCTUnwrap(img.tiffRepresentation))?.representation(using: .png, properties: [:]))
                try out.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("posse-\(name)-\(Int(next)).png"))
            }
        }
        _ = shots; shots = []
    }
}
