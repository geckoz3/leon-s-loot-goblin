-- Leon's Loot Goblin: the database. Two halves:
--  * The built-in item data (Data.lua, NS.DATA): every item's name, level, quality, kind and vendor price, known
--    before any scan (Auctioneer's Informant), and the disenchant table (Enchantrix): what an item turns into.
--  * The Database page: search every item, built-in or scanned; pick one for its prices, a 30-day price history, what
--    it disenchants into and what that's worth, and your sales.
-- Disenchant value: for each possible result, its chance x the average count x the result's Goblin's haul, added up.
local _, NS = ...
NS = NS or {}
local DB = {cache = {}}
NS.db = DB

-- ---------------------------------------------------------------- the item data
function DB.raw()
  if not DB.items then DB.items = (NS.DATA and NS.DATA.items and NS.DATA.items()) or {} end
  return DB.items
end
-- {name, level, quality, kind, vendor} for an id (or price key), or nil when the data doesn't have it
function DB.get(id)
  id = NS.baseId(id)
  if not id then return nil end
  local c = DB.cache[id]
  if c ~= nil then return c or nil end
  local s = DB.raw()[id]
  if not s then DB.cache[id] = false; return nil end
  local name, lvl, q, kind, vendor = s:match("^(.-)\t(%d+)\t(%d+)\t(%a)\t(%d+)$")
  c = {name = name, level = tonumber(lvl), q = tonumber(q), kind = kind, vendor = tonumber(vendor)}
  DB.cache[id] = c
  return c
end
-- (2.0.3) an item's id from its exact name (case ignored), from the built-in data; built once, when first asked
function DB.idByName(name)
  if type(name) ~= "string" then return nil end
  if not DB.byName then
    DB.byName = {}
    for id, s in pairs(DB.raw()) do
      local n = s:match("^(.-)\t")
      if n then
        local k = n:lower()
        if not DB.byName[k] or id < DB.byName[k] then DB.byName[k] = id end
      end
    end
  end
  return DB.byName[name:lower()]
end
-- ids whose name has text in it (case ignored), plus scanned suffix variants whose name does; most valuable first
function DB.search(text, max)
  text = tostring(text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  max = max or 500
  local out, seen = {}, {}
  if #text < 2 then
    for key in pairs(NS.realm().items) do if NS.P.value(key) then table.insert(out, key) end end
  else
    for id, s in pairs(DB.raw()) do
      local name = s:match("^(.-)\t")
      if name and name:lower():find(text, 1, true) then table.insert(out, id); seen[id] = true end
    end
    for key, it in pairs(NS.realm().items) do
      local name = (type(key) == "string" and it.link and it.link:match("%[(.-)%]")) or (not seen[key] and type(key) == "number" and (NS.item(key)))
      if name and name:lower():find(text, 1, true) and not seen[key] then table.insert(out, key) end
    end
  end
  local val = {}
  for _, k in ipairs(out) do val[k] = NS.P.value(k) or -1 end
  table.sort(out, function(a, b)
    if val[a] ~= val[b] then return val[a] > val[b] end
    return tostring(a) < tostring(b)
  end)
  while #out > max do table.remove(out) end
  return out
end

-- ---------------------------------------------------------------- disenchanting
-- the rule for an item: gear (armor or weapon) of uncommon, rare or epic quality, by its item level
function DB.deRule(id)
  local d = DB.get(id)
  if not d then
    local _, _, q = NS.item(id)
    return nil, q
  end
  if not (d.kind == "A" or d.kind == "W") or d.q < 2 or d.q > 4 then return nil end
  for _, r in ipairs((NS.DATA and NS.DATA.disenchant) or {}) do
    if r[1] == d.q and r[2] == d.kind and d.level >= r[3] and d.level <= r[4] then return r end
  end
  return nil
end
-- what disenchanting the item is worth: the expected value (copper, nil when no result has a price yet), each result
-- {mat, chance, average count, its Goblin's haul}, and whether some result had no price
function DB.deValue(id)
  local r = DB.deRule(id)
  if not r then return nil end
  local total, parts, missing = 0, {}, false
  for _, x in ipairs(r[5]) do
    local mat, chance, lo, hi = x[1], x[2], x[3], x[4]
    local avg = (lo + hi) / 2
    local v = NS.P.value(mat)
    table.insert(parts, {mat, chance, avg, v})
    if v then total = total + chance * avg * v else missing = true end
  end
  if total == 0 then return nil, parts, missing end
  return math.floor(total + 0.5), parts, missing
end
function DB.matName(id) return (NS.DATA and NS.DATA.mats and NS.DATA.mats[id]) or (NS.item(id)) end

-- ---------------------------------------------------------------- Database page
local UI = NS.ui
UI.addPage("database", "Database", function(pf, K)
  local C = K.C
  local W, H = UI.BW, UI.BH
  local LW = math.floor(W * 0.54)
  local top = K.card(pf, LW, 44)
  top:SetPoint("TOPLEFT")
  local holder = CreateFrame("Frame", nil, top)
  holder:SetPoint("TOPLEFT", 10, -9); holder:SetPoint("BOTTOMRIGHT", -10, 9)
  K.dress(holder, C.deep, 1, C.edge, 8)
  local e = CreateFrame("EditBox", nil, holder)
  e:SetPoint("TOPLEFT", 10, -2); e:SetPoint("BOTTOMRIGHT", -28, 2)
  e:SetFont(K.FONT, 13, ""); e:SetAutoFocus(false)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  e:SetScript("OnTextChanged", function() DB.dirty = true; UI.refresh() end)
  DB.box = e
  -- (2.11.0) the x: emptying the box already brings back the full list
  DB.clearBtn = K.clear(holder, e)
  DB.hint = K.text(holder, 12, C.mute); DB.hint:SetPoint("LEFT", 10, 0)
  DB.hint:SetText("Search " .. (NS.DATA and NS.DATA.count or 0) .. " items...")
  -- (2.14.0) iLvl: gear only (blank for reagents and the rest); click a column title to sort by it
  DB.list = K.list(pf, LW, H - 54, {
    {"", 26, function(k) return k end, icon = true},
    {"Item", LW - 250, function(k) return UI.nameOf(k) end, sort = "name"},
    {"iLvl", 40, function(k) local l = NS.ilvl(k); return l and tostring(l) or "" end, right = true, sort = "ilvl"},
    {"Goblin's haul", 90, function(k) return NS.money((NS.P.value(k))) end, right = true, sort = "sell"},
    {"Lowest", 76, function(k) local it = NS.P.item(k); return NS.money(it and it.lo) end, right = true, sort = "low"},
  }, 22, function(k) DB.select(k) end, function(k) DB.sortBy(k) end)
  DB.list:SetPoint("TOPLEFT", 0, -54)
  -- the item on the right
  local PW = W - LW - 10
  local P = K.card(pf, PW, H)
  P:SetPoint("TOPLEFT", LW + 10, 0)
  DB.icon = K.icon(P, 36); DB.icon:SetPoint("TOPLEFT", 14, -14)
  DB.name = K.text(P, 13, C.text, K.BOLD); DB.name:SetPoint("TOPLEFT", 60, -16); DB.name:SetWidth(PW - 74)
  DB.sub = K.text(P, 11, C.mute); DB.sub:SetPoint("TOPLEFT", 60, -34); DB.sub:SetWidth(PW - 74)
  DB.lines = {}
  local L = {{"value", "Snatch at / Goblin's haul"}, {"low", "Lowest now"}, {"listed", "Listed"}, {"trend", "Trend"}, {"vendor", "Vendor"}, {"sales", "Your sales"}}
  for i, x in ipairs(L) do
    local l = K.text(P, 12, C.mute); l:SetPoint("TOPLEFT", 14, -62 - (i - 1) * 18); l:SetText(x[2])
    local v = K.text(P, 12, C.text); v:SetPoint("TOPRIGHT", -14, -62 - (i - 1) * 18); v:SetJustifyH("RIGHT"); v:SetWidth(PW - 130)
    DB.lines[x[1]] = v
  end
  -- 30 days of market prices as bars, today on the right
  local hl = K.label(P, "Last 30 days"); hl:SetPoint("TOPLEFT", 14, -176)
  -- (2.3.0) a line chart: lowest and market price over 30 days; Chart opens it bigger on Charts
  DB.chart = K.chart(P, PW - 28, 74)
  DB.chart:SetPoint("TOPLEFT", 14, -192)
  DB.chartBtn = K.button(P, "Chart", 70, 20)
  DB.chartBtn:SetPoint("TOPRIGHT", -14, -172)
  DB.chartBtn.tip = "This item on the Charts page: 7 to 90 days, with how many were listed."
  DB.chartBtn:SetScript("OnClick", function() if DB.sel then NS.charts.show(DB.sel) end end)
  DB.chartNote = K.text(P, 10, C.mute); DB.chartNote:SetPoint("TOPLEFT", 14, -266); DB.chartNote:SetWidth(PW - 28)
  local dl = K.label(P, "Disenchant"); dl:SetPoint("TOPLEFT", 14, -290)
  DB.de = K.text(P, 12, C.text); DB.de:SetPoint("TOPLEFT", 14, -306); DB.de:SetWidth(PW - 28)
  DB.de:SetWordWrap(true); DB.de:SetJustifyV("TOP")
  -- (2.17.0) a favorite or not, and onto the shopping list
  local hw = math.floor((PW - 28 - 8) / 2)
  DB.favBtn = K.button(P, "Favorite", hw, 24)
  DB.favBtn:SetPoint("BOTTOMLEFT", 14, 50)
  DB.favBtn:SetScript("OnClick", function()
    if not DB.sel then return end
    local on = NS.lists.toggleFav(DB.sel)
    NS.say(UI.nameOf(DB.sel) .. (on and " is a favorite now." or " is no longer a favorite."))
  end)
  DB.listBtn = K.button(P, "Add to list", hw, 24)
  DB.listBtn:SetPoint("LEFT", DB.favBtn, "RIGHT", 8, 0)
  DB.listBtn:SetScript("OnClick", function()
    if not DB.sel then return end
    local LS = NS.lists
    local l = LS.curOrNew()
    local ok, it = LS.add(l, DB.sel, 1)
    if ok then NS.say(string.format("%s: %d to buy on %s (change it on Shopping lists).", UI.nameOf(DB.sel), it.n, l.name)) else NS.say(it) end
  end)
  DB.find = K.button(P, "Find in the auction house", PW - 28, 28, true)
  DB.find:SetPoint("BOTTOMLEFT", 14, 14)
  DB.find:SetScript("OnClick", function()
    if not DB.sel then return end
    local ok, why = NS.findInAH((NS.item(DB.sel))); if not ok then NS.say(why) end
  end)
end, function() DB.refresh() end, "ledger")

function DB.refresh()
  if not DB.list then return end
  local text = DB.box:GetText() or ""
  DB.hint:SetShown(text == "")
  if DB.dirty or not DB.rows or text == "" then
    DB.dirty = false
    DB.rows = DB.sorted(DB.search(text))
  end
  DB.list.sortKey, DB.list.sortDesc = DB.sortKey, DB.sortDesc
  DB.list:SetData(DB.rows, #text >= 2 and "No item has that in its name." or "No prices yet: scan the auction house, or type a name to search every item.")
  if not DB.sel and DB.rows[1] then DB.sel = DB.rows[1] end
  DB.list.selected = DB.sel
  DB.list:Draw()
  DB.show()
  DB.find:SetUsable(NS.ahOpen and DB.sel ~= nil, "open the auction house first")
  -- (2.17.0)
  if DB.favBtn and NS.lists then
    local fav = DB.sel ~= nil and NS.lists.isFav(DB.sel)
    DB.favBtn:SetUsable(DB.sel ~= nil, "pick an item first"); DB.favBtn:SetOn(fav)
    DB.favBtn.tip = fav and "One of your favorites (Browse > Favorites). Click to take it off." or "Make it a favorite: it shows under Favorites on Browse."
    local l = NS.lists.cur()
    DB.listBtn:SetUsable(DB.sel ~= nil, "pick an item first")
    DB.listBtn.tip = "Put 1 on " .. (l and ("the shopping list " .. l.name) or "a new shopping list") .. "; change how many on Shopping lists."
  end
end
NS.on("LG_PRICES", function() DB.dirty = true end)
-- (2.14.0) sorting the list: nil keeps the search's order (most valuable first); "name", "ilvl" (highest first on the
-- first click), "sell" (Goblin's haul) or "low" (lowest now). Items without the value (no item level, no price) go last.
function DB.sortBy(k)
  if DB.sortKey == k then DB.sortDesc = not DB.sortDesc else DB.sortKey, DB.sortDesc = k, k ~= "name" end
  DB.dirty = true
  DB.refresh()
end
function DB.sorted(rows)
  local k, desc = DB.sortKey, DB.sortDesc
  if not k then return rows end
  local val, order = {}, {}
  for i, r in ipairs(rows) do
    order[r] = i
    if k == "name" then val[r] = (UI.nameOf(r) or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
    elseif k == "ilvl" then val[r] = NS.ilvl(r)
    elseif k == "sell" then val[r] = NS.P.value(r)
    else local it = NS.P.item(r); val[r] = it and it.lo end
  end
  table.sort(rows, function(a, b)
    local x, y = val[a], val[b]
    if x == y then return order[a] < order[b] end
    if x == nil then return false elseif y == nil then return true end
    if desc then return x > y end
    return x < y
  end)
  return rows
end
function DB.select(k) DB.sel = k; DB.list.selected = k; DB.list:Draw(); DB.show() end
function DB.show()
  local k = DB.sel
  if not k then
    DB.name:SetText("Pick an item"); DB.sub:SetText(""); DB.icon:SetTexture(nil)
    for _, v in pairs(DB.lines) do v:SetText("") end
    DB.chart:Plot({})
    DB.de:SetText(""); DB.chartNote:SetText("")
    return
  end
  local _, _, _, vendor, icon, vfrom = NS.item(k)
  local d = DB.get(k)
  DB.icon:SetTexture(icon)
  DB.name:SetText(UI.nameOf(k))
  local KIND = {A = "Armor", W = "Weapon", T = "Trade goods", C = "Consumable", R = "Recipe", G = "Gem", M = "Other", B = "Bag", P = "Ammo", Q = "Quiver"}
  -- (2.14.0) the item level only for gear: a reagent's level means nothing to a buyer
  local lvl = NS.ilvl(k)
  DB.sub:SetText(d and ((lvl and ("Item level " .. lvl .. ", ") or "") .. (KIND[d.kind] or "")) or (lvl and ("Item level " .. lvl)) or "Not in the built-in data")
  local i = NS.P.info(k)
  -- (2.13.0) both prices, and what they rest on
  local from = i.fromSales and (i.sales .. " sales") or (i.days and i.days > 0 and (i.days .. (i.days == 1 and " day" or " days"))) or nil
  DB.lines.value:SetText(NS.money(i.buy) .. NS.C.grey .. " / |r" .. NS.money(i.sell) .. (from and (NS.C.grey .. "  from " .. from .. "|r") or "") .. NS.P.note(i))
  DB.lines.low:SetText(i.lo and (NS.money(i.lo) .. NS.C.grey .. "  " .. NS.ago(i.seen) .. "|r") or NS.money(nil))
  DB.lines.listed:SetText(i.q and ((i.n and (i.n .. " auctions, ") or "") .. i.q .. " in all") or "-")
  DB.lines.trend:SetText(i.trend and UI.pct(i.trend) or "-")
  DB.lines.vendor:SetText(NS.money(vendor) .. NS.vendorNote(vfrom))
  local sold, avg, expired = NS.ledger.itemStats(NS.baseId(k))
  DB.lines.sales:SetText(sold > 0 and string.format("%d sold, %s each%s", sold, NS.money(avg, true), expired > 0 and (", " .. expired .. " back") or "")
    or (expired > 0 and (expired .. " came back unsold") or "-"))
  -- the chart: 30 days of lowest and market price
  local m, lo, _, labels = NS.P.series(k, 30)
  local KC = NS.kit.C
  DB.chart:Plot({{name = "Lowest", values = lo, color = KC.line}, {name = "Market price", values = m, color = KC.gold}},
    {fmt = function(v) return NS.money(v, true) end, labels = labels, left = labels[1], right = labels[30], empty = "No scans of it yet."})
  local have = 0
  for i = 1, 30 do if m[i] then have = have + 1 end end
  DB.chartNote:SetText(have > 0 and string.format("%d of the last 30 days have a price.", have) or "")
  -- disenchanting
  local dv, parts, missing = DB.deValue(k)
  if parts then
    local t = {}
    for _, p in ipairs(parts) do
      table.insert(t, string.format("%s%% %s x%s  %s", math.floor(p[2] * 1000 + 0.5) / 10, DB.matName(p[1]), (p[3] == math.floor(p[3])) and p[3] or string.format("%.1f", p[3]),
        p[4] and NS.money(p[4]) or (NS.C.grey .. "no price|r")))
    end
    DB.de:SetText((dv and ("Worth about " .. NS.money(dv) .. (missing and (NS.C.grey .. " (some results unpriced)|r") or "")) or "Its results have no prices yet.") .. "\n" .. table.concat(t, "\n"))
  else
    DB.de:SetText(NS.C.grey .. "Doesn't disenchant (only uncommon, rare and epic gear does).|r")
  end
end

-- ---------------------------------------------------------------- Charts (2.3.0)
-- Chart one item, a category, the whole market, or your own gold, over 7, 14, 30 or 90 days.
--  * An item: its lowest price and market price each day (lines) and how many were listed (bars).
--  * A category or the whole market: a price index (100 on the first day of the range; 108 means 8% dearer) and how
--    many of those items were listed in all (bars). Built from your scans (NS.P.index).
--  * Your gold: sales after the cut and buys each day, from the Ledger.
local CH = {subject = "item", days = 14, cat = "T"}
NS.charts = CH
CH.CATS = {{"T", "Trade goods"}, {"C", "Consumables"}, {"R", "Recipes"}, {"A", "Armor"}, {"W", "Weapons"}, {"G", "Gems"}, {"B", "Bags"}, {"M", "Other"}}
local function catName(k) for _, c in ipairs(CH.CATS) do if c[1] == k then return c[2] end end return k end
-- the subject's series and labels: {series}, opt
function CH.build()
  local C = NS.kit.C
  local days = CH.days
  local money = function(v) return NS.money(v, true) end
  if CH.subject == "item" then
    if not CH.key then return {}, {empty = "Type an item's name above and press Enter."} end
    local m, lo, q, labels = NS.P.series(CH.key, days)
    return {{name = "Lowest", values = lo, color = C.line}, {name = "Market price", values = m, color = C.gold},
      {name = "Listed", values = q, color = C.mute, bar = true, fmt = function(v) return tostring(v) end}},
      {fmt = money, labels = labels, left = labels[1], right = labels[#labels], main = 2}
  elseif CH.subject == "gold" then
    -- (2.9.0) bars side by side on the full scale; each day's sales and buys item by item on mouse-over
    local inc, spent, labels = NS.ledger.daily(days)
    local by, list, tot = NS.ledger.detail(days)
    CH.goldItems, CH.goldTot = list, tot
    local extra = function(i)
      local out = {}
      for k, x in ipairs(by[i] or {}) do
        if k > 8 then table.insert(out, {string.format("and %d more", #by[i] - 8), ""}); break end
        table.insert(out, {string.format("%s %s%s", x[1] == "sold" and "Sold" or "Bought", (x[4] or 1) > 1 and (x[4] .. " ") or "", x[2] or "?"),
          NS.money(x[5], true), x[1] == "sold" and C.green or C.red})
      end
      return out
    end
    return {{name = "Sales, after the cut", values = inc, color = C.green, bar = true}, {name = "Bought", values = spent, color = C.red, bar = true}},
      {fmt = money, labels = labels, left = labels[1], right = labels[#labels], zero = true, bars = true, extra = extra,
        empty = "No sales or buys in this range yet: they come with the auction house's mail."}
  end
  local keep
  if CH.subject == "cat" then
    local k = CH.cat
    keep = function(id) local d = DB.get(id); return d and d.kind == k end
  end
  local idx, listed, labels = NS.P.index(keep, days)
  return {{name = "Price index", values = idx, color = C.line, fmt = function(v) return string.format("%.0f", v) end},
    {name = "Listed", values = listed, color = C.mute, bar = true, fmt = function(v) return tostring(v) end}},
    {fmt = function(v) return string.format("%.0f", v) end, labels = labels, left = labels[1], right = labels[#labels],
      empty = days == 1 and "Not enough yet: an index needs 3 items with prices in 2 different hours today (scan again in an hour)."
        or "Not enough yet: an index needs 3 items with prices on 2 days or more in the range."}
end
-- one line under the chart: where the first price went to by the last
function CH.summary(series, opt)
  if CH.subject == "gold" then
    -- (2.9.0) the range in numbers: sold, bought, net, and the best seller
    local t = CH.goldTot
    if not t or (t.sales == 0 and t.buys == 0) then return "" end
    local net = t.sold - t.spent
    local best
    for _, it in ipairs(CH.goldItems or {}) do if it.sold > 0 and (not best or it.sold > best.sold) then best = it end end
    local span = CH.days == 1 and "24 hours" or (CH.days .. " days")
    return string.format("%s: sold %s after the cut (%d sale%s), bought %s (%d), net %s%s%s", span, NS.money(t.sold, true), t.sales, t.sales == 1 and "" or "s",
      NS.money(t.spent, true), t.buys, net < 0 and (NS.C.red .. "-") or NS.C.green, NS.money(math.abs(net), true), "|r"
      .. (best and ("  Best: " .. (best.name or "?") .. " " .. NS.money(best.sold, true)) or ""))
  end
  local s = series[opt and opt.main or 1]
  if not s then return "" end
  local a, b
  for i = 1, (opt and opt.labels and #opt.labels or CH.days) do if s.values[i] then a = a or s.values[i]; b = s.values[i] end end
  if not (a and b) then return "" end
  local fm = s.fmt or function(v) return NS.money(v, true) end
  local ch = a > 0 and math.floor((b / a - 1) * 100 + 0.5) or 0
  return string.format("%s: %s to %s (%s%d%%) over %s", s.name, fm(a), fm(b), ch >= 0 and "+" or "", ch, CH.days == 1 and "24 hours" or (CH.days .. " days"))
end
function CH.pick(text)
  local rows = DB.search(text, 1)
  CH.key = rows[1]
  return CH.key ~= nil
end
local UI = NS.ui
UI.addPage("charts", "Charts", function(pf, K)
  local C = K.C
  local W, H = UI.BW, UI.BH
  local top = K.card(pf, W, 92)
  top:SetPoint("TOPLEFT")
  CH.subSeg = K.seg(top, {{"item", "An item"}, {"cat", "A category"}, {"market", "Whole market"}, {"gold", "Your gold"}},
    function() return CH.subject end, function(v) CH.subject = v; UI.refresh() end, 104)
  CH.subSeg:SetPoint("TOPLEFT", 12, -12)
  CH.daySeg = K.seg(top, {{1, "24 hours"}, {7, "7 days"}, {14, "14 days"}, {30, "30 days"}, {90, "90 days"}},
    function() return CH.days end, function(v) CH.days = v; UI.refresh() end, 62)
  CH.daySeg:SetPoint("TOPRIGHT", -12, -12)
  -- the item box (An item)
  local holder = CreateFrame("Frame", nil, top)
  holder:SetSize(300, 26); holder:SetPoint("TOPLEFT", 12, -52)
  K.dress(holder, C.deep, 1, C.edge, 8)
  local e = CreateFrame("EditBox", nil, holder)
  e:SetPoint("TOPLEFT", 10, -2); e:SetPoint("BOTTOMRIGHT", -28, 2)
  e:SetFont(K.FONT, 13, ""); e:SetAutoFocus(false)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    if not CH.pick(self:GetText()) then NS.say("no item has that in its name") end
    UI.refresh()
  end)
  CH.box, CH.itemHolder = e, holder
  -- (2.11.0) the x: empties the box and the chart, ready for another name
  CH.clearBtn = K.clear(holder, e, function() CH.key = nil; UI.refresh() end)
  CH.itemName = K.text(top, 13, C.text, K.BOLD); CH.itemName:SetPoint("LEFT", holder, "RIGHT", 12, 0); CH.itemName:SetWidth(W - 340)
  -- the categories (A category)
  CH.catSeg = K.seg(top, CH.CATS, function() return CH.cat end, function(v) CH.cat = v; UI.refresh() end, 92)
  CH.catSeg:SetPoint("TOPLEFT", 12, -52)
  CH.note = K.text(top, 11, C.mute); CH.note:SetPoint("TOPLEFT", 14, -58); CH.note:SetWidth(W - 28)
  -- the chart
  local card = K.card(pf, W, H - 102)
  card:SetPoint("TOPLEFT", 0, -102)
  CH.title = K.text(card, 14, C.line, K.BOLD); CH.title:SetPoint("TOPLEFT", 14, -12)
  CH.sum = K.text(card, 11, C.mute); CH.sum:SetPoint("TOPLEFT", 14, -32); CH.sum:SetWidth(W - 28)
  CH.chart = K.chart(card, W - 28, H - 102 - 64)
  CH.chart:SetPoint("TOPLEFT", 14, -50)
  -- (2.9.0) Your gold: a shorter chart, and under it what you sold and bought item by item
  local gh = math.floor((H - 102 - 64) * 0.55)
  CH.goldChart = K.chart(card, W - 28, gh)
  CH.goldChart:SetPoint("TOPLEFT", 14, -50)
  local lw = W - 28
  CH.goldList = K.list(card, lw, H - 102 - 50 - gh - 22, {
    {"", 26, function(r) return r.id end, icon = true},
    {"Item", lw - 26 - 3 * 120 - 16, function(r) return r.name or "?" end},
    {"Sold, after the cut", 120, function(r) return r.soldQ > 0 and (r.soldQ .. "  " .. NS.money(r.sold, true)) or "-" end, right = true},
    {"Bought", 120, function(r) return r.boughtQ > 0 and (r.boughtQ .. "  " .. NS.money(r.spent, true)) or "-" end, right = true},
    {"Net", 120, function(r) return (r.net < 0 and (NS.C.red .. "-") or NS.C.green) .. NS.money(math.abs(r.net), true) .. "|r" end, right = true},
  }, 22, function(r) if r.id then CH.show(r.id) end end)
  CH.goldList:SetPoint("TOPLEFT", 14, -50 - gh - 8)
end, function() CH.refresh() end, "database")
function CH.refresh()
  if not CH.chart then return end
  CH.subSeg:Sync(); CH.daySeg:Sync(); CH.catSeg:Sync()
  local s = CH.subject
  CH.itemHolder:SetShown(s == "item"); CH.itemName:SetShown(s == "item")
  CH.catSeg:SetShown(s == "cat")
  CH.note:SetShown(s == "market" or s == "gold")
  CH.note:SetText(s == "market" and "Every item you've scanned: their prices against their usual, 100 on the first day of the range."
    or "Your sales after the cut (green) and buys (red), from the Ledger. Rest the mouse on a day for what they were; click an item below to chart its price.")
  CH.itemName:SetText(CH.key and UI.nameOf(CH.key) or "")
  CH.title:SetText(s == "item" and (CH.key and (NS.item(CH.key)) or "An item")
    or s == "cat" and ("Price index: " .. catName(CH.cat)) or s == "market" and "Price index: whole market" or "Your gold")
  local series, opt = CH.build()
  local gold = s == "gold"
  CH.chart:SetShown(not gold); CH.goldChart:SetShown(gold); CH.goldList:SetShown(gold)
  if gold then
    CH.goldChart:Plot(series, opt)
    CH.goldList:SetData(CH.goldItems or {}, "Nothing sold or bought in this range.")
  else
    CH.chart:Plot(series, opt)
  end
  CH.sum:SetText(CH.summary(series, opt))
end
-- the Database card's item goes to Charts with one click
function CH.show(key)
  CH.subject, CH.key = "item", key
  UI.open("charts")
end

-- ---------------------------------------------------------------- (2.4.0) shift-click an item into a search
-- Shift-clicking an item (bags, chat, a tooltip's link, a loot window) while one of our search boxes has the cursor,
-- or while Loot Goblin is open on Browse, Database or Charts with no chat line open, puts that item there:
--  * Browse searches its name and opens its listings when it comes back;
--  * Database searches its name and shows its card;
--  * Charts charts it.
-- The game inserts a shift-clicked link through ChatEdit_InsertLink (and ChatFrameUtil.InsertLink on newer clients);
-- we hook both after the game's own code (hooksecurefunc), so chat linking keeps working as before.
local LK = {}
NS.link = LK
-- the page a shift-click goes to now, or nil
function LK.target()
  local LS = NS.lists
  for _, b in ipairs({{NS.browse.box, "browse"}, {DB.box, "database"}, {CH.box, "charts"}, {LS and LS.itemBox, "shopping"}, {LS and LS.countBox, "shopping"}}) do
    if b[1] and b[1].HasFocus and b[1]:HasFocus() then return b[2] end
  end
  if not (UI.frame and UI.frame:IsShown()) then return nil end
  local active = rawget(_G, "ChatEdit_GetActiveWindow")
  if active and NS.V(active) then return nil end
  local p = UI.current
  if p == "browse" or p == "database" or p == "charts" or p == "shopping" then return p end
end
function LK.put(link)
  if type(link) ~= "string" or not link:find("|Hitem:") then return false end
  local key = NS.keyOf(link)
  if not key then return false end
  -- the game may pass the same link through two of its functions: once is enough
  local now = (GetTime and GetTime()) or NS.now()
  if LK.last == link and LK.at and now - LK.at < 0.3 then return false end
  local page = LK.target()
  if not page then return false end
  LK.last, LK.at = link, now
  local name = NS.item(NS.baseId(key)) or link:match("|h%[(.-)%]|h")
  if not name then return false end
  if page == "shopping" then
    -- (2.17.0) Shopping lists: into the add box, to add with How many
    NS.lists.put(key)
  elseif page == "browse" then
    local box = NS.browse.box
    box:SetText(name); box:ClearFocus()
    local ok, why = NS.browse.search(name, key)
    if not ok then NS.say(why) end
  elseif page == "database" then
    DB.box:SetText(name); DB.box:ClearFocus()
    DB.dirty = true
    DB.sel = key
    UI.show("database")
  else
    CH.box:SetText(name); CH.box:ClearFocus()
    CH.subject, CH.key = "item", key
    UI.show("charts")
  end
  return true
end
function LK.hook()
  if LK.hooks or not hooksecurefunc then return end
  LK.hooks = {}
  if type(rawget(_G, "ChatEdit_InsertLink")) == "function" then
    pcall(hooksecurefunc, "ChatEdit_InsertLink", function(link) LK.put(link) end)
    table.insert(LK.hooks, "ChatEdit_InsertLink")
  end
  local CF = rawget(_G, "ChatFrameUtil")
  if type(CF) == "table" and type(CF.InsertLink) == "function" then
    pcall(hooksecurefunc, CF, "InsertLink", function(link) LK.put(link) end)
    table.insert(LK.hooks, "ChatFrameUtil.InsertLink")
  end
end
NS.on("PLAYER_LOGIN", function() LK.hook() end)
