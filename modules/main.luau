-- ModuleScript. Place in ReplicatedStorage. Name: AdminConfig
local Config = {
	-- Server is the only authority; the client never decides who is admin.
	AdminUserIds = {
		5674181802, -- zurai02
	},
	GroupId = 0,      -- put your group id here, 0 disables the group check
	MinRank = 255,    -- minimum group rank when GroupId > 0

	ToggleKey = Enum.KeyCode.RightShift,

	-- UIBlur strength per surface. Higher = blurrier. Scale unverified, tune by eye.
	WindowBlur = 28,
	MenuBlur = 36,
	PillBlur = 24,
	BannerBlur = 18,

	-- Admin Slayer chat title (granted when a non-admin kills an admin)
	SlayerTitle = "Admin Slayer",
	SlayerTitleColor = "#E5484D",
	SlayerKillsRequired = 1,
	PersistSlayerTitle = true, -- saves kill count in a DataStore
}

return Config
