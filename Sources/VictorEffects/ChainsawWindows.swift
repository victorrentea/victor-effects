import AppKit
import CoreGraphics
import ScreenCaptureKit

/// 🪚 The windows of the built-in display, each as its own picture, for
/// `ChainsawScene`. Slow (tens of ms a window), so it runs in the background and
/// the saw is up long before it answers — until then the saw cuts the whole
/// screen as one sheet, exactly as it always did.
///
/// **One window at a time, even a covered one**: ScreenCaptureKit's
/// `desktopIndependentWindow` filter draws the window itself, not what is on top
/// of it, which is what makes the layers beneath a cut real pictures. The
/// **desktop** picture is the display with only the windows that are not app
/// windows in it (wallpaper, menu bar, Dock, desktop icons, status items) — the
/// screen as it would be with every app window closed.
///
/// Answers nothing on macOS 13, without Screen Recording, or if the display is
/// not in the shareable list: "no windows" is the old behaviour, not an error.
enum ChainsawWindows {

    struct Loaded {
        /// The screen with no app window on it (nil: could not be taken).
        let desktop: CGImage?
        /// App windows BACK to FRONT, frame in the host layer's space (points, y-up).
        let windows: [(frame: CGRect, image: CGImage?)]
    }

    /// How many windows deep a cut can go before it reaches the desktop. Each is a
    /// full-resolution picture (30 MB for a maximised one), so this is a memory cap.
    static let maxWindows = 6
    /// Smaller than this is a tooltip or a helper, not a surface.
    static let minSide: CGFloat = 80

    /// One window as the window list reports it.
    struct Entry: Equatable {
        let id: CGWindowID
        let frame: CGRect          // global, top-left origin, points
    }

    /// App windows (layer 0) of other processes that show on `display`, front to
    /// back, from `CGWindowListCopyWindowInfo` (whose order is the z-order).
    static func appWindows(on display: CGRect, excludingPID pid: pid_t) -> [Entry] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                    kCGNullWindowID) as? [[String: Any]] else { return [] }
        var out: [Entry] = []
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  (w[kCGWindowOwnerPID as String] as? Int32).map({ $0 != pid }) ?? true,
                  let id = w[kCGWindowNumber as String] as? CGWindowID,
                  let b = w[kCGWindowBounds as String] as? [String: Any],
                  let x = b["X"] as? Double, let y = b["Y"] as? Double,
                  let width = b["Width"] as? Double, let height = b["Height"] as? Double else { continue }
            let frame = CGRect(x: x, y: y, width: width, height: height)
            guard frame.width >= minSide, frame.height >= minSide, frame.intersects(display) else { continue }
            out.append(Entry(id: id, frame: frame))
            if out.count == maxWindows { break }
        }
        return out
    }

    /// A global top-left rect (points) in the host layer's space: relative to the
    /// display, flipped to y-up.
    static func hostRect(global: CGRect, display: CGRect, hostHeight: CGFloat) -> CGRect {
        CGRect(x: global.minX - display.minX,
               y: hostHeight - (global.minY - display.minY) - global.height,
               width: global.width, height: global.height)
    }

    /// Loads in the background; `done` is called on the main queue, once, or never
    /// (macOS 13).
    static func load(displayID: CGDirectDisplayID, hostSize: CGSize,
                     done: @escaping (Loaded) -> Void) {
        guard #available(macOS 14.0, *) else { return }
        let display = CGDisplayBounds(displayID)
        let entries = appWindows(on: display, excludingPID: getpid())
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
            guard let content, let scDisplay = content.displays.first(where: { $0.displayID == displayID }) else {
                effectsInfo("🪚 no shareable display for the windows — the screen is one sheet: \(error?.localizedDescription ?? "not listed")")
                return
            }
            let me = getpid()
            let byID = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { a, _ in a })
            // Everything on this display that is not an app window and not us.
            let desktopWindows = content.windows.filter { w in
                w.frame.intersects(display)
                    && w.owningApplication?.processID != me
                    && (w.windowLayer < 0 || (20...25).contains(w.windowLayer))
            }
            let scale = CGFloat(SCContentFilter(display: scDisplay, excludingWindows: []).pointPixelScale)

            let group = DispatchGroup()
            let lock = NSLock()
            var desktop: CGImage?
            var images: [CGWindowID: CGImage] = [:]

            if !desktopWindows.isEmpty {
                group.enter()
                let filter = SCContentFilter(display: scDisplay, including: desktopWindows)
                let cfg = SCStreamConfiguration()
                cfg.width = Int(display.width * scale)
                cfg.height = Int(display.height * scale)
                cfg.showsCursor = false
                cfg.captureResolution = .best
                SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg) { image, error in
                    if image == nil { effectsError("🪚 desktop capture failed: \(error?.localizedDescription ?? "nil")") }
                    lock.lock(); desktop = image; lock.unlock()
                    group.leave()
                }
            }
            for entry in entries {
                guard let sc = byID[entry.id] else { continue }
                group.enter()
                let filter = SCContentFilter(desktopIndependentWindow: sc)
                let cfg = SCStreamConfiguration()
                cfg.width = Int(entry.frame.width * scale)
                cfg.height = Int(entry.frame.height * scale)
                cfg.showsCursor = false
                cfg.ignoreShadowsSingleWindow = true
                cfg.captureResolution = .best
                SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg) { image, error in
                    if image == nil { effectsError("🪚 window capture failed: \(error?.localizedDescription ?? "nil")") }
                    lock.lock(); if let image { images[entry.id] = image }; lock.unlock()
                    group.leave()
                }
            }
            group.notify(queue: .main) {
                // Back to front, and only the windows that came out as pictures.
                let windows = entries.reversed().compactMap { e -> (frame: CGRect, image: CGImage?)? in
                    guard let image = images[e.id] else { return nil }
                    return (hostRect(global: e.frame, display: display, hostHeight: hostSize.height), image)
                }
                done(Loaded(desktop: desktop, windows: windows))
            }
        }
    }
}
