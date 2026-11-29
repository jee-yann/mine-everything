-- Tags before a name in chat. The game's owner (the Owner attribute, set by the server) speaks with a
-- red [OWNER] tag; everyone else's messages are left as Roblox draws them.
local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local Tags = {}
Tags.owner = '<font color="#FF5F6D"><b>[OWNER]</b></font> '

-- The tag for a speaker, or nil.
function Tags.of(speaker)
	return if speaker and speaker:GetAttribute("Owner") then Tags.owner else nil
end

-- TextChatService asks this about every message before showing it.
function Tags.incoming(message)
	local source = message.TextSource
	local tag = source and Tags.of(Players:GetPlayerByUserId(source.UserId))
	if not tag then return nil end
	local properties = Instance.new("TextChatMessageProperties")
	properties.PrefixText = tag .. message.PrefixText
	return properties
end

function Tags.start()
	TextChatService.OnIncomingMessage = Tags.incoming
end

return Tags
