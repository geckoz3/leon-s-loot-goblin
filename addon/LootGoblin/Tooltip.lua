-- Leon's Loot Goblin: prices (and gear's item level, when the game doesn't show it) on item tooltips. Each line can
-- be turned off in Settings > Tooltip lines.
-- The modern client's TooltipDataProcessor adds them to every item tooltip; older clients use OnTooltipSetItem.
-- Hold Shift on a stack in your bags to see the whole stack's worth.
local _, NS = ...
NS = NS or {}
local T = {}
NS.tip = T

-- the lines for an item: {{left, right}, ...}; count = how many (a stack), for the Shift line
function T.lines(id, count)
  local cfg = NS.cfg().tip
  -- (1.2.0) a suffix variant with no price of its own shows every variant's, and says so
  local key = NS.P.keyFor(id) or id
  local any = key ~= id
  local i = NS.P.info(key)
  local out = {}
  local vendor, vfrom = NS.vendor(id)
  vendor = vendor or 0
  -- (2.15.0) two prices: Snatch at (a buy that resells at a good profit) and Goblin's haul (what it really sells for)
  if cfg.value and i.sell then
    local tag = any and " (any suffix)" or ""
    local note = NS.P.note(i)
    if i.buy then table.insert(out, {"Snatch at" .. tag, NS.money(i.buy) .. note}) end
    local right = NS.money(i.sell)
    if count and count > 1 and IsShiftKeyDown and IsShiftKeyDown() then right = right .. NS.C.grey .. "  x" .. count .. " = |r" .. NS.money(i.sell * count) end
    table.insert(out, {"Goblin's haul" .. tag, right .. (i.fromSales and (NS.C.grey .. "  from " .. i.sales .. " sales|r") or note)})
  end
  if cfg.low and i.lo then table.insert(out, {"Lowest now", NS.money(i.lo) .. NS.C.grey .. "  " .. NS.ago(i.seen) .. "|r"}) end
  if cfg.listed and i.q then
    table.insert(out, {"Listed", (i.n and (i.n .. (i.n == 1 and " auction, " or " auctions, ")) or "") .. i.q .. " in all"})
  end
  if cfg.trend and i.trend then table.insert(out, {"Trend", NS.ui.pct(i.trend) .. NS.C.grey .. " this week|r"}) end
  -- (2.16.0) the game's vendor price; the built-in data's, marked, only until the game has told us
  if cfg.vendor and vendor > 0 then table.insert(out, {"Vendor", NS.money(vendor) .. NS.vendorNote(vfrom)}) end
  if cfg.disenchant and NS.db then
    local dv = NS.db.deValue(NS.baseId(id))
    if dv then table.insert(out, {"Disenchant", NS.money(dv)}) end
  end
  if cfg.sales then
    local sold, avg, expired = NS.ledger.itemStats(NS.baseId(id))
    if sold > 0 or expired > 0 then
      table.insert(out, {"Your sales", string.format("%d sold%s%s", sold, avg and (", " .. NS.money(avg, true) .. " each") or "",
        expired > 0 and (", " .. expired .. " back unsold") or "")})
    end
  end
  return out
end
-- (2.14.0) the game's item level line, as a pattern: ITEM_LEVEL ("Item Level %d") with its number as digits
function T.levelPattern()
  local f = rawget(_G, "ITEM_LEVEL")
  if type(f) ~= "string" or not f:find("%d", 1, true) then f = "Item Level %d" end
  f = f:gsub("%%d", "\001"):gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("\001", "%%d+")
  return f
end
-- (2.14.0) does the game's own tooltip already show an item level? Read from the tooltip's data (modern client) or
-- its left-hand lines, so the line is never shown twice
function T.hasLevel(tt, data)
  local pat = T.levelPattern()
  local function has(t) return type(t) == "string" and not NS.issecret(t) and t:find(pat) ~= nil end
  if type(data) == "table" and type(data.lines) == "table" then
    for _, l in ipairs(data.lines) do if type(l) == "table" and has(l.leftText) then return true end end
  end
  local name = tt.GetName and tt:GetName()
  local n = tt.NumLines and tt:NumLines()
  if type(name) == "string" and type(n) == "number" then
    for i = 1, n do
      local fs = rawget(_G, name .. "TextLeft" .. i)
      if fs and fs.GetText and has(fs:GetText()) then return true end
    end
  end
  return false
end
function T.add(tt, id, count, data)
  if not (tt and id) or tt.lgDone == id then return end
  local lines = T.lines(id, count)
  -- (2.14.0) gear's item level first, only when the game's tooltip doesn't show one already
  if NS.cfg().tip.ilvl then
    local l = NS.ilvl(id)
    if l and not T.hasLevel(tt, data) then table.insert(lines, 1, {"Item level", tostring(l)}) end
  end
  if #lines == 0 then return end
  tt.lgDone = id
  local b = NS.C.brand
  for _, l in ipairs(lines) do
    if tt.AddDoubleLine then tt:AddDoubleLine(b .. l[1] .. "|r", l[2], 1, 1, 1, 1, 1, 1) else tt:AddLine(b .. l[1] .. "|r  " .. l[2]) end
  end
  if tt.Show then tt:Show() end
end
-- the stack count of the bag slot the tooltip is for, when it is one
local function stackOf(tt)
  local owner = tt.GetOwner and tt:GetOwner()
  if not (owner and owner.GetID and owner.GetParent) then return nil end
  local bag = owner:GetParent() and owner:GetParent().GetID and owner:GetParent():GetID()
  local info = NS.api("Container", "GetContainerItemInfo")
  local i = bag and NS.V(info, bag, owner:GetID())
  return type(i) == "table" and i.stackCount or nil
end
function T.hook()
  if T.hooked then return end
  local TDP = rawget(_G, "TooltipDataProcessor")
  if TDP and TDP.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TDP.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
      if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
      local id = data and data.id
      if NS.issecret(id) then return end
      local link = data.hyperlink
      if not (type(link) == "string" and not NS.issecret(link)) and tt.GetItem then link = select(2, tt:GetItem()) end
      T.add(tt, (type(link) == "string" and NS.keyOf(link)) or id, stackOf(tt), data)
    end)
    T.hooked = "data"
  else
    for _, tt in ipairs({GameTooltip, ItemRefTooltip}) do
      if tt and tt.HookScript then
        tt:HookScript("OnTooltipSetItem", function(self)
          local _, link = self:GetItem()
          T.add(self, NS.keyOf(link), stackOf(self))
        end)
      end
    end
    T.hooked = "script"
  end
  for _, tt in ipairs({GameTooltip, ItemRefTooltip}) do
    if tt and tt.HookScript then tt:HookScript("OnTooltipCleared", function(self) self.lgDone = nil end) end
  end
end
NS.on("LG_LOGIN", T.hook)
