import AppKit

/// **One white for every icon of Victor's apps in the menu bar** (2026-12-16, Victor: the icons
/// must share *"aceeași luminanță pe alb"* on the second screen). macOS fades a *template* image
/// on an inactive screen's bar to ~28 %, but a drawn one only to ~65 %, so his icons came out in
/// three brightnesses side by side. So: never a template on the bar, always drawn, in white or
/// black at 88 %. That is what Wi-Fi and Bluetooth measure, on the active bar (240 of 255) and
/// on the inactive one (~56 %). The same file lives in each of his menu bar apps.
enum MenuBarInk {
    static let strength: CGFloat = 0.88

    /// White on a dark bar, black on a light one; resolved when drawn.
    static let color = NSColor(name: nil) { look in
        (look.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor.white : .black)
            .withAlphaComponent(strength)
    }

    /// A template image in that ink; anything else (it has its own colours) unchanged.
    static func baked(_ image: NSImage?) -> NSImage? {
        guard let image, image.isTemplate else { return image }
        let out = NSImage(size: image.size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            // A layer, so `.sourceIn` cuts the ink to this icon and not to the bar behind it.
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceIn)
            ctx.endTransparencyLayer()
            return true
        }
        out.isTemplate = false
        out.accessibilityDescription = image.accessibilityDescription
        return out
    }
}
