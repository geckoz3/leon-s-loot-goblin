-- Leon's Loot Goblin: the look. Soft Slate from Leon's Academy 3.0: solid slate cards with rounded corners, the Inter
-- font, and the theme's colour as the accent and through the slate. One white rounded rectangle per corner size
-- (Media\r4, r8, r12 and their 1px outlines r4e, r8e, r12e, drawn by tools/build_media.py) is tinted per use and
-- stretched by 9-slice. New files in the addon folder need a full game restart: until then SetTexture and SetFont say
-- false, and the window falls back to square cards and the game's own font.
-- NS.kit is built once, after saved data loads (the theme decides the colours); a theme change shows after /reload.
local ADDON, NS = ...
NS = NS or {}

-- ---------------------------------------------------------------- themes (the same list as Leon's Academy)
-- {key, name, accent, dark tint}
NS.THEMES = {
  {"undermine", "Undermine", {0.35, 0.90, 0.55}, {0.05, 0.09, 0.06}},
  {"paladin", "Paladin", {0.96, 0.55, 0.73}, {0.13, 0.06, 0.11}},
  {"warrior", "Warrior", {0.78, 0.61, 0.43}, {0.12, 0.09, 0.06}},
  {"druid", "Druid", {1.00, 0.49, 0.04}, {0.12, 0.07, 0.03}},
  {"hunter", "Hunter", {0.67, 0.83, 0.45}, {0.07, 0.10, 0.05}},
  {"mage", "Mage", {0.25, 0.78, 0.92}, {0.04, 0.09, 0.12}},
  {"priest", "Priest", {0.95, 0.95, 0.95}, {0.09, 0.09, 0.10}},
  {"rogue", "Rogue", {1.00, 0.96, 0.41}, {0.10, 0.10, 0.05}},
  {"shaman", "Shaman", {0.00, 0.44, 0.87}, {0.03, 0.06, 0.12}},
  {"warlock", "Warlock", {0.53, 0.53, 0.93}, {0.07, 0.06, 0.13}},
  {"lightshope", "Light's Hope", {1.00, 0.83, 0.35}, {0.12, 0.10, 0.05}},
  {"scourge", "Forsaken", {0.55, 0.85, 0.35}, {0.05, 0.08, 0.05}},
  {"blackrock", "Blackrock", {1.00, 0.45, 0.15}, {0.11, 0.06, 0.04}},
  {"naxxramas", "Naxxramas", {0.55, 0.80, 1.00}, {0.04, 0.07, 0.10}},
  {"scarlet", "Scarlet Crusade", {0.90, 0.15, 0.20}, {0.11, 0.03, 0.04}},
  {"ahnqiraj", "Ahn'Qiraj", {0.95, 0.76, 0.36}, {0.12, 0.09, 0.04}},
  {"zulgurub", "Zul'Gurub", {0.35, 0.85, 0.55}, {0.05, 0.10, 0.07}},
  {"emerald", "Emerald Dream", {0.45, 0.95, 0.65}, {0.04, 0.10, 0.08}},
  {"winterspring", "Winterspring", {0.70, 0.88, 1.00}, {0.06, 0.08, 0.12}},
  {"darkmoon", "Darkmoon Faire", {0.82, 0.48, 0.96}, {0.09, 0.05, 0.12}},
}
function NS.themeOf(key)
  for _, t in ipairs(NS.THEMES) do if t[1] == key then return t end end
  return NS.THEMES[1]
end

-- ---------------------------------------------------------------- the skin
local SK = {media = "Interface\\AddOns\\" .. (ADDON or "LootGoblin") .. "\\Media\\", fonts = "Interface\\AddOns\\" .. (ADDON or "LootGoblin") .. "\\Fonts\\"}
NS.skin = SK
SK.slate = {bg = {0.055, 0.075, 0.090}, card = {0.090, 0.125, 0.153}, raised = {0.114, 0.157, 0.192}, inset = {0.043, 0.063, 0.078},
  edge = {0.149, 0.196, 0.235}, text = {0.914, 0.933, 0.949}, mute = {0.620, 0.671, 0.714}}
SK.TINT = 0.85 -- how far the slate leans toward the theme's colour (Leon's Academy 3.15.3)
-- a font from the addon's Fonts folder, or the fallback when the file isn't there yet
function SK.font(file, fallback)
  if SK.probeFS == nil then SK.probeFS = (UIParent and UIParent.CreateFontString) and UIParent:CreateFontString(nil, "OVERLAY") or false end
  local path = SK.fonts .. file
  if SK.probeFS and SK.probeFS:SetFont(path, 12, "") == false then SK.fontMissing = true; return fallback end
  return path
end
-- the corner sizes Media has a picture for. Any other size found no file and drew nothing in game (Leon's Academy
-- 3.14.5), so every request snaps to one of these
function SK.snap(r)
  r = r or 12
  if r >= 10 then return 12 elseif r >= 6 then return 8 end
  return 4
end
-- the corner size for a height: r12 for cards, r8 for buttons and short cards, r4 under 20 high
function SK.radius(r, h)
  if h and h < 20 then return 4 end
  if h and h < 32 and r > 8 then return 8 end
  return r
end
function SK.place(t, pad)
  if pad then t:SetPoint("TOPLEFT", pad[1], pad[2]); t:SetPoint("BOTTOMRIGHT", pad[3], pad[4]) else t:SetAllPoints() end
end
function SK.tint(t, r, g, b, a) t:SetVertexColor(r, g, b, a or 1) end
-- (1.1.0) Square edges (Settings > Look > Edges): every shape is a flat fill and every outline four 1px lines, so the
-- whole window is square. Set once when the kit is built, like the theme: a change shows after Reload UI.
-- The outline's lines answer to the same calls as one texture (colour, show, hide), so callers don't care which.
function SK.lines(parent, layer, c, a, pad)
  local L = {}
  local x1, y1, x2, y2 = 0, 0, 0, 0
  if pad then x1, y1, x2, y2 = pad[1], pad[2], pad[3], pad[4] end
  for i, p in ipairs({{"TOPLEFT", x1, y1, "TOPRIGHT", x2, y1, "h"}, {"BOTTOMLEFT", x1, y2, "BOTTOMRIGHT", x2, y2, "h"},
      {"TOPLEFT", x1, y1, "BOTTOMLEFT", x1, y2, "v"}, {"TOPRIGHT", x2, y1, "BOTTOMRIGHT", x2, y2, "v"}}) do
    local t = parent:CreateTexture(nil, layer or "BORDER")
    t:SetColorTexture(c[1], c[2], c[3], a or 1)
    t:SetPoint(p[1], p[2], p[3]); t:SetPoint(p[4], p[5], p[6])
    if p[7] == "h" then t:SetHeight(1) else t:SetWidth(1) end
    L[i] = t
  end
  local proxy = {lines = L, square = true}
  function proxy:SetColorTexture(r, g, b, al) for _, t in ipairs(self.lines) do t:SetColorTexture(r, g, b, al or 1) end end
  proxy.SetVertexColor = proxy.SetColorTexture
  function proxy:SetAlpha(al) for _, t in ipairs(self.lines) do t:SetAlpha(al) end end
  function proxy:Show() for _, t in ipairs(self.lines) do t:Show() end end
  function proxy:Hide() for _, t in ipairs(self.lines) do t:Hide() end end
  function proxy:SetShown(on) if on then self:Show() else self:Hide() end end
  return proxy
end
-- a rounded shape on parent, tinted c at alpha a; edge: the outline only (nil when the files aren't there yet)
function SK.shape(parent, layer, c, a, r, edge, sub, pad)
  r = SK.snap(r)
  if SK.square then
    if edge then return SK.lines(parent, layer, c, a or c[4] or 1, pad) end
    local f = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
    f:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
    SK.place(f, pad)
    return f
  end
  local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
  local file = SK.media .. "r" .. r .. (edge and "e" or "")
  if SK.flat or t:SetTexture(file) == false then
    SK.flat = true
    if edge then t:Hide(); return nil end
    t:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
    SK.place(t, pad)
    return t, true
  end
  local m = r + 2
  if t.SetTextureSliceMargins then
    t:SetTextureSliceMargins(m, m, m, m)
    if t.SetTextureSliceMode then t:SetTextureSliceMode(0) end
  end
  SK.place(t, pad)
  t.SetColorTexture = SK.tint
  t:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
  return t
end
local function lum(c) return c[1] * 0.299 + c[2] * 0.587 + c[3] * 0.114 end
-- c moved SK.TINT of the way toward the accent, the accent first brought to c's brightness (the hue moves, not the light)
function SK.themed(c, acc, k)
  k = k or SK.TINT
  local la = lum(acc)
  if la <= 0 then return {c[1], c[2], c[3], 1} end
  local f = lum(c) / la
  local out = {}
  for i = 1, 3 do out[i] = math.max(0, math.min(1, c[i] * (1 - k) + acc[i] * f * k)) end
  out[4] = 1
  return out
end
local function hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

-- ---------------------------------------------------------------- the kit
function NS.makeKit()
  if NS.kit then return NS.kit end
  local TH = NS.themeOf(NS.cfg().theme)
  local A = TH[3]
  SK.square = NS.cfg().edges == "square"
  local S = SK.slate
  local th = function(c) return SK.themed(c, A) end
  local C = {
    bg = th(S.bg), card = th(S.card), card2 = th(S.raised), deep = th(S.inset), edge = th(S.edge), line = {A[1], A[2], A[3]},
    ink = lum(A) > 0.5 and {0.063, 0.086, 0.102} or {1, 1, 1},
    text = S.text, mute = S.mute, gold = {1, 0.83, 0.35}, red = {1, 0.42, 0.5}, green = {0.31, 0.88, 0.63},
  }
  NS.C.brand = hex(A)
  local FONT = SK.font("Inter-Regular.ttf", STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF")
  local BOLD = SK.font("Inter-SemiBold.ttf", FONT)
  local BRAND = SK.font("GreatVibes-Regular.ttf", "Fonts\\MORPHEUS.TTF")
  local K = {C = C, FONT = FONT, BOLD = BOLD, BRAND = BRAND, theme = TH}
  NS.kit = K

  function K.tex(parent, layer, c, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
    return t
  end
  function K.text(parent, size, c, font, layer)
    local s = parent:CreateFontString(nil, layer or "OVERLAY")
    s:SetFont(font or FONT, size or 12, "")
    local col = c or C.text
    s:SetTextColor(col[1], col[2], col[3], col[4] or 1)
    s:SetJustifyH("LEFT")
    s:SetWordWrap(false)
    return s
  end
  -- a rounded slate fill and outline on f (f.bg, f.edge)
  function K.dress(f, c, a, ec, r)
    f.bg = SK.shape(f, "BACKGROUND", c, a, r)
    f.edge = SK.shape(f, "BORDER", ec or C.edge, 1, r, true)
    return f
  end
  function K.card(parent, w, h, c)
    local f = CreateFrame("Frame", nil, parent)
    if w then f:SetSize(w, h) end
    K.dress(f, c or C.card, 1, C.edge, SK.radius(12, h))
    return f
  end
  -- small grey capitals over a group
  function K.label(parent, s)
    local t = K.text(parent, 10, C.mute, BOLD)
    t:SetText(string.upper(s))
    return t
  end
  -- a button: raised slate, or (primary, or on) the accent with ink-coloured text
  function K.button(parent, txt, w, h, primary)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h or 24)
    local r = SK.radius(8, h or 24)
    K.dress(b, primary and C.line or C.card2, 1, primary and C.line or C.edge, r)
    b.hl = SK.shape(b, "HIGHLIGHT", {1, 1, 1}, 0.07, r)
    b.t = K.text(b, 12, primary and C.ink or C.text, BOLD)
    b.t:SetPoint("CENTER")
    b.t:SetText(txt)
    b.primary = primary
    function b:SetLabel(s) self.t:SetText(s) end
    function b:SetOn(on)
      self.on = on
      local c = (on or self.primary) and C.line or C.card2
      if self.bg then self.bg:SetColorTexture(c[1], c[2], c[3], 1) end
      local tc = (on or self.primary) and C.ink or C.text
      self.t:SetTextColor(tc[1], tc[2], tc[3])
    end
    -- greyed out and unclickable, with a reason in its tooltip
    function b:SetUsable(ok, why)
      self.why = (not ok) and why or nil
      if self.SetEnabled then self:SetEnabled(ok and true or false) end
      self:SetAlpha(ok and 1 or 0.45)
    end
    b:SetScript("OnEnter", function(self)
      if not (self.tip or self.why) or not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(self.t:GetText() or "")
      if self.tip then GameTooltip:AddLine(self.tip, 1, 1, 1, true) end
      if self.why then GameTooltip:AddLine(self.why, 1, 0.42, 0.5, true) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    if b.SetMotionScriptsWhileDisabled then b:SetMotionScriptsWhileDisabled(true) end
    return b
  end
  -- a thin progress bar in the accent
  function K.bar(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f.track = SK.shape(f, "BACKGROUND", {1, 1, 1}, 0.08, 4)
    f.fill = K.tex(f, "ARTWORK", C.line)
    f.fill:SetPoint("TOPLEFT"); f.fill:SetPoint("BOTTOMLEFT")
    f.w = w
    function f:Set(frac)
      frac = math.max(0, math.min(1, frac or 0))
      self.fill:SetWidth(math.max(0.01, self.w * frac))
      self.fill:SetShown(frac > 0)
    end
    f:Set(0)
    return f
  end
  -- a row of choices; get() returns the current value, set(v) picks one
  function K.seg(parent, opts, get, set, w)
    local f = CreateFrame("Frame", nil, parent)
    local x = 0
    f.btns = {}
    for _, o in ipairs(opts) do
      local b = K.button(f, o[2], w or 70, 22)
      b:SetPoint("TOPLEFT", x, 0)
      b.value = o[1]
      b.tip = o[3]
      b:SetScript("OnClick", function() set(o[1]); f:Sync() end)
      table.insert(f.btns, b)
      x = x + (w or 70) + 6
    end
    f:SetSize(math.max(1, x - 6), 22)
    function f:Sync() local v = get(); for _, b in ipairs(self.btns) do b:SetOn(b.value == v) end end
    f:Sync()
    return f
  end
  -- an on/off box with a label
  function K.toggle(parent, txt, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(240, 20)
    b.box = CreateFrame("Frame", nil, b)
    b.box:SetSize(16, 16); b.box:SetPoint("LEFT")
    K.dress(b.box, C.deep, 1, C.edge, 4)
    b.dot = SK.shape(b.box, "ARTWORK", C.line, 1, 4, nil, nil, {3, -3, -3, 3})
    b.t = K.text(b, 12, C.text)
    b.t:SetPoint("LEFT", b.box, "RIGHT", 8, 0)
    b.t:SetText(txt)
    function b:Sync() if self.dot then self.dot:SetShown(get() and true or false) end end
    b:SetScript("OnClick", function(self) set(not get()); self:Sync() end)
    b:Sync()
    return b
  end
  -- the game's item icon for an id
  function K.icon(parent, size)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return t
  end

  -- a list of rows that scrolls with the mouse wheel. cols: {{title, width, get(row) -> text, right = true,
  -- icon = true (get returns an item id), button = "label" with click(row)}}. onClick(row) for the whole row.
  function K.list(parent, w, h, cols, rowH, onClick)
    rowH = rowH or 22
    local L = K.card(parent, w, h, C.deep)
    L.cols, L.data, L.off = cols, {}, 0
    L.n = math.max(1, math.floor((h - 30) / rowH))
    local x = 10
    for _, c in ipairs(cols) do
      c.x = x
      if c[1] and c[1] ~= "" then
        local hd = K.label(L, c[1])
        hd:SetPoint("TOPLEFT", x, -9)
        if c.right then hd:SetWidth(c[2] - 6); hd:SetJustifyH("RIGHT") end
      end
      x = x + c[2]
    end
    L.rows = {}
    for i = 1, L.n do
      local r = CreateFrame("Button", nil, L)
      r:SetSize(w - 12, rowH)
      r:SetPoint("TOPLEFT", 6, -26 - (i - 1) * rowH)
      r.hl = SK.shape(r, "HIGHLIGHT", {1, 1, 1}, 0.05, 4)
      r.sel = SK.shape(r, "BACKGROUND", C.line, 0.14, 4)
      r.sel:Hide()
      r.cells = {}
      for k, c in ipairs(cols) do
        if c.icon then
          local t = K.icon(r, rowH - 6)
          t:SetPoint("LEFT", c.x - 6, 0)
          r.cells[k] = t
        elseif c.button then
          local b = K.button(r, c.button, c[2] - 8, rowH - 4)
          b:SetPoint("LEFT", c.x - 6, 0)
          b:SetScript("OnClick", function() if r.row and c.click then c.click(r.row) end end)
          r.cells[k] = b
        else
          local t = K.text(r, 12, C.text)
          t:SetPoint("LEFT", c.x - 6, 0)
          t:SetWidth(c[2] - 6)
          if c.right then t:SetJustifyH("RIGHT") end
          r.cells[k] = t
        end
      end
      r:SetScript("OnClick", function(self) if self.row and onClick then onClick(self.row) end end)
      r:SetScript("OnEnter", function(self)
        local id = self.row and (self.row.key or self.row.id or self.row.itemID)
        if not (id and GameTooltip) then return end
        local it = type(id) == "string" and NS.P.item(id)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if it and it.link and GameTooltip.SetHyperlink then GameTooltip:SetHyperlink(it.link)
        elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(NS.baseId(id)) end
        GameTooltip:Show()
      end)
      r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
      L.rows[i] = r
    end
    L.empty = K.text(L, 12, C.mute)
    L.empty:SetPoint("TOP", 0, -60)
    L.empty:SetWidth(w - 40); L.empty:SetJustifyH("CENTER"); L.empty:SetWordWrap(true)
    L.more = K.text(L, 10, C.mute)
    L.more:SetPoint("BOTTOMRIGHT", -10, 6)
    L:EnableMouseWheel(true)
    L:SetScript("OnMouseWheel", function(self, d)
      self.off = math.max(0, math.min(math.max(0, #self.data - self.n), self.off - d * 3))
      self:Draw()
    end)
    function L:SetData(d, emptyText)
      self.data = d or {}
      self.emptyText = emptyText
      self.off = math.max(0, math.min(self.off, math.max(0, #self.data - self.n)))
      self:Draw()
    end
    function L:Draw()
      for i, r in ipairs(self.rows) do
        local row = self.data[self.off + i]
        r.row = row
        if row then
          r:Show()
          r.sel:SetShown(row == self.selected)
          for k, c in ipairs(self.cols) do
            local cell = r.cells[k]
            if c.icon then cell:SetTexture(select(5, NS.item(c[3](row))))
            elseif c.button then
              local ok, why = true, nil
              if c.usable then ok, why = c.usable(row) end
              cell:SetUsable(ok, why)
            else cell:SetText(c[3](row) or "") end
          end
        else r:Hide() end
      end
      self.empty:SetText(#self.data == 0 and (self.emptyText or "") or "")
      self.more:SetText(#self.data > self.n and string.format("%d-%d of %d  (scroll)", self.off + 1, math.min(#self.data, self.off + self.n), #self.data) or "")
    end
    return L
  end
  return K
end
