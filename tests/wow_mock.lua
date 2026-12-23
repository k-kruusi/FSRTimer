-- A small stand-in for the WoW client API, enough to run FSRTimer's files outside the game.
-- Only what the addon calls is modelled; unknown frame methods are no-ops.
MOCK = { now = 1000, frames = {}, chat = {}, mana = 1000, costs = {} }
local M = MOCK

-- A secret acts like the game's: type() calls it a number, but comparing or doing arithmetic with it
-- errors, so a missing issecretvalue guard fails a test.
M.SECRET = newproxy(true)
local secretMeta = getmetatable(M.SECRET)
secretMeta.__tostring = function() return "<secret>" end
local function refuse() error("attempt to use a secret value", 2) end
for _, event in ipairs({ "__lt", "__le", "__add", "__sub", "__mul", "__div", "__mod", "__pow", "__unm", "__concat", "__len" }) do
	secretMeta[event] = refuse
end
local realType = type
function type(v)
	if v == M.SECRET then return "number" end
	return realType(v)
end
function issecretvalue(v) return v == M.SECRET end

function GetTime() return M.now end

Enum = { PowerType = { Mana = 0 } }

-- The player's mana: M.mana, or a secret while M.manaSecret is set.
function UnitPower(unit, powerType)
	assert(unit == "player" and powerType == 0, "UnitPower is only expected for the player's mana")
	if M.manaSecret then return M.SECRET end
	return M.mana
end

-- Spell costs: M.costs[id] is a list of { type, cost } tables, "error" to make the call fail, or nil
-- for a spell with no resource cost.
C_Spell = {
	GetSpellPowerCost = function(id)
		local c = M.costs[id]
		if c == "error" then error("spell not found") end
		return c
	end,
}

-- Frames ---------------------------------------------------------------------------------------
local methods = {}
local function noop() end
local function newObject(kind)
	local o = { kind = kind, shown = true, alpha = 1, scripts = {}, events = {}, points = {} }
	return setmetatable(o, { __index = function(_, k)
		if type(k) == "string" and k:match("^%u") then return methods[k] or noop end
		return nil
	end })
end
M.newObject = newObject

function methods.Show(self) self.shown = true end
function methods.Hide(self) self.shown = false end
function methods.IsShown(self) return self.shown end
function methods.SetScript(self, name, fn) self.scripts[name] = fn end
function methods.GetScript(self, name) return self.scripts[name] end
function methods.RegisterEvent(self, e) self.events[e] = true end
-- A unit event records its units, so a test can check the addon listens to the right one.
function methods.RegisterUnitEvent(self, e, ...) self.events[e] = { ... } end
function methods.SetText(self, text) self.text = text end
function methods.GetText(self) return self.text end
function methods.SetAlpha(self, a) self.alpha = a end
function methods.GetAlpha(self) return self.alpha end
function methods.SetValue(self, v) self.value = v end
function methods.GetValue(self) return self.value end
function methods.SetStatusBarColor(self, r, g, b) self.color = { r, g, b } end
function methods.EnableMouse(self, on) self.mouse = on end
function methods.CreateFontString(self) return newObject("FontString") end
function methods.CreateTexture(self) return newObject("Texture") end
function methods.SetPoint(self, ...) self.points[#self.points + 1] = { ... } end
function methods.ClearAllPoints(self) self.points = {} end
function methods.GetPoint(self)
	if M.dropPoint then return unpack(M.dropPoint) end
	return "CENTER", UIParent, "CENTER", 0, -150
end
function methods.SetSize(self, w, h) self.width, self.height = w, h end
function methods.SetWidth(self, w) self.width = w end
function methods.StartMoving(self) self.movingStarted = true end

function CreateFrame(kind, name)
	local f = newObject(kind)
	if name then _G[name] = f end
	M.frames[#M.frames + 1] = f
	return f
end

UIParent = newObject("Frame")
-- Where a dragged frame ends up: GetPoint answers with M.dropPoint when a test sets it.
M.dropPoint = nil

DEFAULT_CHAT_FRAME = newObject("ScrollingMessageFrame")
function DEFAULT_CHAT_FRAME:AddMessage(text) M.chat[#M.chat + 1] = text end

-- Settings panel: records what the addon registers; SetValue acts like a click on the control.
M.settings = {}
Settings = { VarType = { Boolean = "boolean", Number = "number" } }
function Settings.RegisterVerticalLayoutCategory(name) return { name = name, GetID = function() return 4242 end } end
function Settings.RegisterAddOnSetting(_, variable, key, tbl, varType, name, default)
	local s = { variable = variable, key = key, tbl = tbl, varType = varType, name = name, default = default }
	function s:GetValue() return self.tbl[self.key] end
	function s:SetValue(v)
		self.tbl[self.key] = v
		if self.onChange then self.onChange(self, v) end
	end
	function s:SetValueChangedCallback(fn) self.onChange = fn end
	M.settings[key] = s
	return s
end
function Settings.CreateCheckbox(_, setting, tooltip) setting.control, setting.tooltip = "checkbox", tooltip end
function Settings.CreateSliderOptions(low, high, step) return { low = low, high = high, step = step } end
function Settings.CreateSlider(_, setting, options, tooltip)
	setting.control, setting.options, setting.tooltip = "slider", options, tooltip
end
function Settings.RegisterAddOnCategory(category) M.registeredCategory = category end
function Settings.OpenToCategory(id) M.openedCategory = id end

SlashCmdList = {}
