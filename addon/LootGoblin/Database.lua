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

-- ---------------------------------------------------------------- (2.20.0) Crafting: cost to craft against Goblin's haul
-- The recipes come from the game's profession window: open one (Tailoring, Alchemy...) and every recipe it lists is
-- read and kept, for each character (LootGoblinDB.crafts["Name-Realm"][profession] = {at, recipes = {[name] =
-- {n, i = item made, mk = how many one craft makes, r = {itemID, count, ...}}}}). A window shows only what's filtered,
-- so reading adds and updates, never removes. Linked windows (someone else's recipes) are left alone.
-- Each reagent costs the least of its lowest at your last scan (else Goblin's haul) and what a vendor sells it for
-- (LootGoblinDB.vbuy, read whenever you open a vendor). Profit is what one craft's items fetch at Goblin's haul after the
-- 5% cut, less the reagents.
local CR = {sortKey = "profit", sortDesc = true}
NS.craft = CR
local function linkId(l) return type(l) == "string" and tonumber(l:match("item:(%d+)")) or nil end
function CR.store()
  local db = NS.DB()
  db.crafts = type(db.crafts) == "table" and db.crafts or {}
  return db.crafts
end
function CR.me() return (NS.V(UnitName, "player") or "?") .. "-" .. NS.realmName() end
function CR.linked()
  local T = rawget(_G, "C_TradeSkillUI")
  local function yes(f) if type(f) ~= "function" then return false end local ok, v = pcall(f); return ok and v and true or false end
  return yes(T and T.IsTradeSkillLinked) or yes(T and T.IsTradeSkillGuild) or yes(rawget(_G, "IsTradeSkillLinked"))
end
local function keep(prof, rec)
  if not (prof and rec.n and rec.i) then return false end
  local mine = CR.store()[CR.me()] or {}
  CR.store()[CR.me()] = mine
  local p = mine[prof] or {recipes = {}}
  mine[prof] = p
  p.at = NS.now()
  p.recipes[rec.n] = rec
  return true
end
local function call(f, ...) if type(f) ~= "function" then return nil end return select(2, pcall(f, ...)) end
-- read the open profession window; returns how many recipes were read
function CR.scan()
  if CR.linked() then CR.lastWhy = "someone else's window"; return 0 end
  local got = 0
  -- the original game's trade skill window
  local G = _G
  if type(rawget(G, "GetTradeSkillLine")) == "function" and type(rawget(G, "GetNumTradeSkills")) == "function" then
    local prof = call(G.GetTradeSkillLine)
    if type(prof) == "string" and prof ~= "" and prof ~= "UNKNOWN" then
      for i = 1, tonumber(call(G.GetNumTradeSkills)) or 0 do
        local ok, name, kind = pcall(G.GetTradeSkillInfo, i)
        if ok and name and kind ~= "header" and kind ~= "subheader" then
          local rec = {n = name, i = linkId(call(G.GetTradeSkillItemLink, i)), r = {}}
          local ok2, lo, hi = pcall(G.GetTradeSkillNumMade, i)
          lo, hi = ok2 and tonumber(lo) or 1, ok2 and tonumber(hi) or nil
          rec.mk = (hi and hi > lo) and (lo + hi) / 2 or lo
          for j = 1, tonumber(call(G.GetTradeSkillNumReagents, i)) or 0 do
            local ok3, _, _, need = pcall(G.GetTradeSkillReagentInfo, i, j)
            local rid = linkId(call(G.GetTradeSkillReagentItemLink, i, j))
            if rid then table.insert(rec.r, rid); table.insert(rec.r, ok3 and tonumber(need) or 1) end
          end
          if keep(prof, rec) then got = got + 1 end
        end
      end
    end
  end
  -- the original game's craft window (Enchanting there): only what makes an item counts
  if type(rawget(G, "GetCraftDisplaySkillLine")) == "function" and type(rawget(G, "GetNumCrafts")) == "function" then
    local prof = call(G.GetCraftDisplaySkillLine)
    if type(prof) == "string" and prof ~= "" then
      for i = 1, tonumber(call(G.GetNumCrafts)) or 0 do
        local ok, name, _, kind = pcall(G.GetCraftInfo, i)
        if ok and name and kind ~= "header" then
          local rec = {n = name, i = linkId(call(G.GetCraftItemLink, i)), mk = 1, r = {}}
          for j = 1, tonumber(call(G.GetCraftNumReagents, i)) or 0 do
            local ok3, _, _, need = pcall(G.GetCraftReagentInfo, i, j)
            local rid = linkId(call(G.GetCraftReagentItemLink, i, j))
            if rid then table.insert(rec.r, rid); table.insert(rec.r, ok3 and tonumber(need) or 1) end
          end
          if keep(prof, rec) then got = got + 1 end
        end
      end
    end
  end
  -- the modern profession window
  local T = rawget(G, "C_TradeSkillUI")
  if got == 0 and type(T) == "table" and T.GetAllRecipeIDs and T.GetRecipeInfo then
    local prof
    local info = call(T.GetBaseProfessionInfo)
    if type(info) == "table" then prof = info.professionName or info.parentProfessionName end
    -- older modern clients name it through GetTradeSkillLine (skill line id first, then the name)
    if not prof and T.GetTradeSkillLine then prof = select(3, pcall(T.GetTradeSkillLine)) end
    local ids = call(T.GetAllRecipeIDs)
    if type(prof) == "string" and type(ids) == "table" then
      for _, rid in ipairs(ids) do
        local ri = call(T.GetRecipeInfo, rid)
        if type(ri) == "table" and ri.learned and ri.name then
          local rec = {n = ri.name, r = {}, mk = 1}
          local sc = T.GetRecipeSchematic and call(T.GetRecipeSchematic, rid, false)
          if type(sc) == "table" then
            rec.i = sc.outputItemID
            if sc.quantityMin then rec.mk = (sc.quantityMax and sc.quantityMax > sc.quantityMin) and (sc.quantityMin + sc.quantityMax) / 2 or sc.quantityMin end
            for _, slot in ipairs(sc.reagentSlotSchematics or {}) do
              local first = slot.reagents and slot.reagents[1]
              if first and first.itemID then table.insert(rec.r, first.itemID); table.insert(rec.r, slot.quantityRequired or 1) end
            end
          end
          rec.i = rec.i or linkId(ri.hyperlink)
          if keep(prof, rec) then got = got + 1 end
        end
      end
    end
  end
  CR.lastScan, CR.lastWhy = got, nil
  if got > 0 then NS.emit("LG_CRAFT") end
  return got
end
for _, e in ipairs({"TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "CRAFT_SHOW", "CRAFT_UPDATE"}) do
  NS.on(e, function()
    if CR.waiting then return end
    CR.waiting = true
    NS.later(0.5, function() CR.waiting = nil; CR.scan() end)
  end)
end
-- ---------------------------------------------------------------- what vendors sell, read at any vendor
-- LootGoblinDB.vbuy[itemID] = price of one, for goods a vendor always has (unlimited, bought with gold)
function CR.vbuy()
  local db = NS.DB()
  db.vbuy = type(db.vbuy) == "table" and db.vbuy or {}
  return db.vbuy
end
function CR.readVendor()
  local G = _G
  local n = tonumber(call(rawget(G, "GetMerchantNumItems"))) or 0
  local got = 0
  for i = 1, n do
    -- (2.22.1) name, texture, price, stack, available, purchasable, usable, extendedCost: the 8th is the token cost
    local ok, _, _, price, qty, avail, _, _, ext = pcall(G.GetMerchantItemInfo, i)
    local id = tonumber(call(rawget(G, "GetMerchantItemID"), i)) or linkId(call(rawget(G, "GetMerchantItemLink"), i))
    if ok and id and type(price) == "number" and price > 0 and avail == -1 and not ext then
      CR.vbuy()[id] = math.ceil(price / math.max(1, tonumber(qty) or 1))
      got = got + 1
    end
  end
  CR.vendorRead = got
  return got
end
NS.on("MERCHANT_SHOW", function() NS.later(0.3, CR.readVendor) end)
NS.on("MERCHANT_UPDATE", function() CR.readVendor() end)
-- ---------------------------------------------------------------- the sums
-- one reagent: its price each and where it's from ("lowest", "haul", "vendor"), or nil
function CR.price(id)
  local it = NS.P.item(id)
  local ah, from = it and it.lo, "lowest"
  if not ah then ah, from = NS.P.value(id), "haul" end
  local v = CR.vbuy()[id]
  if v and (not ah or v <= ah) then return v, "vendor" end
  return ah, ah and from or nil
end
-- a recipe's sums: {cost, missing (reagents with no price), haul (what one craft fetches), net (after the cut), profit, pct}
function CR.sums(rec)
  local s = {cost = 0, missing = 0, reagents = {}}
  for k = 1, #rec.r, 2 do
    local id, n = rec.r[k], rec.r[k + 1]
    local each, from = CR.price(id)
    table.insert(s.reagents, {id = id, n = n, each = each, from = from})
    if each then s.cost = s.cost + each * n else s.missing = s.missing + 1 end
  end
  local v = NS.P.value(rec.i)
  if v then
    s.haul = math.floor(v * (rec.mk or 1) + 0.5)
    s.net = NS.P.net(s.haul)
    if s.missing == 0 then
      s.profit = s.net - s.cost
      s.pct = s.cost > 0 and math.floor(s.profit / s.cost * 100 + 0.5) or nil
    end
  end
  return s
end
-- the professions read, as {char, prof, label}: yours first
function CR.profs()
  local out, me = {}, CR.me()
  for char, profs in pairs(CR.store()) do
    for prof in pairs(profs) do
      local who = char:match("^([^%-]+)") or char
      table.insert(out, {char = char, prof = prof, label = prof .. (char == me and "" or (" (" .. who .. ")")), mine = char == me})
    end
  end
  table.sort(out, function(a, b) if a.mine ~= b.mine then return a.mine end; if a.prof ~= b.prof then return a.prof < b.prof end; return a.char < b.char end)
  return out
end
-- the recipes of the profession picked, with their sums, sorted
function CR.rows()
  local pick = CR.pick
  local p = pick and CR.store()[pick.char] and CR.store()[pick.char][pick.prof]
  local out = {}
  if not p then return out end
  for _, rec in pairs(p.recipes) do
    local s = CR.sums(rec)
    local name = UI.nameOf(rec.i) or rec.n
    table.insert(out, {rec = rec, key = rec.i, s = s, name = name, plain = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()})
  end
  local k, desc = CR.sortKey, CR.sortDesc
  local function v(r)
    if k == "name" then return r.plain elseif k == "cost" then return r.s.missing == 0 and r.s.cost or nil
    elseif k == "haul" then return r.s.haul elseif k == "pct" then return r.s.pct else return r.s.profit end
  end
  for i, r in ipairs(out) do r.sv, r.order = v(r), i end
  table.sort(out, function(a, b)
    local x, y = a.sv, b.sv
    if x == y then return a.plain < b.plain end
    if x == nil then return false elseif y == nil then return true end
    if desc then return x > y end
    return x < y
  end)
  return out
end
function CR.sortBy(k)
  if CR.sortKey == k then CR.sortDesc = not CR.sortDesc else CR.sortKey, CR.sortDesc = k, k ~= "name" end
  CR.refresh()
end
-- put one recipe's reagents on the shopping list, for n crafts
function CR.toList(rec, n)
  local LS = NS.lists
  if not (LS and rec) then return false, "pick a recipe first" end
  n = math.max(1, math.floor(tonumber(n) or 1))
  local l = LS.curOrNew()
  local added = 0
  for k = 1, #rec.r, 2 do
    local ok = LS.add(l, rec.r[k], rec.r[k + 1] * n)
    if ok then added = added + 1 end
  end
  return true, string.format("%d reagents for %d %s on %s.", added, n, n == 1 and "craft" or "crafts", l.name)
end
-- ---------------------------------------------------------------- Crafting page
local function signed(c)
  if not c then return NS.C.grey .. "-|r" end
  return (c >= 0 and NS.C.green or NS.C.red .. "-") .. NS.money(math.abs(c)) .. "|r"
end
CR.signed = signed
UI.addPage("crafting", "Crafting", function(pf, K)
  local C = K.C
  local W, H = UI.BW, UI.BH
  local PW = 270
  local LW = W - PW - 10
  -- the professions read, as chips (up to 8)
  local top = K.card(pf, LW, 44)
  top:SetPoint("TOPLEFT")
  CR.chips = {}
  for i = 1, 8 do
    local b = K.button(top, "", 10, 24)
    b:SetScript("OnClick", function(self) CR.pick = self.prof; CR.sel = nil; CR.refresh() end)
    b:Hide()
    CR.chips[i] = b
  end
  CR.none = K.text(top, 12, C.mute); CR.none:SetPoint("LEFT", 14, 0); CR.none:SetWidth(LW - 28)
  CR.none:SetText("Open a profession window (Tailoring, Alchemy...): its recipes show here with what they cost and fetch.")
  CR.list = K.list(pf, LW, H - 54, {
    {"", 26, function(r) return r.key end, icon = true},
    {"Makes", LW - 346, function(r) return r.name .. ((r.rec.mk or 1) ~= 1 and (NS.C.grey .. "  x" .. r.rec.mk .. "|r") or "") end, sort = "name"},
    {"Cost", 76, function(r) return NS.money(r.s.cost > 0 and r.s.cost or nil) .. (r.s.missing > 0 and (NS.C.red .. " +?|r") or "") end, right = true, sort = "cost"},
    {"Goblin's haul", 90, function(r) return NS.money(r.s.haul) end, right = true, sort = "haul"},
    {"Profit", 84, function(r) return signed(r.s.profit) end, right = true, sort = "profit"},
    {"Margin", 54, function(r) return r.s.pct and (r.s.pct .. "%") or "" end, right = true, sort = "pct"},
  }, 22, function(r) CR.sel = r.rec.n; CR.refresh() end, function(k) CR.sortBy(k) end)
  CR.list:SetPoint("TOPLEFT", 0, -54)
  CR.list.chosen = function(r) return r.rec.n == CR.sel end
  -- the recipe picked: its reagents and the sums
  local P = K.card(pf, PW, H)
  P:SetPoint("TOPLEFT", LW + 10, 0)
  CR.icon = K.icon(P, 36); CR.icon:SetPoint("TOPLEFT", 14, -14)
  CR.name = K.text(P, 13, C.text, K.BOLD); CR.name:SetPoint("TOPLEFT", 60, -16); CR.name:SetWidth(PW - 74)
  CR.sub = K.text(P, 11, C.mute); CR.sub:SetPoint("TOPLEFT", 60, -34); CR.sub:SetWidth(PW - 74)
  CR.rl = K.list(P, PW - 16, 196, {
    {"Reagent", PW - 16 - 124, function(x) return x.n .. "  " .. UI.nameOf(x.id) end},
    {"Each", 66, function(x) return x.each and NS.money(x.each) or (NS.C.red .. "no price|r") end, right = true},
    {"", 40, function(x) return NS.C.grey .. (x.from == "vendor" and "vendor" or x.from == "haul" and "haul" or x.from == "lowest" and "low" or "") .. "|r" end},
  }, 20)
  CR.rl:SetPoint("TOPLEFT", 8, -62)
  CR.lines = {}
  local L = {{"cost", "Cost to craft"}, {"haul", "Goblin's haul"}, {"net", "After the 5% cut"}, {"profit", "Profit"}}
  for i, x in ipairs(L) do
    local l = K.text(P, 12, C.mute); l:SetPoint("TOPLEFT", 14, -268 - (i - 1) * 20); l:SetText(x[2])
    local v = K.text(P, 12, C.text); v:SetPoint("TOPRIGHT", -14, -268 - (i - 1) * 20); v:SetJustifyH("RIGHT"); v:SetWidth(PW - 140)
    CR.lines[x[1]] = v
  end
  CR.note = K.text(P, 10, C.mute); CR.note:SetPoint("TOPLEFT", 14, -352); CR.note:SetWidth(PW - 28); CR.note:SetWordWrap(true)
  local nl = K.label(P, "Crafts"); nl:SetPoint("BOTTOMLEFT", 14, 82)
  local nh = CreateFrame("Frame", nil, P); nh:SetSize(60, 24); nh:SetPoint("BOTTOMLEFT", 14, 54)
  K.dress(nh, C.deep, 1, C.edge, 8)
  local nb = CreateFrame("EditBox", nil, nh)
  nb:SetPoint("TOPLEFT", 8, -2); nb:SetPoint("BOTTOMRIGHT", -8, 2)
  nb:SetFont(K.FONT, 13, ""); nb:SetAutoFocus(false); nb:SetText("1")
  if nb.SetNumeric then nb:SetNumeric(true) end
  nb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  nb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  CR.nBox = nb
  CR.listBtn = K.button(P, "Reagents to list", PW - 28 - 70, 24)
  CR.listBtn:SetPoint("BOTTOMLEFT", 84, 54)
  CR.listBtn.tip = "Puts this recipe's reagents on your shopping list, enough for Crafts crafts."
  CR.listBtn:SetScript("OnClick", function()
    local ok, msg = CR.toList(CR.selRec(), CR.nBox:GetText())
    NS.say(msg)
  end)
  CR.find = K.button(P, "Find in the auction house", PW - 28, 28, true)
  CR.find:SetPoint("BOTTOMLEFT", 14, 14)
  CR.find:SetScript("OnClick", function()
    local rec = CR.selRec()
    if not rec then return end
    local ok, why = NS.findInAH((NS.item(rec.i))); if not ok then NS.say(why) end
  end)
end, function() CR.refresh() end, "auctions")
function CR.selRec()
  local pick = CR.pick
  local p = pick and CR.store()[pick.char] and CR.store()[pick.char][pick.prof]
  return p and CR.sel and p.recipes[CR.sel] or nil
end
function CR.refresh()
  if not CR.list then return end
  local profs = CR.profs()
  -- keep the profession picked when it's still there, else the first
  local keepPick
  for _, x in ipairs(profs) do if CR.pick and x.char == CR.pick.char and x.prof == CR.pick.prof then keepPick = x end end
  CR.pick = keepPick or profs[1]
  local x0 = 10
  for i, b in ipairs(CR.chips) do
    local x = profs[i]
    if x then
      b.prof = x
      b:SetLabel(x.label)
      local w = math.max(70, math.floor(b.t:GetStringWidth() or (#x.label * 7)) + 20)
      b:SetSize(w, 24); b:ClearAllPoints(); b:SetPoint("LEFT", x0, 0)
      x0 = x0 + w + 6
      b:SetOn(CR.pick and x.char == CR.pick.char and x.prof == CR.pick.prof)
      b:Show()
    else b:Hide() end
  end
  CR.none:SetShown(#profs == 0)
  CR.list.sortKey, CR.list.sortDesc = CR.sortKey, CR.sortDesc
  local rows = CR.rows()
  CR.list:SetData(rows, #profs == 0 and "No recipes yet. Open a profession window and they appear here." or "This profession has no recipes that make an item.")
  if not CR.selRec() and rows[1] then CR.sel = rows[1].rec.n end
  local rec = CR.selRec()
  if not rec then
    CR.name:SetText("Pick a recipe"); CR.sub:SetText(""); CR.icon:SetTexture(nil); CR.rl:SetData({})
    for _, v in pairs(CR.lines) do v:SetText("") end
    CR.note:SetText(""); CR.listBtn:SetUsable(false, "pick a recipe first"); CR.find:SetUsable(false, "pick a recipe first")
    return
  end
  local s = CR.sums(rec)
  CR.icon:SetTexture(select(5, NS.item(rec.i)))
  CR.name:SetText(UI.nameOf(rec.i) or rec.n)
  -- (2.22.2) the recipe's name only when it differs from what it makes
  local plainName = tostring(UI.nameOf(rec.i) or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  CR.sub:SetText((plainName ~= rec.n and rec.n or "") .. ((rec.mk or 1) ~= 1 and ((plainName ~= rec.n and "  ·  " or "") .. "makes " .. rec.mk) or ""))
  CR.rl:SetData(s.reagents, "No reagents read.")
  CR.lines.cost:SetText(NS.money(s.cost) .. (s.missing > 0 and (NS.C.red .. string.format(" + %d with no price|r", s.missing)) or ""))
  CR.lines.haul:SetText(NS.money(s.haul))
  CR.lines.net:SetText(NS.money(s.net))
  CR.lines.profit:SetText(signed(s.profit) .. (s.pct and (NS.C.grey .. "  " .. s.pct .. "%|r") or ""))
  CR.note:SetText(not s.haul and "No Goblin's haul for what it makes yet: scan the auction house." or s.missing > 0
    and "Some reagents have no price: scan the auction house, or open the vendor that sells them." or
    "Reagents at your last scan's lowest (else Goblin's haul) or a vendor's price, whichever is less.")
  CR.listBtn:SetUsable(#rec.r > 0, "no reagents")
  CR.find:SetUsable(true)
end
NS.on("LG_CRAFT", function() if UI.current == "crafting" then UI.refresh() end end)
