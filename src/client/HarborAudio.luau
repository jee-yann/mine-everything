local SoundService = game:GetService("SoundService")
local Input = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Ores = require(game:GetService("ReplicatedStorage").Shared.Ores)

local Audio = {}
local bus = Instance.new("Folder")
bus.Name, bus.Parent = "Harbor audio", SoundService
local function channel(name)
	local group = Instance.new("SoundGroup")
	group.Name, group.Volume, group.Parent = name, 0, SoundService
	return group
end
local musicChannel, sfxChannel = channel("Harbor music"), channel("Harbor effects")
local filmEffects = channel("Starfall effects")
-- The mix: groups inside the effects channel, so each kind of sound has one level to set. These
-- numbers rebalance the whole game; the ore range's test panel (lab/README.md) has a slider for each.
--   taps    the pick striking a block        breaks  a block breaking
--   finds   the chime run of a rare find     cues    rewards, unlocks and other moments
--   ladder  the rising pluck of a mining streak (Audio.ladder)
--   steps   footsteps on dirt, rock and ore (Audio.step)
Audio.levels = { taps = 1, breaks = 1, finds = 1, cues = 1, ladder = 1, steps = 1 }
local mix = {}
for key, level in Audio.levels do
	local group = Instance.new("SoundGroup")
	group.Name, group.Volume, group.Parent = "Mix " .. key, level, sfxChannel
	mix[key] = group
end
Audio.mix = mix
local filmOwner, harborFade, harborRequested
-- The balance behind the two sliders: effects come first and music sits under them. A slider's 100%
-- is musicScale (music) or effectsScale (everything else) of the channel's full level. Both sliders
-- start at 50% (shared/Preferences), where the two sit as they should.
Audio.musicScale, Audio.effectsScale = 0.66, 2.56
function Audio.volume(key, percent)
	if key == "MusicVolume" then
		musicChannel.Volume = percent / 100 * Audio.musicScale
	else
		filmEffects.Volume = percent / 100 * Audio.effectsScale
		sfxChannel.Volume = if filmOwner and filmOwner.Parent then 0 else filmEffects.Volume
	end
end
local function sound(name, asset, volume, pitch, parent)
	local s = Instance.new("Sound")
	s.Name, s.SoundId, s.Volume, s.PlaybackSpeed, s.Parent = name, asset, volume, pitch, parent or bus
	s.SoundGroup = sfxChannel
	return s
end

-- Anthony Mawer, Prima Bossa Nova, from APM's Roblox Creator Store catalog.
local music = sound("Prima Bossa Nova", "rbxassetid://1837070127", 0.095, 1)
music.SoundGroup, music.Looped = musicChannel, true
function Audio.startHarborMusic()
	if (filmOwner and filmOwner.Parent) or harborRequested
		or (game:GetService("RunService"):IsStudio() and game.ReplicatedStorage:GetAttribute("MuteTestMusic")) then
		return
	end
	harborRequested = true
	music.Volume = 0
	music:Play()
	harborFade = TweenService:Create(music, TweenInfo.new(1.4), { Volume = 0.095 })
	harborFade:Play()
end

local pop = "rbxassetid://15675055424" -- Roblox UI Cute Pop
local voices = {
	Hover = sound("Hover pip", pop, 0.055, 1.52),
	Open = sound("Menu bubble", pop, 0.19, 1.13),
	Interact = sound("Counter chime", pop, 0.26, 1.38),
	Close = sound("Close bubble", "rbxassetid://15675081158", 0.15, 1.1),
	Buy = sound("Workshop pop", pop, 0.17, 1.18),
	Job = sound("Job pop", pop, 0.16, 1.31),
	Mine = sound("Grip pop", pop, 0.09, 0.78),
	Select = sound("Switch pop", pop, 0.15, 1.21),
	Reward = sound("Reward bubbles", pop, 0.18, 1.26),
	Denied = sound("Pack full buzz", "rbxassetid://15675081158", 0.2, 0.62),
}
for _, voice in voices do
	if voice.SoundId == pop then
		voice.PlaybackRegionsEnabled = true
		voice.PlaybackRegion = NumberRange.new(0, 0.24)
	end
end
local function play(key)
	local voice = voices[key]
	voice.TimePosition = 0
	voice:Play()
end
function Audio.preview()
	play("Select")
end
function Audio.menu(open)
	play(if open then "Open" else "Close")
end
function Audio.denied()
	play("Denied")
end
-- One coin of a payout. A few voices take turns, so a long run overlaps instead of cutting itself off.
local coins, nextCoin = {}, 0
for i = 1, 5 do
	local voice = sound("Coin " .. i, "rbxassetid://9113849492", 0.15, 1.5)
	voice.PlaybackRegionsEnabled, voice.PlaybackRegion = true, NumberRange.new(0.07, 0.27)
	coins[i] = voice
end
function Audio.coin(progress)
	nextCoin = nextCoin % #coins + 1
	local voice = coins[nextCoin]
	voice.PlaybackSpeed = 1.35 + 0.5 * progress + (nextCoin % 2) * 0.05
	voice.TimePosition = voice.PlaybackRegion.Min
	voice:Play()
end
-- An XP orb arriving. Soft, and a step higher for each orb of a block.
local orbs = {}
for i = 1, 5 do
	local voice = sound("XP orb " .. i, pop, 0.06, 1.5 * 2 ^ ((i - 1) * 2 / 12))
	voice.PlaybackRegionsEnabled, voice.PlaybackRegion = true, NumberRange.new(0, 0.16)
	orbs[i] = voice
end
function Audio.orb(i)
	local voice = orbs[(i - 1) % #orbs + 1]
	voice.TimePosition = 0
	voice:Play()
end
function Audio.interact()
	play("Interact")
end
function Audio.reward(pitch)
	play("Open")
	task.delay(0.10, function()
		voices.Reward.PlaybackSpeed = pitch
		play("Reward")
	end)
end
-- Each ore has its own short attack. Gem finds finish with a rising pop cadence.
local signatures = {
	{ "Stone", 9118628948, 0.15, 0.98, 0.18 },
	{ "Coal", 9125869505, 0.13, 0.94, 0.22 },
	{ "Pyrite", 9113849492, 0.15, 1.35, 0.30 },
	{ "Copper", 9113849492, 0.19, 1.10, 0.40 },
	{ "Quartz", 9116394545, 0.16, 1.60, 0.50 },
	{ "Iron", 9118628948, 0.14, 0.80, 0.20 },
	{ "Garnet", 9116395089, 0.18, 1.30, 0.60 },
	{ "Silver", 9116394545, 0.16, 1.00, 0.30 },
	{ "Gold", 9113849492, 0.19, 1.18, 0.48 },
	{ "Sunstone", 9113849492, 0.20, 1.00, 0.60 },
	{ "Opal", 9116394545, 0.19, 1.20, 0.70 },
	{ "Selenite", 9116395089, 0.17, 1.50, 0.60 },
	{ "Diamond", 9116394545, 0.20, 1.34, 0.70 },
	{ "Jade", 9116395089, 0.20, 0.95, 0.75 },
	{ "Emerald", 9116395089, 0.22, 1.08, 0.85 },
	{ "Platinum", 9113849492, 0.17, 1.50, 0.40 },
	{ "Lumenite", 9116395089, 0.22, 1.36, 0.85 },
	{ "Obsidian", 9116394545, 0.20, 0.80, 0.70 },
	{ "Amethyst", 9116394545, 0.20, 1.18, 0.74 },
	{ "Ruby", 9116395089, 0.21, 1.25, 0.80 },
	{ "Mithril", 9116673915, 0.18, 1.40, 0.50 },
	{ "Sapphire", 9116394545, 0.20, 1.05, 0.60 },
	{ "Brimstone", 9125869505, 0.17, 1.10, 0.40 },
	{ "Aquamarine", 9116394545, 0.21, 1.50, 0.80 },
	{ "Meteorite", 9125869505, 0.20, 0.78, 0.30 },
	{ "Moonstone", 9116395089, 0.22, 1.15, 0.85 },
	{ "Emberglass", 9116394545, 0.23, 0.90, 0.75 },
	{ "Adamantite", 9116673915, 0.22, 0.85, 0.60 },
	{ "Resonite", 9116395089, 0.23, 0.80, 0.90 },
	{ "Voidshard", 9116394545, 0.24, 0.70, 0.90 },
	-- The rebirth layers' ores.
	{ "Duskiron", 9116673915, 0.22, 0.62, 0.60 },
	{ "Magmacore", 9116394545, 0.24, 0.62, 0.85 },
	{ "Prismheart", 9116395089, 0.24, 1.72, 0.90 },
	{ "Eclipsite", 9116395089, 0.25, 0.70, 0.90 },
	{ "Astralite", 9116394545, 0.25, 1.75, 0.90 },
	{ "Eternium", 9116395089, 0.26, 1.90, 0.90 },
	{ "Starfall", 9116395089, 0.24, 1.6, 0.90 },
}
-- Every ore belongs to a material family, and the family sets how its break feels and how loud it
-- is: loose earth is a soft, low crunch, rock a solid knock, metal a clean clink with the boom
-- taken out, crystal a glassy crack with a tinkle, and Starfall all of that with a shimmer. Levels
-- are matched per family so no sample (Iron's clank was the worst) jumps out of the mix. How rare an
-- ore is lives in a separate reward chime (see Audio.ore), so a find never sounds like a dig.
local family = {
	Dirt = "earth",
	Stone = "rock", Coal = "rock", Pyrite = "rock", Brimstone = "rock", Obsidian = "rock",
	Copper = "metal", Iron = "metal", Silver = "metal", Gold = "metal", Platinum = "metal",
	Mithril = "metal", Adamantite = "metal", Meteorite = "metal", Duskiron = "metal",
	-- Starfall, and the Divine ores of the rebirth layers below it.
	Starfall = "celestial", Eclipsite = "celestial", Astralite = "celestial", Eternium = "celestial",
}
local function familyOf(ore)
	return family[ore] or "crystal"
end
-- The break effects (Effects:burst) use the same families, so what you see matches what you hear.
Audio.familyOf = familyOf
-- Break level and EQ (low, mid, high dB) for each family.
local familyMix = {
	rock = { level = 0.12, eq = { 0, 0, -2 } },
	metal = { level = 0.085, eq = { -10, 0, -1 } },
	crystal = { level = 0.11, eq = { -6, 0, 3 } },
	celestial = { level = 0.12, eq = { -4, 0, 4 } },
}
local flat = { 0, 0, 0 }
local function equalize(s, gains)
	local eq = s:FindFirstChildOfClass("EqualizerSoundEffect")
	if not gains then
		if eq then eq:Destroy() end
		return
	end
	if not eq then
		eq = Instance.new("EqualizerSoundEffect")
		eq.Parent = s
	end
	eq.LowGain, eq.MidGain, eq.HighGain = gains[1], gains[2], gains[3]
end

-- Loose earth, by ear. Dirt has been the hardest sound to get right, so there are several recipes
-- to choose between and Audio.earth.kind picks one (the ore range's panel has a button for each).
-- None is built on the stone knock: stone is one hard, short hit in the mid range, and dirt should
-- be softer, lower and longer.
--   layered  a crunch (packed snow giving way), a spade going into soil, the soil it throws and a
--            quiet wet squelch
--   shovel   a spade cutting into earth and throwing it, and nothing else
--   ground   one deep crunchy hit into the ground with pebbles scattering after it
--   deep     the same recording's heaviest hit: a low thud, with a little squelch
--   snow     packed snow giving way: the softest crunch
--   wet      a wet smack and a squelch: mud
-- Every recipe sits on the same soft thump (a padded landing). Audio.earth also scales the thump,
-- the layers tagged `crunch`, `soil` and `mud`, and the pitch of them all, for breaking dirt and for
-- walking on it. Audio.setEarth(kind) changes recipe, taps included.
Audio.earth = { kind = "layered", thump = 1, crunch = 1, soil = 1, mud = 1, pitch = 1 }
Audio.earthKinds = { "layered", "shovel", "ground", "deep", "snow", "wet" }
local dirt = sound("Dirt break", "rbxasset://sounds/action_jump_land.mp3", 0.11, 0.87)
dirt.PlaybackRegionsEnabled = true
dirt.PlaybackRegion = NumberRange.new(0.026, 0.20)
equalize(dirt, { 2, -2, -9 })
-- Recordings, all from the Pro Sound Effects library: packed snow stomped, three takes of a spade
-- digging and throwing dirt, a wet squelch, deep crunchy hits into the ground, a wet smack.
local SNOW, SPADE, SPADE2, SPADE3, SQUELCH, GROUND, FLOP = 9125965076, 9114083537, 9114083260, 9114083746, 9114631918, 9118633072, 9117283124
-- layers  the break: { recording, from, to, level, lowest pitch, highest pitch, delay, eq, slider }
-- steps   two footsteps that take turns: { recording, from, to, level, pitch, eq, slider }
-- squelch the level of the wet layer under each footstep (0 for none)
-- tap     the pick striking dirt before it breaks: { recording, from, to, level, pitch, eq }
local recipes = {
	layered = {
		layers = {
			{ SNOW, 0.49, 0.72, 0.085, 0.78, 0.9, 0, { 2, 0, -4 }, "crunch" },
			{ SPADE, 1.76, 1.95, 0.12, 0.85, 1.0, 0.01, { 1, 0, -2 }, "soil" },
			{ SQUELCH, 0.13, 0.30, 0.22, 0.7, 0.85, 0.02, { 2, 0, -6 }, "mud" },
			{ SPADE, 0.30, 0.50, 0.08, 0.9, 1.1, 0.06, { 0, 0, -3 }, "soil" },
		},
		steps = { { SNOW, 0.04, 0.2, 0.11, 0.88, { 1, 0, -5 }, "crunch" }, { SPADE, 1.77, 1.92, 0.075, 0.95, { 1, 0, -3 }, "soil" } },
		squelch = 0.12,
		tap = { SPADE, 1.76, 1.9, 0.1, 0.95, { 1, 0, -2 } },
	},
	shovel = {
		layers = {
			{ SPADE2, 0.22, 0.50, 0.28, 0.9, 1.02, 0, { 1, 0, -2 }, "soil" },
			{ SPADE3, 0.26, 0.42, 0.05, 0.9, 1.1, 0.07, { 0, 0, -3 }, "soil" },
		},
		steps = { { SPADE2, 0.26, 0.40, 0.16, 1.0, { 1, 0, -3 }, "soil" }, { SPADE, 1.77, 1.92, 0.075, 0.95, { 1, 0, -3 }, "soil" } },
		squelch = 0,
		tap = { SPADE2, 0.26, 0.38, 0.2, 1.05, { 1, 0, -2 } },
	},
	ground = {
		layers = { { GROUND, 0, 0.45, 0.16, 0.95, 1.1, 0, { 1, 0, -2 }, "crunch" } },
		steps = { { GROUND, 0, 0.13, 0.08, 1.15, { 0, 0, -4 }, "crunch" }, { GROUND, 1.62, 1.74, 0.2, 1.0, { 0, 0, -3 }, "crunch" } },
		squelch = 0,
		tap = { GROUND, 0, 0.12, 0.1, 1.2, { 0, 0, -3 } },
	},
	deep = {
		layers = {
			{ GROUND, 0.78, 1.2, 0.18, 0.9, 1.02, 0, { 2, 0, -3 }, "crunch" },
			{ SQUELCH, 0.13, 0.30, 0.2, 0.7, 0.85, 0.02, { 2, 0, -6 }, "mud" },
		},
		steps = { { GROUND, 0.79, 0.92, 0.09, 1.05, { 1, 0, -4 }, "crunch" }, { GROUND, 0.79, 0.92, 0.08, 1.2, { 1, 0, -4 }, "crunch" } },
		squelch = 0.1,
		tap = { GROUND, 0.79, 0.9, 0.11, 1.15, { 1, 0, -3 } },
	},
	snow = {
		layers = { { SNOW, 0.49, 0.78, 0.1, 0.8, 0.95, 0, { 2, 0, -3 }, "crunch" } },
		steps = { { SNOW, 0.04, 0.2, 0.12, 0.9, { 1, 0, -4 }, "crunch" }, { SNOW, 0.5, 0.64, 0.05, 1.05, { 1, 0, -4 }, "crunch" } },
		squelch = 0,
		tap = { SNOW, 0.04, 0.18, 0.12, 1.0, { 1, 0, -3 } },
	},
	wet = {
		layers = {
			{ FLOP, 0.18, 0.34, 0.08, 0.7, 0.85, 0, { 3, 0, -6 }, "mud" },
			{ SQUELCH, 0.13, 0.30, 0.3, 0.7, 0.85, 0.03, { 2, 0, -5 }, "mud" },
			{ SNOW, 0.49, 0.72, 0.05, 0.78, 0.9, 0, { 2, 0, -4 }, "crunch" },
		},
		steps = { { SQUELCH, 0.40, 0.52, 0.2, 0.8, { 2, 0, -5 }, "mud" }, { FLOP, 0.04, 0.12, 0.05, 0.75, { 3, 0, -6 }, "mud" } },
		squelch = 0,
		tap = { FLOP, 0.04, 0.12, 0.06, 0.8, { 3, 0, -6 } },
	},
}
local function earthLayer(name, asset, from, to, eq)
	local s = sound(name, "rbxassetid://" .. asset, 0, 1)
	s.PlaybackRegionsEnabled, s.PlaybackRegion = true, NumberRange.new(from, to)
	equalize(s, eq)
	return s
end
local earthVoices, earthStepVoices = {}, {}
for kind, recipe in recipes do
	earthVoices[kind], earthStepVoices[kind] = {}, {}
	for i, layer in recipe.layers do
		earthVoices[kind][i] = earthLayer("Dirt " .. kind .. " " .. i, layer[1], layer[2], layer[3], layer[8])
	end
	for i, step in recipe.steps do
		earthStepVoices[kind][i] = earthLayer("Step " .. kind .. " " .. i, step[1], step[2], step[3], step[6])
	end
end
local stepMud = earthLayer("Step mud", SQUELCH, 0.40, 0.52, { 2, 0, -6 })
local grit = sound("Rock grit", "rbxassetid://9114657970", 0.09, 1.02)
grit.PlaybackRegionsEnabled, grit.PlaybackRegion = true, NumberRange.new(0.04, 0.19)
-- Crystal fragments (Pro Sound Effects, also in the film) give gems their tinkle.
local tinkle = sound("Crystal tinkle", "rbxassetid://9114601216", 0.07, 1)
tinkle.PlaybackRegionsEnabled, tinkle.PlaybackRegion = true, NumberRange.new(1.0, 1.45)
equalize(tinkle, { -20, -2, 2 })
local variation = Random.new()

-- A few ores keep more of the low end than their family does, so they sound full instead of thin.
local bodyEq = { Copper = { -4, 0, -1 }, Iron = { -3, 0, -5 }, Meteorite = { 0, 0, -2 } }
local oreVoices = {}
for _, cue in signatures do
	local mix = familyMix[familyOf(cue[1])]
	local s = sound(cue[1] .. " break", "rbxassetid://" .. cue[2], mix.level, cue[4])
	s.PlaybackRegionsEnabled = true
	s.PlaybackRegion = NumberRange.new(0, cue[5])
	equalize(s, bodyEq[cue[1]] or mix.eq)
	oreVoices[cue[1]] = s
end

-- Each ore's break in one place, so it can be tuned by ear (the ore range's test panel has controls
-- for all of it):
--   body    the recording it is cut from (one of Audio.bodies)      length  seconds of it that play
--   level, pitch   of that recording
--   pings   soft glass notes that follow it, each { semitones above C5, delay, level, ring }
-- The pings give an ore its character where a recording alone was too harsh, too hollow or too
-- plain, and each is chosen for what the ore is:
--   Copper     the clink Pyrite and Gold use, a little lower, and a warm low pair like a coin set down
--   Iron       stone's knock and one short low note: heavy and plain, and quiet
--   Silver     a short crystal crack and a bright, clean two-note shimmer
--   Sapphire   the crack Diamond uses and a rising pair, clear as a drop of water
--   Platinum   a bright clink and a calm octave, finer than gold
--   Meteorite  coal's crunch, lower, and a deep note that rings on: a fallen star still humming
--   Eclipsite  a long gem ring with a low note and a high one together: the dark and the ring of light
Audio.bodies = { knock = 9118628948, crunch = 9125869505, clink = 9113849492, clank = 9116673915, crack = 9116394545, ring = 9116395089 }
local pings = {
	Copper = { { -5, 0.02, 0.16, 0.45 }, { 2, 0.07, 0.1, 0.5 } },
	Iron = { { -12, 0.01, 0.12, 0.2 } },
	Silver = { { 16, 0.02, 0.14, 0.6 }, { 23, 0.09, 0.1, 0.7 } },
	Sapphire = { { 4, 0.03, 0.14, 0.4 }, { 9, 0.1, 0.16, 0.6 } },
	Platinum = { { 12, 0.03, 0.12, 0.7 }, { 19, 0.1, 0.08, 0.8 } },
	Meteorite = { { -17, 0.01, 0.2, 1.0 }, { 7, 0.12, 0.07, 0.7 } },
	Eclipsite = { { -12, 0.02, 0.18, 1.1 }, { 19, 0.06, 0.14, 1.2 } },
}
-- A break's level against its family's (Coal and Iron sit lower, Pyrite a little higher).
local trim = { Coal = 0.62, Iron = 0.9, Meteorite = 1.2, Pyrite = 1.25 }
Audio.voices = {}
for _, cue in signatures do
	Audio.voices[cue[1]] = {
		body = cue[2],
		length = cue[5],
		level = familyMix[familyOf(cue[1])].level * (trim[cue[1]] or 1),
		pitch = cue[4],
		pings = pings[cue[1]] or {},
	}
end
-- Diamond and Amethyst keep the contact they always had (copper's old recording).
local glassTap = { SoundId = "rbxassetid://9118608006" }

-- Short contact transients leave room for the longer break and discovery sounds. `eq` (optional)
-- shapes the tap the same way as its family's break.
local function tap(source, from, to, pitch, volume, eq)
	return { asset = source.SoundId, region = NumberRange.new(from, to), pitch = pitch, volume = volume, eq = eq }
end
local digSounds = {
	Stone = { tap(oreVoices.Stone, 0.025, 0.15, 0.90, 0.16) },
	Coal = { tap(oreVoices.Coal, 0, 0.13, 0.86, 0.1) },
	Gold = { tap(oreVoices.Stone, 0.03, 0.11, 1.08, 0.13), tap(oreVoices.Gold, 0.09, 0.17, 1.18, 0.13) },
	Diamond = { tap(glassTap, 0, 0.09, 1.52, 0.14), tap(oreVoices.Diamond, 0.12, 0.31, 1.55, 0.12) },
	Emerald = { tap(oreVoices.Stone, 0.025, 0.14, 1.18, 0.15), tap(oreVoices.Emerald, 0.15, 0.34, 1.03, 0.12) },
	Amethyst = { tap(glassTap, 0, 0.10, 0.92, 0.14), tap(oreVoices.Amethyst, 0.67, 0.83, 0.94, 0.14) },
	Emberglass = { tap(oreVoices.Coal, 0.38, 0.51, 1.22, 0.17), tap(oreVoices.Emberglass, 0.66, 0.82, 0.76, 0.13) },
	Starfall = { tap(oreVoices.Gold, 0.09, 0.17, 1.58, 0.13), tap(oreVoices.Starfall, 1.32, 1.53, 1.86, 0.17) },
}
-- Ores added later share a simple pattern: a rock contact, then their own ring. Each ring starts
-- a little later in its sample, so ores that share a sample still sound different.
for index, cue in signatures do
	local voice = oreVoices[cue[1]]
	if not digSounds[cue[1]] then
		local from = 0.007 * index
		digSounds[cue[1]] = {
			tap(oreVoices.Stone, 0.025, 0.14, 1.04, 0.13),
			tap(voice, from, math.min(cue[5], from + 0.2), cue[4], 0.11, familyMix[familyOf(cue[1])].eq),
		}
	end
end
-- Chooses the dirt recipe (Audio.earth.kind): its break, its footsteps and the pick's taps on dirt.
function Audio.setEarth(kind)
	local recipe = recipes[kind]
	if not recipe then return end
	Audio.earth.kind = kind
	local t = recipe.tap
	digSounds.Dirt = {
		tap(dirt, 0.033, 0.16, 1.0, 0.1, { 2, -2, -9 }),
		{ asset = "rbxassetid://" .. t[1], region = NumberRange.new(t[2], t[3]), pitch = t[5], volume = t[4], eq = t[6] },
	}
end
Audio.setEarth(Audio.earth.kind)
function Audio.dig(ore, emitter)
	local layers = digSounds[ore]
	if not layers then
		return
	end
	for i, cue in layers do
		local name = if i == 1 then "Pick impact" else "Mineral ring"
		local voice = emitter:FindFirstChild(name)
		if not voice then
			voice = Instance.new("Sound")
			voice.Name, voice.SoundGroup, voice.PlaybackRegionsEnabled = name, mix.taps, true
			voice.RollOffMode, voice.RollOffMinDistance, voice.RollOffMaxDistance = Enum.RollOffMode.Linear, 12, 48
			voice.Parent = emitter
		end
		voice.SoundId, voice.PlaybackRegion, voice.Volume = cue.asset, cue.region, cue.volume
		-- A tap with no EQ flattens the voice's effect instead of destroying it, so swapping ores
		-- doesn't make and remove an instance on every swing.
		if cue.eq or voice:FindFirstChildOfClass("EqualizerSoundEffect") then equalize(voice, cue.eq or flat) end
		voice.PlaybackSpeed = cue.pitch * variation:NextNumber(0.97, 1.03)
		voice.TimePosition = cue.region.Min
		voice:Play()
	end
end
-- The reward chime for a rare find: a soft glass bell (the film's "Star harmonics", a single cycle
-- looped into a pure tone), played as a rising pentatonic run. Rarer ores get more notes, reach
-- higher, ring longer, and from Legendary add the film's facet sparkle and the crystal tinkle.
-- None of it shares a sample with digging, coins or XP orbs, so a find stands apart.
local BELL_FIRST, BELL_LAST = 0.154422, 0.157030
local BELL_HZ = 1 / (BELL_LAST - BELL_FIRST)
local bells = {}
for i = 1, 6 do
	local s = sound("Find bell " .. i, "rbxasset://sounds/volume_slider.ogg", 0, 1)
	s.PlaybackRegionsEnabled, s.Looped = true, true
	s.PlaybackRegion = NumberRange.new(BELL_FIRST, BELL_LAST)
	s.LoopRegion = s.PlaybackRegion
	local room = Instance.new("ReverbSoundEffect")
	room.DecayTime, room.WetLevel, room.Parent = 1.6, -9, s
	bells[i] = s
end
local sparkle = sound("Find sparkle", "rbxassetid://9119448154", 0.05, 1)
sparkle.PlaybackRegionsEnabled, sparkle.PlaybackRegion = true, NumberRange.new(1.6, 2.7)
equalize(sparkle, { -14, -2, 2 })
-- C-major pentatonic, C5 to G6.
local scale = { 523.25, 587.33, 659.25, 783.99, 880.0, 1046.5, 1318.5, 1568.0 }
-- Rarity rank (Ores.rarityRank) to the run it plays: scale steps, the bell level, and its ring.
local runs = {
	[3] = { steps = { 3, 4 }, level = 0.5, ring = 0.55 }, -- Rare
	[4] = { steps = { 3, 4, 6 }, level = 0.55, ring = 0.7 }, -- Epic
	[5] = { steps = { 1, 3, 4, 6 }, level = 0.6, ring = 0.85, sparkle = true }, -- Legendary
	[6] = { steps = { 1, 3, 4, 6, 7 }, level = 0.62, ring = 1.0, sparkle = true, tinkle = true }, -- Mythic
	[7] = { steps = { 1, 3, 4, 6, 7, 8 }, level = 0.65, ring = 1.3, sparkle = true, tinkle = true }, -- Celestial
}
local function bell(i, hz, level, ring)
	local s = bells[i]
	s:Stop()
	s.PlaybackSpeed = hz / BELL_HZ
	s.Volume, s.TimePosition = level, BELL_FIRST
	s:Play()
	local fade = TweenService:Create(s, TweenInfo.new(ring, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), { Volume = 0 })
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then s:Stop() end
	end)
	fade:Play()
end
function Audio.origins(parent)
	filmOwner, harborRequested = parent, false
	sfxChannel.Volume = 0
	if harborFade then
		harborFade:Cancel()
		harborFade = nil
	end
	music:Stop()
	parent.Destroying:Once(function()
		if filmOwner == parent then
			filmOwner = nil
			sfxChannel.Volume = filmEffects.Volume
		end
	end)
	local soundtrack = require(script.Parent.Starfall.Soundtrack)
	return soundtrack(parent, musicChannel, filmEffects)
end
local unlockNotes = {}
for i = 1, 4 do
	local voice = voices.Reward:Clone()
	voice.Name, voice.Volume, voice.Parent = "Unlock note " .. i, 0.20, bus
	unlockNotes[i] = voice
end
function Audio.unlock(isTitle)
	local pitches = if isTitle then { 1.05, 1.32, 1.57, 2.10 } else { 0.96, 1.21, 1.44 }
	for i, pitch in pitches do
		task.delay((i - 1) * 0.115, function()
			local note = unlockNotes[i]
			note.PlaybackSpeed, note.TimePosition = pitch, 0
			note:Play()
		end)
	end
end

-- The forge (client/ForgeCutscene): a hammer on the anvil. Each blow is a metal clank and a ring,
-- a little higher than the last, with a bell note climbing the chord (C, E, G); the last blow, the
-- new pick, lands an octave up, heavier and longer. The clank and ring sit under the music: at
-- 0.34 and 0.2 the hammer was too loud.
local anvilClank = sound("Anvil clank", "rbxassetid://" .. Audio.bodies.clank, 0.18, 0.86)
local anvilRing = sound("Anvil ring", "rbxassetid://" .. Audio.bodies.ring, 0.11, 1.1)
anvilClank.SoundGroup, anvilRing.SoundGroup = mix.cues, mix.cues
function Audio.anvil(strike, last)
	anvilClank.PlaybackSpeed = if last then 0.74 else 0.84 + strike * 0.05
	anvilClank.Volume = if last then 0.27 else 0.18
	anvilClank.TimePosition = 0
	anvilClank:Play()
	anvilRing.PlaybackSpeed = if last then 1.5 else 1.05 + strike * 0.08
	anvilRing.TimePosition = 0
	anvilRing:Play()
	local notes = { 0, 4, 7 }
	if last then
		Audio.ping(12, 0.02, 0.16, 1.6)
		Audio.ping(19, 0.09, 0.1, 1.8)
	else
		Audio.ping(notes[math.clamp(strike, 1, 3)], 0.02, 0.12, 0.9)
	end
end

-- Cutscene sounds (client/DepthsCutscene). The ground breaking: a low blast from Roblox's own
-- sounds under the mine's rock crack and crunch, staggered so it rolls. The fall: Roblox's own
-- falling-wind loop, quiet at rest and rising with the speed (Audio.fall returns its control).
local breakBlast = sound("Ground break blast", "rbxasset://sounds/impact_explosion_03.mp3", 0.36, 0.5)
local breakCrack = sound("Ground break crack", "rbxassetid://" .. Audio.bodies.crack, 0.45, 0.62)
local breakCrunch = sound("Ground break crunch", "rbxassetid://" .. Audio.bodies.crunch, 0.48, 0.55)
local breakKnock = sound("Ground break knock", "rbxassetid://" .. Audio.bodies.knock, 0.4, 0.5)
local fallWind = sound("Falling wind", "rbxasset://sounds/action_falling.ogg", 0, 0.8)
fallWind.Looped = true
for _, voice in { breakBlast, breakCrack, breakCrunch, breakKnock, fallWind } do voice.SoundGroup = mix.cues end
function Audio.groundBreak()
	for _, hit in { { breakBlast, 0, 0.5 }, { breakCrack, 0, 0.62 }, { breakCrunch, 0.08, 0.55 }, { breakKnock, 0.16, 0.48 },
		{ breakCrunch, 0.3, 0.45 }, { breakCrack, 0.42, 0.5 } } do
		task.delay(hit[2], function()
			local s = hit[1]
			s.PlaybackSpeed, s.TimePosition = hit[3], 0
			s:Play()
		end)
	end
end
function Audio.fall()
	fallWind.Volume, fallWind.TimePosition = 0, 0
	fallWind:Play()
	return {
		-- `speed` 0 (still) to 1 (fastest).
		set = function(speed)
			fallWind.Volume = 0.1 + 0.75 * speed
			fallWind.PlaybackSpeed = 0.75 + 0.45 * speed
		end,
		stop = function()
			local fade = TweenService:Create(fallWind, TweenInfo.new(0.5), { Volume = 0 })
			fade.Completed:Once(function() fallWind:Stop() end)
			fade:Play()
		end,
	}
end
-- A bell for the cutscenes, louder than the mine's pings: `level` 1 is full.
function Audio.bell(semis, level, length)
	Audio.ping(semis, 0, 0.36 * (level or 1), length or 1.1)
end

local flourishEnd, flourishRank, flourishSerial = 0, 0, 0
function Audio.ore(loot)
	-- The streak ladder climbs a step for this block, just behind the break itself.
	local mineral = false
	for name in loot do
		local found = Ores.byName[name]
		mineral = mineral or (found ~= nil and not found.host)
	end
	task.delay(0.04, Audio.pluck, mineral)
	-- Which families are in this block, and the rarest ore.
	-- `rock` is the level of the loudest rock-family ore against its family's, or false.
	local delay, best, hasOre, crystal, rock = 0, 0, false, false, false
	for _, cue in signatures do
		if loot[cue[1]] then
			hasOre = true
			local kind = familyOf(cue[1])
			crystal = crystal or kind == "crystal" or kind == "celestial"
			local voice, tuned = oreVoices[cue[1]], Audio.voices[cue[1]]
			if kind == "rock" then rock = math.max(rock or 0, tuned.level / familyMix.rock.level) end
			local ore = Ores.byName[cue[1]]
			best = math.max(best, if ore then Ores.rarityRank[ore.rarity] else 0)
			-- The ore the test panel's sliders follow (Client.RangeTools).
			Audio.heard = cue[1]
			task.delay(delay, function()
				local asset = "rbxassetid://" .. tuned.body
				if voice.SoundId ~= asset then voice.SoundId = asset end
				voice.PlaybackRegion = NumberRange.new(0, tuned.length)
				voice.Volume = tuned.level
				voice.PlaybackSpeed = tuned.pitch * variation:NextNumber(0.98, 1.02)
				voice.TimePosition = 0
				voice:Play()
				for _, n in tuned.pings do
					Audio.ping(n[1], n[2], n[3], n[4])
				end
			end)
			delay += 0.025
		end
	end
	-- Earth breaks softly, and steps back further when the block also held ore.
	if loot.Dirt then
		local earth, under = Audio.earth, if hasOre then 0.5 else 1
		if not hasOre then Audio.heard = "Dirt" end
		local function lay(voice, level, low, high, after)
			task.delay(after, function()
				voice.Volume, voice.PlaybackSpeed = level * under, earth.pitch * variation:NextNumber(low, high)
				voice.TimePosition = voice.PlaybackRegion.Min
				voice:Play()
			end)
		end
		lay(dirt, 0.11 * earth.thump, 0.83, 0.91, 0)
		local kind = if recipes[earth.kind] then earth.kind else "layered"
		for i, layer in recipes[kind].layers do
			lay(earthVoices[kind][i], layer[4] * earth[layer[9]], layer[5], layer[6], layer[7])
		end
	end
	if rock then
		grit.Volume = 0.09 * rock
		grit.PlaybackSpeed, grit.TimePosition = variation:NextNumber(1.0, 1.18), 0.04
		grit:Play()
	end
	if crystal then
		task.delay(0.03, function()
			tinkle.PlaybackSpeed, tinkle.TimePosition = variation:NextNumber(1.05, 1.3), 1.0
			tinkle:Play()
		end)
	end
	-- The reward run, Rare and up. A rarer find interrupts a run that is still ringing; an equal or
	-- commoner one waits for it to finish.
	local run = runs[math.min(best, 7)]
	local now = os.clock()
	if not run or (now < flourishEnd and best <= flourishRank) then
		return
	end
	local step = 0.075
	flourishRank, flourishEnd, flourishSerial = best, now + delay + #run.steps * step, flourishSerial + 1
	local serial = flourishSerial
	for i, degree in run.steps do
		local last = i == #run.steps
		task.delay(delay + i * step, function()
			if flourishSerial == serial then
				bell(i, scale[degree], run.level * (if last then 1 else 0.85), if last then run.ring * 1.6 else run.ring)
			end
		end)
	end
	if run.sparkle then
		task.delay(delay + #run.steps * step, function()
			if flourishSerial == serial then
				sparkle:Stop()
				sparkle.TimePosition = 1.6
				sparkle:Play()
			end
		end)
	end
	if run.tinkle then
		task.delay(delay + (#run.steps + 2) * step, function()
			if flourishSerial == serial then
				tinkle:Stop()
				tinkle.PlaybackSpeed, tinkle.TimePosition = 1.4, 1.0
				tinkle:Play()
			end
		end)
	end
end
local lastHover = 0
function Audio.bind(button, cue)
	button.MouseEnter:Connect(function()
		if
			button.Interactable
			and Input.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
			and os.clock() - lastHover > 0.09
		then
			lastHover = os.clock()
			play("Hover")
		end
	end)
	if cue == "Mine" then
		button.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				play(cue)
			end
		end)
	else
		button.Activated:Connect(function()
			play(cue or "Open")
		end)
	end
end

-- A soft glass-bell synth (the film's "Star harmonics", like the ore finds) for the two moments that
-- belong to an ore: the Starfall cascade and the purity gleam. Rewards, unlocks, sales and notices
-- keep the game's own sounds (Audio.reward, Audio.unlock). A separate pool of voices keeps these
-- from cutting off an ore find's run.
local cueBells, nextCue = {}, 0
for i = 1, 10 do
	local s = sound("Cue bell " .. i, "rbxasset://sounds/volume_slider.ogg", 0, 1)
	s.PlaybackRegionsEnabled, s.Looped = true, true
	s.PlaybackRegion = NumberRange.new(BELL_FIRST, BELL_LAST)
	s.LoopRegion = s.PlaybackRegion
	local room = Instance.new("ReverbSoundEffect")
	room.DecayTime, room.WetLevel, room.Parent = 1.8, -8, s
	cueBells[i] = s
end
local function ring(hz, level, length)
	nextCue = nextCue % #cueBells + 1
	local s = cueBells[nextCue]
	s:Stop()
	s.PlaybackSpeed, s.Volume, s.TimePosition = hz / BELL_HZ, level, BELL_FIRST
	s:Play()
	local fade = TweenService:Create(s, TweenInfo.new(length, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), { Volume = 0 })
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then s:Stop() end
	end)
	fade:Play()
end
-- Semitones above C5.
local function note(semis)
	return 523.25 * 2 ^ (semis / 12)
end
-- The streak ladder. Every block broken soon after the last plays one soft pluck a step higher up
-- a pentatonic scale, so quick mining becomes a small rising melody: a chain that sounds like one.
-- A rising pitch is the oldest trick for making a repeated action feel good, and a pentatonic scale
-- cannot land on a sour note. It tops out below the harsh upper range and shimmers between its top
-- notes instead of climbing on, and starts again after a pause. Rock plucks an octave lower, shorter
-- and quieter than ore, so a seam of ore stands out of the stone around it by ear.
--   style   "rise" (glass, the full climb), "low" (an octave down, closer to wood), "off"
--   window  seconds a chain survives between blocks      level  the pluck's loudness
Audio.ladder = { style = "rise", window = 1.4, level = 0.13 }
local ladderSteps = { 0, 2, 4, 7, 9, 12, 14, 16 }
local ladderBells, nextLadder = {}, 0
for i = 1, 6 do
	local s = sound("Ladder pluck " .. i, "rbxasset://sounds/volume_slider.ogg", 0, 1)
	s.PlaybackRegionsEnabled, s.Looped = true, true
	s.PlaybackRegion = NumberRange.new(BELL_FIRST, BELL_LAST)
	s.LoopRegion = s.PlaybackRegion
	s.SoundGroup = mix.ladder
	ladderBells[i] = s
end
local ladderStep, ladderAt = 0, 0
-- How far up the ladder the current chain is (0 with none), for effects that grow with it.
function Audio.streakStep()
	return if os.clock() - ladderAt > Audio.ladder.window then 0 else ladderStep
end
-- One step of the ladder. `mineral` is false for dirt and stone.
function Audio.pluck(mineral)
	local l = Audio.ladder
	local now = os.clock()
	ladderStep = if now - ladderAt > l.window then 1 else ladderStep + 1
	ladderAt = now
	if l.style == "off" then return end
	local top = #ladderSteps
	local index = if ladderStep <= top then ladderStep else top - (ladderStep - top) % 3
	local semis = ladderSteps[index] - (if mineral then 0 else 12) - (if l.style == "low" then 12 else 0)
	nextLadder = nextLadder % #ladderBells + 1
	local s = ladderBells[nextLadder]
	s:Stop()
	s.PlaybackSpeed = note(semis) * variation:NextNumber(0.995, 1.005) / BELL_HZ
	s.Volume, s.TimePosition = l.level * (if mineral then 1 else 0.6), BELL_FIRST
	s:Play()
	local fade = TweenService:Create(s, TweenInfo.new(if mineral then 0.32 else 0.16, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), { Volume = 0 })
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then s:Stop() end
	end)
	fade:Play()
end
-- The soft glass notes after an ore's break (Audio.voices). Their own voices, in the breaks group.
local pingBells, nextPing = {}, 0
for i = 1, 8 do
	local s = sound("Ore ping " .. i, "rbxasset://sounds/volume_slider.ogg", 0, 1)
	s.PlaybackRegionsEnabled, s.Looped = true, true
	s.PlaybackRegion = NumberRange.new(BELL_FIRST, BELL_LAST)
	s.LoopRegion = s.PlaybackRegion
	local room = Instance.new("ReverbSoundEffect")
	room.DecayTime, room.WetLevel, room.Parent = 1.2, -10, s
	pingBells[i] = s
end
function Audio.ping(semis, delay, level, length)
	task.delay(delay or 0, function()
		nextPing = nextPing % #pingBells + 1
		local s = pingBells[nextPing]
		s:Stop()
		s.PlaybackSpeed = note(semis) * variation:NextNumber(0.996, 1.004) / BELL_HZ
		s.Volume, s.TimePosition = level, BELL_FIRST
		s:Play()
		local fade = TweenService:Create(s, TweenInfo.new(length, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out), { Volume = 0 })
		fade.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then s:Stop() end
		end)
		fade:Play()
	end)
end
-- The pick's limit: a small extra when a miner cuts the hardest ore their pick can cut. A low note
-- that swells under the break and a quiet fifth above it, so it feels like the pick gave everything.
-- `level` scales the whole sound. `every` plays it under every ore, for listening in Studio (the ore
-- range's test panel has a switch for it).
Audio.limit = { notes = { { -12, 0.05, 0.14, 0.7 }, { -5, 0.11, 0.1, 0.8 }, { 12, 0.2, 0.06, 0.9 } }, level = 1, every = false }
function Audio.peak()
	for _, n in Audio.limit.notes do
		Audio.ping(n[1], n[2], n[3] * Audio.limit.level, n[4])
	end
end
-- Footsteps on the mine's blocks and on soft ground (Client.Footsteps): "rock" a dry knock and "gem"
-- (ore of any kind) a light glassy tick, each { voice, region start, region end, pitch, level };
-- "earth" two soft steps that take turns, from the dirt recipe in use (Audio.earth.kind), with a
-- little wet squelch under each where the recipe has one, scaled by Audio.earth like the dirt
-- break. Quiet, and never quite the same twice.
local steps = {
	rock = { sound("Step rock", "rbxassetid://9118628948", 0.05, 1.1), 0.025, 0.1, 1.1, 0.05 },
	gem = { sound("Step gem", "rbxassetid://9116394545", 0.035, 1.5), 0, 0.07, 1.5, 0.035 },
}
for _, step in steps do
	step[1].PlaybackRegionsEnabled, step[1].PlaybackRegion = true, NumberRange.new(step[2], step[3])
end
local foot = 0
function Audio.step(kind)
	if kind == "earth" then
		local earth = Audio.earth
		local which = if recipes[earth.kind] then earth.kind else "layered"
		local recipe, voices = recipes[which], earthStepVoices[which]
		foot = foot % #voices + 1
		local step, s = recipe.steps[foot], voices[foot]
		s.Volume = step[4] * earth[step[7]] * variation:NextNumber(0.8, 1.1)
		s.PlaybackSpeed = step[5] * earth.pitch * variation:NextNumber(0.92, 1.08)
		s.TimePosition = s.PlaybackRegion.Min
		s:Play()
		if recipe.squelch > 0 then
			stepMud.Volume = recipe.squelch * earth.mud * variation:NextNumber(0.7, 1.1)
			stepMud.PlaybackSpeed, stepMud.TimePosition = 0.8 * earth.pitch * variation:NextNumber(0.9, 1.1), stepMud.PlaybackRegion.Min
			stepMud:Play()
		end
		return
	end
	local step = steps[kind]
	if not step then return end
	local s = step[1]
	s.Volume = step[5] * variation:NextNumber(0.8, 1.1)
	s.PlaybackSpeed = step[4] * variation:NextNumber(0.92, 1.08)
	s.TimePosition = step[2]
	s:Play()
end
-- A recorded body for the biggest moments: the film's "Body of the break", kept short and low.
local boom = sound("Cue boom", "rbxassetid://9043340902", 0.22, 0.9)
boom.PlaybackRegionsEnabled, boom.PlaybackRegion = true, NumberRange.new(0, 1.6)
equalize(boom, { 3, -6, -18 })
local function layer(s, at, pitch)
	task.delay(at, function()
		s:Stop()
		if pitch then s.PlaybackSpeed = pitch end
		s.TimePosition = s.PlaybackRegion.Min
		s:Play()
	end)
end
-- Each cue: notes as { semitones, delay, level, ring }, plus optional recorded layers.
local cuesByName = {
	-- Starfall: a low boom, a long falling-star cascade, then it rings out.
	starfall = { notes = { { 24, 0.15, 0.36, 0.5 }, { 19, 0.27, 0.36, 0.5 }, { 16, 0.39, 0.38, 0.5 }, { 12, 0.51, 0.4, 0.6 }, { 7, 0.63, 0.42, 0.7 }, { 4, 0.75, 0.42, 0.8 }, { 0, 0.87, 0.46, 1.8 }, { 12, 0.87, 0.3, 2.2 } },
		boom = 0, sparkle = 0.5, tinkle = 0.9 },
}
function Audio.cue(name)
	local cue = cuesByName[name]
	if not cue then return end
	for _, n in cue.notes do
		task.delay(n[2], function() ring(note(n[1]), n[3], n[4]) end)
	end
	if cue.boom then layer(boom, cue.boom, 0.9) end
	if cue.sparkle then layer(sparkle, cue.sparkle) end
	if cue.tinkle then layer(tinkle, cue.tinkle, 1.3) end
end
-- A sale's punch (Client.SaleReceipt): two coins close together (the cha-ching), a bright major
-- chord rolled upward and a sparkle. A big one (a first sale, a best yet) adds the low boom, a high
-- note on top and a tinkle.
local cashChord = { { 0, 0, 0.2, 0.5 }, { 4, 0.04, 0.2, 0.55 }, { 7, 0.08, 0.22, 0.6 }, { 12, 0.12, 0.26, 1.2 } }
function Audio.cashIn(big)
	Audio.coin(0.7)
	task.delay(0.07, Audio.coin, 1)
	for _, n in cashChord do
		task.delay(n[2], function() ring(note(n[1]), n[3], n[4]) end)
	end
	layer(sparkle, 0.04)
	if big then
		layer(boom, 0, 1.1)
		layer(tinkle, 0.18, 1.45)
		task.delay(0.2, function() ring(note(19), 0.22, 1.5) end)
	end
end
-- The purity gleam (Purity.gleam level 3 to 5), a beat after the break as the assay lands. High,
-- quiet glass notes that sit above the ore's own run: a "ting-ting" for Pure, a three-note shimmer
-- with a breath of sparkle for Flawless, and a five-note rise with sparkle and tinkle for Perfect.
-- Below 90% it stays silent, since most finds land there and fast mining would turn it to noise.
local gleams = {
	[3] = { notes = { { 19, 0, 0.14, 0.3 }, { 24, 0.06, 0.15, 0.45 } } },
	[4] = { notes = { { 16, 0, 0.15, 0.3 }, { 19, 0.05, 0.16, 0.3 }, { 24, 0.1, 0.18, 0.7 } }, sparkle = 0.08 },
	[5] = { notes = { { 12, 0, 0.18, 0.3 }, { 16, 0.05, 0.18, 0.3 }, { 19, 0.1, 0.2, 0.3 }, { 24, 0.15, 0.22, 0.4 }, { 28, 0.2, 0.24, 1.1 } },
		sparkle = 0.12, tinkle = 0.22 },
}
function Audio.gleam(level)
	local cue = gleams[level]
	if not cue then return end
	for _, n in cue.notes do
		task.delay(n[2], function() ring(note(n[1]), n[3], n[4]) end)
	end
	if cue.sparkle then layer(sparkle, cue.sparkle) end
	if cue.tinkle then layer(tinkle, cue.tinkle, 1.45) end
end

-- Put every voice in its mix group (see Audio.levels). UI pops, coins and XP orbs stay on the channel.
for _, voice in oreVoices do voice.SoundGroup = mix.breaks end
for _, voice in { dirt, grit, tinkle } do voice.SoundGroup = mix.breaks end
for _, voices in earthVoices do
	for _, voice in voices do voice.SoundGroup = mix.breaks end
end
for _, voice in pingBells do voice.SoundGroup = mix.breaks end
for _, step in steps do step[1].SoundGroup = mix.steps end
for _, voices in earthStepVoices do
	for _, voice in voices do voice.SoundGroup = mix.steps end
end
stepMud.SoundGroup = mix.steps
for _, voice in bells do voice.SoundGroup = mix.finds end
sparkle.SoundGroup = mix.finds
for _, voice in cueBells do voice.SoundGroup = mix.cues end
boom.SoundGroup = mix.cues

return Audio
