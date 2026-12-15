-- ModuleScript. Place in ReplicatedStorage. Name: AdminConfig
local Config = {
	-- Fill in. Server is the only authority; client list is never trusted.
	AdminUserIds = {
		-- 123456789,
	},
	GroupId = 0,      -- 0 disables group check
	MinRank = 255,    -- minimum group rank when GroupId > 0

	ToggleKey = Enum.KeyCode.RightShift,

	-- UIBlur strength per surface. Higher = blurrier.
	WindowBlur = 20,
	MenuBlur = 24,
	PillBlur = 16,
}

return Config
