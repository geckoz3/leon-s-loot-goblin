# Leon's Loot Goblin

An auction house addon for **WoW: Forever**, a modern take on Auctioneer: full scans, a market price that can't be
fooled by one cheap stack (the **Goblin value**), deals, posting at the right price, your auctions and a ledger.
Soft Slate look and themes from [Leon's Academy](https://github.com/geckoz3/bulwark-leons-theory-crafting-academy).

`/goblin` opens it; it also opens beside the auction house. `/goblin help` lists the commands.

## Pages

| Page | What it's for |
|---|---|
| Overview | This auction house: items priced, last scans, the week's movers, the last 7 days from the Ledger |
| Deals | Listings under your deal line of their Goblin value, and vendor flips; Find searches for them in the Buy tab |
| Sell | Your bags with the price each would post at; live check; Post, then the next item |
| My auctions | Your auctions, undercut ones first; Cancel next undercut |
| Ledger | Sold, bought, posted, cancelled and expired, from the auction house's mail and your posts |
| Guide | Every feature in a line or two |
| Settings | Undercut, floor, deal line, duration, whole silver, tooltip lines, theme |

## Develop

- Read `AGENTS.md` (how the code is laid out, the rules that bite, shipping) and `GLOSSARY.md`.
- Tests: `pip install lupa`, then `python tests/test_addon.py` (must end with `all passed`).
- In game: `/goblin selftest`, `/reload`, then `python tools/read_selfcheck.py`.
- Ship: every change is a pull request (`.claude/skills/ship-addon/SKILL.md`, `tools/ship.py`).
- Release: a pull request that writes the version to `docs/release.txt` (`.github/workflows/release.yml`).

Licence: GPL-3.0 (`LICENSE`). Fonts and other credits: `THIRD_PARTY.md`.
