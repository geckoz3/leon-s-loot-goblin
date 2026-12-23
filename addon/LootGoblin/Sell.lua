-- Leon's Loot Goblin: selling. The Sell page lists what in your bags can go to the auction house, with its Goblin's haul
-- and the price it would post at; picking one checks its live listings first. Post posts it (one click, one post: the
-- game only lets a click post) and picks the next item, so a run of clicks empties your bags at the right prices.
-- My auctions lists your auctions, marks the ones someone has undercut, and cancels them one click at a time.
--
-- The posting price (SL.suggest): one step under the lowest other seller (Settings > Undercut), but never under the
-- floor: the higher of Floor% of Goblin's haul (what it really sells for) and what a vendor pays plus the 5% cut. When the
-- lowest is under the floor, the post waits at your floor instead of racing it down. With no listings it posts at Sell
-- at; with no value and no listings there's no price, and you type one.
local _, NS = ...
NS = NS or {}
local SL = {}
NS.sell = SL
local function AH(fn) return NS.api("AuctionHouse", fn) end
local function C_(fn) return NS.api("Container", fn) end

-- ---------------------------------------------------------------- money in a text box
-- "12g 34s 5c", "12g", "3.5" (gold), "250s" -> copper; nil when it can't be read
function NS.parseMoney(s)
  s = tostring(s or ""):lower():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  local total, any = 0, false
  for n, u in s:gmatch("(%d+%.?%d*)%s*([gsc])") do
    n = tonumber(n)
    total = total + n * (u == "g" and 10000 or u == "s" and 100 or 1); any = true
  end
  if not any then
    local g = tonumber((s:gsub("%s", "")))
    if not g then return nil end
    total = g * 10000
  end
  total = math.floor(total + 0.5)
  return total > 0 and total or nil
end

-- ---------------------------------------------------------------- the price
function SL.round(p)
  if not p then return nil end
  p = math.floor(p)
  if NS.cfg().roundSilver then p = math.max(100, math.floor(p / 100) * 100) end
  return math.max(1, p)
end
-- returns price each, why (a short reason for the page), and the parts {low, value, vendor, floor}
function SL.suggest(id, live)
  local cfg = NS.cfg()
  local v = NS.P.value(id)
  local it = NS.P.item(id)
  -- live: the lowest other seller now (false: nobody else is selling); nil: use the last scan
  local low
  if live == false then low = nil elseif live then low = live else low = it and it.lo end
  -- (2.0.1) a Goblin's haul over 3 times what it's selling for now is wrong (a bad scan) or stale: it neither sets the
  -- floor nor holds the price; the market leads
  local doubt = v and low and v > low * 3
  if doubt then v = nil end
  -- (2.16.0) the game's vendor price (saved), the built-in data's only when the game hasn't told us yet
  local vendor, vfrom = NS.vendor(id)
  vendor = vendor or 0
  local floor = math.max(v and math.floor(v * cfg.floorPct / 100) or 0, math.ceil(vendor / (1 - NS.P.CUT)))
  local parts = {low = low, value = v or NS.P.value(id), vendor = vendor, floor = floor, vendorFrom = vfrom}
  local p, why
  if low then
    local u = cfg.undercut
    if u == "match" then p = low
    elseif u == "pct1" then p = low * 0.99
    elseif u == "pct5" then p = low * 0.95
    elseif u == "silver" then p = low - 100
    else p = low - 1 end
    why = doubt and "under the lowest (Goblin's haul is far above the market, so it's ignored)" or "under the lowest"
    if p < floor then
      -- (2.0.2) at your floor, not up at Goblin's haul: as close to the market as your floor allows
      p, why = floor, "the lowest is under your floor: at your floor"
    end
  elseif v then p, why = v, "nobody else is selling: at value"
  elseif vendor > 0 then return nil, "no price yet: a vendor pays " .. NS.money(vendor, true), parts
  else return nil, "no price yet: scan, or type one", parts end
  if vendor > 0 and v and NS.P.net(v) < vendor then why = why .. " (a vendor pays more)" end
  return SL.round(p), why, parts
end

-- ---------------------------------------------------------------- bags
local COMMODITY = (Enum and Enum.ItemCommodityStatus and Enum.ItemCommodityStatus.Commodity) or 2
function SL.loc(bag, slot)
  local IL = rawget(_G, "ItemLocation")
  if not (IL and IL.CreateFromBagAndSlot) then return nil end
  local ok, l = pcall(IL.CreateFromBagAndSlot, IL, bag, slot)
  return ok and l or nil
end
-- what can be sold: one row per item id (counts added up), most valuable first
function SL.bagItems()
  local by, out = {}, {}
  local numSlots, info = C_("GetContainerNumSlots"), C_("GetContainerItemInfo")
  local valid = AH("IsSellItemValid")
  for bag = 0, (NUM_BAG_SLOTS or 4) + 1 do
    for slot = 1, NS.V(numSlots, bag) or 0 do
      local i = NS.V(info, bag, slot)
      if type(i) == "table" and i.itemID and not i.isBound and not i.hasNoValue then
        local ok = true
        if NS.ahOpen and valid then
          local loc = SL.loc(bag, slot)
          ok = (loc and NS.V(valid, loc, false)) and true or false
        end
        if ok then
          local key = NS.keyOf(i.hyperlink) or i.itemID
          local r = by[key]
          if not r then
            r = {id = i.itemID, key = key, count = 0, bag = bag, slot = slot, link = i.hyperlink, q = i.quality}
            by[key] = r; table.insert(out, r)
            if type(key) == "string" then local it = NS.P.item(key, true); it.link = it.link or i.hyperlink end
          end
          r.count = r.count + (i.stackCount or 1)
        end
      end
    end
  end
  for _, r in ipairs(out) do r.v = NS.P.value(r.key); r.price = SL.suggest(r.key, r.live) end
  table.sort(out, function(a, b) return (a.v or a.price or 0) * a.count > (b.v or b.price or 0) * b.count end)
  return out
end
function SL.isCommodity(loc)
  local f = AH("GetItemCommodityStatus")
  return f and NS.V(f, loc) == COMMODITY
end
-- the deposit for posting qty of row for the chosen duration, or nil
function SL.deposit(row, qty)
  local dur, loc = NS.cfg().duration, SL.loc(row.bag, row.slot)
  if not loc then return nil end
  if SL.isCommodity(loc) then return NS.V(AH("CalculateCommodityDeposit"), row.id, dur, qty) end
  return NS.V(AH("CalculateItemDeposit"), loc, dur, qty)
end
-- post qty of row at unit each. Call from a click: the game only posts on one.
-- bid: (2.18.0) a starting bid each, gear only: under the buyout, or alone (no unit) for an auction that only takes bids
function SL.post(row, qty, unit, bid)
  if not NS.ahOpen then return false, "open the auction house first" end
  if bid and not unit and row and qty and qty > 0 then
  elseif not (row and qty and qty > 0 and unit and unit > 0) then return false, "pick an item, a price and how many" end
  local loc = SL.loc(row.bag, row.slot)
  local valid = AH("IsSellItemValid")
  if not loc or (valid and not NS.V(valid, loc, false)) then return false, "that item isn't in your bags any more, or the auction house won't take it" end
  local commodity = SL.isCommodity(loc)
  if bid and commodity then return false, "stackable goods are sold by quantity: no starting bid" end
  if bid and unit and bid >= unit then return false, "the starting bid must be under the price (the buyout)" end
  local dur = NS.cfg().duration
  NS.ledger.pending = {id = row.id, name = (NS.item(row.id)), q = qty, unit = unit or bid, deposit = SL.deposit(row, qty), bid = bid, bidOnly = not unit or nil}
  local ok, err
  if commodity then ok, err = pcall(AH("PostCommodity"), loc, dur, qty, unit)
  else ok, err = pcall(AH("PostItem"), loc, dur, qty, bid, unit) end
  if not ok then NS.ledger.pending = nil; return false, "the game refused the post: " .. tostring(err) end
  -- (2.19.0) posted again: it's no longer waiting on My auctions to be reposted
  if SL.dropRepost then SL.dropRepost(row.key) end
  return true
end

-- ---------------------------------------------------------------- your auctions
SL.owned = {}
-- (2.19.0) undercut watch: each of your auctions' item looked up live (SL.live[key] = {u = lowest other now, or
-- false for nobody else, at}), so Undercut is what's up now rather than at your last scan. Watched by itself when My
-- auctions opens at the auction house, and by Check now.
SL.live = {}
function SL.lowOf(key, id)
  local l = SL.live[key]
  if l then return l.u or nil, true end
  local it = NS.P.item(key) or NS.P.item(id)
  return it and it.lo, false
end
function SL.queryOwned()
  if not (NS.ahOpen and AH("QueryOwnedAuctions")) then return false end
  NS.V(AH("QueryOwnedAuctions"), {})
  return true
end
local SOLD = (Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold) or 1
function SL.readOwned()
  local list = NS.V(AH("GetOwnedAuctions")) or {}
  local out = {}
  for _, a in ipairs(list) do
    local id = a.itemKey and a.itemKey.itemID
    if id then
      local q = a.quantity or 1
      local unit = a.buyoutAmount
      local key = NS.keyOf(a.itemLink) or NS.keyOf(a.itemKey) or id
      local low, live = SL.lowOf(key, id)
      local r = {auctionID = a.auctionID, id = id, key = key, itemKey = a.itemKey, q = q, u = unit, low = low, live = live, left = a.timeLeftSeconds, sold = a.status == SOLD}
      r.undercut = (not r.sold) and unit and low and low < unit or false
      -- (2.19.0) what Sell would post it at now (from the live lowest when there is one)
      if not r.sold then r.at = SL.suggest(key, live and (SL.live[key].u or false) or nil) end
      table.insert(out, r)
    end
  end
  table.sort(out, function(a, b)
    if a.undercut ~= b.undercut then return a.undercut end
    if a.sold ~= b.sold then return b.sold end
    return (a.u or 0) * a.q > (b.u or 0) * b.q
  end)
  SL.owned = out
  return out
end
NS.on("OWNED_AUCTIONS_UPDATED", function() SL.readOwned(); NS.emit("LG_OWNED") end)
NS.on("AUCTION_HOUSE_AUCTION_CREATED", function() NS.later(0.5, SL.queryOwned) end)
function SL.cancel(r)
  if not (r and r.auctionID) then return false, "nothing to cancel" end
  if not NS.ahOpen then return false, "open the auction house first" end
  local can = AH("CanCancelAuction")
  if can and not NS.V(can, r.auctionID) then return false, "the game won't cancel that one (sold, or bid on)" end
  NS.ledger.pendingCancel = {id = r.id, name = (NS.item(r.id)), q = r.q}
  SL.pendingRepost = {key = r.key, id = r.id, q = r.q, old = r.u, auctionID = r.auctionID}
  local ok, err = pcall(AH("CancelAuction"), r.auctionID)
  if not ok then NS.ledger.pendingCancel, SL.pendingRepost = nil, nil; return false, tostring(err) end
  return true
end
-- (2.19.0) the game confirms the cancel: the auction waits to be reposted, and goes from the list
NS.on("AUCTION_CANCELED", function(auctionID)
  local p = SL.pendingRepost
  if not p or (auctionID and p.auctionID and auctionID ~= p.auctionID) then return end
  SL.pendingRepost = nil
  p.at = NS.now()
  SL.dropRepost(p.key)
  table.insert(SL.reposts(), p)
  for i = #SL.owned, 1, -1 do if SL.owned[i].auctionID == p.auctionID then table.remove(SL.owned, i) end end
  NS.emit("LG_OWNED")
  NS.later(0.5, SL.queryOwned)
end)
function SL.nextUndercut()
  for _, r in ipairs(SL.owned) do if r.undercut then return r end end
  return nil
end
-- (2.19.0) watch: one live look per item you have up, one after another (each waits for its answer, or 6 seconds)
function SL.watch(quiet)
  if not NS.ahOpen then return false, "open the auction house first" end
  if SL.W then return false, "already checking" end
  if NS.scan.busy then return false, "wait for the scan to finish" end
  if NS.lists and NS.lists.Q then return false, "wait for the price check to finish" end
  local keys, seen = {}, {}
  for _, r in ipairs(SL.owned) do
    if not r.sold and not seen[r.key] then seen[r.key] = true; table.insert(keys, {key = r.key, itemKey = r.itemKey or r.id}) end
  end
  if #keys == 0 then return false, "no auctions up to check" end
  SL.W = {keys = keys, i = 0, quiet = quiet}
  SL.watchStep()
  return true
end
function SL.watchStep()
  local w = SL.W
  if not w then return end
  w.i = w.i + 1
  local k = w.keys[w.i]
  if not k or not NS.ahOpen then
    SL.W, SL.watchedAt = nil, NS.now()
    SL.readOwned()
    local n, up = 0, 0
    for _, r in ipairs(SL.owned) do if not r.sold then up = up + 1; if r.undercut then n = n + 1 end end end
    if n > 0 then NS.say(string.format("undercut watch: %d of your %d auctions %s undercut. My auctions: Cancel, then Repost.", n, up, n == 1 and "is" or "are"))
    elseif not w.quiet then NS.say(string.format("undercut watch: none of your %d auctions is undercut.", up)) end
    NS.emit("LG_OWNED")
    return
  end
  local token = {}
  w.token = token
  local function on(res)
    if SL.W ~= w or w.token ~= token then return end
    w.token = nil
    if res then SL.live[k.key] = {u = res.lowest or false, at = NS.now()} end
    NS.later(0.3, SL.watchStep)
  end
  if NS.scan.search(type(k.itemKey) == "table" and k.itemKey or NS.baseId(k.key), on) then NS.later(6, function() on(nil) end) else NS.later(0, function() on(nil) end) end
  NS.emit("LG_OWNED")
end
function SL.watching() local w = SL.W; return w and string.format("checking %d of %d", math.min(w.i, #w.keys), #w.keys) or nil end
NS.on("AUCTION_HOUSE_CLOSED", function() SL.W, SL.live = nil, {} end)
-- (2.19.0) reposting: an auction cancelled here waits on My auctions (saved, for 2 days) until it's posted again.
-- The game sends a cancelled auction's items back (by mail, as on retail, or to the bags); Repost posts what's in
-- your bags, as many as the auction had, at the price Sell would use now. Cancel and Repost are one click each.
SL.REPOST_KEEP = 2 * 86400
function SL.reposts()
  local R = NS.realm()
  R.reposts = R.reposts or {}
  local now = NS.now()
  for i = #R.reposts, 1, -1 do if now - (R.reposts[i].at or 0) > SL.REPOST_KEEP then table.remove(R.reposts, i) end end
  return R.reposts
end
function SL.dropRepost(key)
  local list = SL.reposts()
  for i = #list, 1, -1 do if list[i].key == key then table.remove(list, i) end end
end
-- the bag row it would post from, or nil
function SL.bagRow(key)
  for _, b in ipairs(SL.bagItems()) do if b.key == key then return b end end
  return nil
end
-- post a cancelled auction again. Call from a click.
function SL.repost(e)
  if not e then return false, "nothing to repost" end
  if not NS.ahOpen then return false, "open the auction house first" end
  local b = SL.bagRow(e.key)
  if not b then return false, NS.ui.nameOf(e.key) .. " isn't in your bags yet: it comes back by mail. Pick it up at a mailbox, then Repost." end
  local l = SL.live[e.key]
  local price = SL.suggest(e.key, l and (l.u or false) or nil)
  if not price then return false, "no price for " .. NS.ui.nameOf(e.key) .. " yet: post it from Sell" end
  return SL.post(b, math.min(e.q or 1, b.count), price)
end
function SL.nextRepost()
  for _, e in ipairs(SL.reposts()) do if SL.bagRow(e.key) then return e end end
  return nil
end

-- ---------------------------------------------------------------- Sell page
local UI = NS.ui
local function time(sec)
  if not sec then return "" end
  if sec >= 3600 then return math.floor(sec / 3600) .. " h" end
  return math.max(1, math.floor(sec / 60)) .. " min"
end
UI.addPage("sell", "Sell", function(pf, K)
  local C = K.C
  local W, H = UI.BW, UI.BH
  local LW = math.floor(W * 0.56)
  SL.list = K.list(pf, LW, H, {
    {"", 26, function(r) return r.id end, icon = true},
    {"In your bags", LW - 242, function(r) return UI.nameOf(r.key) end},
    {"Qty", 40, function(r) return tostring(r.count) end, right = true},
    {"Posts at", 84, function(r) return r.price and NS.money(r.price) or (NS.C.grey .. "-|r") end, right = true},
    {"Goblin's haul", 90, function(r) return NS.money(r.v) end, right = true},
  }, 22, function(r) SL.select(r) end)
  SL.list:SetPoint("TOPLEFT")
  local P = UI.section(pf, K, LW + 10, 0, W - LW - 10, H, "Post")
  local PW = W - LW - 10
  SL.icon = K.icon(P, 36); SL.icon:SetPoint("TOPLEFT", 14, -40)
  SL.name = K.text(P, 13, C.text, K.BOLD); SL.name:SetPoint("TOPLEFT", 60, -42); SL.name:SetWidth(PW - 74)
  SL.have = K.text(P, 11, C.mute); SL.have:SetPoint("TOPLEFT", 60, -60)
  SL.lines = {}
  local L = {{"value", "Goblin's haul"}, {"low", "Lowest other seller"}, {"vendor", "A vendor pays"}, {"floor", "Your floor"}}
  for i, x in ipairs(L) do
    local l = K.text(P, 12, C.mute); l:SetPoint("TOPLEFT", 14, -92 - (i - 1) * 20); l:SetText(x[2])
    local v = K.text(P, 12, C.text); v:SetPoint("TOPRIGHT", -14, -92 - (i - 1) * 20); v:SetJustifyH("RIGHT"); v:SetWidth(PW - 150)
    SL.lines[x[1]] = v
  end
  SL.why = K.text(P, 11, C.line); SL.why:SetPoint("TOPLEFT", 14, -176); SL.why:SetWidth(PW - 28); SL.why:SetWordWrap(true)
  local function box(label, y, w, x)
    x = x or 14
    local l = K.label(P, label); l:SetPoint("TOPLEFT", x, y)
    local holder = CreateFrame("Frame", nil, P); holder:SetSize(w, 26); holder:SetPoint("TOPLEFT", x, y - 14)
    K.dress(holder, C.deep, 1, C.edge, 8)
    local e = CreateFrame("EditBox", nil, holder)
    e:SetPoint("TOPLEFT", 8, -2); e:SetPoint("BOTTOMRIGHT", -8, 2)
    e:SetFont(K.FONT, 13, ""); e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e.label, e.holder = l, holder
    return e
  end
  -- (2.18.0) Price each is the buyout; Starting bid beside it (gear only) lets buyers bid from there up
  local half = math.floor((PW - 28 - 10) / 2)
  SL.priceBox = box("Price each", -214, half)
  SL.bidBox = box("Starting bid", -214, half, 14 + half + 10)
  SL.bidBox:SetScript("OnTextChanged", function(_, user) if user then SL.dep() end end)
  SL.bidNote = K.text(P, 10, C.mute); SL.bidNote:SetPoint("TOPLEFT", 14 + half + 10, -244); SL.bidNote:SetWidth(half)
  SL.bidNote:SetText("stackable goods: no bids")
  SL.qtyBox = box("How many", -264, 90)
  SL.priceBox:SetScript("OnTextChanged", function(_, user) if user then SL.dep() end end)
  SL.qtyBox:SetScript("OnTextChanged", function(_, user) if user then SL.dep() end end)
  -- (2.1.0) Max: everything of it in your bags
  SL.maxBtn = K.button(P, "Max", 50, 26)
  SL.maxBtn:SetPoint("TOPLEFT", 110, -278)
  SL.maxBtn.tip = "Post every one you have."
  SL.maxBtn:SetScript("OnClick", function() if SL.sel then SL.qtyBox:SetText(tostring(SL.sel.count)); SL.dep() end end)
  SL.durSeg = K.seg(P, {{1, "12 h"}, {2, "24 h"}, {3, "48 h"}}, function() return NS.cfg().duration end, function(v) NS.cfg().duration = v; SL.dep() end, 50)
  SL.durSeg:SetPoint("TOPLEFT", 168, -278)
  SL.depText = K.text(P, 11, C.mute); SL.depText:SetPoint("TOPLEFT", 14, -314); SL.depText:SetWidth(PW - 28)
  SL.postBtn = K.button(P, "Post", PW - 28, 34, true)
  SL.postBtn:SetPoint("TOPLEFT", 14, -338)
  SL.postBtn.tip = "Posts this item, then picks the next one. One click, one post."
  SL.postBtn:SetScript("OnClick", function()
    local r = SL.sel
    local bid = SL.bidBox:IsShown() and NS.parseMoney(SL.bidBox:GetText()) or nil
    local ok, why = SL.post(r, tonumber(SL.qtyBox:GetText() or ""), NS.parseMoney(SL.priceBox:GetText()), bid)
    if not ok then NS.say(why); return end
  end)
  local hint = K.text(P, 10, C.mute); hint:SetPoint("TOPLEFT", 14, -380); hint:SetWidth(PW - 28); hint:SetWordWrap(true)
  hint:SetText("Prices: type 12g 34s, 250s or 3.5 (gold). Starting bid is optional: empty, buyout only; with no price, bids only. Undercut, floor and duration live in Settings.")
end, function() SL.refresh() end, "deals")
function SL.refresh()
  if not SL.list then return end
  local rows = SL.bagItems()
  SL.rows = rows
  SL.list:SetData(rows, NS.ahOpen and "Nothing in your bags can go to the auction house." or "Nothing to sell in your bags (open the auction house to post).")
  -- keep the same item picked (with its live check); when it's gone (all posted), pick the first
  local keep
  for _, r in ipairs(rows) do if SL.sel and r.key == SL.sel.key then keep = r end end
  if keep then
    keep.live, keep.checking = SL.sel.live, SL.sel.checking
    SL.sel = keep
    SL.list.selected = keep
    SL.list:Draw()
    SL.show()
  else
    SL.select(rows[1])
  end
  SL.postBtn:SetUsable(NS.ahOpen and SL.sel ~= nil, NS.ahOpen and "pick an item" or "open the auction house first")
end
function SL.select(r, quiet)
  SL.sel = r
  SL.list.selected = r
  SL.list:Draw()
  if r then
    r.live, r.checking = nil, nil
    if NS.ahOpen then
      local loc = SL.loc(r.bag, r.slot)
      local key = loc and NS.V(AH("GetItemKeyFromItem"), loc) or r.id
      r.checking = true
      if not NS.scan.search(key, function(res) r.live = res.lowest or false; r.checking = nil; if SL.sel == r then SL.show(true) end end) then r.checking = nil end
    end
  end
  SL.show(true)
end
function SL.show(reprice)
  local r = SL.sel
  if not r then
    SL.name:SetText("Pick an item on the left"); SL.have:SetText(""); SL.icon:SetTexture(nil)
    for _, v in pairs(SL.lines) do v:SetText("") end
    SL.why:SetText(""); SL.depText:SetText("")
    return
  end
  local name, _, q, _, icon = NS.item(r.id)
  SL.icon:SetTexture(icon)
  SL.name:SetText(UI.nameOf(r.key))
  SL.have:SetText(r.count .. " in your bags")
  local live = r.live or nil
  local price, why, parts = SL.suggest(r.key, r.live)
  r.price = price
  -- (2.13.0) Goblin's haul, and what it rests on: sales seen, or days of scans
  local inf = NS.P.info(r.key)
  local days = inf.days or 0
  local from = inf.fromSales and (inf.sales .. " sales") or (days > 0 and (days .. (days == 1 and " day" or " days"))) or nil
  SL.lines.value:SetText(NS.money(parts.value) .. (from and (NS.C.grey .. "  " .. from .. "|r") or "") .. NS.P.note(inf))
  local it = NS.P.item(r.key)
  local lowTxt = r.checking and "checking..." or (live and (NS.money(live) .. "  " .. NS.C.grey .. "live|r"))
    or (r.live == false and "nobody else") or (parts.low and (NS.money(parts.low) .. "  " .. NS.C.grey .. NS.ago(it and it.seen) .. "|r")) or "not seen"
  SL.lines.low:SetText(lowTxt)
  SL.lines.vendor:SetText(NS.money(parts.vendor) .. NS.vendorNote(parts.vendorFrom))
  SL.lines.floor:SetText(NS.money(parts.floor))
  SL.why:SetText(why or "")
  if reprice then
    SL.priceBox:SetText(price and NS.money(price, true) or "")
    SL.qtyBox:SetText(tostring(r.count))
    SL.bidBox:SetText("")
  end
  -- (2.18.0) a starting bid is for gear: stackable goods say so in its place
  local loc = SL.loc(r.bag, r.slot)
  local gear = not (loc and SL.isCommodity(loc))
  SL.bidBox:SetShown(gear); SL.bidBox.holder:SetShown(gear); SL.bidBox.label:SetShown(gear); SL.bidNote:SetShown(not gear)
  SL.durSeg:Sync()
  SL.dep()
end
-- (2.5.0) right-click an item in your bags at the auction house: it opens on Sell, with its price checked now.
-- The game routes that right-click through C_Container.UseContainerItem (the hidden game window may also take it with
-- AuctionHouseFrame:SetPostItem); we hook both after the game's code. Items that can't be sold (bound, a Hearthstone
-- being used) are left alone.
function SL.fromBag(bag, slot)
  if not (NS.ahOpen and UI.frame and UI.frame:IsShown()) then return false end
  if type(bag) ~= "number" or type(slot) ~= "number" then return false end
  local now = (GetTime and GetTime()) or NS.now()
  if SL.lastBag == bag and SL.lastSlot == slot and SL.bagAt and now - SL.bagAt < 0.3 then return false end
  SL.lastBag, SL.lastSlot, SL.bagAt = bag, slot, now
  local i = NS.V(C_("GetContainerItemInfo"), bag, slot)
  if type(i) ~= "table" or not i.itemID then return false end
  local key = NS.keyOf(i.hyperlink) or i.itemID
  if UI.current ~= "sell" then UI.show("sell") else SL.refresh() end
  for _, r in ipairs(SL.rows or {}) do
    if r.key == key then
      if SL.sel ~= r then SL.select(r) end
      if SL.list.ScrollTo then SL.list:ScrollTo(r) end
      return true
    end
  end
  return false
end
function SL.hookBags()
  if SL.bagHooks or not hooksecurefunc then return end
  SL.bagHooks = {}
  local CC = rawget(_G, "C_Container")
  if type(CC) == "table" and type(CC.UseContainerItem) == "function" then
    pcall(hooksecurefunc, CC, "UseContainerItem", function(bag, slot) SL.fromBag(bag, slot) end)
    table.insert(SL.bagHooks, "C_Container.UseContainerItem")
  elseif type(rawget(_G, "UseContainerItem")) == "function" then
    pcall(hooksecurefunc, "UseContainerItem", function(bag, slot) SL.fromBag(bag, slot) end)
    table.insert(SL.bagHooks, "UseContainerItem")
  end
end
-- the game's window gets its post-item hook once it exists (it loads with the auction house)
function SL.hookPostItem()
  local ah = rawget(_G, "AuctionHouseFrame")
  if SL.postHooked or not (hooksecurefunc and ah and type(ah.SetPostItem) == "function") then return end
  SL.postHooked = true
  pcall(hooksecurefunc, ah, "SetPostItem", function(_, loc)
    if loc and loc.GetBagAndSlot then local ok, bag, slot = pcall(loc.GetBagAndSlot, loc); if ok then SL.fromBag(bag, slot) end end
  end)
  table.insert(SL.bagHooks or {}, "AuctionHouseFrame:SetPostItem")
end
NS.on("PLAYER_LOGIN", function() SL.hookBags() end)
NS.on("AUCTION_HOUSE_SHOW", function() SL.hookBags(); SL.hookPostItem() end)
function SL.dep()
  local r = SL.sel
  if not (r and SL.depText) then return end
  local qty = tonumber(SL.qtyBox:GetText() or "") or 0
  local unit = NS.parseMoney(SL.priceBox:GetText())
  local d = NS.ahOpen and qty > 0 and SL.deposit(r, qty)
  local parts = {}
  if unit and qty > 0 then table.insert(parts, "Total " .. NS.money(unit * qty) .. ", you get " .. NS.money(math.floor(unit * qty * (1 - NS.P.CUT))) .. " after the cut") end
  -- (2.18.0) a starting bid: bids open there
  local bid = SL.bidBox and SL.bidBox:IsShown() and NS.parseMoney(SL.bidBox:GetText())
  if bid then table.insert(parts, (unit and bid >= unit) and (NS.C.red .. "the starting bid must be under the price|r") or ("bids from " .. NS.money(bid) .. (unit and "" or ", no buyout"))) end
  if d then table.insert(parts, "deposit " .. NS.money(d)) end
  SL.depText:SetText(table.concat(parts, "; "))
end
for _, e in ipairs({"BAG_UPDATE_DELAYED", "AUCTION_HOUSE_SHOW"}) do
  NS.on(e, function() if UI.current == "sell" then UI.refresh() end end)
end

-- ---------------------------------------------------------------- My auctions page
-- (2.19.0) the rows: auctions waiting to be reposted first, then your auctions (undercut first)
function SL.ownRows()
  local out = {}
  for _, e in ipairs(SL.reposts()) do
    local inBags = SL.bagRow(e.key) ~= nil
    local l = SL.live[e.key]
    local low = l and (l.u or nil) or (NS.P.item(e.key) and NS.P.item(e.key).lo)
    table.insert(out, {repost = e, key = e.key, id = e.id, q = e.q, u = e.old, low = low, live = l ~= nil, inBags = inBags,
      at = SL.suggest(e.key, l and (l.u or false) or nil)})
  end
  for _, r in ipairs(SL.owned) do table.insert(out, r) end
  return out
end
UI.addPage("auctions", "My auctions", function(pf, K)
  local W, H = UI.BW, UI.BH
  -- (2.22.1) the note sits under the buttons, so they don't cover it
  local top = UI.section(pf, K, 0, 0, W, 84, "My auctions")
  local note = K.text(top, 11, K.C.mute); note:SetPoint("TOPLEFT", 14, -46); note:SetWidth(W - 28); note:SetWordWrap(true)
  note:SetText("Undercut: another seller asks less than you, checked live when this page opens. Cancel takes one back, Repost puts it up again at the price Sell would use: one click each.")
  SL.repostNext = K.button(top, "Repost next", 116, 26, true)
  SL.repostNext:SetPoint("TOPRIGHT", -14, -12)
  SL.repostNext.tip = "Posts the next cancelled auction that's back in your bags, as many as it had, at the price Sell would use now."
  SL.repostNext:SetScript("OnClick", function()
    local ok, why = SL.repost(SL.nextRepost()); if not ok then NS.say(why) end
  end)
  SL.cancelNext = K.button(top, "Cancel next undercut", 170, 26, true)
  SL.cancelNext:SetPoint("RIGHT", SL.repostNext, "LEFT", -8, 0)
  SL.cancelNext:SetScript("OnClick", function()
    local ok, why = SL.cancel(SL.nextUndercut()); if not ok then NS.say(why) end
  end)
  local rf = K.button(top, "Check now", 100, 26)
  rf:SetPoint("RIGHT", SL.cancelNext, "LEFT", -8, 0)
  rf.tip = "Looks up every item you have up, one after another, for the lowest other seller now."
  rf:SetScript("OnClick", function()
    if not SL.queryOwned() then NS.say("open the auction house first"); return end
    local ok, why = SL.watch(); if not ok then NS.say(why) end
  end)
  SL.checkBtn = rf
  SL.ownList = K.list(pf, W, H - 94, {
    {"", 26, function(r) return r.id end, icon = true},
    {"Item", W - 652, function(r) return UI.nameOf(r.key) end},
    {"Qty", 40, function(r) return tostring(r.q) end, right = true},
    {"Yours each", 96, function(r) return NS.money(r.u) end, right = true},
    {"Lowest other", 100, function(r) return r.low and (NS.money(r.low) .. (r.live and "" or (NS.C.grey .. "*|r"))) or (r.live and (NS.C.grey .. "nobody|r") or NS.money(nil)) end, right = true},
    {"Repost at", 96, function(r) return r.sold and "" or NS.money(r.at) end, right = true},
    {"", 96, function(r)
      if r.repost then return r.inBags and (NS.C.gold .. "to repost|r") or (NS.C.grey .. "in the mail|r") end
      return r.sold and (NS.C.green .. "sold|r") or r.undercut and (NS.C.red .. "undercut|r") or (NS.C.grey .. time(r.left) .. "|r") end, right = true},
    {"", 84, nil, button = "Cancel", label = function(r) return r.repost and "Repost" or "Cancel" end,
      click = function(r) local ok, why; if r.repost then ok, why = SL.repost(r.repost) else ok, why = SL.cancel(r) end; if not ok then NS.say(why) end end,
      usable = function(r)
        if not NS.ahOpen then return false, "open the auction house first" end
        if r.repost then return r.inBags, "not in your bags yet: it comes back by mail" end
        if r.sold then return false, "already sold" end
        return true
      end},
  })
  SL.ownList:SetPoint("TOPLEFT", 0, -94)
end, function()
  if NS.ahOpen and not SL.askedOwned then SL.askedOwned = true; SL.queryOwned() end
  SL.readOwned()
  SL.ownList:SetData(SL.ownRows(), NS.ahOpen and "No auctions up." or "Open the auction house to see your auctions.")
  local nx = SL.nextUndercut()
  SL.cancelNext:SetUsable(NS.ahOpen and nx ~= nil, not NS.ahOpen and "open the auction house first" or "nothing is undercut")
  local rp = SL.nextRepost()
  SL.repostNext:SetUsable(NS.ahOpen and rp ~= nil, not NS.ahOpen and "open the auction house first" or (#SL.reposts() > 0 and "the cancelled auctions aren't back in your bags yet (they come by mail)" or "nothing cancelled to repost"))
  local w = SL.watching()
  SL.checkBtn:SetLabel(w and "Checking..." or "Check now")
  SL.checkBtn:SetUsable(NS.ahOpen and not w, not NS.ahOpen and "open the auction house first" or w)
end, "sell")
-- (2.19.0) the first time your auctions come in at each visit, with My auctions open: watch them
NS.on("LG_OWNED", function()
  if UI.current == "auctions" and NS.ahOpen and not SL.watchedVisit and not SL.W and #SL.owned > 0 then
    SL.watchedVisit = true
    SL.watch(true)
  end
end)
NS.on("BAG_UPDATE_DELAYED", function() if UI.current == "auctions" then UI.refresh() end end)
NS.on("LG_OWNED", function() if UI.current == "auctions" then UI.refresh() end end)
NS.on("AUCTION_HOUSE_CLOSED", function() SL.askedOwned, SL.watchedVisit = nil, nil end)

-- ---------------------------------------------------------------- Browse (2.0.0): Loot Goblin's own Buy tab
-- Search by name and category (the auction house's browse search), pick a result for its live listings, buy.
-- Stackable goods are bought by quantity at the going price (Buy shows the exact total, Confirm buys); anything else is
-- bought by picking one auction (Buy shows its buyout, Confirm buys it out). Two clicks, as for Deals.
-- Every result's lowest price is also noted for prices (like a live check).
local BR = {results = {}, listings = {}, text = "", shown = {}}
NS.browse = BR
-- (2.10.0) categories and subcategories: the game's own list (AuctionCategories, there once the auction house has
-- loaded) when it has one, else ours: {name, filters = {{classID, subClassID, inventoryType}}, subs = {...}}
local function cat(name, classID, subs)
  local n = {name = name, filters = {{classID = classID}}, subs = {}}
  for _, x in ipairs(subs or {}) do table.insert(n.subs, {name = x[2], filters = {{classID = classID, subClassID = x[1]}}, subs = {}}) end
  return n
end
local function consumableSubs()
  local lookup = C_Item and C_Item.GetItemSubClassInfo or GetItemSubClassInfo
  local subs = {}
  if type(lookup) == "function" then
    for id = 0, 10 do
      local ok, label = pcall(lookup, 0, id)
      if ok and type(label) == "string" and label ~= "" then
        table.insert(subs, {id, label})
      end
    end
  end
  return #subs > 1 and cat("", 0, subs).subs or {}
end
BR.STATIC = {
  cat("Weapons", 2, {{0, "One-Handed Axes"}, {1, "Two-Handed Axes"}, {2, "Bows"}, {3, "Guns"}, {4, "One-Handed Maces"},
    {5, "Two-Handed Maces"}, {6, "Polearms"}, {7, "One-Handed Swords"}, {8, "Two-Handed Swords"}, {10, "Staves"},
    {13, "Fist Weapons"}, {14, "Miscellaneous"}, {15, "Daggers"}, {16, "Thrown"}, {18, "Crossbows"}, {19, "Wands"}, {20, "Fishing Poles"}}),
  cat("Armor", 4, {{1, "Cloth"}, {2, "Leather"}, {3, "Mail"}, {4, "Plate"}, {6, "Shields"}, {0, "Miscellaneous"},
    {7, "Librams"}, {8, "Idols"}, {9, "Totems"}}),
  cat("Containers", 1, {{0, "Bags"}, {1, "Soul Bags"}, {2, "Herb Bags"}, {3, "Enchanting Bags"}, {4, "Engineering Bags"}}),
  cat("Consumables", 0),
  cat("Trade goods", 7, {{5, "Cloth"}, {6, "Leather"}, {7, "Metal & Stone"}, {8, "Meat"}, {9, "Herbs"}, {10, "Elemental"},
    {12, "Enchanting"}, {1, "Parts"}, {2, "Explosives"}, {3, "Devices"}, {11, "Other"}}),
  cat("Recipes", 9, {{1, "Leatherworking"}, {2, "Tailoring"}, {3, "Engineering"}, {4, "Blacksmithing"}, {5, "Cooking"},
    {6, "Alchemy"}, {7, "First Aid"}, {8, "Enchanting"}, {9, "Fishing"}, {0, "Books"}}),
  cat("Gems", 3), cat("Reagents", 5), cat("Ammo", 6), cat("Quivers", 11), cat("Other", 15),
}
function BR.buildTree()
  local AC = rawget(_G, "AuctionCategories")
  local function conv(c, depth)
    local n = {name = c.name, filters = {}, subs = {}}
    for _, f in ipairs(c.filters or {}) do
      table.insert(n.filters, {classID = f.classID, subClassID = f.subClassID, inventoryType = f.inventoryType})
    end
    if depth < 3 then for _, x in ipairs(c.subCategories or {}) do table.insert(n.subs, conv(x, depth + 1)) end end
    return n
  end
  local tree = {}
  if type(AC) == "table" then
    for _, c in ipairs(AC) do
      if type(c) == "table" and type(c.name) == "string" and ((c.filters and #c.filters > 0) or (c.subCategories and #c.subCategories > 0)) then
        table.insert(tree, conv(c, 1))
      end
    end
  end
  BR.fromGame = #tree > 0
  BR.tree = BR.fromGame and tree or BR.STATIC
  for _, node in ipairs(BR.tree) do
    local f = node.filters[1]
    if #node.filters == 1 and f.classID == 0 and f.subClassID == nil and #node.subs == 0 then
      node.subs = consumableSubs()
    end
  end
  BR.open = {}
end
BR.buildTree()
-- (2.17.0) Favorites: a category of its own, second in the list. Picked, the results are your favorites (Lists.lua)
-- with their last prices, the search box searches them by name, and Refresh checks each one's listings now.
BR.FAV = {name = "Favorites", filters = {}, subs = {}, fav = true}
function BR.favMode() return BR.node == BR.FAV end
-- the category list as shown: All, Favorites, then each category, and the subcategories of open ones, indented
function BR.visible()
  local out = {{name = "All", depth = 0}, {name = "Favorites", depth = 0, node = BR.FAV}}
  local function add(list, depth)
    for _, n in ipairs(list) do
      table.insert(out, {name = n.name, depth = depth, node = n})
      if BR.open[n] then add(n.subs, depth + 1) end
    end
  end
  add(BR.tree, 0)
  return out
end
-- a category by name (any depth), for tests and links
function BR.catByName(name)
  local function find(list)
    for _, n in ipairs(list) do
      if n.name == name then return n end
      local x = find(n.subs); if x then return x end
    end
  end
  return find(BR.tree)
end
-- (2.10.0) qualities: all on searches everything; turning some off asks the game for the rest and hides them here too
BR.QUAL = {{0, "Poor", "PoorQuality"}, {1, "Common", "CommonQuality"}, {2, "Uncommon", "UncommonQuality"},
  {3, "Rare", "RareQuality"}, {4, "Epic", "EpicQuality"}}
BR.quals = {[0] = true, true, true, true, true}
function BR.allQuals() for _, q in ipairs(BR.QUAL) do if not BR.quals[q[1]] then return false end end return true end
-- (2.10.0) sorting the results: "name", "price" (lowest), "qty" (how many are up), "pct" (share of Snatch at) or
-- (2.14.0) "ilvl" (item level; highest first on the first click, items without one always last)
BR.sortKey, BR.sortDesc = "price", false
function BR.sortBy(k)
  if BR.sortKey == k then BR.sortDesc = not BR.sortDesc else BR.sortKey, BR.sortDesc = k, k == "qty" or k == "ilvl" end
  BR.refresh()
end
-- (2.14.0) the item level filter: BR.lvlMin and BR.lvlMax (nil: no limit). The game's browse search has no item level
-- filter, so it works on the results here, as soon as it's typed, with no new search. With a limit set, items without
-- an item level (reagents, trade goods, consumables) are hidden: you asked for gear of those levels.
function BR.ilvl(r) return NS.ilvl(r.key, r.itemKey) end
function BR.lvlOn() return BR.lvlMin ~= nil or BR.lvlMax ~= nil end
function BR.lvlOk(r)
  if not BR.lvlOn() then return true end
  local l = BR.ilvl(r)
  if not l then return false end
  return (not BR.lvlMin or l >= BR.lvlMin) and (not BR.lvlMax or l <= BR.lvlMax)
end
-- a box's text as a level: a whole number from 1 up, else nil (no limit)
function BR.lvlOf(text)
  local n = tonumber((tostring(text or ""):gsub("%s", "")))
  if not n or n < 1 then return nil end
  return math.floor(n)
end
function BR.setLevels(lo, hi)
  BR.lvlMin, BR.lvlMax = lo, hi
  BR.refresh()
end
local function priceSort()
  local o = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0
  return {{sortOrder = o, reverseSort = false}}
end
-- (2.10.0) "bands of the owl" or "of the owl": the game's search knows names without their random suffix, so when the
-- whole text finds nothing, the part from "of" on becomes a filter on the results' full names and the rest is
-- searched (nothing: everything in the category), loading more pages until it's found them all (up to 10)
function BR.split(text)
  local lower = text:lower()
  if lower:find("^of ") then return "", lower end
  local i = lower:find(" of ", 1, true)
  if i then return text:sub(1, i - 1), lower:sub(i + 1) end
  return text, nil
end
-- want: (2.4.0) a price key to open when the results come back (a shift-clicked item)
function BR.search(text, want, suffix)
  if BR.favMode() then return BR.favSearch(text) end
  if not NS.ahOpen then return false, "open the auction house first" end
  if NS.scan.busy == "quick" then return false, "wait for the quick scan to finish" end
  if not AH("SendBrowseQuery") then return false, "this client has no auction house browse search" end
  text = tostring(text or "")
  if not suffix then BR.text = text end
  if BR.box and BR.box:GetText() ~= BR.text then BR.box:SetText(BR.text) end
  BR.results, BR.listings, BR.pick, BR.waiting, BR.full = {}, {}, nil, true, false
  BR.want, BR.suffix, BR.pages, BR.renew = want, suffix, 1, nil
  if NS.buy.state then NS.buy.reset() end
  BR.send(text)
  NS.emit("LG_BROWSE")
  return true
end
-- (2.17.0) your favorites whose name has the text in it, as results: their lowest and count from the last scan or
-- live look. Works away from the auction house; picking one looks up its listings (at the auction house).
function BR.favSearch(text, keep)
  local LS = NS.lists
  if not LS then return false, "no favorites in this build" end
  text = tostring(text or "")
  BR.text = text
  if BR.box and BR.box:GetText() ~= text then BR.box:SetText(text) end
  local out = {}
  for _, key in ipairs(LS.favKeys(text)) do
    local it = NS.P.item(key)
    table.insert(out, {key = key, id = NS.baseId(key), itemKey = LS.itemKey(key), lo = it and it.lo, q = it and it.q or 0, fav = true})
  end
  if keep then BR.keepPick(out) else BR.pick, BR.listings, BR.sel, BR.sels, BR.cur = nil, {}, nil, {}, nil end
  BR.results, BR.waiting, BR.more, BR.full, BR.want, BR.suffix, BR.pages, BR.renew = out, false, nil, true, nil, nil, 1, nil
  BR.at = NS.now()
  NS.emit("LG_BROWSE")
  return true
end
-- the browse query itself: the words, the qualities and the category picked. BR.sent keeps the words the game was
-- asked (for "bands of the owl" that's "bands"), so Refresh asks the same.
function BR.send(text)
  local filters = {}
  local AF = Enum and Enum.AuctionHouseFilter
  if AF and not BR.allQuals() then
    for _, q in ipairs(BR.QUAL) do if BR.quals[q[1]] and AF[q[3]] then table.insert(filters, AF[q[3]]) end end
  end
  BR.sent = text
  NS.V(AH("SendBrowseQuery"), {searchString = text, sorts = priceSort(), filters = filters,
    itemClassFilters = BR.node and BR.node.filters or {}})
end
-- (2.12.0) can a refresh go out now? The auction house answers one query at a time and makes the next wait (its
-- throttle): IsThrottledMessageSystemReady says when it will take another.
function BR.ready()
  if not NS.ahOpen then return false, "open the auction house first" end
  if NS.scan.busy == "quick" then return false, "wait for the quick scan to finish" end
  if NS.buy.state and NS.buy.state.step == "buying" then return false, "wait for the purchase to finish" end
  local ready = AH("IsThrottledMessageSystemReady")
  if ready and NS.V(ready) == false then return false, "the auction house is still answering the last search: a moment" end
  return true
end
-- (2.12.0) Refresh on the results: the same search again (same words, category and qualities, as many pages as were
-- loaded). The old results stay on screen until the new ones are in, and the picked item and its listings stay.
function BR.again()
  if BR.text == nil then return false, "search first" end
  -- (2.17.0) on Favorites: every favorite shown, its listings looked up now, one after another
  if BR.favMode() then
    local keys = {}
    for _, r in ipairs(BR.view()) do table.insert(keys, r.key) end
    return NS.lists.check(keys, "favorites")
  end
  if BR.waiting or BR.renew then return false, "already searching" end
  local ok, why = BR.ready()
  if not ok then return false, why end
  local rn = {pages = BR.pages or 1}
  BR.renew, BR.waiting, BR.full, BR.more, BR.pages = rn, true, false, nil, 1
  BR.send(BR.sent or BR.text)
  -- an answer that never comes mustn't leave Refresh greyed out for good
  NS.later(15, function() if BR.renew == rn then BR.renew, BR.waiting = nil, false; NS.emit("LG_BROWSE") end end)
  NS.emit("LG_BROWSE")
  return true
end
-- a result's full name and quality, from the game (GetItemKeyInfo) or what we know
function BR.info(r)
  if not r.name then
    local i = NS.V(AH("GetItemKeyInfo"), r.itemKey)
    if type(i) == "table" and i.itemName then
      r.name, r.quality = i.itemName, i.quality
      if type(r.key) == "string" then NS.learnSuffix(r.key, i.itemName) end
    end
  end
  local n, _, q = NS.item(r.id)
  return r.name or NS.fullName(r.key) or n or "", r.quality or q
end
-- the results as shown: only the picked qualities and the suffix asked for, sorted by the chosen column
function BR.view()
  local out = {}
  for _, r in ipairs(BR.results) do
    local name, q = BR.info(r)
    local ok = (q == nil or BR.quals[q] ~= false) and (not BR.suffix or name:lower():find(BR.suffix, 1, true) ~= nil)
    if ok and BR.lvlOk(r) then table.insert(out, r) end
  end
  local k, desc = BR.sortKey, BR.sortDesc
  local function v(r)
    if k == "name" then return (BR.info(r)):lower()
    elseif k == "qty" then return r.q or 0
    elseif k == "pct" then local gv = NS.P.buy(r.key); return gv and gv > 0 and r.lo and r.lo / gv or math.huge
    elseif k == "ilvl" then return BR.ilvl(r)
    else return r.lo or math.huge end
  end
  for i, r in ipairs(out) do r.order, r.sv = i, v(r) end
  table.sort(out, function(a, b)
    local x, y = a.sv, b.sv
    if x == y then return a.order < b.order end
    -- (2.14.0) no item level: last, whichever way the column is turned
    if x == nil then return false elseif y == nil then return true end
    if desc then return x > y end
    return x < y
  end)
  BR.shown = out
  return out
end
NS.on("ITEM_KEY_ITEM_INFO_RECEIVED", function() if UI.current == "browse" and #BR.results > 0 then NS.later(0.2, function() BR.refresh() end) end end)
function BR.read()
  local res = NS.V(AH("GetBrowseResults")) or {}
  local out = {}
  for _, r in ipairs(res) do
    local key = r.itemKey and NS.keyOf(r.itemKey)
    if key ~= nil and type(r.minPrice) == "number" then
      table.insert(out, {key = key, id = r.itemKey.itemID, itemKey = r.itemKey, lo = r.minPrice, q = r.totalQuantity or 0, mine = r.containsOwnerItem})
      NS.P.saw(key, r.minPrice, r.totalQuantity)
    end
  end
  BR.full = NS.V(AH("HasFullBrowseResults")) and true or false
  local rn = BR.renew
  if rn then
    -- (2.12.0) a refresh: load as many pages as were up before, then swap the results in at once
    if not BR.full and (BR.pages or 1) < rn.pages and BR.loadMore() then return end
    BR.renew = nil
    BR.keepPick(out)
    BR.results, BR.waiting, BR.at = out, false, NS.now()
    NS.emit("LG_BROWSE")
    return
  end
  BR.results, BR.waiting, BR.at = out, false, NS.now()
  -- (2.10.0) nothing for "bands of the owl": search "bands" and keep the ones "of the owl"
  if #out == 0 and not BR.suffix then
    local rest, sfx = BR.split(BR.text or "")
    if sfx then BR.search(rest, BR.want, sfx); return end
  end
  if BR.suffix and not BR.full and (BR.pages or 1) < 10 and AH("RequestMoreBrowseResults") then
    BR.loadMore()
  end
  -- (2.4.0) a shift-clicked item: open its listings (that suffix first, else the plain item)
  local want = BR.want
  BR.want = nil
  if want ~= nil then
    local pick
    for _, r in ipairs(out) do if r.key == want then pick = r; break end end
    if not pick then for _, r in ipairs(out) do if r.id == NS.baseId(want) then pick = r; break end end end
    if pick then BR.select(pick); return end
  end
  NS.emit("LG_BROWSE")
end
for _, e in ipairs({"AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED"}) do
  NS.on(e, function() if NS.scan.busy ~= "quick" and (BR.waiting or BR.more) then BR.more = nil; BR.read() end end)
end
function BR.loadMore()
  if BR.full or not AH("RequestMoreBrowseResults") then return false end
  BR.more = true
  BR.pages = (BR.pages or 1) + 1
  NS.V(AH("RequestMoreBrowseResults"))
  return true
end
-- (2.12.0) after a refresh, the picked item stays picked: its row in the new results is the same row, with the new
-- lowest price and count, so its listings (and any lookup on its way) stay with it
function BR.keepPick(out)
  local p = BR.pick
  if not p then return end
  for i, r in ipairs(out) do
    if r.key == p.key then
      p.lo, p.q, p.mine = r.lo, r.q, r.mine
      out[i] = p
      return
    end
  end
end
-- a result's live listings
-- keep: (2.12.0) Refresh on the picked item: the listings now stay on screen until the new ones are in, then the
-- listings picked before are picked again where they're still up, and How many stays as typed
function BR.select(row, keep)
  local before = keep and BR.sels or nil
  if not keep then BR.pick, BR.listings, BR.sel, BR.sels = row, {}, nil, {} end
  if NS.buy.state then NS.buy.reset() end
  if not row then NS.emit("LG_BROWSE"); return end
  BR.loading = true
  local ok = NS.scan.search(row.itemKey, function(out)
    if BR.pick ~= row then return end
    BR.loading, BR.listings, BR.commodity = false, out.rows, out.commodity and true or false
    BR.listAt, BR.cur = NS.now(), nil
    BR.sel, BR.sels = nil, before and BR.keepPicks(before, out.rows) or {}
    if #BR.sels > 0 then BR.sel = BR.sels[1]
    else
      -- (2.22.1) the cheapest you can buy out first; a bid-only auction only when there's nothing else
      for _, l in ipairs(out.rows) do if not l.mine and (l.buyout or out.commodity) then BR.sel = l; BR.sels = {l}; break end end
      if not BR.sel then for _, l in ipairs(out.rows) do if not l.mine then BR.sel = l; BR.sels = {l}; break end end end
    end
    local typed = before and BR.qtyBox and tonumber(BR.qtyBox:GetText() or "")
    -- (2.17.0) on the current shopping list: How many starts at what's left to buy
    local li = NS.lists and NS.lists.onCur(row.key)
    local left = li and NS.lists.left(li) or 0
    if BR.qtyBox and BR.commodity and not typed then BR.qtyBox:SetText(tostring(left > 0 and left or (BR.sel and BR.sel.q or 1))) end
    NS.emit("LG_BROWSE")
  end)
  if not ok then BR.loading = false end
  NS.emit("LG_BROWSE")
end
-- (2.12.0) Refresh on the picked item's listings
function BR.recheck()
  local row = BR.pick
  if not row then return false, "pick an item first" end
  if BR.loading then return false, "already looking it up" end
  local ok, why = BR.ready()
  if not ok then return false, why end
  BR.select(row, true)
  return true
end
-- the listings picked before a refresh, found again in the new ones: an auction by its id; stackable goods (no ids)
-- by price and count. Cheapest first, like a pick by hand.
function BR.keepPicks(before, rows)
  local out, used = {}, {}
  for _, x in ipairs(before) do
    for i, l in ipairs(rows) do
      local same = (x.auctionID and l.auctionID == x.auctionID) or (not x.auctionID and l.u == x.u and l.q == x.q)
      if not used[i] and not l.mine and same then used[i] = true; table.insert(out, l); break end
    end
  end
  table.sort(out, function(a, b) return a.u < b.u end)
  return out
end
-- (2.6.0) picking listings: a click picks one; Shift-click picks every listing from the cheapest to that one;
-- Ctrl-click adds or removes one. Your own listings can't be picked.
function BR.isPicked(l)
  for _, x in ipairs(BR.sels or {}) do if x == l then return true end end
  return false
end
function BR.click(l)
  if not l or l.mine then return end
  local shift = IsShiftKeyDown and IsShiftKeyDown()
  local ctrl = IsControlKeyDown and IsControlKeyDown()
  if shift then
    local out = {}
    for _, x in ipairs(BR.listings) do
      if not x.mine then table.insert(out, x) end
      if x == l then break end
    end
    BR.sels = out
  elseif ctrl then
    local out, had = {}, false
    for _, x in ipairs(BR.listings) do
      if x == l then had = BR.isPicked(x) end
      if (x == l and not BR.isPicked(x)) or (x ~= l and BR.isPicked(x)) then table.insert(out, x) end
    end
    if #out == 0 then out = {l} end
    BR.sels = out
  else
    BR.sels = {l}
  end
  BR.sel = BR.sels[1]
  if BR.commodity and BR.qtyBox then
    local n = 0
    for _, x in ipairs(BR.sels) do n = n + (x.q or 1) end
    BR.qtyBox:SetText(tostring(n))
  end
  if NS.buy.state then NS.buy.reset() end
  BR.refresh()
end
-- the purchase the Buy button makes for what's picked
function BR.deal()
  local row, l = BR.pick, BR.sel
  if not (row and l) then return nil end
  if not BR.commodity and BR.sels and #BR.sels > 1 then
    local ids = {}
    for _, x in ipairs(BR.sels) do table.insert(ids, tostring(x.auctionID)) end
    local sig = table.concat(ids, ",")
    if BR.cur and BR.cur.sig == sig then return BR.cur end
    local queue, sum = {}, 0
    for _, x in ipairs(BR.sels) do
      if x.auctionID and x.buyout then table.insert(queue, {auctionID = x.auctionID, buyout = x.buyout, u = x.u, q = x.q or 1}); sum = sum + x.buyout end
    end
    BR.cur = {id = row.key, u = l.u, q = #queue, queue = queue, sum = sum, sig = sig, commodity = false}
    return BR.cur
  end
  if BR.commodity then
    local q = tonumber(BR.qtyBox and BR.qtyBox:GetText() or "") or l.q
    if BR.cur and BR.cur.id == row.id and BR.cur.q == q and BR.cur.commodity then return BR.cur end
    BR.cur = {id = row.id, u = l.u, q = math.max(1, math.floor(q)), commodity = true}
  else
    -- (2.18.0) an auction with only a bid can't be bought out: Bid is the way
    if not l.buyout then return nil end
    if BR.cur and BR.cur.auctionID == l.auctionID then return BR.cur end
    BR.cur = {id = row.key, u = l.u, q = l.q or 1, auctionID = l.auctionID, buyout = l.buyout, commodity = false}
  end
  return BR.cur
end
-- (2.18.0) bids on gear: one auction picked (not yours), the bid typed in Your bid. Returns the listing it bids on,
-- or nil and why not.
function BR.bidPick()
  local row, l = BR.pick, BR.sel
  if not (row and l) then return nil, "pick an auction first" end
  if BR.commodity then return nil, "stackable goods are bought by quantity: no bids" end
  if BR.sels and #BR.sels > 1 then return nil, "pick one auction to bid on" end
  if l.mine then return nil, "that one is yours" end
  if not (l.auctionID and l.minBid) then return nil, "the auction house takes no bid on this one" end
  return l
end
-- is amount a bid the auction house will take on listing l? false and why when it isn't
function BR.bidOk(l, amount)
  if not amount then return false, "type your bid (12g 34s, 250s or 3.5)" end
  if l.myBid then return false, "you're already the highest bidder" end
  if amount < l.minBid then return false, "the least you can bid is " .. NS.money(l.minBid, true) end
  if l.buyout and amount >= l.buyout then return false, "that's the buyout or more: use Buy" end
  local money = NS.V(rawget(_G, "GetMoney"))
  if type(money) == "number" and amount > money then return false, "you don't have that much gold" end
  return true
end
-- the bid the Bid button places, kept while it's the same auction and amount
function BR.bidDeal()
  local l = BR.bidPick()
  if not l then return nil end
  local amount = BR.bidBox and NS.parseMoney(BR.bidBox:GetText())
  if not (amount and BR.bidOk(l, amount)) then return nil end
  local c = BR.bidCur
  if c and c.auctionID == l.auctionID and c.bid == amount then return c end
  BR.bidCur = {id = BR.pick.key, u = l.u, q = l.q or 1, auctionID = l.auctionID, bid = amount, commodity = false}
  return BR.bidCur
end
-- (2.11.0) the search box's x: back to before any search. The category and the qualities picked stay; results still
-- on their way are dropped (they come back with nothing waiting for them).
function BR.clear()
  BR.text, BR.results, BR.listings, BR.shown = nil, {}, {}, {}
  BR.pick, BR.sel, BR.sels, BR.cur = nil, nil, {}, nil
  BR.waiting, BR.more, BR.full, BR.want, BR.suffix, BR.pages, BR.renew = false, nil, false, nil, nil, 1, nil
  if NS.buy.state then NS.buy.reset() end
  BR.refresh()
end
NS.on("LG_BOUGHT", function() if BR.pick then BR.select(BR.pick) end end)
NS.on("AUCTION_HOUSE_CLOSED", function()
  BR.results, BR.listings, BR.pick, BR.sel, BR.waiting, BR.cur = {}, {}, nil, nil, false, nil
  BR.renew, BR.loading = nil, false
  -- (2.17.0) Favorites still lists them away from the auction house
  if BR.favMode() then BR.favSearch(BR.text or "") end
end)
-- (2.12.0) the Refresh buttons follow the auction house's throttle: grey while it's busy, back when it's ready
for _, e in ipairs({"LG_THROTTLE_READY", "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED",
  "AUCTION_HOUSE_THROTTLED_MESSAGE_RESPONSE_RECEIVED", "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED"}) do
  NS.on(e, function() if UI.current == "browse" and BR.list then BR.refresh() end end)
end
-- (2.12.0) a button's tooltip says how old what it refreshes is, worked out when the mouse rests on it
function BR.ageTip(b, text, when, what)
  local enter = b:GetScript("OnEnter")
  b:SetScript("OnEnter", function(self)
    local t = when()
    self.tip = text .. (t and ("\n" .. what .. " read " .. NS.ago(t) .. ".") or "")
    if enter then enter(self) end
  end)
  return b
end

UI.addPage("browse", "Browse", function(pf, K)
  local C = K.C
  local W, H = UI.BW, UI.BH
  -- search bar, and (2.10.0) the quality chips under it
  local TOP = 76
  local top = K.card(pf, W, TOP - 8)
  top:SetPoint("TOPLEFT")
  local holder = CreateFrame("Frame", nil, top)
  holder:SetSize(W - 352, 26); holder:SetPoint("TOPLEFT", 10, -9)
  K.dress(holder, C.deep, 1, C.edge, 8)
  local e = CreateFrame("EditBox", nil, holder)
  e:SetPoint("TOPLEFT", 10, -2); e:SetPoint("BOTTOMRIGHT", -28, 2)
  e:SetFont(K.FONT, 13, ""); e:SetAutoFocus(false)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); local ok, why = BR.search(self:GetText()); if not ok then NS.say(why) end end)
  BR.box = e
  BR.hint = K.text(holder, 12, C.mute); BR.hint:SetPoint("LEFT", 10, 0); BR.hint:SetText("Search the auction house...  (\"of the Owl\" finds suffixes)")
  e:SetScript("OnTextChanged", function(self) BR.hint:SetShown((self:GetText() or "") == "") end)
  -- (2.11.0) the x: empties the box and the results
  BR.clearBtn = K.clear(holder, e, function() BR.clear() end)
  local go = K.button(top, "Search", 110, 28, true)
  go:SetPoint("LEFT", holder, "RIGHT", 8, 0)
  go:SetScript("OnClick", function() local ok, why = BR.search(e:GetText()); if not ok then NS.say(why) end end)
  BR.go = go
  local more = K.button(top, "More results", 116, 28)
  more:SetPoint("LEFT", go, "RIGHT", 8, 0)
  more.tip = "The auction house sends results a page at a time: the next page."
  more:SetScript("OnClick", function() BR.loadMore() end)
  BR.moreBtn = more
  -- (2.12.0) Refresh: the same search again, live
  local again = K.button(top, "Refresh", 84, 28)
  again:SetPoint("LEFT", more, "RIGHT", 8, 0)
  BR.ageTip(again, "Search again with the same words, category and qualities, for the prices and counts up now. The item you picked stays picked.",
    function() return BR.at end, "These results were")
  again:SetScript("OnClick", function() local ok, why = BR.again(); if not ok then NS.say(why) end end)
  BR.againBtn = again
  local ql = K.label(top, "Quality"); ql:SetPoint("TOPLEFT", 14, -46)
  BR.qualBtns = {}
  local QC = {[0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee"}
  for i, q in ipairs(BR.QUAL) do
    local b = K.button(top, "|cff" .. QC[q[1]] .. q[2] .. "|r", 78, 22)
    b:SetPoint("TOPLEFT", 70 + (i - 1) * 84, -41)
    b.tip = "Click to show or hide " .. q[2]:lower() .. " items. Shift-click to show only them."
    b:SetScript("OnClick", function()
      if IsShiftKeyDown and IsShiftKeyDown() then for _, x in ipairs(BR.QUAL) do BR.quals[x[1]] = x[1] == q[1] end
      else
        BR.quals[q[1]] = not BR.quals[q[1]]
        local any = false
        for _, x in ipairs(BR.QUAL) do if BR.quals[x[1]] then any = true end end
        if not any then BR.quals[q[1]] = true end
      end
      if NS.ahOpen and BR.text ~= nil and (#BR.results > 0 or BR.searched) then BR.search(BR.text) else BR.refresh() end
    end)
    b.q = q[1]
    BR.qualBtns[i] = b
  end
  -- (2.14.0) item level: from and to, on the results as they're typed (the suffix hint moved into the search box)
  local ll = K.label(top, "Item level"); ll:SetPoint("TOPLEFT", 512, -46)
  BR.lvlBoxes = {}
  for i = 1, 2 do
    local h = CreateFrame("Frame", nil, top); h:SetSize(52, 22)
    h:SetPoint("TOPLEFT", 592 + (i - 1) * 82, -41)
    K.dress(h, C.deep, 1, C.edge, 8)
    local b = CreateFrame("EditBox", nil, h)
    b:SetPoint("TOPLEFT", 8, -2); b:SetPoint("BOTTOMRIGHT", -8, 2)
    b:SetFont(K.FONT, 12, ""); b:SetAutoFocus(false)
    if b.SetNumeric then b:SetNumeric(true) end
    if b.SetMaxLetters then b:SetMaxLetters(3) end
    b:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    b:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    b:SetScript("OnTextChanged", function()
      BR.setLevels(BR.lvlOf(BR.lvlBoxes[1]:GetText()), BR.lvlOf(BR.lvlBoxes[2]:GetText()))
    end)
    b.hint = K.text(h, 11, C.mute); b.hint:SetPoint("LEFT", 8, 0); b.hint:SetText(i == 1 and "min" or "max")
    BR.lvlBoxes[i] = b
  end
  local to = K.text(top, 11, C.mute); to:SetPoint("LEFT", BR.lvlBoxes[1]:GetParent(), "RIGHT", 8, 0); to:SetText("to")
  BR.lvlNote = K.text(top, 10, C.mute); BR.lvlNote:SetPoint("LEFT", BR.lvlBoxes[2]:GetParent(), "RIGHT", 8, 0)
  BR.lvlNote:SetText("gear only")
  -- categories (2.10.0: with subcategories; click one with a + to open it)
  local CW = 150
  BR.catList = K.list(pf, CW, H - TOP, {{"Category", CW - 16, function(r)
    local mark = r.node and #r.node.subs > 0 and (BR.open[r.node] and "- " or "+ ") or "  "
    return string.rep("   ", r.depth) .. mark .. r.name
  end}}, 22, function(r)
    if r.node and #r.node.subs > 0 and (BR.node == r.node or not BR.open[r.node]) then BR.open[r.node] = not BR.open[r.node] end
    -- (2.17.0) into or out of Favorites: what's on screen belongs to the other, so it goes
    if (BR.node == BR.FAV) ~= (r.node == BR.FAV) then
      BR.results, BR.listings, BR.pick, BR.sel, BR.sels, BR.cur, BR.text = {}, {}, nil, nil, {}, nil, nil
      if NS.buy.state then NS.buy.reset() end
    end
    -- A new category starts fresh. Keep the name when narrowing within a category.
    if r.node and r.depth == 0 and BR.node ~= r.node and r.node ~= BR.FAV then e:SetText("") end
    BR.node = r.node
    if NS.ahOpen or r.node == BR.FAV then local ok, why = BR.search(e:GetText()); if not ok then NS.say(why) end else BR.refresh() end
  end)
  BR.catList.chosen = function(r) return r.node == BR.node end
  BR.catList:SetPoint("TOPLEFT", 0, -TOP)
  -- results (2.10.0: click a column title to sort by it; again to turn it round)
  -- (2.14.0) the listings panel gave 20 to the results, for the item level column
  local LW = 280
  local RW = W - CW - 10 - 10 - LW
  BR.list = K.list(pf, RW, H - TOP, {
    {"", 26, function(r) return r.key end, icon = true},
    {"Item", RW - 262, function(r) local n, q = BR.info(r); return NS.qhex(q) .. n .. "|r" end, sort = "name"},
    -- (2.14.0) item level: gear only, blank for everything else
    {"iLvl", 40, function(r) local l = BR.ilvl(r); return l and tostring(l) or "" end, right = true, sort = "ilvl"},
    {"Lowest", 78, function(r) return NS.money(r.lo) end, right = true, sort = "price"},
    {"Up", 44, function(r) return tostring(r.q) end, right = true, sort = "qty"},
    -- (2.15.0) the lowest against Snatch at: 100% or under is a buy that resells at a good profit
    {"Value", 50, function(r) local v = NS.P.buy(r.key); return v and v > 0 and r.lo and (math.floor(r.lo / v * 100 + 0.5) .. "%") or "" end, right = true, sort = "pct"},
  }, 22, function(r) BR.select(r) end, function(k) BR.sortBy(k) end)
  BR.list:SetPoint("TOPLEFT", CW + 10, -TOP)
  -- the picked item's listings and the buy bar
  local P = K.card(pf, LW, H - TOP)
  P:SetPoint("TOPLEFT", CW + 10 + RW + 10, -TOP)
  BR.name = K.text(P, 13, C.text, K.BOLD); BR.name:SetPoint("TOPLEFT", 12, -12); BR.name:SetWidth(LW - 24 - 78)
  -- (2.12.0) Refresh: the picked item's listings again, live
  BR.recheckBtn = K.button(P, "Refresh", 70, 22)
  BR.recheckBtn:SetPoint("TOPRIGHT", -10, -8)
  BR.ageTip(BR.recheckBtn, "Look up this item's listings again, for the prices and counts up now. What you picked stays picked where it's still up.",
    function() return BR.listAt end, "These listings were")
  BR.recheckBtn:SetScript("OnClick", function() local ok, why = BR.recheck(); if not ok then NS.say(why) end end)
  BR.sub = K.text(P, 11, C.mute); BR.sub:SetPoint("TOPLEFT", 12, -30); BR.sub:SetWidth(LW - 24)
  -- (2.17.0) the picked item: a favorite or not, onto the shopping list, and the list's next item
  local bw = math.floor((LW - 24 - 12) / 3)
  BR.favBtn = K.button(P, "Favorite", bw, 22)
  BR.favBtn:SetPoint("TOPLEFT", 12, -48)
  BR.favBtn:SetScript("OnClick", function()
    if not BR.pick then return end
    local on = NS.lists.toggleFav(BR.pick.key)
    NS.say(UI.nameOf(BR.pick.key) .. (on and " is a favorite now." or " is no longer a favorite."))
  end)
  BR.listBtn = K.button(P, "Add to list", bw, 22)
  BR.listBtn:SetPoint("LEFT", BR.favBtn, "RIGHT", 6, 0)
  BR.listBtn:SetScript("OnClick", function()
    local row = BR.pick
    if not row then return end
    local LS = NS.lists
    local l = LS.curOrNew()
    local n = BR.commodity and tonumber(BR.qtyBox and BR.qtyBox:GetText() or "") or 1
    local ok, it = LS.add(l, row.key, n)
    if ok then NS.say(string.format("%s: %d to buy on %s.", UI.nameOf(row.key), it.n, l.name)) else NS.say(it) end
  end)
  BR.nextBtn = K.button(P, "Next item", bw, 22)
  BR.nextBtn:SetPoint("LEFT", BR.listBtn, "RIGHT", 6, 0)
  BR.nextBtn:SetScript("OnClick", function()
    local LS = NS.lists
    local l = LS.cur()
    local it = l and LS.nextOf(l, BR.pick and BR.pick.key or LS.sel)
    if not it then return end
    LS.sel = it.key
    local ok, why = LS.findOnBrowse(it.key)
    if not ok then NS.say(why) end
  end)
  BR.lst = K.list(P, LW - 16, H - TOP - 198, {
    {"Each", 100, function(l) return NS.money(l.u) end, right = true},
    {"Qty", 56, function(l) return tostring(l.q or 1) end, right = true},
    -- (2.18.0) yours, your bid on it, or an auction that only takes bids
    {"", 90, function(l) return l.mine and (NS.C.grey .. "yours|r") or l.myBid and (NS.C.green .. "your bid|r")
      or l.bidOnly and (NS.C.gold .. "bid only|r") or l.bid and (NS.C.grey .. "has bids|r") or "" end},
  }, 22, function(l) BR.click(l) end)
  BR.lst.chosen = function(l) return BR.isPicked(l) end
  BR.lst:SetPoint("TOPLEFT", 8, -78)
  local ql = K.label(P, "How many"); ql:SetPoint("BOTTOMLEFT", 12, 98)
  local qh = CreateFrame("Frame", nil, P); qh:SetSize(80, 26); qh:SetPoint("BOTTOMLEFT", 12, 68)
  K.dress(qh, C.deep, 1, C.edge, 8)
  local q = CreateFrame("EditBox", nil, qh)
  q:SetPoint("TOPLEFT", 8, -2); q:SetPoint("BOTTOMRIGHT", -8, 2)
  q:SetFont(K.FONT, 13, ""); q:SetAutoFocus(false)
  q:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  q:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  q:SetScript("OnTextChanged", function(_, user) if user and NS.buy.state then NS.buy.reset() end end)
  BR.qtyBox, BR.qtyLabel, BR.qtyHolder = q, ql, qh
  -- (2.18.0) Your bid: gear only, in How many's place; it starts at the least the auction house takes
  local bl = K.label(P, "Your bid"); bl:SetPoint("BOTTOMLEFT", 12, 98)
  local bh = CreateFrame("Frame", nil, P); bh:SetSize(84, 26); bh:SetPoint("BOTTOMLEFT", 12, 68)
  K.dress(bh, C.deep, 1, C.edge, 8)
  local bb = CreateFrame("EditBox", nil, bh)
  bb:SetPoint("TOPLEFT", 8, -2); bb:SetPoint("BOTTOMRIGHT", -8, 2)
  bb:SetFont(K.FONT, 13, ""); bb:SetAutoFocus(false)
  bb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  bb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  bb:SetScript("OnTextChanged", function(_, user)
    if not user then return end
    if NS.buy.state and NS.buy.state.kind == "bid" then NS.buy.reset() end
    BR.refresh()
  end)
  BR.bidBox, BR.bidLabel, BR.bidHolder = bb, bl, bh
  BR.buyText = K.text(P, 11, C.text); BR.buyText:SetPoint("BOTTOMLEFT", 104, 74); BR.buyText:SetWidth(LW - 116); BR.buyText:SetWordWrap(true)
  BR.buyBtn = K.button(P, "Buy", LW - 24 - 96, 30, true)
  BR.buyBtn:SetPoint("BOTTOMLEFT", 12, 14)
  BR.buyBtn.tip = "First click shows the total; the second buys. The game only buys on a click: several auctions take one Confirm each. Shift-click a listing to pick every one up to it, Ctrl-click to add one."
  BR.buyBtn:SetScript("OnClick", function()
    local d, st = BR.deal(), NS.buy.state
    local ok, why
    if st and st.step == "confirm" and (st.deal == d or (st.kind == "bid" and st.deal == BR.bidCur)) then ok, why = NS.buy.confirm() else ok, why = NS.buy.start(d) end
    if ok == false and why then NS.say(why) end
    BR.refresh()
  end)
  BR.cancel = K.button(P, "Cancel", 88, 30)
  BR.cancel:SetPoint("BOTTOMRIGHT", -12, 14)
  BR.cancel:SetScript("OnClick", function() NS.buy.reset(); BR.refresh() end)
  -- (2.18.0) Bid sits where Cancel does while nothing is being bought: first click shows the bid, Confirm places it
  BR.bidBtn = K.button(P, "Bid", 88, 30)
  BR.bidBtn:SetPoint("BOTTOMRIGHT", -12, 14)
  BR.bidBtn.tip = "Bid what's in Your bid on the auction picked. The first click shows the bid; Confirm places it. If someone bids more, the auction house mails your gold back."
  BR.bidBtn:SetScript("OnClick", function()
    local l, why = BR.bidPick()
    if not l then NS.say(why); return end
    local ok
    ok, why = BR.bidOk(l, NS.parseMoney(BR.bidBox:GetText()))
    if not ok then NS.say(why); return end
    ok, why = NS.buy.start(BR.bidDeal())
    if ok == false and why then NS.say(why) end
    BR.refresh()
  end)
end, function() BR.refresh() end, "first")
function BR.refresh()
  if not BR.list then return end
  BR.catList:SetData(BR.visible())
  for _, b in ipairs(BR.qualBtns) do b:SetOn(BR.quals[b.q] and true or false) end
  BR.list.sortKey, BR.list.sortDesc = BR.sortKey, BR.sortDesc
  BR.list.selected = BR.pick
  for _, b in ipairs(BR.lvlBoxes) do b.hint:SetShown((b:GetText() or "") == "") end
  local fav = BR.favMode()
  BR.hint:SetText(fav and "Search your favorites..." or "Search the auction house...  (\"of the Owl\" finds suffixes)")
  BR.list:SetData(BR.view(), fav and BR.favEmpty() or not NS.ahOpen and "Open the auction house to browse it." or BR.waiting and "Searching..."
    or (#BR.results > 0 and "None of these match the qualities" .. (BR.lvlOn() and " and item levels" or "") .. " picked"
      .. (BR.suffix and (" and \"" .. BR.suffix .. "\"") or "") .. "."
      .. (BR.lvlOn() and not BR.full and " More results may have some." or ""))
    or "Type a name (or nothing, for everything) and press Search.")
  BR.go:SetUsable(NS.ahOpen or fav, "open the auction house first")
  BR.moreBtn:SetUsable(NS.ahOpen and #BR.results > 0 and not BR.full, BR.full and "that's every result" or "search first")
  local row = BR.pick
  -- (2.12.0) the Refresh buttons: grey, with the reason, while a refresh can't go out
  local rok, rwhy = BR.ready()
  local aok, awhy = rok, rwhy
  if aok and BR.text == nil then aok, awhy = false, "search first"
  elseif aok and (BR.waiting or BR.renew) then aok, awhy = false, "searching now"
  elseif aok and NS.lists and NS.lists.Q then aok, awhy = false, NS.lists.checking() end
  if not NS.ahOpen then aok, awhy = false, "open the auction house first" end
  BR.againBtn:SetUsable(aok, awhy)
  local iok, iwhy = rok, rwhy
  if iok and not row then iok, iwhy = false, "pick an item first"
  elseif iok and BR.loading then iok, iwhy = false, "looking up its listings now" end
  BR.recheckBtn:SetUsable(iok, iwhy)
  BR.lst.selected = nil
  BR.lst:SetData(BR.listings, row and (BR.loading and "Looking up its listings..." or not NS.ahOpen and "Open the auction house to see its listings." or "None listed now.") or "")
  local sq = BR.commodity and row ~= nil
  BR.qtyBox:SetShown(sq); BR.qtyLabel:SetShown(sq); BR.qtyHolder:SetShown(sq)
  BR.listButtons(row)
  -- (2.18.0) Your bid and Bid: gear with one auction picked; the box starts at its least bid each time the pick changes
  local bl = BR.bidPick()
  local gear = row ~= nil and not BR.commodity and not BR.loading
  BR.bidBox:SetShown(gear); BR.bidLabel:SetShown(gear); BR.bidHolder:SetShown(gear)
  if BR.bidFor ~= bl then
    BR.bidFor = bl
    BR.bidBox:SetText(bl and NS.money(bl.minBid, true) or "")
  end
  local bst = NS.buy.state
  local bidding = bst and bst.kind == "bid" and bst.deal == BR.bidCur
  BR.bidBtn:SetShown(gear and not bidding and not (bst and bst.deal == BR.deal()))
  BR.cancel:SetShown(not BR.bidBtn:IsShown())
  if gear then
    local _, bwhy = BR.bidPick()
    local bok = bl ~= nil
    if bok then bok, bwhy = BR.bidOk(bl, NS.parseMoney(BR.bidBox:GetText())) end
    BR.bidBtn:SetUsable(bok and NS.ahOpen, not NS.ahOpen and "open the auction house first" or bwhy)
  end
  if not row then
    BR.name:SetText("Pick an item"); BR.sub:SetText("Its listings show here, cheapest first.")
    BR.buyText:SetText(""); BR.buyBtn:SetLabel("Buy"); BR.buyBtn:SetUsable(false, "pick an item"); BR.cancel:SetUsable(false)
    return
  end
  BR.name:SetText(UI.nameOf(row.key))
  local bi = NS.P.info(row.key)
  BR.sub:SetText("Snatch at " .. NS.money(bi.buy) .. "  Goblin's haul " .. NS.money(bi.sell) .. NS.C.grey .. (BR.commodity and "  bought by quantity" or "  bought one auction at a time") .. "|r")
  local d, st = BR.deal(), NS.buy.state
  if st and st.deal ~= d and not bidding then st = nil end
  if st and st.kind == "bid" then
    -- (2.18.0) a bid waiting for Confirm, or on its way
    if st.step == "confirm" then
      BR.buyText:SetText(string.format("Bid %s on this auction", NS.money(st.total)) .. (bl and bl.buyout and (NS.C.grey .. "\nbuyout " .. NS.money(bl.buyout) .. "|r") or ""))
      BR.buyBtn:SetLabel("Confirm bid " .. NS.money(st.total, true)); BR.buyBtn:SetUsable(true); BR.cancel:SetUsable(true)
    else
      BR.buyText:SetText(NS.C.grey .. "bidding...|r"); BR.buyBtn:SetLabel("Bidding..."); BR.buyBtn:SetUsable(false, "waiting for the auction house"); BR.cancel:SetUsable(false)
    end
  elseif not d then
    BR.buyText:SetText(bl and BR.bidNote(bl) or ""); BR.buyBtn:SetLabel("Buy")
    BR.buyBtn:SetUsable(false, bl and bl.bidOnly and "this auction only takes bids: use Bid" or "nothing to buy: only your own are up"); BR.cancel:SetUsable(false)
  elseif not st then
    if d.queue then BR.buyText:SetText(string.format("%d auctions, %s in all", #d.queue, NS.money(d.sum)) .. BR.listNote(row))
    else BR.buyText:SetText(string.format("%d at %s each", d.q, NS.money(d.u)) .. (bl and ("\n" .. BR.bidNote(bl)) or "") .. BR.listNote(row)) end
    BR.buyBtn:SetLabel(d.queue and ("Buy " .. #d.queue) or "Buy"); BR.buyBtn:SetUsable(true); BR.cancel:SetUsable(false)
  elseif st.step == "confirm" and st.queue then
    BR.buyText:SetText(string.format("%d of %d: %s%s", st.i, #st.queue, NS.money(st.total), st.i > 1 and (NS.C.grey .. "  (" .. NS.money(st.spent) .. " spent)|r") or ""))
    BR.buyBtn:SetLabel(string.format("Confirm %d of %d", st.i, #st.queue)); BR.buyBtn:SetUsable(true); BR.cancel:SetUsable(true)
  elseif st.step == "check" then
    BR.buyText:SetText(NS.C.grey .. "checking the price...|r"); BR.buyBtn:SetLabel("Checking..."); BR.buyBtn:SetUsable(false, "waiting for the auction house"); BR.cancel:SetUsable(true)
  elseif st.step == "confirm" then
    BR.buyText:SetText(string.format("%d for %s", st.q, NS.money(st.total)) .. (NS.buy.dearer() and (NS.C.red .. "  price is up|r") or ""))
    BR.buyBtn:SetLabel("Confirm " .. NS.money(st.total, true)); BR.buyBtn:SetUsable(true); BR.cancel:SetUsable(true)
  else
    BR.buyText:SetText(NS.C.grey .. "buying...|r"); BR.buyBtn:SetLabel("Buying..."); BR.buyBtn:SetUsable(false, "waiting for the auction house"); BR.cancel:SetUsable(false)
  end
end
for _, e in ipairs({"LG_BROWSE", "LG_BUY"}) do NS.on(e, function() if UI.current == "browse" then UI.refresh() end end) end
-- (2.18.0) under the price: the auction's next bid, and whether it has bids (yours or someone's)
function BR.bidNote(l)
  return NS.C.grey .. "next bid " .. NS.money(l.minBid) .. (l.myBid and ", yours is highest" or l.bid and ", has bids" or "") .. "|r"
end
-- (2.17.0) Favorites with nothing to show: why
function BR.favEmpty()
  if NS.lists.favCount() == 0 then return "No favorites yet. Pick an item (here, on the Database or with /goblin fav) and click Favorite." end
  if #BR.results > 0 then return "None of your favorites match the qualities" .. (BR.lvlOn() and " and item levels" or "") .. " picked." end
  return "None of your favorites have \"" .. tostring(BR.text or "") .. "\" in their name."
end
-- (2.17.0) the listings panel's Favorite, Add to list and Next item buttons, for the picked item
function BR.listButtons(row)
  local LS = NS.lists
  if not (LS and BR.favBtn) then return end
  local fav = row and LS.isFav(row.key)
  BR.favBtn:SetUsable(row ~= nil, "pick an item first")
  BR.favBtn:SetOn(fav and true or false)
  BR.favBtn.tip = fav and "One of your favorites (Favorites, in the categories). Click to take it off." or "Make it a favorite: it shows under Favorites, in the categories."
  local l = LS.cur()
  BR.listBtn:SetUsable(row ~= nil, "pick an item first")
  BR.listBtn.tip = "Put it on " .. (l and ("the shopping list " .. l.name) or "a new shopping list") .. (BR.commodity and ", How many of it" or "") .. ". Shopping lists picks the list."
  local nxt = l and LS.nextOf(l, row and row.key or LS.sel)
  BR.nextBtn:SetUsable(nxt ~= nil, l and "nothing else left to buy on " .. l.name or "no shopping list yet")
  BR.nextBtn.tip = nxt and ("Next on " .. l.name .. ": " .. UI.nameOf(nxt.key) .. ", " .. LS.left(nxt) .. " to buy.") or nil
end
-- (2.17.0) under the price to pay: how many are left to buy when it's on the current shopping list
function BR.listNote(row)
  local LS = NS.lists
  if not (LS and row) then return "" end
  local it, l = LS.onCur(row.key)
  if not it then return "" end
  local left = LS.left(it)
  return "\n" .. NS.C.grey .. (left > 0 and (left .. " left to buy on " .. l.name) or ("all bought for " .. l.name)) .. "|r"
end
-- (2.17.0) a favorite added or taken off, or a price checked, while Favorites is up: the list follows
NS.on("LG_LISTS", function() if BR.favMode() and BR.list then BR.favSearch(BR.text, true) end end)
