---
name: ship-addon
description: Model- and user-invoked (/ship-addon). Every Leon's Loot Goblin change ships this way - a pull request with a detailed description, merged at once, then installed in the player's AddOns folder. Use after any change to the repo, without being asked.
---

# Ship a change

The player's rule: **every change is a pull request with a detailed description, merged right away, then installed**.
Never push to main directly. `tools/ship.py` does the mechanics; you write the description. Same rules as Leon's
Academy, so a habit from there carries over.

## Version numbers
**MAJOR.MINOR.PATCH**, from 1.0.0 (the player's rule, 2026-12-14, the same as Leon's Academy):
- **MAJOR**: something new, a big change to what the addon is or does (the other two back to 0).
- **MINOR** (1.0.0 -> 1.1.0): a new or updated feature, a page, a tab, a new option.
- **PATCH** (1.0.0 -> 1.0.1): a minor fix or bug fix, small wording or layout fixes, and look changes to something
  already there (colours, corners, restyling a page). Leon's Academy's 3.15.0 was a restyle shipped as a minor: don't.
- Doc-only pull requests (README, docs, skills, no addon change) don't bump. One pull request, one bump; when a change
  has a feature and fixes, the feature decides. A bump resets what follows it (1.1.2 -> 1.2.0).
- When the player also works on it in Duet, match Duet's numbering.

## 1. Before shipping
- Addon change: `python tests/test_addon.py` must print `all passed`; ship.py runs every `tests/test_*.py` again and
  stops on a failure. A new feature gets a `SelfCheck.lua` check guarded with `need()`, and a test for what it does
  (the numbers it shows, the call it makes to the game, labels).
- Player-facing change: add it to `CHANGELOG.md` under the top section. A release bumps `## Version` in
  `addon/LootGoblin/LootGoblin.toc` and renames the section `## X.Y.Z (date)` (a test checks they agree).
- Feature guide: a change that adds, renames, moves or removes a feature updates its entry in `NS.GUIDE`
  (`addon/LootGoblin/Guide.lua`), in the changelog's plain words. A new sidebar page gets its own area (a test fails
  without one).
- One request, one pull request. Several notes (several screenshots) each get their own branch, version and PR, in order.
- An assumption about Forever's API settled? Update `docs/research/forever-auction-house.md` in the same PR.

### Writing the changelog
Read by the player, so it describes what they see, not the code.
- One bullet per visible change. Open with the feature's name in bold as the game shows it (**Full scan**, **Post**),
  then where it is and what it does now. Say what it was before when a name or place changed.
- No file names, functions or test names, except in a bullet that starts **Fixed:**, after saying what went wrong.
- One or two sentences a bullet, lines wrapped at about 120 characters.

## 2. The pull request
Write the description to `/tmp/pr.md`, using every heading below in this order (write "None" rather than dropping one):

```
## Summary
One or two sentences: what the player gets, and which request it answers.

## What changed in game
- **Feature or page name:** what it looks like or does now. One bullet per visible change, grouped by page.
- Feature guide: which entries were added or changed (or "no change").

## Why
- The request it answers: quote the note or describe the screenshot. How you read it, and anything you decided.

## How to see it in game
1. After `/reload` (or a full restart), open ... and click ...
2. What they should see, and what would mean it's wrong.

## Bug fix details
Only for a bug fix (otherwise "None"): what went wrong, the cause with file and function names, and the fix.

## Tests
- Each new or changed check in plain words. Anything only the game can show: say it needs a look in game.

## Open questions and limits
- Guesses, unconfirmed API behaviour, things left for later. "None" if none.
```

Title: the version first, then what changed for the player ("1.1.0: Deals sort by profit or percent").
Then: `python tools/ship.py pr --branch <short-kebab-name> --title "<title>" --body /tmp/pr.md`.
It appends Checks, Files and In game (`/reload` or full restart), opens the PR, squash-merges it, deletes the branch
and leaves you on an up-to-date main. `--open-only` stops after opening (the player merges); `--message <file>` sets
the commit message.

## 3. Install in the player's AddOns folder
1. `mcp__remote-devices__device_list_dir` on `F:\World of Warcraft\_forever_\Interface\AddOns\LootGoblin` with
   `recursive: true`; save the JSON to `/tmp/listing.json` (Write tool). No folder yet (first install): use `{"entries": []}`.
2. `python tools/ship.py install --listing /tmp/listing.json` (the last merge's files; `--all` for everything).
3. Pass its printed JSON as `files` to `mcp__remote-devices__device_commit_files`. A rejection for an unread file:
   stage that file with `device_stage_files`, then retry with the mtime it returns.
4. Files deleted in the repo can't be deleted on the PC: tell the player which.

## 4. The player's local git (`D:\git\leon-s-loot-goblin`)
You can't write `.git` folders on the PC from the sandbox. Once the player has cloned the repo to
`D:\git\leon-s-loot-goblin` and run `tools\windows\Turn on automatic sync.bat` once, the scheduled task
"Leon's Loot Goblin git sync" pulls main every 10 minutes and copies `addon\LootGoblin` into the AddOns folder (adds
and updates, never deletes). Its log is `D:\git\local\leon-s-loot-goblin\lootgoblin-sync.log`.

## 5. Tell the player
One short message: the PR link, what changed, `/reload` or full restart (only when ship.py says so; never for a
version bump), and what to check in game (`/goblin selftest`, `/reload`, then `tools/read_selfcheck.py`).

## Release to CurseForge (only when the player asks)
0. Once: the player creates the CurseForge project; its id goes in the TOC as `## X-Curse-Project-ID: <id>` (a
   patch PR) and the `CF_API_KEY` secret goes in the GitHub repo. Until then the release job stops and says which.
1. Main must already hold the version (changelog section and `## Version`). Don't bump to release.
2. Write the version alone to `docs/release.txt` and ship it as a doc-only PR titled "Release X.Y.Z to CurseForge".
3. The merge runs `.github/workflows/release.yml`: checks the versions agree, runs the tests, tags `vX.Y.Z`, packages
   and uploads (CurseForge gets that version's changelog section; GitHub Releases the same).
4. Check it: `gh api 'repos/geckoz3/leon-s-loot-goblin/actions/runs?per_page=5'` (name "Release"). A failed run's
   log names the reason. A version already tagged is refused: release a new one.
The CurseForge description lives in `docs/curseforge-description.md` (summary: `docs/curseforge-summary.txt`) and is
pasted on the project page after the player has read it.
