# Effects and sound: where everything lives

A map of every visual effect and sound cue, and the numbers to tune. Everything here was checked in a
muted Studio build, so **all sound levels still need a listen**.

## Sound (`src/client/HarborAudio.luau`)

| Moment | What plays | Tune |
| --- | --- | --- |
| Pick swing contact | `digSounds`: a short tap per ore, shaped by its family's EQ | `digSounds` levels (4th number), `familyMix` |
| Block break | the ore's break voice; dirt crumble; rock grit; gem tinkle | `familyMix` (level and EQ per family: earth, rock, metal, crystal, celestial), `dirt`/`crumble`/`grit`/`tinkle` volumes |
| Rare find (Rare and up) | a glass-bell run: 2 notes for Rare up to 6 for Starfall, plus sparkle and tinkle from Legendary | `runs` (notes, level, ring per rarity), `scale` |
| Rewards and unlocks | the cue palette (`cuesByName`): reward, upgrade, sale, unlock, title, purchase, lucky, starfall | each cue's notes `{ semitones, delay, level, ring }` and its layers (boom, clink, sparkle, tinkle) |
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
| Mine themes (rock tint, cave decor, hall dressing, particles) | `src/shared/MineThemes.luau`, `src/server/MineDecor.luau`, `src/client/MineDressing.luau` | each theme's `hue`, `mix`, `noise`, `rock`, `particle`, `decor` |
| Bag skins | `src/shared/BagLooks.luau` | each recipe's parts |

Reduce Motion (and the menu-motion setting) drop the flashes, lights, rays, rings and the pillar, and
keep a few sparkles.

## Still to do

- Listen to every cue and ore family and set the levels by ear.
- Sell counter: coins already fly to the HUD; a burst at the counter would help.
- Rebirth keeps its own cutscene sounds (`src/client/RebirthCutscene.luau`), which now use the cue palette.
