-- Script. Place in ServerScriptService. Name: AdminServer
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("AdminConfig"))

local TextService = game:GetService("TextService")
local DataStoreService = game:GetService("DataStoreService")

local rf = Instance.new("RemoteFunction")
rf.Name = "AdminRF"
rf.Parent = RS

local announceEvent = Instance.new("RemoteEvent")
announceEvent.Name = "AdminAnnounce"
announceEvent.Parent = RS
local lastAnnounce = 0
local TextChatService = game:GetService("TextChatService")
local muted: { [number]: boolean } = {}
local frozen: { [number]: boolean } = {}

----------------------------------------------------------------------
-- audit log: console + last 300 in memory + live push to owner + DataStore
----------------------------------------------------------------------
local MAX_LOG = 300
local logs = {}
local pending = {}
local logPush = Instance.new("RemoteEvent")
logPush.Name = "AdminLogPush"
logPush.Parent = RS

local logStore = nil
if Config.PersistLogs then
	local okStore, st = pcall(function()
		return DataStoreService:GetDataStore("AdminLogs")
	end)
	if okStore then
		logStore = st
	end
end

-- Optional Discord relay. Secrets live in ServerScriptService.AdminWebhook (never replicated).
local okHook, Hook = pcall(function()
	return require(script.Parent:FindFirstChild("AdminWebhook"))
end)
if not okHook then
	Hook = nil
end
local hookPending = {}

local function log(kind: string, actor: Player?, text)
	local entry = {
		T = os.time(),
		Kind = kind,
		Actor = actor and actor.Name or "server",
		ActorId = actor and actor.UserId or 0,
		Text = string.sub(tostring(text), 1, 300),
	}
	table.insert(logs, entry)
	if #logs > MAX_LOG then
		table.remove(logs, 1)
	end
	table.insert(pending, entry)
	if Hook and Hook.Enabled() then
		table.insert(hookPending, entry)
		if #hookPending > 200 then
			table.remove(hookPending, 1)
		end
	end
	print(string.format("[Admin][%s] %s: %s", kind, entry.Actor, entry.Text))
	for _, p in Players:GetPlayers() do
		if p.UserId == Config.OwnerUserId then
			logPush:FireClient(p, entry)
		end
	end
end

local function flushLogs()
	if not logStore or #pending == 0 then
		return
	end
	local batch = pending
	pending = {}
	local key = "log_" .. os.date("!%Y%m%d")
	local ok, err = pcall(function()
		logStore:UpdateAsync(key, function(old)
			old = old or {}
			for _, e in batch do
				table.insert(old, e)
			end
			while #old > 1000 do
				table.remove(old, 1)
			end
			return old
		end)
	end)
	if not ok then
		warn("[Admin] log flush failed: " .. tostring(err))
		for _, e in batch do
			table.insert(pending, e)
		end
		while #pending > 500 do
			table.remove(pending, 1)
		end
	end
end

local function sendHook()
	if not Hook or not Hook.Enabled() or #hookPending == 0 then
		return
	end
	local batch = hookPending
	hookPending = {}
	Hook.Send(batch)
end

log("server", nil, "server started")

task.spawn(function()
	local n = 0
	while true do
		task.wait(10)
		n += 1
		sendHook()
		if n % 6 == 0 then
			flushLogs()
		end
	end
end)
game:BindToClose(function()
	log("server", nil, "server closing")
	flushLogs()
	sendHook()
end)

task.spawn(function()
	local channels = TextChatService:WaitForChild("TextChannels", 15)
	local general = channels and channels:WaitForChild("RBXGeneral", 15)
	if general then
		general.ShouldDeliverCallback = function(message, _target)
			local src = message.TextSource
			return not (src and muted[src.UserId])
		end
	end
end)

local adminCache: { [number]: boolean } = {}

local function isAdmin(plr: Player): boolean
	local cached = adminCache[plr.UserId]
	if cached ~= nil then
		return cached
	end
	local result = plr.UserId == Config.OwnerUserId or table.find(Config.AdminUserIds, plr.UserId) ~= nil
	if not result and Config.GroupId > 0 then
		local ok, rank = pcall(function()
			return plr:GetRankInGroup(Config.GroupId)
		end)
		result = ok and rank >= Config.MinRank
	end
	adminCache[plr.UserId] = result
	return result
end

local function isOwner(plr: Player): boolean
	return plr.UserId == Config.OwnerUserId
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
	if not t or t == caller then
		return nil
	end
	-- nobody can target the owner; only the owner can target other admins
	if isOwner(t) or (isAdmin(t) and not isOwner(caller)) then
		return nil
	end
	return t
end

rf.OnServerInvoke = function(plr: Player, action, a, b)
	if action == "IsOwner" then
		return isOwner(plr)
	end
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
		if a == Config.OwnerUserId then
			return false, "target is owner"
		end
		if not isOwner(plr) and ((online and isAdmin(online)) or table.find(Config.AdminUserIds, a)) then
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

	elseif action == "GetLogs" then
		if not isOwner(plr) then
			return false, "owner only"
		end
		return true, logs

	elseif action == "Mute" then
		local t = targetPlayer(plr, a)
		if not t then
			return false, "invalid target"
		end
		muted[t.UserId] = not muted[t.UserId] or nil
		return true, (muted[t.UserId] and "muted " or "unmuted ") .. t.Name

	elseif action == "Freeze" then
		local t = targetPlayer(plr, a)
		if not t then
			return false, "invalid target"
		end
		frozen[t.UserId] = not frozen[t.UserId] or nil
		local hrp = t.Character and t.Character:FindFirstChild("HumanoidRootPart")
		if hrp then
			hrp.Anchored = frozen[t.UserId] == true
		end
		return true, (frozen[t.UserId] and "froze " or "unfroze ") .. t.Name

	elseif action == "Heal" then
		if typeof(a) ~= "number" then
			return false, "invalid target"
		end
		local t = Players:GetPlayerByUserId(a)
		local hum = t and t.Character and t.Character:FindFirstChildOfClass("Humanoid")
		if not (t and hum) then
			return false, "no character"
		end
		hum.Health = hum.MaxHealth
		return true, "healed " .. t.Name

	elseif action == "Kill" then
		local t = targetPlayer(plr, a)
		local hum = t and t.Character and t.Character:FindFirstChildOfClass("Humanoid")
		if not (t and hum) then
			return false, "invalid target"
		end
		hum.Health = 0
		return true, "killed " .. t.Name

	elseif action == "Shutdown" then
		if not isOwner(plr) then
			return false, "owner only"
		end
		for _, p in Players:GetPlayers() do
			p:Kick("Server closed by admin: " .. reason)
		end
		return true, "shutting down"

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
-- title: everyone except the owner gets the chat title while the owner or any
-- admin is present in that same server (AdminTitle attribute, read by AdminPublic)
----------------------------------------------------------------------
local function refreshTitles()
	local present = false
	for _, p in Players:GetPlayers() do
		if isAdmin(p) then
			present = true
			break
		end
	end
	for _, p in Players:GetPlayers() do
		p:SetAttribute("AdminTitle", present and not isOwner(p))
	end
end
Players.PlayerAdded:Connect(function()
	task.spawn(refreshTitles)
end)
Players.PlayerRemoving:Connect(function()
	task.defer(refreshTitles)
end)
task.spawn(refreshTitles)

-- keep frozen players frozen after respawn
local function watchFrozen(plr: Player)
	plr.CharacterAdded:Connect(function(char)
		if frozen[plr.UserId] then
			local hrp = char:WaitForChild("HumanoidRootPart", 10)
			if hrp then
				hrp.Anchored = true
			end
		end
	end)
end
Players.PlayerAdded:Connect(watchFrozen)
for _, p in Players:GetPlayers() do
	watchFrozen(p)
end

----------------------------------------------------------------------
-- wrap the remote so every call is logged (ok / fail / unauthorized)
----------------------------------------------------------------------
local handle = rf.OnServerInvoke
rf.OnServerInvoke = function(plr, action, a, b)
	local ok, msg = handle(plr, action, a, b)
	if action == "IsAdmin" or action == "IsOwner" or action == "GetLogs" then
		return ok, msg
	end
	local detail = string.format("%s target=%s extra=%s -> %s", tostring(action), tostring(a), tostring(b), tostring(msg))
	if ok then
		log("action", plr, detail)
	elseif msg == "denied" then
		log("SECURITY", plr, "unauthorized call: " .. detail)
	else
		log("fail", plr, detail)
	end
	return ok, msg
end

Players.PlayerAdded:Connect(function(p)
	log("join", p, "joined" .. (isAdmin(p) and " (admin)" or ""))
end)
Players.PlayerRemoving:Connect(function(p)
	log("left", p, "left")
end)
for _, p in Players:GetPlayers() do
	log("join", p, "present at server start")
end
