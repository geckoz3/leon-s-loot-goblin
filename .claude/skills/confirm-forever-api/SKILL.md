---
name: confirm-forever-api
description: Model-invoked. When the player sends a /goblin selftest result, a screenshot or an error about the auction house, check it against the assumptions in docs/research/forever-auction-house.md and settle what it proves.
---

# Settle what Forever's auction house really does

Loot Goblin was written against the retail `C_AuctionHouse` API, which Forever runs, without the game to try it on.
`docs/research/forever-auction-house.md` lists every assumption and how it shows when wrong.

1. Read the evidence: `python tools/read_selfcheck.py` output (the `api` and `scan` checks name missing functions),
   a screenshot, or the error text (Lua errors from the addon are also saved in `LootGoblinCheckDB.errors`).
2. Match it to a row of the **Assumed** table. A wrong assumption is a bug: fix the code (one request, one PR, with
   `ship-addon`), add a test that pins the real behaviour in `tests/mock_wow.lua`, and move the row to **Known**
   with the date and the evidence.
3. A confirmed assumption moves to **Known** too (doc-only PR, no version bump).
4. Something new that isn't in the table: add it to **Open questions**, ask the player for the one screenshot or
   `/goblin selftest` run that would settle it, and don't guess in code.
5. If the shared `wow-forever-api` skill (workspace repo) is missing what you learned, add it there too, so Leon's
   Academy and later addons know it.
