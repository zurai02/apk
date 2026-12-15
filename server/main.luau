-- Script. Place in ServerScriptService. Name: AdminServer
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("AdminConfig"))

local TextService = game:GetService("TextService")
local ServerStorage = game:GetService("ServerStorage")
local DataStoreService = game:GetService("DataStoreService")

local rf = Instance.new("RemoteFunction")
rf.Name = "AdminRF"
rf.Parent = RS

local announceEvent = Instance.new("RemoteEvent")
announceEvent.Name = "AdminAnnounce"
announceEvent.Parent = RS
local lastAnnounce = 0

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

-- rate limit: max 10 calls per 5 s per player
local callLog: { [Player]: { number } } = {}
local function rateLimited(plr: Player): boolean
	local now = os.clock()
	local log = callLog[plr]
	if not log then
		log = {}
		callLog[plr] = log
	end
	for i = #log, 1, -1 do
		if now - log[i] > 5 then
			table.remove(log, i)
		end
	end
	if #log >= 10 then
		return true
	end
	table.insert(log, now)
	return false
end

Players.PlayerRemoving:Connect(function(plr)
	adminCache[plr.UserId] = nil
	callLog[plr] = nil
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
	if rateLimited(plr) then
		return false, "slow down"
	end
	local reason = cleanReason(b)
	print(string.format("[Admin] %s (%d): %s target=%s reason=%s", plr.Name, plr.UserId, action, tostring(a), reason))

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

	elseif action == "Announce" then
		if typeof(a) ~= "string" then
			return false, "invalid text"
		end
		if os.clock() - lastAnnounce < 3 then
			return false, "wait 3s between announcements"
		end
		local text = string.sub((string.gsub(a, "[\r\n]+", " ")), 1, 200)
		text = string.match(text, "^%s*(.-)%s*$")
		if #text == 0 then
			return false, "empty text"
		end
		local secs = typeof(b) == "number" and math.clamp(b, 3, 30) or 8
		local ok, filtered = pcall(function()
			local result = TextService:FilterStringAsync(text, plr.UserId)
			return result:GetNonChatStringForBroadcastAsync()
		end)
		if not ok or typeof(filtered) ~= "string" then
			return false, "filter failed"
		end
		lastAnnounce = os.clock()
		announceEvent:FireAllClients({ Text = filtered, From = plr.DisplayName, Duration = secs })
		return true, "announced"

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

----------------------------------------------------------------------
-- Admin Slayer: a non-admin who kills an admin gets a chat title.
-- Kill sources:
--  1. Classic "creator" ObjectValue tag on the victim Humanoid (Value = killer Player).
--  2. Your own damage code: ServerStorage.AdminKillReport:Fire(killerPlayer, victimPlayer)
-- Use only one source per kill, or kills count twice.
----------------------------------------------------------------------
local killReport = Instance.new("BindableEvent")
killReport.Name = "AdminKillReport"
killReport.Parent = ServerStorage

local storeOk, store = pcall(function()
	return DataStoreService:GetDataStore("AdminSlayerKills")
end)
if not storeOk or not Config.PersistSlayerTitle then
	store = nil
end

local function awardKill(killer, victim)
	if typeof(killer) ~= "Instance" or typeof(victim) ~= "Instance" then
		return
	end
	if not (killer:IsA("Player") and victim:IsA("Player")) or killer == victim then
		return
	end
	if not isAdmin(victim) or isAdmin(killer) then
		return
	end
	local n = (killer:GetAttribute("AdminKills") or 0) + 1
	killer:SetAttribute("AdminKills", n)
	if store then
		task.spawn(function()
			pcall(function()
				store:SetAsync(tostring(killer.UserId), n)
			end)
		end)
	end
end
killReport.Event:Connect(awardKill)

local function hookCharacter(plr: Player, char: Model)
	local hum = char:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	hum.Died:Connect(function()
		local tag = hum:FindFirstChild("creator")
		if tag and tag:IsA("ObjectValue") then
			awardKill(tag.Value, plr)
		end
	end)
end

local function onPlayer(plr: Player)
	if store then
		task.spawn(function()
			local ok, saved = pcall(function()
				return store:GetAsync(tostring(plr.UserId))
			end)
			if ok and typeof(saved) == "number" and plr.Parent then
				plr:SetAttribute("AdminKills", (plr:GetAttribute("AdminKills") or 0) + saved)
			end
		end)
	end
	plr.CharacterAdded:Connect(function(char)
		hookCharacter(plr, char)
	end)
	if plr.Character then
		hookCharacter(plr, plr.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do
	onPlayer(p)
end
