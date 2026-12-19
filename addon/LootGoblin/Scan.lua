-- Leon's Loot Goblin: reading the auction house. WoW: Forever runs the modern auction house (C_AuctionHouse).
--  * Full scan: C_AuctionHouse.ReplicateItems hands over every auction at once. The game allows it once every
--    15 minutes. Every listing is read (a few thousand a frame, so the game doesn't freeze), deals are picked out
--    against Goblin's haul from before this scan, then each item's day record is updated and what sold since the last full
--    scan is counted (Prices.lua).
--  * Quick scan: an empty browse search, page by page, gives each item's lowest price and how many are listed.
--    No 15-minute wait, but no market price: it only fills in days a full scan hasn't.
--  * Item search: one item's live listings, for the Sell page's price.
-- Every call goes through NS.V and checks the function exists, so a client without one says so instead of erroring.
local _, NS = ...
NS = NS or {}
local S = {busy = nil, done = 0, total = 0, FULL_WAIT = 900, CHUNK = 2500, vc = {}, dv = {}, gear = {}}
-- (1.2.0) is this item gear (it could have a random suffix)? Only gear's listings are read for their link
function S.isGear(id)
  local g = S.gear[id]
  if g == nil then
    local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local _, _, _, loc = NS.V(f, id)
    g = type(loc) == "string" and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE" and loc ~= "INVTYPE_BAG"
    S.gear[id] = g
  end
  return g
end
NS.scan = S
local function AH(fn) return NS.api("AuctionHouse", fn) end
local function priceSort()
  local o = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
  return {{sortOrder = o, reverseSort = false}}
end
local function me() return NS.V(UnitName, "player") end

-- ---------------------------------------------------------------- state for the window
function S.status()
  local r = NS.realm()
  if S.busy then
    local what = S.busy == "full" and "Full scan" or S.reconciling and "Checking stack prices" or "Quick scan"
    if S.total > 0 then return string.format("%s: %d of %d", what, S.done, S.total), S.done / S.total end
    return what .. ": waiting for the auction house", 0
  end
  if not NS.ahOpen then return "Open the auction house to scan. Last full scan " .. NS.ago(r.lastFull) .. ".", nil end
  local wait = S.fullWait()
  if wait > 0 then return string.format("Full scan again in %d:%02d. Quick scan any time.", math.floor(wait / 60), wait % 60), nil end
  return "Ready to scan. Last full scan " .. NS.ago(r.lastFull) .. ".", nil
end
-- seconds until the game allows the next full scan (it allows one every 15 minutes)
function S.fullWait()
  local last = NS.realm().lastFull or 0
  return math.max(0, S.FULL_WAIT - (NS.now() - last))
end
local function progress(done, total)
  S.done, S.total = done or S.done, total or S.total
  NS.emit("LG_SCAN_PROGRESS")
end
local function finish(kind, n)
  S.busy, S.done, S.total = nil, 0, 0
  local r = NS.realm()
  r.lastScan = NS.now()
  if kind == "full" then r.lastFull = r.lastScan end
  NS.emit("LG_SCAN_DONE", kind, n)
  NS.emit("LG_PRICES")
end

-- ---------------------------------------------------------------- full scan
function S.canFull()
  if S.busy then return false, "a scan is already running" end
  if not AH("ReplicateItems") then return false, "this client has no full scan: use Quick scan" end
  if not NS.ahOpen then return false, "open the auction house first" end
  local wait = S.fullWait()
  if wait > 0 then return false, string.format("the game allows a full scan every 15 minutes: %d:%02d to go", math.floor(wait / 60), wait % 60) end
  return true
end
function S.full()
  local ok, why = S.canFull()
  if not ok then return false, why end
  S.busy, S.done, S.total, S.replicated = "full", 0, 0, false
  progress(0, 0)
  NS.V(AH("ReplicateItems"))
  return true
end
-- deal rules: a listing is a deal when it's at or under dealPct of Goblin's haul and brings at least dealMin after
-- the cut, or when a vendor pays more for it than it costs (a vendor flip)
function S.dealOf(id, unit, qty)
  local cfg = NS.cfg()
  local v = NS.P.value(id)
  local vendor = S.vc[id]
  if not vendor then vendor = NS.vendor(id) or 0; S.vc[id] = vendor end
  if vendor > unit then
    return {id = id, u = unit, q = qty, v = v, vendor = vendor, kind = "vendor", profit = (vendor - unit) * qty}
  end
  if v and unit <= v * cfg.dealPct / 100 then
    local profit = (NS.P.net(v) - unit) * qty
    if profit >= (cfg.dealMin or 0) then return {id = id, u = unit, q = qty, v = v, vendor = vendor, kind = "value", profit = profit} end
  end
  -- (1.3.0) worth more disenchanted: at or under the deal line of its disenchant value
  local dv = S.dv[id]
  if dv == nil then dv = (NS.db and NS.db.deValue(id)) or false; S.dv[id] = dv end
  if dv and unit <= dv * cfg.dealPct / 100 then
    local profit = (NS.P.net(dv) - unit) * qty
    if profit >= (cfg.dealMin or 0) then return {id = id, u = unit, q = qty, v = v, de = dv, vendor = vendor, kind = "disenchant", profit = profit} end
  end
  return nil
end
-- (2.11.1) Can a vendor flip be trusted? The vendor price comes from the game's item info, or the built-in data, and
-- on Forever it can be more than a vendor really pays: Glowing Scorpid Blood says 20s 80c, yet over a thousand were
-- listed at 16s 53c by several sellers. Nobody lists that much under what a vendor pays, so when the market says
-- otherwise the vendor price is the wrong number and the listings aren't flips. A flip is doubted when:
--  * Goblin's haul from before this scan (d.v) is already under the vendor price: it has sold under it for days, or
--  * at least VFLIP_N listings by other sellers are under it and they hold at least half of what others have listed.
-- A real flip is one cheap listing, or a few, among a market that sits above what a vendor pays.
S.VFLIP_N = 3
function S.vendorDoubt(d, b)
  if not (d and d.vendor and d.vendor > 0) then return true end
  if d.v and d.v < d.vendor then return true end
  if not (b and b.list) then return false end
  local under, n, total = 0, 0, 0
  for _, l in ipairs(b.list) do
    if not l[3] then
      total = total + (l[2] or 1)
      if l[1] < d.vendor then under, n = under + (l[2] or 1), n + 1 end
    end
  end
  return n >= S.VFLIP_N and under * 2 >= total
end
-- (2.13.1) What a vendor pays, from the game only: its item info's sell price, once the game has the item loaded; nil
-- until then (and the game is asked to load it). The built-in data's vendor prices are the original game's as the
-- item database has them, and some are wrong on Forever: Glowing Scorpid Blood is 20s 80c in the data and about 11s
-- in the game. During a full scan most items aren't loaded yet, so NS.item gave the data's price and Deals showed
-- flips that weren't. A vendor flip is now never shown on the data's price alone.
-- (2.16.0) The game's price saved from an earlier time counts as the game's (NS.vendor): a flip on an item that isn't
-- loaded right now is confirmed at once when its price is saved. Not known yet: the loader is asked for it.
function S.gameVendor(id)
  id = NS.baseId(id)
  if type(id) ~= "number" then return nil end
  local v, from = NS.vendor(id)
  if from == "game" then return v end
  return nil
end
-- (2.13.1) a vendor flip checked against the game's own vendor price: true (a flip at that price; its Worth and
-- profit now use it), false (not a flip) or nil (the game hasn't loaded the item yet: hidden until it has)
function S.confirmVendor(d)
  if d.vok then return true end
  local g = S.gameVendor(d.id)
  if g == nil then return nil end
  if g ~= d.vendor then d.vendor, d.profit = g, (g - (d.u or 0)) * (d.q or 1) end
  if g <= (d.u or 0) or S.vendorDoubt(d) then return false end
  d.vok = true
  return true
end
-- (2.13.1) saved vendor flips not yet checked against the game are checked (Deals and Overview call this on every
-- redraw, and the game's item info arriving redraws them); the ones that aren't flips go
function S.confirmDeals(r)
  for k = #r.deals, 1, -1 do
    local d = r.deals[k]
    if d.kind == "vendor" and not d.vok and S.confirmVendor(d) == false then table.remove(r.deals, k) end
  end
end
-- a deal ready to show: anything but a vendor flip the game hasn't confirmed yet
function S.showable(d) return d.kind ~= "vendor" or d.vok == true end
-- read every listing; split over frames, CHUNK at a time
function S.readReplicate()
  local num = NS.V(AH("GetNumReplicateItems")) or 0
  local info = AH("GetReplicateItemInfo")
  local self = me()
  local by, deals = {}, {}
  S.vc, S.dv, S.sample = {}, {}, {} -- vendor prices and disenchant values, looked up once per item per scan
  progress(0, num)
  local i = 0
  local function step()
    local stop = math.min(num, i + S.CHUNK)
    while i < stop do
      -- name, texture, count, quality, usable, level, levelType, minBid, minIncrement, buyout, bidAmount, highBidder,
      -- bidder, owner, ownerFull, saleStatus, itemID, hasAllInfo (index counts from 0)
      local _, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, id = NS.V(info, i)
      local rawCount = count
      count = (type(count) == "number" and count > 0) and count or 1
      -- (2.0.1) keep a sample of what the game reports for stackable goods, for the self-check
      if type(id) == "number" and S.stackOf(id) > 1 and #S.sample < 40 then
        table.insert(S.sample, {NS.V(info, i)})
      end
      if type(id) == "number" and type(buyout) == "number" and buyout > 0 then
        local unit = math.floor(buyout / count + 0.5)
        local key, link = id, nil
        if S.isGear(id) then
          link = NS.V(AH("GetReplicateItemLink"), i)
          key = NS.keyOf(link) or id
        end
        local mine = self and owner == self
        -- the listing counts under its own key, and a suffix variant under the plain id too
        for _, k in ipairs(key ~= id and {key, id} or {key}) do
          local b = by[k]
          if not b then b = {list = {}, lo = nil, q = 0, n = 0, link = k == key and link or nil}; by[k] = b end
          table.insert(b.list, {unit, count, mine, owner}) -- (2.13.0) the seller, to spot what sold
          b.q, b.n = b.q + count, b.n + 1
          if rawCount == 1 or rawCount == nil or rawCount == 0 then b.ones = (b.ones or 0) + 1 end
          if not mine and (not b.lo or unit < b.lo) then b.lo = unit end
        end
        if not mine then
          local d = S.dealOf(key, unit, count)
          if d then table.insert(deals, d) end
        end
      end
      i = i + 1
    end
    progress(i, num)
    if i < num then NS.later(0, step) else S.store(by, deals, true) end
  end
  step()
end
-- write a scan into the day records and keep the best deals (by profit, 300 at most)
-- how many an item stacks to (1 for gear), from the game
function S.stackOf(id)
  local s = S.stacks[id]
  if s == nil then
    local gi = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    s = select(8, NS.V(gi, id))
    s = type(s) == "number" and s or 1
    S.stacks[id] = s
  end
  return s
end
S.stacks = {}
-- (2.0.1) Some stackable goods come out of the full scan with every listing at a quantity of 1, though they're
-- stacks: the price read is then a whole stack's, not one's (Stormwind Brie came out at 5g instead of 12s). Those
-- items are suspects; a quick scan right after the full scan reads each one's true lowest price each, and a suspect
-- whose full-scan lowest is over twice that gets today's price from the quick scan instead.
function S.reconcile(by)
  local fixed, today = 0, NS.day()
  for id, lo in pairs(S.suspects or {}) do
    local b = by[id]
    if b and b.lo and lo > b.lo * 2 then
      local it = NS.P.item(id, true)
      local r = it.d[today] or {}
      r[1], r[2], r[3], r[5], r[6] = b.lo, b.lo, b.q, 1, nil
      it.d[today], it.lo, it.q, it.seen = r, b.lo, b.q, NS.now()
      NS.P.cache[id] = nil
      local deals = NS.realm().deals
      for k = #deals, 1, -1 do if deals[k].id == id then table.remove(deals, k) end end
      fixed = fixed + 1
    end
  end
  S.suspects = nil
  NS.realm().fixedAt, NS.realm().fixed = NS.now(), fixed
  return fixed
end
function S.store(by, deals, full)
  local t, n = NS.now(), 0
  if not full and S.reconciling then
    S.reconciling = nil
    local fixed = S.reconcile(by)
    S.busy, S.done, S.total = nil, 0, 0
    NS.emit("LG_SCAN_DONE", "checked", fixed)
    NS.emit("LG_PRICES")
    return
  end
  local suspects = {}
  for id, b in pairs(by) do
    NS.P.add(id, full and NS.P.market(b.list) or nil, b.lo, b.q, b.n, full, t, b.link)
    NS.wantVendor(id) -- (2.16.0) the game's vendor price for everything seen, loaded in the background
    if full and b.lo and type(id) == "number" and b.ones == b.n and S.stackOf(id) > 1 then suspects[id] = b.lo end
    n = n + 1
  end
  if full then
    -- (2.13.0) what sold since the last full scan (items whose prices are still being checked are left out)
    NS.P.sales(by, t, suspects)
    local d = NS.realm()
    if type(LootGoblinCheckDB) ~= "table" then LootGoblinCheckDB = {} end
    LootGoblinCheckDB.replicateSample = S.sample
    if next(suspects) then
      S.suspects = suspects
      -- the quick scan that checks them, as soon as this one is done (no 15-minute wait for a quick scan)
      NS.later(0.5, function()
        if S.suspects and NS.ahOpen and not S.busy then S.reconciling = true; S.quick() end
      end)
    end
    d.suspects = 0
    for _ in pairs(suspects) do d.suspects = d.suspects + 1 end
  end
  if full then
    -- (2.11.1) drop vendor flips the market says can't be real (S.vendorDoubt), and (2.13.1) those the game's own
    -- vendor price says aren't flips (S.confirmVendor); ones the game hasn't loaded yet wait, hidden
    for k = #deals, 1, -1 do
      local d = deals[k]
      if d.kind == "vendor" and (S.vendorDoubt(d, by[d.id]) or S.confirmVendor(d) == false) then table.remove(deals, k) end
    end
    table.sort(deals, function(a, b) return a.profit > b.profit end)
    local keep = {}
    for k = 1, math.min(300, #deals) do keep[k] = deals[k] end
    NS.realm().deals = keep
    NS.realm().dealsAt = t
  end
  finish(full and "full" or "quick", n)
end
NS.on("REPLICATE_ITEM_LIST_UPDATE", function()
  -- the event can come more than once (item names loading); the listings are all there the first time
  if S.busy ~= "full" or S.replicated then return end
  S.replicated = true
  S.readReplicate()
end)

-- ---------------------------------------------------------------- quick scan
function S.canQuick()
  if S.busy then return false, "a scan is already running" end
  if not AH("SendBrowseQuery") then return false, "this client has no auction house browse search" end
  if not NS.ahOpen then return false, "open the auction house first" end
  return true
end
function S.quick()
  local ok, why = S.canQuick()
  if not ok then S.reconciling = nil; return false, why end
  S.busy, S.done, S.total = "quick", 0, 0
  progress(0, 0)
  NS.V(AH("SendBrowseQuery"), {searchString = "", sorts = priceSort(), filters = {}, itemClassFilters = {}})
  return true
end
local function quickMore()
  if S.busy ~= "quick" then return end
  local res = NS.V(AH("GetBrowseResults")) or {}
  progress(#res, #res)
  if NS.V(AH("HasFullBrowseResults")) or not AH("RequestMoreBrowseResults") then
    local by = {}
    for _, r in ipairs(res) do
      local id = r.itemKey and NS.keyOf(r.itemKey)
      if id ~= nil and type(r.minPrice) == "number" then
        local b = by[id]
        if not b then by[id] = {lo = r.minPrice, q = r.totalQuantity or 0, n = nil}
        else b.lo = math.min(b.lo, r.minPrice); b.q = b.q + (r.totalQuantity or 0) end
      end
    end
    S.store(by, nil, false)
    return
  end
  local ready = AH("IsThrottledMessageSystemReady")
  if ready and not NS.V(ready) then S.waiting = true; return end
  NS.V(AH("RequestMoreBrowseResults"))
end
NS.on("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", quickMore)
NS.on("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", quickMore)
NS.on("AUCTION_HOUSE_THROTTLED_SYSTEM_READY", function()
  if S.waiting then S.waiting = nil; quickMore() end
  NS.emit("LG_THROTTLE_READY")
end)
-- closing the auction house ends a scan that's still running (what was read so far is dropped)
NS.on("AUCTION_HOUSE_CLOSED", function()
  if S.busy then S.busy, S.done, S.total, S.waiting = nil, 0, 0, nil; NS.emit("LG_SCAN_DONE", "stopped", 0) end
end)

-- ---------------------------------------------------------------- one item's live listings
-- S.search(itemKey, cb): cb({lowest = other sellers' lowest unit price, mine = your lowest, q = quantity, n = auctions})
S.pending = {}
function S.search(key, cb)
  if not (NS.ahOpen and AH("SendSearchQuery")) then return false, "open the auction house first" end
  if type(key) == "number" then key = NS.V(AH("MakeItemKey"), key) or {itemID = key, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0} end
  if type(key) ~= "table" or not key.itemID then return false, "no such item" end
  S.pending[key.itemID] = {key = key, cb = cb}
  NS.V(AH("SendSearchQuery"), key, priceSort(), true)
  return true
end
-- (2.18.0) is this bidder you? The game names an auction's highest bidder by GUID
function S.isMe(guid)
  if guid == nil or guid == "" then return false end
  local mine = NS.V(rawget(_G, "UnitGUID"), "player")
  return mine ~= nil and guid == mine
end
local function answer(id, read, commodity)
  local p = S.pending[id]
  if not p then return end
  S.pending[id] = nil
  local out = {lowest = nil, mine = nil, q = 0, n = 0, rows = {}, commodity = commodity}
  for _, r in ipairs(read(p.key)) do
    table.insert(out.rows, r)
    out.q, out.n = out.q + (r.q or 1), out.n + 1
    -- (2.18.0) a bid-only auction has no buyout: it's listed, but it isn't anyone's lowest price
    if r.bidOnly then
    elseif r.mine then
      if not out.mine or r.u < out.mine then out.mine = r.u end
    elseif not out.lowest or r.u < out.lowest then out.lowest = r.u end
  end
  table.sort(out.rows, function(a, b) return a.u < b.u end)
  if out.lowest then NS.P.saw(NS.keyOf(p.key) or id, out.lowest, out.q) end
  if p.cb then pcall(p.cb, out) end
  NS.emit("LG_SEARCH", id, out)
end
NS.on("COMMODITY_SEARCH_RESULTS_UPDATED", function(id)
  answer(id, function()
    local rows = {}
    local n = NS.V(AH("GetNumCommoditySearchResults"), id) or 0
    for i = 1, n do
      local r = NS.V(AH("GetCommoditySearchResultInfo"), id, i)
      if r and r.unitPrice then
        table.insert(rows, {u = r.unitPrice, q = r.quantity or 1, mine = (r.numOwnerItems or 0) > 0 or r.containsOwnerItem})
      end
    end
    return rows
  end, true)
end)
NS.on("ITEM_SEARCH_RESULTS_UPDATED", function(key)
  local id = type(key) == "table" and key.itemID
  if not id then return end
  answer(id, function(k)
    local rows = {}
    local n = NS.V(AH("GetNumItemSearchResults"), k) or 0
    local seen = {n = 0, minBid = 0, bidder = 0}
    S.bidSeen = seen
    for i = 1, n do
      local r = NS.V(AH("GetItemSearchResultInfo"), k, i)
      local q = r and (r.quantity or 1) or 1
      if r then seen.n = seen.n + 1; if r.minBid then seen.minBid = seen.minBid + 1 end; if r.bidder then seen.bidder = seen.bidder + 1 end end
      -- (2.18.0) bids: the least the next bid can be (minBid), the bid on it now (bidAmount) and whether it's yours
      -- (bidder against your GUID). An auction with only a bid (no buyout) is listed too, priced by its next bid.
      if r and (r.buyoutAmount or r.minBid) then
        local each = r.buyoutAmount or r.minBid
        table.insert(rows, {u = math.floor(each / math.max(1, q) + 0.5), q = q, mine = r.containsOwnerItem,
          auctionID = r.auctionID, buyout = r.buyoutAmount, minBid = r.minBid, bid = r.bidAmount,
          myBid = S.isMe(r.bidder), bidOnly = r.buyoutAmount == nil or nil})
      end
    end
    return rows
  end)
end)

-- ---------------------------------------------------------------- show an item in the game's auction house
-- puts its name in the Buy tab's search box and searches (the game's own window does the buying)
function NS.findInAH(name)
  local f = rawget(_G, "AuctionHouseFrame")
  if not (NS.ahOpen and f) then return false, "open the auction house first" end
  -- (2.0.0) when Loot Goblin is the auction house, Browse searches for it
  if NS.ui and NS.ui.mode == "own" and NS.browse then
    NS.ui.open("browse")
    return NS.browse.search(name)
  end
  local mode = rawget(_G, "AuctionHouseFrameDisplayMode")
  if mode and mode.Buy and f.SetDisplayMode then pcall(f.SetDisplayMode, f, mode.Buy) end
  local bar = f.SearchBar
  if not (bar and bar.SetSearchText and bar.StartSearch) then return false, "the auction house search box isn't there" end
  pcall(bar.SetSearchText, bar, name)
  pcall(bar.StartSearch, bar)
  return true
end

-- ---------------------------------------------------------------- buying (1.4.0)
-- Two clicks a buy, because the game only buys on a click:
--  * Stackable goods (commodities): the first click asks the game for the exact price of that many
--    (StartCommoditiesPurchase); the button then shows the total, and the second click confirms it.
--  * Everything else: the first click looks up the item's live listings and picks the cheapest auction not yours;
--    the second click buys it out (PlaceBid at its buyout).
-- A price that went up more than 10% since the scan is shown in red before you confirm. Closing the auction house,
-- Cancel, or picking another deal drops it. The purchase reaches the Ledger with the auction house's mail.
local B = {}
NS.buy = B
function B.isCommodity(id, d)
  if d and d.commodity ~= nil then return d.commodity end
  local gi = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local stack = select(8, NS.V(gi, NS.baseId(id)))
  return type(stack) == "number" and stack > 1
end
function B.reset(why)
  local st = B.state
  B.state = nil
  if st and st.kind == "commodity" and st.step ~= "check" then NS.V(AH("CancelCommoditiesPurchase")) end
  if why then NS.say(why) end
  NS.emit("LG_BUY")
end
-- first click: d is a deal ({id, u, q}); returns false and why when it can't start
function B.start(d)
  if not NS.ahOpen then return false, "open the auction house first" end
  if not d then return false, "pick a deal first" end
  if B.state then B.reset() end
  local id = NS.baseId(d.id)
  if d.queue and #d.queue > 0 then
    -- (2.6.0) several auctions picked on Browse: one Confirm click each (the game buys one per click)
    local a = d.queue[1]
    local sum = 0
    for _, x in ipairs(d.queue) do sum = sum + x.buyout end
    B.state = {deal = d, kind = "item", step = "confirm", id = id, q = a.q or 1, auctionID = a.auctionID, unit = a.u, total = a.buyout,
      queue = d.queue, i = 1, sum = sum, spent = 0, got = 0}
    NS.emit("LG_BUY")
    return true
  end
  if d.bid then
    -- (2.18.0) a bid on one auction picked on Browse: the first click shows the bid, the second places it
    B.state = {deal = d, kind = "bid", step = "confirm", id = id, q = d.q or 1, auctionID = d.auctionID, unit = d.u, total = d.bid}
    NS.emit("LG_BUY")
    return true
  end
  if d.auctionID and d.buyout then
    -- (2.0.0) an auction picked on Browse: its listing is live already, so the first click goes straight to Confirm
    B.state = {deal = d, kind = "item", step = "confirm", id = id, q = d.q or 1, auctionID = d.auctionID, unit = d.u, total = d.buyout}
    NS.emit("LG_BUY")
    return true
  end
  if B.isCommodity(d.id, d) then
    if not AH("StartCommoditiesPurchase") then return false, "this client can't buy from here" end
    B.state = {deal = d, kind = "commodity", step = "check", id = id, q = d.q}
    NS.V(AH("StartCommoditiesPurchase"), id, d.q)
  else
    B.state = {deal = d, kind = "item", step = "check", id = id, q = 1}
    local ok, why = S.search(type(d.id) == "string" and {itemID = id, itemSuffix = tonumber(d.id:match(":(%-?%d+)$")) or 0, itemLevel = 0, battlePetSpeciesID = 0} or id,
      function(res)
        local st = B.state
        if not st or st.deal ~= d then return end
        for _, r in ipairs(res.rows) do
          if not r.mine and r.auctionID and r.buyout then st.auctionID, st.unit, st.total = r.auctionID, r.u, r.buyout; break end
        end
        if st.auctionID then st.step = "confirm" else B.reset("it's gone: nobody else has one listed now") end
        NS.emit("LG_BUY")
      end)
    if not ok then B.state = nil; return false, why end
  end
  NS.emit("LG_BUY")
  return true
end
NS.on("COMMODITY_PRICE_UPDATED", function(unit, total)
  local st = B.state
  if not (st and st.kind == "commodity") then return end
  st.unit, st.total, st.step = unit, total, "confirm"
  NS.emit("LG_BUY")
end)
NS.on("COMMODITY_PRICE_UNAVAILABLE", function() if B.state and B.state.kind == "commodity" then B.reset("not enough listed at that price any more") end end)
-- the price went up more than 10% from the deal's
function B.dearer()
  local st = B.state
  return st and st.unit and st.deal.u and st.unit > st.deal.u * 1.1 or false
end
-- second click
function B.confirm()
  local st = B.state
  if not (st and st.step == "confirm") then return false, "check the price first" end
  if not NS.ahOpen then B.reset(); return false, "open the auction house first" end
  st.step = "buying"
  local ok, err
  if st.kind == "commodity" then ok, err = pcall(AH("ConfirmCommoditiesPurchase"), st.id, st.q)
  else ok, err = pcall(AH("PlaceBid"), st.auctionID, st.total) end
  if ok and st.kind == "bid" then
    -- (2.18.0) the game confirms a bid with BID_ADDED (or, for a bid at the buyout, AUCTION_HOUSE_PURCHASE_COMPLETED);
    -- a client that says neither mustn't leave the button on Bidding... for good
    NS.later(10, function() if B.state == st and st.step == "buying" then B.state = nil; NS.emit("LG_BUY"); NS.emit("LG_BOUGHT", st.deal) end end)
  end
  if not ok then B.reset("the game refused the purchase: " .. tostring(err)); return false end
  NS.emit("LG_BUY")
  return true
end
local function bought()
  local st = B.state
  if not st then return end
  if st.queue then
    st.spent, st.got = st.spent + st.total, st.got + (st.q or 1)
    local nx = st.queue[st.i + 1]
    if nx then
      -- (2.6.0) the next picked auction waits for its own Confirm click
      st.i = st.i + 1
      st.auctionID, st.unit, st.total, st.q, st.step = nx.auctionID, nx.u, nx.buyout, nx.q or 1, "confirm"
      NS.say(string.format("bought %d of %d for %s; Confirm buys the next.", st.i - 1, #st.queue, NS.money(st.spent)))
      NS.emit("LG_BUY")
      return
    end
    B.state = nil
    NS.say(string.format("bought %d auctions (%d %s) for %s.", #st.queue, st.got, (NS.item(st.id)), NS.money(st.spent)))
    NS.emit("LG_BUY")
    NS.emit("LG_BOUGHT", st.deal)
    return
  end
  if st.kind == "bid" then
    B.state = nil
    NS.say(string.format("you bid %s on %s%s. If someone bids more, the auction house mails your gold back.",
      NS.money(st.total), st.q > 1 and (st.q .. " ") or "", (NS.item(st.id))))
    NS.emit("LG_BUY")
    NS.emit("LG_BOUGHT", st.deal)
    return
  end
  local deals = NS.realm().deals
  for i = #deals, 1, -1 do if deals[i] == st.deal then table.remove(deals, i) end end
  B.state = nil
  NS.say(string.format("bought %d %s for %s.", st.q, (NS.item(st.id)), NS.money(st.total)))
  NS.emit("LG_BUY")
  NS.emit("LG_BOUGHT", st.deal)
end
NS.on("COMMODITY_PURCHASE_SUCCEEDED", function() if B.state and B.state.kind == "commodity" then bought() end end)
NS.on("COMMODITY_PURCHASE_FAILED", function() if B.state and B.state.kind == "commodity" then B.reset("the purchase failed: someone may have bought them first") end end)
NS.on("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auctionID)
  local st = B.state
  if st and (st.kind == "item" or st.kind == "bid") and (auctionID == nil or auctionID == st.auctionID) then bought() end
end)
NS.on("BID_ADDED", function()
  local st = B.state
  if st and st.kind == "bid" and st.step == "buying" then bought() end
end)
NS.on("AUCTION_HOUSE_CLOSED", function() if B.state then B.state = nil; NS.emit("LG_BUY") end end)
