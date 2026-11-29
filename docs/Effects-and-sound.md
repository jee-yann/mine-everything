# Effects and sound: where everything lives

A map of every visual effect and sound cue, and the numbers to tune. Everything here was checked in a
muted Studio build, so **all sound levels still need a listen**.

**The FX lab** (`lab/README.md`) is a small separate place for that: click any ore to break it, move a
slider for each part of the break and each group of sounds, and play every cue and big moment. The
two tables it drives are the game's own: `Effects.tune` (break effects) and `Audio.levels` (the
sound mix), both 1 by default.

## Sound (`src/client/HarborAudio.luau`)

| Moment | What plays | Tune |
| --- | --- | --- |
| Pick swing contact | `digSounds`: a short tap per ore, shaped by its family's EQ | `digSounds` levels (4th number), `familyMix` |
| Block break | the ore's break voice; dirt crumble; rock grit; gem tinkle | `familyMix` (level and EQ per family: earth, rock, metal, crystal, celestial), `dirt`/`crumble`/`grit`/`tinkle` volumes |
| Rare find (Rare and up) | a glass-bell run: 2 notes for Rare up to 6 for Starfall, plus sparkle and tinkle from Legendary | `runs` (notes, level, ring per rarity), `scale` |
| Rewards and unlocks | the cue palette (`cuesByName`): reward, upgrade, sale, unlock, title, purchase, lucky, starfall | each cue's notes `{ semitones, delay, level, ring }` and its layers (boom, clink, sparkle, tinkle) |
| Mine renewal | `warn` for the 60, 30 and 10 second warnings, rising `Audio.tick`s for the last five seconds, `boards` when the doorway is boarded up, `open` when it reopens | the same cue fields |
| A region reached for the first time this visit | `region`: a low open fifth | the same cue fields |
| The bag fills | `full`: two soft falling notes, once, the moment it fills | the same cue fields |
| A mining streak | the streak ladder (`Audio.pluck`): each block broken within 1.4 seconds of the last plays a soft pluck one step higher up a pentatonic scale; rock an octave lower and quieter than ore; it shimmers at the top instead of climbing into the harsh range | `Audio.ladder` (`style` rise, low or off; `window`; `level`) |
| The whole mix | five groups inside the effects channel: taps, breaks, ladder, finds, cues | `Audio.levels` (1 is the designed level) |
| Purity gleam (90% and up) | `Audio.gleam`: high glass notes a beat after the break; Flawless adds sparkle, Perfect a five-note rise with sparkle and tinkle | `gleams` (notes per level); silent under 90% so fast mining stays clean |
| Crate spin ticks | `Audio.tick` | its level (0.22) and ring (0.14) |
| Coins, XP orbs, UI buttons | unchanged pops and coin sample | `coins`, `orbs`, `voices` |

Every celebration used to play the same UI pop; `Audio.reward` and `Audio.unlock` now map to cues, and
the client's feedback handler (`src/client/init.client.luau`) picks a cue per event.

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
| Mine themes (rock tint, cave decor, hall dressing, particles) | `src/shared/MineThemes.luau`, `src/server/MineDecor.luau`, `src/client/MineDressing.luau` | each theme's `hue`, `mix`, `noise`, `rock`, `particle`, `decor` |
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

## Still to do

- Listen to every cue and ore family in the FX lab and set `Audio.levels` and `Effects.tune` by ear.
- The enchanting sounds and effects are Gian's and were left as they are.
- Rebirth keeps its own cutscene sounds (`src/client/RebirthCutscene.luau`), which now use the cue palette.
