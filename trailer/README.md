# The trailer place

A second place for recording the trailer: the real game, plus a cast of bot miners wearing your
friends' avatars and a set of scripted camera shots. The game's own place is built from
`default.project.json` and contains none of this.

Everything a shot shows is the game doing what it does. The bots cut real blocks out of the real
mine under the game's own rules (reach, line of sight, pick power, the cut time for their Workshop
levels), and each break is shown with the same event that shows any other miner's break. The camera
moves; nothing in front of it is faked.

## Open it

```powershell
python trailer/build.py
```

Open `build/Trailer.rbxl` in Studio and press **Play**. A panel titled **Trailer director** is on the
left. The opening film does not play by itself here; record it from **Settings → Where the Stars
Took Root**.

`build.py` writes `trailer/trailer.project.json` from the game's `default.project.json` each time, so
the trailer place always matches the game. For live editing, `rojo serve trailer/trailer.project.json`.

## Record a shot

1. Pick a **scene** (who is on stage and what they are doing).
2. Start your screen recorder.
3. Pick a **shot**. The panel, the HUD, the chat and the mouse pointer disappear, the camera holds
   still for a second, plays its move, holds for a second, and hands the camera back.

**Backspace** stops a shot early. **]** hides or shows the panel.

### Scenes

| Scene | What happens |
| --- | --- |
| Friends in the gallery | You and the five friends on the dig floor, opening one wide pit together. |
| Friends at depth | The same, in a chamber cut into the region you pick. The friends' picks are raised to what that rock needs. |
| Me, down a 25-block shaft | You alone at the bottom of a straight shaft, still digging. |
| Send the friends home | Clears the stage. |

A scene keeps running until you start another or send the friends home. The mine's hourly renewal
also clears it. **Renew the mine** brings that renewal on, for a fresh floor between takes.

### Shots

| Shot | Camera |
| --- | --- |
| Island: drift down to the mine | From high over the south shore down to the plaza, ending on the doorway. |
| Island: straight down | A true bird's-eye view of the whole island, sinking and turning. |
| Avenue: push in to the doorway | Low along the avenue to the mine's mouth. |
| Miner: orbit | Round you from behind one shoulder to the front. Moves in if a wall is in the way. |
| Miner: bird's-eye | Straight down on you. In a shaft, the view down the hole, following as you dig. |
| Friends: high and wide | From under the roof, steeply down on everyone at work. Needs a gallery or depth scene. |
| Miner: alongside | Beside you at shoulder height. Walk or mine while it runs. |
| Leaderboards: crane up | From the paving up over the two boards. |
| Sell stall: push in on the keeper | Slow push in on the friend behind the Sell counter. |

Roblox's own free camera (**Shift+P** in a Studio play session) works here too, for anything not on
the list.

### Options

- **Autopilot (mine for me)**: on, a scene mines for you, through the same Swing and Mine events
  your own clicks send, so your pack, XP and gold are real. It only acts inside a scene: with no
  scene running you play by hand as normal, first person included.
- **My name tag** and **Friends' name tags**: the title plates over heads. They apply all the time,
  in a shot or not, so a take you play by hand is clean too. Yours starts off, the friends' on.
- **Loop the shot**: replays the move until you press Backspace.
- **Fill the leaderboards**: on, the boards behind spawn list the friends at the levels and rebirths
  in `server/Cast.luau` (the top three stand on the podiums in their avatars), then a dozen
  invented miners. Your own row is your real one. Off, the boards show what the game shows. See
  "The leaderboards are staged" below.
- **Reset my progress**: back to a brand-new miner (level 1, starter pick, no gold), for recording
  the starter-gear beats again after top gear. It is the game's own reset, the one Settings shows
  when `AllowProgressReset` is on. Press it twice: it erases everything this miner has in this
  place. It also sends the friends home.
- **Top gear, and empty my pack**: the top pick, speed and pack your rebirths allow. The starter
  pack holds eight blocks, and the autopilot stops when the pack is full.

## What is cleared for you

- The first-trip guide (its gold line, arrows and markers) is turned off when the session starts,
  the same way Settings → First expedition → Skip guide does it.
- During a shot: the HUD, chat, player list, mouse pointer, and the markers only you see (the ore
  compass, the Starfall compass, friends' markers).
- The defaults for the name tags and the guide are at the top of `client/init.luau`.

## The leaderboards are staged

Everything else in this place is the game doing what it does. The filled leaderboards are not: the
friends' scores are made up, and the invented miners do not exist. Nothing is saved and nothing
reaches the real global records, but a viewer of the trailer will read the boards as real players.
If the trailer has to show only what is true of the game, turn the switch off, or set `filler = 0`
in `server/Cast.luau` to list only the friends.

## Change things

- **Who is in the cast, and their gear**: `server/Cast.luau`. A line per friend: a Roblox user id,
  Workshop levels, and the level and rebirths their title and the leaderboards show. They are the
  five stall keepers today. The same file says how many invented miners fill the boards.
- **How the friends move**: `server/Miner.luau`. They walk at an easy pace (a little different for
  each), step up to the rock they are about to cut, take the nearest blocks in no fixed order, and
  between blocks sometimes pause, hop, or wander a few steps (`Miner:breathe` has the odds).
- **Where everyone stands and what they do**: the `gallery` and `chamber` tables at the top of
  `server/init.luau`. Plans are `quarry` (clear a three-by-three patch a level at a time), `shaft`,
  `stairs`, `tunnel` and `idle`.
- **A shot's path, length or lens**: `client/Shots.luau`. Each shot is a few lines of numbers, in
  studs (a mine block is 6 across). To add a shot, add an entry to its list and it appears on the
  panel.

## Who can use it

Anyone in Studio. In a published copy of this place, only the game's creator: the panel does not
appear for anyone else, and the server ignores their requests.

## Check it

```powershell
python tests/run_trailer.py <path to the Studio executable>
```

plays every scene and every shot in Studio and fails if a miner doesn't mine, a shot loses its
subject, the HUD shows during a shot, or the camera isn't handed back. It cannot judge whether a
shot looks good: that needs your eye.
