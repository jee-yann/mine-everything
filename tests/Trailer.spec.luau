local test = game:GetService("StudioTestService")
local marker = "TRAILER_RESULT "
local reported = false
local output = game:GetService("LogService").MessageOut:Connect(function(message)
	if message:sub(1, #marker) == marker then
		reported = true
	end
end)
local result = test:ExecutePlayModeAsync("Trailer place")
if type(result) == "string" then
	print(marker .. result)
else
	-- Some Studio versions start Play asynchronously. Keep its Output open until the in-game driver
	-- can report completion, including the timeout case.
	local deadline = os.clock() + 240
	while not reported and os.clock() < deadline do
		task.wait(0.25)
	end
end
output:Disconnect()
