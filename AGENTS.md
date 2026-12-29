# Working on Leon's Loot Goblin

An auction house addon for WoW: Forever in the spirit of Auctioneer: scans, prices, deals, selling, your auctions and a
ledger. Sister project of Leon's Academy (`D:\git\bulwark`): same author, same look (Soft Slate), same way of working.

Read `GLOSSARY.md` first: use its words in code, commits and conversation. What we know about Forever's auction house
API, and what's still a guess: `docs/research/forever-auction-house.md`. The shared skills (`wow-forever-api`,
`new-leons-addon`, `grill-me`) live in the workspace repo one folder up (`D:\git`, see its `CLAUDE.md`); open sessions
there. If a shared skill isn't loaded, read `../.claude/skills/<name>/SKILL.md`.

## Layout and flow

- Addon load order (TOC): `Data.lua`, `Core.lua`, `Prices.lua`, `Scan.lua`, `Ledger.lua`, `Kit.lua`, `UI.lua`,
  `Sell.lua`, `Database.lua`, `Lists.lua`, `Tooltip.lua`, `Guide.lua`, `SelfCheck.lua`. Files share one namespace table (`NS`).
- `Data.lua` (`NS.DATA`): built by `tools/build_data.py` from wow-classic-items (MIT) and `tools/disenchant.json`
  (ours). Never edit it by hand: change the tool or the JSON and rebuild. Items are packed strings read on demand.
- `Database.lua` (`NS.db`): the item data (`DB.get`), search, disenchanting (`DB.deRule`, `DB.deValue`), the
  Database page, the Charts page (`NS.charts`: an item, a category, the whole market or your gold), and shift-click
  linking into the searches (`NS.link`, hooked after the game's `ChatEdit_InsertLink`).
- `Core.lua`: saved data (`LootGoblinDB`: `cfg`, and `realms[realm-faction]` with `items`, `deals`, `ledger`, `seen`),
  one event frame (`NS.on(event, fn)`; our own messages start `LG_` and go through `NS.emit`), safe calls (`NS.V`,
  `NS.api`), money and time helpers, `/goblin`.
- `Prices.lua` (`NS.P`): one record per item per day (`P.add` from scans, `P.saw` from a live search), the day's
  market price (`P.market`), **Goblin's haul** (`P.value`: sales seen between full scans, `P.sales`, else the asking
  price) and **Snatch at** (`P.buy`: the deal line of Goblin's haul), both from `P.calc`, trend, movers, pruning to
  90 days, chart series (`P.series` for one item, `P.index` for a price index over many; `days == 1` means the last 24
  hours by the hour, from `it.h`), and the public API `LootGoblin.API.v1` (GetPrice, GetLowest, GetInfo) for other addons, Leon's Academy first.
- `Scan.lua` (`NS.scan`): Full scan (`C_AuctionHouse.ReplicateItems`, read in chunks over frames), Quick scan (empty
  browse search, page by page), one item's live listings (`S.search`), deal rules (`S.dealOf`), and `NS.findInAH`.
- `Ledger.lua` (`NS.ledger`): auction house mail (invoices, expired and cancelled subjects), posts and cancels made
  here, sums and per-item stats.
- `Kit.lua`: the Soft Slate skin (`NS.skin`) and widgets (`NS.kit`: card, button, seg, toggle, bar, icon, list,
  chart, spark),
  ported from Leon's Academy's `UI.lua`, and the themes (`NS.THEMES`, the same 20; Undermine first, the default).
- `UI.lua` (`NS.ui`): the window, header, status line, sidebar, the takeover (`UI.mode` "own" or "beside",
  `UI.hideGameAH`/`UI.showGameAH`, `UI.closeAH`), and the Overview, Deals, Ledger, Guide and Settings pages. Pages
  register with `UI.addPage(key, name, build, refresh, after)` (`after = "first"` for the top); `Sell.lua` adds Browse
  (`NS.browse`), Sell and My auctions.
- `Sell.lua` (`NS.sell`): bag items, the posting price (`SL.suggest`), posting, your auctions and cancelling, and
  right-click to sell (`SL.fromBag`, hooked after `C_Container.UseContainerItem` and `AuctionHouseFrame:SetPostItem`).
- `Lists.lua` (`NS.lists`, 2.17.0): favorites (`LootGoblinDB.favs`, Browse's Favorites category is `BR.FAV` in
  `Sell.lua`) and shopping lists (`LootGoblinDB.lists`, the Shopping lists page), account-wide. A list item keeps
  `base`, how many you had when it went on, so bought = what you have now over base (`LS.got`, `LS.left`). `LS.check`
  looks up items' listings one at a time. Adds `IsFavorite`, `SetShoppingList`, `OpenShoppingList` and
  `GetShoppingList` to `LootGoblin.API.v1` (Leon's Academy's Skill-Up Helper sends its lists here).
- `Tooltip.lua` (`NS.tip`): the tooltip lines. `Guide.lua`: `NS.GUIDE`. `SelfCheck.lua`: `/goblin selftest`.

## Rules that bite

- **Adding, removing or renaming a file, or changing the TOC's file list or settings, needs a full game restart.**
  Editing existing files and bumping `## Version` need only `/reload`. Put new code in an existing file unless a new
  one is really needed. Fonts and Media are already in (copied from Leon's Academy at 1.0.0) so looks never need one.
- **Posting, buying and cancelling only work from a click** (the game calls them protected). Call them straight from
  an `OnClick`, one action per click; never from a timer, an event or a loop.
- **Buying is two clicks** (`NS.buy`, Scan.lua): Buy asks the price now (`StartCommoditiesPurchase` for stackable
  goods, a live search for gear), Confirm spends it (`ConfirmCommoditiesPurchase` / `PlaceBid`). Never buy on one
  click from a scan's price: scans go stale, and the player sees the total before gold leaves.
- **The takeover hides the game's window, never closes it:** the auction house only works while `AuctionHouseFrame`
  is open, so taking over shrinks it (scale 0.001), makes it invisible and moves it off screen, and `UI.showGameAH`
  puts every point, scale and alpha back before the auction house closes or on Game window. Closing ours closes the
  auction house through `HideUIPanel(AuctionHouseFrame)`.
- **Price keys** (`NS.keyOf`): a number for most items, `"id:suffix"` for random-suffix gear (also counted under the
  plain id). Anything that reads or writes prices takes a key, never `itemID` alone; `NS.item` and `NS.baseId` accept keys.
- **The full scan is allowed once every 15 minutes** (`S.FULL_WAIT`). The button greys out with the countdown.
- **Every game call goes through `NS.V`** (pcall, and hidden "secret" values count as nil) and checks the function
  exists (`NS.api`). Forever is a modern client with its own API differences: an unknown is a guess until the
  self-check or a screenshot confirms it; note it in `docs/research/forever-auction-house.md`.
- Media corner sizes are 4, 8 and 12 only (`SK.snap`); a test fails on any other picture. Square edges
  (`cfg.edges`, `SK.square`) draw flat fills and `SK.lines` outlines instead: anything new must look right in both.
- Leon's Academy reads prices through `LootGoblin.API.v1` and sends shopping lists through it: keep every call's name
  and answers (add new calls, don't change old ones), or version a v2.
- **A chart's series has holes** (days without a scan are nil), so `#` can't give its length: pass the day count
  (`opt.labels` or `opt.n`) and loop to it.
- Lua 5.1 limits: 200 locals and 60 upvalues per function. Keep state in tables (`UI.*`, `SL.*`), not new locals.
- Never write to another addon's frames or saved data, and don't name other addons in the addon's own screens,
  except Leon's own (Academy, Beautiful UI) in the pop-up (`UI.modsBox`), its links and its guide entry.
- Prices are ours: the repo keeps no other tool's numbers or data, and the addon sends nothing anywhere.

## Shipping

Every change is a pull request with a detailed description, merged at once, then installed in the player's AddOns
folder (`F:\World of Warcraft\_forever_\Interface\AddOns\LootGoblin`): the `ship-addon` skill (`tools/ship.py pr`
and `tools/ship.py install`). Never push to main directly. Each separate request gets its own branch, version and pull
request. Pull request descriptions and changelog entries are written for the player: what changed in game, why, how
to see it, tests and open questions, in plain words; file and function names only in a bug fix's details. Each
feature change also updates its entry in `NS.GUIDE` (`Guide.lua`).
Version numbers (the player's rule, same as Leon's Academy): MAJOR for something new, MINOR for new or updated
features, PATCH for minor fixes, bugs and restyles; doc-only pull requests don't bump. Match Duet's numbering when the
player works on it there too.

## Feedback loop

1. `python tests/test_addon.py` after every addon change. It must print `all passed`.
2. In game: the player runs `/goblin selftest` and `/reload`; `python tools/read_selfcheck.py` on their PC prints what
   passed or broke. A new feature gets a check in `SelfCheck.lua`, guarded with `need()` so a build without it skips.
3. Layout and overlap: ask for a screenshot (the tests can't see layout).
