"""Print the results of Leon's Loot Goblin's in-game self-check (/goblin selftest).

The game writes them to WTF/Account/<account>/SavedVariables/LootGoblin.lua (as LootGoblinCheckDB) when you /reload or
log out. This finds that file under your WoW: Forever install, whatever your account folder is called, and prints
the newest run: what passed, failed, warned or was skipped, plus the Lua errors the addon caught while you played.

    python tools/read_selfcheck.py                      # look in the usual install places
    python tools/read_selfcheck.py "D:/Games/World of Warcraft"   # or point at the game, its _forever_ folder or the file
    python tools/read_selfcheck.py --all                # every saved run, oldest first
    python tools/read_selfcheck.py --json               # the newest run as JSON

The folder can also come from the LOOTGOBLIN_WOW environment variable. Exit code: 0 all good, 1 a check failed,
2 no results found. Only the standard library is used.
"""
import argparse
import glob
import json
import os
import string
import sys
from datetime import datetime

GAME_DIRS = ["_forever_"]  # WoW: Forever's folder inside the game folder; other _x_ folders are tried after it


# ---------------------------------------------------------------- reading SavedVariables (a small Lua table parser)
class LuaParser:
    def __init__(self, text):
        self.s, self.i, self.n = text, 0, len(text)

    def ws(self):
        s, n = self.s, self.n
        while self.i < n:
            c = s[self.i]
            if c in " \t\r\n;":
                self.i += 1
            elif s.startswith("--", self.i):
                if s.startswith("--[[", self.i):
                    j = s.find("]]", self.i)
                    self.i = n if j < 0 else j + 2
                else:
                    j = s.find("\n", self.i)
                    self.i = n if j < 0 else j + 1
            else:
                break

    def error(self, what):
        raise ValueError("%s at character %d" % (what, self.i))

    def name(self):
        j = self.i
        while self.i < self.n and (self.s[self.i].isalnum() or self.s[self.i] == "_"):
            self.i += 1
        return self.s[j:self.i]

    def string(self):
        q = self.s[self.i]
        self.i += 1
        out = []
        esc = {"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"', "'": "'", "a": "\a", "b": "\b", "f": "\f", "v": "\v", "\n": "\n"}
        while True:
            if self.i >= self.n:
                self.error("unfinished string")
            c = self.s[self.i]
            if c == q:
                self.i += 1
                return "".join(out)
            if c == "\\":
                d = self.s[self.i + 1]
                if d.isdigit():
                    j = self.i + 1
                    while j < self.i + 4 and j < self.n and self.s[j].isdigit():
                        j += 1
                    out.append(chr(int(self.s[self.i + 1:j])))
                    self.i = j
                    continue
                out.append(esc.get(d, d))
                self.i += 2
                continue
            out.append(c)
            self.i += 1

    def number(self):
        j = self.i
        while self.i < self.n and self.s[self.i] in "0123456789+-.eExXabcdefABCDEF":
            self.i += 1
        t = self.s[j:self.i]
        try:
            return int(t, 0) if t.lower().lstrip("-").startswith("0x") else (int(t) if t.lstrip("-").isdigit() else float(t))
        except ValueError:
            self.error("bad number " + t)

    def value(self):
        self.ws()
        c = self.s[self.i] if self.i < self.n else ""
        if c == "{":
            return self.table()
        if c in "\"'":
            return self.string()
        if c == "-" or c.isdigit() or c == ".":
            return self.number()
        w = self.name()
        if w == "true":
            return True
        if w == "false":
            return False
        if w == "nil":
            return None
        if w in ("inf", "nan"):
            return float(w)
        self.error("unexpected %r" % (w or c))

    def table(self):
        self.i += 1  # {
        arr, d = [], {}
        while True:
            self.ws()
            if self.i >= self.n:
                self.error("unfinished table")
            if self.s[self.i] == "}":
                self.i += 1
                break
            if self.s[self.i] == "[":
                self.i += 1
                k = self.value()
                self.ws()
                if self.s[self.i] != "]":
                    self.error("expected ]")
                self.i += 1
                self.ws()
                if self.s[self.i] != "=":
                    self.error("expected =")
                self.i += 1
                d[k] = self.value()
            else:
                save = self.i
                w = self.name()
                self.ws()
                if w and self.i < self.n and self.s[self.i] == "=":
                    self.i += 1
                    d[w] = self.value()
                else:
                    self.i = save
                    arr.append(self.value())
            self.ws()
            if self.i < self.n and self.s[self.i] == ",":
                self.i += 1
        if not d:
            return arr
        for n, v in enumerate(arr, 1):
            d[n] = v
        # a table WoW wrote with [1], [2], ... keys is a list
        if d and all(isinstance(k, int) for k in d) and sorted(d) == list(range(1, len(d) + 1)):
            return [d[k] for k in range(1, len(d) + 1)]
        return d

    def assignments(self):
        out = {}
        while True:
            self.ws()
            if self.i >= self.n:
                return out
            w = self.name()
            if not w:
                self.error("expected a variable name")
            self.ws()
            if self.s[self.i] != "=":
                self.error("expected =")
            self.i += 1
            out[w] = self.value()


def read_saved(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return LuaParser(f.read()).assignments()


def as_list(v):
    if isinstance(v, list):
        return v
    if isinstance(v, dict):
        return [v[k] for k in sorted(v, key=lambda k: (not isinstance(k, int), k))]
    return []


# ---------------------------------------------------------------- finding the file
def drives():
    if os.name == "nt":
        return ["%s:\\" % d for d in string.ascii_uppercase if os.path.isdir("%s:\\" % d)]
    home = os.path.expanduser("~")
    return ["/", home, os.path.join(home, ".wine", "drive_c"), "/Applications"]


def game_folders(base):
    """The _forever_ (or other _x_) folders under a WoW folder, a _x_ folder itself, or nothing."""
    if os.path.isdir(os.path.join(base, "WTF")) or os.path.isdir(os.path.join(base, "Interface")):
        return [base]
    out = [os.path.join(base, d) for d in GAME_DIRS if os.path.isdir(os.path.join(base, d))]
    for d in sorted(glob.glob(os.path.join(base, "_*_"))):
        if d not in out and os.path.isdir(os.path.join(d, "WTF")):
            out.append(d)
    return out


def candidates():
    """WoW folders in the usual places, then a shallow search of every drive."""
    seen, out = set(), []

    def add(p):
        p = os.path.normpath(p)
        if p not in seen and os.path.isdir(p):
            seen.add(p)
            out.append(p)

    env = os.environ.get("LOOTGOBLIN_WOW")
    if env:
        add(env)
    for root in drives():
        for sub in ["", "Program Files (x86)", "Program Files", "Games", "Program Files (x86)/Battle.net", "Blizzard"]:
            for d in glob.glob(os.path.join(root, sub, "World of Warcraft*")):
                add(d)
    if out:
        return out
    # nothing in the usual places: look a few folders deep for a _forever_ folder
    skip = {"windows", "$recycle.bin", "system volume information", "programdata", "proc", "sys", "dev", "usr", "node_modules", ".git"}
    for root in drives():
        for dirpath, dirnames, _ in os.walk(root):
            depth = dirpath[len(root):].count(os.sep)
            dirnames[:] = [d for d in dirnames if d.lower() not in skip and not d.startswith(".")]
            if "_forever_" in dirnames:
                add(dirpath)
            if depth >= 3:
                dirnames[:] = []
    return out


def saved_files(paths):
    """Every account's SavedVariables/LootGoblin.lua (the account-wide one holds LootGoblinCheckDB)."""
    files = []
    for p in paths:
        if os.path.isfile(p):
            files.append(p)
            continue
        for g in game_folders(p):
            files += glob.glob(os.path.join(g, "WTF", "Account", "*", "SavedVariables", "LootGoblin.lua"))
    return sorted(set(files))


def installed_version(saved_path):
    """The LootGoblin.toc's version next to this WTF folder, and whether it has the self-check."""
    game = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(saved_path)))))
    toc = os.path.join(game, "Interface", "AddOns", "LootGoblin", "LootGoblin.toc")
    if not os.path.isfile(toc):
        return None, None
    ver = None
    with open(toc, encoding="utf-8", errors="replace") as f:
        for line in f:
            if line.startswith("## Version:"):
                ver = line.split(":", 1)[1].strip()
    return ver, os.path.isfile(os.path.join(os.path.dirname(toc), "SelfCheck.lua"))


# ---------------------------------------------------------------- the report
ORDER = {"fail": 0, "warn": 1, "pass": 2, "skip": 3}
LABEL = {"fail": "FAIL", "warn": "WARN", "pass": "ok", "skip": "skip"}


def when(r):
    if r.get("date"):
        return r["date"]
    try:
        return datetime.fromtimestamp(r.get("when", 0)).strftime("%Y-%m-%d %H:%M:%S")
    except (OSError, ValueError, OverflowError):
        return "?"


def format_run(r):
    c = r.get("counts") or {}
    lines = [
        "Self-check run %s" % when(r),
        "  %s, level %s %s %s, goal %s" % (r.get("char", "?"), r.get("level", "?"), r.get("spec", ""), r.get("className", r.get("class", "")), r.get("goal", "?")),
        "  addon %s, client %s" % (r.get("addon", "?"), r.get("client", "?")),
        "  %d passed, %d failed, %d warnings, %d skipped" % (c.get("pass", 0), c.get("fail", 0), c.get("warn", 0), c.get("skip", 0)),
        "",
    ]
    checks = sorted(as_list(r.get("checks")), key=lambda x: (ORDER.get(x.get("status"), 9), x.get("n", 0)))
    for x in checks:
        d = x.get("detail") or ""
        lines.append("%-5s %s%s" % (LABEL.get(x.get("status"), x.get("status", "?")), x.get("name", x.get("id", "?")), ("  - " + d) if d else ""))
    return "\n".join(lines)


def format_errors(errors, session=None):
    errs = [e for e in as_list(errors) if session is None or e.get("session") == session]
    if not errs:
        return "No Lua errors from the addon %s." % ("in that session" if session is not None else "saved")
    out = ["Lua errors from the addon %s (%d):" % ("in that session" if session is not None else "saved", len(errs))]
    for e in errs[-10:]:
        out.append("  %s  %sx [%s%s] %s" % (e.get("date", "?"), e.get("count", 1), e.get("kind", "?"),
                                          (", during " + e["step"]) if e.get("step") else "", e.get("msg", "")))
    return "\n".join(out)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("paths", nargs="*", help="WoW folder, its _forever_ folder, or a SavedVariables LootGoblin.lua")
    ap.add_argument("--all", action="store_true", help="print every saved run, not just the newest")
    ap.add_argument("--json", action="store_true", help="print the newest run (and errors) as JSON")
    a = ap.parse_args(argv)

    paths = a.paths or candidates()
    files = saved_files(paths)
    found = []
    for f in files:
        try:
            v = read_saved(f).get("LootGoblinCheckDB")
        except (OSError, ValueError, IndexError) as e:
            print("couldn't read %s: %s" % (f, e), file=sys.stderr)
            continue
        if isinstance(v, dict):
            found.append((f, v))
    if not found:
        where = ", ".join(paths) if paths else "the usual install places"
        print("No self-check results found (looked in %s)." % where)
        if files:
            print("Found %s, but it has no results yet: run /goblin selftest in game, then /reload." % ", ".join(files))
        else:
            print("Pass the World of Warcraft folder as an argument, or run /goblin selftest and /reload in game first.")
        return 2

    # the file with the newest run
    def newest(item):
        runs = as_list(item[1].get("runs"))
        return max([r.get("when", 0) for r in runs] or [0])
    path, db = max(found, key=newest)
    runs = as_list(db.get("runs"))
    if a.json:
        print(json.dumps({"file": path, "run": runs[-1] if runs else None, "errors": as_list(db.get("errors"))}, indent=2, default=str))
        return 1 if runs and (runs[-1].get("counts") or {}).get("fail") else 0

    print("Leon's Loot Goblin self-check results")
    print("  file: %s" % path)
    ver, has = installed_version(path)
    if ver:
        print("  installed addon: %s%s" % (ver, "" if has else " (this copy has no SelfCheck.lua: install the branch, restart the game)"))
    if len(found) > 1:
        print("  (%d accounts have results; showing the newest)" % len(found))
    print()
    if not runs:
        print("No runs saved yet: run /goblin selftest in game, then /reload.")
        print()
        print(format_errors(db.get("errors")))
        return 2
    for r in (runs if a.all else runs[-1:]):
        print(format_run(r))
        print()
    print(format_errors(db.get("errors"), runs[-1].get("session")))
    return 1 if (runs[-1].get("counts") or {}).get("fail") else 0


if __name__ == "__main__":
    sys.exit(main())
