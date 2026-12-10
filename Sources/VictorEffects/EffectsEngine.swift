import AppKit
import Foundation

/// Everything the app can be asked to *do*, behind one object.
///
/// This is the `onEffect` / `onSoundPlay` half of the app it was extracted from,
/// lifted out of an AppDelegate that also owned transcription, hotspots and a
/// break timer. Two things did NOT come along: `training-end` and
/// `focus-playlist`, which are training-session features and stayed with the
/// session; and the coffee *payoff*, which now leaves as a webhook (see
/// `CoffeePourMonitor`).
/// A visual queued behind Bluetooth compensation (`EffectsEngine.runEffect`)
/// is not cancelled by a `stopAll()` that lands in the gap — it is *outvoted*,
/// the way `SoundboardPress` outvotes its completion timers: the fire notes
/// the generation when it is queued and draws nothing if a stop has moved it
/// since. Pure, so the race tests without a clock or a screen.
struct DeferredFires {
    /// What a queued fire remembers: the global stop count and its own
    /// effect's stop count, both as they were when it was queued.
    struct Ticket: Equatable { let all: Int; let own: Int }

    private(set) var generation = 0
    private var perEffect: [String: Int] = [:]
    /// Every `stopAll()` — the 🛑, a suspend, an explicit stop-all.
    mutating func stopped() { generation += 1 }
    /// One tile re-pressed (`stopTile`, since 2026-10-29 the usual way to end
    /// an effect): only ITS queued visual is outvoted, the rest still draw.
    /// Without it a re-press inside the ~1 s Bluetooth gap stopped the clip and
    /// then drew the visual anyway, silent and with its `/stop` already spent —
    /// the Hallelujah angels stayed up (2026-11-02).
    mutating func stopped(effect: String) { perEffect[effect, default: 0] += 1 }
    func ticket(for effect: String) -> Ticket { Ticket(all: generation, own: perEffect[effect] ?? 0) }
    func stillWanted(_ t: Ticket, effect: String) -> Bool { t == ticket(for: effect) }
}

final class EffectsEngine {
    let overlayPanel: OverlayPanel
    let animator: EmojiAnimator
    let progressBar: ProgressBarOverlay

    /// Last `/ping`, for the watchdog below.
    private var lastPingAt: Date?
    private var soundWatchdog: Timer?

    /// What `/state` reports about the current sound.
    private(set) var playing: (asset: String, durationMs: Int, startedAt: Date)?

    /// The last `/sound/play` this Mac took, by the asset the client ASKED for
    /// the press that follows it is captioned in
    /// step with audio that is only heard ~1.3 s later on the JBL.
    private var routedPlay: (asset: String, at: Date, wake: TimeInterval)?

    /// 💸 #53's spacing between chings, and the ching's length once heard.
    private var moneyPacer = MoneyPacer()
    private var moneyChingLength: TimeInterval = 1.38
    private var popperPacer = PopperPacer()

    // MARK: whip

    /// Lazy: the whip allocates a panel and decodes five crack sounds, and most
    /// sessions never press ⌃W.
    private var whipController: WhipController?
    var whip: WhipController? { whipController }
    var whipIsShowing: Bool { whipController?.isShowing ?? false }

    /// 🔴 #7, the red button on the pointer — lazy for the same reason.
    private var redButtonController: RedButtonController?
    /// 🙏 #9, the hands on the pointer — lazy for the same reason.
    private var prayController: PrayController?
    var prayIsShowing: Bool { prayController?.isShowing ?? false }

    /// 🫰 Snap, the third (⌃⇧W ×2) — lazy for the same reason.
    private var snapController: SnapController?
    var snapIsShowing: Bool { snapController?.isShowing ?? false }

    /// 🤠 Posse, the fourth: stick-men whipping the pointer — lazy for the same reason.
    private var posseController: PosseController?
    var posseIsShowing: Bool { posseController?.isShowing ?? false }

    init(overlayPanel: OverlayPanel) {
        self.overlayPanel = overlayPanel
        guard let hostLayer = overlayPanel.contentView?.layer else {
            fatalError("Overlay panel content view has no layer")
        }
        animator = EmojiAnimator(hostLayer: hostLayer)
        // The bar is a CALayer on the same host layer as the effects: a plain
        // subview on this manually-populated layer-backed view does not
        // composite.
        // On the animator's zoom stage, so it follows ⌥-scroll like the effects.
        let animator = self.animator
        progressBar = ProgressBarOverlay(host: { animator.stageLayer })
        animator.onFirstMinigunShot = { [weak self] in
            // The trigger runs inside a mouse tap: nothing of ours may slow it down.
            DispatchQueue.main.async { self?.showCaption(for: "22_minigun.mp3") }
        }
    }

    // MARK: - Lifecycle

    func startWatchdog() {
        // If a client stops pinging (crash, network drop) while a routed sound
        // it started is playing, stop it — a long sound would otherwise blare
        // on with no way to stop it from the device that started it. Only a
        // sound that HAD a pinging client behind it: see `PingWatchdog`.
        soundWatchdog = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            guard let self, SoundManager.shared.isTabletSoundPlaying,
                  PingWatchdog.shouldStop(now: Date(), lastPing: self.lastPingAt,
                                          soundStartedAt: SoundManager.shared.tabletSoundStartedAt)
            else { return }
            effectsInfo("Client ping lost >\(Int(PingWatchdog.timeout))s — stopping routed sound")
            SoundManager.shared.stopTabletSound()
            self.playing = nil
        }
    }

    // MARK: - /ping and /state

    func pingJSON(panelMonitor: Bool) -> String {
        lastPingAt = Date()
        // 🔺 A stat or two; the measuring itself runs off the main thread.
        RecommendedVolumes.refreshIfStale()
        let vol = Int((SoundManager.shared.currentTabletVolume * 100).rounded())
        // A FLAT object, and no recomputation. The app that proxies this route
        // splices its own keys in by string manipulation before the closing
        // brace, so a nested object at the top level would corrupt the merged
        // body; and it allows this route ~1.5 s, which is less than a cold
        // sounds hash takes — hence the cached, never-blocking accessor.
        return "{\"ok\":true,\"app\":\"victor-effects\",\"effectsVersion\":\"\(MenuBar.BUILD_TIME)\","
            + "\"soundsHash\":\"\(SoundsManifest.cachedCombinedHash)\",\"tilesHash\":\"\(TilesManifest.tilesHash)\","
            // Cheap (a hash of ~43 short strings, no I/O), so unlike soundsHash
            // it needs no cache to stay inside the proxy's 1.5 s.
            + "\"effectsHash\":\"\(EffectsCatalog.effectsHash)\","
            // Same reasoning as effectsHash, and the same cost: the dots the
            // tablet draws are these numbers, so it needs to know they moved —
            // including when the move came from the Mac's own panel.
            + "\"usageHash\":\"\(UsageCounts.hash)\","
            // 🔉 The per-tile volumes, same contract as the dots.
            // 🔺 …and the ▲ recommendations ride the same hash (`SoundGains.publicHash`).
            + "\"gainsHash\":\"\(SoundGains.publicHash)\","
            // 🔊🔋 The JBL's battery, for the tablet's top bar (SpeakerBattery).
            + SpeakerBattery.shared.pingFields() + ","
            + "\"tabletVolume\":\(vol),\"panelMonitor\":\(panelMonitor)}"
    }

    func stateJSON(panelMonitor: Bool, panelVisible: Bool) -> String {
        let playingJSON: String
        if let p = playing, SoundManager.shared.isTabletSoundPlaying {
            playingJSON = "{\"asset\":\"\(p.asset)\",\"durationMs\":\(p.durationMs),"
                + "\"startedAt\":\(Int(p.startedAt.timeIntervalSince1970 * 1000))}"
        } else {
            playingJSON = "null"
        }
        let effects = animator.activeEffectNames.map { "\"\($0)\"" }.joined(separator: ",")
        return "{\"playing\":\(playingJSON),\"activeEffects\":[\(effects)],"
            + "\"whipShowing\":\(whipIsShowing),\"prayShowing\":\(prayIsShowing),\"snapShowing\":\(snapIsShowing),\"posseShowing\":\(posseIsShowing),"
            + "\"panelMonitor\":\(panelMonitor),\"panelVisible\":\(panelVisible),"
            // The two grants, so whoever installed the app (an agent, often)
            // can tell what is still missing without a screen (2026-10-14).
            + "\"permissions\":{\"accessibility\":\(AXIsProcessTrusted()),"
            + "\"screenRecording\":\(CGPreflightScreenCaptureAccess())},"
            + "\"config\":\(EffectsConfig.shared.asJSON)}"
    }

    // MARK: - Effects

    func spawnEmoji(_ emoji: String, count: Int, glow: String?) {
        if isSuspended { effectsInfo("⏸️ suspended — dropping \(count)× \(emoji)"); return }
        overlayPanel.refreshScreenFrame()
        for _ in 0..<count { animator.spawnEmoji(emoji, glow: glow) }
    }

    // MARK: - ⏸️ Suspension (Walkie Talkie's wheel-held crop)

    private var suspension = EffectsSuspension()

    var isSuspended: Bool { suspension.isSuspended(at: Date().timeIntervalSince1970) }

    /// The names that never draw: `stop-all` and every `<effect>/stop`. The
    /// ⏸️ gate always lets them through (a hold that refused one could only
    /// leave something up that the caller is trying to take down) and the
    /// Bluetooth compensation never delays them.
    static func isStopWord(_ name: String) -> Bool {
        name == "stop-all" || name.hasSuffix("/stop")
    }

    /// Fires queued behind Bluetooth compensation, outvoted by a later stop.
    private var deferredFires = DeferredFires()

    /// Clear the screen and keep it clear for `seconds` — see `EffectsSuspension`
    /// for why this is a deadline and not a flag. Returns the seconds granted.
    @discardableResult
    func suspendEffects(seconds: TimeInterval) -> TimeInterval {
        let granted = suspension.suspend(for: seconds, at: Date().timeIntervalSince1970)
        // Clear what is already on screen as well as holding back what is next:
        // "suspend" with a storm still raging would be half the job.
        stopAll()
        effectsInfo("⏸️ effects suspended for \(String(format: "%.1f", granted))s")
        return granted
    }

    func resumeEffects() {
        guard isSuspended else { return }
        suspension.resume()
        effectsInfo("▶️ effects resumed")
    }

    func startProgressBar(seconds: Int, rider: String?) {
        if isSuspended { effectsInfo("⏸️ suspended — dropping progress-bar/\(seconds)"); return }
        overlayPanel.refreshScreenFrame()
        progressBar.start(seconds: TimeInterval(seconds), rider: rider)
    }

    func cancelProgressBar() { progressBar.cancel() }

    /// 🧪 `/test/chainsaw/cut` — see `EmojiAnimator.testChainsawCut`.
    func testChainsawCut(_ points: [CGPoint]) -> Int? { animator.testChainsawCut(topLeftPoints: points) }

    func startAlarm() {
        if isSuspended { effectsInfo("⏸️ suspended — dropping alarm"); return }
        overlayPanel.refreshScreenFrame()
        animator.startAlarmOverlay()
    }

    func stopAlarm() {
        // A vignette still waiting out the Bluetooth gap must not draw after this.
        deferredFires.stopped(effect: EffectsCatalog.sirenEffectName)
        animator.stopAlarmOverlay()
        CaptionOverlay.hide(asset: SoundboardPress.sirenAsset)
    }

    /// The subtitle under a press (`SoundCaptions`). Called from the press
    /// routes, so it captions the tablet's local plays as well as this Mac's.
    /// A song in `SoundCaptions.lyrics` gets its words line by line, as sung;
    /// a clip tuned in the karaoke tuner gets that track instead (`CaptionEdits`).
    /// Nothing at all while the ✓ Subtitles row is off (`SubtitlesSwitch`).
    func showCaption(for asset: String, after heardIn: TimeInterval? = nil) {
        guard SubtitlesSwitch.isOn else { return }
        let lines = SoundCaptions.live(for: asset, clipSeconds: SoundManager.shared.soundDuration(asset))
        guard !lines.isEmpty else { return }
        if isSuspended { effectsInfo("⏸️ suspended — dropping caption for \(asset)"); return }
        guard let screen = Screens.overlayScreen() else { return }
        // The words are timed into the CLIP; a clip routed here is heard only
        // after its Bluetooth silence and the speaker's own latency, so the
        // track waits for that (2026-10-23: it led the voice by ~1.3 s).
        let delay = heardIn ?? self.heardIn(asset)
        if delay > 0 { effectsInfo(String(format: "💬 caption %@ in %.0f ms (heard then)", asset, delay * 1000)) }
        CaptionOverlay.play(lines, on: screen, after: delay, asset: asset)
    }

    /// 🎵 A video snippet's `.srt` lines while addons plays its soundtrack
    /// alone (`VideoCaptions`). Addons sends them the moment the audio starts;
    /// what is left is the speaker's own latency. False when nothing went up.
    @discardableResult
    func showVideoCaption(id: String, cues: [VideoCaptions.Cue]) -> Bool {
        guard SubtitlesSwitch.isOn else { return false }
        let lines = VideoCaptions.lines(cues)
        guard !lines.isEmpty else { return false }
        if isSuspended { effectsInfo("⏸️ suspended — dropping video caption for \(id)"); return false }
        guard let screen = Screens.overlayScreen() else { return false }
        CaptionOverlay.play(lines, on: screen, after: SoundTimingConfig.shared.currentOutputLatency,
                            asset: VideoCaptions.asset(id))
        effectsInfo("💬 video caption \(id): \(lines.count) line(s)")
        return true
    }

    /// How long until a clip just routed to THIS Mac is actually heard: its
    /// Bluetooth silence plus the speaker's own latency, counted from the
    /// play. 0 for a clip played elsewhere (the tablet) or long started.
    private func heardIn(_ asset: String) -> TimeInterval {
        guard let routed = routedPlay, routed.asset == asset else { return 0 }
        let timing = SoundTimingConfig.shared
        return SoundCaptions.audibleDelay(playedAt: routed.at, now: Date(),
                                          lead: timing.animationLead(for: asset)
                                              // The CT squad's lead lives in code, not in sound-timing.json.
                                              + (asset == "73_counter_strike.mp3" ? EmojiAnimator.counterStrikeLeadIn : 0),
                                          bluetoothCompensation: routed.wake,
                                          outputLatency: timing.currentOutputLatency)
    }

    /// Run one effect by its route name, with the Bluetooth visual delay that
    /// keeps it in sync with a sound that was just routed here.
    func runEffect(_ name: String) {
        // ⏸️ The two control words are always heard — a suspend that could not be
        // lifted, or extended, would be the exact trap the deadline exists to
        // avoid. `stop-all` too: "clear the screen" can never be the thing a
        // clear screen refuses.
        // `/effect/suspend/<seconds>` — the caller says how long it needs. Read
        // before the gate below, so an already-suspended app can still be asked
        // to hold longer.
        if name.hasPrefix("suspend/"), let n = Double(name.dropFirst("suspend/".count)) {
            suspendEffects(seconds: n)
            return
        }
        switch name {
        case "suspend":
            suspendEffects(seconds: EffectsSuspension.defaultSeconds)
            return
        case "resume":
            resumeEffects()
            return
        default:
            if isSuspended, !Self.isStopWord(name) {
                effectsInfo("⏸️ suspended — dropping effect '\(name)'")
                return
            }
        }
        // If a routed sound was just started on THIS Mac with Bluetooth
        // compensation, delay the paired visual by the same amount so it stays
        // in sync with the silence-prepended audio. 0 for stop/utility signals
        // and on non-Bluetooth output → fires now.
        //
        // The green-flash is the VISUAL half of an audible "the link works" tap,
        // and the Mac plays that with the wake-up silence prepended — so it
        // carries the same compensation as the beep it belongs to. Firing it now
        // lit the border up to 1.2 s before the sound reached the speaker, which
        // reads as two separate events.
        let comp = name == "green-flash"
            ? SoundTimingConfig.shared.currentPictureDelay
            : SoundManager.consumePendingVisualCompensation(for: name)
        // One line per fire, with the delay: the self-termination rule means
        // most effects end with nobody announcing it, so "why is X still on
        // screen" is answered by this line plus the ▶️/⏹ lines the animator
        // writes as `activeEffects` changes — not by a stop that may never come.
        let delay = comp > 0 ? String(format: " in %.0f ms (BT)", comp * 1000) : ""
        effectsInfo("\(Self.isStopWord(name) ? "⏹" : "▶️") effect '\(name)'\(delay)")
        guard comp > 0 else { fireEffect(name); return }
        // The gap is ~0.8 s and the room keeps pressing: a stop-all (the next
        // tile's pre-press stop, a re-tap, the 🛑, a suspend) that lands inside
        // it has already cleared the screen, and a visual that then appears is
        // one nobody asked for — its paired `/stop` is spent. Not cancelled,
        // outvoted: see `DeferredFires`.
        let queuedAt = deferredFires.ticket(for: name)
        DispatchQueue.main.asyncAfter(deadline: .now() + comp) { [weak self] in
            guard let self else { return }
            guard self.deferredFires.stillWanted(queuedAt, effect: name) else {
                effectsInfo("⏹ dropping deferred effect '\(name)' — a stop landed while it waited")
                return
            }
            self.fireEffect(name)
        }
    }

    private func fireEffect(_ name: String) {
        overlayPanel.refreshScreenFrame()
        switch name {
        case "earthquake":    animator.showBrokenGlass(playSound: false)
        // The siren's vignette: `/alarm/start`, through `runEffect` like any
        // other picture, so that it starts when the sound is heard.
        case EffectsCatalog.sirenEffectName: startAlarm()
        case "explosion":     animator.showExplosionGif(playSound: false)
        case "game-over":     animator.showGameOver()
        case "game-over/stop": animator.stopGameOver()
        case "broken-glass":  animator.showBrokenGlass(playSound: false)
        case "pulse":         animator.startPulseOverlay(playSound: false)
        case "pulse/stop":    animator.stopPulseOverlay()
        case "applause":      animator.showApplause(playSound: false)
        case "applause/stop": animator.stopApplause()
        case "heartbeat":     animator.showHeartbeat()
        // 🔍 Tile #6 (Pink Panther): a drawn magnifying glass rides the pointer
        // and magnifies ONLY what is inside its lens, for the length of the clip.
        case "magnifier":     animator.showMagnifier()
        case "magnifier/stop": animator.stopMagnifier()
        case "spiral-hearts": animator.showSpiralHearts()
        case "spiral-hearts/stop": animator.stopSpiralHearts()
        case "fireworks":     animator.showFireworks(playSound: false)
        case "fear":          animator.showFear(playSound: false)
        case "fail":          animator.showFail(playSound: false)
        case "wazzup":        animator.showWazzup(playSound: false)
        case "blood-drip":    animator.showBloodDrip(playSound: false)
        case "sonar":         animator.showSonar(playSound: true)
        case "sepia":         animator.showSepia(playSound: false)
        case "fire-alarm":    animator.showFireAlarm(playSound: false)
        case "siren-lamp":    animator.showSirenLamp(playSound: false)
        case "bullet-holes":  animator.showBulletHoles()
        case "phone-ring":    animator.showPhoneRing(playSound: false)
        case "fbi-knock":     animator.showFbiKnock(playSound: false)
        case "dark-door":     animator.showDarkDoor(playSound: false)
        // Beethoven owns its audio for the same reason the sonar does — the
        // cue is INSIDE the clip — so unlike every other silent effect this one
        // is fired WITH sound.
        case "beethoven":     animator.showBeethoven(playSound: true)
        case "brother":       animator.showBrother(playSound: false)
        case "brother/stop":  animator.stopBrother()
        case "gangnam":       animator.showGangnam(playSound: false)
        case "gangnam/stop":  animator.stopGangnam()
        // Owns its audio since 2026-10-27, the fire's way: the press arms a 🫶
        // pointer and the clip starts with the click that sends the hands in.
        case "love-hands":    animator.showLoveHands(playSound: true)
        case "love-hands/stop": animator.stopLoveHands()
        case "star-wars":     animator.showStarWars(playSound: false)
        case "star-wars/stop": animator.stopStarWars()
        case "tsunami":       animator.showTsunami()
        case "tsunami/stop":  animator.stopTsunami()
        case "gong":          animator.showGong(playSound: false)
        case "grenade":       animator.showGrenade(playSound: false)
        case "poop-grenade":  animator.showGrenade(playSound: false, poop: true)
        case "rainbow":       animator.showRainbow(playSound: false)
        case "rainbow/stop":  animator.stopRainbow()
        case "snow":          animator.showSnow()
        case "snow/stop":     animator.stopSnow()
        case "storm":         animator.showStorm()
        case "storm/stop":    animator.stopStorm()
        case "sparta":        animator.showSparta()
        case "heaven":        animator.showHeaven()
        case "heaven/stop":   animator.stopHeaven()
        case "cavalry":       animator.showCavalry(playSound: false)
        case "counter-strike": animator.showCounterStrike(playSound: false)
        case "wasnt-me":      animator.showWasntMe(playSound: false)
        case "chainsaw":      animator.showChainsawCursor()
        case "chainsaw/stop": animator.stopChainsawCursor()
        // Owns its audio since 2026-10-06: the crackle starts on the first
        // fire struck, not on the press, so the routed play stays silent.
        case "fire":          animator.showFireCursor(playSound: true)
        case "fire/stop":     animator.stopFireCursor()
        // The hands blink on the beat, so they need to know when the clip is HEARD.
        case "cant-touch-this":      animator.showCantTouchThis(heardIn: heardIn(CantTouchThisSession.clip))
        case "cant-touch-this/stop": animator.stopCantTouchThis()
        // Like the sonar: the minions' cue sits 23.83 s inside the combined
        // clip, so the effect owns its audio — the routed /sound/play path plays
        // the clip and starts the visual itself; a direct trigger plays both.
        case "universal-minions": animator.showUniversalMinions(playSound: true)
        // Same effect, audio started 1 s before the cue — for checking the
        // animation without sitting through the 24 s fanfare.
        case "universal-minions/preview":
            animator.showUniversalMinions(playSound: true, skip: EmojiAnimator.universalMinionsCue - 1)
        case "wrong-x":       animator.showWrongX(playSound: false)
        case "drum-roll":     animator.showDrumRoll(playSound: false)
        case "drum-roll/stop": animator.stopDrumRoll()
        case "phoenix":       animator.showPhoenix()
        case "money":         animator.showMoneyRise()
        case "iris":          animator.showIrisClose()
        // 📺 The tail of game-over, addressable on its own so the closing can be
        // rehearsed without sitting through the picture and the clip first.
        case "crt-shutdown":  animator.showCrtShutdown()
        case "skull-boom":    _ = animator.showSkullBoom(playSound: false)
        case "wolf-howl":     animator.showWolfHowl()
        case "cricket-moon":  animator.showCricketMoon()
        case "cricket-moon/stop": animator.stopCricketMoon()
        case "terminator":    animator.showTerminator()
        case "terminator/stop": animator.stopTerminator()
        case "small-dog":     animator.showSmallDog(playSound: false)
        case "elephant":      animator.showElephant()
        case "elephant/stop": animator.stopElephant()
        case "panda":         animator.showPanda()
        case "panda/stop":    animator.stopPanda()
        case "bear":          animator.showBear()
        case "bear/stop":     animator.stopBear()
        case "opus":          animator.showOpus()
        case "opus/stop":     animator.stopOpus()
        case "fable":         animator.showFable()
        case "fable/stop":    animator.stopFable()
        case "inarius":       animator.showInarius()
        case "inarius/stop":  animator.stopInarius()
        case "penguin":       animator.showPenguin()
        case "penguin/stop":  animator.stopPenguin()
        case "grilled":       animator.showGrilled()
        case "grilled/stop":  animator.stopGrilled()
        case "power":         animator.showPower()
        case "power/stop":    animator.stopPower()
        case "bug":           animator.showBugWalk()
        case "bug/stop":      animator.stopBugWalk()
        case "eye":           animator.showEyeTower()
        case "eye/stop":      animator.stopEyeTower()
        case "eye/collapse":  animator.collapseEyeTower()
        case "claude-peek":
            animator.showClaudePeek()
            // 🦀 He says hello in his entrance mood, then notices what is in
            // the pointer's hand (`ClawdMood`).
            if whipIsShowing { animator.clawdFeel(.scared, after: 1.3) }
            if prayIsShowing { animator.clawdFeel(.hopeful, after: 1.3) }
        case "claude-peek/stop": animator.stopClaudePeek()
        // The hop + 😮 mouth a whip HIT gives him, without having to aim one.
        case "claude-peek/flinch": animator.whipClaudePeek()
        case "heart":         animator.spawnEmoji("❤️")
        case "confetti":      animator.spawnConfetti()
        case "corner-confetti": animator.spawnCornerConfetti()
        // 🎉 Tile #88: one party-popper shot from the left or right edge per
        // press — untracked and stackable, so a restartable tile can fire it
        // as fast as a finger taps (`PartyPopper`).
        case "party-popper":  animator.showPartyPopper()
        case "zorro":         animator.showZorro()
        case "laugh":         animator.showLaugh()
        case "sketch-arrow":  animator.showSketchArrow()
        case "checkmark":     animator.showCheckmark()
        case "coffee":
            // Spawn a few rising ☕ so the pour can be exercised headlessly —
            // move the cursor onto one: it becomes a pot and fills the cup,
            // which pops (small) when full. Three at once is NOT a salvo (that
            // needs more than three inside one second), so these fill and pop
            // rather than shake and burst.
            for emoji in EffectsConfig.shared.chargeEmoji.prefix(1) {
                for _ in 0..<3 { animator.spawnEmoji(emoji) }
            }
        case "coffee/storm":
            // A salvo of ~8 ☕: the cups rise like any other, and each one the
            // pot fills is still a vote (−1) — a flood no longer arms anything.
            animator.spawnCoffeeStormForTest()
        case "coffee/won":
            // Addons: a ☕ −1 just took the UNTIL BREAK watch to zero. Yee-haw,
            // and the cups the pot fills from now on burst big with fireworks
            // (and pay nothing) until 10 s pass without a ☕.
            animator.coffeeBreakWon()
        case "coffee/armed":
            // Addons: the ☕ that just popped will empty the UNTIL BREAK watch
            // once its −1 lands. Turn the next cups into fireworks NOW — the
            // room keeps filling cups during that second of flight — but keep
            // the yee-haw for the landing (`coffee/won`).
            animator.coffeeBreakArmed()
        case "coffee/pop":
            // Skip the salvo and the pot entirely: burst a ☕ mid-screen and fire
            // the same event a real payoff fires, so the whole chain can be
            // checked headlessly.
            if let at = animator.popCoffeeForTest() {
                EventWebhook.coffeePopped(at: at)
            }
        case "green-flash":
            // Link-confirmation: a green screenshot-style border.
            if let screen = EdgeFlash.builtInScreen {
                EdgeFlash.flash(on: screen, duration: 4.5, color: .systemGreen)
            }
        case "click":
            // Audible tap, paired with the green-flash as "the link works".
            SoundManager.shared.playOverlapping("click.wav", volume: 0.7)
        case "whip":
            toggleWhip()
        case "whip/crack":
            whipController?.forceCrack()
        case "pray", "ave-maria":
            if prayIsShowing { prayController?.hide() } else { startAveMaria(volume: nil) }
        case "red-button":
            startRedButton()
        case "red-button/click":
            redButtonController?.click()
        case "pray/sing":
            prayController?.sing()
        case "pray/bigger":
            prayController?.resize(notches: 1)
        case "pray/smaller":
            prayController?.resize(notches: -1)
        case "snap":
            toggleSnap()
        case "snap/click":
            snapController?.snap()
        case "posse":
            togglePosse()
        case "posse/click":
            posseController?.summon()
        case "stop-all":
            stopAll()
        default:
            // 🦀 `/effect/claude-peek/feel/<mood>`: a mood without its trigger.
            if name.hasPrefix("claude-peek/feel/"),
               let mood = ClawdMood(rawValue: String(name.dropFirst("claude-peek/feel/".count))) {
                animator.clawdFeel(mood)
                return
            }
            effectsInfo("unknown effect '\(name)'")
        }
    }

    /// Is anything running that a `stopAll()` would take down? The ⭐/🛑 status
    /// item asks this a few times a second.
    ///
    /// Deliberately **the same four things `stopAll` below touches, in the same
    /// order** — and nothing else. The icon is a promise that clicking it
    /// clears the screen, so the set it watches and the set it clears have to
    /// be one set; a fifth thing here would mean a 🛑 that a click cannot
    /// honour. All four are state that already existed and that `GET /state`
    /// already publishes (`playing`, `activeEffects`, `whipShowing`), so there
    /// is no second copy of "what is running" to drift.
    ///
    /// `whipIsShowing` is in there as a full member, not as an afterthought: an
    /// armed whip is a *mode*, not an animation — while it is up, Return and
    /// mouse buttons 6/7 crack it and a click types the scold macro into the
    /// front app (`EffectsHotkeyTap` gates all three on exactly this flag). So
    /// it is the one thing here that can still be "running" with nothing
    /// moving on screen, and the one a person is most likely to want killed
    /// from the menu bar. `stopAll()` disarms it through `WhipController.hide()`,
    /// which takes the panel down, drops the Esc monitors and stops the
    /// Bluetooth warm — after which `isShowing` is false and the tap stops
    /// gating on it. Trade-off, deliberately accepted: the whip has no deadline
    /// of its own, so the status item shows 🛑 for as long as it is out.
    ///
    /// What it does NOT see is the handful of overlays kept outside
    /// `activeEffects` on purpose (the 🕳️ iris, the spiral hearts…) and the
    /// short spawns that were never tracked at all (rising emoji, confetti, the
    /// press caption — `stopAll` hides it, but it lives 6 s at most).
    /// The 🪚 chainsaw is the exception, asked for by name since it stopped
    /// ending on its own (2026-09-23): a saw that runs until Escape is exactly
    /// what someone reaches for the 🛑 to kill. The first group is a real gap of at most one
    /// icon; the second is gone before a hand could reach the menu bar.
    var isAnythingRunning: Bool {
        SoundManager.shared.isTabletSoundPlaying
            || !animator.activeEffectNames.isEmpty
            || progressBar.isRunning
            || whipIsShowing
            || prayIsShowing
            || snapIsShowing
            || posseIsShowing
            || RedButtonController.isUp
            || animator.isChainsawRunning
            || animator.isFireRunning
            || animator.isCantTouchRunning
            || animator.isBombRunning
            || PopperCheer.shared.isPlaying
    }

    /// One tile pressed again while it runs (`/sound/stop/<asset>`): its clip,
    /// its desktop effect and its looping stop-effect end; every other tile's
    /// keep going. `stopAll` is still the panic button for everything.
    func stopTile(_ asset: String) {
        SoundManager.shared.stopTabletSound(tile: asset)
        CaptionOverlay.hide(asset: asset)
        // A visual still waiting out the Bluetooth gap must not draw after this.
        for effect in Set([EffectsCatalog.effectName(forAsset: asset),
                           SoundEffectMap.pressEffect(for: asset)].compactMap { $0 }) {
            deferredFires.stopped(effect: effect)
        }
        if let effect = EffectsCatalog.effectName(forAsset: asset) { animator.stopEffect(named: effect) }
        if let stop = SoundEffectMap.stopEffect(for: asset) { runEffect(stop) }
        // Here and not in `onStop`, which also fires when the clip simply ends:
        // these two outlive their clip, and only a re-press takes them down.
        if asset == PrayController.tile { prayController?.hide() }
        if asset == RedButtonController.tile { redButtonController?.hide() }
        if routedPlay?.asset == asset { playing = nil; routedPlay = nil }
        effectsInfo("⏹ \(asset) stopped by a re-press — the rest keep running")
    }

    /// ♾️ `GET /sound/running/<asset>` — whether an open-ended tile's effect is
    /// still up; `nil` for any other tile (`OpenEndedTiles`).
    func isOpenEndedTileRunning(_ asset: String) -> Bool? {
        OpenEndedTiles.isRunning(asset, animator: animator)
    }

    func stopAll() {
        deferredFires.stopped()
        // Only when there is something to clear: the tablet fires one of these
        // before every press, and the ▶️ line already records the press.
        if isAnythingRunning { effectsInfo("🛑 stop-all — clearing \(animator.activeEffectNames)") }
        SoundManager.shared.stopTabletSound()
        playing = nil
        animator.stopAllActiveEffects()
        PopperCheer.shared.stop()
        progressBar.cancel()
        // The whip is an overlay like any other: "silence everything" takes it
        // down too — and, unlike ⌃W, the words it already threw.
        whipController?.hide(keepingPleas: false)
        prayController?.hide()
        snapController?.hide()
        posseController?.hide()
        CaptionOverlay.hide()
    }

    // MARK: - Whip

    /// ⌃W: the selected mode on or off (`PointerMode`, 2026-10-21). Whatever
    /// mode is up — even one the menu put there — goes away; with nothing up,
    /// the remembered selection comes back. The whip's show edge never types —
    /// the Ctrl+C + scold macro only fires on a click while it is up.
    func toggleSelectedMode() {
        if showingMode != nil {
            hideModes()
        } else {
            show(PointerModeStore.selected)
        }
    }

    /// ⌃⇧W: the next mode — after the one on screen, or after the selection
    /// when nothing is — shown at once, so the switch is seen, and remembered.
    func nextMode() {
        show((showingMode ?? PointerModeStore.selected).next)
    }

    private var showingMode: PointerMode? {
        if whipIsShowing { return .whip }
        if snapIsShowing { return .snap }
        if posseIsShowing { return .posse }
        return nil
    }

    private func show(_ mode: PointerMode) {
        guard showingMode != mode else { return }
        switch mode {
        case .whip: toggleWhip()
        case .snap: toggleSnap()
        case .posse: togglePosse()
        }
    }

    /// One mode under the pointer at a time: drawing one puts the others away.
    private func hideModes() {
        whipController?.hide()
        prayController?.hide()
        snapController?.hide()
        posseController?.hide()
        redButtonController?.hide()
    }

    /// The whip on or off — the menu row and `/effect/whip`; ⌃W goes through
    /// `toggleSelectedMode`. Showing any mode makes it the selection.
    func toggleWhip() {
        if let controller = whipController, controller.isShowing {
            controller.hide()
            return
        }
        hideModes()
        PointerModeStore.selected = .whip
        let controller = whipController ?? WhipController()
        whipController = controller
        controller.onEscape = { [weak self] in self?.whipController?.hide() }
        // The claude-peek mascot jumps when the rope HITS him, with sparks where
        // it touched (2026-10-16; until then every crack anywhere did it).
        // Wired here so the overlay keeps knowing nothing about the effects it
        // triggers; a no-op while he is not on screen.
        // A hit sounds like a crack even when the tip never snapped.
        controller.onRope = { [weak self, weak controller] points, speeds in
            if self?.animator.whipLash(points: points, speeds: speeds) == true { controller?.struck() }
        }
        controller.show()
        // 🦀 The whip is out: Clawd, if he is on screen, is scared of it.
        animator.clawdFeel(.scared)
    }

    /// 🙏 #9: the hymn, and the hands that plant a man on each click
    /// (`PrayOverlay.swift`). Returns how long a run with no click lasts.
    @discardableResult
    func startAveMaria(volume: Float?) -> TimeInterval {
        hideModes()
        let controller = prayController ?? PrayController()
        prayController = controller
        controller.onEscape = { [weak self] in self?.prayController?.hide() }
        // 🦀 The praying man gives Clawd hope — when he shows, and each time
        // one is planted and starts to pray.
        controller.onSing = { [weak self] in self?.animator.clawdFeel(.hopeful) }
        // 💬 Its subtitles come with the hymn, i.e. with the first click.
        controller.onHymnStart = { [weak self] heardIn in
            self?.showCaption(for: PrayController.tile, after: heardIn)
        }
        let lasts = controller.show(volume: volume)
        animator.clawdFeel(.hopeful)
        return lasts
    }

    /// 🔴 #7: the pointer is a red button for as long as the clip runs
    /// (`RedButtonOverlay.swift`).
    func startRedButton() {
        hideModes()
        let controller = redButtonController ?? RedButtonController()
        redButtonController = controller
        controller.onEscape = { [weak self] in self?.redButtonController?.hide() }
        controller.show(clipSeconds: SoundManager.shared.soundDuration(RedButtonController.tile) ?? 8.26)
    }

    /// 🫰 A hand snapping its fingers on each click (`SnapOverlay.swift`).
    /// A toggle, exclusive with the other two.
    func toggleSnap() {
        if let controller = snapController, controller.isShowing {
            controller.hide()
            return
        }
        hideModes()
        PointerModeStore.selected = .snap
        let controller = snapController ?? SnapController()
        snapController = controller
        controller.onEscape = { [weak self] in self?.snapController?.hide() }
        // 🦀 A finger snap and Clawd is cool again.
        controller.onSnap = { [weak self] in self?.animator.clawdFeel(.cool) }
        controller.show()
    }

    /// 🤠 Stick-men walking in, one per click, and lashing at the pointer
    /// (`PosseOverlay.swift`). A toggle, exclusive with the others.
    func togglePosse() {
        if let controller = posseController, controller.isShowing {
            controller.hide()
            return
        }
        hideModes()
        PointerModeStore.selected = .posse
        let controller = posseController ?? PosseController()
        posseController = controller
        controller.onEscape = { [weak self] in self?.posseController?.hide() }
        // 🦀 Seven men with whips: Clawd, if he is on screen, is scared.
        controller.onCrack = { [weak self] in self?.animator.clawdFeel(.scared) }
        controller.show()
        animator.clawdFeel(.scared)
    }

    // MARK: - Sound

    /// `GET /sound/play/<file>`. Returns the JSON body, or nil for 404.
    ///
    /// Several tiles are not plain playback: their visual has to start from the
    /// same call as their audio because the cue lives at a fixed offset INSIDE
    /// the clip, and a separately-clocked visual slides off it.
    func playSound(_ name: String, volumePct: Int?) -> String? {
        // Every tile plays its own file: the alternating pairs (#19 ⇄ fail2,
        // #49 ⇄ TikTok Core) became layer-B tiles on 2026-11-12, so what was
        // asked for is what plays.
        let requested = name

        let volume = volumePct.map { Float($0) / 100 }
        // 🔉 Every clip started below plays at the TILE's own volume
        // (`SoundGains`), whichever file it turns out to be.
        SoundManager.shared.routedTile = requested
        defer { SoundManager.shared.routedTile = nil }

        // A 404 hands the clip back to the client: its press is not ours to delay.
        routedPlay = nil
        func remember(_ ms: Int) -> String {
            playing = (name, ms, Date())
            // Read here, at the play: this close to the start it is the wait the
            // clip got, while read at the press it would already have shrunk.
            routedPlay = (requested, Date(), SoundTimingConfig.shared.currentBluetoothCompensation)
            // ♾️ `durationMs` stays for clients that predate `open`. Suspended,
            // nothing is drawn and the plain clip's length is the truth.
            let open = OpenEndedTiles.isOpenEnded(requested) && !isSuspended ? ",\"open\":true" : ""
            return "{\"ok\":true,\"durationMs\":\(ms)\(open)}"
        }

        // ⏸️ The hold is on what is DRAWN, not on what is heard: while a crop is
        // being framed the inside-the-clip visuals below step aside and the clip
        // plays down the plain routed path. This is the one door the `runEffect`
        // gate never sees, because these start from this call rather than from
        // a `/sound/pressed` — and `playPathVisuals` is the list of exactly
        // those, kept honest by `SoundEffectMapDriftTests`.
        if isSuspended, let visual = SoundEffectMap.playPathVisuals[name] {
            effectsInfo("⏸️ suspended — \(name) plays without its '\(visual)'")
            guard let duration = SoundManager.shared.playTabletSound(name, volume: volume) else { return nil }
            return remember(Int(duration * 1000))
        }

        // Tile #9 (🙏 Ave Maria): the long take in the clip's place, so that
        // clicks can stretch it — the visual owns the audio.
        if name == "09_ave_maria.mp3" {
            return remember(Int(startAveMaria(volume: volume) * 1000))
        }
        // The radar sound drives the full 🛰️ sonar effect (animation + its own
        // beep-synced audio) instead of plain routed playback.
        if name == "23_radar.mp3" {
            animator.showSonar(playSound: true)
            return remember(5459)
        }
        // Tile #53 was repurposed into 💸 money: every press is one "ching"
        // (layered, not preempting) and one round of rising dollars, struck
        // together at the slot `MoneyPacer` gives it — at least 0.25 s after the
        // previous ching, so hammering the tile is a clean ching-ching-ching, not
        // a smear. A press past the short queue is dropped, sound and dollars both.
        if name == "53_rain.mp3" {
            let now = ProcessInfo.processInfo.systemUptime
            guard let delay = moneyPacer.slot(at: now) else {
                effectsInfo("💸 press dropped — two chings already queued")
                return remember(Int((moneyPacer.lastSlot - now + moneyChingLength) * 1000))
            }
            guard let duration = SoundManager.shared.playOverlappingTabletSound(TileAudio.moneySound, after: delay, volume: volume) else { return nil }
            moneyChingLength = duration
            if delay > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [animator] in animator.showMoneyRise() }
            } else {
                animator.showMoneyRise()
            }
            return remember(Int((delay + duration) * 1000))
        }
        // Tile #88 (🎉 party popper): presses queue up and go off at least
        // `PopperPacer.minGap` apart with a little jitter, the pop and the shot
        // struck together at that slot — layered, so a pop never cuts the last.
        if name == "88_confetti.mp3" {
            let now = ProcessInfo.processInfo.systemUptime
            guard let delay = popperPacer.slot(at: now) else {
                effectsInfo("🎉 press dropped — \(PopperPacer.maxQueued) shots already queued")
                return remember(Int((popperPacer.lastSlot - now + 0.6) * 1000))
            }
            guard let duration = SoundManager.shared.playOverlappingTabletSound(name, after: delay, volume: volume) else { return nil }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [animator] in animator.showPartyPopper() }
            return remember(Int((delay + duration) * 1000))
        }
        // Tile #31 (🕳️ iris close): silent by design, so it plays the gong
        // (~8.6 s ≈ the iris length) to keep every tile audible. The blackout is
        // driven by the press path.
        if name == "31_tarzan.mp3" {
            guard let duration = SoundManager.shared.playTabletSound(TileAudio.irisSound, volume: volume) else { return nil }
            return remember(Int(duration * 1000))
        }
        // Tile #13 (💓 heartbeat): the zoom peaks on each measured onset.
        if name == "13_heartbeat.mp3" {
            let duration = animator.showHeartbeat(playSound: true, volume: volume)
            guard duration > 0 else { return nil }
            return remember(Int(duration * 1000))
        }
        // Tile #64 (🚪 FBI): the screen lurches on each bang, the first 22 ms in.
        if name == "64_fbi.mp3" {
            let duration = animator.showFbiKnock(playSound: true, volume: volume)
            guard duration > 0 else { return nil }
            return remember(Int(duration * 1000))
        }
        // Tile #25 (🚪 dark door): the desktop is punched in on each of the
        // seven knocks, the first 24 ms in — so the visual must already hold the
        // capture when the audio starts, and therefore owns it.
        if name == "25_dark_door.mp3" {
            let duration = animator.showDarkDoor(playSound: true, volume: volume)
            guard duration > 0 else { return nil }
            return remember(Int(duration * 1000))
        }
        // Tile #39 (💀 skull boom): the cranium blows off on the phonk drop,
        // 0.5 s into the clip — the visual owns the audio, the FBI knock's way.
        if name == "39_skull_boom.mp3" {
            let duration = animator.showSkullBoom(playSound: true, volume: volume)
            guard duration > 0 else { return nil }
            return remember(Int(duration * 1000))
        }
        // Tile #44 (🐕 small dog): the mouth and the jump are cut to the clip's
        // ten barks, the first 0.22 s in — pressed from the panel, the dog came
        // up behind the bark on the press path, so the visual owns the audio.
        if name == "44_small_dog.mp3" {
            let duration = animator.showSmallDog(playSound: true, volume: volume)
            guard duration > 0 else { return nil }
            return remember(Int(duration * 1000))
        }
        // Tile #24 (🛡️ This is Sparta): the shield takes the three words as hammer
        // blows, 3.6 s into the clip, so the visual owns the audio.
        if name == "24_this_is_sparta.mp3" {
            let duration = animator.showSparta(playSound: true, volume: volume)
            guard duration > 0 else { return nil }
            return remember(Int(duration * 1000))
        }
        // Tile #51 (🎼 Beethoven): six hits 0.11 s apart.
        if name == "51_beethoven.mp3" {
            let duration = animator.showBeethoven(playSound: true, volume: volume)
            guard duration > 0 else { return nil }
            return remember(Int(duration * 1000))
        }
        // Tile #14 (🌍 Universal fanfare): the matted minions animation enters
        // at a fixed point INSIDE the combined clip — the tile's fanfare gives
        // way to the clip's own tail 23.83 s in — so the effect owns the audio,
        // same reason as the radar. The tablet never plays its own copy.
        if name == "14_universal.mp3" {
            let duration = animator.showUniversalMinions(playSound: true, volume: volume)
            guard duration > 0 else { return nil }
            return remember(Int(duration * 1000))
        }
        // Tile #34 (🔥 phoenix): the Mac owns the cry (`phoenix.mp3`, faded in
        // unison with the visual) and the client's own file is a silent
        // placeholder, so nothing is routed here. Report the phoenix's ON-SCREEN
        // life, not the placeholder's ~0: a non-restartable tile only stops on a
        // re-tap while the client still thinks it is playing, and a 1 ms answer
        // ended that window instantly.
        if name == "34_phoenix.mp3" {
            return remember(Int(EmojiAnimator.phoenixDuration * 1000))
        }
        // Tile #22 (🔫 minigun → the Counter-Strike AK-47): SILENT on the
        // press since 2026-09-23. The gun comes up at rest and the noise is the
        // trigger's — it plays only while the left button is held
        // (`EmojiAnimator.pullMinigunTrigger`), so the client's play request
        // must not start it. The tile stays lit for the gun's idle lifetime.
        // Unlike the FBI knock this tile stays in `SoundEffectMap`: the visual
        // still starts from the press.
        if name == "22_minigun.mp3" {
            return remember(Int(EmojiAnimator.minigunIdleLifetime * 1000))
        }
        // Tile #18 (🪚 chainsaw): SILENT on the press since 2026-09-23, same
        // reasoning as the AK-47 above. The saw now idles until Escape and
        // screams only while the button is held, so its engine noise is the
        // animator's own (`ChainsawSound`) and a clip that ends by itself has
        // nothing to add. The tile stays lit for the clip's old length; its
        // completion stop maps to nothing (no `onStop` entry), so the saw
        // outlives it.
        if name == "18_chainsaw.mp3" {
            return remember(Int(EmojiAnimator.chainsawTileLitDuration * 1000))
        }
        // Tile #11 (🔥 fire): SILENT on the press since 2026-10-06. The crackle
        // starts with the first fire he strikes (`EmojiAnimator.plantFireAtCursor`),
        // so the routed play only leaves its volume for that moment. The tile
        // stays lit for the clip's length; its completion stop maps to nothing
        // (no `onStop` entry, the chainsaw's reason) — it would arrive a clip's
        // length after the PRESS and cut a crackle that began at the first click.
        if name == "11_fire.mp3" {
            EmojiAnimator.firePressVolume = volume
            return remember(Int(EmojiAnimator.fireFallbackDuration * 1000))
        }
        // Tile #41 (🫶 love hands): SILENT on the press since 2026-10-27, the
        // fire's arrangement. The press arms a 🫶 pointer; the click picks where
        // the hands meet and starts the clip (`launchLoveHandsAtCursor`), so this
        // request only parks its volume. Lit for the arm window plus the clip,
        // so its completion stop never cuts a run that was clicked late. While
        // suspended the press draws nothing, so the clip plays plainly below.
        if name == "41_love_hearts.mp3", !isSuspended {
            EmojiAnimator.loveHandsPressVolume = volume
            return remember(Int(EmojiAnimator.loveHandsTileLitDuration * 1000))
        }
        // Tile #69 (👻 wazzup ghost): the mask starts sliding in immediately
        // (`showWazzup`, fired by the client's separate `/sound/pressed`
        // request), but the SCREAM must wait until the slide has settled and
        // the stillness beat has run out — Victor's ask, and the whole point of
        // the rework: silence after the slide is what sells the scare, not the
        // scream landing over a still-moving image. Same mechanism as tile
        // #22's aim lead-in: the number is owned by the animation's own
        // timeline (`EmojiAnimator.wazzupLeadIn`), not by the tablet-tunable
        // `sound-timing.json`.
        // Tile #73 (🔫 Counter-Strike): the squad comes up on the press and
        // "Go, go, go!" lands `counterStrikeLeadIn` later — the wazzup's
        // mechanism, the number owned by the animation (Victor, 2026-11-02).
        if name == "73_counter_strike.mp3" {
            guard let duration = SoundManager.shared.playTabletSound(
                name, volume: volume,
                lead: EmojiAnimator.counterStrikeLeadIn) else { return nil }
            return remember(Int(duration * 1000))
        }
        if name == WazzupCorner.soundName {
            guard let duration = SoundManager.shared.playTabletSound(
                name, volume: volume,
                lead: EmojiAnimator.wazzupLeadIn) else { return nil }
            effectsInfo("👻 wazzup scream scheduled +\(EmojiAnimator.wazzupLeadIn)s (before any BT compensation), durationMs \(Int(duration * 1000))")
            return remember(Int(duration * 1000))
        }
        // Tile #27 (👏 applause): the clip is played 30 % shorter (tail faded)
        // so the audible clapping matches the trimmed GIF.
        if name == "27_clapping.mp3" {
            guard let duration = SoundManager.shared.playTabletSoundClipped("27_clapping.mp3", fraction: 0.7, volume: volume) else { return nil }
            return remember(Int(duration * 1000))
        }
        guard let duration = SoundManager.shared.playTabletSound(name, volume: volume) else { return nil }
        return remember(Int(duration * 1000))
    }
}
