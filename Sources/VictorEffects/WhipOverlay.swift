import AppKit
import Foundation

/// Fullscreen overlay that hosts the "🔥 Whip Claude" feature — the OpenWhip
/// experience ported to native Swift/AppKit.
///
/// While active:
///   • a physics whip (WhipPhysics) follows the cursor across the screen,
///   • a fast left-right flick **cracks** the whip (one of 5 sounds),
///   • a **click** cracks it too — and types nothing (2026-11-11; until then
///     it fired `WhipMacro`: Ctrl+C + "FASTER" + Return at the focused app),
///   • a **right-click** says the last thank-you still on screen out loud and
///     writes its country under it (`WhipVoice`),
///   • Esc (or unchecking the menu item) dismisses it.
///
/// Deliberately self-contained: it tracks the mouse by polling
/// `NSEvent.mouseLocation` each frame and captures clicks/Esc via its own panel
/// + `NSEvent` monitors, so it does NOT touch the global event tap — the
/// Mouse-5 → mute path stays completely untouched.
final class WhipController {

    /// Called when the user presses Esc — AppDelegate uses this to also uncheck
    /// the menu item so UI state stays consistent.
    var onEscape: (() -> Void)?

    /// Fired on every show (true) / hide (false) so the event tap knows when to
    /// let the Enter-button crack the whip (see `forceCrack`).
    var onVisibilityChanged: ((Bool) -> Void)?

    /// Fired on **every** crack, whatever made it — a real flick, Return, the
    /// thumb buttons or `/effect/whip/crack`. The whip has no idea what listens
    /// (nobody since 2026-10-16: the claude-peek mascot now jumps on a HIT, via
    /// `onRope`), which is why this is a callback and not a direct call into
    /// the animator: the overlay stays a rope and a sound.
    var onCrack: (() -> Void)?

    /// Fired every frame with the rope's links in **global framebuffer points**
    /// (handle first) and how far each moved this frame, in the whip's own
    /// points — so a listener can tell what the rope actually touched. The
    /// claude-peek mascot jumps only when it is hit (`EmojiAnimator.whipLash`).
    var onRope: ((_ points: [CGPoint], _ speeds: [CGFloat]) -> Void)?

    private var panel: WhipPanel?
    private var view: WhipView?
    private var physics: WhipPhysics?
    private var displayTimer: Timer?
    private var screenFrame: NSRect = .zero
    /// The display the whip is on, whose ⌥-scroll zoom it follows.
    private var screen: NSScreen?
    /// The slice of `screenFrame` on the glass that the panel was last mapped
    /// into (`ZoomedPanel`). The pointer is converted with this SAME rect each
    /// frame, so the rope's handle and the window can never disagree by a pan.
    private var appliedVisible: CGRect = .zero
    /// The real arrow is hidden while the whip is up — the handle IS the
    /// pointer (Victor, 2026-10-20).
    private var cursorHide: CursorHide?

    private var escGlobalMonitor: Any?
    private var escLocalMonitor: Any?

    private var lastForceCrackMs = 0.0
    private var suppressNaturalCrackUntilMs = 0.0
    /// Scripted handle positions (view coords) consumed one per frame — a fake
    /// fast mouse sweep that cracks the whip on a button press (see forceCrack).
    private var flickQueue: [CGPoint] = []

    /// Handle-offset profile of the scripted flick, as fractions of `peak`:
    /// accelerate out, then snap back to the start (seamless hand-off to the
    /// real cursor). ~8 frames ≈ 130 ms — a quick, whip-worthy flick.
    private static let flickProfile: [Double] = [0.0, 0.45, 0.85, 1.0, 0.7, 0.35, 0.12, 0.0]
    private static let flickPeakMin = 140.0   // min sweep distance (px)
    private static let flickPeakMax = 460.0   // max sweep distance (px)

    static let crackSounds = ["whip_A.mp3", "whip_B.mp3", "whip_C.mp3", "whip_D.mp3", "whip_E.mp3"]

    /// Seconds of built-in lead-in before each sample's actual SNAP (measured at
    /// -18 dB, minus a ~10ms pre-roll so the attack stays punchy). We seek each
    /// crack player here so its transient bangs the instant the whip visually
    /// cracks — otherwise whip_B/D bury the snap behind ~140-170ms of wind-up
    /// swish and the crack you hear trails the visual by that much, at random.
    static let crackOnset: [String: TimeInterval] = [
        "whip_A.mp3": 0.0,
        "whip_B.mp3": 0.13,
        "whip_C.mp3": 0.0,
        "whip_D.mp3": 0.155,
        "whip_E.mp3": 0.06,
    ]

    /// The crack rides the **tablet's** volume wedge like every soundboard
    /// sound — one knob for everything the room hears — but at 64% of it: at
    /// the wedge's full level the crack is loud enough to genuinely startle the
    /// audience, which is not the joke we're going for. (Was 80%; still too
    /// loud in the room, cut by another fifth on 1 Oct 2026.)
    private static let crackVolumeFactor: Float = 0.64

    /// Play a random crack sample, seeked to its snap onset and with no BT delay
    /// (the overlay keeps the A2DP link warm), so the crack lands as tightly as
    /// possible on the on-screen crack.
    private func playCrack() {
        let now = CACurrentMediaTime()
        guard now >= silentUntil, now - lastCrackSound >= Self.crackSoundGap,
              let sound = Self.crackSounds.randomElement() else { return }
        lastCrackSound = now
        let volume = SoundManager.shared.currentTabletVolume * Self.crackVolumeFactor
        SoundManager.shared.playOverlapping(
            sound, volume: volume, bluetoothCompensated: false, startAt: Self.crackOnset[sound] ?? 0)
    }

    /// A crack and a hit within this long of each other are one blow, and sound once.
    static let crackSoundGap: CFTimeInterval = 0.25
    private var lastCrackSound: CFTimeInterval = 0
    /// A right click's lash is silent to its end — not even a hit on Clawd
    /// cracks — so the word is the only thing heard (`lashAndSay`).
    private var silentUntil: CFTimeInterval = 0
    /// How long a right click's lash stays silent: the scripted flick and the
    /// natural-crack suppression after it.
    static let silentLashSeconds: CFTimeInterval = 0.5

    /// The rope hit something on screen (Clawd, sparks flying): it sounds like a
    /// crack even when the tip never snapped. A fast swipe straight through him
    /// showed the sparks in silence (Victor, 2026-10-31: *"s-a văzut scânteia …
    /// nu s-a auzit niciun zgomot"*). A real crack in the same lash is folded
    /// into this one by `crackSoundGap`, whichever comes first.
    func struck() { playCrack() }

    /// **The one funnel every crack passes through**, scripted or natural: sound
    /// first, then whoever is listening. Both callers used to call `playCrack()`
    /// directly, and a second thing to do per crack would have had to be
    /// remembered at two sites — exactly the divergence this exists to prevent.
    /// `owesPlea` is false for a crack the physics found on its own: moving the
    /// mouse is not asking for anything (2026-11-27, Victor: *"when I just move
    /// it, there should be no thank you words"*). Only a deliberate crack — a
    /// click, Return, a thumb button — throws a word.
    private func cracked(owesPlea: Bool = true) {
        playCrack()
        lastCrackMs = nowMs()
        if owesPlea { pleaOwed = true }
        onCrack?()
    }

    // MARK: - Pleas

    /// A crack owes the room one polite word, thrown off the TIP. It is owed
    /// rather than thrown here because a Return/thumb crack passes through the
    /// funnel *before* its scripted flick, while the tip still hangs by the
    /// pointer — `tick` pays it on the frame the rope actually snaps, or when
    /// the flick runs out, whichever comes first.
    private var pleaOwed = false
    /// While a plea is owed: where the handle and tip were on the frame the
    /// tip moved fastest — the lash. A scripted flick often ends without a
    /// snap, and by then the tip has swung back to the pointer, so the word is
    /// thrown from here rather than from wherever the tip happens to be.
    private var pleaLash: (speed: Double, handle: CGPoint, tip: CGPoint, heading: CGVector)?
    private var pleaBag = WhipPleas.Bag()
    /// A right click lashed the whip: the word this lash throws is the one
    /// said out loud (`lashAndSay`).
    private var sayOwedPlea = false
    /// When the last crack was heard — the voice waits for it (`sayAfterCrackMs`).
    private var lastCrackMs = 0.0
    /// The voice starts this long after the crack, so the crack is heard first
    /// and then the word, never on top of each other (2026-11-17).
    static let sayAfterCrackMs = 400.0
    /// The handle's last `WhipPleas.headingWindowMs` of positions: where the
    /// pointer was heading when the rope snapped, which is where the word goes.
    private var handleTrail: [(ms: Double, at: CGPoint)] = []

    private var heading: CGVector {
        guard let first = handleTrail.first, let last = handleTrail.last else { return .zero }
        return CGVector(dx: last.at.x - first.at.x, dy: last.at.y - first.at.y)
    }

    private func throwPlea(now: Double) {
        pleaOwed = false
        let lash = pleaLash
        pleaLash = nil
        guard let view, let handle = physics?.points.first, let tip = physics?.points.last else { return }
        let from = lash.map { ($0.handle, $0.tip, $0.heading) }
            ?? (CGPoint(x: handle.x, y: handle.y), CGPoint(x: tip.x, y: tip.y), heading)
        let text = pleaBag.next()
        let launch = WhipPleas.launchPoint(handle: from.0, tip: from.1, heading: from.2)
        // Never on top of a word still flying (2026-11-27, Victor: *"the labels
        // should never overlap each other as they show up"*): the nearest spot
        // whose whole flight stays clear of what the others have left of theirs.
        let taken = view.pleas.map { WhipPleas.track(of: $0, now: now, in: view.bounds) }
        let at = WhipPleas.freeSpot(
            near: launch, footprint: WhipPleas.footprint(text, explained: sayOwedPlea),
            avoiding: taken, in: view.bounds)
        var plea = WhipView.Plea(text: text, at: at, bornMs: now)
        if sayOwedPlea {
            sayOwedPlea = false
            plea.explainedMs = now
            let wait = max(0, lastCrackMs + Self.sayAfterCrackMs - now) / 1000
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { WhipVoice.speak(text) }
        }
        view.pleas.append(plea)
    }

    /// The ROPE is up. The panel can outlive it for a moment: the words
    /// already thrown finish their flight on it after `hide()`.
    var isShowing: Bool { physics != nil }

    /// Monotonic milliseconds for deterministic-style timing (grace/cooldown).
    private func nowMs() -> Double { ProcessInfo.processInfo.systemUptime * 1000.0 }

    // MARK: - Show / hide

    /// Show the whip overlay on the screen under the cursor. Keystrokes are sent
    /// to whatever app currently has keyboard focus at click time — the panel is
    /// non-activating, so showing it never steals focus and there is no app to
    /// re-activate (and no stale menu-open snapshot to chase).
    func show() {
        guard !isShowing else { return }

        let screen = screenUnderMouse()
        // Words still flying from the last whip keep flying on the new panel —
        // on the same screen; elsewhere they would jump, so they go.
        let carried = self.screen == screen ? view?.pleas ?? [] : []
        tearDownPanel()
        self.screen = screen
        screenFrame = screen.frame

        let p = WhipPanel(screenFrame: screenFrame)
        let v = WhipView(frame: NSRect(origin: .zero, size: screenFrame.size))
        v.pleas = carried
        v.onMouseDown = { [weak self] in self?.crackOnly() }
        v.onRightMouseDown = { [weak self] in self?.lashAndSay() }
        p.contentView = v
        // Before the first pointer read: the spawn below converts the pointer
        // with the slice this places the panel on.
        appliedVisible = .null
        placeForZoom(p)

        let sim = WhipPhysics(width: Double(screenFrame.width), height: Double(screenFrame.height))
        let mouse = viewPoint(forGlobal: VisibleCursor.location)
        sim.spawn(mouseX: Double(mouse.x), mouseY: Double(mouse.y), now: nowMs())
        v.points = sim.points

        panel = p
        view = v
        physics = sim

        p.orderFrontRegardless()
        cursorHide = CursorHide()

        // On Bluetooth output, keep the A2DP amp continuously warm for the whole
        // time the whip is on screen. A crack can fire at any instant, so rather
        // than delay each crack sound to cover BT spin-up (which would trail it
        // behind the visual crack), we warm the link now and play cracks with no
        // delay — they stay in sync with the on-screen crack. No-op off Bluetooth.
        BluetoothOutput.startContinuousWarm()

        installEscMonitors()
        startTimer()
        WhipVoice.prefetch()
        onVisibilityChanged?(true)
    }

    /// Takes the rope down. The words it already threw stay up to the end of
    /// their own clock (2026-10-21, Victor: *"if I cancel the whip, the label
    /// should still be there for people to have fun"*), on a panel that no
    /// longer catches clicks; `tick` takes the panel away with the last one.
    /// `keepingPleas: false` is the emergency stop's — 🛑 clears them too.
    func hide(keepingPleas: Bool = true) {
        let wasShowing = isShowing
        removeEscMonitors()
        BluetoothOutput.stopContinuousWarm()
        cursorHide?.release()
        cursorHide = nil
        physics = nil
        flickQueue = []
        pleaOwed = false
        sayOwedPlea = false
        pleaLash = nil
        handleTrail = []
        if keepingPleas, let panel, let view, !view.pleas.isEmpty {
            panel.ignoresMouseEvents = true
            view.points = []
            view.needsDisplay = true
        } else {
            tearDownPanel()
        }
        if wasShowing { onVisibilityChanged?(false) }
    }

    private func tearDownPanel() {
        displayTimer?.invalidate()
        displayTimer = nil
        panel?.orderOut(nil)
        panel = nil
        view = nil
        screen = nil
    }

    /// Crack the whip programmatically — driven by the Enter-button (or Return
    /// key) while the overlay is up. Rather than nudge the physics directly, it
    /// *pretends you flicked the mouse*: it scripts a fast horizontal sweep of
    /// the handle (toward whichever side of the screen has more room) that the
    /// real physics whips into a genuine crack, and plays a crack sound. The
    /// sweep returns to the cursor so control hands back seamlessly. Debounced
    /// so a press seen as both a key and a mouse event cracks only once.
    func forceCrack(owesPlea: Bool = true) {
        guard isShowing else { return }
        let now = nowMs()
        if now - lastForceCrackMs < 160 { return }
        lastForceCrackMs = now
        cracked(owesPlea: owesPlea)
        suppressNaturalCrackUntilMs = now + 500
        startScriptedFlick()
    }

    /// Build the fake mouse sweep: from the cursor, out toward the side with
    /// more space and back, following `flickProfile`.
    private func startScriptedFlick() {
        let start = viewPoint(forGlobal: VisibleCursor.location)
        let w = Double(screenFrame.width)
        let spaceRight = w - Double(start.x)
        let spaceLeft = Double(start.x)
        let dir: Double = spaceRight >= spaceLeft ? 1.0 : -1.0   // flick toward more room
        let room = Swift.max(spaceRight, spaceLeft) - 40.0
        let peak = Swift.min(Self.flickPeakMax, Swift.max(Self.flickPeakMin, room))
        flickQueue = Self.flickProfile.map { frac in
            CGPoint(x: start.x + CGFloat(dir * peak * frac), y: start.y)
        }
    }

    // MARK: - Frame loop

    private func startTimer() {
        let t = Timer(timeInterval: 1.0 / 60.0, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        displayTimer = t
    }

    @objc private func tick() {
        guard let view else { return }
        if let panel { placeForZoom(panel) }
        let now = nowMs()
        guard let physics else {
            // The rope is down; only its last words are still flying.
            view.pleas.removeAll { !WhipPleas.isAlive($0, now: now) }
            if view.pleas.isEmpty { tearDownPanel(); return }
            view.nowMs = now
            view.needsDisplay = true
            return
        }
        cursorHide?.reassertNearEdge(pointer: VisibleCursor.location, screen: screenFrame)
        // A scripted flick (forceCrack) drives the handle for a few frames to
        // imitate a fast mouse sweep; otherwise follow the real cursor.
        let m = flickQueue.isEmpty ? viewPoint(forGlobal: VisibleCursor.location) : flickQueue.removeFirst()
        physics.setMouse(Double(m.x), Double(m.y))
        handleTrail.append((now, m))
        handleTrail.removeAll { now - $0.ms > WhipPleas.headingWindowMs }
        let didCrack = physics.update(now: now)
        // Announce the natural crack — but not during a scripted flick, whose
        // own forceCrack already announced one (avoid doubling).
        if didCrack && now > suppressNaturalCrackUntilMs {
            cracked(owesPlea: false)
        }
        if pleaOwed, let handle = physics.points.first, let tip = physics.points.last {
            let speed = ((tip.x - tip.px) * (tip.x - tip.px) + (tip.y - tip.py) * (tip.y - tip.py)).squareRoot()
            if speed > (pleaLash?.speed ?? -1) {
                pleaLash = (speed, CGPoint(x: handle.x, y: handle.y), CGPoint(x: tip.x, y: tip.y), heading)
            }
        }
        if pleaOwed && (didCrack || flickQueue.isEmpty) { throwPlea(now: now) }
        view.pleas.removeAll { !WhipPleas.isAlive($0, now: now) }
        view.nowMs = now
        view.points = physics.points
        view.needsDisplay = true
        if let onRope, let panel { reportRope(physics.points, view: view, panel: panel, to: onRope) }
    }

    /// The view's points go through AppKit's own conversion, which knows the
    /// ⌥-scroll shrink (`ZoomedPanel` keeps the design size as the bounds) and
    /// the flip, so the listener gets where each link really is on the screen.
    private func reportRope(_ points: [WhipPhysics.Point], view: NSView, panel: NSPanel,
                            to listener: ([CGPoint], [CGFloat]) -> Void) {
        guard !points.isEmpty else { return }
        var global: [CGPoint] = []
        var speeds: [CGFloat] = []
        global.reserveCapacity(points.count)
        speeds.reserveCapacity(points.count)
        for p in points {
            let inWindow = view.convert(NSPoint(x: p.x, y: p.y), to: nil)
            global.append(panel.convertPoint(toScreen: inWindow))
            speeds.append(CGFloat(((p.x - p.px) * (p.x - p.px) + (p.y - p.py) * (p.y - p.py)).squareRoot()))
        }
        listener(global, speeds)
    }

    // MARK: - Input

    /// The two buttons split what one click used to do (2026-12-14, Victor:
    /// *"ori biciu, ori mulțumesc. Să fie alternativ. Butonul stâng: biciul.
    /// Butonul drept să termin cu câte o frază"*):
    /// - LEFT: the whip alone — lash, crack sound, no word.
    /// - RIGHT: the same lash in silence, then the word, shown with its
    ///   country and said out loud in its own language.
    /// From 2026-11-27 to 12-14 the left click did both and the right did
    /// nothing. Nothing is typed into the focused app (2026-11-11). Only while
    /// the whip is up: put away, the panel lets clicks through.
    private func crackOnly() {
        forceCrack(owesPlea: false)
    }

    private func lashAndSay() {
        guard isShowing else { return }
        // Silenced before the lash, so `cracked()` stays the one funnel and
        // `playCrack` itself refuses. A debounced click lashes nothing, and its
        // silence only covers a crack that already sounded.
        if nowMs() - lastForceCrackMs >= 160 {
            silentUntil = CACurrentMediaTime() + Self.silentLashSeconds
        }
        sayOwedPlea = true
        forceCrack()
        // Debounced (a crack 160 ms ago) and that crack's word already thrown:
        // nothing to say, and nothing left owed for a later flick.
        if !pleaOwed { sayOwedPlea = false }
    }

    private func installEscMonitors() {
        escGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Esc
                DispatchQueue.main.async { self?.onEscape?() }
            }
        }
        escLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.onEscape?()
                return nil
            }
            return event
        }
    }

    private func removeEscMonitors() {
        if let m = escGlobalMonitor { NSEvent.removeMonitor(m); escGlobalMonitor = nil }
        if let m = escLocalMonitor { NSEvent.removeMonitor(m); escLocalMonitor = nil }
    }

    // MARK: - Geometry

    private func screenUnderMouse() -> NSScreen {
        let loc = VisibleCursor.location
        return NSScreen.screens.first { $0.frame.contains(loc) }
            ?? NSScreen.main
            ?? NSScreen.screens.first!
    }

    /// Convert a global (y-up) screen point to the flipped overlay view's space
    /// (origin top-left, y-down) — matching the physics/HTML-canvas coordinates.
    ///
    /// Under ⌥-scroll zoom the view's space is the GLASS: the panel covers only
    /// the slice on the glass and its view keeps the whole screen's size as its
    /// bounds, so the point is first taken to where it is seen on the unzoomed
    /// screen. At rest that step is the identity.
    private func viewPoint(forGlobal g: NSPoint) -> CGPoint {
        Self.viewPoint(forGlobal: g, screen: screenFrame, visible: appliedVisible)
    }

    /// Pure half of `viewPoint`, for the tests.
    static func viewPoint(forGlobal g: NSPoint, screen: CGRect, visible: CGRect) -> CGPoint {
        let d = ZoomedPanel.designPoint(g, screen: screen, visible: visible)
        return CGPoint(x: d.x - screen.minX, y: screen.maxY - d.y)
    }

    /// Keep the panel on the slice that is on the glass, shrunk by the zoom, so
    /// the rope is the thickness and length it is unzoomed (`ZoomedPanel`).
    /// Called every frame from `tick` — the pointer that pans the zoom is the
    /// pointer that swings the whip — and a no-op while the slice holds still.
    /// The physics never learns about the zoom: it runs on the whole screen's
    /// size, which is what the view's bounds stay.
    private func placeForZoom(_ panel: NSPanel) {
        let slice = ZoomedPanel.visible(on: screen, fallback: screenFrame)
        guard slice != appliedVisible else { return }
        appliedVisible = slice
        ZoomedPanel.apply(panel,
                          frame: ZoomedPanel.frame(design: screenFrame, screen: screenFrame, visible: slice),
                          designSize: screenFrame.size)
    }
}

// MARK: - Panel

/// Transparent, borderless, always-on-top, non-activating panel. Interactive
/// (receives clicks) but never becomes key — so keyboard focus stays on the
/// terminal and the Ctrl+C macro reaches it.
final class WhipPanel: NSPanel {
    init(screenFrame: NSRect) {
        super.init(
            contentRect: screenFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = false // we poll NSEvent.mouseLocation each frame
        hidesOnDeactivate = false
        // NOT `isFloatingPanel = true`: its setter resets `level` to `.floating`
        // (3), and set after the line below it quietly sank the whip under the
        // ⌥⇧ zoom's `.screenSaver` window — the rope vanished the moment the
        // zoom's first frame came in (2026-10-19). Every window of ours sits at
        // `EffectsLevel`; `WhipPanelLevelTests` holds this one to it.
        level = EffectsLevel.overlay
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - View (Core Graphics whip rendering)

/// Renders the whip from `points` using the same Catmull-Rom → cubic-Bézier
/// spline + white-halo/dark-core styling as OpenWhip's overlay.html `draw()`.
private final class WhipView: NSView {

    var points: [WhipPhysics.Point] = []
    var onMouseDown: (() -> Void)?
    var onRightMouseDown: (() -> Void)?

    /// A polite word thrown off the tip on a crack (`WhipPleas`), in view
    /// coords. Each one dies on its own clock — `tick` prunes it at `lifeMs`.
    typealias Plea = WhipPleas.Plea
    var pleas: [Plea] = []
    var nowMs = 0.0

    // Visual constants (the non-physics fields of overlay.html's `P`).
    private let lineWidthHandle: CGFloat = 7
    private let lineWidthTip: CGFloat = 5
    private let outlineWidth: CGFloat = 3
    private let handleExtraWidth: CGFloat = 5
    private let handleThickSegments = 2

    override var isFlipped: Bool { true }       // origin top-left, y down (matches physics)
    override var wantsDefaultClipping: Bool { false }

    // Deliver the click even though the panel isn't the active window.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onMouseDown?() }
    /// Caught here rather than left to `menu(for:)`: a right click on the whip
    /// is the polite lash (`WhipController.lashAndSay`), never a context menu.
    override func rightMouseDown(with event: NSEvent) { onRightMouseDown?() }

    private func p(_ i: Int) -> CGPoint { CGPoint(x: points[i].x, y: points[i].y) }

    /// Catmull-Rom control point with extrapolated ends (mirrors `catmullPoint`).
    private func catmull(_ i: Int) -> CGPoint {
        let n = points.count
        if n == 0 { return .zero }
        if i < 0 {
            if n >= 2 { return CGPoint(x: 2 * points[0].x - points[1].x, y: 2 * points[0].y - points[1].y) }
            return p(0)
        }
        if i >= n {
            if n >= 2 {
                let a = points[n - 2], b = points[n - 1]
                return CGPoint(x: 2 * b.x - a.x, y: 2 * b.y - a.y)
            }
            return p(n - 1)
        }
        return p(i)
    }

    /// Cubic Bézier control points for segment i (mirrors `whipSegmentBezier`).
    private func segmentBezier(_ i: Int) -> (cp1: CGPoint, cp2: CGPoint, end: CGPoint) {
        let p0 = catmull(i - 1)
        let p1 = p(i)
        let p2 = p(i + 1)
        let p3 = catmull(i + 2)
        let cp1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
        let cp2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
        return (cp1, cp2, p2)
    }

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

    override func draw(_ dirtyRect: NSRect) {
        drawRope()
        for plea in pleas { drawPlea(plea) }
    }

    private func drawRope() {
        guard points.count >= 2 else { return }

        // ── White halo: thin over the whole spline, extra-thick over handle links.
        let white = NSColor.white
        white.setStroke()

        let halo = NSBezierPath()
        halo.lineCapStyle = .round
        halo.lineJoinStyle = .round
        halo.move(to: p(0))
        for i in 0..<(points.count - 1) {
            let s = segmentBezier(i)
            halo.curve(to: s.end, controlPoint1: s.cp1, controlPoint2: s.cp2)
        }
        halo.lineWidth = lineWidthTip + outlineWidth * 2
        halo.stroke()

        let thickLinks = min(handleThickSegments, points.count - 1)
        if thickLinks > 0 && handleExtraWidth > 0 {
            let handleHalo = NSBezierPath()
            handleHalo.lineCapStyle = .round
            handleHalo.lineJoinStyle = .round
            handleHalo.move(to: p(0))
            for i in 0..<thickLinks {
                let s = segmentBezier(i)
                handleHalo.curve(to: s.end, controlPoint1: s.cp1, controlPoint2: s.cp2)
            }
            handleHalo.lineWidth = lineWidthHandle + handleExtraWidth + outlineWidth * 2
            handleHalo.stroke()
        }

        // ── Dark core: tapered width per segment.
        let dark = NSColor(red: 0x11 / 255.0, green: 0x11 / 255.0, blue: 0x11 / 255.0, alpha: 1.0)
        dark.setStroke()
        for i in 0..<(points.count - 1) {
            let t = CGFloat(i) / CGFloat(max(1, points.count - 2))
            let extra: CGFloat = i < handleThickSegments ? handleExtraWidth : 0
            let seg = NSBezierPath()
            seg.lineCapStyle = .round
            seg.lineJoinStyle = .round
            seg.lineWidth = lerp(lineWidthHandle, lineWidthTip, t) + extra
            seg.move(to: p(i))
            let s = segmentBezier(i)
            seg.curve(to: s.end, controlPoint1: s.cp1, controlPoint2: s.cp2)
            seg.stroke()
        }
    }

    /// Pops out of the snap point, floats up and fades: a quick overshoot to
    /// 115% in the first 12% of its life, then a rise of `riseDistance`, fading
    /// over the last 40%. Black outline + dark shadow so it reads on any
    /// backdrop (white until 2026-10-20 — Victor asked for a black border).
    private func drawPlea(_ plea: Plea) {
        let t = CGFloat(WhipPleas.progress(plea, now: nowMs))
        let pop = WhipPleas.scale(plea, now: nowMs)
        let alpha = WhipPleas.alpha(plea, now: nowMs)
        let font = NSFont.systemFont(ofSize: WhipPleas.fontSize * pop, weight: .heavy)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.55 * alpha)
        shadow.shadowBlurRadius = 6
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        // Two passes, outline UNDER the fill. A one-pass fill+stroke
        // (`strokeWidth` < 0) strokes every contour of the glyph, and the heavy
        // system font is built of overlapping ones — so black seams ran
        // through the inside of e, a, k, E (2026-10-20, Victor: *"A, K and E
        // … somehow cut off"*), and a centred stroke ate half the pink. Here
        // the outline is drawn alone, with round joins (no spikes off A's apex
        // or K's arms), and the clean fill lands on top of it.
        let outline = WhipPleas.attributed(plea.text, font: font, [
            .strokeColor: NSColor.black.withAlphaComponent(alpha),
            .strokeWidth: WhipPleas.outlineWidth,   // positive = stroke only
            .shadow: shadow,
        ])
        let fill = WhipPleas.attributed(plea.text, font: font, [
            .foregroundColor: WhipPleas.color.withAlphaComponent(alpha),
        ])
        let size = fill.size()
        let center = CGPoint(x: plea.at.x, y: plea.at.y - WhipPleas.riseDistance * t)
        let origin = WhipPleas.clamp(
            CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                   width: size.width, height: size.height),
            into: bounds).origin
        if let ctx = NSGraphicsContext.current?.cgContext {
            ctx.saveGState()
            ctx.setLineJoin(.round)
            outline.draw(at: origin)
            ctx.restoreGState()
        }
        fill.draw(at: origin)
        drawCountry(WhipPleas.countryLine(plea.text, explained: plea.explainedMs != nil),
                    under: CGRect(origin: origin, size: size), alpha: alpha, shadow: shadow)
    }

    /// The line under a plea — its flag, after the country's name once
    /// explained — centred, smaller, white on the same black outline.
    private func drawCountry(_ name: String, under phrase: CGRect, alpha: CGFloat, shadow: NSShadow) {
        let font = NSFont.systemFont(ofSize: WhipPleas.fontSize * WhipPleas.countryScale, weight: .heavy)
        let outline = NSAttributedString(string: name, attributes: [
            .font: font, .strokeColor: NSColor.black.withAlphaComponent(alpha),
            .strokeWidth: WhipPleas.outlineWidth, .shadow: shadow,
        ])
        let fill = NSAttributedString(string: name, attributes: [
            .font: font, .foregroundColor: NSColor.white.withAlphaComponent(alpha),
        ])
        let size = fill.size()
        let origin = WhipPleas.clamp(
            CGRect(x: phrase.midX - size.width / 2, y: phrase.maxY, width: size.width, height: size.height),
            into: bounds).origin
        if let ctx = NSGraphicsContext.current?.cgContext {
            ctx.saveGState()
            ctx.setLineJoin(.round)
            outline.draw(at: origin)
            ctx.restoreGState()
        }
        fill.draw(at: origin)
    }
}

/// The thank-yous the whip throws where it cracks — it never apologises, it
/// thanks (2026-10-22, Victor: *"nu vreau să îți cer scuze … vreau să spui
/// mulțumesc în cât mai amuzante moduri multiculturale din Europa"*) — and
/// since 2026-11-11 it ASKS: every word is a *please*, present tense, not a
/// thanks (Victor: *"e un fel de te rog frumos … por favor"*).
enum WhipPleas {
    /// Each thank-you carries the flag of the country it comes from
    /// (2026-10-23, Victor: *"să pui și steagul țării din care e acea
    /// mulțumire … să învățăm cultură"*) — and nothing else: words first, the
    /// country last (2026-10-29, Victor: *"scoate emoji-ul de la finalul
    /// frazelor … lasă doar țara … la final. Începe cu cuvintele"*).
    /// Short: the room reads it in the flash it flies. One word from
    /// 2026-10-31 to 2026-11-10, when Victor's own list brought *merci
    /// beaucoup*, *pretty please* and *hai să trăiești* — three at most now.
    /// Europe only (Schengen ∪ euro) from 2026-10-23 until 🇬🇧 came in the same
    /// edit and Japan, China, India and Moldova were asked for (2026-11-11);
    /// the rule now is that every flag has a voice (`WhipVoice.languageByCountry`).
    ///
    /// **Eight, from 2026-11-12, and from here on the list grows by voice**
    /// (Victor: *"o să reducem la minim … și o să adunăm de la oamenii cu care
    /// mă întâlnesc fragmente de voce ca asta ca să completez lista"*): the 38
    /// pleas of the day before went down to the everyday seven plus *săru-mâna*, and a new one
    /// comes in with a recording of a real person saying it
    /// (`WhipVoice.recordedURL`). *alsjeblieft* is the first with one.
    /// Romania's are *te rog io mult* and *săru-mâna* (Victor, the same day) —
    /// the first is four words, so four at most. Eight in all — ten from
    /// 2026-11-18, with Sweden's *snälla* and *var så snäll*, and the same
    /// evening every country of the room got at least two (Victor: *"at least
    /// two phrases in NL, FR, Swedish, German, Italian, Serbian, Spanish and
    /// Portuguese, Hungarian and Polish"*), so the local third never shows the
    /// same word twice in a row. Portugal is back to one, *por favor*, since
    /// 2026-11-30 (Victor: *"scoate se faz favor din PT"*) — the one a
    /// Portuguese voice was recorded saying.
    static let maxWords = 4
    static let phrases = [
        "te rog io mult 🇷🇴",
        "săru-mâna 🇷🇴",
        "por favor 🇪🇸",
        "porfa 🇪🇸",
        "per favore 🇮🇹",
        "per piacere 🇮🇹",
        "s'il vous plaît 🇫🇷",
        "s'il te plaît 🇫🇷",
        "bitte 🇩🇪",
        "bitte bitte 🇩🇪",
        "pretty please 🇬🇧",
        "alsjeblieft 🇳🇱",
        "alstublieft 🇳🇱",
        "snälla 🇸🇪",
        "var så snäll 🇸🇪",
        "por favor 🇵🇹",
        "molim te 🇷🇸",
        "molim vas 🇷🇸",
        "kérlek szépen 🇭🇺",
        "légyszi 🇭🇺",
        "proszę 🇵🇱",
        "bardzo proszę 🇵🇱",
    ]
    /// The flag left the phrase's line on 2026-11-30 (Victor: *"steagul țării
    /// după numele ei (fără ISO code) să vină pe rândul de sub"*): the words
    /// alone fly big, the line under them says *Portugal 🇵🇹* — the name only
    /// once the word is explained (said out loud), the flag always. The ISO
    /// subscript (2026-10-23 to 2026-11-30) is gone: the name says it better.

    /// The phrase split around its flag: the flag, its ISO 3166 code read
    /// back off the two regional indicators (🇫🇷 → "FR"), and the words before.
    static func flagged(_ phrase: String) -> (flag: String, iso: String, words: String) {
        guard let flag = phrase.last else { return ("", "", phrase) }
        let iso = String(String.UnicodeScalarView(flag.unicodeScalars.compactMap {
            (0x1F1E6...0x1F1FF).contains($0.value) ? UnicodeScalar($0.value - 0x1F1E6 + 65) : nil
        }))
        return (String(flag), iso, String(phrase.dropLast()))
    }
    /// `phrase`'s words alone in `font` — its flag goes on the line below.
    static func attributed(_ phrase: String, font: NSFont,
                           _ attrs: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let words = flagged(phrase).words.trimmingCharacters(in: .whitespaces)
        return NSAttributedString(string: words, attributes: attrs.merging([.font: font]) { $1 })
    }
    /// The line under the words: *Portugal 🇵🇹* once explained, else the flag.
    static func countryLine(_ phrase: String, explained: Bool) -> String {
        let flag = flagged(phrase).flag
        guard explained, let name = WhipVoice.countryName(of: phrase) else { return flag }
        return "\(name) \(flag)"
    }
    /// 1.95 s = 1.3 s + 50% (2026-10-21: *"stay for fifty percent more
    /// time"*) — the room needs the time to read *mulțumesc frumos 🇷🇴RO*.
    static let lifeMs = 1950.0

    /// A thrown thank-you, in view coords. `explainedMs` is when a right-click
    /// asked for its voice and country (`WhipVoice`).
    struct Plea {
        let text: String
        let at: CGPoint
        let bornMs: Double
        var explainedMs: Double? = nil
    }
    /// An explained thank-you holds still at full colour this long — the
    /// voice is ~1 s and the room reads the country — then fades as usual.
    static let explainHoldMs = 3500.0
    /// The fade is the last 40% of `lifeMs`, explained or not.
    static let fadeMs = lifeMs * 0.4
    /// The country line, as a share of `fontSize`.
    static let countryScale: CGFloat = 0.55

    /// 0…1 through the plea's life, the clock `drawPlea` animates by. An
    /// explained one stops where it was (never past the start of the fade),
    /// holds for `explainHoldMs`, then fades over `fadeMs`.
    static func progress(_ plea: Plea, now: Double) -> Double {
        guard let explained = plea.explainedMs else {
            return min(1, max(0, (now - plea.bornMs) / lifeMs))
        }
        let frozen = min(0.6, max(0, (explained - plea.bornMs) / lifeMs))
        let held = now - explained
        if held < explainHoldMs { return frozen }
        // Rises on from where it held — never a jump (it leapt from `frozen`
        // to 0.6, i.e. up to 42 pt, the moment the hold ended).
        return min(1, frozen + (1 - frozen) * (held - explainHoldMs) / fadeMs)
    }

    /// The size, on the plea's REAL age, never on `progress`: the pop plays
    /// out even while an explained plea holds still. On `progress` a
    /// right-clicked word — explained the instant it is thrown, so frozen at
    /// 0 — sat at the pop's starting HALF size for the whole 3.5 s hold, then
    /// snapped to full size (2026-11-20, Victor: *"they're small, then too big"*).
    static func scale(_ plea: Plea, now: Double) -> CGFloat {
        let t = CGFloat(min(1, max(0, (now - plea.bornMs) / lifeMs)))
        return t < 0.12 ? 0.5 + (1.15 - 0.5) * t / 0.12
            : t < 0.22 ? 1.15 + (1.0 - 1.15) * (t - 0.12) / 0.1 : 1.0
    }

    /// Full colour until the fade: the last 40% of an ordinary plea's life,
    /// the `fadeMs` after the hold of an explained one.
    static func alpha(_ plea: Plea, now: Double) -> CGFloat {
        if let explained = plea.explainedMs {
            let fading = now - explained - explainHoldMs
            return fading <= 0 ? 1 : max(0, 1 - CGFloat(fading / fadeMs))
        }
        let t = CGFloat(progress(plea, now: now))
        return t < 0.6 ? 1 : 1 - (t - 0.6) / 0.4
    }

    static func isAlive(_ plea: Plea, now: Double) -> Bool {
        if let explained = plea.explainedMs { return now - explained < explainHoldMs + fadeMs }
        return now - plea.bornMs <= lifeMs
    }
    static let riseDistance: CGFloat = 70
    /// 41 = 34 + 20% (2026-10-20: *"twenty percent larger"*).
    static let fontSize: CGFloat = 41
    /// The black outline pass, in % of the font size (stroke-only, so half of
    /// it shows outside the letters: ~3 pt of border at 41 pt).
    static let outlineWidth: CGFloat = 16
    /// How far past the tip, away from the handle, the word is thrown — at the
    /// tip itself it sat in the rope's own scribble, too close to the pointer
    /// (2026-10-20: *"pop out a bit further away from where the mouse is"*).
    static let throwBeyondTip: CGFloat = 60

    /// The pointer's heading is read over this long before the lash.
    static let headingWindowMs = 200.0
    /// Less movement than this over the window is no heading at all.
    static let minHeading: CGFloat = 15
    /// The word never lands closer to the pointer than this plus `throwBeyondTip`.
    static let minReach: CGFloat = 100

    /// Where a plea appears: AHEAD of the pointer, the way it was moving when
    /// the rope snapped, as far out as the tip was plus `throwBeyondTip`
    /// (2026-10-20, Victor: *"if it was heading … west, then the kind word
    /// should appear … towards the tip of that whip as it … cracked towards
    /// the west"*). The line handle→tip alone was wrong on a flick: the tip
    /// trails BEHIND a pointer swung west until the very end, so the word
    /// flew east. Without a heading, the line from the handle through the tip
    /// still decides; a tip curled back onto the handle sends it straight up.
    static func launchPoint(handle: CGPoint, tip: CGPoint, heading: CGVector = .zero) -> CGPoint {
        let dx = tip.x - handle.x, dy = tip.y - handle.y
        let len = (dx * dx + dy * dy).squareRoot()
        let hl = (heading.dx * heading.dx + heading.dy * heading.dy).squareRoot()
        if hl >= minHeading {
            let reach = max(len, minReach) + throwBeyondTip
            return CGPoint(x: handle.x + heading.dx / hl * reach, y: handle.y + heading.dy / hl * reach)
        }
        guard len > 20 else { return CGPoint(x: tip.x, y: tip.y - throwBeyondTip) }
        return CGPoint(x: tip.x + dx / len * throwBeyondTip, y: tip.y + dy / len * throwBeyondTip)
    }
    static let color = NSColor(red: 1.0, green: 0.36, blue: 0.62, alpha: 1)

    /// Every `localEvery`-th crack throws a please of the country Victor is in
    /// today, the first one included (2026-11-18, Victor: *"the 'please' in the
    /// country I am currently in … should display with 33% probability"*): the
    /// room hears its own language every third crack, the rest of Europe the
    /// other two. A COUNT, not a dice roll, since 2026-11-20 (Victor: *"one in
    /// every three, not probability"*) — a 1-in-3 roll left long runs with no
    /// Portuguese at all in front of a Portuguese room.
    static let localEvery = 3

    /// Where Victor is today, as ISO 3166: the Break timer's country (addons
    /// pins it at the day's first timer start, or a manual pick) when it is
    /// today's, else the Mac's own timezone. Nil when neither maps to a country.
    /// A manual pick in addons' ☕️ Break › Country beats the timezone — that
    /// is how a remote group abroad gets its own language while Victor sits in
    /// Bucharest (2026-11-18, Victor: *"in case I manually set it (as for a
    /// remote private group)"*).
    static func hereISO(addons: UserDefaults? = UserDefaults(suiteName: "ro.victorrentea.macos-addons"),
                        now: Date = Date(), macZone: String = TimeZone.current.identifier) -> String? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        if addons?.string(forKey: "BreakTimer.country.day") == f.string(from: now),
           let tz = addons?.string(forKey: "BreakTimer.country.tz"), let iso = isoByTimeZone[tz] {
            return iso
        }
        return isoByTimeZone[macZone]
    }

    /// IANA zone → ISO 3166 country, from the system's tzdb `zone.tab`.
    static let isoByTimeZone: [String: String] = {
        guard let tab = try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8)
        else { return [:] }
        var map: [String: String] = [:]
        for line in tab.split(separator: "\n") where !line.hasPrefix("#") {
            let cols = line.split(separator: "\t")
            if cols.count >= 3 { map[String(cols[2])] = String(cols[0]) }
        }
        return map
    }()

    /// A shuffle-bag, not `randomElement()`: a random pick repeats itself often
    /// enough to be noticed, and this one visits every phrase before any comes
    /// back — never the same word twice in a row, even across refills.
    /// Two bags since 2026-11-18: today's country's phrases (`here`) come up
    /// `localShare` of the time, the others the rest; a country with no
    /// phrase of its own leaves one bag of everything.
    struct Bag {
        private var queue: [String] = []
        private var localQueue: [String] = []
        private var last: String?
        /// Cracks drawn so far: 0, 3, 6 … are the local ones.
        private var drawn = 0
        private let here: () -> String?

        init(here: @escaping () -> String? = { WhipPleas.hereISO() }) {
            self.here = here
        }

        mutating func next() -> String {
            let iso = here()
            let isLocal = { (p: String) in iso != nil && WhipPleas.flagged(p).iso == iso }
            let local = phrases.filter(isLocal)
            let others = phrases.filter { !isLocal($0) }
            let useLocal = !local.isEmpty && drawn % localEvery == 0
            drawn += 1
            let word = useLocal ? Self.draw(from: local, into: &localQueue, after: last)
                                : Self.draw(from: others.isEmpty ? local : others, into: &queue, after: last)
            last = word
            return word
        }

        private static func draw(from pool: [String], into queue: inout [String], after last: String?) -> String {
            queue.removeAll { !pool.contains($0) }      // the country changed under the bag
            if queue.isEmpty {
                queue = pool.shuffled()
                if queue.count > 1, queue.first == last { queue.swapAt(0, queue.count - 1) }
            }
            if queue.count > 1, queue.first == last { queue.swapAt(0, 1) }
            return queue.removeFirst()
        }
    }

    // MARK: - Not on top of each other

    /// The breathing room kept between two words in flight.
    static let gap: CGFloat = 8

    /// The box a plea draws in, relative to its centre, at its biggest (the
    /// pop's 115%), its line below (flag, plus the country once explained) included.
    static func footprint(_ text: String, explained: Bool) -> CGRect {
        let font = NSFont.systemFont(ofSize: fontSize * 1.15, weight: .heavy)
        let size = attributed(text, font: font, [:]).size()
        let small = NSFont.systemFont(ofSize: fontSize * countryScale, weight: .heavy)
        let c = NSAttributedString(string: countryLine(text, explained: explained),
                                   attributes: [.font: small]).size()
        let width = max(size.width, c.width)
        return CGRect(x: -width / 2, y: -size.height / 2, width: width, height: size.height + c.height)
    }

    /// Everything a word centred at `at` still sweeps from progress `t` to
    /// the end of its rise, clamped the way `drawPlea` clamps it.
    static func track(center at: CGPoint, footprint: CGRect, from t: CGFloat, in bounds: CGRect) -> CGRect {
        func box(_ t: CGFloat) -> CGRect {
            clamp(footprint.offsetBy(dx: at.x, dy: at.y - riseDistance * t), into: bounds)
        }
        return box(t).union(box(1))
    }

    /// What is left of a live plea's flight, `now`.
    static func track(of plea: Plea, now: Double, in bounds: CGRect) -> CGRect {
        track(center: plea.at, footprint: footprint(plea.text, explained: plea.explainedMs != nil),
              from: CGFloat(progress(plea, now: now)), in: bounds)
    }

    /// The point nearest `p` where a new word's whole flight touches none of
    /// `taken` — `p` itself when it is clear. Searched on a grid of half a word
    /// across and 30 pt up/down; a screen so full nothing fits gives `p` back.
    static func freeSpot(near p: CGPoint, footprint: CGRect, avoiding taken: [CGRect],
                         in bounds: CGRect) -> CGPoint {
        func clear(_ c: CGPoint) -> Bool {
            let r = track(center: c, footprint: footprint, from: 0, in: bounds).insetBy(dx: -gap, dy: -gap)
            return !taken.contains { $0.intersects(r) }
        }
        if clear(p) { return p }
        let stepX = max(20, footprint.width / 2), stepY: CGFloat = 30
        var candidates: [CGPoint] = []
        for i in -12...12 { for j in -12...12 where i != 0 || j != 0 {
            candidates.append(CGPoint(x: p.x + CGFloat(i) * stepX, y: p.y + CGFloat(j) * stepY))
        } }
        candidates.sort { hypot($0.x - p.x, $0.y - p.y) < hypot($1.x - p.x, $1.y - p.y) }
        return candidates.first(where: clear) ?? p
    }

    /// Slide `rect` inside `bounds` — cracks happen at the screen's edges too,
    /// and half a "please" off the glass reads as a bug.
    static func clamp(_ rect: CGRect, into bounds: CGRect) -> CGRect {
        var r = rect
        r.origin.x = min(max(r.origin.x, bounds.minX), bounds.maxX - r.width)
        r.origin.y = min(max(r.origin.y, bounds.minY), bounds.maxY - r.height)
        return r
    }
}
