# Third-party code and art

Leon's Loot Goblin is licensed under the GNU General Public License version 3 (`LICENSE`), like Leon's Academy.
Everything below is compatible with it.

- **Leon's Academy** (https://github.com/geckoz3/bulwark-leons-theory-crafting-academy, GPL-3.0, same author): the Soft
  Slate look (`Kit.lua` is ported from its `UI.lua` and `Themes.lua`), the themes, `tools/build_media.py`,
  `tools/ship.py`, `tools/read_selfcheck.py` and the test harness (`tests/mock_frames.lua`).
- **wow-classic-items** (https://github.com/Nakroma/wow-classic-items, v2.0.1), MIT License, Copyright (c) 2019
  Nakroma: the built-in item data in `addon/LootGoblin/Data.lua` (names, item levels, qualities, kinds and vendor
  prices), built by `tools/build_data.py`. License text: `docs/WOW-CLASSIC-ITEMS-LICENSE.txt`.
- **Disenchanting** (`tools/disenchant.json`): our own table of the original game's disenchant results.
- **Great Vibes** (https://github.com/googlefonts/great-vibes) by Robert Leuschke, SIL Open Font License 1.1: the window
  title's script font, `addon/LootGoblin/Fonts/GreatVibes-Regular.ttf`, license in `addon/LootGoblin/Fonts/GreatVibes-OFL.txt`.
- **Inter** (https://github.com/rsms/inter, release 4.1) by Rasmus Andersson and the Inter project authors, SIL Open
  Font License 1.1: the window's text, `addon/LootGoblin/Fonts/Inter-Regular.ttf` and `Inter-SemiBold.ttf`, license
  in `addon/LootGoblin/Fonts/Inter-OFL.txt`.
- **Media** (`addon/LootGoblin/Media/r*.tga`): our own rounded shapes, drawn by `tools/build_media.py`.
- **Auctioneer** is the inspiration (scans, a market price, an appraiser, a ledger like BeanCounter). No code, data or
  wording from it is used.

Prices come only from your own scans: the built-in data holds vendor prices, never auction prices. The addon sends
nothing anywhere.
