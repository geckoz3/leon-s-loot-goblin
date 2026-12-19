# Leon's Loot Goblin

An auction house addon for **WoW: Forever**, a modern take on Auctioneer: full scans, a market price that can't be
fooled by one cheap stack (**Snatch at** and **Goblin's haul**), deals, posting at the right price, your auctions and a ledger.
Soft Slate look and themes from [Leon's Academy](https://github.com/geckoz3/bulwark-leons-theory-crafting-academy).

`/goblin` opens it; it also opens beside the auction house. `/goblin help` lists the commands.

Opening the auction house opens Loot Goblin in place of the game's window (Settings: Take over, Beside it, Off).

## Pages

| Page | What it's for |
|---|---|
| Browse | Search by name, category and subcategory, quality and suffix (or shift-click an item); sort by any column; an item's listings now, Refresh on the results and the listings, buy by quantity or by auction, several at once (Buy, then Confirm); Favorites (star items, search them, check their prices) |
| Shopping lists | Lists of what to buy that count down as you buy (bags and bank); Buy next opens each item on Browse with How many filled in; Leon's Academy's Skill-Up Helper sends its lists here |
| Overview | This auction house: items priced, last scans, the week's movers, the last 7 days from the Ledger |
| Deals | Under your deal line of Goblin's haul or disenchant worth, and vendor flips; Buy, then Confirm |
| Sell | Your bags with the price each would post at; live check; Max; Post, then the next item |
| My auctions | Your auctions, undercut ones first; Cancel next undercut |
| Ledger | Sold, bought, posted, cancelled and expired, from the auction house's mail and your posts |
| Database | Search 33,000 items: Snatch at and Goblin's haul, 30-day price chart, disenchant results and worth, your sales; Favorite and Add to list |
| Charts | An item, a category or the whole market over 7 to 90 days (prices, price index, how many listed), and your gold |
| Guide | Every feature in a line or two |
| Settings | Undercut, floor, deal line, duration, whole silver, tooltip lines, theme, Rounded or Square edges |

## Develop

- Read `AGENTS.md` (how the code is laid out, the rules that bite, shipping) and `GLOSSARY.md`.
- Tests: `pip install lupa`, then `python tests/test_addon.py` (must end with `all passed`).
- Item data: `tools/build_data.py` (the `rebuild-data` skill). Leon's Academy reads prices through `LootGoblin.API.v1`,
  and sends Skill-Up shopping lists with its `SetShoppingList` and `OpenShoppingList`.
- In game: `/goblin selftest`, `/reload`, then `python tools/read_selfcheck.py`.
- Ship: every change is a pull request (`.claude/skills/ship-addon/SKILL.md`, `tools/ship.py`).
- Release: a pull request that writes the version to `docs/release.txt` (`.github/workflows/release.yml`).

Licence: GPL-3.0 (`LICENSE`). Fonts and other credits: `THIRD_PARTY.md`.
