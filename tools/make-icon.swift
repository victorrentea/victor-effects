#!/usr/bin/env swift
// The app icon: the menu bar's own 𝓯𝔁 (MenuBar.idleIcon), large, as an outline
// filled with purple → orange on the graphite tile every Victor app shares
// (2026-12-04: the purple tile went, Victor: "scoate background-ul"). Own artwork:
// the glyphs come from the system's math font (STIX Two, OFL), rendered here.
//
//   swift tools/make-icon.swift [out.png]     (default: Sources/VictorEffects/Resources/icon_fx.png)
import AppKit

// Shared preamble (same in every Victor app): a graphite rounded square on Apple's
// grid, the colourful symbol drawn large on it. A tile is not optional: macOS 26
// shrinks a borderless icon into a grey tile of its own (tried 2026-12-04).
let side: CGFloat = 1024
func render(_ out: String, _ draw: () -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    // Apple's icon grid: an 824-pt rounded square centred in 1024, corner ~185.
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    fill(shape, [rgb(70, 73, 84), rgb(26, 27, 33)])
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    // The symbol is drawn on the full 1024 canvas, then shrunk into the tile.
    let t = NSAffineTransform()
    t.translateX(by: 512, yBy: 512); t.scale(by: 0.74); t.translateX(by: -512, yBy: -512)
    t.concat()
    draw()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
    print("wrote \(out)")
}
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}
/// Fills `path` with a gradient, under one soft shadow cast by the whole shape.
func fill(_ path: NSBezierPath, _ colors: [NSColor], angle: CGFloat = -90, shadow: Bool = true) {
    if shadow {
        NSGraphicsContext.saveGraphicsState()
        let s = NSShadow()
        s.shadowColor = NSColor.black.withAlphaComponent(0.35)
        s.shadowBlurRadius = 22
        s.shadowOffset = NSSize(width: 0, height: -10)
        s.set()
        colors[0].setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGradient(colors: colors)!.draw(in: path, angle: angle)
}
func stroke(_ path: NSBezierPath, _ color: NSColor, _ width: CGFloat) {
    color.setStroke(); path.lineWidth = width; path.stroke()
}
render(CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Sources/VictorEffects/Resources/icon_fx.png") {
    // The menu bar's 𝓯𝔁 as an outline, filled with the old tile's colours.
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: "𝓯𝔁", attributes: [.font: NSFont.systemFont(ofSize: 640)]))
    let glyphs = CGMutablePath()
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let attrs = CTRunGetAttributes(run) as NSDictionary
        let font = attrs[kCTFontAttributeName] as! CTFont
        let n = CTRunGetGlyphCount(run)
        var gs = [CGGlyph](repeating: 0, count: n), ps = [CGPoint](repeating: .zero, count: n)
        CTRunGetGlyphs(run, CFRange(location: 0, length: n), &gs)
        CTRunGetPositions(run, CFRange(location: 0, length: n), &ps)
        for i in 0..<n {
            if let p = CTFontCreatePathForGlyph(font, gs[i], nil) {
                glyphs.addPath(p, transform: CGAffineTransform(translationX: ps[i].x, y: ps[i].y))
            }
        }
    }
    let box = glyphs.boundingBoxOfPath
    let scale = min(820 / box.width, 820 / box.height)
    var t = CGAffineTransform(translationX: 512, y: 512).scaledBy(x: scale, y: scale)
        .translatedBy(x: -box.midX, y: -box.midY)
    let path = NSBezierPath(cgPath: glyphs.copy(using: &t)!)
    fill(path, [rgb(150, 90, 255), rgb(235, 80, 160), rgb(255, 165, 60)], angle: -60)
}
