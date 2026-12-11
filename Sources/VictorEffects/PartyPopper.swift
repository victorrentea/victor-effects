import AppKit
import AVFoundation
import QuartzCore

/// 🎉 Tile #88 (since 2026-12-10, right next to #89's fireworks): a party popper
/// goes off at the left or the right edge of the desktop and throws confetti
/// into the room.
///
/// **Every press is its own shot, and a shot never waits for the last one.** The
/// tile is `restartable`, so tapping it four times a second fires four poppers;
/// nothing here is tracked in `activeEffects`, nothing can be "already showing",
/// and each shot removes its own layer when its last piece has landed (the
/// self-termination rule). The money rise (#53) works the same way.
///
/// **Various ways, chosen per shot** (`Shot.random`): which edge, how high on it
/// (the bottom corner, the lower third, the middle), how steep, how tight the
/// jet, how hard. Two presses in a row almost never look alike, which is what
/// makes pressing it again worth it.
///
/// **Paper, not gravel.** The older `/effect/confetti` corner burst is ballistic:
/// the pieces keep their speed and fall like stones. Here each piece has air drag
/// (`drag`, 1/s), so it leaves the popper fast, stalls, and then drifts down at a
/// slow terminal speed with a sideways sway, tumbling (`flutter` squashes it
/// edge-on and back) the way real paper confetti does. The trajectory is the
/// closed form of v' = −k·v + g, sampled into one keyframe path per piece.
///
/// **Cheap to press often.** One container per shot, plain coloured layers
/// (no images, no text), all built in one transaction with staggered
/// `beginTime`s rather than one `asyncAfter` per piece — the commits are what
/// made bursts hitch (`docs/overlay-effects.md`, the frame-time table).
enum PartyPopper {

    enum Side: CaseIterable { case left, right }

    /// Where on the edge the popper is held, and what that does to the aim.
    enum Height: CaseIterable {
        /// In the bottom corner, aimed steeply up and in.
        case corner
        /// The lower third of the edge, aimed up across the screen.
        case low
        /// Halfway up, aimed almost flat across the screen.
        case middle
    }

    /// One press, fully decided up front (so a test can pin its geometry).
    struct Shot {
        var side: Side
        var height: Height
        /// Height of the muzzle as a fraction of the screen height.
        var originY: CGFloat
        /// Launch direction, degrees above the horizontal, pointing INTO the screen.
        var elevation: CGFloat
        /// Half-width of the cone, degrees.
        var spread: CGFloat
        /// How far across the screen the fastest piece would carry, fraction of
        /// width. Widened ×1.2 on 2026-12-10 (Victor: spread it further across).
        var reach: CGFloat
        var pieces: Int

        static func random() -> Shot {
            let side = Side.allCases.randomElement()!
            let height = Height.allCases.randomElement()!
            // A wide fan now and then, a tight jet otherwise.
            let wide = Int.random(in: 0..<4) == 0
            switch height {
            case .corner:
                return Shot(side: side, height: height, originY: 0,
                            elevation: .random(in: 48...72), spread: wide ? 26 : .random(in: 10...16),
                            reach: .random(in: 0.60...0.84), pieces: wide ? 120 : .random(in: 80...100))
            case .low:
                return Shot(side: side, height: height, originY: .random(in: 0.14...0.34),
                            elevation: .random(in: 28...52), spread: wide ? 24 : .random(in: 9...15),
                            reach: .random(in: 0.66...0.96), pieces: wide ? 110 : .random(in: 75...95))
            case .middle:
                return Shot(side: side, height: height, originY: .random(in: 0.42...0.62),
                            elevation: .random(in: 6...30), spread: wide ? 22 : .random(in: 8...14),
                            reach: .random(in: 0.72...1.02), pieces: wide ? 110 : .random(in: 70...90))
            }
        }

        /// The muzzle, in host coordinates (origin bottom-left, y up).
        func origin(in bounds: CGRect) -> CGPoint {
            CGPoint(x: side == .left ? bounds.minX : bounds.maxX,
                    y: bounds.minY + originY * bounds.height)
        }

        /// The launch direction in radians, measured the usual way from +x.
        var angle: CGFloat {
            let up = elevation * .pi / 180
            return side == .left ? up : .pi - up
        }
    }

    // MARK: - Physics

    /// Air drag, 1/s. Higher = stalls sooner and closer to the popper.
    static let drag: ClosedRange<CGFloat> = 1.8...2.8
    /// Speed a piece settles to once falling, points/s.
    static let terminalFall: ClosedRange<CGFloat> = 170...320
    /// No piece lives longer than this, landed or not.
    static let maxLife: Double = 8
    /// The highest a piece may climb, as a fraction of the screen height: a
    /// piece thrown off the top would fall back in seconds later, or fade
    /// mid-air at `maxLife`.
    static let ceiling: CGFloat = 0.95
    /// Never closer to straight up than this (degrees): a piece aimed past the
    /// vertical leaves the screen on the popper's own side.
    static let steepest: CGFloat = 86
    /// Keyframes per piece: enough for the tumble (≈ 3 Hz) to keep its shape.
    static let samples = 90

    static let colors: [NSColor] = [
        .systemRed, .systemOrange, .systemYellow, .systemGreen,
        .systemBlue, .systemPurple, .systemPink, .systemTeal,
        NSColor(srgbRed: 1, green: 0.84, blue: 0.2, alpha: 1),   // gold
        .white,
    ]

    /// Position at time t for a piece launched from `p0` at `v0` with drag `k`
    /// and terminal fall `vt` (closed form of v' = −k·v − (0, k·vt)).
    static func position(at t: CGFloat, from p0: CGPoint, v0: CGVector, k: CGFloat, vt: CGFloat) -> CGPoint {
        let decay = (1 - exp(-k * t)) / k
        return CGPoint(x: p0.x + v0.dx * decay,
                       y: p0.y - vt * t + (v0.dy + vt) * decay)
    }

    /// How long until the piece is below the bottom edge (or `maxLife`).
    static func lifetime(from p0: CGPoint, v0: CGVector, k: CGFloat, vt: CGFloat, floor: CGFloat) -> Double {
        var t: CGFloat = 0.1
        while Double(t) < maxLife {
            let p = position(at: t, from: p0, v0: v0, k: k, vt: vt)
            if p.y < floor { return Double(t) }
            t += 0.05
        }
        return maxLife
    }

    // MARK: - Builder

    /// One shot, fully choreographed, and how long until its last piece is gone.
    static func makeLayer(bounds: CGRect, scale: CGFloat, shot: Shot) -> (layer: CALayer, duration: Double) {
        let container = CALayer()
        container.frame = bounds
        container.contentsScale = scale

        let origin = shot.origin(in: bounds)
        let now = CACurrentMediaTime()
        let vmaxBase = bounds.width * shot.reach
        var longest: Double = 0

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        for _ in 0..<shot.pieces {
            let k = CGFloat.random(in: drag)
            let vt = CGFloat.random(in: terminalFall)
            // Gaussian-ish spread: most pieces near the axis, a few strays.
            let off = (CGFloat.random(in: -1...1) + CGFloat.random(in: -1...1)) / 2 * shot.spread
            let up = min(steepest, max(2, shot.elevation + off)) * .pi / 180
            let a = shot.side == .left ? up : .pi - up
            // Reach ≈ v0·cos/k, so v0 = reach·k / cos keeps the jet's length
            // independent of how steep it is aimed; the climb (≈ v0·sin/k) is
            // capped under the top edge.
            let room = max(bounds.height * 0.25, bounds.height * ceiling - (origin.y - bounds.minY))
            let speed = min(vmaxBase * k / max(0.45, abs(cos(a))), room * k / max(0.05, sin(up)))
                * CGFloat.random(in: 0.45...1.0)
            let v0 = CGVector(dx: speed * cos(a), dy: speed * sin(a))
            // The pop takes ~70 ms: pieces leave the muzzle over that window.
            let delay = Double.random(in: 0...0.07)
            let life = lifetime(from: origin, v0: v0, k: k, vt: vt, floor: bounds.minY - 30)

            let piece = CALayer()
            let kind = Int.random(in: 0..<10)
            let size: CGSize
            switch kind {
            case 0..<5: size = CGSize(width: .random(in: 10...18), height: .random(in: 6...11))   // paper square
            case 5..<8: size = CGSize(width: 4.5, height: .random(in: 22...36))                    // streamer
            default:    let d = CGFloat.random(in: 8...12); size = CGSize(width: d, height: d)     // dot
            }
            piece.bounds = CGRect(origin: .zero, size: size)
            piece.cornerRadius = kind >= 8 ? size.width / 2 : 1.5
            piece.backgroundColor = colors.randomElement()!.cgColor
            piece.position = origin
            piece.opacity = 0    // hidden until its beginTime; the animation owns it
            piece.contentsScale = scale

            // Path, spin and tumble sampled on the same clock.
            let spin = CGFloat.random(in: 2...7) * (Bool.random() ? 1 : -1)          // rad/s
            let flutterHz = CGFloat.random(in: 1.8...3.6)
            let phase = CGFloat.random(in: 0...(2 * .pi))
            let swayAmp = CGFloat.random(in: 12...40)
            let swayHz = CGFloat.random(in: 0.5...1.0)
            let rot0 = CGFloat.random(in: 0...(2 * .pi))

            let path = CGMutablePath()
            var transforms: [NSValue] = []
            for s in 0...samples {
                let t = CGFloat(life) * CGFloat(s) / CGFloat(samples)
                var p = position(at: t, from: origin, v0: v0, k: k, vt: vt)
                // The sway grows in as the piece slows to its fall.
                p.x += swayAmp * (1 - exp(-k * t)) * sin(2 * .pi * swayHz * t + phase)
                if s == 0 { path.move(to: p) } else { path.addLine(to: p) }
                // Edge-on and back: |cos| keeps the sign (no mirror flips to interpolate).
                let tumble = max(0.12, abs(cos(2 * .pi * flutterHz * t + phase)))
                var tr = CATransform3DMakeRotation(rot0 + spin * t, 0, 0, 1)
                tr = CATransform3DScale(tr, 1, tumble, 1)
                transforms.append(NSValue(caTransform3D: tr))
            }

            let move = CAKeyframeAnimation(keyPath: "position")
            move.path = path
            move.calculationMode = .linear

            let turn = CAKeyframeAnimation(keyPath: "transform")
            turn.values = transforms
            turn.calculationMode = .linear

            let show = CAKeyframeAnimation(keyPath: "opacity")
            show.values = [1, 1, 0]
            show.keyTimes = [0, 0.85, 1]

            let group = CAAnimationGroup()
            group.animations = [move, turn, show]
            group.duration = life
            group.beginTime = now + delay
            group.fillMode = .forwards
            group.isRemovedOnCompletion = false
            piece.add(group, forKey: "partyPopper")
            container.addSublayer(piece)

            longest = max(longest, delay + life)
        }

        container.addSublayer(popperLayer(at: origin, shot: shot, scale: scale, now: now))

        CATransaction.commit()
        return (container, longest + 0.2)
    }

    // MARK: - The 🎉 itself

    static let popperSize: CGFloat = 150
    static let popperShow: Double = 1.1

    /// The 🎉 held at the muzzle, aimed along the shot: it kicks back on the
    /// pop and fades once the paper is out. Apple's 🎉 points up-right (45°);
    /// on the right edge it is mirrored, so it points up-left (135°).
    private static func popperLayer(at origin: CGPoint, shot: Shot, scale: CGFloat, now: CFTimeInterval) -> CALayer {
        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: popperSize, height: popperSize)
        layer.contents = popperImage(scale: scale)
        layer.contentsGravity = .resizeAspect
        layer.contentsScale = scale
        let a = shot.angle
        // The mouth sits ~0.3 of the picture from its centre; put the mouth on
        // the edge, the cone mostly on screen behind it.
        let back = popperSize * 0.32
        let centre = CGPoint(x: origin.x - cos(a) * back, y: origin.y - sin(a) * back)
        let inset: CGFloat = popperSize * 0.52                      // the whole cone on screen (Victor, 2026-12-10)
        layer.position = CGPoint(x: shot.side == .left ? max(centre.x, inset) : min(centre.x, origin.x - inset),
                                 y: max(centre.y, inset))
        let natural: CGFloat = shot.side == .left ? .pi / 4 : 3 * .pi / 4
        var tr = CATransform3DIdentity
        if shot.side == .right { tr = CATransform3DMakeScale(-1, 1, 1) }
        let rotation = CATransform3DMakeRotation(a - natural, 0, 0, 1)
        layer.transform = CATransform3DConcat(tr, rotation)
        layer.opacity = 0

        let kick = CAKeyframeAnimation(keyPath: "position")
        let p = layer.position
        let recoil = CGPoint(x: p.x - cos(a) * 22, y: p.y - sin(a) * 22)
        kick.values = [NSValue(point: p), NSValue(point: recoil), NSValue(point: p)]
        kick.keyTimes = [0, 0.08, 0.35]

        let pop = CAKeyframeAnimation(keyPath: "transform")
        let big = CATransform3DConcat(CATransform3DScale(tr, 1.18, 1.18, 1), rotation)
        let small = CATransform3DConcat(CATransform3DScale(tr, 0.7, 0.7, 1), rotation)
        pop.values = [NSValue(caTransform3D: small), NSValue(caTransform3D: big), NSValue(caTransform3D: layer.transform)]
        pop.keyTimes = [0, 0.06, 0.25]

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.6, 1]

        let group = CAAnimationGroup()
        group.animations = [kick, pop, fade]
        group.duration = popperShow
        group.beginTime = now
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: "popper")
        return layer
    }

    private static var imageCache: [CGFloat: CGImage] = [:]

    private static func popperImage(scale: CGFloat) -> CGImage? {
        if let hit = imageCache[scale] { return hit }
        let px = Int(ceil(popperSize * scale))
        guard let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: EmojiAnimator.nativeBitmapInfo) else { return nil }
        let font = NSFont(name: "Apple Color Emoji", size: CGFloat(px) * 0.82) ?? NSFont.systemFont(ofSize: CGFloat(px) * 0.82)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "🎉", attributes: [.font: font]))
        let box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        ctx.textPosition = CGPoint(x: (CGFloat(px) - box.width) / 2 - box.minX,
                                   y: (CGFloat(px) - box.height) / 2 - box.minY)
        CTLineDraw(line, ctx)
        let img = ctx.makeImage()
        imageCache[scale] = img
        return img
    }
}

/// 🎉 The popper's rhythm: a press never fires on top of the previous shot.
/// Presses pile up in a queue and go off at least `minGap` apart, plus a little
/// random `jitter` so a queue of them sounds like a room popping, not a metronome
/// (Victor, 2026-12-10). An idle popper fires at once. Only a press that would
/// wait past `maxQueued` shots is dropped, so hammering the tile never leaves a
/// long tail popping on after the hand has stopped. `MoneyPacer`'s shape.
/// 2026-12-11: the whole spacing cut to 30 % (0.3 s + 0–0.18 s before) — a fast
/// hand on the tile should hear a fast volley, not a queue draining behind it.
struct PopperPacer {
    static let minGap: TimeInterval = 0.09
    static let jitter: ClosedRange<TimeInterval> = 0...0.054
    static let maxQueued = 6
    static var maxWait: TimeInterval { Double(maxQueued) * (minGap + jitter.upperBound) }

    private(set) var lastSlot: TimeInterval = -.infinity

    /// Delay (seconds from `now`) at which this press's shot goes off, or nil
    /// when the queue is full.
    mutating func slot(at now: TimeInterval, jitter: TimeInterval = .random(in: Self.jitter)) -> TimeInterval? {
        let at = max(now, lastSlot + Self.minGap + jitter)
        guard at - now <= Self.maxWait + 0.000_1 else { return nil }
        lastSlot = at
        return at - now
    }
}

/// 🎉 A crowd cheering and clapping under the popper, for as long as there is
/// confetti on screen (Victor, 2026-12-10: the pop alone was "too violent").
/// One looping bed, however many shots: the first shot swells it in over
/// `fadeIn`, every shot pushes its end out to when that shot's last piece lands,
/// and only then does it fade out over `fadeOut`. A shot during the fade-out
/// swells it back up instead of starting a second crowd.
///
/// `popper_cheer.wav` is "cheering and clapping crowd 2" by AlaskaRobotics
/// (Freesound, CC0), its swell-and-die envelope flattened and cut into a 4.7 s
/// loop that crossfades into itself — WAV, because an mp3's encoder padding
/// would be a click at every loop. Main thread only.
final class PopperCheer {
    static let shared = PopperCheer()

    static let popSound = "88_confetti.mp3"
    static let popGain: Float = 0.5
    static let resource = "popper_cheer"
    /// The bed's level against the tablet volume: a background, not a second pop.
    static let level: Float = 0.3
    /// A gentle swell (Victor, 2026-12-10): a linear amplitude ramp sounds like it
    /// arrives in its first half-second, so it rises in two legs — a slow quarter
    /// of the level over `fadeIn × 0.5`, then the rest.
    static let fadeIn: TimeInterval = 2.6
    static let fadeOut: TimeInterval = 1.8

    private var player: AVAudioPlayer?
    /// systemUptime by which the last piece of the last shot has landed.
    private var until: TimeInterval = 0
    private var fadingOut = false
    private var generation = 0

    /// Keep the crowd up until `seconds` from now (at least).
    func hold(for seconds: TimeInterval) {
        dispatchPrecondition(condition: .onQueue(.main))
        let now = ProcessInfo.processInfo.systemUptime
        until = max(until, now + seconds)
        guard let p = bed() else { return }
        let target = Self.level * SoundManager.shared.currentTabletVolume
            * SoundManager.shared.tileGain(forFile: Self.popSound)
        if !p.isPlaying {
            p.volume = 0
            p.currentTime = 0
            p.play()
        }
        let swell = fadingOut || p.volume < target
        fadingOut = false
        generation &+= 1
        let gen = generation
        if swell {
            let firstLeg = Self.fadeIn * 0.5
            p.setVolume(max(p.volume, target * 0.25), fadeDuration: firstLeg)
            DispatchQueue.main.asyncAfter(deadline: .now() + firstLeg) { [weak self, weak p] in
                guard let self, let p, self.generation == gen, !self.fadingOut else { return }
                p.setVolume(target, fadeDuration: Self.fadeIn - firstLeg)
            }
        }
        // Fade so the crowd is gone as the last piece lands.
        let fadeAt = max(0, until - Self.fadeOut - now)
        DispatchQueue.main.asyncAfter(deadline: .now() + fadeAt) { [weak self] in
            guard let self, self.generation == gen else { return }
            self.stop(fade: Self.fadeOut)
        }
    }

    /// Fade the crowd out now (the end of the last shot, or a 🛑 stop-all).
    func stop(fade: TimeInterval = SoundManager.interruptFade) {
        dispatchPrecondition(condition: .onQueue(.main))
        generation &+= 1
        let gen = generation
        guard let p = player, p.isPlaying else { return }
        fadingOut = true
        p.setVolume(0, fadeDuration: fade)
        DispatchQueue.main.asyncAfter(deadline: .now() + fade + 0.05) { [weak self] in
            guard let self, self.generation == gen else { return }
            self.fadingOut = false
            self.player?.stop()
        }
    }

    var isPlaying: Bool { player?.isPlaying == true }

    private func bed() -> AVAudioPlayer? {
        if let p = player { return p }
        guard let url = EffectsResources.url(Self.resource, "wav"),
              let p = try? SoundManager.player(contentsOf: url) else {
            overlayError("\(Self.resource).wav not found")
            return nil
        }
        p.numberOfLoops = -1
        p.prepareToPlay()
        player = p
        return p
    }
}

extension EmojiAnimator {
    /// 🎉 One party-popper shot, now (`/effect/party-popper`). Silent: tile #88
    /// strikes its pop and this together at its `PopperPacer` slot
    /// (`EffectsEngine.playSound`). Untracked and stackable: see `PartyPopper`.
    func showPartyPopper(_ shot: PartyPopper.Shot = .random()) {
        let scale = NSScreen.screens.first?.backingScaleFactor ?? 2.0
        let stage = stageLayer
        let (layer, duration) = PartyPopper.makeLayer(bounds: stage.bounds, scale: scale, shot: shot)
        stage.addSublayer(layer)
        PopperCheer.shared.hold(for: duration)
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak layer] in
            layer?.removeFromSuperlayer()
        }
    }
}
