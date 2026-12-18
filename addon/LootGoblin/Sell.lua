-- Leon's Loot Goblin: selling. The Sell page lists what in your bags can go to the auction house, with its Goblin value
-- and the price it would post at; picking one checks its live listings first. Post posts it (one click, one post: the
-- game only lets a click post) and picks the next item, so a run of clicks empties your bags at the right prices.
-- My auctions lists your auctions, marks the ones someone has undercut, and cancels them one click at a time.
--
-- The posting price (SL.suggest): one step under the lowest other seller (Settings > Undercut), but never under the
-- floor: the higher of Floor% of the Goblin value and what a vendor pays plus the 5% cut. When the lowest is under the
-- floor, the post waits at the full Goblin value instead of racing it down. With no listings it posts at the Goblin
-- value; with no value and no listings there's no price, and you type one.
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
-- (1.5.0) Per-item rules (realm.rules[key]), saved from the Sell panel for this auction house:
--  * fixed: always post at this price each, whatever the market does;
--  * min: post as usual, but never under this price each (it raises the floor);
-- and either way the rule's duration, when it has one.
function SL.rule(key) return key ~= nil and NS.realm().rules[key] or nil end
function SL.setRule(key, mode, price, dur)
  if key == nil then return end
  if not mode then NS.realm().rules[key] = nil else NS.realm().rules[key] = {mode = mode, price = price, dur = dur} end
end
-- returns price each, why (a short reason for the page), and the parts {low, value, vendor, floor}
function SL.suggest(id, live)
  local cfg = NS.cfg()
  local rule = SL.rule(id)
  if rule and rule.mode == "fixed" and rule.price then
    return SL.round(rule.price), "your rule: always " .. NS.money(rule.price, true), {value = NS.P.value(id), low = live or nil, vendor = select(4, NS.item(id)) or 0, floor = rule.price}
  end
  local v = NS.P.value(id)
  local it = NS.P.item(id)
  -- live: the lowest other seller now (false: nobody else is selling); nil: use the last scan
  local low
  if live == false then low = nil elseif live then low = live else low = it and it.lo end
  local vendor = select(4, NS.item(id)) or 0
  local floor = math.max(v and math.floor(v * cfg.floorPct / 100) or 0, math.ceil(vendor / (1 - NS.P.CUT)))
  if rule and rule.mode == "min" and rule.price then floor = math.max(floor, rule.price) end
  local parts = {low = low, value = v, vendor = vendor, floor = floor}
  local p, why
  if low then
    local u = cfg.undercut
    if u == "match" then p = low
    elseif u == "pct1" then p = low * 0.99
    elseif u == "pct5" then p = low * 0.95
    else p = low - 100 end
    why = "under the lowest"
    if p < floor and rule and rule.mode == "min" then p, why = floor, "your rule: never under " .. NS.money(rule.price, true)
    elseif p < floor then
      if v then p, why = v, "lowest is under your floor: waiting at value" else p, why = floor, "at your floor" end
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
  local rule = SL.rule(row.key)
  local dur, loc = (rule and rule.dur) or NS.cfg().duration, SL.loc(row.bag, row.slot)
  if not loc then return nil end
  if SL.isCommodity(loc) then return NS.V(AH("CalculateCommodityDeposit"), row.id, dur, qty) end
  return NS.V(AH("CalculateItemDeposit"), loc, dur, qty)
end
-- post qty of row at unit each. Call from a click: the game only posts on one.
function SL.post(row, qty, unit)
  if not NS.ahOpen then return false, "open the auction house first" end
  if not (row and qty and qty > 0 and unit and unit > 0) then return false, "pick an item, a price and how many" end
  local loc = SL.loc(row.bag, row.slot)
  local valid = AH("IsSellItemValid")
  if not loc or (valid and not NS.V(valid, loc, false)) then return false, "that item isn't in your bags any more, or the auction house won't take it" end
  local rule = SL.rule(row.key)
  local dur = (rule and rule.dur) or NS.cfg().duration
  NS.ledger.pending = {id = row.id, name = (NS.item(row.id)), q = qty, unit = unit, deposit = SL.deposit(row, qty)}
  local ok, err
  if SL.isCommodity(loc) then ok, err = pcall(AH("PostCommodity"), loc, dur, qty, unit)
  else ok, err = pcall(AH("PostItem"), loc, dur, qty, nil, unit) end
  if not ok then NS.ledger.pending = nil; return false, "the game refused the post: " .. tostring(err) end
  return true
end

-- ---------------------------------------------------------------- your auctions
SL.owned = {}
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
      local it = NS.P.item(key) or NS.P.item(id)
      local low = it and it.lo
      local r = {auctionID = a.auctionID, id = id, key = key, q = q, u = unit, low = low, left = a.timeLeftSeconds, sold = a.status == SOLD}
      r.undercut = (not r.sold) and unit and low and low < unit or false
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
  local ok, err = pcall(AH("CancelAuction"), r.auctionID)
  if not ok then NS.ledger.pendingCancel = nil; return false, tostring(err) end
  return true
end
function SL.nextUndercut()
  for _, r in ipairs(SL.owned) do if r.undercut then return r end end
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
    {"In your bags", LW - 236, function(r) return UI.nameOf(r.key) end},
    {"Qty", 40, function(r) return tostring(r.count) end, right = true},
    {"Posts at", 84, function(r) return (r.price and NS.money(r.price) or (NS.C.grey .. "-|r")) .. (SL.rule(r.key) and (NS.C.brand .. "*|r") or "") end, right = true},
    {"Value", 84, function(r) return NS.money(r.v) end, right = true},
  }, 22, function(r) SL.select(r) end)
  SL.list:SetPoint("TOPLEFT")
  local P = UI.section(pf, K, LW + 10, 0, W - LW - 10, H, "Post")
  local PW = W - LW - 10
  SL.icon = K.icon(P, 36); SL.icon:SetPoint("TOPLEFT", 14, -40)
  SL.name = K.text(P, 13, C.text, K.BOLD); SL.name:SetPoint("TOPLEFT", 60, -42); SL.name:SetWidth(PW - 74)
  SL.have = K.text(P, 11, C.mute); SL.have:SetPoint("TOPLEFT", 60, -60)
  SL.lines = {}
  local L = {{"value", "Goblin value"}, {"low", "Lowest other seller"}, {"vendor", "A vendor pays"}, {"floor", "Your floor"}}
  for i, x in ipairs(L) do
    local l = K.text(P, 12, C.mute); l:SetPoint("TOPLEFT", 14, -92 - (i - 1) * 20); l:SetText(x[2])
    local v = K.text(P, 12, C.text); v:SetPoint("TOPRIGHT", -14, -92 - (i - 1) * 20); v:SetJustifyH("RIGHT"); v:SetWidth(PW - 150)
    SL.lines[x[1]] = v
  end
  SL.why = K.text(P, 11, C.line); SL.why:SetPoint("TOPLEFT", 14, -176); SL.why:SetWidth(PW - 28); SL.why:SetWordWrap(true)
  local function box(label, y, w)
    local l = K.label(P, label); l:SetPoint("TOPLEFT", 14, y)
    local holder = CreateFrame("Frame", nil, P); holder:SetSize(w, 26); holder:SetPoint("TOPLEFT", 14, y - 14)
    K.dress(holder, C.deep, 1, C.edge, 8)
    local e = CreateFrame("EditBox", nil, holder)
    e:SetPoint("TOPLEFT", 8, -2); e:SetPoint("BOTTOMRIGHT", -8, 2)
    e:SetFont(K.FONT, 13, ""); e:SetAutoFocus(false)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return e
  end
  SL.priceBox = box("Price each", -214, PW - 28)
  SL.qtyBox = box("How many", -264, 90)
  SL.priceBox:SetScript("OnTextChanged", function(_, user) if user then SL.dep() end end)
  SL.qtyBox:SetScript("OnTextChanged", function(_, user) if user then SL.dep() end end)
  SL.durSeg = K.seg(P, {{1, "12 h"}, {2, "24 h"}, {3, "48 h"}}, function() local r = SL.sel and SL.rule(SL.sel.key); return (r and r.dur) or NS.cfg().duration end,
    function(v) local r = SL.sel and SL.rule(SL.sel.key); if r then r.dur = v else NS.cfg().duration = v end; SL.dep() end, 56)
  SL.durSeg:SetPoint("TOPLEFT", 120, -278)
  SL.depText = K.text(P, 11, C.mute); SL.depText:SetPoint("TOPLEFT", 14, -314); SL.depText:SetWidth(PW - 28)
  SL.postBtn = K.button(P, "Post", PW - 28, 34, true)
  SL.postBtn:SetPoint("TOPLEFT", 14, -338)
  SL.postBtn.tip = "Posts this item, then picks the next one. One click, one post."
  SL.postBtn:SetScript("OnClick", function()
    local r = SL.sel
    local ok, why = SL.post(r, tonumber(SL.qtyBox:GetText() or ""), NS.parseMoney(SL.priceBox:GetText()))
    if not ok then NS.say(why); return end
  end)
  local hint = K.text(P, 10, C.mute); hint:SetPoint("TOPLEFT", 14, -380); hint:SetWidth(PW - 28); hint:SetWordWrap(true)
  hint:SetText("Prices: type 12g 34s, 250s or 3.5 (gold). Undercut, floor and duration live in Settings.")
  -- (1.5.0) a rule for this item: the price in the box, always (Fixed) or as the least (Never under); Forget clears it
  local rl = K.label(P, "Rule for this item"); rl:SetPoint("TOPLEFT", 14, -410)
  SL.ruleText = K.text(P, 11, C.mute); SL.ruleText:SetPoint("TOPLEFT", 14, -426); SL.ruleText:SetWidth(PW - 28)
  local bw = math.floor((PW - 28 - 12) / 3)
  local function ruleBtn(txt, i, tip, fn)
    local b = K.button(P, txt, bw, 26); b:SetPoint("TOPLEFT", 14 + (i - 1) * (bw + 6), -446); b.tip = tip
    b:SetScript("OnClick", function() if SL.sel then fn(SL.sel); SL.refresh() end end)
    return b
  end
  SL.ruleFixed = ruleBtn("Fixed price", 1, "Always post this item at the price in the box, whatever the market does.", function(r)
    local p = NS.parseMoney(SL.priceBox:GetText()); if not p then NS.say("type a price first"); return end
    SL.setRule(r.key, "fixed", p, NS.cfg().duration); NS.say("rule saved: " .. (NS.item(r.key)) .. " always at " .. NS.money(p, true)) end)
  SL.ruleMin = ruleBtn("Never under", 2, "Post as usual, but never under the price in the box.", function(r)
    local p = NS.parseMoney(SL.priceBox:GetText()); if not p then NS.say("type a price first"); return end
    SL.setRule(r.key, "min", p, NS.cfg().duration); NS.say("rule saved: " .. (NS.item(r.key)) .. " never under " .. NS.money(p, true)) end)
  SL.ruleForget = ruleBtn("Forget", 3, "Back to your Settings for this item.", function(r) SL.setRule(r.key, nil) end)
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
  SL.lines.value:SetText(NS.money(parts.value))
  local it = NS.P.item(r.key)
  local lowTxt = r.checking and "checking..." or (live and (NS.money(live) .. "  " .. NS.C.grey .. "live|r"))
    or (r.live == false and "nobody else") or (parts.low and (NS.money(parts.low) .. "  " .. NS.C.grey .. NS.ago(it and it.seen) .. "|r")) or "not seen"
  SL.lines.low:SetText(lowTxt)
  SL.lines.vendor:SetText(NS.money(parts.vendor))
  SL.lines.floor:SetText(NS.money(parts.floor))
  SL.why:SetText(why or "")
  if reprice then
    SL.priceBox:SetText(price and NS.money(price, true) or "")
    SL.qtyBox:SetText(tostring(r.count))
  end
  SL.durSeg:Sync()
  local rule = SL.rule(r.key)
  SL.ruleText:SetText(rule and ((rule.mode == "fixed" and "Always " or "Never under ") .. NS.money(rule.price) .. ", " .. ({"12 h", "24 h", "48 h"})[rule.dur or NS.cfg().duration]) or "None: your Settings decide.")
  SL.ruleForget:SetUsable(rule ~= nil, "no rule for this item")
  SL.dep()
end
function SL.dep()
  local r = SL.sel
  if not (r and SL.depText) then return end
  local qty = tonumber(SL.qtyBox:GetText() or "") or 0
  local unit = NS.parseMoney(SL.priceBox:GetText())
  local d = NS.ahOpen and qty > 0 and SL.deposit(r, qty)
  local parts = {}
  if unit and qty > 0 then table.insert(parts, "Total " .. NS.money(unit * qty) .. ", you get " .. NS.money(math.floor(unit * qty * (1 - NS.P.CUT))) .. " after the cut") end
  if d then table.insert(parts, "deposit " .. NS.money(d)) end
  SL.depText:SetText(table.concat(parts, "; "))
end
for _, e in ipairs({"BAG_UPDATE_DELAYED", "AUCTION_HOUSE_SHOW"}) do
  NS.on(e, function() if UI.current == "sell" then UI.refresh() end end)
end

-- ---------------------------------------------------------------- My auctions page
UI.addPage("auctions", "My auctions", function(pf, K)
  local W, H = UI.BW, UI.BH
  local top = UI.section(pf, K, 0, 0, W, 84, "My auctions", "Undercut: another seller asks less than you, at your last scan. Cancel takes one auction back per click.")
  SL.cancelNext = K.button(top, "Cancel next undercut", 170, 26, true)
  SL.cancelNext:SetPoint("TOPRIGHT", -14, -12)
  SL.cancelNext:SetScript("OnClick", function()
    local ok, why = SL.cancel(SL.nextUndercut()); if not ok then NS.say(why) end
  end)
  local rf = K.button(top, "Refresh", 90, 26)
  rf:SetPoint("RIGHT", SL.cancelNext, "LEFT", -8, 0)
  rf:SetScript("OnClick", function() if not SL.queryOwned() then NS.say("open the auction house first") end end)
  SL.ownList = K.list(pf, W, H - 94, {
    {"", 26, function(r) return r.id end, icon = true},
    {"Item", W - 556, function(r) return UI.nameOf(r.key) end},
    {"Qty", 40, function(r) return tostring(r.q) end, right = true},
    {"Yours each", 96, function(r) return NS.money(r.u) end, right = true},
    {"Lowest other", 100, function(r) return NS.money(r.low) end, right = true},
    {"", 96, function(r) return r.sold and (NS.C.green .. "sold|r") or r.undercut and (NS.C.red .. "undercut|r") or (NS.C.grey .. time(r.left) .. "|r") end, right = true},
    {"", 84, nil, button = "Cancel", click = function(r) local ok, why = SL.cancel(r); if not ok then NS.say(why) end end,
      usable = function(r) if r.sold then return false, "already sold" end return NS.ahOpen, "open the auction house first" end},
  })
  SL.ownList:SetPoint("TOPLEFT", 0, -94)
end, function()
  if NS.ahOpen and not SL.askedOwned then SL.askedOwned = true; SL.queryOwned() end
  SL.readOwned()
  SL.ownList:SetData(SL.owned, NS.ahOpen and "No auctions up." or "Open the auction house to see your auctions.")
  local nx = SL.nextUndercut()
  SL.cancelNext:SetUsable(NS.ahOpen and nx ~= nil, not NS.ahOpen and "open the auction house first" or "nothing is undercut")
end, "sell")
NS.on("LG_OWNED", function() if UI.current == "auctions" then UI.refresh() end end)
NS.on("AUCTION_HOUSE_CLOSED", function() SL.askedOwned = nil end)
