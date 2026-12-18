-- Leon's Loot Goblin: the Ledger. What you sold, bought, posted, cancelled and what came back unsold, per auction house.
--  * Sold and Bought come from the auction house's mail (the invoice the game attaches), read when the mailbox opens
--    or changes. A mail is counted once: its key is the invoice and roughly when it was sent.
--  * Expired and Cancelled come from those mails' subjects (the game's own "Auction expired: %s" wording).
--  * Posted is recorded when the auction house confirms an auction this addon posted (Sell page).
-- realm.ledger = {{t, kind, id, name, q, total, fee, who}, ...} newest last, 2000 at most.
local _, NS = ...
NS = NS or {}
local L = {MAX = 2000, MAILDAYS = 30}
NS.ledger = L
L.KINDS = {sold = "Sold", bought = "Bought", posted = "Posted", cancelled = "Cancelled", expired = "Expired"}

function L.add(kind, id, name, q, total, fee, who, t)
  local list = NS.realm().ledger
  table.insert(list, {t = t or NS.now(), kind = kind, id = id, name = name, q = q or 1, total = total or 0, fee = fee or 0, who = who})
  while #list > L.MAX do table.remove(list, 1) end
  NS.emit("LG_LEDGER")
end

-- ---------------------------------------------------------------- mail
-- the game's subject lines as patterns: "Auction expired: %s" -> "^Auction expired: (.+)$"
local function pat(fmt)
  if type(fmt) ~= "string" then return nil end
  local p = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)")
  return "^" .. p .. "$"
end
function L.patterns()
  return {expired = pat(rawget(_G, "AUCTION_EXPIRED_MAIL_SUBJECT") or "Auction expired: %s"),
    cancelled = pat(rawget(_G, "AUCTION_REMOVED_MAIL_SUBJECT") or "Auction cancelled: %s")}
end
local function idByName(name)
  local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  return NS.V(f, name)
end
-- one mail: returns the record it makes (kind, id, name, q, total, fee, who) and its key, or nil
function L.readMail(i)
  local _, _, sender, subject, money, _, daysLeft = NS.V(GetInboxHeaderInfo, i)
  if not subject then return nil end
  local sent = NS.now() - (L.MAILDAYS - (daysLeft or L.MAILDAYS)) * 86400
  local bucket = math.floor(sent / 7200)
  local typ, itemName, player, bid, _, deposit, cut, _, _, _, count = NS.V(GetInboxInvoiceInfo, i)
  if typ == "seller" or typ == "buyer" then
    local kind = typ == "seller" and "sold" or "bought"
    local key = table.concat({kind, tostring(itemName), tostring(player), tostring(bid), tostring(count), bucket}, "|")
    return {kind, idByName(itemName), itemName, count or 1, bid or 0, typ == "seller" and (cut or 0) or 0, player, sent}, key
  end
  local P = L.patterns()
  for kind, p in pairs(P) do
    local name = p and subject:match(p)
    if name then
      local key = table.concat({kind, name, tostring(sender), bucket}, "|")
      return {kind, idByName(name), name, 1, 0, 0, nil, sent}, key
    end
  end
  return nil
end
function L.scanMail()
  local n = NS.V(GetInboxNumItems) or 0
  local seen = NS.realm().seen
  local added = 0
  for i = 1, n do
    local rec, key = L.readMail(i)
    if rec and not seen[key] then
      seen[key] = rec[8]
      L.add(rec[1], rec[2], rec[3], rec[4], rec[5], rec[6], rec[7], rec[8])
      added = added + 1
    end
  end
  -- keys of mails long gone
  local cut = NS.now() - (L.MAILDAYS + 5) * 86400
  for k, t in pairs(seen) do if type(t) ~= "number" or t < cut then seen[k] = nil end end
  return added
end
NS.on("MAIL_INBOX_UPDATE", function() L.scanMail() end)

-- ---------------------------------------------------------------- posts and cancels from this addon
-- Sell.lua sets L.pending before it posts; the game's confirmation turns it into a Posted line
NS.on("AUCTION_HOUSE_AUCTION_CREATED", function()
  local p = L.pending
  if not p then return end
  L.pending = nil
  L.add("posted", p.id, p.name, p.q, p.unit * p.q, p.deposit or 0)
end)
NS.on("AUCTION_CANCELED", function()
  local p = L.pendingCancel
  if not p then return end
  L.pendingCancel = nil
  L.add("cancelled", p.id, p.name, p.q, 0, 0)
end)

-- ---------------------------------------------------------------- sums
-- the last `days` days: income (sales after the cut), spent, cut, deposits, sold/bought/expired counts, net
function L.sum(days)
  local from = NS.now() - (days or 7) * 86400
  local s = {income = 0, spent = 0, cut = 0, deposits = 0, sold = 0, bought = 0, expired = 0, cancelled = 0, posted = 0}
  for _, r in ipairs(NS.realm().ledger) do
    if r.t >= from then
      if r.kind == "sold" then s.income = s.income + r.total - r.fee; s.cut = s.cut + r.fee; s.sold = s.sold + r.q
      elseif r.kind == "bought" then s.spent = s.spent + r.total; s.bought = s.bought + r.q
      elseif r.kind == "posted" then s.deposits = s.deposits + r.fee; s.posted = s.posted + r.q
      elseif r.kind == "expired" then s.expired = s.expired + r.q
      elseif r.kind == "cancelled" then s.cancelled = s.cancelled + r.q end
    end
  end
  s.net = s.income - s.spent
  return s
end
-- your history with one item: how many sold and their average price each, how many came back unsold
function L.itemStats(id)
  local sold, total, expired = 0, 0, 0
  for _, r in ipairs(NS.realm().ledger) do
    if r.id == id then
      if r.kind == "sold" then sold = sold + r.q; total = total + r.total
      elseif r.kind == "expired" then expired = expired + r.q end
    end
  end
  return sold, sold > 0 and math.floor(total / sold + 0.5) or nil, expired
end
