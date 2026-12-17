-- ModuleScript. Place in ReplicatedStorage. Name: AdminConfig
-- Clients can read this module. Never put secrets or webhook URLs here.
local Config = {
	-- Only this user can use /admin in chat.
	OwnerUserId = 5674181802,

	AdminUserIds = {
		5674181802, -- zurai02
	},
	GroupId = 0,      -- put your group id here, 0 disables the group check
	MinRank = 255,    -- minimum group rank when GroupId > 0

	ToggleKey = Enum.KeyCode.RightShift,

	PanelName = "APK",

	-- Optional nav icons. Paste your own uploaded image asset ids, like
	-- Home = "rbxassetid://123456789". Empty means the nav shows text instead.
	Icons = {
		Home = "",
		Players = "",
		Moderation = "",
		Announce = "",
		Logs = "",
		Settings = "",
		Inbox = "",
	},

	-- UIBlur.Strength is an enum: "Light", "Medium" or "Heavy" (DevForum beta thread).
	-- Max 10 active blurs in a game, one per GuiObject. This panel uses about 6.
	WindowBlur = "Heavy",
	MenuBlur = "Heavy",
	PillBlur = "Medium",
	BannerBlur = "Medium",
	BlurTint = Color3.fromRGB(255, 255, 255), -- UIBlur.Color
	BlurTransparency = 0,                     -- UIBlur.Transparency, 0 = fully visible

	-- Chat title: shown on every player in a server while the owner or an admin
	-- is in that same server. Title text is a guess ("heavens"), change if needed.
	Title = "Heavens",
	TitleColor = "#F5C84C",

	PersistLogs = true, -- saves the audit log to a DataStore (log_YYYYMMDD)
}

-- The enum type name is not documented. Search every Enum for one whose name
-- contains "Blur" and holds the item, so a rename does not break the panel.
local cache = {}
function Config.ResolveBlurStrength(name)
	if cache[name] ~= nil then
		return cache[name] or nil
	end
	local found = false
	pcall(function()
		for _, e in Enum:GetEnums() do
			if string.find(tostring(e), "Blur") then
				for _, item in e:GetEnumItems() do
					if item.Name == name then
						found = item
					end
				end
			end
		end
	end)
	cache[name] = found
	return found or nil
end

-- Returns the UIBlur or nil. Never throws.
function Config.ApplyBlur(parent, strengthName)
	local ok, u = pcall(function()
		local b = Instance.new("UIBlur")
		local item = Config.ResolveBlurStrength(strengthName)
		if item then
			b.Strength = item
		end
		b.Color = Config.BlurTint
		b.Transparency = Config.BlurTransparency
		b.Parent = parent
		return b
	end)
	return ok and u or nil
end

return Config
