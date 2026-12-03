# Effects and sound: where everything lives

A map of every visual effect and sound cue, and the numbers to tune. The sounds are written in a
muted Studio build, so they are only right once someone has listened. Heard so far (30 Nov): the
ore breaks and taps. Reworked since and **still to hear**: Copper, Iron, Silver, Sapphire, Platinum,
Meteorite, Eclipsite, the dirt break, footsteps and the pick's-limit sound.

**The ore range** (`lab/README.md`) is the place for that: every block in labelled rows at the mine
entrance, mined with the real pick, and a test panel with a slider for each part of the break and
each group of sounds, controls for the ore you mined last and for dirt, and a play button for the
pick's-limit sound. The tables it drives are the game's own: `Effects.tune` (break effects),
`Audio.levels` (the sound mix), `Audio.voices` (each ore's break), `Audio.earth` (dirt) and
`Audio.limit`.

## Sound (`src/client/HarborAudio.luau`)

| Moment | What plays | Tune |
| --- | --- | --- |
| Pick swing contact | `digSounds`: a short tap per ore, shaped by its family's EQ | `digSounds` levels (4th number), `familyMix` |
| Block break | the ore's break voice: a recorded body, then for some ores one or two soft glass notes chosen for what the ore is (a warm low pair for Copper, one low knock for Iron, a bright shimmer for Silver, a rising pair for Sapphire, a calm octave for Platinum, a deep note that rings on for Meteorite, a low and a high note together for Eclipsite); rock grit; gem tinkle | `Audio.voices[ore]` (`level`, `pitch`, `pings` as `{ semitones from C5, delay, level, ring }`), built from `signatures`, `pings` and `trim`; `familyMix` (level and EQ per family: earth, rock, metal, crystal, celestial) |
| Dirt break | a soft low thump under one of six recipes, chosen by `Audio.earth.kind`: `layered` (the default: packed snow giving way, a spade into soil, the soil it throws, a quiet squelch), `shovel`, `ground`, `deep`, `snow`, `wet`. Each recipe also sets the pick's taps on dirt and the footsteps. Stone is one hard short knock; dirt is longer, lower and grainy | `recipes` in `HarborAudio` (layers as `{ recording, from, to, level, pitch range, delay, eq, slider }`); `Audio.setEarth(kind)`; `Audio.earth` (`thump`, `crunch`, `soil`, `mud`, `pitch`) |
| Rare find (Rare and up) | a glass-bell run: 2 notes for Rare up to 6 for Starfall, plus sparkle and tinkle from Legendary | `runs` (notes, level, ring per rarity), `scale` |
| Rewards, unlocks, sales, notices, mine renewal | the game's own sounds, unchanged: the reward pop at a pitch per event (`Audio.reward`) and the unlock notes (`Audio.unlock`) | the pitch passed to `fx:chime` in `src/client/init.client.luau` |
| Starfall, for the miner who found it | the `starfall` cue: a low boom, a falling cascade of glass notes, sparkle and tinkle. Other miners hear the usual chime | `cuesByName.starfall` (notes `{ semitones, delay, level, ring }`, boom, sparkle, tinkle) |
| The pick's limit | `Audio.peak`: three quiet glass notes (a low one, a fifth, a high octave) under the break of the hardest ore the miner's pick can cut (the ore's `hardness` equals the pick's Power). Not with the first pick, not for Starfall | `Audio.limit` (`notes`, `level`); `every = true` plays it under every ore, for testing |
| Footsteps | `Audio.step`: on dirt, sand and grass two soft steps that take turns (a crunch, a dull dig into soil) with a little wet squelch; a dry knock on rock; a light glassy tick on ore. One a stride, quicker for a faster miner up to a limit; Roblox's own footstep loop is turned down to a quarter on those surfaces and untouched elsewhere | `Audio.earth` for dirt; `steps` (region, pitch, level) for rock and ore; `STRIDE`, `QUICKEST` and `UNDER` in `src/client/Footsteps.luau` |
| A mining streak | the streak ladder (`Audio.pluck`): each block broken within 1.4 seconds of the last plays a soft pluck one step higher up a pentatonic scale; rock an octave lower and quieter than ore; it shimmers at the top instead of climbing into the harsh range | `Audio.ladder` (`style` rise, low or off; `window`; `level`) |
| The whole mix | six groups inside the effects channel: taps, breaks, ladder, finds, cues (the Starfall cascade and the purity gleam), steps | `Audio.levels` (1 is the designed level) |
| Purity gleam (90% and up) | `Audio.gleam`: high glass notes a beat after the break; Flawless adds sparkle, Perfect a five-note rise with sparkle and tinkle | `gleams` (notes per level); silent under 90% so fast mining stays clean |
| Coins, XP orbs, UI buttons | unchanged pops and coin sample | `coins`, `orbs`, `voices` |

An earlier pass gave every reward and notice a new glass-bell cue. They did not sound better than the
originals, so only the ore sounds are new: everything else plays what it always played.

## Visual effects

| Moment | File | Tune |
| --- | --- | --- |
| Block break (flash, dust, sparks, shards, ring, light, rays, swirl) | `src/client/Effects.luau` `breakRig` / `breakFx` | emitter sizes and counts per rarity rank; `dustFor` per family |
| Blocks taken by Vein Miner / Wide Swing | `Effects:veinCut` | uses the light (`quiet`) break |
| Purity gleam: the purer the piece, the more the cut shines (65% and up; bloom from 90%, ring and light from 98%, gold rays and a second wave at 100%) | `Effects:gleam`, tiers in `OrePurity` `Purity.gleams` | glint count and size (scale `t`), bloom, halo, crown, flare |
| Mining and player trails by rarity | `src/shared/CosmeticLooks.luau` `Looks.streak` | `tierLife`, halo width, light reach, glints, comet, rays |
| Pick stays readable under its trail | `Looks.streak` option `clearHead` | the 0.2 fade point, halo width 1.2 |
| Level up, upgrade, Starfall pillar | `src/client/Celebrate.luau` | ring size and speed, spark counts, pillar height (70) and colour |
| Mine renewal: dust and nail sparks as the doorway is boarded up; splinters, dust, stars and a sweep of light when it reopens | `Celebrate.boardsUp`, `Celebrate.mineOpen` | emit counts, speeds, the light's range (34) |
| A new region: a ring over the ground and rising glints in the region's colour, with a NEW REGION banner | `Celebrate.region`; the trigger is in `src/client/init.client.luau` (`deepestRegion`) | ring size (15), glint count |
| A sale: gold sparks off the Sell counter, more for a bigger sale | `Celebrate.sale` | the count (6 to 42, by the sale's size) |
| The block's own pop: for a blink the whole block glows in its colour and swells | `Effects:burst` | `Effects.tune.pop`; fainter for dirt and stone |
| Pieces that match what broke: glassy shards off gems, round nuggets off metal, studded chunks off rock | `Effects:burst` (the chips) | `Effects.tune.chips` |
| Glitter in the ore's colour on every mineral, and a few more stars for each block of a streak | `rig.specks` in `Effects.breakRig`; `Audio.streakStep` | `Effects.tune.sparks` |
| A column of the ore's light over an Epic or rarer find (Starfall keeps its pillar) | `Effects:burst` | `Effects.tune.beam` |
| The strength of every part of a block break | `Effects.tune` in `src/client/Effects.luau` | pop, flash, dust, sparks, chips, ring, light, rays, beam, gleam (1 is the designed amount) |
| Mine themes (rock tint, cave decor, hall dressing, particles) | `src/shared/MineThemes.luau`, `src/server/MineDecor.luau`, `src/client/MineDressing.luau` | each theme's `hue`, `mix`, `noise`, `rock`, `particle`, `decor`; `GAP` in `MineDressing` is the clear air kept between the hall dressing and its timbers and lamps |
| Bag skins | `src/shared/BagLooks.luau` | each recipe's parts |

Reduce Motion (and the menu-motion setting) drop the flashes, lights, rays, rings and the pillar, and
keep a few sparkles.

## Why it sounds and looks this way

The aim is a break that is pleasant to repeat thousands of times, more than a realistic one, while
each material still sounds like itself. Three ideas carry it. A pitch that rises along a chain makes
a repeated action feel like progress (the streak ladder). Small random changes in pitch keep a
sound that plays every second from grating. And a good hit is several small responses landing
together (pop, flash, dust, pieces, glitter, a pluck), each one modest, with the big ones kept for
rare finds. Reduce Motion drops the pop, flash, beam and rays.

An ore should also sound like what it is. Where a recording alone was harsh (Iron and Silver's metal
clank), hollow (Copper) or plain (Sapphire, Eclipsite, Meteorite), the body is now a softer
recording that the first listen liked (the gold clink, stone's knock, diamond's crack) and the ore's
character comes from one or two quiet glass notes after it: low and warm for common metals, high and
clean for precious ones, low and high together for the ores from the deepest layers.

## Still to do

- Pick a dirt sound: the ore range's panel has six to compare. Set the winner as the default
  `Audio.earth.kind` and delete the recipes nobody wants.
- Listen to the reworked ores, dirt, the footsteps and the pick's-limit sound, and set them by ear:
  the ore range's test panel has sliders for each ore's body and glass notes and for dirt's layers,
  and prints the lines to keep.
- The enchanting sounds and effects are Gian's and were left as they are.
