-- Redeem codes, entered in Settings → Codes. They live on the server only, so nobody can read the list
-- from the client. Each code can be redeemed once per miner (Profile store.codes). Codes are not case
-- sensitive. To add one: a new entry below with its rewards and, optionally, `ends` (Unix time, UTC)
-- after which it stops working. Post new codes in the Discord or on social media to grow the community.
--   crates   Starfall Crates added to the inventory
--   items    { [Collectibles item id] = count } (tonics and gold items)
--   minutes  minutes of the miner's own gold earnings (Earnings.minutes)
local Codes = {}

Codes.list = {
	LAUNCH = { crates = 1, minutes = 15, text = "a Starfall Crate and 15 minutes of gold" },
	STARFALL = { items = { LuckyBrew = 1 }, text = "a Lucky Brew" },
	MINER = { items = { HasteTonic = 1, GoldTonic = 1 }, text = "a Haste Tonic and a Gold Tonic" },
}

-- Redeems `raw` for profile `p` at Unix time `now`. Returns what was given (a sentence), or nil and why.
function Codes.redeem(p, raw, now, Earnings)
	if type(raw) ~= "string" or #raw > 32 then return nil, "That code doesn't exist" end
	local key = string.upper((raw:gsub("%s", "")))
	local code = Codes.list[key]
	if not code or (code.ends and now > code.ends) then return nil, "That code doesn't exist or has ended" end
	p.store.codes = p.store.codes or {}
	if p.store.codes[key] then return nil, "You already redeemed that code" end
	p.store.codes[key] = true
	if code.crates then
		p.col.items.StarfallGeode = (p.col.items.StarfallGeode or 0) + code.crates
	end
	for id, n in code.items or {} do
		p.col.items[id] = (p.col.items[id] or 0) + n
	end
	if code.minutes then
		p.gold += Earnings.minutes(p, code.minutes)
	end
	return code.text
end

return Codes
