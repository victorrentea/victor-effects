# 🔥 The Whip

A physics whip that follows the cursor and, when you crack it, interrupts the
coding agent in the focused terminal. A native Swift port of
[OpenWhip](https://github.com/GitFrog1111/OpenWhip) (`overlay.html` +
`main.js`), attributed in the file headers.

Three files, one overlay:

| file | what it is |
|---|---|
| `WhipPhysics.swift` | the simulation: 28 Verlet segments, gravity, constraint iterations, the flick detector. Pure — no AppKit, no time source of its own |
| `WhipOverlay.swift` | `WhipController` + `WhipPanel` + `WhipView`: the window, the per-frame draw, the cursor poll, the crack sounds |
| `WhipVoice.swift` | the right click's voice: the word it cracks out, said in its language (Google TTS, cached), and its country |
| `WhipMacro.swift` | what a click USED to type into the focused app (unused since 2026-11-11) |

**Under ⌥-scroll zoom the rope keeps its size** (2026-10-16): the panel is
re-mapped every frame onto the slice on the glass, shrunk by the zoom, with the
view's bounds kept at the whole screen (`ZoomedPanel`), and the pointer is
converted with that same slice — so the physics still runs in whole-screen
points, which are now glass points. At rest nothing changes.

**Under ⌥⇧ zoom (`ShareZoom`, addons) the panel must stay at `maximumWindow`**,
above that zoom's `.screenSaver` window. Until 2026-10-19 it was really at
`.floating` (3): `isFloatingPanel = true`, set after the level, resets it — so
the rope disappeared the instant the zoom's first frame arrived. The panel no
longer sets `isFloatingPanel`; `WhipPanelLevelTests` checks the level.

## Turning it on

**⌃W** shows the *selected* mode, globally, **swallowed** — the key does not
reach the app underneath — and **⌃W again puts it away**. **⌃⇧W picks the next
mode**: 🔥 whip → 🫰 snap → 🤠 posse (since 2026-12-01), shown at once so the switch is
seen (2026-10-21, Victor: *"Control Shift W should change the way of the whip.
Control W should toggle it on or off, and it should remember the selection"*;
for one day before that, ⌃W alone cycled and only Esc got out). The selection is
`PointerModeStore.selected` in `UserDefaults`, so it survives the restarts of a
course day, and it is simply **whatever was shown last** — by ⌃⇧W, a menu row
or `/effect/<name>` — so ⌃W always brings back the mode last seen
(`EffectsEngine.toggleSelectedMode` / `nextMode`). **Esc** still dismisses
whichever is up. These two are the only rules in `EffectsHotkeyTap` that return
`nil`, and the only reason the tap needs **Accessibility** rather than Input
Monitoring.

The consequence is deliberate and worth knowing: **⌃W stops deleting the word
backwards** in terminals and editors for as long as this app runs.

**⌘⌃W is not bound** and never will be. The rule is
`hasCtrl && !hasCmd && !hasOpt` (`EffectsHotkeyTap.decideKey`, ⇧ choosing
between toggle and next), and
the `!hasCmd` clause is there so a dictation app that owns ⌘⌃W for "paste
transcript" keeps it. Both can run at once only because of that one clause.

**The menu-bar icon shows 🛑 while the whip is armed**, and a click on it
dismisses the whip exactly as Esc does (`stopAll()` → `WhipController.hide()`).
An armed whip is a mode — it gates the Return/buttons-6-7 crack and the
click-cracks behaviour and has no deadline of its own — so the status
item stays 🛑 for as long as it is out; that is the emergency-stop surface being
honest about what a click would do, see `docs/overlay-effects.md`.

There is also a **`🔥 Whip` menu row** with ⌃W shown in its hint column. It
is not redundant: on a Mac that has not granted Accessibility the tap is not
installed, and the menu is then the only way in. (The same rationale as a
"mail the clipboard" row in the app this was cut from — a menu row is the
fallback *and* the place the shortcut is taught.)

## Cracking it

Four ways, all landing on the same crack:

1. **A real flick** — sweep the mouse fast enough sideways and the physics
   cracks on its own. **This one throws no word** (2026-11-27, Victor: *"when I
   just move it, there should be no thank you words … if I just move the whip,
   or pause with my mouse, no label should appear"*): `cracked(owesPlea: false)`.
   Only a deliberate crack owes the room a word.
2. **Return / keypad Enter**, while the overlay is up — `decideKey` returns
   `.crack` and **passes the key through**. This matters: the key that cracks
   the whip is usually the same key submitting the prompt, and swallowing it
   would make the gesture useless. A Return synthesised by another tool (a
   thumb-button remap, say) re-enters the tap as a real `keyDown`, so it cracks
   the whip too.
3. **Mouse buttons 6 or 7** (`otherMouseDown`, button numbers 5 and 6) — same
   rule, also passed through (`decideMouse`).
4. **A left click** on the panel — the whip alone: crack, sound, **no word**
   (since 2026-12-14).
5. **A right click** on the panel — the same lash **in silence**, then the word
   shown and said (below). No crack sound: either the whip or the plea, one per
   button.

A keyboard/button crack is a **scripted flick**: `forceCrack` queues
`flickProfile` handle positions (~8 frames ≈ 130 ms, out and back) that the
physics consumes one per frame, so the rope moves exactly as a hand would have
moved it. There is no separate "play the sound now" path.

**A hit sounds like a crack** (2026-10-31): a fast lash straight through
Clawd flies sparks the moment the rope crosses him, but the tip may never snap —
and the sparks went up in silence (*"s-a văzut scânteia … nu s-a auzit niciun
zgomot"*). `EmojiAnimator.whipLash` now says whether it hit and the engine calls
`WhipController.struck()`, which plays a crack; a real crack within
`crackSoundGap` (0.25 s) of it, either way round, is the same blow and stays silent.

Each crack plays one of `whip_A..E.mp3` at random, **seeked to its measured
snap onset** (`crackOnset`: B at 0.13 s, D at 0.155 s, E at 0.06 s). Without the
seek, two of the five samples bury the snap behind 140–170 ms of wind-up swish
and the crack you hear trails the one you see, at random. Volume rides the
soundboard's own level at `crackVolumeFactor` (0.64) — at full level the crack
genuinely startles a room, which is not the joke.

Cracks are **not** Bluetooth-compensated (`bluetoothCompensated: false`): the
overlay holds the A2DP link warm with `BluetoothOutput.startContinuousWarm()`
for exactly this reason, so a crack has zero spin-up lag and adding the
compensation delay would only make it late.

## It says thank you — a "merci" where it cracks

**Every deliberate crack (right click, Return, thumb button, `/effect/whip/crack`) throws one word off the tip** — a crack from just moving the mouse throws none (2026-11-27), nor does a left click (2026-12-14) (2026-10-19 it threw
*please*es, Victor: *"make my whip throw please statements … whenever where it
cracks"*; since 2026-10-22 only thanks, never an apology — Victor: *"nu vreau
să îți cer scuze … vreau să spui mulțumesc în cât mai amuzante moduri
multiculturale din Europa"*): *merci*, *grazie*, *dankeschön*, *tack*,
*ευχαριστώ*, *cheers*, *mersi* and Victor's own *săru-mâna*
(`WhipPleas.phrases`). No *sorry* anywhere, and **one word** (2026-10-31,
Victor: *"să fie întotdeauna un cuvânt … mulțumesc frumos, o să zici merci …
și româna nu uita: săru' mâna"* — two at most since 2026-10-29, *"un singur
danke … un cuvânt, două max"*): *grazie, bello*, *mersi, rege*, *să trăiești*
and the other pairs went, and a language keeps its one-word thanks; a
hyphenated *săru-mâna* counts as one. `WhipPleasTests` keeps both that way (`WhipPleas.maxWords`).
**Each one ends with its country's flag and nothing else** (2026-10-23, Victor:
*"să pui și steagul țării din care e acea mulțumire … să învățăm cultură"*):
*merci 🇨🇭*, *dankeschön 🇦🇹*, *cheers 🇮🇪*. Until
2026-10-29 the flag came first and a joke emoji closed the phrase (*mille mercis
🥐*); then the words went first, the joke emoji went and the country moved to the
end (Victor: *"scoate emoji-ul de la finalul frazelor … lasă doar țara … la
final. Începe cu cuvintele"*) — and *mulțam, legendă* went with its 🏆, since
without the trophy it read as nonsense. `WhipPleasTests` fails on any emoji
besides the flag. Catalan and Basque go under 🇪🇸 — emoji have no flag for
either. The flag's ISO code followed it as a subscript (🇫🇷₍FR₎, 50% size,
12% below the baseline — `WhipPleas.isoScale`/`isoDrop`), read back off the two
regional indicators, so a flag nobody recognises still says where it is from
(2026-10-23: *"codul ISO … mai bine subscript după [steag]"*). **Since
2026-11-30 the flag is on the line below, after the country's name, with no ISO
code** (Victor: *"steagul țării după numele ei (fără ISO code) să vină pe rândul
de sub"*): the words fly alone, the small white line under them reads *🇵🇹*, and
*Portugal 🇵🇹* once the word is explained (`WhipPleas.countryLine`). It was **Schengen
or euro only** from 2026-10-23 to 2026-11-11; Victor's own *pretty please 🇬🇧*
and the Japanese, Chinese, Indian and Moldovan ones asked for next ended it.
The rule now: **every flag has a voice** — `WhipPleasTests` fails on a phrase
without a flag, or with one missing from `WhipVoice.languageByCountry`. Up to
three words (`maxWords`; one from 2026-10-31 to 2026-11-10).

**Since 2026-11-11 every word is a *please*, not a thanks** (Victor: *"e un fel
de te rog frumos … por favor"*): *s'il vous plaît*, *per favore*, *onegai
shimasu*, *te rog frumos*. Present tense, a request — *otsukaresama* and *ai
tras tare* were turned down as praise for work already done. Japanese, Chinese
and Hindi are shown romanised and spoken from their native script
(`WhipVoice.nativeScript`).

**Since 2026-11-12 the list is eight and grows by voice** (Victor: *"o să
reducem la minim … și o să adunăm de la oamenii cu care mă întâlnesc fragmente
de voce ca asta ca să completez lista"*): *te rog io mult* and *săru-mâna* 🇷🇴,
*por favor* 🇪🇸, *per favore* 🇮🇹, *s'il vous plaît* 🇫🇷, *bitte* 🇩🇪, *pretty
please* 🇬🇧, *alsjeblieft* 🇳🇱. No Chinese, Japanese or Hindi until someone who
speaks them is recorded. Four words at most (*te rog io mult*). A new phrase
comes in with a real person's recording: `assetsDir/voices/<lang>-<ascii-slug>.m4a`
(`WhipVoice.recordedName`: `nl-alsjeblieft`, `ro-te-rog-io-mult`,
`fr-sil-vous-plait`), cut to the one word and loudness-matched to the TTS
(~−15 LUFS, mono) — recorded with addons' ⏺️ Record voice row. **A recording
beats Google**; the TTS stays the fallback for the phrases nobody has said yet.
Never committed: a stranger's voice is not this public repo's to publish. The
first one, *alsjeblieft*, was taken for Danish in the room and is Dutch —
Whisper (`language=nl`) settled it; check a new one the same way before naming it.

**Since 2026-11-18 the room's own country comes up a third of the time**
(Victor: *"the 'please' in the country I am currently in … should display with
33% probability (preference for local language)"*): `WhipPleas.Bag` keeps two
shuffle-bags, today's country's phrases and everyone else's, and draws from the
local one on every third crack, the first included (`WhipPleas.localEvery`) —
a count since 2026-11-20, not a ⅓ roll (Victor: *"one in every three, not
probability"*: the roll left long runs with no Portuguese in a Portuguese room). *Today's country* is the
Break timer's (`BreakTimer.country.tz` in addons' defaults, pinned at the day's
first timer start or picked by hand) when it is dated today, else the Mac's own
timezone — both mapped to ISO through the system's `zone.tab`. A country with no
phrase of its own leaves one bag of everything, as before. Sweden came in the
same day with *snälla* and *var så snäll* 🇸🇪 — ten phrases now.

**Every country of the room has at least two** (2026-11-18, the same evening):
🇳🇱 *alsjeblieft / alstublieft*, 🇫🇷 *s'il vous plaît / s'il te plaît*, 🇸🇪, 🇩🇪
*bitte / bitte bitte*, 🇮🇹 *per favore / per piacere*, 🇷🇸 *molim te / molim
vas*, 🇪🇸 *por favor / porfa*, 🇵🇹 *se faz favor / por favor*, 🇭🇺 *kérlek
szépen / légyszi*, 🇵🇱 *proszę / bardzo proszę* — 23 phrases. **22 since
2026-11-30**: *se faz favor* is out (Victor: *"scoate se faz favor din PT"*), so
🇵🇹 is the one room country with a single plea, *por favor* — the one a
Portuguese voice was recorded saying. Serbian's voice is
Google's `sr`. A country picked by hand in addons' ☕️ Break › Country (a remote
group abroad while Victor sits in Bucharest) wins over the Mac's timezone for
that day — `WhipPleas.hereISO` reads it, `testTodaysManualPickInAddonsBeatsTheMacsZone`
holds it.

**Since 2026-12-14 the two buttons split it** (Victor: *"ori biciu, ori
„mulțumesc". Să fie alternativ. Butonul stâng: biciul. Butonul drept să termin
cu câte o frază de mulțumire sau cu o frază de troll frumos"*): the **left
click** is the whip alone (`crackOnly`: lash + crack, no word), the **right
click** lashes in silence and says the word (`lashAndSay`). The right click's
lash is silent for `silentLashSeconds` (0.5 s) — `playCrack` refuses until
`silentUntil`, so even a hit on Clawd in that lash does not crack. The voice
still waits `sayAfterCrackMs` after the click. `WhipView.rightMouseDown` catches
it, so no context menu. What follows is the history of the single-click design.

**A left click cracked, then said the word out loud** (a right-click from
2026-11-17, Victor: *"să dea și bici și să și pronunțe cuvântul după ce plesnește
biciul"*; moved to the left click on 2026-11-27, Victor: *"there should be no
right mouse click, just left … Display the label and speak out the label"* —
the right click now does nothing). While the whip is up, a left click anywhere on
its panel cracks it (`forceCrack`: scripted flick, crack, a new word thrown), and the word that
crack throws is the one spoken — `sayAfterCrackMs` (0.4 s) after the crack, so
the room hears the crack first and the word after, never on top of each other
(`WhipOverlay.crackAndSay` → `throwPlea`). The word gets its country (English,
`Locale`) under it in white and holds still at full colour for `explainHoldMs`
(3.5 s), then rises on from where it held and fades (`WhipPleas.progress`).
Its SIZE runs on its real age (`WhipPleas.scale`), never on that frozen clock:
until 2026-11-20 a right-clicked word, explained at birth, held at the pop's
starting half size for the whole 3.5 s and then snapped to full size and 42 pt
up (Victor: *"they're small, then too big"*). From 2026-11-11 to 11-16 a
right-click only re-said the last word thrown, without a crack (and brought it
back if it had faded); that went. The
voice is Google Translate's TTS (`translate_tts`, `client=tw-ob`), one mp3 per
language+words in `~/.victor-effects/voice/`, all fetched in the background on
the first `show()` of a launch (`WhipVoice.prefetch`) so the room never waits on
the network; none of it is committed. The language is the flag's
(`languageByCountry`) unless the words say otherwise (`languageByWords`: Catalan
and Basque under 🇪🇸, French in 🇨🇭). Where Google has no voice (Maltese answers
400) or the Mac is offline, macOS's own voice for that language reads it. Only
while the whip is up: put away, the panel lets clicks through. Return and the
thumb buttons still throw a word, silently, without its country.

**Words never land on top of each other** (2026-11-27, Victor: *"the labels
should never overlap each other as they show up"*). Fast clicks throw word after
word at the same spot, and an explained one holds there 3.5 s. `throwPlea` asks
`WhipPleas.freeSpot` for the point nearest the launch point whose whole flight —
the word at its 115% pop, its country line, the 70 pt rise, clamped like
`drawPlea` clamps it (`track`) — stays `gap` (8 pt) clear of what every live word
has left of its own; the search walks a grid of half a word across and 30 pt
up/down. All words rise, so two flights that do not touch now never will.
`WhipPleaSpacingTests` throws ten 170 ms apart on one spot and in a corner.
in heavy pink, 41 pt with a **black** outline drawn UNDER the fill, round-joined
(one-pass fill+stroke cut seams through e, a, k, E; 34 pt and white until
2026-10-20), popping to 115% and floating 70 pt up over 1.95 s before it fades (1.3 s until 2026-10-21,
Victor: *"stay for fifty percent more time"*).
It appears **ahead of the pointer, the way it was moving** when the rope
snapped (2026-10-20, Victor: *"if it was heading … west, then the kind word
should appear … towards the tip … as it cracked towards the west"*): the
heading is the handle's travel over the last 200 ms (`headingWindowMs`, from
`handleTrail`), and the word lands as far out along it as the tip was from the
pointer (at least `minReach`, 100 pt) plus 60 pt (`throwBeyondTip`)
(`WhipPleas.launchPoint`). The line from the handle through the tip alone, the
first rule, threw it backwards on a flick — the tip trails behind a pointer
swung west until the very end. With no heading (under 15 pt of travel) that
line still decides; a tip curled back onto the handle sends it straight up. Drawn by `WhipView` itself, so it sits on the rope's
panel and keeps its size under ⌥-scroll like the rope does, and clamped inside
the screen so a crack at the bezel does not cut the word in half.

- **Owed, then paid.** `cracked()` (the funnel) only marks a plea owed; `tick`
  throws it on the frame the physics actually snaps — or when a scripted flick
  runs out without one. Either way it is thrown from **the lash** — where the
  tip was on its fastest frame while the plea was owed (`pleaLash`) — because
  by the end of a flick with no snap the tip has swung back to the pointer. A Return/thumb crack goes through the funnel
  *before* its flick, while the tip still hangs at the pointer, so throwing it there put
  the word in the wrong place.
- **A shuffle-bag, not `random()`** (`WhipPleas.Bag`): every word once per round,
  never the same one twice in a row, even across the refill (`WhipPleasTests`).
- Each word dies on its own clock (`lifeMs`, pruned in `tick`) — **even after
  the whip is put away** (2026-10-21, Victor: *"if I cancel the whip, the label
  should still be there for people to have fun"*). `hide()` takes the rope,
  the hidden cursor and the click-catching down at once, but leaves the panel
  up with `ignoresMouseEvents` until its last word is gone; a whip shown again
  on the same screen carries the words still flying onto its new panel. Only
  🛑 stop-all (`hide(keepingPleas: false)`) clears them on the spot.
  `isShowing` means the ROPE (`physics != nil`), not the panel. Not behind
  ✓ Subtitles — it is part of the whip, like the sparks on a hit.
- A click no longer types anything (2026-11-11): it cracks, like Return.
  `WhipMacro` and its scolding phrases are kept but nothing calls them.

## The mascot flinches — when the rope hits him

**Only a hit counts** (2026-10-16, Victor: *"să sară … doar dacă îi atinge
biciul, și atunci să apară niște scântei unde îl atinge"*). Until then every
crack anywhere on the screen made the ⌘⌃Q mascot jump. Now the whip reports its
rope every frame (`WhipController.onRope`: the links in global framebuffer
points, converted by AppKit so the ⌥-scroll shrink is included, plus how far
each moved), and `EmojiAnimator.whipLash` makes him jump only if:

- a link **moving at least 18 pt a frame** (~1100 pt/s; a crack's tip runs at
  260) — a rope draped over him or carried slowly across is not a hit;
- **outside the handle third** of the rope — that end is the pointer, and
  pointing at him is not hitting him;
- passes over a **drawn pixel** of him (`PeekAlphaMask`, a 128-px-wide copy of
  the picture's alpha read with a one-cell margin), not his box — the
  transparent corners around Clawd are a miss. Each link is walked every 5 pt
  (`lashSampleStep`) so a leg is not stepped over between two links, and the
  hit test takes him where he is drawn: staged for ⌥-scroll, mid-slide, mid-hop.

**And he gasps** (2026-10-20, Victor: *"both Claude Code and Copilot should
make a scary face or put an O mouth"*): every hop puts a dark **O mouth** on the
face for 0.75 s, popping in and fading out (`PeekOMouth`). Drawn as a sublayer,
not a second picture, so it rides the hop and works with any cut-out; the face
positions were measured off the two PNGs — under Clawd's `> <` eyes, and on
Copilot's face plate under his pill eyes — and are taken on the bare picture,
without the rim or the 🎅 hat. `/test/claude-peek/flinch` hops him (and the O)
without aiming a whip.

**Clawd's moods follow the pointer modes** (2026-10-25, `ClawdMood.swift`):
turning the 🔥 whip on makes him 😨 scared (sweat drops, a shiver — and if he
walks in while it is already out, he notices it 1.3 s after his hello), a hit
leaves him 😵 dizzy (swirl eyes, stars circling his head), 🙏 pray on — and every
man planted — makes him 🥺 hopeful, every 🫰 snap makes him 😎 cool. The faces
are a CoreGraphics port of John Heibel's MIT-licensed
[ClaudeAnimationBase](https://github.com/JohnHeibel/ClaudeAnimationBase) model
sheet, drawn on the canvas of the old `claude-icon.png` (461×363) so the frame,
the 🎅 hat and this hit-mask did not move; the O mouth now sits on the drawn
mouth (`ClawdArt.mouthFraction`). Copilot has no moods.

One hop per lash (0.35 s cooldown, a lash crosses him over several frames), and
**a few sparks fly where it hit**: a white flash and twelve short yellow streaks
thrown out of the contact point, gone in 0.6 s, `1/zoom` under ⌥-scroll. The log
says `🔥 whip hit claude-peek at x,y`. A Return/thumb crack is a scripted flick
from the pointer, so it hits him only if that flick sweeps through him.

The hop itself is unchanged (`EmojiAnimator.whipClaudePeek`): The whip already scolds the agent in the
terminal; this is the same joke told to the room instead of to the shell, and
the robot standing still through a crack aimed at him was the thing that read as
missing.

**One crack, one hop.** A scramble of four hops was tried on 2026-09-21 and was
too much animation for one sound — *"să sară doar o dată un pic la o lovitură de
bici și apoi să revenim la poziția originală"*. The repetition comes from the
whip, not from the hop: crack again and he jumps again.

**Each crack goes a different way.** `peekWhipHopDirections` is walked in order,
one entry per crack, and consecutive entries throw him to **opposite sides** —
so the second crack always answers the first. All of them go up; the leftward
ones are the small ones, because `claudePeekFrame` insets him by 4.5% of the
screen width (≈0.17 of his own height) while the whole screen is open to his
right. A list rather than `random()`, because a random pick repeats itself often
enough to be noticed and a cycle can be asserted in a test. The cycle restarts
whenever he walks on.

Four details are load-bearing:

- **He lands back where he came in.** The keyframes end at a zero offset and the
  animation is removed on completion, so the model layer is never written to.
  Twenty cracks leave no drift, and the `PeekHitPanel` laid over the landed
  frame stays a valid click target throughout (it does not chase the hop, for
  the same reason it does not chase the slide-in).
- **A crack mid-flight picks him up where he is.** The replacing animation
  starts from the offset the *presentation* layer is showing and rises from
  there (`liveWhipOffset`), instead of snapping him to the ground to start over.
  It reads that offset only while our own hop is what is moving him — during
  `slide-in` the gap between presentation and model is the entrance, not the
  hop, and feeding it in would have the jump fight the walk-on.
- **Additive is what buys the sideways half.** The first flinch was confined to
  `position.y` because that was the one keypath that could fight neither the
  `wiggle` on `transform.rotation.z` nor the `slide-in` on `position.x` — a
  crack 200 ms after ⌘⌃Q plays all three at once. `isAdditive = true` on
  `position` is *summed onto* whatever else is driving it instead of replacing
  it, so he can leave to the side and still ride the slide-in.
- **The five seconds start over** (`schedulePeekExit`), exactly as a costume
  change restarts them — sliding out mid-flinch because the timer was armed
  before the crack would read as a bug. So the whip is also a way to *keep* him
  on screen: crack again and he stays.

The hops are measured in **fractions of his own height**, both axes off the
height, so the two cut-outs (461×363 and 455×362) flinch identically and he has
survived being resized three times (21% → 42% → 41% → ~28.5% of the screen
height, all on 2026-09-21) without the jump needing a second thought. The tallest is 26% of his
height; every point is clamped to the room he actually has on that side
(`EmojiAnimator.peekWhipHop`). The clamp is the safety net, not the author: the
overlay clips at both bezels, and a flinch that beheads the robot on the
projector — or walks him off the left edge — reads as a broken effect rather
than as a joke. Since he hangs from 82% of the height there is 18% of clearance
against the 0.26 × 0.285 ≈ 7.4% he needs (it was 10.7% at 41%, so every trim
of his height only widens the margin). `PeekWhipJumpTests` asserts both fits
are real and not the clamp doing the work, on three screen sizes and both
cut-outs, plus that a crack is one hop, that consecutive cracks go opposite
ways, and that he lands on the pixel he came in on however many times he is hit
mid-air.

The wiring is `WhipController.onRope`, set in `EffectsEngine.toggleWhip`, so the
overlay stays a rope and a sound and knows nothing about what listens.
`onCrack` stays for whoever wants every crack (nobody, since 2026-10-16), and
`cracked()` is still the **one funnel** every crack passes through — sound, then
listeners. `PeekWhipJumpTests.testEveryCrackGoesThroughTheFunnel` parses
`WhipOverlay.swift` to keep a third `playCrack()` call site from quietly
skipping the second half.

## A click cracks — it no longer types (2026-11-11)

Victor: *"dacă apăs click pe whip să plesnească biciul dar să nu mai introducă
faster… în text"*. `WhipController.handleClick` is now `forceCrack()` — the
same scripted flick, sound and thank-you as Return. What follows is the macro
it used to fire, kept in `WhipMacro.swift` for the day it is wanted back.

`WhipMacro.sendCrackMacro` posts **Ctrl+C**, waits `interruptToTypeDelay`
(0.30 s, OpenWhip's number, so the interrupt lands before a new prompt), then
types one of `WhipMacro.phrases` (`FASTER`, `GO FASTER`, `Faster CLANKER`, …
verbatim from OpenWhip) and presses **Return**.

It goes to **whatever app has keyboard focus**, not to the whip. The panel is
non-activating, so showing the whip never steals focus — which is the point
(the terminal keeps it) and the hazard (so does anything else). Do not crack it
over a document you care about.

Typing is `CGEvent` + `keyboardSetUnicodeString`, not `osascript`: no process
spawn, and layout-independent.

## Dismissing it

Esc (its own `NSEvent` monitors, local and global), a second ⌃W, the menu row
again, or `GET /effect/stop-all` — the whip is an overlay like any other and
"silence everything" takes it down too (`EffectsEngine.stopAll`).

## Routes

| route | does |
|---|---|
| `GET /effect/whip`, `GET /test/whip` | toggle |
| `GET /effect/whip/crack`, `GET /test/whip/crack` | crack (a no-op while hidden) |

`GET /state` reports `whipShowing`.

## Parity with the original

`WhipPhysics` is a **byte-for-byte port of the operation order** inside
`update(now:)` — the same loop bounds, the same sequence of stretch / wall /
base-pose calls inside and outside the constraint-iteration loop. Reordering
them changes the rope's shape, so the order is load-bearing rather than
stylistic.

`tools/whip-parity/` holds the JS reference (`whip-physics.js`, extracted from
OpenWhip's `overlay.html`) and `generate-golden.js`, which runs it for a fixed
input sequence and writes `Tests/VictorEffectsTests/Resources/whip_golden.json`.
`WhipPhysicsTests.testSettleMatchesJSGolden` asserts the Swift simulation lands
on the same node positions. Change a constant in `P` and that test tells you the
rope is no longer OpenWhip's.

## 🙏 Pray — tile #9, the Ave Maria

**Praying men on the clicks of tile #9.** It was the whip's second mode behind
⌃⇧W from 2026-10-19 to 2026-11-05, when Victor moved it onto the tile: the music
and the effect both live on the tablet's thumbnail now, and ⌃⇧W only switches
🔥 whip ⇄ 🫰 snap. `PrayOverlay.swift`; started by `/sound/play/09_ave_maria.mp3`
(a play-path visual: it owns the audio) or `GET /effect/ave-maria`
(`/effect/pray` is the same thing; `/effect/pray/sing` is the click, for checking
it headless).

- **The press is silent; the first click starts the hymn and its subtitles**
  (2026-11-18, Victor: *"subtitles of Ave Maria should only be displayed after I
  click mouse and song starts playing"*). The hands come up at the press so there
  is something to aim with; `PrayController.sing()` starts the long take on the
  first click and `onHymnStart` puts the tile's caption track up, delayed by the
  Bluetooth wake-up + output latency (`SoundCaptions.captionedAtFirstClick` keeps
  the router from captioning the press). With no click at all the hands wait,
  silent, for the tile's clip (20.84 s) and go — the self-termination rule.
- **Its length.** From the first click, with no other click it lasts exactly the
  tile's clip (20.84 s plus any Bluetooth wake-up). A click can only push the end out, to that man's end
  (`PrayChoir.endMs`), and the hands, the men and the hymn all fade out together
  as the last one goes. To have something to stretch, the long take plays in the
  clip's place from the first second: `pray-hymn-tablet.mp3` is the same recording
  from the same point at the same loudness. ♾️ open-ended on the tablet
  (`OpenEndedTiles`), and only a re-press stops it: `stopTile`, not `onStop`, which
  also fires when the clip ends.
- **Exclusive.** Starting it puts the whip and 🫰 snap away (`hideModes`), and they
  put it away — one thing under the pointer at a time. Esc, a re-press and stop-all
  take it down.
- **His hands follow the pointer**, only them (2026-10-20, Victor: *"instead
  of the man praying just … his two hands"*), eased (`PrayController.follow`,
  0.35 a frame) so they drift after it, centred on it, breathing ±2%. They are
  the figure drawn through a traced outline (`PrayView.handsOutline`, unit
  coordinates of the 265×324 cut-out — a new picture needs a new trace), so the
  man (260 pt tall — 200 until 2026-10-30) is placed by his hands and grows around those very pixels. Same panel
  (`WhipPanel`, `maximumWindow`) and the same `ZoomedPanel` mapping every frame,
  so ⌥-scroll and the ⌥⇧ zoom treat him exactly as they treat the rope.
- **The wheel sizes him** (2026-11-14, Victor: *"scroll cu mouse-ul în sus, mâinile
  și omul care apare după să își mărească dimensiunea până la 3x"*). Scroll up
  grows the pointer's hands about the pointer, a notch of ×1.12 at a time, from
  the 260 pt they come up at to 3× that; scroll down brings them back, never
  below 1× (`PrayScale`, pure). A click plants a man of the size the hands had
  (`Prayer.scale`) — ray and glow scale with him — and the men already planted
  keep theirs. The view takes the wheel (`PrayView.scrollWheel`), so the window
  underneath does not scroll. Every press of the tile starts at 1× again — the
  size is not remembered, unlike 🫶 (2026-11-15; it was for one day). `/effect/pray/bigger` and `/smaller` are one notch each. Sprites
  are cached per size (`cachedSprites`), so the budget below holds per man at
  1×; a 3× man covers nine times the pixels.
- **A click plants a man, nothing is typed** (2026-10-20, Victor: *"when I
  click the hands remain there, and the human appears behind those hands … I
  can click multiple times to put multiple people praying"*). His hands stay
  on that spot and the pointer keeps a fresh pair, drawn over everyone, so the
  next click plants another (`PrayChoir`, at most 20, 8 until 2026-11-04 — the oldest makes room).
  Each one lives on his own clock: the rest of the man fades in around the hands (`manFadeInMs`,
  0.8 s), and at `lightDelayMs` (1.5 s) a ray of light drops on him from the
  top of the screen, slanting in from the upper left (`beamTiltDegrees`, 18°
  off the vertical; falls in 1.35 s, `beamFallMs`, three times the first try;
  shimmers; a halo over his head was the
  first try and went on 2026-10-20) and once it lands a golden glow comes up
  behind him, slower still (`glowUpMs`, 2 s). Man, hands, ray and glow fade out
  together over the last second (`fadeOutMs`) of his 9.5 s (`singMs`; 8 s until
  2026-10-20), and he is gone. Rays and glows are all drawn before any man.
  Planted men are kept in view points, so under the zoom they stay on the
  desktop spot they were planted on, like a window would.
  **The frame is budgeted** (2026-11-04, when the cap went from 8 to 20): this
  view redraws the whole screen on the main thread at 60 Hz, and twenty lit men
  took 174 ms a frame on the 3456×2234 Retina, ~6 fps, with clicks and HTTP
  queued behind it. Now 38 ms (~26 fps) at twenty, the worst frame, and 19 ms at
  eight: rays and glows go into one half-size buffer (`renderLight`, soft, so
  nothing is lost) blown up once, and each man is a sprite resampled once
  (`sprites`), with the hands stamped only while they are ahead of him. Measured
  by drawing `PrayView` into a bitmap; the remaining cost is 8 ms for that blow-up
  and ~2 ms a man. Going further means real `CALayer`s, which would also have to
  follow `ZoomedPanel`.
- **One Ave Maria for all of them.** The first click starts the hymn at the tile's
  level — `pray-hymn-tablet.mp3` when `assetsDir` has it, else
  the shipped `pray-hymn-long.mp3` (47 s, `Resources/CREDITS.md`).
  **They are the same Schubert and still not the same song to the room**
  (2026-10-21, Victor: *"it's another melody … find exactly the one the tablet
  snippet was cut from"*): the shipped take is Dorothea Fayne, the tablet's
  `09_ave_maria.mp3` is Barbara Bonney & Geoffrey Parsons (Warner, 1994) from
  16.57 s of the track. Shazam named it, a waveform cross-correlation placed
  it (0.6–0.9 per second), and `pray-hymn-tablet.mp3` is 47 s of that
  recording from that very point, at the tablet clip's loudness. Commercial,
  so a drop-in, in the private copyright ledger; it has its own name because
  the guard fails on a tracked file that shares a name with a ledger entry; a click does not restart it or add a voice, it
  only pushes its end out to that man's end — and takes back a fade already
  under way (0.3 s back up). It fades to silence over `hymnFadeMs` (1.2 s)
  ending exactly as the last man goes. Its own `AVAudioPlayer` in
  `PrayController`, not `playOverlapping`: a later click has to reach that one
  voice. Hiding him fades it in 0.2 s. Return and buttons 6/7 still mean
  nothing here — they are the whip's.
- **The picture is a drop-in** (`docs/assets-and-licences.md`): a stock
  illustration with its white background flood-filled away; without it he is a
  🙏 glyph. The hymn ships; if it is ever missing the old 9.5 s drop-in
  `pray-hymn.mp3` (the soundboard's Ave Maria, faded) stands in and simply
  ends early under a long choir, and without either the light falls in silence.
- **⌃⇧ held is also addons' emoji-picker hold**, and this tap eats the W before
  addons sees it, so the hold is never marked as a shortcut: a ⌃⇧ kept down past
  the picker's delay still opens it. A quick chord does not.
- **The real arrow is hidden while he — or the whip — is up** (`CursorHide`,
  shared with the heartbeat and the 🔍 glass; 2026-10-20). Each overlay takes
  one hide on show and gives exactly that back on hide, and re-asserts it at
  4 Hz within 100 pt of a screen edge, where the menu bar or the Dock would
  bring the arrow back.
- Counts as running for the 🛑 (`prayIsShowing`), and `GET /state` reports
  `prayShowing`.

## 🫰 Snap — the third mode (⌃⇧W ×2)

**The pointer becomes a hand that snaps its fingers** (2026-10-20, Victor:
*"another way to whip … a snap of the fingers … an animated transparent GIF …
on click it actually snaps"*). `SnapOverlay.swift`; reached by ⌃⇧W pressed while
🙏 pray is up, the `🫰 Snap` menu row, or `GET /effect/snap` (`/effect/snap/click`
is the click).

- **The hand IS the pointer**: glued, not eased like pray's hands, held by the
  point where thumb meets middle finger (`SnapView.hotspot`, unit coordinates
  of the 370×520 cut-out), 340 pt tall (170 until 2026-10-30; the burst lines and the 🫰 fallback scale with it). Same `WhipPanel` + `ZoomedPanel`, same
  `CursorHide`.
- **A click snaps**: frame 0 of `finger-snap.png` is the hand at rest; a click
  plays every frame after it once, each for its own delay — a black silhouette
  (50 ms), a white one (60 ms), the finger down on the palm (450 ms) — then it
  rests again. A click mid-snap starts it over. A fan of nine short white lines
  flies off the fingertips (`burstMs`, 320 ms) and one of
  `finger-snap-1..3.mp3` plays at the tablet's level × 0.8, not Bluetooth
  compensated (the overlay keeps the link warm, like the whip). Nothing is typed.
- **The picture is a photo, shipped** (`Resources/CREDITS.md`): Wikimedia
  Commons' CC0 *Finger snapping impact frame.gif* (a real hand on a grey wall,
  with two anime-style impact frames), cut out with rembg/BiRefNet, cropped,
  the wrist faded out, saved as an **APNG** — a GIF has one bit of alpha and
  the cut-out's soft rim went jagged on a dark desktop. `SnapFrames` reads GIF
  and APNG alike, the **unclamped** delays (ImageIO clamps the plain key to
  100 ms, which would slow the 50–60 ms impacts down), so a nicer
  `finger-snap.gif` dropped into `assetsDir` wins without a build, as long as
  its frame 0 is the rest pose. Without either it is a 🫰 that pops.
- Counts as running for the 🛑 (`snapIsShowing`), stop-all takes it down, and
  `GET /state` reports `snapShowing`. `SnapFramesTests` covers the frame
  timing and that the corners are transparent.

## 🤠 Posse — the third way to whip (⌃⇧W ×3)

2026-12-01, Victor, after an Instagram reel of someone's Claude plugin calling in
"Verstärkung" (reinforcements): *"al treilea mod de a da whip … să vină mai mulți
oameni compuși din bețe, stickmen, care să dea bice din mai multe părți la ecran.
6, 7, de câte ori fac click, și să înceapă să mă biciuie exact ca în filmul ăsta."*
`PosseOverlay.swift`; the cycle is now 🔥 whip → 🫰 snap → 🤠 posse → 🔥.

- **The pointer is the victim**: the real arrow stays (unlike the whip and snap,
  which hide it) and the men lash at wherever it is, following it when it moves.
- **Showing the mode brings the first man at once** — the fedora, the reel's
  leader — so ⌃⇧W's switch is seen. **Every left click brings one more**, up to
  `PosseCrew.maxMen` (7): each walks in from off-screen on the side of his
  station (left, right or below), with a hat nobody else wears (fedora, chef,
  crown, cap, sombrero, top hat, hard hat) and a bubble for 1.9 s — *Bin da!*,
  *Jawohl, Chef!*, *Am venit, șefu'!*, *Yes, boss!*, *La ordin!*, *Agli ordini!*…
- **Stations** ring the pointer at 250–330 pt (`slotAngles`: left, right,
  up-left, up-right, down-left, down-right, below), clamped so a whole man stays
  on screen. Each lashes on his own beat (0.95–1.35 s): a slow wind-up with the
  rope trailing over his head, a fast strike whose tip lands on the pointer at
  `crackAt` (62% of the cycle), then the rope falls slack.
- **Each landing cracks**: one of the whip's `whip_A..E.mp3` at its snap onset,
  at 0.5 × the tablet volume (seven men at the lone whip's 0.64 was a firing
  range), cracks closer than 90 ms heard as one; an orange star and a word
  (*pac!*, *knall!*, *crack!*, *zbang!*, *clac!*, *pow!*) where it landed; 🦀
  Clawd scared.
- **A click with all seven on screen** makes every man standing at his post
  strike at once (`strikeAll`).
- Esc, ⌃W, the `🤠 Posse` menu row, stop-all — gone, men and all; showing it
  again starts from one man. No deadline of its own, like the other modes.
- No pleas and no Return/thumb-button crack here: the click is the summons.
