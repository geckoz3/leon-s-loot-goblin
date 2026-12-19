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


-- ---------------------------------------------------------------- (2.2.0) glass: the theme's art behind the window
-- Ported from Leon's Academy 3.15 (UI.lua's theme art, Themes.lua's dropdowns and strength), so both addons look and
-- pick themes the same way. The theme's loading screen fills the window; a slate shade sits over it, and the cards
-- let a little of it through. How strongly it shows is Settings > Look > Game art: Off, Soft, Medium (the default),
-- Strong. The picture and the strength change at once; the theme (its colours) after Reload UI.
-- The themes in two groups, each A to Z: the nine classes, then places from the world.
NS.THEME_CLASS = {druid = true, hunter = true, mage = true, paladin = true, priest = true, rogue = true, shaman = true,
  warlock = true, warrior = true}
function NS.themeGroups()
  local g = {{name = "Classes", list = {}}, {name = "Places", list = {}}}
  for _, t in ipairs(NS.THEMES) do table.insert(g[NS.THEME_CLASS[t[1]] and 1 or 2].list, t) end
  for _, x in ipairs(g) do table.sort(x.list, function(a, b) return a[2] < b[2] end) end
  return g
end
function NS.themeOrder()
  local out = {}
  for _, g in ipairs(NS.themeGroups()) do for _, t in ipairs(g.list) do table.insert(out, {t, g.name}) end end
  return out
end
-- (2.14.0) Theme art: each theme's loading screens from the game. (3.11.0) The Theme art page is gone: the header's
-- art dropdown and Settings > Look pick the picture, with a large preview on hover. The pictures are the game's own
-- files, shown by file ID (and path, where the game has one); nothing is copied into the addon. A theme whose picture this client doesn't have gets a plain backdrop.
local ART = {}
NS.themeArt = ART
local LSP = "Interface\\Glues\\LoadingScreens\\"
-- {file ID, path (nil when the game's name for it isn't known), name, wide (16:9; the old ones are 4:3)}
ART.screens = {
  strat = {131871, LSP .. "LoadScreenStrathome", "Stratholme"},
  scholo = {131868, LSP .. "LoadScreenScholomance", "Scholomance"},
  wsg = {131883, LSP .. "LoadScreenWarsongGulch", "Warsong Gulch"},
  av = {131861, LSP .. "LoadScreenPvPBattleground", "Alterac Valley"},
  ab = {131820, LSP .. "LoadScreenArathiBasin", "Arathi Basin"},
  maraudon = {131850, LSP .. "LoadScreenMaraudon", "Maraudon"},
  kalimdor = {131848, LSP .. "LoadScreenKalimdor", "Kalimdor"},
  ek = {131839, LSP .. "LoadScreenEasternKingdom", "Eastern Kingdoms"},
  wc = {131882, LSP .. "LoadScreenWailingCaverns", "Wailing Caverns"},
  rfk = {131865, LSP .. "LoadScreenRazorfenKraul", "Razorfen Kraul"},
  dm = {131835, LSP .. "LoadScreenDireMaul", "Dire Maul"},
  st = {131872, LSP .. "LoadScreenSunkenTemple", "Sunken Temple"},
  uld = {131876, LSP .. "LoadScreenUldaman", "Uldaman"},
  vc = {131833, LSP .. "LoadScreenDeadmines", "The Deadmines"},
  stocks = {131870, LSP .. "LoadScreenStormwindStockade", "The Stockade"},
  rfc = {131862, LSP .. "LoadScreenRagefireChasm", "Ragefire Chasm"},
  rfd = {131864, LSP .. "LoadScreenRazorfenDowns", "Razorfen Downs"},
  sfk = {131869, LSP .. "LoadScreenShadowfangKeep", "Shadowfang Keep"},
  brs = {131825, LSP .. "LoadScreenBlackrockSpire", "Blackrock Spire"},
  brd = {131824, LSP .. "LoadScreenBlackrockDepths", "Blackrock Depths"},
  mc = {131851, LSP .. "LoadScreenMoltenCore", "Molten Core"},
  bwl = {131827, LSP .. "LoadScreenBlackwingLair", "Blackwing Lair"},
  naxx = {131854, LSP .. "LoadScreenNaxxramas", "Naxxramas"},
  sm = {131852, LSP .. "LoadScreenMonastery", "Scarlet Monastery"},
  gnomer = {131841, LSP .. "LoadScreenGnomeregan", "Gnomeregan"},
  aq40 = {131819, LSP .. "LoadScreenAhnQiraj40man", "Temple of Ahn'Qiraj"},
  aq20 = {131818, LSP .. "LoadScreenAhnQiraj20man", "Ruins of Ahn'Qiraj"},
  zg = {131886, LSP .. "LoadScreenZulGurub", "Zul'Gurub"},
  zf = {131885, LSP .. "LoadScreenZulFarrak", "Zul'Farrak"},
  -- WoW: Forever's own (their file names aren't known, so by file ID)
  hyjal = {7963778, nil, "Hyjal Summit", true},
  barrow = {7963774, nil, "The Barrow Deeps", true},
  alcaz = {7963734, nil, "Alcaz Prison", true},
  drowned = {7963741, nil, "The Drowned City", true},
  kroldok = {7963780, nil, "Krol'dok Stronghold", true},
  shaper = {7963783, nil, "The Shaper's Terrace", true},
  blackmaw = {7963784, nil, "Blackmaw Hold", true},
  darkspear = {8423398, nil, "Darkspear Islands", true},
  fkalimdor = {7963779, nil, "Kalimdor (Forever)", true},
  fek = {7963776, nil, "Eastern Kingdoms (Forever)", true},
  fdalaran = {7963775, nil, "Dalaran (Forever)", true},
  fironforge = {7963781, nil, "Old Ironforge (Forever)", true},
  flordaeron = {7963782, nil, "Ruins of Lordaeron (Forever)", true},
  fexcavation = {7963777, nil, "Excavation Site (Forever)", true},
  fzephras = {7950679, nil, "Zephras Isle (Forever)", true},
  -- newer ones that may or may not be in this client
  lighthope = {1272375, LSP .. "LoadingScreen_LightHopesChapel", "Light's Hope Chapel", true},
  scarletraid = {6422642, LSP .. "LoadScreen_Classic_ScarletRaid", "Scarlet Enclave", true},
  greendragon = {6730949, LSP .. "LoadScreen_Classic_GreenDragonRaid", "Emerald Dream (green dragons)", true},
  crystalvale = {6650900, LSP .. "LoadScreen_Classic_CrystalVale", "Crystal Vale", true},
  demonfall = {6213069, LSP .. "LoadScreen_Classic_Demon_Fall_Canyon", "Demon Fall Canyon", true},
  stormcliffs = {6213070, LSP .. "LoadScreen_Classic_Storm_Cliffs", "Storm Cliffs", true},
  kzcrypts = {6514589, LSP .. "LoadScreen_Classic_KarazhanCrypts", "Karazhan Crypts", true},
  dmf = {2821800, LSP .. "LoadScreenDarkmoonIsland_ClassicLogo", "Darkmoon Island"},
  dmf2 = {534166, LSP .. "LoadScreenDarkmoonIsland", "Darkmoon Island (later)"},
  undermine = {6392587, LSP .. "Expansion10\\Main\\LoadScreen_Zone_Undermine", "Undermine", true},
  casino = {6404488, LSP .. "Expansion10\\Main\\LoadScreen_Raid_Casino", "Liberation of Undermine", true},
}
-- (3.3.0) the five 3.0 ideas are themes now (NS.THEMES); nothing is left here only to try
ART.ideas = {}
-- each theme's pictures, best fit first; "ej:<instance>" is that instance's picture in the Encounter Journal
ART.pick = {
  paladin = {"strat", "lighthope", "scholo", "ej:Stratholme"},
  warrior = {"wsg", "av", "ab", "kroldok"},
  druid = {"hyjal", "maraudon", "greendragon", "kalimdor"},
  hunter = {"fkalimdor", "wc", "rfk", "fzephras", "kalimdor"},
  mage = {"fdalaran", "dm", "crystalvale", "ej:Dire Maul"},
  priest = {"shaper", "fironforge", "st", "ek"},
  rogue = {"alcaz", "vc", "stocks", "ej:The Deadmines"},
  shaman = {"darkspear", "drowned", "rfc", "stormcliffs"},
  warlock = {"scholo", "dm", "demonfall", "kzcrypts"},
  lightshope = {"lighthope", "fek", "ek", "strat"},
  scourge = {"flordaeron", "sfk", "strat", "rfd"},
  blackrock = {"brs", "brd", "mc", "bwl", "ej:Blackrock Spire"},
  naxxramas = {"naxx", "ej:Naxxramas", "flordaeron", "ek"},
  scarlet = {"sm", "scarletraid", "ej:Scarlet Monastery"},
  undermine = {"undermine", "casino", "gnomer", "fexcavation"},
  ahnqiraj = {"aq40", "aq20", "uld", "ej:Ahn'Qiraj"},
  zulgurub = {"zg", "zf", "st", "ej:Zul'Gurub"},
  emerald = {"greendragon", "hyjal", "barrow", "maraudon"},
  winterspring = {"blackmaw", "barrow", "kalimdor"},
  darkmoon = {"dmf", "dmf2", "ek", "kalimdor"},
}
-- every theme in order (3.3.0: classes, then places, each A to Z)
function ART.themes()
  local out = {}
  for _, e in ipairs(NS.themeOrder()) do local t = e[1]; table.insert(out, {key = t[1], name = t[2], accent = t[3], tint = t[4], group = e[2]}) end
  return out
end
-- a theme's pictures: {key, name, id or art, path, wide, ej}
function ART.pictures(key)
  local out = {}
  for _, k in ipairs(ART.pick[key] or {}) do
    local ej = k:match("^ej:(.+)$")
    if ej then table.insert(out, {key = k, name = ej .. " (Encounter Journal)", ej = ej})
    else
      local s = ART.screens[k]
      if s then table.insert(out, {key = k, id = s[1], path = s[2], name = s[3], wide = s[4] and true or false,
        frame = not s[4] and not ART.noFrame[k]}) end
    end
  end
  return out
end
-- is this picture in the client? "yes" (the game knows the file), "no" (it doesn't) or "maybe" (shown by file ID and
-- the game took it, but nothing can confirm the file is there). tex, when given, gets the picture.
ART.seen = {}
function ART.probe(p, tex)
  local st, val
  if p.ej then
    st, val = "no", nil -- (Loot Goblin) no Encounter Journal pictures: only the loading screens
  else
    val = p.id
    if p.path and GetFileIDFromPath then
      local f = GetFileIDFromPath(p.path) or GetFileIDFromPath(p.path .. ".blp")
      st = f and "yes" or "no"
      if f then val = f end
    end
  end
  if tex and val then
    local ok = tex:SetTexture(val)
    if not st then st = (ok == false and "no") or (ok and "maybe") or "maybe" end
  end
  st = st or "maybe"
  ART.seen[p.key] = st
  return st, val
end
-- every picture's status, for the self-check: {key, name, status}
function ART.report(tex)
  local out, done = {}, {}
  for _, t in ipairs(ART.themes()) do
    for _, p in ipairs(ART.pictures(t.key)) do
      if not done[p.key] then done[p.key] = true; table.insert(out, {p.key, p.name, (ART.probe(p, tex))}) end
    end
  end
  return out
end

-- (3.0.0) the pictures a theme can use: the ones this client has (or may have), in order; "no" ones are left out
function ART.usable(key, tex)
  local out = {}
  for _, p in ipairs(ART.pictures(key)) do
    local st, val = ART.probe(p, tex)
    if st ~= "no" and val then table.insert(out, p) end
  end
  return out
end
-- (3.14.6) The old 4:3 loading screens carry the game's frame: a brown band across the top with the World of Warcraft
-- logo hanging below it, and a brown band across the bottom. Only the art between them is used: from 26% down (the
-- logo ends at about 24%) to 80%. The bottom band's top differs by screen: 85% on Shadowfang Keep, 81% on Stratholme
-- and Scholomance (3.15.2: 84% left a strip of it), so the cut takes the highest. The 16:9 ones, the Forever ones and
-- the Encounter Journal pictures have no frame. ART.noFrame lists 4:3 ones without it.
ART.FRAME = {0.26, 0.80}
ART.noFrame = {dmf2 = true}
-- the part of a picture that's shown: left, right, top, bottom (texture coordinates) and its width over its height
function ART.box(p)
  local sa = p.ej and 2 or (p.wide and 16 / 9 or 4 / 3)
  if p.frame then
    local v0, v1 = ART.FRAME[1], ART.FRAME[2]
    return 0, 1, v0, v1, sa / (v1 - v0)
  end
  return 0, 1, 0, 1, sa
end
-- (3.0.0) fit a picture to a w x h box: fill crops it, otherwise all of it shows with bars at the sides
function ART.fit(t, p, w, h, fill)
  t:ClearAllPoints(); t:SetPoint("CENTER")
  local u0, u1, v0, v1, sa = ART.box(p)
  local pa = w / h
  if fill then
    t:SetSize(w, h)
    if sa > pa then local f, du = pa / sa, u1 - u0; t:SetTexCoord(u0 + du * (1 - f) / 2, u1 - du * (1 - f) / 2, v0, v1)
    else local f, dv = sa / pa, v1 - v0; t:SetTexCoord(u0, u1, v0 + dv * (1 - f) / 2, v1 - dv * (1 - f) / 2) end
  else
    t:SetTexCoord(u0, u1, v0, v1)
    if sa > pa then t:SetSize(w, w / sa) else t:SetSize(h * sa, h) end
  end
end


local function cfg() return NS.cfg() end
SK.cards = {}
-- how strongly the art shows: 0 Off, 1 Soft, 2 Medium (the default), 3 Strong: the shade over it thins, and the cards
-- let a little through
SK.LEVEL = {
  name = {"Soft", "Medium", "Strong"},
  shade = {0.55, 0.34, 0.16},
  card = {1, 0.9, 0.8},
  note = {
    [0] = "Plain slate, no picture.",
    "A thick slate over the picture.",
    "The picture shows through the slate, and a little through the cards.",
    "The picture at its brightest; the cards let more of it through.",
  },
}
function SK.level()
  local v = tonumber(cfg().artLevel)
  if v then return math.max(0, math.min(3, math.floor(v))) end
  return 2
end
-- every card's fill and the shade, for the level (only while a picture is on show); menus stay solid
function SK.applyLevel()
  local lv = SK.level()
  local on = SK.pic and lv > 0
  SK.cardA = on and SK.LEVEL.card[lv] or 1
  local C = SK.C
  if SK.shade and C then SK.shade:SetColorTexture(C.bg[1], C.bg[2], C.bg[3], on and SK.LEVEL.shade[lv] or 0.97) end
  for _, e in ipairs(SK.cards) do
    local f, t, c = e[1], e[2], e[3]
    local a = f.solid and 1 or SK.cardA
    if t and t.SetColorTexture then t:SetColorTexture(c[1], c[2], c[3], a) end
  end
end
-- a theme's picture: the one you picked when this client has it, else the first it has; tex gets it when given
function SK.picFor(key, tex)
  local A = NS.themeArt
  local want = (cfg().artPick or {})[key]
  local first, fval, got, gval
  for _, q in ipairs(A.pictures(key)) do
    local st, val = A.probe(q, tex)
    if st ~= "no" and val then
      if not first then first, fval = q, val end
      if q.key == want then got, gval = q, val end
    end
  end
  local p = got or first
  if p and tex then A.probe(p, tex) end
  return p
end
-- the window's picture: called when the window is built, and again when the picture or the strength changes
function SK.drawArt()
  if not (SK.art and SK.win) then return end
  local p
  if SK.level() > 0 then
    p = SK.picFor(SK.theme, SK.art)
  end
  SK.pic = p
  if p then NS.themeArt.fit(SK.art, p, SK.win:GetWidth() - 4, SK.win:GetHeight() - 4, true) end
  SK.art:SetShown(p and true or false)
  SK.applyLevel()
end

-- a small picture in a box (cropped to fill it), or the theme's tint when it has none
local function thumb(t, key, p, w, h, tint)
  t:SetSize(w, h)
  if p then
    NS.themeArt.probe(p, t)
    NS.themeArt.fit(t, p, w, h, true)
    t:SetSize(w, h)
  else
    t:SetTexCoord(0, 1, 0, 1)
    local c = tint or {0.1, 0.1, 0.1}
    t:SetColorTexture(math.min(1, c[1] * 2.5), math.min(1, c[2] * 2.5), math.min(1, c[3] * 2.5), 1)
  end
end
-- a dropdown button: a colour swatch (or the picture), the name, and an arrow
function SK.dropBtn(parent, w, h)
  local b = NS.kit.button(parent, "", w, h or 26)
  b.t:SetFont(NS.kit.FONT, 12, "")
  b.sw = b:CreateTexture(nil, "ARTWORK"); b.sw:SetSize(10, 10); b.sw:SetPoint("LEFT", 8, 0); b.sw:SetColorTexture(1, 1, 1, 1)
  b.thumb = b:CreateTexture(nil, "ARTWORK"); b.thumb:Hide()
  b.arrow = b:CreateTexture(nil, "OVERLAY"); b.arrow:SetSize(14, 14); b.arrow:SetPoint("RIGHT", -4, 0)
  b.arrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollDownButton-Up"); b.arrow:SetTexCoord(0.2, 0.8, 0.25, 0.75)
  local function at(self, x)
    self.t:ClearAllPoints(); self.t:SetPoint("LEFT", x, 0); self.t:SetPoint("RIGHT", -20, 0)
    self.t:SetJustifyH("LEFT"); self.t:SetWordWrap(false)
  end
  -- a theme: its colour and name
  function b:Pick(t)
    self.thumb:Hide(); self.sw:Show()
    self.sw:SetColorTexture(t[3][1], t[3][2], t[3][3], 1)
    at(self, 24)
    self:SetLabel(t[2])
    self.t:SetTextColor(t[3][1], t[3][2], t[3][3])
    self.key = t[1]
  end
  -- a theme's picture: a small copy of it and its name
  function b:PickArt(key)
    local p = SK.picFor(key, self.thumb)
    self.sw:Hide()
    self.thumb:Show()
    thumb(self.thumb, key, p, 30, 17, NS.themeOf(key)[4])
    self.thumb:ClearAllPoints(); self.thumb:SetPoint("LEFT", 5, 0)
    at(self, 42)
    self:SetLabel(p and p.name or "No picture in this client")
    local C = SK.C
    self.t:SetTextColor(C.text[1], C.text[2], C.text[3])
    self.pic = p
  end
  at(b, 24)
  return b
end
-- the menu: columns of rows, each with a small picture, a name and (for themes) the theme's colour. One menu, shared;
-- a click anywhere else in the window closes it. cols: {{title, rows = {{label, on, fn, key, pic, accent, tint}}}}
local RW, RH = 236, 34
function SK.menuOpen(anchor, cols)
  local K, C = NS.kit, SK.C
  local M = SK.menu
  if not M then
    M = K.card(SK.win, RW, 100, C.card)
    M.solid = true
    M:SetFrameStrata("DIALOG"); M:EnableMouse(true); M:SetClampedToScreen(true)
    M.rows, M.heads = {}, {}
    M.catch = CreateFrame("Button", nil, SK.win)
    M.catch:SetAllPoints(SK.win); M.catch:SetFrameStrata("DIALOG"); M.catch:Hide()
    M.catch:SetScript("OnClick", function() M:Hide() end)
    M:SetScript("OnHide", function() M.catch:Hide(); if SK.prev then SK.prev:Hide() end end)
    SK.win:HookScript("OnHide", function() M:Hide() end)
    SK.menu = M
  end
  if M:IsShown() and M.anchor == anchor then M:Hide(); return end
  M.anchor = anchor
  for _, b in ipairs(M.rows) do b:Hide() end
  for _, h in ipairs(M.heads) do h:Hide() end
  local n, tall = 0, 0
  for ci, col in ipairs(cols) do
    local x, y = 8 + (ci - 1) * (RW + 6), -10
    local h = M.heads[ci]
    if not h then h = K.text(M, 10, C.mute, K.BOLD); M.heads[ci] = h end
    h:ClearAllPoints(); h:SetPoint("TOPLEFT", x + 4, y); h:SetText(string.upper(col.title or "")); h:Show()
    y = y - 18
    for _, r in ipairs(col.rows) do
      n = n + 1
      local b = M.rows[n]
      if not b then
        b = K.button(M, "", RW, RH - 2)
        b.t:SetFont(K.FONT, 12, ""); b.t:ClearAllPoints(); b.t:SetPoint("LEFT", 66, 0); b.t:SetPoint("RIGHT", -24, 0)
        b.t:SetJustifyH("LEFT"); b.t:SetWordWrap(false)
        b.thumb = b:CreateTexture(nil, "ARTWORK")
        b.sw = b:CreateTexture(nil, "ARTWORK"); b.sw:SetSize(10, 10); b.sw:SetPoint("RIGHT", -10, 0)
        b:SetScript("OnClick", function(self) M:Hide(); if self.row.fn then self.row.fn() end end)
        b:SetScript("OnEnter", function(self) SK.preview(M, self) end)
        b:SetScript("OnLeave", function() if SK.prev then SK.prev:Hide() end end)
        M.rows[n] = b
      end
      b.row = r
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, y)
      b:SetLabel(r.label)
      b:SetOn(r.on and true or false)
      local p = r.pic
      if r.key and not p then p = SK.picFor(r.key) end
      b.pic = p
      thumb(b.thumb, r.key, p, 52, 26, r.tint)
      b.thumb:ClearAllPoints(); b.thumb:SetPoint("LEFT", 5, 0)
      if r.accent then
        b.sw:Show(); b.sw:SetColorTexture(r.accent[1], r.accent[2], r.accent[3], 1)
        if not r.on then b.t:SetTextColor(r.accent[1], r.accent[2], r.accent[3]) end
      else b.sw:Hide() end
      b:Show()
      y = y - RH
    end
    tall = math.max(tall, -y)
  end
  M:SetSize(#cols * (RW + 6) + 10, tall + 8)
  M:ClearAllPoints(); M:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
  M:SetFrameLevel((anchor:GetFrameLevel() or 1) + 30)
  M.catch:SetFrameLevel(M:GetFrameLevel() - 1)
  M.catch:Show(); M:Show()
  return M
end
-- a large copy of a menu row's picture beside the menu while the mouse is on the row
local PVW = 360
function SK.preview(M, row)
  local p = row.pic
  local V = SK.prev
  if not p then if V then V:Hide() end; return end
  local C = SK.C
  if not V then
    V = NS.kit.card(SK.win, PVW + 16, 100, C.card)
    V.solid = true
    V:SetFrameStrata("DIALOG"); V:SetClampedToScreen(true)
    V.pic = V:CreateTexture(nil, "ARTWORK"); V.pic:SetPoint("TOP", 0, -8)
    V.name = NS.kit.text(V, 12, C.text); V.name:SetPoint("BOTTOMLEFT", 10, 8); V.name:SetPoint("BOTTOMRIGHT", -10, 8)
    SK.prev = V
  end
  local sa = select(5, NS.themeArt.box(p))
  local ph = math.floor(PVW / sa + 0.5)
  NS.themeArt.probe(p, V.pic)
  NS.themeArt.fit(V.pic, p, PVW, ph, true)
  V.pic:ClearAllPoints(); V.pic:SetPoint("TOP", 0, -8)
  V.name:SetText(p.name)
  V:SetSize(PVW + 16, ph + 38)
  V:ClearAllPoints(); V:SetPoint("TOPLEFT", M, "TOPRIGHT", 6, 0)
  V:SetFrameLevel((M:GetFrameLevel() or 1) + 2)
  V:Show()
  return V
end
-- the themes: Classes and Places side by side, each A to Z. Picking one saves it; after(), then a reload applies it
function SK.openThemeMenu(anchor, after)
  local cur, cols = cfg().theme or "undermine", {}
  for _, g in ipairs(NS.themeGroups()) do
    local rows = {}
    for _, t in ipairs(g.list) do
      local k = t[1]
      table.insert(rows, {label = t[2], key = k, accent = t[3], tint = t[4], on = k == cur,
        fn = function() cfg().theme = k; if after then after() end end})
    end
    table.insert(cols, {title = g.name, rows = rows})
  end
  return SK.menuOpen(anchor, cols)
end
-- a theme's pictures (the ones this client has): the one picked goes behind the window at once
function SK.openPicMenu(anchor, key, after)
  local bg = SK.picFor(key)
  local rows = {}
  for _, q in ipairs(NS.themeArt.usable(key)) do
    local k = q.key
    table.insert(rows, {label = q.name, pic = q, tint = NS.themeOf(key)[4], on = bg and bg.key == k,
      fn = function()
        local c = cfg(); c.artPick = c.artPick or {}
        c.artPick[key] = k
        if key == SK.theme then SK.drawArt() end
        if after then after() end
      end})
  end
  if #rows == 0 then rows[1] = {label = "No picture in this client", tint = NS.themeOf(key)[4]} end
  return SK.menuOpen(anchor, {{title = "Pictures for " .. NS.themeOf(key)[2], rows = rows}})
end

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
  SK.C, SK.theme = C, TH[1]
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
    K.dress(f, c or C.card, SK.cardA or 1, C.edge, SK.radius(12, h))
    if f.bg then table.insert(SK.cards, {f, f.bg, c or C.card}) end
    return f
  end
  -- small grey capitals over a group
  function K.label(parent, s)
    local t = K.text(parent, 10, C.mute, BOLD)
    t:SetText(string.upper(s))
    return t
  end
  -- (2.11.0) an x at the right end of a search box (holder: its dressed frame; e: the edit box inside it, which must
  -- leave 28 on the right). It shows only while there's text; a click empties the box, lets go of the cursor and
  -- calls onClear. It's only text, no fill, so it looks the same with square or rounded edges. Call it after the box's
  -- own OnTextChanged is set: it runs that first, then shows or hides the x.
  function K.clear(holder, e, onClear)
    local x = CreateFrame("Button", nil, holder)
    x:SetSize(22, 22)
    x:SetPoint("RIGHT", holder, "RIGHT", -4, 0)
    x:SetFrameLevel((e:GetFrameLevel() or 1) + 2)
    x.t = K.text(x, 13, C.mute, BOLD)
    x.t:SetPoint("CENTER", 0, 1)
    x.t:SetText("x")
    x.box = e
    function x:Sync() self:SetShown((self.box:GetText() or "") ~= "") end
    local own = e:GetScript("OnTextChanged")
    e:SetScript("OnTextChanged", function(self, user)
      x.fired = true
      if own then own(self, user) end
      x:Sync()
    end)
    x:SetScript("OnClick", function(self)
      self.fired = false
      e:SetText("")
      -- the game runs OnTextChanged on SetText; if it didn't, run it here so the page catches up
      if not self.fired then e:GetScript("OnTextChanged")(e, false) end
      e:ClearFocus()
      if onClear then onClear() end
      self:Sync()
    end)
    x:SetScript("OnEnter", function(self)
      self.t:SetTextColor(C.text[1], C.text[2], C.text[3])
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine("Clear the search")
      GameTooltip:Show()
    end)
    x:SetScript("OnLeave", function(self)
      self.t:SetTextColor(C.mute[1], C.mute[2], C.mute[3])
      if GameTooltip then GameTooltip:Hide() end
    end)
    x:Sync()
    return x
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
  -- (2.10.0) onSort(key): columns with sort = key get a clickable title; L.sortKey and L.sortDesc mark the one in use
  function K.list(parent, w, h, cols, rowH, onClick, onSort)
    rowH = rowH or 22
    local L = K.card(parent, w, h, C.deep)
    L.cols, L.data, L.off = cols, {}, 0
    -- (2.22.2) room at the bottom for the "1-20 of 110" line, so it never sits on the last row
    L.n = math.max(1, math.floor((h - 44) / rowH))
    L.heads = {}
    local x = 10
    for _, c in ipairs(cols) do
      c.x = x
      if c[1] and c[1] ~= "" then
        local hd = K.label(L, c[1])
        hd:SetPoint("TOPLEFT", x, -9)
        if c.right then hd:SetWidth(c[2] - 6); hd:SetJustifyH("RIGHT") end
        if c.sort and onSort then
          local b = CreateFrame("Button", nil, L)
          b:SetPoint("TOPLEFT", x - 4, -4); b:SetSize(c[2], 20)
          b:SetScript("OnClick", function() onSort(c.sort) end)
          b.tip = "Sort by " .. c[1]:lower() .. "; click again to turn it round."
          b.hd, b.col = hd, c
          table.insert(L.heads, b)
        end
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
        elseif c.spark then
          local sp = K.spark(r, c[2] - 8, rowH - 8)
          sp.n = c.n
          sp:SetPoint("LEFT", c.x - 6, 0)
          r.cells[k] = sp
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
      for _, b in ipairs(self.heads) do
        local on = self.sortKey == b.col.sort
        b.hd:SetText(b.col[1] .. (on and (self.sortDesc and "  v" or "  ^") or ""))
        b.hd:SetTextColor(on and C.line[1] or C.mute[1], on and C.line[2] or C.mute[2], on and C.line[3] or C.mute[3])
      end
      for i, r in ipairs(self.rows) do
        local row = self.data[self.off + i]
        r.row = row
        if row then
          r:Show()
          r.sel:SetShown(row == self.selected or (self.chosen and self.chosen(row)) or false)
          for k, c in ipairs(self.cols) do
            local cell = r.cells[k]
            if c.icon then cell:SetTexture(select(5, NS.item(c[3](row))))
            elseif c.spark then cell:Set(c[3](row))
            elseif c.button then
              local ok, why = true, nil
              if c.usable then ok, why = c.usable(row) end
              cell:SetUsable(ok, why)
              -- (2.19.0) a button whose label depends on its row
              if c.label and cell.SetLabel then cell:SetLabel(c.label(row)) end
            else cell:SetText(c[3](row) or "") end
          end
        else r:Hide() end
      end
      self.empty:SetText(#self.data == 0 and (self.emptyText or "") or "")
      self.more:SetText(#self.data > self.n and string.format("%d-%d of %d  (scroll)", self.off + 1, math.min(#self.data, self.off + self.n), #self.data) or "")
    end
    -- (2.5.0) scroll so a row shows
    function L:ScrollTo(row)
      for i, r in ipairs(self.data) do
        if r == row then
          if i <= self.off then self.off = i - 1
          elseif i > self.off + self.n then self.off = i - self.n end
          self:Draw()
          return true
        end
      end
    end
    return L
  end

  -- (2.3.0) a chart: lines (and bars) over a run of days, with a few gridlines and their values, and each day's numbers
  -- on mouse-over. f:Plot(series, opt): series = {{name, values = {v or nil, ...}, color = {r, g, b}, bar = true}};
  -- opt = {fmt = function(v) -> text, left = "first label", right = "last label", labels = {per point, for the tooltip},
  -- zero = true (start the scale at 0)}. Bars share the bottom quarter; lines use the whole height.
  -- The modern client draws lines (CreateLine); without it, each point is a dot.
  function K.chart(parent, w, h)
    local f = K.card(parent, w, h, C.deep)
    f.w, f.h = w, h
    f.padL, f.padR, f.padT, f.padB = 64, 12, 12, 22
    f.pool, f.used = {line = {}, dot = {}, bar = {}, hit = {}}, {}
    f.grid, f.gridT = {}, {}
    for i = 1, 4 do
      local g = K.tex(f, "BORDER", {1, 1, 1}, 0.06); g:SetHeight(1)
      local t = K.text(f, 9, C.mute); t:SetJustifyH("RIGHT"); t:SetWidth(f.padL - 8)
      f.grid[i], f.gridT[i] = g, t
    end
    f.left = K.text(f, 9, C.mute); f.left:SetPoint("BOTTOMLEFT", f.padL, 5)
    f.right = K.text(f, 9, C.mute); f.right:SetPoint("BOTTOMRIGHT", -f.padR, 5); f.right:SetJustifyH("RIGHT")
    f.empty = K.text(f, 12, C.mute); f.empty:SetPoint("CENTER"); f.empty:SetJustifyH("CENTER")
    f.mark = K.tex(f, "OVERLAY", {1, 1, 1}, 0.25); f.mark:SetWidth(1); f.mark:Hide()
    local function get(kind, make)
      f.used[kind] = (f.used[kind] or 0) + 1
      local x = f.pool[kind][f.used[kind]]
      if not x then x = make(); f.pool[kind][f.used[kind]] = x end
      if not x then f.used[kind] = f.used[kind] - 1; return nil end
      x:Show()
      return x
    end
    function f:Plot(series, opt)
      opt = opt or {}
      for kind, list in pairs(self.pool) do for _, x in ipairs(list) do x:Hide() end end
      self.used = {}
      self.series, self.opt = series, opt
      local n = 0
      local lo, hi = math.huge, -math.huge
      local barHi = 0
      -- a series has holes (days without a scan), so its length is its highest day, or opt.n (# can't be trusted)
      for _, s in ipairs(series) do
        for i in pairs(s.values) do if type(i) == "number" and i > n then n = i end end
      end
      n = opt.n or (opt.labels and #opt.labels) or n
      for _, s in ipairs(series) do
        for i = 1, n do
          local v = s.values[i]
          if v then
            if s.bar and not opt.bars then barHi = math.max(barHi, v) else lo, hi = math.min(lo, v), math.max(hi, v) end
          end
        end
      end
      self.n = n
      local any = hi >= lo
      self.empty:SetText(any and "" or (opt.empty or "Nothing to chart yet: scan the auction house on a few days."))
      if opt.zero and any then lo = 0 end
      if any and hi == lo then lo, hi = lo * 0.9, hi * 1.1 + 1 end
      if any then local pad = (hi - lo) * 0.08; hi = hi + pad; if not opt.zero then lo = math.max(0, lo - pad) end end
      local W2, H2 = self.w - self.padL - self.padR, self.h - self.padT - self.padB
      self.W2, self.H2, self.lo, self.hi = W2, H2, lo, hi
      local fmt = opt.fmt or function(v) return tostring(math.floor(v + 0.5)) end
      for i = 1, 4 do
        local y = self.padB + H2 * (i - 1) / 3
        local g, t = self.grid[i], self.gridT[i]
        g:ClearAllPoints(); g:SetPoint("BOTTOMLEFT", self.padL, y); g:SetPoint("BOTTOMRIGHT", -self.padR, y)
        t:ClearAllPoints(); t:SetPoint("RIGHT", self, "BOTTOMLEFT", self.padL - 6, y)
        g:SetShown(any); t:SetText(any and fmt(lo + (hi - lo) * (i - 1) / 3) or "")
      end
      self.left:SetText(any and (opt.left or "") or ""); self.right:SetText(any and (opt.right or "") or "")
      if not any or n == 0 then return end
      local function X(i) return self.padL + (n == 1 and W2 / 2 or W2 * (i - 1) / (n - 1)) end
      local function Y(v) return self.padB + H2 * (v - lo) / (hi - lo) end
      local bw = math.max(1, math.min(14, W2 / math.max(n, 1) - 2))
      -- (2.9.0) opt.bars: bars on the full scale, side by side (one per bar series), for amounts like gold
      local nb, bk = 0, {}
      if opt.bars then
        for _, s in ipairs(series) do if s.bar then nb = nb + 1; bk[s] = nb end end
        bw = math.max(2, math.min(16, (W2 / math.max(n, 1) - 4) / math.max(nb, 1)))
      end
      for _, s in ipairs(series) do
        local c = s.color or C.line
        local prevX, prevY
        for i = 1, n do
          local v = s.values[i]
          if v and s.bar and opt.bars then
            if v > 0 then
              local b = get("bar", function() return K.tex(self, "BORDER", c) end)
              if b then
                b:SetColorTexture(c[1], c[2], c[3], 0.85)
                b:ClearAllPoints()
                b:SetPoint("BOTTOM", self, "BOTTOMLEFT", X(i) + (bk[s] - (nb + 1) / 2) * (bw + 1), self.padB)
                b:SetSize(bw, math.max(1, Y(v) - self.padB))
              end
            end
          elseif v and s.bar then
            if barHi > 0 then
              local b = get("bar", function() return K.tex(self, "BORDER", c) end)
              if b then
                b:SetColorTexture(c[1], c[2], c[3], 0.35)
                b:ClearAllPoints(); b:SetPoint("BOTTOM", self, "BOTTOMLEFT", X(i), self.padB)
                b:SetSize(bw, math.max(1, H2 * 0.25 * v / barHi))
              end
            end
          elseif v then
            local x, y = X(i), Y(v)
            if prevX and self.CreateLine then
              local l = get("line", function() local l = self:CreateLine(nil, "ARTWORK"); return l end)
              if l then
                l:SetThickness(2)
                l:SetColorTexture(c[1], c[2], c[3], 1)
                l:SetStartPoint("BOTTOMLEFT", prevX, prevY); l:SetEndPoint("BOTTOMLEFT", x, y)
              end
            end
            local d = get("dot", function() return K.tex(self, "OVERLAY", c) end)
            if d then
            d:SetColorTexture(c[1], c[2], c[3], 1)
            d:ClearAllPoints(); d:SetPoint("CENTER", self, "BOTTOMLEFT", x, y); d:SetSize(n > 40 and 2 or 4, n > 40 and 2 or 4)
            end
            prevX, prevY = x, y
          else prevX, prevY = nil, nil end
        end
      end
      -- a strip per day to rest the mouse on: its numbers in a tooltip and a line down the chart
      local stripW = W2 / math.max(1, n)
      for i = 1, n do
        local hb = get("hit", function()
          local b = CreateFrame("Button", nil, self)
          b:SetScript("OnEnter", function(me)
            local ch = me.chart
            ch.mark:ClearAllPoints(); ch.mark:SetPoint("TOP", ch, "BOTTOMLEFT", me.x, ch.h - ch.padT)
            ch.mark:SetHeight(ch.H2); ch.mark:Show()
            if not GameTooltip then return end
            GameTooltip:SetOwner(me, "ANCHOR_RIGHT")
            GameTooltip:AddLine((ch.opt.labels and ch.opt.labels[me.i]) or ("Day " .. me.i))
            local fm = ch.opt.fmt or tostring
            for _, s in ipairs(ch.series) do
              local v = s.values[me.i]
              local c = s.color or C.line
              GameTooltip:AddDoubleLine(s.name or "", v and (s.fmt or fm)(v) or "-", c[1], c[2], c[3], 1, 1, 1)
            end
            -- (2.9.0) more lines for that day (what was sold and bought)
            local more = ch.opt.extra and ch.opt.extra(me.i)
            if more and #more > 0 then
              GameTooltip:AddLine(" ")
              for _, l in ipairs(more) do
                local c = l[3] or {1, 1, 1}
                GameTooltip:AddDoubleLine(l[1], l[2], c[1], c[2], c[3], 1, 1, 1)
              end
            end
            GameTooltip:Show()
          end)
          b:SetScript("OnLeave", function(me) me.chart.mark:Hide(); if GameTooltip then GameTooltip:Hide() end end)
          return b
        end)
        hb.chart, hb.i, hb.x = self, i, X(i)
        hb:ClearAllPoints(); hb:SetPoint("BOTTOMLEFT", self.padL + (i - 1) * stripW, self.padB); hb:SetSize(math.max(1, stripW), H2)
      end
    end
    return f
  end
  -- (2.3.0) a tiny chart in a list row: the last values as small bars, in the accent
  function K.spark(parent, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f.bars = {}
    function f:Set(values)
      for _, b in ipairs(self.bars) do b:Hide() end
      values = values or {}
      local n, lo, hi = self.n or 0, math.huge, -math.huge
      for i in pairs(values) do if type(i) == "number" and i > n then n = i end end
      for i = 1, n do local v = values[i]; if v then lo, hi = math.min(lo, v), math.max(hi, v) end end
      if hi < lo then return end
      local bw = math.max(1, math.floor(w / math.max(n, 1)) - 1)
      for i = 1, n do
        local v = values[i]
        if v then
          local b = self.bars[i]
          if not b then b = K.tex(self, "ARTWORK", C.line); self.bars[i] = b end
          local frac = hi > lo and (v - lo) / (hi - lo) or 0.5
          b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", (i - 1) * (bw + 1), 0)
          b:SetSize(bw, math.max(2, h * (0.2 + 0.8 * frac)))
          b:Show()
        end
      end
    end
    return f
  end
  return K
end
