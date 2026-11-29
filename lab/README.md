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
- **Big moments** and **Every cue**: level up, upgrade, Starfall, a sale, a new region, the renewal
  boards going up and the mine reopening, and each reward sound on its own.

## Keep a setting

**Numbers to keep** at the bottom of the panel shows two lines. Send them back, or paste them into
the game:

- `Effects.tune` near the top of `src/client/Effects.luau`
- `Audio.levels` near the top of `src/client/HarborAudio.luau`

Those two tables are the only place the settings live, so the game and the lab always agree.
