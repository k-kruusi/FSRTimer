-- FSRTimer core: the five second rule. After you spend mana, your spirit-based mana regen stops for
-- five seconds. A cast counts only when it really spent mana, so a free Clearcasting cast leaves the
-- timer alone. No frames here, so it can be tested outside the game.
local ADDON, ns = ...
ns.ADDON = ADDON
ns.VERSION = "1.0.0"

ns.DURATION = 5
ns.PAIR_WINDOW = 0.5 -- a cast and a drop in mana this close together are one cast that spent mana
ns.MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
ns.WIDTH_MIN, ns.WIDTH_MAX = 80, 400

ns.DEFAULTS = {
	enabled = true,
	locked = true,
	showIdle = false, -- keep the bar on screen between casts, full and green while mana regenerates
	width = 200,
}

function ns.IsSecret(value)
	return type(issecretvalue) == "function" and issecretvalue(value) == true
end

-- startedAt: when the rule last started. castAt, dropAt: a cast or a mana drop still waiting for its
-- partner. mana: the last mana seen. hidden: the game is keeping mana from addons right now.
local state = {}
ns.state = state

function ns.ResetState()
	for k in pairs(state) do state[k] = nil end
end

function ns.Start(now, spellID)
	state.startedAt, state.startedBy, state.castAt, state.castSpell, state.dropAt = now, spellID, nil, nil, nil
	return true
end

-- When the current five seconds end, or nil when nothing has started them since login.
function ns.EndsAt()
	return state.startedAt and state.startedAt + ns.DURATION
end

-- Seconds left before mana regen comes back, or nil when it is already back.
function ns.Remaining(now)
	local ends = ns.EndsAt()
	if not ends or now >= ends then return nil end
	return ends - now
end

-- Whether a spell costs mana, by the game's own cost table; nil when the game cannot say.
function ns.SpellCostsMana(spellID)
	if ns.IsSecret(spellID) or type(spellID) ~= "number" then return nil end
	if not (C_Spell and C_Spell.GetSpellPowerCost) then return nil end
	local ok, answer = pcall(function()
		local costs = C_Spell.GetSpellPowerCost(spellID)
		if type(costs) ~= "table" then return false end -- no resource cost, or a spell the game does not know
		for _, c in ipairs(costs) do
			if c.type == ns.MANA and ((c.cost or 0) > 0 or (c.costPercent or 0) > 0 or (c.costPerSec or 0) > 0) then
				return true
			end
		end
		return false
	end)
	if ok then return answer end
	return nil
end

-- Records mana without reading anything into the change, after login or a loading screen.
function ns.SetMana(mana)
	if ns.IsSecret(mana) or type(mana) ~= "number" then
		state.mana, state.hidden = nil, true
	else
		state.mana, state.hidden = mana, false
	end
	state.dropAt = nil
end

-- A new mana reading. Returns true when it starts the rule: mana fell right after one of your casts.
function ns.NoteMana(mana, now)
	if ns.IsSecret(mana) or type(mana) ~= "number" then
		state.mana, state.hidden = nil, true
		return false
	end
	local last = state.mana
	state.mana, state.hidden = mana, false
	if not last or mana >= last then return false end
	if state.castAt and now - state.castAt <= ns.PAIR_WINDOW then return ns.Start(now, state.castSpell) end
	state.dropAt = now
	return false
end

-- One of your casts went off, or a channel began. Returns true when it starts the rule. A spell the
-- game says costs no mana never counts. While the game hides your mana, the spell's cost decides alone.
function ns.NoteCast(spellID, now)
	local costsMana = ns.SpellCostsMana(spellID)
	if costsMana == false then return false end
	-- A channel sends two events (channel start, then cast succeeded); the second is the same cast.
	local known = not ns.IsSecret(spellID) and spellID ~= nil
	if known and spellID == state.startedBy and now - state.startedAt <= ns.PAIR_WINDOW then return false end
	if state.hidden then return ns.Start(now, known and spellID or nil) end
	if state.dropAt and now - state.dropAt <= ns.PAIR_WINDOW then return ns.Start(now, known and spellID or nil) end
	state.castAt, state.castSpell = now, known and spellID or nil
	return false
end

-- A bar width typed in a command or set by the slider: a whole number in range, or nil.
function ns.WidthArg(value)
	local n = tonumber(value)
	if not n or n ~= n then return nil end
	n = math.floor(n + 0.5)
	if n < ns.WIDTH_MIN or n > ns.WIDTH_MAX then return nil end
	return n
end

function ns.InitDB()
	if type(FSRTimerDB) ~= "table" then FSRTimerDB = {} end
	local db = FSRTimerDB
	for k, v in pairs(ns.DEFAULTS) do
		if db[k] == nil then db[k] = v end
	end
	ns.db = db
end
