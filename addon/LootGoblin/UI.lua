-- Leon's Loot Goblin: the window (/goblin). Header with the scan buttons, a status line, the sidebar and the pages:
-- Overview, Deals, Sell, My auctions, Ledger, Guide, Settings. Sell and My auctions are built in Sell.lua.
-- It opens beside the auction house when that opens (Settings > Open with the auction house), and on its own with
-- /goblin anywhere (prices, ledger and settings work away from the auction house; scanning and posting don't).
-- Built once at login, inside pcall: a failure is kept in NS.uiError and said in chat, and the rest keeps working.
local _, NS = ...
NS = NS or {}
local UI = {pages = {}, order = {}, W = 1000, H = 620, SIDE = 168, HEAD = 56}
NS.ui = UI

-- pages register here: key, sidebar name, build(frame, kit), refresh(); Sell.lua adds its two the same way
function UI.addPage(key, name, build, refresh, after)
  UI.pages[key] = {key = key, name = name, build = build, refresh = refresh}
  local at = #UI.order + 1
  if after == "first" then at = 1
  elseif after then for i, k in ipairs(UI.order) do if k == after then at = i + 1 end end end
  table.insert(UI.order, at, key)
end

-- ---------------------------------------------------------------- (2.24.0) Comment, Report issue and the other addons
-- The game can't open a web browser, so each link opens a small box with the address picked out, ready for Ctrl+C (as
-- in Leon's Academy). CurseForge addresses are by project id (each TOC's X-Curse-Project-ID).
UI.LINKS = {
  comment = {"Comment on CurseForge", "Leave a comment, a rating or an idea on Loot Goblin's CurseForge page. Its Comments tab is at the top of the page.",
    "https://www.curseforge.com/projects/1886106"},
  issue = {"Report an issue on GitHub", "Found a bug, or want something added? Open a new issue on Loot Goblin's GitHub page. A screenshot helps.",
    "https://github.com/geckoz3/leon-s-loot-goblin/issues"},
  academy = {"Get Leon's Academy", "Leon's Academy's CurseForge page. You can also search for its name in the CurseForge app.",
    "https://www.curseforge.com/projects/1866211"},
  beautiful = {"Get Leon's Beautiful UI", "Leon's Beautiful UI's CurseForge page. You can also search for its name in the CurseForge app.",
    "https://www.curseforge.com/projects/1886858"},
}
function UI.linkBox(kind)
  local L = UI.LINKS[kind]
  if not L then return end
  local f = UI.link
  if not f then
    local K = NS.makeKit()
    local C = K.C
    f = CreateFrame("Frame", "LootGoblinLink", UIParent)
    f:SetSize(440, 176); f:SetPoint("CENTER", 0, 120); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true)
    f:SetClampedToScreen(true); f:Hide()
    K.dress(f, C.card, 1, C.edge, NS.skin.radius(12, 176))
    if UISpecialFrames then table.insert(UISpecialFrames, "LootGoblinLink") end
    f.title = K.text(f, 15, C.line, K.BOLD); f.title:SetPoint("TOPLEFT", 18, -16)
    f.help = K.text(f, 11, C.mute); f.help:SetPoint("TOPLEFT", 18, -42); f.help:SetWidth(404); f.help:SetWordWrap(true)
    f.edit = CreateFrame("EditBox", nil, f)
    f.edit:SetSize(404, 26); f.edit:SetPoint("TOPLEFT", 18, -84)
    f.edit:SetFont(K.FONT, 12, ""); f.edit:SetAutoFocus(false); f.edit:SetTextInsets(8, 8, 0, 0)
    f.edit:SetTextColor(C.text[1], C.text[2], C.text[3])
    K.dress(f.edit, C.card2, 1, C.line, 8)
    -- the address can't be typed over: any change puts it back, picked out again
    f.edit:SetScript("OnTextChanged", function(self)
      if f.url and self:GetText() ~= f.url then self:SetText(f.url); self:HighlightText() end
    end)
    f.edit:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    f.edit:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    f.edit:SetScript("OnEscapePressed", function() f:Hide() end)
    f.edit:SetScript("OnEnterPressed", function() f:Hide() end)
    f.hint = K.text(f, 10, C.mute); f.hint:SetPoint("TOPLEFT", f.edit, "BOTTOMLEFT", 2, -8)
    f.hint:SetText("Press Ctrl+C to copy it, then paste it into your web browser.")
    f.done = K.button(f, "Done", 72, 22); f.done:SetPoint("BOTTOMRIGHT", -14, 12)
    f.done:SetScript("OnClick", function() f:Hide() end)
    f:SetScript("OnHide", function() f.edit:ClearFocus() end)
    UI.link = f
  end
  f.kind, f.url = kind, L[3]
  f.title:SetText(L[1]); f.help:SetText(L[2])
  f:Show()
  f.edit:SetText(f.url); f.edit:SetFocus(); f.edit:HighlightText()
  return f
end

-- The pop-up: a few seconds after login, once you've scanned at least once, never in combat or at the auction house.
-- cfg.modsNext: not before this time (a week after it last showed). cfg.modsDone: closed for good (Got it or the x).
UI.MODS = {
  {"academy", "Bulwark", "Leon's Academy", "Theorycrafting: stats, talents, gear goals and sims."},
  {"beautiful", "BeautifulUI", "Leon's Beautiful UI", "A clean, modern look for the whole game interface."},
}
UI.MODS_WAIT = 7 * 86400
-- is this addon folder installed (loaded or not)?
function UI.hasAddon(folder)
  if NS.V(NS.api("AddOns", "DoesAddOnExist") or DoesAddOnExist, folder) then return true end
  return NS.V(NS.api("AddOns", "IsAddOnLoaded") or IsAddOnLoaded, folder) and true or false
end
function UI.modsBox()
  local f = UI.mods
  if not f then
    local K = NS.makeKit()
    local C = K.C
    f = CreateFrame("Frame", "LootGoblinMods", UIParent)
    f:SetSize(440, 246); f:SetPoint("TOP", 0, -120); f:SetFrameStrata("DIALOG"); f:EnableMouse(true)
    f:SetClampedToScreen(true); f:Hide()
    K.dress(f, C.card, 1, C.edge, NS.skin.radius(12, 246))
    local t = K.text(f, 15, C.line, K.BOLD); t:SetPoint("TOPLEFT", 18, -16); t:SetText("Enjoying Leon's Loot Goblin?")
    local n = K.text(f, 11, C.mute); n:SetPoint("TOPLEFT", 18, -40); n:SetWidth(404); n:SetWordWrap(true)
    n:SetText("Try my other addons for WoW: Forever, and tell me what you think of this one. Your feedback decides what comes next.")
    f.close = K.button(f, "x", 22, 22); f.close:SetPoint("TOPRIGHT", -12, -12)
    f.rows = {}
    for i, m in ipairs(UI.MODS) do
      local y = -78 - (i - 1) * 42
      local a = K.text(f, 13, C.text, K.BOLD); a:SetPoint("TOPLEFT", 18, y); a:SetText(m[3])
      local b = K.text(f, 11, C.mute); b:SetPoint("TOPLEFT", 18, y - 17); b:SetWidth(300); b:SetText(m[4])
      local g = K.button(f, "Get it", 88, 24, true); g:SetPoint("TOPRIGHT", -18, y - 2)
      g:SetScript("OnClick", function() UI.linkBox(m[1]) end)
      f.rows[i] = g
    end
    f.comment = K.button(f, "Comment", 88, 24); f.comment:SetPoint("TOPLEFT", 18, -168)
    f.comment.tip = "Shows the address of Loot Goblin's CurseForge page, ready to copy."
    f.comment:SetScript("OnClick", function() UI.linkBox("comment") end)
    f.issue = K.button(f, "Report issue", 104, 24); f.issue:SetPoint("LEFT", f.comment, "RIGHT", 6, 0)
    f.issue.tip = "Shows the address of Loot Goblin's GitHub issues page, ready to copy."
    f.issue:SetScript("OnClick", function() UI.linkBox("issue") end)
    local h = K.text(f, 10, C.mute); h:SetPoint("BOTTOMLEFT", 18, 18); h:SetText("/goblin mods shows this again.")
    f.ok = K.button(f, "Got it", 72, 24); f.ok:SetPoint("BOTTOMRIGHT", -18, 12)
    f.ok.tip = "Closes this for good."
    f.later = K.button(f, "Later", 72, 24); f.later:SetPoint("RIGHT", f.ok, "LEFT", -6, 0)
    f.later.tip = "Shows this again in a week."
    local function done() NS.cfg().modsDone = true; f:Hide() end
    f.ok:SetScript("OnClick", done)
    f.close:SetScript("OnClick", done)
    f.later:SetScript("OnClick", function() NS.cfg().modsDone = nil; NS.cfg().modsNext = NS.now() + UI.MODS_WAIT; f:Hide() end)
    UI.mods = f
  end
  for i, m in ipairs(UI.MODS) do
    local has = UI.hasAddon(m[2])
    f.rows[i]:SetLabel(has and "Installed" or "Get it")
    f.rows[i]:SetUsable(not has, "you already have it")
  end
  f:Show()
  return f
end
-- show the pop-up if it's time; busy (combat, the auction house): try again in half a minute
function UI.modsCheck()
  local c = NS.cfg()
  if c.modsDone or NS.now() < (c.modsNext or 0) then return end
  local scanned = false
  for _, r in pairs(NS.DB().realms) do if type(r) == "table" and (r.lastScan or 0) > 0 then scanned = true end end
  if not scanned then return end
  if NS.ahOpen or NS.V(InCombatLockdown) then NS.later(30, UI.modsCheck); return end
  c.modsNext = NS.now() + UI.MODS_WAIT
  UI.modsBox()
end
NS.on("LG_LOGIN", function() NS.later(10, UI.modsCheck) end)
-- it never sits over the auction house: opening one puts it away until the next login
NS.on("AUCTION_HOUSE_SHOW", function()
  if UI.mods and UI.mods:IsShown() then UI.mods:Hide(); NS.cfg().modsNext = nil end
end)

-- ---------------------------------------------------------------- window
function UI.place()
  local f = UI.frame
  if not f then return end
  f:ClearAllPoints()
  local ah = rawget(_G, "AuctionHouseFrame")
  if UI.mode == "beside" and ah then
    f:SetPoint("TOPLEFT", ah, "TOPRIGHT", 6, 0)
  else
    local p = NS.cfg().pos
    if type(p) == "table" and p[1] then f:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0) else f:SetPoint("CENTER") end
  end
end
function UI.build()
  if UI.frame then return UI.frame end
  local K = NS.makeKit()
  local C = K.C
  local f = CreateFrame("Frame", "LootGoblinFrame", UIParent)
  UI.frame = f
  f:SetSize(UI.W, UI.H)
  f:SetFrameStrata("HIGH")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:Hide()
  K.dress(f, C.bg, 0.97, C.edge, 12)
  -- (2.2.0) glass: the theme's picture behind everything, a slate shade over it (Kit.lua's SK.drawArt)
  local SK = NS.skin
  SK.win = f
  SK.art = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  SK.art:Hide()
  SK.shade = f:CreateTexture(nil, "BACKGROUND", nil, 2)
  SK.shade:SetPoint("TOPLEFT", 2, -2); SK.shade:SetPoint("BOTTOMRIGHT", -2, 2)
  SK.shade:SetColorTexture(C.bg[1], C.bg[2], C.bg[3], 0.97)
  if UISpecialFrames then table.insert(UISpecialFrames, "LootGoblinFrame") end -- Escape closes it

  -- header: the name in the brand font, version, scan buttons, close
  local head = CreateFrame("Frame", nil, f)
  head:SetPoint("TOPLEFT", 8, -8); head:SetPoint("TOPRIGHT", -8, -8); head:SetHeight(UI.HEAD - 8)
  K.dress(head, C.card, NS.skin.cardA or 1, C.edge, 12)
  if head.bg then table.insert(NS.skin.cards, {head, head.bg, C.card}) end
  head:EnableMouse(true)
  head:RegisterForDrag("LeftButton")
  head:SetScript("OnDragStart", function() if UI.mode ~= "beside" then f:StartMoving() end end)
  head:SetScript("OnDragStop", function()
    f:StopMovingOrSizing()
    local p, _, rp, x, y = f:GetPoint(1)
    NS.cfg().pos = {p, rp, x, y}
  end)
  local title = K.text(head, 28, C.line, K.BRAND)
  title:SetPoint("LEFT", 16, 0)
  title:SetText(NS.NAME)
  UI.title = title
  local ver = K.text(head, 11, C.mute)
  ver:SetPoint("LEFT", title, "RIGHT", 10, -4)
  ver:SetText("v" .. NS.VERSION)
  local close = K.button(head, "x", 26, 26)
  close:SetPoint("RIGHT", -12, 0)
  close:SetScript("OnClick", function() f:Hide() end)
  local full = K.button(head, "Full scan", 104, 28, true)
  full:SetPoint("RIGHT", close, "LEFT", -10, 0)
  full.tip = "Every auction at once. The game allows it once every 15 minutes. Sets market prices and finds deals."
  full:SetScript("OnClick", function() local ok, why = NS.scan.full(); if not ok then NS.say(why) end; UI.status() end)
  local quick = K.button(head, "Quick scan", 104, 28)
  quick:SetPoint("RIGHT", full, "LEFT", -8, 0)
  -- (2.0.0) at the auction house: back to the game's own window, or take it over again
  local sw = K.button(head, "Game window", 120, 28)
  -- (2.24.0) Comment and Report issue sit between it and the scan buttons, so nothing moves when it hides
  UI.issueBtn = K.button(head, "Report issue", 84, 20)
  UI.issueBtn:SetPoint("RIGHT", quick, "LEFT", -16, 0)
  UI.issueBtn.tip = "Shows the address of Loot Goblin's GitHub issues page, ready to copy. Report a bug or ask for a feature there."
  UI.issueBtn:SetScript("OnClick", function() UI.linkBox("issue") end)
  UI.commentBtn = K.button(head, "Comment", 66, 20)
  UI.commentBtn:SetPoint("RIGHT", UI.issueBtn, "LEFT", -6, 0)
  UI.commentBtn.tip = "Shows the address of Loot Goblin's CurseForge page, ready to copy. Comments, ratings and ideas go there."
  UI.commentBtn:SetScript("OnClick", function() UI.linkBox("comment") end)
  for _, b in ipairs({UI.issueBtn, UI.commentBtn}) do b.t:SetFont(K.FONT, 10, "") end
  sw:SetPoint("RIGHT", UI.commentBtn, "LEFT", -16, 0)
  sw:SetScript("OnClick", function() UI.switchMode(UI.mode == "own" and "beside" or "own") end)
  sw:Hide()
  UI.switchBtn = sw
  quick.tip = "The lowest price of everything listed, page by page. Any time, but no market price or deals."
  quick:SetScript("OnClick", function() local ok, why = NS.scan.quick(); if not ok then NS.say(why) end; UI.status() end)
  UI.fullBtn, UI.quickBtn = full, quick

  -- status line under the header: what the scanner is doing, with a bar while it runs
  local st = K.text(f, 11, C.mute)
  st:SetPoint("TOPLEFT", 20, -UI.HEAD - 8)
  st:SetWidth(UI.W - 260)
  UI.statusText = st
  local bar = K.bar(f, 200, 6)
  bar:SetPoint("TOPRIGHT", -22, -UI.HEAD - 12)
  UI.bar = bar

  -- sidebar
  local side = K.card(f, UI.SIDE, UI.H - UI.HEAD - 44)
  side:SetPoint("TOPLEFT", 8, -UI.HEAD - 28)
  UI.side = side
  local body = CreateFrame("Frame", nil, f)
  body:SetPoint("TOPLEFT", side, "TOPRIGHT", 10, 0)
  body:SetPoint("BOTTOMRIGHT", -10, 10)
  UI.body = body
  UI.BW, UI.BH = UI.W - UI.SIDE - 28, UI.H - UI.HEAD - 38
  UI.nav = {}
  for i, key in ipairs(UI.order) do
    local p = UI.pages[key]
    local b = CreateFrame("Button", nil, side)
    b:SetSize(UI.SIDE - 16, 30)
    b:SetPoint("TOPLEFT", 8, -10 - (i - 1) * 34)
    b.on = NS.skin.shape(b, "BACKGROUND", C.line, 0.16, 8)
    b.on:Hide()
    b.mark = K.tex(b, "ARTWORK", C.line)
    b.mark:SetSize(3, 16); b.mark:SetPoint("LEFT", 2, 0); b.mark:Hide()
    NS.skin.shape(b, "HIGHLIGHT", {1, 1, 1}, 0.05, 8)
    b.t = K.text(b, 13, C.text, K.BOLD)
    b.t:SetPoint("LEFT", 14, 0)
    b.t:SetText(p.name)
    b:SetScript("OnClick", function() UI.show(key) end)
    UI.nav[key] = b
    local pf = CreateFrame("Frame", nil, body)
    pf:SetAllPoints()
    pf:Hide()
    p.frame = pf
    local ok, err = pcall(p.build, pf, K)
    if not ok then
      p.failed = tostring(err)
      local t = K.text(pf, 12, C.red); t:SetPoint("TOPLEFT", 10, -10); t:SetText("This page couldn't be built: " .. p.failed)
    end
  end
  local hint = K.text(side, 10, C.mute)
  hint:SetPoint("BOTTOMLEFT", 12, 12); hint:SetWidth(UI.SIDE - 24); hint:SetWordWrap(true)
  hint:SetText("/goblin help for commands. Drag the header to move.")
  f:SetScript("OnShow", function() UI.refresh() end)
  -- (2.0.0) closing the window that took over the auction house closes the auction house
  f:SetScript("OnHide", function()
    if UI.mode == "own" and NS.ahOpen and not UI.quiet then UI.closeAH() end
  end)
  UI.place()
  UI.show(UI.current or "overview")
  NS.skin.drawArt()
  return f
end
function UI.show(key)
  if not UI.pages[key] then key = "overview" end
  UI.current = key
  if not UI.frame then return end
  for k, p in pairs(UI.pages) do
    if p.frame then p.frame:SetShown(k == key) end
    local b = UI.nav and UI.nav[k]
    if b then b.on:SetShown(k == key); b.mark:SetShown(k == key) end
  end
  UI.refresh()
end
function UI.refresh()
  if not (UI.frame and UI.frame:IsShown()) then return end
  UI.status()
  local p = UI.pages[UI.current]
  if p and p.refresh and not p.failed then
    local ok, err = pcall(p.refresh)
    if not ok then NS.lastError = tostring(err); if NS.selfCheck and NS.selfCheck.record then NS.selfCheck.record("page " .. UI.current, err) end end
  end
end
function UI.status()
  if not UI.statusText then return end
  local s, frac = NS.scan.status()
  UI.statusText:SetText(s)
  UI.bar:SetShown(frac ~= nil)
  if frac then UI.bar:Set(frac) end
  local okF, whyF = NS.scan.canFull()
  local okQ, whyQ = NS.scan.canQuick()
  UI.fullBtn:SetUsable(okF, whyF)
  UI.quickBtn:SetUsable(okQ, whyQ)
end
function UI.open(key)
  UI.build()
  UI.frame:Show()
  UI.show(key or UI.current)
end
function UI.toggle()
  UI.build()
  if UI.frame:IsShown() then UI.frame:Hide() else UI.open() end
end
-- the countdown on the Full scan button ticks while the window is open
function UI.tick()
  if UI.frame and UI.frame:IsShown() then UI.status() end
  NS.later(1, UI.tick)
end

NS.on("LG_LOGIN", function()
  local ok, err = pcall(UI.build)
  if not ok then NS.uiError = tostring(err); NS.say("the window couldn't be built: " .. NS.uiError) end
  NS.later(1, UI.tick)
end)
-- ---------------------------------------------------------------- (2.0.0) taking over the auction house
-- Settings > At the auction house: Take over (the default), Beside it (1.x's way), or Off.
-- Take over: the game's auction house window stays open (the game needs it open for the auction house to work) but
-- is shrunk to nothing, made invisible and moved off the screen; Loot Goblin's window is the auction house, starting
-- on Browse. Everything is put back as it was when the auction house closes or you click Game window.
-- Closing Loot Goblin's window (x or Escape) closes the auction house.
function UI.ahMode()
  local c = NS.cfg()
  return c.ahMode or (c.withAH == false and "off") or "own"
end
function UI.hideGameAH()
  local ah = rawget(_G, "AuctionHouseFrame")
  if not ah or UI.hidAH then return end
  local pts = {}
  for i = 1, (ah.GetNumPoints and ah:GetNumPoints()) or 0 do pts[i] = {ah:GetPoint(i)} end
  UI.hidAH = {pts = pts, scale = ah.GetScale and ah:GetScale() or 1, alpha = ah.GetAlpha and ah:GetAlpha() or 1,
    clamp = ah.IsClampedToScreen and ah:IsClampedToScreen()}
  UI.applyHide()
  -- the game re-fits its panels (scale and place) when it shows one or another panel opens: hide it again after
  -- (hooksecurefunc runs after the game's own code and doesn't change it)
  if not UI.hooked then
    UI.hooked = true
    for _, fn in ipairs({"UpdateUIPanelPositions", "UpdateScaleForFit"}) do
      if hooksecurefunc and type(rawget(_G, fn)) == "function" then pcall(hooksecurefunc, fn, function() if UI.hidAH then UI.applyHide() end end) end
    end
    if ah.HookScript then ah:HookScript("OnShow", function() if UI.hidAH then UI.applyHide() end end) end
  end
  NS.later(0, function() if UI.hidAH then UI.applyHide() end end)
end
-- the game's window out of sight: tiny, invisible, off the screen
function UI.applyHide()
  local ah = rawget(_G, "AuctionHouseFrame")
  if not ah or UI.applying then return end
  UI.applying = true
  pcall(ah.SetClampedToScreen, ah, false)
  ah:SetAlpha(0)
  ah:SetScale(0.001)
  ah:ClearAllPoints()
  ah:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 200, -200)
  UI.applying = nil
end
function UI.showGameAH()
  local ah, s = rawget(_G, "AuctionHouseFrame"), UI.hidAH
  if not (ah and s) then return end
  UI.hidAH = nil
  ah:SetScale(s.scale or 1)
  ah:SetAlpha(s.alpha or 1)
  pcall(ah.SetClampedToScreen, ah, s.clamp and true or false)
  if #s.pts > 0 then
    ah:ClearAllPoints()
    for _, p in ipairs(s.pts) do ah:SetPoint(unpack(p)) end
  elseif UpdateUIPanelPositions then pcall(UpdateUIPanelPositions, ah) end
end
-- close the auction house: the game's window back as it was, then closed
function UI.closeAH()
  UI.showGameAH()
  local ah = rawget(_G, "AuctionHouseFrame")
  if ah and HideUIPanel then pcall(HideUIPanel, ah)
  else NS.V(NS.api("AuctionHouse", "CloseAuctionHouse")) end
end
-- own: Loot Goblin is the auction house; beside: the game's window with Loot Goblin docked to its right
function UI.switchMode(mode)
  if not UI.frame then return end
  UI.mode = mode
  if mode == "own" then UI.hideGameAH() else UI.showGameAH() end
  UI.place()
  if UI.switchBtn then
    UI.switchBtn:SetLabel(mode == "own" and "Game window" or "Take over")
    UI.switchBtn.tip = mode == "own" and "Show the game's own auction house window, with Loot Goblin beside it." or "Loot Goblin takes over the auction house window again."
  end
  if mode == "own" and UI.current ~= "browse" then UI.show("browse") else UI.refresh() end
end
NS.on("AUCTION_HOUSE_SHOW", function()
  if not UI.frame then return end
  local m = UI.ahMode()
  if m == "off" then return end
  UI.mode = m
  UI.frame:Show()
  UI.switchBtn:Show()
  UI.switchMode(m)
end)
NS.on("AUCTION_HOUSE_CLOSED", function()
  UI.showGameAH()
  if UI.switchBtn then UI.switchBtn:Hide() end
  if UI.mode and UI.frame then UI.quiet = true; UI.frame:Hide(); UI.quiet = nil end
  UI.mode = nil
  UI.place()
end)
for _, e in ipairs({"LG_SCAN_PROGRESS", "LG_SCAN_DONE", "LG_LEDGER", "LG_SEARCH", "LG_PRICES"}) do NS.on(e, function() UI.refresh() end) end
NS.on("LG_SCAN_DONE", function(kind, n)
  if kind == "full" then NS.say(string.format("full scan done: %d items priced, %d deals.", n or 0, #NS.realm().deals))
  elseif kind == "quick" then NS.say(string.format("quick scan done: %d items.", n or 0))
  elseif kind == "checked" then NS.say(string.format("stack prices checked: %d %s priced by the stack corrected to each.", n or 0, n == 1 and "item" or "items"))
  elseif kind == "stopped" then NS.say("scan stopped: the auction house closed.") end
end)
-- item names arrive a moment after first asked for: redraw then, once a second at most
NS.on("GET_ITEM_INFO_RECEIVED", function()
  if UI.redrawSoon then return end
  UI.redrawSoon = true
  NS.later(1, function() UI.redrawSoon = nil; UI.refresh() end)
end)

-- ---------------------------------------------------------------- shared bits for pages
-- an item's name in its quality's colour; a suffix variant's name comes from its link ("Bandit Cinch of the Monkey")
local function nameOf(id)
  local n, _, q = NS.item(id)
  local it = type(id) == "string" and NS.P.item(id)
  local full = it and it.link and it.link:match("%[(.-)%]")
  if not full and type(id) == "string" then full = NS.fullName(id) end
  return NS.qhex(q) .. (full or n or "?") .. "|r"
end
UI.nameOf = nameOf
-- a card with a heading on a page: returns the card and the y below the heading
function UI.section(pf, K, x, y, w, h, heading, note)
  local c = K.card(pf, w, h)
  c:SetPoint("TOPLEFT", x, y)
  local t = K.text(c, 14, K.C.line, K.BOLD)
  t:SetPoint("TOPLEFT", 14, -12)
  t:SetText(heading)
  if note then
    local n = K.text(c, 11, K.C.mute)
    n:SetPoint("TOPLEFT", 14, -32); n:SetWidth(w - 28); n:SetWordWrap(true)
    n:SetText(note)
  end
  return c
end
local function pct(n) if not n then return "-" end return (n > 0 and NS.C.green .. "+" or NS.C.red) .. n .. "%|r" end
UI.pct = pct

-- ---------------------------------------------------------------- Overview
UI.addPage("overview", "Overview", function(pf, K)
  local C = K.C
  local W = UI.BW
  local ah = UI.section(pf, K, 0, 0, W, 132, "This auction house")
  UI.ov = {}
  local lines = {"realm", "items", "full", "quick", "deals"}
  local names = {realm = "Auction house", items = "Items with a price", full = "Last full scan", quick = "Last scan of any kind", deals = "Deals from the last full scan"}
  for i, k in ipairs(lines) do
    local l = K.text(ah, 12, C.mute); l:SetPoint("TOPLEFT", 14, -36 - (i - 1) * 18); l:SetText(names[k])
    local v = K.text(ah, 12, C.text); v:SetPoint("TOPLEFT", 230, -36 - (i - 1) * 18); v:SetWidth(W - 250)
    UI.ov[k] = v
  end
  local half = math.floor((W - 10) / 2)
  local mv = UI.section(pf, K, 0, -142, half, UI.BH - 142, "Movers", "The last 3 days against the 11 before.")
  UI.movers = K.list(mv, half - 20, UI.BH - 142 - 62, {
    {"", 26, function(r) return r[1] end, icon = true},
    {"Item", half - 246, function(r) return nameOf(r[1]) end},
    {"", 60, function(r) return (NS.P.series(r[1], 14)) end, spark = true, n = 14},
    {"Value", 80, function(r) return NS.money(r[3]) end, right = true},
    {"Trend", 54, function(r) return pct(r[2]) end, right = true},
  })
  UI.movers:SetPoint("TOPLEFT", 10, -52)
  local lg = UI.section(pf, K, half + 10, -142, W - half - 10, UI.BH - 142, "Last 7 days", "From the Ledger: auction house mail and your posts.")
  UI.ovl = {}
  local L = {{"income", "Sales, after the cut"}, {"spent", "Bought"}, {"net", "Sales less buys"}, {"cut", "Auction house cut"},
    {"deposits", "Deposits paid"}, {"sold", "Items sold"}, {"expired", "Came back unsold"}}
  for i, x in ipairs(L) do
    local l = K.text(lg, 12, C.mute); l:SetPoint("TOPLEFT", 14, -58 - (i - 1) * 20); l:SetText(x[2])
    local v = K.text(lg, 12, C.text); v:SetPoint("TOPRIGHT", -16, -58 - (i - 1) * 20); v:SetJustifyH("RIGHT")
    UI.ovl[x[1]] = v
  end
end, function()
  local r = NS.realm()
  NS.scan.confirmDeals(r)
  UI.ov.realm:SetText(NS.realmKey())
  UI.ov.items:SetText(tostring(NS.P.count()))
  UI.ov.full:SetText(NS.ago(r.lastFull))
  UI.ov.quick:SetText(NS.ago(r.lastScan))
  local nd = 0
  for _, d in ipairs(r.deals) do if NS.scan.showable(d) then nd = nd + 1 end end
  UI.ov.deals:SetText(tostring(nd) .. (r.dealsAt and (" (" .. NS.ago(r.dealsAt) .. ")") or ""))
  UI.movers:SetData(NS.P.movers(8), "No trends yet: they need a few days of scans.")
  local s = NS.ledger.sum(7)
  for _, k in ipairs({"income", "spent", "net", "cut", "deposits"}) do UI.ovl[k]:SetText(NS.money(s[k])) end
  UI.ovl.sold:SetText(tostring(s.sold)); UI.ovl.expired:SetText(tostring(s.expired))
end)

-- ---------------------------------------------------------------- Deals
UI.dealKind = "all"
UI.addPage("deals", "Deals", function(pf, K)
  local W = UI.BW
  local top = UI.section(pf, K, 0, 0, W, 84, "Deals", "From your last full scan: under your deal line of their value or disenchant worth, or what a vendor pays more for. Pick one, then Buy.")
  UI.dealSeg = K.seg(top, {{"all", "All"}, {"value", "Under value"}, {"disenchant", "Disenchant"}, {"vendor", "Vendor flips"}},
    function() return UI.dealKind end, function(v) UI.dealKind = v; UI.refresh() end, 92)
  UI.dealSeg:SetPoint("TOPRIGHT", -14, -10)
  UI.dealList = K.list(pf, W, UI.BH - 154, {
    {"", 26, function(r) return r.id end, icon = true},
    {"Item", W - 588, function(r) return nameOf(r.id) end},
    -- (2.14.0) item level: gear only
    {"iLvl", 40, function(r) local l = NS.ilvl(r.id); return l and tostring(l) or "" end, right = true},
    {"Qty", 40, function(r) return tostring(r.q) end, right = true},
    {"Each", 92, function(r) return NS.money(r.u) end, right = true},
    {"Worth", 92, function(r) return r.kind == "vendor" and NS.money(r.vendor) or r.kind == "disenchant" and NS.money(r.de) or NS.money(r.v) end, right = true},
    {"", 52, function(r)
      if r.kind == "vendor" then return NS.C.gold .. "vendor|r" elseif r.kind == "disenchant" then return NS.C.brand .. "DE|r" end
      return r.v and (math.floor(r.u / r.v * 100 + 0.5) .. "%") or "" end, right = true},
    {"Profit", 100, function(r) return NS.C.green .. NS.money(r.profit, true) .. "|r" end, right = true},
    {"", 84, nil, button = "Find", click = function(r) local ok, why = NS.findInAH((NS.item(r.id))); if not ok then NS.say(why) end end,
      usable = function() return NS.ahOpen, "open the auction house first" end},
  }, 22, function(r) UI.dealPick = r; if NS.buy.state and NS.buy.state.deal ~= r then NS.buy.reset() end; UI.refresh() end)
  UI.dealList:SetPoint("TOPLEFT", 0, -94)
  -- (1.4.0) the buy bar: the picked deal, Buy (checks the price), then Confirm (buys)
  local bar = K.card(pf, W, 50)
  bar:SetPoint("TOPLEFT", 0, -(UI.BH - 50))
  UI.buyText = K.text(bar, 12, K.C.text); UI.buyText:SetPoint("LEFT", 14, 0); UI.buyText:SetWidth(W - 340)
  UI.buyBtn = K.button(bar, "Buy", 190, 30, true)
  UI.buyBtn:SetPoint("RIGHT", -112, 0)
  UI.buyBtn.tip = "First click checks the price now; the second buys. One click, one step: the game only buys on a click."
  UI.buyBtn:SetScript("OnClick", function()
    local st = NS.buy.state
    local ok, why
    if st and st.step == "confirm" and st.deal == UI.dealPick then ok, why = NS.buy.confirm() else ok, why = NS.buy.start(UI.dealPick) end
    if ok == false and why then NS.say(why) end
    UI.refresh()
  end)
  UI.buyCancel = K.button(bar, "Cancel", 90, 30)
  UI.buyCancel:SetPoint("RIGHT", -14, 0)
  UI.buyCancel:SetScript("OnClick", function() NS.buy.reset(); UI.refresh() end)
end, function()
  local out = {}
  NS.scan.confirmDeals(NS.realm())
  for _, d in ipairs(NS.realm().deals) do if NS.scan.showable(d) and (UI.dealKind == "all" or d.kind == UI.dealKind) then table.insert(out, d) end end
  UI.dealSeg:Sync()
  local still = false
  for _, d in ipairs(out) do if d == UI.dealPick then still = true end end
  if not still then UI.dealPick = out[1] end
  UI.dealList.selected = UI.dealPick
  UI.buyShow()
  UI.dealList:SetData(out, "No deals yet. Run a full scan at the auction house; deals are listings at or under " .. NS.cfg().dealPct .. "% of their Goblin's haul (Snatch at).")
end)

-- the buy bar's text and button for the picked deal and where its purchase stands
function UI.buyShow()
  local d, st = UI.dealPick, NS.buy.state
  if st and st.deal ~= d then st = nil end
  if not d then UI.buyText:SetText(NS.C.grey .. "Pick a deal to buy it.|r"); UI.buyBtn:SetLabel("Buy"); UI.buyBtn:SetUsable(false, "pick a deal"); UI.buyCancel:SetUsable(false); return end
  local what = string.format("%d %s at %s each", d.q, UI.nameOf(d.id), NS.money(d.u))
  if not st then
    UI.buyText:SetText(what); UI.buyBtn:SetLabel("Buy")
    UI.buyBtn:SetUsable(NS.ahOpen, "open the auction house first"); UI.buyCancel:SetUsable(false)
  elseif st.step == "check" then
    UI.buyText:SetText(what .. NS.C.grey .. "  checking the price...|r"); UI.buyBtn:SetLabel("Checking..."); UI.buyBtn:SetUsable(false, "waiting for the auction house"); UI.buyCancel:SetUsable(true)
  elseif st.step == "confirm" then
    local warn = NS.buy.dearer() and (NS.C.red .. "  price is up: " .. NS.money(st.unit, true) .. " each now|r") or ""
    UI.buyText:SetText(string.format("%d %s for %s", st.q, UI.nameOf(d.id), NS.money(st.total)) .. warn)
    UI.buyBtn:SetLabel("Confirm " .. NS.money(st.total, true)); UI.buyBtn:SetUsable(true); UI.buyCancel:SetUsable(true)
  else
    UI.buyText:SetText(what .. NS.C.grey .. "  buying...|r"); UI.buyBtn:SetLabel("Buying..."); UI.buyBtn:SetUsable(false, "waiting for the auction house"); UI.buyCancel:SetUsable(false)
  end
end
NS.on("LG_BUY", function() if UI.current == "deals" then UI.refresh() end end)

-- ---------------------------------------------------------------- Ledger
UI.ledgerKind = "all"
UI.addPage("ledger", "Ledger", function(pf, K)
  local W = UI.BW
  local top = UI.section(pf, K, 0, 0, W, 84, "Ledger", "Sales and buys from the auction house's mail (open your mailbox to bring them in), what came back, and what you posted here.")
  UI.ledSeg = K.seg(top, {{"all", "All"}, {"sold", "Sold"}, {"bought", "Bought"}, {"posted", "Posted"}, {"expired", "Expired"}},
    function() return UI.ledgerKind end, function(v) UI.ledgerKind = v; UI.refresh() end, 72)
  UI.ledSeg:SetPoint("TOPRIGHT", -14, -10)
  UI.ledList = K.list(pf, W, UI.BH - 94, {
    {"", 26, function(r)
      if not r.id and r.name then r.id = NS.ledger.idByName(r.name) end
      return r.id or 0 end, icon = true},
    {"When", 92, function(r) return NS.ago(r.t) end},
    {"What", 80, function(r) return NS.ledger.KINDS[r.kind] or r.kind end},
    {"Item", W - 498, function(r) return r.id and nameOf(r.id) or (r.name or "?") end},
    {"Qty", 40, function(r) return tostring(r.q) end, right = true},
    {"Amount", 110, function(r) return r.total > 0 and NS.money(r.total) or "" end, right = true},
    {"Fee", 90, function(r) return r.fee > 0 and NS.money(r.fee) or "" end, right = true},
  })
  UI.ledList:SetPoint("TOPLEFT", 0, -94)
end, function()
  local out, list = {}, NS.realm().ledger
  for i = #list, 1, -1 do local r = list[i]; if UI.ledgerKind == "all" or r.kind == UI.ledgerKind then table.insert(out, r) end end
  UI.ledSeg:Sync()
  UI.ledList:SetData(out, "Nothing yet. Sales and buys arrive with the auction house's mail: open your mailbox.")
end)

-- ---------------------------------------------------------------- Guide
-- (2.2.1) areas on the left (Getting started first), the picked area's features on the right, each with its full
-- description wrapped under its name
UI.guideArea = 1
UI.addPage("guide", "Guide", function(pf, K)
  local C = K.C
  local W, H = UI.BW, UI.BH
  local LW = 190
  UI.guideList = K.list(pf, LW, H, {{"Topics", LW - 16, function(a) return a[1] end}}, 26, function(a)
    for i, x in ipairs(NS.GUIDE or {}) do if x == a then UI.guideArea = i end end
    UI.guideDraw()
  end)
  UI.guideList:SetPoint("TOPLEFT")
  local RW = W - LW - 10
  local c = K.card(pf, RW, H)
  c:SetPoint("TOPLEFT", LW + 10, 0)
  UI.guideTitle = K.text(c, 16, C.line, K.BOLD); UI.guideTitle:SetPoint("TOPLEFT", 16, -14)
  UI.guideNote = K.text(c, 11, C.mute); UI.guideNote:SetPoint("TOPLEFT", 16, -36); UI.guideNote:SetWidth(RW - 32); UI.guideNote:SetWordWrap(true)
  UI.guideRows = {}
  -- (2.24.1) the features scroll with the mouse wheel: each is as tall as its text, one under the other
  local TW, VH = RW - 44, H - 74
  local sf = CreateFrame("ScrollFrame", nil, c)
  sf:SetPoint("TOPLEFT", 16, -62); sf:SetSize(TW, VH)
  local ct = CreateFrame("Frame", nil, sf)
  ct:SetSize(TW, VH)
  sf:SetScrollChild(ct)
  local track = K.tex(c, "ARTWORK", {1, 1, 1}, 0.08)
  track:SetSize(4, VH); track:SetPoint("TOPRIGHT", -10, -62)
  local thumb = K.tex(c, "OVERLAY", C.line)
  UI.guideScroll = {off = 0, max = 0, frame = sf, thumb = thumb}
  function UI.guideScrollTo(off)
    local s = UI.guideScroll
    s.off = math.max(0, math.min(s.max, off))
    sf:SetVerticalScroll(s.off)
    track:SetShown(s.max > 0); thumb:SetShown(s.max > 0)
    if s.max > 0 then
      local th = math.max(24, VH * VH / (VH + s.max))
      thumb:SetSize(4, th)
      thumb:ClearAllPoints()
      thumb:SetPoint("TOPRIGHT", -10, -62 - (VH - th) * s.off / s.max)
    end
  end
  c:EnableMouseWheel(true)
  c:SetScript("OnMouseWheel", function(_, d) UI.guideScrollTo(UI.guideScroll.off - d * 48) end)
  local function rowAt(n)
    local r = UI.guideRows[n]
    if r then return r end
    local a = K.text(ct, 13, C.text, K.BOLD); a:SetWidth(TW)
    if n == 1 then a:SetPoint("TOPLEFT", 0, 0) else a:SetPoint("TOPLEFT", UI.guideRows[n - 1][2], "BOTTOMLEFT", 0, -14) end
    local b = K.text(ct, 12, C.mute); b:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -4); b:SetWidth(TW)
    b:SetWordWrap(true); b:SetJustifyV("TOP")
    r = {a, b}
    UI.guideRows[n] = r
    return r
  end
  -- a text's drawn height; a guess from its length where the game can't say
  local function tall(t, size)
    local h = NS.V(t.GetStringHeight, t)
    if type(h) == "number" and h > 0 then return h end
    return math.max(1, math.ceil(#(t:GetText() or "") * size * 0.55 / TW)) * (size + 3)
  end
  function UI.guideDraw()
    local areas = NS.GUIDE or {}
    local area = areas[UI.guideArea] or areas[1]
    UI.guideList.selected = area
    UI.guideList:SetData(areas)
    UI.guideTitle:SetText(area and area[1] or "")
    UI.guideNote:SetText(area and area[2] or "")
    local list = area and area[3] or {}
    local h = 0
    for n = 1, math.max(#list, #UI.guideRows) do
      local r, it = rowAt(n), list[n]
      r[1]:SetText(it and it[1] or ""); r[2]:SetText(it and it[2] or "")
      r[1]:SetShown(it ~= nil); r[2]:SetShown(it ~= nil)
      if it then h = h + tall(r[1], 13) + 4 + tall(r[2], 12) + (n > 1 and 14 or 0) end
    end
    ct:SetHeight(math.max(VH, h + 4))
    local s = UI.guideScroll
    s.max = math.max(0, h + 4 - VH)
    -- a new topic starts at the top; a redraw of the same one stays where you were
    if s.area ~= area then s.area, s.off = area, 0 end
    UI.guideScrollTo(s.off)
  end
  UI.guideDraw()
end, function() if UI.guideDraw then UI.guideDraw() end end)

-- ---------------------------------------------------------------- Settings
UI.addPage("settings", "Settings", function(pf, K)
  local C = K.C
  local W = UI.BW
  local cfg = NS.cfg
  local half = math.floor((W - 10) / 2)
  local sell = UI.section(pf, K, 0, 0, half, 320, "Selling and deals")
  local y = -44
  local function row(card, title, seg, note)
    local l = K.label(card, title); l:SetPoint("TOPLEFT", 14, y)
    seg:SetParent(card); seg:SetPoint("TOPLEFT", 14, y - 16)
    if note then local n = K.text(card, 10, C.mute); n:SetPoint("TOPLEFT", 14, y - 42); n:SetWidth(half - 28); n:SetText(note) end
    y = y - (note and 62 or 48)
  end
  local function seg(opts, key, w) return K.seg(pf, opts, function() return cfg()[key] end, function(v) cfg()[key] = v; UI.refresh() end, w) end
  row(sell, "Undercut", seg({{"copper", "1 copper"}, {"silver", "1 silver"}, {"pct1", "1%"}, {"pct5", "5%"}, {"match", "Match"}}, "undercut", 62), "How far under the lowest other seller a post goes.")
  row(sell, "Floor", seg({{60, "60%"}, {70, "70%"}, {80, "80%"}, {90, "90%"}}, "floorPct", 60), "Never under this share of Goblin's haul (what it really sells for): under it, posts wait at your floor.")
  row(sell, "Deal line", seg({{50, "50%"}, {60, "60%"}, {70, "70%"}, {80, "80%"}}, "dealPct", 60), "Snatch at: a listing at or under this share of Goblin's haul is a deal (from the next full scan).")
  row(sell, "Duration", seg({{1, "12 h"}, {2, "24 h"}, {3, "48 h"}}, "duration", 60))
  local tg = K.toggle(sell, "Prices in whole silver", function() return cfg().roundSilver end, function(v) cfg().roundSilver = v end)
  tg:SetPoint("TOPLEFT", 14, y)
  -- (2.8.0) the chat lines for posts and sales
  UI.chatToggle = K.toggle(sell, "Posts and sales in chat", function() return cfg().chat ~= false end, function(v) cfg().chat = v end)
  UI.chatToggle:SetPoint("TOPLEFT", 14 + math.floor((half - 28) / 2), y)
  UI.chatToggle.tip = "A chat line for each post (its fees and what you'd make), each sale (what you'll get after the cut), and each new auction house mail when you open your mailbox (sold, won, expired, cancelled, outbid)."

  local look = UI.section(pf, K, half + 10, 0, W - half - 10, 320, "Window and tooltip")
  y = -44
  local al = K.label(look, "At the auction house"); al:SetPoint("TOPLEFT", 14, y); y = y - 16
  UI.ahSeg = K.seg(look, {{"own", "Take over", "Loot Goblin is the auction house window."}, {"beside", "Beside it", "The game's window, with Loot Goblin on its right."},
    {"off", "Off", "Only the game's window; /goblin opens Loot Goblin."}}, UI.ahMode, function(v) cfg().ahMode = v end, 84)
  UI.ahSeg:SetPoint("TOPLEFT", 14, y); y = y - 32
  local tipNames = {{"ilvl", "Item level (gear)"}, {"value", "Snatch at and Goblin's haul"}, {"low", "Lowest now"}, {"listed", "How many are listed"}, {"trend", "Trend"},
    {"vendor", "Vendor price"}, {"disenchant", "Disenchant value"}, {"sales", "Your sales"}}
  local tl = K.label(look, "Tooltip lines"); tl:SetPoint("TOPLEFT", 14, y); y = y - 18
  for _, t in ipairs(tipNames) do
    local b = K.toggle(look, t[2], function() return cfg().tip[t[1]] end, function(v) cfg().tip[t[1]] = v end)
    b:SetPoint("TOPLEFT", 14, y); y = y - 24
  end

  -- (2.2.0) Look, as in Leon's Academy: the Theme dropdown (applies after Reload UI), its picture and how strongly it
  -- shows (both at once), and the edges (after Reload UI)
  local th = UI.section(pf, K, 0, -330, W, UI.BH - 330, "Look", "Your theme, its game art behind the window, how strongly it shows, and the window's corners.")
  local SK = NS.skin
  local colW = math.floor((W - 42) / 2)
  local tl = K.label(th, "Theme"); tl:SetPoint("TOPLEFT", 14, -58)
  UI.themeDrop = SK.dropBtn(th, colW, 26); UI.themeDrop:SetPoint("TOPLEFT", 14, -74)
  local pl = K.label(th, "Picture behind the window"); pl:SetPoint("TOPLEFT", 28 + colW, -58)
  UI.picDrop = SK.dropBtn(th, colW, 26); UI.picDrop:SetPoint("TOPLEFT", 28 + colW, -74)
  local al = K.label(th, "Game art"); al:SetPoint("TOPLEFT", 14, -112)
  UI.artSeg = K.seg(th, {{0, "Off"}, {1, "Soft"}, {2, "Medium"}, {3, "Strong"}}, SK.level,
    function(v) cfg().artLevel = v; SK.drawArt(); UI.themeName() end, math.floor((colW - 18) / 4))
  UI.artSeg:SetPoint("TOPLEFT", 14, -128)
  -- (1.1.0) rounded or square corners for every card, button, list and box
  local el = K.label(th, "Edges"); el:SetPoint("TOPLEFT", 28 + colW, -112)
  UI.edgeSeg = K.seg(th, {{"round", "Rounded", "Soft rounded corners, the Soft Slate look."}, {"square", "Square", "Sharp square corners and 1px outlines."}},
    function() return cfg().edges end, function(v) cfg().edges = v; UI.themeName() end, 90)
  UI.edgeSeg:SetPoint("TOPLEFT", 28 + colW, -128)
  local note = K.text(th, 10, C.mute); note:SetPoint("TOPLEFT", 14, -160); note:SetWidth(W - 180); note:SetWordWrap(true)
  local reload = K.button(th, "Reload UI", 130, 24, true); reload:SetPoint("TOPRIGHT", -14, -156)
  reload:SetScript("OnClick", function() if ReloadUI then ReloadUI() end end)
  UI.reloadBtn = reload
  function UI.themeName()
    local t = NS.themeOf(cfg().theme)
    UI.themeDrop:Pick(t)
    UI.picDrop:PickArt(t[1])
    UI.artSeg:Sync()
    local themeChanged = t[1] ~= K.theme[1]
    local same = not themeChanged and (cfg().edges == "square") == (SK.square and true or false)
    reload:SetLabel(same and "Reload UI" or "Reload to apply")
    local lv = SK.level()
    note:SetText(themeChanged and "The theme applies after a reload, with its colours and picture." or
      (lv > 0 and not SK.pic) and "This theme has no picture in this client, so the window is plain slate." or SK.LEVEL.note[lv])
  end
  UI.themeDrop:SetScript("OnClick", function(self) SK.openThemeMenu(self, UI.themeName) end)
  UI.picDrop:SetScript("OnClick", function(self) SK.openPicMenu(self, NS.themeOf(cfg().theme)[1], UI.themeName) end)
  UI.themeName()
  UI.settingsSegs = {sell}
end, function() if UI.themeName then UI.themeName() end end)
