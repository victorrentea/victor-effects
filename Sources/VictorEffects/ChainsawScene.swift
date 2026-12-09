import CoreGraphics
import Foundation

/// 🪚 The screen as a **stack of sheets** for the chainsaw (2026-12-09, Victor:
/// *"să identifici pozițiile ferestrelor pe ecran, ca ferestrele să fie un fel
/// de suprafețe pe care eu să le pot decupa. Dacă tai colțul unei ferestre, cade
/// colțul acela … și să se vadă ce e dedesubt prin gaura produsă"*).
///
/// - `surfaces[0]` is the **desktop**: the whole screen, anchored by its periphery
///   (`ChainsawCutMask.Anchor.periphery`, the rule the chainsaw always had). Its
///   image is the screen *without the app windows* when ScreenCaptureKit gave one,
///   the plain screenshot otherwise.
/// - every other surface is **one app window**, back to front, with its own mask
///   (only its frame is material) and its own image, anchored by its largest piece.
/// - **The saw cuts what is visible**: at each cell the top surface that still has
///   material there. A cell cut in a window shows what is beneath it — the next
///   window, ..., the desktop — so a corner that falls leaves a hole with the
///   desktop in it, not a black one. Black only where the desktop itself is gone.
///
/// Pure model plus a CoreGraphics renderer: nothing here touches a screen or a
/// layer, so `ChainsawSceneTests` can saw synthetic windows and look at the pixels.
final class ChainsawScene {

    struct Surface {
        /// The sheet's footprint, points, y-up (the host layer's space).
        let frame: CGRect
        /// What it looks like (nil: no picture — it still falls, as a hole).
        var image: CGImage?
        let mask: ChainsawCutMask
        let anchor: ChainsawCutMask.Anchor
    }

    /// One piece that came loose and was visible: `cells` are the cells of the
    /// grid it covered *on screen* (not under another window), `newOwner` what each
    /// shows now (a surface index, nil = nothing left = black).
    struct Drop {
        let surface: Int
        let cells: [Int]
        let newOwner: [Int?]
    }

    let size: CGSize
    let cellSize: CGFloat
    let minPieceCells: Int
    private(set) var surfaces: [Surface]
    /// Cells this stroke has already cut: a cell is cut ONCE per press, in the
    /// surface that was on top of it when the blade first met it — the next
    /// overlapping step of the same stroke must not dig on into the one below.
    private var struckThisStroke: [Bool]

    init(size: CGSize, cellSize: CGFloat, minPieceCells: Int, desktop: CGImage?) {
        self.size = size
        self.cellSize = cellSize
        self.minPieceCells = minPieceCells
        let base = ChainsawCutMask(size: size, cellSize: cellSize)
        surfaces = [Surface(frame: CGRect(origin: .zero, size: size), image: desktop,
                            mask: base, anchor: .periphery)]
        struckThisStroke = [Bool](repeating: false, count: base.cols * base.rows)
    }

    var windowCount: Int { surfaces.count - 1 }
    private var grid: ChainsawCutMask { surfaces[0].mask }

    /// The picture of the desktop under the windows, once it has arrived.
    func replaceDesktopImage(_ image: CGImage) { surfaces[0].image = image }

    /// A window on top of everything so far. Feed them back to front.
    func addWindow(frame: CGRect, image: CGImage?) {
        surfaces.append(Surface(frame: frame, image: image,
                                mask: ChainsawCutMask(size: size, cellSize: cellSize, window: frame),
                                anchor: .largest))
    }

    // MARK: Sawing

    /// A new press: the blade is in the air no more.
    func beginStroke() {
        for i in struckThisStroke.indices { struckThisStroke[i] = false }
    }

    /// The top surface with material at this cell, or nil if nothing is left.
    func owner(ofCell index: Int) -> Int? {
        var k = surfaces.count - 1
        while k >= 0 {
            if surfaces[k].mask.cells[index] == ChainsawCutMask.intact { return k }
            k -= 1
        }
        return nil
    }

    var isDirty: Bool { surfaces.contains { $0.mask.dirty } }

    /// A straight kerf of `radius` points from `a` to `b` (y-up), through whatever
    /// is on top at each cell it crosses.
    func saw(from a: CGPoint, to b: CGPoint, radius: CGFloat) {
        let r = radius / cellSize
        let ax = a.x / cellSize, ay = a.y / cellSize
        let bx = b.x / cellSize, by = b.y / cellSize
        let dx = bx - ax, dy = by - ay
        let steps = max(1, Int((max(abs(dx), abs(dy))).rounded(.up)))
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            stampDisc(col: ax + dx * t, row: ay + dy * t, radius: r)
        }
    }

    private func stampDisc(col: CGFloat, row: CGFloat, radius: CGFloat) {
        let cols = grid.cols, rows = grid.rows
        let c0 = max(0, Int((col - radius).rounded(.down)))
        let c1 = min(cols - 1, Int((col + radius).rounded(.up)))
        let r0 = max(0, Int((row - radius).rounded(.down)))
        let r1 = min(rows - 1, Int((row + radius).rounded(.up)))
        guard c0 <= c1, r0 <= r1 else { return }
        let r2 = radius * radius
        for rr in r0...r1 {
            let dy = CGFloat(rr) + 0.5 - row
            for cc in c0...c1 {
                let dx = CGFloat(cc) + 0.5 - col
                guard dx * dx + dy * dy <= r2 else { continue }
                let index = rr * cols + cc
                guard !struckThisStroke[index] else { continue }
                if let k = owner(ofCell: index) {
                    surfaces[k].mask.cutCell(index)
                    struckThisStroke[index] = true
                }
            }
        }
    }

    // MARK: What came loose

    /// Everything that has come loose since the last call, top surface first. The
    /// pieces are already taken out of their sheets; each `Drop` is only what a
    /// person SEES fall — the part of a window under another window falls unseen.
    func sweep() -> [Drop] {
        var drops: [Drop] = []
        for k in stride(from: surfaces.count - 1, through: 0, by: -1) where surfaces[k].mask.dirty {
            let mask = surfaces[k].mask
            for piece in mask.detachedPieces(minCells: minPieceCells, anchor: surfaces[k].anchor) {
                let visible = piece.cells.filter { owner(ofCell: $0) == k }
                mask.drop(piece)
                guard !visible.isEmpty else { continue }
                drops.append(Drop(surface: k, cells: visible, newOwner: visible.map { owner(ofCell: $0) }))
            }
        }
        return drops
    }

    // MARK: Pictures

    /// The footprint of a set of cells, points.
    func rect(ofCells cells: [Int]) -> CGRect {
        var minCol = grid.cols, maxCol = 0, minRow = grid.rows, maxRow = 0
        for index in cells {
            let c = index % grid.cols, r = index / grid.cols
            minCol = min(minCol, c); maxCol = max(maxCol, c)
            minRow = min(minRow, r); maxRow = max(maxRow, r)
        }
        return CGRect(x: CGFloat(minCol) * cellSize, y: CGFloat(minRow) * cellSize,
                      width: CGFloat(maxCol - minCol + 1) * cellSize,
                      height: CGFloat(maxRow - minRow + 1) * cellSize)
    }

    /// What a drop looks like: the `sprite` that falls (the sheet's own picture,
    /// cut to the visible cells) and the `patch` left in its place (what is
    /// beneath, cell by cell; black where there is nothing). Both cover `rect`,
    /// at `pixelScale` pixels a point.
    func render(_ drop: Drop, pixelScale: CGFloat) -> (rect: CGRect, sprite: CGImage?, patch: CGImage?)? {
        let rect = rect(ofCells: drop.cells)
        guard rect.width > 0, rect.height > 0 else { return nil }

        var sprite: CGImage?
        if let image = surfaces[drop.surface].image,
           let sil = silhouette(of: drop.cells, in: rect) {
            sprite = stencil(image, frame: surfaces[drop.surface].frame, rect: rect,
                             silhouette: sil, pixelScale: pixelScale)
        }

        // Group the cells by what shows through them now.
        var groups: [Int: [Int]] = [:]       // -1 = nothing
        for (cell, owner) in zip(drop.cells, drop.newOwner) { groups[owner ?? -1, default: []].append(cell) }
        let width = Int((rect.width * pixelScale).rounded()), height = Int((rect.height * pixelScale).rounded())
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return (rect, sprite, nil) }
        let full = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
        for (owner, cells) in groups.sorted(by: { $0.key < $1.key }) {
            guard let sil = silhouette(of: cells, in: rect) else { continue }
            if owner >= 0, let image = surfaces[owner].image,
               let part = stencil(image, frame: surfaces[owner].frame, rect: rect,
                                  silhouette: sil, pixelScale: pixelScale) {
                ctx.draw(part, in: full)
            } else {
                ctx.draw(sil, in: full)      // the silhouette IS opaque black
            }
        }
        return (rect, sprite, ctx.makeImage())
    }

    /// Opaque black on the given cells, clear elsewhere, one pixel a cell, over `rect`.
    private func silhouette(of cells: [Int], in rect: CGRect) -> CGImage? {
        let minCol = Int((rect.minX / cellSize).rounded()), minRow = Int((rect.minY / cellSize).rounded())
        let w = Int((rect.width / cellSize).rounded()), h = Int((rect.height / cellSize).rounded())
        guard w > 0, h > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        for index in cells {
            let col = index % grid.cols - minCol, row = index / grid.cols - minRow
            guard col >= 0, col < w, row >= 0, row < h else { continue }
            bytes[((h - 1 - row) * w + col) * 4 + 3] = 255
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// `image`, drawn where `frame` puts it, seen through `rect`, keeping only what
    /// the silhouette covers. `.destinationIn` does the stencilling, so no guess is
    /// needed about how CoreGraphics reads a clipping mask's polarity.
    private func stencil(_ image: CGImage, frame: CGRect, rect: CGRect,
                         silhouette: CGImage, pixelScale: CGFloat) -> CGImage? {
        let width = Int((rect.width * pixelScale).rounded()), height = Int((rect.height * pixelScale).rounded())
        guard width > 0, height > 0,
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: (frame.minX - rect.minX) * pixelScale,
                                   y: (frame.minY - rect.minY) * pixelScale,
                                   width: frame.width * pixelScale, height: frame.height * pixelScale))
        ctx.setBlendMode(.destinationIn)
        ctx.interpolationQuality = .none
        ctx.draw(silhouette, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
        return ctx.makeImage()
    }
}
