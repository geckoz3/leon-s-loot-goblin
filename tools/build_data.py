"""Build addon/LootGoblin/Data.lua: the built-in item database and the disenchant table.

    npm pack wow-classic-items && tar -xzf wow-classic-items-*.tgz        # once, in an empty folder of its own
    python tools/build_data.py <that folder>/package/data/json/data.json

Items come from wow-classic-items (MIT, https://github.com/Nakroma/wow-classic-items): for every item the auction
house could see (quest items, keys and money left out) its name, item level, quality, kind and vendor price. Each is
packed in one string ("name\\tlevel\\tquality\\tkind\\tvendor") and the table sits inside a function, so the game only
unpacks an item when it's asked for and the numbers don't count against a chunk's constant limit.
The disenchant table is ours (tools/disenchant.json): the original game's results by quality and item level, which
Forever is assumed to keep (docs/research/forever-auction-house.md). Never edit Data.lua by hand: change this, rebuild.
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "addon", "LootGoblin", "Data.lua")
DE = os.path.join(ROOT, "tools", "disenchant.json")
QUALITY = {"Poor": 0, "Common": 1, "Uncommon": 2, "Rare": 3, "Epic": 4, "Legendary": 5, "Artifact": 6, "Heirloom": 7}
KIND = {"Armor": "A", "Weapon": "W", "Trade Goods": "T", "Consumable": "C", "Recipe": "R", "Gem": "G", "Miscellaneous": "M",
        "Container": "B", "Projectile": "P", "Quiver": "Q", "Reagent": "T", "Glyph": "M"}
SKIP = {"Quest", "Key", "Money"}


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def main(src):
    items = json.load(open(src, encoding="utf-8"))
    rows = []
    for it in items:
        if it.get("class") in SKIP or not it.get("itemId") or not it.get("name"):
            continue
        name = it["name"].replace("\t", " ")
        rows.append((int(it["itemId"]), "%s\t%d\t%d\t%s\t%d" % (name, it.get("itemLevel") or 0, QUALITY.get(it.get("quality"), 1),
                                                               KIND.get(it.get("class"), "M"), it.get("sellPrice") or 0)))
    rows.sort()
    de = json.load(open(DE, encoding="utf-8"))
    out = ["-- Leon's Loot Goblin: the built-in item database and disenchant table. Built by tools/build_data.py: never edit by hand.",
           "-- Items: wow-classic-items (MIT), see THIRD_PARTY.md. Disenchanting: tools/disenchant.json (ours).",
           "local _, NS = ...", "NS = NS or {}", "NS.DATA = {count = %d}" % len(rows),
           "-- {id = \"name\\tlevel\\tquality\\tkind\\tvendor\"}; kind: A armor, W weapon, T trade goods, C consumable, R recipe,",
           "-- G gem, M other, B bag, P ammo, Q quiver", "function NS.DATA.items() return {"]
    for i, s in rows:
        out.append("[%d]=%s," % (i, lua_str(s)))
    out.append("} end")
    # disenchant: {quality, armor or weapon, from level, to level, {{item, chance, min, max}, ...}}
    out.append("-- {quality, \"A\" armor or \"W\" weapon, lowest level, highest level, {{result, chance, fewest, most}, ...}}")
    out.append("NS.DATA.disenchant = {")
    for r in de["rules"]:
        res = ", ".join("{%d, %s, %d, %d}" % (x[0], repr(x[1]), x[2], x[3]) for x in r["get"])
        out.append("  {%d, %s, %d, %d, {%s}}," % (r["q"], lua_str(r["kind"]), r["from"], r["to"], res))
    out.append("}")
    out.append("NS.DATA.mats = {" + ", ".join("[%d] = %s" % (int(k), lua_str(v)) for k, v in sorted(de["mats"].items(), key=lambda x: int(x[0]))) + "}")
    open(OUT, "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
    print("wrote %s: %d items, %d disenchant rules" % (os.path.relpath(OUT, ROOT), len(rows), len(de["rules"])))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
