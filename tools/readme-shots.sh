#!/bin/bash
# Redraws the README's two pictures of the right-⌘ panel — soundboard and videos —
# from today's tiles.json and videos.json, into docs/img/. Run it when
# ReadmeShotsTests says a picture is stale, then commit docs/img/.
#
# Reads the sibling checkouts victor-vibe-board and victor-mac; override with
# README_SHOTS_SOUNDS_DIR / README_SHOTS_VIDEOS_DIR.
set -euo pipefail
cd "$(dirname "$0")/.."
README_SHOTS_WRITE=1 swift test --build-system native --filter ReadmeShotsTests
git status --short docs/img
