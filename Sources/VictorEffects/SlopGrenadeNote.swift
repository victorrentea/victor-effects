import AppKit

/// 📝 The grenade's dictionary note (Victor, 2026-12-09): once the grenade has
/// blown its hole in the screen, **"slop grenade" is pinned in that hole like a
/// dictionary entry** — a post-it with a small shadow behind it, the term, its
/// part of speech and the definition's first sentence (the one on the tablet's
/// "Slop Grenade" video snippet, `victor-mac/videos/slopGrenade.mp4`).
///
/// It is the grenade's joke explained: slop grenade = handing on AI's work
/// without having read it, so somebody else has to deal with the blast.
///
/// Slapped on a beat after the blast (the white-hot core is over), it outlives
/// the glass — a sentence has to be read — and fades last.
extension GrenadeToss {

    static let slopTerm = "slop grenade"
    static let slopPartOfSpeech = "n."
    /// The first sentence of the definition on the "Slop Grenade" video.
    static let slopDefinition = "When you let AI produce the work and pass it on without adding any value (including checking it)."

    /// Seconds after the blast before the note is slapped on.
    static let noteAfterBlast: Double = 0.55
    /// How long it stays whole (a sentence of 17 words wants ~4 s), then fades.
    static let noteHold: Double = 4.5
    static let noteFade: Double = 0.5
    /// When it is gone, from the press: `totalDuration` waits for it.
    static let noteEnd: Double = blastAt + noteAfterBlast + noteHold + noteFade
    /// It sits a little crooked, as a stuck note does (radians).
    static let noteTilt: CGFloat = -0.045

    /// A note fits inside the hole: about 1.25 hole radii wide, within 280…520 pt
    /// and never wider than 80 % of the screen.
    static func noteWidth(holeRadius: CGFloat, in bounds: CGRect) -> CGFloat {
        min(max(holeRadius * 1.25, 280), min(520, bounds.width * 0.8))
    }

    /// The note's middle: the blast's, clamped so the whole note stays on the
    /// screen. The 87b 💩 sits on the hole's middle, so there the note goes lower,
    /// stuck on the hole's floor and not over its face.
    static func notePosition(at c: CGPoint, size: CGSize, holeRadius rh: CGFloat,
                             poop: Bool, in bounds: CGRect) -> CGPoint {
        var p = CGPoint(x: c.x, y: c.y - (poop ? rh * 0.45 : 0))
        let mx = size.width / 2 + 16, my = size.height / 2 + 16
        p.x = min(max(p.x, bounds.minX + mx), bounds.maxX - mx)
        p.y = min(max(p.y, bounds.minY + my), bounds.maxY - my)
        return p
    }

    private static func serif(_ size: CGFloat, bold: Bool = false, italic: Bool = false) -> NSFont {
        let name = bold ? "Georgia-Bold" : italic ? "Georgia-Italic" : "Georgia"
        return NSFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: bold ? .bold : .regular)
    }

    /// The entry, drawn: cream paper with a darker sticky strip on top, the term
    /// in bold serif with its part of speech in grey italics, a hairline, the
    /// definition. `width` in points; the height follows the text.
    static func noteImage(width: CGFloat, scale: CGFloat) -> (image: CGImage, size: CGSize)? {
        let pad = width * 0.07
        let strip = width * 0.05
        let textW = width - 2 * pad
        let termSize = width * 0.115

        let term = NSMutableAttributedString(string: slopTerm, attributes: [
            .font: serif(termSize, bold: true), .foregroundColor: NSColor(white: 0.08, alpha: 1)])
        term.append(NSAttributedString(string: "  " + slopPartOfSpeech, attributes: [
            .font: serif(termSize * 0.55, italic: true), .foregroundColor: NSColor(white: 0.40, alpha: 1)]))
        let definition = NSAttributedString(string: slopDefinition, attributes: [
            .font: serif(width * 0.062), .foregroundColor: NSColor(white: 0.14, alpha: 1)])

        let opts: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let limit = CGSize(width: textW, height: .greatestFiniteMagnitude)
        let termH = ceil(term.boundingRect(with: limit, options: opts).height)
        let defH = ceil(definition.boundingRect(with: limit, options: opts).height)
        let gap = width * 0.035
        let height = strip + pad * 0.7 + termH + gap + 1 + gap + defH + pad

        let pw = Int((width * scale).rounded(.up)), ph = Int((height * scale).rounded(.up))
        guard let ctx = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.scaleBy(x: scale, y: scale)
        let gc = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = gc
        defer { NSGraphicsContext.restoreGraphicsState() }

        NSColor(red: 1.0, green: 0.965, blue: 0.66, alpha: 1).setFill()
        CGRect(x: 0, y: 0, width: width, height: height).fill()
        NSColor(red: 0.98, green: 0.88, blue: 0.40, alpha: 1).setFill()          // the sticky strip
        CGRect(x: 0, y: height - strip, width: width, height: strip).fill()

        var top = strip + pad * 0.7                                              // distance from the top edge
        term.draw(with: CGRect(x: pad, y: height - top - termH, width: textW, height: termH), options: opts)
        top += termH + gap
        NSColor(white: 0, alpha: 0.28).setFill()
        CGRect(x: pad, y: height - top - 1, width: textW, height: 1).fill()
        top += 1 + gap
        definition.draw(with: CGRect(x: pad, y: height - top - defH, width: textW, height: defH), options: opts)

        guard let image = ctx.makeImage() else { return nil }
        return (image, CGSize(width: width, height: height))
    }

    /// The note, to be added to the grenade's container at the blast. It slaps on
    /// `noteAfterBlast` later (1.5× → 1× with a small overshoot), holds, fades.
    static func makeDictionaryNote(at c: CGPoint, holeRadius rh: CGFloat, in bounds: CGRect,
                                   scale: CGFloat, poop: Bool) -> CALayer? {
        let width = noteWidth(holeRadius: rh, in: bounds)
        guard let (image, size) = noteImage(width: width, scale: scale) else { return nil }

        let note = CALayer()
        note.bounds = CGRect(origin: .zero, size: size)
        note.position = notePosition(at: c, size: size, holeRadius: rh, poop: poop, in: bounds)
        note.contents = image
        note.contentsScale = scale
        note.contentsGravity = .resize
        note.zPosition = 10
        note.opacity = 0
        let rot = CATransform3DMakeRotation(noteTilt, 0, 0, 1)
        note.transform = rot
        // The small shadow behind it, as a post-it's: down and to the right.
        note.shadowColor = NSColor.black.cgColor
        note.shadowOpacity = 0.5
        note.shadowRadius = 8
        note.shadowOffset = CGSize(width: 4, height: -7)
        note.shadowPath = CGPath(rect: note.bounds, transform: nil)

        let total = noteAfterBlast + noteHold + noteFade
        func t(_ s: Double) -> NSNumber { NSNumber(value: s / total) }
        let slap = noteAfterBlast + 0.14, settle = noteAfterBlast + 0.26

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 0, 1, 1, 0]
        fade.keyTimes = [0, t(noteAfterBlast), t(noteAfterBlast + 0.10), t(total - noteFade), 1]
        fade.duration = total
        fade.fillMode = .both
        fade.isRemovedOnCompletion = false
        note.add(fade, forKey: "fade")

        let pop = CAKeyframeAnimation(keyPath: "transform")
        pop.values = [1.5, 1.5, 0.94, 1.0, 1.0].map { CATransform3DScale(rot, $0, $0, 1) }
        pop.keyTimes = [0, t(noteAfterBlast), t(slap), t(settle), 1]
        pop.duration = total
        pop.fillMode = .both
        pop.isRemovedOnCompletion = false
        note.add(pop, forKey: "pop")
        return note
    }
}
