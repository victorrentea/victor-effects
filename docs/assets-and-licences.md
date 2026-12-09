# Assets and licences

**Rule: nothing in this public repo is someone else's work unless its licence
allows redistribution, and its origin is written down.** A file whose origin
nobody recorded counts as someone else's.

## The audit of 2026-10-14

Every binary that was committed here was traced through the history of this
repo and of the private repo it was extracted from, through the docs and the
generator scripts, and looked at. 34 files left the repo:

- **9 identifiable third-party works** — the Counter-Strike AK-47 sprite, its
  draw sound and the CS key art (Valve); the Death Star render (Lucasfilm); the
  Minions GIF (Universal/Illumination); the Claude and Copilot logos
  (Anthropic, GitHub); and the app icon, which was Apple's own 💥 emoji glyph
  rendered by a script — replaced by the menu bar's 𝓯𝔁 drawn large (`tools/make-icon.swift`).
- **25 with no recorded origin** — GIFs and sprites downloaded over the years
  (applause hands, blood drip, bullet hole, cavalry knight, chainsaw sheet,
  confetti pop (replaced by a CC0 party popper, shipped), drum, ECG line, explosion, falling bomb, fire alarm, fire and
  fireball sheets, game-over, gong, heartbeat dog, leg, phoenix art
  and cry, red phone, Santa hat, "wasn't me", wolf howl, Zorro fire).

What stayed is listed with its licence in
`Sources/VictorEffects/Resources/CREDITS.md`.

**Removing a file from `master` does not remove it from the history.** The
files above are still reachable in older commits until the history is
rewritten (`git filter-repo --invert-paths --path …` + a force push), which is
the maintainer's call.

## How the effects find their pictures now

`EffectsResources.url(name, ext)` asks `assetsDir/<name>.<ext>` first
(`~/.victor-effects/assets`, see `EffectsConfig`), then the copy inside the app.
So:

- on the maintainer's Mac the pulled files sit in `assetsDir` and every effect
  looks exactly as before;
- on any other Mac those effects **degrade quietly** — the same contract the
  large optional assets (love hands, brother, gangnam, minions) always had: no
  crash, no error dialog, a log line, and either a simpler drawing or nothing;
- anyone can drop their own file under the same name into `assetsDir` and the
  effect picks it up on its next run.

The drop-in names (the tests check every one the code asks for is either
shipped or listed here):

`ak47.png` `ak47_draw.mp3` `applause-hands.gif` `blood-drip.gif`
`bullet_hole.png` `cavalry.png` `chainsaw-frames.png` `claude-icon.png`
`confetti.mp3` `copilot-icon.png` `counter-strike.png` `death-star.png`
`drum.gif` `ecg_line.png` `explosion.gif` `falling-bomb.png` `fire-alarm.gif`
`fire-frames.png` `fireball-sun.png` `game-over.png` `geppetto-icon.png` `gong.gif`
`heartbeat-dog.png` `leg.png` `phoenix.mp3`
`phoenix.png` `red-phone.png` `santa-hat.png` `wasnt-me.gif` `wolf-howl.gif`
`zorro_fire.gif`

**People's voices** for the whip (`voices/<lang>-<slug>.m4a`, e.g.
`voices/nl-alsjeblieft.m4a`) are drop-ins too and never committed: recordings of
real people, with no licence to publish them (`docs/whip.md`). The name is
computed from the phrase, so they are not in the list below.

Plus the ones that were never in the repo: `brother_full.gif`,
`love_hand_left.png`, `love_hand_right.png`, `pngtree-fail-stamp-cleaned.png`,
`wazzup.png`, `siren_lamp.png`, `scared_cat.gif`, `red_button.gif`,
`phoenix-rising.mov`, `phoenix-rising.mp3`, `universal-minions.mp3`,
`praying-man.png` (a stock illustration, white background flood-filled away)
and `pray-hymn.mp3` (the first 9.5 s of the soundboard's Ave Maria, faded out —
both for 🙏 pray, 2026-10-19; the hymn is only a fallback since 2026-10-20, when
a CC BY take, `pray-hymn-long.mp3`, started shipping in Resources),
`opus-claw.mp3` (🤖 opus, 2026-10-27: the 0.6 s ring of the YouTube clip "Sword pull out -
sound effect" by Paracetamol Sounds, played once per claw — silent claws without it),
`small-dog.gif` (🐕 #44, 2026-10-26: Maresch&Sturm's Dribbble shot "Basti is barking",
BiRefNet-matted and re-timed to bark on the clip, `docs/overlay-effects.md`),
`eye-tower.mp3` (👁️ ⌘⌃7, 2026-11-20: the first 20 s of the YouTube upload "The one ring theme"
(Dw6BCAZqkaQ, Victor's pick), Howard Shore's film score, faded and loudness-normalised — a silent eye without it),
`eye-fire.png` + `eye-fire.json` (👁️ ⌘⌃7, 2026-11-27: makeagif.com's "The Eye of Sauron (Free Stock
Footage)" GIF, Victor's pick off Google Images, licence unknown, keyed and packed into a sprite sheet by
`tools/make-eye-fire.py` — the eye is drawn in code without it),
`eye-tower-drawing.png` + `eye-tower-drawing.json` (👁️ ⌘⌃7, 2026-11-27: Elliott Wells' shaded drawing
of Barad-dûr off a Pinterest pin Victor picked — earlier that evening a fan's signed ink drawing, kept beside
it as `eye-tower-drawing.ink-photo.*` — licence unknown, cut out and darkened by
`tools/make-eye-tower-drawing.py`, which also measures where its eye goes — the bundled Wikimedia tower
stands without it),
`terminator.mp4` (🤖 tile 55b, 2026-12-09: the opening shot of *Terminator 2* off the YouTube upload
"Terminator 2 - short intro theme (4K)" (9VBv4LL8rR8, Victor's pick), film footage, its credits inpainted
away by `tools/make-terminator.py` — the theme plays alone without it),
`grilled.mov` (🔥 ⌘⌃8, 2026-11-19: keyed by `tools/make-grilled.py` out of a clip Victor
generated with Gemini, sound inside — no grill without it),
`power.mov` (⚡ ⌘⌃6, 2026-11-20: keyed by `tools/make-power.py` out of a clip generated with
Gemini, its ending played backwards, sound inside — no lightning without it),
`cricket-moon.mov` (🦗 tile 12, 2026-11-04: keyed by `tools/make-cricket-moon.py` out of a clip
Victor generated with Gemini; the tile is plain noise without it),
`cricket-brush.png` (🦗 the black stroke behind him, 2026-11-05: cut out by
`tools/make-cricket-brush.py` from a 643x360 Adobe Stock thumbnail Victor copied off Google
Images, unlicensed, so it stays out of the repo),
`pray-hymn-tablet.mp3` (47 s of the commercial recording the tablet's Ave
Maria was cut from — preferred over the shipped take, 2026-10-21, `docs/whip.md`),
`finger-snap.gif` (optional: a nicer snapping hand for 🫰 snap, which ships its
own CC0 `finger-snap.png` and uses the GIF only when one is dropped in — frame 0
must be the rest pose, `docs/whip.md`) and the
folders `gangnam_frames/`, `skull-boom/`, `universal-minions/` and `tsunami-wave/`
(🌊 tsunami: 60 RGBA frames keyed by `tools/make-tsunami-wave.py` out of a clip Victor
generated with Gemini on 2026-10-31 — until then out of usagif.com's
"ocean-wave-6-big-fast-blue-wave" GIF, no licence stated; the drawn breaker runs without them).

## The soundboard

The app ships a separate **starter pack** (`starter-pack/`), sourced only from
CC0 / public-domain / CC-BY material and from sounds synthesized for this
project, each file credited in `starter-pack/CREDITS.md` and checked by
`tools/check-starter-pack.py`.

### The published soundboard (2026-11-16)

`soundboard/` holds all 108 MP3s of the maintainer's tablet soundboard
(`victor-vibe-board/app/src/main/assets/`), published **knowingly**, third-party
material included: almost all of it is YouTube rips or a commercial library
(Sound Ideas), and the maintainer accepted that risk for the public repo. The
ledger still marks every one of them `publish: false`; `copyright-guard.py check`
skips `soundboard/` for that reason and nothing else.

`docs/img/panel-*.jpg` (2026-11-17) are the README's two screenshots of that same
board, thumbnails and all, published on the same decision. Nothing else is exempt.

## The guard

`tools/copyright-guard.py check` runs in `build-app.sh` and `tools/release.sh`.
On the maintainer's Mac it reads a private ledger (sha256 of every file in the
private soundboard and `assetsDir`, each classified) and fails if any of those
bytes is tracked in this repo. Elsewhere the ledger is absent and the check
says it skipped.
