-- Leon's Loot Goblin: the price engine. Scans (Scan.lua) hand it what was listed; it keeps one record per item per day
-- and works out the Goblin value: the price an item really sells around, not the one cheap listing of the moment.
--
-- A day's market price: first, listings under half or over three times the median price (by quantity) are set aside:
-- the cheap ones are deals or mistakes, the dear ones wishful. From the rest, the cheapest 15% of everything listed,
-- and up to 30% while each next price is no more than 20% above the one before (so a wall of overpriced stacks can't
-- pull it up). Prices more than 1.5 standard deviations above that group's average are dropped, and the rest are
-- averaged, weighted by how many were listed.
-- The Goblin value is the weighted median of the last 14 days' market prices; each day back counts 0.8 times the
-- day after it. A median, so one strange day doesn't move it.
local _, NS = ...
NS = NS or {}
local P = {SPAN = 14, KEEP = 30, DECAY = 0.8, CUT = 0.05}
NS.P = P

-- ---------------------------------------------------------------- one day's market price
-- list: {{unit price, quantity}, ...} in any order. Returns the market price (copper) or nil for an empty list.
function P.market(list)
  if type(list) ~= "table" or #list == 0 then return nil end
  local rows = {}
  local total = 0
  for _, r in ipairs(list) do
    local u, q = tonumber(r[1]), tonumber(r[2]) or 1
    if u and u > 0 and q > 0 then table.insert(rows, {u, q}); total = total + q end
  end
  if total == 0 then return nil end
  table.sort(rows, function(a, b) return a[1] < b[1] end)
  -- the median by quantity, then set aside what's far from it
  local med, acc = rows[#rows][1], 0
  for _, r in ipairs(rows) do acc = acc + r[2]; if acc >= total / 2 then med = r[1]; break end end
  local kept, kq = {}, 0
  for _, r in ipairs(rows) do
    if r[1] >= med * 0.5 and r[1] <= med * 3 then table.insert(kept, r); kq = kq + r[2] end
  end
  if kq > 0 then rows, total = kept, kq end
  local pick, n = {}, 0
  for i, r in ipairs(rows) do
    local prev = rows[i - 1]
    if n >= total * 0.15 then
      if n >= total * 0.30 or (prev and r[1] > prev[1] * 1.2) then break end
    end
    table.insert(pick, r); n = n + r[2]
  end
  local sum, cnt = 0, 0
  for _, r in ipairs(pick) do sum = sum + r[1] * r[2]; cnt = cnt + r[2] end
  local mean = sum / cnt
  local var = 0
  for _, r in ipairs(pick) do var = var + r[2] * (r[1] - mean) ^ 2 end
  local sd = math.sqrt(var / cnt)
  local s2, c2 = 0, 0
  for _, r in ipairs(pick) do
    if r[1] <= mean + 1.5 * sd then s2 = s2 + r[1] * r[2]; c2 = c2 + r[2] end
  end
  if c2 == 0 then return math.floor(mean + 0.5) end
  return math.floor(s2 / c2 + 0.5)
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
  P.cache[id] = nil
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
  P.cache[id] = nil
end
-- forget days past KEEP (at login)
function P.prune()
  local cut = NS.day() - P.KEEP
  local n = 0
  for id, it in pairs(NS.realm().items) do
    local any = false
    for d in pairs(it.d or {}) do if d < cut then it.d[d] = nil else any = true end end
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

NS.on("LG_LOADED", function() P.prune() end)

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
