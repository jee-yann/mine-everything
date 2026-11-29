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
-- The mix: four groups inside the effects channel, so each kind of sound has one level to set.
-- These four numbers rebalance the whole game; the FX lab (lab/README.md) has a slider for each.
--   taps    the pick striking a block        breaks  a block breaking
--   finds   the chime run of a rare find     cues    rewards, unlocks and other moments
--   ladder  the rising pluck of a mining streak (Audio.ladder)
Audio.levels = { taps = 1, breaks = 1, finds = 1, cues = 1, ladder = 1 }
local mix = {}
for key, level in Audio.levels do
	local group = Instance.new("SoundGroup")
	group.Name, group.Volume, group.Parent = "Mix " .. key, level, sfxChannel
	mix[key] = group
end
Audio.mix = mix
local filmOwner, harborFade, harborRequested
function Audio.volume(key, percent)
	if key == "MusicVolume" then
		musicChannel.Volume = percent / 100
	else
		filmEffects.Volume = percent / 100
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
	{ "Copper", 9118608006, 0.19, 1.45, 0.33 },
	{ "Quartz", 9116394545, 0.16, 1.60, 0.50 },
	{ "Iron", 9116673915, 0.14, 0.95, 0.40 },
	{ "Garnet", 9116395089, 0.18, 1.30, 0.60 },
	{ "Silver", 9116673915, 0.16, 1.25, 0.40 },
	{ "Gold", 9113849492, 0.19, 1.18, 0.48 },
	{ "Sunstone", 9113849492, 0.20, 1.00, 0.60 },
	{ "Opal", 9116394545, 0.19, 1.20, 0.70 },
	{ "Selenite", 9116395089, 0.17, 1.50, 0.60 },
	{ "Diamond", 9116394545, 0.20, 1.34, 0.70 },
	{ "Jade", 9116395089, 0.20, 0.95, 0.75 },
	{ "Emerald", 9116395089, 0.22, 1.08, 0.85 },
	{ "Platinum", 9116673915, 0.17, 1.10, 0.45 },
	{ "Lumenite", 9116395089, 0.22, 1.36, 0.85 },
	{ "Obsidian", 9116394545, 0.20, 0.80, 0.70 },
	{ "Amethyst", 9116394545, 0.20, 1.18, 0.74 },
	{ "Ruby", 9116395089, 0.21, 1.25, 0.80 },
	{ "Mithril", 9116673915, 0.18, 1.40, 0.50 },
	{ "Sapphire", 9116395089, 0.20, 1.42, 0.77 },
	{ "Brimstone", 9125869505, 0.17, 1.10, 0.40 },
	{ "Aquamarine", 9116394545, 0.21, 1.50, 0.80 },
	{ "Meteorite", 9116673915, 0.20, 0.70, 0.55 },
	{ "Moonstone", 9116395089, 0.22, 1.15, 0.85 },
	{ "Emberglass", 9116394545, 0.23, 0.90, 0.75 },
	{ "Adamantite", 9116673915, 0.22, 0.85, 0.60 },
	{ "Resonite", 9116395089, 0.23, 0.80, 0.90 },
	{ "Voidshard", 9116394545, 0.24, 0.70, 0.90 },
	-- The rebirth layers' ores.
	{ "Duskiron", 9116673915, 0.22, 0.62, 0.60 },
	{ "Magmacore", 9116394545, 0.24, 0.62, 0.85 },
	{ "Prismheart", 9116395089, 0.24, 1.72, 0.90 },
	{ "Eclipsite", 9113849492, 0.25, 0.82, 0.80 },
	{ "Astralite", 9116394545, 0.25, 1.75, 0.90 },
	{ "Eternium", 9116395089, 0.26, 1.90, 0.90 },
	{ "Starfall", 9116395089, 0.24, 1.6, 0.90 },
}
-- Every ore belongs to a material family, and the family sets how its break feels and how loud it
-- is: loose earth is a soft, dull crumble, rock a solid knock, metal a clean clink with the boom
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

-- Loose earth: a padded landing, quiet and dulled, with a little low grit for the crumble.
local dirt = sound("Dirt break", "rbxasset://sounds/action_jump_land.mp3", 0.16, 0.87)
dirt.PlaybackRegionsEnabled = true
dirt.PlaybackRegion = NumberRange.new(0.026, 0.20)
equalize(dirt, { 2, -2, -9 })
local crumble = sound("Dirt crumble", "rbxassetid://9114657970", 0.07, 0.72)
crumble.PlaybackRegionsEnabled, crumble.PlaybackRegion = true, NumberRange.new(0.04, 0.24)
equalize(crumble, { 0, -2, -10 })
local grit = sound("Rock grit", "rbxassetid://9114657970", 0.09, 1.02)
grit.PlaybackRegionsEnabled, grit.PlaybackRegion = true, NumberRange.new(0.04, 0.19)
-- Crystal fragments (Pro Sound Effects, also in the film) give gems their tinkle.
local tinkle = sound("Crystal tinkle", "rbxassetid://9114601216", 0.07, 1)
tinkle.PlaybackRegionsEnabled, tinkle.PlaybackRegion = true, NumberRange.new(1.0, 1.45)
equalize(tinkle, { -20, -2, 2 })
local variation = Random.new()

local oreVoices = {}
for _, cue in signatures do
	local mix = familyMix[familyOf(cue[1])]
	local s = sound(cue[1] .. " break", "rbxassetid://" .. cue[2], mix.level, cue[4])
	s.PlaybackRegionsEnabled = true
	s.PlaybackRegion = NumberRange.new(0, cue[5])
	equalize(s, mix.eq)
	oreVoices[cue[1]] = s
end

-- Short contact transients leave room for the longer break and discovery sounds. `eq` (optional)
-- shapes the tap the same way as its family's break.
local function tap(source, from, to, pitch, volume, eq)
	return { asset = source.SoundId, region = NumberRange.new(from, to), pitch = pitch, volume = volume, eq = eq }
end
local digSounds = {
	Dirt = { tap(dirt, 0.033, 0.16, 1.0, 0.12, { 2, -2, -9 }), tap(crumble, 0.05, 0.16, 0.8, 0.05, { 0, -2, -10 }) },
	Stone = { tap(oreVoices.Stone, 0.025, 0.15, 0.90, 0.16) },
	Coal = { tap(oreVoices.Coal, 0, 0.13, 0.86, 0.15) },
	Copper = { tap(oreVoices.Copper, 0, 0.12, 1.16, 0.14, familyMix.metal.eq), tap(oreVoices.Iron, 0.02, 0.10, 1.42, 0.05, familyMix.metal.eq) },
	Iron = { tap(oreVoices.Iron, 0.012, 0.13, 0.96, 0.11, familyMix.metal.eq) },
	Gold = { tap(oreVoices.Stone, 0.03, 0.11, 1.08, 0.13), tap(oreVoices.Gold, 0.09, 0.17, 1.18, 0.13) },
	Diamond = { tap(oreVoices.Copper, 0, 0.09, 1.52, 0.14), tap(oreVoices.Diamond, 0.12, 0.31, 1.55, 0.12) },
	Emerald = { tap(oreVoices.Stone, 0.025, 0.14, 1.18, 0.15), tap(oreVoices.Emerald, 0.15, 0.34, 1.03, 0.12) },
	Amethyst = { tap(oreVoices.Copper, 0, 0.10, 0.92, 0.14), tap(oreVoices.Amethyst, 0.67, 0.83, 0.94, 0.14) },
	Sapphire = { tap(oreVoices.Iron, 0.012, 0.11, 1.22, 0.13), tap(oreVoices.Sapphire, 0.36, 0.55, 1.42, 0.13) },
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
	local delay, best, hasOre, crystal, rock = 0, 0, false, false, false
	for _, cue in signatures do
		if loot[cue[1]] then
			hasOre = true
			local kind = familyOf(cue[1])
			crystal = crystal or kind == "crystal" or kind == "celestial"
			rock = rock or kind == "rock"
			local ore = Ores.byName[cue[1]]
			best = math.max(best, if ore then Ores.rarityRank[ore.rarity] else 0)
			local voice = oreVoices[cue[1]]
			task.delay(delay, function()
				voice.PlaybackSpeed = cue[4] * variation:NextNumber(0.98, 1.02)
				voice.TimePosition = 0
				voice:Play()
			end)
			delay += 0.025
		end
	end
	-- Earth crumbles softly, and steps back further when the block also held ore.
	if loot.Dirt then
		local under = if hasOre then 0.5 else 1
		dirt.Volume, dirt.PlaybackSpeed = 0.16 * under, variation:NextNumber(0.83, 0.91)
		dirt.TimePosition = dirt.PlaybackRegion.Min
		dirt:Play()
		crumble.Volume, crumble.PlaybackSpeed, crumble.TimePosition = 0.07 * under, variation:NextNumber(0.66, 0.78), 0.04
		crumble:Play()
	end
	if rock then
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

-- The game's celebration palette. Every reward, unlock and big moment used to play the same UI pop at
-- a different pitch, so an upgrade, a level-up and a Starfall all sounded alike. Now they share one
-- soft glass-bell synth (the film's "Star harmonics", like the ore finds) in their own shapes, plus a
-- few recorded layers for the big ones. A separate pool of voices keeps cues from cutting off an ore
-- find's run.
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
-- A recorded body for the biggest moments: the film's "Body of the break", kept short and low.
local boom = sound("Cue boom", "rbxassetid://9043340902", 0.22, 0.9)
boom.PlaybackRegionsEnabled, boom.PlaybackRegion = true, NumberRange.new(0, 1.6)
equalize(boom, { 3, -6, -18 })
local clink = sound("Cue clink", "rbxassetid://9116673915", 0.07, 1.9)
clink.PlaybackRegionsEnabled, clink.PlaybackRegion = true, NumberRange.new(0, 0.18)
equalize(clink, { -12, 0, 0 })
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
	-- A small win (a job, a pack, a tonic): a rising fifth.
	reward = { notes = { { 0, 0, 0.42, 0.4 }, { 7, 0.08, 0.38, 0.6 } } },
	-- Upgrading gear: a metal clink and a rising fourth, fifth and octave.
	upgrade = { notes = { { 0, 0.03, 0.4, 0.35 }, { 5, 0.1, 0.38, 0.35 }, { 7, 0.17, 0.4, 0.4 }, { 12, 0.24, 0.42, 0.8 } }, clink = true },
	-- Selling: two bright notes over the coin run.
	sale = { notes = { { 7, 0, 0.36, 0.3 }, { 12, 0.07, 0.4, 0.7 } } },
	-- An unlock (skill, achievement): a major arpeggio.
	unlock = { notes = { { 0, 0, 0.38, 0.4 }, { 4, 0.1, 0.38, 0.4 }, { 7, 0.2, 0.42, 0.9 } } },
	-- A title, a level-up or a rebirth step: the arpeggio up to the octave, with sparkle.
	title = { notes = { { 0, 0, 0.4, 0.4 }, { 4, 0.1, 0.4, 0.4 }, { 7, 0.2, 0.42, 0.45 }, { 12, 0.3, 0.46, 1.3 } }, sparkle = 0.32 },
	-- A purchase: a full chord that blooms, sparkle and tinkle.
	purchase = { notes = { { 0, 0, 0.36, 1.2 }, { 4, 0.02, 0.32, 1.2 }, { 7, 0.04, 0.32, 1.2 }, { 12, 0.16, 0.4, 1.6 } }, sparkle = 0.12, tinkle = 0.25 },
	-- Lucky find and Server Luck: a quick shimmer up two octaves.
	lucky = { notes = { { 0, 0, 0.32, 0.3 }, { 4, 0.05, 0.32, 0.3 }, { 7, 0.1, 0.34, 0.3 }, { 12, 0.15, 0.36, 0.3 }, { 16, 0.2, 0.36, 0.3 }, { 19, 0.25, 0.4, 0.8 } }, sparkle = 0.2 },
	-- Starfall: a low boom, a long falling-star cascade, then it rings out.
	starfall = { notes = { { 24, 0.15, 0.36, 0.5 }, { 19, 0.27, 0.36, 0.5 }, { 16, 0.39, 0.38, 0.5 }, { 12, 0.51, 0.4, 0.6 }, { 7, 0.63, 0.42, 0.7 }, { 4, 0.75, 0.42, 0.8 }, { 0, 0.87, 0.46, 1.8 }, { 12, 0.87, 0.3, 2.2 } },
		boom = 0, sparkle = 0.5, tinkle = 0.9 },
	-- A heads-up (the mine renews soon): two falling notes.
	warn = { notes = { { 7, 0, 0.34, 0.35 }, { 2, 0.16, 0.36, 0.7 } } },
	-- The mine is boarded up: a low thump and three hammer knocks.
	boards = { notes = { { -12, 0.06, 0.4, 0.2 }, { -12, 0.24, 0.4, 0.2 }, { -7, 0.42, 0.38, 0.45 } }, boom = 0 },
	-- The mine reopens: the boards burst, then a bright run climbs and rings out.
	open = { notes = { { 0, 0.05, 0.36, 0.3 }, { 7, 0.13, 0.38, 0.3 }, { 12, 0.21, 0.4, 0.35 }, { 19, 0.29, 0.42, 1.0 } }, boom = 0, sparkle = 0.32 },
	-- A region never reached before this visit: a low open fifth that hangs in the air.
	region = { notes = { { -12, 0, 0.36, 1.2 }, { -5, 0.1, 0.34, 1.4 }, { 0, 0.22, 0.3, 1.0 } } },
	-- The bag just filled: two soft falling notes.
	full = { notes = { { 5, 0, 0.3, 0.3 }, { 0, 0.13, 0.32, 0.6 } } },
}
function Audio.cue(name)
	local cue = cuesByName[name]
	if not cue then return end
	for _, n in cue.notes do
		task.delay(n[2], function() ring(note(n[1]), n[3], n[4]) end)
	end
	if cue.clink then layer(clink, 0, 1.9 * variation:NextNumber(0.97, 1.03)) end
	if cue.boom then layer(boom, cue.boom, 0.9) end
	if cue.sparkle then layer(sparkle, cue.sparkle) end
	if cue.tinkle then layer(tinkle, cue.tinkle, 1.3) end
end
-- The old entry points now play cues. `pitch` (about 0.8 to 1.9) used to pick the pop's pitch: low
-- ones become a small reward, high ones (1.75 and up, the big moments) a purchase bloom.
function Audio.reward(pitch)
	Audio.cue(if (pitch or 1) >= 1.75 then "purchase" else "reward")
end
function Audio.unlock(isTitle)
	Audio.cue(if isTitle then "title" else "unlock")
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

-- One light bell tick (a crate's spin, a counter): `pitch` 1 is C5.
function Audio.tick(pitch)
	ring(523.25 * (pitch or 1), 0.22, 0.14)
end

-- Put every voice in its mix group (see Audio.levels). UI pops, coins and XP orbs stay on the channel.
for _, voice in oreVoices do voice.SoundGroup = mix.breaks end
for _, voice in { dirt, crumble, grit, tinkle } do voice.SoundGroup = mix.breaks end
for _, voice in bells do voice.SoundGroup = mix.finds end
sparkle.SoundGroup = mix.finds
for _, voice in cueBells do voice.SoundGroup = mix.cues end
boom.SoundGroup, clink.SoundGroup = mix.cues, mix.cues

return Audio
