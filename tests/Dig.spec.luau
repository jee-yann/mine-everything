-- Plays a solo session with simulated lag, for tests/run_dig.py: the miner digs straight down.
local rep = game:GetService("ReplicatedStorage")
local lag = tonumber(rep:GetAttribute("DigLag")) or 0.2
local ok, problem = pcall(function()
	settings().Network.IncomingReplicationLag = lag
end)
print("MINING_DIG_LAG " .. (if ok then tostring(settings().Network.IncomingReplicationLag) else "unset: " .. tostring(problem)))
local test = game:GetService("StudioTestService")
local marker = "MINING_DIG_RESULT "
local reported = false
local output = game:GetService("LogService").MessageOut:Connect(function(message)
	if message:sub(1, #marker) == marker then
		reported = true
	end
end)
local result = test:ExecutePlayModeAsync("Dig")
if type(result) == "string" then
	print(marker .. result)
else
	local deadline = os.clock() + 150
	while not reported and os.clock() < deadline do
		task.wait(0.25)
	end
end
output:Disconnect()
pcall(function()
	settings().Network.IncomingReplicationLag = 0
end)
