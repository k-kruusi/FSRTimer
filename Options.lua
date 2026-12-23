-- FSRTimer settings panel, in the game's own Options > AddOns list. Every control writes straight
-- into FSRTimerDB, the same values the /fsr commands change, and redraws the bar.
local _, ns = ...

function ns.SetupOptions()
	if ns.category or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
	local db = ns.db
	local category = Settings.RegisterVerticalLayoutCategory("FSRTimer")

	local function add(key, varType, name)
		local setting = Settings.RegisterAddOnSetting(category, "FSRTimer_" .. key, key, db, varType, name, ns.DEFAULTS[key])
		if setting.SetValueChangedCallback then
			setting:SetValueChangedCallback(function() ns.Redraw() end)
		end
		return setting
	end
	local function checkbox(key, name, tooltip)
		Settings.CreateCheckbox(category, add(key, Settings.VarType.Boolean, name), tooltip)
	end

	checkbox("enabled", "Show the bar", "Show the five second rule bar after each cast that spends mana.")
	checkbox("showIdle", "Keep the bar shown between casts", "Leave the bar on screen, full and green, while your "
		.. "mana regenerates. Untick to hide it once the five seconds are up.")
	checkbox("locked", "Lock the bar", "Untick to drag the bar somewhere else.")
	local options = Settings.CreateSliderOptions(ns.WIDTH_MIN, ns.WIDTH_MAX, 10)
	if options.SetLabelFormatter and MinimalSliderWithSteppersMixin then
		options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v)
			return tostring(ns.WidthArg(v) or v)
		end)
	end
	Settings.CreateSlider(category, add("width", Settings.VarType.Number, "Bar width"), options,
		"How wide the bar is, in pixels.")

	Settings.RegisterAddOnCategory(category)
	ns.category = category
end

-- Opens the panel; false when the game has no settings panel to open.
function ns.OpenOptions()
	if not (ns.category and Settings and Settings.OpenToCategory) then return false end
	Settings.OpenToCategory(ns.category:GetID())
	return true
end
