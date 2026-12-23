-- FSRTimer behaviour tests. Run through tests/run_lua_tests.py (Lua 5.1, like the game).
local M = MOCK
local ns = {}

-- Load the addon exactly as the TOC lists it, each file getting (addonName, namespace).
local toc = assert(io.open(ROOT .. "/FSRTimer.toc", "rb"))
local files = {}
for line in toc:lines() do
	line = line:gsub("%s+$", "")
	if line ~= "" and not line:match("^#") then files[#files + 1] = line:gsub("\\", "/") end
end
toc:close()
for _, rel in ipairs(files) do
	local f = assert(io.open(ROOT .. "/" .. rel, "rb"), "TOC lists a missing file: " .. rel)
	local src = f:read("*a")
	f:close()
	assert(loadstring(src, "@" .. rel))("FSRTimer", ns)
end

-- Only events the addon registered can reach it in the game, so a test may fire only those.
local function fire(event, ...)
	local registered = ns.events.events[event]
	assert(registered, event .. " fired in a test, but the addon never registers it")
	if type(registered) == "table" then
		local unit, heard = ..., false
		for _, u in ipairs(registered) do heard = heard or u == unit end
		assert(heard, event .. " for " .. tostring(unit) .. " fired in a test, but the addon only listens for "
			.. table.concat(registered, ", "))
	end
	ns.events.scripts.OnEvent(ns.events, event, ...)
end

fire("ADDON_LOADED", "FSRTimer")

-- Fixture spells, far from real spell IDs.
local BOLT, WAND, STRIKE, ODD, FORM = 99001, 99002, 99003, 99004, 99005
local function fixtures()
	return {
		[BOLT] = { { type = 0, cost = 50, costPercent = 0, costPerSec = 0 } },  -- a plain mana spell
		[WAND] = nil,                                                           -- Shoot: no cost at all
		[STRIKE] = { { type = 1, cost = 15, costPercent = 0, costPerSec = 0 } }, -- a rage spell
		[ODD] = "error",                                                        -- the game cannot say
		[FORM] = { { type = 0, cost = 0, costPercent = 35, costPerSec = 0 } },  -- a share of base mana
	}
end

local frame = ns.frame
local function reset()
	M.now, M.mana, M.manaSecret, M.chat, M.dropPoint, M.openedCategory = 1000, 1000, false, {}, nil, nil
	M.costs = fixtures()
	local db = ns.db
	for k, v in pairs(ns.DEFAULTS) do db[k] = v end
	db.point = nil
	ns.ResetState()
	fire("PLAYER_ENTERING_WORLD")
	ns.Redraw()
end

local passed, failures = 0, {}
local function test(name, fn)
	reset()
	local ok, err = pcall(fn)
	if ok then passed = passed + 1 else failures[#failures + 1] = name .. ": " .. tostring(err) end
end
local function eq(actual, expected, what)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
	end
end
local function near(actual, expected, what)
	if type(actual) ~= "number" or math.abs(actual - expected) > 1e-6 then
		error(string.format("%s: expected about %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
	end
end
local function truthy(v, what) if not v then error((what or "condition") .. " was false", 2) end end
local function sameColor(c, expected) return c and c[1] == expected[1] and c[2] == expected[2] and c[3] == expected[3] end

local function succeeded(spell) fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-1", spell) end
local function mana(value, token)
	M.mana = value
	fire("UNIT_POWER_FREQUENT", "player", token or "MANA")
end
-- A cast that spends mana, with the game's two events in either order.
local function spend(spell, cost, dropFirst)
	if dropFirst then
		mana(M.mana - cost)
		succeeded(spell)
	else
		succeeded(spell)
		mana(M.mana - cost)
	end
end
-- Time passes; the bar's per-frame redraw runs if it is on.
local function advance(seconds)
	M.now = M.now + seconds
	local onUpdate = frame.scripts.OnUpdate
	if onUpdate then onUpdate(frame, seconds) end
end
local function running() return frame.shown and frame.scripts.OnUpdate ~= nil end
local function slash(text) SlashCmdList.FSRTIMER(text) end
local function sparkX() return frame.spark.points[1][4] end

-- Starting --------------------------------------------------------------------------------------

test("a cast that spends mana starts the bar", function()
	eq(frame.shown, false, "hidden before any cast")
	spend(BOLT, 50)
	truthy(running(), "the bar runs")
	eq(frame.bar.value, 0, "fill")
	eq(frame.time.text, "5.0", "time left")
	eq(frame.label.text, "5 sec rule", "label")
	truthy(sameColor(frame.bar.color, ns.BLUE), "blue while regen is paused")
end)

test("the mana drop can land before the cast event", function()
	spend(BOLT, 50, true)
	truthy(running(), "the bar runs")
	eq(frame.time.text, "5.0", "time left")
end)

test("mana already down when the cast event lands still counts", function()
	M.mana = 950 -- no power event yet
	succeeded(BOLT)
	truthy(running(), "the bar runs")
end)

test("a channel counts like a cast", function()
	fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-3-2", BOLT)
	mana(900)
	truthy(running(), "the bar runs")
end)

test("a channel's two events are one cast, so a Mana Burn after it changes nothing", function()
	fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-3-2", BOLT)
	mana(900)
	succeeded(BOLT) -- the same channel's second event
	eq(ns.state.startedAt, 1000, "started once")
	advance(0.3)
	mana(800) -- an enemy's Mana Burn
	eq(ns.state.startedAt, 1000, "the Mana Burn did not restart it")
end)

test("a channel whose drop lands after both events starts once", function()
	fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-3-2", BOLT)
	advance(0.1)
	succeeded(BOLT)
	mana(900)
	truthy(running(), "the bar runs")
	near(ns.state.startedAt, 1000.1, "started at the drop")
end)

test("a cast's drop first seen at the next cast event still shows the bar", function()
	succeeded(BOLT)
	advance(0.2)
	M.mana = 950 -- no power event came for it
	succeeded(WAND)
	truthy(running(), "the bar runs")
end)

test("a cost given as a share of base mana counts, like a druid form", function()
	spend(FORM, 300)
	truthy(running(), "the bar runs")
end)

-- Like a swing timer -----------------------------------------------------------------------------

test("it fills across the five seconds with the spark at its edge", function()
	spend(BOLT, 50)
	near(sparkX(), 0, "spark at the start")
	advance(2)
	near(frame.bar.value, 2, "fill after 2 seconds")
	eq(frame.time.text, "3.0", "time left")
	near(sparkX(), (200 - 6) * 2 / 5, "spark at the fill's edge")
end)

test("every cast that spends mana starts it over", function()
	spend(BOLT, 50)
	advance(3)
	spend(BOLT, 50)
	near(frame.bar.value, 0, "fill back to empty")
	eq(frame.time.text, "5.0", "time left")
	advance(4.9)
	truthy(running(), "still running 4.9 seconds after the second cast")
end)

test("when the five seconds are up it turns green, fades and hides", function()
	spend(BOLT, 50)
	advance(5)
	near(frame.bar.value, 5, "full")
	truthy(sameColor(frame.bar.color, ns.GREEN), "green: regen is back")
	eq(frame.label.text, "Regen", "label")
	eq(frame.time.text, "", "no time left")
	eq(frame.shown, true, "still shown while fading")
	advance(0.2)
	near(frame.alpha, 1 - 0.2 / ns.FADE, "half faded")
	advance(0.25)
	eq(frame.shown, false, "hidden after the fade")
	eq(frame.scripts.OnUpdate, nil, "no per-frame redraw left running")
	eq(frame.alpha, 1, "alpha back for next time")
end)

-- Casts that do not spend mana ---------------------------------------------------------------------

test("a free cast, like Clearcasting, leaves the bar alone", function()
	succeeded(BOLT) -- no mana drop follows
	advance(0.6)
	eq(frame.shown, false, "nothing started")
	spend(BOLT, 50)
	advance(2)
	succeeded(BOLT)
	advance(0.6)
	near(frame.bar.value, 2.6, "not reset by the free cast")
end)

test("mana lost without a cast, like Mana Burn, does not start it", function()
	mana(800)
	advance(1)
	eq(frame.shown, false, "nothing started")
end)

test("a spell with no mana cost never counts, even beside a mana drop", function()
	mana(800)
	succeeded(WAND)
	succeeded(STRIKE)
	eq(frame.shown, false, "Shoot and a rage spell do not start it")
end)

test("a drop too long after a cast is not that cast's", function()
	succeeded(BOLT)
	advance(ns.PAIR_WINDOW + 0.1)
	mana(900)
	eq(frame.shown, false, "nothing started")
end)

test("a cast too long after a drop is not that drop's", function()
	mana(950)
	advance(ns.PAIR_WINDOW + 0.1)
	succeeded(BOLT)
	eq(frame.shown, false, "nothing started")
end)

test("a cast pairs with one drop only, so a Mana Burn after it changes nothing", function()
	spend(BOLT, 50)
	advance(0.3)
	mana(800)
	eq(ns.state.startedAt, 1000, "not restarted")
end)

test("a loading screen forgets a drop that had no cast", function()
	mana(800)
	fire("PLAYER_ENTERING_WORLD")
	succeeded(BOLT)
	eq(frame.shown, false, "nothing started")
end)

test("a hidden spell ID still counts by the mana drop", function()
	succeeded(M.SECRET)
	mana(950)
	truthy(running(), "the bar runs")
	advance(0.2)
	succeeded(M.SECRET)
	mana(900)
	truthy(running(), "no error on a second hidden cast")
end)

test("mana going up after a cast does not start it", function()
	succeeded(ODD) -- the game cannot say what it costs, so the mana decides
	mana(1200)
	eq(frame.shown, false, "nothing started")
	succeeded(ODD)
	mana(1100)
	truthy(running(), "a drop after it does")
end)

test("other power types are ignored", function()
	succeeded(BOLT)
	M.mana = 900
	fire("UNIT_POWER_FREQUENT", "player", "RAGE")
	eq(frame.shown, false, "a rage update does not read mana")
	mana(900)
	truthy(running(), "the mana update does")
end)

test("logging in or a loading screen with less mana starts nothing", function()
	M.mana = 400
	fire("PLAYER_ENTERING_WORLD")
	succeeded(BOLT)
	eq(frame.shown, false, "the lower mana was not a cast's drop")
end)

test("the game's cost table is read as expected", function()
	eq(ns.SpellCostsMana(BOLT), true, "mana spell")
	eq(ns.SpellCostsMana(FORM), true, "share of base mana")
	eq(ns.SpellCostsMana(WAND), false, "no cost")
	eq(ns.SpellCostsMana(STRIKE), false, "rage")
	eq(ns.SpellCostsMana(ODD), nil, "the call failed")
	eq(ns.SpellCostsMana(M.SECRET), nil, "a hidden spell")
end)

test("while the game hides your mana, the spell's cost decides", function()
	M.manaSecret = true
	mana(0)
	succeeded(WAND)
	eq(frame.shown, false, "Shoot does not start it")
	succeeded(BOLT)
	truthy(running(), "a mana spell does")
	advance(2)
	succeeded(ODD)
	eq(frame.time.text, "5.0", "a spell the game cannot price counts too")
end)

test("only the player's own casts and mana are heard", function()
	for _, e in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_POWER_FREQUENT" }) do
		local units = ns.events.events[e]
		eq(type(units), "table", e .. " is a unit event")
		eq(#units, 1, e .. " unit count")
		eq(units[1], "player", e .. " unit")
	end
end)

-- Settings and commands ------------------------------------------------------------------------------

test("keeping the bar shown between casts", function()
	slash("idle on")
	eq(frame.shown, true, "shown with nothing running")
	eq(frame.label.text, "Regen", "label")
	truthy(sameColor(frame.bar.color, ns.GREEN), "full and green")
	eq(frame.scripts.OnUpdate, nil, "no per-frame redraw while idle")
	spend(BOLT, 50)
	advance(5.5)
	eq(frame.shown, true, "still shown after the five seconds")
	eq(frame.alpha, 1, "no fade")
	eq(frame.scripts.OnUpdate, nil, "redraw stopped")
	slash("idle off")
	eq(frame.shown, false, "hidden again")
end)

test("unlocking shows a handle, and a real drag saves the spot", function()
	eq(frame.mouse, false, "a locked bar lets clicks through")
	slash("unlock")
	eq(frame.shown, true, "shown to drag")
	truthy(frame.label.text:find("drag me"), "drag hint")
	eq(frame.mouse, true, "takes the mouse while unlocked")
	frame.scripts.OnDragStart(frame)
	M.dropPoint = { "TOPLEFT", UIParent, "TOPLEFT", 300, -400 }
	frame.scripts.OnDragStop(frame)
	local p = ns.db.point
	eq(p[1] .. " " .. p[2] .. " " .. p[3] .. " " .. p[4], "TOPLEFT TOPLEFT 300 -400", "saved spot")
	slash("lock")
	eq(frame.shown, false, "hidden once locked")
	eq(frame.points[1][1] .. " " .. frame.points[1][4], "TOPLEFT 300", "placed at the saved spot")
	slash("reset")
	eq(ns.db.point, nil, "spot forgotten")
	eq(frame.points[1][1] .. " " .. frame.points[1][5], "CENTER -150", "back to the first spot")
end)

test("a drag on a locked bar does nothing", function()
	frame.scripts.OnDragStart(frame)
	M.dropPoint = { "TOPLEFT", UIParent, "TOPLEFT", 1, -1 }
	frame.scripts.OnDragStop(frame)
	eq(ns.db.point, nil, "no spot saved")
end)

test("off hides the bar and stops its redraw", function()
	spend(BOLT, 50)
	slash("off")
	eq(frame.shown, false, "hidden")
	eq(frame.scripts.OnUpdate, nil, "no redraw")
	spend(BOLT, 50)
	eq(frame.shown, false, "casts do not show it while off")
	slash("on")
	truthy(running(), "back on mid-rule, it shows the time left")
end)

test("turned on just after the five seconds end, the bar stays hidden", function()
	spend(BOLT, 50)
	slash("off")
	advance(5.1)
	slash("on")
	eq(frame.shown, false, "no fade from a hidden bar")
	eq(frame.scripts.OnUpdate, nil, "no redraw")
end)

test("the width command and slider", function()
	slash("width 250")
	eq(ns.db.width, 250, "saved")
	eq(frame.width, 250, "applied")
	spend(BOLT, 50)
	advance(2.5)
	near(sparkX(), (250 - 6) / 2, "the spark follows the new width")
	slash("width 50")
	eq(ns.db.width, 250, "out of range is refused")
	truthy(M.chat[#M.chat]:find("usage"), "says how")
	M.settings.width:SetValue(213.4)
	eq(frame.width, 213, "slider values are rounded")
end)

test("the settings panel", function()
	eq(M.registeredCategory.name, "FSRTimer", "category")
	eq(M.settings.enabled.control, "checkbox", "show the bar")
	eq(M.settings.showIdle.control, "checkbox", "keep shown")
	eq(M.settings.locked.control, "checkbox", "lock")
	eq(M.settings.width.control, "slider", "width")
	eq(M.settings.width.options.low .. "-" .. M.settings.width.options.high, "80-400", "width range")
	M.settings.showIdle:SetValue(true)
	eq(frame.shown, true, "a change redraws the bar")
	M.settings.enabled:SetValue(false)
	eq(frame.shown, false, "off from the panel")
	slash("config")
	eq(M.openedCategory, 4242, "/fsr config opens it")
end)

test("/fsr test runs the five seconds once", function()
	slash("test")
	truthy(running(), "running")
	eq(frame.time.text, "5.0", "time left")
	slash("off")
	slash("test")
	truthy(M.chat[#M.chat]:find("the bar is off"), "says the bar is off")
	eq(frame.shown, false, "still hidden")
end)

test("help lists the commands with the current settings", function()
	slash("")
	local all = table.concat(M.chat, "\n")
	truthy(all:find("version " .. ns.VERSION, 1, true), "version")
	truthy(all:find("/fsr on | off  - the bar (now on)", 1, true), "on/off")
	truthy(all:find("(now off)", 1, true), "idle state")
	truthy(all:find("(now 200)", 1, true), "width")
	slash("bogus")
	truthy(M.chat[#M.chat]:find("unknown command"), "unknown command")
end)

test("the addon list button", function()
	FSRTimer_OnAddonCompartmentClick(nil, "LeftButton")
	eq(ns.db.enabled, false, "left-click turns it off")
	FSRTimer_OnAddonCompartmentClick(nil, { buttonName = "LeftButton" })
	eq(ns.db.enabled, true, "and on")
	FSRTimer_OnAddonCompartmentClick(nil, "RightButton")
	eq(M.openedCategory, 4242, "right-click opens the settings")
end)

print(string.format("%d passed, %d failed", passed, #failures))
for _, f in ipairs(failures) do print("FAIL " .. f) end
TEST_FAILURES = #failures > 0
