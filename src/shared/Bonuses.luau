--!strict
-- How passes, tonics, timed boosts, rebirths and Server Luck combine. Pets and cosmetics are only for
-- looks. The server reads the same replicated state as the client (the Passes and Collection
-- attributes, and ServerLuckUntil on ReplicatedStorage), so what the menus show is what a sale or a
-- cut actually uses.
--
-- Luck multiplies the chance of every ore rarer than 1% in a region:
--   luck = (2 with 2× Lucky) × (2 while any of 2× Luck, Lucky Brew or Server Luck runs, else 1.5
--          with a Dowser's draught)
-- Timed luck boosts never multiply each other. The total is capped at 12×.
--
-- Gold multiplies every sale:
--   gold = (2 with Double Gold) × (1 + rebirths) × (1 + VIP 20% + Gold Tonic 50%) × (2 with 2× Gold)
-- Sales are rounded to whole gold.
local Rebirth = require(script.Parent.Rebirth)
local Collectibles = require(script.Parent.Collectibles)
local Skills = require(script.Parent.Skills)
local Events = require(script.Parent.Events)
local Http = game:GetService("HttpService")
local B = {}
B.maxLuck = 12
B.rareBelow = 1 -- percent: ores rarer than this in a region are "rare" for luck
B.gemFind = 0.03 -- chance that an ore cut also finds a gem

export type State = {
	passes: { [string]: boolean },
	pets: { [string]: any },
	equipped: { string },
	boosts: { [string]: number },
	trail: string?,
	rebirths: number,
	serverLuckUntil: number,
	now: number,
	skills: { [string]: boolean },
	crowd: boolean,
}

local cache = { text = nil :: any, value = nil :: any }
function B.decode(text: any): any
	if type(text) ~= "string" or text == "" then return nil end
	if text == cache.text then return cache.value end
	local ok, value = pcall(Http.JSONDecode, Http, text)
	cache.text, cache.value = text, if ok then value else nil
	return cache.value
end

-- A state from its parts: the benefit keys a miner's passes grant, their collection table, rebirths.
-- `skills` (owned skill ids) and `crowd` (another miner within 30 studs, the NearMiner attribute) feed
-- the skills that add gold, XP and luck.
function B.make(passes: { [string]: boolean }, col: any, rebirths: number, serverLuckUntil: number?, now: number?,
	skills: { [string]: boolean }?, crowd: boolean?): State
	col = col or {}
	return {
		passes = passes,
		pets = col.pets or {},
		equipped = col.eq or {},
		boosts = col.boosts or {},
		trail = col.trail,
		rebirths = rebirths or 0,
		serverLuckUntil = serverLuckUntil or game:GetService("ReplicatedStorage"):GetAttribute("ServerLuckUntil") or 0,
		now = now or workspace:GetServerTimeNow(),
		skills = skills or {},
		crowd = crowd == true,
	}
end

-- The state of a player from their replicated attributes.
function B.state(player: any): State
	local passes = {}
	for key in string.gmatch(player:GetAttribute("Passes") or "", "[^,]+") do
		passes[key] = true
	end
	return B.make(passes, B.decode(player:GetAttribute("Collection")), player:GetAttribute("Rebirths") or 0, nil, nil,
		Skills.read(player), player:GetAttribute("NearMiner") == true)
end

local function active(state: State, key: string): boolean
	return (state.boosts[key] or 0) > state.now
end

-- Seconds left on a timed boost (0 when off).
function B.left(state: State, key: string): number
	return math.max(0, (state.boosts[key] or 0) - state.now)
end

function B.luck(state: State): number
	-- Timed luck never multiplies: the best one running counts (Dowser's draught is the weakest).
	local timed = if active(state, "luck2") or state.serverLuckUntil > state.now then 2
		elseif active(state, "dowser") then 1.5 else 1
	local skill = 1 + Skills.bonus(state.skills, "luck") / 100
	-- The weekend event (shared/Events) stacks on top, still under the cap.
	return math.min(B.maxLuck, (if state.passes.Lucky then 2 else 1) * timed * skill * Events.luck(state.now))
end

function B.gold(state: State): number
	local flat = 1 + (if state.passes.VIP then 0.2 else 0) + (if active(state, "goldTonic") then 0.5 else 0)
		+ (if active(state, "gilding") then 0.2 else 0)
	-- Skills: Haggler, Cash Out Crew (near another miner) and Reborn Trader.
	flat += Skills.bonus(state.skills, "gold") / 100
	if state.crowd then flat += Skills.bonus(state.skills, "crowdGold") / 100 end
	if state.skills.RebornTrader then flat += math.min(10, state.rebirths) / 100 end
	return (if state.passes.DoubleGold then 2 else 1) * Rebirth.goldMultiplier(state.rebirths) * flat
		* (if active(state, "gold2") then 2 else 1)
end

-- Extra mining speed as a fraction: cut time is divided by (1 + this). The worn Mining FX adds a
-- little, by rarity (Collectibles.mineSpeeds).
function B.speed(state: State): number
	return (if state.passes.FastPick then 0.3 else 0) + (if active(state, "speedTonic") then 0.2 else 0)
		+ (if active(state, "emberTea") then 0.1 else 0) + Collectibles.mineSpeed("trail", state.trail) / 100
end

-- Instamine: while it runs, every block the pick can mine breaks in one quick hit.
B.instantSeconds = 0.12
function B.instant(state: State): boolean
	return active(state, "instamine")
end
-- A cut's time with Fast Pick, Haste Tonic and Instamine applied (the server and the client agree).
function B.cut(state: State, seconds: number): number
	seconds /= 1 + B.speed(state)
	if B.instant(state) and seconds < math.huge then seconds = math.min(seconds, B.instantSeconds) end
	return seconds
end
-- Auto Sell (the timed boost): the pack sells itself whenever it fills.
function B.autoSell(state: State): boolean
	return active(state, "autosell")
end

-- XP from every cut: +20% with VIP, plus Scholar and Crowd Pleaser (near another miner).
function B.xp(state: State): number
	local skill = Skills.bonus(state.skills, "xpPercent") + (if state.crowd then Skills.bonus(state.skills, "crowdXP") else 0)
	return (if state.passes.VIP then 1.2 else 1) * (1 + skill / 100) * (if active(state, "scholar") then 1.25 else 1) * Events.xp(state.now)
end

function B.gemChance(_state: State): number
	return B.gemFind
end

-- A region's odds with `luck` applied: every ore under 1% is multiplied, and the rest share what is left
-- in their own proportions, so the list still adds up to 100%. `chances` maps ore name to percent and
-- includes Stone.
function B.lucky(chances: { [string]: number }, luck: number): { [string]: number }
	local rare, other = 0, 0
	for _, percent in chances do
		if percent < B.rareBelow then rare += percent else other += percent end
	end
	local boostedRare = math.min(rare * luck, 100)
	local scale = if other > 0 then (100 - boostedRare) / other else 0
	local out = {}
	for name, percent in chances do
		out[name] = if percent < B.rareBelow then percent * boostedRare / math.max(rare, 1e-12) else percent * scale
	end
	return out
end

-- For a cut that came up common, the chance it is upgraded to each rare ore, so that overall each rare
-- ore turns up exactly `luck` times as often. Returns { {name, chance} } with chances as fractions.
function B.upgrades(chances: { [string]: number }, luck: number): { { any } }
	if luck <= 1 then return {} end
	local rare = 0
	for _, percent in chances do
		if percent < B.rareBelow then rare += percent end
	end
	local common = 1 - rare / 100
	if rare <= 0 or common <= 0 then return {} end
	local out = {}
	for name, percent in chances do
		if percent < B.rareBelow then
			table.insert(out, { name, (percent / 100) * (luck - 1) / common })
		end
	end
	return out
end

return B
