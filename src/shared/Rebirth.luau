--!strict
-- Rebirth: start a new run with permanent bonuses. The server decides everything (see
-- Profile.rebirth); this module holds the shared rules so the client can show them.
--
-- A rebirth resets the run: gold, the pack and its purities, workshop levels (Power, Speed,
-- Backpack) and field supplies. Everything earned for the miner stays: XP level and skills, gems,
-- the Index, achievements and titles, pets, quests and deepest descent.
--
-- Rewards are data: add an entry to `perks` for a bonus that grows every rebirth, or to
-- `milestones` for a one-off unlock at a given rebirth count.
local Rebirth = {}

-- Rebirths are about finding Starfall, and each asks for more than the last, by a step that keeps
-- growing: 1, 2, 4, 6, 9, 12, 16, 20, 25 and 30 Starfalls in the run for the first ten, 110 for the
-- twentieth (floor((k + 1)^2 / 4) for rebirth k). Starfall is a natural find from the Starfall Crater
-- down, at the same odds at every depth (GameConfig.Layers); luck makes it more likely, and nothing guarantees one.
-- By the pacing model a focused free miner makes the first rebirth in about 2 hours, the fifth
-- takes about 3 and the tenth about 7 (about 40 hours for ten in all, about 200 for twenty).
Rebirth.requirement = { ore = "Starfall" }
-- Starfalls a miner with `n` rebirths must find in this run for the next one.
function Rebirth.need(n: number): number
	return math.floor((n + 2) ^ 2 / 4)
end

-- The reward a miner feels most is how fast the pick cuts, so that is the big one: +20% mining speed
-- for each of the first ten rebirths (+200%, three times as fast), then +10% for each one after, up
-- to +400% (five times as fast) at thirty. Gold and XP grow slowly beside it, as faster mining
-- already brings more of both.
Rebirth.speedStep, Rebirth.speedRebirths = 0.2, 10
Rebirth.lateSpeedStep, Rebirth.speedCap = 0.1, 4
function Rebirth.speed(n: number): number
	local early = math.min(n, Rebirth.speedRebirths)
	return math.min(Rebirth.speedCap, Rebirth.speedStep * early + Rebirth.lateSpeedStep * (n - early))
end

function Rebirth.goldMultiplier(n: number): number
	return 1 + 0.25 * n
end

function Rebirth.xpMultiplier(n: number): number
	return 1 + 0.1 * n
end

-- Multiplies the base cut time: 1 / (1 + speed), so +20% speed is 0.833 and +200% is a third.
function Rebirth.cutMultiplier(n: number): number
	return 1 / (1 + Rebirth.speed(n))
end

-- A rebirth shouldn't feel like starting over: the new run begins with some of the old run's gold.
-- The share shrinks as the pile grows (k * ln(1 + gold / k)), so banking gold before a rebirth
-- barely pays: with k = 20,000 G x the gold multiplier, 100k keeps about 36k on the first rebirth,
-- 1M about 79k and 10M about 124k.
function Rebirth.keptGold(gold: number, n: number): number
	local k = 20000 * Rebirth.goldMultiplier(n)
	return math.floor(k * math.log(1 + math.max(0, gold) / k))
end

-- Starfall Crates for reaching rebirth `count`: one, and two every fifth.
function Rebirth.crates(count: number): number
	return if count % 5 == 0 then 2 else 1
end

-- Bonuses that grow with every rebirth, the one a miner feels most first. `text(n)` describes the
-- bonus after n rebirths.
Rebirth.perks = {
	{
		id = "Cut",
		name = "Mining speed",
		text = function(n: number): string
			return string.format("+%d%% speed", math.round(Rebirth.speed(n) * 100))
		end,
	},
	{
		id = "Gold",
		name = "Gold from ore",
		text = function(n: number): string
			return string.format("+%d%% gold", math.round((Rebirth.goldMultiplier(n) - 1) * 100))
		end,
	},
	{
		id = "XP",
		name = "Mining XP",
		text = function(n: number): string
			return string.format("+%d%% XP", math.round((Rebirth.xpMultiplier(n) - 1) * 100))
		end,
	},
}

-- One-off unlocks at a rebirth count. Later content (pets, titles, trails) goes here.
Rebirth.milestones = {
	{ at = 1, name = "Reborn", detail = "Your rebirth count shows beside your name on the Server miners board" },
}

-- Whether a run with `found` Starfalls can rebirth, for a miner with `n` rebirths.
function Rebirth.ready(found: number, n: number): boolean
	return found >= Rebirth.need(n or 0)
end

-- The badge beside a miner's name: one star in the colour of their tier, with the count on it, so
-- Rebirth 9 is as short as Rebirth 1. Violet to 4, gold to 9, cyan to 24, then pink.
local tiers = {
	{ from = 1, color = Color3.fromRGB(190, 150, 255) },
	{ from = 5, color = Color3.fromRGB(255, 206, 74) },
	{ from = 10, color = Color3.fromRGB(110, 232, 255) },
	{ from = 25, color = Color3.fromRGB(255, 128, 191) },
}
function Rebirth.tierColor(n: number): Color3
	local color = tiers[1].color
	for _, tier in tiers do
		if n >= tier.from then color = tier.color end
	end
	return color
end
function Rebirth.badge(n: number): string
	return if n > 0 then "★" .. n else ""
end
-- The badge as rich text, with a space before it, or "" without rebirths.
function Rebirth.richBadge(n: number): string
	if n <= 0 then return "" end
	return string.format(' <font color="#%s">%s</font>', Rebirth.tierColor(n):ToHex(), Rebirth.badge(n))
end

-- Sale price multiplier for a player: passes, rebirths, pets and boosts (see Shared.Bonuses).
function Rebirth.saleMultiplier(player: Player): number
	local Bonuses = require(script.Parent.Bonuses) :: any
	return Bonuses.gold(Bonuses.state(player))
end

return Rebirth
