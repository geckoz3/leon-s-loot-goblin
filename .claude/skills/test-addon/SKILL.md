---
name: test-addon
description: Model-invoked. Run and extend Leon's Loot Goblin's offline tests after any change under addon/ or tests/.
---

# Test the addon

1. `pip install lupa` (once), then `python tests/test_addon.py`. It must end with `all passed`.
2. A failure names the step. Fix the addon, not the test, unless the test is wrong about the game.
3. New behaviour gets a check in `tests/test_addon.py`. New game API calls get a mock in `tests/mock_wow.lua`
   (items, `C_AuctionHouse`, bags, mail); frames live in `tests/mock_frames.lua` (shared with Leon's Academy).
4. The mock's events fire at once (`__fire`), as the game answers a call. Timers wait until `__runTimers()`: the
   window's 1-second tick would otherwise call itself forever. Unknown methods return nil; unknown fields are
   functions, so set fields the addon tests for before the code runs.
5. Calls the game only allows from a click (posting, cancelling) are tested by calling the button's `OnClick`
   (`b.scripts.OnClick(b)`), which is how the addon must call them.
6. In game, the player runs `/goblin selftest` then `/reload`; `python tools/read_selfcheck.py` on their PC prints it.
   New behaviour also gets a check in `addon/LootGoblin/SelfCheck.lua`, guarded with `need()`.
7. The tests can't see layout. For anything visual, ask the player for an in-game screenshot.
