-- Leon's Loot Goblin: reading the auction house. WoW: Forever runs the modern auction house (C_AuctionHouse).
--  * Full scan: C_AuctionHouse.ReplicateItems hands over every auction at once. The game allows it once every
--    15 minutes. Every listing is read (a few thousand a frame, so the game doesn't freeze), deals are picked out
--    against the Goblin value from before this scan, then each item's day record is updated (Prices.lua).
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
    local what = S.busy == "full" and "Full scan" or "Quick scan"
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
-- deal rules: a listing is a deal when it's at or under dealPct of the Goblin value and brings at least dealMin after
-- the cut, or when a vendor pays more for it than it costs (a vendor flip)
function S.dealOf(id, unit, qty)
  local cfg = NS.cfg()
  local v = NS.P.value(id)
  local vendor = S.vc[id]
  if not vendor then vendor = select(4, NS.item(id)) or 0; S.vc[id] = vendor end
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
-- read every listing; split over frames, CHUNK at a time
function S.readReplicate()
  local num = NS.V(AH("GetNumReplicateItems")) or 0
  local info = AH("GetReplicateItemInfo")
  local self = me()
  local by, deals = {}, {}
  S.vc, S.dv = {}, {} -- vendor prices and disenchant values, looked up once per item per scan
  progress(0, num)
  local i = 0
  local function step()
    local stop = math.min(num, i + S.CHUNK)
    while i < stop do
      -- name, texture, count, quality, usable, level, levelType, minBid, minIncrement, buyout, bidAmount, highBidder,
      -- bidder, owner, ownerFull, saleStatus, itemID, hasAllInfo (index counts from 0)
      local _, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, id = NS.V(info, i)
      count = (type(count) == "number" and count > 0) and count or 1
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
          table.insert(b.list, {unit, count})
          b.q, b.n = b.q + count, b.n + 1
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
function S.store(by, deals, full)
  local t, n = NS.now(), 0
  for id, b in pairs(by) do
    NS.P.add(id, full and NS.P.market(b.list) or nil, b.lo, b.q, b.n, full, t, b.link)
    n = n + 1
  end
  if full then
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
  if not ok then return false, why end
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
local function answer(id, read)
  local p = S.pending[id]
  if not p then return end
  S.pending[id] = nil
  local out = {lowest = nil, mine = nil, q = 0, n = 0}
  for _, r in ipairs(read(p.key)) do
    out.q, out.n = out.q + (r.q or 1), out.n + 1
    if r.mine then
      if not out.mine or r.u < out.mine then out.mine = r.u end
    elseif not out.lowest or r.u < out.lowest then out.lowest = r.u end
  end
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
  end)
end)
NS.on("ITEM_SEARCH_RESULTS_UPDATED", function(key)
  local id = type(key) == "table" and key.itemID
  if not id then return end
  answer(id, function(k)
    local rows = {}
    local n = NS.V(AH("GetNumItemSearchResults"), k) or 0
    for i = 1, n do
      local r = NS.V(AH("GetItemSearchResultInfo"), k, i)
      local q = r and (r.quantity or 1) or 1
      if r and r.buyoutAmount then
        table.insert(rows, {u = math.floor(r.buyoutAmount / math.max(1, q) + 0.5), q = q, mine = r.containsOwnerItem})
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
  local mode = rawget(_G, "AuctionHouseFrameDisplayMode")
  if mode and mode.Buy and f.SetDisplayMode then pcall(f.SetDisplayMode, f, mode.Buy) end
  local bar = f.SearchBar
  if not (bar and bar.SetSearchText and bar.StartSearch) then return false, "the auction house search box isn't there" end
  pcall(bar.SetSearchText, bar, name)
  pcall(bar.StartSearch, bar)
  return true
end
