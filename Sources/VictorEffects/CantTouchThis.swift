import AppKit

/// ✋ Tile #35 (`35_cant_touch_this.mp3`, MC Hammer): **the pointer IS a stop
/// hand**, the real cursor is hidden and the sign rides the mouse, centred on it.
///
/// - **The hand blinks with the song** (Victor, 2026-12-09): it stays lit for as
///   long as "Can't touch this" is being sung (three times in the clip,
///   `phraseWindows`), and once the "ta na na na" beat drops it blinks on it —
///   lit on the heavy beats, one blink per two beats, as the stamps did on
///   2026-10-31. One keyframe animation over the whole clip with ONE absolute
///   `beginTime` (when the clip is heard), so the blink cannot drift from the song.
/// - **The wheel sizes it** (same day, replacing the click stamps): scroll up =
///   bigger, down = smaller, from its drawn size (the minimum) up to 3×. Every
///   run starts at the drawn size again.
/// - **No more stamps**: a click is still *taken from the app underneath* — the
///   joke is that the desktop can't be touched — but leaves nothing behind.
/// - Lives for the clip, Escape ends it early, a re-press or stop-all too.
///
/// The picture is the lit frame of Wikimedia's *Blinking Stop hand.gif*
/// (CC BY-SA 3.0, `Resources/CREDITS.md`); the GIF's own blink (1 s on, 1 s off)
/// knows nothing of the song, so the blink is drawn here instead.
///
/// Not a `trackEffect` client, for the chainsaw's reason: it owns a follow
/// timer, a tap swallowing clicks and a hidden system cursor, which a generic
/// sweep of `activeEffects` would strand.
final class CantTouchThisSession {

    // MARK: Tuning (pure, asserted in CantTouchThisTests)

    /// The sign's width on screen. 120 pt = the GIF's 240 px at Retina 2×, so
    /// it is drawn pixel for pixel.
    static let signWidth: CGFloat = 120
    static let clip = "35_cant_touch_this.mp3"
    /// The clip's beat grid, measured off the mp3 (librosa onset strength,
    /// 2026-10-30): 133 BPM, steady drum machine, first beat 0.355 s in. A
    /// re-cut clip needs these measured again.
    static let beatPeriod: Double = 0.451
    static let firstBeat: Double = 0.355
    /// A blink on the beat lasts this many beats: lit one beat, dark the next
    /// (2026-10-31: one blink a beat read as frantic on the desktop).
    static let beatsPerBlink = 2
    /// The first heavy beat: sampled on the grid, the sub-150 Hz energy is
    /// 2–4× higher on the odd beats (0.81, 1.71, 2.61 … s) than on the even
    /// ones, so the hand is lit on those and dark on the light ones between.
    static let heavyFirstBeat: Double = firstBeat + beatPeriod
    /// Where Hammer sings "Can't touch this", from the caption timing
    /// (`tools/caption-words.json`: first word 0.06 / 3.71 / 7.33 s, last word
    /// 0.47 / 4.17 / 7.78 s, plus the word's tail). The hand is lit through each
    /// of them whatever the beat does.
    static let phraseWindows: [ClosedRange<Double>] = [0.0...0.80, 3.60...4.47, 7.25...8.08]
    /// What the dark half of a blink leaves of the hand: a ghost, so the
    /// presenter does not lose the pointer while the real cursor is hidden.
    static let darkOpacity: Float = 0.15
    /// The wheel's range, as a multiple of the drawn size: never smaller than it
    /// is drawn, up to three times that.
    static let minScale: CGFloat = 1
    static let maxScale: CGFloat = 3
    /// One wheel notch.
    static let scaleStep: CGFloat = 1.10
    /// A trackpad's pixels are summed into notches of this many points.
    static let pixelsPerNotch: CGFloat = 12
    static let fadeOut: Double = 0.35
    /// The clip's length if it cannot be read from `soundsDir`.
    static let fallbackDuration: Double = 8.9
    /// Above the fireball's 9 350, so a hand over a fire is seen.
    static let zPosition: CGFloat = 9_400

    static func clampScale(_ scale: CGFloat) -> CGFloat { min(maxScale, max(minScale, scale)) }

    /// Is the hand lit `t` seconds into the clip? Lit through every phrase, and
    /// before the first heavy beat (the opening phrase runs into it); after that
    /// lit on the heavy beats, dark on the light ones.
    static func isLit(at t: Double) -> Bool {
        if phraseWindows.contains(where: { $0.contains(t) }) { return true }
        guard t >= heavyFirstBeat else { return true }
        let beat = Int(((t - heavyFirstBeat) / beatPeriod).rounded(.down))
        return beat % beatsPerBlink == 0
    }

    /// The clip cut into runs of the same state: `start` is when it begins.
    /// Boundaries are the phrase edges and every beat; each run's state is read
    /// at its middle, then equal neighbours are merged.
    static func litSchedule(duration: Double) -> [(start: Double, lit: Bool)] {
        var edges: Set<Double> = [0]
        for w in phraseWindows { edges.insert(w.lowerBound); edges.insert(w.upperBound) }
        var t = heavyFirstBeat
        while t < duration { edges.insert(t); t += beatPeriod }
        let cuts = edges.filter { $0 >= 0 && $0 < duration }.sorted()
        var out: [(start: Double, lit: Bool)] = []
        for (i, start) in cuts.enumerated() {
            let end = i + 1 < cuts.count ? cuts[i + 1] : duration
            let lit = isLit(at: (start + end) / 2)
            if out.last?.lit != lit { out.append((start, lit)) }
        }
        return out
    }

    /// The whole blink as one discrete keyframe animation, `duration` long,
    /// starting at the absolute `beginTime`. Each state is a clean on/off like the
    /// GIF's, never a cross-fade. `.both` so it holds its first value while the
    /// clip is still on its way to the speaker.
    static func beatAnimation(beginTime: CFTimeInterval, duration: Double) -> CAKeyframeAnimation {
        let schedule = litSchedule(duration: duration)
        let anim = CAKeyframeAnimation(keyPath: "opacity")
        anim.values = schedule.map { $0.lit ? Float(1) : darkOpacity }
        anim.keyTimes = schedule.map { NSNumber(value: $0.start / duration) } + [1]
        anim.calculationMode = .discrete
        anim.duration = duration
        anim.beginTime = beginTime
        anim.fillMode = .both
        anim.isRemovedOnCompletion = false
        return anim
    }

    // MARK: State

    private let hostLayer: CALayer
    private let mousePoint: () -> CGPoint
    private let image: CGImage
    private let drawnSize: CGSize
    private var pointer: CALayer?
    private var timer: Timer?
    /// The wheel's size, a multiple of `drawnSize` (`minScale`…`maxScale`).
    /// A new session starts at `minScale`: the hand comes back at its drawn size
    /// every time the effect is restarted.
    private var scale: CGFloat = CantTouchThisSession.minScale
    private var scrollAccum: CGFloat = 0
    private var hidCursor = false
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var swallowingPress = false
    private var ended = false
    /// Called once, after the last layer is gone and the cursor is back.
    var onEnded: (() -> Void)?

    var isRunning: Bool { !ended }

    init?(hostLayer: CALayer, mousePoint: @escaping () -> CGPoint) {
        guard let url = EffectsResources.url("stop-hand", "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            overlayError("stop-hand.png not found in bundle")
            return nil
        }
        self.hostLayer = hostLayer
        self.mousePoint = mousePoint
        self.image = image
        self.drawnSize = CGSize(width: Self.signWidth,
                                height: Self.signWidth * CGFloat(image.height) / CGFloat(image.width))
    }

    /// The box the hand is drawn in now: the drawn size times the wheel's scale.
    private var currentSize: CGSize {
        CGSize(width: drawnSize.width * scale, height: drawnSize.height * scale)
    }

    func start(duration: Double, heardIn: Double = 0) {
        let now = CACurrentMediaTime()
        let sign = makeSign()
        EmojiAnimator.fitPointerSprite(sign, base: currentSize)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sign.position = mousePoint()
        hostLayer.addSublayer(sign)
        CATransaction.commit()
        pointer = sign
        // The blink is the clip's, from the moment the clip is HEARD.
        sign.add(Self.beatAnimation(beginTime: sign.convertTime(now + heardIn, from: nil), duration: duration),
                 forKey: "beat")

        EmojiAnimator.armBackgroundCursorHiding()
        NSCursor.hide()
        CGDisplayHideCursor(CGMainDisplayID())
        hidCursor = true

        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] t in
            guard let self, self.timer === t, let sign = self.pointer else { t.invalidate(); return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            sign.position = self.mousePoint()
            EmojiAnimator.fitPointerSprite(sign, base: self.currentSize)
            CATransaction.commit()
        }
        startInputCapture()
        // The self-termination rule: the clip's length is the end, whatever
        // the tablet does or doesn't report — counted from when it is heard.
        DispatchQueue.main.asyncAfter(deadline: .now() + heardIn + duration) { [weak self] in
            self?.stop()
        }
        effectsInfo("✋ can't touch this — up for \(String(format: "%.1f", duration)) s, heard in \(Int(heardIn * 1000)) ms")
    }

    private func makeSign() -> CALayer {
        let layer = CALayer()
        layer.bounds = CGRect(origin: .zero, size: drawnSize)
        layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer.contents = image
        layer.contentsGravity = .resizeAspect
        layer.zPosition = Self.zPosition
        return layer
    }

    /// The wheel: `notches` > 0 grows the hand, < 0 shrinks it, within
    /// `minScale`…`maxScale`. Bounds, not transform, so `fitPointerSprite` keeps
    /// owning the size under screen zoom; the 60 Hz timer applies it.
    private func resize(byNotches notches: Int) {
        guard notches != 0 else { return }
        scale = Self.clampScale(scale * pow(Self.scaleStep, CGFloat(notches)))
    }

    /// Idempotent: Escape, the clip's end, the tablet's stop, a re-press and
    /// stop-all all land here.
    func stop(fade: Double = CantTouchThisSession.fadeOut) {
        guard !ended else { return }
        ended = true
        timer?.invalidate(); timer = nil
        stopInputCapture()
        let layers = [pointer].compactMap { $0 }
        pointer = nil

        let teardown = { [weak self] in
            for layer in layers { layer.removeAllAnimations(); layer.removeFromSuperlayer() }
            guard let self else { return }
            if self.hidCursor {
                NSCursor.unhide()
                CGDisplayShowCursor(CGMainDisplayID())
                self.hidCursor = false
            }
            effectsInfo("✋ can't touch this — put away")
            self.onEnded?()
        }
        guard fade > 0, !layers.isEmpty else { teardown(); return }
        for layer in layers {
            // Fades from wherever the beat left it, without the beat on top.
            let from = layer.presentation()?.opacity ?? 1
            layer.removeAnimation(forKey: "beat")
            let fadeOut = CABasicAnimation(keyPath: "opacity")
            fadeOut.fromValue = from
            fadeOut.toValue = 0
            fadeOut.duration = fade
            fadeOut.fillMode = .forwards
            fadeOut.isRemovedOnCompletion = false
            layer.add(fadeOut, forKey: "fadeOut")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + fade, execute: teardown)
    }

    // MARK: The tap — the AK-47's rule (`minigunMouseDecision`), reused as is

    private func startInputCapture() {
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
            | CGEventMask(1 << CGEventType.leftMouseDown.rawValue)
            | CGEventMask(1 << CGEventType.leftMouseDragged.rawValue)
            | CGEventMask(1 << CGEventType.leftMouseUp.rawValue)
            | CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let session = Unmanaged<CantTouchThisSession>.fromOpaque(refcon).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = session.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                return Unmanaged.passUnretained(event)
            }
            if type == .keyDown {
                guard CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode)) == 53 else {   // Esc
                    return Unmanaged.passUnretained(event)
                }
                // Here and not in `stop()`: that one also runs for an old session a
                // new press replaces, and would take the NEW press's clip with it.
                DispatchQueue.main.async {
                    session.stop()
                    SoundManager.shared.stopWherever(CantTouchThisSession.clip)
                }
                return nil
            }
            if type == .scrollWheel {
                // ⌘-scroll (terminal font zoom) and ⌥-scroll (screen zoom) keep
                // working: the wheel is ours only when it is bare.
                if event.flags.contains(.maskCommand) || event.flags.contains(.maskAlternate) {
                    return Unmanaged.passUnretained(event)
                }
                session.handleScroll(event)
                return nil   // consume: the hand is being sized, not the app below scrolled
            }
            let phase: EmojiAnimator.MinigunMousePhase = type == .leftMouseDown ? .down
                : type == .leftMouseUp ? .up : .dragged
            switch EmojiAnimator.minigunMouseDecision(phase, armed: session.pointer != nil,
                                                      swallowingPress: session.swallowingPress) {
            case .pullTrigger:
                // Taken, and nothing left behind: the desktop can't be touched.
                session.swallowingPress = true
                return nil
            case .releaseTrigger:
                session.swallowingPress = false
                return nil
            case .moveOnly:
                // A drag of a press we took: still moves the pointer (and the
                // sign on it), never reaches the app as half a click.
                event.type = .mouseMoved
                return Unmanaged.passUnretained(event)
            case .pass:
                return Unmanaged.passUnretained(event)
            }
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                          options: .defaultTap, eventsOfInterest: mask,
                                          callback: callback, userInfo: refcon) else {
            overlayError("✋ could not install the click tap (Accessibility?) — the wheel and Esc won't reach the hand")
            return
        }
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        tapSource = src
    }

    /// Runs on the main run loop (the tap's source lives there). A mouse wheel
    /// is a notch per event; a trackpad's pixels are summed into notches.
    fileprivate func handleScroll(_ event: CGEvent) {
        var notches = 0
        if event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0 {
            scrollAccum += CGFloat(event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1))
            while scrollAccum >= Self.pixelsPerNotch { notches += 1; scrollAccum -= Self.pixelsPerNotch }
            while scrollAccum <= -Self.pixelsPerNotch { notches -= 1; scrollAccum += Self.pixelsPerNotch }
        } else {
            let dy = event.getDoubleValueField(.scrollWheelEventDeltaAxis1)   // + up, - down
            if dy > 0 { notches = 1 } else if dy < 0 { notches = -1 }
        }
        resize(byNotches: notches)
    }

    private func stopInputCapture() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        tap = nil
        tapSource = nil
        swallowingPress = false
        scrollAccum = 0
    }
}
