# Ore range: the test place

One place for trying the game's sounds and block-break effects without playing through the game.
It is the real game with every block laid out at the mine entrance, so you mine with the real pick
and hear and see exactly what a miner gets. Studio only.

Every block in the game lies in labelled rows on the dig floor, just inside the mine doorway. Any
pick cuts them, each grows back about three seconds after it is mined, and you are handed the top
pick, speed and pack so cuts are quick. The mine below is untouched.

## Open it

```powershell
rojo build lab/ore-range.project.json -o build/OreRange.rbxl
```

Open `build/OreRange.rbxl` in Studio, press **Play** and walk through the arch. Turn your sound on.
In any other Studio session of the game, `/test range` in chat turns it on (and off again).

`lab/ore-range.project.json` is `default.project.json` with one attribute added (`OreRange` on
ReplicatedStorage). If the main project file changes, copy the change across.

## The test panel

While the range is on, an **Open sound test** button sits at the top left. It opens a panel that changes
what you hear and see as you mine:

- **Pick's limit**: a play button for the pick's-limit sound on its own, a switch to hear it under
  every ore you mine, and its level. In the game it plays under the break of the hardest ore your
  pick can cut, which the range's top pick only meets on the deepest ores.
- **This ore's sound** follows the ore you mined last. *Body* is the recording it is cut from (six
  to choose from), with its length, level and pitch. The two *glass notes* are the soft notes after
  it (level, pitch in semitones, how long it rings). Set a note's level to 0 to remove it.
- **Dirt**: six dirt sounds to choose between (*Layered* is what the game ships with, then *Shovel
  dig*, *Crunchy ground*, *Deep thud*, *Soft crunch* and *Wet mud*). Each changes the break, the
  pick's taps and the footsteps together, so mine the dirt rows and walk along them after picking
  one. Below the buttons, sliders set the level of each part and the pitch.
- **Sound levels**: each group of sounds, footsteps included, and the streak ladder's style (*Glass
  rise*, *Low, woody*, *Off*).
- **Break effects**: a slider for each part of the break. 1.00 is the designed amount, 0 turns it
  off.
- **Starting points**: four settings to compare. *As designed* is what the game ships with, *Soft*
  is the quietest, *Punchy* turns everything up, and *Plain* has no ladder, pop or beam.
- **Big moments**: level up, upgrade, a sale, a new region, the renewal boards going up and the mine
  reopening, with the game's own sounds, and the three purity gleams.

Walk along the dirt rows and over the ore blocks to hear the footsteps.

## Keep a setting

**Numbers to keep** at the bottom of the panel shows the settings as text, with one more line for
each ore whose sound you reshaped. Send them back, or paste them into the game:

- `Effects.tune` near the top of `src/client/Effects.luau`
- `Audio.levels`, `Audio.earth` (its `kind` is the dirt sound), `Audio.limit` and the `signatures`, `pings` and `trim` tables
  behind `Audio.voices` in `src/client/HarborAudio.luau`

Those tables are the only place the settings live, so the game and the panel always agree.
