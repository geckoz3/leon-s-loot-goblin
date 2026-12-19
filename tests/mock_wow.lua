-- The game world for Leon's Loot Goblin's tests: a few items, an auction house (the modern C_AuctionHouse), bags and
-- a mailbox. Loads after mock_frames.lua. Events fire straight away (__fire), like the game's own, as a call answers.
local Obj = getmetatable(CreateFrame("Frame"))
function Obj:CreateTexture() local t = setmetatable({kind = "Texture"}, Obj); rawset(t, "_p", self); return t end
__texfiles = {}
function Obj:SetTexture(f) if type(f) == "string" then __texfiles[f] = true end; rawset(self, "file", f) end
function Obj:SetShown(v) if v then self:Show() else self:Hide() end end
function Obj:IsEnabled() return rawget(self, "_en") ~= false end
function Obj:SetEnabled(v) rawset(self, "_en", v and true or false) end
function Obj:SetTextColor(r, g, b, a) rawset(self, "color", {r, g, b, a}) end
GameTooltip.HasScript = function() return true end
function Obj:HookScript(n, fn)
  local sc = rawget(self, "scripts") or {}; rawset(self, "scripts", sc)
  local prev = sc[n]
  sc[n] = function(...) if prev then prev(...) end; fn(...) end
end
function Obj:SetScale(v) rawset(self, "_scale", v) end
function Obj:GetScale() return rawget(self, "_scale") or 1 end
function Obj:SetAlpha(v) rawset(self, "_alpha", v) end
function Obj:GetAlpha() return rawget(self, "_alpha") or 1 end
function HideUIPanel(f) __hidUIPanel = f; f:Hide(); __fire("AUCTION_HOUSE_CLOSED") end
function Obj:GetItem() return "x", rawget(self, "_link") end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
function UnitName() return "Leon" end
function GetRealmName() return "Forever" end
function UnitFactionGroup() return "Alliance" end
function GetTime() return 1000 end
function IsShiftKeyDown() return __shift end
function IsControlKeyDown() return __ctrl end
-- (2.6.0) gear listings for an item search: {buyout, auctionID, yours}; (2.18.0) then the least next bid, the bid on
-- it now and its bidder's GUID. A buyout of false: an auction that only takes bids.
__gearRes = {{240000, 777}}
function UnitGUID(u) return u == "player" and "Player-1-0001" or nil end
function GetMoney() return __money or 100000000 end
__bids = {}
ReloadUI = function() __reloaded = true end
NUM_BAG_SLOTS = 4

-- timers wait until the test runs them (__runTimers); the window's 1-second tick would otherwise call itself forever
__timers = {}
C_Timer = {After = function(sec, fn) table.insert(__timers, fn) end}
function __runTimers(rounds)
  for _ = 1, rounds or 40 do
    if #__timers == 0 then return end
    local now = __timers; __timers = {}
    for _, fn in ipairs(now) do fn() end
  end
end

-- (2.4.0) hooksecurefunc runs the hook after the original; chat linking as the game does it
function hooksecurefunc(t, name, fn)
  if type(t) == "string" then t, name, fn = _G, t, name end
  local orig = t[name]
  t[name] = function(...) local r = orig(...); fn(...); return r end
end
__chatOpen = false
__chatLinks = {}
function ChatEdit_GetActiveWindow() return __chatOpen and {} or nil end
function ChatEdit_InsertLink(link) if __chatOpen then table.insert(__chatLinks, link); return true end return false end

-- events: every frame that registered it hears it
function __fire(e, ...)
  for _, f in ipairs(__frames) do
    if f.events and f.events[e] and f.scripts and f.scripts.OnEvent then f.scripts.OnEvent(f, e, ...) end
  end
end

Enum = {AuctionHouseFilter = {PoorQuality = 5, CommonQuality = 6, UncommonQuality = 7, RareQuality = 8, EpicQuality = 9},
  TooltipDataType = {Item = 0}, AuctionHouseSortOrder = {Price = 0}, ItemCommodityStatus = {Item = 1, Commodity = 2},
  AuctionStatus = {Active = 0, Sold = 1}}

-- ---------------------------------------------------------------- items: {name, quality, vendor price, commodity}
__items = {
  [2589] = {"Linen Cloth", 1, 13, true},
  [14047] = {"Runecloth", 1, 400, true},
  [12359] = {"Thorium Bar", 1, 600, true},
  [7910] = {"Star Ruby", 2, 1000, true},
  [9999] = {"Test Blade", 2, 5000, false, "INVTYPE_WEAPON"},
  [15000] = {"Bandit Cinch", 2, 900, false, "INVTYPE_WAIST"},  -- random suffix gear
  [4306] = {"Silk Cloth", 1, 150, true},  -- listed with a quantity of 1 at a stack's price (2.0.1)
  [914] = {"Large Ogre Chain Armor", 2, 2669, false, "INVTYPE_CHEST"},  -- disenchants into Soul Dust
  [19933] = {"Glowing Scorpid Blood", 1, 1180, true},  -- (2.13.1) the game says a vendor pays 11s 80c; the built-in data says 20s 80c
  [2447] = {"Peacebloom", 1, 1500, true},  -- (2.11.1) its Goblin value has sat under its vendor price for days
}
__suffix = {[1019] = " of the Monkey", [1020] = " of the Eagle", [1021] = " of the Bear"}
-- a link; sfx: the random suffix id (the 7th field after the item id)
function link(id, sfx)
  local it = __items[id]
  return it and string.format("|cff1eff00|Hitem:%d::::::%s::60:::::|h[%s%s]|h|r", id, sfx and tostring(sfx) or "", it[1], sfx and __suffix[sfx] or "")
end
__mklink = link
-- (2.13.1) items the game hasn't loaded yet: GetItemInfo answers nil until RequestLoadItemDataByID (which loads at
-- once unless __noLoad is set). Glowing Scorpid Blood starts unloaded, as most items are during a full scan.
__uncached = {[19933] = true}
function GetItemInfo(id)
  id = tonumber(id) or tonumber(tostring(id):match("item:(%d+)"))
  local it = __items[id]
  if not it or __uncached[id] then return nil end
  return it[1], link(id), it[2], 60, 1, "Trade Goods", "Cloth", it[4] and 20 or 1, "", 132903, it[3]
end
C_Item = {
  GetItemInfoInstant = function(x)
    local id
    for i, it in pairs(__items) do if it[1] == x then id = i end end
    id = id or tonumber(x) or tonumber(tostring(x):match("item:(%d+)"))
    local it = __items[id]
    return id, "Armor", "Misc", it and it[5] or ""
  end,
  GetItemIconByID = function() return 132903 end,
  -- (2.16.0) the game answers a load with GET_ITEM_INFO_RECEIVED(itemID, success) a moment later (success false: no
  -- such item); __loads counts the requests
  RequestLoadItemDataByID = function(id)
    __loads = (__loads or 0) + 1
    if __noLoad then return end
    __uncached[id] = nil
    C_Timer.After(0, function() __fire("GET_ITEM_INFO_RECEIVED", id, __items[id] ~= nil) end)
  end,
  -- (2.17.0) how many you have: the bags, and with includeBank the bank too (__bank = {[itemID] = count})
  GetItemCount = function(id, bank)
    local n = 0
    for _, b in pairs(__bags) do for _, s in pairs(b) do if s.itemID == id then n = n + (s.stackCount or 1) end end end
    if bank and __bank then n = n + (__bank[id] or 0) end
    return n
  end,
}
TooltipDataProcessor = {AddTooltipPostCall = function(kind, fn) __tipHook = fn end}

-- ---------------------------------------------------------------- the auction house
-- listings for a full scan: {itemID, count, buyout for the whole stack, owner}
__listings = {
  {14047, 20, 200000, "Sella"}, {14047, 20, 196000, "Brann"}, {14047, 20, 204000, "Kal"}, {14047, 10, 105000, "Mira"},
  {14047, 20, 60000, "Cheapo"},     -- 30s each: a deal against a 1g Goblin value
  {14047, 20, 150000, "Leon"},      -- yours: not the lowest other seller
  {12359, 20, 100000, "Sella"}, {12359, 20, 104000, "Brann"},
  {2589, 20, 100, "Dumper"},        -- 5c each, a vendor pays 13c: a vendor flip
  {2589, 20, 4000, "Sella"},
  {9999, 1, 250000, "Brann"},
  {15000, 1, 50000, "Kal", 1019}, {15000, 1, 52000, "Mira", 1019},   -- of the Monkey: about 5g
  {15000, 1, 12000, "Sella", 1020},                                  -- of the Eagle: 1g 20s
  {4306, 1, 2000, "Baler"}, {4306, 1, 2100, "Baler"}, {4306, 1, 2200, "Kal"},  -- Silk Cloth: stacks of 20 read as 1
  -- (2.11.1) Glowing Scorpid Blood as seen in game: four sellers, over a thousand listed at 16s 53c, all under the
  -- 20s 80c vendor price: not flips, the vendor price is wrong
  {19933, 290, 290 * 1653, "Sella"}, {19933, 290, 290 * 1653, "Brann"}, {19933, 283, 283 * 1654, "Kal"}, {19933, 220, 220 * 1653, "Mira"},
  {2447, 20, 20 * 1200, "Brann"},   -- Peacebloom at 12s, a vendor "pays" 15s, but it has sold at 12s for days
}
__posts, __cancels, __searches, __replicates = {}, {}, {}, 0
__browseFull = false
__owned = {
  {auctionID = 501, itemKey = {itemID = 14047}, quantity = 20, buyoutAmount = 9900, status = 0, timeLeftSeconds = 40000},
  {auctionID = 502, itemKey = {itemID = 12359}, quantity = 10, buyoutAmount = 4000, status = 0, timeLeftSeconds = 7200},
  {auctionID = 503, itemKey = {itemID = 7910}, quantity = 1, buyoutAmount = 50000, status = 1, timeLeftSeconds = 0},
}
C_AuctionHouse = {
  ReplicateItems = function() __replicates = __replicates + 1; __fire("REPLICATE_ITEM_LIST_UPDATE"); __fire("REPLICATE_ITEM_LIST_UPDATE") end,
  GetNumReplicateItems = function() return #__listings end,
  GetReplicateItemInfo = function(i)
    local l = __listings[i + 1]
    if not l then return nil end
    local it = __items[l[1]]
    return it[1], 132903, l[2], it[2], true, 60, 0, l[3], 1, l[3], 0, false, nil, l[4], l[4], 0, l[1], true
  end,
  GetReplicateItemLink = function(i) local l = __listings[i + 1]; return l and link(l[1], l[5]) end,
  SendBrowseQuery = function(q) __lastQuery = q; __browseFull = false; __fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end,
  -- (2.10.0) the game's search doesn't know random-suffix names: "... of the Monkey" finds nothing; "cinch" (or
  -- nothing) finds the Bandit Cinch in two suffixes
  GetItemKeyInfo = function(k) local it = __items[k.itemID]; return it and {itemName = it[1] .. (__suffix[k.itemSuffix or 0] or ""), quality = it[2]} end,
  GetBrowseResults = function()
    local q = ((__lastQuery and __lastQuery.searchString) or ""):lower()
    if q:find(" of ", 1, true) or q:find("^of ") then return {} end
    if (q == "" and __suffixTest) or q:find("cinch", 1, true) then
      return {{itemKey = {itemID = 15000, itemSuffix = 1019}, minPrice = 50000, totalQuantity = 1}, {itemKey = {itemID = 15000, itemSuffix = 1020}, minPrice = 61000, totalQuantity = 2}}
    end
    local r = {{itemKey = {itemID = 14047}, minPrice = 9000, totalQuantity = 110}, {itemKey = {itemID = 12359}, minPrice = 5000, totalQuantity = 40},
      {itemKey = {itemID = 4306}, minPrice = 100, totalQuantity = 60}}
    if __browseFull then table.insert(r, {itemKey = {itemID = 7910}, minPrice = 70000, totalQuantity = 3}); table.insert(r, {itemKey = {itemID = 9999}, minPrice = 240000, totalQuantity = 1}) end
    return r
  end,
  HasFullBrowseResults = function() return __browseFull end,
  RequestMoreBrowseResults = function() __browseFull = true; __fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED") end,
  IsThrottledMessageSystemReady = function() return true end,
  MakeItemKey = function(id) return {itemID = id, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0} end,
  GetItemKeyFromItem = function(loc) local s = __bags[loc.bag][loc.slot]; return {itemID = s.itemID, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0} end,
  SendSearchQuery = function(key)
    table.insert(__searches, key.itemID)
    if __items[key.itemID] and __items[key.itemID][4] then __fire("COMMODITY_SEARCH_RESULTS_UPDATED", key.itemID)
    else __fire("ITEM_SEARCH_RESULTS_UPDATED", key) end
  end,
  GetNumCommoditySearchResults = function(id) return id == 14047 and 3 or 0 end,
  GetCommoditySearchResultInfo = function(id, i)
    local rows = {{unitPrice = 9500, quantity = 20, numOwnerItems = 20}, {unitPrice = 9700, quantity = 40, numOwnerItems = 0}, {unitPrice = 9900, quantity = 10, numOwnerItems = 0}}
    return rows[i]
  end,
  GetNumItemSearchResults = function() return #__gearRes end,
  GetItemSearchResultInfo = function(key, i) local g = __gearRes[i]; return g and {buyoutAmount = g[1] or nil, quantity = 1, containsOwnerItem = g[3] or false, auctionID = g[2],
    minBid = g[4], bidAmount = g[5], bidder = g[6]} end,
  -- buying: the price the game quotes for a commodity, then the purchase
  StartCommoditiesPurchase = function(id, q) __startedBuy = {id, q}; local u = __commodityPrice or 3000; __fire("COMMODITY_PRICE_UPDATED", u, u * q) end,
  ConfirmCommoditiesPurchase = function(id, q) __bought = {id, q}; __fire("COMMODITY_PURCHASE_SUCCEEDED") end,
  CancelCommoditiesPurchase = function() __cancelledBuy = true end,
  -- (2.18.0) a bid under the buyout is a bid (BID_ADDED); at the buyout it buys the auction
  PlaceBid = function(aid, amount)
    __bid = {aid, amount}; table.insert(__bids, aid)
    for _, g in ipairs(__gearRes) do if g[2] == aid and g[4] and (not g[1] or amount < g[1]) then __fire("BID_ADDED", 1); return end end
    __fire("AUCTION_HOUSE_PURCHASE_COMPLETED", aid)
  end,
  IsSellItemValid = function(loc) return __bags[loc.bag] and __bags[loc.bag][loc.slot] ~= nil end,
  GetItemCommodityStatus = function(loc) local s = __bags[loc.bag][loc.slot]; return __items[s.itemID][4] and 2 or 1 end,
  CalculateCommodityDeposit = function(id, dur, qty) return 15 * qty * dur end,
  CalculateItemDeposit = function(loc, dur, qty) return 500 * dur end,
  PostCommodity = function(loc, dur, qty, unit) table.insert(__posts, {"commodity", __bags[loc.bag][loc.slot].itemID, dur, qty, unit}); __fire("AUCTION_HOUSE_AUCTION_CREATED", 900) end,
  PostItem = function(loc, dur, qty, bid, buyout) table.insert(__posts, {"item", __bags[loc.bag][loc.slot].itemID, dur, qty, buyout or "none", bid}); __fire("AUCTION_HOUSE_AUCTION_CREATED", 901) end,
  QueryOwnedAuctions = function() __fire("OWNED_AUCTIONS_UPDATED") end,
  GetOwnedAuctions = function() return __owned end,
  CanCancelAuction = function(id) return id ~= 503 end,
  CancelAuction = function(id) table.insert(__cancels, id); __fire("AUCTION_CANCELED", id) end,
}
AuctionHouseFrame = CreateFrame("Frame", "AuctionHouseFrame")
AuctionHouseFrameDisplayMode = {Buy = 1}
AuctionHouseFrame.SearchBar = {SetSearchText = function(_, t) __searchText = t end, StartSearch = function() __searchStarted = true end}
function AuctionHouseFrame:SetDisplayMode(m) __displayMode = m end

-- ---------------------------------------------------------------- bags
ItemLocation = {CreateFromBagAndSlot = function(_, bag, slot) return {bag = bag, slot = slot} end}
__bags = {[0] = {
  [1] = {itemID = 14047, stackCount = 20, quality = 1, hyperlink = link(14047)},
  [2] = {itemID = 14047, stackCount = 7, quality = 1, hyperlink = link(14047)},
  [3] = {itemID = 9999, stackCount = 1, quality = 2, hyperlink = link(9999)},
  [4] = {itemID = 6948, stackCount = 1, quality = 1, isBound = true},  -- Hearthstone: bound, never listed
}, [1] = {
  [1] = {itemID = 15000, stackCount = 1, quality = 2, hyperlink = link(15000, 1019)},
}}
C_Container = {
  GetContainerNumSlots = function(bag) return __bags[bag] and 4 or 0 end,
  GetContainerItemInfo = function(bag, slot) local s = __bags[bag] and __bags[bag][slot]; return s end,
  -- (2.5.0) a right-click on a bag item
  UseContainerItem = function(bag, slot) __used = {bag, slot} end,
  -- (2.21.0) free bag slots (all in the backpack)
  GetContainerNumFreeSlots = function(bag) if bag == 0 then return __free or 10 end return 0 end,
}

-- ---------------------------------------------------------------- mail
AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
ERR_AUCTION_SOLD_S = "A buyer has been found for your auction of %s."
AUCTION_REMOVED_MAIL_SUBJECT = "Auction cancelled: %s"
AUCTION_SOLD_MAIL_SUBJECT = "Auction successful: %s"
AUCTION_OUTBID_MAIL_SUBJECT = "Outbid on %s"
AUCTION_WON_MAIL_SUBJECT = "Auction won: %s"
__mail = {
  {"Auction House", "Auction successful: Runecloth", 1, 29.5, {"seller", "Runecloth", "Buyerguy", 200000, 200000, 600, 10000, 0, 0, 0, 20}},
  {"Auction House", "Auction won: Thorium Bar", 0, 29.9, {"buyer", "Thorium Bar", "Sella", 50000, 50000, 0, 0, 0, 0, 0, 10}},
  {"Auction House", "Auction expired: Star Ruby", 0, 28.0, nil},
  {"Gran", "Cookies", 0, 3, nil},
}
function GetInboxNumItems() return #__mail end
-- (2.21.0) a mail's 6th field: how many items are attached; 7th: cash on delivery
function GetInboxHeaderInfo(i) local m = __mail[i]; if not m then return nil end; return nil, nil, m[1], m[2], m[3], m[7] or 0, m[4], (m[6] or 0) > 0 and m[6] or nil end
function GetInboxInvoiceInfo(i) local m = __mail[i]; if m and m[5] then return unpack(m[5]) end return nil end
-- (2.21.0) taking mail: the gold, or one item; an auction house mail with nothing left goes away. __takes counts actions.
ATTACHMENTS_MAX_RECEIVE = 16
InboxFrame = CreateFrame("Frame", "InboxFrame")
__gotMoney, __gotItems, __takes = 0, 0, 0
local function emptied(i) local m = __mail[i]; if m[1] == "Auction House" and (m[3] or 0) == 0 and (m[6] or 0) == 0 then table.remove(__mail, i) end end
function GetInboxItem(i, a) local m = __mail[i]; if m and a <= (m[6] or 0) then return "Thing", 1, 1, 1 end return nil end
function TakeInboxMoney(i) local m = __mail[i]; __takes = __takes + 1; __gotMoney = __gotMoney + m[3]; m[3] = 0; emptied(i); __fire("MAIL_INBOX_UPDATE") end
function TakeInboxItem(i, a) local m = __mail[i]; __takes = __takes + 1; __gotItems = __gotItems + 1; m[6] = m[6] - 1; emptied(i); __fire("MAIL_INBOX_UPDATE") end
