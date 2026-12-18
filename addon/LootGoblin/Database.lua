-- Leon's Loot Goblin: the database. Two halves:
--  * The built-in item data (Data.lua, NS.DATA): every item's name, level, quality, kind and vendor price, known
--    before any scan (Auctioneer's Informant), and the disenchant table (Enchantrix): what an item turns into.
--  * The Database page: search every item, built-in or scanned; pick one for its prices, a 30-day price history, what
--    it disenchants into and what that's worth, and your sales.
-- Disenchant value: for each possible result, its chance x the average count x the result's Goblin value, added up.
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
-- {mat, chance, average count, its Goblin value}, and whether some result had no price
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
  e:SetPoint("TOPLEFT", 10, -2); e:SetPoint("BOTTOMRIGHT", -10, 2)
  e:SetFont(K.FONT, 13, ""); e:SetAutoFocus(false)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  e:SetScript("OnTextChanged", function() DB.dirty = true; UI.refresh() end)
  DB.box = e
  DB.hint = K.text(holder, 12, C.mute); DB.hint:SetPoint("LEFT", 10, 0)
  DB.hint:SetText("Search " .. (NS.DATA and NS.DATA.count or 0) .. " items...")
  DB.list = K.list(pf, LW, H - 54, {
    {"", 26, function(k) return k end, icon = true},
    {"Item", LW - 230, function(k) return UI.nameOf(k) end},
    {"Lvl", 34, function(k) local d = DB.get(k); return d and tostring(d.level) or "" end, right = true},
    {"Value", 76, function(k) return NS.money((NS.P.value(k))) end, right = true},
    {"Lowest", 76, function(k) local it = NS.P.item(k); return NS.money(it and it.lo) end, right = true},
  }, 22, function(k) DB.select(k) end)
  DB.list:SetPoint("TOPLEFT", 0, -54)
  -- the item on the right
  local PW = W - LW - 10
  local P = K.card(pf, PW, H)
  P:SetPoint("TOPLEFT", LW + 10, 0)
  DB.icon = K.icon(P, 36); DB.icon:SetPoint("TOPLEFT", 14, -14)
  DB.name = K.text(P, 13, C.text, K.BOLD); DB.name:SetPoint("TOPLEFT", 60, -16); DB.name:SetWidth(PW - 74)
  DB.sub = K.text(P, 11, C.mute); DB.sub:SetPoint("TOPLEFT", 60, -34); DB.sub:SetWidth(PW - 74)
  DB.lines = {}
  local L = {{"value", "Goblin value"}, {"low", "Lowest now"}, {"listed", "Listed"}, {"trend", "Trend"}, {"vendor", "Vendor"}, {"sales", "Your sales"}}
  for i, x in ipairs(L) do
    local l = K.text(P, 12, C.mute); l:SetPoint("TOPLEFT", 14, -62 - (i - 1) * 18); l:SetText(x[2])
    local v = K.text(P, 12, C.text); v:SetPoint("TOPRIGHT", -14, -62 - (i - 1) * 18); v:SetJustifyH("RIGHT"); v:SetWidth(PW - 130)
    DB.lines[x[1]] = v
  end
  -- 30 days of market prices as bars, today on the right
  local hl = K.label(P, "Market price, last 30 days"); hl:SetPoint("TOPLEFT", 14, -176)
  local chart = CreateFrame("Frame", nil, P)
  chart:SetSize(PW - 28, 70); chart:SetPoint("TOPLEFT", 14, -192)
  K.dress(chart, C.deep, 1, C.edge, 4)
  DB.bars = {}
  local bw = (PW - 28 - 8) / 30
  for i = 1, 30 do
    local b = K.tex(chart, "ARTWORK", C.line)
    b:SetPoint("BOTTOMLEFT", 4 + (i - 1) * bw, 4)
    b:SetSize(math.max(1, bw - 2), 1)
    DB.bars[i] = b
  end
  DB.chartMax = K.text(chart, 10, C.mute); DB.chartMax:SetPoint("TOPLEFT", 6, -4)
  DB.chartNote = K.text(P, 10, C.mute); DB.chartNote:SetPoint("TOPLEFT", 14, -266); DB.chartNote:SetWidth(PW - 28)
  local dl = K.label(P, "Disenchant"); dl:SetPoint("TOPLEFT", 14, -290)
  DB.de = K.text(P, 12, C.text); DB.de:SetPoint("TOPLEFT", 14, -306); DB.de:SetWidth(PW - 28)
  DB.de:SetWordWrap(true); DB.de:SetJustifyV("TOP")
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
    DB.rows = DB.search(text)
  end
  DB.list:SetData(DB.rows, #text >= 2 and "No item has that in its name." or "No prices yet: scan the auction house, or type a name to search every item.")
  if not DB.sel and DB.rows[1] then DB.sel = DB.rows[1] end
  DB.list.selected = DB.sel
  DB.list:Draw()
  DB.show()
  DB.find:SetUsable(NS.ahOpen and DB.sel ~= nil, "open the auction house first")
end
NS.on("LG_PRICES", function() DB.dirty = true end)
function DB.select(k) DB.sel = k; DB.list.selected = k; DB.list:Draw(); DB.show() end
function DB.show()
  local k = DB.sel
  if not k then
    DB.name:SetText("Pick an item"); DB.sub:SetText(""); DB.icon:SetTexture(nil)
    for _, v in pairs(DB.lines) do v:SetText("") end
    for _, b in ipairs(DB.bars) do b:Hide() end
    DB.de:SetText(""); DB.chartMax:SetText(""); DB.chartNote:SetText("")
    return
  end
  local _, _, _, vendor, icon = NS.item(k)
  local d = DB.get(k)
  DB.icon:SetTexture(icon)
  DB.name:SetText(UI.nameOf(k))
  local KIND = {A = "Armor", W = "Weapon", T = "Trade goods", C = "Consumable", R = "Recipe", G = "Gem", M = "Other", B = "Bag", P = "Ammo", Q = "Quiver"}
  DB.sub:SetText(d and string.format("Item level %d, %s", d.level, KIND[d.kind] or "") or "Not in the built-in data")
  local i = NS.P.info(k)
  DB.lines.value:SetText(NS.money(i.value) .. (i.days and i.days > 0 and (NS.C.grey .. "  from " .. i.days .. (i.days == 1 and " day" or " days") .. "|r") or ""))
  DB.lines.low:SetText(i.lo and (NS.money(i.lo) .. NS.C.grey .. "  " .. NS.ago(i.seen) .. "|r") or NS.money(nil))
  DB.lines.listed:SetText(i.q and ((i.n and (i.n .. " auctions, ") or "") .. i.q .. " in all") or "-")
  DB.lines.trend:SetText(i.trend and UI.pct(i.trend) or "-")
  DB.lines.vendor:SetText(NS.money(vendor))
  local sold, avg, expired = NS.ledger.itemStats(NS.baseId(k))
  DB.lines.sales:SetText(sold > 0 and string.format("%d sold, %s each%s", sold, NS.money(avg, true), expired > 0 and (", " .. expired .. " back") or "")
    or (expired > 0 and (expired .. " came back unsold") or "-"))
  -- the chart
  local it = NS.P.item(k)
  local today, max, have = NS.day(), 0, 0
  for a = 0, 29 do local r = it and it.d[today - a]; if r and r[1] then max = math.max(max, r[1]); have = have + 1 end end
  for n, b in ipairs(DB.bars) do
    local r = it and it.d[today - (30 - n)]
    if r and r[1] and max > 0 then b:SetHeight(math.max(2, 60 * r[1] / max)); b:Show() else b:Hide() end
  end
  DB.chartMax:SetText(max > 0 and NS.money(max) or "")
  DB.chartNote:SetText(have > 0 and string.format("%d of the last 30 days have a price. Highest bar: %s.", have, NS.money(max, true)) or "No scans of it yet.")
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
