-- Script. Place in ServerScriptService. Name: AdminServer
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("AdminConfig"))

local rf = Instance.new("RemoteFunction")
rf.Name = "AdminRF"
rf.Parent = RS

local adminCache: { [number]: boolean } = {}

local function isAdmin(plr: Player): boolean
	local cached = adminCache[plr.UserId]
	if cached ~= nil then
		return cached
	end
	local result = table.find(Config.AdminUserIds, plr.UserId) ~= nil
	if not result and Config.GroupId > 0 then
		local ok, rank = pcall(function()
			return plr:GetRankInGroup(Config.GroupId)
		end)
		result = ok and rank >= Config.MinRank
	end
	adminCache[plr.UserId] = result
	return result
end

Players.PlayerRemoving:Connect(function(plr)
	adminCache[plr.UserId] = nil
end)

local function cleanReason(r): string
	if typeof(r) ~= "string" or #r == 0 then
		return "No reason"
	end
	return r:sub(1, 200)
end

local function targetPlayer(caller: Player, userId): Player?
	if typeof(userId) ~= "number" then
		return nil
	end
	local t = Players:GetPlayerByUserId(userId)
	if not t or t == caller or isAdmin(t) then
		return nil
	end
	return t
end

rf.OnServerInvoke = function(plr: Player, action, a, b)
	if action == "IsAdmin" then
		return isAdmin(plr)
	end
	if typeof(action) ~= "string" or not isAdmin(plr) then
		return false, "denied"
	end
	local reason = cleanReason(b)

	if action == "Kick" then
		local t = targetPlayer(plr, a)
		if not t then
			return false, "invalid target"
		end
		t:Kick(reason)
		return true, "kicked " .. t.Name

	elseif action == "Ban" then
		if typeof(a) ~= "number" or a == plr.UserId then
			return false, "invalid target"
		end
		local online = Players:GetPlayerByUserId(a)
		if online and isAdmin(online) then
			return false, "target is admin"
		end
		local ok, err = pcall(function()
			Players:BanAsync({
				UserIds = { a },
				ApplyToUniverse = true,
				Duration = -1,
				DisplayReason = reason,
				PrivateReason = plr.Name .. ": " .. reason,
				ExcludeAltAccounts = false,
			})
		end)
		return ok, ok and ("banned " .. a) or tostring(err)

	elseif action == "Unban" then
		if typeof(a) ~= "number" then
			return false, "invalid id"
		end
		local ok, err = pcall(function()
			Players:UnbanAsync({ UserIds = { a }, ApplyToUniverse = true })
		end)
		return ok, ok and ("unbanned " .. a) or tostring(err)

	elseif action == "Goto" then
		if typeof(a) ~= "number" then
			return false, "invalid target"
		end
		local t = Players:GetPlayerByUserId(a)
		local mine = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		local theirs = t and t.Character and t.Character:FindFirstChild("HumanoidRootPart")
		if not (mine and theirs) then
			return false, "no character"
		end
		mine.CFrame = theirs.CFrame * CFrame.new(0, 0, 4)
		return true, "teleported"
	end

	return false, "unknown action"
end
