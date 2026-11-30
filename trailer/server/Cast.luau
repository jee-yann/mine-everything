-- Who plays the friends in the trailer place, and what they carry.
--
-- `user` is a Roblox user id: the avatar and name are fetched from Roblox when the server starts.
-- These five are the stall keepers (Server.StallKeepers), so the miners in a shot are the same
-- friends who stand behind the counters. To add a friend, add a line. To leave one out of the
-- shots, delete their line (the keeper stays behind the counter).
--
-- `power`, `speed` and `pack` are Workshop levels, exactly as a player buys them: the pick they hold,
-- how long each block takes them, and the size of the pack on their back. `level` is the mining
-- level their title shows. In a deep scene a miner's pick is raised to the one that depth needs,
-- as a real miner's would have to be.
return {
	members = {
		{ user = 2883466488, power = 5, speed = 14, pack = 8, level = 24 },
		{ user = 1516848827, power = 3, speed = 9, pack = 5, level = 12 },
		{ user = 1520793448, power = 4, speed = 11, pack = 6, level = 17 },
		{ user = 8819836, power = 6, speed = 16, pack = 9, level = 31 },
		{ user = 2975677651, power = 2, speed = 7, pack = 4, level = 8 },
	},
	-- The opening film plays on a first visit, and every Studio session is a first visit. Here it
	-- waits to be asked for (Settings → Where the Stars Took Root), so a session starts in the game.
	skipFilm = true,
}
