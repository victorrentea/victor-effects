import AppKit
import XCTest
@testable import VictorEffects

/// 📸 Guardrail: the README's two pictures of the right-⌘ panel show the board as it
/// is NOW — the soundboard (page 1) and the 🎬 videos (page 2).
///
/// They were screenshots taken by hand, and the video page stood there for a month with
/// 28 clips in the old layout while the board had 35 (2026-12-16). So this draws both
/// pages from the real `ThumbnailPanel` and compares them with the committed pictures:
/// a tile added, renamed, moved or given another picture fails it, and so does a change
/// to how the panel looks. `build-app.sh` runs it, so a stale README blocks the deploy.
///
/// **One command fixes it**: `tools/readme-shots.sh`, which runs this same test with
/// `README_SHOTS_WRITE=1` — the pictures are then written instead of compared, by the
/// same code, so the two can never disagree about what the panel looks like.
///
/// The boards live in the sibling checkouts (`victor-vibe-board`'s assets, `victor-mac/videos`);
/// skipped where those are absent. Read from disk, not from the addons app's `GET /videos`:
/// that app being down must not turn the guard off.
///
/// No screen is captured — the panel is never ordered front and its layer tree
/// is drawn straight into a bitmap — so this needs no Screen Recording grant.
final class ReadmeShotsTests: XCTestCase {
    /// Points, not pixels. About the width GitHub gives a README column, so the
    /// picture is shown close to 1:1 and the `#NN` badges stay legible.
    static let width: CGFloat = 900
    static let scale: CGFloat = 2

    private static let repo = URL(fileURLWithPath: #filePath)   // …/victor-effects/Tests/VictorEffectsTests/<this>
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func testTheReadmeShowsTheCurrentPanel() throws {
        let env = ProcessInfo.processInfo.environment
        let workspace = Self.repo.deletingLastPathComponent()
        let soundsDir = env["README_SHOTS_SOUNDS_DIR"]
            ?? workspace.appendingPathComponent("victor-vibe-board/app/src/main/assets").path
        let videosDir = URL(fileURLWithPath: env["README_SHOTS_VIDEOS_DIR"]
            ?? workspace.appendingPathComponent("victor-mac/videos").path)
        let writing = env["README_SHOTS_WRITE"] == "1"
        for file in [soundsDir + "/tiles.json", videosDir.appendingPathComponent("videos.json").path]
        where !FileManager.default.fileExists(atPath: file) {
            // Asked to draw and unable to is a failure; a clone without the boards is not.
            if writing { XCTFail("no \(file)"); return }
            throw XCTSkip("no \(file)")
        }

        let saved = EffectsConfig.shared.values
        var values = saved
        values.soundsDir = soundsDir
        values.addonsBaseURL = ""
        EffectsConfig.shared.override(values)
        TilesManifest.invalidate()
        TileImageCache.shared.clear()
        VideoThumbCache.shared.clear()
        defer {
            EffectsConfig.shared.override(saved)
            TilesManifest.invalidate()
            TileImageCache.shared.clear()
            VideoThumbCache.shared.clear()
        }

        let panel = ThumbnailPanel()

        // Page 1 — the soundboard.
        panel.grid.reload()
        XCTAssertFalse(panel.grid.tiles.isEmpty, "no tiles.json under \(soundsDir)")
        let boardHeight = try XCTUnwrap(panel.grid.hugHeight(fitting: NSSize(width: Self.width, height: 10_000)))
        layOut(panel, page: .effects, height: boardHeight)
        waitForTileImages(panel.grid.tiles, soundsDir: soundsDir)
        try check(panel, against: "panel-effects.jpg", writing: writing)

        // Page 2 — the videos.
        let videos = try Self.videos(in: videosDir)
        XCTAssertFalse(videos.isEmpty, "no videos in \(videosDir.path)")
        panel.videoGrid.reload(with: videos)
        let videoHeight = try XCTUnwrap(panel.videoGrid.hugHeight(fitting: NSSize(width: Self.width, height: 10_000)))
        layOut(panel, page: .videos, height: videoHeight)
        try check(panel, against: "panel-videos.jpg", writing: writing)
    }

    /// The comparison itself: the same board passes, one changed tile does not.
    func testOneChangedTileIsADifferentPicture() throws {
        func board(changed: Bool) throws -> NSBitmapImageRep {
            let rep = try Self.bitmap(width: 1800, height: 900)
            let g = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: rep)).cgContext
            g.setFillColor(CGColor(gray: 0.08, alpha: 1)); g.fill(CGRect(x: 0, y: 0, width: 1800, height: 900))
            g.setFillColor(CGColor(gray: changed ? 0.3 : 0.6, alpha: 1)); g.fill(CGRect(x: 40, y: 40, width: 124, height: 124))
            return rep
        }
        func encoded(_ changed: Bool) throws -> NSBitmapImageRep {
            try XCTUnwrap(NSBitmapImageRep(data: try Self.jpeg(try board(changed: changed))))
        }
        XCTAssertLessThan(try Self.difference(encoded(false), encoded(false)), Self.tolerance)
        XCTAssertGreaterThan(try Self.difference(encoded(false), encoded(true)), Self.tolerance)
    }

    // MARK: - helpers

    private func layOut(_ panel: ThumbnailPanel, page: PanelPage, height: CGFloat) {
        panel.setFrame(NSRect(x: 0, y: 0, width: Self.width, height: height.rounded(.up)), display: false)
        panel.setPage(page)
    }

    /// Tile pictures decode on a background queue and land on the main one, so
    /// the run loop has to turn until every picture that exists has arrived.
    private func waitForTileImages(_ tiles: [Tile], soundsDir: String) {
        let base = URL(fileURLWithPath: (soundsDir as NSString).expandingTildeInPath)
        let expected = tiles.filter {
            // A blank tile has no picture, and "" would name the folder itself.
            !$0.image.isEmpty && FileManager.default.fileExists(atPath: base.appendingPathComponent($0.image).path)
        }
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline,
              !expected.allSatisfy({ TileImageCache.shared.cached($0.image) != nil }) {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        let missing = expected.filter { TileImageCache.shared.cached($0.image) == nil }.map(\.image)
        XCTAssertTrue(missing.isEmpty, "tile pictures never decoded: \(missing)")
        // One more turn, so the `imageLayer.contents` assignments queued behind
        // the last decode have run.
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }

    /// `videos.json` with the pictures the addons app serves with it: the entry's own
    /// `thumb`, else the cached `<id>.jpg` (`VideoLibrary.thumb` over there).
    private static func videos(in dir: URL) throws -> [VideoTile] {
        let data = try Data(contentsOf: dir.appendingPathComponent("videos.json"))
        var root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var rows = try XCTUnwrap(root["videos"] as? [[String: Any]])
        for i in rows.indices where (rows[i]["thumb"] as? String ?? "").isEmpty {
            let id = rows[i]["id"] as? String ?? ""
            rows[i]["thumb"] = try? Data(contentsOf: dir.appendingPathComponent("\(id).jpg")).base64EncodedString()
        }
        root["videos"] = rows
        let tiles = VideosManifest.parse(try JSONSerialization.data(withJSONObject: root))
        let bare = tiles.filter { $0.thumb == nil }.map(\.title)
        XCTAssertTrue(bare.isEmpty, "no thumbnail yet for \(bare) — open the video page once (GET /videos makes them)")
        return tiles
    }

    private func check(_ panel: ThumbnailPanel, against name: String, writing: Bool) throws {
        // Encoded even to compare: against the raw bitmap, colour matching alone moved 3 % of the pixels.
        let now = try Self.jpeg(try draw(panel))
        let url = Self.repo.appendingPathComponent("docs/img/\(name)")
        if writing {
            try now.write(to: url)
            print("🖼  \(url.path)")
            return
        }
        let committed = try XCTUnwrap(NSBitmapImageRep(data: try Data(contentsOf: url)), "unreadable \(name)")
        let diff = try Self.difference(committed, try XCTUnwrap(NSBitmapImageRep(data: now)))
        XCTAssertLessThan(diff, Self.tolerance, """
            The README shows an old panel: docs/img/\(name) is not what the board looks like now.
            Redraw it, look at it, commit it:  tools/readme-shots.sh && git add docs/img
            """)
    }

    /// The share of pixels that may differ visibly (`difference`): ~45 of them, less than
    /// one letter of a video title. Two runs on one Mac differ by exactly 0.
    static let tolerance = 0.0001

    /// Share of pixels, at half size so JPEG noise averages out, where any channel is off
    /// by more than 40 of 255. Another size is another board: 1.
    static func difference(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) throws -> Double {
        guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else { return 1 }
        let w = a.pixelsWide / 2, h = a.pixelsHigh / 2
        func bytes(_ rep: NSBitmapImageRep) throws -> [UInt8] {
            var out = [UInt8](repeating: 0, count: w * h * 4)
            let image = try XCTUnwrap(rep.cgImage)
            try out.withUnsafeMutableBytes { buffer in
                let context = try XCTUnwrap(CGContext(
                    data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
                context.interpolationQuality = .high
                context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            return out
        }
        let x = try bytes(a), y = try bytes(b)
        var off = 0
        for p in stride(from: 0, to: x.count, by: 4)
        where (0..<3).contains(where: { abs(Int(x[p + $0]) - Int(y[p + $0])) > 40 }) { off += 1 }
        return Double(off) / Double(w * h)
    }

    private static func jpeg(_ rep: NSBitmapImageRep) throws -> Data {
        try XCTUnwrap(rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]))
    }

    private static func bitmap(width: Int, height: Int) throws -> NSBitmapImageRep {
        try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    }

    /// The panel's layer tree, drawn at `scale` on the card's own colour: a JPEG has no
    /// transparency, and the corners outside the rounded card would come out white.
    private func draw(_ panel: ThumbnailPanel) throws -> NSBitmapImageRep {
        // AppKit syncs a view's `isHidden` and frame onto its layer on the next
        // display pass, not on assignment — without a turn of the run loop the
        // page just switched to is drawn as an empty card.
        panel.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        let layer = try XCTUnwrap(panel.contentView?.layer)
        let size = layer.bounds.size
        let rep = try Self.bitmap(width: Int(size.width * Self.scale), height: Int(size.height * Self.scale))
        let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: rep)).cgContext
        context.scaleBy(x: Self.scale, y: Self.scale)
        context.setFillColor(CGColor(gray: 0.08, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        layer.render(in: context)
        return rep
    }
}
