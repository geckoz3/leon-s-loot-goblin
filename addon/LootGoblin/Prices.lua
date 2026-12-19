-- Leon's Loot Goblin: the price engine. Scans (Scan.lua) hand it what was listed; it keeps one record per item per day
-- and works out two prices: Goblin's haul and Snatch at.
--
-- (2.0.2) A day's market price is that day's lowest normal price: the cheapest listing by other sellers, setting aside
-- listings under half the median price (deals and mistakes). Your own auctions don't count. One scan a day: that
-- scan's lowest; more: their average.
-- (2.13.0) Two prices, from the last 14 days, each day back counting 0.8 times the day after it:
--  * Sell at: what the item really sells for. A full scan is compared with the one before it (4 hours apart at most):
--    a listing by someone else that's gone, with no cheaper listing left behind it, most likely sold (P.sales). Your
--    own sales from the Ledger count too. With 3 sales or more it's their weighted median; with fewer, it's the
--    weighted median of the days' market prices (the asking price).
--  * Buy at: the price it drops to on a cheap day: the low quarter of the days' market prices.
-- (2.15.0) Renamed: Sell at is Goblin worth (Goblin's haul from 2.17.1), and Buy at is Snatch at, which is now your deal line (Settings) of
--  Goblin's haul: buy at or under it and reselling at Goblin's haul leaves a good profit after the 5% cut.
--  Days with more listings count more, days with only a quick scan count half, and with 3 days or more a day over
--  3 times (or under a third of) the usual price is set aside. A price resting on one day or a thin market is rough;
--  one whose newest day is over 3 days old is stale.
local _, NS = ...
NS = NS or {}
local P = {SPAN = 14, KEEP = 90, DECAY = 0.8, CUT = 0.05, -- (2.3.0) 90 days kept, for the charts
  MINSALES = 3, SALEGAP = 4 * 3600, SALEMAX = 40, STALE = 3} -- (2.13.0) the two prices
NS.P = P
-- the plain median of a list of numbers (sorts it)
local function median(t)
  if #t == 0 then return nil end
  table.sort(t)
  local k = math.floor((#t + 1) / 2)
  return #t % 2 == 1 and t[k] or (t[k] + t[k + 1]) / 2
end
P.median = median
-- (2.13.0) the weighted quantile q (0.5: the weighted median) of {{value, weight}, ...} (sorts it)
local function quantile(pts, q)
  if #pts == 0 then return nil end
  table.sort(pts, function(a, b) return a[1] < b[1] end)
  local sum = 0
  for _, p in ipairs(pts) do sum = sum + p[2] end
  local need, acc = sum * q, 0
  for _, p in ipairs(pts) do
    acc = acc + p[2]
    if acc >= need then return p[1] end
  end
  return pts[#pts][1]
end
P.quantile = quantile

-- ---------------------------------------------------------------- one day's market price
-- list: {{unit price, quantity}, ...} in any order. Returns the market price (copper) or nil for an empty list.
function P.market(list)
  if type(list) ~= "table" or #list == 0 then return nil end
  local rows, others = {}, {}
  local total = 0
  for _, r in ipairs(list) do
    local u, q = tonumber(r[1]), tonumber(r[2]) or 1
    if u and u > 0 and q > 0 then
      table.insert(rows, {u, q})
      if not r[3] then table.insert(others, {u, q}) end
    end
  end
  -- (2.0.2) your own auctions don't set the price, unless they're all there is
  if #others > 0 then rows = others end
  for _, r in ipairs(rows) do total = total + r[2] end
  if total == 0 then return nil end
  table.sort(rows, function(a, b) return a[1] < b[1] end)
  -- the median by quantity; listings under half of it are deals or mistakes and are set aside
  local med, acc = rows[#rows][1], 0
  for _, r in ipairs(rows) do acc = acc + r[2]; if acc >= total / 2 then med = r[1]; break end end
  for _, r in ipairs(rows) do
    if r[1] >= med * 0.5 then return r[1] end
  end
  return rows[1][1]
end

-- ---------------------------------------------------------------- saved records
-- realm.items[id] = {d = {[day] = {market, lowest, quantity, listings, scans, full}}, lo, q, n, seen}
-- full is 1 when a full scan set the market price (a quick scan only knows the lowest, so it won't overwrite it)
function P.item(id, make)
  local items = NS.realm().items
  local it = items[id]
  if not it and make then it = {d = {}}; items[id] = it end
  return it
end
P.cache = {}
-- add what a scan saw for an item: market price (nil for a quick scan), the lowest other sellers ask, how many are
-- listed in all and in how many auctions; full = from a full scan
function P.add(id, market, lowest, qty, listings, full, t, link)
  if id == nil then return end
  t = t or NS.now()
  local it = P.item(id, true)
  local day = NS.day(t)
  local r = it.d[day]
  if not r then r = {}; it.d[day] = r end
  local m = market or lowest
  -- several scans in one day are averaged; a full scan replaces a quick one's guess, never the other way round
  local function blend() r[1] = math.floor((r[1] * r[5] + m) / (r[5] + 1) + 0.5); r[5] = r[5] + 1 end
  if m then
    if full then
      if r[6] and r[1] and r[5] then blend() else r[1], r[5], r[6] = m, 1, 1 end
    elseif not r[6] then
      if r[1] and r[5] then blend() else r[1], r[5] = m, 1 end
    end
  end
  if lowest then r[2] = lowest end
  if qty then r[3] = qty end
  if listings then r[4] = listings end
  it.lo, it.q, it.n, it.seen = lowest or it.lo, qty or it.q, listings or it.n, t
  if link and type(id) == "string" then it.link = link end
  P.point(it, t, m, lowest, qty)
  P.cache[id] = nil
end
-- (2.7.0) the last 24 hours, for the 24 hours chart: it.h = {{time, market, lowest, quantity}, ...}, oldest first,
-- one point an hour (a later scan in the same hour replaces it), nothing older than 25 hours
function P.point(it, t, m, lowest, qty)
  local h = it.h
  if not h then h = {}; it.h = h end
  local hr = math.floor(t / 3600)
  -- points stay in time order; a scan of an hour that already has a point replaces it if it's later
  local at = #h + 1
  for i = #h, 1, -1 do
    local ph = math.floor(h[i][1] / 3600)
    if ph == hr then
      local p = h[i]
      if t >= p[1] then p[1], p[2], p[3], p[4] = t, m or p[2], lowest or p[3], qty or p[4] end
      return
    elseif ph < hr then at = i + 1; break
    else at = i end
  end
  table.insert(h, at, {t, m, lowest, qty})
  local now = NS.now()
  while h[1] and h[1][1] < now - 25 * 3600 do table.remove(h, 1) end
end
-- one live search (Sell page) saw this lowest price: today's lowest, nothing else
function P.saw(id, lowest, qty)
  local it = P.item(id, true)
  local r = it.d[NS.day()]
  if not r then r = {}; it.d[NS.day()] = r end
  r[2] = lowest
  if qty then r[3] = qty end
  it.lo, it.seen = lowest, NS.now()
  if qty then it.q = qty end
  P.point(it, NS.now(), nil, lowest, qty)
  P.cache[id] = nil
end
-- forget days past KEEP (at login)
function P.prune()
  local cut = NS.day() - P.KEEP
  local n = 0
  for id, it in pairs(NS.realm().items) do
    local any = false
    for d in pairs(it.d or {}) do if d < cut then it.d[d] = nil else any = true end end
    for d in pairs(it.s or {}) do if d < cut then it.s[d] = nil else any = true end end
    if it.s and next(it.s) == nil then it.s = nil end
    local h, old = it.h, NS.now() - 25 * 3600
    while h and h[1] and h[1][1] < old do table.remove(h, 1) end
    if h and #h == 0 then it.h = nil end
    if not any then NS.realm().items[id] = nil; n = n + 1 end
  end
  P.cache = {}
  return n
end

-- ---------------------------------------------------------------- (2.13.0) sales
-- one sale seen: u copper each, q of them, at time t (default now). Kept per day, SALEMAX a day at most.
function P.sale(id, u, q, t)
  u = tonumber(u)
  if id == nil or not u or u <= 0 then return end
  local it = P.item(id, true)
  it.s = it.s or {}
  local day = NS.day(t or NS.now())
  local list = it.s[day]
  if not list then list = {}; it.s[day] = list end
  if #list >= P.SALEMAX then table.remove(list, 1) end
  table.insert(list, {math.floor(u + 0.5), tonumber(q) or 1})
  P.cache[id] = nil
end
local function sig(u, c, o) return u .. ":" .. c .. ":" .. (type(o) == "string" and o or "") end
-- A full scan's listings by other sellers: {[key] = {[unit:count:seller] = how many}}. by is Scan.lua's
-- {[key] = {list = {{unit, count, mine, seller}, ...}}}; skip names keys to leave out (prices still being checked).
function P.snapshot(by, skip)
  local out, n = {}, 0
  for k, b in pairs(by or {}) do
    if not (skip and skip[k]) then
      local m
      for _, r in ipairs(b.list or {}) do
        if not r[3] and tonumber(r[1]) then
          m = m or {}
          local s = sig(r[1], tonumber(r[2]) or 1, r[4])
          m[s] = (m[s] or 0) + 1; n = n + 1
        end
      end
      if m then out[k] = m end
    end
  end
  return out, n
end
-- Compare a full scan with the one before it and count what sold: a listing by someone else that's gone (same seller,
-- price and stack size), when no cheaper listing of that item stayed up (buyers take the cheapest first; a dear one
-- that's gone more likely ran out or was taken back). Only when the scans are SALEGAP apart at most and the new one
-- read at least half as many listings (a cut-short scan would look like a sell-out). Saves this scan for the next.
-- Returns how many sales it counted.
function P.sales(by, t, skip)
  local realm = NS.realm()
  t = t or NS.now()
  local prev = realm.snap
  local now, total = P.snapshot(by, skip)
  realm.snap = {t = t, by = now, n = total}
  if type(prev) ~= "table" or type(prev.by) ~= "table" or not prev.t then return 0 end
  if t <= prev.t or t - prev.t > P.SALEGAP or total < (prev.n or 0) / 2 then return 0 end
  local n = 0
  for k, old in pairs(prev.by) do
    if not (skip and skip[k]) then
      local new = now[k] or {}
      local stay
      for s, c in pairs(old) do
        if (new[s] or 0) > 0 then
          local u = tonumber(s:match("^(%d+)"))
          if u and (not stay or u < stay) then stay = u end
        end
      end
      for s, c in pairs(old) do
        local gone = c - (new[s] or 0)
        if gone > 0 then
          local u, q = s:match("^(%d+):(%d+)")
          u, q = tonumber(u), tonumber(q)
          if u and (not stay or u <= stay * 1.05) then
            for _ = 1, math.min(gone, P.SALEMAX) do P.sale(k, u, q, t) end
            n = n + gone
          end
        end
      end
    end
  end
  realm.salesAt, realm.salesSeen = t, n
  return n
end

-- ---------------------------------------------------------------- (2.13.0) Snatch at and Goblin's haul
-- how much one day's record counts: 0.8 for each day back, more listings more (up to 5 times), a quick scan's half
function P.weight(r, age)
  local n = tonumber(r[4]) or 1
  local w = P.DECAY ^ age * math.min(5, math.sqrt(math.max(1, n)))
  if not r[6] then w = w * 0.5 end
  return w
end
-- everything worked out for an item, cached until its records change:
-- {sell, buy, ask (the asking price), days (days it rests on), sales (sales seen), fromSales, newest (day)}
function P.calc(id)
  local c = P.cache[id]
  if c then return c end
  c = {days = 0, sales = 0}
  P.cache[id] = c
  local it = P.item(id)
  if not it then return c end
  local today = NS.day()
  local rows, vals = {}, {}
  for d, r in pairs(it.d or {}) do
    local age = today - d
    if type(r) == "table" and r[1] and age >= 0 and age < P.SPAN then
      table.insert(rows, {r[1], P.weight(r, age), d}); table.insert(vals, r[1])
    end
  end
  -- with 3 days or more, a day far off the usual (over 3 times, or under a third) is a bad scan
  local med = #vals >= 3 and median(vals) or nil
  local ask = {}
  for _, p in ipairs(rows) do
    if not med or (p[1] <= med * 3 and p[1] >= med / 3) then
      table.insert(ask, {p[1], p[2]})
      if not c.newest or p[3] > c.newest then c.newest = p[3] end
    end
  end
  c.days = #ask
  c.ask = quantile(ask, 0.5)
  -- sales: each counts by how many it was (up to 20) and 0.8 for each day back
  local sp = {}
  for d, list in pairs(it.s or {}) do
    local age = today - d
    if type(list) == "table" and age >= 0 and age < P.SPAN then
      for _, x in ipairs(list) do
        local u, q = tonumber(x[1]), tonumber(x[2]) or 1
        if u and u > 0 then table.insert(sp, {u, P.DECAY ^ age * math.min(math.max(q, 1), 20)}) end
        if u and u > 0 and (not c.newest or d > c.newest) then c.newest = d end
      end
    end
  end
  c.sales = #sp
  if #sp >= P.MINSALES then
    local v = quantile(sp, 0.5)
    -- sales far off what it's listed for (over 3 times or under a third) are set aside: the asking price leads
    if not c.ask or (v <= c.ask * 3 and v >= c.ask / 3) then c.sell, c.fromSales = v, true end
  end
  c.sell = c.sell or c.ask
  return c
end
-- Goblin's haul (what it really sells for) and how many days of scans it rests on. Every caller of the old single price
-- (Deals, the Sell floor, disenchant worth, the public API) gets Goblin's haul.
function P.value(id)
  local c = P.calc(id)
  return c.sell, c.days
end
P.sell = P.value
-- (2.15.0) Snatch at: your deal line (Settings, dealPct) of Goblin's haul. Buy it at or under it, resell at Goblin's haul,
-- and the profit after the cut is good: at 80%, about 19%. Not cached: it follows the setting.
function P.snatch(v)
  if not v then return nil end
  return math.floor(v * (NS.cfg().dealPct or 70) / 100)
end
function P.buy(id) return P.snatch(P.calc(id).sell) end
P.worth = P.value
-- percent change: the last 3 days' average market price against the 11 days before; nil without enough of both
function P.trend(id)
  local it = P.item(id)
  if not it then return nil end
  local today = NS.day()
  local a, an, b, bn = 0, 0, 0, 0
  for d, r in pairs(it.d) do
    local age = today - d
    if r[1] then
      if age >= 0 and age < 3 then a = a + r[1]; an = an + 1
      elseif age >= 3 and age < P.SPAN then b = b + r[1]; bn = bn + 1 end
    end
  end
  if an == 0 or bn < 2 or b == 0 then return nil end
  return math.floor(((a / an) / (b / bn) - 1) * 100 + 0.5)
end
-- everything the tooltip and pages show for an item
-- (2.13.0) value is Goblin's haul (as before, the one price); buy, sell, ask, sales, fromSales; rough when it rests on one
-- day or a thin market (under 3 listings), stale (days old) when its newest data is over STALE days old
function P.info(id)
  local it = P.item(id) or {}
  local c = P.calc(id)
  local age = c.newest and (NS.day() - c.newest) or nil
  local rough = (c.sell ~= nil) and not c.fromSales and (c.days <= 1 or (it.n ~= nil and it.n < 3)) or false
  return {value = c.sell, days = c.days, lo = it.lo, q = it.q, n = it.n, seen = it.seen, trend = P.trend(id),
    buy = P.snatch(c.sell), sell = c.sell, ask = c.ask, sales = c.sales, fromSales = c.fromSales or false, rough = rough,
    stale = (age and age > P.STALE) and age or nil}
end
-- a short grey note for a price: "rough", "5 days old", or "" (both: the age)
function P.note(i)
  if i.stale then return NS.C.grey .. "  " .. i.stale .. " days old|r" end
  if i.rough then return NS.C.grey .. "  rough|r" end
  return ""
end
-- what an item would bring at auction after the cut: Goblin's haul less 5%
function P.net(v) return v and math.floor(v * (1 - P.CUT)) or nil end
-- how many items have a price now
function P.count()
  local n = 0
  for id in pairs(NS.realm().items) do if P.value(id) then n = n + 1 end end
  return n
end
-- the biggest movers: {{id, trend, value}, ...}, up first then down, at least 3 days of data and worth at least 1s
function P.movers(max)
  local up, down = {}, {}
  for id in pairs(NS.realm().items) do
    local t = P.trend(id)
    local v = P.value(id)
    if t and v and v >= 100 and t ~= 0 then table.insert(t > 0 and up or down, {id, t, v}) end
  end
  table.sort(up, function(a, b) return a[2] > b[2] end)
  table.sort(down, function(a, b) return a[2] < b[2] end)
  local out = {}
  for i = 1, math.min(max or 5, #up) do table.insert(out, up[i]) end
  for i = 1, math.min(max or 5, #down) do table.insert(out, down[i]) end
  return out
end

-- (2.0.2) prices saved before 2.0.2 averaged the cheapest 15-30% of listings: each day becomes its lowest price, once
function P.migrateLowest()
  local d = NS.DB()
  if d.marketLowest then return 0 end
  local n = 0
  for _, realm in pairs(d.realms or {}) do
    for _, it in pairs(type(realm) == "table" and realm.items or {}) do
      for _, r in pairs(type(it) == "table" and it.d or {}) do
        if type(r) == "table" and type(r[2]) == "number" and r[2] > 0 then r[1] = r[2]; n = n + 1 end
      end
    end
  end
  d.marketLowest = true
  P.cache = {}
  return n
end
NS.on("LG_LOADED", function() P.migrateLowest(); P.prune() end)

-- ---------------------------------------------------------------- (2.3.0) charts
-- "Dec 18" for a day number
function NS.dayLabel(d)
  local f = date or (os and os.date)
  return f and f("%b %d", d * 86400 + 43200) or ("day " .. d)
end
-- the last `days` days, oldest first: their day numbers and labels
function P.days(days)
  local today, out, labels = NS.day(), {}, {}
  for i = days - 1, 0, -1 do table.insert(out, today - i); table.insert(labels, NS.dayLabel(today - i)) end
  return out, labels
end
-- (2.7.0) what a chart's points are: `days` days, or for days == 1 the last 24 hours, hour by hour (the current
-- hour last). Returns the slots (day numbers, or hour numbers: time / 3600), their labels, and whether hourly.
function P.slots(days)
  if days ~= 1 then local ds, labels = P.days(days); return ds, labels, false end
  local h0 = math.floor(NS.now() / 3600) - 23
  local f = date or (os and os.date)
  local out, labels = {}, {}
  for i = 0, 23 do
    table.insert(out, h0 + i)
    table.insert(labels, f and f("%H:00", (h0 + i) * 3600) or ((h0 + i) % 24 .. ":00"))
  end
  return out, labels, true
end
-- one item's records in those slots ({market, lowest, quantity} or nil each)
function P.recs(it, slots, hourly)
  local out = {}
  if not it then return out end
  if not hourly then
    for i, d in ipairs(slots) do out[i] = it.d[d] end
    return out
  end
  local first = slots[1]
  for _, p in ipairs(it.h or {}) do
    local i = math.floor(p[1] / 3600) - first + 1
    if i >= 1 and i <= #slots then out[i] = {p[2] or p[3], p[3], p[4]} end
  end
  return out
end
-- one item over the last `days` days (1: the last 24 hours): market price, lowest, how many listed (nil without a scan)
function P.series(key, days)
  local slots, labels, hourly = P.slots(days)
  local rec = P.recs(P.item(key), slots, hourly)
  local m, lo, q = {}, {}, {}
  for i = 1, #slots do
    local r = rec[i]
    m[i], lo[i], q[i] = r and r[1] or nil, r and r[2] or nil, r and r[3] or nil
  end
  return m, lo, q, labels
end
-- a price index for many items (the whole market, or those keep(id) says yes to): each item's price against its own
-- usual price (its median over the range), the median of those each day, scaled to 100 on the range's first day with
-- one. Items need prices on 2 days or more; a day needs 3 such items. Also each day's total listed and items seen.
function P.index(keep, days)
  local ds, labels, hourly = P.slots(days)
  local ratios, listed, seen = {}, {}, {}
  for i = 1, #ds do ratios[i], listed[i], seen[i] = {}, 0, 0 end
  for key, it in pairs(NS.realm().items) do
    if type(key) == "number" and (not keep or keep(key)) then
      local rec = P.recs(it, ds, hourly)
      local vals = {}
      for i = 1, #ds do local r = rec[i]; if r and r[1] then table.insert(vals, r[1]) end end
      local base = #vals >= 2 and median(vals) or nil
      for i = 1, #ds do
        local r = rec[i]
        if r then
          if r[3] then listed[i] = listed[i] + r[3] end
          seen[i] = seen[i] + 1
          if base and base > 0 and r[1] then table.insert(ratios[i], r[1] / base) end
        end
      end
    end
  end
  local idx, first = {}, nil
  for i = 1, #ds do
    local m = #ratios[i] >= 3 and median(ratios[i]) or nil
    if m and not first then first = m end
    idx[i] = m and first and (m / first * 100) or nil
    if listed[i] == 0 and seen[i] == 0 then listed[i] = nil end
  end
  return idx, listed, labels, seen
end

-- ---------------------------------------------------------------- public API (other addons, read only)
-- LootGoblin.API.v1.GetPrice(caller, itemID) -> Goblin's haul in copper (what it really sells for), or nil
-- LootGoblin.API.v1.GetLowest(caller, itemID) -> lowest price at the last scan and how many days ago, or nil
-- LootGoblin.API.v1.GetInfo(caller, itemID) -> a copy of {value (Goblin's haul), days, lo, q, n, seen, trend, buy, sell, ask,
--   sales, fromSales, rough, stale}
-- (2.13.0) LootGoblin.API.v1.GetSellPrice(caller, itemID) -> Goblin's haul, or nil (the same as GetPrice)
-- (2.13.0) LootGoblin.API.v1.GetBuyPrice(caller, itemID) -> Snatch at (your deal line of Goblin's haul), or nil
-- (2.16.0) LootGoblin.API.v1.GetVendorPrice(caller, itemID) -> what a vendor pays in copper and where it came from:
--   "game" (the game's own price, now or saved from an earlier time) or "data" (the built-in data, used only until the
--   game has told us); nil when neither knows. 0 from the game means vendors won't buy it.
-- (1.2.0) an item link with a random suffix gets that variant's price, or every variant's when it has none of its own
local function idArg(x)
  local k = NS.keyOf(x)
  if k ~= nil and type(k) == "string" and not P.item(k) then return NS.baseId(k) end
  return k
end
P.keyFor = idArg
LootGoblin.API = LootGoblin.API or {}
LootGoblin.API.v1 = {
  GetPrice = function(_, item) local id = idArg(item); return id and (P.value(id)) or nil end,
  GetLowest = function(_, item)
    local id = idArg(item); local it = id and P.item(id)
    if not it or not it.lo then return nil end
    return it.lo, it.seen and math.floor((NS.now() - it.seen) / 86400) or nil
  end,
  GetInfo = function(_, item)
    local id = idArg(item); if not id then return nil end
    local i = P.info(id); local out = {}
    for k, v in pairs(i) do out[k] = v end
    return out
  end,
  GetSellPrice = function(_, item) local id = idArg(item); return id and (P.value(id)) or nil end,
  GetBuyPrice = function(_, item) local id = idArg(item); return id and P.buy(id) or nil end,
  GetVendorPrice = function(_, item)
    local id = NS.baseId(NS.keyOf(item))
    if not id then return nil end
    local v, from = NS.vendor(id)
    if v == nil then return nil end
    return v, from
  end,
}
