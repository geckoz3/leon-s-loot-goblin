-- Minimal WoW API mock for smoke-testing Leon's Loot Goblin outside the game.
local log = {}
_G.__log = log
local function noop() end
local Obj = {}
local DATA = {scripts=1, hooks=1, events=1, lines=1, text=1, shown=1, onClick=1, kind=1, name=1, GetItem=1, points=1, scale=1}
Obj.__index = function(t, k)
  local v = rawget(Obj, k); if v then return v end
  if DATA[k] then return nil end
  return function(self, ...) return nil end
end
function Obj:SetScript(name, fn) self.scripts = self.scripts or {}; self.scripts[name] = fn end
function Obj:HookScript(name, fn) self.hooks = self.hooks or {}; self.hooks[name] = fn end
function Obj:GetScript(name) return self.scripts and self.scripts[name] end
function Obj:SetText(t) self.text = t end
function Obj:GetText() return self.text or "" end
function Obj:Show() self.shown = true; if self.scripts and self.scripts.OnShow then self.scripts.OnShow(self) end end
function Obj:Hide() self.shown = false end
function Obj:IsShown() return self.shown end
function Obj:RegisterEvent(e) self.events = self.events or {}; self.events[e] = true end
-- (3.9.0) parents are kept, so a test can tell which card (if any) sits behind a line of text
local fonts = {}
_G.__fonts = fonts
function Obj:CreateFontString() local t = setmetatable({}, Obj); rawset(t, "_p", self); table.insert(fonts, t); return t end
-- (2.4.0) focus, for edit boxes
function Obj:SetFocus() rawset(self, "_focus", true) end
function Obj:ClearFocus() rawset(self, "_focus", false) end
function Obj:HasFocus() return rawget(self, "_focus") and true or false end
-- (2.3.0) lines for charts: their two ends are kept
function Obj:CreateLine() local t = setmetatable({}, Obj); rawset(t, "_p", self); return t end
function Obj:SetStartPoint(p, x, y) rawset(self, "_a", {x, y}) end
function Obj:SetEndPoint(p, x, y) rawset(self, "_b", {x, y}) end
function Obj:GetParent() return rawget(self, "_p") end
function Obj:SetParent(p) rawset(self, "_p", p) end
function Obj:SetPoint(p, rel, rp, x, y)
  self.points = self.points or {}
  if type(rel) ~= "table" then rel, rp, x, y = nil, p, rel, rp end
  table.insert(self.points, {p, rel, rp or p, x or 0, y or 0})
end
function Obj:ClearAllPoints() self.points = nil end
-- sizes and scrolling, for layout checks (the sidebar's scroll)
function Obj:SetSize(w, h) rawset(self, "_w", w); rawset(self, "_h", h) end
function Obj:SetWidth(w) rawset(self, "_w", w) end
function Obj:SetHeight(h) rawset(self, "_h", h) end
function Obj:GetWidth() return rawget(self, "_w") end
function Obj:GetHeight() return rawget(self, "_h") end
function Obj:SetVerticalScroll(v) rawset(self, "_vs", v) end
function Obj:GetVerticalScroll() return rawget(self, "_vs") or 0 end
function Obj:SetAlpha(v) rawset(self, "_a", v) end
function Obj:GetAlpha() return rawget(self, "_a") or 1 end
-- frame levels: unset is 1, so a frame that must sit above another has to say so (a later frame wins a tie in game)
function Obj:SetFrameLevel(v) rawset(self, "_lvl", v) end
-- (3.10.1) remember the font a font string was given (the gold tracker test checks which one draws the total)
function Obj:SetFont(f, size, flags) rawset(self, "_font", f); return true end
function Obj:GetFont() return rawget(self, "_font"), 12, "" end
function Obj:GetFrameLevel() return rawget(self, "_lvl") or 1 end
function Obj:SetScale(v) self.scale = v end
function Obj:GetScale() return self.scale or 1 end
function Obj:GetPoint(i)
  local pt = self.points and self.points[i or 1]
  if not pt then return "CENTER", nil, "CENTER", 0, 0 end
  return pt[1], pt[2], pt[3], pt[4], pt[5]
end
function Obj:AddLine(t) self.lines = self.lines or {}; table.insert(self.lines, t) end
function Obj:AddDoubleLine(a, b) self.lines = self.lines or {}; table.insert(self.lines, a .. " || " .. b) end
local frames = {}
function CreateFrame(kind, name, parent, template) local f = setmetatable({kind = kind, name = name}, Obj); rawset(f, "_p", parent); table.insert(frames, f); if name then _G[name] = f end; return f end
_G.__frames = frames
UIParent = setmetatable({}, Obj); UISpecialFrames = {}; BackdropTemplateMixin = {}
ChatFontNormal = {}
DEFAULT_CHAT_FRAME = {AddMessage = function(_, m) table.insert(log, m) end}
GameTooltip = setmetatable({}, Obj); ItemRefTooltip = setmetatable({}, Obj)
SlashCmdList = {}
function GetServerTime() return 1797000000 end
function InCombatLockdown() return false end
