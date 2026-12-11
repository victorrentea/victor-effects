import AppKit
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let pidFilePath: String
    private let myPID: Int32

    let menuBar = MenuBar()

    private var overlayPanel: OverlayPanel!
    private(set) var engine: EffectsEngine!
    private(set) var router: EffectsRouter!
    private var server: EffectsHttpServer!
    private var hotkeyTap: EffectsHotkeyTap!
    private var coffeeMonitor: CoffeePourMonitor!
    private var panelController: ThumbnailPanelController!
    private var keepAlive: BluetoothKeepAlive?
    private var accessibilityRetry: Timer?

    init(pidFilePath: String, myPID: Int32) {
        self.pidFilePath = pidFilePath
        self.myPID = myPID
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = EffectsConfig.shared   // logs what it loaded
        SoundManager.warmUpAudioStack()
        // ＋ Clips made louder on disk whose render is missing or stale (the
        // original was replaced) are rendered again now, in the background.
        DiskBoosts.shared.resume()
        // 🔺 The ▲ table, without waiting for the tablet's first ping (the sounds
        // hash it is keyed on needs a moment to warm up; the ping retries anyway).
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { RecommendedVolumes.refreshIfStale() }

        // Both grants are asked for ONCE, here, before anything needs them.
        requestPermissionsAtLaunch()

        guard !NSScreen.screens.isEmpty else { fatalError("No screens available") }
        overlayPanel = OverlayPanel(screen: Screens.overlayScreen() ?? NSScreen.screens[0])
        overlayPanel.orderFrontRegardless()
        // The caption window exists from launch, so the window list has it
        // before anything builds a capture filter that should leave it out.
        CaptionOverlay.prepare()
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        engine = EffectsEngine(overlayPanel: overlayPanel)
        engine.startWatchdog()

        // ⌥⇧ zoom (victor-mac) moves the cursor the room sees away from
        // the real pointer; effects drawn at the cursor follow the visible one.
        VisibleCursor.start()

        router = EffectsRouter(engine: engine)
        // The tap IS the feature now: the checkbox that used to have to agree
        // with it is gone, so `panelMonitor` means exactly "the right-⌘ hold is
        // being watched".
        router.panelMonitorActive = { [weak self] in self?.hotkeyTap?.isActive == true }

        panelController = ThumbnailPanelController(router: router)
        panelController.claimRouterHooks()

        server = EffectsHttpServer(router: router)
        server.start(port: EffectsConfig.shared.port, lanAccess: EffectsConfig.shared.lanAccess)

        coffeeMonitor = CoffeePourMonitor(animator: engine.animator)
        coffeeMonitor.start()

        keepAlive = BluetoothKeepAlive()
        keepAlive?.start()
        SpeakerBattery.shared.start()

        installHotkeyTap()

        menuBar.setup()
        menuBar.onStopAll = { [weak self] in self?.engine.stopAll() }
        // The 🛑 face of the status item. Handed the engine's own answer rather
        // than a flag this class would have to keep in step: anything that
        // starts or ends an effect — a route, a tile press, the panel, an
        // effect's own self-termination timer — moves it without knowing the
        // menu bar exists.
        menuBar.isBusy = { [weak self] in self?.engine.isAnythingRunning ?? false }
        menuBar.onWhip = { [weak self] in self?.engine.toggleWhip() }
        menuBar.onSnap = { [weak self] in self?.engine.toggleSnap() }
        menuBar.onPosse = { [weak self] in self?.engine.togglePosse() }
        menuBar.onShowPanel = { [weak self] page in self?.panelController.showFromMenu(page: page) }
        // Same shape as `isBusy`: the row asks the keep-alive what it is doing
        // at the moment it is drawn, so a speaker connecting or dropping never
        // has to find the menu bar to correct it.
        menuBar.keepAliveState = { [weak self] in self?.keepAlive?.state ?? .off }
        menuBar.onToggleKeepAlive = { [weak self] in
            guard let keepAlive = self?.keepAlive else { return }
            // The switch, not the state: `idle` is switched ON with no speaker
            // in range, and clicking it has to mean "off", not "on again".
            keepAlive.setEnabled(!keepAlive.isEnabled)
        }
        menuBar.onQuit = { [weak self] in self?.tearDownForReplacement() }

        // Warm the manifest (a few MB of SHA-256) off the main thread: /ping is
        // proxied with about a 1.5 s budget and answers from this cache only.
        SoundsManifest.warm()
        DispatchQueue.global(qos: .utility).async { _ = TilesManifest.tilesHash }
        // Same for the brother GIF, whose decode is long enough to be visible.
        EmojiAnimator.warmBrotherCache()
        // And the 🐕 small dog, whose clip starts in the same call as its frames.
        EmojiAnimator.warmSmallDogCache()

        effectsInfo("Victor Effects ready — build \(MenuBar.BUILD_TIME), port \(EffectsConfig.shared.port)")
    }

    // MARK: - Hotkeys

    private func installHotkeyTap() {
        let tap = EffectsHotkeyTap()
        hotkeyTap = tap
        tap.whipShowing = { [weak self] in self?.engine.whipIsShowing ?? false }
        tap.onToggleMode = { [weak self] in self?.engine.toggleSelectedMode() }
        tap.onNextMode = { [weak self] in self?.engine.nextMode() }
        tap.onCrack = { [weak self] in self?.engine.whip?.forceCrack() }
        // ⌘⌃Q/U/I/O/0/9/8/7/6/5: the same route the HTTP request from Victor
        // Mac took until 2026-11-25, minus the hop.
        tap.onEffectKey = { [weak self] name in
            self?.router.dispatch("/effect/\(name)", source: .other)
        }
        // The panel is a listener on this tap, never an owner: `onRightCommand`
        // fires on the way past and the event continues to the front app.
        tap.onRightCommand = { [weak self] down in self?.panelController.rightCommand(down: down) }
        tap.onRightShift = { [weak self] down in self?.panelController.rightShift(down: down) }
        tap.onKeyWhileRightCommand = { [weak self] in self?.panelController.keyWhileRightCommand() }
        // The board's clicks come from this tap too — the window server does not
        // deliver them to the panel (`ThumbnailPanel.deliverTapClick`).
        tap.onPanelClick = { [weak self] down, point in self?.panelController.tapClick(down: down, at: point) }
        tap.onPointerOverPanel = { [weak self] in self?.panelController.pointerOverPanel() }
        tap.onMoneyClick = { [weak self] point in self?.engine.animator.showMoneyBurst(quartz: point) }

        if tap.start() {
            menuBar.setAccessibilityTrusted(true)
            return
        }
        menuBar.setAccessibilityTrusted(false)
        // Retry rather than give up: the grant usually arrives a minute after
        // the first launch, and an app that needs restarting to notice is an app
        // that gets reported as broken.
        accessibilityRetry?.invalidate()
        accessibilityRetry = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            if self.hotkeyTap.start() {
                self.menuBar.setAccessibilityTrusted(true)
                t.invalidate()
                self.accessibilityRetry = nil
            }
        }
    }

    @objc private func screensChanged() {
        overlayPanel?.refreshScreenFrame()
    }

    // MARK: - Permissions

    /// Ask for **both** grants once, at launch, with the prompting calls.
    ///
    /// Accessibility used to be checked quietly here, on the argument that a
    /// modal at login is one nobody can usefully answer. The argument is wrong
    /// in the only way that matters: **the prompting call is also the
    /// registration**. An app that has only ever called `AXIsProcessTrusted()`
    /// is not a privacy client at all, so System Settings shows a list without
    /// it in it, and "grant Accessibility" becomes a trip through `+` and
    /// /Applications that nobody completes. `AXIsProcessTrustedWithOptions`
    /// puts the row in the pane; the dialog is the side effect, not the point.
    ///
    /// Once per launch, never in the 30 s retry: the retry asks quietly
    /// (`tap.start()` → `AXIsProcessTrusted()`), so a grant that arrives a
    /// minute later still installs the tap without a restart, and a denial does
    /// not turn into a dialog every half minute.
    private func requestPermissionsAtLaunch() {
        // --- Accessibility (the one CGEventTap: ⌃W, the crack, right ⌘) ---
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        let axTrusted = AXIsProcessTrustedWithOptions(options)
        effectsInfo(axTrusted
            ? "🔐 Accessibility: granted"
            : "🔐 Accessibility: NOT granted — asked, so the app is now listed in "
              + "System Settings → Privacy & Security → Accessibility")

        // --- Screen Recording (the effects that distort what is on screen) ---
        // CGPreflightScreenCaptureAccess correctly returns false when permission
        // is not granted. (CGDisplayCreateImage always succeeds but captures
        // only the desktop wallpaper when denied — a silent wrong answer, which
        // is why this one is worth a line in the log on every launch.)
        let capture = CGPreflightScreenCaptureAccess()
        effectsInfo("🔐 Screen Recording (CGPreflightScreenCaptureAccess): \(capture ? "granted" : "NOT granted")")
        if !capture {
            CGRequestScreenCaptureAccess()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                if !CGPreflightScreenCaptureAccess() {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                    }
                }
            }
        }

        // The failure mode that cost a day: **macOS asks once.** After a "Don't
        // Allow" (or a dialog dismissed at login), the row sits in TCC with
        // auth_value 0 and every later `CGRequestScreenCaptureAccess()` and
        // prompting `AXIsProcessTrustedWithOptions` is a silent no-op — no
        // dialog, no error, nothing in the pane moving. The only ways out are a
        // human ticking the box or `tccutil reset`, so the log says both rather
        // than leaving a person to rediscover it.
        if !axTrusted || !capture {
            effectsInfo("🔐 No dialog? Then it was denied before, and macOS never asks twice. "
                + "Tick the row by hand in System Settings, or clear the denial with: "
                + "tccutil reset Accessibility ro.victorrentea.victor-effects ; "
                + "tccutil reset ScreenCapture ro.victorrentea.victor-effects")
        }
    }

    // MARK: - Lifecycle

    /// Reopening the bundle (Spotlight ⏎, Finder, `open`) means "give me a fresh
    /// one", not "bring the wedged one forward" — see `AppRelaunch`.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        AppRelaunch.relaunch(reason: "reopened from Finder/Spotlight")
        return true
    }

    /// Called from `main.swift` on SIGTERM and on a pid-file takeover, and from
    /// `AppRelaunch` before it exits. Must be idempotent.
    func tearDownForReplacement() {
        effectsInfo("Tearing down")
        coffeeMonitor?.stop()
        // Release the port before the replacement tries to bind it — the
        // listener sets allowLocalEndpointReuse, but a stale listener answering
        // requests the new instance should own is worse than a moment's 503.
        server?.stop()
        engine?.stopAll()
    }
}
