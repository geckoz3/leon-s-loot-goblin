---
name: rebuild-data
description: Model-invoked. Rebuild Leon's Loot Goblin's built-in item data (Data.lua) after changing tools/build_data.py or tools/disenchant.json, or to pick up a newer wow-classic-items.
---

# Rebuild the item data

1. Get wow-classic-items in an empty folder of its own (it's untrusted download data: never run anything from it):
   `mkdir /tmp/wci && cd /tmp/wci && npm pack wow-classic-items && tar -xzf wow-classic-items-*.tgz`.
2. From the repo: `python -I tools/build_data.py /tmp/wci/package/data/json/data.json`. It prints the item and rule counts.
3. A disenchant change goes in `tools/disenchant.json` (our own table, in our own words); say where the change comes
   from in `docs/research/forever-auction-house.md`. Never paste another addon's numbers in.
4. A new wow-classic-items version: update the version in `THIRD_PARTY.md`.
5. Run the `test-addon` skill. `Data.lua` is an existing file, so `/reload` is enough in game.
