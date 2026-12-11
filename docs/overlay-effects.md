# Desktop Effects — the catalogue

Every overlay this app can draw, why it looks the way it does, and the numbers
behind it. Read the zone before touching an effect: most of the constants here
were arrived at by being wrong in front of a room first.

## How an effect is addressed

An effect has **one name** and three ways in, all of which end at the same
switch (`EffectsEngine.fireEffect`):

- `GET /effect/<name>` on port 55124 — the canonical form. Nested names work
  (`/effect/pulse/stop`, `/effect/chainsaw/stop`). An unknown name answers
  **200** and logs `unknown effect '<name>'`: a client firing a name this build
  does not have yet is not an error worth failing a soundboard press over.
- `GET /test/<name>` — historical aliases for about twenty of them, kept so
  every script and muscle-memory `curl` survived the extraction. See
  `docs/testing.md`.
- **A paired sound.** A client reports `GET /sound/pressed/<file>` and
  `GET /sound/stopped/<file>` by bare filename, and *the Mac* decides which
  visual goes with it (`SoundEffectMap`). Changing a pairing is a Mac-side
  edit; no client is redeployed.
- **⌘⌃ + key** (2026-11-25, moved here from Victor Mac, where they were one HTTP
  hop away): Q `claude-peek`, U `elephant`, I `panda`, O `opus`, [ `bear`, 0 `fable`,
  9 `bug`, 8 `grilled`, 7 `eye`, 6 `power`, 5 `penguin`, - `inarius` — `EffectsHotkeyTap.desktopEffectKeys`,
  swallowed, ⌥ excluded, key repeat ignored (a repeat would be a re-press, which
  takes the effect away), dispatched as `/effect/<name>` with source `other`.
  Victor Mac's ⌘⌃ cheat-sheet still shows them. A new ⌘⌃ effect = a row in
  that map + a label in Victor Mac's `CommandControlShortcuts.labels`.

**There is no longer a fourth door through the menu.** The ⭐ menu used to carry
a 39-row ⭐️ Effects submenu, fired through an `EffectsEngine.menuEffect` of its
own — silent and fixed-length, because no routed sound's duration was there to
end a looping effect. It went on 2026-09-12 along with `menuEffect` itself: the
thumbnail panel shows the same effects as *pictures*, on a board the room
already knows from the tablet, and a menu of words for a board of pictures was
only a second list to keep in step. `🛑 Stop all` is what stayed — and on
2026-09-13 it stopped being a row too.

### 🛑 The status item IS stop-all

The menu-bar icon has two faces, and it is the one surface that answers
`/effect/stop-all` without opening anything:

| | nothing running (⭐) | something running (🛑) |
|---|---|---|
| left click | opens the menu | **stops everything, in one call** |
| right click, or ⌃-click | opens the menu | opens the menu |

"Everything" is `EffectsEngine.stopAll()`, so however many effects are layered
they all go at once, along with the routed sound, the progress bar and an armed
whip.

Right-click is the rule that does not depend on the screen: Quit and the two
panel rows stay one gesture away whatever is playing, which is why the 🛑 state
is allowed to take the left click at all.

**Which row of that table applies is decided by a LIVE read of
`isAnythingRunning`, at click time — not by the icon that happens to be drawn.**
The two disagree for up to one poll interval, and that window is the whole
point: an effect starts, the bar still says ⭐ for a third of a second, and a
hand that is already moving lands in it. Honouring the drawn icon there would
answer the click by opening a menu over a demo that has just gone wrong in front
of a room. This is an emergency stop: it is allowed to look momentarily
inconsistent with its own lamp, it is not allowed to miss. (The reverse
mismatch costs nothing — a stale 🛑 over a quiet screen fires a `stopAll()` that
stops nothing.) The icon is still drawn promptly, because the room learns the
shortcuts by heart and this is the one surface a demo can always be aborted
from.

**An armed 🔥 whip counts as running**, and this is the one entry that is a
*mode* rather than an animation: while the whip is up, Return and mouse buttons
6/7 crack it and a click types the scold macro into the front app
(`EffectsHotkeyTap` gates all three on `whipIsShowing`). One click on the 🛑
disarms it through the same `stopAll()` that clears everything else —
`WhipController.hide()` takes the panel down, drops the Esc monitors and stops
the Bluetooth warm, after which the tap stops gating. The whip has no deadline
of its own, so the price is that the status item shows 🛑 for as long as the
whip is out: `docs/whip.md`. **🫰 Snap** (⌃⇧W from the whip) is the same kind of
mode, and tile #9's **🙏 pray** and the **🔴 red button** (`/effect/red-button`) take the pointer
the same way; they all count (`snapIsShowing`, `prayIsShowing`,
`RedButtonController.isUp`).

The two mechanics worth knowing before editing `MenuBar`:

- **The menu is detached** (`statusItem.menu` stays nil). An attached `NSMenu`
  opens on mouse-*down* and swallows the button's action entirely, so no click
  could ever mean "stop". It is re-attached for the length of one
  `performClick(nil)` and detached again the moment that returns. The button
  also needs `sendAction(on: [.leftMouseUp, .rightMouseUp])` — the default mask
  is left-up alone, so a right-click would otherwise do nothing at all.
- **The icon polls**, every 0.3 s, and this follows from the lifecycle rule
  below rather than from laziness: effects self-terminate, so usually *nothing*
  calls `stopAll()` and there is no event to listen for. An icon that waited to
  be told would sit on 🛑 forever after any effect that simply ran out. The
  question it asks is `EffectsEngine.isAnythingRunning`, which is deliberately
  the same four things `stopAll()` clears — routed sound, `activeEffects`, the
  progress bar, the whip — and the same state `GET /state` publishes. The icon
  promises a click will clear the screen, so watching a wider set than stop-all
  can clear would make it lie. (The overlays kept outside `activeEffects` on
  purpose — the 🕳️ iris, the ECG pulse's 5.4 s, the spiral hearts' beating
  cursor — therefore do not raise it, and neither do untracked spawns like
  rising emoji or confetti, which are gone before a hand reaches the menu bar.
  The 🪚 chainsaw is the one outsider asked for by name, since it only ends on
  Escape.)

Everything is drawn as `CALayer`s on `OverlayPanel`'s `hostLayer` — one
click-through, all-spaces panel covering `Screens.overlayScreen()` (the
built-in display by default, see `EffectsConfig.overlayScreen`). Bitmaps and
gif frames come from `Bundle.module`; the eight large/licensed ones come from
`EffectsConfig.assetsDir` via `assetURL(_:)` and the effect quietly does
nothing when they are absent. Audio comes from `EffectsConfig.soundsDir`
(`docs/sound-routing.md`) — **no soundboard mp3 is in this repo**.

### 💬 Every press is captioned — when ✓ Subtitles is on

**Off by default** (2026-10-09). The menu's `✓/x Subtitles` row
(`SubtitlesSwitch`, `UserDefaults` key `subtitlesOn` in
`ro.victorrentea.victor-effects`, so it survives restarts) is the one switch
for every subtitle on the room's screen: these press captions, and the `.srt`
lines addons draws over a video snippet — addons' `VideoPlayer` reads the same
key with `CFPreferencesCopyAppValue` when a clip starts, so no HTTP hop and
nothing waits on this app. Missing key = off, on both sides. Switching it off
also hides a caption already on screen; a video already playing keeps the
state it started with.

While on, each soundboard press puts a subtitle at the bottom of the overlay screen, for
whoever in the room (or on the call) cannot hear the joke: `Hello, is it me
you're looking for?` for a song, `[wolf howling]` or `[piano music]` for a noise or
music without words. **No subtitle carries a ♪** (Victor, 2026-11-04; addons strips it
from the `.srt` lines as it parses them, the files themselves are untouched).
`SoundCaptions` holds the text, `CaptionOverlay` draws it.

- **On the press, not the play.** `EffectsRouter` calls
  `engine.showCaption(for:)` from `/sound/pressed/<file>` and `/alarm/start` —
  where the tablet's presses and the panel's meet — so a sound the tablet plays
  on its own speaker is captioned too. `/sound/play` is not hooked: it would
  miss the tablet's local plays and caption every panel press twice.
- **A see-through pill, opaque letters** (2026-10-23): the pill is 55 % black
  so the slide shows through it, the text is drawn at full strength. Until then
  pill and text sat at 50 % together, and the karaoke yellow washed out to a
  cream nobody could tell from the white. 36 pt semibold on the pill (20 % up from 30 pt on
  2026-10-09), centred, 5 % of the visible height above the bottom edge, wrapped at
  80 % of the width, placed in the zoomed slice when ⌥-scroll is on — and
  shrunk by the zoom factor there (font, padding, corners; 2026-10-14), since
  the glass magnifies the panel too: unscaled, 2× zoom put a 72 pt line on the
  slide. On the glass it is the same size zoomed or not.
- **Pinned, and painted last** (Victor, 2026-10-14: "same size and position,
  even zoomed, on top of any effect, still captured by Zoom/Teams").
  - *Level:* `CaptionOverlay.windowLevel` is `maximumWindow + 2`, above every
    other window here (the overlay, whip and edge flash at `maximumWindow`, the
    peek mascot at `+ 1`). `CaptionPinTests` **parses** every `level =` in the
    sources and fails if anything reaches it. It is an ordinary window — no
    `sharingType` games — so a screen share carries it.
  - *⌥-scroll zoom, live:* laid out once at the rest size, then scaled by the
    zoom factor and centred on the slice (`CaptionOverlay.placement`, pure and
    tested: magnified back up, it is the unzoomed box to the hundredth of a
    point). A 30 Hz timer re-places it while it is up, so a pan or zoom
    mid-song does not leave it behind; it stops with the caption.
  - *Screenshot effects* (💀 #39, 🎼, 🚔, 💓, 🪚…): the press is captioned
    *before* its effect runs, so the capture used to photograph the caption and
    then zoom the copy under the live one — visible straight through a 50 %
    pill. While a caption is on the glass, `captureBuiltInDisplay` and its fast
    twin take a ScreenCaptureKit shot with only the caption left out
    (`CaptionSafeCapture`, 1 s timeout, nil = the ordinary capture), and the 💓 /
    💀 live refresh adds it to its exclusion set. With Subtitles off nothing
    about any capture changes.
  - *⌥⇧ zoom (`ShareZoom`, addons):* our window sits above its window, so the
    live caption is untouched — but ShareZoom's own capture still sees it and
    magnifies a ghost into its picture until addons excludes it. The panel is
    made at launch (`CaptionOverlay.prepare()`) and titled `Victor Effects
    caption`, so addons can find it in `SCShareableContent` by owner + title.
- **A noise lives as long as the clip, 2.5 s minimum, 6 s maximum** — long enough to
  read a blip, short enough that a 37 s theme does not park a line over the
  slides. It ends itself; `stopAll` (the pre-press stop, the 🛑, a suspend)
  only hides it early, and a newer press clears it.
- **Songs roll up, line by line** (2026-10-10, roll-up 2026-11-04: "I want to read
  it from somewhere, not have it leave the screen fast"). A song in
  `SoundCaptions.lyrics` is a *track*: each sung line goes up at the second it
  starts in the clip, **one second before its fill starts** (`leadIn`, `CaptionLine.ahead`; `at` stays
  the reviewed cue; an opening line leads as far as the press allows, the whole second when the
  clip still has the Bluetooth delay ahead of it). Every line is its own row and pill: the first one fades in fast on
  the standard position, one arriving over another rises from below and pushes the others up, and a row whose time is up fades out
  where it stands, no swipe; the bottom row stays on its standard position meanwhile. **A said line stays `readHold` (1 s) after its
  fill ends**, however soon the next line comes (it arrives underneath) and
  however long the clip goes on (no more words, the line goes;
  `heldToBeRead`), never under `minSeconds`. An untimed line stays until 1 s
  past the next one, `maxSeconds` if that is further away. `maxRows` (3) is the
  stack's limit: a fourth line pushes the oldest out early. The canvas is a
  half-screen stage in one panel, so nothing resizes the window while rows
  move; `CaptionOverlay.placement` still places it, and `stageFoot` keeps the
  bottom row at the same `bottomInset` while leaving room to rise into it. A
  clip whose first word comes ≥ 1 s in opens on its `table` line only if that
  line is a [noise] (💀 #39's [boom] before "Hier kommt die Sonne"): a song's
  words wait for the song (2026-11-04, the rainbow, then Let It Be).
  `CaptionOverlay.play` schedules the lines;
  `hide()` (stop-all, the 🛑, Subtitles off) and a newer press clear the rows and cancel the ones
  still queued. **Stopping just that tile** (a re-tap, the panel, the
  tablet's `/sound/stopped/<file>`, `/alarm/stop` for the siren) takes its
  caption down at once too — `hide(asset:)`, scoped to the track's own clip so
  a late stop of an older press never blanks a newer one (2026-11-03: the
  Hallelujah words stayed up after the sound was stopped). A line said again is listed again, each
  repetition on its own clock (Who let the dogs out, Can't touch this: one line until 2026-11-04).
- **🎵 A video snippet's soundtrack-only play is sung too** (Victor, 2026-11-12: "only the
  sounds … the subtitle at the bottom, karaoke style"). Addons' `VideoSoundtrackPlayer` has no
  window to burn its `.srt` into, so when its seek lands it sends the cues of the play window
  (start second → its 10 s cap, rebased to the first sound) to `/caption/video/<id>`; this app
  plays them as an ordinary track (`VideoCaptions`, asset `video:<id>`, after the speaker's
  output latency). **The fill is paced, not heard**: a cue only says when its line starts and
  ends, so its span is shared by the letters of each word. Across a 1–2 s cue that lands each
  word within a beat; over a whole soundboard clip an even pace read as wrong
  (`withWords`), which is why the two are not one mechanism. A stop from outside (second hold,
  a real clip starting, `/video/sound/stop`) sends `/caption/video/<id>/stop`; the cap and the
  clip's own end leave the last line its `readHold`.
- **Karaoke fill, word by word** (Victor, 2026-10-23: "TikTok style, yellow on
  white, as it is said" — and "only colour a word at the moment it is
  pronounced"). A sung or spoken line goes up dimmed (`upcomingColor`, white
  at 55 %) and the saturated, opaque yellow (`litColor`) **wipes across it left
  to right** (2026-10-23, the same afternoon: "progressively, as if syllable by
  syllable — not a whole word at once"). Each word sweeps from the moment it
  starts being said until the next word is heard, so a held note fills slowly,
  capped at `SoundCaptions.maxWordSweep` (2 s — a longer gap is a pause, and the
  word is full before it); the last word sweeps in `lastWordSweep` (0.6 s). The
  opening quote goes with the first word, the closing one with the last, so
  a line ends all yellow. **A word sung over seconds is timed by the syllable**
  (2026-10-23, Hallelujah: "split it into syllables, the second one fills too
  fast" — it was the line's last word, so it got `lastWordSweep` for a 3.4 s
  phrase): a soft hyphen (U+00AD, `SoundCaptions.syllable`) in the lyric splits
  the word into units `wordEnds` counts, one onset each in `caption-words.json`;
  it draws nothing, so the room reads "Hallelujah!". Drawn as two CATextLayers of the same string — dimmed
  under, yellow over — the yellow one masked by one band per wrapped line whose
  width follows `SoundCaptions.fill` (offsets → x by CoreText on the same box),
  so the edge of the yellow stands mid-letter. Dim → yellow is a step in
  brightness *and* colour: white → yellow alone was invisible on the room's screen.
  - **Nothing is said, nothing fills.** A [noise], an instrumental title (Pink
    Panther, Ode to Joy) or a song's intro title has no timing and stays plain
    white. The first version filled those at an even pace, and it read as the
    karaoke being out of sync.
  - **Timings are reviewed, not guessed.** The first pass took Whisper's word
    timestamps on the mix and lit "back again" 0.8 s into a silence. Now
    `tools/caption-align.py` drafts every clip — Demucs isolates the voice,
    the MMS wav2vec2 aligner places the *known* words on it, Whisper and a
    vocal-onset detector give second opinions, and a spectrogram shows them
    all — and a reviewer (one agent per few clips, on 2026-10-23) settles each
    word on that evidence into **`tools/caption-words.json`**, the source of
    truth. `tools/caption-words.py` turns it into `SoundCaptionWords.swift`
    and refuses a cue the running app no longer serves.
  - **A karaoke video is a second reference, not the answer** (2026-11-04, 🍬 #83
    Yummy, the first clip done this way, after its nine onsets read as trash). The clip
    was found in the song by cross-correlation, the backing track synced the
    video's clock to the clip, and the wipe edge tracked frame by frame gave the
    word starts. A wipe leads the voice by ~0.1 s and runs linearly inside a word,
    so the syllables and the final say still come from the voice's pitch and onsets.
  - **The clock is the room's ear, not the press** (2026-10-23, "still not in
    sync with the laptop"). The word times are seconds into the *clip*, but a
    clip routed to this Mac is heard well after its `/sound/pressed`: the
    Bluetooth silence (`macBluetoothCompensationMs`, 800 ms) and then the JBL's
    own latency, **~0.55 s, measured** — the laptop mic, calibrated on the
    built-in speaker (+163 ms, twice), heard two clips 1.33 s and 1.38 s after
    their `/sound/play`; CoreAudio claims 123 ms for the same device, so it is
    not asked. The karaoke had been lighting every word ~1.3 s early.
    `EffectsEngine.showCaption` now waits `SoundCaptions.audibleDelay` (lead +
    silence + `SoundTimingConfig.currentOutputLatency`, counted from the play)
    when the press follows a play of the same asset within 1.5 s, and logs
    `💬 caption <asset> in N ms`. A press whose clip the tablet plays itself
    (no play here, or a 404) is captioned at once, as before. Retune with
    `macBluetoothOutputLatencyMs` in `sound-timing.json` if the speaker changes.
  - **Edit a caption or a lyric line → re-review that clip** and rerun the
    script: `SoundCaptionsTests` (`testEveryHeardCueStillMatchesItsLine`)
    fails on a row whose cue moved or changed word count, since that line
    would quietly lose its timing.
- **Lyrics came from the clips**, by a Whisper pass over `soundsDir` (word timestamps
  for the timed lines, `mlx_whisper` large-v3), not from memory of the song —
  then corrected only where Whisper misheard a known lyric — a caption that disagrees with the audio is worse than
  none. A tile with no line yet gets its filename (`92_door_open.mp3` →
  `[door open]`); `SoundCaptionsTests` fails while any tile in `tiles.json`
  relies on that fallback. **A new clip always gets a caption**: tiles are added
  in victor-vibe-board, where this test does not run, so vibe-board has its own
  `SoundCaptionsParityTest` that parses this file's keys (when this checkout sits
  beside it) and fails on any `tiles.json` asset (A or B) with no entry here. Adding a tile =
  JSON entry + image + a line in `SoundCaptions.swift` (Whisper the clip for lyrics).
  **Four tiles say nothing, on purpose** (`SoundCaptions.uncaptioned`, Victor,
  2026-11-04: #03 explosion, #10 red phone, #11 fire, #15 flatline): no line, not
  even the filename's, and `/sounds/captions` gives them `"cues":[]`.

### 🔍 When the screen is zoomed, the edges move

macOS screen zoom (⌥-scroll, Accessibility › Zoom) magnifies the
**framebuffer**, overlay panel included. So an effect that hugs "the edges of
the screen" hugs the edges of the *unzoomed* display: at 2× the alarm's red
border is a full screen away from the glass in every direction and the room
sees no alarm at all — which is exactly how this was found, mid-workshop,
zoomed in on a method.

`ScreenZoom` asks the window server which slice is blown up and hands back the
part of a rect that is really on the glass:

```swift
let live = ScreenZoom.visibleRect(in: hostLayer.bounds, of: Screens.overlayScreen())
```

Whatever coordinates go in come back out — the viewport is worked out as a
**fraction of the display** and only then mapped onto the rect it was given —
so one helper serves a CALayer's `bounds` (the vignette) and an `NSPanel`'s
global frame (`EdgeFlash`) without either knowing about the other's axes.

Three things worth knowing before touching it:

- **The getter is private.** Nothing public answers this: `UAZoomEnabled()` only
  says *whether* zoom is on and `UAZoomChangeFocus` only *moves* it. The answer
  is `SLSGetZoomParametersForDisplay(cid, display, &centre, &factor, &smoothing)`
  in SkyLight, whose `centre` is the middle of the visible slice in global CG
  points (y down) and whose `factor` is the magnification — `1.0` and the
  display's own middle while that display is at rest, which is what makes "not
  zoomed" and "zoomed to nothing" the same reading. Every lookup is a `dlsym`
  allowed to fail: a macOS that renames the symbol costs the zoom-awareness and
  nothing else, because `visibleRect` then answers the whole rect it was handed,
  which is the behaviour that existed before the file.
- **The clamp is load-bearing, not hygiene.** macOS keeps the viewport inside
  the display, so a centre reported near an edge describes a slice that hangs
  off it. Clamping reproduces what is actually on the glass — and keeps the
  answer right even if a future macOS starts reporting an unclamped focus point
  instead of a clamped centre.
- **A three-second effect outlives the pan.** The viewport moves with the
  pointer, so `visibleRect` alone would leave the border behind the first time
  Victor pans while talking. `ZoomFollower.shared.track(layer, full:)` re-pins a
  layer at 30 Hz, with implicit animation off (an animated 33 ms correction
  reads as the border swimming). Entries are **weak** and are dropped the moment
  a layer is deallocated or leaves its superlayer, and the timer stops with the
  last one — the follower must never be what keeps an effect alive, nor what
  has to be told an effect ended (the self-termination rule).

**The other zoom: ⌥⇧+scroll (`ShareZoom` in victor-mac, 2026-10-01).**
That one is a magnifier done *in a window* so a Zoom share carries it, and it needs
none of the above: every window of ours sits at `maximumWindow` ± 2, above its
window, so every effect is drawn unmagnified over the zoomed picture — already what
an effect looks like unzoomed — and `SLSGetZoomParametersForDisplay` keeps reporting
1× through it, so `ScreenZoom` stays out of the way. **What it does need is to not
film us**: until 2026-10-16 its capture left out only the 💬 caption, so every
effect was ALSO filmed into the magnified picture under the live one — the 💀 skull
boom "duplicated". Addons now excludes every window of this bundle id, watches for
panels opened mid-zoom and re-lists after this app relaunches
(`docs/displays-projector.md` over there). Screenshot effects photograph the zoomed
picture (only our own panel is excluded), which is what is on the glass.
The one thing it breaks is **the cursor**: that zoom pans only when the pointer
pushes an edge, hides the real cursor and draws a magnified one where the pointer's
point appears on the glass, so anything drawn at `NSEvent.mouseLocation` was left
beside the cursor the room sees. **`VisibleCursor.location`** answers the visible
one — the drawn cursor's position as the addons app posts it in a distributed
notification (`ro.victorrentea.share-zoom.cursor`, global Cocoa points, ~30 Hz while
it moves, 0.5 s keep-alive, empty when the zoom ends; ignored after 1.5 s of
silence so a crashed addons app cannot pin the effects to a dead point) — and the
real pointer otherwise. It replaces `NSEvent.mouseLocation` in every effect drawn at
the cursor: the 💓 heartbeat, the 🔍 glass, the cat/dog follow, the minigun holes,
the coffee pour, the 🔥 whip. Hover and hit-testing in our own windows (thumbnail
panel, peek mascot) keep the real pointer — that question really is about it.

The **borders** were first: the **🚨 alarm / danger vignette** (`showVignette` — the
radial gradient carries the frame, the container only carries the opacity
animation, so there is one frame to re-pin) and the **green `EdgeFlash`**. The
flash does *not* follow a pan: it is an acknowledgement that is over in a
second, not an effect you talk over.

Since 2026-09-23 the rest of the effects that were landing off the glass use
one of two more tools (Victor: *"efecte … doar pe zona în care e zumat
ecranul"*):

- **`ZoomSlice` — frozen once, for effects drawn once** (now only the starting
  point: see "followed LIVE" below). `ZoomSlice.current(in:)`
  snapshots the viewport; the effect lays its layer over `slice.rect` and, if
  it shows a screenshot, shows `slice.crop(capture)`. The capture is the
  *unzoomed* framebuffer, so a full-screen screenshot lined up fine before —
  but the motion did not: the knock scaled about the middle of the display, the
  crack started at a random point of it, the phone rang in its bottom-left
  corner, all off the glass. Over the slice with the matching crop, the
  magnification blows the effect back up to exactly how it looks unzoomed. The
  frame and the crop come from **one** snapshot, so a pan between two reads
  cannot hand the layer one slice and the picture another. Used by
  **❌ fail (#19)**, **💀 skull boom (#39)**, **🚪 dark door (#25)**, **🎼 Beethoven (#51)**, **🚔 FBI knock
  (#64)**, **☎️ phone ring (#10)** and **💥 broken glass (#90)**. (The
  **🔍 magnifier** sized its lens on it until 2026-10-16; it is now a pointer
  stage, see "drawn AT THE POINTER" below.)
- **`ZoomFollower.stage(_:full:)` — for a long effect you talk over.** The
  container keeps its children laid out over the whole display and is itself
  scaled by `1/factor` and centred on the slice, re-pinned at 30 Hz like the
  borders. Nothing inside learns about the zoom; clouds sliding in from outside
  the display now slide in from outside the slice. Used by **⛈️ storm (#20)**,
  whose clip is long enough that Victor pans during it.

  Also used by **💓 heartbeat** (2026-09-24), for the 🐶/🐱 only: they sit on a
  staged sublayer, and the pointer they follow is mapped into the stage's
  full-display coordinates (`heartbeatStagedCursor`). The screenshot is NOT
  staged — it has to line up with the desktop — and the lens radius is sized on
  the slice instead, re-read on every follow tick so ⌥-scroll mid-beat keeps the
  bulge the same fraction of the glass as unzoomed.

**Since 2026-10-08 the zoom is followed LIVE, by (almost) everything** (Victor:
⌥-scroll out mid-effect left the 💀 where it had started; "in principle all the
effects, with small exceptions, should re-fit the new screen"). An adversarial
audit of every `fireEffect` name and play-path visual found ~35 effects laid out
on the whole display with no zoom handling at all, plus the frozen `ZoomSlice`
ones. Two tools now cover them:

- **`EmojiAnimator.stageLayer` — one permanent zoom stage for everything that
  FLOATS.** A plain layer the size of the display, kept by `ZoomFollower.stage`
  on the live slice. Effects that used to `hostLayer.addSublayer(...)` their
  container now add it there; their layout code, built on `hostLayer.bounds`,
  never learns about the zoom (the stage has the same bounds). Re-added to the
  top of `hostLayer` on every use, so a new effect still draws over older ones.
  On it: zorro, fireworks, sepia, confetti (both), money, iris, applause,
  wolf, small dog, pulse (all four layers), wazzup, blood drip, phoenix, sonar, love hands,
  Star Wars, snow, fire alarm, cavalry, wasn't-me, universal minions,
  rainbow, brother, gangnam, gong, wrong-x, drum roll, laugh, elephant, panda, opus,
  game over and its CRT, sketch arrow, the green check, the reaction emojis (☕ too since
  2026-10-16, with the pot and stream that pour into it), the ❌ fail
  stamp (no longer a frozen `ZoomSlice`), and the **progress bar**
  (`ProgressBarOverlay(host:)` asks for the stage at every use).
- **`ZoomFollower.stage(_:full:laidOutFor:disposeWhenEmptied:)` — for screenshot
  effects**, whose picture is the slice's crop and so cannot sit on the
  whole-display stage. Laid out on the slice that was on the glass at the press,
  then scaled by current-slice ÷ that-slice and centred on the current one — on
  the glass it looks identical at any zoom (`stageGeometry`, unit-tested). They
  sit in a holder (`EmojiAnimator.sliceHolder`) because the knocks and the shake
  animate the picture's own transform/position; the holder removes itself once
  its effect has left it, so nothing keeps the 30 Hz timer running. Used by FBI,
  dark door, Beethoven, broken glass, phone ring — and by the 💀 skull boom, whose
  live refresh also re-crops to the slice on the glass at each capture.
- **The green `EdgeFlash` follows too** (its own 30 Hz timer, bands redrawn): the
  link-confirmation call lasts 4.5 s, not the "over in a second" assumed before.
- **⌥+scroll is no longer swallowed** by the magnifier's and the fire's wheel
  taps (⌘ already passed through) — they were stopping the zoom itself.
- **Our other windows follow it too** (2026-10-16), the caption's way:
  `ZoomedPanel` maps a panel's unzoomed frame into the slice, shrunk by the
  factor, and keeps the unzoomed size as its content view's bounds, so drawing
  and hit-testing scale together. Done for the **thumbnail board** (60 Hz once
  landed, `docs/thumbnail-panel.md`) and the **🔥 whip** (in its own 60 Hz tick;
  the rope is the same thickness zoomed, `docs/whip.md`). The **claude-peek**
  robot is on `stageLayer`, and its click target follows it:
  `PeekHitPanel.follow(_:in:screenOrigin:)` pins the panel at 30 Hz to wherever
  the layer is really drawn (model frame through every ancestor, so it does not
  chase the slide-in), which also covers the costume change on a click.

**Drawn AT THE POINTER: shrunk about the pointer** (2026-10-16, Victor: *"I
never want to zoom into an effect"*). The pointer is always on the glass, so
these never landed off it — they were just magnified with everything else, and
a stage would scramble their display coordinates. Each is now drawn `1/zoom`
the size **about the pointer**, re-fitted in its own follow tick (⌥-scroll
mid-effect re-fits it), and exactly unchanged at rest (`ScreenZoom.factor(of:)`,
`counterScale(for:)`; `ScreenZoomTests`, `PointerZoomTests`). How, depends on
what the sprite already animates:

- **its box** when it animates its own `transform.scale` (a scale set there
  would be overwritten): 😱 fear, the spiral hearts' ❤️ cursor, the 🔥 fireball
  (`fitPointerGlyph`, `fitPointerSprite`);
- **its own `transform`** when nothing animates it: the 🪚 saw (anchored on its
  teeth), the 🔫 crosshair (`fitPointerReticle`). The saw's sparks go through the
  emitter's `scale`/`velocity` multipliers and their gravity — scaling the
  emitter layer about a moving pointer would drag every spark in the air along;
- **a pointer stage** for a group (`ScreenZoom.pinPointerStage`: a display-sized
  layer anchored on the pointer, scaled `1/zoom`, children untouched): the 🔍
  magnifier, sized on the display again. The picture inside is blown up by the
  zoom on top of the lens's own power (`magnifierShotZoom`), so it still shows
  the desktop `lensZoom`× bigger than the magnified desktop around it.

Sized once, where they are planted: the ❤️ clones (glyph, wobble, drift; they
rise to the slice's top), the aimed ☢️ strikes (`bombBlastFrame` and
`bombFallSpeed` take the slice — `bombBlastFrame` honours a rect's origin now —
and the target ring scales through `sublayerTransform`, its own transform being
the grow-and-turn), and the 🔫 holes (shot at the crosshair's size and spread, so
every hole still lands whole in the red ring; glued from then on). The ☕ cups,
pot and stream live on `stageLayer` (above); `tickCoffeePour` takes the pointer
into the stage once per tick and the payoff point back out, so the hit test,
the aim and the surface clip never mix coordinates.

The old known gaps are closed: the 🔫 gun stands on its own `ZoomFollower` stage
inside the holes' container (the slice's bottom edge, its sway read through
that stage), the un-aimed ☢️ nuke falls on `stageLayer`, the 💓 breathe pivots on
the slice's centre (`HeartbeatBump.breatheAnchor`, moved between beats while the
scale is 1). The 🔥 whip is `ZoomedPanel`'s (above); the 🐶/🐱 were staged in
2026-09.

**GLUED TO THE DESKTOP, deliberately:** the heartbeat's photo, the saw's kerf and
falling pieces, planted fires, bullet holes once shot — the zoom magnifies them
with the desktop, which is right. A kerf and a planted fire are therefore still
drawn at their unzoomed size in the framebuffer, i.e. `zoom`× on the glass next
to a saw or a fireball at 1×.




**Sound → overlay-effect mapping (Mac-owned).** The tablet no longer decides
which sound triggers which visual effect. On every sound press it fires
`GET /sound/pressed/<file>` and on every stop `GET /sound/stopped/<file>` (bare
filenames), and the Mac looks the effect up in `SoundEffectMap.swift` — the
single source of truth (`onPress: [file → effect]`, `onStop: [file →
effect/stop]`) — then dispatches through the existing `onEffect` switch (reusing
all BT visual-compensation/sync logic). **Changing a mapping or adding a new
effect needs only a Mac rebuild — no tablet redeploy.** The siren
(`02_siren.mp3`) is the one exception: it drives the alarm overlay
(`/alarm/start`,`/alarm/stop`) and stays special-cased on the tablet. Effects
are CALayers on the overlay's `hostLayer`, animated via `CAKeyframeAnimation`
on `contents` from bundled gif frames (`Bundle.module`).

**Lifecycle rule (2026-07): every overlay effect MUST self-terminate at its
sound's length — network stop messages are an optimization, never the only
teardown.** A client's `/sound/stopped` → `onStop` chain (and even the
pre-press `/effect/stop-all`) is best-effort: on a flaky venue network the
tablet falls back to a slow relay transport and those GETs get lost — and since
the 2026-09 split each of them is also one more process hop that can go missing.
That used to leave looping overlays (star-wars, brother, gangnam, drum-roll) on the desktop
forever. Every `show*` therefore schedules its own authoritative stop —
`trackEffect(duration:)` for one-shots, or an explicit
`asyncAfter(<the mp3's real duration> + 0.3s grace)` for loopers, reading the paired
mp3's length via `AVURLAsset` — **in the silent (`playSound: false`) tablet
path too**, since that's the path real presses take. Self-stop timers are
**identity-guarded** (`activeEffects[key] === layer`, the love-hands pattern)
so an old run's timer can never kill a newer run of the same effect. The one
deliberate exception is the siren's alarm overlay (an unbounded toggle — its
sound loops until explicitly stopped). When adding a new effect, follow this
rule from the start.

**A stopped GIF ends on the frame it was showing, not on frame 0** (2026-12-03).
Removing a layer from the stage still fades it out over ~0.25 s, and that fade
draws the layer's *model* `contents` — for a GIF played as a `contents`
keyframe animation, the first frame it was seeded with. So the 🙏 brother used
to finish by flashing his opening pose over the last frame (filmed off a
standalone repro: frame 0 fading in place of frame ~60). `cancelIfRunning`
therefore calls `freezeAnimatedContents` first, which copies the presentation's
`contents` into the model for every layer (and sublayer) animating `contents`,
with actions off for that copy only. Any new teardown that removes a
frame-animated layer by hand owes the same pin.

**The log answers "why is X still on screen"** (2026-10-05, after a 🌑 Death
Star was found parked mid-workshop and nothing in `/tmp/victor-effects.log`
could say whether it was 8 s or 8 min old). Three lines per effect, none per
frame: `▶️ effect '<name>'` (with ` in 800 ms (BT)` when it is queued behind
Bluetooth compensation) as `runEffect` accepts it, `▶️ <key> on` / `⏹ <key>
off` as the key enters and leaves `activeEffects` — written by the dictionary's
`didSet`, so a timer that ends an effect with nobody listening still leaves a
line — and `🛑 stop-all — clearing [...]` whenever a stop finds something
running. An effect whose `off` never comes is one that outlived its moment;
an `on` after a `🛑` or a `⏸️` is one that got in through a door the gate
missed. Overlays that live outside `activeEffects` (the 🕳️ iris, the 🪚
chainsaw, the ECG pulse, the ☕ pot) only get the `▶️ effect` line.
- **🔴 Red button** (`/effect/red-button` only, `RedButtonOverlay.swift`, 2026-11-05;
  it was tile #7 `07_animated_phone.mp3`'s effect until 2026-12-10, when Victor took
  it off the tile — the clip now plays alone; a button that merely grew out of the
  pointer was taken off this tile before): while the clip runs the pointer is a
  45 pt button, the 90 px Victor marked on the Retina. A click plants it 5× bigger
  and gives the arrow back; over it the arrow turns into a 👆 and the button goes
  halfway in (the gif's pushed frame at half strength); a click there blows it into
  72 pieces in every direction (`Shatter`), and only then does the pointer become a
  little button again. **One at a time**, as asked: *"abia apoi"*. Outside the
  button the window lets the mouse through, so the desktop stays usable
  (`ignoresMouseEvents`, per frame). The 👆 is drawn, not set: `NSCursor` from a
  background app does not stick. Lifetime in `RedButtonGame`: ends with the clip if
  untouched, a planted button waits up to 60 s, a blast past the clip leaves 6 s for
  another. ♾️ open-ended, stopped by a re-press in `stopTile`. No sound of its own;
  the asset is `red_button.gif` in `assetsDir`, a plain disc without it.
- **😱 Fear** (tile #8 `08_scream_man.mp3` → `fear`, `showFear`): the face on the
  pointer starts small (110 px) at 80 %, and as it grows it fades and breaks into
  72 irregular pieces (`Shatter`) that drift apart and turn from 12 % of the run on
  (Victor, 2026-11-05; a 200 px whole face at 30 % until then). Two layers: the
  outer is the pointer and the 🔍 counter-zoom, the inner grows and fades. The
  pieces are bitmaps cut once, not masks.
- **🔔 Fire alarm** (tile #65 `65_school_bell.mp3` → `fire-alarm`,
  `showFireAlarm` + `FireAlarm.swift`): the ringing bell, `fire-alarm.gif`
  (`assetsDir`), for 4.72 s. Since 2026-11-04 it stands **top-left**, in the box
  Victor drew: 104–481 × 102–537 on the 1920 × 1080 overlay, kept as fractions.
  It was 31 % of the width in the bottom-left corner. The **bell** is what fits
  the box, not the 400 × 400 canvas: `FireAlarm.bell` is the bell's union over
  all 92 frames, and the transparent margin hangs outside the box.
  Since 2026-11-10 it **rattles and rings out** (Victor: semicircles for the sound,
  and a shake while it rings): the GIF sits in a container that rotates ±3°
  every 90 ms, and three orange arcs a side, concentric with the dome and opening
  up-left / up-right (±45°, so the right ones clear the hammer), light inside-out
  every 0.6 s. Radii 134/161/188 canvas units — 204 ran 6 px off the left edge
  (`FireAlarmTests.testTheWavesStayOnTheGlass`).
- **🚨 Siren lamp** (tile #63 `63_air_horn.mp3` → `siren-lamp`,
  `showSirenLamp` + `SirenLamp.swift`, 2026-10-05): a rotating red beacon
  standing on the bottom edge, left of centre, for the length of the clip
  (`trackEffect` at the mp3's real length, 0.3 s fade). Built for the siren (#2)
  first — Victor tried it there, then kept #2 as the plain red vignette and
  moved the lamp here. The asset is `siren_lamp.png` in `assetsDir` (a
  downloaded GIF, so not in this repo; missing ⇒ one log line, the horn plays
  alone) — a 4-frame animated PNG made from a ceiling beacon: flipped so the
  base stands on the floor, black turned into alpha by un-premultiplying (the
  glow fades into the desktop instead of sitting in a black box), the grey base
  given its own opaque mask (un-premultiplied it went glassy and showed the
  desktop through). **The tempo is a siren's, not the GIF's**: one turn per
  0.647 s (`period`), measured on `02_siren.mp3` — 5.17 s of exactly eight
  identical bursts — and kept, since the air horn has no beat of its own; the
  file's frame delays are ignored. The box — 13.9 %–45 % of the width, bottom
  29.5 % — is the one Victor drew on the screen (clear of the very corner, then
  the 🔔 fire alarm's, #65); the lamp is drawn at **1.7×** what fits it (2× asked for, then
  15 % taken back on seeing it), nudged 5 % of the width left (`nudgeLeft`; the
  glow may run off the left edge, the base does not), with its grey **base on
  the bottom edge**: the bottom 78 of the asset's 301 rows are glow spilling
  under the base, so the frame starts that far below the screen
  (`belowBaseFraction`) instead of leaving the lamp floating. Staged through
  `ZoomFollower`.
- **🐺 Wolf howl** (tile #4 `04_wolf.mp3` → `wolf-howl`, `showWolfHowl`,
  2026-09-30): a wolf on a rock howls at a full moon, `wolf-howl.gif` (500×500,
  transparent, 151 frames ≈ 25 fps, **6.06 s = the clip**), a square 48% of the
  screen's height (40% × 1.2, 2026-09-30) **on the bottom edge, 4% of the
  width in from the left**, played **once** with the
  GIF's own per-frame delays and held on its last frame under a 0.4 s fade (the
  howl is over by ~5.6 s). The asset is a 13-frame, 2.6 s looping GIF cut down to
  the **rising half** of its loop — source frames 10 → 12 → 0 → 8, head low to
  head up — and stretched to the clip with optical-flow in-betweens (OpenCV DIS,
  colour and alpha warped by the same flow). The other half of that loop is the
  head dropping back in two frames: too fast for any interpolator, it came out as
  the head fading at the top and popping in lower, so **it must not loop** — a
  second pass would replay that drop as a cut. Press path, self-terminating, no
  onStop entry; the clip plays down the ordinary routed path, **350 ms behind the
  picture** (`animationLeadMs` in `sound-timing.json`, 2026-11-05, Victor: the
  sound started first). The press alone was not enough: a 151-frame animation is
  committed on the main thread, and the fade-in was 0.25 s (now 0.1 s). He holds
  his last frame for those 350 ms. #10's 📞 phone has the same lead (300 ms): it
  has to capture the desktop before it can shake it.
- **🐕 Small dog** (tile #44 `44_small_dog.mp3` → `small-dog`, `showSmallDog`,
  2026-10-26): Maresch&Sturm's "Basti is barking" (Dribbble) barks in the
  **bottom-left corner** — feet on the bottom edge, 48 % of the screen's height
  (the box Victor marked), 4 % of the width in from the left, where the wolf
  stands (right first; moved left the same day — he faces right, so he barks
  into the desktop). His whites (chest, paws, muzzle, the rim along his back)
  touch the white backdrop, so a colour flood ate them: the alpha is a BiRefNet
  matte per frame (`rembg -m birefnet-general`). **The GIF is re-timed to the
  clip, not looped**: the clip's RMS on a 20 ms grid finds its ten barks
  (`SmallDogBark.barks`), the mouth-open frames cover each bark, the source's
  wind-up/recovery frames go either side where there is room, its idle frames
  fill the rest — 5.06 s, the clip's length; the GIF's delays are the sync,
  played once, never stretched. On each bark he **jumps**: a
  `transform.translation.y` keyframe animation (`SmallDogBark.jumpCurve`), a
  half-sine with its apex on the bark, up to 3.6 % of his height on the loudest
  (12 % until 2026-10-29, then cut to 30 % of that)
  (√ of the bark's peak RMS for the quieter ones), and **at least
  `minAirtime` = 0.45 s long** (2026-10-29): sized to the bark itself (40–140 ms)
  he went up and down five times a second, dizzying on a projector, and Victor
  wanted it slower, *not* lower. In a volley the hops overlap and the higher
  wins, so he stays up and bobs instead of hitting the floor between barks. The
  jump was baked into the GIF first — every frame then a different picture,
  ~170 MB decoded — so it moved out to Core Animation, on the frames' clock.
  **A play-path visual that owns its audio**, the skull boom's way: pressed from
  the retina panel, the clip started on `/sound/play` and the dog only on the
  `/sound/pressed` after it, behind a 13 MB GIF read, and the bark came before
  the dog. Now `playSound` starts clip, frames and jump in one call, shifted
  together by the Bluetooth lead, from frames decoded at launch
  (`warmSmallDogCache`, deduplicated: 133 GIF frames, 49 pictures, ~45 MB).
  **The bark cycle is redrawn, not the source's** (2026-10-29): on every bark the
  original whipped the head from looking up all the way down to looking ahead
  and snapped it back, through four motion-blur smears — ten times in five
  seconds, too violent on a projector. Its eight pictures (u02–u09 of the 49)
  were replaced by Codex image-gen heads composited onto the rest frame's body:
  a nod of about a third of the old swing, no smears, mouth wide open on the
  same two slots as before. Only pictures changed — the 133-slot timeline is
  the sync and was kept as is, so nothing in Swift moved.
  (The first version rotated three dogs per press — a Codex-drawn dachshund and
  Hugo Puente's "Barking dog" too; Victor kept only Basti.)
- **🩸 Blood drip** (sfx #40 `40_joker.mp3` → `blood-drip`): `blood-drip.gif`
  (white bg made transparent via ImageMagick `-coalesce -fuzz 20% -transparent`,
  full-canvas frames) shown as a blood band pinned to the **top of the screen**
  at full width (aspect-preserved, transparent backdrop over the live screen),
  drips/droplets falling; the ~1.6s loop plays **~1.5× slower**, repeating for
  the joker track (~9.0s) with a 0.25s fade-in and 0.6s fade-out tail. The layer
  is stretched to **1.8 × 0.7 = 1.26 screen heights** (2026-09-09): 1.8 was the
  stretch that pushed the lowest droplets off the bottom edge, and ×0.7 pulls the
  curtain back up so it reads as a band hanging from the top rather than a
  full-screen wash. The layer's anchor is its **top edge** (`anchorPoint.y = 1`),
  so the shrink comes off the bottom and the band stays glued to the top of the
  screen — the same anchor the 1.5 s vertical-scale reveal grows down from.
- **✨ Fable descends** (⌘⌃0 → `fable` / `fable/stop`, `showFable`,
  2026-11-12, Victor's Gemini clip): a figure of light descends down the middle of the screen and
  bursts, the whole display going bright around it. Light on black, keyed by **luminance** (alpha
  0.035 → 0.60, γ 0.85 — gentler than the phoenix on purpose: the faint glow stays translucent, so
  the burst LIGHTS the desktop instead of covering it), colour premultiplied, HEVC with alpha in
  `assetsDir/fable-descent.mov` (1280×720, cut to 9.2 s: the music starts a new note at ~9.4 s that the clip's end then chops off — Victor heard it as "a stray start of a sound"; the audio fades 8.5 → 9.2 s) **with its sound inside** (AAC, -14 LUFS), played by
  the same `AVPlayer` at the board's volume: through `playClip` the music started at once while the
  picture waited for its first frame, and the bursts missed their bangs (2026-11-12) — one player
  keeps them in step by construction. The audio fades with the picture (an `AVAudioMix` ramp). It **fills** the display (aspect-fill): fitted, the 16:9 clip left an empty
  band on the 16:10 screen and the burst's rays stopped on a hard edge there; the figure is centred,
  so only black is cropped. 0.3 s fade in, 0.8 s out, life = the clip's length; a re-press, `/stop` or
  stop-all end it and pause its player (`silenceFable`, called from both stops). Without the
  video: a log line. `/test/fable`, `/test/fable/stop`, `/effect/fable`.
- **😇 Inarius** (⌘⌃- → `inarius` / `inarius/stop`, `showInarius`; 2026-11-24, Victor's Gemini clips, after the game
  sprite of Tyrael was tried and dropped the same afternoon as ugly): a hooded angel in dark
  armour with wings of golden light. The first clip had him beating his wings in place over
  black and was retimed into a slowdown (BirefNet matte + glow key); the same evening Victor
  replaced it with a clip shot on a **green screen** in which he **comes down from above the top
  edge**, opens his wings, beats them and ends with them open in a V — what the retime had been
  faking — so it now plays **whole, as it is** (10 s). `tools/make-inarius.py` keys it by green
  **unmixing**, not a hard chroma key: `a = 1 − spill/spill(screen)` with `spill = G − max(R,B)`
  and the screen's green the median of each frame's border, colour `I − B(1−a)` premultiplied,
  so the see-through glow of the wings and the sparks keeps its transparency without the green.
  Two traps met on the way: clamping each channel to `a` cut the red and kept the green (lime
  fringes) — the alpha is **raised** to the brightest channel instead; and the fringes still
  read yellow-green until G was held under 0.92 R (the solid wing is G/R 0.94). And checking it
  with ffmpeg's `overlay` shows lime that is not in the file (it blends in YUV): composite the
  decoded RGBA in RGB to judge colours. The clip's own sound at -14 LUFS, in
  `assetsDir/inarius.mov` (the black-background version kept beside it as
  `inarius.pre-greenscreen.mov`); Fable's player, fill, fades. For one afternoon he took every
  other press of ⌘⌃0 (a turn kept in `UserDefaults`); Victor then gave him his own key, ⌘⌃5,
  and ⌘⌃0 is Fable alone again. On 2026-11-27 he moved to **⌘⌃-** and got a new clip from
  Victor: same green screen and descent, now with a **flaming sword** in his right hand, and the
  last second fades into the green, so he dissolves by himself; keyed by the same
  `make-inarius.py` unchanged (the previous version kept as `inarius.pre-sword.mov`). Without the video: a log line. `/test/inarius`,
  `/test/inarius/stop`, `/effect/inarius`.
- **🐧 Penguin** (⌘⌃5 → `penguin` / `penguin/stop`, `showPenguin`; 2026-11-27): a penguin chick
  on a patch of grass waves a pink flag, flush in the **bottom-left corner** of the display at
  **35% of its height** (half at first, 70% of that the same evening), over a transparent background. A sticker GIF off the internet, its
  "加油!!" caption cropped off (rows 0–87 of the 370×292 original; the flag never reaches them),
  the canvas trimmed to the animation's bounds (324×187, 10 frames × 100 ms); the GIF's own
  1-bit transparency, no keying. Plays its 1 s loop 4 times (the GIF's loop count), 0.2 s fade
  in, 0.4 s out; silent; a re-press takes it away. No licence, so only in
  `assetsDir/penguin-flag.gif`; without it, a log line. `/test/penguin`, `/test/penguin/stop`,
  `/effect/penguin`.
- **🐞 Bug walk** (⌘⌃9 → `bug` / `bug/stop`, `BugWalk` + `showBugWalk`,
  2026-11-19; a **ladybug** since 2026-12-03): a ladybug walks across the Retina with its legs going
  and stops where Victor pointed.
  He dragged three boxes on a 3456×2234 capture (*"walk from somewhere here, somewhere here, to
  somewhere here"*): it **starts** in a random point of the small box low on the right, **ends** in
  the box up on the left, and the curve's control point is drawn from the big box between them — a
  fresh arc each press, and a quadratic curve never leaves the triangle of its points, so the walk
  stays on the screen. Until 2026-12-03 it was a 🪲 beetle cut out of a GIPHY GIF (`assetsDir/bug-walk.png`);
  Victor then asked for *"something happier … a ladybug walking on the screen, it's red, more
  visible"*. The picture is now `Resources/ladybug-walk.png`, **own work** drawn by
  `tools/make-ladybug.py` (so it ships in the app): seen from above, head to the right, red shell with
  seven spots, 8 frames of a tripod gait (left-front, right-middle, left-back push while the other
  three swing), 45 ms a frame. Under it a light rim (its black legs on a black slide) and a soft
  shadow (on a white page). The legs loop (`contents` keyframes, discrete) for exactly the length of
  the walk; position follows the path with `.rotateAuto` on an outer layer; the head already points
  along +x, so the sprite needs no turn (`spriteHeading` 0, the beetle's was 132.5°). 15% of the
  screen's height, 120 pt/s (a stroll — at that speed and cadence a planted foot does not slide),
  clamped to 2.5–9 s; 0.25 s fade in, 0.9 s standing still at the end, 0.6 s fade out. Silent. A
  re-press while it walks takes it away. `/test/bug`, `/test/bug/stop`, `/effect/bug`.
- **👁️ Eye of the Tower** (⌘⌃7 → `eye` / `eye/stop`, `EyeTower` + `showEyeTower`,
  2026-11-20): *"the eye of the tower of Mordor … no sound, just some light falling on the ground and
  looking for stuff"*. A dark tower rises out of the bottom edge of the Retina on the left (Victor's box,
  x 282…706 / y 232…2172 on a 3456×2234 capture, top kept, bottom running off the screen — *"no fade
  jos"*), a burning eye opens between its horns (0.8 s, a lid scale from a slit), the screen goes 50%
  dusk-dark, and a beam falls from the eye onto the strip along the bottom (his second box, x 1272…3152 /
  y 1916…2226) and **searches** it: glides at ≤ 650 pt/s, easing in, lingers 0.35–0.9 s, moves on ≥ a
  quarter of the strip away. While the pointer is **below the eye and has moved in the last 2 s**, the
  light **follows the pointer** instead (exponential, 7/s — lag enough to read as an eye turning); then it
  goes back to searching. The pupil looks toward the light. One 60 Hz timer moves spot, beam quad, dark
  hole and pupil together (the panel is click-through, so the pointer is polled). The dark is ONE layer,
  the spot's ellipse × k (k from the screen, so it covers it with the spot anywhere), with a soft hole in
  its middle: a position per frame instead of a mask redraw. The tower is `Resources/eye-tower.png`:
  Wikimedia Commons' [Barad-dûr.svg](https://commons.wikimedia.org/wiki/File:Barad-d%C3%BBr.svg)
  (CC BY 3.0) made solid near-black with faint ember lines and cut to its top 56% (*"less of the
  mountain, more of the tower"*) by `tools/make-eye-tower.py`; the eye, pupil, flames and glows are drawn
  in code. 20 s, under the Ring's theme (*"the one playing when the ring of power was in sight"*; Victor then
  picked the upload, "The one ring theme", YouTube Dw6BCAZqkaQ): `assetsDir/eye-tower.mp3`, its first 20 s
  (the eye's whole life), faded and normalised to -18 LUFS — film music, never committed, silent without it; it fades out in 0.8 s when the
  eye goes early. A re-press, **Escape** (taken from the app below by the eye's own tap, released by the eye's own tick once it is gone — 2026-11-26), or `/stop` **fade it out** over 0.9 s (2026-11-27: *"if I escape, it just fades out … in terms of opacity"*); stop-all still takes it at once. `/test/eye`, `/test/eye/stop`, `/effect/eye`.
  - **2026-11-27, after a recording:** the spot is **21%** of the screen wide (was 14%, *"1.5x bigger"*); the
    slit **stays inside the almond** — its height is the almond's at the slit's outer edge (`1 − 4u²`, the
    arcs are quadratics) less twice its vertical offset, × 0.92, and an almond `CAShapeLayer` masks it on
    top (it had been 1.05 × the almond's height and stuck out above and below whenever it looked aside);
    and the eye is drawn **over** the beam (the cone starts at the eye's centre and washed the slit's lower
    half see-through). Searching on its own the light stays on the strip; it only goes higher to follow a
    moving pointer.
  - **The eye burns.** When `assetsDir/eye-fire.png` + `.json` are there it is a **living clip**: Victor's
    pick from an image search, makeagif's "The Eye of Sauron (Free Stock Footage)" (320×180, 151 frames, 15 fps,
    on black, licence not ours — never committed; `eye-fire-source.gif` beside it), cropped to the eye at
    the frame's **whole height** (cut at y 160 to dodge the watermark, the flames' foot ended on a straight
    line — *"pare tăiată inferior"*; the watermark is now covered by the eye's other side, mirrored, and
    the top and bottom 12 px fade out), glow-keyed (its own black slit kept **opaque**, found by a flood fill from the middle so
    the black around the eye still keys out) and packed into a 12-column sheet by `tools/make-eye-fire.py`,
    played as a discrete `contentsRect` loop at a random phase — **forward then back** (0…150, 149…1), so
    the loop never jumps from the last frame to the first (*"du-te, vino … să nu se vadă nicio întrerupere"*). Its body is laid **1.4** × the almond wide
    (1.15 until the evening of 2026-11-27 — *"stretch it a bit towards the left-right 'insertion' points
    into the tower"*) and 1.9 × tall, then all of it × 0.8 (1.12 × 1.52, *"un pic mai mic să încapă
    între marginile turnului"*), then × 1.1 in his drawing's horns (**1.232 × 1.672**). With the clip, **no drawn flames fly off the rim** any more (*"renunță la
    focul de deasupra ochiului"*): the clip burns on its own; the drawn-eye fallback keeps them.
  - **Victor's tower drawing**: since the end of that evening **Elliott Wells' shaded Barad-dûr** off a
    Pinterest pin Victor sent (973 × 2655, grey on light paper, no eye drawn) — preset `wells` of
    `tools/make-eye-tower-drawing.py`: paper level from the top rows (a blur read the wide shaded tower as
    paper), **tone-mapped** rather than thresholded (its greys from near-black to a warm stone; through the
    ink threshold it went solid black), the mask pulled in 3 px (the paper left on the outline glowed as a
    light rim), cut where the rocks begin (62%), the eye in the upper bowl. Before it, the same evening
    (preset `ink-photo`, files kept as `eye-tower-drawing.ink-photo.*`, *"use this tower draw"*): a fan's signed ink drawing of
    Barad-dûr, licence unknown, so an `assetsDir` drop-in — `eye-tower-drawing.png` + `.json`, made by
    `tools/make-eye-tower-drawing.py` out of the photo (kept beside them as `eye-tower-drawing-source.png`):
    ink found by an adaptive threshold (the paper runs grey to white), the drawn eye between the horns
    **erased** first, inside a polygon that follows the horns' inner edges (it touches the horns and
    closed the bowl, which the flood then filled black; an ellipse left its flecks stuck to the horns), the
    outside flooded from the borders, only the piece holding the tower's body kept, painted **as drawn,
    only dark** (ink near-black, paper a dim warm stone), cut at 80% of its height (the rocks and the
    signature go), ×3 for the Retina. The `.json` carries where the eye goes and how wide — the gap between
    the horns at the eye's height — so `EyeTower.tower` (a `TowerArt`) gives the layout either drawing's
    numbers; without the drop-in the bundled Wikimedia tower and its constants stand.
  - **The clip's slit IS the pupil** (same evening: *"when the eye has to move, stretch it slightly
    towards that direction, so that the black centre moves gently towards where the gaze points"*). No
    pupil is drawn over the clip any more (earlier that day the slit was painted over with fire and a
    drawn pupil moved on top). Instead the fire is **warped**: each axis maps `u → u + s·sin(πu)`, so
    the tips stay at the horns and the middle — the slit — slides by `s`, at most **11%** of the body
    sideways and 4% down (`EyeTower.gazeShift`, from where the light is). The warp is separable, so the
    body is a 12 × 6 grid of tiles, each playing its cut of every frame in step (one `timeOffset`), and a
    gaze only moves the tiles' edges. Tiles must **not** overlap: the first cut overlapped them by 0.4%
    against hairlines and the see-through halo, drawn twice there, showed a red grid; neighbours share
    each edge coordinate exactly (computed once) and draw with edge antialiasing OFF — antialiased, each
    tile half-covered the shared pixels and the seams showed dark — so the grid has neither gap nor double. The drawn-eye fallback keeps its moving pupil.
    Without it the drawn almond stays. Either way 18–26 little emitters round the rim (`rimEmitters`, the
    almond's outward normals) throw upright flame tongues (`flameSprite`) that rise as they go, yellow to
    red, plus sparks — sparse over the clip, which burns on its own.
  - **💥 A click on the tower brings it down** (*"as at the end of the movie … under its own weight … the
    tower bends a bit to the right, and then the whole thing collapses in a big explosion of dust and
    fire. That only happens if I click the tower"*). The eye's tap also takes a left click inside
    `towerHitRect` (the masonry's middle half plus the eye) and its release; any other click is his. The
    fall is built fresh under its own key `eye-collapse` (6.8 s) so the standing eye's 20 s timer cannot
    take it along: the light dies in 0.5 s, the eye flares and shuts (0.9 s), the tower shudders harder and
    harder, leans 10° right from 0.55 s and at 1.75 s comes apart into masonry — 6 × 16 blocks, every
    other row offset, only blocks with stone in them (`alphaCoverage`, RGBA: an alpha-only bitmap with a
    colour space is silently nil, and the first cut fell as nothing) — that fall under gravity, foot first,
    drifting right and tumbling; at 2.0 s fire, embers, a flash and a dust cloud burst from its foot, sized
    to the screen's height (sized to the tower they swallowed the whole screen), with `03_explosion.mp3`
    from the tablet's sounds. The rest fades over the last 1.6 s. `/test/eye/collapse`, `/effect/eye/collapse`.
- **🔥 Grilled** (⌘⌃8 → `grilled` / `grilled/stop`, `showGrilled`,
  2026-11-19, Victor's Gemini clip): two men in suits are grilled over a red barbecue — flames,
  a storm of question marks, a golden "?" burst, then smoke while they straighten their ties.
  The clip's first second (a cartoon grill on WHITE fading to black) is cut: from 1.0 s on it is
  black. Fable's luminance key alone would have made the navy suits see-through, so
  `tools/make-grilled.py` keys **alpha = max(BirefNet matte, glow key on the brightest channel)**
  (0.03 → 0.60, γ 0.85, Fable's curve) with the source as premultiplied colour: the men and the
  grill stay solid, fire, sparks, question marks and smoke glow translucently over the desktop,
  and over black it is the source pixel for pixel. HEVC with alpha, sound inside, -14 LUFS, in
  `assetsDir/grilled.mov`. Same player as Fable (`playAlphaClip`, shared since this effect):
  fills the display, 0.3 s fade in, 0.6 s out (sound ramped with it), life = the clip's length;
  a re-press, `/stop` or stop-all end it and pause its player. Without the video: a log line.
  `/test/grilled`, `/test/grilled/stop`, `/effect/grilled`.
- **⚡ Unlimited power** (⌘⌃6 → `power` / `power/stop`, `showPower`,
  2026-11-20, Victor's Gemini clip; *"two hands rising from the bottom of the screen … then a bunch
  of blue lightnings going all over the screen, filling it up — to represent the power"*). Two old
  hands in dark robe sleeves rise from the bottom edge (0–1.3 s), sparks crawl between their
  fingers, then from ~2.4 s blue lightning shoots from the fingertips until it fills the frame.
  **The hands go first** (Victor: *"the hands fade out right before the lightning disappears,
  while lightning is still coming out"*): from 8.2 to 9.2 s they dissolve inside their matte while
  the storm keeps raging, their place filled with the storm's own glow blurred in from around them
  (the clip has nothing behind them); then the player's 0.8 s fade-out takes the lightning. A first
  cut played the opening backwards so the hands sank out of the screen; this one replaced it the
  same evening. The storm is NOT faded inside the file: at low alpha the HEVC encoder lost the
  colour and the lightning went grey, so the fade is the layer's opacity. Keyed by `tools/make-power.py` exactly like
  Grilled — alpha = max(BirefNet matte of the hands, glow key on the brightest channel), colour
  premultiplied — so the hands and sleeves stay solid and the lightning lights the desktop. HEVC with
  alpha, sound inside, -14 LUFS, `assetsDir/power.mov`, played by `playAlphaClip` (fills the display,
  0.2 s fade in, 0.8 s out). A re-press, `/stop` or stop-all end it. Without the video: a log line.
  `/test/power`, `/test/power/stop`, `/effect/power`.
- **🤖 Terminator** (tile 55b `55b_terminator.mp3`, folded under #55 Star Wars → `terminator` /
  `terminator/stop`, `Terminator` + `showTerminator`, 2026-12-09, Victor: *"să apară pe ecran lent
  … spre finalul temei"*; the 🤖 cyborg sting held 55b until then). The clip is the first 30 s of
  Brad Fiedel's *Main Title (Terminator 2 Theme)*, remastered 2017: nine seconds of anvil beats,
  then the melody. The picture is the film's opening shot, the T-800's chrome skull in the
  flames, **started late so it ends with the clip** (8.5 s in, which is where the melody
  starts) and **rising out of nothing on an ease-in** over the whole screen (aspect-fill, the
  sides cropped), fully there 8 s before the end for the red eyes, then fading with the clip's
  own 1.7 s fade-out. Silent, muted: the theme plays down the routed path. Self-terminating
  on the clip's length read off the file (30 s if it cannot be read); a re-press,
  `/sound/stopped` (`onStop`) or stop-all take it off sooner. Without
  `assetsDir/terminator.mp4` the tile is the theme alone, plus a log line.
  `tools/make-terminator.py` builds it out of the YouTube upload (9VBv4LL8rR8) by inpainting the
  opening credits away. `/test/terminator`, `/test/terminator/stop`, `/effect/terminator`.
- **🦗 Cricket and moon** (tile #12 `12_cricket.mp3` → `cricket-moon` / `cricket-moon/stop`,
  `CricketMoon` + `showCricketMoon`, 2026-11-04, Victor's Gemini clip, *"only the cricket and
  the moon plus stars, on a transparent background, in the bottom-left corner"*): the silence
  after a joke, with a witness. A cricket under a crescent moon and stars stands **flush in the
  bottom-left corner**, 45 % of the screen's height (never over 60 % of its width), blinking at
  the room, for **the clip's length read off the file** (the video's 9.46 s only if the clip
  cannot be read; a longer clip holds the last frame). 0.25 s fade in, 0.35 s out. Silent here,
  no audio track in the file: the clip plays down the routed path, this is a press-path visual
  (the wolf's way). It schedules its own end; `/sound/stopped` (`onStop`), a re-press, stop-all
  and a suspend (through stop-all) take it off sooner, and a suspended press draws nothing.
  Same player as the 🔥 phoenix: **HEVC with alpha, colour premultiplied**, an `AVPlayerLayer`
  on the zoom stage (227 frames as images would be most of a gigabyte; this is under 2 MB).
  Without `assetsDir/cricket-moon.mov` the tile is what it was: a noise, plus a log line.
  **On a black brush stroke** (2026-11-05, Victor picked the picture and marked the moon's and
  the cricket's spots on it; fully opaque, transparent around it): `assetsDir/cricket-brush.png`,
  a layer under the video, fading with it. With the stroke, the stroke is what is sized: 55 % of
  the screen's height, never over 70 % of its width, in the corner, with the film inside it at
  about 36 % of the height. `tools/make-cricket-brush.py` takes the white out and searches the
  place nearest his marks where every lit pixel stands on solid paint; the rectangle it prints
  is `CricketMoon.videoInBackdrop`. Without the PNG he stands alone in the corner at 45 %.
  `/test/cricket-moon`, `/test/cricket-moon/stop`, `/effect/cricket-moon`.
  `tools/make-cricket-moon.py` builds it, and what it had to work around is the film:
  - **The landscape is cut in time, not keyed.** The hill and the blue sky exist for the first
    half second and fade to pure black by frame 12. The hill runs under the feet, so the first
    12 frames are dropped and the run starts with the scene already gone. That also leaves
    227 frames against a 9.41 s clip.
  - **Over black the picture already is the premultiplied foreground**, so only alpha is
    computed: solid from a low threshold inward, and in the outer 4 px the pixel over the
    brightest pixel near it, the real coverage of a bright shape over black. A plain luminance
    ramp left the moon a dark line on white; a dark shape has no plateau to be a share of, so
    the wing's top edge gets a ramp instead, or it came out serrated.
  - **The open eyes are black on black**, so no key can see them, and a matte took them for
    sky. They are two discs drawn into the alpha, measured on the first frames while the sky
    was still blue behind them, following the white highlight as the head tilts.
  - **The stars are held for the whole run.** The film only has them under the blue sky and
    in its last 0.8 s, which would have shown them for a moment before the sound ended. They
    are read off the last frames, put behind the cricket in every frame, and tinted the moon's
    colour, since white stars vanish on a white slide (faint there even so).
  - **The antennae are lifted** by up to 1.8×: the film's darkest lit thing, nearly gone on a
    dark desktop otherwise.
- **🌍 Universal minions** (tile #14 `14_universal.mp3` → `universal-minions`,
  `showUniversalMinions`): the tile's own clip is the Universal fanfare WITHOUT
  the animated logo — the animation arrives as a **matted frame sequence**
  (`~/.victor-effects/assets/universal-minions/f_001..169.png`, BirefNet alpha
  matte of **the minions row alone** — a 784×210 strip cut from the 1080p
  intro at 23.976 fps, trimmed flush under the feet, half the side margins
  kept, and the last 4 frames blanked (the source fades to pure black and
  BirefNet mattes a black frame as ~98% opaque — a dark slab flashed at the end); the old 720p 16:9 set is kept beside it as
  `universal-minions-720p/`) the Mac plays itself, pinned **flush to the
  bottom-left corner at ~67% of the screen's width** (the old 50% × 1.2 × 1.2 for the minions, × 784/840 for the trim) for the sequence's ~7.05 s.
  The frame count — hence the length — is **read from disk**, so a re-matte
  is an asset swap, not a code change. The cue sits
  **24.0 s INTO the combined clip** (where frame 1 was taken, by audio
  cross-correlation of the 1080p clip against the combined track) (`universal-minions.mp3` in `assetsDir` —
  the tile's fanfare followed by the clip's own tail, which the tablet's copy
  does not contain), so like the radar the effect **owns the
  audio**: `playTabletSound("universal-minions.mp3")` plays the whole clip and
  stamps the visual's clock in the same call. The frames decode on a
  background queue during the 24 s lead-in and install as a discrete
  `contents` keyframe animation **exactly on the cue** (identity-guarded, so a
  re-press mid-decode discards the result; a late install catches up
  mid-sequence). The layer carries only a 0.15 s entrance fade — the matte's
  own tail frames already contain the dissolve. Bluetooth compensation shifts
  the whole timeline along with the audio. Missing frames degrade to audio-only;
  a missing clip returns 0 → 404 → the tablet falls back to its own copy.
  **Trigger:** driven from the **routed `/sound/play/14_universal.mp3`** path
  (`onSoundPlay` special-cases it → `showUniversalMinions(playSound:true)`),
  so the press plays the combined clip AND the animation with no double audio;
  `14_universal.mp3` is therefore intentionally **absent from
  `SoundEffectMap`** (the press path would otherwise double-trigger it).
  **The layer's model opacity is 0**, so the entrance fade is `.both` and
  kept on the layer — removed on completion it dropped the minions back to
  invisible after 0.15 s (they "flashed"). `/test/universal-minions/preview`
  (= `/effect/universal-minions/preview`) starts the clip **1 s before the
  cue** (`skip:` shifts audio and visual clock together) for checking the
  animation without the 24 s fanfare.
  `/test/universal-minions` and `/effect/universal-minions` both fire it
  **with sound** — a soundless run would just sit there
  for 24 s and then show a silent cartoon.
- **🛰️ Sonar** (sfx #23 `23_radar.mp3` → `sonar`, `showSonar`): a full-screen
  black wash fades in (0→45% over 1s; darker **70% disc** inside the radar
  circle), then a phosphor-green radar **drawn entirely as CALayers** (no gif):
  muted-grey concentric rings + radial spokes; a **conic-gradient sweep arc**
  (bright +x leading edge, fading 100%→0% behind it, masked to the circle) that
  rotates **clockwise**. The sweep carries **ultrasound-style "reception noise"**
  (flickering green/black speckle frames generated in `makeSonarNoiseFrames`,
  masked to the wedge), and a fainter copy of the same noise covers the circle
  interior (background static; outside the circle is just the dark wash). A
  **💩 blip** (3× emoji, green glow) sits at the front's detection angle, hidden
  until found. It is drawn **over the sweep**, not under it — the green front and
  its reception noise used to wash across the find at the exact instant the find
  happens, which is the one moment it must be unmistakable; the wedge passing
  *behind* it now reads as the thing that revealed it. Each detection also
  **zooms it in**: it lands at **2×** and settles to its own size over **1 s**,
  cubic-ease-out so the motion is spent in the first third (it arrives, it
  doesn't creep). The zoom is sampled on the **same keyframe grid and the same
  `detT[di]`** as the opacity flash, so it starts on the exact frame the 💩
  becomes visible; between detections the scale is parked back at 2× ready for
  the next one, and that 1×→2× reset is placed **after** the fade has fully
  finished (`coverT + fadeT`) so it always happens at zero opacity and can never
  be seen. Each find is also **named by a comic speech bubble** (white, black
  heavy text, green glow), one word per detection, escalating: **"Code Smell"**,
  **"Crap"**, **"Slop"**. Its tail points down-left at the 💩's upper-right edge
  and it pops out of that tip (0.4× → overshoot → 1× over 0.25 s) **0.12 s after**
  the find, so the 💩's own zoom lands first; its opacity follows only its own
  detection's lit + fade window, on the same keyframe grid, so it leaves with the
  💩. The rotation is **keyframed** (not constant): ~0.5s beep-free
  lead-in, then the front sweeps over the 💩 on **three radar beeps** in the clip
  (clip times 0.104/2.211/3.879s; one full turn between detections). The Mac
  **owns the audio** here — `showSonar(playSound:true)` plays `23_radar.mp3`
  delayed (`soundStartRel` + 0.1s) so the beeps land on the three detections; the
  effect ends (fading out **while still rotating**) the moment the 3rd detection's
  1s fade finishes, so the front never sweeps the 💩 a 4th time unshown. Pure
  formatting/timing is derived up-front from `beepClip`/`detT`/`animEnd`.
  **Trigger:** the effect is driven from the **routed `/sound/play/23_radar.mp3`**
  path (`onSoundPlay` special-cases it → `showSonar(playSound:true)` instead of
  `playTabletSound`), so when the tablet routes its soundboard audio to the Mac,
  the radar press plays the synced SFX **and** the visual with no double audio and
  **no tablet change**. `23_radar.mp3` is therefore intentionally **absent from
  `SoundEffectMap`** (the press path would otherwise double-trigger it). `/test/sonar`
  and `/effect/sonar` call `showSonar` directly for headless testing.
- **💸 Money** (tile #53, repurposed from rain): the Android tile #53 now shows
  a plain **💸 emoji on white** but keeps its asset id `53_rain.mp3` (so the
  routing protocol/manifest are unchanged). `onSoundPlay` **special-cases
  `53_rain.mp3`** (like the radar): it fires `showMoneyRise()` and plays the
  **#57 checkmark "ching"** — since 2026-11-09 **its own copy, `money_ching.mp3`**
  (byte-identical to `57_checkmark.mp3`, so a ＋ on one never reaches the other) — instead of the original rain,
  returning the checkmark's duration. `showMoneyRise` swarms ~16 money emojis
  (`💸💵💰🤑`) **up from the bottom edge to off the top**, swaying + tumbling
  while fading out — **one round per press ("ching")**. It is a fire-and-forget,
  **non-tracked** burst (each emoji layer self-removes), so pressing the tile
  repeatedly **stacks overlapping rounds**. **Paced since 2026-11-20**
  (`MoneyPacer`): two chings are never closer than **0.25 s**; a quicker press
  waits for the next slot (sound AND its round of dollars, struck together), and
  a press that would wait more than 0.5 s is dropped, so hammering the tile is an
  even ching-ching-ching with no tail after the hand stops. The ching plays from a
  **pool of pre-built players** struck with `play(atTime:)` (a fresh
  `AVAudioPlayer` per tap decoded the mp3 on the main thread and started with
  uneven latency), and each strike **ducks the copies still ringing to 40%**:
  stacked at full level they peaked at +2.9 dBFS and clipped. The emoji are cached
  pictures, not `CATextLayer`s typeset 16 at a time. `53_rain.mp3` is intentionally
  **absent from `SoundEffectMap`** so a press = a single ching + single round (no
  double-trigger). `/test/money` and `/effect/money` call `showMoneyRise` directly.
  **Click the money (since 2026-12-11, `MoneyBurst`):** while a round can still be
  on screen (4.1 s after the last `showMoneyRise`, `MoneyBurst.window`), a left
  click anywhere on the overlay screen throws ~9 smaller bills out of the click
  point, fanned mostly upward, which then rise and fade (1.6–2.3 s, self-removing).
  The click is **observed, never taken** — `EffectsHotkeyTap` hands the point over
  and passes the event on, so it still lands where he aimed; a click on another
  screen does nothing, and stop-all closes the window. No sound of its own.
- **🎉 Party popper** (tile #88 `88_confetti.mp3` → `party-popper`, `PartyPopper`,
  since 2026-12-10; #88's *All You Need Is Love* moved to #16 with the 🪄 magic wand
  folded under it, so the popper sits right next to #89's fireworks): a 🎉 at the
  **left or right edge** kicks back and throws ~70–120 paper pieces into the room.
  **Every press is a different shot** (`Shot.random`): the edge, the height on it
  (bottom corner aimed steeply in, lower third aimed up across, middle aimed almost
  flat), the elevation, a tight jet or (1 in 4) a wide fan, the reach. The pieces
  have **air drag**: they leave fast, stall, then drift down at a slow terminal speed
  with sway and a tumble (squashed edge-on and back) — paper, where the older
  `/effect/confetti` falls like gravel. Climb is capped under the top edge, so no
  piece leaves the screen upward and fades mid-air. The tile is **`restartable`**
  and the shot is **non-tracked** (one container per shot, removed when its last
  piece lands, ≤ 8 s), so hammering the tile stacks shots and nothing can stop
  them. **Paced since 2026-12-10** (`PopperPacer`, `MoneyPacer`'s shape): driven
  from the routed `/sound/play` path, not the press, so taps **queue** and go off at
  least **0.09 s** apart plus **0–0.054 s** of random jitter (30 % of the first
  day's 0.3 s + 0–0.18 s, 2026-12-11: a fast hand wants a fast volley), each pop (the CC0
  party popper, a copy of `Resources/confetti.mp3`, layered so one never cuts the
  last) struck together with its shot; an idle popper fires at once, and a tap
  past **6** queued shots is dropped. The 🎉 cone stands wholly on screen and the
  reach was widened ×1.2 the same day. One `CATransaction` per shot with staggered
  `beginTime`s, no `asyncAfter` per piece. `/effect/party-popper` fires one, unpaced.
  **A crowd under it** (`PopperCheer`, 2026-12-10, Victor: the pop alone was "too
  violent"): one looping bed of cheering and clapping (`Resources/popper_cheer.wav`,
  CC0, flattened into a seamless 4.7 s WAV loop — an mp3 would click at every loop)
  swells in gently over 2.6 s (two legs: a quarter of the level, then the rest) at
  level 0.3 with the first shot, every shot pushes its end to when that
  shot's last piece lands, and it fades out over 1.8 s to end with the last piece;
  a shot during the fade swells it back up. However many presses, one crowd. The
  pop itself is ~6 dB down (`SoundManager.fileGain`). 🛑 stop-all fades the crowd
  too, and it counts as running for the 🛑 icon.
- **🔫 Counter-Strike** (sfx #73 `73_counter_strike.mp3` → `counter-strike`,
  `showCounterStrike`): the two CT operators (a transparent PNG,
  `Resources/counter-strike.png`, **pre-trimmed to its opaque content** so there is
  no transparent margin lifting them off the edge) stand in the **bottom-left
  quarter** of the retina — fitted aspect-preserved inside half-width × half-height,
  anchored at the bottom-left corner, **glued to the bottom screen edge** — snapping
  up into place over 0.18 s. Since 2026-11-02 it comes up **0.5 s before "Go, go,
  go!" is heard** (`counterStrikeLeadIn`: `EffectsEngine.playSound` passes it as the
  routed clip's `lead`, the wazzup's mechanism, and the caption waits for it too) and
  **stays 2 s after the clip ends** (`counterStrikeLinger`): lead-in + clip
  (**duration read from the mp3** via `AVURLAsset`, ~1.36 s, falling back to that
  measured value) + linger, fading out over its last 0.3 s. Driven from the **press path** (`SoundEffectMap`),
  so the routed `/sound/play/73_counter_strike.mp3` supplies the audio and the
  visual never double-triggers. `/test/counter-strike` and `/effect/counter-strike`
  fire it silently.
- **👅 Wazzup** (sfx #69 `69_scream_ghost.mp3` → `wazzup`, `showWazzup`,
  geometry in `WazzupCorner`): tile 69 is the Scary Movie "wazzuuup" bit, so the
  overlay is the mask that says it — the **tongue-out Ghostface**, cut out of a
  stock four-mask sheet and **mirrored horizontally** so it leans *into* the
  desktop, standing flush in the **bottom-left corner**. The box it is fitted
  into is **a fifth of the screen's area**, i.e. √0.2 ≈ 0.447 of each side
  (`boxSideFraction`) — *area*, not side: 20 % per side is a sticker nobody reads
  from the back of a room. Aspect-fit inside that box, so the portrait cut-out
  binds on **height** and the slack is spent away from the corner —
  **measured 383 × 497 pt on the 1728 × 1117 retina**, flush to both edges (the
  whole box would be 773 × 500), i.e. about a tenth of the screen actually
  inked. Deliberately a **still** — no entrance, no drift;
  the clip is the joke and anything moving down there pulls the room's eyes off
  the slide the clip just interrupted. It lives exactly as long as the track
  (**duration read from the mp3** via `AVURLAsset`, 5.56 s, falling back to that
  measured value) and fades over its last 0.35 s so it leaves *with* the sound
  instead of blinking out. Driven from the **press path** (`SoundEffectMap`), so
  the routed `/sound/play/69_scream_ghost.mp3` supplies the audio and the visual
  never double-triggers; nothing loops, so there is no `onStop` entry and
  `trackEffect` is the guaranteed exit. **The artwork is not in this repo**: like
  `brother_full.gif` and `scared_cat.gif` it is an `assetsDir` file
  (`wazzup.png`), and when it is missing the effect logs one line
  (`showWazzup: no wazzup.png in …`) and does nothing — the clip still plays.
  `/effect/wazzup` fires it silently.
- **❄️ Snow** (tile #46 `46_michael_buble.mp3` → `snow` / `snow/stop`, `showSnow`):
  **tile #46 IS the Christmas tile** — Michael Bublé's *"It's Beginning to Look a Lot
  Like Christmas"*, snow already falling in its artwork — so pressing it now snows on
  the desktop for the length of the clip (~10.5 s, read off the mp3 via `AVURLAsset`).
  The flakes are **drawn, not emoji** (`snowflakePath`: six spokes, two branch pairs
  each — the least detail that still reads as a snowflake and not an asterisk), an
  **ice-blue stroke with a deeper blue glow** (`snowflakeColor` / `snowflakeHaloColor`,
  2026-09-23). It was white-on-white-glow until then, which disappeared over a white
  slide — most of what is ever on screen. Since 2026-10-14 every flake shows **one
  shared picture** of flake + halo (`snowflakeSprite`, drawn once at the 60 pt
  radius and scaled down) instead of being a `CAShapeLayer` with a `shadow` — see
  **Glow without a shadow** below. **One number — depth
  0…1 — drives size, fall speed, brightness and sway width together**, so a flake can
  never read as a contradiction (big but distant, tiny but racing); near flakes are
  **60 px**, bright and cross in ~3.5 s, far ones **15 px**, faint and take ~6.5 s —
  three times the size they started at (×2, then ×1.5 on 2026-09-23), because at 5–20 px they read as specks on a
  projected screen from the back of a room, which is the only place this is ever
  watched from, and correspondingly faster, because a flake that big drifting at the
  old speed reads as floating rather than falling. Each falls
  along a keyframed sine sway plus a net sideways drift, tumbling slowly (only
  `transform.rotation.z` is animated — the size is baked into the path, so nothing
  fights over `transform`), then **lands on the bottom edge and melts** over 1.4 s:
  the descent is the first `landed` fraction of the timeline and the repeated final
  point is the hold. **Every flake enters through the top edge** — none is ever
  dropped in mid-screen, which reads as flakes materialising out of nowhere rather
  than as snow falling. So the opening cascade is stacked *above* the screen instead:
  `snowSeedCount` = 26 flakes released at staggered heights over the top edge (at most
  **0.55** screens up, not 0.9 — a slow flake starting a whole screen higher spends
  four seconds merely arriving), at the same constant fall speed (starting higher
  means entering *later*, never falling faster), which fills the sky within ~2 s while
  each flake still makes the whole journey down. Then 16 flakes/s **for the whole
  clip** — new flakes keep entering the top edge until its last moment (Victor,
  2026-09-09: *"să tot cadă fulgi noi, să nu se oprească din cădere"*).

  That reverses a trade this code made twice before, and the history is the point.
  Emission used to stop a fixed interval before the end — a **derived** constant,
  `snowFallSecondsFar` × ⅔ = 6.5 × ⅔ ≈ **4.3 s**, exactly how long
  the slowest flake needs to reach the lower third of the screen — to keep the
  guarantee that *no flake is ever melted before it has fallen two thirds of the way
  down*, on the grounds that a flake dissolving in mid-air reads as a rendering glitch.
  (Before that it was a flat 1.5 s, which only stopped a flake entering *as* everything
  melted.) The guarantee was real, but its price was the last 4 s of a 10.5 s song: no
  flake entering at the top, the sky visibly emptying downward, **one wave of snow
  instead of snowfall** — and that is the failure the room actually sees. The stragglers
  now go out with the container fade (`snowFadeSeconds`, 1 s) wherever they happen to
  be, which reads as the effect ending rather than as a flake dissolving. Both
  constants are gone.
  **The snowfall lasts exactly as long as the song**: the melt starts on the clip's
  last moment (an identity-guarded self-stop at `sfxDuration`, which is also the
  lifecycle rule's authoritative teardown) and the desktop is clear a second later.
  The tablet's `/sound/stopped` → `snow/stop` melts it early through the same 1 s
  fade, so stopping the sound stops the snow; pending spawns are cancelled by `clearSnow`,
  which `stopAllActiveEffects` calls explicitly (they live outside `activeEffects`,
  like the spiral hearts'). `/test/snow`, `/test/snow/stop` and `/effect/snow`
  fire it silently.
- **⛈️ Storm** (tile #20 `20_storm.mp3` → `storm` / `storm/stop`, `showStorm`,
  `RainStorm.swift`): **seven fluffy cartoon clouds slide in onto the top edge and
  cartoon raindrops fall out of them for the length of the clip — cheerful, no gloom
  since 2026-11-20** (Victor: *"drop the darkening too, keep it cheerful and draw some
  rain drops cartoon style"*) (18.9 s, read
  off the mp3 via `AVURLAsset`) — rain only, no thunder or lightning since 2026-11-20. Victor's
  ask, 2026-09-19, and it took the one square the board had left: #20 used to be the
  `N/A` row holding #19's second trombone take (`docs/sound-routing.md`).

  **The clouds are fluffy cartoon puffs, drawn** (Victor, 2026-11-20: *"make the clouds
  fluffy… fun and joyful, not dark and evil"*). Each is a seeded pile of round puffs
  (`RainStorm.lobes`): a dome along the top, a fat middle, one on each flank and a **front
  row of unequal bumps along the base** — the band is seen from below, so its underside is
  the cloud, and a scalloped underside is what reads as fluffy. Painted in two groups, the
  mass and then the front row, each as its silhouette in pale sky-blue with every puff
  again in white over it, a little smaller, nudged up and blurred (`lightScale`,
  `lightLift`, `lightBlurFraction`): what the white leaves is a soft blue crescent under
  each bump, and the front row's crescents are what separate its bumps from the mass. No
  outline anywhere. `testTheCloudsAreBrightWhiteAndPastelNotGrey` holds the brightness
  and leaves `storm-clouds.png` (the band and its drops over a dark editor and a white slide) in `$TMPDIR`.

  From 2026-09-19 to 2026-11-20 the clouds were **photographs** — two public-domain
  cumulus skies keyed off the sky colour, graded down to storm-grey to sit under the gloom.
  They looked real and they looked menacing, which on a soundboard in a training room is
  the wrong mood; they and their `CREDITS.md` are in git history (`Resources/clouds/`).

  **The band is a ceiling, not seven blobs in a row.** Each cloud is 34 % of the screen
  wide and they rest every 16 % of it, so consecutive ones overlap by half their width and
  the outermost two hang off the screen edges — a cloud that stops neatly inside the frame
  reads as a sticker, one cut by the edge reads as sky that continues past it. Every cloud
  also **overhangs the top edge** (`cloudOverhang`, 20–34 % of its own height) and sits at
  its own depth (`cloudDip`), so the band's base is ragged rather than ruled. A test walks
  the spans and fails on any gap: a hole in the ceiling is a strip of bright desktop with
  rain falling in front of it and nothing above it. A second one holds the band's depth
  between 12 % and 28 % of the screen.

  **Seven, not four** (Victor, 2026-09-19: *"be more, smaller, and a bit higher"*). The
  first cut was four clouds at 44 % each, and it was wrong twice: a ceiling a third of the
  way down the desktop ate the demo underneath it, and at that size one drawn cloud's
  seven lobes read as individual bubbles rather than as billows. More clouds also buy more
  *edges* along the band's base, which is where an overcast sky actually looks ragged. The
  band's depth is now a test — between 12 % and 28 % of the screen — because every later
  change to a cloud's width or aspect moves it, and it moved back down to 29 % the moment
  the photographs arrived with a taller sprite.

  **The entrance uses three edges, not two** (Victor, 2026-09-19: *"norii sa vina si de sus
  si din laterale"*). Seven clouds all sliding in horizontally read as a curtain being
  drawn; the ceiling has to close from the sides **and** from above. The outer four come in
  over the left and right edges, the inner three **drop straight down out of the top** —
  which is also their shorter journey, since from a side they would have had to cross most
  of the screen to reach the middle. `cloudEntries` interleaves them so a falling cloud
  always has a sliding one beside it, and a test holds that: three in a row dropping
  together is a different wrong thing from a curtain, but it is still one thing happening
  several times. Each starts *fully* outside on its own edge (trailing edge exactly on it,
  not a corner still poking in), and each travels in **one axis only** — a cloud arriving
  diagonally would be the only thing on screen moving in two directions at once, which is
  the sort of thing a refactor of the start frames introduces silently, so it too is a
  test. The animation is 2.3 s on `position.x` or `position.y` with a `.backwards` fill — the same convention the wazzup mask and the claude-peek slide use,
  because CALayer does not animate `frame` cleanly, and `.backwards` is what parks a
  delayed cloud off-screen instead of showing it at its destination until its turn. The
  delays interleave the two sides (0 / 0.08 / 0.14 / 0.22 / 0.34 / 0.46 / 0.52 s): clouds
  arriving together read as one image cut in half.

  **And then they never quite settle.** A cloud that parks is a picture; a cloud that keeps
  breathing is weather. Once its slide lands, each one drifts for the rest of the clip — a
  sideways sway of 1.3–2.4 % of the screen width with a little rise and fall under it,
  `autoreverses`, forever. It is **additive, on `position` rather than `position.x`, and
  begins only after the slide has finished**: the two would otherwise both be driving the
  same property, and an additive delta on top of a resting model value is the one form that
  cannot fight the animation that put the cloud there. Every cloud has its own period
  (6.7–12.1 s) and no pair is a small multiple of another — seven clouds breathing in step
  is one object wobbling, which is more obviously artificial than not moving at all — and
  neighbours sway in *opposite* directions, so their overlap churns instead of opening and
  closing as one seam. All three properties are tests.

  **No gloom** (since 2026-11-20). Until then a black layer ramped to 0.45 over 2.4 s,
  over before the first thunder roll. With it gone, the clouds and drops have to read on
  a white slide AND a dark editor by themselves: each cloud bakes in a faint blue-grey
  shadow (`cloudShadow`) that lifts it off white, and each drop has a deeper-blue outline.

  **The drops are cartoon teardrops** (`RainStorm.dropImage`): round at the bottom,
  pointed at the top, sky-blue with a deeper-blue outline and a white glint, drawn once
  and scaled to each drop (15→30 pt wide, the sprite's own 2:3 aspect). They are
  **sparse and slow** — 60/s at 650→1050 pt/s, against the streak rain's 330/s at
  900→2000 — because a drop you can see the shape of is a little character, and 330 of
  them a second would be a blue wall. The rain layer sits **under** the clouds, so every
  drop comes out of one. `storm-clouds.png` in `$TMPDIR` (written by
  `testTheCloudsAreBrightWhiteAndPastelNotGrey`) shows both on a dark and a light half.

  **The rain falls between two POINTS, and that is the whole lesson.** The first cut was a
  `CAEmitterLayer`, which expresses direction as `emissionLongitude` — an angle whose zero
  and whose sign are a *convention* rather than a coordinate. On this layer it came out
  sideways: a dense band of vertical streaks sliding **left** under the cloud base, never
  reaching the floor, which is exactly what it looked like in the room. `RainStorm.Drop`
  now carries a `start` and an `end`, which cannot be misread, cannot flip with a layer's
  geometry, and can be asserted in a test that never opens a window — `testADropActually
  FallsToTheFloor` and `testTheDropLeansLeftAndOnlyALittle` are that bug written down.

  Drops are born **inside the cloud mass**, wholly `dropBirthInset` (0.16 of a cloud's
  width) above the **lowest** cloud base (`rainLineY`), and spent just past the bottom
  edge, so neither end of a drop is ever seen appearing or stopping. Born on the base
  itself (until 2026-11-21) they popped into clear sky under the higher-hanging clouds
  and between the front-row bumps. The drop layer's **model position is its END**: left
  at the start, each drop snapped back under the clouds for the one frame between its
  fall finishing and the completion block removing it — 60 a second, which read as the
  rain "resetting" at the top (Victor, 2026-11-21). One number — `depth` 0…1 —
  carries size, speed and opacity together, the
  same trick the snow uses, so a drop can never read as a contradiction. Each leans **6 %
  of its own fall to the left** (about 3.4°, Victor: *"perhaps slightly diagonally to left
  a bit"*) and the streak is **rotated onto its own path** — a vertical sprite travelling
  at an angle reads as a drop sliding sideways, which was the other half of what the
  emitter got wrong. The entry span reaches past the upwind edge by as much as the lean
  will carry a drop across, or the far side of the screen would be visibly drier.

  330 drops/s are released by one repeating timer at 30 Hz, not by 6 000 pre-scheduled
  work items; the tick rate is fixed and the *count* per tick is what ramps (1.5 s lead-in,
  2.6 s ramp), with the fractional part spent as a probability so a light ramp does not
  round to zero and start the rain abruptly at half strength. The fall is timed **linear**:
  over two thirds of a second the acceleration of real rain is invisible, while an ease of
  any kind is not — it reads as the drop slowing down near the floor. The timer is
  identity-guarded against `activeEffects["storm"]` and invalidated by `clearStorm`, or it
  would keep dropping rain into a detached layer for as long as the app runs.

  **No lightning and no thunder** (since 2026-11-20, Victor: *"fără tunete, doar
  ploaie"*). Until then nine fixed strikes (`RainStorm.strikes`) flashed a white gradient
  on the thunder rolls of the old clip, capped under WCAG 2.3.1's three strokes a second;
  that code and its tests are in git history. The tile stays press-driven, so the desktop
  still rains when the tablet plays the clip through its own speaker and the Mac never
  sees a `/sound/play`.

  Everything hangs in **one container** (rain, then clouds — the drops
  under the clouds so each comes out of one), so the end is a
  single 1.4 s fade of the lot rather than the clouds sliding back out, which would cost
  another 2.3 s after the sound has stopped. The self-stop at the clip's length is the
  lifecycle rule's authoritative teardown and is identity-guarded; `clearStorm` cancels it
  and `stopAllActiveEffects` calls `clearStorm` explicitly, because a pending self-stop
  would otherwise fire into a detached container and clear the `"storm"` key out from
  under whatever the next press put there. `/test/storm`, `/test/storm/stop` and
  `/effect/storm` fire it silently.

  The clip itself is **public domain**: *Rain* (Wikimedia Commons `File:Rain.ogg`,
  recorded 2007-04-04 by Commons user ジダネ), 10.3 s of steady rain looped once with a
  1.5 s crossfade to 18.9 s, normalised to −14.6 LUFS / −1.8 dBTP like the rest of the
  board. It replaced *Rain and thunder* by David Öhlin (2006) on 2026-11-20.

- **💀 Game over → 📺 CRT shutdown** (tile #59 `59_game_over.mp3` → `game-over` /
  `game-over/stop`, `showGameOver` + `showCrtShutdown`/`CrtShutdown.swift`): the
  picture first — **TV white noise** (`TvStatic.swift`) with the GAME OVER art
  centred at 70% of the screen width on top of it, held for **exactly the clip's
  length** (read off `59_game_over.mp3`, ~1.6 s; 2.0 s if the file is missing,
  deliberately short so an absent sound cannot leave a long dead screen). The
  backdrop **used to be a flat 70% black wash**, which only dimmed the desktop
  and said nothing; the tile is a set that has lost its signal, so it now shows
  what such a set shows. The noise is **translucent** (`TvStatic.defaultAlpha`,
  **0.40** — it was 0.55, dropped because the demo underneath has to stay
  followable while the gag plays), **swells in over 1 s**
  (`TvStatic.fadeInDuration`, `.easeInEaseOut` on `opacity`) rather than slamming
  on, so the signal *degrades* into noise instead of the screen cutting to it —
  the grain is already boiling underneath from frame one, what rises is only the
  veil, and it is at full strength well before the tube starts closing — and is
  **animated at 16 fps** — 6 bitmaps rendered ONCE at a **quarter** of the screen's resolution
  (binary black/white, not random greys, which average into a flat wash once
  translucent), cached per screen size, and cycled by a `CAKeyframeAnimation` on
  `contents` with `calculationMode = .discrete`. Nothing is generated while it is
  on screen. `magnificationFilter = .nearest` on the blow-up is what keeps the
  pixels square: interpolated, the grain is grey mush rather than speckle.
  The tablet's `/sound/stopped` → `game-over/stop` is the polite end and is
  **not** the authoritative one (`stopGameOver` clears it one close-length later,
  if it arrives at all) — `trackEffect` is.
  **Then the desktop switches off like an old cathode-ray television.** Two black
  rectangles come in from the top and the bottom edge over **0.7 s** (`.easeIn`),
  leaving the middle transparent while they close, until only a **10 pt white
  line** is left across the screen; it **holds 0.15 s**, then collapses from both
  ends towards the centre over **0.4 s** (`.easeIn`), leaving a white dot that
  flashes out over 0.18 s. 0.2 s of black, then the whole thing **fades away over
  0.45 s** and the desktop is back — **2.08 s** end to end
  (`CrtShutdown.totalDuration`, which is what `trackEffect` is given, so it
  self-terminates like everything else).
  The mechanics are the **iris's, reused**: plain `CALayer`s on `hostLayer`, one
  `CABasicAnimation` per phase on a single `CACurrentMediaTime()` clock via
  `beginTime`, `fillMode`/`isRemovedOnCompletion = false` so a finished phase
  holds its end state while the next runs, and the same gentle opacity fade
  `cancelIris` uses to give the screen back. Only the shape differs: a rectangle
  closing from two edges instead of a circle closing from the corners. Each
  shutter is a **full-screen-sized** black layer parked off-screen that slides
  exactly half a screen, so the two meet on the middle with no seam to align; the
  white line is drawn **on top** of them (not in a gap) and collapses via
  `transform.scale.x` → 0, which pulls both ends in at once.
  **It closes OVER the game-over screen, and changes nothing about it.** The CRT
  container is added to `hostLayer` *after* the game-over container, so it is
  strictly above it, and the game-over layer is **kept alive through the whole
  close** (`trackEffect(duration: clip + CrtShutdown.closeDuration)`,
  `stopGameOver` delayed by the same 0.7 s): the static keeps boiling and the
  picture stays put underneath until the black has met in the middle. Dropping it
  when the shutters started — which is what the first cut of this did — flashed
  the bare desktop through the gap they had not covered yet, the opposite of a set
  switching off. Nothing brightens or is repainted: the only white is the line,
  and that arrives after the black is complete.
  **Arming, and what cancels it.** The close is scheduled from `showGameOver` for
  the deadline at which the clip ends. It cannot check `activeEffects` to see
  whether the run is still alive (its own cleanup is on the same clock), so it
  carries an epoch,
  `_crtArmEpoch`, bumped both by `showGameOver` and by `stopAllActiveEffects`.
  A `/effect/stop-all` during the picture — what a preempting tile press and a
  non-restartable re-tap both send — therefore cancels the pending close, and a
  stop-all *during* the close clears it through the normal `activeEffects` loop.
  `game-over/stop` deliberately does **not** disarm it: that message arrives
  precisely because the sound ended, which is the moment the tube is meant to
  close. Unlike the iris the effect is **inside `activeEffects`** (it is not a
  toggle — nothing needs to survive stop-all), so `GET /state` lists it as
  `crt-shutdown` while it runs. `/test/crt-shutdown` and `/effect/crt-shutdown`
  fire the closing alone.

- **💣 Grenade** (tile #87 `87_grenade.mp3` "Fire in the hole!" → `grenade`, `showGrenade`,
  `GrenadeToss`, 2026-11-12): a pineapple grenade is lobbed in from a **bottom corner**,
  big (2.2×) and shrinking to its resting size as it flies away into the screen, tumbling
  through an arc, bounces twice and comes to rest on its side **where the pointer was at the
  press**, rattles, and blows up there, then cracks the glass around that spot: a warm full-screen flash, a white-hot core, a cluster
  of fire puffs, a shockwave ring, sparks and shrapnel falling back under gravity, smoke that
  rises and thins, and a scorch mark left on the floor. Gone 3.85 s after the press.
  - **Aimed at the pointer, read once at the press** (Victor, same day: "să ajungă grenada unde
    era mouse-ul la începutul efectului") — moving the mouse during the flight changes nothing.
    It is thrown from the bottom corner on the **far side** of the target (bottom-left for the
    right half, bottom-right for the left half), so a pointer near a corner still gets a throw
    across the screen and not a drop. The target is pulled in from the edges by one grenade
    height (and the first bounce from the top), and the arc is lowered for a high target so it
    never leaves through the top edge. A pointer on another display → the middle of the screen.
  - **The clip is the shout only** (1.51 s; the words run 0.22–1.2 s, no blast in it), so the
    timeline is fitted to the voice: in the air while it is said, landing on "hole", the blast
    at **1.45 s**, a quarter of a second after the last word — the warning ends, then the bang.
  - **The boom is Counter-Strike's** (Victor, 2026-11-12: "ideal cel din Counter-Strike"), as
    the shout is: the HE grenade blast of CS 1.6, which is Half-Life's `weapons/explode3|4|5.wav`,
    **one of the three at random per grenade**, as the game does. Valve's, so they live in
    `assetsDir` as `cs-he-explode{3,4,5}.wav` and in the private copyright ledger, never in
    this repo. Found as Git LFS files in an open-source Source mod
    (`Polybagel/open-fortress-legacy`, `sound/hl1/weapons/`): 8-bit 22 kHz, ~28 KB, the
    1998 originals' format. Their attack is the first frame, so no seek; they are ~10 dB louder
    on average than the nuke's tail, so they play at **0.4**. Played through a variable that
    `StopSilencesTheSoundTests` cannot parse, so both stops name `grenadeCSBooms` by hand and
    `GrenadeBoomStopsTests` pins that. **Without the files** (anyone but the maintainer) it falls
    back to the nuke's clip, `03_explosion.mp3`, seeked to its blast (`explosionBlastOnset`).
    Rejected on the way: myinstants' "cs:go grenade" (no energy under 250 Hz — a throw or a
    bounce, not the blast), and CS:Source-named `hegrenade/explode*.wav` from another mod
    (`BSVino/DoubleAction`), whose provenance could not be told from the mod's own sounds.
    Every press is a `playOverlapping`, no Bluetooth start delay: the link is warm, the shout
    just played, and it lands on the fireball's first frame.
  - **Drawn in code, no asset.** The nuke's `explosion.gif` was the obvious reuse and the wrong
    one: it is a mushroom cloud, and reads as tile #3. Every puff is one of four cached soft
    discs drawn at 1×, the sparks are NOT additive (added light vanishes on a white slide),
    and the flight is three keyframe tracks sampled from `GrenadeToss.pose(at:in:)` at 60 fps,
    run by the window server — ~1 ms a frame through `CARenderer`.
  - **The desktop shakes with the blast** — the nuke's photograph trick (`BombShake`,
    `shakeTheWholePicture`), the shot taken at the press while the grenade is still past the
    corner. Degrades to the blast shaking alone without Screen Recording.
  - **Then a quarter of the screen breaks where it fell** (Victor, same day: "ulterior să crape
    o parte din ecran unde a căzut, după ce zguduie un pic ecranul", then "să se spargă mai multe
    fragmente, să sară în toate părțile, cam 25% din ecran să devină negru/stricat"), and
    **on the blast** since the same evening ("geamul ecranului să se spargă sincron cu
    explozia"): `crackAt` = `blastAt`. The fireball goes **between** the two halves of the broken
    glass, in the blast's own transaction: the black hole and its bleed stripes under it (the
    explosion is seen against the hole, the black shows as the fire clears), the shards and
    the cracks over it — the glass is the screen's surface, so it shatters *in front of* the
    fire. All of it first went under the fireball, which hid the shards for the first
    half-second and made the break read as coming after the bang ("nu poți suprapune explozia
    cu geamul care se sparge?"). Both halves are shaken by the same `BombShake` animation as
    the fireball and the photograph, one clock.
    - **25 % counted on the glass**: `holeRadius` bisects the radius of a disc at the impact
      until the part of it INSIDE the screen is `brokenAreaFraction` — so near an edge or a
      corner the hole grows to make up for what the edge cuts off.
    - **160 shards** (`crack`: 20 jittered slices × `shardsPerSlice` 8 — a centre triangle,
      the two middle rings split corner to corner, alternating corners so the cracks never line
      up into a spiral, the outer ring fanned into three from the rim's jag, which is shared edge
      to edge with the hole's outline; 64 until Victor asked for more) burst out of it in
      every direction — away from the impact, a little upward, then down under gravity
      (`shardPosition`), spinning, growing up to 1.7× as they come at the viewer, fading over the
      last 30 % of their 1.5 s. Each is a small **picture**, cut out of the shake's desktop
      photograph with a bright glass edge, so what flies is the screen itself — from its own
      corner of it only (`GrenadeToss.crop`, `CGImage.cropping`, which shares the bytes):
      160 shards off a Retina screenshot in ~17 ms. Pictures and not
      160 masked full-screen layers, because each mask would cost an offscreen pass per frame;
      they are cut off the main thread at the press (smoked glass first, the photograph's cut
      once it is in), so the break itself only adds layers. Zoomed, or with no Screen
      Recording, the shards are smoked glass.
    - Left behind: the **black hole** with a light broken edge, **8 dead-LCD bleed stripes**
      (magenta, cyan, green, white) running from it towards the screen's edge — what says
      "broken screen" rather than "black blob" — and the **cracked glass around it**, radials
      on from the rim to 1.7× its radius with forks and rings, revealed outward in 0.12 s, dark
      on a bright edge so it reads on a white slide and on a dark one.
    - #90's smash (`90_breaking-glass.mp3`, attack on its first frame) at 0.75, under the CS blast. Seeded per
      press, so no two breaks look alike. Holds 2.6 s, fades over 0.6 s; the effect is gone
      4.65 s after the press. ~2 ms a frame through `CARenderer` during the burst, p95 ~3 ms.
  - Press-driven and self-terminating (`trackEffect`); the blast and the crack are scheduled
    behind an identity check on the effect's container, so a stop-all or a re-press cancels
    whatever has not happened yet, and both stops name the boom and the glass.
  - **📝 "slop grenade", pinned in the hole like a dictionary entry** (2026-12-09, Victor: *"în
    gaura care apare se pune acest 'slop grenade', ca o definiție, ca un extract de dicționar, cu
    o umbră mică în spate, ca un post-it"*; `SlopGrenadeNote.swift`, on #87 and 87b). A cream
    post-it with a darker sticky strip, a small shadow down-right and a slight tilt: the term in
    bold serif with *n.*, a hairline, and the **first sentence of the definition on the tablet's
    "Slop Grenade" video** (`victor-mac/videos/slopGrenade.mp4`): *"When you let AI produce the
    work and pass it on without adding any value (including checking it)."* About 1.25 hole radii
    wide (280–520 pt), clamped onto the screen, centred on the blast. Slapped on 0.55 s after the
    blast (1.5× → 1×, a small overshoot), held 4.5 s so the sentence can be read, 0.5 s fade — it
    **outlives the glass**, so `totalDuration` now also waits for `noteEnd` (≈ 7 s from the
    press, was 4.65). On 87b the 💩 sits on the hole's middle, so the note is stuck lower, on
    the hole's floor. `GrenadeDictionaryNoteTests` draws it to `slop-grenade-note.png` in `$TMPDIR`.
  - **💩 87b, the same grenade full of shit** (layer B under #87, `87b_poop_grenade.mp3` →
    `poop-grenade`, `showGrenade(poop: true)`, `GrenadeToss.makePoopSplatter` in
    `PoopGrenade.swift`, 2026-11-13; Victor: "the same grenade, but then sprawling shit all
    around, or at least leaving shit where it explodes, in that dark place"). Throw, shout,
    blast, boom and broken glass are #87's, untouched; the clip is a byte copy of
    `87_grenade.mp3` (a layer-B tile is its own asset). On the blast, OVER the glass (the shit is
    on the screen's surface): **22 splats** drawn in code (a lumpy blob, droplets, a wet shine),
    half round the hole and half up to 4 hole-radii away, flung out of the blast in 0.1–0.3 s
    and slapped flat (1.25× for a frame); one in three **runs down the glass** over ~2 s;
    **26 💩** tumbling out the shards' way, under gravity; and a **big 💩 sitting in the black
    hole** on a puddle of itself, rising out of it 0.3 s after the blast (after the white-hot
    core) with a wobble, three green stink lines rising off it. All of it fades with the crack
    — the same 4.65 s — and shakes with it. Its own `activeEffects` key, so #87 and 87b run
    side by side; `stopEffect` falls through to the grenade's sounds.
    `PoopGrenadeRenderTests` renders it offscreen and wants brown in the hole AND beyond it, in
    at least three quarters round it (`poop-grenade-*.png` in `$TMPDIR`).

- **🙅 Wasn't me** (tile #76 `76_sfx_118.mp3` → `wasnt-me`, `showWasntMe`): a 3D hand
  wagging its index finger "no-no", parked in the **bottom-left (SW) quarter** of the desktop
  for exactly as long as the clip runs, then fading out on its own over the last 0.8 s. The
  art is a 24-frame transparent GIF looping in under a second, so unlike the one-shot overlays
  (cavalry, counter-strike) the frames **repeat forever and the sound decides when it is
  over** — the gesture is a denial held for as long as the denial is being sung, not a thing
  that happens once. Length is read off the mp3 (6.55 s) rather than hardcoded, so a re-cut
  clip stays in sync. It is **centred in the quadrant, not glued to the corner** the way the
  Counter-Strike operators are: those stand on the screen edge, this is a floating hand, and a
  hand jammed into the corner reads as a cropping accident rather than a gesture. Fitted
  aspect-preserved inside **80 %** of the quarter — that margin is what keeps it off both
  screen edges. Head and tail are **one keyframe opacity track**, not two animations, so the
  fade-out can never begin before the fade-in has finished on a short clip.

- **🔫 Minigun → Counter-Strike AK-47** (its caption, `[AK47 firing]`, is the one that does not
  come with the press: the press raises the gun in silence, so the line goes up on the session's
  first shot, `SoundCaptions.captionedAtFirstShot`) (sfx #22 `22_minigun.mp3` → `bullet-holes`,
  `showBulletHoles`). **A session, not a burst, since 2026-09-23.** Victor: the gun should
  stand still when it appears and fire — noise and bullets — *only while the mouse button
  is held*, taking the clicks away from the app underneath.
  - **The gun** is the CS 1.6 AK-47 view-model (`Resources/ak47.png`, hand + rifle, the
    light-grey background flood-filled out and trimmed; its right and bottom edges are flat
    cuts, which is where the screen edges are in the game). It rises out of the bottom edge
    in 0.3 s, **at rest**: no flash, no fire noise, no holes. It replaced `minigun.gif`, which
    was drawn mid-burst in every one of its 64 frames and so had no rest pose to show.
    Width **24 %** of the screen (born 40 %, the in-game share; halved the same day because
    it hid the slide it was shooting at; grown back 20 % on 2026-09-29); the muzzle (`minigunSpriteMuzzle`, the front sight post) is
    the anchor, at `0.35 W + mouseX × 0.5` — a centred cursor puts it at 0.60 W, right of
    centre like the game. It never rotates.
  - **Drawing it is heard**: as it rises, `Resources/ak47_draw.mp3` plays — the CS 1.6
    AK-47 bolt pull, then the radio's *"Lock and load"* 0.32 s later, mixed into one 1.5 s
    clip (both loudness-normalised to −16 LUFS). On its own `AVAudioPlayer` like the fire
    noise, so it starts with the gun, and **cut by the first trigger pull** — the fire noise
    takes over rather than playing under a voice still talking. Stop-all drops it too.
  - **Moving without firing walks it**: horizontal mouse travel advances a bob phase and
    tops up a bob energy that drains when the mouse stops (`minigunBobOffset`, a
    figure-of-eight, 9 × 11 pt at full energy), so the gun sways like a view-model when the
    player walks and settles to rest when the mouse does.
  - **Holding the left button fires**: 10 rounds/s (an AK's ~600 rpm), each one a bullet
    hole near the crosshair, a drawn muzzle flash (jagged star, re-rolled rotation and size
    every shot, 60 ms) and a recoil kick (back-down 10 × 14 pt, 90 ms). The noise is the
    tablet clip on the gun's **own `AVAudioEngine`** (`AK47FireSound`), wired when the gun
    comes up and played on the press with no Bluetooth delay.
  - **Every click is one whole round, with its echo** (2026-10-01, Victor: *"zgomotul
    glonțului unui singur burst n-are ecou cum trebuie; e întrerupt … trebuie să aud mereu
    un glonț întreg"*). The clip is a minigun's roar with **no gap between rounds**, so the
    09-30 design — loop from the top, stop the node dead at the end of the round in flight —
    made a single click 0.1 s of roar chopped off: a blip, and an echo with almost nothing to
    ring with. A round is now *built* from the roar: 0.1 s at full level (`roundLength`), then
    an exponential decay (τ = 70 ms, `shotDecay`) to −60 dB over ~0.5 s. Each pull plays it
    on one of **4 voices nothing cuts**, so quick clicks overlap instead of chopping each
    other. Held past the first round, the roar **loops on top** (`sustain`: the clip from
    0.1 s to `fireLoopEnd` 2.35 s — it has a lull at ~2.4 s and a spin-down tail). The
    release still waits for the **round in flight** (`minigunNoiseCutDelay`), then stops the
    loop and hands over to a **tail** (the same roar decaying from its first sample), so a
    burst rings out too instead of stopping like a switch.
    All dry voices go through one bus to the speaker and to a send through a delay (0.22 s,
    40 % feedback, 3.5 kHz low-pass) and a large-hall reverb at half level, which is never
    cut: the room keeps answering for a second or two after the last round.
  - **Precision: every hole lands whole inside the red ring** (2026-10-01, Victor: *"să cadă
    toate gloanțele în ținta roșie … nu departe"*). `minigunSpreadRadius(holeSize:)` is the
    drawn ring's radius (`sniperReticleRingRadius`, 75 pt at the reticle's 2.5×) less half a
    hole, ≈ **54 pt**. It replaced a fixed 79 pt (140, then half the area on 09-23, then
    × 0.8 on 09-30): wider than the ring itself, and with a 43 pt hole on top, rounds landed
    well outside it. Density peaks at the centre (r ∝ u).
  - **Taps are precise, bursts spray** (2026-10-15, Victor: *"if I fire one by one like in
    Counter Strike I should have precision … when I machine gun a lot the bullets
    scatter"*). That ring radius is only the *ceiling*: each round's spread is
    `minigunSpreadRadius × minigunBloomFraction(bloom)`, `bloom` = rounds fired so far in
    the burst. Round 1 lands **on the crosshair**, the cone opens on an eased curve
    ((n/6)^1.5) to the full ring by the 7th held round. Releasing recovers one round of
    bloom per **0.12 s** (`minigunBloomAfterRest`, capped at 6), so tapping up to ~8/s stays
    dead accurate and even a long spray settles in ~0.7 s. Holes are drawn at **0.49** of the
    art (`minigunBulletHoleScale`: 0.7, then 30 % smaller on 2026-09-30), sit below the gun,
    capped at 250.
  - **Every hole asks a question** (2026-10-01, Victor: the room *shoots questions* at the
    speaker). `minigunQuestionDelay` (0.25 s) after a hole lands, a white "?" (black weight,
    0.62 of the hole, dark shadow) spins into its centre — one full turn while growing from
    nothing past its size (1.3×) back to 1×, over 0.45 s — overshoots its angle a
    little and **rests perfectly upright** (a resting tilt of −0.22 rad, tried first, read as
    crooked). It is a sublayer of its
    hole, so it goes wherever the hole goes (the 250 cap, the fade, stop-all).
  - **The clicks are taken**, by an effect-owned `CGEventTap` on the main run loop (same
    shape as the bomb's): left down/drag/up and Esc. `minigunMouseDecision` is the rule —
    only a press that *started* while the gun was up is swallowed, down to its release — its
    **drags are retyped as plain `mouseMoved` and passed on**, not dropped: dropping them froze
    the pointer (and so the aim) while the trigger was held, and a move is the one thing the
    app underneath can receive without seeing half a click; a
    press already in progress keeps its drag and its up, or the app underneath would be left
    holding a button that never comes up. **Esc puts the gun away.**
  - **Self-termination**: the 60 fps tick that drives the crosshair, the gun and the rounds
    also ends the session `minigunIdleLifetime` (**10 s**) after the last activity (the gun
    coming up, or the trigger's release), with a **90 s** hard cap and a scheduled backstop
    past it. A re-press puts it away, as does stop-all (`stopMinigunSession`, which drops
    the tick, the crosshair, the hidden cursor, the tap and the noise engine, echo included — everything outside
    the container). The natural end lowers the gun and **fades** the holes out over 0.6 s (they shrank to
    nothing until 2026-10-01 — read as being sucked back in).
  - **The tablet's `/sound/play/22_minigun.mp3` plays nothing** (`EffectsEngine.playSound`
    answers `minigunIdleLifetime` as `durationMs`): the noise belongs to the trigger. The
    press path (`/sound/pressed/…` → `bullet-holes`) still raises the gun.
  - Log lines `🔫 AK-47 up`, `🔫 trigger pulled` / `released`, `🔫 AK-47 put away`.

- **🪚 Chainsaw cursor** (tile #18 `18_chainsaw.mp3` → `chainsaw`, `showChainsawCursor`):
  **the mouse pointer IS a running chainsaw until Escape** — the real cursor is hidden and a
  16-frame sprite loops on it, chasing `NSEvent.mouseLocation` at 60 fps. **A session, not a
  clip, since 2026-09-23** (Victor: *"Drujba trebuie să dispară doar la Escape; să sune totul
  în buclă, iar când apăs cu mouse-ul, ea trebuie să taie doar atunci, nu permanent"*): it
  idles on the pointer and **bites only while the left button is held**.
  It is the third member of the hidden-cursor family
  (💘 spiral-hearts' beating heart, 🔫 minigun's reticle) and follows their rules: it lives
  **outside `activeEffects`** because it owns a follow timer *and* a hidden system cursor,
  so `stopAllActiveEffects` tears it down **explicitly** — a generic sweep would drop the
  layer and leave the desktop with **no visible pointer at all**. The hide is armed through
  `armBackgroundCursorHiding()` (the private `SetsCursorInBackground` flag) so it also
  applies while Victor is in someone else's app, and the unhide is balanced by a single
  `_chainsawHidCursor` flag so a spurious stop can't force the cursor back mid-run.
  - **The clicks are taken** by the saw's own `CGEventTap` (left down/drag/up + Esc), on the
    AK-47's rule, `minigunMouseDecision`, reused as is: only a press that *started* while the
    saw was up is swallowed down to its release, its drags are retyped as plain `mouseMoved`
    so the saw keeps following the hand, and a press already in progress keeps its drag and
    up. Down → `startChainsawCut` (kerf restarts at the pointer, never joined to the last
    cut — the saw was in the air in between; sparks on; throttle open). Up → sparks off,
    throttle closes. The kerf and the fallen pieces **stay** until the saw is put away.
  - **The engine noise is the saw's own** (`ChainsawSound`), and the tablet's
    `/sound/play/18_chainsaw.mp3` plays **nothing** (`EffectsEngine.playSound` answers the old
    6.09 s as `durationMs`, so the tile still lights like before). Both noises are cut out of
    the clip itself, read off its RMS in 0.1 s windows: pull-start **0–1.7 s** (played once),
    idle **1.7–2.7 s** (steady −30 dB), full throttle **3.1–5.8 s** (steady −16 dB, peaks
    −2.5 dB). Two `AVAudioPlayerNode`s loop their stretch for the whole session and the button
    only moves their volumes (equal-power, **60 ms** attack, **300 ms** release — a saw winds
    down, it does not switch off), so the scream starts with the finger. The rev runs through
    an `AVAudioUnitVarispeed` at **1.08** (+1.3 semitones): with −2.5 dB peaks there is no
    headroom for "louder" by gain, so the extra bite comes from pitch — it is already 14 dB
    over the idle. Loops are PCM buffers with their seam **crossfaded into the tail**
    (120 ms, blending into the audio just before the loop's start), not an `AVAudioPlayer`
    rewind like the AK's: a rewind is a jump in the waveform, fine for a two-second burst and
    a click every second for a saw that idles for minutes. Blending into the tail (not the
    head) is also what makes the intro → idle hand-over seamless. Teardown fades the mixer out.
  - **Windows are sheets you can cut** (2026-12-09, Victor: *"să identifici pozițiile ferestrelor,
    ca ferestrele să fie suprafețe pe care să le pot decupa. Dacă tai colțul unei ferestre, cade
    colțul acela, și se vede ce e dedesubt prin gaură"*; `ChainsawScene`, `ChainsawWindows`,
    `ChainsawCutMask.Anchor`). The screen is a **stack of sheets**: `surfaces[0]` is the
    **desktop** (the whole screen, anchored by its periphery — the rule above, unchanged), and
    on top of it one sheet **per app window** (layer 0, other processes, ≥ 80 pt, on the built-in
    display, **at most 6** front-to-back — each is a full-resolution picture), each with its own
    mask that only has material inside its frame.
    - **The saw cuts what is on top**, cell by cell: the first sheet from the front that still
      has material there. A window cut under another window's hole cuts the next one down, and a
      cell is cut **once per press** in the sheet that was on top when the blade met it (the next
      overlapping step of the same stroke must not dig on through the window under), so a second
      press over the same kerf goes one window deeper.
    - **A window hangs from its largest piece, not from its border** (`Anchor.largest`): one
      diagonal across a window's corner drops the corner — which the screen's border rule would
      never do, the corner being made of the border. Whatever is cut off and is smaller than what
      is left falls; crumbs under 24 cells stay. The desktop keeps the periphery rule.
    - **What shows through the hole is what is beneath it**: the next window, ..., the desktop,
      **black only where the desktop itself has fallen**. Each fallen piece is two pictures cut
      to the cells a person SEES it cover — the **sprite** (the sheet's own picture, falling and
      tipping as before) and the **patch** left in its place (per cell, the picture of whatever
      is on top now). The part of a window hidden under another window falls unseen: no patch,
      no sprite, but its cells are gone, so uncovering them later shows what is under THEM.
    - **Pictures**: ScreenCaptureKit, one `desktopIndependentWindow` capture per window (draws
      the window itself, even a covered one, without its shadow) and the **desktop** = the display
      *including only* the windows that are not app windows (wallpaper, menu bar, Dock, status
      items, our own excluded) — the screen with every app window closed. Taken **in the
      background** at the press: until they arrive (tens of ms to a second) the saw cuts the whole
      screen as one sheet, black underneath, exactly as before; with no Screen Recording, or on
      macOS 13, it just stays that way. The pictures are a snapshot: a window that moves or closes
      mid-run is still cut where it was (the overlay is a picture of it, the real one is untouched).
    - Tested headless on synthetic windows (`ChainsawSceneTests`: corner drop, the hole's pixel
      colour, stack order, once-per-press, unseen falls, the y-flip of the window list), and
      driven without a mouse by **`/test/chainsaw/cut?path=x,y;x,y`** (`docs/testing.md`).
  - **Art**: `Resources/chainsaw-frames.png`, a **4×4 sprite sheet**, not a gif. The smoke
    puff and the antialiased blade need real **8-bit alpha**, and gif carries 1-bit — a gif
    of this fringes white against a dark desktop. The 16 equal cells are sliced once with
    `cropping(to:)` into a **lazy static** (`chainsawFrames`): a press must be instant
    because the cursor is already moving, so the ~1.7 MP sheet is never re-decoded per
    press. The sheet is quantised to 255 colours (1.8 MB → 329 KB, visually identical at
    450 pt) — palette PNG keeps per-entry alpha, so the soft edges survive.
  - **Anchor = the biting point**: the layer's `anchorPoint` is **mid-bar, on the lower
    row of teeth** (`chainsawCutAnchor`, x ≈ 0.600, y ≈ 0.815 from the top — sampled off
    the bar's bottom edge across the calm frames, which jitter between 0.77 and 0.90). That
    point rides the pointer, so the kerf comes out from **under the teeth** with the whole
    machine held above the cut, the way a saw is actually used. Two earlier anchors were
    wrong for instructive reasons: the **blade tip** read beautifully as a pointer but put
    the cut ~180 pt from what the hand was aiming at, and you cannot saw around a window
    with the groove appearing a hand's width away; the **sprite centre** fixed the aim but
    split the screen open through the middle of the engine block, so nothing on screen said
    which part of 450 pt of drawing was doing the cutting.
  - **Sparks** (`beginChainsawSparks`, `CAEmitterLayer` at `zPosition` 9600 — *over* the saw,
    because they fly toward the room): the answer to that last problem. Two cells, emission
    longitude **0 and π** with a narrow **±20° fan**, 110/s each, life ~0.55 s, velocity 420
    ± 260, `yAcceleration` **−900** (the host layer is y-up, so gravity is negative),
    `renderMode = .additive` over a soft white radial dot tinted orange with `greenRange` /
    `blueRange` spread, so the shower has hot and cool sparks in it. The narrow fan is what
    makes it read as material thrown sideways out of a groove rather than as an explosion at
    the cursor. It follows the **button, not the motion** (since 2026-09-23;
    before that it burned permanently): on for as long as the blade is in, moving or not —
    a blade held still against material still throws chips — and off while the saw is in
    the air, where a shower would point at a kerf nobody is making. On
    teardown `birthRate` drops to 0 first, so sparks already in the air finish their arc
    instead of being cut off mid-flight, then the emitter fades with the saw and the damage.
  - **Timing**: 16 frames at **15 fps** (1.07 s rev cycle). It started at 24 fps and read as
    *twitching* — the source frames jitter in position as well as in shape, and at that speed
    the eye tracks the jumps instead of the saw; slowing it turns the same jitter back into
    the heavy vibration a chainsaw at rest actually has. Width **450 pt**, height
    aspect-derived; `zPosition` 9500 so it rides above every other effect (it is the
    pointer). Fade-in is **0.12 s** — the cursor is a thing you are already looking at, and
    a slow fade there reads as lag. The fade-out is 0.25 s and the real cursor comes back
    only **after** it finishes, so the two are never on screen together.
  - **Lifecycle**: **Escape** (consumed by the tap), `stopAllActiveEffects`, the 🛑 icon
    (`isAnythingRunning` asks `animator.isChainsawRunning` by name — a saw that runs until
    Escape is exactly what someone reaches for the icon to kill), `/effect/chainsaw/stop`, and
    a **180 s** cap (`chainsawMaxLifetime`, generation-guarded) as the self-termination
    guarantee for the day the tap is missing (no Accessibility: no cutting and no Esc — the
    log says so). **No `onStop` entry any more**: the tablet reports every clip's completion
    as `/sound/stopped`, and the saw must outlive the tile. `/test/chainsaw`,
    `/test/chainsaw/stop` and `/effect/chainsaw` drive it, now with the engine noise.

- **✋ Can't touch this** (tile #35 `35_cant_touch_this.mp3` → `cant-touch-this` /
  `cant-touch-this/stop`, `CantTouchThisSession`, 2026-10-30). The pointer becomes a red
  **stop sign with a raised hand** (120 pt, centred on the pointer; real cursor hidden,
  `fitPointerSprite` under zoom). **Every left click is taken from the app underneath** — the
  desktop can't be touched — and **leaves nothing behind** (the click stamps were dropped on
  2026-12-09: *"să nu mai le las în urmă apăsând"*).
  - **The hand blinks with the song** (2026-12-09: *"cât timp zice 'Can't touch this', mâna
    trebuie să rămână activă … când începe 'ta na na na', să clipească în ritmul beat-ului"*).
    Lit through each of the three "Can't touch this" (`phraseWindows` 0–0.80, 3.60–4.47,
    7.25–8.08 s, from the caption timing in `tools/caption-words.json`), and between them
    lit on the **heavy beats**, one blink per two beats (`beatsPerBlink`, the 2026-10-31 rule:
    one a beat read as frantic): lit 0.81–1.26, dark 1.26–1.71 … The grid was measured off the
    mp3 (librosa: 133 BPM → `beatPeriod` 0.451 s, `firstBeat` 0.355 s; re-measure and re-time
    the windows if the clip is re-cut). The dark half is a **ghost at 15 %**
    (`darkOpacity`), not 0, so the presenter does not lose the pointer while the real
    cursor is hidden — set it to 0 for a true blink. **One discrete keyframe animation over
    the whole clip** (`litSchedule` → `beatAnimation`) with one absolute `beginTime` = when the
    clip is **heard** (`EffectsEngine.heardIn`, the captions' BT silence + speaker latency, 0
    when the tablet plays it itself), so it cannot drift from the song.
  - **The wheel sizes it** (2026-12-09, in place of the stamps): scroll up = bigger, down =
    smaller (10 % a notch, trackpad pixels summed into 12 pt notches like the fire's), from
    the drawn size — the **minimum** — up to **3×** (`minScale`/`maxScale`). Every run starts at
    the drawn size again (the scale lives in the session, nothing remembers it). ⌘- and
    ⌥-scroll pass through (terminal font zoom, screen zoom); a bare wheel is consumed while the
    hand is up.
  - The tap is the AK-47's rule (`minigunMouseDecision`), Esc puts it away. Lives for the clip
    (8.9 s, read off the file, from when it is heard), then fades out in 0.35 s; re-press, the
    tablet's stop and stop-all end it too. Lives outside `activeEffects` (hidden cursor + tap),
    so `stopAllActiveEffects` and `stopEffect(named:)` tear it down by name and
    `isAnythingRunning` asks for it. The picture is the lit frame of Wikimedia's *Blinking Stop
    hand.gif* (CC BY-SA 3.0, shipped as `Resources/stop-hand.png`); its own 1 s blink knows
    nothing of the song. `/test/cant-touch-this`, `/effect/cant-touch-this`.

- **🔥 Fireball & fires** (tile #11 `11_fire.mp3` → `fire` / `fire/stop`, `showFireCursor`):
  the pointer becomes a **burning sphere of fire**, and every fire on screen is one he put
  down with it: a click lays a fire where the ball was, the wheel sizes **that** fire on the
  spot, the next click starts another, and Escape puts
  the ball out and leaves them burning.
  The real pointer is hidden for the run (fourth member of the hidden-cursor family, bound
  by the same rule: **outside `activeEffects`**, torn down explicitly by
  `stopAllActiveEffects`, hide armed through `armBackgroundCursorHiding()` and balanced by
  `_fireHidCursor`). It replaced the tile's old "Lady in Red" clip (tile art and asset
  renamed; the original mp3 is in `backup.zip`).
  - **The crackle waits for the first fire** (2026-10-06, Victor: *"the sound of fire
    burning should only start playing after I set the first fire by clicking"*). The press
    is **silent**: `playSound` answers `11_fire.mp3` by parking its volume in
    `EmojiAnimator.firePressVolume` and reporting the clip's length so the tile stays lit,
    and the first `plantFireAtCursor` of the run starts the clip down the routed tablet
    player (so Escape, stop-all and the 🛑 lamp reach it as before). The run's
    self-stop is armed twice: at the press as a cap on a ball nobody clicks, then
    **re-armed at the clip's length on the first strike** — the sound is what ends it.
    For the same reason `11_fire.mp3` left `onStop`: the tablet's completion stop is
    timed from the press and would cut a crackle that began at the click. The lamp asks
    `animator.isFireRunning` by name, since before that click nothing is audible.
    `/effect/fire` and `/test/fire` now play the crackle too, on the first click.
  - **Art for the fires he lights**: `Resources/fire-frames.png`, an **8×5 sprite sheet** of
    40 cells, keyed out of a black-background gif with **alpha = luminance × 2** (clamped).
    The ×2 is not a brightness trick: straight luminance-as-alpha leaves the orange edges and
    every spark half-transparent, which over a slide reads as a washed-out stain instead of
    fire *on top of* it. Same sheet-not-gif reasoning as the chainsaw — gif's 1-bit alpha
    would fringe the glow black on every desktop. Sliced once into a lazy static
    (`fireFrames`). Each fire runs the 40 frames at **30 fps** (1.33 s loop) — the source
    clip's own rate, kept rather than halved to the chainsaw's 15, because these are on
    screen for a **36 s** sound and fire at 15 fps reads as a strobing loop within seconds —
    and each gets its own random phase into the loop, or a row of them flickers in lockstep
    and announces "sprite sheet" louder than any of them announces "fire".
  - **The fireball pointer** (2026-09-22, Victor: *"doar vorbim despre înlocuirea
    cursorului"*). It replaced the **drawn match** of 2026-09-18/19, and the match is worth
    remembering, because it was an answer to a real problem: between 09-08 and 09-19 a bare
    flame burned on the pointer, which read as a *decal* over the slide, and the gesture the
    effect invites — clicking to set something alight — had nothing doing the lighting. The
    match gave the flame a cause, and 09-19 then took the flame off its head so the planted
    fire stopped being a *copy* of something already on screen. A fireball keeps both of
    those wins and costs the stick: it is not a flame *on* the pointer, it **is** the
    pointer, and "why click?" still has an answer — to put some of it down.
    - **One ball, not three.** It shipped that afternoon as a rotation of three sheets and
      lost two of them within the hour (*"bila a doua … sfera care arde ca un soare … las-o
      doar pe ea, de departe"*). The rotation was answering a question nobody had asked — a
      tile pressed twice in an hour does not need to surprise anybody the second time — and
      the other two were a spiky burst and a flat cartoon, neither of which is what a fire
      *starts* from. Both sheets are **deleted** rather than left unused: 5 MB of png in a
      public repo that nothing reads. `tools/make-fireball-sheets.py` and commit `cc41ea4`
      are where they live now.
    - **Art**: `Resources/fireball-plasma.png`, a **6×6 sheet** of 32 cells at **16.7 fps** —
      a dense sphere of dark rock under glowing veins. A sheet and not the gif it came from,
      for `fire-frames.png`'s reason. It carries **its own fps** rather than the flame's 30:
      a sprite played at somebody else's rate either strobes or crawls.
      - The converter is `tools/make-fireball-sheets.py`, and the awkward bit is documented
        there. The sphere's interior is **genuinely black** (rock between veins) and a
        luminance key cannot tell it from the black around the ball — left alone the sphere
        becomes a stencil and the slide shows through every crack. Flood-filling the
        silhouette is the obvious fix and it **does not work**: the rim is filaments, not a
        contour, and the fill leaks through. So the ball is treated as the disc it is — a
        measured radial profile puts the body's edge at 0.78 of the half-width, so everything
        inside 0.75 is forced opaque and 0.75 → 0.83 feathers back to the keyed value.
      - The grid is **typed into `fireball`, not read off the png**, so
        `testTheFireballGridHoldsItsFrames` is what catches a drift: too few cells and the
        crop runs past the bottom edge (a hole in the loop), a spare row is empty cells the
        png is carrying for nothing. `testTheFireballSheetIsInTheBundleAndCutsCleanly` is the
        other half — it opens the png out of `Bundle.module`, so a sheet that never reached
        `Resources/` fails the build instead of turning the tile into a dead press on stage.
    - **Its CENTRE is the layer's `anchorPoint`.** A ball has no tip, and the middle is where
      the eye puts the pointer, so that is the pixel under the mouse and the pixel a click
      lights a fire on. (The match's anchor was its *head*, for the same reason stated about
      a different shape.)
    - **75 pt wide** (`fireballCursorWidth`), halved from 150 the day it shipped
      (*"micșorează-o la 50%"*) — a bit over a quarter of the flame's `fireBaseWidth` of 280.
      That ratio is the point: this is the *pointer*, and the fire it lights is the thing
      that should be big. It does not move with the wheel, for the reason the match's size
      did not either: the wheel belongs to the fire on the ground, and a pointer that grew
      with it would have him sizing two things with one gesture.
    - **It is drawn UNDER the fires it starts** — `fireballZ` **9 350** against their 9 400
      (2026-09-22, *"să fie randate sub incendiul pe care le lansează"*). It was 9 450, above
      them, for the match's reason: a pointer passes in front of things. A ball of fire is
      not a pointer-shaped arrow, though — drawn over a blaze twice its size it reads as
      *floating on top of* the fire rather than as the thing that started it, and at 75 pt it
      simply disappears into the flame it is sitting on. Underneath, the fire swallows it as
      it grows, which is both the right story and the right silhouette.
    - **After each fire is laid the ball shrinks out of the way** (2026-09-22, *"după fiecare
      așezare a incendiului, bila de foc dispare pentru două secunde, după care reapare …
      mărind impactul focului care l-a născut"*, then *"în loc să dispară, bila să se
      micșoreze de 10x, și apoi resize up"*). On the instant of the click it drops to
      **`fireballShrinkFactor` (0.1)** of its size with no animation, holds there for
      **`fireballShrunkAfterPlant` (3 s)**, and grows back over **`fireballReturnGrow`
      (0.5 s)**, eased out.
      - **It shrinks rather than vanishes**, and the first cut did vanish. Zero opacity gave
        up something the effect cannot spare: the real cursor is hidden for the whole run, so
        a ball at zero leaves the screen with **no pointer at all** — during a drag that meant
        sweeping a line of fires blind. At a tenth it is a 7 pt spark: out of the fire's way
        by any measure the eye uses, and still exactly where his hand is.
      - *Retimed from 2 s / 0.7 s once he had watched it: the quiet is what the new fire gets
        to itself, so it wants to be longer, and the return wants to be quicker, because
        bringing the ball back slowly spends some of that quiet again.*
      - **It shipped not working, and the bug is worth keeping written down.** The entry
        fade was `fillMode = .forwards` + `isRemovedOnCompletion = false`, copied from the
        match, where it was harmless because nothing ever hid the match. A finished animation
        that goes on filling forwards keeps **overriding the model layer**, so the blackout
        set `opacity = 0` and the ball stayed visibly on screen — the hide looks completely
        correct where it is written, and the cause is forty lines away in a line that reads
        like boilerplate. Both of the ball's own animations are **functions** now
        (`fireballEntryFade`, `fireballGrowBack`) purely so
        `testTheBallsAnimationsBothRemoveThemselves` can hold them — the grow-back is the
        same trap one property over, and left filling forwards it would pin the ball at full
        size and make every shrink after the first silently do nothing.
      - **The clock restarts on every plant** (`_fireballHideToken`), which is what makes a
        drag behave: a sweep lays a fire every 50 pt, so only the last one's return survives
        and the ball is away for the whole gesture, coming back once at the end. A plain
        two-second timer per fire would bring it back mid-sweep and take it away again,
        strobing. The trade is real and deliberate: **during a sweep there is no pointer on
        screen at all** — the line of fires appearing under the hand is what tells him where
        he is.
    - **`opacity` fades in over 0.12 s** at the start of a run — the cursor is a thing you are
      already looking at, and a slow fade there reads as lag; out over 0.25 s, with the real
      cursor restored only **after** the fade, so the two are never on screen together.
    - The ball burns on **its own clip's clock** (a repeating discrete `contents` keyframe),
      not on the 60 Hz follow timer. The timer's job is *where* the pointer is; driving the
      sprite from it would tie the flame's rate to how often we can afford to poll the mouse.
  - **A click strikes a fire** (`plantFireAtCursor`). It stands at the ball's pixel, rooted
    there by `fireRootAnchor` `(0.5, 0.10)` — the flame's **root**, near the bottom edge and
    centred, so it grows *upward out of* the spot rather than swallowing it. `zPosition`
    9 400, over the ball and every other effect. `fireMaxPlanted` (60) is the ceiling — out
    of reach for single clicks, reachable by a long drag — and past it the oldest fire goes
    out, which reads as having burnt itself out rather than as a limit.
    - **It catches rather than appears** (2026-09-22, *"focul, când apare, să crească la
      dimensiunea la care este targetat să fie pe parcursul a jumătate de secundă, cum se
      aprinde incendiul"*). `fireCatchDuration` **0.5 s**, eased out, from
      `fireCatchFromScale` **0.15** of the target box — not from zero, because a fire growing
      out of nothing is a dot expanding, while one that starts as a spark and takes hold is
      what the eye reads as catching. Half a second is short enough that the click still
      feels answered at once.
    - It animates **`bounds`, not `transform`**, for the wheel's reason: the anchor is the
      root, so growing the box makes the flame climb *up out of* the spot instead of
      ballooning around its own middle. The model value is the full size from the first
      instant, so anything reading the box mid-climb sees where it is going, not where it is.
    - **The wheel drops a running climb** (`removeAnimation(forKey: "catch")`). A fire
      scrolled during its half second has two answers for its box; the hand on it right now
      wins, or the animation finishing would snap the flame back to the size he just
      scrolled away from.
  - **Dragging draws a line of fire** (2026-09-19, `plantFireIfDragged`). With the button
    held down the ball keeps laying fires as it sweeps, one every **`fireDragSpacing`
    (50 pt)** of travel: the gesture of dragging a match along a fuse — the one thing about
    the old pointer the new one still quotes — instead of one click per flame when he wants
    an edge of the screen alight. The spacing is the whole trick: a drag reports 60+ events a
    second, so without it a single sweep would stack flames on the same pixel and exhaust
    `fireMaxPlanted` before the wrist stopped moving. It is measured from the last fire
    **planted**, never from the last event, so a slow drag spaces them exactly like a fast
    one: speed changes *when* the next fire appears, never how far apart they stand. The tap
    consumes `leftMouseDragged` for the same reason it consumes the down and the up — the
    pair (and everything between) goes or stays together, or the app underneath gets half a
    gesture.
  - **The wheel sizes the fire he just struck, in place** (2026-09-19, Victor: *"then I can
    zoom with the wheel to increase the size of that fire"*). Until then the wheel sized the
    pointer and a click planted at that size, which is backwards: he only knows how big a
    fire should be once he can see it standing on the thing it is burning. So the target is
    **`_firePlanted.last`** — the newest one — and the next click hands the wheel on to the
    fire it starts. One notch is a **multiply** by 1.10, so a step feels the same at a candle
    and at a bonfire. The clamp is 0.30 × at the bottom and **the screen** at the top:
    `fireMaxScale` is `hostLayer.bounds.width / fireBaseWidth`, i.e. a fire can grow until it
    is exactly as wide as the display it burns on. A fixed multiple (3.50 × was the old one)
    made "as big as it goes" a different fraction of a 13" retina than of a projector, and on
    stage that ceiling is the size Victor actually reaches for. `NSScreen.main` is the
    fallback while the overlay has no bounds yet.
    - The resize edits **`bounds`, not `transform`**, which keeps the anchor pinned, so the
      fire swells upward out of the spot it was struck on instead of ballooning around its
      own middle.
    - Trackpad pixels are accumulated into 12-pt notches so a two-finger flick doesn't jump
      from candle to inferno.
    - Scroll is consumed while sizing (no scrolling the app underneath) **except** with ⌘
      held — that belongs to `EventTapManager`'s terminal font zoom, and silently eating it
      for 36 s would look like the zoom shortcut had broken — **and except before the first
      fire is struck**: with nothing planted the wheel has no target, and freezing his slides
      for a gesture that does nothing visible is a cost the effect shouldn't charge.
  - **The size carries over.** Every notch writes `fireRememberedScale` (a **static**, RAM
    only) and `_fireScale`, which is what the *next* fire is struck at — within the run and
    across presses, clamped to the current `fireMaxScale` in case the last run was on a wider
    screen that has since been unplugged. Sizing a fire is a deliberate few seconds of
    scrolling in front of a room; snapping back to default on the next click made that
    gesture disposable. Not persisted to disk on purpose — a restart starts neutral rather
    than from whatever one demo needed.
  - **Escape puts the POINTER out; the fires he lit stay** (2026-09-18, Victor: *"if I click
    Escape, the match and the fire disappear, and only the fire that I've laid on the screen
    remain behind"* — said of the match the fireball replaced). The first Escape runs
    `blowOutFireball`: the ball and the hidden cursor go, the planted fires go on burning
    **and so does the clip**, and the tap stays alive **passing clicks and scrolls through**
    (`_firePointerLayer == nil` is the whole test — no second flag to keep in step). A
    **second** Escape clears them, and takes the sound with them. With nothing planted, the
    first Escape is the full stop it always was.
    - **The first Escape leaves the SOUND too** (2026-09-22: *"la primul escape sa ramana
      focurile + SUNET"*). It used to cut the clip on the reasoning that Escape means
      *enough* — but it does not, when there are fires standing, and a burning screen in
      silence is a screenshot. That press hands him back his mouse and leaves the scene
      exactly as it was; only the press that clears the fires is a full stop, and only it
      calls `stopTabletSound` + `stopAllPlayers`.
    - **What still puts the planted fires out on their own**: the clip's own length, whose
      timer is deliberately *not* cancelled by `blowOutFireball` (it does not touch
      `_fireGeneration`), plus the tablet's stop and `stopAllActiveEffects`. The
      self-termination rule holds — nothing here can be left burning by a lost message.
    - This is the first effect with a *user* exit, and it needs one: 36 s is far too long to
      sit through if the tile lands at the wrong moment. Escape is taken by a **`CGEventTap`,
      not an `NSEvent` global monitor** — a monitor can only observe, and an Escape that also
      closed the user's dialog would make the effect cost something. The keypress is
      **consumed**, and it stops the routed clip too (`stopTabletSound` + `stopAllPlayers`);
      a press the tablet chose to play on its **own** speaker is not ours to stop. The click
      pair is consumed together (`leftMouseDown` *and* `leftMouseUp`): delivering the up
      alone would hand the app underneath half a click — a button that highlights and never
      fires, a text view that loses its selection.
  - **Lifecycle**: three ways out — the length of `11_fire.mp3` (`AVURLAsset`, 35.88 s
    fallback, generation-guarded), Escape, or the tablet's `onStop` → `fire/stop`. The
    clip's length stays the authoritative one for the usual reason: a lost `/sound/stopped`
    would otherwise strand the desktop with no cursor. `/test/fire`, `/test/fire/stop` and
    `/effect/fire` fire it silently.

- **💘 Spiral hearts** (tile #42 `42_saxophone.mp3` → `spiral-hearts` / `spiral-hearts/stop`,
  `showSpiralHearts`): **the cursor becomes a pulsing red heart** for the length of the clip
  (the real pointer is hidden — it is the first member of the hidden-cursor family the
  chainsaw and the minigun crosshair later joined, and like them it lives *outside*
  `activeEffects` so `stopAllActiveEffects` tears it down explicitly), and hearts peel off it
  at **6/s** and spiral up and off the top of the screen. Each riser gets its own net
  sideways drift, a sine wobble laid over the rise, a rotation wobble and a 3.2…4.5 s life.
  Every pending spawn is a cancellable `DispatchWorkItem`, so an explicit stop silences the
  emission instead of letting hearts keep appearing for the rest of the clip's length.
  Not to be confused with **💓 Heartbeat** (tile #13), which is a lens on a screen capture
  and shares nothing with this.
  - **A riser is a CLONE of the pulsing heart (2026-09-11).** It is born at the cursor
    heart's glyph size, at **the exact scale the pulse happens to be at on that frame**
    (read off `presentation()` — the model layer knows nothing about where an in-flight
    animation has got to), at its position, and **fully opaque**. It used to be a random
    44…80 pt glyph that popped 0.6 → 1.5 while fading up from transparent over the first
    0.08 s, which read as hearts *appearing near* the cursor rather than peeling off it. The
    size variety survived by accident: 86.4 pt across the 0.8…1.35 beat spans the same range
    the random one did. The fade **out** at the top of the rise is untouched — a heart still
    has to leave.
  - **The pulsing heart is 0.8× its old size** (`heartCursorFontSize`, 108 × 0.8). The pulse
    is a `transform.scale` animation, so shrinking the glyph leaves the rhythm (0.45 s,
    autoreversed) and the amplitude *ratio* (0.8 ↔ 1.35) exactly as they were. The constant
    is `static` precisely because the risers are clones of it: one number, not two that drift.

- **💕 Love hands** (tile #41 `41_love_hearts.mp3` → `love-hands` / `love-hands/stop`,
  `showLoveHands`): **aimed since 2026-10-27** (Victor: *"vreau să înceapă efectul atunci
  când dau click undeva pe ecran"*). The press only **arms** it: the pointer becomes a small
  🫶 (`loveHandsCursorGlyph`, 44 pt, real arrow hidden through `CursorHide`) and nothing else
  happens — the tile is **silent on the press**, the 🔥 fire's arrangement: `playSound` parks
  the volume (`loveHandsPressVolume`) and the **click** starts the clip down the routed tablet
  player, so Escape, stop-all and the 🛑 reach it. The click (swallowed, with its up) picks the
  meeting point: two hands (`love_hand_left.png` / `love_hand_right.png` from
  `EffectsConfig.assetsDir`, square halves at aspect 0.5) slide in from the **left and right
  screen edges** over **2.7 s**, eased out, and meet ON that point, then spawn a heart burst out
  of it. Each hand is anchored on the edge it touches the other with, at half its height, so
  `position` is the meeting point and the start is just "that edge on the screen edge" — fully
  off-screen at any size.
  - **The wheel sizes them** (`loveHandsScale`, ×1.12 per notch, 0.15–2.0), before the click
    (the 🫶 grows/shrinks as a preview, √scale) and **while they come in** (each hand scales
    about the meeting point, 0.12 s per notch, the slide runs on). Hearts are sized with the
    hands (floor 0.4). The last size carries over to the next press. ⌘/⌥-scroll pass through.
  - **Lifecycle:** the container is tracked from the arm (⭐ → 🛑 while the pointer is a 🫶).
    No click within **30 s** (`loveHandsArmTimeout`) disarms quietly. The tile is reported lit
    for arm window + clip (`loveHandsTileLitDuration`), so the `love-hands/stop` the tablet sends
    at the end never cuts a run that was clicked late; a re-tap still stops it. Once the hands
    are in flight clicks are the room's again — only the wheel and Escape stay captured, until
    the fade. `endLoveHandsRun` (fade, stop-all) gives pointer, wheel and Escape back.
  - **🛟 The tap never outlives the hands (2026-10-31).** A re-press of tile 41 goes through
    `stopTile` → `stopEffect(named:)`, which had no `love-hands` case: `cancelIfRunning` took
    the hands off the screen and skipped `endLoveHandsRun`, so the tap stayed live — every
    scroll, Esc and left click on the Mac eaten and the arrow hidden, until 🛑 or a restart
    (reproduced: `/effect/love-hands` then `/sound/stop/41_love_hearts.mp3` left the tap in
    `CGGetEventTapList` with `running:false`). Now `stopEffect` routes it to `stopLoveHands`,
    which ends the run even with no hands left, and the tap itself lets go (`🫶🛟` in the log)
    the first time it sees an event with no `love-hands` on screen.
  - They linger until the clip is nearly over and **fade** out with it (never an instant cut),
    identity-guarded so an old run's timer cannot kill a newer one — this is the effect the
    "love-hands pattern" in the lifecycle rule above is named after. The hands live in a container
    that is **added to the layer tree and owns them** (and the 🫶 and the hearts), so every
    teardown path takes them down together; they used to be siblings under `host` with an empty
    off-tree wrapper tracked in their place, and a stop cleared the tracker while leaving the
    hands on the desktop.
  - **Size and opacity (2026-09-11):** `handHeight` is **1.04 × the screen height** at wheel
    scale 1 — the
    0.40 it started at, +30 % to 0.52, then **doubled**. They are deliberately taller than
    the screen now: at that size they read as two hands reaching *into* the frame rather than
    two cut-outs sliding across it, and the bottom of the wrists is cropped by the bottom
    edge instead of floating. Everything else is derived from `handHeight` (width, the meeting
    positions, the off-screen start points). The fixed meeting point (centre, a fifth of a
    screen below the middle) went with the aimed click on 2026-10-27.
    The hands are **80 % opaque**, set on the two hand layers and *not* on the container: the
    heart burst is a child of the same container, and it is the hands that should let the
    desktop through, not the hearts. `fadeOutLoveHands` animates the container to 0 on top of
    that, so 0.8 is simply the ceiling the fade starts from.

- **🌈 Rainbow + 🦄 unicorns** (tile #37 `37_rainbow.mp3` → `rainbow` /
  `rainbow/stop`, `showRainbow`): seven translucent bands drawn as a **quarter**-arc —
  the circle's centre is pushed onto the right screen edge, so only the left quarter of
  it is on screen, tucked into the bottom-right corner — smeared in over 2.5 s with a
  `strokeEnd` wiper. The window is **read off the mp3** (13.9 s), not the old 5 s
  default, because the tablet-routed path plays the same clip and used to fade the arc
  ~9 s before the music ended; `stopRainbow()` then fades the container to 0 over 0.8 s.
  Since 2026-08-26 **unicorns hop across it** (`spawnRainbowUnicorns`): seven 🦄 text
  layers, alternating directions, each entering from one edge and bouncing to the other
  along a six-hop quad-curve path (control point at 2× the hop height, so the apex lands
  at 1×), `.paced` so the speed is even along the arcs rather than per-hop. Left→right
  runners are **mirrored** (`CATransform3DMakeScale(-1, 1, 1)`) — the Apple 🦄 glyph
  faces left, and a unicorn running backwards is the first thing the room notices. Each
  fades out at 60 % of its own crossing, i.e. **while the arc is still unrolling**, and
  the departures are spread across the whole window so one or two are in flight at any
  moment instead of a herd leaving together. They are **children of the rainbow
  container**, so they need no tracking of their own: the one identity-guarded
  `activeEffects["rainbow"]` entry tears the whole scene down.

  **Every hoof-fall is on the beat** (2026-09-09). The clip's beat was measured the way
  the FBI knock's onsets were — mono 8 kHz, log-envelope flux in 10 ms windows, then the
  (period, phase) grid that best fits the onsets: **0.484 s + k × 0.7130 s**, i.e.
  **84.2 BPM**, matching the audible attacks to within ~20 ms across all 13.8 s
  (`rainbowFirstBeat` / `rainbowBeatPeriod`; **re-cutting the clip means re-measuring
  them**). Three things together buy the sync, and dropping any one loses it: **one hop
  per beat** (the crossing is `6 × 0.713` ≈ 4.28 s, close to the 4.7 s it used to take,
  so the pacing barely changed); **congruent hops under `.paced`**, which times the path
  by arc length and therefore gives each identical arc exactly a beat — this is why the
  per-unicorn ±15 % travel jitter had to go, it made every unicorn a different wrong
  tempo; and **departures snapped to the grid** (`rainbowBeatAligned`), because a
  unicorn lands every whole beat *after its own start*, so a start off the grid puts all
  six landings off by the same constant. All seven hang off one `clock0`, stamped in
  `showRainbow` next to the line that starts the sound.

- **📈 Pulse → flatline + 🧠** (tile #15 `15_flatline.mp3` → `pulse` / `pulse/stop`,
  `showPulse`): dim + green graph paper, then `ecg_line.png` stretched over the screen
  and uncovered by a mask growing left → right in 5.392 s, timed so the two R spikes
  land on the clip's two beats. Since 2026-10-01 a **🧠 drives the trace** (Victor: "the
  green line is the trail the brain leaves"): it rides the mask's edge — x is the edge,
  y is the line there — so the line appears behind it. `PulseBrain.penPath` was traced
  off the PNG at the **leading end of each stroke**, not a per-column average: on a QRS
  stroke one column of the PNG covers ~1000 px of line, so an average would put the brain
  mid-stroke while the mask has already uncovered its tip. The brain is a sibling of the
  ECG layer, not a child, or that layer's mask would hide it; it fades and dies with the
  rest, in both the self-stop and `_stopPulse`.
  **☠️ When the line goes flat** (`PulseBrain.flatlineStartX`, ≈ 3.03 s in), a skull
  fades in beside the brain `skullDelay` = 0.3 s later. It is a sublayer of the brain, so
  it rides the flatline with it and needs no cleanup of its own.

- **💓 Heartbeat + 🐶 dog / 🐱 cat** (tile #13 `13_heartbeat.mp3`, `showHeartbeat`): the built-in
  Retina is captured and redrawn full-screen, then **bulged under the cursor** in a
  lub-dub keyframe, twice per cycle, with the lens **glued to the live mouse at 20 Hz**
  and the capture underneath it **retaken 4×/s** — the screen beats wherever the cursor
  is now, over a picture that is at most 250 ms old. See **the live refresh** below;
  until 2026-09-19 both were frozen at press time.
  Until 2026-08-27 the beat was a whole-screen `transform.scale` 1.0 → 1.30 → 1.0
  pivoted on the pointer, and that put the *largest* displacement where nobody is
  looking: a corner 1500 pt from the pivot swept ~450 pt per thump, so the periphery
  lurched while the thing under the cursor barely moved — dizzying rather than alive.
  It is now a **`CIBumpDistortion` in `imgLayer.filters`** (`HeartbeatBump`): a convex
  lens whose **diameter is three fifths of the screen height** (`diameterFraction` = 0.6,
  so r ≈ 335 pt on the Retina — a 670 pt disc). The size has been asked for four
  ways and the *units* moved each time, which is the part worth remembering: it began as
  "those 10% of the screen under the mouse", an **area** (πr² = fraction·W·H, ~248 pt);
  on 2026-08-27 Victor asked for it **twice as big — the size, not the amplitude**, and
  the size of a disc is how wide it reads, so the radius doubled and the area quadrupled
  to 40% / ~496 pt; on 2026-09-06 he pinned it outright as **half the screen height**;
  on 2026-09-09 he asked for **20% larger — again the size, not the amplitude**, so the
  diameter went 0.5 → 0.6 of the height (the area, which nobody was asked about, grows
  44%); on **2026-10-01** he asked for **double the radius and 30% more magnification**, so
  `diameterFraction` 0.6 → **1.2** (r ≈ 670 pt on the Retina — the disc is now taller than
  the screen) and `peakScale` 0.5 → **0.65**, the first time the amplitude itself moved (on **2026-10-05** it was cut to
  **two thirds** of that, 0.65 → ≈ **0.43**, lens size untouched). The
  🐶/🐱 were pinned in place by the same request ("câinele tot acolo ca poziție"): they now
  stand off `companionRadius(in:)`, which keeps the old 0.6, and the bigger bulge simply
  beats *under* them (their stage sits above `imgLayer` and the recapture excludes the
  overlay). The height anchor is strictly better and is why the area formula is gone: a share of
  the *area* is a share of W·H, so the same lens grew and shrank with the aspect ratio
  of whatever display it landed on, where a share of the height reads identically on the
  retina, the projector and the wide external. `inputScale`
  stayed at 0 → 0.5 → 0 across the first three resizings — it is relative to the radius,
  so a lens of another size bulges by the same factor over that distance, bigger or
  smaller but never punchier — driven by a keyframe animation on the
  `filters.bump.inputScale` key path — which is why the filter is installed with a
  `name`. Outside its radius the filter is the **identity**, so the periphery is not
  merely moved less, it is not moved at all; what is left of the old zoom is a 2%
  `breatheScale` pivoted at the *centre* (~17 pt of corner travel, versus 270), on the
  same `beginTime` so the two halves cannot drift apart. Measured on screen, not
  assumed: CoreAnimation resolves filter coordinates in **layer points and compensates
  for `contentsScale`**, so the same numbers land identically on a 1x and a 2x display.
  Past `inputScale` ≈ 0.7 the middle of the lens stretches into a fisheye smear. **Driven from the
  routed `/sound/play` path** (`onSoundPlay`), like the radar, and
  therefore **out of `SoundEffectMap`** so the press cannot fire it a second time. That
  is what makes it land: the visual used to come off the press while a *separate* HTTP
  request started the audio, and the pulse clock then started from whenever the async
  `screencapture` happened to return — so every zoom sat a few hundred variable ms
  behind its thump. Sound and visual now share one origin, `clock0`, stamped the moment
  the clip is handed to `playTabletSound` (plus `btComp`, which is warm-up silence that
  really does delay the audio). The second half of the fix is **which part of the zoom
  lands on the beat**: the eye reads the *peak* as the hit, so a cycle begins `rise`
  seconds BEFORE its onset and tops out exactly on it — starting the rise on the onset,
  as it did, puts the peak half a pulse late and reads as lag even off a perfect clock.
  `heartbeat_beats.json` holds the **rising edges measured off the clip itself** (20 ms
  RMS envelope, `[lub, dub, lub, dub …]`, 9 pairs), and each pair is now played at its
  own onset instead of on an imposed uniform period. Each cycle's callback is armed
  `heartbeatArmLead` (60 ms) early and only hands CoreAnimation an animation whose
  `beginTime` is already the exact instant, so main-thread jitter never reaches the
  screen; deadlines are absolute and independent, so a beat whose moment has already
  passed is **skipped rather than fired late** — one missing thump is invisible, a whole
  timeline shifted behind the audio is the ugly part. A press **preempts** a running
  heartbeat (`cancelIfRunning`) rather than being swallowed: being swallowed would
  answer the tablet with "no sound" and send it back to local playback, and restarting
  is what `playTabletSound` does to the audio anyway. Since 2026-08-26 a **chihuahua rides on top of it** (`heartbeat-dog.png`,
  `makeHeartbeatDogLayer`), sized to **two thirds** of the aspect-fit of **half the
  screen** (`heartbeatDogScale` — filling that half outright made the dog the subject and
  the beating screen its backdrop, which is the wrong way round). That function decides
  the dog's *size* only; where it stands is settled entirely by the placement below,
  before the first frame is drawn. The asset is the source photo with its background
  flood-filled from the corners to **real alpha** (not a coloured box), so the pulsing
  capture shows through around the fur. **Which photo matters more than the fuzz value**:
  the first attempt cut the dog out of a white studio shot, and a chihuahua's pale ear
  fades into white so gradually that no single threshold separates the two — 10 % chewed
  notches out of the ear, and dropping to 2 % (which spared it) left behind the very
  background it was there to remove. The shot actually shipped sits on flat lavender
  (`#A3ABCF`), nowhere near cream fur, so **8 % is clean at the edges *and* nowhere near
  the ear**. It is **not mirrored**: this photo already faces the way the effect needs
  (muzzle pointing right, i.e. into the screen from the left half) — the flop the
  white-background version needed was a property of that framing, not a rule.
  The dog is a **sibling of the capture layer, not a child**: the pulse animation is
  added to the capture alone, so the screen bulges while the dog beside it stays undistorted.
  Both live inside a **container**, and it is the container that goes into
  `activeEffects` — one tracked unit, so `stopAllActiveEffects()` and `trackEffect`'s
  auto-cleanup tear the pair down together instead of leaving a dog behind. The
  container is also what the debounce and every re-entrancy guard compare against
  (`activeEffects["heartbeat"] === container`), including inside `scheduleHeartbeatPulses`,
  which still animates the capture layer but validates the container. The dog carries **no sound of its
  own** — the whole effect is scored by the one clip the same call started.

  **🐶 It keeps the beat company** (`watchHeartbeatDog` + the pure, unit-tested
  `HeartbeatDogFollow`). **This rule inverted on 2026-09-06 and the file was renamed**
  — until then it was `HeartbeatDogFlee` and the dog *bolted* to the half of the screen
  the cursor was not in. That joke stopped working once the projector is generally
  zoomed in around the beat: the far half is precisely the part of the screen the room
  cannot see, so the dog was reliably off-frame. Now it is glued to the beat, parked
  right up against the pulsing lens, facing the pointer, and it **moves along whenever
  the pointer does** — vertically too, which is the genuinely new half.

  **It stands 30 % inside the clearance** (`HeartbeatDogFollow.closeness` = 0.70, Victor,
  2026-09-10). Everything below still computes the strict "ear exactly on the circle"
  placement; `closeness` then multiplies that one distance (`want` = radius + margin), so
  the sideways gap and the sink-below-the-beat credit shrink together and the placement
  stays one consistent, if smaller, circle. The ear now **overlaps** the lens, which was
  the previous rule's one inviolable no: it is affordable because the lens is a
  *distortion*, not a drawn disc — its outer ring barely moves a pixel, so an ear a few
  tens of points inside the radius covers nothing the room was watching, while the strict
  placement read as a dog standing politely aside from the beat instead of leaning into
  it. Two knock-on effects: the emergency sidestep below is now unreachable even against
  the 435 pt stress lens (the seam case that used to spend past the budget no longer
  does), and the shortfall test in `facePoint` gained a hair of slack — the placement aims
  at exactly `want`, so an exact hit lands on that boundary and rounding alone used to
  decide whether the dog sank a whole ear for nothing.

  **The face, not the box, is what gets parked.** The placement is written around one
  point measured off the asset — `faceFracX` 0.60 / `faceFracYFromTop` 0.15 — and the
  clearance around another, `headSideFracX` 0.86, the ear tip, which is the outermost
  part of the head and therefore what actually has to sit on the circle (the muzzle
  stops around 0.72). Both come off the alpha channel at a 60/255 threshold, not
  eyeballed. The chest lower down is wider still (0.99) but sits ~400 pt below the face,
  where the lens circle has already curved away by more than the extra width — checked,
  it clears.

  **Height is decided before the horizontal, and it is pinned at the bottom.** The face
  rides at the cursor's own height, but the **bottom edge of the photo is never lifted
  off the floor of the screen** — it may go below, never above (Victor, 2026-09-06,
  `bottomAnchoredFaceY`). The photo is cropped at the chest, so a gap underneath turns a
  dog leaning into frame into a sticker floating in mid-air, which is the whole thing the
  bottom-aligned framing exists to avoid. So a beat low on the screen leaves most of the
  dog below the frame, and a beat high on it does not lift the dog at all.

  That last case is not the dog going passive, though — it is what lets it get *closer*.
  The clearance constraint is a circle, and standing below the beat already pays part of
  it, so the horizontal only has to make up the difference: pinned to the floor under a
  beat near the top of the screen, the dog slides in until it is almost directly
  underneath, looking up at it, instead of holding station off to one side. Only the drop
  **below the cursor** counts — while the ears are still above it the near edge runs
  through the cursor's own height and the horizontal gap has to carry the whole radius.
  (Getting that wrong is the one bug this had: crediting the sink as a delta on top of a
  `below` that was clamped at zero silently lost exactly one ear's worth of drop, and the
  stress sweep caught it.)

  **The ordinary placement is the sidestep**, on a budget: the dog's *back* may hang off
  the outer edge of the screen by up to `maxBackOverflow` = 25 % of the box, because a
  cropped rump is a cheaper failure than a face dragged away from the beat. If the frame
  eats even that, two fallbacks in order — **sink** further below the beat (free, the
  bottom edge is open; it stops only at `faceFloorFraction`, where the face itself would
  go out of sight), then **step sideways past the budget**, with the face staying inside
  the frame as the only hard stop. Covering the beat *wholesale* is still the failure
  worth paying to avoid — the dog is a **sibling** of the capture layer, so it never
  pulses, and a dog parked over the middle would just hide the one part of the screen the
  projector is zoomed into. Since the lens shrank to half the screen height, and more so
  since `closeness`, neither fallback is reached on the retina and the dog stays well
  inside its budget everywhere; the tests keep them honest by re-running the whole cursor
  sweep against the old 435 pt lens as a stress case.

  Mechanics worth knowing before touching it: the overlay panel is **click-through and
  receives no mouse events at all**, so the cursor is *polled* (`NSEvent.mouseLocation`,
  20 Hz) for exactly as long as the effect lives, and the timer cancels itself the moment
  this is no longer the active heartbeat, so a stop-all never leaves it running. Every
  move is a 160 ms eased slide of both x and y onto the computed placement.

  **The side is decided once and then kept** (Victor, 2026-09-09). The first poll asks
  `shouldBeOnRight` the way it always did — the half of the screen the cursor is in
  picks the roomier side, and the 4 % dead band decides a cursor sitting on the seam
  (`wasOnRight` is false there, so dead centre puts the dog on the left) — and that
  answer stands for the rest of the run. Re-deciding it on every poll is what used to
  send the dog **leaping over the beat** whenever the pointer crossed the midline, and
  on the projector that read as a glitch, not as a joke. The leap went with it:
  `HeartbeatDogFollow.apex` / `hopDuration`, the mirror at the apex and the cursor
  freeze that stopped a mid-flight re-aim are all gone, and `minStep` is the only
  motion rule left. What remains is the follow — the dog stays on the same side of the
  pointer and trots after it wherever it goes.

  **🐱 Every other run it is a cat instead** (Victor, 2026-09-11). `HeartbeatCompanion`
  alternates the beat's companion run to run — run 1 the dog, run 2 the cat, run 3 the
  dog — in memory only: the toggle is a `static var`, not a `UserDefaults` key, because a
  restart beginning again at the dog is the correct cold start, not a bug. It is **the one
  place the choice is made**; `showHeartbeat` asks once and wires up whichever it is told.

  The cat began (2026-09-11) as the dog's opposite: it **has no long neck**, so it did not
  follow anything — parked in the far bottom corner for the whole beat. That lasted until
  2026-09-14, when Victor asked for it to **translate the way the dog does** and to keep a
  **similar distance to the beat**. The file is now `HeartbeatCatFollow` and the cat polls
  the mouse on the dog's own timer (`watchHeartbeatCat`, 50 ms, 0.16 s eased slide,
  `HeartbeatDogFollow.minStep`). What is left of "no long neck": the cat never rides up to
  the cursor's height, it stays flat on the floor and only walks sideways. It is a
  **sibling** of the capture layer (so the lub-dub never bulges it, the dog's reason) and a
  sublayer of the tracked `heartbeat` container, which means the container's own self-stop
  is its self-stop too — and the timer stops itself as soon as that container is no longer
  the active heartbeat.

  - **Which side** — `onRight` gives the cat the half the mouse is *not* in, so it leans
    in from the roomy side rather than standing on the pointer. Read off the same `anchor`
    the first lens centre uses, i.e. the cursor as it was before the capture, so the cat is
    already in place before its first frame. On the beat's right the layer is **mirrored
    about its own centre** (`facing`). Decided **once** and then kept — `makeLayer` hands
    the side to the watcher rather than letting it ask again, because the mirror is baked
    into the layer: a mid-effect switch would be a cat flipping *and* teleporting across
    the beat in one frame, the dog's 2026-09-09 glitch exactly.
  - **How far from the beat** — the cat's near **top corner** stands on the dog's own
    circle: `nearGap` = `(lens radius + clearMargin) × closeness` = `(r + 18) × 0.7`, read
    off `HeartbeatDogFollow` rather than copied, so "a similar distance" stays similar
    instead of drifting. Under the lens radius on purpose — the corner leans *into* the
    ring, where a `CIBumpDistortion` barely moves a pixel. And the dog's trade comes with
    it: **standing below the beat already pays part of the clearance**, so a beat high on
    the screen lets the cat walk in almost directly underneath it, while a beat down near
    the floor pushes it out to the full gap. Where the two part company is the failure
    case — the dog may hang its rump off the screen rather than give up the distance, the
    cat may not: **the frame wins**, and a beat close to the cat's own edge simply parks it
    flush in the corner it used to live in.
  - **How big** — aspect-fit inside **half the width by half the height (a quarter of the
    screen's area)**, then taken down by `scale` = **1.05**. The unscaled fit put a cat
    690 pt wide in the corner and it read as the subject rather than as company for the
    beat — `heartbeatDogScale`'s lesson, learned again one corner over. It spent a few
    minutes at **1.4** on 2026-09-14 ("de două ori mai mare") and came straight back ("și
    să fie totuși 2x mai mică"): at 1.4 the cat is 1098 pt wide on the built-in panel and
    cannot both stay on screen and stay off the lens. **The follow is what the size was
    really buying** — a cat that walks over to the beat does not need to be huge to be near
    it. **1.5× on 2026-09-19** ("make the cat one point five X larger") took 0.7 → **1.05**,
    deliberately stopping half way to the 1.4 that was rejected — and what makes the extra
    size affordable is the live refresh below: the screen under the cat keeps moving now, so
    a bigger silhouette no longer covers a frozen picture. The asset's 1.40 aspect is
    squarer than the box on any wide screen, so **height** is what binds: on the 1728 × 1117
    built-in panel the cat measures **824 × 587** (logged on every run with its starting x),
    and on the 1512 × 982 the heartbeat tests use as their fixture, ≈ 724 × 516.
  - **How low** — sunk by `sinkFraction` = **9 % of its own height** below the floor of
    the screen, and never anything else: the beat's height moves the cat sideways, never
    up. The GIF's tail sweeps the bottom of its own frame, and a cat sitting exactly on the
    edge reads as a sticker laid on the desktop; letting the tail run off the edge puts it
    *in* the room. **The clipping is the effect**, not a placement to clamp back up — the
    opposite of the dog's hard "bottom edge never lifted off the floor" rule, which exists
    because the dog's photo is cropped at the chest.

  The chosen side and the resulting frame are logged on every run, so a screenshot is
  never needed to tell which side it took or how far in it tucked.

  **The asset is `scared_cat.gif` in `EffectsConfig.assetsDir`** — a downloaded GIF, so it
  is *not in this repo*, same rule as `brother_full.gif`. Drop it there or the cat's turn
  quietly becomes the dog's, with one `info` line naming the directory. It is stored
  **pre-cropped**: the download was a 500 × 500 canvas whose subject occupies only
  486 × 346, and the empty margin is not free — aspect-fitting the untrimmed canvas would
  shrink the cat by a third and float it above the corner it is supposed to sit in. The
  crop is the union alpha bounding box over all 30 frames (`magick … -coalesce -crop
  486x346+5+96 +repage -dispose Background -layers OptimizeTransparency`), done once
  offline rather than at load time. Frames are decoded once and cached by file
  modification date, so replacing the GIF is picked up without a rebuild.

  **The live refresh** (`watchHeartbeatScreen`, 2026-09-19). Until then the effect froze
  two things at press time and it showed: the lens was re-centred once per lub-dub pair,
  at the moment that pair was *armed*, and the screenshot under it was taken once and
  never again. Moving the mouse mid-beat therefore left the bulge sitting where the
  pointer had been ("even if I move my mouse, the bump stays on the same place"),
  magnifying a picture of a screen that had since moved on. One timer now fixes both, on
  **two deliberately different clocks**:

  - **The lens, every 50 ms** (`heartbeatDogPollInterval`, the companions' own poll).
    Moving a `CIBumpDistortion`'s centre is a filter parameter, not a redraw of anything,
    so there is no reason to make the magnifier lag the hand. Set with actions disabled —
    the bump *is* the pointer's mark on the screen, and a lens easing in behind the mouse
    reads as lag rather than as weight. Safe mid-swell: `inputCenter` and the animated
    `inputScale` are different key paths on the same filter.
  - **The picture, every 250 ms** (`heartbeatRecaptureInterval`) — the 4 fps that was
    asked for. Not a frame rate anybody watches; it is the rate at which the content
    stops being stale, and a full-screen capture is the expensive half. One capture is in
    flight at a time and a tick that finds the previous one still running skips its turn
    rather than queueing behind it.

  **A refresh capture has to exclude our own overlay**, and that is the whole reason it is
  not `captureBuiltInDisplay()` on a timer. By then the overlay is showing the *previous*
  capture, so a plain screenshot would photograph the effect's own output — a bumped
  screen inside a bumped screen, one level deeper every 250 ms. `screencapture(1)`, which
  the **first** capture still uses (at that instant the overlay is empty, so there is
  nothing to leave out), cannot exclude a window. `CGWindowListCreateImage` could, via
  `.optionOnScreenBelowWindow`, and was the obvious answer right up until **macOS 15
  obsoleted it** — it is a compile error now, not a warning. What replaced it is
  **ScreenCaptureKit**: `SCContentFilter(display:excludingWindows:)` over the
  `OverlayPanel`'s window id, cached for the process because that filter is *live* —
  built once, it keeps excluding our panel while still picking up every window that opens
  afterwards. `captureScreenExcludingOverlay` answers **nil rather than a fallback
  screenshot** on macOS 13, without Screen Recording permission, or when our panel is
  missing from the window list: "cannot exclude the overlay" has to mean "do not
  capture", and the caller keeping the frame it has is exactly the pre-2026-09-19
  behaviour. Every failure mode degrades to "the screenshot is frozen again".

  **The pointer is hidden for the whole beat** ("the mouse should not be visible during
  this animation"). It is a consequence of the follow, not just taste: an arrow parked on
  top of the bulge it is itself causing looks like the arrow is what got magnified. The
  hide uses the same `SetsCursorInBackground` arm as 😱 fear (our overlay is never the
  frontmost app, so `CGDisplayHideCursor` alone would do nothing), and
  `cfg.showsCursor = false` keeps one out of the captures too. Because
  `NSCursor.hide()/unhide()` are **counted**, a double release would cancel somebody
  else's hide — so the hide is a `HeartbeatCursorHide` box that can be opened once, by
  whichever of the three teardowns gets there first: the follow timer noticing the effect
  is over, the capture completion finding itself preempted, or an absolute backstop at
  `totalDuration + 1 s` for the run where the capture never returns and no timer is ever
  armed.

- **🔍 Magnifier** (tile #6 `06_copyright_cartoon.mp3` → `magnifier`,
  `showMagnifier`, geometry and artwork in `MagnifierGlass.swift`): the tile is the
  **Pink Panther** theme and its artwork is Inspector Clouseau stooped over a
  magnifying glass, so the desktop gets the glass. **The real pointer is hidden
  while the glass is up** (2026-10-08 — the lens IS the pointer; the arrow sitting
  in the middle of it was noise): hidden when the wheel/click capture arms,
  released when it disarms, which every exit goes through, with the heartbeat's
  release-once box so a double stop cannot cancel another effect's hide. **2026-10-13,
  the arrow was back over the lens** at a meetup. Two changes: `SetsCursorInBackground`
  is now set before *every* hide instead of once per process (a long-running process
  on an evening of projector reconfigurations), and near a screen edge (100 pt, the
  menu bar / Dock band) the follow tick re-hides at 4 Hz, and for 2 s after leaving.
  That is `ShareZoom`'s policy, and the box counts every extra hide and undoes them all.
  **Verify with ScreenCaptureKit `showsCursor = true`, never `screencapture -C`**:
  the latter draws the arrow even while it is hidden, which made the hide look
  broken for every effect, 🔥 included. It rides the pointer for the
  length of the clip (~37.8 s, measured off the mp3; `magnifierFallbackDuration`
  when the audio is not on this machine) and magnifies **only what is inside its
  lens** — everything outside the rim is the untouched desktop, not a less-zoomed
  one. That is the whole difference from the 💓 heartbeat, whose
  `CIBumpDistortion` bulges the screen itself; this lens is a flat **2×…6×**
  (`MagnifierGlass.zoom`, which is also `minZoom` — the wheel, below), the same
  factor everywhere inside the glass, the way looking through a real one works.
  **Size: the lens is two thirds of the screen height** — 745 pt on the retina,
  so the glass shows a ~372 pt square of desktop, a good handful of lines of
  code. It was born a third (Victor, 2026-09-22: *"cam la o treime din înălțimea
  ecranului"*) and **doubled the same day** (*"trebuie să fie de două ori mai
  mare"*): from the back of the room a third of the height is a prop you notice,
  not a lens you can read through. Doubled as the **diameter**, not the area —
  "twice as big" about something on a screen is how wide it looks, and doubling
  the area would have grown it by 1.41, visibly short of the ask. The **zoom
  stayed at 2×** on purpose: a bigger lens was asked for, not a closer one, and
  raising both would have shown the same few pixels twice as coarsely.
  A fraction of the **height** and not of the area, for `HeartbeatBump`'s reason:
  a share of `W · H` grows and shrinks with the aspect ratio of whatever display
  it lands on. Every other number in the prop is a fraction of that one diameter,
  so resizing the lens moved the rim, the collar, the handle and the glare
  together — the doubling is one constant, `MagnifierGlass.diameterFraction`.
  At this size the drawn canvas (~1300 pt square, since the handle leaves at 45°)
  is taller than the screen, so with the pointer low and to the right the handle
  runs off the edge. That is the prop behaving like a prop and nothing clips it:
  the container is unmasked, only the window bounds cut it off.
  **The glass is drawn, not photographed** — a `CGImage` built at the overlay
  screen's backing scale: chrome rim with a black cartoon outline inside and out,
  a metal collar, a tapered wooden handle hanging down-right at 45° (the way the
  inspector holds it on the tile), and one diagonal glare streak at 16 % white.
  Two things about the drawing are load-bearing. The middle is **transparent** —
  it is the hole the magnified desktop shows through, so anything filled in there
  hides the effect behind its own prop (`testTheMiddleOfTheLensIsTransparent`) —
  and the handle is drawn **clipped out of the glass disc**: it is tucked a few
  points under the rim so no seam shows, which puts its square shoulder across
  the inner circle, where it read as a dark sliver floating inside the lens.
  **Three layers:** a round clip layer (`cornerRadius` = the glass radius,
  `masksToBounds`) holding the screenshot scaled 2× and slid until the pointer's
  spot sits dead centre (`MagnifierGlass.shotFrame` — the one piece of arithmetic
  that is easy to get backwards, so it is pinned by a test at four corners of the
  screen); the drawn glass above it, hung off its own lens centre via
  `anchorPoint` (`lensAnchor`), so **one position drives both** and the entrance
  scales about the glass rather than about the far end of the handle; and a
  container so one `stop-all` takes the pair away.
  **Two clocks, the heartbeat's pair and for its reasons.** The glass is put back
  on the pointer at **20 Hz** — the overlay is click-through and receives no
  mouse events at all, so `NSEvent.mouseLocation` is polled — instantly, with
  `setDisableActions`, because a magnifier easing in behind the hand reads as lag.
  The picture *under* it is retaken at **4 fps** through
  `captureScreenExcludingOverlay`, which must exclude our own panel or the lens
  photographs its own output, one level deeper every 250 ms. Captures never
  overlap and a nil answer leaves the current frame alone, so every failure
  degrades to "the view is frozen", never to an empty lens. The **first** capture
  is the plain `screencapture(1)` one, taken while the overlay is still empty —
  and the container is only added to the host layer once it comes back, so the
  glass never appears over a hole. It is tracked before that, as the debounce
  placeholder a re-press preempts.
  **A click puts it away, the wheel zooms inside it** (2026-09-22). Both
  gestures are *taken away* from the app underneath by one `CGEventTap`
  (`startMagnifierInputCapture`) — the same bargain as the 🔥 fire's tap and for
  the same reason: the overlay panel is click-through, so without a tap the
  click that was meant to dismiss the prop presses a button behind the lens, and
  the notch that was meant to zoom scrolls Victor's editor out from under the
  very thing he is pointing at. A global `NSEvent` monitor can only watch that
  happen; a tap can consume. The click's `up` is swallowed with its `down` —
  delivering the up alone hands the app below half a click.
  The click puts away **the glass and the music together** (Victor, 2026-09-23 —
  it used to leave the Pink Panther playing, and a theme with no inspector on
  screen is a joke without its prop). `SoundManager.stopWherever` with the
  magnifier's own file, so it fades whichever player holds it — the tablet's
  routed one or this Mac's pool — and never an unrelated tile.
  **The wheel's floor is the glass the room already knows** (Victor: *"zoomul
  merge însă între limite (minim cât e acum)"*) — `minZoom == zoom`, so scrolling
  down can only bring the lens back to how it dropped onto the pointer, never to
  a pane of plain glass that magnifies nothing. The ceiling is **6×**: a 124 pt
  square of desktop, three or four lines of code, and still crisp because the
  capture comes off a retina at 2 device pixels per point, so 6 point-times is
  only 3 native-times. One notch is a **factor** (`zoomStep` 1.15, the whole
  range about eight notches apart), not an addend — a dial that adds a constant
  feels coarse at the bottom of its range and sluggish at the top. The trackpad's
  continuous pixels are accumulated into notch-sized steps so a two-finger flick
  doesn't cross the range in one gesture. ⌘-scroll is passed through untouched:
  `EventTapManager` turns it into terminal font zoom, and eating that for 38 s
  would look like the shortcut had broken.
  The wheel **only writes the number**; the 20 Hz follow tick is what paints it,
  out of the same `shotFrame` call that keeps the lens on the pointer. One writer
  for `shot.frame` — a second path that also set the frame would have to
  re-derive the pointer, and the two would disagree for a frame on every notch.
  The tap is armed *with* the effect, before the first capture (a click during
  those couple of hundred ms means "not this one" just as much as a click a
  second later does), and disarmed by **whichever teardown gets there first**:
  `stopMagnifier`, the follow timer noticing the glass is gone (within one tick,
  and not when a re-press has already armed a tap of its own), or the capture
  completion finding itself preempted with nothing to replace it. A flag the tap
  thread reads (`_magnifierIsLive`) is the belt for the event already in flight —
  `activeEffects` is a dictionary mutated on main and has no business being read
  from a tap callback.
  It **self-terminates at the clip's length** (lifecycle rule) with a 0.4 s
  lift-off timed from the press, not from the capture; `/effect/magnifier/stop`
  (the tablet's `/sound/stopped`) is the polite exit and fades the same way.
- **🚪 FBI knock** (tile #64 `64_fbi.mp3`, `showFbiKnock`): the built-in Retina is
  captured and redrawn full-screen, then **shoved 7% larger on each of the three door
  bangs** before the FBI starts shouting; the capture holds for the rest of the clip and
  fades out with it. The whole effect is that sync, and until 2026-09-09 it had none:

  - **The onsets were stale.** The knock times were hardcoded at 0.406 / 0.615 / 0.813 s.
    Re-measured off the clip (22 kHz, low-band envelope in 10 ms windows) the bangs attack
    at **0.022 / 0.227 / 0.430** — the *same three bangs at the same 0.205 s spacing, plus
    a constant 0.383 s*. That constant is the leading silence the clip was re-cut without;
    the numbers never followed it, so every lurch landed a third of a second late.
    `fbiKnockOnsets` now says so in one place: **re-cutting the clip means re-measuring it.**
  - **Sound and visual had no common clock.** It was a press→`SoundEffectMap` visual while
    a *separate* HTTP request started the audio, and the knock clock started from whenever
    the async `screencapture` returned. Same disease the heartbeat and the
    radar were each cured of, and the same cure: **driven from the routed `/sound/play`
    path** (`onSoundPlay`) and therefore **out of `SoundEffectMap`**, so one call owns both
    halves and they hang off one `clock0` (plus `btComp`, the Bluetooth warm-up silence
    that really does delay the audio).
  - **The audio waits for the capture** — the one thing this effect does that the heartbeat
    does not. The first bang is **22 ms** into the clip, sooner than any capture can return,
    so starting the sound at press time would spend that bang on an empty overlay no matter
    how good the clock was. `showFbiKnock` therefore tracks a contents-less (invisible)
    layer immediately — so a second tap is debounced and a stop-all still reaches it — and
    plays the clip in the capture's completion. It answers the tablet with the clip length
    up front; the tracked life adds `fbiCaptureAllowance` (0.9 s) to cover the slide.
  - **The peak lands on the bang**, not the start of the rise (the heartbeat's lesson), and
    all three bangs are **one keyframe animation with an absolute `beginTime`** rather than
    three `asyncAfter` + `CATransaction` pairs — which put main-thread jitter straight on
    screen. Rise is eased-out and clamped per knock so it can never start before the clip
    does (the first one snaps in 22 ms); fall is eased-in over 130 ms.

  The overlay's life also stopped overrunning the audio: it was pinned at 3.3 s against a
  1.95 s clip, so the desktop sat frozen under a silent screenshot for 1.35 s. It now
  reads the clip's real length and fades out on its last 0.3 s.

- **💀 Skull boom** (tile #39 `39_skull_boom.mp3` → `skull-boom`, `showSkullBoom`,
  built by `SkullBoom`, 2026-10-08): the TikTok/Shorts "skull edit". The clip
  opens on 0.5 s of muffled bass; the desktop trembles with it, and
  **on the drop (0.5 s into the clip)** a skull's cranium blows off (cloud and
  shards grow out of the crack, the jaw drops, bone pieces fly) on a white
  blow-out with a 1.32× punch-in, zoom blur, a 70 px shake, a giant blurred ghost
  of the skull flying outward and white light rays fanning from it. The screen
  then stays milky and drained of colour while ~40 smoke puffs clear **in
  patches, edges first and the middle last**, the camera creeping in a further
  7 %; the skull floats with a pulsing glow — fully opaque for 1 s after the
  boom, then settling at 70 % opacity so the desktop shows through — and fades
  out slowly (2 s) while the drop keeps playing (the clip is 7.5 s, the visual
  ends ~0.2 s before it; a 3.76 s cut that stopped before the male voice and a
  voice-removed version were tried and dropped), and
  the camera glides back to exactly 1× over the last 2.4 s (0.8 s at first:
  too abrupt), unwinding with the tremor's fade, before the capture
  fades off the live desktop (a snap from ~1.1× to 1× was the first version's
  ending). An intact 💀 that slammed in and trembled before the boom went the
  same day, with the sung build-up it played over: Victor wanted the tile to
  start at the bass drop.
  **The desktop behind stays live**: re-photographed every 0.25 s (chained, the
  display minus our own overlay — the heartbeat's `captureScreenExcludingOverlay`),
  colour and grey copies swapped without an implicit fade; only the zoom-blurred
  copy keeps the first capture (it shows ~0.3 s, under the white). **The tremor
  never stops** while the skull is up — 2.5 reference px, 4 Hz, **side to side
  only**, so the text underneath stays readable (a 7 px all-directions version was
  too violent) — and dies only with it, over the final fade; the black backdrop fades out with the
  camera's glide home so the last of it cannot flick a black edge.
  Play-path, the FBI knock's reason: the visual owns the audio. The audio starts
  on the press and the visual's clock is stamped `SkullBoom.visualLead` (0.18 s,
  + Bluetooth compensation) after it. That only works because a press pays for
  the capture and two filters alone (measured: ~60 ms warm, ~225 ms on the first
  press of a run); the art and everything derived from it are built once
  (`SkullBoom.statics`, warmed at launch). A late start costs the first frames of
  the tremor, never the boom — the animations hang off absolute times.
  The clip is the Shorts' own music, found by Shazam and cross-correlation:
  "Sonne (Best part) (Slowed to perfection)" (a slowed Rammstein edit); cut
  points in the `SkullBoom.dropInClip` comment. Every curve is a function of
  time sampled at 60 Hz into keyframes. The art is not in the repo:
  `assetsDir/skull-boom/{whole,base,jaw,blast}.png` (the exploded skull cut into
  layers on one 421 px canvas) and `shard1…3.png`; without them the tile plays
  its sound and logs. `/effect/skull-boom` runs it silently.
- **🔥 Phoenix** (tile #34 `34_phoenix.mp3`, a silent placeholder → `phoenix`,
  `showPhoenix`, since 2026-10-08): a 10 s video of a fire phoenix flapping on
  black, keyed to transparency by luminance (black → transparent, flames opaque,
  glow and sparks in between, below 7 % = compression noise = transparent) and
  **the bird itself solid**: alpha is a steep smooth curve of luminance (0.06 →
  0.38, γ 0.7), so the flames are opaque and only the dark glow fades — a mask
  forcing the bird's inside opaque left a dark band round the wings, a gentle
  curve left it see-through (`tools/phoenix-matte.py`), and
  shipped as **HEVC with alpha** (`hevc_videotoolbox -alpha_quality`), played by
  an `AVPlayerLayer` fitted to the display and **sitting on its bottom edge** (a
  centred 16:9 fit on the 16:10 display left a band under it and the bird rose
  out of a line above the bottom of the screen) on the zoom stage — 240 frames as
  images would have been hundreds of MB. **Colour premultiplied**: straight
  colour came out pale with light halos round every spark. The sound is the
  video's own (wing beats, fire), normalised to -14 LUFS, through `playClip` at
  the board's volume; 0.35 s fade in, 1 s fade out, the tile lit for the
  video's length (`phoenixDuration`). Assets in `assetsDir`
  (`phoenix-rising.mov`, `phoenix-rising.mp3`); without them the old APNG
  phoenix rising with the bundled cry runs instead (`showPhoenixLegacy`).
- **🚪 Dark door** (tile #25 `25_dark_door.mp3` → `dark-door`, `showDarkDoor`): the built-in
  Retina is captured and then **punched IN on each of the seven knocks**, each punch holding
  its new level until the next one takes it further — 1.09× compounding seven times to
  **1.83×** — then holding under the door's decay and fading out on the clip's last 0.3 s.
  This is the difference from the FBI knock next door, which *shoves* the screen 7 % and
  lets it straight back on every bang: here the knocks **accumulate**, so the desktop is
  walked in on rather than rattled, which is what "zoom it in FBI-style" actually means.
  Each punch overshoots its new level by 3 % and settles onto it over 85 ms — without the
  overshoot seven compounding steps read as one smooth ramp instead of seven separate hits —
  and, as everywhere else here, **the peak lands on the knock**, not the start of the rise.
  - **Until 2026-09-11 this tile did nothing at all.** `25_dark_door.mp3` was mentioned
    **nowhere** in the app: not in `SoundEffectMap`, not in `onSoundPlay`, not in the effect
    switch. The tile played its clip over an untouched desktop, which is exactly what it
    looked like.
  - **The onsets were measured, not guessed**, the same way the FBI knock's were: decode to
    mono 22 kHz, one-pole 500 Hz low-pass (a knock is a low thump; the door's rattle sits
    above it), RMS envelope in **2 ms** windows, then walk *back* from each peak to where the
    envelope first exceeds **8 % of that peak** — that edge is the attack. Run against
    `64_fbi.mp3` the same procedure reproduces its committed 0.022 / 0.227 to the
    millisecond, which is the only reason these are trusted. They are
    **0.024 / 0.224 / 0.416 / 0.596 / 0.784 / 0.964 / 1.160** — metronomic, 0.18…0.20 s
    apart, in a 1.477 s clip that is silent past ~1.35 s. `darkDoorKnockOnsets` carries the
    method in its doc comment: **re-cutting the clip means re-measuring it.**
  - **It owns its audio and the audio waits for the capture** — the FBI knock's bargain, for
    the FBI knock's reason: the first knock is **24 ms** in, sooner than any `screencapture`
    can return, so starting the sound at press time would spend it on an empty overlay. It is
    therefore driven from the routed **`/sound/play`** path and deliberately **absent from
    `SoundEffectMap`** (the press path would double-trigger it). A contents-less layer is
    tracked up front so a second tap debounces and a `stop-all` still reaches it;
    `darkDoorCaptureAllowance` (0.9 s) covers the slide.
  - **It needs Screen Recording.** Without the grant `screencapture` returns the wallpaper or
    nothing, the punch-ins have nothing to punch, and the clip plays over a live desktop —
    indistinguishable from the old do-nothing behaviour. The failure is logged rather than
    silent (`🚪 dark door: screen capture failed…`), because that is the one thing about this
    effect nobody can tell by looking.

- **🛡️ This is Sparta** (tile #24 `24_this_is_sparta.mp3` → `sparta`, `showSparta`,
  everything else in `SpartaShield.swift`): a bronze hoplite shield with the Λ takes the
  three words as hammer blows, and on the vowel of SPARTA a sun bursts out from behind
  it, so the shield hangs dark in front of two fans of rays turning against each other.
  It won out of four designs prototyped against the clip (2026-11-05: the bare sunburst,
  the shield, a crimson war-film grade, the word as a monument).
  - **The clip plays whole and the first 3.4 s stay empty.** *"Când zice madness nu apare
    nimic"*: the shield fades in over "THIS" (3.46–3.72 s, two thirds there on the onset
    at 3.62), it does not fly in. `/effect/sparta` runs silently, on the same timeline,
    so it too waits 3.4 s.
    Keyframes here fill **forwards only**: a ring's first keyframe is its brightest, and
    the first build filled backwards too, so the rings sat on the glass from the press.
    Victor caught it live. `testNoLayerIsHeldOnTheGlassBeforeItsTurn` pins it.
  - **The beats are measured, in the clip's time:** THIS 3.62, IS 4.26, SPAR- 4.80 with
    the vowel swelling to 5.12, and the loudest onset after the words at 6.06. The visual
    owns the audio (`playPathVisuals`), because a cue this far inside a clip slides off a
    separately-clocked picture. The whole timeline is keyframes sampled at 60 fps from pure
    curves on one absolute clock, stamped when the sound starts.
  - **The silent stretch pays for the drawing.** Sprites are baked per press off the main
    thread after the sound has started (about 60 ms), and nothing is cached: four
    2048 px fans have no business staying resident. The desktop is photographed at 3.2 s,
    before anything is on the glass, and shown only while it shakes (`shakeWindows`), so
    the desktop stays live the rest of the time. No Screen Recording means no photograph,
    and only the shield shakes.
  - **The rings are wide soft waves, not lines.** Victor made them 8.5 × thicker by eye,
    at 0.7 of the opacity (`ringThickness`, `ringOpacity`). At 0.4 they stopped reading as
    rings. They carry the blows on a dark desktop, are only a ripple on a white slide,
    and disappear among the rays on the impact.
  - **The dark bed under the rays (`bed`) is what makes pale gold read on a white slide.**
    Its peak is 0.6, and the desktop is legible again by 8 s.
  - `SpartaShieldTests` pins the empty first 3.4 s and the end before the clip's, and
    `EffectsRenderCostTests.testSpartaRenderCost` measured 1.45 ms a frame at 3456×2234.

- **🎼 Beethoven's Fifth** (tile #51 `51_beethoven.mp3`, `showBeethoven`): the Retina is
  captured and then **lunges at the room three times on the three eighth notes**, each
  lunge bigger than the last and each giving a little of it back before the next, then
  unwinds to its own size on the long note they fall onto — and the whole shape repeats
  on the clip's second phrase. That is the ask literally (Victor, 2026-09-09: *de 3 ori
  din ce în ce mai mare și dând puțin de înapoi de fiecare dată … și se revine*), and
  the music is what it is written against:

  - **The phrases are measured, not counted off a score** (`beethovenPhrases`): mono
    16 kHz, log-envelope flux in 5 ms windows gives **0.305 / 0.410 / 0.520 → 0.650** and
    **3.240 / 3.375 / 3.495 → 3.610**. The eighths are ~0.11 s apart, *faster than the
    concert tempo*, because this is a sound effect and not the symphony — which is
    exactly why counting them off the score would have missed. **Re-cutting the clip
    means re-measuring them.**
  - **The peaks escalate, the retreat is proportional.** `beethovenZoomPeaks` = 1.06 /
    1.13 / 1.22 (1.22 pushes the edges ~190 pt off a 1728 pt-wide frame — a lunge, well
    past the FBI knock's 1.07 shove, because here the zoom *is* the joke). The pull-back
    is `beethovenPullBack` = 45 % **of what that note just gained**, not a fixed scale: a
    fixed one would be a twitch under the first note and a collapse under the third.
  - **The gap is 0.11 s and everything has to fit in it.** 0.06 s of rise leaves 0.05 s
    of retreat; the **peak lands ON the onset** (the heartbeat's lesson), so the rise
    starts `beethovenRise` before it. The third note keeps its peak into the long note
    and unwinds over `beethovenRelease` = 0.45 s — slow next to the punches, because the
    three hits are the motif and this is the fermata under them.
  - **One keyframe animation for all six hits**, on an absolute `beginTime`. Six
    `asyncAfter` callbacks 0.11 s apart would put main-thread jitter straight on screen.
    `at()` skips any keyframe that would go backwards in time, so re-tuning the
    constants can't quietly produce an animation CoreAnimation refuses to run.
  - **Driven from the routed `/sound/play` path** (`onSoundPlay`), out of
    `SoundEffectMap`, and **the audio waits for the capture** — the FBI knock's bargain,
    for the FBI knock's reason: the first hit is 0.305 s in, close enough to a
    `screencapture` round trip that starting the sound first would spend it on an empty
    overlay. The capture then simply sits at scale 1 for the clip's last two seconds,
    which costs nothing: at scale 1 it is pixel-identical to the desktop under it.

- **☢️ Nuke bombardment — the clip, read frame by frame.** Everything below hangs off one
  measurement of `03_explosion.mp3` (3.28 s), so it is worth stating once. The clip is a
  falling-bomb **whistle** followed by the **blast**. The whistle is a clean descending
  tone — 2.80 kHz at 0.50 s down to 2.13 kHz at 1.50 s, narrowband (spectral peak/mean
  30–50×) — and it **stops dead at 1.52 s**, where the sub-400 Hz energy jumps ~20× in
  two 25 ms frames. That step is the explosion; its loudest *sample* is much later, ~2.20 s.
  Two constants come straight off that reading:
  - `explosionBlastOnset` **1.52 s** — where a fireball's first frame belongs.
  - `explosionWhistleForeground` **0.75 s** — the biggest single step in the whistle's
    envelope (1–6 kHz RMS 2.2 → 3.3, +50 %), i.e. the “here it comes”.

  Until 2026-09-02 the full-screen nuke landed on the **peak** (2.10 s in the old code),
  which is why Victor reported it as out of sync: by the time the crescendo peaks the ear
  has been hearing the explosion for two thirds of a second and the picture is visibly
  late. **The eye matches onsets**, so the fireball now starts at `explosionBlastOnset`.

- **☢️ The bomb that falls into it** (`spawnFallingBomb`, `bombFallSpeed`,
  `falling-bomb.png`): a bomb sprite drops from off-screen and its **nose** arrives on the
  impact point at the instant the fireball starts.
  - **One speed for the whole raid.** `bombFallSpeed` is *derived*, never tuned: the big
    bomb has to cross the top edge on `explosionWhistleForeground` and land on
    `explosionBlastOnset`, and those two instants plus the screen fix the speed for every
    bomb in the run. The asymmetry Victor asked for falls out for free — at one fixed
    speed a target high on the screen has less screen to fall through, so **its bomb
    enters later** than one aimed near the dock.
  - **No clipping, no visibility scheduling.** A bomb is simply spawned `speed × fall`
    points above its target, which for anything but a target on the bottom edge is off the
    top of the screen, and the overlay window does not draw what is above it. One linear
    `position.y` animation, run by the window server, is the whole fall.
  - **The nose is the anchor.** The png is trimmed to its opaque box (116×255) and the
    layer's `anchorPoint` is its tip — bottom edge, 52.2 % across, slightly right of
    centre and worth honouring — so `position` *is* the point being bombed and the fall is
    a straight line between two impact points rather than two centres.
  - **Size is a fraction of its own blast** (`fallingBombHeightPerBlast`, 0.11), so “big
    bomb for the full-screen explosion, proportionally smaller for the aimed ones” is one
    number and the two can never drift apart — **except** the full-screen one, which
    `fullScreenBombShrink` (0.5) holds deliberately *below* proportional. Strict
    proportionality is the wrong law at that end: the full-screen blast is ≈2.67× wider
    than an aimed one, so a bomb scaled straight off it fills a quarter of the screen
    height for the whole fall and reads as an object being *lowered* rather than one
    arriving from very far away. `fallingBombHeight(forBlast:fullScreen:)` is the single
    place either size is computed.
  - `bombBlastFrame` / `bombBlastImpactPoint` exist so the bomb aims at the very pixel the
    fireball will cover. Deriving that point from a second copy of the arithmetic is
    exactly how the two drift.

- **☢️ The blast shakes the whole picture** (`BombShake`, 2026-11-04, Victor: the screen
  shakes a little with the explosion and for a bit after). Half a second from
  `explosionBlastOnset`, at most 0.7 % of the screen width (~12 pt), starting from rest on
  the fireball's first frame and dying to exactly zero. Only the full-screen bomb: an aimed
  strike is a small thing happening on the desktop, not to it.
  - **An overlay cannot move the display**, so what shakes is a photograph of the desktop
    laid over the real one, with the fireball on top — the 💀 skull boom's trick without its
    black backdrop or its 4 % zoom. A photograph at rest is pixel-identical to the desktop
    under it, so it comes and goes without a seam, and the sliver a shake opens at the edge
    shows that same desktop. The real pointer stays live on top.
  - **The photograph is taken 0.25 s before the bomb enters** (`captureLead`, so 0.5 s after
    the press), off the main thread. It cannot wait for the blast: by then the bomb is on the
    glass and would hang in the picture as a ghost under the fireball. The price is a
    picture ~1 s old, which only a playing video could give away. It is skipped once a click
    has made the run an aimed one.
  - **One clock.** The fireball's `contents` animation and the shake are added in the same
    transaction with no `beginTime`, so CoreAnimation stamps both with the commit's time:
    the shake cannot drift from the picture, and it has no timer of its own to jitter. One
    additive `position` keyframe animation, the same for the fireball and the photograph, run
    by the window server: no per-frame work and no zoom-stage arithmetic. The offset is a
    fraction of the width each is given, so under a zoom both shake the same on the glass.
  - **Degrades to the fireball shaking alone**: no Screen Recording (checked first, because
    the capture would hand back the wallpaper rather than fail), a failed capture, or one
    that comes back after the blast.
  - **Ends by itself.** The photograph removes itself when the shake does; it is also on
    `_bombBlasts`, so stop-all, a suspend (which goes through stop-all), Escape and a
    re-press take it off with the run, and an epoch check drops a capture still in flight.

- **☢️ Aiming is opt-in, and the screen announces the deadline.** `bombAutoDropDelay` is
  `explosionWhistleForeground`, i.e. **the instant the big bomb clears the top edge**:
  once you can see it falling it is too late to aim, and no one has to be told the rule.
  A press left alone therefore always ends in the full-screen nuke, which also means every
  run owns at least one bomb and ends the same way, through `finishBomb`, rather than
  through an idle timer.
  Since 2026-09-09 the deadline is **enforced, not just announced**: `dropFullScreenBomb`
  raises `_bombBigDropped` and `plantBombAtCursor` bails on it, so once the big bomb is in
  the air no more little ones can be planted under it. Clicks are still *consumed* by the
  tap — the app underneath must never get them — they simply stop making targets. Before
  this, clicking during the fall added aimed strikes that landed after the nuke, tacked
  onto the end of a raid that had visibly already peaked.

- **☢️ The pointer stays the pointer.** The run no longer hides the cursor or rides a grey
  crosshair on it (the old startBombTargeting / revealBombReticle / restoreBombCursor trio is
  gone). A **click makes the target**, red and armed from its first frame
  (`makeBombReticleLayer(armed: true)`), and the arrow goes on moving over it. The old
  hand-the-crosshair-over dance existed to make the click seamless; with nothing under the
  mouse to hand over there is no seam to hide.

- **☢️ Every target stands until its own bomb lands** (2026-09-14, undoing the
  one-crosshair rule of 2026-09-09 — `retirePlantedReticles` is gone, and with it the call
  at the top of `plantBombAtCursor`). For five days a click took down every crosshair still
  burning and planted the one that replaced it, on the reading that a rhythm of clicks
  papered the desktop with red rings the eye could no longer sort. The reading was wrong
  about what the rings are for: **the pile IS the raid.** A chain of clicks is someone
  marking four places and then watching four bombs come down on them in turn, and a mark
  that vanishes the instant the next one is made marks nothing — the room loses which
  points are still coming, and the one ring that mattered, the one under the bomb visibly
  falling, is the first to go. It also cost the pop-and-fade, the single frame that ties a
  blast to the ring it grew under (it was skipped whenever a target had been retired).
  Each reticle now burns its own 1.10 s fuse, grows and turns for the length of it, and is
  popped by its own strike (`strikeFadeReticle`). The `reticle.superlayer != nil` check
  stays for the one case left: `stopBombSession` tore the layer down while the strike was
  still pending.

- **☢️ One boom per bomb** (sfx #03 `03_explosion.mp3` → `explosion`,
  `showExplosionGif` / `plantBombAtCursor`): every click plants a target that grows and
  turns for a `explosionStrikeDelay` (1.10 s) fuse while its own bomb whistles down onto
  it, so a rhythm of clicks comes back as a rhythm of explosions. Until 2026-08-30 it came back as a rhythm of
  *silent* explosions: the audio was **one clip at the head of the run** — the tablet's, on
  the routed path — and bombs two, three and four landed with nothing under them.
  Each plant now lays **its own boom** (`playBombBoom`), and the three numbers that keep a
  stack of them from turning into noise are all derived, not tuned by ear:
  - **Sync.** The clip's blast starts at `explosionBlastOnset` (1.52 s) and a fireball is
    `explosionStrikeDelay` after its click, so the copy is **seeked to the difference**
    (`bombBoomLead`, 0.42 s) and its blast arrives with the bomb rather than a beat behind
    it. A third job falls out for free: the copy's first 1.10 s are the *tail of the
    whistle*, so every aimed bomb whistles down for exactly as long as it is falling.
  - **The head clip belongs to the nuke, and the first click takes it away** (2026-09-17,
    Victor: *"când pun o singură bombă cu mouse-ul click … parcă se aude sunetul de două ori
    picând"*). The clip started at the press is the **full-screen bomb's** sound — its blast
    at `explosionBlastOnset` is what `bombAutoDropDelay` and the big bomb's fall are derived
    from, and nothing else is timed to it. A click cancels that bomb (`_bombPlantedAny`), so
    from that instant the head clip is scoring something that will never fall: its blast
    arrives with **nothing under it**, a beat away from the aimed bomb's own, and one bomb
    comes back as two explosions.
    So the first plant *hands the clip over*: `playBombBoom(takingOverFromHeadClip:)` cuts
    the head clip (`SoundManager.stopWherever`, a 0.12 s fade) and plays this bomb's copy at
    **full level with no swell** — it is not layering under anything any more, it IS the
    sound of the raid. The whistle stays continuous across the cut: the head clip is at most
    `bombAutoDropDelay` (0.75 s) in, the copy resumes at `bombBoomLead` (0.42 s), both well
    inside the same descending whistle.
    **Why not duck it by arithmetic**, as it was until now? `bombBoomLead` is also how late
    a target can be planted and still explode on the head blast, so a bomb clicked inside the
    first 0.42 s was simply given no copy — true, but it only covers clicks that early, while
    aiming stays open to 0.75 s. Every click in the 0.33 s between them produced the double.
    The gap is not a tuning accident either: one number is the instant the big bomb clears
    the top edge, the other is a property of the clip, and nothing keeps them equal —
    `testHeadClipCannotScoreEveryBombTheAimingWindowAllows` is that argument as an assertion.
    The handover does not depend on either.
    `stopWherever` exists because the animation cannot know **which player** holds the head
    clip: on the routed path the tablet started it (`showExplosionGif(playSound: false)`),
    on a local trigger this Mac did. It silences the named file in both pools, and touches
    the tablet player only when it is really playing that file — it holds whatever tile was
    pressed last.
  - **Loudness.** A copy swells from silence over the whole fuse (`fadeIn:` on
    `playOverlapping`) instead of banging in at full level, at `bombBoomVolume` (0.75)
    thinned by **1/√n** over the bombs still in the air, floored at `bombBoomVolumeFloor`
    (0.35). The equal-power law is the point: two booms a beat apart land at roughly the
    loudness of one, not twice it — the room hears more explosions, not more volume.

  The copies are **not Bluetooth-compensated** (`bluetoothCompensated: false`), for the
  same reason as the 🔥 whip crack but arrived at differently: the head clip has been
  sounding since the press, so the A2DP link is warm, and adding the start delay would push
  the blast late off the fireball it exists to land on.


- **🔁 Sketch arrow** (sfx #71 `71_one_more_time.mp3` → `sketch-arrow`,
  `SketchArrow.swift`): tile #71's own artwork — a ring open at the top with a
  big open chevron at its head — **drawn live** across the middle of the desktop
  in cyan, as if somebody were sketching it with a marker — **twice, once per sung
  "One more try"** — then held for the clip and dissolved.
  **Two takes, on the voice** (2026-09-30, Victor: *"should fire twice, in sync with
  where the voice says … one more try"*). The pen comes down at `takeStarts` =
  **0.55 s and 6.95 s** after the press: the onsets of the two "**One** more try"s,
  read off the clip's RMS envelope (the voice rises out of the intro at 0.5 s and,
  after a quiet bar at 5.9–6.9 s, jumps back at 7.0 s). Whisper's word times
  (0.0 / 6.64 s) were earlier than both — it pins a word on the breath before it —
  so the envelope wins. Each take is its own sublayer of the one tracked container;
  the first dissolves over 0.5 s and is gone 0.25 s before the second pen lands
  (`takeFadeOut`, `takeGap`), so the room sees the arrow *re-drawn* rather than
  drawn over its own ghost. The last take has no fade of its own — the container's
  closing dissolve is it. Re-cut the clip and `takeStarts` moves.
  **Procedural, not a picture.** The glyph is `CAShapeLayer`s whose `strokeEnd`
  runs 0 → 1; a PNG could be shown but not *drawn*, and would have to be re-cut
  for every display size. The geometry was measured off the tile's jpg (threshold
  the black, fit the annulus: centre-line radius R, stroke 0.247 R) and is stored
  **normalised to R = 1** — which is why one set of numbers covers every screen.
  The ring runs from the free tail at **47°** (≈ 1:30) the long way round through
  the bottom to **113°** (≈ 11:00): a **clockwise 294° sweep** with the gap at the
  top, and the head therefore points up and to the right along that tangent. The
  arrowhead is two long barbs meeting at ≈ 91° on a point just outside the ring
  (r ≈ 1.10) — an open chevron, the way the artwork draws it, not a filled
  triangle.
  **The sketch is three passes**, each over the same ideal geometry with its own
  smooth wobble (`Wobble`: three sine waves on a seeded phase, weighted 6:3:1 so
  the line has one lazy swing with smaller ones riding it, and **scaled by each
  stroke's own length** — the noise runs on t ∈ 0…1, so without that a barb a
  sixth of the ring's length got the ring's whole swing count crammed into a
  sixth of the distance and rendered as a string of sausages), its own width
  (1.00 / 0.58 / 0.36 of the stroke), alpha (0.92 / 0.55 / 0.40) and speed
  (1.00 / 0.90 / 1.10) — a felt-tip goes over a line twice and never lands on it
  twice. Each pass sweeps the ring (**1.35 s**, eased at both ends: a hand does
  not start or stop a 294° curve at speed), then flicks the two barbs **from the
  apex outwards** (0.32 s each, 0.18 s apart), the second starting 0.12 s before
  the ring lands so the head reads as the same gesture rather than a second
  drawing. Pen-up is at **`drawDuration` ≈ 2.04 s** after each take's pen-down —
  the *last* pass's, not the first's.
  **Then it boils.** Every stroke cycles between three wobble variants at 8 fps
  (a discrete `path` keyframe animation), the trick hand-drawn animation uses to
  keep an inked line alive; without it a 13 s hold is thirteen seconds of a frozen
  decal. The boil begins only at pen-up — a line still being drawn must not
  squirm. The wobble is seeded and pure, so the variants are a *fixed* set and
  the line breathes instead of shimmering.
  **Size and placement.** The glyph's own box (ring + the barb flung out left +
  the point) is **0.75 of the screen height**, centred as a box — centring the
  *ring* would hang the drawing right of the middle, because the long barb sticks
  out on the left. The box is **derived from the geometry, not typed**: it was
  four hand-measured numbers until a screenshot of the real overlay was measured
  against the screen and came back 0.756 of the height with the ink 5 pt above
  centre, the box being 0.017 R short at the top.
  Vertically it then drops by **half the menu bar's height** (`visibleDrop`).
  Dead centre of the *panel* is not the middle of the screen you can *see*: on
  that same screenshot a frame-centred glyph left **94 pt of desktop above it and
  141 below**, which is what "it sits too high" was. Only the menu bar counts —
  `visibleFrame` also moves with the Dock, and a drawing that jumped whenever the
  Dock unhid would be a worse bug than being 20 pt off while it is up.
  The whole container runs at **0.5 opacity**: it is an overlay on a desktop
  somebody is still working on, and at full strength a glyph this size stops
  being an annotation over the screen and becomes a screen of its own. The
  per-pass alphas are untouched underneath, so the three passes keep their
  relationship; the closing fade starts from that same 0.5, or the dissolve would
  open with the drawing jumping to full strength.

  **Lifetime.** It lives `SketchArrow.totalDuration` = **13.56 s**, the clip's
  length (`afinfo`), with the 0.8 s dissolve *inside* that window, so the layer
  `trackEffect` removes is already invisible when it goes — the self-termination
  rule with nothing owed to any client. Silent on this side: the clip plays down
  the ordinary routed `/sound/play` path, which is why #71 needs no special case
  in `playSound` and no `onStop` entry. `stop-all` clears it like any other
  tracked effect; re-firing redraws it (it is not a toggle).
- **✅ Green check** (sfx #57 `57_checkmark.mp3` → `checkmark`, `GreenCheck.swift`,
  2026-11-16; Victor: *a big green tick on the whole screen, swiped left to right,
  as if drawn by hand*). One tick filling **94 %** of the visible desktop (menu bar
  excluded, box 1.2 : 1), laid down in **0.45 s** — the short stroke down into the
  corner in the first 40 % of that, slowing, then the long one flung up to the top
  right — held 1.05 s and dissolved over 0.7 s: **2.2 s** in all, `trackEffect`'s to
  remove. The chime's attack is at 0 of its 1.34 s clip, so the pen is down inside it.
  **A filled ribbon under a moving mask, not a stroked path**: a `CAShapeLayer` stroke
  has one width end to end and reads as a diagram. The ink is two polygons whose
  width follows the hand's pressure (0.62 → 1 of the brush into the corner, 1 → 0.42
  out of it; brush = 0.16 of the box height) with each edge wavering on its own, a
  lighter wet streak down the middle, and discs for the round start, the corner and
  the tip; the thing that animates is the mask, a fat stroke along the same centre
  line whose `strokeEnd` runs 0 → 1. The strokes are separate layers because
  overlapping subpaths wound opposite ways would punch a hole at the corner. The
  black shadow (one layer, so it costs nothing — see the next section) sits on the
  container, a level above the mask, and is what keeps a green tick legible on a
  green or a white slide. Silent on this side, no `onStop`; a second press swipes it
  again (not a toggle), a re-press while the clip still plays takes it down through
  `stopTile`. `GreenCheckTests` checks the pen never doubles back and renders it
  mid-swipe and finished (`green-check-*.png` in `$TMPDIR`). `#53`'s money "ching"
  is its own copy of this clip and never fires it.

## 🏎️ Glow without a shadow — what a full-screen effect may cost

A `shadow` on a layer (`shadowRadius` without a fixed `shadowPath`) is drawn by
rendering the layer **offscreen** and blurring the result — again on every
frame the layer moves, spins, fades or changes its stroke. On a handful of
layers that is free. The fireworks had ~300 of them at the finale (a glow on
every streak and every tip dot, each streak also animating
`strokeStart`/`strokeEnd`), the ❄️ snow ~150 spinning flakes with a 33 pt halo
each, and both visibly slowed the whole Mac. Measured on a Retina-sized target
through `CARenderer` (`EffectsRenderCostTests`, which leaves a frame of each in
`$TMPDIR`), on 2026-10-14:

| | before | after |
|---|---|---|
| 🎆 fireworks, mean / p95 frame | 39 ms / 178 ms | ~4 ms / ~8 ms |
| ❄️ snow, mean / p95 frame | 27 ms / 49 ms | ~3 ms / ~5 ms |

A 120 Hz screen has 8.3 ms. The rules that got there, for the next effect:

- **A glow that does not change shape is a picture.** `glowSprite` draws a shape
  and its blurred halo into a bitmap once (cached by key), and every layer that
  shows it is a textured quad: the snowflakes, the fireworks' flash and tip
  dots (`glowDisc`). Moving, scaling, spinning and fading such a layer costs
  the GPU nothing worth measuring.
- **A shadow on a fixed outline gets a `shadowPath`** (the rocket's trail) so it
  is derived from the path, not from the layer's pixels every frame.
- **Lines that grow and shrink are drawn once and revealed.** A burst's streaks
  are decided up front, drawn full-length with a real blur glow into one
  picture **off the main thread** (`fireworkPicture`, one transparency layer per
  colour so each colour's glow is blurred once), and shown behind a radial
  `CAGradientLayer` mask whose ring races outward for the heads and follows
  for the tails (`FireworkReveal`, pure and tested). One mask per burst instead
  of fifty re-stroked shape layers. The ring is radial, so shorter streaks
  finish growing a moment earlier than longer ones — what sparks flying at one
  speed would do anyway.

**Then the commits, not the frames (2026-10-28).** The table above is GPU
time per frame, and it stayed low; on the M1 Max the fireworks still stuttered.
Instruments' **Animation Hitches** template attached to the running app
(`xcrun xctrace record --template 'Animation Hitches' --attach <pid>`, then
`/effect/fireworks`) showed why: the dropped frames sat on the app's *commits*,
which took the window server 10–17 ms (once 54 ms) to apply, past the 8.3 ms of a
120 Hz frame. Those are the commits that hand over a new bitmap. Two rules:

- **Bitmaps are BGRA** (`EmojiAnimator.nativeBitmapInfo`: `premultipliedFirst` +
  `byteOrder32Little`), the layout the render server keeps its textures in. An
  RGBA (`premultipliedLast`) bitmap is swizzled pixel by pixel while the commit
  is applied, inside somebody's frame.
- **Soft things are drawn at 1×.** The burst picture (`fireworkPictureScale`):
  a big one was a 1816 px square, 13 MB, 34 ms to draw; at 1× it is 3.3 MB and
  7 ms, and a glowing line loses nothing worth seeing. The flash sprite (blur 80)
  was 32 ms on the main thread the first time each palette fired, which is every
  fireworks in a workshop; at 1× it is ~4 ms.

| 🎆 fireworks, hitches on the Retina per run | cold (first after launch) | warm |
|---|---|---|
| before | 13 (183 ms) | 8–12 (83–100 ms) |
| after | 5–6 (~65 ms) | 5–8 (~60 ms) |
| 🎊 confetti, for scale | | 2–5 (42–62 ms) |

`EffectsRenderCostTests` cannot see this: `CARenderer` renders in-process, so
there is no commit to apply. `FireworkRevealTests` pins the picture's size and
layout instead.

The rocket also climbs under its own burst again: its trail was drawn at
`start` *and* moved by `position`, so it rode the rise offset by its own x and
a rocket for the right half of the screen left it.

## ☕ The coffee cups — the chimney, the pot, the explosions

Rewritten 2026-09-24 from Victor's dictated spec, after three earlier shapes
(a hold-to-charge pop, a lane that bent every cup over to the cursor, a
"storm" that swept them to the middle of the screen). The lifecycle, in his
words of 2026-09-25: *"small coffees float up; if my coffee cup touches them,
they stop, start enlarging, then when big enough they explode + disappear +
cause the timer or −1"* — and *"the explosion is small, unless there's a
flood of coffee cups"*. The rules:

1. **The trajectory is the chimney, and nothing steers it.** A ☕ spawns at the
   bottom-left (x≈100±56, the same spawn as every reaction) and rises
   **straight up** like smoke, swaying gently side to side (`CoffeeFlight.chimney`,
   pure + tested: ±26–40 px, 1.5–2.5 swings over the climb, the sway ramping in
   over the first quarter so it leaves its spawn point cleanly), and **fades as
   it nears the top edge** (`CoffeeFlight.fadeStartFraction`, 68% of the way).
   Constant speed (190 pt/s, clamped 3.5–7 s) — slow on purpose, the pot needs
   time to reach a cup. **The mouse has no pull on it**: no attraction, no
   repulsion, no lane to the cursor — it can only *hold* a cup (rule 2). A test pins that the path never leaves
   ±amplitude of the spawn column and never comes back down.
2. **Intercept = pour, not explode.** `CoffeePourMonitor` ticks
   `EmojiAnimator.tickCoffeePour(cursorGlobalPoint:)` at **60 Hz** (`Timer` in
   `.common` mode, so a menu does not freeze it). While the cursor is inside a
   cup's box (presentation frame + 34 px slop) the real pointer is hidden and a
   **🫖** stands in for it, **252 pt** (84 → 168 → 252, all on 2026-09-24: at
   pointer size it read as a cursor, not a pot, and doubled was still a size
   short). **The cursor point IS the spout's tip** (`CoffeePot`, pure +
   tested): the tip is *measured* once from the glyph itself — the leftmost
   opaque pixel of the same `CATextLayer`, which sits in the UPPER left of the
   box (≈ −98, +37 from the centre) — and made the layer's `anchorPoint`, so the
   pot pivots around the cursor and no lean can pull the tip off the stream.
   (Until 2026-09-25 it was a hand-set offset of (+90, +54) that assumed the
   tip was lower-left; after the tilt the stream left the pot ~30 pt below and
   right of its tip, and every resize moved the error.) **The pot bends toward
   the cup**: while pouring it leans (counter-clockwise — the spout is on the
   left) until the spout points at the nearest touched cup's centre
   (`CoffeePot.aimTilt`, clamped 0.35–1.25 rad: a cup straight below, under
   the belly or behind the pot gets the full lean, never a pot on its lid),
   eased at 9/s so it swings rather than twitches; it arrives and straightens
   back to 0.2 rad in the grace after the hand slides off. A `CAEmitterLayer`
   of brown drops is born at the tip and **shot out along the spout** as it
   points that tick (`emissionLongitude` = spout angle + lean, 90 pt/s),
   then falls under gravity — and **ends at the cup's coffee surface**
   (2026-09-25). The emitter is masked (`_potStreamClip`) to everything above
   the aimed cup's surface, so a drop that gets there is gone, as if it
   landed; nothing of the stream shows through the cup or under it. The
   surface is **measured from the glyph** (`CoffeeSurface.measure`: the middle
   of the dark coffee band in ☕'s upper half, ≈5 pt above the 91 pt box's
   centre) and scaled with the cup (carrier × glyph scale, about the centre),
   so it climbs as the cup swells. The drops' lifetime is the fall time from
   the tip to that surface (`CoffeePot.fallTime`, +0.12 s), so the clip, never
   the lifetime, is what ends the stream — a fixed 0.45 s used to run it on
   through the cup, or stop it in the air under a pot held high. After a pop
   the clip stays put, so the drops still in the air land on the surface they
   were aimed at. `CoffeePourRenderTests` renders the pour offscreen
   (`CARenderer`, which draws emitters and masks as the window server does)
   twice at one instant, with and without the stream, and fails on any stream
   pixel below the surface; it leaves `coffee-pour.png` in `$TMPDIR`. NB the
   spout pours down-LEFT at full lean: a tip over the cup's left rim lands on
   the rim, which the clip also ends cleanly.
   The touched cup **freezes where it was caught and grows**
   (`freezeCoffeeCup`: the carrier's flight is stripped and its presentation
   position/scale pinned as model values, solid again even if it had started
   fading): **2 s** of pouring takes `fill` 0→1 (1.2 s until 2026-09-28 —
   a hand brushing a cup by accident popped it, and a pop cannot be undone) and the glyph swells to
   **1.7×** under a warm brown glow (`coffeeGlyphScale`). **Full = big
   enough: it pops on the spot and is gone** (`burstCoffee`, 2026-09-25) —
   a small local pop by default (rule 3). Until then it grew on under the pot
   up to 4× and rose on once let go, paying out at full while it stayed on
   screen; Victor wanted the cup that became his timer or −1 to *explode and
   disappear*. Slide off before full and it **rises on from that spot** on a
   fresh chimney (`thawCoffeeCup` → `launchCoffeeRise`), **empty at once and
   snapping back to its normal size** in `coffeeEmptySeconds` (0.18 s) —
   Victor, 2026-09-29: "when I move my pot out, empty suddenly". Before that
   the pour drained away over 0.6 s, and until 2026-09-28 the cup kept what it
   was poured, so every brush left it a step closer to popping. The shrink is
   on the glyph, the rise on the carrier, so the two run at once.
   **The cup rises EMPTY and fills as you pour** (`CoffeeInterior` +
   `CoffeeLevelLayer`, 2026-09-29): the glyph is a full cup, so a cup that only
   swelled read as "already full, getting bigger". The coffee's ellipse and
   pixels are measured from the glyph once (the `CoffeeSurface` rule); a
   china-grey gradient covers it, and on top of it the glyph's own coffee,
   clipped to the same ellipse, comes up from low and narrow (hidden behind
   the front rim) to exactly its original place at `fill == 1`, when the
   overlay is dropped and the real glyph shows. The stream's clip follows the
   level (`CoffeeInterior.surfaceDrop`), so it lands on the liquid. The hit box grows with the glyph, so a swollen cup is caught by all
   of it. The pot stays out 0.35 s after the hand leaves the last cup (no
   flicker across a cluster), then the arrow comes back. **While the stream
   runs you hear an espresso machine, quietly** (`CoffeePourSound`,
   2026-09-30 — Victor: "în surdină, nu prea tare"): one looping
   `AVAudioPlayer` at volume **0.22**, faded in over 0.25 s when a cup is
   aimed at and out over 0.4 s when none is (the grace included — the pot
   still shows, the pour has stopped), then *paused*, not stopped, so the next
   pour resumes the pump mid-stroke. No Bluetooth start delay: a sound that
   trails the pot reads as another event. The clip is bundled,
   `Resources/espresso_pour.mp3` (12.5 s mono, 98 KB): the steady pump stretch
   (4–17.5 s) of Wikimedia Commons' **public-domain** "Espresso machine.ogg",
   normalised to −18 LUFS, its last second cross-faded into its first so the
   loop has no seam. **Once the break timer is open the machine stays off**
   (2026-09-30 — Victor: "the coffee pot is already full, I'm just pouring into
   a new cup"): each further pour plays `Resources/coffee_pour.mp3` instead —
   hot water into a mug, 3.35 s mono, 27 KB, only the thin gurgling stream
   (5.7–9.55 s) of Commons' public-domain "Boiling water being poured into a
   mug for tea.ogg", its natural fade-out ramped flat (+2.7 dB/s) before the
   same cross-fade and −18 LUFS, played at **0.15**, a touch under the machine
   (2026-10-01 — Victor: "un pic mai încet"). It was first cut from 3.0 s, and
   the second cup sounded "dubious", clean only from the third: 3.0–5.5 s is
   the boomy splash into an *empty* mug (~10 dB more energy under 300 Hz), the
   second cup is the clip's first pour so it played exactly that stretch, and
   the third resumed past it. Measure a candidate in 0.25 s windows (RMS,
   spectral centroid, share under 300 Hz) before bundling it — a loop must
   sound the same everywhere, seam included. The choice is `CoffeePourSound.potIsFull`, read only when a pour
   *starts*. The timer is the addons app's, so every ☕ arrival asks it
   (`BreakTimerProbe`, async `GET <addonsBaseURL>/test/break/state` →
   `showing`) long before the pot can reach the cup — the pour never waits on
   it; our own payout sets it at once, and a "not showing" within 3 s of that
   payout is ignored (the webhook has not landed yet). Addons down = no
   answer = the last belief stands. `hidePot` silences it, so `stop-all` does
   too; the render test turns it off (`potMakesSound`). **The payoff is the
   pop**: one `coffee-popped` webhook (below), queued by the burst and sent on
   the next tick — so the timer / −1 always comes *after* the explosion, never
   at the touch.
   **Since 2026-11-24 the ☕ countdown in the addons menu bar counts as "made" too**: `BreakTimerProbe` reads `untilBreak` beside `showing` from `/test/break/state` — the countdown to the break replaced the UNTIL BREAK watch the day before, `showing` stayed false under it, and every cup after the first was brewed again (Victor: *"deja am râșnit cafeaua, dar eu torn"*).
3. **Escalation = explosions, unlocked by a WON break** (2026-10-02). Until the
   ☕ watch is at zero every cup is a vote: it fills, pops and pays its −1,
   however many arrive at once. The addons app is the one that sees the watch,
   so when a landing −1 takes **UNTIL BREAK** to zero it fires
   `GET /effect/coffee/won` (`coffeeBreakWon`): 🤠 tile #33's yee-haw
   (`33_yee_har.mp3`) plays **once**, and `CoffeeVictory` (pure, tested) turns
   on. From then on a cup the pot has **filled** (the same 2 s hold, drained
   the same way if let go) does not pop — the glyph **grows to 3× (on top of
   its fill) while shaking harder and harder for 1.3 s, then bursts**
   (`beginCoffeeExplosion` → `burstCoffee`): `pixelDissolve` at violence
   3.0–4.5 on the 22×22 grid, fragments thrown across the screen, with the
   fireworks tile's bangs behind it (`89_fireworks.mp3` at **1.3×** speed, one
   clip at a time so a cluster does not stack into noise). A victory burst
   **pays nothing**: the watch it would pull closer is the one just emptied,
   and a pop arriving after it closed would open a fresh UNTIL BREAK.
   **Armed one flight earlier** (2026-10-15): `GET /effect/coffee/armed`
   (`coffeeBreakArmed`) turns `CoffeeVictory` on **without** the yee-haw. The
   addons app sends it as soon as the cup whose −1 will empty the watch pops,
   because that −1 then flies for over a second, and every cup filled in that
   second used to pop as a vote whose minute was dropped on a watch at zero —
   seven of them, the first time it was measured. `coffee/won` still arrives
   on the landing and is what cheers.
   **How it ends**: 10 s after the win, stretched by every ☕ that arrives while
   it is on, so a room still sending cups keeps getting fireworks; a ☕ after
   that is a vote again. A deadline, never a flag; `stop-all` resets it.
   **How big a pop is** (`CoffeeBurst.size`, pure + tested): the victory burst
   above is the big one, its violence scaled by `CoffeeStormGauge`'s intensity
   (more than 3 ☕ a second, and how long the flood has gone on — the gauge
   only sizes bursts now, it arms nothing). A vote's pop is `pixelDissolve` at
   violence **1** on the 12×12 grid — the quiet dissolve — for **3 cups on
   screen or fewer** (`quietCups`), growing linearly to violence **2** at
   **10 or more** (`floodCups`).
   **Why not a salvo any more.** Until 2026-10-02 more than 3 ☕ in a second
   armed the big bursts and the yee-haw played on the first one — the room
   cheering a break Victor had not given, with the watch still at 9 minutes.
   And that first burst swept every cup still rising (`clearCoffeesAfterBurst`,
   deleted): Victor caught six cups and saw two −1s fly. Now nothing is swept;
   six cups caught are six minutes.
4. **Contact freezes, whatever follows.** A cup is two layers (`CoffeeCup`).
   The **carrier** rides the chimney (position, the 1→1.3 growth, the fade);
   the **glyph** inside it is the only thing the pour and the explosion touch
   (fill scale, shake, blow-up). The pot's one effect on the carrier is to
   freeze it — for a victory cup too since 2026-09-24 (it used to explode on
   its path): it shakes and bursts **right where it was caught**. Freezing
   also strips the `"fade"` animation, so a cup caught near the top stays
   visible until it bursts.

Which emoji counts is configuration, not a literal: `chargeEmoji` (default
`["☕"]`). A stop-all clears the cups, ends a victory and takes the pot off
the cursor — the pot lives outside `activeEffects` and hides the real pointer,
so leaving it behind would strand the desktop with a teapot for a cursor.

`tickCoffeePour` returns **where each payoff happened**, in global
coordinates (every pop is queued by `burstCoffee` and handed over on the next
tick), and `CoffeePourMonitor`
turns each point into one fire-and-forget
`GET <eventWebhook>?type=coffee-popped&x=&y=` (`EventWebhook.coffeePopped`).
The payoff — in Victor's rig, pulling a break timer closer — lives in another
process on purpose: the pour must never wait on a network call, and the
webhook is the smallest thing that carries the gesture across. The event kept
its old name so the addons side did not have to move. With no `eventWebhook`
configured the ☕ still fills and still bursts; nothing else happens.

**🌮 The taco is a link** (Victor, 2026-11-12). A 🌮 reaction rides the plain
rise like any other, but while the pointer is on it (10 pt slop) its layer's
clock is **paused** (QA1673 `speed = 0` + `timeOffset`: rise, growth and fade
all hold) and a `PeekHitPanel` — the 🤖 peek mascot's hand-cursor click target,
one level over the overlay — is laid over it, because the overlay itself
ignores the mouse. Pointer off → panel gone, arrow back, the flight resumes
from where it hung. A click opens `EmojiAnimator.tacoLink` (a YouTube video)
in the default browser and pops the taco away. The hover is polled from the
same 60 Hz `CoffeePourMonitor` tick as the pour (`tickTacoHover`). Try it with
`/effect/emoji?e=🌮&count=5`.

`/effect/coffee` spawns three (not a salvo: they fill and pop small);
`/effect/coffee/storm` is 8 in one second (a salvo: touch one and it bursts);
`/effect/coffee/pop` (`popCoffeeForTest`) pops one mid-screen exactly as a
payoff would go off at that moment (small, crowd-sized, or a salvo's burst
that clears the rest) and fires the event, the headless proof of the whole
chain.

## ⏸️ Suspending everything for a few seconds

`GET /effect/suspend` · `/effect/suspend/<seconds>` · `/effect/resume`
(`EffectsSuspension`, pure + tested; gate in `EffectsEngine.runEffect` and
`spawnEmoji`).

Walkie Talkie drags a crop box out of the screen with the **wheel held down**,
and whatever is floating over the desktop at that moment lands in the picture.
That crop is the one capture in the rig that takes *seconds* rather than a
millisecond — Victor frames it while still talking — so "it will be gone by the
time the shutter fires" is not true for it: the room keeps tapping ☕ while he
frames. It therefore suspends on the press and resumes on the release
(2026-09-22).

A suspend both **clears what is on screen** (it calls `stopAll`) and **drops
what arrives next**; a suspend with a storm still raging would be half the job.

**It is a deadline, never a flag.** The process that suspends is a different
app: it can be killed, redeployed or crash between the suspend and the resume,
and a boolean would leave this app silently deaf for the rest of the day with
nothing on screen to say why. The hold expires by itself, `resume` is only an
optimisation that ends it sooner, and `maxSeconds` (60) caps what any caller may
ask for. A second suspend **extends but never shortens**, so two overlapping
crops cannot have the first one's resume cut the second one short.

`suspend`, `suspend/<n>`, `resume`, `stop-all` — and since 2026-10-05 every
`<effect>/stop` (`EffectsEngine.isStopWord`) — are the words that are always
heard: a hold that could not be lifted or extended is the exact trap the
deadline exists to avoid, "clear the screen" can never be what a cleared screen
refuses, and a stop never draws, so the only thing eating one could achieve is
to leave something up. Everything else is dropped with a log line naming it.

The hold is on what is **drawn**, never on what is heard, and it covers every
door, not just `/effect/*` (2026-10-05): `/alarm/start` and
`/effect/progress-bar/<n>` are dropped; the seven inside-the-clip visuals that
start from `/sound/play` (`SoundEffectMap.playPathVisuals`, checked once at the
top of `EffectsEngine.playSound`: sonar, money, heartbeat, FBI, dark door,
Beethoven, the minions) step aside and their clip plays down the plain routed
path; and a visual already
queued behind Bluetooth compensation when the suspend lands is outvoted
(`docs/sound-routing.md`, *Bluetooth wake-up compensation*).

Victor Mac proxies `/effect/*` verbatim, so the caller talks to **55123** like
every other client and never needs to know this app's port.
