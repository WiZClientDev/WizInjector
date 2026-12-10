--[[
	Zo Samurai — quick menu (Voodoo)
	────────────────────────────────
	One standalone chunk. Loads the Voodoo interface library from its raw URL,
	then builds a small hub with what the 2026-12-07 dump proved is reachable
	from the client: player ESP, world lighting, movement, server info.

	The menu is client-side only. It never fires a RemoteEvent or RemoteFunction
	and never writes a replicated game property — the same rule the dumper
	follows. Walk speed and jump are local Humanoid writes; the game's own
	sprint loop can overwrite them, so the speed lock re-applies.

	Toggle the window with Right Shift. Unload from the Misc tab.

	Facts this menu reads (all seen in the dump):
	  leaderstats  YEN SOULS KILLS DEATHS PlayerLevel Experience Glory Shards
	  player attrs CurrentLocation, LastWeaponKill, PlayerLevel, Title, VIP
	  workspace    ServerType, Weather, TotalKills, BloodStorm, ZONE* flags
	  characters   Humanoid + HumanoidRootPart + Head, weapon Tool in the model
	               (Katana / Naginata; your own tool name is obfuscated)
]]--

-- ── library ────────────────────────────────────────────────────────────────
-- Voodoo/ in the VoodoRobloxStuff repo holds Voodoo.lua (the library) and
-- example.lua (a demo hub that downloads it). This script needs the library,
-- so it uses the same URL example.lua uses to load it, with the same version
-- gate, and reuses an already-loaded instance when it is the right build.
local BASE = "https://raw.githubusercontent.com/WiZClientDev/VoodoRobloxStuff/main/Voodoo"
local LIB_URL = BASE .. "/Voodoo.lua"
local REQUIRED = "1.10.0"
local env = (getgenv and getgenv()) or _G

local function loadFailure(reason)
	warn("[ZoSamurai] could not load Voodoo from " .. LIB_URL)
	warn("[ZoSamurai] reason: " .. tostring(reason))
	pcall(function()
		local gui = Instance.new("ScreenGui")
		gui.Name = "ZoSamuraiLoadError"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromOffset(460, 96)
		label.Position = UDim2.new(0.5, -230, 0, 24)
		label.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
		label.BorderSizePixel = 0
		label.TextColor3 = Color3.fromRGB(235, 235, 245)
		label.Font = Enum.Font.Gotham
		label.TextSize = 14
		label.TextWrapped = true
		label.Text = "Zo Samurai: Voodoo could not load.\n" .. tostring(reason)
			.. "\nOpen the raw URL in a browser, then run this again."
		label.Parent = gui
		gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
		task.delay(14, function()
			pcall(function()
				gui:Destroy()
			end)
		end)
	end)
end

local Library = env.Voodoo
if Library and Library.Version ~= REQUIRED then
	Library = nil
end

if not Library then
	local compile = loadstring or load
	local ok, result = pcall(function()
		local source = game:HttpGet(env.ZOSAMURAI_VOODOO_URL or LIB_URL)
		local chunk = compile(source)
		if not chunk then
			error("the downloaded file did not compile", 0)
		end
		return chunk()
	end)
	local reason
	if not ok then
		reason = result
	elseif type(result) ~= "table" then
		reason = "the download did not return a library table"
	elseif result.Version ~= REQUIRED then
		reason = "the download is version " .. tostring(result.Version) .. ", not " .. REQUIRED
	end
	if reason then
		loadFailure(reason)
		return
	end
	Library = result
end

-- ── services and locals ────────────────────────────────────────────────────
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
	return
end

-- The refresh loops below outlive the UI unless they are told to stop, and a
-- destroyed label should not be written to.
local unloaded = false

local function notify(title, content, kind)
	Library:Notify({ Title = title, Content = content, Type = kind or "Info", Duration = 3 })
end

local function getCharacter()
	return LocalPlayer.Character
end

local function getHumanoid()
	local character = getCharacter()
	return character and character:FindFirstChildOfClass("Humanoid") or nil
end

-- leaderstats values are IntValue in this game, but YEN has been seen as a
-- formatted string elsewhere, so both shapes are read instead of assuming.
local function readNumber(container, name)
	local value = container and container:FindFirstChild(name)
	if not value then
		return nil
	end
	local ok, raw = pcall(function()
		return value.Value
	end)
	if not ok then
		return nil
	end
	local number = tonumber(raw)
	if number then
		return number
	end
	if type(raw) == "string" then
		return tonumber((raw:gsub("[^%d%.%-]", "")))
	end
	return nil
end

local function fmt(value)
	local number = tonumber(value)
	if not number then
		return "0"
	end
	if number >= 1e9 then
		return string.format("%.2fb", number / 1e9)
	elseif number >= 1e6 then
		return string.format("%.2fm", number / 1e6)
	elseif number >= 1e4 then
		return string.format("%.1fk", number / 1e3)
	end
	return tostring(math.floor(number + 0.5))
end

-- ── window ─────────────────────────────────────────────────────────────────
local Window = Library:Window({
	Title = "ZO SAMURAI",
	Subtitle = "quick menu · " .. Library.Version,
	Theme = "Blood",
	Accent = Color3.fromRGB(225, 66, 66),
	Size = UDim2.fromOffset(900, 600),
	ToggleKey = Enum.KeyCode.RightShift,
	SettingsTab = true,
	Splash = false,
	User = {
		Name = LocalPlayer.DisplayName or LocalPlayer.Name,
		Tag = "menu",
	},
})

-- ── info tab ───────────────────────────────────────────────────────────────
local Info = Window:Tab({ Title = "Server", Icon = "info" })
local Server = Info:Section({ Title = "Live" })
local statsLabel = Server:Label("reading…", { Wrapped = true, Height = 132 })
Server:Label("Refreshed every 2 seconds.", { TextSize = 10 })

local function serverLines()
	local lines = {}
	local serverType = Workspace:GetAttribute("ServerType")
	local weather = Workspace:GetAttribute("Weather")
	lines[#lines + 1] = string.format("server    %s · %s · %d / %d players",
		tostring(serverType or "?"), tostring(weather or "?"),
		#Players:GetPlayers(), Players.MaxPlayers)

	local zones = { "PvP", "PvE", "Trade", "Safe", "Dueling", "BloodMoon", "FTUE" }
	local active = {}
	for _, zone in ipairs(zones) do
		if Workspace:GetAttribute("ZONE" .. zone) then
			active[#active + 1] = zone
		end
	end
	lines[#lines + 1] = "zones     " .. (#active > 0 and table.concat(active, " · ") or "none active")
	if Workspace:GetAttribute("BloodStorm") then
		lines[#lines + 1] = "event     blood storm active"
	end

	local stats = LocalPlayer:FindFirstChild("leaderstats")
	lines[#lines + 1] = string.format("you       ¥%s · souls %s · K/D %s/%s",
		fmt(readNumber(stats, "YEN")), fmt(readNumber(stats, "SOULS")),
		fmt(readNumber(stats, "KILLS")), fmt(readNumber(stats, "DEATHS")))
	lines[#lines + 1] = string.format("level     %s · xp %s · glory %s · shards %s",
		fmt(readNumber(stats, "PlayerLevel") or LocalPlayer:GetAttribute("PlayerLevel")),
		fmt(readNumber(stats, "Experience")), fmt(readNumber(stats, "Glory")),
		fmt(readNumber(stats, "Shards")))

	local weapon = LocalPlayer:GetAttribute("LastWeaponKill")
	local where = LocalPlayer:GetAttribute("CurrentLocation")
	lines[#lines + 1] = "weapon    " .. tostring(weapon or "none yet") .. " · " .. tostring(where or "?")
	local okPing, ping = pcall(function()
		local stats = game:GetService("Stats")
		return math.floor(tonumber(stats.Network.ServerStatsItem["Data Ping"]:GetValue()) or 0)
	end)
	lines[#lines + 1] = "ping      " .. ((okPing and ping and ping > 0) and (ping .. " ms") or "no reading")
	local tool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
	local window = tool and tool:GetAttribute("PerfectBlockWindow")
	lines[#lines + 1] = "parry     " .. (window and string.format("window %.2f s", window) or "no window on this tool")
	return lines
end

task.spawn(function()
	while not unloaded do
		local ok, lines = pcall(serverLines)
		if ok and statsLabel then
			pcall(function()
				statsLabel:SetText(table.concat(lines, "\n"))
			end)
		end
		task.wait(2)
	end
end)

Server:Button({
	Title = "Copy server info",
	Desc = "Plain text, ready to paste",
	Callback = function()
		local ok, text = pcall(function()
			return table.concat(serverLines(), "\n")
		end)
		Library:Copy(ok and text or "could not read server info", "Server info copied")
	end,
})

local PlayerSection = Info:Section({ Title = "Players" })
PlayerSection:PlayerList({
	Title = string.format("%d in this server", #Players:GetPlayers()),
	Height = 190,
	Search = true,
	Callback = function(player)
		Library:Copy(player.Name, "Copied " .. player.Name)
	end,
})
PlayerSection:Label("Left click copies the username.", { TextSize = 10 })

-- ── visuals tab ────────────────────────────────────────────────────────────
local Visuals = Window:Tab({ Title = "Visuals", Icon = "eye" })

local esp = {
	on = false,
	names = true,
	health = true,
	weapon = true,
	-- the dump proved enemy NPC tools carry Parry = true; show it in the tag
	parry = true,
	maxDistance = 1500,
	fill = Color3.fromRGB(225, 66, 66),
	outline = Color3.fromRGB(255, 255, 255),
	data = {},
}

local function espDrop(player)
	local entry = esp.data[player]
	if not entry then
		return
	end
	esp.data[player] = nil
	pcall(function()
		if entry.highlight then
			entry.highlight:Destroy()
		end
	end)
	pcall(function()
		if entry.gui then
			entry.gui:Destroy()
		end
	end)
end

local function espDropAll()
	for player in pairs(esp.data) do
		espDrop(player)
	end
end

local function espBuild(player)
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local head = character:FindFirstChild("Head")
	if not humanoid or not head then
		return nil
	end
	local existing = esp.data[player]
	if existing and existing.character == character then
		return existing
	end
	espDrop(player)

	local highlight = Instance.new("Highlight")
	highlight.Name = "ZoESP"
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillColor = esp.fill
	highlight.FillTransparency = 0.72
	highlight.OutlineColor = esp.outline
	highlight.OutlineTransparency = 0
	highlight.Parent = character

	local gui = Instance.new("BillboardGui")
	gui.Name = "ZoESPTag"
	gui.Size = UDim2.fromOffset(240, 28)
	gui.StudsOffset = Vector3.new(0, 1.15, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = head
	gui.Parent = head

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.TextColor3 = Color3.fromRGB(245, 245, 250)
	label.TextStrokeTransparency = 0.35
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.Parent = gui

	local entry = {
		character = character,
		humanoid = humanoid,
		highlight = highlight,
		gui = gui,
		label = label,
	}
	esp.data[player] = entry
	return entry
end

local function espTag(player, humanoid, character)
	local parts = {}
	if esp.names then
		parts[#parts + 1] = player.Name
	end
	if esp.health then
		parts[#parts + 1] = string.format("%d", math.floor(humanoid.Health + 0.5))
	end
	if esp.weapon then
		local tool = character:FindFirstChildOfClass("Tool")
		if tool then
			parts[#parts + 1] = tool.Name
			if esp.parry and tool:GetAttribute("Parry") == true then
				parts[#parts + 1] = "PARRY"
			end
		end
	end
	return table.concat(parts, "  ")
end

task.spawn(function()
	while not unloaded do
		task.wait(0.25)
		if esp.on then
			local camera = Workspace.CurrentCamera
			local origin = camera and camera.CFrame.Position or Vector3.zero
			for _, player in ipairs(Players:GetPlayers()) do
				if player ~= LocalPlayer then
					local character = player.Character
					local humanoid = character and character:FindFirstChildOfClass("Humanoid")
					local root = character and character:FindFirstChild("HumanoidRootPart")
					if not character or not humanoid or humanoid.Health <= 0 or not root then
						espDrop(player)
					elseif (root.Position - origin).Magnitude > esp.maxDistance then
						espDrop(player)
					else
						local entry = espBuild(player)
						if entry then
							entry.highlight.FillColor = esp.fill
							entry.highlight.OutlineColor = esp.outline
							entry.label.Text = espTag(player, humanoid, character)
						end
					end
				end
			end
			for player in pairs(esp.data) do
				if not player.Parent then
					espDrop(player)
				end
			end
		end
	end
end)

local EspSection = Visuals:Section({ Title = "Player ESP" })
EspSection:Toggle({
	Title = "Enabled",
	Desc = "Highlight plus a name/health/weapon tag",
	Default = false,
	Keybind = Enum.KeyCode.Q,
	Callback = function(state)
		esp.on = state
		if not state then
			espDropAll()
		end
	end,
})
-- One multi-select row replaces four toggles (Voodoo MultiDropdown).
-- The weapon field also carries the PARRY tag, so Parry needs Weapon on.
local function espTagFields(values)
	local picked = {}
	for _, value in ipairs(values or {}) do
		picked[value] = true
	end
	esp.names = picked.Name == true
	esp.health = picked.Health == true
	esp.weapon = picked.Weapon == true
	esp.parry = picked.Parry == true
end

EspSection:MultiDropdown({
	Title = "Tag fields",
	Desc = "What the tag above each player shows",
	Values = { "Name", "Health", "Weapon", "Parry" },
	Default = { "Name", "Health", "Weapon", "Parry" },
	Callback = espTagFields,
})
EspSection:Slider({
	Title = "Max distance",
	Min = 100,
	Max = 5000,
	Default = 1500,
	Step = 50,
	Suffix = " studs",
	Callback = function(value)
		esp.maxDistance = value
	end,
})
EspSection:ColorPicker({
	Title = "Fill colour",
	Default = Color3.fromRGB(225, 66, 66),
	Callback = function(color)
		esp.fill = color
		for _, entry in pairs(esp.data) do
			pcall(function()
				entry.highlight.FillColor = color
			end)
		end
	end,
})
EspSection:ColorPicker({
	Title = "Outline colour",
	Default = Color3.fromRGB(255, 255, 255),
	Callback = function(color)
		esp.outline = color
		for _, entry in pairs(esp.data) do
			pcall(function()
				entry.highlight.OutlineColor = color
			end)
		end
	end,
})

local World = Visuals:Section({ Title = "World" })
local lightingBefore = nil

local function fullbright(state)
	if state then
		if not lightingBefore then
			lightingBefore = {
				Brightness = Lighting.Brightness,
				ClockTime = Lighting.ClockTime,
				Ambient = Lighting.Ambient,
				OutdoorAmbient = Lighting.OutdoorAmbient,
				FogEnd = Lighting.FogEnd,
			}
		end
		Lighting.Brightness = 2
		Lighting.ClockTime = 14
		Lighting.Ambient = Color3.fromRGB(160, 160, 160)
		Lighting.OutdoorAmbient = Color3.fromRGB(160, 160, 160)
		Lighting.FogEnd = 100000
	elseif lightingBefore then
		Lighting.Brightness = lightingBefore.Brightness
		Lighting.ClockTime = lightingBefore.ClockTime
		Lighting.Ambient = lightingBefore.Ambient
		Lighting.OutdoorAmbient = lightingBefore.OutdoorAmbient
		Lighting.FogEnd = lightingBefore.FogEnd
		lightingBefore = nil
	end
end

World:Toggle({
	Title = "Fullbright",
	Desc = "Brightness, noon light, no fog",
	Default = false,
	Keybind = Enum.KeyCode.F,
	Callback = fullbright,
})
World:Slider({
	Title = "Camera FOV",
	Min = 40,
	Max = 120,
	Default = 70,
	Step = 1,
	Callback = function(value)
		local camera = Workspace.CurrentCamera
		if camera then
			camera.FieldOfView = value
		end
	end,
})

-- ── movement tab ───────────────────────────────────────────────────────────
local Movement = Window:Tab({ Title = "Movement", Icon = "run" })

local move = {
	speedOn = false,
	speed = 22,
	jumpOn = false,
	jump = 50,
	infJump = false,
}

local SpeedSection = Movement:Section({ Title = "Speed" })
SpeedSection:Toggle({
	Title = "Walk speed lock",
	Desc = "Re-applies, so the game's sprint loop cannot overwrite it",
	Default = false,
	Callback = function(state)
		move.speedOn = state
	end,
})
SpeedSection:Slider({
	Title = "Walk speed",
	Min = 16,
	Max = 150,
	Default = 22,
	Step = 1,
	Callback = function(value)
		move.speed = value
		if move.speedOn then
			local humanoid = getHumanoid()
			if humanoid then
				pcall(function()
					humanoid.WalkSpeed = value
				end)
			end
		end
	end,
})

local JumpSection = Movement:Section({ Title = "Jump" })
JumpSection:Toggle({
	Title = "Jump power lock",
	Default = false,
	Callback = function(state)
		move.jumpOn = state
	end,
})
JumpSection:Slider({
	Title = "Jump power",
	Min = 50,
	Max = 250,
	Default = 50,
	Step = 5,
	Callback = function(value)
		move.jump = value
		if move.jumpOn then
			local humanoid = getHumanoid()
			if humanoid then
				pcall(function()
					humanoid.UseJumpPower = true
					humanoid.JumpPower = value
				end)
			end
		end
	end,
})
JumpSection:Toggle({
	Title = "Infinite jump",
	Desc = "Jump again in mid-air",
	Default = false,
	Callback = function(state)
		move.infJump = state
	end,
})

task.spawn(function()
	while not unloaded do
		task.wait(0.25)
		local humanoid = getHumanoid()
		if humanoid then
			if move.speedOn and math.abs(humanoid.WalkSpeed - move.speed) > 0.1 then
				pcall(function()
					humanoid.WalkSpeed = move.speed
				end)
			end
			if move.jumpOn and math.abs(humanoid.JumpPower - move.jump) > 0.5 then
				pcall(function()
					humanoid.UseJumpPower = true
					humanoid.JumpPower = move.jump
				end)
			end
		end
	end
end)

UserInputService.JumpRequest:Connect(function()
	if move.infJump then
		local humanoid = getHumanoid()
		if humanoid then
			pcall(function()
				humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			end)
		end
	end
end)

-- ── targets tab ───────────────────────────────────────────────────────────
-- The dump gives the humanoid list, health, distance and camera angles, but no
-- target-bearing damage call. This tab therefore aims only: it never fires a
-- remote and never clicks. The label says that instead of implying auto kill.
local Targets = Window:Tab({ Title = "Targets", Icon = "combat" })

local targetState = {
	lock = false,
	maxDistance = 300,
	list = {},
	nearest = nil,
}

local function targetOrigin()
	local character = LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then return root.Position end
	local camera = Workspace.CurrentCamera
	return camera and camera.CFrame.Position or Vector3.zero
end

local function modelRoot(model)
	return model:FindFirstChild("HumanoidRootPart")
		or model:FindFirstChild("Torso")
		or model.PrimaryPart
end

local function scanTargets()
	local origin = targetOrigin()
	local list, seen = {}, {}
	local function add(model)
		if model == nil or seen[model] or model == LocalPlayer.Character then return end
		seen[model] = true
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if humanoid == nil then return end
		local root = modelRoot(model)
		if root == nil then return end
		local health = humanoid.Health
		if health <= 0 or health >= 1e9 then return end
		local distance = (root.Position - origin).Magnitude
		if distance > targetState.maxDistance then return end
		local player = nil
		pcall(function() player = Players:GetPlayerFromCharacter(model) end)
		list[#list + 1] = {
			model = model,
			humanoid = humanoid,
			root = root,
			head = model:FindFirstChild("Head") or root,
			name = player and player.Name or model.Name,
			player = player,
			health = health,
			maxHealth = humanoid.MaxHealth,
			distance = distance,
		}
	end
	for _, child in ipairs(Workspace:GetChildren()) do
		add(child)
		if child:FindFirstChildOfClass("Humanoid") == nil then
			for _, sub in ipairs(child:GetChildren()) do add(sub) end
		end
	end
	table.sort(list, function(a, b) return a.distance < b.distance end)
	targetState.list = list
	targetState.nearest = list[1]
end

local function targetLines()
	local list = targetState.list
	if #list == 0 then
		return string.format("No killable humanoid within %d studs.\nMove closer or raise the range.", targetState.maxDistance)
	end
	local lines = {}
	for index = 1, math.min(8, #list) do
		local entry = list[index]
		local percent = math.floor(entry.health / math.max(entry.maxHealth, 1) * 100 + 0.5)
		lines[#lines + 1] = string.format("%d. %-18s %3d%%  %5.1fm  %s",
			index, string.sub(entry.name, 1, 18), percent, entry.distance,
			entry.player and "player" or "npc")
	end
	lines[#lines + 1] = "nearest: " .. list[1].name
	return table.concat(lines, "\n")
end

local function aimAtNearest()
	local camera = Workspace.CurrentCamera
	local entry = targetState.nearest
	if camera == nil or entry == nil then return false end
	local ok = pcall(function()
		camera.CFrame = CFrame.lookAt(camera.CFrame.Position, entry.head.Position)
	end)
	return ok
end

local TargetSection = Targets:Section({ Title = "Nearest targets" })
local targetLabel = TargetSection:Label("scanning…", { Wrapped = true, Height = 150 })
TargetSection:Label("Camera aim only. No damage call is proven, so this tab does not attack.", { TextSize = 10, Wrapped = true })

TargetSection:Slider({
	Title = "Target range",
	Min = 50,
	Max = 2000,
	Default = 300,
	Step = 25,
	Suffix = " studs",
	Callback = function(value)
		targetState.maxDistance = value
	end,
})

TargetSection:Toggle({
	Title = "Camera lock",
	Desc = "Keep the camera on the nearest target",
	Default = false,
	Callback = function(state)
		targetState.lock = state
		if state then
			pcall(scanTargets)
		end
	end,
})

TargetSection:Button({
	Title = "Aim at nearest",
	Desc = "One camera look; no click and no remote",
	Callback = function()
		pcall(scanTargets)
		if aimAtNearest() then
			notify("Aim", "Camera turned to " .. tostring(targetState.nearest and targetState.nearest.name or "?"), "Success")
		else
			notify("Aim", "No target, or the executor blocks camera writes.", "Warning")
		end
	end,
})

TargetSection:Button({
	Title = "Copy target list",
	Desc = "Names, health, distance and type",
	Callback = function()
		pcall(scanTargets)
		Library:Copy(targetLines(), "Target list copied")
	end,
})

task.spawn(function()
	while not unloaded do
		pcall(scanTargets)
		if targetLabel then
			pcall(function() targetLabel:SetText(targetLines()) end)
		end
		task.wait(1)
	end
end)

task.spawn(function()
	while not unloaded do
		if targetState.lock then pcall(aimAtNearest) end
		task.wait(0.1)
	end
end)

-- ── combat tab ────────────────────────────────────────────────────────────
-- Everything here is read from the live game, nothing is fired. The parry
-- window is the tool attribute PerfectBlockWindow (0.3 s on Katana in the dump),
-- not a guessed animation length.
local Combat = Window:Tab({ Title = "Combat", Icon = "combat" })

local combatState = { window = nil, seen = 0 }

local function toolOf(character)
	return character and character:FindFirstChildOfClass("Tool") or nil
end

local function attr(inst, name)
	if inst == nil then return nil end
	local ok, value = pcall(function() return inst:GetAttribute(name) end)
	return ok and value or nil
end

local function pingValue()
	local ok, value = pcall(function()
		local stats = game:GetService("Stats")
		local ping = stats.Network.ServerStatsItem["Data Ping"]
		return math.floor(tonumber(ping:GetValue()) or 0)
	end)
	if ok and value and value > 0 then return value end
	return nil
end

local function combatLines()
	local character = LocalPlayer.Character
	local tool = toolOf(character)
	local lines = {}
	local window = attr(tool, "PerfectBlockWindow")
	if window ~= nil then combatState.window = tonumber(window) end
	lines[#lines + 1] = string.format("weapon    %s", tool and tool.Name or "none equipped")
	lines[#lines + 1] = string.format("parry     %s · block %s · stunned %s",
		tostring(attr(tool, "Parry")), tostring(attr(tool, "Blocking")), tostring(attr(tool, "Stunned")))
	lines[#lines + 1] = string.format("window    %s",
		combatState.window and string.format("%.2f s perfect block", combatState.window) or "not seen yet")
	lines[#lines + 1] = string.format("ping      %s", pingValue() and (pingValue() .. " ms") or "no reading")
	lines[#lines + 1] = string.format("damage    %s points", tostring(attr(tool, "TotalDmgPoints") or "none"))

	local nearest = targetState.nearest
	if nearest then
		local enemyTool = toolOf(nearest.model)
		lines[#lines + 1] = string.format("nearest   %s  %.1f m  hp %d",
			nearest.name, nearest.distance, math.floor(nearest.health + 0.5))
		lines[#lines + 1] = string.format("their     %s · parry %s · safezone %s",
			enemyTool and enemyTool.Name or "no tool",
			tostring(attr(enemyTool, "Parry")), tostring(attr(enemyTool, "CantKickInSafezone")))
	else
		lines[#lines + 1] = "nearest   none in range"
	end
	lines[#lines + 1] = "Block at the swing, then a swing inside the window parries."
	return table.concat(lines, "\n")
end

local CombatLive = Combat:Section({ Title = "Live" })
local combatLabel = CombatLive:Label("reading…", { Wrapped = true, Height = 130 })
CombatLive:Label("Read-only. No remote is fired from this tab.", { TextSize = 10 })
CombatLive:Button({
	Title = "Copy combat info",
	Desc = "Weapon, parry window, ping, nearest enemy",
	Callback = function()
		Library:Copy(combatLines(), "Combat info copied")
	end,
})

task.spawn(function()
	while not unloaded do
		local ok, text = pcall(combatLines)
		if ok and combatLabel then
			pcall(function() combatLabel:SetText(text) end)
		end
		task.wait(1)
	end
end)

local CombatFacts = Combat:Section({ Title = "Read-only" })
CombatFacts:Paragraph({
	Title = "Dump facts",
	Content = "Katana perfect block window 0.30 s. NPC tools carry Parry = true. One skin has CannotParry = true. A public source shows the swing call ReplicatedStorage.WeaponR:FireServer(\"Swing\", tool). This tab never fires it.",
})

-- ── skins tab ──────────────────────────────────────────────────────────────
-- The catalog is read live, not copied from the dump, because the shop can add
-- skins. `ForceSelectShopItem` is the game's own local BindableEvent: firing it
-- is the same path InitialWeapon uses. It may preview only; the server call is
-- copied, not fired, because its argument count is still unproven.
local Skins = Window:Tab({ Title = "Skins", Icon = "star" })

local function scanSkins()
	local shopData = ReplicatedStorage:FindFirstChild("ShopData")
	local catalog = shopData and shopData:FindFirstChild("Weapon Skins")
	local entries = {}
	if catalog then
		for _, weapon in ipairs(catalog:GetChildren()) do
			for _, skin in ipairs(weapon:GetChildren()) do
				entries[#entries + 1] = {
					weapon = weapon.Name,
					skin = skin.Name,
					model = skin,
					label = weapon.Name .. " / " .. skin.Name,
				}
			end
		end
	end
	table.sort(entries, function(a, b) return a.label < b.label end)
	return entries, catalog
end

local skinEntries, skinCatalog = scanSkins()
local skinLabels = {}
for index, entry in ipairs(skinEntries) do skinLabels[index] = entry.label end
if #skinLabels == 0 then
	skinLabels = { "(open the shop once, then run the menu again)" }
end

local selectedSkin = skinEntries[1]

local function currentTool()
	local character = LocalPlayer.Character
	return character and character:FindFirstChildOfClass("Tool") or nil
end

local function currentSkinText()
	local tool = currentTool()
	if not tool then return "no tool equipped" end
	local handle = tool:FindFirstChild("Handle")
	local mesh = handle and handle.MeshId
	if mesh and tostring(mesh) ~= "" then
		return string.format("%s  %s", tool.Name, tostring(mesh))
	end
	return tool.Name
end

local function skinInfoText()
	if not selectedSkin then
		return "Catalog not loaded. Open the shop once, then run the menu again."
	end
	local parts, meshes = 0, 0
	local ok, descendants = pcall(function() return selectedSkin.model:GetDescendants() end)
	if ok then
		for _, item in ipairs(descendants) do
			parts = parts + 1
			if item:IsA("MeshPart") or item:IsA("SpecialMesh") then
				meshes = meshes + 1
			end
		end
	end
	return string.format("%s\n%d instances, %d mesh parts\ncurrent: %s",
		selectedSkin.label, parts, meshes, currentSkinText())
end

local SkinSection = Skins:Section({ Title = "Weapon skins" })
local skinInfo = SkinSection:Label("reading catalog…", { Wrapped = true, Height = 78 })
SkinSection:Label("Catalog " .. tostring(#skinEntries) .. " skins · game path · local BindableEvent", { TextSize = 10 })

local skinDropdown = SkinSection:Dropdown({
	Title = "Skin",
	Values = skinLabels,
	Default = skinLabels[1],
	Search = true,
	Callback = function(value)
		for _, entry in ipairs(skinEntries) do
			if entry.label == value then selectedSkin = entry break end
		end
		if skinInfo then pcall(function() skinInfo:SetText(skinInfoText()) end) end
	end,
})

-- Live filter: rebuilds the dropdown list from what is typed. Only labels are
-- matched, so the selection still points at a real catalog entry.
SkinSection:Input({
	Title = "Filter skins",
	Desc = "Type part of a weapon or skin name",
	Placeholder = "katana, blood, …",
	Live = true,
	MaxLength = 40,
	Callback = function(text)
		text = string.lower(text or "")
		local list = {}
		for _, entry in ipairs(skinEntries) do
			if text == "" or string.find(string.lower(entry.label), text, 1, true) then
				list[#list + 1] = entry.label
			end
		end
		if #list == 0 then
			list[1] = "(no skin matches)"
		end
		skinDropdown:Refresh(list)
		skinDropdown:Set(list[1], true)
	end,
})

local function refreshSkinInfo()
	if skinInfo then pcall(function() skinInfo:SetText(skinInfoText()) end) end
end
refreshSkinInfo()

local function applySkinLocally(entry)
	if not entry then return false, "no skin selected" end
	local force = ReplicatedStorage:FindFirstChild("ForceSelectShopItem")
	if force == nil or not force:IsA("BindableEvent") then
		return false, "ForceSelectShopItem is missing"
	end
	local ok, err = pcall(function()
		force:Fire("Weapon Skins", entry.weapon, entry.skin, true, true, 1, true)
	end)
	if ok then return true end
	return false, tostring(err)
end

SkinSection:Button({
	Title = "Apply skin (local shop path)",
	Desc = "Fires the game's own ForceSelectShopItem BindableEvent",
	Callback = function()
		if not selectedSkin then
			notify("Skin", "No catalog entry selected.", "Warning")
			return
		end
		Library:Dialog({
			Title = "Apply " .. selectedSkin.label,
			Content = "This fires the game's local shop signal. It may equip the skin or only play the preview. It does not call EquipWeapon directly. Continue?",
			Buttons = { "Apply", "Cancel" },
			Callback = function(index)
				if index ~= 1 then return end
				local ok, err = applySkinLocally(selectedSkin)
				notify("Skin", ok and ("Fired the local shop path for " .. selectedSkin.label)
					or ("Could not fire: " .. tostring(err)), ok and "Success" or "Error")
				refreshSkinInfo()
			end,
		})
	end,
})

SkinSection:Button({
	Title = "Copy EquipWeapon call",
	Desc = "RemoteFunction call; not fired here",
	Callback = function()
		if not selectedSkin then return end
		Library:Copy(string.format('ReplicatedStorage.EquipWeapon:InvokeServer("%s", "%s")',
			selectedSkin.weapon, selectedSkin.skin), "Equip call copied")
	end,
})

SkinSection:Button({
	Title = "Copy shop Fire call",
	Desc = "The seven arguments InitialWeapon uses",
	Callback = function()
		if not selectedSkin then return end
		Library:Copy(string.format('ReplicatedStorage.ForceSelectShopItem:Fire("Weapon Skins", "%s", "%s", true, true, 1, true)',
			selectedSkin.weapon, selectedSkin.skin), "Shop call copied")
	end,
})

local SkinData = Skins:Section({ Title = "Dump facts" })
SkinData:Label(string.format("catalog root: %s\ncatalog: %d skins\nEquipWeapon: %s\nForceSelectShopItem: %s",
	skinCatalog and skinCatalog:GetFullName() or "missing", #skinEntries,
	ReplicatedStorage:FindFirstChild("EquipWeapon") and "present" or "missing",
	ReplicatedStorage:FindFirstChild("ForceSelectShopItem") and "present" or "missing"),
	{ Wrapped = true, Height = 62 })
SkinData:Label("Skin changes are client-side until the game accepts the path. Test in a private server.",
	{ TextSize = 10, Wrapped = true })

task.spawn(function()
	while not unloaded do
		refreshSkinInfo()
		task.wait(2)
	end
end)

-- ── money tab ──────────────────────────────────────────────────────────────
-- The dump found no collect remote: the game pays on kills through ExpConnection.
-- This tab only reads the balance and shows the rate; it does not invent a loop.
local Money = Window:Tab({ Title = "Money", Icon = "star" })
local moneyState = { startedAt = os.clock(), startYen = nil }

local function moneyLines()
	local stats = LocalPlayer:FindFirstChild("leaderstats")
	local yen = readNumber(stats, "YEN")
	if moneyState.startYen == nil then moneyState.startYen = yen end
	local elapsed = math.max(os.clock() - moneyState.startedAt, 1)
	local rate = (moneyState.startYen and yen) and ((yen - moneyState.startYen) / elapsed * 60) or 0
	local lines = {
		string.format("balance   ¥%s", fmt(yen)),
		string.format("souls     %s", fmt(readNumber(stats, "SOULS"))),
		string.format("glory     %s", fmt(readNumber(stats, "Glory"))),
		string.format("shards    %s", fmt(readNumber(stats, "Shards"))),
		string.format("rate      %+.1f per minute", rate),
	}
	local exp = ReplicatedStorage:FindFirstChild("ExpConnection")
	lines[#lines + 1] = "payout    " .. (exp and "ExpConnection (kill-driven)" or "ExpConnection not found")
	lines[#lines + 1] = "No collect remote was found; auto money is not built."
	return table.concat(lines, "\n")
end

local MoneySection = Money:Section({ Title = "Balance" })
local moneyLabel = MoneySection:Label("reading…", { Wrapped = true, Height = 112 })
MoneySection:Label("Read-only. Kills are the payout source in this game.", { TextSize = 10 })
MoneySection:Button({
	Title = "Copy money info",
	Desc = "Balance, rate and payout source",
	Callback = function()
		Library:Copy(moneyLines(), "Money info copied")
	end,
})

task.spawn(function()
	while not unloaded do
		local ok, text = pcall(moneyLines)
		if ok and moneyLabel then
			pcall(function() moneyLabel:SetText(text) end)
		end
		task.wait(2)
	end
end)

-- ── misc tab ───────────────────────────────────────────────────────────────
local Misc = Window:Tab({ Title = "Misc", Icon = "misc" })

local antiAfk = false
LocalPlayer.Idled:Connect(function()
	if antiAfk then
		pcall(function()
			local virtualUser = game:GetService("VirtualUser")
			virtualUser:CaptureController()
			virtualUser:ClickButton2(Vector2.new())
		end)
	end
end)

local Utility = Misc:Section({ Title = "Utility" })
Utility:Toggle({
	Title = "Anti-AFK",
	Desc = "Keeps you in the server when you idle",
	Default = false,
	Callback = function(state)
		antiAfk = state
	end,
})
Utility:Toggle({
	Title = "Keybind list",
	Default = false,
	Callback = function(state)
		Library:SetKeybindList(state)
	end,
})
-- "Always" fires once on press, so this is a plain hotkey, not a toggle.
Utility:Keybind({
	Title = "Unload key",
	Desc = "Press to remove the menu",
	Default = Enum.KeyCode.End,
	Mode = "Always",
	Callback = function()
		Library:Unload()
	end,
})

local Session = Misc:Section({ Title = "Session" })
Session:Button({
	Title = "Rejoin",
	Desc = "Reconnect; set ZOSAMURAI_MENU_URL to have the menu come back",
	Callback = function()
		-- This file is pasted, not hosted, so it has no URL of its own. Queueing
		-- only makes sense when the user uploaded it and set the variable.
		local menuURL = env.ZOSAMURAI_MENU_URL
		local queue = queue_on_teleport or (syn and syn.queue_on_teleport)
		if menuURL and queue then
			if not pcall(queue, 'loadstring(game:HttpGet("' .. menuURL .. '"))()') then
				notify("Rejoin", "Could not queue the menu, so it will not return.", "Warning")
			end
		end
		local ok = pcall(function()
			TeleportService:Teleport(game.PlaceId, LocalPlayer)
		end)
		if not ok then
			notify("Rejoin", "Teleport failed, try again in a moment.", "Error")
		end
	end,
})
Session:Button({
	Title = "Unload menu",
	Desc = "Remove the UI and restore lighting",
	Style = "Danger",
	Callback = function()
		Library:Unload()
	end,
})

Library:OnUnload(function()
	unloaded = true
	esp.on = false
	espDropAll()
	fullbright(false)
end)

notify("Zo Samurai", "Menu loaded. Right Shift toggles it.", "Success")
