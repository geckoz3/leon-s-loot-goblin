-- Leon's Loot Goblin: favorites and shopping lists (2.17.0).
--  * Favorites: star an item (Browse's listings panel, the Database card, /goblin fav). Browse's Favorites category lists
--    them with their last prices, its search box searches them by name (no auction house needed), and Refresh checks
--    each one's listings now, one item at a time.
--  * Shopping lists (the Shopping lists page): named lists of items and how many to buy. Each item remembers how many
--    you had when it went on the list, so the list counts what you've bought since (bags and bank) and shows what's
--    left. Find (or Buy next) opens the item on Browse with How many set to what's left; Next item on Browse moves on.
--  * Other addons can hand a list over through LootGoblin.API.v1.SetShoppingList (Leon's Academy's Skill-Up Helper
--    sends what a route still needs to buy) and open it with OpenShoppingList.
-- Both are account-wide (LootGoblinDB.favs = {[price key] = when added}; LootGoblinDB.lists = {{name, items =
-- {{key, n, base}}, src, made}}): an item is a favorite on every realm, and a list is for any character.
local _, NS = ...
NS = NS or {}
local UI = NS.ui
local LS = {MAXITEMS = 200, MAXNAME = 40}
NS.lists = LS

-- ---------------------------------------------------------------- saved data
function LS.favs()
  local db = NS.DB()
  if type(db.favs) ~= "table" then db.favs = {} end
  return db.favs
end
function LS.all()
  local db = NS.DB()
  if type(db.lists) ~= "table" then db.lists = {} end
  return db.lists
end
local function trim(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function plainName(key) return (NS.fullName(key) or (NS.item(NS.baseId(key))) or "") end

-- ---------------------------------------------------------------- favorites
-- a price key (an id, or "id:suffix" for one random suffix) from anything NS.keyOf takes
function LS.isFav(x)
  local key = NS.keyOf(x)
  return key ~= nil and LS.favs()[key] ~= nil
end
function LS.setFav(x, on)
  local key = NS.keyOf(x)
  if key == nil then return false end
  LS.favs()[key] = on and (LS.favs()[key] or NS.now()) or nil
  NS.emit("LG_LISTS")
  return true
end
function LS.toggleFav(x)
  local on = not LS.isFav(x)
  LS.setFav(x, on)
  return on
end
-- the favorites whose name has text in it (case ignored; all of them for no text), by name
function LS.favKeys(text)
  text = trim(text):lower()
  local out, names = {}, {}
  for key in pairs(LS.favs()) do
    local n = plainName(key)
    if text == "" or n:lower():find(text, 1, true) then table.insert(out, key); names[key] = n:lower() end
  end
  table.sort(out, function(a, b)
    if names[a] ~= names[b] then return names[a] < names[b] end
    return tostring(a) < tostring(b)
  end)
  return out
end
function LS.favCount() local n = 0; for _ in pairs(LS.favs()) do n = n + 1 end; return n end

-- the auction house's itemKey for a price key, for a live look at its listings
function LS.itemKey(key)
  local id = NS.baseId(key)
  if not id then return nil end
  local k = NS.V(NS.api("AuctionHouse", "MakeItemKey"), id)
  k = type(k) == "table" and {itemID = k.itemID or id, itemLevel = k.itemLevel or 0, itemSuffix = k.itemSuffix or 0,
    battlePetSpeciesID = k.battlePetSpeciesID or 0} or {itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0}
  local sfx = type(key) == "string" and tonumber(key:match(":(%-?%d+)$"))
  if sfx then k.itemSuffix = sfx end
  return k
end

-- ---------------------------------------------------------------- what you have
-- how many of an item you have, bags and bank (the bank counts once you've opened it this session or before);
-- a suffix key counts every variant of its item
function LS.have(key)
  local id = NS.baseId(key)
  if not id then return 0 end
  local f = (C_Item and C_Item.GetItemCount) or rawget(_G, "GetItemCount")
  local n = NS.V(f, id, true)
  if type(n) == "number" then return n end
  -- no count from the game: the bags, slot by slot
  n = 0
  local slots, info = NS.api("Container", "GetContainerNumSlots"), NS.api("Container", "GetContainerItemInfo")
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, NS.V(slots, bag) or 0 do
      local i = NS.V(info, bag, slot)
      if type(i) == "table" and i.itemID == id then n = n + (i.stackCount or 1) end
    end
  end
  return n
end

-- ---------------------------------------------------------------- shopping lists
-- a list item: {key, n = how many to buy, base = how many you had when it went on}. What you've bought since is what
-- you have over base; what's left is n less that.
function LS.got(it) return math.max(0, math.min(it.n or 0, LS.have(it.key) - (it.base or 0))) end
function LS.left(it) return math.max(0, (it.n or 0) - LS.got(it)) end
-- one of an item to buy: the lowest at the last scan or live look, else Goblin's haul; and which it is
function LS.each(key)
  local it = NS.P.item(key)
  if it and it.lo then return it.lo, "lowest" end
  local v = NS.P.value(key)
  if v then return v, "worth" end
  return nil
end
-- a list's sums: items on it, items with some left to buy, the cost of what's left (and how many have no price)
function LS.sums(l)
  local n, open, cost, unpriced = 0, 0, 0, 0
  for _, it in ipairs(l and l.items or {}) do
    n = n + 1
    local left = LS.left(it)
    if left > 0 then
      open = open + 1
      local e = LS.each(it.key)
      if e then cost = cost + e * left else unpriced = unpriced + 1 end
    end
  end
  return n, open, cost, unpriced
end
function LS.find(name)
  for i, l in ipairs(LS.all()) do if l.name == name then return l, i end end
  return nil
end
-- a name no other list has: "Herbs", then "Herbs (2)"
function LS.freeName(name, except)
  name = trim(name):sub(1, LS.MAXNAME)
  if name == "" then name = "Shopping list" end
  local try, i = name, 1
  while true do
    local l = LS.find(try)
    if not l or l == except then return try end
    i = i + 1
    try = name .. " (" .. i .. ")"
  end
end
-- the list the Shopping lists page shows, and Browse adds to and moves through: the one picked last, else the first
function LS.cur()
  local db = NS.DB()
  local l = db.listCur and LS.find(db.listCur)
  if l then return l end
  return LS.all()[1]
end
function LS.pickList(l)
  NS.DB().listCur = l and l.name or nil
  LS.sel = nil
  NS.emit("LG_LISTS")
end
function LS.new(name)
  local l = {name = LS.freeName(name), items = {}, made = NS.now()}
  table.insert(LS.all(), l)
  LS.pickList(l)
  return l
end
-- the current list, or a new one called "Shopping list" when there's none
function LS.curOrNew() return LS.cur() or LS.new("Shopping list") end
function LS.rename(l, name)
  if not l then return false, "pick a list first" end
  name = trim(name)
  if name == "" then return false, "type the new name in the box first" end
  local was = l.name
  l.name = LS.freeName(name, l)
  if NS.DB().listCur == was then NS.DB().listCur = l.name end
  NS.emit("LG_LISTS")
  return true
end
function LS.remove(l)
  for i, x in ipairs(LS.all()) do
    if x == l then
      table.remove(LS.all(), i)
      if NS.DB().listCur == l.name then NS.DB().listCur = nil end
      LS.sel = nil
      NS.emit("LG_LISTS")
      return true
    end
  end
  return false
end
function LS.itemOf(l, key)
  for i, it in ipairs(l and l.items or {}) do if it.key == key then return it, i end end
  return nil
end
-- add n of an item (a price key) to a list; already on it: n more to buy
function LS.add(l, key, n)
  key = NS.keyOf(key)
  n = math.floor(tonumber(n) or 1)
  if not l then return false, "pick a list first" end
  if key == nil then return false, "no such item" end
  if n < 1 then return false, "how many must be 1 or more" end
  local it = LS.itemOf(l, key)
  if it then it.n = (it.n or 0) + n
  else
    if #l.items >= LS.MAXITEMS then return false, "a list holds " .. LS.MAXITEMS .. " items at most" end
    it = {key = key, n = n, base = LS.have(key)}
    table.insert(l.items, it)
  end
  NS.emit("LG_LISTS")
  return true, it
end
-- how many to buy in all (what's bought so far still counts toward it); 0 or less takes it off the list
function LS.setCount(l, key, n)
  local it, i = LS.itemOf(l, key)
  if not it then return false, "it isn't on this list" end
  n = math.floor(tonumber(n) or 0)
  if n < 1 then table.remove(l.items, i); if LS.sel == key then LS.sel = nil end
  else it.n = n end
  NS.emit("LG_LISTS")
  return true
end
function LS.drop(l, key) return LS.setCount(l, key, 0) end
-- the next item with some left to buy after the one given (from the top when it's the last, or not on the list)
function LS.nextOf(l, after)
  local items = l and l.items or {}
  local start = 0
  for i, it in ipairs(items) do if it.key == after then start = i end end
  for k = 1, #items do
    local it = items[(start + k - 1) % #items + 1]
    if LS.left(it) > 0 and it.key ~= after then return it end
  end
  return nil
end
-- the current list's entry for an item, when it's on it
function LS.onCur(key)
  local l = LS.cur()
  local it = l and LS.itemOf(l, key)
  return it, l
end
-- an item typed in the add box: the one shift-clicked into it, else the exact name, else the only item with that in its
-- name; nil and why when it can't tell
function LS.resolve(text)
  text = trim(text)
  if text == "" then return nil, "type an item's name or shift-click it into the box" end
  if LS.typedKey ~= nil and plainName(LS.typedKey):lower() == text:lower() then return LS.typedKey end
  local id = NS.db and NS.db.idByName(text)
  if id then return id end
  local hits = NS.db and NS.db.search(text, 6) or {}
  if #hits == 1 then return hits[1] end
  for _, k in ipairs(hits) do if plainName(k):lower() == text:lower() then return k end end
  if #hits == 0 then return nil, "no item called \"" .. text .. "\"" end
  return nil, #hits .. (#hits >= 6 and " or more" or "") .. " items have \"" .. text .. "\" in their name: type the whole name, or shift-click the item"
end

-- ---------------------------------------------------------------- lists from other addons (the API, below)
-- items: {{id or itemID or key, n or count}, ...} (also {id, n} by position). A list of the same name this caller sent
-- before is replaced, and what you have counts from now (the caller's numbers already leave out what you carry).
-- A list of that name you made yourself is left alone: the new one gets the caller's name after it.
function LS.fromAddon(caller, name, items)
  caller = trim(caller); name = trim(name)
  if caller == "" then caller = "another addon" end
  if name == "" then return false, "the list needs a name" end
  if type(items) ~= "table" then return false, "items must be a table" end
  local clean, seen = {}, {}
  for _, e in ipairs(items) do
    if type(e) == "table" then
      local key = NS.keyOf(e.key or e.id or e.itemID or e[1])
      local n = math.floor(tonumber(e.n or e.count or e[2]) or 0)
      if key ~= nil and n > 0 then
        if seen[key] then seen[key].n = seen[key].n + n
        elseif #clean < LS.MAXITEMS then
          seen[key] = {key = key, n = n, base = LS.have(key)}
          table.insert(clean, seen[key])
        end
      end
    end
  end
  local l = LS.find(name)
  if l and l.src ~= caller then
    name = name:sub(1, math.max(12, LS.MAXNAME - #caller - 3)) .. " (" .. caller .. ")"
    l = LS.find(name)
    if l and l.src ~= caller then l, name = nil, LS.freeName(name) end
  end
  if l then l.items, l.at = clean, NS.now()
  else
    l = {name = LS.freeName(name), items = clean, src = caller, made = NS.now(), at = NS.now()}
    table.insert(LS.all(), l)
  end
  LS.pickList(l)
  return true, l.name
end

-- ---------------------------------------------------------------- checking prices now
-- one live look per item, one after another (each waits for the last answer, or 6 seconds): for Refresh on
-- Browse's Favorites and Check prices on a list. Each answer updates the item's lowest price.
function LS.check(keys, what)
  if not NS.ahOpen then return false, "open the auction house first" end
  if LS.Q then return false, "already checking prices" end
  if NS.scan.busy then return false, "wait for the scan to finish" end
  if not keys or #keys == 0 then return false, "nothing to check" end
  LS.Q = {keys = keys, i = 0, what = what or "items", n = #keys}
  LS.step()
  return true
end
function LS.step()
  local q = LS.Q
  if not q then return end
  q.i = q.i + 1
  local key = q.keys[q.i]
  if key == nil or not NS.ahOpen then
    LS.Q = nil
    NS.say(string.format("prices checked: %d of %d %s.", math.min(q.i - 1, q.n), q.n, q.what))
    NS.emit("LG_LISTS")
    return
  end
  local token = {}
  q.token = token
  local function on() if LS.Q == q and q.token == token then q.token = nil; NS.later(0.3, LS.step) end end
  local ok = NS.scan.search(LS.itemKey(key), on)
  if ok then NS.later(6, on) else NS.later(0, on) end
  NS.emit("LG_LISTS")
end
-- "checking 3 of 12" while it runs
function LS.checking() local q = LS.Q; return q and string.format("checking %d of %d", math.min(q.i, q.n), q.n) or nil end
NS.on("AUCTION_HOUSE_CLOSED", function() LS.Q = nil end)

-- ---------------------------------------------------------------- Shopping lists page
UI.addPage("shopping", "Shopping lists", function(pf, K)
  local C = K.C
  local W, H = UI.BW, UI.BH
  local LW = 230
  local RW = W - LW - 10
  local function box(parent, w, h, size)
    local hold = CreateFrame("Frame", nil, parent)
    hold:SetSize(w, h)
    K.dress(hold, C.deep, 1, C.edge, 8)
    local e = CreateFrame("EditBox", nil, hold)
    e:SetPoint("TOPLEFT", 8, -2); e:SetPoint("BOTTOMRIGHT", -8, 2)
    e:SetFont(K.FONT, size or 13, ""); e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e.hold = hold
    return e
  end
  -- left: a name box with New, Rename and Delete, and the lists
  local top = K.card(pf, LW, 76)
  top:SetPoint("TOPLEFT")
  local nb = box(top, LW - 20, 26)
  nb.hold:SetPoint("TOPLEFT", 10, -9)
  nb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  nb.hint = K.text(nb.hold, 12, C.mute); nb.hint:SetPoint("LEFT", 10, 0); nb.hint:SetText("Name for a new list...")
  nb:SetScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == "") end)
  LS.nameBox = nb
  local bw = math.floor((LW - 20 - 12) / 3)
  LS.newBtn = K.button(top, "New", bw, 24, true)
  LS.newBtn:SetPoint("TOPLEFT", 10, -42)
  LS.newBtn.tip = "A new list, with the name in the box (or \"Shopping list\")."
  LS.newBtn:SetScript("OnClick", function() LS.new(nb:GetText()); nb:SetText(""); nb:ClearFocus() end)
  LS.renameBtn = K.button(top, "Rename", bw, 24)
  LS.renameBtn:SetPoint("LEFT", LS.newBtn, "RIGHT", 6, 0)
  LS.renameBtn.tip = "Give the list picked below the name in the box."
  LS.renameBtn:SetScript("OnClick", function()
    local ok, why = LS.rename(LS.cur(), nb:GetText())
    if ok then nb:SetText(""); nb:ClearFocus() else NS.say(why) end
  end)
  LS.delBtn = K.button(top, "Delete", bw, 24)
  LS.delBtn:SetPoint("LEFT", LS.renameBtn, "RIGHT", 6, 0)
  LS.delBtn.tip = "Delete the list picked below. Click twice: the first click asks."
  LS.delBtn:SetScript("OnClick", function()
    local l = LS.cur()
    if not l then return end
    if LS.delAsk ~= l then LS.delAsk = l; LS.refresh(); return end
    LS.delAsk = nil
    LS.remove(l)
    NS.say("deleted the list \"" .. l.name .. "\".")
  end)
  LS.listList = K.list(pf, LW, H - 86, {
    {"List", LW - 70, function(l) return l.name .. (l.src and (NS.C.grey .. "  " .. l.src .. "|r") or "") end},
    {"Left", 44, function(l) local _, open = LS.sums(l); return tostring(open) end, right = true},
  }, 22, function(l) LS.delAsk = nil; LS.pickList(l) end)
  LS.listList.chosen = function(l) return l == LS.cur() end
  LS.listList:SetPoint("TOPLEFT", 0, -86)

  -- right: the list's name, its sums, Buy next and Check prices, and the add box
  local head = K.card(pf, RW, 104)
  head:SetPoint("TOPLEFT", LW + 10, 0)
  LS.title = K.text(head, 14, C.line, K.BOLD); LS.title:SetPoint("TOPLEFT", 14, -12); LS.title:SetWidth(RW - 280)
  LS.sub = K.text(head, 11, C.mute); LS.sub:SetPoint("TOPLEFT", 14, -32); LS.sub:SetWidth(RW - 28)
  LS.nextBtn = K.button(head, "Buy next", 110, 26, true)
  LS.nextBtn:SetPoint("TOPRIGHT", -12, -9)
  LS.nextBtn.tip = "Open the next item with some left to buy on Browse, with How many set to what's left."
  LS.nextBtn:SetScript("OnClick", function()
    local l = LS.cur()
    local it = l and LS.nextOf(l, LS.sel)
    if not it then return end
    LS.sel = it.key
    local ok, why = LS.findOnBrowse(it.key)
    if not ok then NS.say(why) end
  end)
  LS.checkBtn = K.button(head, "Check prices", 110, 26)
  LS.checkBtn:SetPoint("RIGHT", LS.nextBtn, "LEFT", -8, 0)
  LS.checkBtn.tip = "Look up the listings of every item with some left to buy, one after another, for the lowest prices now."
  LS.checkBtn:SetScript("OnClick", function()
    local l, keys = LS.cur(), {}
    for _, it in ipairs(l and l.items or {}) do if LS.left(it) > 0 then table.insert(keys, it.key) end end
    local ok, why = LS.check(keys, "items on " .. (l and l.name or "the list"))
    if not ok then NS.say(why) end
  end)
  local al = K.label(head, "Add an item"); al:SetPoint("TOPLEFT", 14, -52)
  local ib = box(head, RW - 28 - 60 - 8 - 96 - 8, 26)
  ib.hold:SetPoint("TOPLEFT", 14, -66)
  ib.hint = K.text(ib.hold, 12, C.mute); ib.hint:SetPoint("LEFT", 10, 0); ib.hint:SetText("Type a name, or shift-click an item in...")
  ib:SetScript("OnTextChanged", function(self, user)
    self.hint:SetShown((self:GetText() or "") == "")
    if user then LS.typedKey = nil end
  end)
  LS.itemBox = ib
  local cb = box(head, 60, 26)
  cb.hold:SetPoint("LEFT", ib.hold, "RIGHT", 8, 0)
  if cb.SetNumeric then cb:SetNumeric(true) end
  if cb.SetMaxLetters then cb:SetMaxLetters(4) end
  cb.hint = K.text(cb.hold, 11, C.mute); cb.hint:SetPoint("LEFT", 8, 0); cb.hint:SetText("how many")
  cb:SetScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == "") end)
  LS.countBox = cb
  LS.addBtn = K.button(head, "Add", 96, 26, true)
  LS.addBtn:SetPoint("LEFT", cb.hold, "RIGHT", 8, 0)
  LS.addBtn.tip = "Put the item on this list (How many: 1 when empty). Already on it: How many becomes the number to buy. Makes a list when you have none."
  local function add()
    local ok, why = LS.addTyped(ib:GetText(), cb:GetText())
    if ok then ib:SetText(""); cb:SetText(""); ib:ClearFocus(); cb:ClearFocus(); LS.typedKey = nil
    elseif why then NS.say(why) end
  end
  LS.addBtn:SetScript("OnClick", add)
  ib:SetScript("OnEnterPressed", add)
  cb:SetScript("OnEnterPressed", add)

  -- the items
  LS.items = K.list(pf, RW, H - 114, {
    {"", 26, function(it) return it.key end, icon = true},
    {"Item", RW - 12 - 26 - 50 - 44 - 44 - 78 - 78 - 50 - 30, function(it) return UI.nameOf(it.key) end},
    {"To buy", 50, function(it) return tostring(it.n or 0) end, right = true},
    {"Got", 44, function(it) local g = LS.got(it); return g > 0 and (NS.C.green .. g .. "|r") or (NS.C.grey .. "0|r") end, right = true},
    {"Left", 44, function(it) local l = LS.left(it); return l > 0 and tostring(l) or (NS.C.green .. "done|r") end, right = true},
    {"Each", 78, function(it) local e, from = LS.each(it.key); return e and (NS.money(e) .. (from == "worth" and (NS.C.grey .. "*|r") or "")) or NS.money(nil) end, right = true},
    {"Cost", 78, function(it) local e, l = LS.each(it.key), LS.left(it); return (e and l > 0) and NS.money(e * l) or "" end, right = true},
    {"", 50, nil, button = "Find", click = function(it) LS.sel = it.key; local ok, why = LS.findOnBrowse(it.key); if not ok then NS.say(why) end end,
      usable = function() return NS.ahOpen, "open the auction house first" end},
    {"", 30, nil, button = "x", click = function(it) LS.drop(LS.cur(), it.key) end},
  }, 22, function(it)
    -- a click picks the item: its name and how many to buy go in the add box, to change the number
    LS.sel = it.key
    ib:SetText(plainName(it.key)); cb:SetText(tostring(it.n or 1))
    LS.typedKey = it.key
    LS.refresh()
  end)
  LS.items.chosen = function(it) return it.key == LS.sel end
  LS.items:SetPoint("TOPLEFT", LW + 10, -114)
end, function() LS.refresh() end, "browse")

-- the add box: a new item, or a new number for one already on the list
function LS.addTyped(text, count)
  local key, why = LS.resolve(text)
  if key == nil then return false, why end
  local l = LS.curOrNew()
  local n = tonumber(count or "")
  local it = LS.itemOf(l, key)
  if it then
    if not n then return false, "it's on the list already: type how many to buy in all" end
    LS.setCount(l, key, n)
    NS.say(n >= 1 and string.format("%s: %d to buy on %s.", plainName(key), n, l.name) or (plainName(key) .. " is off " .. l.name .. "."))
    return true
  end
  local ok, e = LS.add(l, key, n or 1)
  if not ok then return false, e end
  LS.sel = key
  NS.say(string.format("added %d %s to %s.", e.n, plainName(key), l.name))
  return true
end
-- an item on Browse: searched by name, its listings opened (How many: what's left on the current list)
function LS.findOnBrowse(key)
  if not NS.ahOpen then return false, "open the auction house first" end
  if NS.browse.node == NS.browse.FAV then NS.browse.node = nil end
  UI.open("browse")
  return NS.browse.search(NS.item(NS.baseId(key)) or "", key)
end
-- (shift-click) an item into the add box
function LS.put(key)
  if not LS.itemBox then return false end
  LS.itemBox:SetText(plainName(key))
  LS.typedKey = key
  LS.itemBox:ClearFocus()
  if LS.countBox and (LS.countBox:GetText() or "") == "" and LS.countBox.SetFocus then LS.countBox:SetFocus() end
  return true
end
function LS.refresh()
  if not LS.items then return end
  local all = LS.all()
  LS.listList:SetData(all, "No lists yet. Type a name and press New, or add an item: a list called Shopping list is made for it.")
  local l = LS.cur()
  LS.nameBox.hint:SetShown((LS.nameBox:GetText() or "") == "")
  LS.renameBtn:SetUsable(l ~= nil, "make a list first")
  LS.delBtn:SetUsable(l ~= nil, "make a list first")
  LS.delBtn:SetLabel(LS.delAsk and LS.delAsk == l and "Sure?" or "Delete")
  if not l then
    LS.title:SetText("No list yet")
    LS.sub:SetText("Make one on the left, or add an item below.")
    LS.items:SetData({}, "Add items with the box above, or from Browse (Add to list) and the Database.")
    LS.nextBtn:SetUsable(false, "nothing on a list yet"); LS.checkBtn:SetUsable(false, "nothing on a list yet")
    return
  end
  local n, open, cost, unpriced = LS.sums(l)
  LS.title:SetText(l.name)
  local bits = {n .. (n == 1 and " item" or " items"), open > 0 and (open .. " still to buy") or (n > 0 and (NS.C.green .. "all bought|r") or nil)}
  if cost > 0 then table.insert(bits, "about " .. NS.money(cost) .. " left to spend" .. (unpriced > 0 and (" (" .. unpriced .. " with no price)") or "")) end
  if l.src then table.insert(bits, "from " .. l.src .. " " .. NS.ago(l.at or l.made)) end
  local chk = LS.checking()
  if chk then table.insert(bits, chk) end
  LS.sub:SetText(table.concat(bits, "  ·  ") .. NS.C.grey .. "   (* = Goblin's haul, no lowest yet)|r")
  LS.items:SetData(l.items, "Nothing on this list yet. Type an item's name above, or shift-click it into the box.")
  local okN, whyN = NS.ahOpen, "open the auction house first"
  if okN and open == 0 then okN, whyN = false, "nothing left to buy" end
  LS.nextBtn:SetUsable(okN, whyN)
  local okC, whyC = NS.ahOpen, "open the auction house first"
  if okC and LS.Q then okC, whyC = false, "checking now" elseif okC and open == 0 then okC, whyC = false, "nothing left to buy" end
  LS.checkBtn:SetUsable(okC, whyC)
end
NS.on("LG_LISTS", function() UI.refresh() end)
-- what you have changes as you buy, loot and craft
NS.on("BAG_UPDATE_DELAYED", function() if UI.current == "shopping" or UI.current == "browse" then UI.refresh() end end)

-- ---------------------------------------------------------------- public API (2.17.0): added to LootGoblin.API.v1
-- LootGoblin.API.v1.IsFavorite(caller, item) -> true when the item (an id or a link) is one of your favorites
-- LootGoblin.API.v1.SetShoppingList(caller, name, items) -> true and the list's name, or false and why. items =
--   {{id = itemID (or a link), n = how many to buy}, ...}. Sending the same name again replaces that list (made by
--   you, it's kept and the new one is named "name (caller)"). What you buy afterwards counts down from those numbers.
-- LootGoblin.API.v1.OpenShoppingList(caller, name) -> true when Loot Goblin's window opened on that list
-- LootGoblin.API.v1.GetShoppingList(caller, name) -> a copy: {name, src, items = {{id, key, n, got, left}}}, or nil
local api = LootGoblin.API.v1
api.IsFavorite = function(_, item) return LS.isFav(item) end
api.SetShoppingList = function(caller, name, items)
  local ok, done, res = pcall(LS.fromAddon, type(caller) == "string" and caller or nil, type(name) == "string" and name or nil, items)
  if not ok then return false, tostring(done) end
  return done, res
end
api.OpenShoppingList = function(_, name)
  local l = type(name) == "string" and LS.find(name)
  if not l then return false end
  LS.pickList(l)
  if not (UI.open and NS.loaded) then return false end
  local ok = pcall(UI.open, "shopping")
  return ok and UI.frame ~= nil and UI.frame:IsShown() or false
end
api.GetShoppingList = function(_, name)
  local l = type(name) == "string" and LS.find(name)
  if not l then return nil end
  local out = {name = l.name, src = l.src, items = {}}
  for _, it in ipairs(l.items) do
    table.insert(out.items, {id = NS.baseId(it.key), key = it.key, n = it.n, got = LS.got(it), left = LS.left(it)})
  end
  return out
end
