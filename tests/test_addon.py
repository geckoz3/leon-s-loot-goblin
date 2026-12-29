"""Tests for Leon's Loot Goblin, outside the game.

Loads the addon's files into a Lua 5.1 runtime with a mock of the WoW API (mock_frames.lua: frames; mock_wow.lua: items,
the modern auction house, bags and mail) and walks through login, every page and command, both scans, the price maths,
deals, selling, your auctions, the ledger, the tooltip, every theme and the self-check.
The mock answers unknown methods with nil, so it catches load errors and logic errors, not layout: layout needs a
screenshot from the game.

    pip install lupa
    python tests/test_addon.py
"""
import os
import re
import sys

from lupa import lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = os.path.join(ROOT, "addon", "LootGoblin")
TESTS = os.path.join(ROOT, "tests")
TOC = open(os.path.join(ADDON, "LootGoblin.toc"), encoding="utf-8").read()
FILES = [l.strip() for l in TOC.splitlines() if l.strip().endswith(".lua")]
DAY = 1797000000 // 86400  # the mock's GetServerTime, in days

# a Runecloth history: two days at 1g, so its Goblin value is 1g before any scan
SAVED = """{marketLowest = true, realms = {["Forever-Alliance"] = {items = {
  [14047] = {d = {[%d] = {10000, 9800, 500, 30, 1, 1}, [%d] = {10000, 9900, 480, 28, 1, 1}, [%d] = {7000, 6000, 400, 20, 1, 1}}},
  [2447] = {d = {[%d] = {1200, 1200, 40, 2, 1, 1}, [%d] = {1210, 1200, 40, 2, 1, 1}}},
}}}}""" % (DAY - 1, DAY - 2, DAY - 100, DAY - 1, DAY - 2)


def boot(saved=SAVED):
    L = lua51.LuaRuntime(unpack_returned_tuples=True)
    L.execute(open(os.path.join(TESTS, "mock_frames.lua")).read())
    L.execute(open(os.path.join(TESTS, "mock_wow.lua")).read())
    L.execute("__msgs = {}; DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) table.insert(__msgs, m) end}")
    L.execute("LootGoblinDB = " + saved)
    ns = L.eval("{}")
    for f in FILES:
        L.execute("local src, ns = ...; local f = assert(loadstring(src, '" + f + "')); f('LootGoblin', ns)",
                  open(os.path.join(ADDON, f), encoding="utf-8").read(), ns)
    L.execute("__fire('ADDON_LOADED', 'LootGoblin'); __fire('PLAYER_LOGIN')")
    return L, ns


FAILS = []


def check(name, ok, detail=""):
    print(("ok    " if ok else "FAIL  ") + name + (("  " + str(detail)) if detail and not ok else ""))
    if not ok:
        FAILS.append(name)


def lua(L, code, ns):
    return L.execute("local NS = ...\n" + code, ns)


def chat(L):
    return " | ".join(str(m) for m in L.eval("__msgs").values())


# ---------------------------------------------------------------- 1. files, TOC, login
lua_files = sorted(f for f in os.listdir(ADDON) if f.endswith(".lua"))
check("every .lua file is in the TOC, and every TOC file exists", sorted(FILES) == lua_files, f"TOC {FILES} vs folder {lua_files}")
toc_ver = re.search(r"^## Version: (\S+)", TOC, re.M).group(1)
log = open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8").read()
top = re.search(r"^## (\S+)", log, re.M)
check("CHANGELOG's top section is the TOC's version", top and top.group(1) == toc_ver, f"{top and top.group(1)} vs {toc_ver}")

L, ns = boot()
check("window builds at login", ns.uiError is None, ns.uiError)
check("days past 90 are pruned at login (100 days back)", lua(L, "return NS.P.item(14047).d[%d] == nil" % (DAY - 100), ns))
res = lua(L, '''local out = {}
for _, k in ipairs(NS.ui.order) do local ok, e = pcall(NS.ui.open, k); if not ok or NS.ui.pages[k].failed then
  table.insert(out, k .. ": " .. tostring(e or NS.ui.pages[k].failed)) end end
for _, c in ipairs({"", "", "lists", "fav", "fav bogus", "deals", "sell", "auctions", "ledger", "database", "db", "charts", "settings", "guide", "overview", "help", "reset", "price 14047", "scan", "quick", "bogus"}) do
  local ok, e = pcall(SlashCmdList.LOOTGOBLIN, c); if not ok then table.insert(out, "/goblin " .. c .. ": " .. tostring(e)) end end
return table.concat(out, "; ")''', ns)
check("every page opens and every slash command runs", res == "", res)
check("sidebar order", list(lua(L, "return NS.ui.order", ns).values()) ==
      ["browse", "shopping", "overview", "deals", "sell", "auctions", "crafting", "ledger", "database", "charts", "guide", "settings"], list(lua(L, "return NS.ui.order", ns).values()))
check("scanning away from the auction house says why", "open the auction house first" in chat(L), chat(L)[-300:])
check("no errors in chat after login and every page", "error" not in chat(L).lower() and ns.lastError is None, ns.lastError)

# ---------------------------------------------------------------- 2. price maths
check("market: an empty list has no price", lua(L, "return NS.P.market({}) == nil", ns))
m = lua(L, "return NS.P.market({{100, 10}, {102, 10}, {105, 10}, {110, 20}, {300, 5}, {20, 5}})", ns)
check("market: the lowest normal listing (the 20c stack is a deal, not the market)", m == 100, m)
m = lua(L, "return NS.P.market({{1000, 1}})", ns)
check("market: one listing is its own price", m == 1000, m)
m = lua(L, "return NS.P.market({{1000, 5}, {1010, 5}, {1020, 5}, {99999, 200}})", ns)
check("market: a wall of overpriced stacks is the median, and sets the market", m == 99999, m)
check("Goblin value from saved history: 1g", lua(L, "return (NS.P.value(14047))", ns) == 10000)
check("public API: LootGoblin.API.v1.GetPrice", L.eval("LootGoblin.API.v1.GetPrice('test', 14047)") == 10000)
check("public API takes an item link", L.eval("LootGoblin.API.v1.GetPrice('test', '|Hitem:14047::|h[Runecloth]|h')") == 10000)

# ---------------------------------------------------------------- 3. full scan at the auction house
L.execute("__fire('AUCTION_HOUSE_SHOW')")
r = lua(L, "return NS.ui.frame:IsShown(), NS.ui.mode, AuctionHouseFrame:GetScale(), AuctionHouseFrame:GetAlpha(), NS.ui.current, NS.ui.switchBtn.shown", ns)
check("(2.0.0) the auction house opens as Loot Goblin: the game's window shrunk away and invisible, Browse first", r == (True, "own", 0.001, 0, "browse", True), r)
ok = lua(L, "return NS.scan.full()", ns)
L.execute("__runTimers()")
check("full scan runs once though the game's event comes twice", ok and L.eval("__replicates") == 1 and lua(L, "return NS.scan.busy", ns) is None)
r = lua(L, "local it = NS.P.item(14047); local d = it.d[NS.day()]; return d[1], it.lo, it.q, it.n, d[6]", ns)
check("Runecloth today: market 98s, the lowest normal price by others (the 30s stack set aside, your 75s left out), lowest other 30s, 110 in 6 auctions",
      r == (9800, 3000, 110, 6, 1), r)
check("Goblin value still 1g after one odd day (median)", lua(L, "return (NS.P.value(14047))", ns) == 10000)
check("Thorium priced from its first full scan", lua(L, "return (NS.P.value(12359))", ns) == 5000)
check("the next full scan waits 15 minutes", lua(L, "local ok, why = NS.scan.canFull(); return (not ok) and why:find('15 minutes') ~= nil", ns))
deals = lua(L, "local out = {}; for _, d in ipairs(NS.realm().deals) do table.insert(out, d.id .. ':' .. d.kind .. ':' .. d.u .. ':' .. d.profit) end; return table.concat(out, ',')", ns)
check("deals: the 30s Runecloth (profit 65s x 20) and the 5c Linen a vendor pays 13c for; not your own stack",
      deals == "14047:value:3000:130000,2589:vendor:5:160", deals)
# (2.11.1) vendor flips the market says can't be real
check("no vendor flip from Glowing Scorpid Blood: it vendors for 11s 80c in game, not the data's 20s 80c, and sells at 16s 53c",
      "19933" not in deals, deals)
check("no vendor flip from Peacebloom: its Goblin value (12s) was already under its 15s vendor price before the scan",
      "2447" not in deals, deals)
r = lua(L, "return NS.scan.vendorDoubt({vendor = 13, v = nil}, {list = {{5, 20}, {200, 20}}})", ns)
check("one cheap listing among a market over the vendor price is a real flip", r is False, r)
r = lua(L, "return NS.scan.vendorDoubt({vendor = 13, v = nil}, {list = {{5, 20}, {6, 20}, {7, 20}, {200, 100}}})", ns)
check("three cheap listings that hold less than half of what's listed are still flips", r is False, r)
r = lua(L, "return NS.scan.vendorDoubt({vendor = 13, v = nil}, {list = {{5, 20}, {6, 20}, {7, 20}, {200, 40}}})", ns)
check("three or more listings under the vendor price holding half of what's listed: the vendor price is doubted", r is True, r)
r = lua(L, "return NS.scan.vendorDoubt({vendor = 13, v = nil}, {list = {{5, 20}, {6, 20}, {7, 20, true}, {200, 20}}})", ns)
check("your own listings don't count toward doubting a flip", r is False, r)
r = lua(L, "return NS.scan.vendorDoubt({vendor = 13, v = 12}, nil), NS.scan.vendorDoubt({vendor = 0}, nil)", ns)
check("a Goblin value under the vendor price, or no vendor price at all, is never a flip", r == (True, True), r)
# (2.13.1) a vendor flip uses the game's own vendor price, never the built-in data's alone
check("the built-in data says 20s 80c for Glowing Scorpid Blood (wrong on Forever)", lua(L, "return NS.db.get(19933).vendor", ns) == 2080)
L.execute("__uncached[19933] = true; __noLoad = true")
# (2.16.0) the full scan asked the game for it, and its 11s 80c was saved: with it unloaded again, the saved price is used
r = lua(L, "NS.scan.vc = {}; return LootGoblinDB.vendor[19933], NS.vendor(19933), NS.scan.dealOf(19933, 1653, 290) == nil", ns)
check("(2.16.0) the game's 11s 80c was saved during the scan; unloaded again, no flip candidate at 16s 53c", r == (1180, 1180, True), r)
r = lua(L, "return select(2, NS.vendor(19933)), select(4, NS.item(19933)), select(6, NS.item(19933))", ns)
check("(2.16.0) a saved price counts as the game's, for NS.item too", r == ("game", 1180, "game"), r)
r = lua(L, "LootGoblinDB.vendor[19933] = nil; NS.scan.vc = {}; local d = NS.scan.dealOf(19933, 1653, 290); return d and d.kind, d and d.vendor, NS.scan.confirmVendor(d), NS.scan.showable(d)", ns)
check("an item the game hasn't loaded and never told us: the data's 20s 80c makes a candidate, but it isn't confirmed or shown", r == ("vendor", 2080, None, False), r)
L.execute("__noLoad = false; __uncached[19933] = nil")
r = lua(L, "local d = {id = 19933, u = 1653, q = 290, kind = 'vendor', vendor = 2080, profit = 123830}; return NS.scan.confirmVendor(d), d.vendor", ns)
check("once the game has it: 11s 80c, so 16s 53c each is no flip", r == (False, 1180), r)
r = lua(L, "local d = {id = 19933, u = 1000, q = 10, kind = 'vendor', vendor = 2080, profit = 10800}; return NS.scan.confirmVendor(d), d.vendor, d.profit, NS.scan.showable(d)", ns)
check("a real flip under the game's price: Worth and profit use 11s 80c (1s 80c x 10)", r == (True, 1180, 1800, True), r)
check("Linen's flip is confirmed by the game's 13c", lua(L, "for _, d in ipairs(NS.realm().deals) do if d.id == 2589 then return d.vok end end", ns) is True)
check("deals survive a reload (saved)", lua(L, "return #LootGoblinDB.realms['Forever-Alliance'].deals", ns) == 2)
check("scan done said in chat", "full scan done: 10 items priced, 2 deals" in chat(L), chat(L)[-300:])

# (1.2.0) random-suffix gear: each suffix its own price, all of them under the plain id
r = lua(L, "return (NS.P.value('15000:1019')), (NS.P.value('15000:1020')), (NS.P.value(15000))", ns)
check("suffix prices: of the Monkey about 5g, of the Eagle 1g 20s; the plain id counts all three", r[0] in (50000, 51000) and r[1] == 12000 and r[2] is not None, r)
check("a suffix variant keeps its link, for its name", "of the Monkey" in lua(L, "return NS.ui.nameOf('15000:1019')", ns))
check("price keys from links: suffix, no suffix, itemKey", lua(L, "return NS.keyOf(__mklink(15000, 1020)) .. ' ' .. NS.keyOf(__mklink(14047)) .. ' ' .. NS.keyOf({itemID = 15000, itemSuffix = 1019})", ns) == "15000:1020 14047 15000:1019")
check("public API: a suffix link gets its own price", L.eval("LootGoblin.API.v1.GetPrice('t', __mklink(15000, 1020))") == 12000)
check("public API: an unseen suffix gets every variant's price", L.eval("LootGoblin.API.v1.GetPrice('t', __mklink(15000, 1021))") == lua(L, "return (NS.P.value(15000))", ns))

# (2.0.1) stackable goods listed with a quantity of 1 at a stack's price are checked and corrected by a quick scan
r = lua(L, "local it = NS.P.item(4306); local d = it.d[NS.day()]; return d[1], it.lo, (NS.P.value(4306)), NS.realm().fixed", ns)
check("Silk Cloth listed as 1 at 20s a stack: the check after the full scan corrects it to 1s each", r == (100, 100, 100, 1), r)
check("chat says how many were corrected", "stack prices checked: 1 item" in chat(L), chat(L)[-300:])
check("the check didn't touch items with real quantities (Runecloth's lowest stays 30s)", lua(L, "return NS.P.item(14047).lo", ns) == 3000)
check("the full scan keeps a sample of raw listings for the self-check", lua(L, "return #LootGoblinCheckDB.replicateSample > 0 and LootGoblinCheckDB.replicateSample[1][17] ~= nil", ns))

# ---------------------------------------------------------------- 4. quick scan
ok = lua(L, "return NS.scan.quick()", ns)
r = lua(L, "local it = NS.P.item(14047); local d = it.d[NS.day()]; return d[1], it.lo, NS.P.item(7910).lo", ns)
check("quick scan pages through, keeps the full scan's market, updates the lowest, adds new items", ok and r == (9800, 9000, 70000), r)

# ---------------------------------------------------------------- 5. tooltip
L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 14047})")
lines = " / ".join(L.eval("GameTooltip.lines").values())
plain = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", lines)
check("tooltip: Snatch at (70% of 1g, 70s), Goblin's haul, lowest, listed, vendor", all(s in plain for s in ["Snatch at || 70s", "Goblin's haul || 1g", "Lowest now || 90s", "Listed", "Vendor || 4s"]), plain)
check("(2.13.0) the old single price line is gone from the tooltip", "Goblin value" not in plain, plain)
lua(L, "NS.cfg().tip.vendor = false", ns)
L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 14047})")
plain = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", " / ".join(L.eval("GameTooltip.lines").values()))
check("tooltip lines can be turned off", "Vendor" not in plain, plain)
lua(L, "NS.cfg().tip.vendor = true", ns)
L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 123456})")
check("no lines for an item never seen", L.eval("GameTooltip.lines") is None)
L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 15000, hyperlink = __mklink(15000, 1020)})")
plain = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", " / ".join(L.eval("GameTooltip.lines").values()))
check("tooltip for a suffix variant: its own price, rough (one day of scans)", "Goblin's haul || 1g 20s" in plain and "rough" in plain, plain)
L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 15000, hyperlink = __mklink(15000, 1021)})")
plain = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", " / ".join(L.eval("GameTooltip.lines").values()))
check("tooltip for an unseen suffix: every variant's price, marked", "Goblin's haul (any suffix)" in plain and "Snatch at (any suffix)" in plain, plain)

# ---------------------------------------------------------------- 6. selling
rows = lua(L, "local out = {}; for _, r in ipairs(NS.sell.bagItems()) do table.insert(out, r.id .. 'x' .. r.count) end; return table.concat(out, ',')", ns)
check("Sell lists bag items once each, counts added, bound items left out", sorted(rows.split(",")) == ["14047x27", "15000x1", "9999x1"], rows)
lua(L, "NS.ui.open('sell')", ns)
r = lua(L, "for _, r in ipairs(NS.sell.rows) do if r.id == 15000 then return r.key, NS.ui.nameOf(r.key), r.v end end", ns)
check("Sell: the Cinch of the Monkey is its own row with its own price", r[0] == "15000:1019" and "of the Monkey" in r[1] and r[2] in (50000, 51000), r)
sel = lua(L, "for _, r in ipairs(NS.sell.rows) do if r.id == 14047 then NS.sell.select(r) end end; local s = NS.sell; return s.sel.id, s.sel.live, s.priceBox:GetText(), s.qtyBox:GetText()", ns)
check("picking Runecloth checks it live: lowest other 97s (yours left out), posts 1 copper under at 96s 99c, all 27",
      sel == (14047, 9700, "96s 99c", "27"), sel)
dep = lua(L, "return NS.sell.depText:GetText()", ns)
check("deposit and what you get after the cut, before posting", "deposit" in dep and "after the cut" in dep, dep)
lua(L, "NS.sell.postBtn.scripts.OnClick(NS.sell.postBtn)", ns)
post = lua(L, "local p = __posts[1]; return p and (p[1] .. ':' .. p[2] .. ':' .. p[3] .. ':' .. p[4] .. ':' .. p[5])", ns)
check("Post posts all 27 Runecloth at 96s 99c for 24 h as a commodity", post == "commodity:14047:2:27:9699", post)
led = lua(L, "local r = NS.realm().ledger[#NS.realm().ledger]; return r.kind, r.id, r.q, r.total, r.fee", ns)
check("the post is in the Ledger with its deposit", led == ("posted", 14047, 27, 261873, 810), led)
msg = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", chat(L)[-400:])
check("(2.8.0) the post in chat: fees (deposit and 5% cut) and what it makes if it sells", "posted 27 Runecloth at 96s 99c each" in msg and "deposit 8s 10c" in msg and "cut 1g 30s 94c" in msg and "you make 24g 87s 79c" in msg, msg)
price, why = lua(L, "local p, w = NS.sell.suggest(9999, 240000); return p, w", ns)
check("an item with no Goblin value posts 1 copper under the live lowest", price == 239999, (price, why))
price, why = lua(L, "local p, w = NS.sell.suggest(14047, 5000); return p, w", ns)
check("(2.0.2) lowest under the floor (80% of 1g): posts at the floor, 80s", price == 8000 and "at your floor" in why, (price, why))
price, why = lua(L, "local p, w = NS.sell.suggest(14047, false); return p, w", ns)
check("nobody else selling: at value", price == 10000, (price, why))
lua(L, "NS.cfg().undercut = 'pct5'", ns)
price = lua(L, "return (NS.sell.suggest(14047, 9700))", ns)
check("undercut 5%", price == 9215, price)
lua(L, "NS.cfg().undercut = 'silver'; NS.cfg().roundSilver = true", ns)
price = lua(L, "return (NS.sell.suggest(14047, 9750))", ns)
check("undercut 1 silver, in whole silver (both still settings)", price == 9600, price)
lua(L, "NS.cfg().undercut = 'copper'; NS.cfg().roundSilver = false", ns)
price, why = lua(L, "local p, w = NS.sell.suggest(14047, 1188); return p, w", ns)
check("(2.0.1) a Goblin value 8 times the market is ignored: 1 copper under the market, and it says so", price == 1187 and "far above the market" in why, (price, why))
check("parse money: 12g 34s 5c, 250s, 3.5", [lua(L, "return NS.parseMoney('%s')" % s, ns) for s in ["12g 34s 5c", "250s", "3.5"]] == [123405, 25000, 35000])
check("parse money: nonsense is nil", lua(L, "return NS.parseMoney('lots')", ns) is None)

# ---------------------------------------------------------------- 7. my auctions
lua(L, "NS.ui.open('auctions')", ns)
own = lua(L, "local out = {}; for _, r in ipairs(NS.sell.owned) do table.insert(out, r.auctionID .. (r.undercut and 'U' or '') .. (r.sold and 'S' or '')) end; return table.concat(out, ',')", ns)
check("My auctions: Runecloth at 99s is undercut (97s live), first; Thorium isn't; the Star Ruby sold", own == "501U,502,503S", own)
lua(L, "NS.sell.cancelNext.scripts.OnClick(NS.sell.cancelNext)", ns)
check("Cancel next undercut cancels that one auction", list(L.eval("__cancels").values()) == [501])
check("the cancel is in the Ledger", lua(L, "return NS.realm().ledger[#NS.realm().ledger].kind", ns) == "cancelled")
ok, why = lua(L, "return NS.sell.cancel({auctionID = 503, id = 7910, q = 1})", ns)
check("a sold auction can't be cancelled", not ok and "won't" in why, why)

# ---------------------------------------------------------------- 8. deals page and Find
lua(L, "NS.ui.open('deals')", ns)
check("Deals page lists both deals", lua(L, "return #NS.ui.dealList.data", ns) == 2)
lua(L, "NS.ui.dealKind = 'vendor'; NS.ui.refresh()", ns)
check("Vendor flips filter", lua(L, "return #NS.ui.dealList.data == 1 and NS.ui.dealList.data[1].id == 2589", ns))
# (2.14.0) the iLvl column comes before Qty, so Find is the 9th cell
lua(L, "local b = NS.ui.dealList.rows[1].cells[9]; b.scripts.OnClick(b)", ns)
check("Find searches for it on Browse", lua(L, "return NS.ui.current, NS.browse.text", ns) == ("browse", "Linen Cloth") and L.eval("__lastQuery.searchString") == "Linen Cloth")

# ---------------------------------------------------------------- 9. ledger from the mail
L.execute("__fire('MAIL_INBOX_UPDATE'); __fire('MAIL_INBOX_UPDATE')")
kinds = lua(L, "local out = {}; for _, r in ipairs(NS.realm().ledger) do table.insert(out, r.kind) end; return table.concat(out, ',')", ns)
check("mail: a sale, a buy and an expired auction, once each though the mailbox updates twice; a letter from Gran isn't",
      kinds == "posted,cancelled,sold,bought,expired", kinds)
s = lua(L, "local s = NS.ledger.sum(7); return s.income, s.spent, s.cut, s.expired, s.deposits", ns)
check("7-day sums: 19g after the cut, 5g spent, 1g cut, 1 back unsold, 8s 10c deposit", s == (190000, 50000, 10000, 1, 810), s)
check("your sales per item: 20 Runecloth at 1g", lua(L, "return NS.ledger.itemStats(14047)", ns) == (20, 10000, 0))
L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 14047})")
plain = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", " / ".join(L.eval("GameTooltip.lines").values()))
check("tooltip shows your sales", "Your sales || 20 sold, 1g each" in plain, plain)
lua(L, "NS.ui.open('ledger')", ns)
check("Ledger page, newest first", lua(L, "return NS.ui.ledList.data[1].kind", ns) == "expired")
lua(L, "NS.ui.open('overview')", ns)
inc = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", lua(L, "return NS.ui.ovl.income:GetText()", ns))
check("Overview shows the 7-day sales", inc == "19g", inc)

# ---------------------------------------------------------------- (1.3.0) the database
check("built-in data: over 30,000 items, unpacked on demand", lua(L, "return NS.DATA.count", ns) > 30000)
d = lua(L, "local d = NS.db.get(914); return d.name, d.level, d.q, d.kind", ns)
check("built-in data: Large Ogre Chain Armor, level 30, uncommon armor", d == ("Large Ogre Chain Armor", 30, 2, "A"), d)
check("an item the game hasn't loaded gets its name and vendor price from the data", lua(L, "local n, _, q, v = NS.item(1547); return n, q, v", ns) == ("Shield of the Faith", 2, 2795))
r = lua(L, "local r = NS.db.deRule(914); return r[5][1][1], r[5][2][1], r[5][3][1]", ns)
check("disenchanting a level 30 green: Soul Dust, Greater Astral Essence, Large Glimmering Shard", r == (11083, 11082, 11084), r)
check("a green weapon gives mostly essence, armor mostly dust", lua(L, "local w; for _, r in ipairs(NS.DATA.disenchant) do if r[1] == 2 and r[2] == 'W' and r[3] == 26 then w = r end end; return w[5][2][2] > w[5][1][2]", ns))
check("trade goods don't disenchant", lua(L, "return NS.db.deRule(14047) == nil", ns))
lua(L, "NS.P.add(11083, 4000, 4000, 100, 10, true); NS.P.add(11082, 12000, 12000, 50, 5, true); NS.P.add(11084, 16000, 16000, 30, 3, true)", ns)
dv = lua(L, "return (NS.db.deValue(914))", ns)
check("disenchant value: 75% x 1.5 Soul Dust + 20% x 1.5 Essence + 5% Shard = 89s", dv == 8900, dv)
L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 914})")
plain = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", " / ".join(L.eval("GameTooltip.lines").values()))
check("tooltip: Disenchant line", "Disenchant || 89s" in plain, plain)
lua(L, "NS.realm().lastFull = 0; table.insert(__listings, {914, 1, 3000, 'Dumper'}); NS.scan.full()", ns)
L.execute("__runTimers()")
de = lua(L, "for _, d in ipairs(NS.realm().deals) do if d.id == 914 then return d.kind, d.de, d.profit end end", ns)
check("Deals: armor listed at 30s that disenchants for 89s is a Disenchant deal (84s 55c after the cut, less 30s)", de == ("disenchant", 8900, 5455), (de, lua(L, "return NS.scan.busy, NS.realm().lastFull, #NS.realm().deals", ns)))
lua(L, "NS.ui.open('database')", ns)
check("Database page with nothing typed: priced items, most valuable first", lua(L, "return #NS.db.rows > 3 and (NS.P.value(NS.db.rows[1]) or 0) >= (NS.P.value(NS.db.rows[2]) or 0)", ns))
lua(L, "NS.db.box:SetText('ogre chain'); NS.db.box.scripts.OnTextChanged(NS.db.box)", ns)
check("Database search finds built-in items by part of the name, case ignored", lua(L, "for _, k in ipairs(NS.db.rows) do if k == 914 then return true end end", ns))
lua(L, "NS.db.select(914)", ns)
txt = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", lua(L, "return NS.db.de:GetText()", ns))
check("Database card: disenchant results and worth", "Worth about 89s" in txt and "Soul Dust" in txt, txt)
check("Database card: the 30-day chart has today's price as a dot", lua(L, "local f = NS.db.chart; return f.n == 30 and (f.used.dot or 0) >= 1", ns), lua(L, "return NS.db.chart.n, NS.db.chart.used.dot", ns))
lua(L, "NS.db.box:SetText('zzzz nothing'); NS.db.box.scripts.OnTextChanged(NS.db.box)", ns)
check("Database search with no match is empty", lua(L, "return #NS.db.rows", ns) == 0)
# (2.11.0) the x that clears a search box
check("Database: the x shows while there's text", lua(L, "return NS.db.clearBtn.shown", ns) is True)
lua(L, "NS.db.box:SetFocus(); NS.db.clearBtn.scripts.OnClick(NS.db.clearBtn)", ns)
r = lua(L, "return NS.db.box:GetText(), #NS.db.rows > 3, NS.db.clearBtn.shown, NS.db.box:HasFocus()", ns)
check("Database: the x empties the box, brings back the priced items, hides itself and lets go of the cursor", r == ("", True, False, False), r)
check("Database: the x sits at the right end of the box, and the text stops short of it", lua(L, "local x = NS.db.clearBtn; local p = x.points[1]; local e = NS.db.box.points[2]; return p[1], p[3], p[4], e[1], e[4]", ns) == ("RIGHT", "RIGHT", -4, "BOTTOMRIGHT", -28))
# (2.14.0) item level on the Database, Deals and tooltips
lua(L, "NS.db.box:SetText(''); NS.db.dirty = true; NS.ui.refresh()", ns)
check("Database: Item, iLvl, Goblin's haul and Lowest titles sort", lua(L, "local out = {}; for _, b in ipairs(NS.db.list.heads) do table.insert(out, b.col.sort) end; return table.concat(out, ',')", ns) == "name,ilvl,sell,low")
r = lua(L, "NS.db.sortKey, NS.db.sortDesc = 'ilvl', true; local t = NS.db.sorted({2589, 914, 9999, 14047}); return table.concat(t, ',')", ns)
check("Database: sort by item level, highest first, items without one last in the order they had", r == "9999,914,2589,14047", r)
r = lua(L, "NS.db.sortDesc = false; local t = NS.db.sorted({2589, 9999, 914}); return table.concat(t, ',')", ns)
check("Database: lowest item level first, items without one still last", r == "914,9999,2589", r)
lua(L, "NS.db.sortKey = nil; for _, b in ipairs(NS.db.list.heads) do if b.col.sort == 'ilvl' then b.scripts.OnClick(b) end end", ns)
check("Database: click iLvl: the list sorts by it, highest first, and the title shows it", lua(L, "return NS.db.sortKey, NS.db.sortDesc, NS.db.list.heads[2].hd:GetText()", ns) == ("ilvl", True, "iLvl  v"))
lua(L, "NS.db.sortKey = nil; NS.db.dirty = true; NS.db.select(914)", ns)
check("Database card: gear says its item level", lua(L, "return NS.db.sub:GetText()", ns) == "Item level 30, Armor")
lua(L, "NS.db.select(2589)", ns)
check("Database card: a trade good shows no item level", lua(L, "return NS.db.sub:GetText()", ns) == "Trade goods")
r = lua(L, """NS.ui.open('deals'); NS.ui.dealKind = 'all'
local deals = NS.realm().deals
local keep = {}; for i, d in ipairs(deals) do keep[i] = d end
deals[#deals + 1] = {id = 914, kind = 'disenchant', q = 1, u = 100, de = 9000, profit = 8000}
deals[#deals + 1] = {id = 2589, kind = 'vendor', q = 1, u = 1, vendor = 13, profit = 12}
NS.ui.refresh()
local out = {}; for i, d in ipairs(NS.ui.dealList.data) do out[tostring(d.id)] = NS.ui.dealList.rows[i].cells[3]:GetText() end
for i = #deals, 1, -1 do deals[i] = keep[i] end
NS.ui.refresh()
return out['914'], out['2589'], NS.ui.dealList.cols[3][1]""", ns)
check("Deals: an iLvl column: 30 for Large Ogre Chain Armor, blank for Linen Cloth", r == ("30", "", "iLvl"), r)
L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 914})")
tip1 = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", L.eval("GameTooltip.lines")[1])
check("tooltip: gear's item level first when the game's tooltip has none", tip1 == "Item level || 30", tip1)
L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 914, lines = {{leftText = 'Large Ogre Chain Armor'}, {leftText = 'Item Level 30'}}})")
plain = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", " / ".join(L.eval("GameTooltip.lines").values()))
check("tooltip: no item level line when the game's tooltip already shows it", "Item level" not in plain, plain)
L.execute("ITEM_LEVEL = 'Niveau d\\'objet %d'; GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 914, lines = {{leftText = \"Niveau d'objet 30\"}}}); ITEM_LEVEL = nil")
plain = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", " / ".join(L.eval("GameTooltip.lines").values()))
check("tooltip: the game's line is found in its own words (ITEM_LEVEL)", "Item level" not in plain, plain)
L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 14047})")
plain = " / ".join(L.eval("GameTooltip.lines").values())
check("tooltip: no item level for a trade good", "Item level" not in plain, plain)
lua(L, "NS.cfg().tip.ilvl = false", ns)
L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 914})")
plain = " / ".join(L.eval("GameTooltip.lines").values())
check("tooltip: Settings > Tooltip lines > Item level turns it off", "Item level" not in plain, plain)
lua(L, "NS.cfg().tip.ilvl = true", ns)
lua(L, "NS.db.box:SetText(''); NS.db.box.scripts.OnTextChanged(NS.db.box)", ns)

# ---------------------------------------------------------------- (2.0.0) Browse: search, listings, buying
lua(L, "NS.ui.open('browse'); NS.browse.node = NS.browse.catByName('Trade goods')", ns)
lua(L, "NS.browse.box:SetText('rune'); NS.browse.go.scripts.OnClick(NS.browse.go)", ns)
check("Browse: Search sends the name and the category (Trade goods)", L.eval("__lastQuery.searchString") == "rune" and L.eval("__lastQuery.itemClassFilters[1].classID") == 7)
check("Browse: results listed with lowest and how many are up, cheapest first", lua(L, "local r = NS.browse.list.data[1]; return #NS.browse.list.data, r.key, r.lo, r.q", ns) == (3, 4306, 100, 60))
lua(L, "NS.browse.moreBtn.scripts.OnClick(NS.browse.moreBtn)", ns)
check("Browse: More results adds the next page, then it's done", lua(L, "return #NS.browse.results, NS.browse.full", ns) == (5, True))
# (2.10.0) sorting, qualities, subcategories, suffixes
def heads(): return lua(L, "local out = {}; for _, b in ipairs(NS.browse.list.heads) do table.insert(out, b.col.sort) end; return table.concat(out, ',')", ns)
check("Browse: Item, iLvl, Lowest, Up and Value titles sort", heads() == "name,ilvl,price,qty,pct", heads())
lua(L, "for _, b in ipairs(NS.browse.list.heads) do if b.col.sort == 'qty' then b.scripts.OnClick(b) end end", ns)
check("Browse: click Up sorts by how many are up, most first", lua(L, "local d = NS.browse.list.data; return d[1].key, d[#d].key", ns) == (14047, 9999))
lua(L, "for _, b in ipairs(NS.browse.list.heads) do if b.col.sort == 'qty' then b.scripts.OnClick(b) end end", ns)
check("Browse: click it again: fewest first, and the title shows which way", lua(L, "local d = NS.browse.list.data; return d[1].key", ns) == 9999 and "Up  ^" in lua(L, "for _, b in ipairs(NS.browse.list.heads) do if b.col.sort == 'qty' then return b.hd:GetText() end end", ns))
lua(L, "NS.browse.sortBy('name')", ns)
check("Browse: sort by name", lua(L, "local d = NS.browse.list.data; return d[1].key, d[#d].key", ns) == (14047, 12359))
# (2.14.0) item level: gear only, a column that sorts, and a min/max filter on the results
check("item level: gear from the built-in data, nothing for trade goods or gems",
  lua(L, "return NS.ilvl(914), NS.ilvl(9999), NS.ilvl(2589), NS.ilvl(7910), NS.ilvl(123456)", ns) == (30, 41, None, None, None))
check("item level: a browse result's own level wins; an item the data doesn't know needs one",
  lua(L, "return NS.ilvl(914, {itemID = 914, itemLevel = 33}), NS.ilvl('15000:1019', {itemID = 15000, itemLevel = 57}), NS.ilvl(15000), NS.ilvl(2589, {itemID = 2589, itemLevel = 5})", ns) == (33, 57, None, None))
lua(L, """local B = NS.browse
table.insert(B.results, {key = 914, id = 914, itemKey = {itemID = 914, itemLevel = 0}, lo = 90000, q = 1})
table.insert(B.results, {key = '15000:1019', id = 15000, itemKey = {itemID = 15000, itemSuffix = 1019, itemLevel = 57}, lo = 50000, q = 1})
B.refresh()""", ns)
def keys(): return lua(L, "local out = {}; for _, r in ipairs(NS.browse.list.data) do table.insert(out, tostring(r.key)) end; return table.concat(out, ',')", ns)
def ilvl_cell(key): return lua(L, "for i, r in ipairs(NS.browse.list.data) do if tostring(r.key) == '%s' then NS.browse.list.off = 0; NS.browse.list:Draw(); return NS.browse.list.rows[i].cells[3]:GetText() end end" % key, ns)
check("Browse: the iLvl column shows gear's level and nothing for trade goods", (ilvl_cell("9999"), ilvl_cell("14047")) == ("41", ""), (ilvl_cell("9999"), ilvl_cell("14047")))
lua(L, "for _, b in ipairs(NS.browse.list.heads) do if b.col.sort == 'ilvl' then b.scripts.OnClick(b) end end", ns)
check("Browse: click iLvl sorts highest first, items without a level last", keys().startswith("15000:1019,9999,914,"), keys())
lua(L, "for _, b in ipairs(NS.browse.list.heads) do if b.col.sort == 'ilvl' then b.scripts.OnClick(b) end end", ns)
k = keys().split(",")
check("Browse: click iLvl again: lowest first, items without a level still last", k[:3] == ["914", "9999", "15000:1019"] and "iLvl  ^" in lua(L, "for _, b in ipairs(NS.browse.list.heads) do if b.col.sort == 'ilvl' then return b.hd:GetText() end end", ns), k)
def lvl(lo, hi):
    lua(L, "local b = NS.browse.lvlBoxes; b[1]:SetText(%r); b[1].scripts.OnTextChanged(b[1], true); b[2]:SetText(%r); b[2].scripts.OnTextChanged(b[2], true)" % (lo, hi), ns)
L.execute("__lastQuery = nil")
lvl("35", "")
check("Browse: item level from 35: only gear of 35 and up, and no new search goes out", (sorted(keys().split(",")), L.eval("__lastQuery")) == (["15000:1019", "9999"], None), keys())
lvl("35", "50")
check("Browse: item level 35 to 50: only Black Mageweave Leggings (41)", keys() == "9999", keys())
check("Browse: the min/max hints hide while there's a level typed", lua(L, "local b = NS.browse.lvlBoxes; return b[1].hint.shown, b[2].hint.shown", ns) == (False, False))
lvl("90", "")
check("Browse: no gear that high: the list says the item levels picked match nothing",
  lua(L, "return #NS.browse.list.data, NS.browse.list.empty:GetText()", ns) == (0, "None of these match the qualities and item levels picked."), lua(L, "return NS.browse.list.empty:GetText()", ns))
check("Browse: an item level box takes whole numbers from 1 (else no limit)", lua(L, "local f = NS.browse.lvlOf; return f('42'), f(' 7 '), f('0'), f('abc'), f('')", ns) == (42, 7, None, None, None))
lvl("", "")
check("Browse: empty item level boxes: every result again, hints back", (len(keys().split(",")), lua(L, "return NS.browse.lvlOn(), NS.browse.lvlBoxes[1].hint.shown", ns)) == (7, (False, True)), keys())
lua(L, "NS.browse.sortKey, NS.browse.sortDesc = 'price', false", ns)
lua(L, "NS.browse.qualBtns[2].scripts.OnClick(NS.browse.qualBtns[2])", ns)
r = lua(L, "local f = {}; for _, x in ipairs(__lastQuery.filters) do table.insert(f, x) end; table.sort(f); return table.concat(f, ','), #NS.browse.list.data", ns)
check("Browse: Common off asks the game for the other qualities, and hides common items", r == ("5,7,8,9", 0), r)
L.execute("__shift = true")
lua(L, "NS.browse.qualBtns[3].scripts.OnClick(NS.browse.qualBtns[3])", ns)
L.execute("__shift = false")
check("Browse: Shift-click a quality: only it", lua(L, "local f = __lastQuery.filters; return #f, f[1]", ns) == (1, 7))
lua(L, "for _, q in ipairs(NS.browse.QUAL) do NS.browse.quals[q[1]] = true end", ns)
lua(L, """GetItemSubClassInfo = function(c,i) if c == 0 then return ({[1]='Potion',[5]='Food'})[i] end end
NS.browse.buildTree()
function clickCategory(name)
  for _, r in ipairs(NS.browse.visible()) do
    if r.name == name then local b = NS.browse.catList.rows[1]; b.row = r; b.scripts.OnClick(b); return end
  end
  error(name)
end
NS.browse.box:SetText("Journeyman's Backpack")
clickCategory("Consumables")""", ns)
check("Browse clears the backpack search for Consumables", lua(L, "return __lastQuery.searchString, __lastQuery.itemClassFilters[1].classID", ns) == ("",0))
lua(L, "NS.browse.box:SetText('Water'); clickCategory('Food')", ns)
check("Browse keeps words and sparse subclass IDs within Consumables", lua(L, "return __lastQuery.searchString, __lastQuery.itemClassFilters[1].subClassID", ns) == ("Water",5))
lua(L, "GetItemSubClassInfo = nil; NS.browse.buildTree(); NS.browse.node = nil", ns)
vis = lua(L, "local out = {}; for _, r in ipairs(NS.browse.visible()) do table.insert(out, r.name) end; return table.concat(out, '|')", ns)
check("Browse: categories start closed, with subcategories behind a +", vis.startswith("All|Favorites|Weapons|Armor|") and "Cloth" not in vis, vis)
lua(L, "for _, r in ipairs(NS.browse.visible()) do if r.name == 'Trade goods' then NS.browse.catList.rows[1].row = r; NS.browse.catList.rows[1].scripts.OnClick(NS.browse.catList.rows[1]) end end", ns)
lua(L, "for _, r in ipairs(NS.browse.visible()) do if r.name == 'Cloth' and r.depth == 1 then NS.browse.catList.rows[1].row = r; NS.browse.catList.rows[1].scripts.OnClick(NS.browse.catList.rows[1]) end end", ns)
check("Browse: open Trade goods, pick Cloth: searches that subcategory", (L.eval("__lastQuery.itemClassFilters[1].classID"), L.eval("__lastQuery.itemClassFilters[1].subClassID")) == (7, 5))
lua(L, """AuctionCategories = {{name = 'Weapons', filters = {{classID = 2}}, subCategories = {{name = 'One-Handed', filters = {{classID = 2, subClassID = 0}}, subCategories = {}}}},
  {name = 'WoW Token', filters = {}, subCategories = {}}}; NS.browse.buildTree()""", ns)
check("Browse: the game's own categories when it has them (empty ones left out)", lua(L, "return NS.browse.fromGame, #NS.browse.tree, NS.browse.tree[1].subs[1].name", ns) == (True, 1, "One-Handed"))
lua(L, "AuctionCategories = nil; NS.browse.buildTree(); NS.browse.node = nil", ns)
lua(L, "NS.browse.box:SetText('Cinch of the Monkey'); NS.browse.go.scripts.OnClick(NS.browse.go)", ns)
r = lua(L, "local d = NS.browse.list.data; return #d, d[1] and d[1].key, __lastQuery.searchString, NS.browse.box:GetText()", ns)
check("Browse: \"Cinch of the Monkey\" finds nothing as a name, so it searches \"Cinch\" and keeps the Monkey", r == (1, "15000:1019", "Cinch", "Cinch of the Monkey"), r)
nm = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", lua(L, "return NS.browse.list.rows[1].cells[2]:GetText()", ns))
check("Browse: suffix items show their full name", nm == "Bandit Cinch of the Monkey", nm)
L.execute("__suffixTest = true")
lua(L, "NS.browse.box:SetText('of the eagle'); NS.browse.go.scripts.OnClick(NS.browse.go)", ns)
L.execute("__suffixTest = false")
check("Browse: \"of the eagle\" alone: every item with that suffix", lua(L, "local d = NS.browse.list.data; return #d, d[1].key, __lastQuery.searchString", ns) == (1, "15000:1020", ""))
check("Suffix names are learned for every price: the Eagle's name without a link", re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", lua(L, "return NS.ui.nameOf('15000:1020')", ns)) == "Bandit Cinch of the Eagle")
lua(L, "NS.browse.box:SetText('rune'); NS.browse.go.scripts.OnClick(NS.browse.go); NS.browse.box.scripts.OnTextChanged(NS.browse.box, true)", ns)
lua(L, "NS.browse.select(NS.browse.results[1]); NS.browse.node = NS.browse.catByName('Trade goods')", ns)
r = lua(L, "local b = NS.browse; return b.clearBtn.shown, b.hint.shown, #b.list.data > 0, #b.listings > 0", ns)
check("Browse: the x shows while there's text (hint hidden), with results and listings up", r == (True, False, True, True), r)
lua(L, "NS.browse.clearBtn.scripts.OnClick(NS.browse.clearBtn)", ns)
r = lua(L, "local b = NS.browse; return b.box:GetText(), b.text, #b.results, #b.list.data, b.pick, #b.listings, b.clearBtn.shown, b.hint.shown, b.name:GetText()", ns)
check("Browse: the x empties the box, the results and the listings, and hides itself", r == ("", None, 0, 0, None, 0, False, True, "Pick an item"), r)
r = lua(L, "return NS.browse.list.empty:GetText(), NS.browse.node and NS.browse.node.name", ns)
check("Browse: after the x, the results say how to search, and the category stays", r == ("Type a name (or nothing, for everything) and press Search.", "Trade goods"), r)
check("Browse: after the x, More results waits for a search", lua(L, "return NS.browse.moreBtn.why", ns) == "search first")
lua(L, "NS.browse.waiting = true; NS.browse.clearBtn.scripts.OnClick(NS.browse.clearBtn)", ns)
L.execute("__fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')")
check("Browse: results that come back after the x are not shown", lua(L, "return NS.browse.waiting, #NS.browse.results, #NS.browse.list.data", ns) == (False, 0, 0))
lua(L, "NS.browse.node = nil", ns)
lua(L, "NS.browse.box:SetText('rune'); NS.browse.go.scripts.OnClick(NS.browse.go); NS.browse.loadMore()", ns)
lua(L, "NS.browse.select(NS.browse.results[1])", ns)
r = lua(L, "local b = NS.browse; return #b.listings, b.commodity, b.sel.u, b.qtyBox:GetText(), b.qtyBox.shown", ns)
check("Browse: picking Runecloth shows its 3 listings, cheapest not yours picked, 40 to buy", r == (3, True, 9700, "40", True), r)
L.execute("__commodityPrice = nil")
lua(L, "NS.browse.buyBtn.scripts.OnClick(NS.browse.buyBtn)", ns)
r = lua(L, "local s = NS.buy.state; return s.kind, s.step, s.q, NS.browse.buyBtn.t:GetText()", ns)
check("Browse Buy on stackable goods: asks the exact price of 40, then Confirm", r[0:3] == ("commodity", "confirm", 40) and r[3].startswith("Confirm"), r)
lua(L, "NS.browse.buyBtn.scripts.OnClick(NS.browse.buyBtn)", ns)
check("Browse Confirm buys the 40", list(L.eval("__bought").values()) == [14047, 40])
lua(L, "for _, r in ipairs(NS.browse.results) do if r.id == 9999 then NS.browse.select(r) end end", ns)
r = lua(L, "local b = NS.browse; return b.commodity, b.sel and b.sel.auctionID, b.qtyBox.shown", ns)
check("Browse: gear lists single auctions, no quantity box", r == (False, 777, False), r)
lua(L, "NS.browse.buyBtn.scripts.OnClick(NS.browse.buyBtn)", ns)
check("Browse Buy on an auction: straight to Confirm with its buyout", lua(L, "local s = NS.buy.state; return s.step, s.total", ns) == ("confirm", 240000))
lua(L, "NS.browse.buyBtn.scripts.OnClick(NS.browse.buyBtn)", ns)
check("Browse Confirm buys that auction out", list(L.eval("__bid").values()) == [777, 240000])
# (2.6.0) several listings at once
L.execute("__gearRes = {{200000, 801}, {210000, 802}, {215000, 803, true}, {230000, 804}}; __bids = {}")
lua(L, "for _, r in ipairs(NS.browse.results) do if r.id == 9999 then NS.browse.select(r) end end", ns)
L.execute("__shift = true")
lua(L, "local b = NS.browse; b.click(b.listings[4])", ns)
L.execute("__shift = false")
r = lua(L, "local b = NS.browse; local ids = {}; for _, x in ipairs(b.sels) do table.insert(ids, x.auctionID) end; return table.concat(ids, ','), b.buyText:GetText(), b.buyBtn.t:GetText()", ns)
check("Browse Shift-click: every auction from the cheapest to that one, yours left out; Buy 3, total shown", r[0] == "801,802,804" and "3 auctions" in r[1] and "64g" in re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", r[1]) and r[2] == "Buy 3", r)
L.execute("__ctrl = true")
lua(L, "local b = NS.browse; b.click(b.listings[2])", ns)
L.execute("__ctrl = false")
check("Browse Ctrl-click takes one out", lua(L, "local ids = {}; for _, x in ipairs(NS.browse.sels) do table.insert(ids, x.auctionID) end; return table.concat(ids, ',')", ns) == "801,804")
L.execute("__ctrl = true")
lua(L, "local b = NS.browse; b.click(b.listings[2])", ns)
L.execute("__ctrl = false")
lua(L, "NS.browse.buyBtn.scripts.OnClick(NS.browse.buyBtn)", ns)
r = lua(L, "local s = NS.buy.state; return s.step, s.auctionID, NS.browse.buyBtn.t:GetText()", ns)
check("Browse Buy with 3 picked: Confirm 1 of 3, the first auction", r == ("confirm", 801, "Confirm 1 of 3"), r)
lua(L, "NS.browse.buyBtn.scripts.OnClick(NS.browse.buyBtn)", ns)
r = lua(L, "local s = NS.buy.state; return s and s.step, s and s.auctionID, NS.browse.buyBtn.t:GetText()", ns)
check("One click buys one: then Confirm 2 of 3 waits for the next click", list(L.eval("__bids").values()) == [801] and r == ("confirm", 802, "Confirm 2 of 3"), (list(L.eval("__bids").values()), r))
lua(L, "NS.browse.buyBtn.scripts.OnClick(NS.browse.buyBtn); NS.browse.buyBtn.scripts.OnClick(NS.browse.buyBtn)", ns)
check("All 3 bought, one per click, and it's done", list(L.eval("__bids").values()) == [801, 802, 804] and lua(L, "return NS.buy.state == nil", ns))
msg = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", chat(L)[-200:])
check("chat says how many and the total", "bought 3 auctions" in msg and "64g" in msg, msg)
L.execute("__gearRes = {{240000, 777}}")
lua(L, "for _, r in ipairs(NS.browse.results) do if r.id == 14047 then NS.browse.select(r) end end", ns)
L.execute("__shift = true")
lua(L, "local b = NS.browse; local last; for _, x in ipairs(b.listings) do if not x.mine then last = x end end; b.click(last)", ns)
L.execute("__shift = false")
r = lua(L, "local b = NS.browse; local n = 0; for _, x in ipairs(b.listings) do if not x.mine then n = n + x.q end end; return b.qtyBox:GetText(), n, #b.sels", ns)
check("Stackable goods: Shift-click sets How many to every one picked (one purchase)", r[0] == str(r[1]) and r[2] >= 2, r)
# ---------------------------------------------------------------- (2.18.0) bidding on Browse, a starting bid on Sell
def plain(t): return re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", str(t))
L.execute("__gearRes = {{240000, 901, false, 100000, nil, nil}, {false, 902, false, 60000, 55000, 'Player-1-0002'}, {300000, 903, false, 130000, 125000, 'Player-1-0001'}}; __bids = {}")
lua(L, "NS.buy.reset(); for _, r in ipairs(NS.browse.results) do if r.id == 9999 then NS.browse.select(r) end end", ns)
r = lua(L, "local out = {}; for _, l in ipairs(NS.browse.listings) do table.insert(out, l.auctionID .. ':' .. l.u .. ':' .. tostring(l.bidOnly) .. ':' .. tostring(l.myBid)) end; return table.concat(out, ',')", ns)
check("(2.18.0) bids: an auction with only a bid is listed, priced by its next bid; your own high bid is known", r == "902:60000:true:false,901:240000:nil:false,903:300000:nil:true", r)
r = lua(L, "local b = NS.browse; b.lst:Draw(); local out = {}; for i = 1, 3 do table.insert(out, b.lst.rows[i].cells[3]:GetText() or '') end; return table.concat(out, '|')", ns)
check("(2.18.0) bids: the listings say bid only and your bid", "bid only" in plain(r).split("|")[0] and "your bid" in plain(r).split("|")[2], plain(r))
check("(2.22.1) bids: the first pick is the cheapest you can buy out, not the bid-only one", lua(L, "return NS.browse.sel.auctionID", ns) == 901)
lua(L, "local b = NS.browse; for _, l in ipairs(b.listings) do if l.auctionID == 902 then b.sel, b.sels = l, {l} end end; b.refresh()", ns)
r = lua(L, "local b = NS.browse; return b.sel.auctionID, b.bidBox:GetText(), b.bidBox:IsShown(), b.bidBtn:IsShown(), b.cancel:IsShown(), b.buyBtn:IsEnabled(), b.qtyBox:IsShown()", ns)
check("(2.18.0) bids: gear picked: Your bid starts at its least bid (6g), Bid shows where Cancel was, How many is hidden", r[:5] == (902, "6g", True, True, False) and not r[6], r)
r = lua(L, "local b = NS.browse; b.refresh(); return b.deal() == nil, b.buyBtn:IsEnabled(), rawget(b.buyBtn, 'why')", ns)
check("(2.18.0) bids: Buy can't buy out an auction that only takes bids, and says use Bid", r[0] and not r[1] and "use Bid" in str(r[2]), r)
lua(L, "local b = NS.browse; b.bidBox:SetText('5g'); b.bidBox.scripts.OnTextChanged(b.bidBox, true); b.bidBtn.scripts.OnClick(b.bidBtn)", ns)
check("(2.18.0) bids: a bid under the least bid is refused with the least", lua(L, "return NS.buy.state == nil", ns) and "least you can bid is 6g" in plain(chat(L)[-200:]), plain(chat(L)[-200:]))
lua(L, "local b = NS.browse; b.bidBox:SetText('7g 50s'); b.bidBox.scripts.OnTextChanged(b.bidBox, true); b.bidBtn.scripts.OnClick(b.bidBtn)", ns)
r = lua(L, "local s, b = NS.buy.state, NS.browse; return s and s.kind, s and s.step, s and s.total, plain_label or b.buyBtn.t:GetText(), b.cancel:IsShown(), b.bidBtn:IsShown(), #__bids", ns)
check("(2.18.0) bids: Bid shows the bid first: Confirm bid 7g 50s, Cancel back, nothing spent yet", r[:3] == ("bid", "confirm", 75000) and "Confirm bid 7g 50s" in plain(r[3]) and r[4:] == (True, False, 0), r)
lua(L, "NS.browse.buyBtn.scripts.OnClick(NS.browse.buyBtn)", ns)
check("(2.18.0) bids: Confirm places the bid on that auction (PlaceBid), and it's done", list(L.eval("__bid").values()) == [902, 75000] and lua(L, "return NS.buy.state == nil", ns), list(L.eval("__bid").values()))
check("(2.18.0) bids: chat says the bid and that outbid gold comes back by mail", "you bid 7g 50s on Black Mageweave Leggings" in plain(chat(L)[-300:]) or ("you bid 7g 50s" in plain(chat(L)[-300:]) and "mails your gold back" in plain(chat(L)[-300:])), plain(chat(L)[-300:]))
lua(L, "local b = NS.browse; b.click(b.listings[3])", ns)
r = lua(L, "local b = NS.browse; local l = b.bidPick(); return select(2, b.bidOk(l, 140000)), select(2, b.bidOk(b.listings[2], 250000))", ns)
check("(2.18.0) bids: no bid on an auction you're already highest on; a bid at the buyout or more says use Buy", "already the highest" in r[0] and "use Buy" in r[1], r)
L.execute("__money = 50000")
r = lua(L, "return select(2, NS.browse.bidOk(NS.browse.listings[2], 120000))", ns)
L.execute("__money = nil")
check("(2.18.0) bids: more than you have is refused", "that much gold" in r, r)
lua(L, "local b = NS.browse; b.click(b.listings[2])", ns)
r = lua(L, "return NS.browse.buyText:GetText()", ns)
check("(2.18.0) bids: an auction with a buyout shows its next bid under the price", "next bid 10g" in plain(r), plain(r))
lua(L, "for _, r in ipairs(NS.browse.results) do if r.id == 14047 then NS.browse.select(r) end end", ns)
r = lua(L, "local b = NS.browse; return b.bidBox:IsShown(), b.bidBtn:IsShown(), b.cancel:IsShown(), (b.bidPick())", ns)
check("(2.18.0) bids: stackable goods have no Your bid or Bid (bought by quantity)", r == (False, False, True, None), r)
r = lua(L, "local r = NS.selfCheck.run(); for _, c in ipairs(r.checks) do if c.id == 'bids' then return c.status, c.detail end end", ns)
check("(2.18.0) self-check: Bids on gear passes and counts the listings that say their next bid", r[0] == "pass" and "3 say their next bid (minBid), 2 name a bidder" in r[1], r)
L.execute("__gearRes = {{240000, 777}}")
# a starting bid on Sell
lua(L, "NS.ui.open('sell'); for _, r in ipairs(NS.sell.rows) do if r.id == 9999 then NS.sell.select(r) end end", ns)
r = lua(L, "local s = NS.sell; return s.bidBox:IsShown(), s.bidNote:IsShown(), s.bidBox:GetText()", ns)
check("(2.18.0) Sell: gear has an empty Starting bid box", r == (True, False, ""), r)
L.execute("__posts = {}")
lua(L, "local s = NS.sell; s.priceBox:SetText('20g'); s.bidBox:SetText('12g'); s.qtyBox:SetText('1'); s.dep()", ns)
check("(2.18.0) Sell: the line under the boxes says bids open at the starting bid", "bids from 12g" in plain(lua(L, "return NS.sell.depText:GetText()", ns)), plain(lua(L, "return NS.sell.depText:GetText()", ns)))
lua(L, "NS.sell.postBtn.scripts.OnClick(NS.sell.postBtn)", ns)
post = lua(L, "local p = __posts[1]; return p and (p[1] .. ':' .. p[2] .. ':' .. p[4] .. ':' .. tostring(p[5]) .. ':' .. tostring(p[6]))", ns)
check("(2.18.0) Sell: Post sends the starting bid with the buyout (PostItem)", post == "item:9999:1:200000:120000", post)
check("(2.18.0) Sell: the post in chat names the starting bid", "bids from 12g" in plain(chat(L)[-400:]), plain(chat(L)[-400:]))
row = "local r; for _, x in ipairs(NS.sell.bagItems()) do if x.id == %d then r = x end end; "
r = lua(L, row % 9999 + "return select(2, NS.sell.post(r, 1, 100000, 100000))", ns)
check("(2.18.0) Sell: a starting bid at the price or over is refused", "under the price" in str(r), r)
L.execute("__posts = {}")
r = lua(L, row % 9999 + "local ok = NS.sell.post(r, 1, nil, 90000); local p = __posts[1]; return ok, p and p[5], p and p[6]", ns)
check("(2.18.0) Sell: a starting bid with no price posts an auction that only takes bids", r == (True, "none", 90000), r)
r = lua(L, row % 14047 + "return select(2, NS.sell.post(r, 5, 9000, 5000))", ns)
check("(2.18.0) Sell: stackable goods take no starting bid", "no starting bid" in str(r), r)
lua(L, "for _, r in ipairs(NS.sell.rows) do if r.id == 14047 then NS.sell.select(r) end end", ns)
check("(2.18.0) Sell: stackable goods show why there's no Starting bid", lua(L, "local s = NS.sell; return s.bidBox:IsShown(), s.bidNote:IsShown()", ns) == (False, True))
L.execute("__posts = {}")
check("(2.18.0) no errors after bidding", ns.lastError is None, ns.lastError)
# back to Browse with every Runecloth listing picked, as the Refresh tests expect
lua(L, "NS.ui.open('browse'); for _, r in ipairs(NS.browse.results) do if r.id == 14047 then NS.browse.select(r) end end", ns)
L.execute("__shift = true")
lua(L, "local b = NS.browse; local last; for _, x in ipairs(b.listings) do if not x.mine then last = x end end; b.click(last)", ns)
L.execute("__shift = false")
# ---------------------------------------------------------------- (2.12.0) Refresh on Browse: the search and the picked item, live
lua(L, "NS.browse.refresh()", ns)
r = lua(L, "local b = NS.browse; return rawget(b.againBtn, 'why'), rawget(b.recheckBtn, 'why'), b.againBtn.t:GetText(), b.recheckBtn.t:GetText(), b.pages", ns)
check("Refresh: both buttons ready with a search up and Runecloth picked (2 pages loaded)", r == (None, None, "Refresh", "Refresh", 2), r)
before = lua(L, "local b = NS.browse; local u = {}; for _, x in ipairs(b.sels) do table.insert(u, x.u .. 'x' .. x.q) end; return table.concat(u, ','), b.qtyBox:GetText(), #b.results", ns)
L.execute("""__realGBR = C_AuctionHouse.GetBrowseResults
C_AuctionHouse.GetBrowseResults = function() local r = __realGBR(); for _, x in ipairs(r) do if x.itemKey.itemID == 14047 then x.minPrice = 8800; x.totalQuantity = 95 end end; return r end
__realSBQ = C_AuctionHouse.SendBrowseQuery
C_AuctionHouse.SendBrowseQuery = function(q) __lastQuery = q; __browseFull = false end""")
lua(L, "NS.browse.again()", ns)
r = lua(L, "local b = NS.browse; return #b.list.data, b.againBtn.why, b.waiting, (b.again())", ns)
check("Refresh on the results: the old results stay up while the new ones come, and the button waits", r == (5, "searching now", True, False), r)
L.execute("__fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')")
pk = lua(L, "local b = NS.browse; local p = b.pick; local same = false; for _, r in ipairs(b.results) do if r == p then same = true end end; return __lastQuery.searchString, #b.results, b.full, b.pages, p.key, p.lo, p.q, same, b.list.selected == p, b.waiting", ns)
check("Refresh on the results: same words again, both pages back, Runecloth still picked with its new lowest (88s) and count (95)",
      pk == ("rune", 5, True, 2, 14047, 8800, 95, True, True, False), pk)
after = lua(L, "local b = NS.browse; local u = {}; for _, x in ipairs(b.sels) do table.insert(u, x.u .. 'x' .. x.q) end; return table.concat(u, ','), b.qtyBox:GetText(), #b.listings", ns)
check("Refresh on the results leaves the listings, what's picked in them and How many as they were", after[0:2] == before[0:2] and after[2] == 3, (before, after))
L.execute("C_AuctionHouse.GetBrowseResults = __realGBR; C_AuctionHouse.SendBrowseQuery = __realSBQ")
lua(L, "NS.browse.againBtn.scripts.OnEnter(NS.browse.againBtn)", ns)
tip = " ".join(str(x) for x in L.eval("GameTooltip.lines").values())
check("Refresh's tooltip says how old the results are", "These results were read just now." in tip, tip[-200:])
# the picked item's listings: the picks kept where still up, How many as typed
n0 = len(L.eval("__searches"))
lua(L, "NS.browse.qtyBox:SetText('44')", ns)
lua(L, "NS.browse.recheckBtn.scripts.OnClick(NS.browse.recheckBtn)", ns)
r = lua(L, "local b = NS.browse; local u = {}; for _, x in ipairs(b.sels) do table.insert(u, x.u .. 'x' .. x.q) end; return table.concat(u, ','), b.qtyBox:GetText(), b.listAt ~= nil, b.loading", ns)
check("Refresh on Runecloth: looked up again, the same listings picked, How many stays 44", len(L.eval("__searches")) == n0 + 1 and r == (before[0], "44", True, False), r)
L.execute("""__realGCS = C_AuctionHouse.GetCommoditySearchResultInfo
C_AuctionHouse.GetCommoditySearchResultInfo = function(id, i) local r = __realGCS(id, i); if r and r.unitPrice == 9900 then r.unitPrice = 9950 end; return r end""")
lua(L, "NS.browse.recheck()", ns)
r = lua(L, "local b = NS.browse; local u = {}; for _, x in ipairs(b.sels) do table.insert(u, x.u .. 'x' .. x.q) end; return table.concat(u, ','), b.listings[3].u", ns)
check("Refresh on Runecloth: a listing whose price moved is dropped from the picks, the others stay", r == ("9700x40", 9950), r)
L.execute("C_AuctionHouse.GetCommoditySearchResultInfo = __realGCS")
# gear: picked auctions by id; a buy waiting for Confirm starts over
L.execute("__gearRes = {{200000, 801}, {210000, 802}, {230000, 804}}")
lua(L, "for _, r in ipairs(NS.browse.results) do if r.id == 9999 then NS.browse.select(r) end end", ns)
L.execute("__ctrl = true")
lua(L, "local b = NS.browse; b.click(b.listings[3])", ns)
L.execute("__ctrl = false")
lua(L, "NS.browse.buyBtn.scripts.OnClick(NS.browse.buyBtn)", ns)
check("(set-up) two auctions picked and Buy waiting for Confirm", lua(L, "return #NS.browse.sels, NS.buy.state and NS.buy.state.step", ns) == (2, "confirm"))
L.execute("__gearRes = {{205000, 805}, {210000, 802}, {230000, 804}}")
lua(L, "NS.browse.recheckBtn.scripts.OnClick(NS.browse.recheckBtn)", ns)
r = lua(L, "local b = NS.browse; local ids = {}; for _, x in ipairs(b.sels) do table.insert(ids, x.auctionID) end; return table.concat(ids, ','), NS.buy.state == nil, b.buyBtn.t:GetText(), b.listings[1].auctionID", ns)
check("Refresh on gear: the auction someone else bought drops out, the other stays picked, Buy starts over", r == ("804", True, "Buy", 805), r)
# the throttle
L.execute("C_AuctionHouse.IsThrottledMessageSystemReady = function() return false end")
lua(L, "NS.browse.refresh()", ns)
r = lua(L, "local b = NS.browse; local ok, why = b.again(); local ok2 = b.recheck(); return b.againBtn.why, b.recheckBtn.why, ok, ok2", ns)
busy = "the auction house is still answering the last search: a moment"
check("Refresh while the auction house is busy: both buttons grey with the reason, and nothing is sent", r == (busy, busy, False, False), r)
check("Refresh while busy: greyed out for real (not clickable)", lua(L, "return rawget(NS.browse.againBtn, '_en'), rawget(NS.browse.recheckBtn, '_en')", ns) == (False, False))
L.execute("C_AuctionHouse.IsThrottledMessageSystemReady = function() return true end; __fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')")
check("Refresh comes back on its own when the auction house says it's ready", lua(L, "return rawget(NS.browse.againBtn, 'why'), rawget(NS.browse.recheckBtn, 'why')", ns) == (None, None))
lua(L, "NS.browse.select(nil); NS.browse.refresh()", ns)
check("Refresh on listings waits for a pick", lua(L, "return NS.browse.recheckBtn.why, (select(2, NS.browse.recheck()))", ns) == ("pick an item first", "pick an item first"))
L.execute("__gearRes = {{240000, 777}}")
lua(L, "NS.ui.switchBtn.scripts.OnClick(NS.ui.switchBtn)", ns)
r = lua(L, "local p, rel, rp = NS.ui.frame:GetPoint(1); return NS.ui.mode, AuctionHouseFrame:GetScale(), AuctionHouseFrame:GetAlpha(), p, rel == AuctionHouseFrame, rp, NS.ui.switchBtn.t:GetText()", ns)
check("Game window: the game's window comes back, Loot Goblin docks on its right", r == ("beside", 1, 1, "TOPLEFT", True, "TOPRIGHT", "Take over"), r)
lua(L, "NS.ui.switchBtn.scripts.OnClick(NS.ui.switchBtn)", ns)
check("Take over: back to Loot Goblin as the auction house", lua(L, "return NS.ui.mode, AuctionHouseFrame:GetScale()", ns) == ("own", 0.001))
lua(L, "AuctionHouseFrame:SetScale(0.9); AuctionHouseFrame:SetAlpha(1); AuctionHouseFrame.scripts.OnShow(AuctionHouseFrame)", ns)
check("the game re-fitting its window (it shows again) is undone at once", lua(L, "return AuctionHouseFrame:GetScale(), AuctionHouseFrame:GetAlpha()", ns) == (0.001, 0))

# ---------------------------------------------------------------- (2.4.0) shift-click an item into a search
lua(L, "NS.ui.open('browse'); NS.browse.node = nil", ns)
L.execute("ChatEdit_InsertLink(link(4306))")
check("Shift-click on Browse: searches the item's name and opens its listings", L.eval("__lastQuery.searchString") == "Silk Cloth" and lua(L, "return NS.browse.pick and NS.browse.pick.key", ns) == 4306, (L.eval("__lastQuery.searchString"), lua(L, "return NS.browse.pick and NS.browse.pick.key", ns)))
L.execute("__chatOpen = true; ChatEdit_InsertLink(link(14047)); __chatOpen = false")
check("Shift-click with a chat line open links into chat, not the search", L.eval("__chatLinks[1]") is not None and L.eval("__lastQuery.searchString") == "Silk Cloth")
lua(L, "NS.ui.open('database')", ns)
L.execute("ChatEdit_InsertLink(link(914))")
check("Shift-click on the Database: its name in the search, its card shown", lua(L, "return NS.db.sel == 914 and NS.db.box:GetText() == 'Large Ogre Chain Armor' and NS.db.name:GetText():find('Ogre') ~= nil", ns), lua(L, "return NS.db.sel, NS.db.box:GetText()", ns))
lua(L, "NS.ui.open('settings'); NS.charts.box:SetFocus()", ns)
L.execute("ChatEdit_InsertLink(link(15000, 1019))")
check("Shift-click into the Charts box (it has the cursor): charts that suffix variant", lua(L, "return NS.ui.current == 'charts' and NS.charts.key == '15000:1019' and NS.charts.subject == 'item'", ns), lua(L, "return NS.ui.current, NS.charts.key", ns))
lua(L, "NS.ui.open('settings')", ns)
L.execute("ChatEdit_InsertLink(link(4306))")
check("Shift-click on a page without a search does nothing", lua(L, "return NS.ui.current", ns) == "settings")
lua(L, "NS.charts.key = nil; NS.charts.box:SetText(''); NS.db.sel = nil; NS.db.box:SetText(''); NS.db.dirty = true; NS.browse.pick = nil", ns)

# ---------------------------------------------------------------- (2.5.0) right-click a bag item to sell it
lua(L, "NS.ui.open('browse')", ns)
L.execute("C_Container.UseContainerItem(0, 2)")
check("Right-click Runecloth in the bags: Sell opens with it picked and its price being checked", lua(L, "return NS.ui.current == 'sell' and NS.sell.sel and NS.sell.sel.key == 14047", ns), lua(L, "return NS.ui.current, NS.sell.sel and NS.sell.sel.key", ns))
L.execute("C_Container.UseContainerItem(1, 1)")
check("Right-click a suffix item: that variant", lua(L, "return NS.sell.sel and NS.sell.sel.key", ns) == "15000:1019")
L.execute("C_Container.UseContainerItem(0, 4)")
check("Right-click the Hearthstone (bound) leaves Sell as it was", lua(L, "return NS.sell.sel and NS.sell.sel.key", ns) == "15000:1019" and L.eval("__used[2]") == 4)
lua(L, "NS.ui.frame:Hide(); NS.ui.quiet = nil", ns)
lua(L, "NS.ui.open('overview'); NS.ui.frame:Hide()", ns)
L.execute("C_Container.UseContainerItem(0, 2)")
check("With Loot Goblin closed a right-click does nothing of ours", lua(L, "return NS.ui.current", ns) == "overview")

# ---------------------------------------------------------------- (1.4.0) buying from Deals
lua(L, "NS.ui.dealKind = 'all'; NS.ui.open('deals')", ns)
lua(L, "for _, d in ipairs(NS.realm().deals) do if d.id == 14047 then NS.ui.dealList.rows[1].scripts.OnClick({row = d}) end end", ns)
lua(L, "for _, d in ipairs(NS.realm().deals) do if d.id == 14047 then NS.ui.dealPick = d end end; NS.ui.refresh()", ns)
lua(L, "NS.ui.buyBtn.scripts.OnClick(NS.ui.buyBtn)", ns)
st = lua(L, "local s = NS.buy.state; return s.kind, s.step, s.total, NS.ui.buyBtn.t:GetText()", ns)
check("Buy on Runecloth (stackable): asks the game for the exact price of 20, then offers Confirm 6g", st == ("commodity", "confirm", 60000, "Confirm 6g") and list(L.eval("__startedBuy").values()) == [14047, 20], st)
lua(L, "NS.ui.buyBtn.scripts.OnClick(NS.ui.buyBtn)", ns)
check("Confirm buys those 20", list(L.eval("__bought").values()) == [14047, 20])
check("the bought deal leaves the list, and chat says so", lua(L, "for _, d in ipairs(NS.realm().deals) do if d.id == 14047 then return false end end; return NS.buy.state == nil", ns) and "bought 20 Runecloth for 6g" in re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", chat(L)))
L.execute("__commodityPrice = 4000")
lua(L, "local d = {id = 2589, u = 5, q = 20, kind = 'vendor', profit = 160}; table.insert(NS.realm().deals, d); NS.ui.dealPick = d; NS.ui.refresh(); NS.ui.buyBtn.scripts.OnClick(NS.ui.buyBtn)", ns)
txt = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", lua(L, "return NS.ui.buyText:GetText()", ns))
check("a price that went up shows in red before you confirm", "price is up: 40s each now" in txt, txt)
lua(L, "NS.ui.buyCancel.scripts.OnClick(NS.ui.buyCancel)", ns)
check("Cancel drops it and tells the game", lua(L, "return NS.buy.state == nil", ns) and L.eval("__cancelledBuy"))
lua(L, "local d; for _, x in ipairs(NS.realm().deals) do if x.id == 914 then d = x end end; NS.ui.dealPick = d; NS.ui.refresh(); NS.ui.buyBtn.scripts.OnClick(NS.ui.buyBtn)", ns)
st = lua(L, "local s = NS.buy.state; return s and s.kind, s and s.step, s and s.auctionID", ns)
check("Buy on gear: looks up its listings and picks the cheapest auction not yours", st == ("item", "confirm", 777), st)
lua(L, "NS.ui.buyBtn.scripts.OnClick(NS.ui.buyBtn)", ns)
check("Confirm buys that auction out at its buyout", list(L.eval("__bid").values()) == [777, 240000])
L.execute("__fire('AUCTION_HOUSE_CLOSED'); __fire('AUCTION_HOUSE_SHOW')")
check("closing the auction house drops a purchase in progress", lua(L, "return NS.buy.state == nil", ns))

# ---------------------------------------------------------------- (2.1.0) Max; rules are gone
lua(L, "NS.ui.open('sell'); for _, r in ipairs(NS.sell.rows) do if r.id == 14047 then NS.sell.select(r) end end; NS.sell.qtyBox:SetText('1')", ns)
lua(L, "NS.sell.maxBtn.scripts.OnClick(NS.sell.maxBtn)", ns)
check("Max sets How many to every one in your bags (27 Runecloth)", lua(L, "return NS.sell.qtyBox:GetText()", ns) == "27")
check("rules are gone: no rule buttons, saved rules dropped", lua(L, "return NS.sell.ruleFixed == nil and NS.sell.setRule == nil and NS.realm().rules == nil", ns))

# (2.0.0) closing Loot Goblin's window closes the auction house, with the game's window put back first
lua(L, "NS.ui.frame:Hide(); NS.ui.frame.scripts.OnHide(NS.ui.frame)", ns)  # the mock's Hide doesn't run OnHide; the game's does
check("closing the window closes the auction house", L.eval("__hidUIPanel") is not None and lua(L, "return NS.ahOpen", ns) is False)
check("the game's window is put back as it was", lua(L, "return AuctionHouseFrame:GetScale(), AuctionHouseFrame:GetAlpha()", ns) == (1, 1))
lua(L, "NS.cfg().ahMode = 'beside'", ns); L.execute("__fire('AUCTION_HOUSE_SHOW')")
pt = lua(L, "local p, rel, rp = NS.ui.frame:GetPoint(1); return NS.ui.mode .. ' ' .. p .. ' ' .. tostring(rel == AuctionHouseFrame) .. ' ' .. rp", ns)
check("Settings Beside it: opens beside the game's window, as before", pt == "beside TOPLEFT true TOPRIGHT", pt)
L.execute("__fire('AUCTION_HOUSE_CLOSED')"); lua(L, "NS.cfg().ahMode = 'off'", ns); L.execute("__fire('AUCTION_HOUSE_SHOW')")
check("Settings Off: Loot Goblin stays closed", lua(L, "return NS.ui.frame:IsShown()", ns) is False)
L.execute("__fire('AUCTION_HOUSE_CLOSED')"); lua(L, "NS.cfg().ahMode = nil", ns); L.execute("__fire('AUCTION_HOUSE_SHOW')")

# ---------------------------------------------------------------- (2.3.0) charts
lua(L, """
local r = NS.realm().items
local today = NS.day()
-- three trade goods priced on 5 days, rising 10% a day after the first; the index starts at 100
for _, id in ipairs({4306, 2589, 2592}) do
  NS.realm().items[id] = NS.realm().items[id] or {d = {}}
  for i = 0, 4 do NS.realm().items[id].d[today - 4 + i] = {1000 * (1 + 0.1 * i), 900, 10 + i, 2, 1, 1} end
end
""", ns)
check("History is kept 90 days", lua(L, "return NS.P.KEEP", ns) == 90)
m = lua(L, "local m, lo, q, lab = NS.P.series(4306, 7); return m[7], m[3], m[1], q[7], #lab", ns)
check("An item's series: today's price on the right, nil on days with no scan, 7 labels", m == (1400, 1000, None, 14, 7), m)
idx = lua(L, "local i, l = NS.P.index(function(id) local d = NS.db.get(id); return d and d.kind == 'T' end, 7); return i[3], i[7], l[7]", ns)
check("A category's price index starts at 100 and follows its items (+40%)", idx[0] and abs(idx[0] - 100) < 0.01 and abs(idx[1] - 140) < 0.01 and idx[2] >= 42, idx)
lua(L, "NS.charts.show(4306)", ns)
check("Database's Chart button opens the item on Charts", lua(L, "return NS.ui.current == 'charts' and NS.charts.subject == 'item' and NS.charts.key == 4306", ns))
check("Charts: an item draws two lines and listed bars", lua(L, "local f = NS.charts.chart; return (f.used.line or 0) >= 4 and (f.used.bar or 0) == 5 and (f.used.hit or 0) == 14", ns), lua(L, "local f = NS.charts.chart; return f.used.line, f.used.bar, f.used.hit", ns))
s = lua(L, "return NS.charts.sum:GetText()", ns)
check("Charts: the line under the chart says where the price went", s.startswith("Market price") and "+40%" in s and "over 14 days" in s, s)
lua(L, "NS.charts.chart.pool.hit[14].scripts.OnEnter(NS.charts.chart.pool.hit[14])", ns)
check("Charts: resting on a day shows its numbers", lua(L, "return NS.charts.chart.mark.shown", ns))
lua(L, "NS.charts.box:SetText('silk cloth'); NS.charts.box.scripts.OnEnterPressed(NS.charts.box)", ns)
check("Charts: typing a name and Enter picks the item", lua(L, "return NS.charts.key", ns) == 4306)
lua(L, "NS.charts.box.scripts.OnTextChanged(NS.charts.box, true)", ns)
check("Charts: the x shows while the item box has text", lua(L, "return NS.charts.clearBtn.shown", ns) is True)
lua(L, "NS.charts.clearBtn.scripts.OnClick(NS.charts.clearBtn)", ns)
r = lua(L, "return NS.charts.box:GetText(), NS.charts.key, NS.charts.title:GetText(), NS.charts.clearBtn.shown", ns)
check("Charts: the x empties the item box and the chart, ready for another name", r == ("", None, "An item", False), r)
lua(L, "NS.charts.box:SetText('silk cloth'); NS.charts.box.scripts.OnEnterPressed(NS.charts.box)", ns)
lua(L, "NS.charts.subject = 'cat'; NS.charts.cat = 'T'; NS.ui.refresh()", ns)
check("Charts: a category's title and index line", "Trade goods" in lua(L, "return NS.charts.title:GetText()", ns) and "+40%" in lua(L, "return NS.charts.sum:GetText()", ns), lua(L, "return NS.charts.title:GetText(), NS.charts.sum:GetText()", ns))
lua(L, "NS.charts.subject = 'market'; NS.charts.days = 90; NS.ui.refresh()", ns)
check("Charts: the whole market over 90 days", lua(L, "return NS.charts.chart.n == 90 and (NS.charts.chart.used.dot or 0) >= 5", ns))
lua(L, "NS.charts.subject = 'gold'; NS.charts.days = 30; NS.ui.refresh()", ns)
g = lua(L, "local inc, sp = NS.ledger.daily(30); local a, b = 0, 0; for i = 1, 30 do a = a + (inc[i] or 0); b = b + (sp[i] or 0) end; return a, b", ns)
check("Charts: your gold, from the Ledger (sales after the cut, buys)", g[0] >= 0 and g[1] >= 0 and lua(L, "return NS.charts.title:GetText()", ns) == "Your gold", g)
lua(L, "NS.charts.subject = 'item'; NS.charts.days = 14; NS.ui.open('overview')", ns)
check("Overview: Movers rows have a sparkline", lua(L, "local r = NS.ui.movers.rows[1]; return r and r.cells and r.cells[2] and r.cells[2].Set ~= nil", ns))

# ---------------------------------------------------------------- (2.7.0) charts: 24 hours
lua(L, """
local now = NS.now()
local hour = math.floor(now / 3600) * 3600
for k, id in ipairs({4306, 2589, 2592}) do
  NS.P.add(id, 1050, 1000, 14, 1, true, hour + 10)
  NS.P.add(id, 900, 850, 10, 1, true, now - 3 * 3600)   -- an older scan, out of order
  NS.P.add(id, 1000, 950, 12, 1, true, now - 3600)
  NS.P.add(id, 1100, 1000, 15, 1, true, hour + 3599)   -- same hour, later: replaces it
end
""", ns)
r = lua(L, "local m, lo, q, lab = NS.P.series(4306, 1); return m[21], m[22], m[23], m[24], q[24], #lab, lab[24]", ns)
check("24 hours: one point an hour, the latest scan in each hour, current hour last", r[0:6] == (900, None, 1000, 1100, 15, 24) and r[6].endswith(":00"), r)
check("24 hours: one hour's scans make one point", lua(L, "local h = NS.P.item(4306).h; local n = 0; for _, p in ipairs(h) do if math.floor(p[1] / 3600) == math.floor(NS.now() / 3600) then n = n + 1 end end; return n", ns) == 1)
idx = lua(L, "local i = NS.P.index(function(id) local d = NS.db.get(id); return d and d.kind == 'T' end, 1); return i[21], i[24]", ns)
check("24 hours: a category's index by the hour (100, then +22%)", idx[0] and abs(idx[0] - 100) < 0.01 and abs(idx[1] - 1100 / 900 * 100) < 0.5, idx)
lua(L, "NS.charts.subject = 'item'; NS.charts.key = 4306; NS.charts.days = 1; NS.ui.open('charts')", ns)
s24 = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", lua(L, "return NS.charts.sum:GetText()", ns))
check("Charts 24 hours: 24 points and the line says over 24 hours", lua(L, "return NS.charts.chart.n", ns) == 24 and "over 24 hours" in s24, s24)
lua(L, "table.insert(NS.realm().ledger, {t = NS.now() - 2 * 3600, kind = 'sold', id = 4306, name = 'Silk Cloth', q = 1, total = 10000, fee = 500})", ns)
g = lua(L, "local inc = NS.ledger.daily(1); return inc[22]", ns)
check("Your gold, 24 hours: a sale 2 hours ago in its hour, after the cut", g == 9500, g)
lua(L, "local h = NS.P.item(2589).h; table.insert(h, 1, {NS.now() - 30 * 3600, 1, 1, 1}); NS.P.prune()", ns)
check("Points older than 25 hours are pruned", lua(L, "return NS.P.item(2589).h[1][1] >= NS.now() - 25 * 3600", ns))
lua(L, "NS.charts.days = 14; NS.ui.open('overview')", ns)

# ---------------------------------------------------------------- (2.9.0) Your gold, in detail
lua(L, "NS.charts.subject = 'gold'; NS.charts.days = 7; NS.ui.open('charts')", ns)
g = lua(L, "local c = NS.charts; return c.goldChart.shown, c.chart.shown, #c.goldList.data, c.goldItems[1] and c.goldItems[1].name", ns)
check("Your gold: its own chart and an item list under it", g[0] and not g[1] and g[2] >= 2, g)
sm = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", lua(L, "return NS.charts.sum:GetText()", ns))
check("Your gold: the line says sold, bought, net and the best seller", sm.startswith("7 days: sold") and "bought" in sm and "net" in sm and "Best: Runecloth" in sm, sm)
check("Your gold: sales and buys as bars side by side", lua(L, "return (NS.charts.goldChart.used.bar or 0) >= 2 and (NS.charts.goldChart.used.dot or 0) == 0", ns), lua(L, "return NS.charts.goldChart.used.bar, NS.charts.goldChart.used.dot", ns))
ex = lua(L, "local out = {}; for _, l in ipairs(NS.charts.goldChart.opt.extra(7)) do table.insert(out, l[1]) end; return table.concat(out, '; ')", ns)
check("Your gold: resting on today lists what was sold and bought", "Sold 20 Runecloth" in ex and "Bought" in ex, ex)
lua(L, "NS.charts.goldList.rows[1]:GetScript('OnClick')(NS.charts.goldList.rows[1])", ns)
check("Your gold: clicking an item charts its price", lua(L, "return NS.charts.subject == 'item' and NS.charts.key ~= nil", ns))
lua(L, "NS.charts.subject = 'item'; NS.charts.days = 14; NS.ui.open('overview')", ns)

# ---------------------------------------------------------------- (2.8.0) sales in chat
lua(L, "NS.sell.owned = {}", ns)
L.execute("__fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Runecloth.')")
msg = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", chat(L)[-300:])
check("A sale in chat: from your last post of it, what you get after the cut, and the session's total", "sold Runecloth (your 27 at 96s 99c each): up to 24g 87s 79c after the 5% cut" in msg and "This session: 24g 87s 79c" in msg, msg)
L.execute("__fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Mystery Box.')")
check("A sale of something never posted here: says it comes by mail", "sold Mystery Box. What you get comes with the auction house's mail." in chat(L)[-200:])
lua(L, "NS.cfg().chat = false", ns)
n = len(chat(L))
L.execute("__fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Runecloth.')")
check("Settings off: no chat lines for sales", len(chat(L)) == n)
lua(L, "NS.cfg().chat = true", ns)

# ---------------------------------------------------------------- (2.20.0) crafting: cost to craft against Goblin's haul
def crl(code): return lua(L, "local CR = NS.craft\n" + code, ns)
def strip(t): return re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", str(t))
L.execute(r"""
local function lk(id) return "|cffffffff|Hitem:" .. id .. "::::::::60:::::|h[x]|h|r" end
__ts = {{"Cloth", "header"}, {"Bolt of Runecloth", "optimal", 14048, {14047, 4}}, {"Runecloth Bag", "medium", 14046, {14048, 5, 14341, 1}},
  {"Mystery Robe", "easy", 14100, {14048, 2, 99999, 1}}}
GetTradeSkillLine = function() return "Tailoring", 260, 300 end
GetNumTradeSkills = function() return #__ts end
GetTradeSkillInfo = function(i) return __ts[i][1], __ts[i][2] end
GetTradeSkillItemLink = function(i) return __ts[i][3] and lk(__ts[i][3]) end
GetTradeSkillNumMade = function(i) return 1, 1 end
GetTradeSkillNumReagents = function(i) return __ts[i][4] and #__ts[i][4] / 2 or 0 end
GetTradeSkillReagentInfo = function(i, j) return "r", nil, __ts[i][4][j * 2], 0 end
GetTradeSkillReagentItemLink = function(i, j) return lk(__ts[i][4][j * 2 - 1]) end
GetMerchantNumItems = function() return 2 end
GetMerchantItemInfo = function(i) if i == 1 then return "Rune Thread", 1, 2000, 1, -1, true, true, false end if i == 2 then return "Token Thing", 1, 3000, 1, -1, true, true, true end return "Rare Pattern", 1, 50000, 1, 1, true, true, false end
GetMerchantItemID = function(i) return i == 1 and 14341 or 14500 end
""")
crl("local d = NS.day(); for _, k in ipairs({1, 2}) do NS.P.item(14048, true).d[d - k] = {40000, 40000, 100, 10, 1, 1}; NS.P.item(14046, true).d[d - k] = {300000, 300000, 10, 4, 1, 1} end; NS.P.cache[14048], NS.P.cache[14046] = nil, nil; NS.P.saw(14047, 9000, 100)")
L.execute("__fire('TRADE_SKILL_SHOW'); __fire('TRADE_SKILL_UPDATE'); __runTimers(5)")
r = crl("local p = CR.store()['Leon-Forever'].Tailoring; local n = 0; for _ in pairs(p.recipes) do n = n + 1 end; local b = p.recipes['Runecloth Bag']; return n, b.i, b.r[1], b.r[2], b.r[3], b.r[4], b.mk")
check("(2.20.0) crafting: opening a profession window reads its recipes (not the header): what each makes and its reagents", r == (3, 14046, 14048, 5, 14341, 1, 1), r)
L.execute("__fire('MERCHANT_SHOW'); __runTimers(3)")
r = crl("return CR.vbuy()[14341], CR.vbuy()[14500], CR.price(14341)")
check("(2.20.0) crafting: a vendor's prices are saved for goods it always has (not one it has 1 of)", r == (2000, None, 2000, "vendor"), r)
r = crl("local v = NS.P.value(14048); local e = CR.price(14047); local b = CR.store()['Leon-Forever'].Tailoring.recipes; local s = CR.sums(b['Runecloth Bag']); local t = CR.sums(b['Bolt of Runecloth']); return v, e, s.cost, s.haul, s.net, s.profit, t.cost, t.profit")
v, e = r[0], r[1]
check("(2.20.0) crafting: a bag costs 5 bolts at their Goblin's haul plus the thread a vendor sells; profit is its haul after the cut less that",
      r[2] == 5 * v + 2000 and r[4] == int(r[3] * 0.95) and r[5] == r[4] - r[2], r)
check("(2.20.0) crafting: a bolt costs 4 Runecloth at the lowest at your last scan (90s)", e == 9000 and r[6] == 36000 and r[7] == int(v * 0.95) - 36000, r)
crl("CR.vbuy()[14047] = 5000")
check("(2.20.0) crafting: a vendor's price wins when it's less than the auction house's", crl("return CR.price(14047)") == (5000, "vendor"))
crl("CR.vbuy()[14047] = nil")
lua(L, "NS.ui.open('crafting')", ns)
r = crl("local out = {}; for _, x in ipairs(CR.list.data) do table.insert(out, x.rec.n) end; return table.concat(out, ','), CR.chips[1].t:GetText(), CR.chips[1]:IsShown(), CR.chips[2]:IsShown()")
check("(2.20.0) Crafting page: Tailoring's chip; most profit first, the recipe with an unpriced reagent last", r == ("Runecloth Bag,Bolt of Runecloth,Mystery Robe", "Tailoring", True, False), r)
r = crl("CR.list.off = 0; CR.list:Draw(); local row = CR.list.rows[3]; return row.cells[3]:GetText(), row.cells[5]:GetText()")
check("(2.20.0) Crafting page: an unpriced reagent shows +? on the cost and no profit", "+?" in strip(r[0]) and strip(r[1]) == "-", r)
r = crl("return CR.name:GetText(), #CR.rl.data, CR.lines.profit:GetText()")
check("(2.20.0) Crafting page: the most profitable recipe is picked, with its 2 reagents and its profit", r[1] == 2 and "Runecloth Bag" in str(r[0]) and strip(r[2]) != "", r)
lua(L, "NS.craft.sortBy('name')", ns)
check("(2.20.0) Crafting page: sort by name", strip(crl("local o = {}; for _, x in ipairs(CR.list.data) do table.insert(o, x.name) end; return table.concat(o, ',')")).startswith("Bolt of Runecloth,Brightcloth Robe"), crl("local o = {}; for _, x in ipairs(CR.list.data) do table.insert(o, x.name) end; return table.concat(o, ',')"))
lua(L, "NS.craft.sortBy('profit')", ns)
crl("CR.nBox:SetText('3'); CR.listBtn.scripts.OnClick(CR.listBtn)")
r = crl("local it = NS.lists.onCur(14048); local th = NS.lists.onCur(14341); return it and it.n, th and th.n")
check("(2.20.0) Reagents to list: 3 bags' reagents (15 bolts, 3 thread) go on the shopping list", r == (15, 3), r)
crl("CR.store()['Alt-Forever'] = {Alchemy = {at = 1, recipes = {}}}")
crl("CR.refresh()")
r = crl("return CR.chips[1].t:GetText(), CR.chips[2].t:GetText()")
check("(2.20.0) another character's profession says whose it is; yours come first", r == ("Tailoring", "Alchemy (Alt)"), r)
L.execute("IsTradeSkillLinked = function() return true end")
check("(2.20.0) someone else's (linked) window is never read", crl("return CR.scan()") == 0)
L.execute("IsTradeSkillLinked = nil")
lua(L, "NS.ui.show('overview'); SlashCmdList.LOOTGOBLIN('crafting')", ns)
check("(2.20.0) /goblin crafting opens Crafting", lua(L, "return NS.ui.current", ns) == "crafting")
r = lua(L, "local r = NS.selfCheck.run(); for _, c in ipairs(r.checks) do if c.id == 'crafting' then return c.status, c.detail end end", ns)
check("(2.20.0) self-check: Crafting recipes passes and counts what's read", r[0] == "pass" and "3 recipes" in r[1], r)
L.execute("__fire('MERCHANT_CLOSED')")
check("(2.20.0) no errors after crafting", ns.lastError is None, ns.lastError)
# ---------------------------------------------------------------- (2.19.0) undercut watch, Cancel and Repost
def strip(t): return re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", str(t))
lua(L, "NS.ui.open('auctions'); NS.sell.watch()", ns)
L.execute("__runTimers(20)")
r = lua(L, "local l = NS.sell.live; return l[14047] and l[14047].u, l[12359] and l[12359].u", ns)
check("(2.19.0) watch: opening My auctions looks each of your items up live (Runecloth 97s, nobody else selling Thorium)", r == (9700, False), r)
check("(2.19.0) watch: chat says how many are undercut", "undercut watch: 1 of your 2 auctions is undercut" in strip(chat(L)[-600:]), strip(chat(L)[-600:]))
r = lua(L, "local out = {}; for _, x in ipairs(NS.sell.ownRows()) do table.insert(out, (x.repost and 'R' or tostring(x.auctionID)) .. ':' .. tostring(x.at)) end; return table.concat(out, ',')", ns)
check("(2.19.0) the cancelled Runecloth waits first, to repost at 96s 99c; Thorium (nobody else) reposts at its value", r.startswith("R:9699,"), r)
lua(L, "NS.ui.refresh(); NS.sell.ownList.off = 0; NS.sell.ownList:Draw()", ns)
r = lua(L, "local row = NS.sell.ownList.rows[1]; return row.cells[7]:GetText(), row.cells[8].t:GetText(), row.cells[8]:IsEnabled()", ns)
check("(2.19.0) its row says to repost (it's in your bags) and its button is Repost", "to repost" in strip(r[0]) and r[1] == "Repost" and r[2], r)
r = lua(L, "local row = NS.sell.ownList.rows[2]; return row.cells[5]:GetText(), row.cells[8].t:GetText()", ns)
check("(2.19.0) an auction's button stays Cancel; a lowest checked live has no * (scan prices do)", r[1] == "Cancel" and "*" not in strip(r[0]), r)
L.execute("__posts = {}")
lua(L, "NS.sell.repostNext.scripts.OnClick(NS.sell.repostNext)", ns)
post = lua(L, "local p = __posts[1]; return p and (p[1] .. ':' .. p[2] .. ':' .. p[4] .. ':' .. p[5])", ns)
check("(2.19.0) Repost next posts the 20 Runecloth again from your bags, 1 copper under the live lowest", post == "commodity:14047:20:9699", post)
check("(2.19.0) reposted: it no longer waits", lua(L, "return #NS.sell.reposts()", ns) == 0)
lua(L, "table.insert(NS.sell.reposts(), {key = 12359, id = 12359, q = 10, old = 4000, at = NS.now()})", ns)
ok, why = lua(L, "return NS.sell.repost(NS.sell.reposts()[1])", ns)
check("(2.19.0) Repost on something not back in your bags says to pick it up at a mailbox", not ok and "mailbox" in why, why)
lua(L, "NS.ui.refresh(); NS.sell.ownList.off = 0; NS.sell.ownList:Draw()", ns)
r = lua(L, "local row = NS.sell.ownList.rows[1]; return row.cells[7]:GetText(), row.cells[8]:IsEnabled(), NS.sell.repostNext:IsEnabled()", ns)
check("(2.19.0) while it's in the mail: says so, and Repost and Repost next are grey", "in the mail" in strip(r[0]) and r[1:] == (False, False), r)
lua(L, "NS.sell.reposts()[1].at = NS.now() - 3 * 86400", ns)
check("(2.19.0) a cancelled auction not reposted in 2 days is dropped", lua(L, "return #NS.sell.reposts()", ns) == 0)
lua(L, "NS.sell.live[12359] = {u = 3500, at = NS.now()}; NS.sell.readOwned()", ns)
r = lua(L, "for _, x in ipairs(NS.sell.owned) do if x.auctionID == 502 then return x.undercut, x.at end end", ns)
check("(2.19.0) undercut follows the live lowest: Thorium at 40s against 35s now is undercut, and would repost at your floor (40s)", r == (True, 4000), r)
lua(L, "__fire('AUCTION_CANCELED', 999)", ns)
check("(2.19.0) a cancel from somewhere else doesn't add anything to repost", lua(L, "return #NS.sell.reposts()", ns) == 0)
r = lua(L, "local r = NS.selfCheck.run(); for _, c in ipairs(r.checks) do if c.id == 'undercut' then return c.status, c.detail end end", ns)
check("(2.19.0) self-check: Undercut watch passes and says what it checked", r[0] == "pass" and "checked live" in r[1], r)
check("(2.19.0) no errors after the undercut watch", ns.lastError is None, ns.lastError)
# ---------------------------------------------------------------- 10. self-check, closing, themes, media
run = lua(L, "local r = NS.selfCheck.run(); return r.counts.fail, r.counts.pass", ns)
st = lua(L, "for _, c in ipairs(NS.selfCheck.last.checks) do if c.id == 'ilvl' then return c.status end end", ns)
check("self-check: item levels for gear pass", st == "pass", st)
fails = lua(L, "local out = {}; for _, c in ipairs(NS.selfCheck.last.checks) do if c.status ~= 'pass' then table.insert(out, c.id .. ': ' .. tostring(c.detail)) end end; return table.concat(out, '; ')", ns)
check("self-check passes at the auction house", run[0] == 0 and fails == "", fails)
ch = lua(L, "for _, c in ipairs(LootGoblinCheckDB.runs[1].checks) do if c.id == 'charts' then return c.status, c.detail end end", ns)
lk = lua(L, "for _, c in ipairs(LootGoblinCheckDB.runs[1].checks) do if c.id == 'link' then return c.status, c.detail end end", ns)
rc = lua(L, "for _, c in ipairs(LootGoblinCheckDB.runs[1].checks) do if c.id == 'rightclick' then return c.status, c.detail end end", ns)
check("self-check: right-click says what it listens through", rc[0] == "pass" and "UseContainerItem" in rc[1], rc)
check("self-check: shift-click says what it listens through", lk[0] == "pass" and "ChatEdit_InsertLink" in lk[1], lk)
check("self-check: charts says how they're drawn and how far history goes", ch[0] == "pass" and "drawn with lines" in ch[1] and "market index" in ch[1], ch)
L.execute("__fire('AUCTION_HOUSE_CLOSED')")
check("closing the auction house closes the window it opened", lua(L, "return not NS.ui.frame:IsShown() and not NS.ui.docked", ns))
bad = lua(L, '''local out = {}
for _, t in ipairs(NS.THEMES) do NS.kit = nil; NS.cfg().theme = t[1]; local ok, e = pcall(NS.makeKit); if not ok then table.insert(out, t[1] .. ": " .. tostring(e)) end end
NS.kit = nil; NS.cfg().theme = "undermine"; NS.makeKit(); return table.concat(out, "; ")''', ns)
check("every theme builds", bad == "", bad)
check("Undermine is the default theme", lua(L, "return NS.DEFAULTS.theme", ns) == "undermine")
missing = []
for f in L.eval("__texfiles").keys():
    if f.startswith("Interface\\AddOns\\LootGoblin\\"):
        rel = f[len("Interface\\AddOns\\LootGoblin\\"):].replace("\\", "/")
        if not any(os.path.exists(os.path.join(ADDON, rel + ext)) for ext in ("", ".tga", ".blp")):
            missing.append(rel)
check("every picture a texture asks for is in the addon (corner sizes 4, 8, 12 only)", not missing, missing)
pages = [lua(L, "return NS.ui.pages['%s'].name" % k, ns) for k in lua(L, "return NS.ui.order", ns).values()]
areas = list(lua(L, "local o = {}; for _, a in ipairs(NS.GUIDE) do table.insert(o, a[1]) end; return o", ns).values())
check("the feature guide has an area for every sidebar page", all(p in areas for p in pages if p != "Guide"), (pages, areas))
check("no errors in chat at the end", "couldn't" not in chat(L).lower() and ns.lastError is None, ns.lastError)

# (1.1.0) Square edges: the whole window builds with no corner pictures, and outlines are 1px lines
L3, ns3 = boot('{cfg = {edges = "square"}}')
check("Square edges: the window builds", ns3.uiError is None, ns3.uiError)
asked = [f for f in L3.eval("__texfiles").keys() if "\\Media\\" in f]
check("Square edges: no rounded corner pictures asked for", not asked, asked)
check("Square edges: the window's outline is four 1px lines", lua(L3, "return NS.ui.frame.edge.square and #NS.ui.frame.edge.lines", ns3) == 4)
res = lua(L3, """local out = {}
for _, k in ipairs(NS.ui.order) do local ok, e = pcall(NS.ui.open, k); if not ok or NS.ui.pages[k].failed then table.insert(out, k) end end
local r = NS.selfCheck.run(); for _, c in ipairs(r.checks) do if c.id == "look" then table.insert(out, c.status .. ":" .. tostring(c.detail)) end end
return table.concat(out, "; ")""", ns3)
check("Square edges: every page opens, the self-check says square", res.startswith("pass:Undermine, square edges, picture: "), res)
lua(L, "NS.ui.open('settings'); local b = NS.ui.edgeSeg.btns[2]; b.scripts.OnClick(b)", ns)
check("Edges setting: picking Square saves it", lua(L, "return NS.cfg().edges", ns) == "square")
check("the reload button reads Reload to apply after an Edges change", lua(L, "return NS.ui.reloadBtn.t:GetText()", ns) == "Reload to apply")
lua(L, "local b = NS.ui.edgeSeg.btns[1]; b.scripts.OnClick(b)", ns)
check("back to Rounded: the button reads Reload UI again", lua(L, "return NS.ui.reloadBtn.t:GetText()", ns) == "Reload UI")
check("Rounded is the default", lua(L, "return NS.DEFAULTS.edges", ns) == "round")

# (1.5.1) an empty realm name: the auction house is still named, and prices saved under "-Alliance" move to it
L4, ns4 = boot('{realms = {["-Alliance"] = {items = {[2589] = {d = {[%d] = {100, 90, 20, 2, 1, 1}}}}, deals = {}, ledger = {{t = 1, kind = "sold", q = 1, total = 5, fee = 0}}}}}' % (DAY - 1))
L4.execute("GetRealmName = function() return '' end; GetNormalizedRealmName = function() return 'Doomhowl' end")
k = lua(L4, "return NS.realmKey()", ns4)
check("empty realm name: the auction house gets the normalized name", k == "Doomhowl-Alliance", k)
check("prices and ledger saved under -Alliance move to Doomhowl-Alliance", lua(L4, "local r = NS.realm(); return r.items[2589] ~= nil and #r.ledger == 1 and LootGoblinDB.realms['-Alliance'] == nil", ns4))
L4.execute("GetNormalizedRealmName = nil; UnitFullName = nil")
check("no realm name anywhere: Forever", lua(L4, "return NS.realmKey()", ns4) == "Forever-Alliance")

# (2.13.1) saved vendor flips are checked against the game's own vendor price: Glowing Scorpid Blood goes, Linen stays
L10, ns10 = boot("""{marketLowest = true, realms = {["Forever-Alliance"] = {items = {
  [19933] = {d = {[%d] = {1653, 1653, 1083, 4, 1, 1}}}}, deals = {
  {id = 19933, u = 1653, q = 290, kind = "vendor", vendor = 2080, profit = 123830},
  {id = 2589, u = 5, q = 20, kind = "vendor", vendor = 13, profit = 160}}}}}""" % DAY)
lua(L10, "NS.ui.toggle(true); NS.ui.open('deals'); NS.ui.dealKind = 'vendor'; NS.ui.refresh()", ns10)
r = lua(L10, "local out = {}; for _, d in ipairs(NS.realm().deals) do table.insert(out, d.id) end; return table.concat(out, ','), #NS.ui.dealList.data", ns10)
check("(2.16.0) before the game answers, the unconfirmed Glowing Scorpid Blood flip is saved but hidden", r == ("19933,2589", 1), r)
# (2.16.0) the loader asks the game in the background; its answer arrives a moment later
L10.execute("__runTimers()")
lua(L10, "NS.ui.refresh()", ns10)
r = lua(L10, "local out = {}; for _, d in ipairs(NS.realm().deals) do table.insert(out, d.id) end; return table.concat(out, ','), #NS.ui.dealList.data, NS.realm().vflip", ns10)
check("saved Glowing Scorpid Blood flips (sold at 16s 53c, vendors for 11s 80c) are dropped; the Linen flip stays", r[0] == "2589" and r[1] == 1, r)
L10.execute("__uncached[19933] = true; __noLoad = true")
lua(L10, "LootGoblinDB.vendor[19933] = nil; table.insert(NS.realm().deals, {id = 19933, u = 1000, q = 10, kind = 'vendor', vendor = 2080, profit = 10800}); NS.ui.refresh()", ns10)
check("(2.13.1) a saved flip the game hasn't loaded stays saved but isn't listed", lua(L10, "return #NS.realm().deals, #NS.ui.dealList.data", ns10) == (2, 1))
L10.execute("__noLoad = false; __uncached[19933] = nil; __fire('GET_ITEM_INFO_RECEIVED', 19933); __runTimers()")
r = lua(L10, "local d = NS.realm().deals[2]; return #NS.ui.dealList.data, d.vendor, d.profit", ns10)
check("(2.13.1) when the game's item info arrives it's listed at the game's 11s 80c", r == (2, 1180, 1800), r)

# (2.0.1) players on the old defaults (1 silver, whole silver) move to 1 copper, exact prices, once; a choice stays
L5, ns5 = boot('{cfg = {undercut = "silver", roundSilver = true}}')
check("old defaults move to 1 copper and exact prices", lua(L5, "return NS.cfg().undercut, NS.cfg().roundSilver", ns5) == ("copper", False))
L6, ns6 = boot('{cfg = {undercut = "pct5", roundSilver = false}}')
check("a setting changed by hand stays", lua(L6, "return NS.cfg().undercut", ns6) == "pct5")
lua(L6, "NS.cfg().undercut = 'silver'; NS.cfg().roundSilver = true; NS.DB()", ns6)
check("moved only once: choosing 1 silver later sticks", lua(L6, "return NS.cfg().undercut, NS.cfg().roundSilver", ns6) == ("silver", True))

# (2.0.2) one day of data: the Goblin value is that day's price; saved prices move to the lowest once; yours don't count
L7, ns7 = boot('{realms = {["Forever-Alliance"] = {items = {[8000] = {d = {[%d] = {1453, 1292, 20, 3, 1, 1}}}}}}}' % DAY)
check("prices saved before 2.0.2 become each day's lowest: one day, so the Goblin value is that price", lua(L7, "return (NS.P.value(8000))", ns7) == 1292)
lua(L7, "NS.P.item(8000).d[NS.day()][1] = 1500; NS.P.cache = {}; NS.P.migrateLowest()", ns7)
check("the move happens once", lua(L7, "return (NS.P.value(8000))", ns7) == 1500)
check("your own auctions don't set the market unless they're all there is", lua(L7, "return NS.P.market({{900, 5, true}, {1292, 4}, {1300, 9}}), NS.P.market({{900, 5, true}})", ns7) == (1292, 900))

# (2.0.3) Ledger: icons from the built-in data; a mail is counted once even when the buyer's name comes late; two real
# identical sales count twice; doubles already saved are removed once
L8, ns8 = boot("""{marketLowest = true, realms = {["Forever-Alliance"] = {items = {}, ledger = {
  {t = 1797000000 - 3600, kind = "sold", name = "Sungrass", q = 1, total = 955, fee = 47},
  {t = 1797000000 - 3590, kind = "sold", name = "Sungrass", q = 1, total = 955, fee = 47},
  {t = 1797000000 - 7200, kind = "posted", name = "Sungrass", q = 1, total = 955, fee = 10}}}}}""")
r = lua(L8, "local l = NS.realm().ledger; return #l, l[1].id", ns8)
check("saved doubles removed once at login, and the item found by name (Sungrass)", r == (2, 8838), r)
L8.execute("""__mail = {
  {"Auction House", "Auction successful: Sungrass", 1, 29.9583, {"seller", "Sungrass", "Buyer", 955, 955, 0, 47, 0, 0, 0, 1}},
  {"Auction House", "Auction successful: Black Lotus", 1, 29.99, {"seller", "Black Lotus", nil, 50000, 50000, 0, 2500, 0, 0, 0, 1}},
  {"Auction House", "Auction successful: Black Lotus", 1, 29.99, {"seller", "Black Lotus", nil, 50000, 50000, 0, 2500, 0, 0, 0, 1}}}""")
L8.execute("__fire('MAIL_INBOX_UPDATE')")
L8.execute("__mail[2][5][3] = 'Kal'; __mail[3][5][3] = 'Mira'; __fire('MAIL_INBOX_UPDATE')")
r = lua(L8, "local n, ids = 0, {}; for _, x in ipairs(NS.realm().ledger) do if x.kind == 'sold' then n = n + 1; ids[#ids + 1] = tostring(x.id) end end; return n, table.concat(ids, ',')", ns8)
check("the Sungrass sale already counted isn't again; two Black Lotus sales count twice, once each though the buyers' names came late", r[0] == 3 and r[1].count("13468") == 2, r)

# (2.2.0) glass: the theme's picture behind the window, see-through cards by strength; theme and picture dropdowns
L9, ns9 = boot("nil")
r = lua(L9, "local SK = NS.skin; return SK.pic and SK.pic.key, SK.art.shown, SK.level(), SK.cardA", ns9)
check("Undermine's picture is behind the window, Medium strength, cards let 10% through", r == ("undermine", True, 2, 0.9), r)
lua(L9, "NS.ui.open('settings'); local b = NS.ui.artSeg.btns[1]; b.scripts.OnClick(b)", ns9)
r = lua(L9, "local SK = NS.skin; return SK.art.shown, SK.cardA, NS.cfg().artLevel", ns9)
check("Game art Off: plain slate at once, solid cards", r == (False, 1, 0), r)
lua(L9, "local b = NS.ui.artSeg.btns[4]; b.scripts.OnClick(b)", ns9)
check("Game art Strong: the picture back at once, cards let 20% through", lua(L9, "return NS.skin.art.shown, NS.skin.cardA", ns9) == (True, 0.8))
lua(L9, "NS.ui.themeDrop.scripts.OnClick(NS.ui.themeDrop)", ns9)
r = lua(L9, "local M = NS.skin.menu; local n = 0; for _, b in ipairs(M.rows) do if b.shown then n = n + 1 end end; return M.shown, n, M.heads[1]:GetText(), M.heads[2]:GetText()", ns9)
check("Theme dropdown: every theme, Classes and Places side by side", r == (True, 20, "CLASSES", "PLACES"), r)
lua(L9, "for _, b in ipairs(NS.skin.menu.rows) do if b.row.key == 'scarlet' then b.scripts.OnClick(b) end end", ns9)
check("picking a theme saves it and asks for a reload", lua(L9, "return NS.cfg().theme, NS.ui.reloadBtn.t:GetText(), NS.ui.themeDrop.key", ns9) == ("scarlet", "Reload to apply", "scarlet"))
lua(L9, "NS.cfg().theme = 'undermine'; NS.ui.themeName(); NS.ui.picDrop.scripts.OnClick(NS.ui.picDrop)", ns9)
lua(L9, "for _, b in ipairs(NS.skin.menu.rows) do if b.shown and b.row.pic and b.row.pic.key == 'casino' then b.scripts.OnClick(b) end end", ns9)
check("picking a picture puts it behind the window at once", lua(L9, "return NS.skin.pic.key, NS.cfg().artPick.undermine", ns9) == ("casino", "casino"))

# (2.2.1) the Guide: topics on the left, Getting started first; one topic's features on the right, full text
lua(L9, "NS.ui.open('guide')", ns9)
r = lua(L9, "return NS.ui.guideList.data[1][1], NS.ui.guideTitle:GetText(), NS.ui.guideRows[1][1]:GetText()", ns9)
check("Guide opens on Getting started, step 1 first", r == ("Getting started", "Getting started", "1. Open the auction house"), r)
lua(L9, "for _, r in ipairs(NS.ui.guideList.rows) do local w = rawget(r, 'row'); if type(w) == 'table' and w[1] == 'Sell' then r.scripts.OnClick(r) end end", ns9)
r = lua(L9, "return NS.ui.guideTitle:GetText(), NS.ui.guideRows[4][1]:GetText()", ns9)
check("picking a topic shows its features", r == ("Sell", "Max"), r)

# (2.13.0) Snatch at and Goblin's haul. Linen: 5 days of one listing each (weights 1, 0.8, 0.64, 0.51, 0.41), the oldest 50 times
# the usual (a bad scan, set aside): asking price 1s
LS, nss = boot('{marketLowest = true, realms = {["Forever-Alliance"] = {items = {[2589] = {d = {[%d] = {100, 100, 5, 1, 1, 1}, [%d] = {120, 120, 5, 1, 1, 1}, [%d] = {80, 80, 5, 1, 1, 1}, [%d] = {90, 90, 5, 1, 1, 1}, [%d] = {5000, 5000, 5, 1, 1, 1}}}}}}}' % (DAY, DAY - 1, DAY - 2, DAY - 3, DAY - 4))
r = lua(LS, "local v, d = NS.P.value(2589); return NS.P.buy(2589), v, d", nss)
check("Goblin's haul the middle (1s), resting on 4 days: the 50s day is set aside; Snatch at is 70% of it (70c)", r == (70, 100, 4), r)
r = LS.eval("LootGoblin.API.v1.GetBuyPrice('t', 2589), LootGoblin.API.v1.GetSellPrice('t', 2589), LootGoblin.API.v1.GetPrice('t', 2589)")
check("public API: GetBuyPrice and GetSellPrice are new; GetPrice is Goblin's haul", r == (70, 100, 100), r)
r = LS.eval("(function() local i = LootGoblin.API.v1.GetInfo('t', 2589); return i.buy, i.sell, i.value, i.fromSales end)()")
check("public API: GetInfo has buy and sell, value is still the one price (Goblin's haul)", r == (70, 100, 100, False), r)
r = lua(LS, "return NS.P.weight({100, 100, 5, 4, 1, nil}, 0), NS.P.weight({100, 100, 5, 4, 1, 1}, 1), NS.P.weight({100, 100, 5, 400, 1, 1}, 0)", nss)
check("a day counts more with more listings (up to 5 times), 0.8 a day back, half for a quick scan", r == (1.0, 1.6, 5.0), r)
# sales: two full scans an hour apart. Gone: one of A's 1s, B's 1s 5c stack (nothing cheaper stayed up), C's 3s (A's
# 1s stayed up, so it ran out or was taken back, not sold). Your own listing isn't watched.
lua(LS, """local t = NS.now()
NS.P.sales({[2589] = {list = {{100, 1, false, 'A'}, {100, 1, false, 'A'}, {105, 5, false, 'B'}, {300, 1, false, 'C'}, {90, 2, true, 'Me'}}}}, t - 3600)
__n = NS.P.sales({[2589] = {list = {{100, 1, false, 'A'}, {98, 3, false, 'D'}}}}, t)""", nss)
r = lua(LS, "local s = NS.P.item(2589).s[NS.day()]; local o = {}; for _, x in ipairs(s) do o[#o + 1] = x[1] .. 'x' .. x[2] end; table.sort(o); return __n, table.concat(o, ','), NS.realm().salesSeen", nss)
check("what sold between two full scans: A's 1s and B's stack of 5, not C's dear one, not yours", r == (2, "100x1,105x5", 2), r)
r = lua(LS, "local i = NS.P.info(2589); return i.sell, i.fromSales, i.sales", nss)
check("two sales aren't enough: Goblin's haul stays the asking price", r == (100, False, 2), r)
lua(LS, "NS.ledger.add('sold', 2589, 'Linen Cloth', 4, 480, 24)", nss)
r = lua(LS, "local i = NS.P.info(2589); return i.sell, i.fromSales, i.sales, i.buy", nss)
check("your own sale from the mail is the third: Goblin's haul is now from sales (1s 5c, the stack of 5 counts most); Snatch at follows it", r == (105, True, 3, 73), r)
LS.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = 2589})")
plain = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", " / ".join(LS.eval("GameTooltip.lines").values()))
check("tooltip says Goblin's haul comes from 3 sales", "Snatch at || 73c" in plain and "from 3 sales" in plain, plain)
r = lua(LS, "return NS.P.sales({[2589] = {list = {{98, 3, false, 'D'}}}}, NS.now() + 5 * 3600), NS.P.sales({}, NS.now() + 5 * 3600 + 60)", nss)
check("no sales counted from scans over 4 hours apart, or from a scan that read under half as many listings", r == (0, 0), r)
lua(LS, "NS.P.add(3000, 500, 500, 10, 2, true); NS.P.item(4000, true).d[NS.day() - 5] = {700, 700, 10, 5, 1, 1}; NS.P.cache = {}", nss)
r = lua(LS, "local a, b = NS.P.info(3000), NS.P.info(4000); return a.rough, a.stale, b.rough, b.stale", nss)
check("one day of scans and 2 listings is rough; a price 5 days old is stale", r == (True, None, True, 5), r)

# ---------------------------------------------------------------- (2.16.0) vendor prices from the game, saved
def tip_plain(L, key):
    L.execute("GameTooltip.lines = nil; GameTooltip.lgDone = nil; __tipHook(GameTooltip, {id = %s})" % key)
    v = L.eval("GameTooltip.lines")
    return re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", " / ".join(v.values())) if v else ""


LV, nsv = boot("nil")
LV.execute("__runTimers()")
r = lua(LV, "local s = LootGoblinDB.vendor; return s[14047], s[9999], s[15000]", nsv)
check("(2.16.0) after login the items in your bags are saved at the game's vendor price", r == (400, 5000, 900), r)
# never told: the built-in data, marked, and the item goes to the loader
LV.execute("__noLoad = true; __uncached[19933] = true")
r = lua(LV, "local v, f = NS.vendor(19933); return v, f, NS.VQ.want[19933] == true", nsv)
check("(2.16.0) a price the game hasn't given yet: the built-in data's, marked as such, and queued", r == (2080, "data", True), r)
check("(2.16.0) the tooltip marks a built-in vendor price", "Vendor || 20s 80c  built-in" in tip_plain(LV, 19933), tip_plain(LV, 19933))
r = LV.eval("LootGoblin.API.v1.GetVendorPrice('t', 19933)")
check("(2.16.0) public API GetVendorPrice says where the price came from", r == (2080, "data"), r)
check("(2.16.0) GetVendorPrice: nil for an item nobody knows", LV.eval("LootGoblin.API.v1.GetVendorPrice('t', 123456)") is None)
# the loader: a few at a time, a cap on unanswered asks, resting during a full scan
LV.execute("__t = 1000; GetTime = function() return __t end; __loads = 0; __timers = {}")
lua(LV, "NS.VQ.ticking = nil; for i = 1, 60 do NS.wantVendor(200000 + i) end", nsv)
lua(LV, "NS.vendorTick()", nsv)
r = lua(LV, "local q, w = NS.vendorPending(); return __loads, w, q", nsv)
check("(2.16.0) the loader asks the game for 8 items a tick, not all at once", r[0] == 8 and r[1] == 8 and r[2] >= 52, r)
lua(LV, "for i = 1, 10 do NS.vendorTick() end", nsv)
r = lua(LV, "local q, w = NS.vendorPending(); return __loads, w", nsv)
check("(2.16.0) at most 40 wait for an answer at once", r == (40, 40), r)
lua(LV, "NS.scan.busy = 'full'; __t = 1020; NS.vendorTick()", nsv)
r = lua(LV, "local q, w = NS.vendorPending(); return __loads, w", nsv)
check("(2.16.0) the loader rests while a full scan reads the auction house (timed-out items go back in the queue)", r == (40, 0), r)
lua(LV, "NS.scan.busy = nil; NS.vendorTick()", nsv)
check("(2.16.0) and goes on once the scan is done, retrying the unanswered", lua(LV, "return __loads", nsv) == 48)
lua(LV, "for k = 1, 30 do __t = __t + 20; for i = 1, 20 do NS.vendorTick() end end", nsv)
r = lua(LV, "local q, w = NS.vendorPending(); return q, w, NS.VQ.gaveUp, NS.VQ.tries[200001]", nsv)
check("(2.16.0) an item the game never answers for is asked 3 times, then left alone", r[0] == 0 and r[1] == 0 and r[2] >= 60 and r[3] == 3, r)
lua(LV, "NS.wantVendor(200001)", nsv)
check("(2.16.0) and isn't queued again this session", lua(LV, "return NS.VQ.want[200001] == nil", nsv))
# answers: the game's event saves the price, whoever asked; 'no such item' stops asking
LV.execute("__noLoad = false; __uncached[19933] = nil; __fire('GET_ITEM_INFO_RECEIVED', 19933, true)")
r = lua(LV, "return LootGoblinDB.vendor[19933], NS.VQ.want[19933]", nsv)
check("(2.16.0) every vendor price the game reports is saved (11s 80c), and leaves the queue", r == (1180, None), r)
lua(LV, "NS.wantVendor(1547); NS.VQ.ticking = nil; NS.vendorTick()", nsv)
LV.execute("__runTimers()")
r = lua(LV, "return LootGoblinDB.vendor[1547], NS.VQ.tries[1547], NS.VQ.nwait", nsv)
check("(2.16.0) an item the game says doesn't exist is never asked again; the built-in data stays its price", r == (None, 3, 0), r)
# the game's price changed: the saved one follows
LV.execute("__items[2589][3] = 15")
r = lua(LV, "local v, f = NS.vendor(2589); return v, f, LootGoblinDB.vendor[2589]", nsv)
check("(2.16.0) when the game's price differs from the saved one, the saved one follows", r == (15, "game", 15), r)
LV.execute("__items[2589][3] = 13")
r = lua(LV, "local r = NS.selfCheck.run(); for _, c in ipairs(r.checks) do if c.id == 'vendor' then return c.status, c.detail end end", nsv)
check("(2.16.0) self-check: Vendor prices from the game passes and says how many the built-in data has wrong",
      r[0] == "pass" and "the built-in data has wrong, e.g. " in r[1] and "never answered" in r[1], r)

# a reload: the saved price is the game's, even with the item not loaded
LR, nsr = boot('{vendor = {[19933] = 1180}, realms = {["Forever-Alliance"] = {items = {[7910] = {d = {[%d] = {9000, 9000, 3, 1, 1, 1}}}}, deals = {{id = 19933, u = 1000, q = 10, kind = "vendor", vendor = 2080, profit = 10800}}}}}' % DAY)
LR.execute("__noLoad = true; __uncached[19933] = true")
r = lua(LR, "return select(4, NS.item(19933)), select(6, NS.item(19933))", nsr)
check("(2.16.0) after a reload the saved 11s 80c is used though the game hasn't loaded the item", r == (1180, "game"), r)
plain = tip_plain(LR, 19933)
check("(2.16.0) the tooltip shows the saved game price, unmarked", "Vendor || 11s 80c" in plain and "built-in" not in plain, plain)
r = lua(LR, "local d = NS.realm().deals[1]; return NS.scan.confirmVendor(d), d.vendor, d.profit", nsr)
check("(2.16.0) a saved flip is confirmed at once from the saved price, with no wait for the game", r == (True, 1180, 1800), r)
r = lua(LR, "local p, why, parts = NS.sell.suggest(19933, false); return parts.vendor, parts.vendorFrom", nsr)
check("(2.16.0) the Sell page's floor uses the saved game price", r == (1180, "game"), r)
LR.execute("__noLoad = false; __loads = 0; __runTimers()")
check("(2.16.0) a few seconds after login, items priced on this auction house without a saved price are asked for",
      lua(LR, "return LootGoblinDB.vendor[7910], __loads > 0", nsr) == (1000, True))
LR.execute("__loads = 0; __runTimers()")
check("(2.16.0) items already saved aren't asked for again", lua(LR, "return __loads", nsr) == 0)

# ---------------------------------------------------------------- (2.17.0) favorites and shopping lists
LF, nsf = boot()
LF.execute("__fire('AUCTION_HOUSE_SHOW')")
def lf(code): return lua(LF, code, nsf)
def fchat(): return " | ".join(str(m) for m in LF.eval("__msgs").values())
lf("NS.browse.search('')")
lf("for _, r in ipairs(NS.browse.results) do if r.key == 14047 then NS.browse.select(r) end end")
r = lf("return NS.browse.pick.key, NS.browse.favBtn.on")
check("(2.17.0) Browse: an item picked, its Favorite button is off", r == (14047, False), r)
lf("NS.browse.favBtn.scripts.OnClick(NS.browse.favBtn); NS.ui.refresh()")
r = lf("return LootGoblinDB.favs[14047] ~= nil, NS.browse.favBtn.on, LootGoblin.API.v1.IsFavorite('test', 14047), LootGoblin.API.v1.IsFavorite('test', 12359)")
check("(2.17.0) Favorite makes it a favorite (saved account-wide), the button shows it, and IsFavorite says so", r == (True, True, True, False), r)
lf("SlashCmdList.LOOTGOBLIN('fav ' .. __mklink(12359))")
check("(2.17.0) /goblin fav with a shift-clicked item makes it a favorite", lf("return LootGoblinDB.favs[12359] ~= nil") and "Thorium Bar is a favorite now" in fchat(), fchat()[-200:])
lf("__lastQuery = nil; for _, r in ipairs(NS.browse.visible()) do if r.name == 'Favorites' then NS.browse.catList.rows[1].row = r; NS.browse.catList.rows[1].scripts.OnClick(NS.browse.catList.rows[1]) end end")
r = lf("local o = {}; for _, x in ipairs(NS.browse.list.data) do table.insert(o, tostring(x.key)) end; return table.concat(o, ','), __lastQuery == nil, NS.browse.hint:GetText()")
check("(2.17.0) Browse > Favorites lists the favorites by name, sends no auction house search, and the box says it searches favorites",
      r == ("12359,14047", True, "Search your favorites..."), r)
r = lf("local d = NS.browse.list.data[1]; NS.browse.list.off = 0; NS.browse.list:Draw(); return d.lo, NS.browse.list.rows[1].cells[4]:GetText() ~= ''")
check("(2.17.0) a favorite's row shows its lowest from the last look (cheapest first)", r == (5000, True), r)
lf("NS.browse.box:SetText('thor'); NS.browse.go.scripts.OnClick(NS.browse.go)")
r = lf("local o = {}; for _, x in ipairs(NS.browse.list.data) do table.insert(o, tostring(x.key)) end; return table.concat(o, ','), __lastQuery == nil")
check("(2.17.0) searching on Favorites searches only your favorites, by name", r == ("12359", True), r)
lf("NS.browse.box:SetText('zzz'); NS.browse.go.scripts.OnClick(NS.browse.go)")
check("(2.17.0) no favorite with that in its name: the list says so", "None of your favorites have" in lf("return NS.browse.list.empty:GetText()"), lf("return NS.browse.list.empty:GetText()"))
lf("NS.browse.box:SetText(''); NS.browse.go.scripts.OnClick(NS.browse.go)")
LF.execute("__searches = {}")
lf("NS.browse.againBtn.scripts.OnClick(NS.browse.againBtn)")
LF.execute("__runTimers()")
r = lf("local o = {}; for _, x in ipairs(__searches) do table.insert(o, x) end; return table.concat(o, ','), NS.lists.Q == nil")
check("(2.17.0) Refresh on Favorites looks up each favorite's listings now, one after another", r == ("12359,14047", True) and "prices checked: 2 of 2 favorites" in fchat(), (r, fchat()[-200:]))
check("(2.17.0) a live look updates a favorite's lowest (Runecloth: 97s from others, not your 95s)", lf("for _, r in ipairs(NS.browse.list.data) do if r.key == 14047 then return r.lo end end") == 9700)
LF.execute("__fire('AUCTION_HOUSE_CLOSED')")
r = lf("return #NS.browse.results, NS.browse.favMode()")
check("(2.17.0) Favorites still lists them with the auction house closed", r == (2, True), r)
LF.execute("__fire('AUCTION_HOUSE_SHOW')")
lf("SlashCmdList.LOOTGOBLIN('fav 12359')")
check("(2.17.0) /goblin fav again takes it off, and Favorites follows", lf("return LootGoblinDB.favs[12359] == nil, #NS.browse.results") == (True, 1))
# leaving Favorites: the next search is the auction house's again
lf("for _, r in ipairs(NS.browse.visible()) do if r.name == 'All' then NS.browse.catList.rows[1].row = r; NS.browse.catList.rows[1].scripts.OnClick(NS.browse.catList.rows[1]) end end")
check("(2.17.0) back on All, Browse searches the auction house again", lf("return NS.browse.favMode(), __lastQuery ~= nil, #NS.browse.results > 1") == (False, True, True))

# shopping lists
lf("NS.ui.open('shopping')")
check("(2.17.0) Shopping lists opens with no list yet", lf("return NS.lists.title:GetText(), NS.lists.cur() == nil") == ("No list yet", True))
lf("NS.lists.itemBox:SetText('Runecloth'); NS.lists.countBox:SetText('10'); NS.lists.addBtn.scripts.OnClick(NS.lists.addBtn)")
r = lf("local l = NS.lists.cur(); local it = l.items[1]; return l.name, it.key, it.n, it.base, NS.lists.left(it), NS.lists.itemBox:GetText()")
check("(2.17.0) adding an item with no list makes \"Shopping list\": 10 Runecloth to buy, 27 already in your bags counted as the start",
      r == ("Shopping list", 14047, 10, 27, 10, ""), r)
LF.execute("__bags[1][2] = {itemID = 14047, stackCount = 4, quality = 1}")
r = lf("local it = NS.lists.cur().items[1]; return NS.lists.got(it), NS.lists.left(it)")
check("(2.17.0) 4 more Runecloth in your bags: Got 4, Left 6", r == (4, 6), r)
LF.execute("__bank = {[14047] = 3}")
r = lf("local it = NS.lists.cur().items[1]; return NS.lists.got(it), NS.lists.left(it)")
check("(2.17.0) 3 more in the bank count too: Got 7, Left 3", r == (7, 3), r)
lf("NS.lists.itemBox:SetText('cloth'); NS.lists.countBox:SetText('5'); NS.lists.addBtn.scripts.OnClick(NS.lists.addBtn)")
check("(2.17.0) a name that fits many items isn't guessed: it says to type the whole name or shift-click",
      lf("return #NS.lists.cur().items") == 1 and "shift-click the item" in fchat(), fchat()[-200:])
lf("NS.lists.countBox:SetText(''); NS.ui.current = 'shopping'; NS.lists.itemBox:SetFocus(); ChatEdit_InsertLink(__mklink(12359))")
r = lf("return NS.lists.itemBox:GetText(), NS.lists.typedKey")
check("(2.17.0) shift-clicking an item on Shopping lists puts it in the add box", r == ("Thorium Bar", 12359), r)
lf("NS.lists.countBox:SetText('8'); NS.lists.addBtn.scripts.OnClick(NS.lists.addBtn)")
lf("NS.lists.itemBox:SetText('Runecloth'); NS.lists.countBox:SetText('20'); NS.lists.addBtn.scripts.OnClick(NS.lists.addBtn)")
r = lf("local l = NS.lists.cur(); return #l.items, l.items[1].n, l.items[2].key, l.items[2].n")
check("(2.17.0) Add on an item already on the list sets how many to buy (Runecloth 20); Thorium Bar 8 added", r == (2, 20, 12359, 8), r)
r = lf("local n, open, cost = NS.lists.sums(NS.lists.cur()); return n, open, cost")
check("(2.17.0) the list's sums: 2 items, both with some left, cost of what's left at the lowest prices", r == (2, 2, 13 * 9000 + 8 * 5000), r)
lf("NS.lists.nextBtn.scripts.OnClick(NS.lists.nextBtn)")
r = lf("return NS.ui.current, NS.browse.pick and NS.browse.pick.key, NS.browse.qtyBox:GetText()")
check("(2.17.0) Buy next opens the first item with some left on Browse, How many set to what's left (13)", r == ("browse", 14047, "13"), r)
lf("NS.ui.refresh()")
check("(2.17.0) Browse says how many are left to buy on the list", "13 left to buy on Shopping list" in lf("return NS.browse.buyText:GetText()"), lf("return NS.browse.buyText:GetText()"))
lf("NS.browse.nextBtn.scripts.OnClick(NS.browse.nextBtn)")
check("(2.17.0) Next item on Browse moves to Thorium Bar", lf("return NS.browse.pick and NS.browse.pick.key, NS.browse.qtyBox:GetText()") == (12359, "8"))
lf("NS.browse.qtyBox:SetText('5'); NS.browse.listBtn.scripts.OnClick(NS.browse.listBtn)")
check("(2.17.0) Add to list on Browse adds How many (Thorium Bar 8 + 5)", lf("return NS.lists.cur().items[2].n") == 13)
lf("NS.ui.open('shopping'); NS.lists.items.rows[2].row = NS.lists.cur().items[2]; NS.lists.items.rows[2].scripts.OnClick(NS.lists.items.rows[2])")
r = lf("return NS.lists.itemBox:GetText(), NS.lists.countBox:GetText(), NS.lists.sel")
check("(2.17.0) clicking an item on the list puts its name and number in the add box", r == ("Thorium Bar", "13", 12359), r)
lf("NS.lists.countBox:SetText('0'); NS.lists.addBtn.scripts.OnClick(NS.lists.addBtn)")
check("(2.17.0) 0 takes it off the list", lf("return #NS.lists.cur().items") == 1)
lf("NS.lists.nameBox:SetText('Herbs'); NS.lists.newBtn.scripts.OnClick(NS.lists.newBtn)")
lf("NS.lists.nameBox:SetText('Herbs'); NS.lists.newBtn.scripts.OnClick(NS.lists.newBtn)")
r = lf("local o = {}; for _, l in ipairs(NS.lists.all()) do table.insert(o, l.name) end; return table.concat(o, ','), NS.lists.cur().name")
check("(2.17.0) New makes a list and picks it; a name in use gets a number", r == ("Shopping list,Herbs,Herbs (2)", "Herbs (2)"), r)
lf("NS.lists.nameBox:SetText('Ore'); NS.lists.renameBtn.scripts.OnClick(NS.lists.renameBtn)")
lf("NS.lists.delBtn.scripts.OnClick(NS.lists.delBtn)")
r = lf("return NS.lists.cur().name, NS.lists.delBtn.t:GetText(), #NS.lists.all()")
check("(2.17.0) Rename renames the picked list; Delete asks first", r == ("Ore", "Sure?", 3), r)
lf("NS.lists.delBtn.scripts.OnClick(NS.lists.delBtn)")
check("(2.17.0) the second click deletes it", lf("return #NS.lists.all(), LootGoblinDB.listCur") == (2, None))

# lists from Leon's Academy, through the API
api = "LootGoblin.API.v1"
r = lf("return %s.SetShoppingList(\"Leon's Academy\", 'Skill-Up: Tailoring 75-150', {{id = 2589, n = 40}, {itemID = 4306, count = 5}, {id = 2589, n = 2}, {id = 'nope', n = 3}, {id = 14047, n = 0}})" % api)
check("(2.17.0) API SetShoppingList takes a list (same item twice adds up; bad entries left out) and answers its name", r == (True, "Skill-Up: Tailoring 75-150"), r)
r = lf("local l = NS.lists.cur(); return l.name, l.src, #l.items, l.items[1].n, l.items[2].n, NS.lists.left(l.items[1])")
check("(2.17.0) the sent list is picked, marked as from Leon's Academy, with nothing bought yet", r == ("Skill-Up: Tailoring 75-150", "Leon's Academy", 2, 42, 5, 42), r)
lf("%s.SetShoppingList(\"Leon's Academy\", 'Skill-Up: Tailoring 75-150', {{id = 2589, n = 30}})" % api)
check("(2.17.0) sending the same list again replaces it", lf("local l = NS.lists.find('Skill-Up: Tailoring 75-150'); return #l.items, l.items[1].n, #NS.lists.all()") == (1, 30, 3))
lf("NS.lists.new('Herbs list')")
r = lf("return %s.SetShoppingList('Other', 'Herbs list', {{id = 2447, n = 4}})" % api)
check("(2.17.0) a list you made yourself isn't replaced by another addon's: the new one gets the addon's name after it", r == (True, "Herbs list (Other)"), r)
r = lf("return %s.SetShoppingList('x', '', {}), select(2, %s.SetShoppingList('x', 'a', 'bad'))" % (api, api))
check("(2.17.0) a list with no name, or items that aren't a table, is refused with why", r == (False, "items must be a table"), r)
lf("NS.ui.show('overview')")
r = lf("return %s.OpenShoppingList(\"Leon's Academy\", 'Skill-Up: Tailoring 75-150'), NS.ui.current, NS.lists.cur().name, %s.OpenShoppingList('x', 'no such list')" % (api, api))
check("(2.17.0) API OpenShoppingList opens Shopping lists on that list; an unknown name answers false", r == (True, "shopping", "Skill-Up: Tailoring 75-150", False), r)
r = lf("local c = %s.GetShoppingList('x', 'Skill-Up: Tailoring 75-150'); return c.name, c.src, c.items[1].id, c.items[1].n, c.items[1].left, %s.GetShoppingList('x', 'nope')" % (api, api))
check("(2.17.0) API GetShoppingList answers a copy", r == ("Skill-Up: Tailoring 75-150", "Leon's Academy", 2589, 30, 30, None), r)
check("(2.17.0) the price calls Leon's Academy already uses still answer", LF.eval("LootGoblin.API.v1.GetPrice('test', 14047)") == 10000)
r = lf("local r = NS.selfCheck.run(); for _, c in ipairs(r.checks) do if c.id == 'lists' then return c.status, c.detail end end")
check("(2.17.0) self-check: Favorites and shopping lists passes and counts what's saved", r[0] == "pass" and "1 favorites; 5 lists" in r[1] and "MakeItemKey works" in r[1], r)
check("(2.17.0) no errors after favorites and lists", nsf.lastError is None and "error" not in fchat().lower(), nsf.lastError)

# ---------------------------------------------------------------- (2.22.0) auction mail in chat (Take auction mail is gone)
LM, nsm = boot()
def ml(code): return lua(LM, code, nsm)
def mchat(): return re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", chat(LM))
LM.execute("""__mail = {
  {"Auction House", "Auction successful: Runecloth", 190000, 29.5, {"seller", "Runecloth", "Buyerguy", 200000, 200000, 600, 10000, 0, 0, 0, 20}},
  {"Auction House", "Auction won: Thorium Bar", 0, 29.9, {"buyer", "Thorium Bar", "Sella", 50000, 50000, 0, 0, 0, 0, 0, 10}, 1},
  {"Gran", "Cookies", 500, 3, nil, 1},
  {"Auction House", "Auction expired: Star Ruby", 0, 28.0, nil, 1},
  {"Auction House", "Outbid on Test Blade", 75000, 29.0, nil},
  {"Auction House", "Auction cancelled: Bandit Cinch", 0, 29.0, nil, 2},
}
AUCTION_OUTBID_MAIL_SUBJECT = "Outbid on %s"; AUCTION_WON_MAIL_SUBJECT = "Auction won: %s"; AUCTION_SOLD_MAIL_SUBJECT = "Auction successful: %s"
""")
check("(2.22.0) Take auction mail is gone: no pickup, no /goblin mail in the help", ml("return NS.ledger.pickup == nil") and "mail" not in ml("local o = {}; for _, h in ipairs(NS.HELP) do o[#o+1] = h[1] end; return table.concat(o, ',')").split(","))
before = len(mchat())
LM.execute("__fire('MAIL_SHOW'); __fire('MAIL_INBOX_UPDATE'); __fire('MAIL_INBOX_UPDATE')")
out = mchat()[before:]
check("(2.22.0) mail in chat: a sale says what it sold for and what you got after the cut", "mail: sold 20 Runecloth for 20g, 19g after the cut." in out, out)
check("(2.22.0) mail in chat: a won auction", "mail: you won 10 Thorium Bar for 5g" in out, out)
check("(2.22.0) mail in chat: expired and cancelled", "mail: Star Ruby expired unsold and came back." in out and "mail: your cancelled Bandit Cinch came back." in out, out)
check("(2.22.0) mail in chat: outbid gold coming back", "mail: outbid on Test Blade; 7g 50s came back." in out, out)
check("(2.22.0) mail in chat: several at once are summed up", "mail: 5 new auction house mails: 1 sold for 19g after the cut, 1 won, 1 expired, 1 cancelled, 1 outbid." in out, out)
check("(2.22.0) mail in chat: each mail once though the mailbox updated twice; a letter from Gran says nothing", out.count("Runecloth") == 1 and "Cookies" not in out, out)
kinds = ml("local out = {}; for _, r in ipairs(NS.realm().ledger) do table.insert(out, r.kind) end; return table.concat(out, ',')")
check("(2.22.0) outbid mail tells chat but isn't a Ledger line", kinds == "sold,bought,expired,cancelled", kinds)
LM.execute("__fire('MAIL_CLOSED'); __fire('MAIL_SHOW'); __fire('MAIL_INBOX_UPDATE')")
check("(2.22.0) opening the mailbox again says nothing new", len(mchat()) == before + len(out), mchat()[before + len(out):])
LM.execute("""for k = 1, 12 do table.insert(__mail, {"Auction House", "Auction expired: Linen Cloth", 0, 27.0 - k / 100, nil, 1}) end; __fire('MAIL_INBOX_UPDATE')""")
out2 = mchat()[before + len(out):]
check("(2.22.0) mail in chat: a big batch shows 8 lines, then sums up the rest", out2.count("Linen Cloth expired") == 8 and "12 new auction house mails (4 more than shown): 12 expired." in out2, out2)
ml("NS.cfg().chat = false")
LM.execute("""table.insert(__mail, {"Auction House", "Auction expired: Silk Cloth", 0, 26.0, nil, 1}); __fire('MAIL_INBOX_UPDATE')""")
check("(2.22.0) Settings > Posts and sales in chat off: no mail lines, but the Ledger still counts it", "Silk Cloth" not in mchat() and "Silk Cloth" in ml("return NS.realm().ledger[#NS.realm().ledger].name"))
ml("NS.cfg().chat = true")
r = ml("local r = NS.selfCheck.run(); for _, c in ipairs(r.checks) do if c.id == 'mailnotes' then return c.status, c.detail end end")
check("(2.22.0) self-check: Auction mail in chat passes and finds the game's wording", r[0] == "pass" and "wording found" in r[1], r)
check("(2.22.0) no errors after mail in chat", nsm.lastError is None and "error" not in mchat().lower(), nsm.lastError)

# ---------------------------------------------------------------- (2.24.0) Comment, Report issue and the pop-up
LK, nsk = boot()
def lk(code): return lua(LK, code, nsk)
def click(b): lk("local b = NS.ui.%s; b.scripts.OnClick(b)" % b)
for b, kind, url in (("commentBtn", "comment", "https://www.curseforge.com/projects/1886106"),
                     ("issueBtn", "issue", "https://github.com/geckoz3/leon-s-loot-goblin/issues")):
    click(b)
    r = lk("local f = NS.ui.link; return f:IsShown(), f.kind, f.edit:GetText(), f.edit:HasFocus()")
    check("(2.24.0) the header's %s button opens the copy box with its address" % kind, r == (True, kind, url, True), r)
r = lk("local e = NS.ui.link.edit; e.text = 'typed'; e.scripts.OnTextChanged(e); local u = e:GetText(); e.scripts.OnEscapePressed(e); return u, NS.ui.link:IsShown()")
check("(2.24.0) typing over the address puts it back; Escape closes the box", r == ("https://github.com/geckoz3/leon-s-loot-goblin/issues", False), r)
check("(2.24.0) Comment's address is the TOC's own CurseForge project", "X-Curse-Project-ID: 1886106" in TOC)

lk("NS.ui.modsCheck()")
check("(2.24.0) no pop-up before the first scan", lk("return NS.ui.mods == nil"))
lk("NS.realm().lastScan = NS.now(); InCombatLockdown = function() return true end; NS.ui.modsCheck()")
check("(2.24.0) no pop-up in combat, and the wait isn't used up", lk("return NS.ui.mods == nil and NS.cfg().modsNext == nil"))
lk("InCombatLockdown = function() return false end; NS.ahOpen = true; NS.ui.modsCheck(); NS.ahOpen = false")
check("(2.24.0) no pop-up at the auction house", lk("return NS.ui.mods == nil"))
lk("C_AddOns = C_AddOns or {}; C_AddOns.DoesAddOnExist = function(n) return n == 'Bulwark' end; NS.ui.modsCheck()")
r = lk("local f = NS.ui.mods; return f:IsShown(), f.rows[1].t:GetText(), f.rows[2].t:GetText()")
check("(2.24.0) after a scan it shows; an addon you have says Installed", r == (True, "Installed", "Get it"), r)
r = lk("local b = NS.ui.mods.rows[2]; b.scripts.OnClick(b); return NS.ui.link.edit:GetText()")
check("(2.24.0) Get it shows that addon's CurseForge address", r == "https://www.curseforge.com/projects/1886858", r)
lk("NS.ui.mods:Hide(); NS.ui.modsCheck()")
check("(2.24.0) once shown, not again within a week", not lk("return NS.ui.mods:IsShown()"))
lk("NS.cfg().modsNext = NS.now() - 1; NS.ui.modsCheck()")
check("(2.24.0) a week later it shows again", lk("return NS.ui.mods:IsShown()"))
LK.execute("__fire('AUCTION_HOUSE_SHOW')")
check("(2.24.0) opening the auction house puts it away until the next login", lk("return not NS.ui.mods:IsShown() and NS.cfg().modsNext == nil"))
LK.execute("__fire('AUCTION_HOUSE_CLOSED')")
lk("NS.ui.modsCheck(); local b = NS.ui.mods.later; b.scripts.OnClick(b)")
check("(2.24.0) Later: hidden, back in a week", lk("return not NS.ui.mods:IsShown() and not NS.cfg().modsDone and NS.cfg().modsNext == NS.now() + 7 * 86400"))
lk("NS.cfg().modsNext = nil; NS.ui.modsCheck(); local b = NS.ui.mods.ok; b.scripts.OnClick(b); NS.cfg().modsNext = nil; NS.ui.modsCheck()")
check("(2.24.0) Got it: never again by itself", not lk("return NS.ui.mods:IsShown()"))
LK.execute("SlashCmdList.LOOTGOBLIN('mods')")
check("(2.24.0) /goblin mods opens it any time", lk("return NS.ui.mods:IsShown()"))
r = lk("local r = NS.selfCheck.run(); for _, c in ipairs(r.checks) do if c.id == 'links' then return c.status, c.detail end end")
check("(2.24.0) self-check: the links pass", r[0] == "pass" and "Leon's Academy installed" in r[1], r)
check("(2.24.0) no errors after links and the pop-up", nsk.lastError is None, nsk.lastError)

# ---------------------------------------------------------------- (2.24.1) the Guide scrolls
LG, nsg = boot()
def lg(code): return lua(LG, code, nsg)
lg("NS.ui.open('guide')")
def topic(name): lg("for i, a in ipairs(NS.GUIDE) do if a[1] == '%s' then NS.ui.guideArea = i end end; NS.ui.guideDraw()" % name)
topic("Browse")
r = lg("""local a = NS.GUIDE[NS.ui.guideArea][3]; local n = 0
for i, it in ipairs(a) do local r = NS.ui.guideRows[i]; if r and r[1]:IsShown() and r[1]:GetText() == it[1] and r[2]:GetText() == it[2] and not r[2]:GetHeight() then n = n + 1 end end
return n == #a, #a > 8, NS.ui.guideScroll.max > 0""")
check("(2.24.1) Guide: every Browse entry is drawn, none held to a fixed height, and the topic scrolls", r == (True, True, True), r)
wheel = "local c = NS.ui.guideScroll.frame:GetParent(); for i = 1, %d do c.scripts.OnMouseWheel(c, %d) end; local s = NS.ui.guideScroll; return s.off, s.max, s.frame:GetVerticalScroll()"
r = lg(wheel % (1, -1))
check("(2.24.1) Guide: the wheel scrolls down", r[0] == 48 and r[2] == 48, r)
lg("NS.ui.guideDraw()")
check("(2.24.1) Guide: a redraw keeps your place", lg("return NS.ui.guideScroll.off") == 48)
r = lg(wheel % (200, -1))
check("(2.24.1) Guide: it stops at the end", r[0] == r[1] == r[2], r)
topic("Getting started")
r = lg("local n = 0; for _, r in ipairs(NS.ui.guideRows) do if r[1]:IsShown() then n = n + 1 end end; return NS.ui.guideScroll.off, n, #NS.GUIDE[1][3]")
check("(2.24.1) Guide: a new topic starts at the top, with none of the last one's entries left", r[0] == 0 and r[1] == r[2], r)
r = lg("local r = NS.selfCheck.run(); for _, c in ipairs(r.checks) do if c.id == 'guide' then return c.status, c.detail end end")
check("(2.24.1) self-check: the Guide shows every entry", r[0] == "pass", r)
check("(2.24.1) no errors on the Guide", nsg.lastError is None, nsg.lastError)

# a client with no full scan: Quick scan still works, Full scan says why
L2, ns2 = boot("nil")
L2.execute("C_AuctionHouse.ReplicateItems = nil; __fire('AUCTION_HOUSE_SHOW')")
ok, why = lua(L2, "return NS.scan.full()", ns2)
check("no full scan on this client: says to use Quick scan", not ok and "Quick scan" in why, why)
check("fresh install builds with no saved data", ns2.uiError is None and lua(L2, "return NS.P.count()", ns2) == 0)

# (2.17.1) Goblin worth is called Goblin's haul: the old name is gone from the addon (comments noting the rename aside)
old = [f for f in lua_files if any("Goblin worth" in ln and not ln.strip().startswith("--")
                                   for ln in open(os.path.join(ADDON, f), encoding="utf-8"))]
check("(2.17.1) no screen text still says Goblin worth", not old, old)

print()
if FAILS:
    print("%d failed: %s" % (len(FAILS), ", ".join(FAILS)))
    sys.exit(1)
print("all passed")
