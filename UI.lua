-- FSRTimer bar: a thin bar like a swing timer. Each cast that spends mana starts it over. It fills
-- across the five seconds your spirit regen is paused; when it is full, the regen is back.
local ADDON, ns = ...

local HEIGHT, INSET, FADE = 14, 3, 0.4
local BLUE, GREEN = { 0.25, 0.55, 1 }, { 0.3, 0.85, 0.3 }
local DEFAULT_POINT = { "CENTER", "CENTER", 0, -150 }
ns.FADE, ns.BLUE, ns.GREEN = FADE, BLUE, GREEN

local function say(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffFSRTimer|r: " .. msg)
end

local frame = CreateFrame("Frame", "FSRTimerFrame", UIParent, "BackdropTemplate")
frame:SetSize(ns.DEFAULTS.width, HEIGHT + 2 * INSET)
frame:SetFrameStrata("MEDIUM")
frame:SetClampedToScreen(true)
frame:SetMovable(true)
frame:RegisterForDrag("LeftButton")
frame:SetBackdrop({
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 10,
	insets = { left = 2, right = 2, top = 2, bottom = 2 },
})
frame:SetBackdropColor(0.04, 0.04, 0.07, 0.85)
frame:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
frame:Hide()
ns.frame = frame

local bar = CreateFrame("StatusBar", nil, frame)
bar:SetPoint("TOPLEFT", INSET, -INSET)
bar:SetPoint("BOTTOMRIGHT", -INSET, INSET)
bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
bar:SetMinMaxValues(0, ns.DURATION)
bar:SetValue(0)
frame.bar = bar

local spark = bar:CreateTexture(nil, "OVERLAY")
spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
spark:SetBlendMode("ADD")
spark:SetSize(16, HEIGHT * 2)
frame.spark = spark

frame.label = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
frame.label:SetPoint("LEFT", 4, 0)
frame.time = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
frame.time:SetPoint("RIGHT", -4, 0)

-- Drawing -------------------------------------------------------------------------------------

local function barWidth() return ns.WidthArg(ns.db.width) or ns.DEFAULTS.width end

local function fill(elapsed, color)
	bar:SetValue(elapsed)
	bar:SetStatusBarColor(color[1], color[2], color[3])
	spark:ClearAllPoints()
	spark:SetPoint("CENTER", bar, "LEFT", (barWidth() - 2 * INSET) * elapsed / ns.DURATION, 0)
end

-- The bar redraws every frame only while it runs or fades; otherwise it costs nothing.
local ticking = false
local function onUpdate() ns.Draw(GetTime()) end
local function tick(on)
	if on == ticking then return end
	ticking = on
	frame:SetScript("OnUpdate", on and onUpdate or nil)
end

function ns.Draw(now)
	local db = ns.db
	if not db then return end
	if not db.enabled then
		tick(false)
		return frame:Hide()
	end
	local left = ns.Remaining(now)
	if left then
		fill(ns.DURATION - left, BLUE)
		spark:Show()
		frame.label:SetText("5 sec rule")
		frame.time:SetText(string.format("%.1f", left))
		frame:SetAlpha(1)
		frame:Show()
		return tick(true)
	end
	fill(ns.DURATION, GREEN)
	spark:Hide()
	frame.time:SetText("")
	frame.label:SetText(db.locked and "Regen" or "FSRTimer: drag me, then /fsr lock")
	if not db.locked or db.showIdle then
		frame:SetAlpha(1)
		frame:Show()
		return tick(false)
	end
	-- The five seconds just ended: flash green and fade out.
	local ends = ns.EndsAt()
	if ends and now - ends < FADE and frame:IsShown() then
		frame:SetAlpha(1 - (now - ends) / FADE)
		return tick(true)
	end
	tick(false)
	frame:SetAlpha(1)
	frame:Hide()
end

-- Size, mouse and spot from the settings. A locked bar lets clicks through to the world.
function ns.ApplyLayout()
	local db = ns.db
	frame:SetWidth(barWidth())
	frame:EnableMouse(not db.locked)
	frame:ClearAllPoints()
	local p = db.point or DEFAULT_POINT
	frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

-- Only a drag that really moved the bar saves a spot; on a locked bar the gesture does nothing.
frame:SetScript("OnDragStart", function()
	if ns.db.locked then return end
	frame.moving = true
	frame:StartMoving()
end)
frame:SetScript("OnDragStop", function()
	if not frame.moving then return end
	frame.moving = false
	frame:StopMovingOrSizing()
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	ns.db.point = { point, relativePoint, x, y }
end)

-- Events ------------------------------------------------------------------------------------

local function readMana()
	local ok, mana = pcall(UnitPower, "player", ns.MANA)
	if ok then return mana end
	return nil
end

local events = CreateFrame("Frame")
ns.events = events
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")

events:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
	if event == "ADDON_LOADED" then
		if arg1 ~= ADDON then return end
		ns.InitDB()
		if ns.SetupOptions then ns.SetupOptions() end
		ns.ApplyLayout()
		ns.SetMana(readMana())
		ns.Draw(GetTime())
	elseif not ns.db then
		return
	elseif event == "PLAYER_ENTERING_WORLD" then
		ns.SetMana(readMana())
	elseif event == "UNIT_SPELLCAST_SUCCEEDED" or event == "UNIT_SPELLCAST_CHANNEL_START" then
		local now = GetTime()
		local dropped = ns.NoteMana(readMana(), now) -- the mana may already be down when the cast event lands
		if ns.NoteCast(arg3, now) or dropped then ns.Draw(now) end
	elseif event == "UNIT_POWER_FREQUENT" then
		if arg2 ~= "MANA" then return end
		local now = GetTime()
		if ns.NoteMana(readMana(), now) then ns.Draw(now) end
	end
end)

-- Slash commands ------------------------------------------------------------------------------

local function onOff(word, current)
	if word == "on" then return true end
	if word == "off" then return false end
	return not current
end

local function redraw()
	ns.ApplyLayout()
	ns.Draw(GetTime())
end
ns.Redraw = redraw

local function help()
	local db = ns.db
	local function state(v) return v and "on" or "off" end
	say("version " .. ns.VERSION .. ". The bar fills over the 5 seconds after you spend mana. When it is full, "
		.. "your spirit regen is back.")
	local lines = {
		"/fsr on | off  - the bar (now " .. state(db.enabled) .. ")",
		"/fsr unlock | lock  - drag the bar, /fsr reset puts it back",
		"/fsr idle  - keep the bar shown between casts (now " .. state(db.showIdle) .. ")",
		"/fsr width <" .. ns.WIDTH_MIN .. "-" .. ns.WIDTH_MAX .. ">  - the bar's width (now " .. barWidth() .. ")",
		"/fsr test  - run the 5 seconds once to see the bar",
		"/fsr config  - the settings panel",
	}
	for _, l in ipairs(lines) do DEFAULT_CHAT_FRAME:AddMessage("  " .. l) end
end

function ns.Slash(input)
	local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	cmd, rest = cmd:lower(), rest:lower()
	local db = ns.db
	if cmd == "" or cmd == "help" then return help() end
	if cmd == "config" or cmd == "options" then
		if not (ns.OpenOptions and ns.OpenOptions()) then say("this client has no settings panel; use the commands") end
		return
	end
	if cmd == "on" or cmd == "off" then
		db.enabled = cmd == "on"
		say("bar " .. cmd)
		return redraw()
	end
	if cmd == "lock" or cmd == "unlock" then
		db.locked = cmd == "lock"
		say(db.locked and "bar locked" or "bar unlocked: drag it, then /fsr lock")
		return redraw()
	end
	if cmd == "reset" then
		db.point = nil
		say("bar back to its first spot")
		return redraw()
	end
	if cmd == "idle" then
		db.showIdle = onOff(rest, db.showIdle)
		say("keep the bar shown between casts: " .. (db.showIdle and "on" or "off"))
		return redraw()
	end
	if cmd == "width" then
		local w = ns.WidthArg(rest)
		if not w then return say("usage: /fsr width <" .. ns.WIDTH_MIN .. "-" .. ns.WIDTH_MAX .. ">, for example /fsr width 250") end
		db.width = w
		say("bar width " .. w)
		return redraw()
	end
	if cmd == "test" then
		if not db.enabled then return say("the bar is off; /fsr on first") end
		ns.Start(GetTime())
		return ns.Draw(GetTime())
	end
	say("unknown command; type /fsr for help")
end

SLASH_FSRTIMER1 = "/fsrtimer"
SLASH_FSRTIMER2 = "/fsr"
SlashCmdList.FSRTIMER = ns.Slash

-- Left-click turns the bar on or off; right-click opens the settings panel.
function FSRTimer_OnAddonCompartmentClick(_, input)
	local button = type(input) == "table" and input.buttonName or input
	if button == "RightButton" then return ns.Slash("config") end
	ns.Slash(ns.db and ns.db.enabled and "off" or "on")
end
