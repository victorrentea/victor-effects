import Foundation

/// Single source of truth mapping a tablet sound file to the Mac overlay effect
/// it should trigger. The tablet no longer decides which sound drives which
/// effect — it just reports every press (`/sound/pressed/<file>`) and stop
/// (`/sound/stopped/<file>`), and the Mac looks the mapping up here. Change a
/// mapping (or add a brand-new effect) by editing this file and rebuilding the
/// Mac app — no tablet rebuild/redeploy needed.
///
/// The mapped strings are effect names understood by `AppDelegate`'s `onEffect`
/// switch (e.g. "explosion", "blood-drip", "rainbow/stop").
///
/// Note: `02_siren.mp3` is intentionally absent — the siren maps to the alarm
/// overlay (`/alarm/start`,`/alarm/stop`), a distinct toggled overlay with its
/// own lifecycle, and stays special-cased on the tablet.
enum SoundEffectMap {
    /// Effect to start when a sound button is pressed.
    static let onPress: [String: String] = [
        "03_explosion.mp3":      "explosion",
        // Tile 4 (🐺 wolf): a wolf howls at the moon in the bottom-left corner,
        // one howl lasting exactly the clip. Self-terminating and non-looping,
        // so no onStop entry.
        "04_wolf.mp3":           "wolf-howl",
        // Tile 7: the pointer is a red button for as long as the clip runs.
        // A click plants a big one; hitting that blows it up (`RedButtonOverlay`).
        "07_animated_phone.mp3": "red-button",
        // Tile 12 (🦗 cricket): the cricket, the moon and the stars in the same
        // corner, as a keyed video the clip's length long. Ends itself; the onStop
        // entry below is what takes it off when the sound is cut short.
        "12_cricket.mp3":        "cricket-moon",
        // Tile 55b (🤖, folded under #55 Star Wars): the T2 main title; the chrome
        // skull out of the opening credits' flames rises slowly onto the whole
        // screen and is fully there for the red eyes as the theme ends
        // (`Terminator`). Self-terminating; the stop below is the re-press.
        "55b_terminator.mp3":    "terminator",
        "90_breaking-glass.mp3": "broken-glass",
        "59_game_over.mp3":      "game-over",
        "15_flatline.mp3":       "pulse",
        "27_clapping.mp3":       "applause",
        "42_saxophone.mp3":      "spiral-hearts",
        "89_fireworks.mp3":      "fireworks",
        // Tile 88 (🎉, since 2026-12-10, beside the fireworks): a party popper
        // goes off at the left or right edge, a different shot each press. The
        // tile is `restartable`, so every tap fires another; each shot removes
        // itself, so no onStop entry.
        "88_confetti.mp3":       "party-popper",
        // Tile 87 (💣 "Fire in the hole!"): a pineapple grenade is lobbed in
        // from the bottom-left corner, bounces to the middle of the screen and
        // blows up there, with the nuke's boom. The clip is the shout alone, so
        // the picture is fitted to the voice (`GrenadeToss`). Self-terminating.
        "87_grenade.mp3":        "grenade",
        // 87b (2026-11-13, layer B under #87): the same grenade, full of shit —
        // brown splats all over the glass and a 💩 left sitting in the hole.
        "87b_poop_grenade.mp3":  "poop-grenade",
        "08_scream_man.mp3":     "fear",
        "22_minigun.mp3":        "bullet-holes",
        "65_school_bell.mp3":    "fire-alarm",
        // Tile 63 (📯 air horn): the rotating red beacon standing on the
        // bottom edge for the length of the clip. Tried on the siren (#2)
        // first; Victor kept #2 as the plain red vignette and moved the lamp
        // here. Self-terminating, so no onStop entry.
        "63_air_horn.mp3":       "siren-lamp",
        "10_red_phone.mp3":      "phone-ring",
        "19_fail.mp3":           "fail",
        // 19b (since 2026-11-12): #19's second trombone take, its own press
        // under #19 instead of every other run of it — same picture, same desktop.
        "20_fail2.mp3":          "fail",
        "78_projector.mp3":      "sepia",
        "67_sfx_109.mp3":        "brother",
        "70_cavalry.mp3":        "cavalry",
        "73_counter_strike.mp3": "counter-strike",
        "76_sfx_118.mp3":        "wasnt-me",
        // Tile 69 (👻 scream ghost) is the Scary Movie "wazzuuup" bit, so the
        // overlay is the mask that says it: the tongue-out Ghostface leaning in
        // from the bottom-left corner for the length of the clip. Press-driven
        // and self-terminating, so no onStop entry — nothing here loops.
        "69_scream_ghost.mp3":   "wazzup",
        // Tile 71 (🔁 "one more time"): the replay arrow off the tile's own
        // artwork is sketched across the desktop in cyan. Silent on this side —
        // the clip plays down the ordinary routed path — and it self-terminates
        // at the clip's length, so no onStop entry is needed.
        "71_one_more_time.mp3":  "sketch-arrow",
        // Tile 18 (🪚 chainsaw): the mouse pointer itself becomes a running
        // chainsaw, idling until Escape and cutting only while the button is
        // held. Deliberately NOT in onStop: the tablet reports every clip's
        // completion as a stop, and the saw must outlive the tile's clip.
        "18_chainsaw.mp3":       "chainsaw",
        // Tile 11 (🔥 fire): the same cursor-replacement idea as the chainsaw —
        // the pointer becomes a flame for the length of the clip. Two things are
        // its own: Escape puts it out early (the clip is 36 s, far too long to
        // sit through if it lands at the wrong moment), and the scroll wheel
        // resizes it while it burns. NOT in onStop since 2026-10-06: the clip
        // starts on the first click now, so the tablet's completion stop (timed
        // from the press) would cut it short; the clip's length is the end.
        "11_fire.mp3":           "fire",
        // Tile 35 (✋ MC Hammer): the pointer becomes a stop sign, every click
        // stamps one on the desktop (taken from the app underneath) and all of
        // them blink three times together. Ends with the clip; Escape earlier.
        "35_cant_touch_this.mp3": "cant-touch-this",
        // Tile 54b (🌊, folded under #54 piano; under #55 Star Wars until 2026-12-03): a breaker sweeps the screen
        // left to right, tears the desktop off in pieces and leaves it washed
        // grey, text gone. Self-terminating with the clip; the stop below is the
        // re-press.
        "54b_tsunami.mp3":       "tsunami",
        // Tile 6 (©️ the Pink Panther theme): the tile's own artwork is
        // Inspector Clouseau stooped over a magnifying glass, so the desktop
        // gets the glass. It follows the pointer and magnifies only what is
        // inside its lens, for the length of the clip; the stop below is the
        // polite exit, the clip's length is the guaranteed one.
        "06_copyright_cartoon.mp3": "magnifier",
        "29_gangnam_style.mp3":  "gangnam",
        "41_love_hearts.mp3":    "love-hands",
        "55_star_wars.mp3":      "star-wars",
        "37_rainbow.mp3":        "rainbow",
        "49_wrong.mp3":          "wrong-x",
        // 49b (since 2026-11-12, alternated with #49 before): TikTok Core, its
        // note at the X's midpoint — the 1.37 s of silence inside the mp3 is the
        // clock (`docs/sound-routing.md`).
        "49b_tiktok_core.mp3":   "wrong-x",
        "50_gong.mp3":           "gong",
        // Tile 57 (✅ the success chime): one big green tick swiped across the
        // whole desktop left to right, as if by a brush (`GreenCheck`). Silent
        // on this side and gone in 2.2 s, so no onStop entry. (#53's money
        // "ching" is its own copy of this clip and never comes through here.)
        "57_checkmark.mp3":      "checkmark",
        "26_drum.mp3":           "drum-roll",
        "40_joker.mp3":          "blood-drip",
        // Tile 46 IS the Christmas tile — Michael Bublé's "It's Beginning to Look
        // a Lot Like Christmas", snow already falling in the artwork. The desktop
        // now snows for as long as the clip plays.
        "46_michael_buble.mp3":  "snow",
        // Tile 20 (⛈️ storm) — the square #19's second trombone take used to
        // hold. Seven fluffy clouds slide in onto the top edge and cartoon
        // raindrops fall out of them for the length of the clip — no gloom, no
        // lightning, and since 2026-11-20 a rain-only clip with no thunder.
        // Press-driven on purpose: nothing here needs sample accuracy, and this
        // way the desktop still rains when the tablet plays the clip through
        // its own speaker and the Mac never sees a /sound/play.
        "20_storm.mp3":          "storm",
        // Tile 61 (Bocelli's Hallelujah, since 2026-09-25; plain until
        // 2026-10-22): light comes down from heaven — a warm glow and god-rays
        // over the top edge, golden motes, three 👼 — see-through, for the
        // length of the clip.
        "61_hallelujah.mp3":     "heaven",
        // Tile 34: a phoenix rises up the desktop with its cry. The tablet's
        // paired `34_phoenix.mp3` is silent; the real sound (`phoenix.mp3`) is a
        // Mac-owned resource played inside showPhoenix and faded out in unison
        // with the visual fade. The routed /sound/play path is neutralized in
        // onSoundPlay (like iris) so the silent clip isn't played.
        "34_phoenix.mp3":        "phoenix",
        // Tile 31 repurposed (was Tarzan): 🕳️ iris close. The paired mp3 keeps
        // its id "31_tarzan.mp3" for protocol/manifest stability but is now a
        // silent clip — the shrinking-circle blackout is the whole effect. A
        // second press toggles it back off (showIrisClose handles the cancel),
        // which is why it stays out of onSoundPlay's special cases (no
        // double-trigger).
        "31_tarzan.mp3":         "iris",
        // Tile 7 (☎️ animated phone) is intentionally absent for the saw's
        // reason, and it took a whole effect with it: the 🔴 big red button that
        // grew out of the pointer and waited to be PRESSED was removed on
        // 2026-09-22 — it played as a gimmick in front of a room, not as an
        // effect. The clip still plays down the ordinary routed path (it was
        // never special-cased in onSoundPlay), so tile 7 keeps its sound and
        // fires no overlay.
        // Tile 52 (🪚 saw) is intentionally absent: the desktop saw animation was
        // removed, leaving only the sound. The real saw SFX (`52_saw.mp3`) still
        // plays normally on the routed /sound/play path (it was never special-cased
        // in onSoundPlay), so dropping the press→visual mapping here keeps the
        // sound but fires no overlay.
        // 13_heartbeat.mp3 is NOT here either. The zoom has to peak ON each
        // thump, and the press path cannot know when the thump happens: it is a
        // different HTTP request from the one that starts the audio, and the
        // visual then waited on an async screencapture before starting its clock
        // — so the beat landed a few hundred variable ms late, every time. Driven
        // from the routed /sound/play path (onSoundPlay), which plays the clip and
        // stamps the pulse clock in the same call; mapping the press too would
        // double-trigger it.
        // 64_fbi.mp3 is NOT here either, for the heartbeat's reason: the first
        // door bang is 22ms into the clip, so the visual must both own the audio
        // and already hold the screen capture when it starts. Driven from the
        // routed /sound/play path (onSoundPlay); mapping the press too would
        // double-trigger it.
        // 25_dark_door.mp3 is NOT here either, for the FBI knock's reason: the
        // first of its seven knocks is 24ms into the clip, so the visual must
        // both own the audio and already hold the screen capture when it starts.
        // Driven from the routed /sound/play path (onSoundPlay); mapping the
        // press too would double-trigger it. (Until 2026-09-11 the tile was
        // mentioned NOWHERE in the app and simply played a clip over an
        // untouched desktop.)
        // 51_beethoven.mp3 is NOT here, for the heartbeat's reason: the motif is
        // six hits 0.11s apart inside the clip, and the screen has to lunge ON
        // each of them. Driven from the routed /sound/play path (onSoundPlay),
        // which plays the clip and stamps the zoom clock in one call; mapping the
        // press too would double-trigger it.
        // 23_radar.mp3 is NOT here: the Mac owns the radar SFX, so the sonar
        // effect is driven from the routed /sound/play path (onSoundPlay),
        // which plays the beep-synced audio itself — mapping the press too
        // would double-trigger it.
        // 14_universal.mp3 is NOT here either, for the radar's reason: the
        // minions animation enters 23.83 s INTO the combined clip (the tile's
        // fanfare hands over to the clip's own tail), so the visual must own
        // the audio and hang off the same clock. Driven from the routed
        // /sound/play path (onSoundPlay); mapping the press too would
        // double-trigger it.
    ]

    /// Effect to stop when a sound finishes / is stopped (long-running effects:
    /// looping overlays, or emissions like spiral-hearts that otherwise keep
    /// spawning/lingering past the sound).
    static let onStop: [String: String] = [
        "15_flatline.mp3":       "pulse/stop",
        "42_saxophone.mp3":      "spiral-hearts/stop",
        "41_love_hearts.mp3":    "love-hands/stop",
        "37_rainbow.mp3":        "rainbow/stop",
        "67_sfx_109.mp3":        "brother/stop",
        "29_gangnam_style.mp3":  "gangnam/stop",
        "06_copyright_cartoon.mp3": "magnifier/stop",
        "55_star_wars.mp3":      "star-wars/stop",
        "12_cricket.mp3":        "cricket-moon/stop",
        "55b_terminator.mp3":    "terminator/stop",
        "54b_tsunami.mp3":       "tsunami/stop",
        "26_drum.mp3":           "drum-roll/stop",
        "59_game_over.mp3":      "game-over/stop",
        "46_michael_buble.mp3":  "snow/stop",
        "20_storm.mp3":          "storm/stop",
        "61_hallelujah.mp3":     "heaven/stop",
        "35_cant_touch_this.mp3": "cant-touch-this/stop",
    ]

    /// Sounds whose desktop visual is driven from the routed `/sound/play` path
    /// (`EffectsEngine.playSound`) instead of the press path, because their cue
    /// sits at a fixed offset INSIDE the clip and a separately-clocked visual
    /// slides off it. They are deliberately absent from [onPress] (mapping them
    /// there would double-trigger), but from the room's point of view they are
    /// exactly as visual as the rest — so they have to be listed by hand.
    /// Keep in step with the special cases in `EffectsEngine.playSound`.
    ///
    /// The VALUE is the effect's name, the same spelling `fireEffect` answers
    /// to, so `EffectsCatalog.effectName(forAsset:)` can say what the ⭐ on the
    /// tile actually promises instead of only that there is one. Nothing calls
    /// `fireEffect` with it on the routed path — `playSound` runs the animation
    /// directly, because it also owns the audio — but `SoundEffectMapDriftTests`
    /// checks the name against that switch anyway: a name that is not a real
    /// effect is a name that lies to the client.
    static let playPathVisuals: [String: String] = [
        "23_radar.mp3":       "sonar",       // 🛰️ sonar (owns its beep-synced audio)
        "14_universal.mp3":   "universal-minions", // 🌍 matted logo animation, cue 23.83 s in
        "53_rain.mp3":        "money",       // 💸 money rise
        "13_heartbeat.mp3":   "heartbeat",   // 💓 zoom peaking on each measured onset
        "64_fbi.mp3":         "fbi-knock",   // 🚪 lurch on each bang, the first 22 ms in
        "24_this_is_sparta.mp3": "sparta",   // 🛡️ the shield and its sun, from "THIS" 3.6 s in
        "25_dark_door.mp3":   "dark-door",   // 🚪 punch-in on each of seven knocks
        "51_beethoven.mp3":   "beethoven",   // 🎼 six hits 0.11 s apart
        "39_skull_boom.mp3":  "skull-boom",  // 💀 cranium blows off on the drop, 0.5 s in
        "44_small_dog.mp3":   "small-dog",   // 🐕 mouth + jump on ten barks, the first 0.22 s in
        "09_ave_maria.mp3":   "ave-maria",   // 🙏 the hymn outlasts the clip by what the clicks need
    ]

    /// Every sound that makes something happen ON THE DESKTOP when its tile is
    /// pressed. Now just the catalogue's answer, kept as a name because the
    /// drift tests and the legacy `GET /sound/effects` route read like English
    /// with it.
    static var visualAssets: Set<String> { Set(EffectsCatalog.assets) }

    /// The effect name a pressed sound should start, or nil if the sound has no
    /// paired visual.
    static func pressEffect(for soundFile: String) -> String? { onPress[soundFile] }

    /// The effect name a stopped sound should stop, or nil.
    static func stopEffect(for soundFile: String) -> String? { onStop[soundFile] }
}
