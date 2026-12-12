# The Thumbnail Panel — the tablet's board on the Mac

Hold the **right ⌘** and the tile grid that lives on the tablet appears on a
screen the room is not looking at. Release it and it is gone. Click a tile and it
plays exactly as a tablet press would, because it is the same code path.

It exists because the tablet is not always in reach, and because a grid of 91
pictures is a faster way to find a sound than a menu of 91 words.

**The tablet has two pages, and so does this.** Add the **right ⇧** to the hold
and the panel shows the 🎬 video snippets instead — the tablet's page 2, in the
same order, with the same `#NN`.

| trigger | page |
|---|---|
| right ⌘ alone, held ≥ 180 ms | **effects** — the 91 soundboard tiles |
| right ⌘ **+ right ⇧**, either order, while ⌘ is down | **videos** — the 🎬 snippets |
| let go of ⇧ (⌘ still down) | back to the soundboard, **in place** |
| let go of ⌘ | hidden |
| ⌃, **⌥** or **left** ⇧ joining, or any key | cancelled / hidden — somebody else's shortcut |

**The second key was right ⌥ for one afternoon** (`782d89c`) and had to move:
right ⌘ + right ⌥ is **Wispr Flow's push-to-talk**, so every dictation raised a
soundboard over the screen. ⌥ is now in the cancelling set with ⌃ — either hand,
no device-bit distinction — which is what keeps the panel out from under a key
somebody is holding to talk. `testWisprPushToTalkNeverOpensThePanel` is that
promise, in both orders.

| file | what it is |
|---|---|
| `ThumbnailPanelController.swift` | the feature: `PanelPage`, `PanelHoldRule`, the hold timer, show/hide/switch, reload |
| `ThumbnailPanel.swift` | the window — and it holds **both** grids |
| `ThumbnailPanelPlacement.swift` | **which screen and what frame** — pure, unit-tested |
| `ThumbnailGridView.swift` | page 1: columns, cell size, order |
| `TileView.swift` | one sound tile + `TileImageCache` |
| `SoundboardPress.swift` | what a press *means* on page 1 |
| `TilesManifest.swift` | the tile list itself (`docs/http-api.md`) |
| `VideoGridView.swift` | page 2: the 16:9 grid, `VideoTileView`, `VideoThumbCache` |
| `AddonsVideos.swift` | page 2's data and press: `AddonsClient`, `VideosManifest`, `VideoPress` |

## The trigger: right ⌘, held ≥ 180 ms

One rule inside `EffectsHotkeyTap` — the same tap that owns ⌃W, because a tap is
a shared fragile resource and three of them would mean three re-enable paths and
three Accessibility failures to explain.

- `.flagsChanged` with `keyboardEventKeycode == 54`
  (`EffectsHotkeyTap.VK_RIGHT_COMMAND`). **Left ⌘ is 55 and is deliberately not
  matched**, so every left-hand ⌘ shortcut is untouched by this feature.
- **Alone, except for the right ⇧**: `EffectsHotkeyTap.decideModifier` arms only
  when ⌃ and ⌥ are absent and any ⇧ that is down is the **right** one, and
  **cancels** if one of the others joins mid-hold. ⌃⌘, ⌘⌥ and left-hand ⌘⇧ are
  shortcut layers other apps own — the panel must not appear underneath somebody
  else's chord. Caps lock and fn are not in the set: caps lock is a latch
  somebody may be sitting on for an hour.
- **Left ⇧ (56) and right ⇧ (60) are a real distinction, and `CGEventFlags`
  cannot make it.** `.maskShift` says only that *a* ⇧ is down. The keycode
  on a `.flagsChanged` names the key that **moved**, which answers the case where
  ⇧ arrives second — but when right ⌘ arrives second the question is which ⇧ is
  still **held**, and the only thing that knows is the device-dependent bits
  (`NX_DEVICEL/RSHIFTKEYMASK` = 0x02 / 0x04, `EffectsHotkeyTap.DEVICE_LEFT_SHIFT` /
  `DEVICE_RIGHT_SHIFT`) riding in the raw flags. A `.maskShift` carrying
  **neither** bit — a synthesised event, a remapped key — is deliberately read as
  the left one: the safe fallback is the behaviour this feature already had
  (⌘⇧ cancels), never a board appearing under somebody's chord.
- **⌥ gets no such reading.** It was worth telling the two ⌥ keys apart only
  while ⌥ *was* the page switch; now that the chord belongs to Wispr Flow, both
  of them cancel and there is one less device bit to be wrong about.
- Down arms a `holdDelay` (**180 ms**) timer on the main queue; firing it shows
  the panel. Up hides it again.
- A `keyDown` while right ⌘ is held means the user is typing a shortcut, not
  asking for the panel: before the timer fires it **cancels**; after it fires it
  **hides**. The panel does not fight a shortcut — right-⌘C and right-⌘V keep
  working.
- **The rule never swallows anything** (`onRightCommand` /
  `onKeyWhileRightCommand` are notified and the event passes through).

The decision itself is a pure state machine —
`ThumbnailPanelController.PanelHoldRule.apply(_:to:)`, six `Event` cases
(`rightCommandDown`, `holdTimerFired`, `rightCommandUp`, `rightShiftDown`,
`rightShiftUp`, `keyWhileRightCommand`) turning a `State` (`enabled`,
`holdArmed`, `shownByHold`, `page`) into `Action`s (`armHoldTimer`,
`cancelHoldTimer`, `show(page)`, `setPage(page)`, `hide`). It is a rule and not a
tangle of booleans inside the tap callback because the interesting cases — a key
pressed at 179 ms, a release that arrives before the timer, a panel already open
from the menu, ⇧ pressed at 90 ms and let go at 400 — are exactly the ones that
are miserable to reproduce by hand. `ThumbnailPanelHoldTests` covers them, and it
has to: the gestures themselves cannot be checked without synthesising input.

Three things the rule is careful about:

- **`show` carries its page.** The action is a complete instruction rather than
  something the caller reads back off the state, so the two can never disagree.
- **The page is a state of the hold, not a mode.** Every end of a hold resets it
  to `effects`, so ⇧ is *held* and never latched — the next gesture always starts
  on the soundboard.
- **Either order is one ordering.** When right ⇧ is already down as right ⌘
  arrives, the **tap** synthesises the `rightShiftDown` edge straight after the
  `rightCommandDown` (it can see the held bits in the flags), so the rule only
  ever has to understand one sequence and the panel appears *already* on page 2
  rather than flickering through page 1.

The tap needs **Accessibility** because of ⌃W, not because of this — a
listen-only tap would do for the panel alone. Without the grant the tap is not
installed, the menu shows its ⚠️ row, and `AppDelegate` retries every 30 s — the
two **`Show … Panel`** menu rows are the fallback in the meantime, one per page.

`GET /state` and `/ping` report `panelMonitor`: whether the tap is actually
running. It used to mean "running *and* the checkbox is on"; there is no
checkbox any more, so the tap is the whole answer.

## Which screen

`ThumbnailPanelPlacement.choose(screens:mouse:)` is pure and takes
`PanelScreen` values (name, `visibleFrame`, `isPrimary`, `isOverlay`) rather
than `NSScreen`, because `NSScreen` cannot be constructed and the layouts worth
testing are exactly the ones the machine writing the rule does not have.

- **One screen** → `soloNumerator`/3 (= ⅔) of `visibleFrame` each way,
  bottom-right, 16 pt in (`margin`). It has to share the screen with whatever is
  being shown, so it stays out of the menu bar and out of the top-left of a
  slide. (The fraction is written as a division rather than `0.666…`: on a 1728
  pt screen the decimal floors to 1151 and the division gives 1152, one pixel of
  arithmetic noise a test asserting "two thirds" would trip over.)
- **Several** → **never the overlay screen** (`isOverlay`, i.e.
  `Screens.overlayScreen()` — the built-in retina, the one mirrored to the
  room), and among the rest **prefer a non-primary** one. Tie-break: the screen
  under the mouse, else the largest. Frame = that screen's **`fullFrame`** — the
  whole display, menu bar and Dock included — with `inset` at **0** since
  2026-09-14. Both were margins: 24 pt of breathing room plus the polite
  `visibleFrame`, which together left a band of desktop down the sides of a board
  that is supposed to BE that screen while the key is held. With a screen to
  itself the panel has nothing to breathe away from.
  `testTheSecondScreenIsCoveredEdgeToEdge` is the guard.
- Fallbacks, in order: if every screen is the overlay screen, use them all; if
  the only non-overlay screen *is* the primary, use it.

### Hugging the grid

The frame above is the *width* rule. The height is then trimmed to what the
grid actually draws: `ThumbnailGridView.metrics(fitting:count:columns:)` answers
a `hugHeight` (**rows × cell + gaps + padding × 2**) and
`ThumbnailPanelPlacement.hug(_:toContentHeight:anchor:)` shortens the frame to
it.

Cells are square and fit both ways, so with 13 columns the **width** is almost
always what binds — and the leftover height used to be black band above and
below the rows. On the built-in retina the solo frame is 1152 × **719** and the
grid is 7 rows of 81 pt: 1152 × **623**, so 96 pt of nothing were being framed.

- It only ever **shrinks**. A grid taller than its frame is the shrunk-cell case
  and wants every point it was given.
- The `anchor` comes from the placement: **`.bottom`** for the single-screen
  corner layout (the bottom-right corner must not move — only the top comes
  down) and **`.centred`** for the filled-screen layout.
- **`.centred` is no longer hugged at all** (2026-09-14). Hugging is for the
  corner layout, where the panel shares a screen and every point it does not need
  belongs to the slide behind it. On a screen the panel owns, trimming it to the
  grid was the *other* way desktop stayed visible around the board.
  `testAPanelThatOwnsItsScreenIsNeverHugged`.
- Hugging is **stable**: re-measuring at the hugged height gives the same cell,
  so a second show does not creep the board smaller. `testHuggingIsStable`.

**Why not the simpler "not the main screen".** At home the built-in retina is
both primary and projected, so the two rules agree. At a venue the external is
made primary while the retina is mirrored to the room — and there the literal
"non-main" rule puts the soundboard on the projector, in front of the audience,
which is the one place it must never be.

## The window

`ThumbnailPanel: NSPanel`, `[.borderless, .nonactivatingPanel]`, never key and
never main, `hidesOnDeactivate = false`, not released when closed. Shown with
`orderFrontRegardless()` and hidden with `orderOut(nil)` — **never**
`makeKeyAndOrderFront`, so showing it does not take focus from whatever is being
demonstrated.

It **slides in from the right edge of its screen** — parked at
`visibleFrame.maxX` at its final size, then `animator().setFrame` to the target
over `slideInDuration` (**0.20 s**, ease-out) while `alphaValue` goes 0 → 1.
Only the *origin* animates: the content view never resizes, so the 91 tiles are
laid out once instead of on every frame. The fade is there because on a
multi-screen desk the parking spot is over the neighbouring screen.

Out is `slideOut(to:)` — **0.12 s**, ease-in, starting from wherever the window
visually is, because releasing the key before the board has landed is the normal
case. A `slideGeneration` counter guards the teardown: a completion that finds a
newer generation has been overtaken by a show and must **not** order the window
out, or a fast release-and-re-hold leaves a panel that is invisible but
`isVisible`. A `+0.25 s` fallback runs the same teardown in case the completion
handler never arrives. `hideNow()` is the un-animated panic path (the feature
switched off).

Its level sits **one below** the click-through effects overlay, so an effect
still draws over it on the built-in screen while clicks still reach the panel.
`collectionBehavior` is `[.canJoinAllSpaces, .fullScreenAuxiliary, .stationary,
.ignoresCycle]` — it must appear on whichever Space is in front, without
dragging anything along. Hover highlights come from an `NSTrackingArea`, which
works without key status.

**It follows ⌥-scroll zoom** (2026-10-16). macOS zoom magnifies the
framebuffer, the panel with it: at 2× the board was twice the size and mostly
off the glass. The controller still chooses an *unzoomed* frame (placement, hug
and metrics unchanged); the panel maps it into the slice on the glass of **its
own** display (`ZoomedPanel.frame` — not the overlay screen's, since on a
two-screen desk the board is on the other one and macOS zooms each display on its
own) and keeps that frame's size as the content view's **bounds**, so AppKit
scales drawing *and* hit-testing together: magnified back, the board is the same
size in the same place, and a click lands on the tile drawn under it
(`ZoomedPanelTests`, which proves the hit on a real panel). Re-mapped at 60 Hz
once it has landed (not mid-slide — that would fight the animation), because
the viewport pans with the pointer travelling to a tile; slides in from and out
to the slice's right edge. At rest it is the identity, frame for frame.
`/test/thumbnail-panel` reports `zoomScale` (1 at rest, 0.5 at 2×). Tiles look
softer zoomed — they are rendered at 1/factor and blown up, as the caption is.

**The cursor over the panel is a pointing hand and never borrows a shape** (`PanelCursor`,
pinned from `ThumbnailGridView`, `TileView` and `PanelContentView`): being the
window on top does not win the pointer's shape, so with no answer from us the
window *underneath* answered — an I-beam over a terminal, a resize arrow over a
split, a pointer reacting to a window the user cannot see. The option that
buys it is **`.cursorUpdate`** on the tracking area (plus `.activeAlways`, since
this app is never the active one); all three views carry it because the topmost
tracking area under the pointer is the one AppKit asks. It is set imperatively
with `NSCursor.set()` and **not** through `addCursorRect`/`resetCursorRects`,
because cursor *rects* are dispatched to the key window only and this panel never
becomes key — the rect would never fire once. That is the same scar
`BreakTimerOverlay` carries in the other app. It is re-asserted on `mouseMoved`
as well as on enter, because a panel that appears *under* a stationary mouse (the
normal case for a hold gesture) delivers moves without an enter. `releaseCursor()`
still hands ownership back in three places — `mouseExited`, `finishSlideOut` and
`hideNow` — since an imperative `set()` bypasses AppKit's own restoration and a
window ordering out owes the view no `mouseExited`. `PanelCursor` logs only the
*corrections* (it found something other than an arrow and overrode it), never the
confirmations, or one hover would fill the log. `ThumbnailPanelCursorTests` is the
guard: it parses these three files with their comments stripped, so deleting
`.cursorUpdate` from one options array fails the build instead of silently going
back to borrowing the cursor.

**The hand needs `SetsCursorInBackground`** (2026-11-26). It was first tried on
2026-09-14 and could not be delivered: this is an accessory app whose panel never
becomes key, and the window server ignores an inactive app's `NSCursor.set()` —
`NSCursor.current` reported the hand while the glass showed the shape of whatever
was underneath (`GET /test/thumbnail-panel/cursor`: `appActive:false`,
`currentIsWanted:true`). The board settled for a pinned arrow. The missing piece
was a connection property: `PanelCursor.allowBackgroundCursor()` sets
`SetsCursorInBackground` on our window-server connection (private CoreGraphics,
looked up with `dlsym`, logged once as `panel cursor: SetsCursorInBackground → on`)
before the first pin, and from then on our `set()` reaches the glass with the
app still inactive and the caret still in the demonstrated app. If a macOS release
drops the symbol the log says so and the board keeps working with a borrowed
shape. The pin also runs from the event tap on every move over the board
(`onPointerOverPanel`), since the tracking areas only hear the moves the window
server routes here. `testTheBoardShowsAHandItIsAllowedToSet` asserts the shape
and the switch together — the shape without the switch is the 14 Sep failure.

## Clicks come through the event tap

**The window server does not deliver clicks to the panel** (found 2026-11-26, on
a two-screen desk, page 2 on the external screen). With the board up,
`NSWindow.windowNumber(at:)` named the panel as the window under the pointer and
the click event even carried the panel's window number — yet it went to the
*front* app's connection: a global monitor here saw every click (it only sees
events for other apps), and the panel's `sendEvent` never ran. Lowering the window
level back under `maximumWindow` changed nothing, and nor did letting go of ⌘⇧.
The cause was not pinned down; the dependency was removed instead.

`EffectsHotkeyTap` now also listens to left-button down/up/dragged and
`mouseMoved`. `PanelHitBox` holds the board's frame on the glass in Quartz
coordinates, published on every frame change and cleared the moment the panel
starts to leave; it is one lock and one rectangle, because the tap asks it on its
own thread for every click and every move. A left-button down inside it is
**swallowed** and handed to `ThumbnailPanel.deliverTapClick`, which hit-tests the
content view and calls that view's own `mouseDown`/`mouseUp` — so layer B's
corner, the red press mark and the re-press that stops all mean what they always
meant. The release and every drag belong to the press that started on the board,
wherever the pointer ends up; nothing of it reaches the window hidden underneath.
This is the only place the tap takes a mouse button, and only over a visible
board. `testTheHitBoxSpeaksTheTapsCoordinates` pins the Cocoa ↔ Quartz flip on the
layout that lost the clicks.

## The grid (page 1)

`ThumbnailGridView` lays the tiles out in **`tiles.json`'s own array order**,
`columns` wide — never sorted by `n` and never re-ordered, because the number
under a finger on the tablet has to be the number in the same place here. Row 0
is the top row.

Cells are square and sized to fit **both ways**: `cellSide` is the smaller of
what the width and the height allow, floored at 24 pt. The plan reached for a
scroll view when the rows overflow; a panel you hold a key to see is one you
never get to scroll, so shrinking the cell is what keeps every tile reachable in
the one glance the gesture affords. That arithmetic lives in the pure
`ThumbnailGridView.metrics(fitting:count:columns:)`, because the panel has to
ask it *before* there is a window to measure — see **Hugging the grid** above.

`TileView` draws each tile out of `CALayer`s rather than in `draw(_:)`,
because the playing border pulses and the hover mark fades — both one animation
on a layer, versus a redraw loop in a drawing method:

- the picture, aspect-fill, corners clipped;
- `#NN` top-left;
- the optional `label` centred across it;
- **layer B in the bottom-left corner** — see *Layer B: the folded corner* below
  (the `↻` restart badge had that corner until 2026-10-08 and went, as on the
  tablet);
- **FX top-right when the tile also animates the desktop** (the ⭐ until
  2026-10-22) — the tablet's badge, reproduced: this app's menu-bar 𝓯𝔁 as an
  outline, white with a black outline and shadow so it reads clean on any
  thumbnail, right-aligned against a 5 % margin and 14.4 % of the tile tall
  (24 % for its first hours — it fought the picture) — `fxHeightRatio` /
  `fxMarginRatio` / `fxOutlineRatio`, pinned to the tablet's `FxMark`. The
  corner was the last free one (`#NN` top-left, `↻` bottom-left, the usage dots
  bottom-right on the tablet). **The set is `EffectsCatalog.effectName(forAsset:)`
  answering in process** — the same call `GET /tiles` stamps the tablet's rows
  with, so the two boards cannot badge different tiles. There is no second list
  here and no HTTP hop to our own port. Until this existed the panel was the one
  surface drawing the board without the badge: same grid, same `tiles.json`, a
  badge on one screen and not on the other. `ThumbnailPanelCursorTests` reads
  `MenuBar.swift` and fails if the menu-bar icon and `TileView.fxMark` part ways;
- **playing** = a red border whose opacity pulses, `playingBorderWidth` thick,
  **plus a turning spinner** (white ¾ arc on a dark translucent disc) on the
  exact spot a click stops it — the middle of the tile, or the folded corner when
  the sound is layer B's (`TileView.playing` / `playingPart` / `spinnerFrame`);
- **hover** = the **gutter around the cell filled bright green** (`#39FF14`), and
  **the picture does not move**. The mark reaches one `gap` outwards
  (`highlightGutter`) towards a neighbour, i.e. exactly to its edge, so the whole
  black channel between two tiles lights up with no hairline left down the middle
  of it — and **all the way to the rim of the board where there is no neighbour**
  (`TileView.highlightOutsets`, per side, handed to each cell by the grid), and
  **capped at one gap on every side — the mark is a strict frame, never a flood.**
  For one build an edge cell reached all the way to the rim so that no black
  survived beside it; that reads fine while the leftover margin is a few points
  and absurd when it is not. Once the panel filled a whole 1080 pt screen, page 2's
  five 16:9 rows (at five across) left a deep band above and below the grid, and hovering the top or
  bottom row painted that entire band green. The cap still takes a *thin* margin
  whole — where there is less than a gap between the cell and the board's edge,
  the reach is that margin and no black hairline survives. It is painted by
  `gutterLayer`, the FIRST sublayer, so
  the artwork always sits on top of it — a frame around the picture, never a wash
  over it. The tile is raised by `zPosition` while marked, because tiles are
  siblings and the later ones draw on top: without it the fill would be clipped
  away on two sides out of four. `zPosition` and not a reorder of the subviews,
  since the grid lays out by the *index* of its `tileViews` array. The view's own
  layer must **not** set `masksToBounds` — a layer clips its sublayers to itself,
  and this one deliberately paints outside its bounds. **Saying so in a comment is
  not enough, and for weeks it was the only thing saying it.** `NSView.clipsToBounds`
  arrived in macOS 14 defaulting to **true** and drives the backing layer's
  `masksToBounds`, so every tile was quietly clipping the green ring away at its own
  edge: nothing lit up on either screen while `gutterLayer` sat there at opacity 1,
  correctly sized. Setting it early does nothing either — `wantsLayer = true` only
  *promises* a layer, AppKit builds it lazily at the first `layer?` access, and the
  fresh layer arrives carrying the default. It is therefore assigned **after the
  sublayers, at the end of `init`, and again in `layout()`** (a re-created layer
  comes back clipping). `testATileNeverClipsItsOwnHoverMark` is the guard.
  `PanelContentView` is the other clipper, for its 18 pt rounded corners — so
  `setFillsScreen(_:)` squares them off when the board covers a whole display,
  where a floating card has nothing to float over and the rounding would slice the
  corner tiles' mark;
- **mouse-down** = the same fill in red (`pressColor`), which is now the only
  press feedback there is;
- one decision makes both marks (`updateHighlight`), because releasing a press
  has to fall back to the hover the mouse is still inside rather than to nothing.

**Which tile is hovered is resolved from the pointer's position, not only from
`mouseEntered`.** The two answer different questions — "the pointer crossed into
this tile" against "which tile is the pointer on" — and they differ exactly when
the **board** moves and the mouse does not, which is the whole gesture: a panel
sliding in, hugging to a new height, or flipping page under a held key delivers
no enter at all, because a tracking area that appears under a stationary pointer
is never entered. **This is why the highlight looked broken on a two-screen
desk**: there the panel fills the second screen, so it lands under wherever the
pointer already was; on one screen it takes the bottom-right corner, the pointer
usually has to travel in, a real enter arrives and the bug hides. (The cursor had
already been given this treatment — `PanelCursor` is re-asserted on `mouseMoved`
for the same reason — and the hover simply never was.) So both grids carry
`hover(at:)` (one point in, one tile lit) and `syncHoverToMouse()` (the same
against `NSEvent.mouseLocation`, with no event in hand), and
`ThumbnailPanel` calls it at the three moments the board moves: the slide-in
completion, `resize(to:)` and `setPage(_:)`. `clearHover()` runs from
`finishSlideOut` and `hideNow` for the mirror reason `releaseCursor()` does — a
window ordering out owes its views no `mouseExited`, and a tile left green is
still green on the next show, on a tile the mouse is not on.
`testTheTileUnderAMouseThatNeverMovedIsStillHighlighted` and
`testTheHoverFillIsAStrictFrameEvenOnADeepMargin` are the guards.

**The `/test/thumbnail-panel/hover[?x=&y=]` hook is what found the clipping bug**,
and is the reason to reach for it next time. Every geometry test passed while the
board stayed black, because they assert the arithmetic of the outsets and cannot
see a layer. The hook reports the *live* mark — `opacity`, the `gutter` and `cell`
frames, `zPosition`, and the named list of ancestors clipping it — so "on with
opacity 0", "zero frame" and "clipped away" are three different answers from a
shell with nobody looking at the screen. It named `TileView` as its own clipper.

What was here until 2026-09-12 was the opposite arrangement — a 5 pt white ring
over a 7 pt dark rim, a 20 % wash, a 1.04 scale-up and a white glow, all *inside*
the tile — and it had two faults that a bigger ring could not fix. The scale
**moved the artwork** a pixel or two under the pointer, which on a board of 91
photographs reads as the picture twitching rather than as "the mouse is here";
and every version of the outline was paid for out of the picture, on a tile only
~80 pt across. The gutter is dead black space that belongs to nobody, it is
already the full width of the `gap`, and lighting it up costs the artwork
nothing. `ThumbnailPanelCursorTests` reads both tile views' source for
`setAffineTransform` and for a hover shadow, because nothing in the compiler
stops either from creeping back.

Pictures are decoded by `TileImageCache`: **thumbnails via `ImageIO`**, not full
decodes. The originals run to 2238 px square and there are 91 of them — several
hundred MB of bitmap for tiles about 140 pt across. Loading happens off the main
thread, once per path (`inFlight` collapses duplicate requests), and the result
is kept for the life of the process (`TileImageCache.shared`, dropped by
`GET /config/reload`, and by a show whose `tiles.json` bytes moved). A missing image file degrades to a plain tile rather
than an empty grid; a missing manifest shows one line naming the `soundsDir` it
looked in.

The red border **follows the sound, not the click** (`setPlaying(asset:)`): a
tile whose clip ended on its own has to stop pulsing without anyone pressing
anything.

## Layer B: the folded corner (2026-10-09)

A tile with an `"under"` row in `tiles.json` (the tablet's layer B — `55b` under
#55) draws the under tile's picture **folded back into its bottom-left corner**,
exactly as the tablet does: the bottom-left **0.76 × 0.76** square (2/3 × 2/3
until 2026-10-22, when the corner got 30 % more area so a plain tap on the
tablet could reach it), clipped to the triangle below its diagonal, a soft black
shadow and a white crease along the fold. **Clicking clearly inside that
triangle plays the tile underneath; clicking clearly outside it plays the tile
itself; clicking within `peekDeadBandRatio` (0.12 of the tile) of the crease,
measured across it, plays NOTHING.** No key, no hold: the tablet needs a held
finger for its second way in because a finger has no hover; a mouse does.

- The hit area is `TileView.peekHit` → `.under` / `.top` / `.none` (pure,
  `LayerBTests`) — the same triangle that is drawn, minus the band along the
  fold. The band exists for the tablet's fingertip (~2 mm of glass there, the
  scatter of repeated taps); a mouse would not need it, but one geometry for
  both boards means a hand that learnt the corner on one finds it on the other.
- Decided on mouse-**up**, like every press here, and only if the button went
  **down in the same zone** (`target(of:down:up:side:)`): a press that crosses
  the crease, or lands on it, presses nothing and logs `panel: click on #N too
  close to the fold → nothing`.
- Hovering the corner (clearly inside, not on the band) lights the **crease**
  green (3× thicker), pressing it red — the gutter's two colours, on the fold —
  so the hand sees which of the two tiles a click will press before it clicks.
  The gutter still lights as for any hover.
- A playing B sound pulses its **host's** red border **and spins in the corner**
  (2026-11-03). The border alone said "this cell" but not which of its two
  sounds — with a B sound running, Victor did not know whether to click the tile
  or the corner, and panicked. The corner spinner is the circle inscribed in the
  corner's *clickable* triangle (the fold pulled in by the dead band, the outer
  edges by the red border), so the
  whole wheel sits where a click presses the corner; a top sound on a folded tile
  spins up-right of centre, off the fold. `LayerBTests` pins both. Re-clicking
  the corner stops it, as a re-tap does on the tablet.
- `/press/55b` (and `/test/thumbnail-panel/press/55b`) presses it without a click.
- The right ⌘ / right ⇧ gestures are untouched: ⌘ held = soundboard, ⇧ added =
  videos.
- **Anti-drift.** What is under what can't drift: both boards read the same
  `tiles.json`. The *geometry* could, so the corner's numbers are constants on
  `TileView` (`peekSideRatio`, `peekShadowRatio`, `peekCreaseRatio`,
  `peekDeadBandRatio`) and two tests pin them to the tablet's `LayerBPeek`:
  `LayerBTests.testTheFoldIsTheTabletsFold` here (reads the Kotlin) and
  `LayerBPeekParityTest` in victor-vibe-board (reads this Swift). The FX badge's
  ratios are pinned the same way (`testTheFxBadgeIsTheTabletsBadge` /
  `FxMarkParityTest`). Change one side and the other's build goes red. Both skip
  when the sibling checkout is missing.

## 🎬 The video page

The tablet's page 2, on the Mac. Same list, same order, same numbers — because
a snippet called out by its `#NN` in the room has to be in the same place on
whichever board is nearer.

### Where the list comes from

**`GET <addonsBaseURL>/videos`, on the addons app** (55123, `VideoLibrary`).
That route and the two play routes are addons-local and deliberately **not**
proxied back to 55124: the library, IINA, the display arrangement and the ~60 s
auto-kill all live over there, and a proxy hop would only add a way for the two
halves to disagree about what is on the projector. This is therefore the one
place this app dials *out* — `AddonsClient`, and `addonsBaseURL` is an
`EffectsConfig` key (default `http://127.0.0.1:55123`, empty = the page is off)
so a public repo never hardcodes another machine's port.

- **Every entry carries its picture inline**, as a base64 JPEG, exactly as the
  tablet receives it. One call for the list *and* the thumbnails is what keeps
  the two from drifting and what lets the page paint with no per-tile fetch.
- **Refreshed on every show, cached for the session** (`VideosManifest`). Refreshed
  because a clip added with the `add-training-video` skill has to appear without
  restarting this app; cached because the refresh is allowed to fail — a Mac whose
  addons app is restarting still draws the board it drew a minute ago rather than
  replacing eighteen tiles with an error. A **200 carrying an empty list** is a
  real answer (an addons app with no `videos/`) and does replace the cache.
- **Synchronous, capped at 1.5 s.** The panel cannot be sized until the list is
  known, and a background fetch would mean a board that appears empty and resizes
  itself under a key somebody is still holding. Over loopback it costs
  milliseconds; the one case that costs the whole 1.5 s is addons being down, and
  that is the case that then draws the single **`no videos (addons down?)`** tile
  naming the base URL it tried. "The panel is up" and "the panel is up and the
  other app is down" have to be tellable apart at a glance, from a metre back,
  with a key still held.

This is the one place the rule *"never introduce a dependency that makes one app
wait for the other"* is bent, and it is bent on purpose and with a timer: the
wait is bounded, it happens only on this page, and its failure mode is a tile
rather than a hang.

### The layout

Mirrored from `MainActivity.renderVideoTiles`, not invented:

| | page 1 (sounds) | page 2 (videos) |
|---|---|---|
| columns | 13 (`tiles.json`) | **6** (`SNIPPETS_PER_ROW`; 5 until 2026-10-23, 7 from 2026-10-24 until 2026-12-12 — the tablet went back to 6 on 2026-10-27 and this side lagged) |
| shape | square | **16:9** |
| width vs a sound tile | 1× | **2.17×** (13 ÷ 6) |
| `padding` / `gap` | 10 / 6 | the same — they are one decision |
| `#NN` | white bold at 10% of the tile | white bold at 10% of the **sound** tile |
| label | optional word, centred | **the title**, centred across the picture, **styled as a sound label** (28 % of the **sound** tile, wrapped, never "…") |
| FX badge | top-right when the asset animates the desktop | — (videos are not in the catalogue) |
| hover / press | green / red fill of the surrounding gutter, out to the neighbours or to the rim of the board — the same mark on both pages, and neither moves the picture ||

- **The badge is scaled off the soundboard tile, never off the video tile it is
  drawn on.** `TileNumberBadge` on the tablet says the same thing in the same
  words: a video tile is nearly three times wider, and scaling the badge with it
  would produce a different badge, not the same one. `VideoGridView.badgeUnit`
  re-derives the sound cell for the same panel **width** to get it — not the
  same size: this page hugs to a shorter height, and fitting 91 squares into that
  answered a cell a quarter smaller than page 1's (fixed 2026-12-12).
- **`#NN` is the tile's place in the Mac's order**, 1-based, nothing else — so it
  renumbers itself when a clip is added, and a row this app had to drop (no `id`)
  closes up behind it rather than leaving a hole in the badges.
- **The title sits across the picture, not under it.** A frame grabbed at the
  snippet's own start second is rarely legible enough to name the clip on its own,
  and a caption under the picture would cost a line of height on every row.
- **And it is written exactly like a sound tile's label** (2026-12-12, Victor:
  "aspectul videourilor să fie același ca la thumbnailurile de sound effects"):
  `TileView.outlinedText` (bold white, black shadow all round, no offset), at
  `VideoTileView.labelSizeRatio` = **28 % of the sound tile** (`badgeUnit`, as for
  `#NN`) — so a word on page 2 is the size of a word on page 1. A title that does
  not fit **wraps at word boundaries**; only what still does not fit shrinks
  (`VideoTileView.titleLayout`, pure, `testTheVideoTitleIsASoundLabel`). Before it
  was 20 % of the *video* tile's width (the tablet's 48 sp), one line, an offset
  shadow and an ellipsis — "Hyperop…", "Feel it c…" beside sound labels that never
  lose a letter. The tile's ground is `TileView`'s grey, not black. **The panel no
  longer copies the tablet's title size here** — the two boards now differ on
  purpose in this one row.
- **Tile widths are whole multiples of 16** (`widthQuantum`). Not tidiness — it is
  what makes hugging *stable*: the panel measures the grid, shortens its frame to
  the answer and measures again at that height, and a cell whose height was
  `floor(width × 9/16)` loses the fraction and comes back a point smaller, so a
  second show creeps the board down. On a multiple of 16 the height is exact.
  (Page 1 carries the same scar, solved there by writing ⅔ as a division.)
- It fits **both ways** like page 1 — a short frame shrinks the cell rather than
  overflow, because a panel you hold a key to see is one you never get to scroll.

### Switching pages

`PanelHoldRule` answers `.setPage` and the controller does it **in place**: no
hide, no show, no slide. The key is still held and the board has to read as
changing its mind, not as leaving and coming back. **The frame does not move
since 2026-12-12: both pages take page 1's frame** (`hug` measures the soundboard
for either page), so the 6 × 6 snippets cover exactly the surface the sound
effects cover — the whole second screen, or the same bottom-right rectangle on a
lone laptop, as on the tablet. Until then page 2 hugged its own shorter grid and
the board shrank under the held key. It is still re-set against the
*remembered* placement (`lastPlacement`) rather than a fresh screen choice, which
would be free to pick a different screen mid-gesture. Both grids live in the
panel for the life of the process with one hidden, so the swap never has to build
eighteen views under a key that is already down.

### What a video press does

`VideoPress`, a port of the tap half of the tablet's `onSnippetTouch`:

1. **Tap** → `GET <addonsBaseURL>/video/play/<id>`, which answers
   `{ok,startSeconds,durationMs}` and puts the clip fullscreen in IINA on the
   Retina. `durationMs` is the shorter of what is left of the clip and addons'
   auto-kill window.
2. **Tap the tile that is playing** → `GET /video/stop`. The playing tile is its
   own stop button, exactly as on the tablet — a tile that stopped the clip there
   and replayed it here would be a bug in the middle of a session.
3. **A different tile** replaces rather than stops: addons kills the previous IINA
   before relaunching, so a stop sent from here could only land *after* the new
   play.
4. The red border clears at `durationMs + 100 ms`. Nothing polls for the end —
   that deadline IS the one addons armed. Completion timers are **outvoted, not
   cancelled**, the same guard `SoundboardPress` carries.

The tablet's *other* gesture on that tile — hold three seconds for the soundtrack
alone — is deliberately not here: it is a gesture for a finger, and this panel is
already being held open with the other hand.

## What a press does

`SoundboardPress` is a **port of the tablet's own press semantics**
(`SfxAdapter.toggle` / `startOnMac` / `completionStopUrl`), not an invention: the
same grid is on a tablet in the room, and a tile that stops the sound there but
restarts it here would be a bug in the middle of a session.

Everything goes through `EffectsRouter.dispatch` **directly on the main thread**
— the same switch the HTTP path runs, minus the socket:

1. Re-pressing the tile that is playing **stops** it — unless it is
   `restartable` (#53 money), which falls through and replays from the top.
2. `stopAll()`: `/alarm/stop` first **if the siren was the playing tile** (its
   overlay is a toggle, so a blanket stop leaves it up), then
   `/effect/stop-all`.
3. `/sound/play/<asset>?vol=<current>` — a non-200 answers `missing-sound` and
   stops there.
4. `/alarm/start` for the siren, else `/sound/pressed/<asset>` — the Mac owns
   the sound→effect map, so the press is reported by bare filename and the map
   decides whether a visual is paired with it.
5. At `durationMs + 100 ms`: clear the border and fire `/alarm/stop` or
   `/sound/stopped/<asset>`.

The order carries a scar the tablet earned first: firing `stop-all` and the
paired effect from two threads lets the stop land *after* the effect and wipe
it. Everything here is sequential for that reason.

Completion timers are **not cancelled, they are outvoted**: every press bumps a
`generation` and a late completion that finds a newer one does nothing — the
same effect as the tablet's `if (playingPosition == position)` guard, without a
cancellable handle to keep in sync.

## Menu and test hooks

Two menu rows, one per page: **`Effects   (Right ⌘)`** and **`Videos
  (Right ⌘⇧)`** (the `Show ` prefix went on 2026-09-13 — it was the same word on
both rows, and a menu row is a verb already). Plain rows, always enabled, with the gesture
written into the title — `NSMenuItem` cannot take a bare modifier as a key
equivalent (`keyEquivalentModifierMask` needs a key to hang off), and an
attributed title with a grey run was the other candidate: its secondary colour
does not turn white when the row highlights, so the hint goes muddy exactly when
the pointer is on it.

`showFromMenu(page:)` is the old "show now", made page-specific: the row that is
already showing **hides** (so each row is its own off switch), the other row
**swaps the page in place**, which is what the ⇧ half of the gesture does. It
tracks its own `shownPage` rather than reading the rule's `state.page`, because
that one is a property of the *hold* and is reset the moment the key goes up,
while a panel opened from a menu row outlives every key.

**What went on 2026-09-12**: the `Show tablet panel on right-⌘ hold` checkbox,
`Show tablet panel now`, `Reload tiles.json` and `Open config folder`.

- The checkbox is **deleted, key and all** — `MenuBar.kPanelEnabled` = the
  `ThumbnailPanel.enabled` `UserDefault`, `MenuBar.panelEnabled`,
  `PanelHoldRule.State.enabled` and the controller's `setEnabled`. It defaulted
  on and was never turned off, and an off switch nobody uses is a second thing
  every other rule has to agree with: `panelMonitor` had to say "the tap is
  running *and* the checkbox is on" precisely because the two could disagree.
  (One scar worth keeping if a boolean default ever comes back: it was read as
  `object(forKey:) as? Bool ?? true`, never `bool(forKey:)`, which answers
  `false` for a key nobody has written — exactly how a feature ships switched
  off for everyone who never touched it.)
- `Reload tiles.json` is redundant because **every show re-reads the manifest**:
  `build(page:)` invalidates `TilesManifest` before loading it and rebuilds the
  91 views only when the hash actually moved, so a tile edited in the tablet's
  repo arrives on the next hold rather than on the next click of a row somebody
  had to remember. The row's *other* half — dropping the picture caches, which
  are keyed by path and so survive a file replaced in place — moved to
  `GET /config/reload`.

| hook | does |
|---|---|
| `GET /test/thumbnail-panel` | show it for `testShowSeconds` (**5 s**) and answer `{ok, page, screen, primary, overlayScreen, frame:{x,y,w,h}, tiles, seconds}` — the headless way to check the placement rule on the rig you are sitting at, and to tell "the panel is up" from "the panel is up and empty" |
| `…?page=videos` | the same on page 2. `tiles` must match `curl -s 127.0.0.1:55123/videos \| jq '.videos\|length'` — the two-command check that the fetch, the parse and the grid agree |
| `GET /test/thumbnail-panel/hide` | hide it early |
| `GET /test/thumbnail-panel/press/<n>` | press tile `n` exactly as a click does → `{ok, n, asset, action, durationMs}`, or `unknown-tile`. The panel need not be visible: the press path is the sound semantics, not the window |
| `…/press/<n>?page=videos` | press video tile `n` → `{ok, n, id, action, durationMs}`, `unknown-video`, or `addons-down`. It really starts IINA — **stop it** with `curl 127.0.0.1:55123/video/stop` or it sits fullscreen until the auto-kill |

`page` is `effects` unless the query says `videos`; an unknown value falls back to
`effects` rather than 404, because these are hooks typed into a shell and a typo
answering "no such route" is not a better error.

All three answer **503 `{"ok":false,"reason":"no-panel"}`** when no panel is
wired, rather than 404: the route exists, the feature is not attached.
