-- Leon's Loot Goblin: saved data, events, the slash command and the small helpers every file uses.
-- Files share one namespace table (NS, the TOC's second vararg). Load order is in the TOC; this file is first.
-- Every game call that can fail or hand back a hidden value goes through NS.V (see "Rules that bite" in AGENTS.md).
local ADDON, NS = ...
NS = NS or {}
NS.ADDON = ADDON or "LootGoblin"
NS.NAME = "Leon's Loot Goblin"
local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
NS.VERSION = (meta and meta(NS.ADDON, "Version")) or "dev"
-- the public table other addons read (Prices.lua fills LootGoblin.API.v1)
LootGoblin = type(LootGoblin) == "table" and LootGoblin or {}

-- ---------------------------------------------------------------- safe calls
-- On this client some values can be hidden from addons ("secret values"): reading one is an error, so they count as nil.
local issecret = issecretvalue or function() return false end
NS.issecret = issecret
local function check(ok, ...)
  if not ok then return nil end
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if v ~= nil and issecret(v) then return nil end
  end
  return ...
end
-- call f(...) safely: nil when f is missing, errors or returns a hidden value
function NS.V(f, ...)
  if type(f) ~= "function" then return nil end
  return check(pcall(f, ...))
end
-- a function from a C_ table, or nil: NS.api("AuctionHouse", "ReplicateItems")
function NS.api(sys, fn)
  local t = rawget(_G, "C_" .. sys)
  local f = type(t) == "table" and t[fn]
  return type(f) == "function" and f or nil
end

-- ---------------------------------------------------------------- colours and chat
NS.C = {gold = "|cffffd35a", red = "|cffff6b7f", green = "|cff4fe0a0", grey = "|cffaaaaaa", white = "|cffffffff"}
-- the brand colour follows the theme (Kit.lua sets NS.C.brand once saved data has loaded)
NS.C.brand = "|cff59e68c"
function NS.say(msg)
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(NS.C.brand .. NS.NAME .. "|r " .. tostring(msg)) end
end

-- ---------------------------------------------------------------- time and money
function NS.now() return (GetServerTime and GetServerTime()) or (time and time()) or 0 end
function NS.day(t) return math.floor((t or NS.now()) / 86400) end
-- "12g 34s 5c", shortest form, coins in their colours; plain = no colours (for sorting text and tests)
function NS.money(c, plain)
  if type(c) ~= "number" then return plain and "-" or (NS.C.grey .. "-|r") end
  local neg = c < 0
  c = math.floor(math.abs(c) + 0.5)
  local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local G, S, K = "|cffffd35ag|r", "|cffc7c7cfs|r", "|cffeda55fc|r"
  if plain then G, S, K = "g", "s", "c" end
  local out = {}
  if g > 0 then table.insert(out, (BreakUpLargeNumbers and BreakUpLargeNumbers(g) or tostring(g)) .. G) end
  if s > 0 then table.insert(out, s .. S) end
  if k > 0 or #out == 0 then
    if g < 100 then table.insert(out, k .. K) end -- copper is noise on big numbers
  end
  if #out == 0 then table.insert(out, "0" .. K) end
  return (neg and "-" or "") .. table.concat(out, " ")
end
-- "3 min", "2 h", "5 days"
function NS.ago(t)
  if type(t) ~= "number" or t <= 0 then return "never" end
  local d = NS.now() - t
  if d < 90 then return "just now" end
  if d < 5400 then return math.floor(d / 60 + 0.5) .. " min ago" end
  if d < 129600 then return math.floor(d / 3600 + 0.5) .. " h ago" end
  local n = math.floor(d / 86400 + 0.5)
  return n .. (n == 1 and " day ago" or " days ago")
end

-- ---------------------------------------------------------------- items
-- (1.2.0) Price keys. Most items are priced by item id. Gear with a random suffix ("of the Bear", "of the Eagle") is
-- priced per suffix: its key is "id:suffix", so a Bandit Cinch of the Monkey and one of the Eagle each get their own
-- prices. Every variant is also counted under the plain id, the price of "any of them".
-- key from a number (itself), an item link, an "item:..." string or the auction house's itemKey table
function NS.keyOf(x)
  if type(x) == "number" then return x end
  if type(x) == "table" then
    local id = x.itemID
    if not id then return nil end
    local s = tonumber(x.itemSuffix or 0) or 0
    return s ~= 0 and (id .. ":" .. s) or id
  end
  if type(x) ~= "string" then return nil end
  local id, sfx = x:match("item:(%d+):[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:(%-?%d*)")
  if not id then
    id = x:match("^(%d+):(%-?%d+)$") and x or nil
    if id then return x end
    return tonumber(x:match("item:(%d+)") or x:match("^(%d+)$"))
  end
  sfx = tonumber(sfx)
  if sfx and sfx ~= 0 then
    local key = id .. ":" .. sfx
    local full = x:match("|h%[(.-)%]|h")
    if full then NS.learnSuffix(key, full) end
    return key
  end
  return tonumber(id)
end
-- (2.10.0) suffix names, learned from every link and auction house name seen ("Abjurer's Bands of the Owl" teaches
-- suffix 1234 = " of the Owl"), kept account-wide in LootGoblinDB.sfx, so a suffix key always gets its full name
function NS.learnSuffix(key, full)
  local db = rawget(_G, "LootGoblinDB")
  if type(db) ~= "table" or type(key) ~= "string" or type(full) ~= "string" then return end
  local sfx = tonumber(key:match(":(%-?%d+)$"))
  local base = sfx and NS.item(NS.baseId(key))
  if not (base and #full > #base and full:sub(1, #base) == base) then return end
  db.sfx = db.sfx or {}
  if not db.sfx[sfx] then db.sfx[sfx] = full:sub(#base + 1) end
end
-- an item's full name: a suffix key gets its suffix ("Abjurer's Bands of the Owl")
function NS.fullName(key)
  local name = NS.item(NS.baseId(key))
  if type(key) ~= "string" or not name then return name end
  local db = rawget(_G, "LootGoblinDB")
  local s = type(db) == "table" and db.sfx and db.sfx[tonumber(key:match(":(%-?%d+)$"))]
  return s and (name .. s) or name
end
-- the plain item id of a key
function NS.baseId(key)
  if type(key) == "number" then return key end
  return tonumber(tostring(key or ""):match("^(%d+)"))
end
-- name, link, quality, vendor price, icon for an item id (or a price key); nil fields until the game has it cached
function NS.item(id)
  if type(id) == "string" then id = NS.baseId(id) end
  if type(id) ~= "number" then return nil end
  local gi = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local name, link, q, _, _, _, _, _, _, icon, vendor = NS.V(gi, id)
  if not name then
    local req = C_Item and C_Item.RequestLoadItemDataByID
    if req then NS.V(req, id) end
    name = NS.V(C_Item and C_Item.GetItemNameByID, id)
  end
  if not icon then icon = NS.V(C_Item and C_Item.GetItemIconByID, id) or NS.V(GetItemIcon, id) end
  -- (1.3.0) the built-in data fills in what the game hasn't loaded yet
  if (not name or not vendor or vendor == 0) and NS.db then
    local d = NS.db.get(id)
    if d then name = name or d.name; q = q or d.q; if not vendor or vendor == 0 then vendor = d.vendor end end
  end
  return name or ("item " .. id), link, q or 1, vendor or 0, icon or 134400
end
-- (2.14.0) an item's item level, for gear only (armor and weapons): nil for reagents, trade goods, consumables and
-- the rest, whose level means nothing to a buyer. itemKey (from a browse result) wins when it names a level; then the
-- built-in data; then the game's item info for items the data doesn't know.
function NS.ilvl(key, itemKey)
  local id = NS.baseId(key)
  if type(id) ~= "number" then return nil end
  local d = NS.db and NS.db.get(id)
  local lvl
  if d then
    if d.kind ~= "A" and d.kind ~= "W" then return nil end
    lvl = d.level
  else
    -- not in the data: the game's class says whether it's gear; not loaded yet, only a browse result's level counts
    local _, _, _, l, _, _, _, _, _, _, _, cls = NS.V((C_Item and C_Item.GetItemInfo) or GetItemInfo, id)
    if cls ~= nil and cls ~= 2 and cls ~= 4 then return nil end
    if cls ~= nil then lvl = l end
  end
  local k = type(itemKey) == "table" and tonumber(itemKey.itemLevel)
  if k and k > 0 then return k end
  lvl = tonumber(lvl)
  return lvl and lvl > 0 and lvl or nil
end
local QHEX = {[0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80"}
function NS.qhex(q) return "|cff" .. (QHEX[q or 1] or "ffffff") end
-- the item id in a link or "item:123" string
function NS.idOf(link)
  if type(link) == "number" then return link end
  return tonumber(tostring(link or ""):match("item:(%d+)"))
end

-- ---------------------------------------------------------------- saved data
-- LootGoblinDB (account-wide) = {v, cfg, realms = {[realm key] = Prices.lua's and Ledger.lua's data}}
NS.DEFAULTS = {
  theme = "undermine",
  edges = "round",   -- "round" or "square": the whole window's corners (Settings > Look)
  tip = {ilvl = true, value = true, low = true, listed = true, trend = true, vendor = true, disenchant = true, sales = true},
  dealPct = 70,      -- a listing is a deal at or under this percent of its Goblin worth (Snatch at)
  dealMin = 5000,    -- and when it makes at least this much (copper) after the auction house's cut
  undercut = "copper", -- "copper" (1 copper under), "silver" (1 silver under), "pct1", "pct5" or "match"
  floorPct = 80,     -- never post under this percent of Goblin worth (or under what a vendor pays)
  duration = 2,      -- 1 = 12 h, 2 = 24 h, 3 = 48 h
  roundSilver = false, -- prices in whole silver (Forever's auction house takes copper)
  withAH = true,     -- the window opens beside the auction house
  chat = true,       -- (2.8.0) a chat line for each post (fees, what you'd make) and each sale (what you'll get)
}
local function fill(t, d)
  for k, v in pairs(d) do
    if type(v) == "table" then
      if type(t[k]) ~= "table" then t[k] = {} end
      fill(t[k], v)
    elseif t[k] == nil then t[k] = v end
  end
end
function NS.DB()
  if type(LootGoblinDB) ~= "table" then LootGoblinDB = {} end
  local d = LootGoblinDB
  if not d.v then d.v = 1 end
  if type(d.cfg) ~= "table" then d.cfg = {} end
  -- (2.0.1) Forever's auction house takes copper: the 1.x defaults (1 silver under, whole silver) become 1 copper
  -- under and exact prices, once, for players who never changed them
  if not d.cfg.v2 then
    if d.cfg.undercut == nil or d.cfg.undercut == "silver" then d.cfg.undercut = "copper" end
    if d.cfg.roundSilver == nil or d.cfg.roundSilver == true then d.cfg.roundSilver = false end
    d.cfg.v2 = true
  end
  fill(d.cfg, NS.DEFAULTS)
  if type(d.realms) ~= "table" then d.realms = {} end
  return d
end
function NS.cfg() return NS.DB().cfg end
-- this auction house: realm and faction (each faction had its own auction house in the original game)
-- (1.5.1) Forever's client can answer GetRealmName with an empty name, which filed everything under "-Horde": the
-- normalized name or the player's full name supply it, and "Forever" when nothing does
function NS.realmName()
  local function ok(x) return type(x) == "string" and x ~= "" and x or nil end
  local r = ok(NS.V(GetRealmName)) or ok(NS.V(GetNormalizedRealmName)) or ok(select(2, NS.V(UnitFullName, "player")))
  return r or "Forever"
end
function NS.realmKey()
  local f = NS.V(UnitFactionGroup, "player") or "Neutral"
  return NS.realmName() .. "-" .. f
end
function NS.realm()
  local all = NS.DB().realms
  local k = NS.realmKey()
  -- prices saved under an empty or stand-in realm name move to the real one, once
  if type(all[k]) ~= "table" then
    local f = k:match("%-([^%-]+)$") or ""
    for _, old in ipairs({"-" .. f, "Forever-" .. f, "Realm-" .. f}) do
      if old ~= k and type(all[old]) == "table" then all[k], all[old] = all[old], nil; break end
    end
  end
  local r = all[k]
  if type(r) ~= "table" then r = {}; all[k] = r end
  if type(r.items) ~= "table" then r.items = {} end
  if type(r.deals) ~= "table" then r.deals = {} end
  if type(r.ledger) ~= "table" then r.ledger = {} end
  if type(r.seen) ~= "table" then r.seen = {} end
  r.rules = nil -- (2.1.0) per-item rules are gone; any saved ones are dropped
  r.lastFull, r.lastScan = r.lastFull or 0, r.lastScan or 0
  return r
end

-- ---------------------------------------------------------------- events
-- NS.on("EVENT", fn): game events and our own messages (NS.emit) share one list
local handlers = {}
local ev = CreateFrame("Frame")
NS.eventFrame = ev
function NS.on(e, fn)
  if not handlers[e] then
    handlers[e] = {}
    if e:upper() == e and not e:find("^LG_") then pcall(ev.RegisterEvent, ev, e) end
  end
  table.insert(handlers[e], fn)
end
local function dispatch(e, ...)
  local list = handlers[e]
  if not list then return end
  for _, fn in ipairs(list) do
    local ok, err = pcall(fn, ...)
    if not ok then
      NS.lastError = tostring(err)
      if NS.selfCheck and NS.selfCheck.record then NS.selfCheck.record("event " .. e, err) end
    end
  end
end
function NS.emit(e, ...) dispatch(e, ...) end
ev:SetScript("OnEvent", function(_, e, ...) dispatch(e, ...) end)
-- ahOpen: the auction house window is open now
NS.on("AUCTION_HOUSE_SHOW", function() NS.ahOpen = true end)
NS.on("AUCTION_HOUSE_CLOSED", function() NS.ahOpen = false end)

-- run fn on the next frame (or now, where the game has no timer)
function NS.later(sec, fn)
  if C_Timer and C_Timer.After then C_Timer.After(sec or 0, fn) else fn() end
end

-- ---------------------------------------------------------------- login
NS.on("ADDON_LOADED", function(name)
  if name ~= NS.ADDON then return end
  NS.DB()
  NS.loaded = true
  NS.emit("LG_LOADED")
end)
NS.on("PLAYER_LOGIN", function()
  if not NS.loaded then NS.DB(); NS.loaded = true; NS.emit("LG_LOADED") end
  NS.emit("LG_LOGIN")
end)

-- ---------------------------------------------------------------- slash command
NS.HELP = {
  {"", "open or close the window"},
  {"scan", "full scan of the auction house (once every 15 minutes)"},
  {"quick", "quick scan: lowest price of everything listed"},
  {"deals", "open Deals"}, {"sell", "open Sell"}, {"auctions", "open My auctions"},
  {"ledger", "open the Ledger"}, {"database", "open the Database"}, {"charts", "open Charts"}, {"settings", "open Settings"}, {"guide", "open the feature guide"},
  {"price <item>", "an item's prices in chat (shift-click it in)"},
  {"selftest", "run the self-check, then /reload to save it"},
  {"reset", "put the window back in the middle"},
}
local PAGES = {charts = "charts", deals = "deals", sell = "sell", auctions = "auctions", ledger = "ledger", database = "database", db = "database", settings = "settings", guide = "guide", overview = "overview"}
function NS.slash(msg)
  msg = tostring(msg or "")
  local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "" then if NS.ui and NS.ui.toggle then NS.ui.toggle() end
  elseif PAGES[cmd] then if NS.ui and NS.ui.open then NS.ui.open(PAGES[cmd]) end
  elseif cmd == "scan" or cmd == "full" then
    local ok, why = NS.scan.full(); if not ok then NS.say(why) end
  elseif cmd == "quick" then
    local ok, why = NS.scan.quick(); if not ok then NS.say(why) end
  elseif cmd == "price" then
    local id = NS.idOf(rest) or tonumber(rest)
    if not id then NS.say("shift-click an item after /goblin price"); return end
    local i = NS.P.info(id)
    NS.say(string.format("%s: snatch at %s, Goblin worth %s, lowest %s (%s), %d listed", select(2, NS.item(id)) or NS.item(id),
      NS.money(i.buy), NS.money(i.sell), NS.money(i.lo), NS.ago(i.seen), i.q or 0))
  elseif cmd == "selftest" then if NS.selfCheck and NS.selfCheck.run then NS.selfCheck.run() end
  elseif cmd == "reset" then
    NS.cfg().pos = nil
    if NS.ui and NS.ui.place then NS.ui.place() end
    NS.say("window back in the middle")
  else
    NS.say("commands:")
    for _, h in ipairs(NS.HELP) do NS.say(NS.C.gold .. "/goblin " .. h[1] .. "|r  " .. h[2]) end
  end
end
SLASH_LOOTGOBLIN1, SLASH_LOOTGOBLIN2 = "/goblin", "/lgg"
SlashCmdList.LOOTGOBLIN = NS.slash

-- the game's addon menu (minimap compartment)
function LootGoblin_OnCompartmentClick() if NS.ui and NS.ui.toggle then NS.ui.toggle() end end
function LootGoblin_OnCompartmentEnter(_, btn)
  if not GameTooltip then return end
  GameTooltip:SetOwner(btn or UIParent, "ANCHOR_LEFT")
  GameTooltip:AddLine(NS.NAME)
  GameTooltip:AddLine("Click to open. /goblin help lists the commands.", 1, 1, 1, true)
  GameTooltip:Show()
end
function LootGoblin_OnCompartmentLeave() if GameTooltip then GameTooltip:Hide() end end
