-- LocalScript. Place in StarterPlayer > StarterPlayerScripts. Name: AdminClient
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local Config = require(RS:WaitForChild("AdminConfig"))
local rf = RS:WaitForChild("AdminRF", 15)
local lp = Players.LocalPlayer
if not rf then
	warn("[AdminPanel] AdminRF missing. Is AdminServer running?")
	return
end

if not rf:InvokeServer("IsAdmin") then
	return
end
local isOwnerUser = rf:InvokeServer("IsOwner") == true

-- palette (matches reference: near-black, soft grey cards)
local BG = Color3.fromRGB(15, 15, 15)
local CARD = Color3.fromRGB(32, 32, 32)
local TXT = Color3.fromRGB(255, 255, 255)
local SUB = Color3.fromRGB(140, 140, 140)
local RED = Color3.fromRGB(222, 75, 62)
local YEL = Color3.fromRGB(246, 196, 58)
local GRN = Color3.fromRGB(100, 200, 80)
local DANGER = Color3.fromRGB(235, 90, 80)

local settings = { reduceMotion = false, reduceTransparency = false, bold = false, speed = 1 }
local SPEED_NAMES = { "Smooth", "Fast", "Instant" }
local SPEED_MULT = { 1, 0.5, 0 }
local labels = {}  -- { inst, boldFlag }
local blurs = {}   -- UIBlur instances (max 10 active in-game per DevForum)
local surfaces = {} -- { frame, baseTransparency }

local function make(class, props, parent)
	local i = Instance.new(class)
	if i:IsA("GuiObject") then
		i.BorderSizePixel = 0
	end
	for k, v in props do
		i[k] = v
	end
	i.Parent = parent
	return i
end

local function corner(p, r)
	return make("UICorner", { CornerRadius = UDim.new(0, r) }, p)
end

local function stroke(p, t)
	return make("UIStroke", {
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = t or 0.9,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, p)
end

local function tw(obj, props, t)
	local d = settings.reduceMotion and 0 or (t or 0.18) * SPEED_MULT[settings.speed]
	TweenService:Create(obj, TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

-- UIBlur.Strength is an enum (Light / Medium / Heavy). Config.ApplyBlur resolves it.
local function addBlur(parent, strengthName)
	local b = Config.ApplyBlur(parent, strengthName)
	if b then
		table.insert(blurs, b)
	end
	return b
end

local function label(parent, text, size, color, bold)
	local l = make("TextLabel", {
		BackgroundTransparency = 1,
		Text = text,
		TextSize = size,
		TextColor3 = color or TXT,
		Font = Enum.Font.GothamMedium,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
	table.insert(labels, { l, bold })
	return l
end

local function applyBold()
	for _, e in labels do
		e[1].Font = (settings.bold or e[2]) and Enum.Font.GothamBold or Enum.Font.GothamMedium
	end
end

local function applyTransparency()
	local off = settings.reduceTransparency
	for _, b in blurs do
		pcall(function()
			b.Enabled = not off
		end)
	end
	for _, s in surfaces do
		s[1].BackgroundTransparency = off and math.min(s[2], 0.02) or s[2]
	end
end

local function surface(frame, base)
	table.insert(surfaces, { frame, base })
	frame.BackgroundTransparency = base
end

-- Liquid glass: bright rim (UIStroke gradient) always. Sheen strip only when
-- sheen=true, because UIListLayout would arrange an extra child frame.
local function glass(frame, sheen)
	local rim = frame:FindFirstChildOfClass("UIStroke") or stroke(frame, 0.55)
	rim.Transparency = 0.55
	make("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 255, 255)),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.5, 0.85),
			NumberSequenceKeypoint.new(1, 0.55),
		}),
		Rotation = 45,
	}, rim)
	if sheen then
		local r = frame:FindFirstChildOfClass("UICorner")
		local sh = make("Frame", {
			Name = "Sheen",
			BackgroundColor3 = Color3.fromRGB(255, 255, 255),
			BackgroundTransparency = 0.94,
			Size = UDim2.new(1, 0, 0, 56),
			ZIndex = frame.ZIndex,
			Active = false,
		}, frame)
		make("UICorner", { CornerRadius = r and r.CornerRadius or UDim.new(0, 12) }, sh)
		make("UIGradient", {
			Transparency = NumberSequence.new(0, 1),
			Rotation = 90,
		}, sh)
	end
end

----------------------------------------------------------------------
-- root
----------------------------------------------------------------------
local gui = make("ScreenGui", {
	Name = Config.PanelName or "APK",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 100,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, lp:WaitForChild("PlayerGui"))

local window = make("Frame", {
	Name = "Window",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(900, 580),
	BackgroundColor3 = BG,
	Visible = false,
}, gui)
corner(window, 24)
stroke(window, 0.88)
surface(window, 0.08)
addBlur(window, Config.WindowBlur)
glass(window, true)
make("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new(Color3.fromRGB(34, 34, 36), Color3.fromRGB(12, 12, 13)),
}, window)
local scale = make("UIScale", { Scale = 1 }, window)

-- drag by the top bar (created first so buttons render above it)
local dragBar = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 68) }, window)
local dragging, dragStart, startPos = false, Vector3.zero, window.Position
dragBar.InputBegan:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = i.Position
		startPos = window.Position
		i.Changed:Connect(function()
			if i.UserInputState == Enum.UserInputState.End then
				dragging = false
			end
		end)
	end
end)
UIS.InputChanged:Connect(function(i)
	if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
		local d = i.Position - dragStart
		window.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end
end)

local toastLabel -- forward

local function toast(msg)
	if not toastLabel then
		return
	end
	toastLabel.Text = msg
	toastLabel.TextTransparency = 0
	task.delay(3, function()
		if toastLabel.Text == msg then
			tw(toastLabel, { TextTransparency = 1 }, 0.4)
		end
	end)
end

local openToken = 0
local function setOpen(open)
	openToken += 1
	local mine = openToken
	if open then
		window.Visible = true
		scale.Scale = 0.95
		tw(scale, { Scale = 1 }, 0.2)
	else
		tw(scale, { Scale = 0.95 }, 0.15)
		task.delay(settings.reduceMotion and 0 or 0.15, function()
			if mine == openToken then
				window.Visible = false
			end
		end)
	end
end

-- traffic lights
local lights = make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(22, 20), Size = UDim2.fromOffset(80, 16) }, window)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8) }, lights)
local expanded = false
for i, col in { RED, YEL, GRN } do
	local b = make("TextButton", { Size = UDim2.fromOffset(16, 16), BackgroundColor3 = col, Text = "", AutoButtonColor = false, LayoutOrder = i }, lights)
	corner(b, 8)
	b.MouseButton1Click:Connect(function()
		if i == 1 or i == 2 then
			setOpen(false)
		else
			expanded = not expanded
			tw(window, { Size = expanded and UDim2.fromOffset(1040, 680) or UDim2.fromOffset(900, 580) }, 0.2)
		end
	end)
end

-- content + footer
local content = make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(296, 84), Size = UDim2.new(1, -320, 1, -164) }, window)
local footer = make("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, 296, 1, -62), Size = UDim2.new(1, -320, 0, 44) }, window)

local reasonBox = make("TextBox", {
	Size = UDim2.new(0, 300, 1, 0),
	BackgroundColor3 = CARD,
	BackgroundTransparency = 0.2,
	PlaceholderText = "Reason for kick / ban",
	PlaceholderColor3 = SUB,
	Text = "",
	TextColor3 = TXT,
	TextSize = 15,
	Font = Enum.Font.GothamMedium,
	ClearTextOnFocus = false,
	TextXAlignment = Enum.TextXAlignment.Left,
}, footer)
corner(reasonBox, 14)
make("UIPadding", { PaddingLeft = UDim.new(0, 14) }, reasonBox)

toastLabel = label(footer, "", 14, SUB)
toastLabel.AnchorPoint = Vector2.new(1, 0)
toastLabel.Position = UDim2.fromScale(1, 0)
toastLabel.Size = UDim2.new(1, -316, 1, 0)
toastLabel.TextXAlignment = Enum.TextXAlignment.Right

----------------------------------------------------------------------
-- sidebar: big page title, player search, sub-navigation, brand
----------------------------------------------------------------------
local titleLabel = label(window, "Home", 36, TXT, true)
titleLabel.Position = UDim2.fromOffset(28, 76)
titleLabel.Size = UDim2.fromOffset(232, 44)

local searchBox = make("TextBox", {
	Position = UDim2.fromOffset(28, 134),
	Size = UDim2.fromOffset(232, 44),
	BackgroundColor3 = CARD,
	PlaceholderText = "Search players...",
	PlaceholderColor3 = SUB,
	Text = "",
	TextColor3 = TXT,
	TextSize = 16,
	Font = Enum.Font.GothamMedium,
	ClearTextOnFocus = false,
	TextXAlignment = Enum.TextXAlignment.Left,
}, window)
corner(searchBox, 22)
surface(searchBox, 0.35)
stroke(searchBox, 0.92)
make("UIPadding", { PaddingLeft = UDim.new(0, 18) }, searchBox)

local sideList = make("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(28, 198), Size = UDim2.fromOffset(232, 260) }, window)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, sideList)

local brand = label(window, Config.PanelName or "APK", 22, TXT, true)
brand.AnchorPoint = Vector2.new(0, 1)
brand.Position = UDim2.new(0, 28, 1, -34)
brand.Size = UDim2.fromOffset(232, 26)
local brandSub = label(window, "admin panel", 13, SUB)
brandSub.AnchorPoint = Vector2.new(0, 1)
brandSub.Position = UDim2.new(0, 28, 1, -14)
brandSub.Size = UDim2.fromOffset(232, 18)

local function act(action, userId, reason)
	local ok, msg = rf:InvokeServer(action, userId, reason or reasonBox.Text)
	toast((ok and "ok: " or "fail: ") .. tostring(msg))
	return ok
end

----------------------------------------------------------------------
-- pages
----------------------------------------------------------------------
local pages = {} -- name -> { frame, subs = { { name, frame } } }
local selectPage -- forward (do not name it "select": that is a Luau global)
local function page(name)
	local f = make("Frame", { Name = name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, content)
	pages[name] = { frame = f, subs = {} }
	return f
end
local function sub(pageName, subName)
	local f = make("Frame", { Name = subName, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, pages[pageName].frame)
	table.insert(pages[pageName].subs, { name = subName, frame = f })
	return f
end

-- HOME
page("Home")
local homeA = sub("Home", "Overview")
local homeB = sub("Home", "Performance")
local function statCard(parent, x, title, y)
	local c = make("Frame", { BackgroundColor3 = CARD, Position = UDim2.new(x, x == 0 and 0 or 6, 0, y or 0), Size = UDim2.new(1 / 3, -8, 0, 110) }, parent)
	corner(c, 18)
	surface(c, 0.35)
	local t = label(c, title, 14, SUB)
	t.Position = UDim2.fromOffset(16, 14)
	t.Size = UDim2.new(1, -32, 0, 18)
	local v = label(c, "-", 30, TXT, true)
	v.Position = UDim2.fromOffset(16, 44)
	v.Size = UDim2.new(1, -32, 0, 44)
	return v
end
local vPlayers = statCard(homeA, 0, "Players online")
local vUser = statCard(homeA, 1 / 3, "Your UserId")
local vJob = statCard(homeA, 2 / 3, "Server id")
vUser.Text = tostring(lp.UserId)
vJob.Text = game.JobId == "" and "studio" or game.JobId:sub(1, 8)
vJob.TextSize = 22
vUser.TextSize = 22

local vUp = statCard(homeB, 0, "Uptime")
local vPing = statCard(homeB, 1 / 3, "Ping")
local vFps = statCard(homeB, 2 / 3, "FPS")
task.spawn(function()
	local frames, last = 0, os.clock()
	RunService.RenderStepped:Connect(function()
		frames += 1
	end)
	while true do
		task.wait(1)
		local now = os.clock()
		vFps.Text = tostring(math.floor(frames / (now - last) + 0.5))
		frames, last = 0, now
		local t = math.floor(workspace.DistributedGameTime)
		vUp.Text = string.format("%d:%02d:%02d", t // 3600, (t % 3600) // 60, t % 60)
		vPing.Text = tostring(math.floor(lp:GetNetworkPing() * 2000 + 0.5)) .. " ms"
	end
end)

-- PLAYERS
page("Players")
local playersSub = sub("Players", "All players")

local scroll = make("ScrollingFrame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.fromScale(1, 1),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 3,
	BorderSizePixel = 0,
}, playersSub)
make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.Name }, scroll)

-- context menu (reference: View Avatar / Inspect / Kick / Ban / Track / ...)
local catcher = make("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", Visible = false, ZIndex = 50 }, gui)
local menu = make("Frame", { BackgroundColor3 = Color3.fromRGB(28, 28, 28), Size = UDim2.fromOffset(240, 0), Visible = false, ZIndex = 51 }, gui)
corner(menu, 22)
stroke(menu, 0.8)
surface(menu, 0.3)
addBlur(menu, Config.MenuBlur)
glass(menu, false)
make("UIGradient", {
	Rotation = 135,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 0.12),
	}),
}, menu)
make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, menu)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, menu)
menu.AutomaticSize = Enum.AutomaticSize.Y

local function closeMenu()
	menu.Visible = false
	catcher.Visible = false
end
catcher.MouseButton1Click:Connect(closeMenu)

local profile -- forward
local tracking: Player? = nil

local function trackPlayer(t: Player)
	local cam = workspace.CurrentCamera
	if tracking == t then
		tracking = nil
		cam.CameraSubject = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
		toast("untracked " .. t.Name)
		return
	end
	local h = t.Character and t.Character:FindFirstChildOfClass("Humanoid")
	if h then
		tracking = t
		cam.CameraSubject = h
		toast("tracking " .. t.Name)
	else
		toast("fail: no character")
	end
end

lp.CharacterAdded:Connect(function()
	tracking = nil
end)

local menuItems = {
	{ "View Avatar", function(t) profile.show(t) end },
	{ "Inspect Avatar Items", function(t) pcall(function() GuiService:InspectPlayerFromUserId(t.UserId) end) end },
	"---",
	{ "Kick", function(t) act("Kick", t.UserId) end, true },
	{ "Ban", function(t) act("Ban", t.UserId) end, true },
	{ "Mute / Unmute", function(t) act("Mute", t.UserId) end },
	{ "Freeze / Unfreeze", function(t) act("Freeze", t.UserId) end },
	"---",
	{ "Heal", function(t) act("Heal", t.UserId) end },
	{ "Kill", function(t) act("Kill", t.UserId) end, true },
	{ "Track", trackPlayer },
	{ "Teleport To", function(t) act("Goto", t.UserId) end },
}
local menuTarget: Player? = nil
for i, item in menuItems do
	if item == "---" then
		local d = make("Frame", { BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 0.9, Size = UDim2.new(1, 0, 0, 1), LayoutOrder = i, ZIndex = 52 }, menu)
	else
		local danger = item[3] == true
		local restT = danger and 0.94 or 1
		local hoverT = danger and 0.82 or 0.9
		local b = make("TextButton", { BackgroundColor3 = danger and DANGER or TXT, BackgroundTransparency = restT, Size = UDim2.new(1, 0, 0, 42), Text = "", AutoButtonColor = false, LayoutOrder = i, ZIndex = 52 }, menu)

		corner(b, 12)
		local l = label(b, item[1], 16, item[3] and DANGER or TXT)
		l.Position = UDim2.fromOffset(14, 0)
		l.Size = UDim2.new(1, -28, 1, 0)
		l.ZIndex = 53
		b.MouseEnter:Connect(function() tw(b, { BackgroundTransparency = hoverT }, 0.1) end)
		b.MouseLeave:Connect(function() tw(b, { BackgroundTransparency = restT }, 0.1) end)
		b.MouseButton1Click:Connect(function()
			local t = menuTarget
			closeMenu()
			if t and t.Parent then
				item[2](t)
			end
		end)
	end
end

local function openMenu(t: Player, at: Vector2)
	menuTarget = t
	local vp = gui.AbsoluteSize
	menu.Position = UDim2.fromOffset(math.clamp(at.X, 8, vp.X - 250), math.clamp(at.Y, 8, math.max(8, vp.Y - (#menuItems * 40 + 24))))
	catcher.Visible = true
	menu.Visible = true
end

-- profile card (real avatar bust from Roblox, like the reference)
do
	local card = make("Frame", { BackgroundColor3 = BG, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(340, 480), Visible = false, ZIndex = 60, ClipsDescendants = true }, gui)
	corner(card, 24)
	stroke(card, 0.88)
	surface(card, 0.1)
	addBlur(card, Config.WindowBlur)
	glass(card, true)

	local img = make("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 330), ScaleType = Enum.ScaleType.Crop, ZIndex = 61 }, card)
	local fade = make("Frame", { BackgroundColor3 = BG, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 170), Size = UDim2.new(1, 0, 0, 160), ZIndex = 62 }, card)
	make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.05) }),
	}, fade)

	local closeDot = make("TextButton", { Position = UDim2.fromOffset(22, 20), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = RED, Text = "", AutoButtonColor = false, ZIndex = 65 }, card)
	corner(closeDot, 8)
	closeDot.MouseButton1Click:Connect(function() card.Visible = false end)
	for i, col in { YEL, GRN } do
		local d = make("Frame", { Position = UDim2.fromOffset(22 + i * 24, 20), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = col, ZIndex = 65 }, card)
		corner(d, 8)
	end
	local title = label(card, "Profile", 17, TXT, true)
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.new(0.5, 0, 0, 18)
	title.Size = UDim2.fromOffset(120, 20)
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.ZIndex = 65

	local head = make("ImageLabel", { Position = UDim2.fromOffset(24, 296), Size = UDim2.fromOffset(52, 52), BackgroundColor3 = CARD, ZIndex = 63 }, card)
	corner(head, 26)
	local nm = label(card, "", 22, TXT, true)
	nm.Position = UDim2.fromOffset(88, 298)
	nm.Size = UDim2.new(1, -112, 0, 26)
	nm.ZIndex = 63
	local un = label(card, "", 15, SUB)
	un.Position = UDim2.fromOffset(88, 324)
	un.Size = UDim2.new(1, -112, 0, 20)
	un.ZIndex = 63

	local more = label(card, "More Info", 16, SUB, true)
	more.Position = UDim2.fromOffset(24, 364)
	more.Size = UDim2.new(1, -48, 0, 20)
	more.ZIndex = 63
	local function infoRow(y, key)
		local k = label(card, key, 15, SUB)
		k.Position = UDim2.fromOffset(24, y)
		k.Size = UDim2.fromOffset(150, 22)
		k.ZIndex = 63
		local v = label(card, "", 15, TXT)
		v.AnchorPoint = Vector2.new(1, 0)
		v.Position = UDim2.new(1, -24, 0, y)
		v.Size = UDim2.fromOffset(150, 22)
		v.TextXAlignment = Enum.TextXAlignment.Right
		v.ZIndex = 63
		return v
	end
	local vAge = infoRow(392, "Account age")
	local vId = infoRow(418, "User ID")
	local vPrem = infoRow(444, "Premium")

	local token = 0
	profile = {
		show = function(t: Player)
			token += 1
			local mine = token
			nm.Text = t.DisplayName
			un.Text = "@" .. t.Name
			vAge.Text = tostring(t.AccountAge) .. " days"
			vId.Text = tostring(t.UserId)
			vPrem.Text = t.MembershipType == Enum.MembershipType.Premium and "Yes" or "No"
			img.Image = ""
			head.Image = ""
			card.Visible = true
			task.spawn(function()
				local ok, res = pcall(Players.GetUserThumbnailAsync, Players, t.UserId, Enum.ThumbnailType.AvatarBust, Enum.ThumbnailSize.Size420x420)
				if ok and mine == token then
					img.Image = res
				end
			end)
			task.spawn(function()
				local ok, res = pcall(Players.GetUserThumbnailAsync, Players, t.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
				if ok and mine == token then
					head.Image = res
				end
			end)
		end,
	}
end

local rows: { [Player]: Frame } = {}
local function refreshCounts()
	vPlayers.Text = tostring(#Players:GetPlayers())
end

local function addRow(plr: Player)
	if rows[plr] then
		return
	end
	local f = make("TextButton", { Name = plr.Name, Size = UDim2.new(1, -8, 0, 60), BackgroundColor3 = CARD, Text = "", AutoButtonColor = false }, scroll)
	corner(f, 16)
	surface(f, 0.4)
	local av = make("ImageLabel", { Position = UDim2.fromOffset(12, 10), Size = UDim2.fromOffset(40, 40), BackgroundColor3 = BG }, f)
	corner(av, 20)
	task.spawn(function()
		local ok, res = pcall(Players.GetUserThumbnailAsync, Players, plr.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
		if ok then
			av.Image = res
		end
	end)
	local n = label(f, plr.DisplayName, 16, TXT, true)
	n.Position = UDim2.fromOffset(64, 10)
	n.Size = UDim2.new(1, -120, 0, 22)
	local u = label(f, "@" .. plr.Name, 13, SUB)
	u.Position = UDim2.fromOffset(64, 31)
	u.Size = UDim2.new(1, -120, 0, 18)
	local dots = label(f, "...", 22, SUB, true)
	dots.AnchorPoint = Vector2.new(1, 0.5)
	dots.Position = UDim2.new(1, -16, 0.5, -6)
	dots.Size = UDim2.fromOffset(30, 30)
	dots.TextXAlignment = Enum.TextXAlignment.Right
	f.MouseButton1Click:Connect(function()
		openMenu(plr, UIS:GetMouseLocation())
	end)
	f.MouseEnter:Connect(function() tw(f, { BackgroundTransparency = 0.25 }, 0.1) end)
	f.MouseLeave:Connect(function() tw(f, { BackgroundTransparency = 0.4 }, 0.1) end)
	rows[plr] = f
	refreshCounts()
end

local function filterRows()
	local q = string.lower(searchBox.Text)
	for plr, f in rows do
		f.Visible = q == "" or string.find(string.lower(plr.Name), q, 1, true) ~= nil
			or string.find(string.lower(plr.DisplayName), q, 1, true) ~= nil
	end
end
searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	if searchBox.Text ~= "" and pages.Players and not pages.Players.frame.Visible then
		selectPage("Players")
	end
	filterRows()
end)

for _, p in Players:GetPlayers() do
	addRow(p)
end
Players.PlayerAdded:Connect(addRow)
Players.PlayerRemoving:Connect(function(p)
	if rows[p] then
		rows[p]:Destroy()
		rows[p] = nil
	end
	task.defer(refreshCounts)
end)
refreshCounts()

-- MODERATION
page("Moderation")
local mod = sub("Moderation", "Bans")
local modServer = sub("Moderation", "Server")
local idBox = make("TextBox", {
	Size = UDim2.new(1, 0, 0, 48),
	BackgroundColor3 = CARD,
	PlaceholderText = "UserId (number)",
	PlaceholderColor3 = SUB,
	Text = "",
	TextColor3 = TXT,
	TextSize = 16,
	Font = Enum.Font.GothamMedium,
	ClearTextOnFocus = false,
	TextXAlignment = Enum.TextXAlignment.Left,
}, mod)
corner(idBox, 14)
surface(idBox, 0.4)
make("UIPadding", { PaddingLeft = UDim.new(0, 16) }, idBox)

local function bigButton(text, x, color, cb)
	local b = make("TextButton", { Position = UDim2.new(x, x == 0 and 0 or 6, 0, 64), Size = UDim2.new(0.5, -6, 0, 48), BackgroundColor3 = color, BackgroundTransparency = 0.15, Text = text, TextColor3 = TXT, TextSize = 16, Font = Enum.Font.GothamBold, AutoButtonColor = true }, mod)
	corner(b, 14)
	b.MouseButton1Click:Connect(cb)
end
bigButton("Ban UserId", 0, DANGER, function()
	local id = tonumber(idBox.Text)
	if id then act("Ban", id) else toast("fail: invalid id") end
end)
bigButton("Unban UserId", 0.5, CARD, function()
	local id = tonumber(idBox.Text)
	if id then act("Unban", id) else toast("fail: invalid id") end
end)

local sdBtn = make("TextButton", {
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.new(1, 0, 0, 48),
	BackgroundColor3 = DANGER,
	BackgroundTransparency = 0.7,
	Text = "Shut down server",
	TextColor3 = TXT,
	TextSize = 16,
	Font = Enum.Font.GothamBold,
}, modServer)
corner(sdBtn, 14)
local sdNote = label(modServer, "Kicks every player and closes this server. Only the owner can do this.", 14, SUB)
sdNote.Position = UDim2.fromOffset(0, 58)
sdNote.Size = UDim2.new(1, 0, 0, 40)
sdNote.TextWrapped = true
sdNote.TextYAlignment = Enum.TextYAlignment.Top
local armed = false
sdBtn.MouseButton1Click:Connect(function()
	if not armed then
		armed = true
		sdBtn.Text = "Press again to confirm"
		task.delay(4, function()
			armed = false
			sdBtn.Text = "Shut down server"
		end)
		return
	end
	armed = false
	sdBtn.Text = "Shut down server"
	act("Shutdown", 0)
end)

-- ANNOUNCE
page("Announce")
local ann = sub("Announce", "Compose")
local annBox = make("TextBox", {
	Size = UDim2.new(1, 0, 0, 120),
	BackgroundColor3 = CARD,
	PlaceholderText = "Announcement text (max 200 chars)",
	PlaceholderColor3 = SUB,
	Text = "",
	TextColor3 = TXT,
	TextSize = 16,
	Font = Enum.Font.GothamMedium,
	ClearTextOnFocus = false,
	MultiLine = true,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
}, ann)
corner(annBox, 14)
surface(annBox, 0.4)
make("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16), PaddingTop = UDim.new(0, 12) }, annBox)

local durBox = make("TextBox", {
	Position = UDim2.fromOffset(0, 136),
	Size = UDim2.new(0.35, 0, 0, 48),
	BackgroundColor3 = CARD,
	PlaceholderText = "Seconds (3-30)",
	PlaceholderColor3 = SUB,
	Text = "8",
	TextColor3 = TXT,
	TextSize = 16,
	Font = Enum.Font.GothamMedium,
	ClearTextOnFocus = false,
	TextXAlignment = Enum.TextXAlignment.Left,
}, ann)
corner(durBox, 14)
surface(durBox, 0.4)
make("UIPadding", { PaddingLeft = UDim.new(0, 16) }, durBox)

local sendBtn = make("TextButton", {
	Position = UDim2.new(0.35, 8, 0, 136),
	Size = UDim2.new(0.65, -8, 0, 48),
	BackgroundColor3 = Color3.fromRGB(235, 235, 235),
	BackgroundTransparency = 0,
	Text = "Send announcement",
	TextColor3 = Color3.fromRGB(20, 20, 20),
	TextSize = 16,
	Font = Enum.Font.GothamBold,
}, ann)
corner(sendBtn, 14)
sendBtn.MouseButton1Click:Connect(function()
	local secs = tonumber(durBox.Text) or 8
	local ok, msg = rf:InvokeServer("Announce", annBox.Text, secs)
	toast((ok and "ok: " or "fail: ") .. tostring(msg))
	if ok then
		annBox.Text = ""
	end
end)

-- LOGS (owner only; server also refuses GetLogs for anyone else)
page("Logs")
local logp = sub("Logs", "Live")
local logScroll = make("ScrollingFrame", {
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollBarThickness = 3,
	BorderSizePixel = 0,
}, logp)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, logScroll)
local logRows, logCount = {}, 0
local unreadDot
local KIND_COLOR = { action = TXT, fail = YEL, SECURITY = DANGER, kill = DANGER, join = GRN, left = SUB }
local function addLog(e, silent)
	if typeof(e) ~= "table" or typeof(e.T) ~= "number" then
		return
	end
	logCount += 1
	local l = label(logScroll, string.format("%s  [%s]  %s: %s", os.date("%H:%M:%S", e.T), tostring(e.Kind), tostring(e.Actor), tostring(e.Text)), 13, KIND_COLOR[e.Kind] or TXT)
	l.Size = UDim2.new(1, -8, 0, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.TextWrapped = true
	l.LayoutOrder = logCount
	table.insert(logRows, l)
	if not silent and unreadDot and (e.Kind == "SECURITY" or e.Kind == "fail") and not (pages.Logs and pages.Logs.frame.Visible) then
		unreadDot.Visible = true
	end
	if #logRows > 300 then
		table.remove(logRows, 1):Destroy()
	end
	logScroll.CanvasPosition = Vector2.new(0, 1e6)
end
if isOwnerUser then
	task.spawn(function()
		local ev = RS:WaitForChild("AdminLogPush", 10)
		if ev then
			ev.OnClientEvent:Connect(addLog)
		end
		local ok, list = rf:InvokeServer("GetLogs")
		if ok and typeof(list) == "table" then
			for _, e in list do
				addLog(e, true)
			end
		end
	end)
end

-- SETTINGS (same toggles idea as the reference)
page("Settings")
local setp = sub("Settings", "Appearance")
local about = sub("Settings", "About")
local function toggleRow(y, title, desc, key, onChange)
	local t = label(setp, title, 17, TXT, true)
	t.Position = UDim2.fromOffset(0, y)
	t.Size = UDim2.new(1, -90, 0, 22)
	local d = label(setp, desc, 14, SUB)
	d.Position = UDim2.fromOffset(0, y + 24)
	d.Size = UDim2.new(1, -90, 0, 20)
	local track = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, y + 6), Size = UDim2.fromOffset(52, 30), BackgroundColor3 = CARD, Text = "", AutoButtonColor = false }, setp)
	corner(track, 15)
	local knob = make("Frame", { Position = UDim2.fromOffset(3, 3), Size = UDim2.fromOffset(24, 24), BackgroundColor3 = TXT }, track)
	corner(knob, 12)
	track.MouseButton1Click:Connect(function()
		settings[key] = not settings[key]
		local on = settings[key]
		tw(knob, { Position = on and UDim2.fromOffset(25, 3) or UDim2.fromOffset(3, 3) }, 0.15)
		tw(track, { BackgroundColor3 = on and GRN or CARD }, 0.15)
		onChange()
	end)
end
local mt = label(setp, "Motion speed", 17, TXT, true)
mt.Position = UDim2.fromOffset(0, 0)
mt.Size = UDim2.new(1, -150, 0, 22)
local md = label(setp, "Animation speed of elements.", 14, SUB)
md.Position = UDim2.fromOffset(0, 24)
md.Size = UDim2.new(1, -150, 0, 20)
local mb = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 4), Size = UDim2.fromOffset(120, 36), BackgroundColor3 = CARD, Text = "Smooth", TextColor3 = TXT, TextSize = 15, Font = Enum.Font.GothamMedium, AutoButtonColor = false }, setp)
corner(mb, 18)
stroke(mb, 0.9)
mb.MouseButton1Click:Connect(function()
	settings.speed = settings.speed % 3 + 1
	mb.Text = SPEED_NAMES[settings.speed]
end)
toggleRow(70, "Reduce motion", "Tweens snap instead of animating.", "reduceMotion", function() end)
toggleRow(140, "Reduce transparency", "Disables UIBlur and makes surfaces opaque.", "reduceTransparency", applyTransparency)
toggleRow(210, "Bold text", "Heavier weight for all labels.", "bold", applyBold)

local function aboutLine(y, text, size, color, bold)
	local l = label(about, text, size, color, bold)
	l.Position = UDim2.fromOffset(0, y)
	l.Size = UDim2.new(1, 0, 0, size + 8)
	return l
end
aboutLine(0, (Config.PanelName or "APK") .. " admin panel", 24, TXT, true)
aboutLine(44, "Signed in as " .. lp.Name .. (isOwnerUser and " (owner)" or " (admin)"), 15, TXT)
aboutLine(78, "Toggle key: " .. Config.ToggleKey.Name, 15, SUB)
aboutLine(108, "Owner chat command: /admin", 15, SUB)
aboutLine(138, "UIBlur is a Studio beta. Tune strengths in AdminConfig.", 15, SUB)

----------------------------------------------------------------------
-- floating pill nav (icons from Config.Icons, text if no icon id) + account pill
----------------------------------------------------------------------
local pill = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(560, 52), BackgroundColor3 = Color3.fromRGB(24, 24, 24) }, window)
corner(pill, 26)
stroke(pill, 0.85)
surface(pill, 0.18)
addBlur(pill, Config.PillBlur)
glass(pill, false)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4) }, pill)

local navButtons = {}
local sideItems = {}

local function showSub(pname, idx)
	-- reason box only where kick/ban reasons are used: Players page, Moderation > Bans
	reasonBox.Visible = pname == "Players" or (pname == "Moderation" and idx == 1)
	local pg = pages[pname]
	for i, sp in pg.subs do
		sp.frame.Visible = (i == idx)
	end
	for i, b in sideItems do
		tw(b, { BackgroundTransparency = i == idx and 0.15 or 1 }, 0.12)
	end
end

local function rebuildSide(pname)
	for _, b in sideItems do
		b:Destroy()
	end
	table.clear(sideItems)
	for i, sp in pages[pname].subs do
		local b = make("TextButton", { Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = CARD, BackgroundTransparency = 1, Text = "", AutoButtonColor = false, LayoutOrder = i }, sideList)
		corner(b, 14)
		local l = label(b, sp.name, 17, TXT)
		l.Position = UDim2.fromOffset(16, 0)
		l.Size = UDim2.new(1, -32, 1, 0)
		b.MouseButton1Click:Connect(function()
			showSub(pname, i)
		end)
		sideItems[i] = b
	end
end

selectPage = function(name)
	for n, pg in pages do
		pg.frame.Visible = (n == name)
	end
	titleLabel.Text = name
	rebuildSide(name)
	showSub(name, 1)
	for n, b in navButtons do
		tw(b, { BackgroundTransparency = n == name and 0.6 or 1 }, 0.15)
	end
	if name == "Logs" and unreadDot then
		unreadDot.Visible = false
	end
end

local ICONS = Config.Icons or {}
local navNames = { "Home", "Players", "Moderation", "Announce" }
if isOwnerUser then
	table.insert(navNames, "Logs")
end
table.insert(navNames, "Settings")
local totalW = 12
for _, name in navNames do
	local id = ICONS[name]
	local hasIcon = typeof(id) == "string" and id ~= ""
	local w = hasIcon and 64 or 92
	totalW += w + 4
	local b = make("TextButton", { Size = UDim2.fromOffset(w, 40), BackgroundColor3 = Color3.fromRGB(110, 110, 110), BackgroundTransparency = 1, Text = hasIcon and "" or name, TextColor3 = TXT, TextSize = 14, Font = Enum.Font.GothamMedium, AutoButtonColor = false }, pill)
	corner(b, 20)
	if hasIcon then
		make("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(22, 22), Image = id }, b)
	end
	navButtons[name] = b
	b.MouseButton1Click:Connect(function()
		selectPage(name)
	end)
end
pill.Size = UDim2.fromOffset(totalW, 52)

-- account pill (top right): inbox (owner, opens Logs, red dot on new fail/SECURITY) + your avatar
local acct = make("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -24, 0, 10), Size = UDim2.fromOffset(isOwnerUser and 112 or 60, 52), BackgroundColor3 = Color3.fromRGB(24, 24, 24) }, window)
corner(acct, 26)
stroke(acct, 0.85)
surface(acct, 0.18)
addBlur(acct, Config.PillBlur)
glass(acct, true)
local me = make("ImageButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(40, 40), BackgroundColor3 = CARD, AutoButtonColor = false }, acct)
corner(me, 20)
task.spawn(function()
	local ok, res = pcall(Players.GetUserThumbnailAsync, Players, lp.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
	if ok then
		me.Image = res
	end
end)
me.MouseButton1Click:Connect(function()
	profile.show(lp)
end)
if isOwnerUser then
	local inboxId = ICONS.Inbox
	local hasInbox = typeof(inboxId) == "string" and inboxId ~= ""
	local inbox = make("TextButton", { Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(44, 40), BackgroundTransparency = 1, Text = hasInbox and "" or "Log", TextColor3 = TXT, TextSize = 14, Font = Enum.Font.GothamMedium, AutoButtonColor = false }, acct)
	if hasInbox then
		make("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(22, 22), Image = inboxId }, inbox)
	end
	unreadDot = make("Frame", { Position = UDim2.new(1, -12, 0, 4), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = DANGER, Visible = false, ZIndex = 5 }, inbox)
	corner(unreadDot, 5)
	inbox.MouseButton1Click:Connect(function()
		selectPage("Logs")
	end)
end

selectPage("Home")

----------------------------------------------------------------------
-- toggle key
----------------------------------------------------------------------
UIS.InputBegan:Connect(function(input, gpe)
	if input.KeyCode == Enum.KeyCode.Escape and menu.Visible then
		closeMenu()
		return
	end
	if gpe or input.KeyCode ~= Config.ToggleKey then
		return
	end
	setOpen(not window.Visible)
end)

-- /admin in chat (command is registered in AdminPublic, owner-only effect)
lp:GetAttributeChangedSignal("AdminToggle"):Connect(function()
	if isOwnerUser then
		setOpen(not window.Visible)
	end
end)

applyBold()
applyTransparency()
