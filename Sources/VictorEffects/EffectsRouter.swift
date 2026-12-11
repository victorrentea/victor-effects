import Foundation

/// What a route answers with. A `Data` body rather than a `String` because one
/// route (`/tiles/<image>`) returns JPEG bytes.
struct EffectsResponse: Equatable {
    var status: Int = 200
    var contentType: String = "text/plain; charset=utf-8"
    var body: Data = Data("ok".utf8)

    var text: String { String(decoding: body, as: UTF8.self) }

    static func ok(_ s: String = "ok") -> EffectsResponse {
        EffectsResponse(status: 200, contentType: "text/plain; charset=utf-8", body: Data(s.utf8))
    }
    static func json(_ s: String, status: Int = 200) -> EffectsResponse {
        EffectsResponse(status: status, contentType: "application/json", body: Data(s.utf8))
    }
    static func binary(_ data: Data, contentType: String) -> EffectsResponse {
        EffectsResponse(status: 200, contentType: contentType, body: data)
    }
    static let notFound = EffectsResponse(status: 404, contentType: "text/plain; charset=utf-8",
                                          body: Data("not found".utf8))
}

/// The whole HTTP surface of the app, as a value.
///
/// Parsing is `static` and pure so a test can assert the table without a socket,
/// and `dispatch` is the single place a route turns into an action — the HTTP
/// listener wraps it in `DispatchQueue.main.sync`, an in-process caller (the
/// thumbnail panel) calls it directly on the main thread. One switch, two
/// callers, no second copy of "what does /sound/play mean" to drift.
final class EffectsRouter {
    enum Route: Equatable {
        case ping
        case soundsManifest
        /// Filename + optional volume percent (0–100) from `?vol=`.
        case soundPlay(String, Int?)
        case soundVolume(Int)
        /// 🔉 `GET /sound/gains` — every tile's own volume position (`SoundGains`).
        case soundGains
        /// 🎚️ `GET /voice/ref?sharing=0|1&ref=<LUFS>&src=` — addons' push (`VoiceCeiling`).
        case voiceRef(sharing: Bool, ref: Double?, source: String)
        /// 🎚️ `GET /voice/ceiling?key=|file=&volume=` — the cap for one clip.
        case voiceCeiling(key: String?, file: String?, volume: Float)
        /// 🎚️ `GET /test/voice/players` — what every sounding player plays at.
        case voicePlayers
        /// 🔉 `GET /sound/gain/<asset>/<pct>` — move one tile's own volume.
        case soundGainSet(String, Int)
        /// ＋ `GET /sound/boost/<key>/up` — one more 1.5 dB on disk (`DiskBoosts`).
        case soundBoostUp(String)
        /// ＋ `GET /sound/boost/<key>/reset` — back to the original.
        case soundBoostReset(String)
        /// ＋ `GET /sound/boost/<key>/file` — the tile's render, for the tablet's local plays.
        case soundBoostFile(String)
        /// ＋ `GET /sound/boost/<key>` — its state; for a video, the render addons lays over the mp4.
        case soundBoostInfo(String)
        case soundStop
        /// `GET /sound/stop/<asset>` — that tile pressed again: its clip and its
        /// effect stop, every other tile's keep running.
        case soundStopTile(String)
        /// ♾️ `GET /sound/running/<asset>` — is that open-ended tile's effect
        /// (fire, chainsaw, minigun) still up? `OpenEndedTiles`.
        case soundRunning(String)
        /// A client reports a sound started; the Mac owns the sound→effect map.
        case soundPressed(String)
        case soundStopped(String)
        /// `/test/caption/<asset>` — the press caption alone: no sound, no
        /// effect, not counted, so its karaoke fill can be watched in silence.
        case testCaption(String)
        /// 🎵 `GET /caption/video/<id>?cues=<json>` — a video snippet's `.srt`
        /// lines while addons plays its soundtrack alone (`VideoCaptions`).
        case videoCaption(String, String)
        /// `GET /caption/video/<id>/stop` — that soundtrack was stopped early.
        case videoCaptionStop(String)
        /// `GET /usage` — the press counts behind the tablet's green dots.
        case usage
        /// `GET /usage/import?counts=<asset>:<n>,…` — a client's historical
        /// totals, max-merged in. One-shot, at the tablet's first sync.
        case usageImport([String: Int])
        case usageReset
        /// `GET /effects/assets` (and its older spelling `GET /sound/effects`)
        /// — which sounds also fire a desktop visual.
        case effectsAssets
        case btCompensationGet
        case btCompensationSet(Int)
        case alarmStart
        case alarmStop
        /// Everything under `/effect/`, nested names included (`pulse/stop`).
        case effect(String)
        /// `/effect/emoji?e=❤️&count=3&glow=💛`
        case emoji(e: String, count: Int, glow: String?)
        /// `/effect/progress-bar/<seconds>?rider=🏁`
        case progressBar(seconds: Int, rider: String?)
        case progressBarStop
        /// 🧪 `/test/chainsaw/cut?path=x,y;x,y` — saw along a path, no mouse.
        case chainsawCut([CGPoint])
        case tiles
        /// `GET /sounds/captions` — every grid asset's captions as the Mac shows them.
        case soundsCaptions
        /// `GET /sounds/captions/base` — the same, without the karaoke tuner's edits.
        case soundsCaptionsBase
        case tileImage(String)
        /// Hook points for the thumbnail panel (WI-4). Parsed here so the route
        /// table is complete and testable before the panel exists.
        case panelShow(PanelPage)
        case panelHide
        case panelPress(Int, PanelPage)
        /// `/press/81b` — the tile UNDER #81 (layer B), what clicking its folded
        /// corner on the panel does.
        case panelPressUnder(Int)
    /// `/test/thumbnail-panel/hover` — what the hover mark actually is right
    /// now, optionally after resolving it at an explicit point.
    case panelHover(NSPoint?)
        /// `/test/thumbnail-panel/cursor` — why the pointer is the shape it is.
        case panelCursor
        /// `/test/money-click?x=&y=` — a left click at this Quartz point while
        /// #53's money rises (`MoneyBurst`), without taking the mouse.
        case moneyClick(CGPoint)
        case state
        case configReload
        case unknown
    }

    static func parsePath(_ request: String) -> String {
        let parts = request.split(separator: " ", maxSplits: 2)
        return parts.count > 1 ? String(parts[1]) : "/"
    }

    private static func parsePathAndQuery(_ raw: String) -> (String, [URLQueryItem]) {
        guard let comps = URLComponents(string: "http://x" + raw) else { return (raw, []) }
        return (comps.path, comps.queryItems ?? [])
    }

    /// `/test/<name>` aliases kept from the app this was extracted from, so
    /// every script, doc and muscle-memory curl keeps working — and so the
    /// addons proxy needs no name mapping at all.
    private static let testAliases: [String: String] = [
        "/test/sonar": "sonar",
        "/test/beethoven": "beethoven",
        "/test/phoenix": "phoenix",
        "/test/money": "money",
        "/test/coffee": "coffee",
        "/test/coffee/pop": "coffee/pop",
        "/test/coffee/storm": "coffee/storm",
        "/test/coffee/won": "coffee/won",
        "/test/coffee/armed": "coffee/armed",
        "/test/iris": "iris",
        "/test/crt-shutdown": "crt-shutdown",
        "/test/snow": "snow",
        "/test/snow/stop": "snow/stop",
        "/test/storm": "storm",
        "/test/storm/stop": "storm/stop",
        "/test/tsunami": "tsunami",
        "/test/tsunami/stop": "tsunami/stop",
        "/test/cricket-moon": "cricket-moon",
        "/test/cricket-moon/stop": "cricket-moon/stop",
        "/test/terminator": "terminator",
        "/test/terminator/stop": "terminator/stop",
        "/test/fable": "fable",
        "/test/fable/stop": "fable/stop",
        "/test/inarius": "inarius",
        "/test/inarius/stop": "inarius/stop",
        "/test/penguin": "penguin",
        "/test/penguin/stop": "penguin/stop",
        "/test/grilled": "grilled",
        "/test/grilled/stop": "grilled/stop",
        "/test/power": "power",
        "/test/power/stop": "power/stop",
        "/test/bug": "bug",
        "/test/bug/stop": "bug/stop",
        "/test/eye": "eye",
        "/test/eye/stop": "eye/stop",
        "/test/eye/collapse": "eye/collapse",
        "/test/heaven": "heaven",
        "/test/heaven/stop": "heaven/stop",
        "/test/elephant": "elephant",
        "/test/elephant/stop": "elephant/stop",
        "/test/panda": "panda",
        "/test/panda/stop": "panda/stop",
        "/test/bear": "bear",
        "/test/bear/stop": "bear/stop",
        "/test/opus": "opus",
        "/test/opus/stop": "opus/stop",
        "/test/claude-peek": "claude-peek",
        "/test/claude-peek/stop": "claude-peek/stop",
        "/test/claude-peek/flinch": "claude-peek/flinch",
        "/test/counter-strike": "counter-strike",
        "/test/chainsaw": "chainsaw",
        "/test/chainsaw/stop": "chainsaw/stop",
        "/test/fire": "fire",
        "/test/fire/stop": "fire/stop",
        "/test/cant-touch-this": "cant-touch-this",
        "/test/cant-touch-this/stop": "cant-touch-this/stop",
        "/test/universal-minions": "universal-minions",
        "/test/universal-minions/preview": "universal-minions/preview",
        "/test/sketch-arrow": "sketch-arrow",
        "/test/whip": "whip",
        "/test/whip/crack": "whip/crack",
        "/test/pray": "pray",
        "/test/pray/sing": "pray/sing",
        "/test/pray/bigger": "pray/bigger",
        "/test/pray/smaller": "pray/smaller",
        "/test/snap": "snap",
        "/test/snap/click": "snap/click",
        "/test/posse": "posse",
        "/test/posse/click": "posse/click",
    ]

    /// `?page=videos` selects the panel's second page; anything else — absent,
    /// misspelt, `effects` — is the soundboard. Lenient on purpose: these are
    /// hooks typed into a shell, and a typo answering "no such route" instead of
    /// showing the board is not a better error.
    static func page(_ raw: String?) -> PanelPage {
        PanelPage(rawValue: raw ?? "") ?? .effects
    }

    static func route(forPath path: String) -> Route {
        let (pathOnly, query) = parsePathAndQuery(path)
        func q(_ name: String) -> String? { query.first { $0.name == name }?.value }

        switch pathOnly {
        case "/ping":               return .ping
        case "/sounds/manifest":    return .soundsManifest
        case "/sound/effects":      return .effectsAssets
        case "/effects/assets":     return .effectsAssets
        case "/sound/stop":         return .soundStop
        case "/bt-compensation":    return .btCompensationGet
        case "/alarm/start":        return .alarmStart
        case "/alarm/stop":         return .alarmStop
        case "/tiles":              return .tiles
        case "/sounds/captions":    return .soundsCaptions
        case "/sounds/captions/base": return .soundsCaptionsBase
        case "/usage":              return .usage
        case "/sound/gains":        return .soundGains
        case "/voice/ref":
            return .voiceRef(sharing: q("sharing") == "1", ref: q("ref").flatMap(Double.init), source: q("src") ?? "")
        case "/test/voice/players": return .voicePlayers
        case "/voice/ceiling":
            return .voiceCeiling(key: q("key"), file: q("file"),
                                 volume: max(0, min(1, q("volume").flatMap(Float.init) ?? 1)))
        case "/usage/reset":        return .usageReset
        case "/usage/import":
            // "asset:count,asset:count" — a GET because that is the only verb
            // the tablet's link speaks, and the payload is ~100 short pairs.
            var parsed: [String: Int] = [:]
            for pair in (q("counts") ?? "").split(separator: ",") {
                let halves = pair.split(separator: ":")
                if halves.count == 2, let n = Int(halves[1]), n > 0 {
                    parsed[String(halves[0])] = n
                }
            }
            return parsed.isEmpty ? .unknown : .usageImport(parsed)
        case "/state":              return .state
        case "/config/reload":      return .configReload
        case "/test/thumbnail-panel":       return .panelShow(page(q("page")))
        case "/test/thumbnail-panel/hide":  return .panelHide
        case "/test/thumbnail-panel/cursor":  return .panelCursor
        case "/test/money-click":
            guard let xs = q("x"), let ys = q("y"), let x = Double(xs), let y = Double(ys) else { return .unknown }
            return .moneyClick(CGPoint(x: x, y: y))
        case "/test/thumbnail-panel/hover":
            if let xs = q("x"), let ys = q("y"), let x = Double(xs), let y = Double(ys) {
                return .panelHover(NSPoint(x: x, y: y))
            }
            return .panelHover(nil)
        case "/effect/progress-bar/stop":   return .progressBarStop
        case "/test/chainsaw/cut":
            let points = (q("path") ?? "").split(separator: ";").compactMap { pair -> CGPoint? in
                let xy = pair.split(separator: ",").compactMap { Double($0) }
                return xy.count == 2 ? CGPoint(x: xy[0], y: xy[1]) : nil
            }
            return points.count >= 2 ? .chainsawCut(points) : .unknown
        case "/effect/emoji":
            let count = Int(q("count") ?? "1") ?? 1
            return .emoji(e: q("e") ?? "❤️", count: max(1, min(count, 50)), glow: q("glow"))
        default:
            break
        }

        if let name = testAliases[pathOnly] { return .effect(name) }

        if pathOnly.hasPrefix("/effect/progress-bar/") {
            let arg = String(pathOnly.dropFirst("/effect/progress-bar/".count))
            if let secs = Int(arg), secs > 0 { return .progressBar(seconds: secs, rider: q("rider")) }
            return .unknown
        }
        if pathOnly.hasPrefix("/effect/") {
            let name = String(pathOnly.dropFirst("/effect/".count))
            return name.isEmpty ? .unknown : .effect(name)
        }
        if pathOnly.hasPrefix("/sound/play/") {
            let name = String(pathOnly.dropFirst("/sound/play/".count))
            let vol = q("vol").flatMap { Int($0) }
            if !name.isEmpty { return .soundPlay(name, vol) }
        }
        if pathOnly.hasPrefix("/sound/pressed/") {
            let name = String(pathOnly.dropFirst("/sound/pressed/".count))
            if !name.isEmpty { return .soundPressed(name) }
        }
        if pathOnly.hasPrefix("/test/caption/") {
            let name = String(pathOnly.dropFirst("/test/caption/".count))
            if !name.isEmpty { return .testCaption(name) }
        }
        if pathOnly.hasPrefix("/caption/video/") {
            let rest = String(pathOnly.dropFirst("/caption/video/".count))
            if rest.hasSuffix("/stop") {
                let id = String(rest.dropLast("/stop".count))
                return id.isEmpty ? .unknown : .videoCaptionStop(id)
            }
            guard !rest.isEmpty, !rest.contains("/"), let cues = q("cues") else { return .unknown }
            return .videoCaption(rest, cues)
        }
        if pathOnly.hasPrefix("/sound/stopped/") {
            let name = String(pathOnly.dropFirst("/sound/stopped/".count))
            if !name.isEmpty { return .soundStopped(name) }
        }
        if pathOnly.hasPrefix("/sound/stop/") {
            let name = String(pathOnly.dropFirst("/sound/stop/".count))
            return name.isEmpty ? .unknown : .soundStopTile(name)
        }
        if pathOnly.hasPrefix("/sound/running/") {
            let name = String(pathOnly.dropFirst("/sound/running/".count))
            return name.isEmpty ? .unknown : .soundRunning(name)
        }
        if pathOnly.hasPrefix("/sound/boost/") {
            let rest = pathOnly.dropFirst("/sound/boost/".count).split(separator: "/").map(String.init)
            switch rest.count {
            case 1: return .soundBoostInfo(rest[0])
            case 2 where rest[1] == "up": return .soundBoostUp(rest[0])
            case 2 where rest[1] == "reset": return .soundBoostReset(rest[0])
            case 2 where rest[1] == "file": return .soundBoostFile(rest[0])
            default: return .unknown
            }
        }
        if pathOnly.hasPrefix("/sound/gain/") {
            let parts = pathOnly.dropFirst("/sound/gain/".count).split(separator: "/")
            if parts.count == 2, let pct = Int(parts[1]) { return .soundGainSet(String(parts[0]), pct) }
            return .unknown
        }
        if pathOnly.hasPrefix("/sound/volume/") {
            if let pct = Int(pathOnly.dropFirst("/sound/volume/".count)) { return .soundVolume(pct) }
        }
        if pathOnly.hasPrefix("/bt-compensation/") {
            if let ms = Int(pathOnly.dropFirst("/bt-compensation/".count)) { return .btCompensationSet(ms) }
        }
        if pathOnly.hasPrefix("/test/thumbnail-panel/press/") {
            let arg = pathOnly.dropFirst("/test/thumbnail-panel/press/".count)
            if arg.hasSuffix("b"), let n = Int(arg.dropLast()) { return .panelPressUnder(n) }
            if let n = Int(arg) {
                return .panelPress(n, page(q("page")))
            }
        }
        // The production spelling of the press above. `onPanelPress` is a
        // historical name — the hook has never consulted the panel, and the
        // training daemon's secret FX link presses tiles with no panel in
        // sight. Same case, so there is one handler and nothing to drift.
        if pathOnly.hasPrefix("/press/") {
            let arg = pathOnly.dropFirst("/press/".count)
            if arg.hasSuffix("b"), let n = Int(arg.dropLast()) { return .panelPressUnder(n) }
            if let n = Int(arg) {
                return .panelPress(n, .effects)
            }
        }
        if pathOnly.hasPrefix("/tiles/") {
            let rel = String(pathOnly.dropFirst("/tiles/".count))
            if !rel.isEmpty { return .tileImage(rel) }
        }
        return .unknown
    }

    // MARK: - Dispatch

    private let engine: EffectsEngine

    /// Filled in by the thumbnail panel (WI-4). Left as optional closures so the
    /// four panel routes already answer — with 503 — instead of not existing.
    var onPanelShow: ((PanelPage) -> String)?
    var onPanelHide: (() -> Void)?
    var onPanelPress: ((Int, PanelPage) -> String)?
    var onPanelPressUnder: ((Int) -> String)?
    var onPanelHover: ((NSPoint?) -> String)?
    var panelMonitorActive: () -> Bool = { false }
    var panelVisible: () -> Bool = { false }

    init(engine: EffectsEngine) {
        self.engine = engine
    }

    /// Run one request. **Main thread only** — every handler touches AppKit.
    ///
    /// `source` says who is asking, for the press log: the HTTP listener passes
    /// `.tablet`; an in-process caller (the panel) passes nothing and a nested
    /// dispatch inherits the outer one's answer, falling back to `.panel`.
    /// A `/press/<n>` that arrives over HTTP is `.other` — it is neither the
    /// tablet nor a click on the panel.
    @discardableResult
    func dispatch(_ pathAndQuery: String, source: PressSource?) -> EffectsResponse {
        assert(Thread.isMainThread, "EffectsRouter.dispatch must run on the main thread")
        let route = Self.route(forPath: pathAndQuery)
        let previous = activeSource
        if let source {
            switch route {
            case .panelPress, .panelPressUnder: activeSource = source == .tablet ? .other : source
            default: activeSource = source
            }
        }
        defer { activeSource = previous }
        return run(route)
    }

    /// In-process caller (the panel): no source of its own.
    @discardableResult
    func dispatch(_ pathAndQuery: String) -> EffectsResponse {
        dispatch(pathAndQuery, source: nil)
    }

    /// Who the outermost in-flight `dispatch` came from; nil = in-process.
    private var activeSource: PressSource?
    private var pressSource: PressSource { activeSource ?? .panel }

    private func run(_ route: Route) -> EffectsResponse {
        switch route {
        case .ping:
            return .json(engine.pingJSON(panelMonitor: panelMonitorActive()))

        case .soundsManifest:
            guard SoundManager.sharedSoundsDir() != nil else {
                return .json("{\"error\":\"soundsDir unreadable\"}", status: 503)
            }
            return .json(SoundsManifest.manifestJSON)

        case .soundPlay(let name, let volumePct):
            guard let json = engine.playSound(name, volumePct: volumePct) else {
                return .json("{\"ok\":false,\"reason\":\"unknown-sound\"}", status: 404)
            }
            return .json(json)

        case .soundVolume(let pct):
            SoundManager.shared.setTabletVolume(Float(pct) / 100)
            return .ok()

        case .soundGains:
            return .json(SoundGains.responseJSON)

        case .voiceRef(let sharing, let ref, let source):
            VoiceCeiling.receive(sharing: sharing, ref: ref, source: source)
            return .json("{\"ok\":true,\"active\":\(VoiceCeiling.active)}")

        case .voiceCeiling(let key, let file, let volume):
            return .json(VoiceCeiling.ceilingJSON(key: key, file: file, volume: volume))

        case .voicePlayers:
            return .json(CeilingPlayer.playingJSON)

        case .soundGainSet(let asset, let pct):
            SoundManager.shared.setTileGain(asset, position: pct)
            return .json(SoundGains.responseJSON)

        case .soundBoostUp(let key):
            guard DiskBoosts.shared.press(key) else {
                return .json("{\"ok\":false,\"reason\":\"unknown-clip\"}", status: 404)
            }
            return .json(SoundGains.responseJSON)

        case .soundBoostReset(let key):
            DiskBoosts.shared.reset(key)
            return .json(SoundGains.responseJSON)

        case .soundBoostFile(let key):
            guard let url = DiskBoosts.shared.tabletFile(key), let data = try? Data(contentsOf: url) else { return .notFound }
            return .binary(data, contentType: "audio/wav")

        case .soundBoostInfo(let key):
            return .json(DiskBoosts.shared.infoJSON(key))

        case .soundStopTile(let asset):
            engine.stopTile(asset)
            return .ok()

        case .soundRunning(let asset):
            guard let running = engine.isOpenEndedTileRunning(asset) else {
                return .json("{\"ok\":false,\"reason\":\"not-open-ended\"}", status: 404)
            }
            return .json("{\"running\":\(running)}")

        case .soundStop:
            SoundManager.shared.stopTabletSound()
            return .ok()

        case .soundPressed(let file):
            // Counted BEFORE the effect lookup: a tile with no visual is still a
            // tile that was pressed, and the dots measure use, not spectacle.
            // This is also the one place both surfaces meet — the tablet's HTTP
            // press and the panel's in-process dispatch land here alike.
            UsageCounts.record(file)
            PressLog.append(file: file, source: pressSource)
            // Captioned for the same reason it is counted: every press, visual
            // or not, and wherever the audio ends up playing. Only the gun
            // waits: its press is silent, the caption comes with its first shot.
            if SoundCaptions.captionsAtPress(file) { engine.showCaption(for: file) }
            guard let effect = SoundEffectMap.pressEffect(for: file) else { return .ok("no-effect") }
            engine.runEffect(effect)
            return .ok()

        case .testCaption(let file):
            engine.showCaption(for: file)
            return .ok()

        case .videoCaption(let id, let json):
            guard let cues = VideoCaptions.decode(json) else { return EffectsResponse(status: 400, body: Data("cues is not a JSON array of {at,end,text}".utf8)) }
            return engine.showVideoCaption(id: id, cues: cues) ? .ok() : .ok("not-shown")

        case .videoCaptionStop(let id):
            CaptionOverlay.hide(asset: VideoCaptions.asset(id))
            return .ok()

        case .soundStopped(let file):
            // The words go with the sound, effect or not (Victor, 2026-11-03:
            // "Hallelujah" stayed on screen after the tile was stopped).
            CaptionOverlay.hide(asset: file)
            guard let effect = SoundEffectMap.stopEffect(for: file) else { return .ok("no-effect") }
            engine.runEffect(effect)
            return .ok()

        case .btCompensationGet:
            let ms = Int((SoundTimingConfig.shared.effectiveBluetoothCompensationSeconds * 1000).rounded())
            let maxMs = Int((SoundTimingConfig.maxCompensationSeconds * 1000).rounded())
            return .json("{\"ms\":\(ms),\"maxMs\":\(maxMs)}")

        case .btCompensationSet(let ms):
            SoundTimingConfig.shared.setBluetoothCompensation(seconds: Double(ms) / 1000.0)
            let applied = Int((SoundTimingConfig.shared.effectiveBluetoothCompensationSeconds * 1000).rounded())
            return .json("{\"ok\":true,\"ms\":\(applied)}")

        case .alarmStart:
            // The siren is the one tile that reports through /alarm/* instead of
            // /sound/pressed, so without this line it would be the one tile
            // whose dots never move.
            UsageCounts.record(SoundboardPress.sirenAsset)
            PressLog.append(file: SoundboardPress.sirenAsset, source: pressSource)
            engine.showCaption(for: SoundboardPress.sirenAsset)
            engine.runEffect(EffectsCatalog.sirenEffectName)
            return .ok()

        case .alarmStop:
            engine.stopAlarm()
            return .ok()

        case .effect(let name):
            engine.runEffect(name)
            return .ok()

        case .emoji(let e, let count, let glow):
            engine.spawnEmoji(e, count: count, glow: glow)
            return .ok()

        case .progressBar(let seconds, let rider):
            engine.startProgressBar(seconds: seconds, rider: rider)
            return .ok()

        case .progressBarStop:
            engine.cancelProgressBar()
            return .ok()

        case .chainsawCut(let points):
            guard let windows = engine.testChainsawCut(points) else {
                return .json("{\"error\":\"the chainsaw is not up (/test/chainsaw first)\"}", status: 409)
            }
            return .json("{\"ok\":true,\"windows\":\(windows)}")

        case .tiles:
            guard let json = TilesManifest.effectsJSON else {
                return .json("{\"error\":\"no tiles.json in \(EffectsConfig.shared.soundsDir.path)\"}", status: 404)
            }
            return .json(json)

        case .soundsCaptions:
            return .json(CaptionsExport.cachedJSON())

        case .soundsCaptionsBase:
            return .json(CaptionsExport.cachedJSON(base: true))

        case .tileImage(let rel):
            guard let img = TilesManifest.image(relativePath: rel) else { return .notFound }
            return .binary(img.data, contentType: img.contentType)

        case .panelShow(let page):
            guard let show = onPanelShow else { return .json("{\"ok\":false,\"reason\":\"no-panel\"}", status: 503) }
            return .json(show(page))

        case .panelHide:
            guard let hide = onPanelHide else { return .json("{\"ok\":false,\"reason\":\"no-panel\"}", status: 503) }
            hide()
            return .ok()

        case .panelPress(let n, let page):
            guard let press = onPanelPress else { return .json("{\"ok\":false,\"reason\":\"no-panel\"}", status: 503) }
            return .json(press(n, page))

        case .panelPressUnder(let n):
            guard let press = onPanelPressUnder else { return .json("{\"ok\":false,\"reason\":\"no-panel\"}", status: 503) }
            return .json(press(n))

        case .panelCursor:
            return .json(PanelCursor.diagnosticJSON())

        case .moneyClick(let point):
            // The tap's own rule: only while the money is in the air.
            guard MoneyBurst.window.isOpen() else { return .json("{\"ok\":false,\"reason\":\"no-money-rising\"}") }
            engine.animator.showMoneyBurst(quartz: point)
            return .json("{\"ok\":true}")

        case .panelHover(let point):
            guard let hover = onPanelHover else { return .json("{\"ok\":false,\"reason\":\"no-panel\"}", status: 503) }
            return .json(hover(point))

        case .effectsAssets:
            // Sorted so the body is stable: a client caches it and only repaints
            // when the list actually changes. The tablet reads the ⭐ off /tiles
            // now; this route stays as the flat, greppable answer to "which
            // sounds are effect sounds" for a curl and for the drift tests.
            return .json(EffectsCatalog.assetsJSON)

        case .usage:
            return .json(UsageCounts.json)

        case .usageImport(let counts):
            UsageCounts.merge(counts)
            return .json(UsageCounts.json)

        case .usageReset:
            UsageCounts.reset()
            return .json(UsageCounts.json)

        case .state:
            return .json(engine.stateJSON(panelMonitor: panelMonitorActive(),
                                          panelVisible: panelVisible()))

        case .configReload:
            EffectsConfig.shared.reload()
            SoundManager.resetSoundsDirWarning()
            SoundsManifest.invalidate()
            RecommendedVolumes.invalidate()
            TilesManifest.invalidate()
            // The *pictures* too, which the retired `Reload tiles.json` menu row
            // used to be the only way to drop: the caches are keyed by path, so
            // a thumbnail replaced in place under the same name would otherwise
            // survive every reload for the life of the process.
            TileImageCache.shared.clear()
            VideosManifest.invalidate()
            VideoThumbCache.shared.clear()
            SoundTimingConfig.reload()
            return .json("{\"ok\":true,\"config\":\(EffectsConfig.shared.asJSON)}")

        case .unknown:
            return .notFound
        }
    }
}
