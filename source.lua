local Players = cloneref(game:GetService("Players"))
local RunService = cloneref(game:GetService("RunService"))
local UIS = cloneref(game:GetService("UserInputService"))
local TweenService = cloneref(game:GetService("TweenService"))
local HttpService = cloneref(game:GetService("HttpService"))
local ReplicatedStorage = cloneref(game:GetService("ReplicatedStorage"))
local Lighting = cloneref(game:GetService("Lighting"))
local LP = Players.LocalPlayer

local CFG_PATH = "xdayoungx.json"

local C = {
	menuKey = "RightShift",
	unloadKey = "End",
	debug = false,
	esp = true,
	espTeam = false,
	espDummies = true,
	skeleton = false,
	nameTag = true,
	healthText = true,
	distance = false,
	headDot = false,
	healthOnly = false,
	scale = 1.8,
	thickness = 1.5,
	hpBar = false,
	chams = true,
	chamsOutline = fasle,
	chamsFill = 0.35,
	chamsWalls = true,
	silent = false,
	autofire = false,
	wallbang = false,
	teamCheck = false,
	range = 400,
	minGap = 1.05,
	lead = 0.06,
	inputFire = false,
	tapFire = false,
	tapPause = 0.32,
}

local state = { loaded = true, fps = 0, lastWeaponId = "Classic", lastSeq = 0, lastShotAt = 0 }

local function safeCall(fn, ...)
	local ok, res = pcall(fn, ...)
	if ok then return res end
	return nil
end

local function saveConfig()
	if not writefile then return end
	safeCall(writefile, CFG_PATH, HttpService:JSONEncode(C))
end

local function loadConfig()
	if not (isfile and readfile) then return end
	if not safeCall(isfile, CFG_PATH) then return end
	local raw = safeCall(readfile)
	if type(raw) ~= "string" then return end
	local ok, data = pcall(function() return HttpService:JSONDecode(raw) end)
	if not ok or type(data) ~= "table" then return end
	for k, v in pairs(data) do
		if C[k] ~= nil and typeof(v) == typeof(C[k]) then C[k] = v end
	end
end
loadConfig()
local camera = workspace.CurrentCamera

local cache = {
	targets = {}, targetCount = 0,
	localChar = nil, localHead = nil,
	rayParams = nil, rayFilter = {},
}

local function refreshLocal()
	local ch = LP.Character
	if ch and ch.Parent and ch:FindFirstChild("HumanoidRootPart") then
		cache.localChar = ch
		cache.localHead = ch:FindFirstChild("Head")
	else
		cache.localChar = nil
		cache.localHead = nil
	end
end

local function buildRayParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	cache.rayParams = params
end
buildRayParams()

local function updateRayFilter()
	local f = cache.rayFilter
	table.clear(f)
	f[#f + 1] = camera
	if cache.localChar then f[#f + 1] = cache.localChar end
	cache.rayParams.FilterDescendantsInstances = f
end

local function headPoint(char)
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp then return nil end
	local crouch = char:GetAttribute("Crouching") == true
	local slim = workspace:GetAttribute("HitboxRig") ~= "Vane"
	local y, ox, oz
	if slim then y, ox, oz = 1.888, 0.0, 0.0
	elseif crouch then y, ox, oz = 2.4165, 0.001, 0.055
	else y, ox, oz = 2.2395, -0.001, -0.262 end
	local _, yaw = hrp.CFrame:ToOrientation()
	local s, c = math.sin(yaw), math.cos(yaw)
	local px = hrp.Position.X + (ox * c + oz * s)
	local pz = hrp.Position.Z + (-ox * s + oz * c)
	return Vector3.new(px, hrp.Position.Y + y, pz)
end

local function isTeammate(pl, char)
	local mine = LP.Team
	if not mine then return false end
	if pl then return pl.Team == mine end
	local side = char:GetAttribute("Side")
	return side ~= nil and side == mine.Name
end
local function collectTargets(out)
	out = out or cache.targets
	table.clear(out)
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl ~= LP then
			local ch = pl.Character
			if ch then
				local hum = ch:FindFirstChildOfClass("Humanoid")
				if hum and hum.Health > 0 and ch:FindFirstChild("HumanoidRootPart") then
					out[#out + 1] = { char = ch, hum = hum, pl = pl, isPlayer = true }
				end
			end
		end
	end
	if C.espDummies then
		local dummies = workspace:FindFirstChild("Dummies")
		if dummies then
			for _, m in ipairs(dummies:GetChildren()) do
				if m:IsA("Model") then
					local hum = m:FindFirstChildOfClass("Humanoid")
					if hum and hum.Health > 0 and m:FindFirstChild("HumanoidRootPart") then
						out[#out + 1] = { char = m, hum = hum, pl = nil, isPlayer = false }
					end
				end
			end
		end
	end
	cache.targetCount = #out
	return out
end

local SHIELD_CAP = { Light = 25, Heavy = 50 }

local function healthInfo(char, hum)
	local hp = math.max(0, math.ceil(hum.Health))
	local shield = char:GetAttribute("Shield")
	shield = (typeof(shield) == "number") and math.max(0, math.ceil(shield)) or 0
	local tier = char:GetAttribute("ShieldTier")
	local cap = (typeof(tier) == "string") and (SHIELD_CAP[tier] or 50) or 0
	return hp, shield, cap
end

local remotes = ReplicatedStorage:WaitForChild("Remotes", 20)
local fireRemote = remotes and remotes:WaitForChild("Fire", 20)

local weaponInfo = {}
do
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local mod = shared and shared:FindFirstChild("Config") and shared.Config:FindFirstChild("WeaponConfig")
	if mod then
		local ok, res = pcall(require, mod)
		if ok and res then
			for _, id in ipairs(res.ids()) do
				local entry = res.get(id)
				if entry then
					weaponInfo[id] = { rate = res.maxFireRate(entry), mag = entry.magazine or 30, reload = entry.reloadTime or 2 }
				end
			end
		end
	end
end

local function weaponStats(id) return id and weaponInfo[id] or nil end

local function fireRateFor(id)
	local w = weaponStats(id)
	if w and type(w.rate) == "number" and w.rate > 0 then return w.rate end
	return 8
end

local function equippedWeaponId()
	local ch = cache.localChar
	local id = ch and ch:GetAttribute("EquippedWeaponId")
	if type(id) == "string" and id ~= "" then
		state.lastWeaponId = id
		return id
	end
	return state.lastWeaponId
end

local Aim = { current = nil, dir = nil, head = nil, stamp = 0, ok = false }
local stats = { seen = 0, rewrote = 0, targets = 0 }
local hookMode = "off"
local hooked = false
local function visible(origin, target, char)
	local params = cache.rayParams
	params.FilterDescendantsInstances = cache.rayFilter
	local hit = workspace:Raycast(origin, target - origin, params)
	return (not hit) or hit.Instance:IsDescendantOf(char)
end

local function acquire()
	if not camera then return nil end
	refreshLocal()
	updateRayFilter()
	local origin = (cache.localHead and cache.localHead.Position) or camera.CFrame.Position
	local look = camera.CFrame.LookVector
	local ping = safeCall(function() return LP:GetNetworkPing() end) or 0
	local leadTime = C.lead + ping
	local all = collectTargets()
	stats.targets = cache.targetCount

	local candidates = {}
	for _, t in ipairs(all) do
		if not (C.teamCheck and isTeammate(t.pl, t.char)) then
			local head = headPoint(t.char)
			if head then
				local hrp = t.char:FindFirstChild("HumanoidRootPart")
				local vel = hrp and hrp.AssemblyLinearVelocity or Vector3.zero
				local predicted = head + vel * leadTime
				local toHead = predicted - origin
				local dist = toHead.Magnitude
				if dist > 0.5 and dist <= C.range then
					local dot = look:Dot(toHead.Unit)
					local distScore = (1 - math.clamp(dist / C.range, 0, 1)) * 2
					candidates[#candidates + 1] = {
						t = t, char = t.char, hum = t.hum,
						head = predicted, realHead = head, dist = dist,
						dot = dot, score = dot + distScore,
					}
				end
			end
		end
	end

	table.sort(candidates, function(a, b) return a.score > b.score end)

	local best = nil
	local limit = math.min(#candidates, 6)
	for i = 1, limit do
		local c = candidates[i]
		local open = C.wallbang or visible(origin, c.head, c.char)
		if open then
			best = c
			best.open = true
			break
		end
	end
	if not best and C.wallbang and #candidates > 0 then
		best = candidates[1]
		best.open = true
	end

	if best then
		Aim.dir = (best.head - origin).Unit
		Aim.head = best.head
		Aim.ok = true
	else
		Aim.dir = nil
		Aim.ok = false
	end
	Aim.current = best
	Aim.stamp = os.clock()
	return best
end
local function rewrite(payload)
	if type(payload) ~= "table" then return end
	if payload.weaponId then
		state.lastWeaponId = payload.weaponId
		state.lastSeq = tonumber(payload.seq) or state.lastSeq
	end
	stats.seen = stats.seen + 1
	if C.silent and Aim.ok and Aim.dir and (os.clock() - Aim.stamp) < 0.2 then
		payload.aimDir = Aim.dir
		stats.rewrote = stats.rewrote + 1
	end
end

local function installHook()
	if hooked or not fireRemote then return end
	local newClosure = newcclosure or function(f) return f end
	local installed = {}

	if hookfunction then
		local method
		if not pcall(function() method = Instance.new("RemoteEvent").FireServer end) or type(method) ~= "function" then
			method = nil
			pcall(function() method = fireRemote.FireServer end)
		end
		if type(method) == "function" then
			local original
			local forwardBroken = false
			local ok = pcall(function()
				original = hookfunction(method, newClosure(function(self, payload, ...)
					if state.loaded then pcall(rewrite, payload) end
					if forwardBroken then return original(self, payload, ...) end
					local okCall, err = pcall(original, self, payload, ...)
					if not okCall then
						forwardBroken = true
						warn("[xdayoungx] fire forward failed: " .. tostring(err))
					end
				end))
			end)
			if ok and original then installed[#installed + 1] = "hook" end
		end
	end

	if hookmetamethod and getnamecallmethod then
		local old
		local ok = pcall(function()
			old = hookmetamethod(fireRemote, "__namecall", newClosure(function(self, ...)
				if state.loaded and getnamecallmethod() == "FireServer" and self == fireRemote then
					local payload = ...
					if type(payload) == "table" then pcall(rewrite, payload) end
				end
				return old(self, ...)
			end))
		end)
		if ok and old then installed[#installed + 1] = "namecall" end
	end

	hooked = #installed > 0
	hookMode = (#installed > 0) and table.concat(installed, "+") or "off"
	return hookMode
end
local accum = 0

local function sendShot()
	local target = Aim.current or acquire()
	if not target or not fireRemote or not camera then return end
	local id = equippedWeaponId()
	if next(weaponInfo) and not weaponInfo[id] then return end
	local now = os.clock()
	local gap = 1 / math.max(fireRateFor(id), 1) * C.minGap
	if now - state.lastShotAt < gap then return end
	state.lastShotAt = now
	state.lastSeq = state.lastSeq + 1
	local payload = {
		weaponId = id,
		origin = camera.CFrame.Position,
		aimDir = Aim.dir,
		shotTime = workspace:GetServerTimeNow(),
		seq = state.lastSeq,
		aiming = true, moveSpeed = 0, renderHints = 0,
	}
	pcall(function() fireRemote:FireServer(payload) end)
end

local function hasInputFire()
	return (mouse1click ~= nil) or (mouse1press ~= nil and mouse1release ~= nil)
end

local function clickFire()
	if mouse1click then
		local ok = pcall(mouse1click)
		if ok then return true end
	end
	if mouse1press and mouse1release then
		local ok = pcall(mouse1press)
		task.wait(0.01)
		pcall(mouse1release)
		return ok ~= false
	end
	return false
end

local function sendReload()
	local vim = safeCall(function() return game:GetService("VirtualInputManager") end)
	if vim then
		pcall(function()
			vim:SendKeyEvent(true, Enum.KeyCode.R, false, game)
			task.wait(0.03)
			vim:SendKeyEvent(false, Enum.KeyCode.R, false, game)
		end)
		return true
	end
	if keypress then pcall(keypress, Enum.KeyCode.R) return true end
	return false
end

local ammo = { id = nil, left = 0, reloadingUntil = 0 }

local function syncAmmo(id)
	local w = weaponStats(id)
	if not w then return end
	if ammo.id ~= id then
		ammo.id = id
		ammo.left = w.mag
		ammo.reloadingUntil = 0
	end
end

local function autofireStep(dt)
	if not (C.silent and C.autofire) then accum = 0 return end
	local target = Aim.current
	if not target or not target.open then accum = 0 return end
	local id = equippedWeaponId()
	syncAmmo(id)
	local w = weaponStats(id)
	local rate = fireRateFor(id)
	if w and ammo.left <= 0 then
		if os.clock() >= ammo.reloadingUntil then
			ammo.reloadingUntil = os.clock() + (w.reload or 2)
			ammo.left = w.mag
			sendReload()
		end
		return
	end
	accum = accum + dt
	local interval = 1 / math.max(rate, 1)
	if C.tapFire then interval = math.max(interval, C.tapPause) end
	if accum >= interval then
		accum = 0
		acquire()
		if C.inputFire and hasInputFire() then
			if clickFire() and w then ammo.left = ammo.left - 1 end
		else
			sendShot()
		end
	end
end
local hasDrawing = type(Drawing) == "table" or type(Drawing) == "userdata"
local ESP = { entries = {} }

local BONE_PAIRS = {
	{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
	{ "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
	{ "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}

local COL_ENEMY = Color3.fromRGB(255, 96, 96)
local COL_TEAM = Color3.fromRGB(96, 180, 255)
local COL_DUMMY = Color3.fromRGB(255, 198, 80)
local COL_HP = Color3.fromRGB(236, 232, 225)
local COL_LOW = Color3.fromRGB(240, 84, 96)

local CHAMS = {}
local chamsFolder

local function chamsRoot()
	if chamsFolder and chamsFolder.Parent then return chamsFolder end
	chamsFolder = Instance.new("Folder")
	chamsFolder.Name = "xdayoungx_chams"
	chamsFolder.Parent = camera or Lighting
	return chamsFolder
end

local function clearChams(char)
	local h = CHAMS[char]
	if h then pcall(function() h:Destroy() end) CHAMS[char] = nil end
end

local function applyChams(char, color)
	local h = CHAMS[char]
	if not h or h.Parent == nil then
		h = Instance.new("Highlight")
		h.Name = "xdayoungx_chams"
		h.Parent = chamsRoot()
		CHAMS[char] = h
	end
	if h.Adornee ~= char then h.Adornee = char end
	if not h.Enabled then h.Enabled = true end
	local depth = C.chamsWalls and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
	if h.DepthMode ~= depth then h.DepthMode = depth end
	if h.FillColor ~= color then
		h.FillColor = color
		h.OutlineColor = color:Lerp(Color3.new(1,1,1), 0.4)
	end
	if h.FillTransparency ~= C.chamsFill then h.FillTransparency = C.chamsFill end
	local ot = C.chamsOutline and 0 or 1
	if h.OutlineTransparency ~= ot then h.OutlineTransparency = ot end
end
local function newDraw(class)
	if not hasDrawing then return nil end
	local ok, obj = pcall(function() return Drawing.new(class) end)
	if not ok or not obj then return nil end
	obj.Visible = false
	return obj
end

local function destroyDraw(obj)
	if obj then pcall(function() obj:Destroy() end) end
end

local function ensureEntry(char)
	local e = ESP.entries[char]
	if e then return e end
	e = {
		label = newDraw("Text"), sub = newDraw("Text"), dot = newDraw("Circle"),
		hpBg = newDraw("Square"), hpFill = newDraw("Square"), shFill = newDraw("Square"),
		lines = {},
	}
	for i = 1, #BONE_PAIRS do e.lines[i] = newDraw("Line") end
	ESP.entries[char] = e
	return e
end

local function hideEntry(e)
	local function off(o) if o then o.Visible = false end end
	off(e.label) off(e.sub) off(e.dot) off(e.hpBg) off(e.hpFill) off(e.shFill)
	for _, l in ipairs(e.lines) do off(l) end
end

local function releaseEntry(char)
	local e = ESP.entries[char]
	if not e then return end
	hideEntry(e)
	destroyDraw(e.label) destroyDraw(e.sub) destroyDraw(e.dot)
	destroyDraw(e.hpBg) destroyDraw(e.hpFill) destroyDraw(e.shFill)
	for _, l in ipairs(e.lines) do destroyDraw(l) end
	ESP.entries[char] = nil
end

local function w2s(p)
	if not camera then return nil end
	local sp, onScreen = camera:WorldToViewportPoint(p)
	if not onScreen or sp.Z <= 0 then return nil end
	return Vector2.new(sp.X, sp.Y)
end

local ANCHOR_PARTS = { "Head", "UpperTorso", "Torso", "LowerTorso", "HumanoidRootPart" }

local function anchorScreen(char)
	for _, name in ipairs(ANCHOR_PARTS) do
		local part = char:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local sp = w2s(part.Position)
			if sp then return sp end
		end
	end
	return nil
end

local function setProp(obj, prop, val)
	if obj[prop] ~= val then obj[prop] = val end
end
local function renderESP()
	if not hasDrawing or not camera then return end
	local seen = {}
	local shown = {}
	if C.esp then
		local all = collectTargets()
		local camPos = camera.CFrame.Position
		local espRange = C.range
		local filtered = {}
		for _, t in ipairs(all) do
			local hrp = t.char:FindFirstChild("HumanoidRootPart")
			if hrp and (hrp.Position - camPos).Magnitude <= espRange then
				filtered[#filtered + 1] = t
			end
		end
		for _, t in ipairs(filtered) do
			local char = t.char
			seen[char] = true
			local isTeam = isTeammate(t.pl, char)
			if isTeam and not C.espTeam then
				if ESP.entries[char] then hideEntry(ESP.entries[char]) end
				clearChams(char)
			else
				local color = t.isPlayer and (isTeam and COL_TEAM or COL_ENEMY) or COL_DUMMY
				if C.chams then applyChams(char, color) shown[char] = true end
				local e = ensureEntry(char)
				local sp = anchorScreen(char)
				if sp then
					if C.skeleton then
						for i, pair in ipairs(BONE_PAIRS) do
							local line = e.lines[i]
							local a = char:FindFirstChild(pair[1])
							local b = char:FindFirstChild(pair[2])
							if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
								local pa = w2s(a.Position)
								local pb = w2s(b.Position)
								if pa and pb then
									if not line.Visible then line.Visible = true end
									setProp(line, "Color", color)
									setProp(line, "Transparency", 0.25)
									setProp(line, "Thickness", C.thickness)
									setProp(line, "From", pa)
									setProp(line, "To", pb)
								else line.Visible = false end
							else line.Visible = false end
						end
					else
						for _, l in ipairs(e.lines) do l.Visible = false end
					end

					if C.nameTag and not C.healthOnly then
						e.label.Visible = true
						local nm = t.pl and (t.pl.DisplayName or t.pl.Name) or "DUMMY"
						setProp(e.label, "Text", nm)
						setProp(e.label, "Color", color)
						setProp(e.label, "Size", math.floor(12 * C.scale))
						setProp(e.label, "Position", Vector2.new(sp.X, sp.Y - 24 * C.scale))
					else e.label.Visible = false end
					if C.healthText or (C.distance and not C.healthOnly) then
						local hp, shield = healthInfo(char, t.hum)
						local parts = {}
						if C.healthText then
							local txt = tostring(hp)
							if shield > 0 then txt = txt .. "+" .. shield end
							parts[#parts + 1] = txt
						end
						if C.distance and not C.healthOnly then
							local hrp = char:FindFirstChild("HumanoidRootPart")
							local dist = hrp and ((hrp.Position - camPos).Magnitude * 0.28) or 0
							parts[#parts + 1] = string.format("%dm", math.floor(dist))
						end
						e.sub.Visible = #parts > 0
						setProp(e.sub, "Text", table.concat(parts, "  "))
						setProp(e.sub, "Color", (hp <= 30) and COL_LOW or COL_HP)
						setProp(e.sub, "Size", math.floor(11 * C.scale))
						setProp(e.sub, "Position", Vector2.new(sp.X, sp.Y + 8 * C.scale))
					else e.sub.Visible = false end

					if C.hpBar then
						local hp, shield, cap = healthInfo(char, t.hum)
						local maxHp = math.max(t.hum.MaxHealth, 1)
						local barH = 40 * C.scale
						local barW = math.max(5, math.floor(4 * C.scale))
						local x = sp.X - 34 * C.scale
						local y = sp.Y - barH / 2
						local hpZone = barH * 0.68
						local shZone = barH * 0.32
						local hpFrac = math.clamp(hp / maxHp, 0, 1)
						local shFrac = (cap > 0) and math.clamp(shield / cap, 0, 1) or 0
						local hpPx = hpZone * hpFrac
						local shPx = shZone * shFrac
						e.hpBg.Visible = true
						setProp(e.hpBg, "Position", Vector2.new(x - 1, y - 1))
						setProp(e.hpBg, "Size", Vector2.new(barW + 2, barH + 2))
						e.hpFill.Visible = hpPx > 0.5
						setProp(e.hpFill, "Color", (hp <= 30) and COL_LOW or COL_HP)
						setProp(e.hpFill, "Position", Vector2.new(x, y + barH - hpPx))
						setProp(e.hpFill, "Size", Vector2.new(barW, hpPx))
						e.shFill.Visible = shPx > 0.5
						setProp(e.shFill, "Position", Vector2.new(x, y + barH - hpZone - shPx))
						setProp(e.shFill, "Size", Vector2.new(barW, shPx))
					else
						e.hpBg.Visible = false
						e.hpFill.Visible = false
						e.shFill.Visible = false
					end

					if C.headDot then
						e.dot.Visible = true
						setProp(e.dot, "Color", color)
						setProp(e.dot, "Radius", 2 * C.scale)
						setProp(e.dot, "Position", sp)
					else e.dot.Visible = false end
				else
					hideEntry(e)
				end
			end
		end
	end
	for char in pairs(ESP.entries) do
		if not seen[char] or not C.esp then releaseEntry(char) end
	end
	for char in pairs(CHAMS) do
		if not shown[char] then clearChams(char) end
	end
end
local gui
local ui = { root = nil, content = nil, tabs = {}, currentTab = "visual", rowConnections = {}, status = nil }

local function rowConn(conn)
	ui.rowConnections[#ui.rowConnections + 1] = conn
	return conn
end

local FONT = Enum.Font.GothamMedium
local TXT_MAIN = Color3.fromRGB(236, 236, 240)
local TXT_DIM = Color3.fromRGB(142, 142, 150)
local ACCENT = Color3.fromRGB(10, 132, 255)
local PANEL = Color3.fromRGB(26, 26, 29)
local SIDEBAR = Color3.fromRGB(32, 32, 36)
local STROKE = Color3.fromRGB(255, 255, 255)

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
	return c
end

local function stroke(parent, color, transparency, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or STROKE
	s.Transparency = transparency or 0.9
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function label(parent, text, size, color, xAlign, yAlign)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Text = text
	t.Font = FONT
	t.TextSize = size
	t.TextColor3 = color or TXT_MAIN
	t.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	t.TextYAlignment = yAlign or Enum.TextYAlignment.Center
	t.Parent = parent
	return t
end

local function tween(inst, props, duration)
	TweenService:Create(inst, TweenInfo.new(duration or 0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end
local refreshRows

local function makeToggle(parent, key)
	local row = Instance.new("TextButton")
	row.Size = UDim2.new(1, 0, 0, 38)
	row.BackgroundTransparency = 1
	row.Text = ""
	row.AutoButtonColor = false
	row.Parent = parent

	local txt = label(row, key.label, 13, TXT_MAIN)
	txt.Size = UDim2.new(1, -60, 1, 0)
	txt.Position = UDim2.fromOffset(2, 0)

	local track = Instance.new("Frame")
	track.Size = UDim2.fromOffset(38, 22)
	track.Position = UDim2.new(1, -40, 0.5, -11)
	track.BackgroundColor3 = Color3.fromRGB(58, 58, 64)
	track.BorderSizePixel = 0
	corner(track, 11)
	track.Parent = row

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(18, 18)
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Position = UDim2.new(0, 2, 0.5, 0)
	knob.BackgroundColor3 = Color3.fromRGB(245, 245, 248)
	knob.BorderSizePixel = 0
	corner(knob, 9)
	knob.Parent = track

	local function paint(animate)
		local on = C[key.name] and true or false
		local target = on and UDim2.new(0, 18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
		local color = on and ACCENT or Color3.fromRGB(58, 58, 64)
		if animate then
			tween(knob, { Position = target })
			tween(track, { BackgroundColor3 = color })
		else
			knob.Position = target
			track.BackgroundColor3 = color
		end
	end
	paint(false)

	row.MouseButton1Click:Connect(function()
		C[key.name] = not C[key.name]
		paint(true)
		saveConfig()
	end)
	return row
end

local function makeSlider(parent, key)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 50)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local lbl = label(row, key.label, 13, TXT_MAIN)
	lbl.Size = UDim2.new(1, -60, 0, 20)
	lbl.Position = UDim2.fromOffset(2, 2)

	local val = label(row, "", 12, TXT_DIM, Enum.TextXAlignment.Right)
	val.Size = UDim2.new(0, 60, 0, 20)
	val.Position = UDim2.new(1, -60, 0, 2)

	local track = Instance.new("TextButton")
	track.Size = UDim2.new(1, -4, 0, 4)
	track.Position = UDim2.new(0, 2, 0, 32)
	track.BackgroundColor3 = Color3.fromRGB(64, 64, 70)
	track.BorderSizePixel = 0
	track.Text = ""
	track.AutoButtonColor = false
	corner(track, 2)
	track.Parent = row

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = ACCENT
	fill.BorderSizePixel = 0
	corner(fill, 2)
	fill.Parent = track

	local knob = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(12, 12)
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.BackgroundColor3 = Color3.fromRGB(250, 250, 252)
	knob.BorderSizePixel = 0
	knob.Active = true
	corner(knob, 6)
	knob.Parent = track

	local function format(v)
		if key.format then return key.format(v) end
		return tostring(math.floor(v + 0.5))
	end

	local function paint()
		local v = C[key.name]
		local a = math.clamp((v - key.min) / math.max(key.max - key.min, 1e-6), 0, 1)
		fill.Size = UDim2.fromScale(a, 1)
		knob.Position = UDim2.fromScale(a, 0.5)
		val.Text = format(v)
	end
	paint()

	local dragging = false
	local function commit(mouseX)
		local rel = math.clamp((mouseX - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		local raw = key.min + (key.max - key.min) * rel
		local stepped = math.floor(raw / key.step + 0.5) * key.step
		C[key.name] = math.clamp(stepped, key.min, key.max)
		paint()
	end

	local function bindPressed(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			commit(input.Position.X)
		end
	end
	track.InputBegan:Connect(bindPressed)
	knob.InputBegan:Connect(bindPressed)

	rowConn(UIS.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			commit(input.Position.X)
		end
	end))
	rowConn(UIS.InputEnded:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			saveConfig()
		end
	end))
	return row
end
local function makeButton(parent, key)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 40)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, -4, 0, 30)
	btn.Position = UDim2.new(0, 2, 0.5, -15)
	btn.BackgroundColor3 = Color3.fromRGB(52, 52, 58)
	btn.BorderSizePixel = 0
	btn.Text = key.label
	btn.Font = FONT
	btn.TextSize = 12
	btn.TextColor3 = TXT_MAIN
	btn.AutoButtonColor = false
	corner(btn, 8)
	btn.Parent = row

	btn.MouseEnter:Connect(function() tween(btn, { BackgroundColor3 = Color3.fromRGB(64, 64, 72) }) end)
	btn.MouseLeave:Connect(function() tween(btn, { BackgroundColor3 = Color3.fromRGB(52, 52, 58) }) end)
	btn.MouseButton1Click:Connect(function()
		if key.onClick then key.onClick(btn) end
	end)
	return row
end

local function makeKeybind(parent, key)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 38)
	row.BackgroundTransparency = 1
	row.Parent = parent

	local lbl = label(row, key.label, 13, TXT_MAIN)
	lbl.Size = UDim2.new(1, -110, 1, 0)
	lbl.Position = UDim2.fromOffset(2, 0)

	local chip = Instance.new("TextButton")
	chip.Size = UDim2.fromOffset(96, 24)
	chip.Position = UDim2.new(1, -96, 0.5, -12)
	chip.BackgroundColor3 = Color3.fromRGB(52, 52, 58)
	chip.BorderSizePixel = 0
	chip.AutoButtonColor = false
	chip.Font = FONT
	chip.TextSize = 11
	chip.TextColor3 = TXT_MAIN
	chip.Text = C[key.name]
	corner(chip, 6)
	chip.Parent = row

	local listening = false
	local connection
	chip.MouseButton1Click:Connect(function()
		listening = true
		chip.Text = "press key"
		chip.TextColor3 = ACCENT
		if connection then connection:Disconnect() end
		connection = rowConn(UIS.InputBegan:Connect(function(input)
			if not listening then return end
			if input.UserInputType == Enum.UserInputType.Keyboard then
				listening = false
				C[key.name] = input.KeyCode.Name
				chip.Text = C[key.name]
				chip.TextColor3 = TXT_MAIN
				saveConfig()
				if connection then connection:Disconnect() end
			end
		end))
	end)
	return row
end

local function makeSection(parent, text)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 26)
	row.BackgroundTransparency = 1
	row.Parent = parent
	local t = label(row, text, 11, TXT_DIM)
	t.Size = UDim2.new(1, -4, 1, 0)
	t.Position = UDim2.fromOffset(2, 4)
	return row
end

local function makeStatus(parent)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 34)
	row.BackgroundTransparency = 1
	row.Parent = parent
	local t = label(row, "", 11, TXT_DIM)
	t.Size = UDim2.new(1, -4, 1, 0)
	t.Position = UDim2.fromOffset(2, 0)
	ui.status = t
	return row
end
local TABS = {
	{ id = "visual", glyph = "V", title = "Visual", build = function(list)
		list[#list + 1] = { kind = "section", label = "ESP" }
		list[#list + 1] = { kind = "toggle", name = "esp", label = "Master switch" }
		list[#list + 1] = { kind = "toggle", name = "skeleton", label = "Skeleton" }
		list[#list + 1] = { kind = "toggle", name = "nameTag", label = "Name" }
		list[#list + 1] = { kind = "toggle", name = "healthText", label = "Health + shield text" }
		list[#list + 1] = { kind = "toggle", name = "distance", label = "Distance" }
		list[#list + 1] = { kind = "toggle", name = "headDot", label = "Head marker" }
		list[#list + 1] = { kind = "toggle", name = "hpBar", label = "Health bar" }
		list[#list + 1] = { kind = "toggle", name = "healthOnly", label = "Minimal (hp only)" }
		list[#list + 1] = { kind = "section", label = "Chams" }
		list[#list + 1] = { kind = "toggle", name = "chams", label = "Chams (colored model)" }
		list[#list + 1] = { kind = "toggle", name = "chamsOutline", label = "Outline" }
		list[#list + 1] = { kind = "toggle", name = "chamsWalls", label = "Through walls" }
		list[#list + 1] = { kind = "slider", name = "chamsFill", label = "Fill solidity", min = 0.1, max = 0.95, step = 0.05, format = function(v) return string.format("%d%%", math.floor((1 - v) * 100)) end }
		list[#list + 1] = { kind = "section", label = "Size" }
		list[#list + 1] = { kind = "slider", name = "scale", label = "Label scale", min = 1, max = 3, step = 0.1, format = function(v) return string.format("%.1fx", v) end }
		list[#list + 1] = { kind = "slider", name = "thickness", label = "Skeleton thickness", min = 1, max = 4, step = 0.5, format = function(v) return string.format("%.1f", v) end }
		list[#list + 1] = { kind = "section", label = "Filters" }
		list[#list + 1] = { kind = "toggle", name = "espTeam", label = "Show teammates" }
		list[#list + 1] = { kind = "toggle", name = "espDummies", label = "Show dummies" }
	end },
	{ id = "combat", glyph = "C", title = "Combat", build = function(list)
		list[#list + 1] = { kind = "status" }
		list[#list + 1] = { kind = "section", label = "Rage" }
		list[#list + 1] = { kind = "toggle", name = "silent", label = "Silent aim (any angle)" }
		list[#list + 1] = { kind = "toggle", name = "autofire", label = "Auto shoot" }
		list[#list + 1] = { kind = "toggle", name = "inputFire", label = "Fire via mouse input" }
		list[#list + 1] = { kind = "toggle", name = "tapFire", label = "Tap fire (reset bloom)" }
		list[#list + 1] = { kind = "slider", name = "tapPause", label = "Tap pause", min = 0.15, max = 1, step = 0.01, format = function(v) return string.format("%.2fs", v) end }
		list[#list + 1] = { kind = "toggle", name = "wallbang", label = "Through walls" }
		list[#list + 1] = { kind = "toggle", name = "teamCheck", label = "Ignore teammates" }
		list[#list + 1] = { kind = "slider", name = "range", label = "Range", min = 30, max = 600, step = 10, format = function(v) return math.floor(v) .. " st" end }
		list[#list + 1] = { kind = "slider", name = "minGap", label = "Fire gap mult", min = 1, max = 3, step = 0.05, format = function(v) return string.format("%.2fx", v) end }
		list[#list + 1] = { kind = "slider", name = "lead", label = "Velocity lead", min = 0, max = 0.2, step = 0.01, format = function(v) return string.format("%.2fs", v) end }
		list[#list + 1] = { kind = "section", label = "Debug" }
		list[#list + 1] = { kind = "toggle", name = "debug", label = "Console log" }
	end },
	{ id = "cfg", glyph = "S", title = "Config", build = function(list)
		list[#list + 1] = { kind = "section", label = "Session" }
		list[#list + 1] = { kind = "keybind", name = "menuKey", label = "Menu key" }
		list[#list + 1] = { kind = "keybind", name = "unloadKey", label = "Unload key" }
		list[#list + 1] = { kind = "button", label = "Save config", onClick = function() saveConfig() end }
		list[#list + 1] = { kind = "button", label = "Reload config", onClick = function()
			loadConfig()
			if refreshRows then refreshRows() end
		end }
		list[#list + 1] = { kind = "button", label = "Unload", onClick = function() unload() end }
		list[#list + 1] = { kind = "section", label = "Info" }
		list[#list + 1] = { kind = "button", label = "ESP reads only - rage rewrites Fire", onClick = function() end }
	end },
}
local function clearChildren(frame)
	for _, child in ipairs(frame:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
end

local function buildTab(tabId)
	if not ui.content then return end
	for _, conn in ipairs(ui.rowConnections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(ui.rowConnections)
	clearChildren(ui.content)
	ui.status = nil
	local def
	for _, t in ipairs(TABS) do
		if t.id == tabId then def = t break end
	end
	if not def then return end
	local list = {}
	def.build(list)
	for _, row in ipairs(list) do
		if row.kind == "section" then makeSection(ui.content, row.label)
		elseif row.kind == "status" then makeStatus(ui.content)
		elseif row.kind == "toggle" then makeToggle(ui.content, row)
		elseif row.kind == "slider" then makeSlider(ui.content, row)
		elseif row.kind == "keybind" then makeKeybind(ui.content, row)
		elseif row.kind == "button" then makeButton(ui.content, row)
		end
	end
end

refreshRows = function() buildTab(ui.currentTab) end

local function switchTab(tabId)
	ui.currentTab = tabId
	for id, tab in pairs(ui.tabs) do
		local active = id == tabId
		tween(tab.bg, { BackgroundColor3 = active and Color3.fromRGB(52, 52, 60) or SIDEBAR })
		tab.label.TextColor3 = active and TXT_MAIN or TXT_DIM
	end
	buildTab(tabId)
end

local function buildUI()
	local parentGui = (gethui and safeCall(gethui)) or game:GetService("CoreGui")
	gui = Instance.new("ScreenGui")
	gui.Name = "xdayoungx"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 9999
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	if not safeCall(function() gui.Parent = parentGui return true end) then
		gui.Parent = LP:WaitForChild("PlayerGui")
	end

	local viewport = camera and camera.ViewportSize or Vector2.new(1920, 1080)
	local scale = math.clamp(viewport.Y / 900, 0.72, 1)
	local W, H = math.floor(560 * scale), math.floor(392 * scale)

	local root = Instance.new("Frame")
	root.Name = "window"
	root.Size = UDim2.fromOffset(W, H)
	root.Position = UDim2.new(0.5, 0, 0.5, 0)
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundColor3 = PANEL
	root.BackgroundTransparency = 0.04
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Parent = gui
	corner(root, 14)
	stroke(root, STROKE, 0.86, 1)
	ui.root = root

	local titleBar = Instance.new("Frame")
	titleBar.Size = UDim2.new(1, 0, 0, 42)
	titleBar.BackgroundTransparency = 1
	titleBar.Parent = root

	local lightRow = Instance.new("Frame")
	lightRow.Size = UDim2.fromOffset(66, 14)
	lightRow.Position = UDim2.fromOffset(14, 14)
	lightRow.BackgroundTransparency = 1
	lightRow.Parent = titleBar

	local lights = {
		{ color = Color3.fromRGB(255, 95, 87), action = function() root.Visible = false end },
		{ color = Color3.fromRGB(254, 188, 46), action = function() ui.contentHolder.Visible = not ui.contentHolder.Visible end },
		{ color = Color3.fromRGB(40, 200, 64), action = function() root.Position = UDim2.new(0.5, 0, 0.5, 0) end },
	}
	for i, spec in ipairs(lights) do
		local dot = Instance.new("TextButton")
		dot.Size = UDim2.fromOffset(12, 12)
		dot.Position = UDim2.fromOffset((i - 1) * 18, 1)
		dot.BackgroundColor3 = spec.color
		dot.BorderSizePixel = 0
		dot.Text = ""
		dot.AutoButtonColor = false
		corner(dot, 6)
		dot.Parent = lightRow
		dot.MouseButton1Click:Connect(spec.action)
	end

	local title = label(titleBar, "xdayoungx", 12, TXT_DIM, Enum.TextXAlignment.Center)
	title.Size = UDim2.new(0, 120, 0, 42)
	title.Position = UDim2.new(0.5, -60, 0, 0)

	local badge = label(titleBar, "hub", 11, Color3.fromRGB(110, 110, 118), Enum.TextXAlignment.Right)
	badge.Size = UDim2.fromOffset(90, 42)
	badge.Position = UDim2.new(1, -100, 0, 0)

	local divider = Instance.new("Frame")
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	divider.BackgroundTransparency = 0.92
	divider.BorderSizePixel = 0
	divider.Parent = root

	local holder = Instance.new("Frame")
	holder.Name = "contentHolder"
	holder.Size = UDim2.new(1, 0, 1, -74)
	holder.Position = UDim2.fromOffset(0, 43)
	holder.BackgroundTransparency = 1
	holder.Parent = root
	ui.contentHolder = holder

	local sidebar = Instance.new("Frame")
	sidebar.Size = UDim2.new(0, math.floor(140 * scale), 1, 0)
	sidebar.BackgroundColor3 = SIDEBAR
	sidebar.BorderSizePixel = 0
	sidebar.Parent = holder

	local sidePad = Instance.new("UIPadding")
	sidePad.PaddingTop = UDim.new(0, 10)
	sidePad.PaddingLeft = UDim.new(0, 10)
	sidePad.PaddingRight = UDim.new(0, 10)
	sidePad.Parent = sidebar

	local sideList = Instance.new("UIListLayout")
	sideList.Padding = UDim.new(0, 4)
	sideList.SortOrder = Enum.SortOrder.LayoutOrder
	sideList.Parent = sidebar

	for i, tab in ipairs(TABS) do
		local item = Instance.new("TextButton")
		item.Size = UDim2.new(1, 0, 0, 32)
		item.BackgroundColor3 = SIDEBAR
		item.BorderSizePixel = 0
		item.AutoButtonColor = false
		item.Text = ""
		item.LayoutOrder = i
		corner(item, 8)
		item.Parent = sidebar

		local icon = label(item, tab.glyph, 13, TXT_DIM)
		icon.Size = UDim2.fromOffset(26, 32)
		icon.Position = UDim2.fromOffset(8, 0)

		local text = label(item, tab.title, 12, TXT_DIM)
		text.Size = UDim2.new(1, -44, 0, 32)
		text.Position = UDim2.fromOffset(32, 0)

		ui.tabs[tab.id] = { bg = item, label = text, icon = icon }
		item.MouseButton1Click:Connect(function() switchTab(tab.id) end)
	end

	local content = Instance.new("ScrollingFrame")
	content.Size = UDim2.new(1, -math.floor(140 * scale), 1, 0)
	content.Position = UDim2.new(0, math.floor(140 * scale), 0, 0)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.ScrollBarThickness = 3
	content.ScrollBarImageColor3 = Color3.fromRGB(255, 255, 255)
	content.ScrollBarImageTransparency = 0.85
	content.CanvasSize = UDim2.new(0, 0, 0, 0)
	content.AutomaticCanvasSize = Enum.AutomaticSize.Y
	content.ScrollingDirection = Enum.ScrollingDirection.Y
	content.Parent = holder
	ui.content = content

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 12)
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = content

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 2)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = content

	local footer = Instance.new("Frame")
	footer.Size = UDim2.new(1, 0, 0, 32)
	footer.Position = UDim2.new(0, 0, 1, -32)
	footer.BackgroundTransparency = 1
	footer.Parent = root

	local leftFoot = label(footer, "ready", 10, TXT_DIM)
	leftFoot.Size = UDim2.fromOffset(120, 32)
	leftFoot.Position = UDim2.fromOffset(16, 0)

	local rightFoot = label(footer, "", 10, TXT_DIM, Enum.TextXAlignment.Right)
	rightFoot.Size = UDim2.fromOffset(140, 32)
	rightFoot.Position = UDim2.new(1, -156, 0, 0)
	ui.foot = rightFoot

	local dragging, dragStart, startAbs = false, nil, nil
	titleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = UIS:GetMouseLocation()
			startAbs = root.AbsolutePosition
		end
	end)
	UIS.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = UIS:GetMouseLocation() - dragStart
			local size = root.AbsoluteSize
			root.Position = UDim2.fromOffset(startAbs.X + delta.X + size.X / 2, startAbs.Y + delta.Y + size.Y / 2)
		end
	end)
	UIS.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
	end)

	switchTab("visual")
end

local connections = {}
local function track(conn)
	connections[#connections + 1] = conn
	return conn
end

function unload()
	if not state.loaded then return end
	state.loaded = false
	C.esp = false
	C.silent = false
	C.autofire = false
	renderESP()
	for char in pairs(ESP.entries) do releaseEntry(char) end
	for char in pairs(CHAMS) do clearChams(char) end
	if chamsFolder then pcall(function() chamsFolder:Destroy() end) end
	for _, conn in ipairs(connections) do pcall(function() conn:Disconnect() end) end
	if gui then pcall(function() gui:Destroy() end) end
end

local function hookKeybinds()
	track(UIS.InputBegan:Connect(function(input, gpe)
		if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
		if input.KeyCode.Name == C.menuKey then
			if ui.root then ui.root.Visible = not ui.root.Visible end
			return
		end
		if input.KeyCode.Name == C.unloadKey then unload() return end
		if input.KeyCode == Enum.KeyCode.Insert and not gpe then
			C.esp = not C.esp
			if refreshRows then refreshRows() end
		end
	end))
end

local frames = 0
local fpsClock = 0
local dbgClock = 0

local function statusLine()
	return string.format("hook=%s  aim=%s  targets=%d  seen=%d  rewrote=%d",
		hookMode, Aim.ok and "on" or "off", stats.targets, stats.seen, stats.rewrote)
end

track(RunService.RenderStepped:Connect(function(dt)
	if not state.loaded then return end
	camera = workspace.CurrentCamera
	refreshLocal()
	frames = frames + 1
	fpsClock = fpsClock + dt
	if fpsClock >= 0.5 then
		state.fps = math.floor(frames / fpsClock + 0.5)
		frames = 0
		fpsClock = 0
		if ui.foot then ui.foot.Text = string.format("%d fps - %.1f ms", state.fps, dt * 1000) end
		if ui.status then ui.status.Text = statusLine() end
	end
	pcall(renderESP)
end))

track(RunService.Heartbeat:Connect(function(dt)
	if not state.loaded then return end
	pcall(autofireStep, dt)
	if not C.debug then return end
	dbgClock = dbgClock + dt
	if dbgClock >= 2 then
		dbgClock = 0
		print(string.format("[xdayoungx] %s - rage=%s esp=%s", statusLine(), tostring(C.silent), tostring(C.esp)))
	end
end))

pcall(installHook)
pcall(buildUI)
pcall(hookKeybinds)
print(string.format("[xdayoungx] merged ready | hook=%s | drawing=%s", hookMode, hasDrawing and "on" or "off"))
