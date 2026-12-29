-- Leon's Loot Goblin self-check. /goblin selftest runs the addon's own checks inside the game and saves the results in
-- LootGoblinCheckDB, which the game writes to WTF\Account\<account>\SavedVariables\LootGoblin.lua on /reload or logout.
-- tools/read_selfcheck.py finds that file and prints the report.
-- It also keeps the Lua errors Loot Goblin raises while you play, so they're in the file too.
-- Each check guards on the feature it tests (need()): a feature this build or client doesn't have is skipped, not failed.
-- The checks only read and open pages; nothing is posted, bought or cancelled.
local _, NS = ...
NS = NS or {}
local MAXERR, MAXRUNS = 40, 10
local SC = {checks = {}}
NS.selfCheck = SC
local dateFn = date or (os and os.date)
local function stamp() return dateFn and dateFn("%Y-%m-%d %H:%M:%S") or "" end
SC.session = NS.now()

local function db()
  if type(LootGoblinCheckDB) ~= "table" then LootGoblinCheckDB = {} end
  local d = LootGoblinCheckDB
  d.v = 1
  d.runs = type(d.runs) == "table" and d.runs or {}
  d.errors = type(d.errors) == "table" and d.errors or {}
  return d
end
local function trim(list, n) while #list > n do table.remove(list, 1) end end

-- an error from our code: kept (same message: counted), newest last
function SC.record(kind, msg)
  msg = tostring(msg or ""):sub(1, 700)
  if NS.issecret(msg) then msg = "(hidden by the game)" end
  local d = db()
  for _, e in ipairs(d.errors) do
    if e.msg == msg and e.session == SC.session then e.count = (e.count or 1) + 1; e.when = NS.now(); return end
  end
  table.insert(d.errors, {when = NS.now(), date = stamp(), kind = kind, msg = msg, step = SC.step, session = SC.session, count = 1})
  trim(d.errors, MAXERR)
end
-- Lua errors that mention this addon's folder
if geterrorhandler and seterrorhandler then
  local prev = geterrorhandler()
  seterrorhandler(function(msg, ...)
    if type(msg) == "string" and not NS.issecret(msg) and msg:find("LootGoblin", 1, true) then pcall(SC.record, "lua", msg) end
    if prev then return prev(msg, ...) end
  end)
end

-- add(id, name, fn): fn returns "pass" | "fail" | "warn" | "skip", detail
local function add(id, name, fn) table.insert(SC.checks, {id = id, name = name, fn = fn}) end
SC.add = add
local function need(cond, why) if not cond then error({skip = why or "not in this build"}) end end
SC.need = need
local function AH(fn) return NS.api("AuctionHouse", fn) end

add("api", "The client's auction house functions", function()
  local want = {"ReplicateItems", "GetNumReplicateItems", "GetReplicateItemInfo", "SendBrowseQuery", "GetBrowseResults",
    "SendSearchQuery", "GetCommoditySearchResultInfo", "GetItemSearchResultInfo", "PostCommodity", "PostItem",
    "QueryOwnedAuctions", "GetOwnedAuctions", "CancelAuction", "CalculateCommodityDeposit", "CalculateItemDeposit"}
  local miss = {}
  for _, f in ipairs(want) do if not AH(f) then table.insert(miss, f) end end
  if #miss == 0 then return "pass", "all " .. #want .. " there" end
  if not AH("ReplicateItems") and AH("SendBrowseQuery") then return "warn", "no full scan on this client (Quick scan still works); missing: " .. table.concat(miss, ", ") end
  return "fail", "missing: " .. table.concat(miss, ", ")
end)
add("saved", "Saved data for this auction house", function()
  local r = NS.realm()
  local n = 0
  for _ in pairs(r.items) do n = n + 1 end
  return "pass", string.format("%s: %d items, %d deals, %d ledger lines, last full scan %s", NS.realmKey(), n, #r.deals, #r.ledger, NS.ago(r.lastFull))
end)
add("market", "Market price maths on a sample", function()
  -- one stack at 20c (a deal, set aside), yours at 90c (not counted); the market is the lowest of the rest: 100
  local m = NS.P.market({{100, 10}, {102, 10}, {105, 10}, {110, 20}, {300, 5}, {20, 5}, {90, 5, true}})
  if m == 100 then return "pass", "sample gives 100c" end
  return "fail", "sample gave " .. tostring(m) .. "c, expected 100"
end)
add("tooltip", "Prices on item tooltips", function()
  if not NS.tip.hooked then return "fail", "the tooltip hook isn't in" end
  return "pass", "hooked through " .. NS.tip.hooked
end)
add("window", "The window and every page", function()
  need(NS.ui and NS.ui.build, "no window in this build")
  if NS.uiError then return "fail", NS.uiError end
  local wasShown = NS.ui.frame and NS.ui.frame:IsShown()
  local was = NS.ui.current
  local bad = {}
  for _, k in ipairs(NS.ui.order) do
    local ok, e = pcall(NS.ui.open, k)
    local p = NS.ui.pages[k]
    if not ok then table.insert(bad, k .. ": " .. tostring(e)) elseif p.failed then table.insert(bad, k .. ": " .. p.failed) end
  end
  NS.ui.show(was or "overview")
  if not wasShown and NS.ui.frame then NS.ui.frame:Hide() end
  if #bad > 0 then return "fail", table.concat(bad, "; ") end
  return "pass", #NS.ui.order .. " pages open"
end)
add("links", "Comment, Report issue and the other addons' links", function()
  local UI = NS.ui
  need(UI and UI.linkBox and UI.commentBtn and UI.issueBtn, "no link buttons in this build")
  local wasLink = UI.link and UI.link:IsShown()
  local bad
  for _, k in ipairs({"comment", "issue", "academy", "beautiful"}) do
    local f = UI.linkBox(k)
    local u = f and f.edit:GetText()
    if u ~= UI.LINKS[k][3] or not tostring(u):find("^https://") then bad = k .. ": the box shows " .. tostring(u) end
  end
  if UI.link and not wasLink then UI.link:Hide() end
  if bad then return "fail", bad end
  local wasMods = UI.mods and UI.mods:IsShown()
  local f = UI.modsBox()
  if not wasMods then f:Hide() end
  local o = {}
  for _, m in ipairs(UI.MODS) do o[#o + 1] = m[3] .. (UI.hasAddon(m[2]) and " installed" or " not installed") end
  return "pass", "4 addresses; " .. table.concat(o, ", ")
end)
add("guide", "The Guide shows every entry", function()
  local UI = NS.ui
  need(UI and UI.guideScroll and UI.guideDraw, "no scrolling Guide in this build")
  local was, n, scrolls, bad = UI.guideArea, 0, 0, nil
  for i, area in ipairs(NS.GUIDE) do
    UI.guideArea = i
    UI.guideDraw()
    for k, it in ipairs(area[3]) do
      n = n + 1
      local r = UI.guideRows[k]
      if not (r and r[2]:GetText() == it[2]) then bad = bad or (area[1] .. ": " .. it[1] .. " isn't drawn") end
    end
    if UI.guideScroll.max > 0 then scrolls = scrolls + 1 end
  end
  UI.guideArea = was
  UI.guideDraw()
  if bad then return "fail", bad end
  return "pass", string.format("%d entries, %d topics scroll", n, scrolls)
end)
add("look", "Theme and edges", function()
  need(NS.kit, "the window isn't built")
  local want = NS.cfg().edges == "square"
  if (NS.skin.square and true or false) ~= want then return "warn", "Edges changed: Reload UI to apply" end
  local SK = NS.skin
  local art = SK.level() == 0 and "game art off" or SK.pic and ("picture: " .. SK.pic.name) or "no picture for this theme in this client"
  return "pass", NS.kit.theme[2] .. ", " .. (want and "square" or "rounded") .. " edges, " .. art .. (SK.flat and " (shapes not loaded yet: restart the game)" or "")
end)
add("database", "Built-in item data and disenchanting", function()
  need(NS.db, "no database in this build")
  local n = NS.DATA and NS.DATA.count or 0
  if n < 1000 then return "fail", "only " .. n .. " items in the built-in data" end
  local r = NS.db.deRule(914) -- Large Ogre Chain Armor: uncommon armor, item level 30
  if not (r and r[5][1][1] == 11083) then return "fail", "the disenchant table doesn't give Soul Dust for an item level 30 green" end
  return "pass", string.format("%d items, %d disenchant rules", n, #NS.DATA.disenchant)
end)
add("charts", "Charts: lines and price history", function()
  need(NS.charts, "no charts in this build")
  local f = NS.ui.frame
  need(f, "the window isn't built")
  local lines = f.CreateLine and "lines" or "dots (no CreateLine in this client)"
  local days, items, oldest = 0, 0, NS.day()
  for _, it in pairs(NS.realm().items) do
    items = items + 1
    for d in pairs(it.d) do if d < oldest then oldest = d end end
  end
  days = NS.day() - oldest + 1
  local idx = NS.P.index(nil, 14)
  local have = 0
  for i = 1, 14 do if idx[i] then have = have + 1 end end
  return "pass", string.format("drawn with %s; %d items, history goes back %d days; market index on %d of 14 days", lines, items, days, have)
end)
add("link", "Shift-click an item into a search", function()
  need(NS.link, "no shift-click linking in this build")
  local h = NS.link.hooks
  if not h or #h == 0 then return "fail", "the game has neither ChatEdit_InsertLink nor ChatFrameUtil.InsertLink to hook" end
  return "pass", "listening through " .. table.concat(h, " and ")
end)
add("rightclick", "Right-click a bag item to sell it", function()
  need(NS.sell and NS.sell.fromBag, "no right-click selling in this build")
  local h = NS.sell.bagHooks
  if not h or #h == 0 then return "fail", "the game has no UseContainerItem to hook" end
  return "pass", "listening through " .. table.concat(h, " and ")
end)
add("clearx", "The x that clears a search box", function()
  need(NS.db and NS.db.clearBtn, "no clear button in this build, or the window isn't built")
  local miss = {}
  if not (NS.browse and NS.browse.clearBtn) then table.insert(miss, "Browse") end
  if not (NS.charts and NS.charts.clearBtn) then table.insert(miss, "Charts") end
  -- try it on the Database box (it needs no auction house), then put the text back
  local x, box = NS.db.clearBtn, NS.db.box
  local was = box:GetText() or ""
  x.fired = false
  box:SetText("goblin selftest")
  local fires = x.fired
  if not fires then x:Sync() end -- typing always runs it; only SetText may not
  local shown = x:IsShown()
  x:GetScript("OnClick")(x)
  local emptied, hidden = (box:GetText() or "") == "", not x:IsShown()
  box:SetText(was); x:Sync()
  if #miss > 0 then return "fail", "no x on " .. table.concat(miss, " and ") end
  if not (shown and emptied and hidden) then
    return "fail", string.format("shown with text: %s, emptied: %s, hidden after: %s", tostring(shown), tostring(emptied), tostring(hidden))
  end
  return "pass", "Browse, Database and Charts; the game " .. (fires and "updates the page itself when the box is emptied" or "doesn't update on SetText, so the x does it")
end)
add("consumables", "Browse consumable groups", function()
  need(NS.browse and NS.browse.tree, "Browse is unavailable")
  for _, node in ipairs(NS.browse.tree) do
    local f = node.filters[1]
    if f and f.classID == 0 and not f.subClassID then
      return "pass", #node.subs .. " consumable groups"
    end
  end
  need(false, "No consumables category")
end)
add("browse", "Browse: categories, qualities, suffix names", function()
  need(NS.browse and NS.browse.buildTree, "no subcategories in this build")
  need(NS.ahOpen, "open the auction house, then run the self-check again")
  NS.browse.buildTree()
  local AF = Enum and Enum.AuctionHouseFilter
  local key = NS.api("AuctionHouse", "GetItemKeyInfo") and "names from the game" or "no GetItemKeyInfo: names from links only"
  local db = rawget(_G, "LootGoblinDB")
  local n = 0
  for _ in pairs(type(db) == "table" and db.sfx or {}) do n = n + 1 end
  local detail = string.format("categories: %s (%d); quality filter: %s; %s; %d suffix names learned",
    NS.browse.fromGame and "the game's" or "built in", #NS.browse.tree, AF and AF.UncommonQuality and "the game's" or "ours only", key, n)
  return AF and "pass" or "warn", detail
end)
add("refresh", "Refresh on Browse's results and listings", function()
  need(NS.browse and NS.browse.again, "no Refresh in this build")
  need(NS.browse.againBtn and NS.browse.recheckBtn, "Browse isn't built yet: open Loot Goblin, then run the self-check again")
  need(NS.ahOpen, "open the auction house, then run the self-check again")
  local f = NS.api("AuctionHouse", "IsThrottledMessageSystemReady")
  if not f then return "warn", "the game has no IsThrottledMessageSystemReady: Refresh can't tell when the auction house is busy, so a click may be ignored" end
  local ok, why = NS.browse.ready()
  return "pass", "the auction house says it's " .. (NS.V(f) == false and "busy" or "ready") .. "; Refresh " .. (ok and "can go out now" or ("waits: " .. tostring(why)))
end)
add("takeover", "Taking over the auction house window", function()
  need(NS.ui and NS.ui.hideGameAH, "no takeover in this build")
  need(NS.ahOpen, "open the auction house, then run the self-check again")
  local ah = rawget(_G, "AuctionHouseFrame")
  if not ah then return "fail", "the game's auction house window isn't AuctionHouseFrame on this client" end
  if NS.ui.mode == "own" then
    local sc = ah.GetScale and ah:GetScale() or 1
    if sc > 0.01 then return "fail", "the game's window is still full size behind Loot Goblin" end
    return "pass", "Loot Goblin is the auction house; the game's window is hidden"
  end
  return "pass", "mode: " .. tostring(NS.ui.mode or "off")
end)
add("scanrows", "Full scan quantities for stackable goods", function()
  local s = LootGoblinCheckDB and LootGoblinCheckDB.replicateSample
  need(type(s) == "table" and #s > 0, "run a full scan first, then the self-check")
  local ones = 0
  for _, r in ipairs(s) do if r[3] == 1 then ones = ones + 1 end end
  local ex = s[1]
  local detail = string.format("%d of %d sampled listings of stackable goods report a quantity of 1; first: count %s, buyout %s, item %s",
    ones, #s, tostring(ex[3]), tostring(ex[10]), tostring(ex[17]))
  local r = NS.realm()
  if r.fixed then detail = detail .. string.format("; last check corrected %d items", r.fixed) end
  return (ones == #s) and "warn" or "pass", detail
end)
-- (2.13.0) Goblin's haul counts what sold between two full scans by seller, price and stack size: is the seller there?
add("sales", "Full scan sellers, for spotting what sold", function()
  need(NS.P and NS.P.sales, "no sale spotting in this build")
  local s = LootGoblinCheckDB and LootGoblinCheckDB.replicateSample
  need(type(s) == "table" and #s > 0, "run a full scan first, then the self-check")
  local named = 0
  for _, r in ipairs(s) do if type(r[14]) == "string" and r[14] ~= "" then named = named + 1 end end
  local r = NS.realm()
  local detail = string.format("%d of %d sampled listings name their seller", named, #s)
  if r.salesAt then detail = detail .. string.format("; last comparison of two full scans counted %d sales", r.salesSeen or 0) end
  if named == 0 then return "warn", detail .. "; without sellers, sales are matched by price and stack size only" end
  return "pass", detail
end)
-- (2.14.0) item level on Browse, Database, Deals and tooltips: gear only, from the browse result or the built-in data
add("ilvl", "Item levels for gear", function()
  need(NS.ilvl, "no item levels in this build")
  local l = NS.ilvl(914) -- Large Ogre Chain Armor: item level 30 in the built-in data
  if l ~= 30 then return "fail", "Large Ogre Chain Armor should be item level 30, got " .. tostring(l) end
  if NS.ilvl(2589) then return "fail", "Linen Cloth got an item level; only gear should" end
  local gear, named = 0, 0
  for _, r in ipairs((NS.browse and NS.browse.results) or {}) do
    if NS.ilvl(r.key) then
      gear = gear + 1
      if type(r.itemKey) == "table" and (tonumber(r.itemKey.itemLevel) or 0) > 0 then named = named + 1 end
    end
  end
  if gear == 0 then return "pass", "built-in levels work; search Browse for gear (Armor) and run the self-check again to see what the game's results carry" end
  return "pass", string.format("%d of %d gear results on Browse name their item level (the rest come from the built-in data)", named, gear)
end)
-- (2.16.0) vendor prices saved from the game: how many, how many the built-in data has wrong, the loader's queue, and
-- a check that what's saved for the items in your bags is what the game says now
add("vendor", "Vendor prices from the game", function()
  need(NS.vendor and NS.VQ and NS.vendorStore, "no saved vendor prices in this build")
  local s = NS.vendorStore() or {}
  local n, diff, zero, ex = 0, 0, 0, nil
  for id, v in pairs(s) do
    n = n + 1
    if v == 0 then zero = zero + 1 end
    local d = NS.db and NS.db.get(id)
    if d and d.vendor and d.vendor ~= v then
      diff = diff + 1
      if not ex then ex = string.format("%s: game %s, built-in %s", d.name or ("item " .. id), NS.money(v, true), NS.money(d.vendor, true)) end
    end
  end
  local queued, waiting = NS.vendorPending()
  local slots, info = NS.api("Container", "GetContainerNumSlots"), NS.api("Container", "GetContainerItemInfo")
  local bagN, bad = 0, nil
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, NS.V(slots, bag) or 0 do
      local i = NS.V(info, bag, slot)
      local id = type(i) == "table" and i.itemID
      local live = type(id) == "number" and NS.liveVendor(id)
      if live then
        NS.vendor(id)
        bagN = bagN + 1
        if s[id] ~= live and not bad then bad = string.format("item %d: saved %s, the game says %s", id, tostring(s[id]), tostring(live)) end
      end
    end
  end
  local q = NS.VQ
  local detail = string.format("%d saved (%d the built-in data has wrong%s; %d vendors won't buy); %d queued, %d waiting, %d asked, %d answered, %d never answered; %d bag items checked",
    n, diff, ex and (", e.g. " .. ex) or "", zero, queued, waiting, q.asked, q.got, q.gaveUp, bagN)
  if bad then return "fail", "saved price differs from the game's: " .. bad .. ". " .. detail end
  if n == 0 then return "warn", "nothing saved yet: open your bags or run a scan, then the self-check again. " .. detail end
  return "pass", detail
end)
-- (2.17.0) favorites and shopping lists: what's saved, and two game calls not confirmed on Forever yet: the item
-- count with the bank (GetItemCount(id, true), what a list counts as bought) and MakeItemKey (a favorite's live look)
add("lists", "Favorites and shopping lists", function()
  local LS = NS.lists
  need(LS and LS.have and LS.itemKey, "no favorites or shopping lists in this build")
  local nItems, nOpen = 0, 0
  for _, l in ipairs(LS.all()) do
    local n, open = LS.sums(l)
    nItems, nOpen = nItems + n, nOpen + open
  end
  local base = string.format("%d favorites; %d lists, %d items, %d still to buy", LS.favCount(), #LS.all(), nItems, nOpen)
  -- the game's count (bags and bank) against the bags counted slot by slot, for the first item in your bags
  local f = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
  local slots, info = NS.api("Container", "GetContainerNumSlots"), NS.api("Container", "GetContainerItemInfo")
  local id, bags = nil, 0
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, NS.V(slots, bag) or 0 do
      local i = NS.V(info, bag, slot)
      if type(i) == "table" and type(i.itemID) == "number" then
        if not id then id = i.itemID end
        if i.itemID == id then bags = bags + (i.stackCount or 1) end
      end
    end
  end
  local cnt
  if not f then cnt = "no GetItemCount: counting bags only (the bank isn't counted)"
  elseif not id then cnt = "bags empty: count not checked"
  else
    local all, only = NS.V(f, id, true), NS.V(f, id)
    if type(all) ~= "number" then return "fail", base .. "; GetItemCount gave nothing for item " .. id end
    if all < bags then return "fail", string.format("%s; GetItemCount says %d of item %d with the bank, your bags hold %d", base, all, id, bags) end
    cnt = string.format("item %d: %d in bags, the game counts %d without the bank and %d with it", id, bags, only or -1, all)
  end
  local mk = NS.api("AuctionHouse", "MakeItemKey")
  local k = mk and NS.V(mk, id or 2589)
  local key = not mk and "no MakeItemKey: favorites use a made-up item key"
    or (type(k) == "table" and k.itemID and "MakeItemKey works") or "MakeItemKey gave nothing"
  local status = (f and mk and type(k) == "table") and "pass" or "warn"
  return status, base .. "; " .. cnt .. "; " .. key
end)
-- (2.18.0) bidding: the game calls a bid needs, and whether gear listings say their least next bid (minBid), as on
-- retail. Without minBid, Browse can't offer a bid on that auction (a buyout-only auction has none).
add("bids", "Bids on gear", function()
  need(NS.browse and NS.browse.bidPick, "no bidding in this build")
  local place = AH("PlaceBid")
  if not place then return "fail", "no PlaceBid: neither bids nor buying gear can work" end
  local guid = NS.V(rawget(_G, "UnitGUID"), "player")
  local s = NS.scan.bidSeen
  need(s and s.n > 0, "pick a piece of gear on Browse (its listings), then run the self-check again")
  local detail = string.format("%d gear listings read: %d say their next bid (minBid), %d name a bidder; your GUID %s", s.n, s.minBid, s.bidder, guid and "known" or "unknown")
  -- an auction posted with a buyout only takes no bids, so none with a next bid is normal on a quiet item
  if s.minBid == 0 then detail = detail .. " (none take bids, or the game doesn't say: try an item with bids)" end
  return guid and "pass" or "warn", detail
end)
-- (2.19.0) undercut watch: the calls Cancel and Repost need, how many items were looked up live this visit, and
-- what's waiting to be reposted (a cancelled auction's items come back by mail on retail; Repost needs them in bags)
add("undercut", "Undercut watch", function()
  local SL = NS.sell
  need(SL and SL.watch, "no undercut watch in this build")
  need(NS.ahOpen, "open the auction house, then run the self-check again")
  if not (AH("CancelAuction") and AH("PostItem") and AH("PostCommodity")) then return "fail", "no CancelAuction, PostItem or PostCommodity" end
  local n = 0
  for _ in pairs(SL.live) do n = n + 1 end
  local waiting, back = 0, 0
  for _, e in ipairs(SL.reposts()) do waiting = waiting + 1; if SL.bagRow(e.key) then back = back + 1 end end
  local detail = string.format("%d items checked live; %d cancelled auctions waiting to repost, %d back in your bags", n, waiting, back)
  if n == 0 then return "warn", detail .. ". Open My auctions (or Check now) with auctions up, then run the self-check again" end
  return "pass", detail
end)
-- (2.20.0) crafting: which profession window API the game has, the recipes read and the vendor prices saved
add("crafting", "Crafting recipes", function()
  local CR = NS.craft
  need(CR and CR.scan, "no crafting in this build")
  local legacy = type(rawget(_G, "GetTradeSkillLine")) == "function" and type(rawget(_G, "GetNumTradeSkills")) == "function"
  local T = rawget(_G, "C_TradeSkillUI")
  local modern = type(T) == "table" and type(T.GetAllRecipeIDs) == "function"
  if not (legacy or modern) then return "fail", "neither GetTradeSkillLine nor C_TradeSkillUI.GetAllRecipeIDs: recipes can't be read" end
  local profs, recipes, noItem = 0, 0, 0
  for _, p in pairs(CR.store()[CR.me()] or {}) do
    profs = profs + 1
    for _, rec in pairs(p.recipes) do recipes = recipes + 1; if not rec.i then noItem = noItem + 1 end end
  end
  local nv = 0
  for _ in pairs(CR.vbuy()) do nv = nv + 1 end
  local detail = string.format("%s window; %d professions, %d recipes read for this character; %d vendor prices saved",
    legacy and "original trade skill" or "modern profession", profs, recipes, nv)
  if recipes == 0 then return "warn", detail .. ". Open a profession window, then run the self-check again" end
  return "pass", detail
end)
-- (2.22.0) auction mail in chat: the outbid wording, and a line made for each kind of mail
add("mailnotes", "Auction mail in chat", function()
  local L = NS.ledger
  need(L.mailLine, "no auction mail in chat in this build")
  local miss = {}
  for _, g in ipairs({"AUCTION_SOLD_MAIL_SUBJECT", "AUCTION_OUTBID_MAIL_SUBJECT", "AUCTION_WON_MAIL_SUBJECT", "AUCTION_EXPIRED_MAIL_SUBJECT", "AUCTION_REMOVED_MAIL_SUBJECT"}) do
    if type(rawget(_G, g)) ~= "string" then table.insert(miss, g) end
  end
  for _, k in ipairs({"sold", "bought", "expired", "cancelled", "outbid"}) do
    if not L.mailLine({k, nil, "Linen Cloth", 1, 100, 5}) then return "fail", "no chat line for " .. k end
  end
  local on = NS.cfg().chat ~= false and "on" or "off (Settings)"
  if #miss > 0 then return "warn", "chat lines " .. on .. "; the game has no " .. table.concat(miss, ", ") .. " (English wording used)" end
  return "pass", "chat lines " .. on .. "; the game's auction mail wording found"
end)
add("ledger", "Ledger reads the auction house's mail", function()
  local p = NS.ledger.patterns()
  need(p.expired, "no expired-mail wording")
  local s = (rawget(_G, "AUCTION_EXPIRED_MAIL_SUBJECT") or "Auction expired: %s"):gsub("%%s", "Linen Cloth")
  if ("" .. s):match(p.expired) ~= "Linen Cloth" then return "fail", "the expired-mail pattern doesn't match the game's wording" end
  return "pass", string.format("%d lines; mail wording understood", #NS.realm().ledger)
end)
add("scan", "Scanning at the auction house", function()
  need(NS.ahOpen, "open the auction house, then run the self-check again")
  local okF, whyF = NS.scan.canFull()
  local okQ, whyQ = NS.scan.canQuick()
  return (okQ or okF) and "pass" or "warn", "full scan: " .. (okF and "ready" or whyF) .. "; quick scan: " .. (okQ and "ready" or whyQ)
end)

function SC.run()
  local d = db()
  local run = {when = NS.now(), date = stamp(), session = SC.session, version = NS.VERSION, checks = {}, counts = {pass = 0, fail = 0, warn = 0, skip = 0}}
  for n, c in ipairs(SC.checks) do
    SC.step = c.id
    local ok, st, detail = pcall(c.fn)
    if not ok then
      if type(st) == "table" and st.skip then st, detail = "skip", st.skip
      else detail = tostring(st); st = "fail" end
    end
    st = run.counts[st] and st or "fail"
    run.counts[st] = run.counts[st] + 1
    table.insert(run.checks, {id = c.id, name = c.name, status = st, detail = detail, n = n})
  end
  SC.step = nil
  table.insert(d.runs, run)
  trim(d.runs, MAXRUNS)
  SC.last = run
  local c = run.counts
  NS.say(string.format("self-check: %d passed, %d failed, %d warned, %d skipped. /reload to save it for tools/read_selfcheck.py.", c.pass, c.fail, c.warn, c.skip))
  for _, x in ipairs(run.checks) do
    if x.status == "fail" or x.status == "warn" then NS.say((x.status == "fail" and NS.C.red or NS.C.gold) .. x.status .. "|r " .. x.name .. ": " .. tostring(x.detail)) end
  end
  return run
end
