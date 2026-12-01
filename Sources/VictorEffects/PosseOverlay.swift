import AppKit
import Foundation

/// 🤠 Posse — the whip's third mode (2026-12-01, Victor, after an Instagram reel
/// of a Claude plugin calling "Verstärkung": *"al treilea mod de a da whip …
/// să vină mai mulți oameni compuși din bețe, stickmen, care să dea bice din
/// mai multe părți la ecran. 6, 7, de câte ori fac click, și să înceapă să mă
/// biciuie"*).
///
/// While active:
///   • the real arrow stays — it is the victim, the thing being whipped,
///   • showing the mode brings the first stick-man at once (so ⌃⇧W's switch is
///     seen); **every click brings one more**, walking in from a side of the
///     screen with a hat of his own and a "Here, boss!" bubble, up to
///     `PosseCrew.maxMen` (7),
///   • each one takes a station around the pointer and lashes at it on his own
///     beat — a crack, sparks and a "pac!" where the rope lands; they follow the
///     pointer when it moves,
///   • a click with the posse full makes all of them strike at once,
///   • Esc, ⌃W, the menu row or stop-all sends them away; ⌃⇧W moves on.
///
/// The same window and geometry as the whip and 🫰 snap — `WhipPanel`,
/// `ZoomedPanel` every frame — so it keeps its size under ⌥-scroll.
final class PosseController {

    /// Called when the user presses Esc.
    var onEscape: (() -> Void)?
    /// Every crack, any man: 🦀 Clawd is scared.
    var onCrack: (() -> Void)?

    private var panel: WhipPanel?
    private var view: PosseView?
    private var displayTimer: Timer?
    private var screenFrame: NSRect = .zero
    private var screen: NSScreen?
    private var appliedVisible: CGRect = .zero
    private var crew = PosseCrew()
    private var lastTickMs = 0.0
    private var lastCrackSound: CFTimeInterval = 0

    private var escGlobalMonitor: Any?
    private var escLocalMonitor: Any?

    /// Seven men cracking: under the lone whip's 0.64, or the room hears a
    /// firing range rather than a joke.
    static let volumeFactor: Float = 0.5
    /// Two cracks closer than this are heard as one — seven in the same frame
    /// would otherwise stack into one loud bang.
    static let crackSoundGap: CFTimeInterval = 0.09

    var isShowing: Bool { panel != nil }
    var menCount: Int { crew.men.count }

    private func nowMs() -> Double { ProcessInfo.processInfo.systemUptime * 1000.0 }

    // MARK: - Show / hide

    func show() {
        guard panel == nil else { return }

        let screen = screenUnderMouse()
        self.screen = screen
        screenFrame = screen.frame

        let p = WhipPanel(screenFrame: screenFrame)
        let v = PosseView(frame: NSRect(origin: .zero, size: screenFrame.size))
        v.onMouseDown = { [weak self] in self?.summon() }
        p.contentView = v
        appliedVisible = .null
        placeForZoom(p)

        panel = p
        view = v
        crew = PosseCrew()
        lastTickMs = nowMs()
        p.orderFrontRegardless()

        // Cracks answer a lash on screen; keep the A2DP link warm so they are
        // not heard a beat late (no-op off Bluetooth).
        BluetoothOutput.startContinuousWarm()

        installEscMonitors()
        startTimer()
        summon()
    }

    func hide() {
        displayTimer?.invalidate()
        displayTimer = nil
        removeEscMonitors()
        BluetoothOutput.stopContinuousWarm()
        panel?.orderOut(nil)
        panel = nil
        view = nil
        screen = nil
        crew = PosseCrew()
    }

    // MARK: - Input

    /// A click: one more man, or — with the posse full — everyone strikes now.
    /// Also `/effect/posse/click`, so it can be checked without a mouse.
    func summon() {
        guard let view else { return }
        let target = viewPoint(forGlobal: VisibleCursor.location)
        if let man = crew.summon(nowMs: nowMs(), target: target, bounds: view.bounds) {
            effectsInfo("🤠 posse: man #\(crew.men.count) (\(man.hat)) — \"\(man.line)\"")
        } else {
            crew.strikeAll(nowMs: nowMs())
            effectsInfo("🤠 posse: all \(crew.men.count) strike at once")
        }
        view.needsDisplay = true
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
        let dt = min(100, max(0, now - lastTickMs))
        lastTickMs = now
        let target = viewPoint(forGlobal: VisibleCursor.location)
        let cracks = crew.step(nowMs: now, dtMs: dt, target: target, bounds: view.bounds)
        if cracks > 0 { crack() }
        view.crew = crew
        view.target = target
        view.nowMs = now
        view.needsDisplay = true
    }

    private func crack() {
        onCrack?()
        let now = CACurrentMediaTime()
        guard now - lastCrackSound >= Self.crackSoundGap,
              let sound = WhipController.crackSounds.randomElement() else { return }
        lastCrackSound = now
        SoundManager.shared.playOverlapping(
            sound, volume: SoundManager.shared.currentTabletVolume * Self.volumeFactor,
            bluetoothCompensated: false, startAt: WhipController.crackOnset[sound] ?? 0)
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

    // MARK: - Geometry (the whip's, verbatim)

    private func screenUnderMouse() -> NSScreen {
        let loc = VisibleCursor.location
        return NSScreen.screens.first { $0.frame.contains(loc) }
            ?? NSScreen.main
            ?? NSScreen.screens.first!
    }

    private func viewPoint(forGlobal g: NSPoint) -> CGPoint {
        WhipController.viewPoint(forGlobal: g, screen: screenFrame, visible: appliedVisible)
    }

    private func placeForZoom(_ panel: NSPanel) {
        let slice = ZoomedPanel.visible(on: screen, fallback: screenFrame)
        guard slice != appliedVisible else { return }
        appliedVisible = slice
        ZoomedPanel.apply(panel,
                          frame: ZoomedPanel.frame(design: screenFrame, screen: screenFrame, visible: slice),
                          designSize: screenFrame.size)
    }
}

// MARK: - Model (pure: no AppKit drawing, no clock of its own)

enum PosseHat: CaseIterable {
    case fedora, chef, crown, cap, sombrero, topHat, helmet
}

/// One stick-man. View coordinates, y DOWN (the view is flipped).
struct PosseMan {
    var hat: PosseHat
    var line: String
    /// His station around the pointer: direction (radians, y down) and distance.
    var angle: CGFloat
    var radius: CGFloat
    /// Where his hips are now; walks toward the station.
    var pos: CGPoint
    var summonedMs: Double
    /// Set the first frame he stands at his station; his lashing starts there.
    var arrivedMs: Double?
    var periodMs: Double
    /// Distance walked, drives the leg swing.
    var walked: CGFloat = 0
    /// The lash cycle he was in last frame, so each cycle cracks exactly once.
    var lastCycle = -1
    /// Moved by `strikeAll` so his next crack lands now.
    var cycleOffsetMs = 0.0

    /// Lash progress in 0..<1 for the current cycle, and the cycle's number;
    /// nil while still walking in.
    func lash(nowMs: Double) -> (u: Double, cycle: Int)? {
        guard let arrivedMs else { return nil }
        let t = nowMs - arrivedMs + cycleOffsetMs
        guard t >= 0 else { return nil }
        let c = Int(t / periodMs)
        return ((t - Double(c) * periodMs) / periodMs, c)
    }
}

/// The posse: who is on screen, where they walk, when they crack.
struct PosseCrew {
    /// "6, 7, however many times I click" — seven, and then everyone strikes.
    static let maxMen = 7
    static let walkSpeed: CGFloat = 900         // pt/s
    /// The fraction of a lash cycle at which the tip reaches the pointer.
    static let crackAt = 0.62
    /// Stations, one per man in order of arrival: left, right, up-left,
    /// up-right, down-left, down-right, straight below (radians, y down).
    static let slotAngles: [CGFloat] = [180, 0, 235, 305, 125, 55, 90].map { $0 * .pi / 180 }
    static let lines = [
        "Bin da!", "Jawohl, Chef!", "Am venit, șefu'!", "Yes, boss!",
        "Zu Befehl!", "La ordin!", "Agli ordini!", "À vos ordres!", "¡A sus órdenes!",
    ]
    static let crackWords = ["pac!", "knall!", "crack!", "zbang!", "clac!", "pow!"]

    var men: [PosseMan] = []

    /// One more man walking in from the side his station is on; nil when full.
    mutating func summon(nowMs: Double, target: CGPoint, bounds: CGRect) -> PosseMan? {
        guard men.count < Self.maxMen else { return nil }
        let k = men.count
        let angle = Self.slotAngles[k % Self.slotAngles.count]
        let radius = CGFloat.random(in: 250...330)
        let usedHats = Set(men.map(\.hat))
        let hat = k == 0 ? .fedora : (PosseHat.allCases.filter { !usedHats.contains($0) }.randomElement() ?? .fedora)
        let usedLines = Set(men.map(\.line))
        let line = Self.lines.filter { !usedLines.contains($0) }.randomElement() ?? "Bin da!"
        let station = Self.station(target: target, angle: angle, radius: radius, bounds: bounds)
        // From off-screen, on the side of his station: left, right or bottom.
        let start: CGPoint
        if abs(cos(angle)) < 0.3 {
            start = CGPoint(x: station.x, y: bounds.maxY + PosseView.height)
        } else if cos(angle) < 0 {
            start = CGPoint(x: bounds.minX - PosseView.height * 0.5, y: station.y)
        } else {
            start = CGPoint(x: bounds.maxX + PosseView.height * 0.5, y: station.y)
        }
        let man = PosseMan(hat: hat, line: line, angle: angle, radius: radius, pos: start,
                           summonedMs: nowMs, arrivedMs: nil,
                           periodMs: Double.random(in: 950...1350))
        men.append(man)
        return man
    }

    /// Everyone standing at his post: the tip lands on the next frame.
    mutating func strikeAll(nowMs: Double) {
        for i in men.indices {
            guard let (u, _) = men[i].lash(nowMs: nowMs) else { continue }
            // Push the clock forward to just before the crack of this cycle,
            // or of the next one if this one has already cracked.
            let ahead = (u < Self.crackAt ? Self.crackAt - u : 1 - u + Self.crackAt) - 0.02
            men[i].cycleOffsetMs += ahead * men[i].periodMs
        }
    }

    /// Hips of a man standing `radius` away from the pointer in `angle`, kept
    /// on screen whole.
    static func station(target: CGPoint, angle: CGFloat, radius: CGFloat, bounds: CGRect) -> CGPoint {
        let h = PosseView.height
        let raw = CGPoint(x: target.x + cos(angle) * radius, y: target.y + sin(angle) * radius)
        return CGPoint(x: min(max(raw.x, bounds.minX + h * 0.35), bounds.maxX - h * 0.35),
                       y: min(max(raw.y, bounds.minY + h * 0.75), bounds.maxY - h * 0.45))
    }

    /// Walk, then lash. Returns how many tips reached the pointer this frame.
    mutating func step(nowMs: Double, dtMs: Double, target: CGPoint, bounds: CGRect) -> Int {
        var cracks = 0
        for i in men.indices {
            let station = Self.station(target: target, angle: men[i].angle, radius: men[i].radius, bounds: bounds)
            let dx = station.x - men[i].pos.x, dy = station.y - men[i].pos.y
            let dist = hypot(dx, dy)
            let stepLen = Self.walkSpeed * CGFloat(dtMs / 1000)
            if dist <= stepLen {
                men[i].pos = station
                men[i].walked += dist
                if men[i].arrivedMs == nil { men[i].arrivedMs = nowMs }
            } else {
                men[i].pos.x += dx / dist * stepLen
                men[i].pos.y += dy / dist * stepLen
                men[i].walked += stepLen
            }
            guard let (u, cycle) = men[i].lash(nowMs: nowMs) else { continue }
            if u >= Self.crackAt && cycle != men[i].lastCycle {
                men[i].lastCycle = cycle
                cracks += 1
            } else if u < Self.crackAt && cycle > men[i].lastCycle + 1 {
                // A frame skipped a whole crack (the Mac stalled): no catch-up burst.
                men[i].lastCycle = cycle - 1
            }
        }
        return cracks
    }
}

// MARK: - View

final class PosseView: NSView {

    /// One stick-man, hat to feet.
    static let height: CGFloat = 170
    static let bubbleMs = 1900.0
    static let sparkMs = 380.0

    var crew = PosseCrew()
    var target: CGPoint = .zero
    var nowMs = 0.0
    var onMouseDown: (() -> Void)?

    override var isFlipped: Bool { true }
    override var wantsDefaultClipping: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onMouseDown?() }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        // Ropes under the men, sparks over everything.
        for man in crew.men { drawRope(ctx, man) }
        for man in crew.men { drawMan(ctx, man) }
        for man in crew.men { drawSpark(ctx, man) }
        for man in crew.men { drawBubble(man) }
    }

    // MARK: pose

    private func facing(_ man: PosseMan) -> CGFloat { target.x >= man.pos.x ? 1 : -1 }

    /// Where the whip hand is: raised behind the head on the wind-up, thrown
    /// forward on the strike, low after it.
    private func hand(_ man: PosseMan) -> CGPoint {
        let h = Self.height, f = facing(man), o = man.pos
        let back = CGPoint(x: o.x - f * 0.16 * h, y: o.y - 0.66 * h)
        let front = CGPoint(x: o.x + f * 0.30 * h, y: o.y - 0.30 * h)
        guard let (u, _) = man.lash(nowMs: nowMs) else {
            return CGPoint(x: o.x + f * 0.20 * h, y: o.y - 0.12 * h)  // carrying it, walking in
        }
        let k = PosseCrew.crackAt
        let s: CGFloat
        if u < k - 0.14 {                 // wind-up, slow
            s = 1 - CGFloat(smooth(u / (k - 0.14)))
        } else if u < k {                 // strike, fast
            s = CGFloat(smooth((u - (k - 0.14)) / 0.14))
        } else {                          // recover
            s = 1 - 0.4 * CGFloat(smooth((u - k) / (1 - k)))
        }
        return CGPoint(x: back.x + (front.x - back.x) * s, y: back.y + (front.y - back.y) * s)
    }

    private func smooth(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }

    // MARK: rope

    private func drawRope(_ ctx: CGContext, _ man: PosseMan) {
        let a = hand(man), f = facing(man)
        let reach = hypot(target.x - a.x, target.y - a.y)
        let tip: CGPoint, c1: CGPoint, c2: CGPoint
        if let (u, _) = man.lash(nowMs: nowMs) {
            let k = PosseCrew.crackAt
            // Tip trailing behind and above on the wind-up, on the pointer at
            // the crack, falling slack in front after it.
            let behind = CGPoint(x: a.x - f * reach * 0.55, y: a.y - reach * 0.25)
            let slack = CGPoint(x: a.x + (target.x - a.x) * 0.7, y: a.y + Self.height * 0.75)
            if u < k - 0.14 {
                let s = CGFloat(smooth(u / (k - 0.14)))
                tip = lerp(lerp(slack, behind, min(1, s * 1.6)), behind, s)
            } else if u < k {
                let s = CGFloat(smooth((u - (k - 0.14)) / 0.14))
                tip = lerp(behind, target, s)
            } else {
                let s = CGFloat(smooth((u - k) / (1 - k)))
                tip = lerp(target, slack, s)
            }
            // A loop that travels down the rope on the strike, sag otherwise.
            let dx = tip.x - a.x, dy = tip.y - a.y
            let len = max(1, hypot(dx, dy))
            let nx = -dy / len, ny = dx / len
            let wave: CGFloat = (u >= k - 0.14 && u < k + 0.06) ? CGFloat(sin((u - (k - 0.14)) / 0.2 * .pi)) * len * 0.35 : 0
            let sag = len * 0.18
            c1 = CGPoint(x: a.x + dx * 0.33 + nx * wave * f, y: a.y + dy * 0.33 + ny * wave * f + sag)
            c2 = CGPoint(x: a.x + dx * 0.66 - nx * wave * 0.6 * f, y: a.y + dy * 0.66 - ny * wave * 0.6 * f + sag)
        } else {
            // Walking in: the whip dragged along the ground behind him.
            tip = CGPoint(x: a.x - f * Self.height * 0.9, y: man.pos.y + Self.height * 0.42)
            c1 = CGPoint(x: a.x - f * 20, y: a.y + 60)
            c2 = CGPoint(x: tip.x + f * 60, y: tip.y)
        }
        let n = 24
        var pts: [CGPoint] = []
        for i in 0...n {
            let t = CGFloat(i) / CGFloat(n), m = 1 - t
            pts.append(CGPoint(
                x: m * m * m * a.x + 3 * m * m * t * c1.x + 3 * m * t * t * c2.x + t * t * t * tip.x,
                y: m * m * m * a.y + 3 * m * m * t * c1.y + 3 * m * t * t * c2.y + t * t * t * tip.y))
        }
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        // White halo, then the dark core tapering to the tip — the lone whip's look.
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(7)
        ctx.addLines(between: pts)
        ctx.strokePath()
        ctx.setStrokeColor(NSColor(white: 0.07, alpha: 1).cgColor)
        for i in 0..<n {
            ctx.setLineWidth(4.5 - 3.3 * CGFloat(i) / CGFloat(n))
            ctx.move(to: pts[i])
            ctx.addLine(to: pts[i + 1])
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private func lerp(_ p: CGPoint, _ q: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t)
    }

    // MARK: man

    private func drawMan(_ ctx: CGContext, _ man: PosseMan) {
        let h = Self.height, f = facing(man), o = man.pos
        let swing = man.arrivedMs == nil ? sin(man.walked / 22) * 0.55 : 0
        let neck = CGPoint(x: o.x, y: o.y - 0.38 * h)
        let shoulder = CGPoint(x: o.x, y: o.y - 0.33 * h)
        let head = CGPoint(x: o.x, y: o.y - 0.49 * h)
        let headR = 0.105 * h
        let legLen = 0.46 * h
        let footL = CGPoint(x: o.x + sin(0.32 + swing) * legLen, y: o.y + cos(0.32 + swing) * legLen)
        let footR = CGPoint(x: o.x + sin(-0.32 - swing) * legLen, y: o.y + cos(-0.32 - swing) * legLen)
        let elbow = CGPoint(x: o.x - f * 0.15 * h, y: o.y - 0.18 * h)
        let hip = CGPoint(x: o.x - f * 0.04 * h, y: o.y - 0.03 * h)
        let whipHand = hand(man)
        let whipElbow = CGPoint(x: (shoulder.x + whipHand.x) / 2 + f * 0.04 * h,
                                y: (shoulder.y + whipHand.y) / 2 + 0.03 * h)

        func bones(_ c: CGContext) {
            c.move(to: o); c.addLine(to: neck)
            c.move(to: o); c.addLine(to: footL)
            c.move(to: o); c.addLine(to: footR)
            c.move(to: shoulder); c.addLine(to: elbow); c.addLine(to: hip)            // hand on hip
            c.move(to: shoulder); c.addLine(to: whipElbow); c.addLine(to: whipHand)  // whip arm
            c.addEllipse(in: CGRect(x: head.x - headR, y: head.y - headR, width: 2 * headR, height: 2 * headR))
        }
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.setLineWidth(9)
        bones(ctx)
        ctx.strokePath()
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: CGRect(x: head.x - headR, y: head.y - headR, width: 2 * headR, height: 2 * headR))
        ctx.setStrokeColor(NSColor(white: 0.05, alpha: 1).cgColor)
        ctx.setLineWidth(3.5)
        bones(ctx)
        ctx.strokePath()
        // A face: two dots and a grim mouth, looking at the pointer.
        ctx.setFillColor(NSColor(white: 0.05, alpha: 1).cgColor)
        for ex in [-0.3, 0.3] as [CGFloat] {
            let e = CGPoint(x: head.x + (ex + f * 0.25) * headR, y: head.y - 0.1 * headR)
            ctx.fillEllipse(in: CGRect(x: e.x - 2.6, y: e.y - 2.6, width: 5.2, height: 5.2))
        }
        ctx.setLineWidth(2.5)
        ctx.move(to: CGPoint(x: head.x + (f * 0.25 - 0.3) * headR, y: head.y + 0.45 * headR))
        ctx.addLine(to: CGPoint(x: head.x + (f * 0.25 + 0.3) * headR, y: head.y + 0.4 * headR))
        ctx.strokePath()
        ctx.restoreGState()
        drawHat(ctx, man.hat, head: head, r: headR, facing: f)
    }

    private func drawHat(_ ctx: CGContext, _ hat: PosseHat, head: CGPoint, r: CGFloat, facing f: CGFloat) {
        let top = head.y - r * 0.72
        ctx.saveGState()
        ctx.setLineWidth(2.5)
        ctx.setStrokeColor(NSColor(white: 0.05, alpha: 1).cgColor)
        func fill(_ color: NSColor, _ path: CGPath) {
            ctx.addPath(path); ctx.setFillColor(color.cgColor); ctx.fillPath()
            ctx.addPath(path); ctx.strokePath()
        }
        func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, corner: CGFloat = 3) -> CGPath {
            CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: corner, cornerHeight: corner, transform: nil)
        }
        let x = head.x
        switch hat {
        case .fedora:
            let brown = NSColor(red: 0.42, green: 0.24, blue: 0.12, alpha: 1)
            fill(brown, rect(x - 1.6 * r, top - 0.12 * r, 3.2 * r, 0.32 * r))
            fill(brown, rect(x - 0.95 * r, top - 0.95 * r, 1.9 * r, 0.9 * r, corner: 6))
            fill(NSColor(red: 0.2, green: 0.1, blue: 0.05, alpha: 1), rect(x - 0.95 * r, top - 0.3 * r, 1.9 * r, 0.22 * r, corner: 1))
        case .chef:
            fill(.white, rect(x - 0.85 * r, top - 0.55 * r, 1.7 * r, 0.55 * r, corner: 2))
            let puff = CGMutablePath()
            puff.addEllipse(in: CGRect(x: x - 1.1 * r, y: top - 1.55 * r, width: 2.2 * r, height: 1.2 * r))
            fill(.white, puff)
        case .crown:
            let gold = NSColor(red: 1.0, green: 0.78, blue: 0.1, alpha: 1)
            let c = CGMutablePath()
            c.move(to: CGPoint(x: x - 0.9 * r, y: top + 0.1 * r))
            c.addLine(to: CGPoint(x: x - 1.0 * r, y: top - 0.9 * r))
            c.addLine(to: CGPoint(x: x - 0.45 * r, y: top - 0.35 * r))
            c.addLine(to: CGPoint(x: x, y: top - 1.05 * r))
            c.addLine(to: CGPoint(x: x + 0.45 * r, y: top - 0.35 * r))
            c.addLine(to: CGPoint(x: x + 1.0 * r, y: top - 0.9 * r))
            c.addLine(to: CGPoint(x: x + 0.9 * r, y: top + 0.1 * r))
            c.closeSubpath()
            fill(gold, c)
        case .cap:
            let red = NSColor(red: 0.85, green: 0.12, blue: 0.12, alpha: 1)
            let dome = CGMutablePath()
            dome.addArc(center: CGPoint(x: x, y: top + 0.2 * r), radius: 0.95 * r, startAngle: .pi, endAngle: 0, clockwise: false)
            dome.closeSubpath()
            fill(red, dome)
            fill(red, rect(f > 0 ? x + 0.3 * r : x - 1.6 * r, top + 0.05 * r, 1.3 * r, 0.22 * r))
        case .sombrero:
            let straw = NSColor(red: 0.93, green: 0.76, blue: 0.4, alpha: 1)
            let brim = CGMutablePath()
            brim.addEllipse(in: CGRect(x: x - 2.2 * r, y: top - 0.25 * r, width: 4.4 * r, height: 0.5 * r))
            fill(straw, brim)
            let crownP = CGMutablePath()
            crownP.move(to: CGPoint(x: x - 0.75 * r, y: top))
            crownP.addQuadCurve(to: CGPoint(x: x + 0.75 * r, y: top), control: CGPoint(x: x, y: top - 2.1 * r))
            crownP.closeSubpath()
            fill(straw, crownP)
        case .topHat:
            let black = NSColor(white: 0.08, alpha: 1)
            ctx.setStrokeColor(NSColor.white.cgColor)
            fill(black, rect(x - 1.4 * r, top - 0.15 * r, 2.8 * r, 0.28 * r, corner: 2))
            fill(black, rect(x - 0.8 * r, top - 1.55 * r, 1.6 * r, 1.45 * r, corner: 2))
        case .helmet:
            let yellow = NSColor(red: 1.0, green: 0.85, blue: 0.0, alpha: 1)
            let dome = CGMutablePath()
            dome.addArc(center: CGPoint(x: x, y: top + 0.25 * r), radius: 1.05 * r, startAngle: .pi, endAngle: 0, clockwise: false)
            dome.closeSubpath()
            fill(yellow, dome)
            fill(yellow, rect(x - 1.35 * r, top + 0.12 * r, 2.7 * r, 0.22 * r, corner: 2))
        }
        ctx.restoreGState()
    }

    // MARK: crack

    private func drawSpark(_ ctx: CGContext, _ man: PosseMan) {
        guard let (u, cycle) = man.lash(nowMs: nowMs), u >= PosseCrew.crackAt else { return }
        let since = (u - PosseCrew.crackAt) * man.periodMs
        guard since < Self.sparkMs else { return }
        let f = CGFloat(since / Self.sparkMs)
        let at = target
        ctx.saveGState()
        ctx.setLineCap(.round)
        let rays = 9
        // Each man's star turned his own way, so seven at once don't stack.
        let turn = CGFloat(cycle * 7 + Int(man.angle * 10)) * 0.37
        for k in 0..<rays {
            let a = turn + 2 * .pi * CGFloat(k) / CGFloat(rays)
            let r0 = 8 + 28 * f, r1 = r0 + 26 * (1 - f) + 6
            ctx.setStrokeColor((k % 2 == 0 ? NSColor.systemOrange : NSColor.systemYellow).withAlphaComponent(1 - f).cgColor)
            ctx.setLineWidth(3.5)
            ctx.move(to: CGPoint(x: at.x + cos(a) * r0, y: at.y + sin(a) * r0))
            ctx.addLine(to: CGPoint(x: at.x + cos(a) * r1, y: at.y + sin(a) * r1))
            ctx.strokePath()
        }
        ctx.restoreGState()
        // The word, thrown out on the man's side of the pointer and rising.
        let word = PosseCrew.crackWords[abs(cycle + Int(man.angle * 3)) % PosseCrew.crackWords.count]
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.8 * (1 - f))
        shadow.shadowBlurRadius = 3
        let str = NSAttributedString(string: word, attributes: [
            .font: NSFont.systemFont(ofSize: 24, weight: .heavy),
            .foregroundColor: NSColor(red: 1, green: 0.3, blue: 0.1, alpha: 1 - f),
            .strokeColor: NSColor.white.withAlphaComponent(1 - f),
            .strokeWidth: -3.0,
            .shadow: shadow,
        ])
        let s = str.size()
        let side = cos(man.angle)
        str.draw(at: CGPoint(x: at.x + side * 46 - s.width / 2, y: at.y - 30 - 34 * f - s.height / 2))
    }

    // MARK: bubble

    private func drawBubble(_ man: PosseMan) {
        let age = nowMs - man.summonedMs
        guard age < Self.bubbleMs else { return }
        let alpha = CGFloat(age > Self.bubbleMs - 300 ? (Self.bubbleMs - age) / 300 : 1)
        let h = Self.height
        let headTop = CGPoint(x: man.pos.x, y: man.pos.y - 0.68 * h)
        let str = NSAttributedString(string: man.line, attributes: [
            .font: NSFont.systemFont(ofSize: 20, weight: .bold),
            .foregroundColor: NSColor.black.withAlphaComponent(alpha),
        ])
        let s = str.size()
        var box = CGRect(x: headTop.x - s.width / 2 - 12, y: headTop.y - s.height - 30, width: s.width + 24, height: s.height + 12)
        box.origin.x = min(max(box.minX, bounds.minX + 6), bounds.maxX - box.width - 6)
        box.origin.y = max(box.minY, bounds.minY + 6)
        let path = NSBezierPath(roundedRect: box, xRadius: 10, yRadius: 10)
        let tail = NSBezierPath()
        let tx = min(max(headTop.x, box.minX + 16), box.maxX - 16)
        tail.move(to: CGPoint(x: tx - 9, y: box.maxY - 1))
        tail.line(to: CGPoint(x: headTop.x, y: headTop.y - 4))
        tail.line(to: CGPoint(x: tx + 9, y: box.maxY - 1))
        tail.close()
        NSColor.white.withAlphaComponent(alpha).setFill()
        NSColor.black.withAlphaComponent(alpha).setStroke()
        path.lineWidth = 2.5
        tail.lineWidth = 2.5
        tail.fill(); tail.stroke()
        path.fill(); path.stroke()
        NSColor.white.withAlphaComponent(alpha).setFill()
        NSBezierPath(rect: CGRect(x: tx - 7, y: box.maxY - 3, width: 14, height: 4)).fill()
        str.draw(at: CGPoint(x: box.minX + 12, y: box.minY + 6))
    }
}
