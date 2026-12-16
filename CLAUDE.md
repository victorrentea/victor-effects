# victor-effects — agent notes

The presentation-effects half of `victor-mac`: overlays, the soundboard,
the whip, the HTTP API on **55124**. The addons app keeps **55123** and proxies
every effect/sound route here, so local tools and the tablet never learned a new
port.

## Where to read first

| zone | file | you want it for |
|---|---|---|
| the effect catalogue | `docs/overlay-effects.md` | what each `/effect/<name>` draws and how long it lives |
| 🔥 whip | `docs/whip.md` | ⌃W (selected mode on/off), ⌃⇧W (next: 🔥 whip → 🫰 snap → 🤠 posse), #9's 🙏 pray, the crack macro, the OpenWhip parity harness |
| sound routing | `docs/sound-routing.md` | `soundsDir`, the manifest, Bluetooth compensation |
| HTTP contract | `docs/http-api.md` | every route, the webhook, `tiles.json` |
| thumbnail panel | `docs/thumbnail-panel.md` | the right-⌘ soundboard grid |
| 🎤 karaoke tuner | `docs/karaoke-tuner.md` | retiming captions on the web, `caption-edits.json`, `tools/karaoke-sync.py` |
| testing | `docs/testing.md` | the `/test/*` hooks |
| deploy | `docs/deployment.md` | build-app.sh, LaunchAgent, TCC, code signing |
| install & release | `docs/install-and-release.md` | `install.sh` (what users run), `tools/release.sh`, what the clean-VM runs found |
| licences | `docs/assets-and-licences.md` | what may be committed; `assetsDir` drop-ins; the copyright guard |

**Read the zone's doc BEFORE touching its code.** Most of the constants in there
were arrived at by being wrong in front of a room first; the details are
load-bearing, not commentary. When you change something, edit that zone file —
this one only routes.

## Rules

- **Deploy after any code change**: `git push && ./build-app.sh`, then
  `pkill -f "Victor Effects"; open "/Applications/Victor Effects.app"`.
  Never start the app by its binary path (`.../Contents/MacOS/Victor Effects`) —
  macOS then registers it as a *second* app by path and its TCC grants
  (Accessibility, Screen Recording) do not apply.
- **Self-termination rule.** Every `show*` schedules its own removal. A
  `stop-all` or a `/sound/stopped` from a client is an *optimisation*, never the
  thing that ends an effect — with two processes, a missing stop is now also a
  missing proxy hop, and an effect that only dies on a remote message would stay
  on screen forever.
- **`build-app.sh` runs `swift test` first and refuses to deploy on a failure**
  (`SKIP_TESTS=1 ./build-app.sh` forces it, for a hotfix mid-workshop). A
  convention held together by string keys is only protected by a test that
  actually runs, and the deploy is the moment the drift would reach the room.
- **🎬 Every Video Snippet is on YouTube, in its current version — a rule, guarded by the build.**
  Adding or changing a snippet (the tablet's page 2: `victor-mac/videos/videos.json`,
  its mp4 or its `.srt`) is not done until it is published:
  `cd ../victor-vibe-board/tools/youtube-publish && python3 -m ytpub publish --upload`
  (the played window with its subtitles, public unless the copyright check blocks it everywhere;
  the workshop summary links each played snippet through that upload). `VideoSnippetsOnYouTubeTests`
  asks the publisher (`ytpub status`) and fails on any snippet new or changed since its upload, so
  `build-app.sh` refuses to deploy until it is; skipped where those sibling checkouts are absent.
  No cron or LaunchAgent does it behind your back (Victor, 2026-10-22: a rule, not a job).
- **📸 The README shows the panel as it is now — guarded by the build.** After a tile, a Video
  Snippet or the panel's look changes: `tools/readme-shots.sh`, look at `docs/img/`, commit and push it.
  `ReadmeShotsTests` redraws both pages and compares them with the committed pictures, so
  `build-app.sh` refuses to deploy over a stale one. Never replace them with a hand-taken screenshot.
- **The FX badge (𝓯𝔁 top-right on a tile, the ⭐ until 2026-10-22) = "this
  tile also animates the desktop", and it is a promise, not a label.** One function answers it — `EffectsCatalog.effectName(forAsset:)` —
  and `/effects/assets`, `effectsHash` and the `effect` field `GET /tiles` stamps
  on each tile are all views of that one answer. The tablet keeps no list: it
  reads `effect` off the `/tiles` rows it already draws the grid from and
  re-fetches only when `effectsHash` moves in a `/ping`, so that half cannot
  drift. This half can, silently — `fireEffect` answers an unknown name by
  *logging*, and a new inside-the-clip effect lives in `EffectsEngine.playSound`
  where no map can see it. Two guards: `SoundEffectMapDriftTests` PARSES
  `EffectsEngine.swift` (the switch labels, the `if name ==` special cases)
  instead of comparing against a second copy, so the only way to make it pass is
  to make the thing true; `EffectsCatalogTests` writes the 59-name set out by
  hand, so a change to the promise costs a deliberate edit in the file that IS
  the promise. Adding an effect to `playSound` without deciding about its star
  fails the build with the name of the list to edit. Details in
  `docs/http-api.md` under **the ⭐ catalogue**.
- **This Mac owns the soundboard, not just its effects.** Three things the
  tablet used to decide for itself now arrive from here and are re-read whenever
  a hash in `/ping` moves: the grid itself (`GET /tiles` — order, columns,
  labels, `restartable`, ©, and the `effect` field behind the ⭐; `tilesHash` +
  `effectsHash`), and the press counts behind its green dots (`GET /usage`,
  `usageHash`). The tablet caches the last `/tiles` body on disk and builds from
  it at launch **before** its own bundled copy, so a board that boots with no Mac
  in reach still shows this Mac's last word. Anything that changes what a tile IS
  belongs in `tiles.json` or `EffectsCatalog`, never in Kotlin.
- **`UsageCounts` counts every press, from every surface.** The tablet reports
  its own (`/sound/pressed/`, `/alarm/start` for the siren) and the panel presses
  through the same router in-process, so one counter sees both — the panel's
  presses were invisible to the dots before. Stored in `usageFile`
  (`~/.victor-effects/usage.json` by default), NOT in `soundsDir`: that folder is
  a git checkout of the tablet repo.
- **Visual tests go on the non-projected screen.** The built-in retina is the
  overlay screen and may be mirrored to a room.
- **Only media we may publish is committed** (`docs/assets-and-licences.md`):
  own work, or licensed for redistribution and credited in
  `Sources/VictorEffects/Resources/CREDITS.md` / `starter-pack/credits.json`.
  One deliberate exception: `soundboard/` (the maintainer's 108 tablet MP3s, published
  knowingly on 2026-11-16 — `docs/assets-and-licences.md`). Nothing else is exempt.
  Anything else lives in `assetsDir` and is looked up with
  `EffectsResources.url(name, ext)`; `build-app.sh` runs `copyright-guard.py`,
  which fails if a file from the private ledger is tracked here.
- **Every `AVAudioPlayer` is built with `SoundManager.player(…)`** — it refuses
  until the launch warm-up is done, because a player built on the main thread on
  a cold system froze the app for minutes (`AudioGateTests`).
- **This repo is public.** No paths under a home directory, no client names, no
  tokens. Anything machine-specific belongs in `EffectsConfig`.
- The HTTP handlers and the in-process callers share one entry point,
  `EffectsRouter.dispatch(_:)`. Add a route there, not in the socket code.
  `dispatch` is **main-thread only** (it asserts it); the socket path wraps it in
  `DispatchQueue.main.sync`, the thumbnail panel calls it directly.
- **One event tap, `EffectsHotkeyTap`.** ⌃W / ⌃⇧W (swallowed; toggle the selected mode / pick the next), the ⌘⌃ desktop-effect keys Q U I O 0 9 8 7 6 5 (swallowed; from Victor Mac on 2026-11-25, still drawn on its ⌘⌃ sheet — `docs/overlay-effects.md`), the Return/buttons-6-7
  crack and the right-⌘ panel hold (plus its right-⇧ video page) all live in it. A second tap would mean a
  second re-enable path for the same fragile resource and a second Accessibility
  failure to explain. Only ⌃W, ⌃⇧W, the ⌘⌃ effect keys and **a left click on the visible thumbnail panel** ever return `nil` — the window server does not deliver clicks to the panel, so the tap does (`PanelHitBox`, `docs/thumbnail-panel.md`); everything else passes through.
- **The ⭐ menu is not a second surface.** Nine rows: `✨ Effects` (Right ⌘),
  `🎦 Videos` (Right ⌘⇧), `🔥 Whip` (⌃W), `🫰 Snap` (⌃⇧W), `🤠 Posse` (⌃⇧W), `✓/x BT Keepalive` (the Bluetooth
  keep-alive's switch — `docs/sound-routing.md`), `✓/x Subtitles` (soundboard
  captions AND video `.srt` lines, off by default — `docs/overlay-effects.md`), ⓘ Built <stamp> (opens the GitHub repo) and ⏻ Quit
  — plus ⚠️ Accessibility while that grant is missing. **No row carries a
  `keyEquivalent`**: `NSMenu` draws key equivalents in a column outside the
  titles that a tab stop cannot reach, so one native ⌘Q left every hint an icon
  and a half short of it (fixed 2026-09-14, `MenuBar.layOutHints`). Gestures are
  hints in an attributed title; ⌘Q is claimed by `menuHasKeyEquivalent` for the
  length of one open menu; every row opens with a glyph of emoji width (Quit's ⏻
  is an SF Symbol *image*, 21 pt, the way addons does it) so the words line up
  on the left the way the gestures line up on the right. **Stop-all is the icon
  itself** since 2026-09-13, and it is an EMERGENCY stop: while anything is
  running the ⭐ turns 🛑 and a plain click stops everything (layered effects,
  sound, progress bar and an armed 🔥 whip, in one `stopAll()`), right-click (or
  ⌃-click) opens the menu in either state. The click decides on a **live** read
  of `EffectsEngine.isAnythingRunning`, never on the drawn icon — the icon
  *polls* that same accessor every 0.3 s (the self-termination rule means most
  effects end with nobody announcing it), and answering a panicked click from a
  lamp that is up to 300 ms stale would open a menu over exactly the demo that
  needs killing.
  The menu is therefore detached (`statusItem.menu` nil, re-attached for one
  `performClick`) — an attached `NSMenu` swallows the button's action
  (`docs/overlay-effects.md`).
  The 39-row ⭐️ Effects submenu went on 2026-09-12, and with it the panel's
  checkbox, its "show now" and "Reload tiles.json" rows and "Open config
  folder": the panel shows the same effects as *pictures*, in the layout the
  room already knows from the tablet, and every row removed had a route or a
  gesture doing the same job (`/effect/<name>`, `/config/reload`, the right-⌘
  hold, a show that now re-reads `tiles.json` itself). A menu row that
  duplicates a picture is a second list to keep in step, and this repo has
  already paid for one of those. `docs/thumbnail-panel.md`.
- **Menu titles are checked in dark AND light.** The BT Keepalive tick lives in
  the title (a real `state` opens a gutter that shifts every row right) and is
  plain-text ✓/x: the emoji ✔️/✖️ tried first are black glyphs and vanished on
  the dark menu (2026-09-23). `swift test --filter MenuKeepAliveRowTests` asserts
  contrast and width and leaves `menu-rows-{light,dark}.png` in `$TMPDIR` —
  look at both after any menu title change.
- **The two apps degrade independently.** Addons answers `effectsUp:false` while
  this app is down; this app's webhook is fire-and-forget. Never introduce a
  dependency that makes one wait for the other. **The panel's 🎬 video page is the
  one bent case** and it is bent deliberately: the list and the play route live
  only on addons (`addonsBaseURL`, never a hardcoded port), the wait is capped at
  **1.5 s**, it happens on that page alone, and its failure mode is a tile reading
  *no videos (addons down?)* — not a hang and not a missing panel. Any further
  cross-app call owes the same three things: a config key, a timeout, and a
  visible degraded state.

## Memoria lui Claude

Memoria generală (cine e Victor, cum vrea să lucrezi) e în repo-ul privat `victorrentea/assistant`.
Într-o sesiune din cloud, atașează-l la sesiune și urmează-i `CLAUDE.md`-ul. Pe Mac se încarcă singură.
