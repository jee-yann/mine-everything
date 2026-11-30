-- The trailer's camera shots. Each is a path for the camera and nothing else: what is in front of
-- it is the game, running as it runs for anyone.
--
-- A shot has a name, a length in seconds, and `frame(u, S, P)`, which returns where the camera is
-- (a CFrame) and its field of view when the shot is `u` of the way through (0 to 1). `prepare(S)`,
-- if it has one, runs once before the shot and returns `P`, anything the shot wants to keep (or nil
-- and a reason, when the shot can't be taken from here).
--
-- `S` is what a shot can ask about the world (the director in init.luau fills it in):
--   S.origin, S.landing, S.entrance   the mine's origin, the spawn plaza, the mine doorway
--   S.hero(), S.heroFacing()          where the player is, and the way they face
--   S.members(), S.group()            where the player and every friend on stage are, and their middle
--   S.stage()                         middle and size of the open space the scene plays in
--   S.reach(from, direction, far)     how far it is from a point to the first rock or building
--   S.court(), S.keeper(stall)        the leaderboard court, a stall keeper's head
--   S.dt                              seconds since the last frame
--
-- To add a shot, add an entry to `list`. To retime or reframe one, change its numbers: distances
-- are studs, and a mine block is 6 across.
local Shots = {}
local V = Vector3.new
local up = Vector3.yAxis

local function mix(a, b, u)
	return a + (b - a) * u
end
-- Already travelling on its first frame and still travelling on its last, like the moving shots of
-- the opening film, so a shot cuts cleanly against whatever comes next.
local function glide(u)
	return u - 0.25 * math.sin(2 * math.pi * u) / (2 * math.pi)
end
local function flat(v)
	v = V(v.X, 0, v.Z)
	return if v.Magnitude > 0.01 then v.Unit else -Vector3.zAxis
end
local function turned(v, degrees)
	return CFrame.fromAxisAngle(up, math.rad(degrees)) * v
end
-- A point that follows `target` a little behind it, so a miner dropping a block at a time doesn't
-- shake the camera.
local function follow(P, S, key, target, rate)
	local last = P[key]
	local now = if last then last:Lerp(target, 1 - math.exp(-S.dt * (rate or 4))) else target
	P[key] = now
	return now
end

-- Where the lens goes when it wants to sit at `at + out` but rock may be in the way: as far along
-- that line as is clear. It comes in at once when something is in the way and eases back out.
local function clearOf(P, S, at, out)
	local clear = math.min(out.Magnitude, S.reach(at, out.Unit, out.Magnitude + 1.2) - 1.2)
	P.far = math.min(clear, if P.far then P.far + (clear - P.far) * (1 - math.exp(-S.dt * 3)) else clear)
	return at + out.Unit * math.max(P.far, 2)
end

-- The view of `at` from as far along `out` as is clear. `at` trails the subject so the camera
-- doesn't shake, but when rock has pushed the lens in close, a miner who drops a block would be
-- out of frame before a trailing aim caught up: then the aim moves onto where they are (`now`).
local function lookFrom(P, S, at, out, now)
	local eye = clearOf(P, S, at, out)
	return CFrame.lookAt(eye, at:Lerp(now, math.clamp((6 - (eye - at).Magnitude) / 4, 0, 1)))
end

Shots.list = {
	{
		id = "island", name = "Island: drift down to the mine", seconds = 9,
		-- From high over the south shore down to the plaza, ending on the mine doorway.
		frame = function(u, S)
			local k = glide(u)
			local plaza, gate = S.landing, S.entrance
			local north = flat(gate - plaza)
			local east = north:Cross(up)
			local eye = (plaza - north * 96 + east * 34 + V(0, 150, 0)):Lerp(plaza - north * 18 - east * 4 + V(0, 34, 0), k)
			local aim = (plaza + north * 46):Lerp(gate + north * 4 + V(0, 7, 0), k)
			return CFrame.lookAt(eye, aim), 60
		end,
	},
	{
		id = "overhead", name = "Island: straight down", seconds = 8,
		-- A true bird's-eye view of the whole island, sinking and turning slowly, the mine at the top.
		frame = function(u, S)
			local k = glide(u)
			local north = flat(S.entrance - S.landing)
			local center = S.landing:Lerp(S.entrance, 0.45)
			return CFrame.lookAt(center + V(0, mix(330, 235, k), 0), center, turned(north, mix(-10, 12, k))), 55
		end,
	},
	{
		id = "arrive", name = "Avenue: push in to the doorway", seconds = 7,
		frame = function(u, S)
			local k = glide(u)
			local plaza, gate = S.landing, S.entrance
			local north = flat(gate - plaza)
			local eye = (plaza + north * 14 + V(0, 3, 0)):Lerp(gate - north * 2 + V(0, 1, 0), k)
			return CFrame.lookAt(eye, gate + north * 30 + V(0, 3.5, 0)), 55
		end,
	},
	{
		id = "orbit", name = "Miner: orbit", seconds = 8,
		-- Round the player from behind one shoulder to the front. Needs open space: the gallery, a
		-- pit, a chamber, or anywhere on the surface. Where a wall or the rim of a pit would come
		-- between, the camera moves in until it is clear.
		prepare = function(S)
			local at = S.hero() + V(0, 2.2, 0)
			local rise = math.min(6, S.reach(at, up, 12) - 1)
			local facing = S.heroFacing()
			local a0 = math.atan2(-facing.X, -facing.Z) - math.rad(40)
			-- The widest circle the sweep can keep, and whether there is any room at all.
			local room = 13
			for i = 0, 10 do
				local a = a0 + math.rad(150) * i / 10
				local out = V(math.sin(a) * room, rise, math.cos(a) * room)
				room = math.min(room, math.max(S.reach(at, out.Unit, out.Magnitude + 1.2) - 1.2, 0))
			end
			if room < 3 then return nil, "No room to orbit here" end
			return { r = math.max(room, 6), rise = rise, a0 = a0 }
		end,
		frame = function(u, S, P)
			local at = follow(P, S, "at", S.hero() + V(0, 2.2, 0))
			local a = P.a0 + math.rad(150) * glide(u)
			return lookFrom(P, S, at, V(math.sin(a) * P.r, P.rise, math.cos(a) * P.r), S.hero() + V(0, 2.2, 0)), 50
		end,
	},
	{
		id = "above", name = "Miner: bird's-eye", seconds = 8,
		-- Straight down on the player, sinking toward them. In a shaft this is the view down the
		-- hole, and it follows them as they dig.
		prepare = function(S)
			if S.reach(S.hero() + V(0, 2, 0), up, 40) < 6 then return nil, "No headroom here" end
			return { facing = S.heroFacing() }
		end,
		frame = function(u, S, P)
			local k = glide(u)
			local at = follow(P, S, "at", S.hero())
			-- As high as the rock overhead allows: a miner who drops into a cave may come out
			-- under a different column from the one they went down.
			local eye = clearOf(P, S, at + V(0, 1, 0), V(0, mix(34, 15, k), 0))
			return CFrame.lookAt(eye, at, turned(P.facing, mix(-18, 22, k))), 58
		end,
	},
	{
		id = "wide", name = "Friends: high and wide", seconds = 9,
		-- From under the roof of the scene's space, steeply down on everyone at work, sliding
		-- across in front of them. Steep, so it sees into the pits they dig. Start a scene first.
		prepare = function(S)
			local center, size = S.stage()
			if not center then return nil, "Start a scene first" end
			-- A shaft is one block across: there is nowhere to stand back. Its shot is the bird's-eye.
			if math.min(size.X, size.Z) < 12 then return nil, "No room for this in a shaft: use Miner: bird's-eye" end
			local half = size / 2
			local roof = center.Y + half.Y - 1.3
			for _, across in { -0.7, 0, 0.7 } do
				local from = V(center.X + across * half.X, center.Y - half.Y + 2, center.Z + half.Z - 3)
				roof = math.min(roof, from.Y + S.reach(from, up, 40) - 1.1)
			end
			return { center = center, half = half, roof = roof }
		end,
		frame = function(u, S, P)
			local k = glide(u)
			local c, half = P.center, P.half
			local group = follow(P, S, "aim", S.group(), 2.5)
			local sideways = math.max(half.X - 1.5, 0.5)
			local eye = V(
				math.clamp(group.X + mix(-9, 9, k), c.X - sideways, c.X + sideways),
				P.roof,
				math.min(group.Z + mix(10, 8, k), c.Z + math.max(half.Z - 1.5, 0.5)))
			return CFrame.lookAt(eye, V(group.X, math.min(group.Y, c.Y - half.Y + 1), group.Z)), 75
		end,
	},
	{
		id = "follow", name = "Miner: alongside", seconds = 7,
		-- Beside the player at shoulder height, easing in. Walk or mine while it runs. It takes
		-- whichever side has the room, and no more of it than there is.
		prepare = function(S)
			local facing = S.heroFacing()
			local at = S.hero() + V(0, 1.8, 0)
			local right = facing:Cross(up)
			local room, side = S.reach(at, right, 12) - 1.2, 1
			local other = S.reach(at, -right, 12) - 1.2
			if other > room + 1 then room, side = other, -1 end
			if room < 4 then return nil, "No room alongside here" end
			return { facing = facing, right = right * side, side = math.min(10, room), back = math.min(3, S.reach(at, -facing, 6) - 1) }
		end,
		frame = function(u, S, P)
			local k = glide(u)
			local at = follow(P, S, "at", S.hero() + V(0, 1.8, 0), 6)
			local out = P.right * mix(P.side, P.side * 0.8, k) + P.facing * mix(P.back, -P.back * 0.6, k) + V(0, mix(1.5, 0.6, k), 0)
			return lookFrom(P, S, at, out, S.hero() + V(0, 1.8, 0)), 45
		end,
	},
	{
		id = "court", name = "Leaderboards: crane up", seconds = 8,
		prepare = function(S)
			local center, size = S.court()
			if not center then return nil, "The leaderboard court isn't loaded here" end
			return { center = center, size = size }
		end,
		frame = function(u, S, P)
			local k = glide(u)
			local c = P.center
			-- The boards face the plaza.
			local front = flat(S.landing - c)
			local right = front:Cross(up)
			local eye = (c + front * 18 - right * 15 + V(0, 4 - P.size.Y / 2, 0)):Lerp(c + front * 42 + right * 9 + V(0, P.size.Y / 2 + 9, 0), k)
			return CFrame.lookAt(eye, c + V(0, mix(-1, 2, k), 0)), 55
		end,
	},
	{
		id = "keeper", name = "Sell stall: push in on the keeper", seconds = 6,
		prepare = function(S)
			local head = S.keeper("Sell")
			if not head then return nil, "The Sell keeper isn't at the stall yet" end
			return { head = head }
		end,
		frame = function(u, S, P)
			local k = glide(u)
			local at = P.head.Position
			local front = flat(P.head.LookVector)
			local right = front:Cross(up)
			local eye = (at + front * 15 + right * 4 + V(0, 2.2, 0)):Lerp(at + front * 7.5 - right + V(0, 0.9, 0), k)
			return CFrame.lookAt(eye, at - V(0, 0.4, 0)), 38
		end,
	},
}

Shots.byId = {}
for _, shot in Shots.list do Shots.byId[shot.id] = shot end

return Shots
