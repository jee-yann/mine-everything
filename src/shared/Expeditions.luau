local E = {}

E.jobs = {
	{ title = "First strike", goal = 8, reward = 25 },
	{ title = "Break the bank", goal = 36, reward = 80 },
	{ title = "Foundry shift", goal = 80, reward = 160 },
	{ title = "Prism express", goal = 150, reward = 350 },
	{ title = "Deep pockets", goal = 260, reward = 650 },
	{ title = "Vault breaker", goal = 420, reward = 1200 },
	{ title = "Cove legend", goal = 750, reward = 2400 },
}
function E.jobClaimed(mask, i)
	return bit32.btest(mask, bit32.lshift(1, i - 1))
end
E.ranks = {
	{ name = "Noob Miner", level = 1 },
	{ name = "Novice Miner", level = 2 },
	{ name = "Tunnel Miner", level = 5 },
	{ name = "Expert Miner", level = 10 },
	{ name = "Crystal Prospector", level = 15 },
	{ name = "Ore Whisperer", level = 25 },
	{ name = "Deep Delver", level = 40 },
	{ name = "Gem Baron", level = 55 },
	{ name = "Magma Walker", level = 75 },
	{ name = "Starfall Seeker", level = 100 },
	-- Not a rank: the All Passes Bundle's own title. No level reaches it, so E.rank never gives it;
	-- its owners equip it from Titles like any other, and it is drawn in its own colours.
	{ name = "Celestial Miner", level = math.huge, pass = "Everything", color = Color3.fromRGB(127, 242, 230) },
}
E.celestialTitle = #E.ranks
-- The benefits in a Passes attribute ("Everything,VIP") as a set.
function E.passSet(text)
	local set = {}
	for key in string.gmatch(text or "", "[^,]+") do set[key] = true end
	return set
end
-- Whether a miner at `level` holding `passes` (a set of benefit names) may wear title `index`.
function E.titleOwned(index, level, passes)
	local title = E.ranks[index]
	if not title then return false end
	if title.pass then return passes ~= nil and passes[title.pass] == true end
	return level >= title.level
end
-- A title as rich text: a pass title in its own colour between two stars.
function E.titleText(index)
	local title = E.ranks[index] or E.ranks[1]
	if not title.pass then return title.name end
	return string.format('<font color="#%s">✦ %s ✦</font>', title.color:ToHex(), title.name)
end
-- Levels. The XP a miner has is what is saved; their level is worked out from it here, so changing
-- this curve changes everyone's level the next time they join.
--
-- Reaching level L takes 20(L-1) + k(L-1)^3.5 XP in all, with k set so level 100 is exactly
-- E.topXP: every level costs more than the last, and far more near the top (level 2 is 20 XP, 10 is
-- 630, 25 is 14,500, 50 is 171,000, 75 is 723,000, and 99 to 100 alone is 70,000). The first levels
-- still come within minutes. E.topXP is the one number to tune: 2 million is about 100 hours for a
-- miner who rebirths steadily. By the pacing model (Rebirth.luau) a miner who does nothing but
-- chase rebirths earns it in about 50 hours and one who never rebirths in about 160: 12,700 XP an
-- hour in the crater at top Speed, up to five times that with ten or more rebirths (three times the
-- mining speed and +10% XP each). Levels go on past 100 on the same curve.
E.topLevel, E.topXP = 100, 2000000
local linear, power = 20, 3.5
local scale = (E.topXP - linear * (E.topLevel - 1)) / (E.topLevel - 1) ^ power
function E.levelXP(level)
	local steps = math.max(0, level - 1)
	return math.round(linear * steps + scale * steps ^ power)
end
function E.level(xp)
	-- Start from the curve without its linear part (never too low), then step to the exact level.
	-- (A save holds at most 9e15 XP; the cap keeps an endless number from stepping for ever.)
	xp = math.min(xp, 9e15)
	local level = math.max(1, math.floor((math.max(0, xp) / scale) ^ (1 / power)) + 1)
	while level > 1 and E.levelXP(level) > xp do level -= 1 end
	while E.levelXP(level + 1) <= xp do level += 1 end
	return level
end
-- The curve before the 100-hour one (progression 5): 10 L (L-1) XP for level L. Only for moving
-- old saves across (Profile.upgradeSave).
function E.oldLevel(xp)
	return math.floor((1 + math.sqrt(1 + 0.4 * xp)) / 2)
end
function E.rank(level)
	for i = #E.ranks, 2, -1 do
		if level >= E.ranks[i].level then
			return i, E.ranks[i]
		end
	end
	return 1, E.ranks[1]
end
return E
