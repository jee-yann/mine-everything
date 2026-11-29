# Test places

Two small ways to try sounds and effects without playing through the game. Both are for Studio only.

- **The ore range** is the real game with every block laid out at the mine entrance. Use it to feel
  each ore with the real pick.
- **The FX lab** is a separate little place with sliders. Use it to compare settings and agree on
  levels.

# Ore range

Every block in the game lies in labelled rows on the dig floor, just inside the mine doorway. You
mine them with the real pick, so the taps, cracks, break, find chime, purity gleam and pickup are
exactly what a miner gets. Any pick cuts them, each grows back about three seconds after it is
mined, and you are handed the top pick, speed and pack so cuts are quick. The mine below is
untouched.

```powershell
rojo build lab/ore-range.project.json -o build/OreRange.rbxl
```

Open `build/OreRange.rbxl` in Studio, press **Play** and walk through the arch. In any other
Studio session of the game, `/test range` in chat turns it on (and off again).

While the range is on, a small **Ore range sound test** box sits at the left of the screen:

- **Play pick's limit** plays the pick's-limit sound on its own. In the game it plays under the break
  of the hardest ore your pick can cut, which the range's top pick only meets on the deepest ores.
- **Limit on every ore** plays it under every ore you break in the range, to hear it against each one.
- **Footsteps** steps through Normal, Loud, Off and Quiet. Walk along the dirt rows and over the ore
  blocks to hear the difference.

`lab/ore-range.project.json` is `default.project.json` with one attribute added (`OreRange` on
ReplicatedStorage). If the main project file changes, copy the change across.

# FX lab

A small separate place for trying the game's block-break effects and sounds, and for agreeing on
settings. It is not part of the game: it loads the game's own `Effects`, `HarborAudio` and
`Celebrate` modules, so what you see and hear is exactly what the game does.

## Open it

```powershell
rojo build lab/fx-lab.project.json -o build/FxLab.rbxlx
```

Open `build/FxLab.rbxlx` in Roblox Studio and press **Play**. Turn your sound on.

## Use it

- **Click any ore block** on the wall to break it. All ores are there, commonest at the bottom.
- **The piece**: set the purity of what you break (the gleam starts at 65% and peaks at 100%), or
  roll it at random. *Hold to keep mining* repeats while the button is down, to judge how a setting
  feels after a hundred blocks. *Seen as another miner's break* shows the lighter version.
- **Starting points**: four settings to compare. *As designed* is what the game ships with, *Soft*
  is the quietest and most like a tapping video, *Punchy* turns everything up, and *Plain* is the
  closest to a real pick on rock (no ladder, pop or beam).
- **Streak ladder**: each block broken soon after the last plays a pluck one step higher. Try
  *Glass rise*, *Low, woody* and *Off* while holding the button down on a row of blocks.
- **Break effects** and **Sound levels**: a slider for each part of the break and each group of
  sounds. 1.00 is the designed amount, 0 turns it off.
- **Pick's limit**: a play button for the pick's-limit sound on its own, a switch to hear it with
  every ore you break, and its level.
- **This ore's sound**: sliders for the ore you broke last. *Body* is the recording (level and
  pitch); the two *glass notes* are the soft notes after it (level, pitch in semitones, how long it
  rings). Set a note's level to 0 to remove it. *Break it again* replays the ore.
- **Footsteps**: a few steps on dirt, on rock and on ore, and a level for them under *Sound levels*.
- **Big moments** and **Purity gleam**: level up, upgrade, Starfall, a sale, a new region, the renewal
  boards going up and the mine reopening, with the game's own sounds, and the three gleam levels.

## Keep a setting

**Numbers to keep** at the bottom of the panel shows the settings as text, with one more line for
each ore whose sound you reshaped. Send them back, or paste them into the game:

- `Effects.tune` near the top of `src/client/Effects.luau`
- `Audio.levels`, `Audio.limit` and the `signatures`, `pings` and `trim` tables behind `Audio.voices`
  in `src/client/HarborAudio.luau`

Those tables are the only place the settings live, so the game and the lab always agree.
