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
  -- (2.13.0) your own sales count towards Goblin's haul (what the item really sells for)
  q = tonumber(q) or 1
  if kind == "sold" and type(id) == "number" and q > 0 and (tonumber(total) or 0) > 0 and NS.P and NS.P.sale then
    NS.P.sale(id, total / q, q, t)
  end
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
-- (2.0.3) an item's id from its name: the game knows only items it has loaded, so the built-in data answers the rest
-- (mail gives names, not ids: without this, most Ledger lines had no icon)
local function idByName(name)
  if type(name) ~= "string" or name == "" then return nil end
  local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  return NS.V(f, name) or (NS.db and NS.db.idByName and NS.db.idByName(name))
end
L.idByName = idByName
-- one mail: returns the record it makes {kind, id, name, q, total, fee, who, sent} and its signature (what the same mail
-- always gives: kind, item, amount, how many), or nil
function L.readMail(i)
  local _, _, sender, subject, money, _, daysLeft = NS.V(GetInboxHeaderInfo, i)
  if not subject then return nil end
  local sent = NS.now() - (L.MAILDAYS - (daysLeft or L.MAILDAYS)) * 86400
  local typ, itemName, player, bid, _, deposit, cut, _, _, _, count = NS.V(GetInboxInvoiceInfo, i)
  if (typ == "seller" or typ == "buyer") and itemName then
    local kind = typ == "seller" and "sold" or "bought"
    return {kind, idByName(itemName), itemName, count or 1, bid or 0, typ == "seller" and (cut or 0) or 0, player, sent},
      L.sig(kind, itemName, bid or 0, count or 1)
  end
  local P = L.patterns()
  for kind, p in pairs(P) do
    local name = p and subject:match(p)
    if name then return {kind, idByName(name), name, 1, 0, 0, nil, sent}, L.sig(kind, name, 0, 1) end
  end
  return nil
end
function L.sig(kind, name, total, q) return table.concat({kind, tostring(name), tostring(total), tostring(q)}, "|") end
-- (2.0.3) A mail is matched to one already counted by its signature and when it was sent (within 30 minutes), one to
-- one: re-reading the mailbox adds nothing, and two identical sales are two mails, so both count. Before, the buyer's
-- name was part of a mail's key, and the game sometimes gives it only on a second look, so sales were counted twice.
L.NEAR = 1800
function L.scanMail()
  local n = NS.V(GetInboxNumItems) or 0
  local seen = NS.realm().seen
  local used, added = {}, 0
  for i = 1, n do
    local rec, sig = L.readMail(i)
    if rec then
      local had = type(seen[sig]) == "table" and seen[sig] or {}
      seen[sig] = had
      used[sig] = used[sig] or {}
      local match
      for k, t in ipairs(had) do
        if not used[sig][k] and math.abs(t - rec[8]) <= L.NEAR then match = k; break end
      end
      if match then used[sig][match] = true
      else
        table.insert(had, rec[8]); used[sig][#had] = true
        L.add(rec[1], rec[2], rec[3], rec[4], rec[5], rec[6], rec[7], rec[8])
        added = added + 1
      end
    end
  end
  -- mails long gone
  local cut = NS.now() - (L.MAILDAYS + 5) * 86400
  for k, list in pairs(seen) do
    if type(list) ~= "table" then seen[k] = nil
    else
      for x = #list, 1, -1 do if list[x] < cut then table.remove(list, x) end end
      if #list == 0 then seen[k] = nil end
    end
  end
  return added
end
-- (2.0.3) once: Ledger lines counted twice from the same mail are removed, item ids are filled in from names, and the
-- mails already counted are remembered the new way, so nothing is counted again
function L.repair()
  local r = NS.realm()
  if r.ledgerV2 then return 0 end
  local list, keep, removed = r.ledger, {}, 0
  local mailKind = {sold = true, bought = true, expired = true, cancelled = true}
  for _, x in ipairs(list) do
    local dup = false
    if mailKind[x.kind] then
      for _, y in ipairs(keep) do
        if y.kind == x.kind and y.name == x.name and y.total == x.total and y.q == x.q and math.abs(y.t - x.t) <= 300 then dup = true; break end
      end
    end
    if dup then removed = removed + 1 else table.insert(keep, x) end
  end
  r.ledger = keep
  r.seen = {}
  local cut = NS.now() - (L.MAILDAYS + 5) * 86400
  for _, x in ipairs(keep) do
    if not x.id and x.name then x.id = idByName(x.name) end
    if mailKind[x.kind] and x.t >= cut then
      local sig = L.sig(x.kind, x.name, x.total, x.q)
      r.seen[sig] = r.seen[sig] or {}
      table.insert(r.seen[sig], x.t)
    end
  end
  r.ledgerV2 = true
  return removed
end
NS.on("LG_LOGIN", function() L.repair() end)
NS.on("MAIL_INBOX_UPDATE", function() L.scanMail() end)

-- ---------------------------------------------------------------- posts and cancels from this addon
-- Sell.lua sets L.pending before it posts; the game's confirmation turns it into a Posted line
NS.on("AUCTION_HOUSE_AUCTION_CREATED", function()
  local p = L.pending
  if not p then return end
  L.pending = nil
  L.add("posted", p.id, p.name, p.q, p.unit * p.q, p.deposit or 0)
  L.sayPosted(p)
end)

-- ---------------------------------------------------------------- (2.8.0) posts and sales in chat
-- A post: its fees (the deposit, kept only if it doesn't sell, and the auction house's 5% cut) and what you'd make if
-- it all sells. A sale: the game's "A buyer has been found for your auction of X." gets a line with what you'll get
-- after the cut, from your auction's price (the exact amount comes with the auction house's mail), and the session's
-- running total. Settings > "Posts and sales in chat" turns both off.
L.session = 0
function L.sayPosted(p)
  if NS.cfg().chat == false then return end
  local gross = p.unit * p.q
  local cut = math.floor(gross * NS.P.CUT + 0.5)
  local dep = p.deposit or 0
  -- (2.18.0) a starting bid: bids open there (with no buyout, the price is the starting bid)
  local bid = p.bid and (p.bidOnly and (", bids only, from " .. NS.money(p.bid)) or (", bids from " .. NS.money(p.bid))) or ""
  NS.say(string.format("posted %s%s at %s%s%s. Fees: deposit %s (back if it sells) and the 5%% cut %s. If it sells you make %s.",
    p.q > 1 and (p.q .. " ") or "", p.name or "?", NS.money(p.unit), p.q > 1 and " each" or "", bid,
    NS.money(dep), NS.money(cut), NS.money(gross - cut)))
end
-- the game's sold message as a pattern: "A buyer has been found for your auction of (.+)%."
function L.soldPattern()
  local s = rawget(_G, "ERR_AUCTION_SOLD_S")
  if type(s) ~= "string" then return nil end
  s = s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)")
  return "^" .. s .. "$"
end
-- what a sale of name is worth: your auction of it (My auctions, newest look) or your last post of it here
function L.soldWhat(name)
  for _, r in ipairs((NS.sell and NS.sell.owned) or {}) do
    if not r.sold and r.u and NS.item(r.id) == name then return r.u, r.q end
  end
  local list = NS.realm().ledger
  for i = #list, 1, -1 do
    local r = list[i]
    if r.kind == "posted" and r.name == name and r.q and r.q > 0 then return math.floor(r.total / r.q + 0.5), r.q end
  end
end
function L.saySold(name)
  if NS.cfg().chat == false then return end
  local unit, q = L.soldWhat(name)
  if not unit then
    NS.say(string.format("sold %s. What you get comes with the auction house's mail.", name))
    return
  end
  local gross = unit * (q or 1)
  local net = gross - math.floor(gross * NS.P.CUT + 0.5)
  L.session = L.session + net
  if (q or 1) > 1 then
    NS.say(string.format("sold %s (your %d at %s each): up to %s after the 5%% cut, by mail. This session: %s.", name, q, NS.money(unit), NS.money(net), NS.money(L.session)))
  else
    NS.say(string.format("sold %s for %s: %s after the 5%% cut, by mail. This session: %s.", name, NS.money(unit), NS.money(net), NS.money(L.session)))
  end
end
NS.on("CHAT_MSG_SYSTEM", function(msg)
  local pat = L.soldPattern()
  local name = pat and type(msg) == "string" and msg:match(pat)
  if not name then return end
  name = name:match("|h%[(.-)%]|h") or name
  L.saySold(name)
  if NS.ahOpen and NS.sell then NS.sell.queryOwned() end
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
-- (2.3.0) the last `days` days, oldest first: sales after the cut and buys each day (nil on days with neither)
function L.daily(days)
  local ds, labels, hourly = NS.P.slots(days)
  local at = {}
  for i, d in ipairs(ds) do at[d] = i end
  local income, spent = {}, {}
  for _, r in ipairs(NS.realm().ledger) do
    local i = at[hourly and math.floor(r.t / 3600) or NS.day(r.t)]
    if i then
      if r.kind == "sold" then income[i] = (income[i] or 0) + r.total - r.fee
      elseif r.kind == "bought" then spent[i] = (spent[i] or 0) + r.total end
    end
  end
  for i = 1, #ds do
    if income[i] or spent[i] then income[i], spent[i] = income[i] or 0, spent[i] or 0 end
  end
  return income, spent, labels
end
-- (2.9.0) the same range in detail: by[slot] = {{kind, name, id, q, amount}, ...} (sales after the cut), and per item
-- {key = id or name, id, name, soldQ, sold (after the cut), boughtQ, spent, net}, biggest first, plus totals
function L.detail(days)
  local ds, labels, hourly = NS.P.slots(days)
  local at = {}
  for i, d in ipairs(ds) do at[d] = i end
  local by, items, list = {}, {}, {}
  local tot = {sold = 0, spent = 0, sales = 0, buys = 0}
  for _, r in ipairs(NS.realm().ledger) do
    local i = at[hourly and math.floor(r.t / 3600) or NS.day(r.t)]
    if i and (r.kind == "sold" or r.kind == "bought") then
      local amount = r.kind == "sold" and (r.total - r.fee) or r.total
      by[i] = by[i] or {}
      table.insert(by[i], {r.kind, r.name, r.id, r.q, amount})
      local k = r.id or r.name
      local it = items[k]
      if not it then it = {key = k, id = r.id, name = r.name, soldQ = 0, sold = 0, boughtQ = 0, spent = 0}; items[k] = it; table.insert(list, it) end
      if r.kind == "sold" then it.soldQ, it.sold = it.soldQ + (r.q or 1), it.sold + amount; tot.sold, tot.sales = tot.sold + amount, tot.sales + 1
      else it.boughtQ, it.spent = it.boughtQ + (r.q or 1), it.spent + amount; tot.spent, tot.buys = tot.spent + amount, tot.buys + 1 end
    end
  end
  for _, it in ipairs(list) do it.net = it.sold - it.spent end
  table.sort(list, function(a, b) return math.abs(a.net) > math.abs(b.net) end)
  return by, list, tot, labels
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

-- ---------------------------------------------------------------- (2.21.0) mail pickup
-- Take auction mail: at the mailbox, one click takes the gold and items out of every auction house mail (sales,
-- outbid refunds, expired, cancelled and won auctions), one mail at a time, newest index first so the ones left keep
-- their place. Each mail is read into the Ledger first. Mail from players, and mail with cash on delivery, is left
-- alone; it stops when your bags are full. The button sits on the game's mailbox, on the Ledger page, and /goblin mail.
local MP = {}
L.pickup = MP
local function subjectPat(name, fallback) return pat(rawget(_G, name) or fallback) end
function MP.patterns()
  return {pat(rawget(_G, "AUCTION_EXPIRED_MAIL_SUBJECT") or "Auction expired: %s"),
    pat(rawget(_G, "AUCTION_REMOVED_MAIL_SUBJECT") or "Auction cancelled: %s"),
    subjectPat("AUCTION_OUTBID_MAIL_SUBJECT", "Outbid on %s"),
    subjectPat("AUCTION_WON_MAIL_SUBJECT", "Auction won: %s"),
    subjectPat("AUCTION_SOLD_MAIL_SUBJECT", "Auction successful: %s")}
end
-- is mail i from the auction house? (its invoice, or a subject in the game's auction wording) and what's in it
function MP.read(i)
  local _, _, sender, subject, money, cod, _, hasItem = NS.V(GetInboxHeaderInfo, i)
  if not subject then return nil end
  local typ = NS.V(rawget(_G, "GetInboxInvoiceInfo"), i)
  local ah = typ == "seller" or typ == "buyer"
  if not ah then for _, p in ipairs(MP.patterns()) do if p and subject:match(p) then ah = true; break end end end
  if not ah or (tonumber(cod) or 0) > 0 then return nil end
  return {i = i, money = tonumber(money) or 0, items = tonumber(hasItem) or (hasItem and 1 or 0), subject = subject}
end
-- every auction house mail with something left in it
function MP.list()
  local out = {}
  for i = 1, NS.V(GetInboxNumItems) or 0 do
    local m = MP.read(i)
    if m and (m.money > 0 or m.items > 0) then table.insert(out, m) end
  end
  return out
end
function MP.sums()
  local money, items = 0, 0
  local list = MP.list()
  for _, m in ipairs(list) do money, items = money + m.money, items + m.items end
  return #list, money, items
end
function MP.freeSlots()
  local f = NS.api("Container", "GetContainerNumFreeSlots") or rawget(_G, "GetContainerNumFreeSlots")
  if not f then return 99 end
  local n = 0
  for bag = 0, (NUM_BAG_SLOTS or 4) do n = n + (tonumber((NS.V(f, bag))) or 0) end
  return n
end
-- the first attachment still in mail i
function MP.attachment(i)
  local max = rawget(_G, "ATTACHMENTS_MAX_RECEIVE") or 16
  for a = 1, max do
    local name = NS.V(rawget(_G, "GetInboxItem"), i, a)
    if name then return a end
  end
  return nil
end
function MP.start()
  if not MP.open then return false, "open your mailbox first" end
  if MP.Q then return false, "already taking the mail" end
  if not (rawget(_G, "TakeInboxMoney") and rawget(_G, "TakeInboxItem")) then return false, "this client can't take mail for an addon" end
  L.scanMail()
  if #MP.list() == 0 then return false, "no auction house mail with gold or items in it" end
  MP.Q = {money = 0, items = 0, mails = {}, tries = {}}
  NS.emit("LG_MAIL")
  MP.step()
  return true
end
function MP.stop(why)
  local q = MP.Q
  if not q then return end
  MP.Q = nil
  local n = 0
  for _ in pairs(q.mails) do n = n + 1 end
  NS.say(string.format("mail: took %s and %d %s from %d auction house %s%s.", NS.money(q.money), q.items, q.items == 1 and "item" or "items",
    n, n == 1 and "mail" or "mails", why and (" (" .. why .. ")") or ""))
  NS.emit("LG_MAIL")
end
-- one action: the gold of the last auction mail, else one of its items. The next step waits for the mailbox to change
-- (or a second).
function MP.step()
  local q = MP.Q
  if not q then return end
  if not MP.open then return MP.stop("the mailbox closed") end
  local list = MP.list()
  local m
  for k = #list, 1, -1 do
    local x = list[k]
    local sig = x.subject .. "|" .. x.money .. "|" .. x.items
    if (q.tries[sig] or 0) < 3 then m = x; q.cur = sig; q.tries[sig] = (q.tries[sig] or 0) + 1; break end
  end
  if not m then return MP.stop() end
  local ok
  if m.money > 0 then
    ok = pcall(TakeInboxMoney, m.i)
    if ok then q.money = q.money + m.money end
  else
    if MP.freeSlots() == 0 then return MP.stop("your bags are full") end
    local a = MP.attachment(m.i)
    if a then
      ok = pcall(TakeInboxItem, m.i, a)
      if ok then q.items = q.items + 1 end
    end
  end
  q.mails[m.subject .. "|" .. m.i] = true
  local token = {}
  q.token = token
  NS.later(1, function() if MP.Q == q and q.token == token then q.token = nil; MP.step() end end)
  NS.emit("LG_MAIL")
end
NS.on("MAIL_INBOX_UPDATE", function()
  local q = MP.Q
  if q and q.token then q.token = nil; NS.later(0.3, MP.step) end
  NS.emit("LG_MAIL")
end)
NS.on("MAIL_SHOW", function() MP.open = true; MP.button(); NS.emit("LG_MAIL") end)
NS.on("MAIL_CLOSED", function() MP.open = false; if MP.Q then MP.stop("the mailbox closed") end; NS.emit("LG_MAIL") end)
-- the button on the game's mailbox (its inbox), made the first time the mailbox opens
function MP.button()
  local inbox = rawget(_G, "InboxFrame") or rawget(_G, "MailFrame")
  if MP.btn or not inbox or not NS.makeKit then MP.sync(); return end
  local K = NS.makeKit()
  local b = K.button(inbox, "Take auction mail", 150, 24, true)
  -- (2.21.1) on the tab row under the mailbox, right of Send Mail, so it covers none of the mail list
  local tab = rawget(_G, "MailFrameTab2")
  if tab then b:SetPoint("LEFT", tab, "RIGHT", 6, 0)
  else b:SetPoint("TOPRIGHT", rawget(_G, "MailFrame") or inbox, "BOTTOMRIGHT", 0, -4) end
  b:SetFrameStrata("HIGH")
  b:SetScript("OnClick", function() local ok, why = MP.start(); if not ok then NS.say(why) end end)
  MP.btn = b
  MP.sync()
end
-- the buttons' labels: how much gold and how many items wait, or how far it's got
function MP.sync()
  local q = MP.Q
  local n, money, items = 0, 0, 0
  if MP.open then n, money, items = MP.sums() end
  local label = q and "Taking..." or (n > 0 and ("Take " .. NS.money(money, true) .. (items > 0 and (" + " .. items) or "")) or "Take auction mail")
  local tip = string.format("Takes the gold and items out of every auction house mail: sales, outbid bids, expired, cancelled and won auctions. Mail from players is left alone.%s",
    n > 0 and string.format("\n%d auction mails: %s and %d items.", n, NS.money(money), items) or "")
  for _, b in ipairs({MP.btn, MP.ledBtn}) do
    if b then
      b:SetLabel(label); b.tip = tip
      b:SetUsable(MP.open and not q and n > 0, not MP.open and "open your mailbox first" or q and "taking the mail now" or "no auction mail with gold or items in it")
    end
  end
end
NS.on("LG_MAIL", function() MP.sync() end)
