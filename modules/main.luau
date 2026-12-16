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

	-- UIBlur strength per surface. Higher = blurrier. Scale unverified, tune by eye.
	WindowBlur = 28,
	MenuBlur = 36,
	PillBlur = 24,
	BannerBlur = 18,

	-- Chat title: shown on every player in a server while the owner or an admin
	-- is in that same server. Title text is a guess ("heavens"), change if needed.
	Title = "Heavens",
	TitleColor = "#F5C84C",

	PersistLogs = true, -- saves the audit log to a DataStore (log_YYYYMMDD)
}

return Config
