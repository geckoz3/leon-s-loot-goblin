-- Leon's Loot Goblin: prices on item tooltips. Each line can be turned off in Settings > Tooltip lines.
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
  local vendor = select(4, NS.item(id)) or 0
  -- (2.13.0) two prices: Buy at (the price it drops to on a cheap day) and Sell at (what it really sells for)
  if cfg.value and i.sell then
    local tag = any and " (any suffix)" or ""
    local note = NS.P.note(i)
    if i.buy then table.insert(out, {"Buy at" .. tag, NS.money(i.buy) .. note}) end
    local right = NS.money(i.sell)
    if count and count > 1 and IsShiftKeyDown and IsShiftKeyDown() then right = right .. NS.C.grey .. "  x" .. count .. " = |r" .. NS.money(i.sell * count) end
    table.insert(out, {"Sell at" .. tag, right .. (i.fromSales and (NS.C.grey .. "  from " .. i.sales .. " sales|r") or note)})
  end
  if cfg.low and i.lo then table.insert(out, {"Lowest now", NS.money(i.lo) .. NS.C.grey .. "  " .. NS.ago(i.seen) .. "|r"}) end
  if cfg.listed and i.q then
    table.insert(out, {"Listed", (i.n and (i.n .. (i.n == 1 and " auction, " or " auctions, ")) or "") .. i.q .. " in all"})
  end
  if cfg.trend and i.trend then table.insert(out, {"Trend", NS.ui.pct(i.trend) .. NS.C.grey .. " this week|r"}) end
  if cfg.vendor and vendor > 0 then table.insert(out, {"Vendor", NS.money(vendor)}) end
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
function T.add(tt, id, count)
  if not (tt and id) or tt.lgDone == id then return end
  local lines = T.lines(id, count)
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
      T.add(tt, (type(link) == "string" and NS.keyOf(link)) or id, stackOf(tt))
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
