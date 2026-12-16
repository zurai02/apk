-- ModuleScript. Place in ServerScriptService (NOT ReplicatedStorage). Name: AdminWebhook
-- Server-only: clients cannot read ServerScriptService. Holds the webhook URL AND
-- the sending code, so AdminServer only calls Hook.Enabled() and Hook.Send(batch).
local HttpService = game:GetService("HttpService")

local Hook = {
	-- Paste your Discord webhook URL (or the proxy URL your old join system used).
	WebhookUrl = "https://discord.com/api/webhooks/1582691691251367996/9vz17Vfw3doZoBMxtacqJwNRmgLt3wGmz-j6r9JD02O0AoRi7VEPMIUmt7Guh4XeQ0x4",

	-- Relay mode, only used when WebhookUrl is empty.
	RelayUrl = "https://discord.com/api/webhooks/1582691691251367996/9vz17Vfw3doZoBMxtacqJwNRmgLt3wGmz-j6r9JD02O0AoRi7VEPMIUmt7Guh4XeQ0x4",
	RelaySecret = "https://discord.com/api/webhooks/1582691691251367996/9vz17Vfw3doZoBMxtacqJwNRmgLt3wGmz-j6r9JD02O0AoRi7VEPMIUmt7Guh4XeQ0x4",

	Username = "Admin Log",
}

local COLORS = {
	action = 0x3BA55D,
	fail = 0xFAA61A,
	SECURITY = 0xED4245,
	join = 0x57F287,
	left = 0x747F8D,
	server = 0x5865F2,
}

function Hook.Enabled(): boolean
	return Hook.WebhookUrl ~= "" or Hook.RelayUrl ~= ""
end

-- batch: array of { T, Kind, Actor, ActorId, Text }
function Hook.Send(batch)
	if not Hook.Enabled() or #batch == 0 then
		return
	end
	local direct = Hook.WebhookUrl ~= ""
	local serverId = game.JobId == "" and "studio" or string.sub(game.JobId, 1, 8)

	for i = 1, #batch, 10 do -- Discord allows 10 embeds per message
		local embeds = {}
		for j = i, math.min(i + 9, #batch) do
			local e = batch[j]
			local author = { name = e.Actor }
			if e.ActorId and e.ActorId > 0 then
				author.url = "https://www.roblox.com/users/" .. e.ActorId .. "/profile"
			end
			table.insert(embeds, {
				title = string.upper(e.Kind),
				description = e.Text,
				color = COLORS[e.Kind] or 0x2B2D31,
				author = author,
				timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ", e.T),
				footer = { text = "server " .. serverId },
			})
		end

		local ok, res = pcall(function()
			return HttpService:RequestAsync({
				Url = direct and Hook.WebhookUrl or Hook.RelayUrl,
				Method = "POST",
				Headers = {
					["Content-Type"] = "application/json",
					["X-Relay-Secret"] = (not direct) and Hook.RelaySecret or nil,
				},
				Body = HttpService:JSONEncode({
					username = Hook.Username,
					allowed_mentions = { parse = {} },
					embeds = embeds,
				}),
			})
		end)
		if not ok or not res.Success then
			warn("[Admin] webhook failed: " .. tostring(ok and res.StatusCode or res))
		end
		task.wait(1)
	end
end

return Hook
