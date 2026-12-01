import AppKit
import ImageIO

/// Decoded tile pictures, kept for the life of the process.
///
/// The originals are up to 2238 px square and there are 91 of them — several
/// hundred MB of bitmap for tiles about 140 pt across. `ImageIO` makes the
/// thumbnail instead of decoding the full image and throwing most of it away,
/// which is the same trade the tablet makes with `inSampleSize`.
final class TileImageCache {
    static let shared = TileImageCache()

    private var cache: [String: CGImage] = [:]
    private var inFlight: Set<String> = []
    private let queue = DispatchQueue(label: "victor-effects-tiles", qos: .userInitiated)

    /// Main thread only (the dictionary is not locked; every caller is a view).
    func cached(_ relativePath: String) -> CGImage? { cache[relativePath] }

    func clear() {
        cache.removeAll()
        inFlight.removeAll()
    }

    /// Loads off the main thread and calls back on it. Returns immediately if
    /// another tile view already asked for the same picture.
    func load(_ relativePath: String, maxPixel: CGFloat, completion: @escaping (CGImage?) -> Void) {
        if let hit = cache[relativePath] { completion(hit); return }
        guard !inFlight.contains(relativePath) else { return }
        inFlight.insert(relativePath)
        let url = EffectsConfig.shared.soundsDir.appendingPathComponent(relativePath)
        let pixels = max(64, maxPixel * 2)
        queue.async {
            let image = Self.thumbnail(at: url, maxPixel: pixels)
            DispatchQueue.main.async {
                self.inFlight.remove(relativePath)
                if let image { self.cache[relativePath] = image }
                completion(image)
            }
        }
    }

    private static func thumbnail(at url: URL, maxPixel: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxPixel),
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// One tile: the picture, its `#NN`, an optional word across it, the layer-B
/// peek in its bottom-left corner, and a red border while its sound plays.
///
/// Built out of `CALayer`s rather than `draw(_:)` because the playing border
/// pulses and the press scales — both of which are one animation on a layer and
/// a redraw loop in a drawing method.
final class TileView: NSView {
    let tile: Tile
    var onPress: ((Tile) -> Void)?

    private let imageLayer = CALayer()
    private let gutterLayer = CALayer()
    private let borderLayer = CALayer()
    /// The spinner on the part of the cell that is sounding — see `playing`.
    private let spinnerLayer = CALayer()
    private let spinnerDisc = CAShapeLayer()
    private let spinnerArc = CAShapeLayer()
    private let numberLayer = CATextLayer()
    private var labelLayer: CATextLayer?
    private var fxLayer: CAShapeLayer?
    /// Layer B, drawn the tablet's way (`TileImageView.drawPeek`): the under
    /// tile's picture in a folded-back corner, a soft shadow and a white crease
    /// along the fold. Sublayers of `imageLayer`, so its rounded corner clips
    /// them exactly as it clips the picture.
    private var peekImageLayer: CALayer?
    private var peekShadowLayer: CAShapeLayer?
    private var peekCreaseLayer: CAShapeLayer?
    /// The under tile's `label`, written inside the folded corner — the
    /// tablet's `TileImageView.drawPeekLabel` (2026-12-02, #43B "FAH!").
    private var peekLabelLayer: CATextLayer?
    private var trackingArea: NSTrackingArea?
    private var isHovered = false
    private var isPressed = false
    /// The pointer is on the folded corner — a click there presses the tile
    /// under this one.
    private var isCornerHovered = false
    private var pressedCorner = false
    /// Where the button went down, in tile coordinates: a click presses only
    /// when it comes up in the same zone (`target(of:down:up:side:)`).
    private var pressDown: NSPoint?

    /// Set by the grid, which is the only thing that knows whether this cell has
    /// a neighbour on a given side or the rim of the board — see
    /// `TileView.highlightOutsets`.
    var highlightOutsets = NSEdgeInsets(top: TileView.highlightGutter,
                                        left: TileView.highlightGutter,
                                        bottom: TileView.highlightGutter,
                                        right: TileView.highlightGutter) {
        didSet { needsLayout = true }
    }

    /// **The picture never moves.** Hover and press are painted in the BLACK
    /// GUTTER around the tile, not on the tile.
    ///
    /// What was here before — a 1.04 scale-up, a white glow, a wash and a ring
    /// inside the tile's own edge — moved the artwork a pixel or two under the
    /// pointer. On a board of 91 photographs that reads as the picture twitching
    /// rather than as "the mouse is here", and the ring ate the outer few
    /// percent of an image that is already only ~80 pt across. The gap between
    /// tiles is dead black space that belongs to nobody; lighting it up is a
    /// bigger, brighter mark than any outline that fits inside a tile, and it
    /// costs the artwork nothing.
    ///
    /// The fill reaches exactly one `gap` outwards — up to the neighbours'
    /// edges, so the whole gutter around the cell goes green with no black
    /// hairline left in the middle of it. (At the edges of the grid it eats 6 of
    /// the 10 pt of `padding`, which is the same mark seen from the outside.)
    static var highlightGutter: CGFloat { ThumbnailGridView.gap }

    /// How far the fill reaches beyond the cell, **per side**.
    ///
    /// One gap towards a neighbour — that is the whole channel between the two
    /// tiles, with no hairline left down the middle of it. On the PERIMETER
    /// there is no neighbour, and the leftover margin out there is not one gap
    /// wide: it is `padding` plus whatever the centring left over after the cell
    /// size was floored (page 1) or quantised to a multiple of 16 (page 2).
    ///
    /// **An edge cell ran all the way to the rim for one build, and that was
    /// wrong.** It reads fine while the leftover is a few points, and absurd the
    /// moment it is not: once the panel filled a whole 1080 pt screen, page 2's
    /// five 16:9 rows left a deep band above and below the grid, and hovering
    /// anything in the top or bottom row flooded that entire band green. Victor's
    /// words for it were "colorează tot ce-i deasupra și tot de sub, dar trebuie
    /// un border strict".
    ///
    /// So the reach is **capped at one gap**, on every side, edge or not: a strict
    /// even frame around the cell. It still takes the whole margin where the
    /// margin is thinner than a gap — there the cap is the margin, and no black
    /// hairline survives between the mark and the board's edge.
    static func highlightOutsets(cell: NSRect, in bounds: NSRect,
                                 row: Int, col: Int, rows: Int, cols: Int) -> NSEdgeInsets {
        let g = highlightGutter
        return NSEdgeInsets(
            top:    row == 0 ? min(g, bounds.maxY - cell.maxY) : g,
            left:   col == 0 ? min(g, cell.minX - bounds.minX) : g,
            bottom: row == rows - 1 ? min(g, cell.minY - bounds.minY) : g,
            right:  col == cols - 1 ? min(g, bounds.maxX - cell.maxX) : g)
    }
    /// Hover: bright, saturated green — nothing else on the board is this
    /// colour (the usage dots are a darker green, the FX badge amber, the playing
    /// border red), so it cannot be read as a state the tile is *in*.
    static let hoverColor = NSColor(srgbRed: 0.224, green: 1.0, blue: 0.078, alpha: 1)   // #39FF14
    /// Mouse-down: the same shape in red. The press used to be a 0.95 scale —
    /// again the picture moving — and this keeps the feedback while leaving the
    /// artwork alone.
    static let pressColor = NSColor(srgbRed: 1.0, green: 0.13, blue: 0.13, alpha: 1)     // #FF2121
    /// Short enough to track a mouse crossing tiles, long enough not to strobe.
    static let hoverFade: CFTimeInterval = 0.08
    /// The red border that pulses while the tile's sound plays. Its own number
    /// now: with the hover mark outside the tile there is no longer an outline
    /// underneath for it to cover.
    static let playingBorderWidth: CGFloat = 7

    /// The FX badge: this app's own menu-bar icon (`MenuBar.idleIcon`, the
    /// `fxIcon` glyphs) on every tile that also animates the desktop. It
    /// replaced the ⭐ on 2026-10-22, on this panel and on the tablet at once.
    /// `ThumbnailPanelCursorTests` checks the string against `MenuBar.swift`.
    static let fxMark = "𝓯𝔁"
    /// The badge's ink height and corner margin **as fractions of the tile** —
    /// the tablet's `FxMark.HEIGHT_RATIO` / `MARGIN_RATIO`, pinned by
    /// `LayerBTests.testTheFxBadgeIsTheTabletsBadge` and its mirror there.
    /// Fractions and not points because the panel's cell is whatever 13 columns
    /// leave on the screen it opens on, and the two boards have to look like one.
    /// 0.24 → 0.12 → 0.144 on 2026-10-22: a quarter of the tile fought the picture.
    static let fxHeightRatio: CGFloat = 0.144
    static let fxMarginRatio: CGFloat = 0.05
    /// The black outline around the white mark, stroked at twice this under
    /// the fill, so this much shows outside the ink — the tablet's `OUTLINE_RATIO`.
    static let fxOutlineRatio: CGFloat = 0.012

    /// The mark's outline, ink box at the origin, one ink-height tall — laid
    /// out by CoreText from the system font exactly as `MenuBar.fxIcon` draws
    /// it (macOS sets these code points in STIX Two Math). The tablet's
    /// `FxMarkOutline.kt` is generated from the same glyphs.
    static let fxUnitPath: CGPath = {
        let text = NSAttributedString(string: fxMark, attributes: [.font: NSFont.systemFont(ofSize: 100)])
        let line = CTLineCreateWithAttributedString(text)
        let outline = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let attrs = CTRunGetAttributes(run) as NSDictionary
            let font = attrs[kCTFontAttributeName] as! CTFont
            let n = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: n)
            var positions = [CGPoint](repeating: .zero, count: n)
            CTRunGetGlyphs(run, CFRange(location: 0, length: n), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: n), &positions)
            for i in 0..<n {
                guard let p = CTFontCreatePathForGlyph(font, glyphs[i], nil) else { continue }
                outline.addPath(p, transform: CGAffineTransform(translationX: positions[i].x, y: positions[i].y))
            }
        }
        let box = outline.boundingBoxOfPath
        let k = 1 / max(box.height, 1)
        var t = CGAffineTransform(scaleX: k, y: k).translatedBy(x: -box.minX, y: -box.minY)
        return outline.copy(using: &t) ?? outline
    }()

    /// **Layer B's corner, as fractions of the tile — the tablet's own numbers**
    /// (`LayerBPeek` in victor-vibe-board: the folded square's side, the shadow
    /// stroke, offset by the crease width, and the crease stroke). The fold is
    /// the diagonal of the bottom-left 0.76 × 0.76 square; everything below it
    /// is the tile underneath. 2/3 until 2026-10-22, when the tablet learnt to
    /// press B with a plain tap on the corner and Victor asked for 30 % more of
    /// it (0.76² / (2/3)² = 1.30).
    /// `LayerBTests.testTheFoldIsTheTabletsFold` reads the Kotlin and fails the
    /// build if the two drift.
    static let peekSideRatio: CGFloat = 0.76

    /// A tile label's layer: white with a black shadow, like the tablet's `labelPaint`.
    static func outlinedText(_ text: String) -> CATextLayer {
        let l = CATextLayer()
        l.string = text
        l.foregroundColor = NSColor.white.cgColor
        l.shadowColor = NSColor.black.cgColor
        l.shadowOpacity = 0.9
        l.shadowRadius = 3
        l.shadowOffset = .zero
        return l
    }

    /// The widest of `lines` in the bold system font at `size`.
    static func widest(_ lines: [String], size: CGFloat) -> CGFloat {
        let font = NSFont.boldSystemFont(ofSize: size)
        return lines.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
    }
    static let peekShadowRatio: CGFloat = 0.035
    static let peekCreaseRatio: CGFloat = 0.012
    /// Half-width of the **dead band** along the fold, as a fraction of the
    /// tile, measured across the crease: a click that close to it presses
    /// NOTHING — neither the tile nor the one under it. On the tablet it is
    /// ~2 mm of glass, the scatter of a fingertip; a mouse is more precise, but
    /// the two boards keep one geometry, so a hand that learnt where the corner
    /// is on one finds the same corner on the other.
    static let peekDeadBandRatio: CGFloat = 0.12
    /// The tablet's `Color.argb(150, 0, 0, 0)`.
    static let peekShadowAlpha: CGFloat = 150.0 / 255.0

    /// Where a point lands on a tile with a folded corner.
    enum PeekHit { case top, under, none }

    /// `point` in tile coordinates (origin bottom-left, as AppKit has it):
    /// **clearly inside** the triangle under the fold is the tile underneath,
    /// **clearly outside** it the tile itself, and within `peekDeadBandRatio`
    /// of the fold, measured across it, neither. The tablet's `LayerBPeek.hit`
    /// with y flipped. Pure, so the hit area is a test and not a hope.
    static func peekHit(_ point: NSPoint, side: CGFloat) -> PeekHit {
        let d = (side * peekSideRatio - (point.x + point.y)) / 2.0.squareRoot()
        let band = side * peekDeadBandRatio
        if d >= band { return .under }
        if d <= -band { return .top }
        return .none
    }

    /// What a click presses, from where the button went down and came up: the
    /// tile under this one when both ends are clearly on the corner, this one
    /// when both are clearly off it, and NOTHING when either end is on the
    /// crease or the two disagree. A tile with nothing under it is itself,
    /// everywhere.
    static func target(of tile: Tile, down: NSPoint, up: NSPoint, side: CGFloat) -> Tile? {
        guard let under = tile.under else { return tile }
        let hit = peekHit(down, side: side)
        guard hit == peekHit(up, side: side) else { return nil }
        switch hit {
        case .under: return under
        case .top: return tile
        case .none: return nil
        }
    }

    /// A click that went down and came up on the same point.
    static func target(of tile: Tile, at point: NSPoint, side: CGFloat) -> Tile? {
        target(of: tile, down: point, up: point, side: side)
    }

    /// Which half of the cell is sounding: the tile itself, or the one folded
    /// under its corner (layer B).
    enum PlayingPart: Equatable { case top, under }

    /// The red border says "this cell"; the spinner says **which of its two
    /// sounds**, on the very spot a click stops it — the middle of the tile, or
    /// the folded corner. Before it (2026-11-03) a layer-B sound only pulsed
    /// its host's border, so with a cell playing Victor could not tell the
    /// corner from the tile and did not know where to click to silence it.
    var playing: PlayingPart? {
        didSet {
            guard playing != oldValue else { return }
            updatePlayingBorder()
            updateSpinner()
        }
    }
    var isPlaying: Bool { playing != nil }

    /// Pure: which part of `tile` is sounding when `assets` are running. The
    /// tile itself wins when (somehow) both are — the press rule keeps a cell to
    /// one sound, so that is a race, not a state.
    static func playingPart(of tile: Tile, in assets: Set<String>) -> PlayingPart? {
        if assets.contains(tile.asset) { return .top }
        if let under = tile.under, assets.contains(under.asset) { return .under }
        return nil
    }

    /// Pure: where the spinner sits, in tile coordinates (origin bottom-left).
    /// - `.under`: centred on the folded triangle's inscribed circle — the
    ///   middle of the corner a click presses, clear of the crease.
    /// - `.top` on a tile with a corner: pushed up-right, so it never sits on
    ///   the fold and reads as the tile's own, not the corner's.
    /// - `.top` otherwise: the middle of the tile.
    static func spinnerFrame(_ part: PlayingPart, side: CGFloat, hasUnder: Bool) -> NSRect {
        let centre: CGPoint
        let diameter: CGFloat
        switch part {
        case .under:
            // The CLICKABLE triangle — the fold pulled in by the dead band,
            // the two outer edges pulled in by the red border that is pulsing
            // over them — and the circle inscribed in it, so the whole spinner
            // is on the spot a click presses the corner and none under the red.
            let b = playingBorderWidth
            let leg = side * (peekSideRatio - peekDeadBandRatio * 2.squareRoot()) - 2 * b
            let r = max(0, leg) / (2 + 2.squareRoot())
            centre = CGPoint(x: b + r, y: b + r)
            diameter = 2 * r * spinnerUnderFill
        case .top:
            let c = side * (hasUnder ? 0.62 : 0.5)
            centre = CGPoint(x: c, y: c)
            diameter = side * spinnerTopRatio
        }
        return NSRect(x: centre.x - diameter / 2, y: centre.y - diameter / 2,
                      width: diameter, height: diameter)
    }

    /// The top spinner's diameter, as a fraction of the tile's side.
    static let spinnerTopRatio: CGFloat = 0.42
    /// The corner spinner fills this much of the circle inscribed in the
    /// corner's clickable triangle (~0.35 of the side across).
    static let spinnerUnderFill: CGFloat = 0.95

    /// What the hover mark IS at this instant, reported by
    /// `GET /test/thumbnail-panel/hover`.
    ///
    /// The geometry tests could all pass while the green stayed invisible on
    /// screen — they assert the arithmetic of the outsets, not that
    /// `gutterLayer` ever reaches the glass. This is the missing half: the live
    /// opacity, the live frame, and whether anything above this layer is
    /// clipping it away. A mark that is "on" with opacity 0, a zero frame, or a
    /// clipping ancestor is a different bug each time, and from a shell they are
    /// tellable apart.
    struct HoverProbe {
        let n: Int
        let hovered: Bool
        let opacity: Float
        let gutter: NSRect
        let cell: NSRect
        let clipped: Bool
        let clippers: [String]
        let z: CGFloat

        var json: String {
            "{\"n\":\(n),\"hovered\":\(hovered),\"opacity\":\(opacity),"
            + "\"gutter\":{\"x\":\(Int(gutter.minX)),\"y\":\(Int(gutter.minY)),"
            + "\"w\":\(Int(gutter.width)),\"h\":\(Int(gutter.height))},"
            + "\"cell\":{\"x\":\(Int(cell.minX)),\"y\":\(Int(cell.minY)),"
            + "\"w\":\(Int(cell.width)),\"h\":\(Int(cell.height))},"
            + "\"clipped\":\(clipped),\"clippers\":[\(clippers.map { "\"\($0)\"" }.joined(separator: ","))],\"z\":\(Int(z))}"
        }
    }

    /// True when this view or any ancestor up to the window clips its sublayers,
    /// which would swallow a mark painted outside the cell's own bounds.
    static func clipsAnywhere(_ view: NSView) -> Bool { !clippers(view).isEmpty }

    /// The ancestors (this view included) that clip their sublayers, named.
    /// "Something clips" is not a diagnosis — a mark painted outside the cell
    /// dies at the FIRST such view above it, and which one that is decides
    /// whether the fix is a corner radius, a grid, or the panel's own card.
    static func clippers(_ view: NSView) -> [String] {
        var names: [String] = []
        var v: NSView? = view
        while let current = v {
            if current.layer?.masksToBounds == true {
                names.append(String(describing: type(of: current)))
            }
            v = current.superview
        }
        return names
    }

    var hoverProbe: HoverProbe {
        HoverProbe(n: tile.n, hovered: isHovered,
                   opacity: gutterLayer.opacity,
                   gutter: gutterLayer.frame, cell: frame,
                   clipped: Self.clipsAnywhere(self),
                   clippers: Self.clippers(self),
                   z: layer?.zPosition ?? 0)
    }

    /// The desktop effect this tile's asset fires, or nil — **the catalogue's
    /// answer, in process**. The panel used to be the one surface that drew the
    /// board without the ⭐ the tablet has had for weeks: same grid, same
    /// `tiles.json`, a star on one screen and not on the other. There is no
    /// second list here and no HTTP hop to `/tiles` — both stars are
    /// `EffectsCatalog.effectName(forAsset:)` answering twice.
    static func desktopEffect(for tile: Tile) -> String? {
        EffectsCatalog.effectName(forAsset: tile.asset)
    }

    /// True when this tile wears the ⭐.
    var hasDesktopEffect: Bool { Self.desktopEffect(for: tile) != nil }

    init(tile: Tile) {
        self.tile = tile
        super.init(frame: .zero)
        wantsLayer = true
        // NOT `masksToBounds`: the hover mark is painted OUTSIDE these bounds,
        // in the gutter between the tiles, and a layer clips its sublayers to
        // itself. The rounding lives on `imageLayer`, which is the only sublayer
        // with anything to clip.
        layer?.cornerRadius = 6
        layer?.backgroundColor = NSColor(white: 0.22, alpha: 1).cgColor

        // Below everything: the hover/press fill of the surrounding gutter. It
        // is the first sublayer so the picture always sits ON it — the mark is a
        // frame around the artwork, never a wash over it.
        gutterLayer.cornerRadius = 6 + Self.highlightGutter
        gutterLayer.opacity = 0
        layer?.addSublayer(gutterLayer)

        imageLayer.contentsGravity = .resizeAspectFill
        imageLayer.masksToBounds = true
        imageLayer.cornerRadius = 6
        layer?.addSublayer(imageLayer)

        borderLayer.borderColor = NSColor.systemRed.cgColor
        borderLayer.borderWidth = Self.playingBorderWidth
        borderLayer.cornerRadius = 6
        borderLayer.opacity = 0
        layer?.addSublayer(borderLayer)

        // The spinner: a dark translucent disc so the white arc reads on light
        // and dark pictures alike, and a ¾ arc turning on it. Built once, shown
        // by opacity, positioned in `layoutSpinner()`.
        spinnerDisc.fillColor = NSColor(white: 0, alpha: 0.55).cgColor
        spinnerArc.fillColor = nil
        spinnerArc.strokeColor = NSColor.white.cgColor
        spinnerArc.lineCap = .round
        spinnerArc.strokeEnd = 0.75
        spinnerLayer.addSublayer(spinnerDisc)
        spinnerLayer.addSublayer(spinnerArc)
        spinnerLayer.opacity = 0

        // The tablet's `numberPaint`: white with a black shadow, because half
        // the pictures are light and half are dark.
        numberLayer.string = "#\(tile.n)"
        numberLayer.foregroundColor = NSColor.white.cgColor
        numberLayer.shadowColor = NSColor.black.cgColor
        numberLayer.shadowOpacity = 0.9
        numberLayer.shadowRadius = 2
        numberLayer.shadowOffset = .zero
        numberLayer.alignmentMode = .left
        layer?.addSublayer(numberLayer)

        if let text = tile.label, !text.isEmpty {
            let l = Self.outlinedText(text)
            l.alignmentMode = .center
            layer?.addSublayer(l)
            labelLayer = l
        }

        if tile.under != nil {
            // Bottom-left, where the ↻ restart badge was until 2026-10-08: the
            // tablet gave that corner to layer B (one restartable tile did not
            // earn a corner on all 91), and this board follows it.
            let peek = CALayer()
            peek.contentsGravity = .resizeAspectFill
            peek.masksToBounds = true
            peek.mask = CAShapeLayer()
            let shadow = CAShapeLayer()
            shadow.strokeColor = NSColor(white: 0, alpha: Self.peekShadowAlpha).cgColor
            shadow.fillColor = nil
            shadow.lineCap = .butt
            let crease = CAShapeLayer()
            crease.strokeColor = NSColor.white.cgColor
            crease.fillColor = nil
            crease.lineCap = .butt
            imageLayer.addSublayer(peek)
            imageLayer.addSublayer(shadow)
            imageLayer.addSublayer(crease)
            peekImageLayer = peek
            peekShadowLayer = shadow
            peekCreaseLayer = crease
            if let text = tile.under?.label, !text.isEmpty {
                let l = Self.outlinedText(text)
                l.alignmentMode = .center
                imageLayer.addSublayer(l)
                peekLabelLayer = l
            }
        }

        if hasDesktopEffect {
            // FX TOP-RIGHT, the tablet's badge reproduced shape for shape: this
            // app's menu-bar 𝓯𝔁 as an outline (`fxUnitPath`), white with a
            // black outline and shadow so it reads clean on any thumbnail,
            // right-aligned against a 5 % margin. The corner is the last free
            // one — `#NN` top-left, the layer-B peek bottom-left, the usage
            // dots bottom-right.
            let fx = CAShapeLayer()
            fx.fillColor = NSColor.white.cgColor
            fx.strokeColor = NSColor.black.cgColor
            fx.lineJoin = .round
            fx.shadowColor = NSColor.black.cgColor
            fx.shadowOpacity = 0.9
            fx.shadowRadius = 2
            fx.shadowOffset = CGSize(width: 1, height: -1)
            layer?.addSublayer(fx)
            fxLayer = fx
        }

        // Above the picture, the fold and the badges: it is the thing to find.
        layer?.addSublayer(spinnerLayer)

        // **Last, and again in `layout()`.** `NSView.clipsToBounds` arrived in
        // macOS 14 defaulting to TRUE and drives the backing layer's
        // `masksToBounds`. Setting it early does nothing: `wantsLayer = true`
        // only *promises* a layer, AppKit builds it lazily at the first
        // `layer?` access, and the fresh layer arrives carrying the default —
        // so the assignment has to come after the sublayers, once the layer
        // exists. This is why the hover mark was invisible on both screens
        // while `gutterLayer` sat at opacity 1 correctly sized: every tile was
        // clipping the green ring away at its own edge. A comment saying
        // "NOT masksToBounds" had been standing guard over it for weeks.
        clipsToBounds = false
        layer?.masksToBounds = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Layout

    override func layout() {
        super.layout()
        // Re-asserted every layout: AppKit re-creates the backing layer on some
        // display changes (a screen arriving, a scale change), and a re-created
        // layer comes back clipping. See the note at the end of `init`.
        clipsToBounds = false
        layer?.masksToBounds = false
        let side = bounds.width
        // Layer geometry is set outside an animation: a resize would otherwise
        // slide every sublayer into place over a quarter second.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.frame = bounds
        // Outwards into the gutter this cell owns — one gap towards a
        // neighbour, all the way to the board's rim where there is none.
        gutterLayer.frame = NSRect(x: bounds.minX - highlightOutsets.left,
                                   y: bounds.minY - highlightOutsets.bottom,
                                   width: bounds.width + highlightOutsets.left + highlightOutsets.right,
                                   height: bounds.height + highlightOutsets.bottom + highlightOutsets.top)
        borderLayer.frame = bounds
        let numberSize = max(9, side * 0.10)
        numberLayer.fontSize = numberSize
        numberLayer.font = NSFont.boldSystemFont(ofSize: numberSize)
        numberLayer.frame = NSRect(x: side * 0.04, y: bounds.height - numberSize * 1.5,
                                   width: side * 0.9, height: numberSize * 1.3)
        numberLayer.contentsScale = window?.backingScaleFactor ?? 2
        if let l = labelLayer, let text = l.string as? String {
            // One line per `\n`, shrunk until the widest fits (2026-12-02,
            // #85 "I've got / this"), as the tablet's `drawLabel` does.
            let lines = text.components(separatedBy: "\n")
            var size = max(10, side * 0.28)
            let widest = Self.widest(lines, size: size)
            if widest > bounds.width * 0.92 { size *= bounds.width * 0.92 / widest }
            let h = size * (1.2 * CGFloat(lines.count) + 0.2)
            l.fontSize = size
            l.font = NSFont.boldSystemFont(ofSize: size)
            l.frame = NSRect(x: 0, y: bounds.midY - h / 2, width: bounds.width, height: h)
            l.contentsScale = window?.backingScaleFactor ?? 2
        }
        if let l = peekLabelLayer, let text = l.string as? String {
            // As big as fits in the corner: a W × H box tucked into the right
            // angle with margin m stays off the fold while m+W + m+H ≤ s.
            let lines = text.components(separatedBy: "\n")
            let s = side * Self.peekSideRatio
            let m = side * 0.06
            let k = Self.widest(lines, size: 100) / 100
            let hk = 0.75 + 1.05 * CGFloat(lines.count - 1)
            let size = min(side * 0.28, (s - 2 * m) * 0.92 / (k + hk))
            l.fontSize = size
            l.font = NSFont.boldSystemFont(ofSize: size)
            let h = size * 1.2 * CGFloat(lines.count)
            l.frame = NSRect(x: m - size * 0.1, y: m - size * 0.25, width: k * size + size * 0.2, height: h)
            l.contentsScale = window?.backingScaleFactor ?? 2
        }
        if let peek = peekImageLayer, let shadow = peekShadowLayer, let crease = peekCreaseLayer {
            // The tablet's geometry with y flipped: AppKit's origin is the
            // bottom-left, which is exactly the folded corner.
            let s = side * Self.peekSideRatio
            let off = side * Self.peekCreaseRatio
            peek.frame = NSRect(x: 0, y: 0, width: s, height: s)
            let triangle = CGMutablePath()
            triangle.move(to: CGPoint(x: 0, y: s))
            triangle.addLine(to: CGPoint(x: s, y: 0))
            triangle.addLine(to: .zero)
            triangle.closeSubpath()
            (peek.mask as? CAShapeLayer)?.path = triangle
            shadow.frame = bounds
            let shadowLine = CGMutablePath()
            shadowLine.move(to: CGPoint(x: 0, y: s + off))
            shadowLine.addLine(to: CGPoint(x: s + off, y: 0))
            shadow.path = shadowLine
            shadow.lineWidth = side * Self.peekShadowRatio
            crease.frame = bounds
            let fold = CGMutablePath()
            fold.move(to: CGPoint(x: 0, y: s))
            fold.addLine(to: CGPoint(x: s, y: 0))
            crease.path = fold
            updateCrease()
        }
        if let fx = fxLayer {
            // Ink box's right edge at the tablet's `width - margin`, its top at
            // `margin` (AppKit's y runs up, so the top is `height - margin`).
            let h = side * Self.fxHeightRatio
            let margin = side * Self.fxMarginRatio
            let w = h * Self.fxUnitPath.boundingBoxOfPath.width
            fx.frame = bounds
            var t = CGAffineTransform(translationX: bounds.width - margin - w, y: bounds.height - margin - h)
                .scaledBy(x: h, y: h)
            fx.path = Self.fxUnitPath.copy(using: &t)
            fx.lineWidth = 2 * side * Self.fxOutlineRatio
        }
        layoutSpinner()
        CATransaction.commit()

        if let hit = TileImageCache.shared.cached(tile.image) {
            imageLayer.contents = hit
        } else {
            TileImageCache.shared.load(tile.image, maxPixel: side) { [weak self] image in
                guard let self, let image else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                self.imageLayer.contents = image
                CATransaction.commit()
            }
        }
        if let peek = peekImageLayer, let under = tile.under {
            if let hit = TileImageCache.shared.cached(under.image) {
                peek.contents = hit
            } else {
                TileImageCache.shared.load(under.image, maxPixel: side * Self.peekSideRatio) { [weak peek] image in
                    guard let peek, let image else { return }
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    peek.contents = image
                    CATransaction.commit()
                }
            }
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        // `.cursorUpdate` as well as enter/exit: a tile is the TOPMOST tracking
        // area under the pointer, so if it did not answer the cursor question
        // itself, the answer would come from whatever is underneath the panel.
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseEnteredAndExited, .cursorUpdate,
                                            .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    // MARK: - Interaction

    /// The panel never becomes key, so every click is a "first mouse". Without
    /// this the first click on the panel would be swallowed to focus a window
    /// that refuses focus, and the tile would need pressing twice.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) {
        setHovered(true)
        PanelCursor.pinHand()
    }

    override func mouseExited(with event: NSEvent) { setHovered(false) }

    /// AppKit asking "what is the cursor here?" — the one moment it is polite to
    /// answer, and the answer is always the pointing hand. See `PanelCursor`.
    override func cursorUpdate(with event: NSEvent) { PanelCursor.pinHand() }

    /// **Not private, and not only called from `mouseEntered`.** A tracking area
    /// that appears UNDER a pointer which never moved is not entered, and the
    /// panel appearing under a stationary mouse is the normal case for a hold
    /// gesture — so the grid re-resolves the hover from the pointer's position
    /// and says so here. See `ThumbnailGridView.syncHoverToMouse`.
    func setHovered(_ on: Bool) {
        guard on != isHovered else { return }
        isHovered = on
        if !on { isCornerHovered = false; updateCrease() }
        updateHighlight()
    }

    /// The grid's hover, with the pointer's position: on top of the gutter, the
    /// fold lights up green while the pointer is on the corner, so the hand sees
    /// which of the two tiles a click will press before it clicks.
    func setHovered(at local: NSPoint?) {
        setHovered(local != nil)
        let corner = local.map { tile.under != nil && Self.peekHit($0, side: bounds.width) == .under } ?? false
        guard corner != isCornerHovered else { return }
        isCornerHovered = corner
        updateCrease()
    }

    /// The fold's mark: white at rest, green under the pointer, red while the
    /// corner is being pressed — the gutter's own two colours, on the crease.
    private func updateCrease() {
        guard let crease = peekCreaseLayer else { return }
        let side = bounds.width
        let lit = pressedCorner || isCornerHovered
        let color: NSColor = pressedCorner ? Self.pressColor : (isCornerHovered ? Self.hoverColor : .white)
        CATransaction.begin()
        CATransaction.setAnimationDuration(Self.hoverFade)
        crease.strokeColor = color.cgColor
        crease.lineWidth = side * Self.peekCreaseRatio * (lit ? 3 : 1)
        CATransaction.commit()
    }

    /// One place decides the mark, because two states claim it: hovering paints
    /// the gutter green, pressing paints it red, and releasing a press has to
    /// fall back to the hover the mouse is still inside rather than to nothing.
    ///
    /// It fades over `hoverFade` rather than CALayer's implicit quarter second:
    /// the mark's whole job is to keep up with a mouse sweeping the board, and
    /// at 0.25 s it is still arriving on the tile the pointer has already left.
    ///
    /// **Nothing here touches the tile's transform, its shadow or its frame.**
    /// The artwork is exactly where it was before the mouse arrived.
    private func updateHighlight() {
        let color: NSColor? = isPressed ? Self.pressColor : (isHovered ? Self.hoverColor : nil)
        CATransaction.begin()
        CATransaction.setAnimationDuration(Self.hoverFade)
        gutterLayer.backgroundColor = (color ?? .clear).cgColor
        gutterLayer.opacity = color == nil ? 0 : 1
        // The fill reaches OUTSIDE this view, into ground the neighbours' own
        // layers are painted over. Tiles are siblings and the later ones draw on
        // top, so without this the mark would be clipped away on two sides out
        // of four. `zPosition` and NOT a reorder of the subviews:
        // `ThumbnailGridView` lays out by the INDEX of its `tileViews` array,
        // and moving a view under the pointer churns tracking areas.
        layer?.zPosition = color == nil ? 0 : 1
        CATransaction.commit()
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        let local = convert(event.locationInWindow, from: nil)
        pressDown = local
        pressedCorner = tile.under != nil && Self.peekHit(local, side: bounds.width) == .under
        updateHighlight()
        updateCrease()
    }

    /// The corner presses layer B, the rest of the tile layer A, the crease
    /// between them nothing — decided where the button comes UP, and only if it
    /// went down in the same zone.
    override func mouseUp(with event: NSEvent) {
        isPressed = false
        pressedCorner = false
        updateHighlight()
        updateCrease()
        let local = convert(event.locationInWindow, from: nil)
        let down = pressDown ?? local
        pressDown = nil
        guard bounds.contains(local) else { return }
        guard let target = Self.target(of: tile, down: down, up: local, side: bounds.width) else {
            effectsInfo("panel: click on #\(tile.n) too close to the fold → nothing")
            return
        }
        onPress?(target)
    }

    /// Frame the spinner for the current `playing` part. Called inside the
    /// caller's transaction (layout) or its own (a play state change).
    private func layoutSpinner() {
        guard let part = playing, bounds.width > 0 else { return }
        let f = Self.spinnerFrame(part, side: bounds.width, hasUnder: tile.under != nil)
        spinnerLayer.frame = f
        let local = CGRect(origin: .zero, size: f.size)
        spinnerDisc.frame = local
        spinnerDisc.path = CGPath(ellipseIn: local, transform: nil)
        let line = max(2, f.width * 0.13)
        spinnerArc.frame = local
        spinnerArc.lineWidth = line
        spinnerArc.path = CGPath(ellipseIn: local.insetBy(dx: line, dy: line), transform: nil)
        spinnerLayer.contentsScale = window?.backingScaleFactor ?? 2
        spinnerArc.contentsScale = spinnerLayer.contentsScale
        spinnerDisc.contentsScale = spinnerLayer.contentsScale
    }

    private func updateSpinner() {
        spinnerArc.removeAnimation(forKey: "spin")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        guard playing != nil else {
            spinnerLayer.opacity = 0
            CATransaction.commit()
            return
        }
        layoutSpinner()
        spinnerLayer.opacity = 1
        CATransaction.commit()
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = -2 * Double.pi   // clockwise, as a loading wheel turns
        spin.duration = 0.9
        spin.repeatCount = .infinity
        spinnerArc.add(spin, forKey: "spin")
    }

    private func updatePlayingBorder() {
        borderLayer.removeAnimation(forKey: "pulse")
        guard isPlaying else { borderLayer.opacity = 0; return }
        borderLayer.opacity = 1
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1.0
        pulse.toValue = 0.16
        pulse.duration = 0.5
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        borderLayer.add(pulse, forKey: "pulse")
    }
}
