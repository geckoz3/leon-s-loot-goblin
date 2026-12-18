-- Leon's Loot Goblin: the price engine. Scans (Scan.lua) hand it what was listed; it keeps one record per item per day
-- and works out the Goblin value: the price an item really sells around, not the one cheap listing of the moment.
--
-- (2.0.2) A day's market price is that day's lowest normal price: the cheapest listing by other sellers, setting aside
-- listings under half the median price (deals and mistakes). Your own auctions don't count. One scan a day: that
-- scan's lowest; more: their average.
-- The Goblin value is the weighted median of the last 14 days' market prices; each day back counts 0.8 times the
-- day after it. With one day of scans it's exactly that day's price.
local _, NS = ...
NS = NS or {}
local P = {SPAN = 14, KEEP = 90, DECAY = 0.8, CUT = 0.05} -- (2.3.0) 90 days kept, for the charts
NS.P = P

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
    local h, old = it.h, NS.now() - 25 * 3600
    while h and h[1] and h[1][1] < old do table.remove(h, 1) end
    if h and #h == 0 then it.h = nil end
    if not any then NS.realm().items[id] = nil; n = n + 1 end
  end
  P.cache = {}
  return n
end

-- ---------------------------------------------------------------- the Goblin value
-- the weighted median of the last SPAN days' market prices; returns value, how many days it rests on
function P.value(id)
  local c = P.cache[id]
  if c then return c[1], c[2] end
  local it = P.item(id)
  if not it then return nil, 0 end
  local today = NS.day()
  local pts, wsum = {}, 0
  for d, r in pairs(it.d) do
    local age = today - d
    if r[1] and age >= 0 and age < P.SPAN then
      local w = P.DECAY ^ age
      table.insert(pts, {r[1], w}); wsum = wsum + w
    end
  end
  if #pts == 0 then P.cache[id] = {nil, 0}; return nil, 0 end
  table.sort(pts, function(a, b) return a[1] < b[1] end)
  local half, acc, v = wsum / 2, 0, pts[#pts][1]
  for _, p in ipairs(pts) do
    acc = acc + p[2]
    if acc >= half then v = p[1]; break end
  end
  P.cache[id] = {v, #pts}
  return v, #pts
end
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
function P.info(id)
  local it = P.item(id) or {}
  local v, days = P.value(id)
  return {value = v, days = days, lo = it.lo, q = it.q, n = it.n, seen = it.seen, trend = P.trend(id)}
end
-- what an item would bring at auction after the cut: the Goblin value less 5%
function P.net(v) return v and math.floor(v * (1 - P.CUT)) or nil end
-- how many items have a Goblin value now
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
local function median(t)
  if #t == 0 then return nil end
  table.sort(t)
  local k = math.floor((#t + 1) / 2)
  return #t % 2 == 1 and t[k] or (t[k] + t[k + 1]) / 2
end
P.median = median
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
-- LootGoblin.API.v1.GetPrice(caller, itemID) -> Goblin value in copper, or nil
-- LootGoblin.API.v1.GetLowest(caller, itemID) -> lowest price at the last scan and how many days ago, or nil
-- LootGoblin.API.v1.GetInfo(caller, itemID) -> a copy of {value, days, lo, q, n, seen, trend}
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
}
