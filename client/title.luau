-- LocalScript. Place in StarterPlayer > StarterPlayerScripts. Name: AdminPublic
-- Runs for every player: announcement banner + presence chat title.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local TextChatService = game:GetService("TextChatService")

local Config = require(RS:WaitForChild("AdminConfig"))
local lp = Players.LocalPlayer

----------------------------------------------------------------------
-- chat title (needs TextChatService as the chat version, not legacy chat)
----------------------------------------------------------------------
TextChatService.OnIncomingMessage = function(message)
	local props = Instance.new("TextChatMessageProperties")
	local src = message.TextSource
	if src then
		local plr = Players:GetPlayerByUserId(src.UserId)
		if plr and plr:GetAttribute("AdminTitle") == true then
			props.PrefixText = string.format(
				'<font color="%s">[%s]</font> %s',
				Config.TitleColor,
				Config.Title,
				message.PrefixText
			)
		end
	end
	return props
end

----------------------------------------------------------------------
-- announcement banner
----------------------------------------------------------------------
task.spawn(function()
	local ev = RS:WaitForChild("AdminAnnounce", 30)
	if not ev then
		return
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "AdminAnnounce"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 200
	gui.Parent = lp:WaitForChild("PlayerGui")

	local banner = Instance.new("Frame")
	banner.BorderSizePixel = 0
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, -140)
	banner.Size = UDim2.fromOffset(560, 92)
	banner.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
	banner.BackgroundTransparency = 0.2
	banner.Parent = gui

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 22)
	c.Parent = banner
	local s = Instance.new("UIStroke")
	s.Color = Color3.new(1, 1, 1)
	s.Transparency = 0.88
	s.Parent = banner

	Config.ApplyBlur(banner, Config.BannerBlur)

	local head = Instance.new("TextLabel")
	head.BorderSizePixel = 0
	head.BackgroundTransparency = 1
	head.Position = UDim2.fromOffset(20, 10)
	head.Size = UDim2.new(1, -40, 0, 18)
	head.Font = Enum.Font.GothamBold
	head.TextSize = 13
	head.TextColor3 = Color3.fromRGB(140, 140, 140)
	head.TextXAlignment = Enum.TextXAlignment.Left
	head.Parent = banner

	local body = Instance.new("TextLabel")
	body.BorderSizePixel = 0
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromOffset(20, 30)
	body.Size = UDim2.new(1, -40, 1, -38)
	body.Font = Enum.Font.GothamMedium
	body.TextSize = 17
	body.TextWrapped = true
	body.TextColor3 = Color3.new(1, 1, 1)
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.Parent = banner

	local queue = {}
	local busy = false

	local function tween(props, t)
		local tw = TweenService:Create(banner, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
		tw:Play()
		tw.Completed:Wait()
	end

	local function pump()
		if busy then
			return
		end
		busy = true
		task.spawn(function()
			while #queue > 0 do
				local item = table.remove(queue, 1)
				head.Text = "ANNOUNCEMENT  -  " .. string.upper(item.From)
				body.Text = item.Text
				tween({ Position = UDim2.new(0.5, 0, 0, 16) }, 0.35)
				task.wait(item.Duration)
				tween({ Position = UDim2.new(0.5, 0, 0, -140) }, 0.3)
			end
			busy = false
		end)
	end

	ev.OnClientEvent:Connect(function(data)
		if typeof(data) ~= "table" or typeof(data.Text) ~= "string" then
			return
		end
		if #queue >= 5 then
			return
		end
		table.insert(queue, {
			Text = string.sub(data.Text, 1, 200),
			From = typeof(data.From) == "string" and string.sub(data.From, 1, 30) or "Admin",
			Duration = typeof(data.Duration) == "number" and math.clamp(data.Duration, 3, 30) or 8,
		})
		pump()
	end)
end)

----------------------------------------------------------------------
-- /admin chat command. Registered for everyone so it never shows in chat.
-- It only flips a local attribute; the panel script exists only for the owner.
----------------------------------------------------------------------
local cmd = Instance.new("TextChatCommand")
cmd.Name = "AdminOpenCommand"
cmd.PrimaryAlias = "/admin"
cmd.Parent = TextChatService
cmd.Triggered:Connect(function()
	lp:SetAttribute("AdminToggle", os.clock())
end)
