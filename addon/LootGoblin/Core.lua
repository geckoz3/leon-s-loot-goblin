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
  -- (2.16.0) the vendor price: the game's (now, or saved from an earlier time), the built-in data's only when the
  -- game has never told us (NS.vendor)
  local from
  vendor, from = NS.vendorOf(id, link and name, vendor)
  -- (1.3.0) the built-in data fills in what the game hasn't loaded yet
  if (not name or not q) and NS.db then
    local d = NS.db.get(id)
    if d then name = name or d.name; q = q or d.q end
  end
  return name or ("item " .. id), link, q or 1, vendor or 0, icon or 134400, from
end

-- ---------------------------------------------------------------- vendor prices (2.16.0)
-- The game knows every item's vendor price (GetItemInfo's sell price), but only tells an addon once the item has
-- loaded on this computer, and during a full scan most haven't. Every vendor price the game reports is now saved in
-- LootGoblinDB.vendor (account-wide: an item vendors for the same on every realm), so it's known after a /reload or a
-- relog even when the item isn't loaded, and a loader asks the game, a few items at a time, for the items whose price
-- isn't saved yet. The built-in data (the original game's prices, some wrong on Forever: Glowing Scorpid Blood says
-- 20s 80c, the game 11s 80c) is the last resort, and is marked as such wherever it's shown.
--   NS.vendor(key) -> copper, "game" | "data"; or nil when neither knows
-- A price of 0 from the game is kept: vendors won't buy that item.
NS.VQ = {list = {}, head = 1, tail = 0, want = {}, wait = {}, tries = {}, nwait = 0, gaveUp = 0, asked = 0, got = 0,
  BATCH = 8, EVERY = 0.25, MAXWAIT = 40, TIMEOUT = 15, TRIES = 3}
function NS.vendorStore()
  local db = rawget(_G, "LootGoblinDB")
  if type(db) ~= "table" then return nil end
  if type(db.vendor) ~= "table" then db.vendor = {} end
  return db.vendor
end
local function clock() return (GetTime and GetTime()) or NS.now() end
-- the game's vendor price for an item it has loaded now, or nil
function NS.liveVendor(id)
  local name, _, _, _, _, _, _, _, _, _, v = NS.V((C_Item and C_Item.GetItemInfo) or GetItemInfo, id)
  if name and type(v) == "number" and v >= 0 then return v end
  return nil
end
-- keep what the game said; it also settles the item in the loader
function NS.saveVendor(id, v)
  if type(id) ~= "number" or type(v) ~= "number" or v < 0 then return nil end
  local s = NS.vendorStore()
  if s and s[id] ~= v then s[id] = v end
  local q = NS.VQ
  if q.wait[id] then q.wait[id] = nil; q.nwait = q.nwait - 1; q.got = q.got + 1 end
  q.want[id] = nil
  return v
end
-- the price from what GetItemInfo already gave (name only when the game has the item), else saved, else the data
function NS.vendorOf(id, name, live)
  if name and type(live) == "number" and live >= 0 then return NS.saveVendor(id, live), "game" end
  local s = NS.vendorStore()
  local saved = s and s[id]
  if type(saved) == "number" then return saved, "game" end
  NS.wantVendor(id)
  local d = NS.db and NS.db.get(id)
  if d and d.vendor then return d.vendor, "data" end
  return nil
end
function NS.vendor(key)
  local id = NS.baseId(key)
  if type(id) ~= "number" then return nil end
  local v = NS.liveVendor(id)
  if v then return NS.saveVendor(id, v), "game" end
  return NS.vendorOf(id)
end
-- queue an item for the loader, unless its price is saved, it's queued, waiting, or the game never answered
function NS.wantVendor(id)
  id = NS.baseId(id)
  if type(id) ~= "number" then return end
  local q = NS.VQ
  if q.want[id] or q.wait[id] or (q.tries[id] or 0) >= q.TRIES then return end
  local s = NS.vendorStore()
  if s and s[id] then return end
  q.want[id] = true
  q.tail = q.tail + 1
  q.list[q.tail] = id
  NS.vendorKick()
end
function NS.vendorKick()
  local q = NS.VQ
  if q.ticking then return end
  q.ticking = true
  NS.later(q.EVERY, NS.vendorTick)
end
-- the loader: every EVERY seconds, ask the game for up to BATCH items, with at most MAXWAIT waiting for an answer;
-- an answer that never comes is asked again after TIMEOUT seconds, TRIES times in all. It rests while a full scan
-- reads the auction house, so the scan never stutters.
function NS.vendorTick()
  local q = NS.VQ
  q.ticking = nil
  local now = clock()
  for id, t in pairs(q.wait) do
    local v = NS.liveVendor(id)
    if v then NS.saveVendor(id, v)
    elseif now - t > q.TIMEOUT then
      q.wait[id] = nil; q.nwait = q.nwait - 1
      if (q.tries[id] or 0) < q.TRIES then q.want[id] = true; q.tail = q.tail + 1; q.list[q.tail] = id
      else q.gaveUp = q.gaveUp + 1 end
    end
  end
  local busy = NS.scan and NS.scan.busy == "full"
  if not busy then
    local req = (C_Item and C_Item.RequestLoadItemDataByID) or nil
    local s = NS.vendorStore() or {}
    local n = 0
    while n < q.BATCH and q.nwait < q.MAXWAIT and q.head <= q.tail do
      local id = q.list[q.head]
      q.list[q.head] = nil
      q.head = q.head + 1
      if q.want[id] then
        q.want[id] = nil
        if not s[id] then
          local v = NS.liveVendor(id)
          if v then NS.saveVendor(id, v)
          else
            q.wait[id] = now; q.nwait = q.nwait + 1
            q.tries[id] = (q.tries[id] or 0) + 1
            q.asked = q.asked + 1
            if req then NS.V(req, id) end
            n = n + 1
          end
        end
      end
    end
  end
  if q.head > q.tail then q.list, q.head, q.tail = {}, 1, 0 end
  if q.nwait > 0 or q.head <= q.tail then NS.vendorKick() end
end
-- "  built-in" in grey after a vendor price from the built-in data, so it's never taken for the game's
function NS.vendorNote(from) return from == "data" and (NS.C.grey .. "  built-in|r") or "" end
-- how many are queued (not yet asked) and waiting for an answer
function NS.vendorPending()
  local q = NS.VQ
  local n = 0
  for _ in pairs(q.want) do n = n + 1 end
  return n, q.nwait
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
  dealPct = 70,      -- a listing is a deal at or under this percent of its Goblin's haul (Snatch at)
  dealMin = 5000,    -- and when it makes at least this much (copper) after the auction house's cut
  undercut = "copper", -- "copper" (1 copper under), "silver" (1 silver under), "pct1", "pct5" or "match"
  floorPct = 80,     -- never post under this percent of Goblin's haul (or under what a vendor pays)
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

-- ---------------------------------------------------------------- vendor prices: events (2.16.0, see NS.vendor)
-- every vendor price the game reports is kept, whoever asked for the item
NS.on("GET_ITEM_INFO_RECEIVED", function(id, ok)
  if type(id) ~= "number" then return end
  if ok == false then
    -- the game has no such item: stop asking
    local q = NS.VQ
    if q.wait[id] then q.wait[id] = nil; q.nwait = q.nwait - 1 end
    q.want[id], q.tries[id] = nil, q.TRIES
    return
  end
  local v = NS.liveVendor(id)
  if v then NS.saveVendor(id, v) end
end)
-- the items in your bags (always loaded) are saved straight away; every item priced on this auction house and every
-- deal without a saved price goes to the loader, a few seconds after login so it never slows the login down
function NS.vendorSweep(all)
  local slots, info = NS.api("Container", "GetContainerNumSlots"), NS.api("Container", "GetContainerItemInfo")
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, NS.V(slots, bag) or 0 do
      local i = NS.V(info, bag, slot)
      if type(i) == "table" and type(i.itemID) == "number" then NS.vendor(i.itemID) end
    end
  end
  if not all then return end
  local r = NS.realm()
  for k in pairs(r.items) do NS.wantVendor(k) end
  for _, d in ipairs(r.deals) do NS.wantVendor(d.id) end
end
NS.on("AUCTION_HOUSE_SHOW", function() NS.vendorSweep(false) end)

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
  NS.later(8, function() NS.vendorSweep(true) end)
end)

-- ---------------------------------------------------------------- slash command
NS.HELP = {
  {"", "open or close the window"},
  {"scan", "full scan of the auction house (once every 15 minutes)"},
  {"quick", "quick scan: lowest price of everything listed"},
  {"deals", "open Deals"}, {"sell", "open Sell"}, {"auctions", "open My auctions"}, {"lists", "open Shopping lists"}, {"crafting", "open Crafting"},
  {"ledger", "open the Ledger"}, {"database", "open the Database"}, {"charts", "open Charts"}, {"settings", "open Settings"}, {"guide", "open the feature guide"},
  {"price <item>", "an item's prices in chat (shift-click it in)"},
  {"fav <item>", "make an item a favorite, or not (shift-click it in)"},
  {"mail", "at the mailbox: take the gold and items out of every auction house mail"},
  {"selftest", "run the self-check, then /reload to save it"},
  {"reset", "put the window back in the middle"},
}
local PAGES = {crafting = "crafting", craft = "crafting", lists = "shopping", shopping = "shopping", charts = "charts", deals = "deals", sell = "sell", auctions = "auctions", ledger = "ledger", database = "database", db = "database", settings = "settings", guide = "guide", overview = "overview"}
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
    NS.say(string.format("%s: snatch at %s, Goblin's haul %s, lowest %s (%s), %d listed", select(2, NS.item(id)) or NS.item(id),
      NS.money(i.buy), NS.money(i.sell), NS.money(i.lo), NS.ago(i.seen), i.q or 0))
  elseif cmd == "fav" or cmd == "favorite" then
    -- (2.17.0) the item shift-clicked in: a favorite, or not any more
    local key = NS.keyOf(rest) or tonumber(rest)
    if key == nil or not NS.lists then NS.say("shift-click an item after /goblin fav"); return end
    local on = NS.lists.toggleFav(key)
    NS.say((NS.fullName(key) or NS.item(NS.baseId(key))) .. (on and " is a favorite now (Browse > Favorites)." or " is no longer a favorite."))
  elseif cmd == "mail" then
    -- (2.21.0) mail pickup
    local ok, why = NS.ledger.pickup.start(); if not ok then NS.say(why) end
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
