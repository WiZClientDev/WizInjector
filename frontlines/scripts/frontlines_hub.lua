--[[
	FRONTLINES HUB  -  frontlines_hub.lua

	One menu for everything we built:
	  Visuals  - ESP on the real soldier models, teams from the game's own table,
	             2D box and snap line, and the name the game writes on its marker
	  Aim      - mouse aim that turns the real aim (mousemoverel), camera aim as
	             a fallback, silent aim when the executor can run code in the
	             game's Actor, rapid fire, no spread, no recoil (agent only)
	  Movement - real fly (velocity on the game's own soldier body), mouse spin,
	             high jump, speed, bunnyhop, freecam
	  Dump     - runs frontlines_dump.lua and the short feature probe

	The interface is Voodoo 1.10.0 (this repo's voodoo/scripts/Voodoo.lua), and
	the menu is called Voodo Frontlines. The calls follow the library README: Window:Tab,
	Tab:Section, then Toggle, Slider, Dropdown, Input, ColorPicker, Button,
	Label and Paragraph on the section. Every call is guarded, so one missing
	method cannot leave an empty page behind.

	Two facts from the dumps drive the design:
	  1. Player.Character in this game is a StarterCharacter with a root and a
	     Humanoid; the soldier you fight is a separate Workspace model called
	     "soldier_model" (26 parts).
	  2. Player.Team is nil, but the game's own client state has the real
	     team numbers: globals.cli_teams[id] (0 = lobby, 1 and 2 = the two
	     sides) with globals.cli_names[id] and cli_state.id. A body with a
	     different number is an enemy, the same number is your team, and no
	     number stays PLAYER. Appearance is only the fallback.
	  3. The shot is spawned on the client, not fired along the camera, so
	     moving Camera.CFrame does not move the bullet. Silent aim replaces
	     the velocity at exe_set_t.FPV_SOL_BULLET_SPAWN instead.
]]

-- The library is this repo's own voodoo/scripts/Voodoo.lua. The next two
-- addresses are the same file on GitHub and jsDelivr, the last one is the
-- older VoodoRobloxStuff copy of a published library.
local BASE = "https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/voodoo/scripts"
local MIRROR = "https://cdn.jsdelivr.net/gh/WiZClientDev/WizInjector@main/voodoo/scripts"
local FALLBACK = "https://raw.githubusercontent.com/WiZClientDev/VodoRobloxStuff/main/Voodoo"
local env = (type(getgenv) == "function" and getgenv()) or _G

--==========================================================================
-- library
--==========================================================================
local REQUIRED = "1.10.0"

local function loadLibrary()
	-- A cache from an older build has the old API and would fail halfway through
	-- the menu, so only this version counts. Anything else goes to the download.
	local cached = env.Voodoo
	if type(cached) == "table" and type(cached.Window) == "function"
		and tostring(cached.Version) == REQUIRED then
		return cached
	end
	-- Voodoo 1.8.0 and later start their own loader before they build, and that
	-- loader returns nothing useful. This mark builds the file directly, so the
	-- chunk returns the library table (see voodoo/README.md).
	local ok, result = pcall(function()
		local source
		local lastError
		-- A local copy wins, so a library fix can be tested before the published
		-- file catches up. Without one, the download runs as before.
		if type(readfile) == "function" then
			local okLocal, text = pcall(readfile, "scripts/Voodoo.lua")
			if okLocal and type(text) == "string" and #text > 100000
				and string.find(text, "Voodoo", 1, true)
				and string.find(text, "easingStyle", 1, true) then
				source = text
			end
		end
		for _, base in ipairs({ BASE, MIRROR, FALLBACK }) do
			if source then break end
			local got, body = pcall(function() return game:HttpGet(base .. "/Voodoo.lua") end)
			if got and type(body) == "string" and #body > 1024 and body:sub(1, 1) ~= "<" then
				source = body
				break
			end
			lastError = got and ("the answer was not a script: " .. tostring(body):sub(1, 40)) or body
		end
		if not source then error("the download failed: " .. tostring(lastError), 0) end
		local chunk = loadstring(source)
		if not chunk then error("the downloaded file did not compile", 0) end
		local previous = env.VoodooSkipLoader
		env.VoodooSkipLoader = true
		local ran, library = pcall(chunk)
		env.VoodooSkipLoader = previous
		if not ran then error(library, 0) end
		return library
	end)
	if ok and type(result) == "table" and type(result.Window) == "function" then
		if tostring(result.Version) ~= REQUIRED then
			print("[frontlines] Voodoo " .. tostring(result.Version) .. " is not " .. REQUIRED
				.. ": the menu may miss methods. raw.githubusercontent.com caches for a few minutes, so rerun after a short wait")
		end
		env.Voodoo = result
		return result
	end
	print("[frontlines] Voodoo failed: " .. tostring(result))
	pcall(function()
		local gui = Instance.new("ScreenGui")
		gui.Name = "FrontlinesLoadError"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromOffset(560, 96)
		label.Position = UDim2.new(0.5, -280, 0, 24)
		label.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
		label.BackgroundTransparency = 0.05
		label.BorderSizePixel = 0
		label.Font = Enum.Font.Gotham
		label.TextSize = 14
		label.TextWrapped = true
		label.TextColor3 = Color3.fromRGB(235, 235, 245)
		label.Text = "Voodoo did not load.\n" .. tostring(result)
			.. "\nOpen the URL in a browser, then run this script again."
		label.Parent = gui
		gui.Parent = (type(gethui) == "function" and select(2, pcall(gethui))) or game:GetService("CoreGui")
		task.delay(15, function() pcall(function() gui:Destroy() end) end)
	end)
	return nil
end

local Library = loadLibrary()
if not Library then return end

--==========================================================================
-- config
--==========================================================================
local CFG = {
	-- visuals
	esp = true,
	teamCheck = true,
	markerTeams = true, -- the game's own friendly/enemy billboard on a soldier
	allEnemies = false,
	teamSig = "",
	maxDistance = 1500,
	highlight = true,
	showName = true,
	showDistance = true,
	box = true,            -- 2D box drawn with Drawing, when the executor has it
	snapline = true,       -- line from the bottom of the screen to the box
	markerNames = true,    -- the game's marker carries the real player name
	enemyColor = Color3.fromRGB(255, 65, 65),
	friendColor = Color3.fromRGB(70, 200, 255),
	unknownColor = Color3.fromRGB(235, 200, 90),

	-- aim
	aim = true,
	silentAim = true,   -- rewrite the bullet at spawn instead of turning the view
	aimMode = "Mouse",  -- Mouse: mousemoverel turns the real aim; Camera: writes the view only
	noSpread = true,    -- agent only: zero the live spread table inside the Actor VM
	noRecoil = true,    -- agent only: zero the live recoil table inside the Actor VM
	aimAngle = 18,        -- degrees from the crosshair
	aimSmooth = 0.35,
	aimPart = "Head",
	aimWallCheck = false,
	aimPredict = 0,
	aimMaxDistance = 900,

	-- gun
	rapidFire = false,  -- click again while fire is held; 50 ms was proven in game
	rapidGap = 50,      -- milliseconds between clicks

	-- movement
	fly = false,
	flySpeed = 60,
	freecam = false,
	freecamSpeed = 60,
	highJump = false,
	jumpHeight = 120,
	speed = false,
	speedValue = 55,
	baseWalk = 16,
	bhop = false,
	spin = false,
	spinSpeed = 720,    -- degrees per second for Spin (mouse turn)

	-- dump
	dumpPath = "frontlines/scripts/frontlines_dump.lua",
	dumpSeconds = 60,
	quiet = true,
}
env.FRONTLINES_HUB = CFG

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Workspace = workspace

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then return end
local Camera = Workspace.CurrentCamera
-- The game can replace workspace.CurrentCamera (respawn, match change). The 2D
-- box used the camera from load time, so a replaced camera drew the boxes off
-- the bodies while the Highlight and the tag (3D objects) stayed right.
local function getCamera()
	local live = Workspace.CurrentCamera
	if live then Camera = live end
	return live or Camera
end

local function notify(title, content, kind)
	pcall(function()
		Library:Notify({ Title = title, Content = tostring(content), Type = kind or "Info", Duration = 4 })
	end)
end

local function clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

-- Vector3.zero is missing from some executors and from the test mocks.
local ZERO = (Vector3.zero) or Vector3.new(0, 0, 0)

local function dot(a, b)
	if type(a.Dot) == "function" then return a:Dot(b) end
	return (a.X * b.X) + (a.Y * b.Y) + (a.Z * b.Z)
end

--==========================================================================
-- bodies: the real render targets
--==========================================================================
local bodies = {}          -- model -> entry
local bodyList = {}
local bodyAt = -100

local function isSoldier(model)
	if not model or model.ClassName ~= "Model" then return false end
	local name = string.lower(tostring(model.Name))
	if string.find(name, "soldier", 1, true) then return true end
	return model:FindFirstChild("TPVBodyVanillaTorso") ~= nil
end

local function scanBodies()
	if os.clock() - bodyAt < 0.25 then return bodyList end
	bodyAt = os.clock()
	bodyList = {}
	local ok, children = pcall(function() return Workspace:GetChildren() end)
	if ok and type(children) == "table" then
		for _, child in ipairs(children) do
			if isSoldier(child) then bodyList[#bodyList + 1] = child end
		end
	end
	return bodyList
end

local function headOf(model)
	local best = nil
	local ok, parts = pcall(function() return model:GetChildren() end)
	if ok and type(parts) == "table" then
		for _, part in ipairs(parts) do
			if part:IsA("BasePart") then
				local name = string.lower(tostring(part.Name))
				if string.find(name, "head", 1, true) then return part end
				if not best then best = part end
			end
		end
	end
	return best
end

local function torsoOf(model)
	local ok, found = pcall(function() return model:FindFirstChild("TPVBodyVanillaTorso") end)
	if ok and found then return found end
	return headOf(model)
end

-- Where the visible soldier is. The TPVBodyVanilla parts stay in a rest cluster
-- on the root (root + 0.3 .. root + 7.2; the root cube reaches root - 1.5): the
-- game poses the visible body with joint transforms, not with those CFrames.
-- Measured on screen in two live matches: the body wraps the root, from root +
-- 2.4 at the head top down to root - 3.5 at the boots, about 4.2 studs wide.
-- Box, tag, distance and aim use these points, not the rest-pose parts.
local BODY_TOP, BODY_BOTTOM, BODY_HALF = 2.4, -3.5, 2.1
local BODY_HEAD, BODY_CHEST = 1.6, -0.4

local function rootOf(model)
	if not model then return nil end
	local root = model.PrimaryPart
	if not (root and root:IsA("BasePart")) then
		local ok, found = pcall(function() return model:FindFirstChild("HumanoidRootPart") end)
		root = ok and found or nil
	end
	if root and root:IsA("BasePart") then return root end
	return nil
end

local function bodyPoint(model, height)
	local root = rootOf(model)
	if not root then return nil end
	local up = root.CFrame.UpVector
	if up.Y < 0.5 then up = Vector3.new(0, 1, 0) end
	-- Parent points at the root: callers test a target with .Parent like a Part.
	return { Position = root.Position + up * height, Parent = root }
end

local function bodyBox(model)
	local root = rootOf(model)
	if not root then return nil end
	local base = root.Position
	return base + Vector3.new(0, BODY_TOP, 0), base + Vector3.new(0, BODY_BOTTOM, 0)
end

--==========================================================================
-- native combat state
--==========================================================================
-- Player.Team is nil in this game. Its client keeps the real tables in the game
-- environment: globals.cli_names[id], globals.cli_teams[id] (0 = lobby, 1 and 2
-- = the two sides), globals.cli_state.id and globals.soldier_models[id]. A team
-- number is proof; appearance never was.
local NATIVE = { g = nil, at = 0 }

local function nativeGlobals()
	local clock = os.clock()
	if NATIVE.g and clock - NATIVE.at < 2 then return NATIVE.g end
	NATIVE.at = clock
	if type(getrenv) ~= "function" then return nil end
	local ok, renv = pcall(getrenv)
	if not ok or type(renv) ~= "table" then return nil end
	local envG = renv._G
	local g = type(envG) == "table" and envG.globals or nil
	if type(g) ~= "table" or type(g.cli_teams) ~= "table" then
		NATIVE.g = nil
		return nil
	end
	NATIVE.g = g
	return g
end

-- Read the game's own team number for every body we track. Returns our team, or
-- nil when the game has not filled its tables yet.
local function nativeSide()
	-- The agent inside the game's Actor publishes the real teams as attributes.
	-- Attributes are DataModel state, so both VMs see the same values.
	local mine = workspace.GetAttribute and workspace:GetAttribute("FL_MYTEAM") or nil
	if type(mine) == "number" and mine > 0 then
		local synced = 0
		for model, entry in pairs(bodies) do
			local team = model.GetAttribute and model:GetAttribute("FL_TEAM") or nil
			entry.team = type(team) == "number" and team or nil
			entry.native = entry.team and ((entry.team == mine) and "friendly" or "enemy") or nil
			if entry.team then synced = synced + 1 end
		end
		if synced > 0 then return mine end
	end
	local g = nativeGlobals()
	if not g then return nil end
	local teams, names = g.cli_teams, g.cli_names
	local state = g.cli_state
	local localId = type(state) == "table" and state.id or nil
	local mine = localId and teams[localId] or nil
	if type(mine) ~= "number" or mine <= 0 then mine = nil end
	local byModel = {}
	if type(g.soldier_models) == "table" then
		for id, model in pairs(g.soldier_models) do byModel[model] = id end
	end
	local synced = 0
	for model, entry in pairs(bodies) do
		local id = byModel[model] or entry.id
		local team = id and teams[id] or nil
		entry.id = id
		if type(team) == "number" and team > 0 then
			entry.team = team
			entry.name = id and names and names[id] or entry.name
		end
		if mine and entry.team then
			entry.native = (entry.team == mine) and "friendly" or "enemy"
			synced = synced + 1
		else
			entry.native = nil
		end
	end
	if mine and synced == 0 then return nil end
	return mine
end

--==========================================================================
-- ACTOR AGENT
--==========================================================================
-- The game runs its combat code inside the Actor
-- Players.LocalPlayer.PlayerScripts.frontlines_client_actor. That Actor has its
-- own Lua VM, and only there does getrenv()._G hold globals.sol_teams,
-- soldier_models, soldiers_alive and append_exe_set. The dump proved that the
-- normal script environment sees only its own _G keys. So the agent runs inside
-- the Actor and publishes the teams as attributes, and keeps the gun honest
-- there: no spread, no recoil, and the bullet turned at spawn.
local AGENT = [==[
-- FRONTLINES agent: runs inside the game's client Actor, the only place where
-- the game's own _G (globals.sol_teams, soldier_models, append_exe_set) exists.
-- It publishes what it finds as Instance attributes, so the menu can read them
-- from the normal script environment.
local genv = (getgenv and getgenv()) or {}
local env = getrenv and getrenv()._G or nil
if type(env) ~= "table" then
	workspace:SetAttribute("FL_AGENT", "no game environment")
	return
end
local globals = env.globals
if type(globals) ~= "table" then
	workspace:SetAttribute("FL_AGENT", "no globals yet")
	return
end
-- One set of loops per Actor VM. A second start (the button pressed again)
-- would otherwise add another Heartbeat writer and another 0.25 s loop.
if env.__FL_AGENT_RUNNING then
	workspace:SetAttribute("FL_AGENT", "on")
	workspace:SetAttribute("FL_AGENT_AT", os.clock())
	return
end
env.__FL_AGENT_RUNNING = true

local function teamOf()
	local teams = globals.sol_teams or globals.cli_teams
	local state = globals.cli_state
	if type(teams) ~= "table" or type(state) ~= "table" then return nil end
	local id = state.fpv_sol_id
	if id == nil or id == 0 then id = state.id end
	local team = id and teams[id] or nil
	if type(team) == "number" and team > 0 then return team end
	return nil
end

local function headOf(model)
	if not model then return nil end
	local head = model:FindFirstChild("Head") or model:FindFirstChild("TPVBodyVanillaHead") or model.PrimaryPart
	return head
end

local function isVector(value)
	local kind = type(value)
	if type(typeof) == "function" then kind = typeof(value) end
	return kind == "Vector3"
end

-- The visible head is at root + 1.6 studs; the TPV head part sits at root +
-- 6.5 in the rest cluster, so aim from the root when the body has one.
local function aimPointOf(model)
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
	if root then return { Position = root.Position + Vector3.new(0, 1.6, 0) } end
	return headOf(model)
end

local function closestEnemy(origin)
	local teams = globals.sol_teams or globals.cli_teams
	local models = globals.soldier_models
	local alive = globals.soldiers_alive
	local spawned = globals.soldiers_spawned
	local mine = teamOf()
	if type(teams) ~= "table" or type(models) ~= "table" then return nil end
	local camera = workspace.CurrentCamera
	local look = camera and camera.CFrame.LookVector or nil
	local best, bestDistance = nil, math.huge
	for id, model in pairs(models) do
		local team = teams[id]
		local isAlive = (alive == nil) or (alive[id] ~= false)
		local isSpawned = (spawned == nil) or (spawned[id] ~= false)
		if team ~= mine and isAlive and isSpawned and model and model.Parent then
			local head = aimPointOf(model)
			if head then
				local delta = head.Position - origin
				local distance = delta.Magnitude
				if distance > 3 and distance < bestDistance then
					if not look or distance < 0.01 or look:Dot(delta.Unit) > 0.45 then
						best, bestDistance = head, distance
					end
				end
			end
		end
	end
	return best
end

local function publish()
	local teams = globals.sol_teams or globals.cli_teams
	local models = globals.soldier_models
	local alive = globals.soldiers_alive
	local names = globals.cli_names
	local mine = teamOf()
	if type(teams) == "table" and type(models) == "table" then
		for id, model in pairs(models) do
			if model and model.Parent then
				local team = teams[id]
				pcall(function()
					if type(team) == "number" then model:SetAttribute("FL_TEAM", team) end
					if type(names) == "table" and type(names[id]) == "string" then
						model:SetAttribute("FL_NAME", names[id])
					end
				end)
			end
		end
	end
	if mine then workspace:SetAttribute("FL_MYTEAM", mine) end
	workspace:SetAttribute("FL_AGENT", "on")
	-- Heartbeat: the menu only trusts "ready" while this keeps moving.
	workspace:SetAttribute("FL_AGENT_AT", os.clock())
end

-- No spread and no recoil: the game reads these tables on every shot. Writing a
-- value, not hooking, so there is nothing to trip the tick check.
local function gunMods()
	if workspace:GetAttribute("FL_NOSPREAD") ~= false then
		local spread = globals.fpv_sol_spread
		if type(spread) == "table" then
			spread.spread = 0
		else
			globals.fpv_sol_spread = { spread = 0 }
		end
	end
	if workspace:GetAttribute("FL_NORECOIL") ~= false then
		local recoil = globals.fpv_sol_recoil
		if type(recoil) == "table" then recoil.attitude_delta = Vector3.new(0, 0, 0) end
	end
end

-- Silent aim: replace the bullet spawn inside the game's own execution map. It
-- is a plain table entry, not a metamethod hook, so the net string order and the
-- VM stay untouched. This is the method in the public Frontlines scripts.
local function installSilent()
	local funcs = env.exe_func_t
	local key = funcs and funcs.SPAWN_FPV_SOL_BULLET
	if key == nil then return "no SPAWN_FPV_SOL_BULLET" end
	local getter = getupvalues or (debug and debug.getupvalues)
	if type(getter) ~= "function" then return "no debug.getupvalues" end
	local ok, upvalues = pcall(getter, env.append_exe_set)
	local map = ok and type(upvalues) == "table" and upvalues[1] or nil
	if type(map) ~= "table" then return "no execution map" end
	local original = map[key]
	if type(original) ~= "function" then return "spawn is not a function" end
	-- A match restart rebuilds this table, so the wrapper has to go back in.
	if original == genv.FL_SILENT_WRAPPER then return "ready" end
	map[key] = function(bulletId, bulletType, origin, velocity, ...)
		if workspace:GetAttribute("FL_SILENT") ~= false and isVector(origin) and isVector(velocity) then
			pcall(function()
				local target = closestEnemy(origin)
				if target then
					local direction = target.Position - origin
					if direction.Magnitude > 0.05 then
						genv.FL_SILENT_HITS = (genv.FL_SILENT_HITS or 0) + 1
						velocity = direction.Unit * velocity.Magnitude
					end
				end
			end)
		end
		return original(bulletId, bulletType, origin, velocity, ...)
	end
	genv.FL_SILENT_WRAPPER = map[key]
	return "ready"
end

workspace:SetAttribute("FL_AIMSTATE", tostring(installSilent()))
publish()
-- The game's spread step recomputes fpv_sol_spread.spread at 60 Hz, and recoil
-- writes attitude_delta on every shot. A 0.25 s write loses both races, so the
-- gun knobs are written once per frame instead.
pcall(function()
	game:GetService("RunService").Heartbeat:Connect(function()
		pcall(gunMods)
	end)
end)
task.spawn(function()
	while true do
		pcall(function()
			workspace:SetAttribute("FL_AIMSTATE", tostring(installSilent()))
			publish()
			gunMods()
			workspace:SetAttribute("FL_SILENT_HITS", genv.FL_SILENT_HITS or 0)
		end)
		task.wait(0.25)
	end
end)
]==]

local agentState = { ok = false, via = nil, err = nil }

local function agentAttr(name)
	local ok, value = pcall(function() return workspace:GetAttribute(name) end)
	return ok and value or nil
end

local function runAgent()
	local clock = os.clock()
	if agentState.launched and (clock - (agentState.at or 0)) < 10 then return agentState.ok end
	agentState.launched, agentState.at = true, clock
	local scripts = LocalPlayer:FindFirstChild("PlayerScripts")
	local actor = scripts and scripts:FindFirstChild("frontlines_client_actor")
	if type(run_on_actor) == "function" and actor then
		local ok, err = pcall(run_on_actor, actor, AGENT)
		if ok then
			agentState.ok, agentState.via = true, "run_on_actor"
			return true
		end
		agentState.err = tostring(err)
	end
	if type(run_on_thread) == "function" and type(getactorthreads) == "function" then
		local okThreads, threads = pcall(getactorthreads)
		local thread = okThreads and type(threads) == "table" and threads[1] or nil
		if okThreads and type(threads) == "table" and #threads > 0 then
			-- Thread 1 is not always the combat Actor: try each until one takes
			-- the chunk. Every agent writes the same attributes, so a second
			-- start in another Actor is harmless.
			for index = 1, math.min(#threads, 12) do
				local ok, err = pcall(run_on_thread, threads[index], AGENT)
				if ok then
					agentState.ok, agentState.via = true, "run_on_thread#" .. index
					return true
				end
				agentState.err = tostring(err)
			end
		elseif not agentState.err then
			agentState.err = "getactorthreads gave no thread"
		end
	end
	if not agentState.err then
		agentState.err = "this executor has no run_on_actor or run_on_thread"
	end
	return false
end

local agentCache = { at = -1, aim = nil, myTeam = nil, hits = 0, live = false }

-- One attribute read per 0.25 s instead of one per render frame: aimTick runs
-- at frame rate and a pcall plus GetAttribute there is pure heat.
local function agentInfo()
	local clock = os.clock()
	if clock - agentCache.at < 0.25 then return agentCache end
	agentCache.at = clock
	local stamp = agentAttr("FL_AGENT_AT")
	if stamp ~= agentCache.stamp then
		agentCache.stamp = stamp
		agentCache.stampAt = clock
	end
	agentCache.aim = agentAttr("FL_AIMSTATE")
	agentCache.myTeam = agentAttr("FL_MYTEAM")
	agentCache.hits = tonumber(agentAttr("FL_SILENT_HITS")) or 0
	agentCache.live = agentCache.stamp ~= nil and agentCache.stampAt ~= nil
		and (clock - agentCache.stampAt) < 3
	return agentCache
end

-- Silent aim only counts when the agent reports the spawn wrapper in place
-- and its heartbeat is younger than 3 s.
local function agentAiming()
	if CFG.silentAim == false then return false end
	local info = agentInfo()
	return info.aim == "ready" and info.live == true
end

local function aimState()
	return tostring(agentAttr("FL_AIMSTATE") or (agentState.ok and "starting" or agentState.err or "off"))
end

local function applyGunKnobs()
	pcall(function()
		workspace:SetAttribute("FL_NOSPREAD", CFG.noSpread == true)
		workspace:SetAttribute("FL_NORECOIL", CFG.noRecoil == true)
		workspace:SetAttribute("FL_SILENT", CFG.silentAim == true)
	end)
end

-- Only the jump block of FrontlinesConfigurations is read live by the client:
-- fpv_sol_movement_core reads SoldierMovement.jump.max_height.Value on every
-- jump, so High jump takes effect at once. The gun numbers under ArsenalData
-- are copied once into the Actor's own _G.arsenal_data when
-- framework_shared.packages.arsenal_data loads at join, and a shot uses those
-- copies (zeroing 40 spread values live changed nothing), so No spread and No
-- recoil stay agent-only. Every value this writes is restored.
local cfgWatch = { inst = nil, value = nil }
local function configApply()
	local cfg = game:GetService("ReplicatedStorage"):FindFirstChild("FrontlinesConfigurations")
	if not cfg then return end
	local jump = cfg:FindFirstChild("SoldierMovement")
	jump = jump and jump:FindFirstChild("jump")
	local height = jump and jump:FindFirstChild("max_height")
	if height and height:IsA("NumberValue") then
		if CFG.highJump then
			if cfgWatch.inst ~= height then
				cfgWatch.inst, cfgWatch.value = height, height.Value
			end
			local want = clamp(tonumber(CFG.jumpHeight) or 120, 20, 1000)
			if height.Value ~= want then pcall(function() height.Value = want end) end
		elseif cfgWatch.inst then
			if cfgWatch.inst.Parent then
				pcall(function() cfgWatch.inst.Value = cfgWatch.value end)
			end
			cfgWatch.inst, cfgWatch.value = nil, nil
		end
	end
end
local cfgAt = 0

-- Appearance signature: shirt/pants texture plus the accessory set. Read once
-- per body and cached; the join takes one pass over 26 parts.
local function signatureOf(model)
	local marks = {}
	local ok, all = pcall(function() return model:GetDescendants() end)
	if ok and type(all) == "table" then
		for _, node in ipairs(all) do
			local okClass, class = pcall(function() return node.ClassName end)
			if okClass and (class == "Shirt" or class == "Pants" or class == "ShirtGraphic") then
				local okTexture, texture = pcall(function() return node.Texture end)
				if okTexture and texture and tostring(texture) ~= "" then
					marks[#marks + 1] = class .. ":" .. tostring(texture)
				end
			elseif okClass and (class == "Accessory" or class == "Hat") then
				local okName, name = pcall(function() return node.Name end)
				if okName then marks[#marks + 1] = "acc:" .. tostring(name) end
			end
		end
	end
	if #marks == 0 then return nil end
	table.sort(marks)
	local joined = table.concat(marks, "|")
	-- FNV-1a, 32 bit: short enough to type into a box, stable across runs.
	local hash = 2166136261
	for index = 1, #joined do
		hash = (hash * 16777619) % 4294967296
		hash = (hash + string.byte(joined, index)) % 4294967296
	end
	return string.format("%08x", hash)
end

local function entryOf(model)
	local entry = bodies[model]
	if entry then return entry end
	entry = { model = model }
	entry.head = headOf(model)
	entry.torso = torsoOf(model)
	entry.sig = signatureOf(model)
	local ok, highlight = pcall(function()
		local h = Instance.new("Highlight")
		h.Name = "FL_HUB_HL"
		h.FillColor = CFG.enemyColor
		h.FillTransparency = 0.7
		h.OutlineColor = CFG.enemyColor
		h.OutlineTransparency = 0
		h.Enabled = false
		pcall(function() h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop end)
		h.Adornee = model
		h.Parent = model
		return h
	end)
	entry.highlight = ok and highlight or nil

	local okTag, tag = pcall(function()
		local gui = Instance.new("BillboardGui")
		gui.Name = "FL_HUB_TAG"
		gui.Size = UDim2.fromOffset(170, 34)
		gui.StudsOffset = Vector3.new(0, 3.8, 0)
		gui.AlwaysOnTop = true
		gui.MaxDistance = CFG.maxDistance
		gui.Enabled = false
		gui.Parent = rootOf(model) or entry.head or model

		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Size = UDim2.new(1, 0, 0, 14)
		name.Font = Enum.Font.GothamBold
		name.TextSize = 12
		name.TextColor3 = CFG.unknownColor
		name.TextStrokeTransparency = 0.4
		name.Text = ""
		name.Parent = gui

		local dist = Instance.new("TextLabel")
		dist.BackgroundTransparency = 1
		dist.Position = UDim2.fromOffset(0, 15)
		dist.Size = UDim2.new(1, 0, 0, 12)
		dist.Font = Enum.Font.Code
		dist.TextSize = 11
		dist.TextColor3 = Color3.fromRGB(230, 230, 235)
		dist.Text = ""
		dist.Parent = gui
		return { gui = gui, name = name, dist = dist }
	end)
	entry.tag = okTag and tag or nil
	bodies[model] = entry
	return entry
end

-- The game marks its own soldiers: it clones a BillboardGui named
-- friendly_marker or enemy_gui onto them. That is an Instance, so it is
-- readable here without the Actor. The 14:05 dump proved it: four bodies wore
-- friendly_marker while every other team signal was dead.
local function markerOf(entry)
	local now = os.clock()
	if entry.markerAt and now - entry.markerAt < 2 then return entry.marker end
	entry.markerAt = now
	entry.marker, entry.markerName = nil, nil
	local ok, all = pcall(function() return entry.model:GetDescendants() end)
	if ok and type(all) == "table" then
		for _, node in ipairs(all) do
			local okClass, class = pcall(function() return node.ClassName end)
			if okClass and (class == "BillboardGui" or class == "SurfaceGui") then
				local okName, name = pcall(function() return node.Name end)
				local lower = string.lower(tostring(name or ""))
				local side = nil
				if string.find(lower, "friend", 1, true) then
					side = "friendly"
				elseif string.find(lower, "enemy", 1, true) then
					side = "enemy"
				end
				if side then
					entry.marker = side
					-- The marker carries the player's name in a text label: the
					-- 23:29 probe read name_label=AllaryNathan on friendly_marker.
					for _, child in ipairs(node:GetDescendants()) do
						if child:IsA("TextLabel") then
							local text = tostring(child.Text or "")
							if string.find(text, "%S") then
								entry.markerName = text
								break
							end
						end
					end
					break
				end
			end
		end
	end
	return entry.marker
end

local function paintEntry(entry, colour, label, distance)
	if entry.highlight then
		entry.highlight.Enabled = CFG.esp and CFG.highlight
		entry.highlight.FillColor = colour
		entry.highlight.OutlineColor = colour
	end
	if entry.tag then
		entry.tag.gui.Enabled = CFG.esp
		entry.tag.gui.MaxDistance = CFG.maxDistance
		entry.tag.name.Text = CFG.showName and label or ""
		entry.tag.name.TextColor3 = colour
		entry.tag.dist.Text = CFG.showDistance and string.format("%d studs", math.floor(distance)) or ""
	end
end

-- 2D box and snap line. A BillboardGui cannot draw a rectangle in screen
-- space, so the box uses the executor's Drawing API. Drawing is missing on some
-- executors: the highlight and the tag still work and nothing throws.
local draws = {}
local function newDrawing(kind)
	if type(Drawing) ~= "table" or type(Drawing.new) ~= "function" then return nil end
	local ok, object = pcall(Drawing.new, kind)
	return ok and object or nil
end
local function setProp(object, name, value)
	if object then pcall(function() object[name] = value end) end
end
local function slotOf(model)
	local slot = draws[model]
	if slot then return slot end
	slot = { box = newDrawing("Square"), line = newDrawing("Line") }
	setProp(slot.box, "Thickness", 1)
	setProp(slot.box, "Filled", false)
	setProp(slot.box, "Transparency", 0.15)
	setProp(slot.line, "Thickness", 1)
	setProp(slot.line, "Transparency", 0.25)
	draws[model] = slot
	return slot
end
local function hideDrawing(model)
	local slot = draws[model]
	if not slot then return end
	setProp(slot.box, "Visible", false)
	setProp(slot.line, "Visible", false)
end
local function boxCorners(model)
	local camera = getCamera()
	if not camera then return nil end
	-- Box around the visible body, not the rest-pose parts (see BODY_TOP).
	local top, bottom = bodyBox(model)
	if not top then return nil end
	-- Width along the camera's right vector: the body's own right vector is
	-- edge-on when the body faces the camera, which gave a zero-width box.
	local right = camera.CFrame.RightVector
	right = Vector3.new(right.X, 0, right.Z)
	if right.Magnitude < 0.01 then right = Vector3.new(1, 0, 0) else right = right.Unit end
	local minX, minY, maxX, maxY, seen = math.huge, math.huge, -math.huge, -math.huge, false
	for _, side in ipairs({ -BODY_HALF, BODY_HALF }) do
		for _, base in ipairs({ top, bottom }) do
			local corner = base + right * side
			local point = camera:WorldToViewportPoint(corner)
			if point.Z > 0 then
				seen = true
				if point.X < minX then minX = point.X end
				if point.Y < minY then minY = point.Y end
				if point.X > maxX then maxX = point.X end
				if point.Y > maxY then maxY = point.Y end
			end
		end
	end
	if not seen then return nil end
	if maxX - minX < 2 or maxY - minY < 2 then return nil end
	local vp = camera.ViewportSize
	if vp and (maxX - minX > vp.X * 1.5 or maxY - minY > vp.Y * 1.5) then return nil end
	return minX, minY, maxX, maxY
end
local function drawEntry(model, colour)
	if not (CFG.box or CFG.snapline) then
		hideDrawing(model)
		return
	end
	if type(Drawing) ~= "table" then return end
	local slot = slotOf(model)
	local x1, y1, x2, y2 = boxCorners(model)
	if not x1 then
		hideDrawing(model)
		return
	end
	local width, height = x2 - x1, y2 - y1
	setProp(slot.box, "Visible", CFG.box == true)
	setProp(slot.box, "Color", colour)
	setProp(slot.box, "Position", Vector2.new(x1, y1))
	setProp(slot.box, "Size", Vector2.new(width, height))
	local camera = getCamera()
	local vp = camera and camera.ViewportSize
	if CFG.snapline and vp then
		setProp(slot.line, "Visible", true)
		setProp(slot.line, "Color", colour)
		setProp(slot.line, "From", Vector2.new(vp.X / 2, vp.Y))
		setProp(slot.line, "To", Vector2.new(x1 + width / 2, y2))
	else
		setProp(slot.line, "Visible", false)
	end
end
local function freeDrawing(model)
	local slot = draws[model]
	if not slot then return end
	if slot.box then pcall(function() slot.box:Remove() end) end
	if slot.line then pcall(function() slot.line:Remove() end) end
	draws[model] = nil
end
local function clearDrawings()
	for model, slot in pairs(draws) do
		if slot.box then pcall(function() slot.box:Remove() end) end
		if slot.line then pcall(function() slot.line:Remove() end) end
		draws[model] = nil
	end
end

local function dropAll()
	clearDrawings()
	for model, entry in pairs(bodies) do
		if entry.highlight then pcall(function() entry.highlight:Destroy() end) end
		if entry.tag then pcall(function() entry.tag.gui:Destroy() end) end
		bodies[model] = nil
	end
	bodyList = {}
	bodyAt = -100
end

-- Local body: the model closest to our own root, or to the camera when the
-- character is a stub. All bodies at one spawn point make this a guess, and the
-- report says so; it only feeds the signature split.
local function localBody()
	-- The game clones fpv_humanoid only onto our own body: that is exact.
	for _, model in ipairs(scanBodies()) do
		local ok, hum = pcall(function() return model:FindFirstChild("fpv_humanoid") end)
		if ok and hum then return model end
	end
	local cam = getCamera()
	local point = cam and cam.CFrame.Position
	if not point then return nil end
	local best, bestDistance = nil, 12
	for _, model in ipairs(scanBodies()) do
		local at = rootOf(model) or torsoOf(model)
		if at then
			local distance = (at.Position - point).Magnitude
			if distance < bestDistance then best, bestDistance = model, distance end
		end
	end
	return best
end

-- Team side per signature. Strict: a manual signature, free-for-all, or exactly
-- two groups with at least two bodies each. Anything else stays unknown.
local function splitTeams()
	local map = {}
	local localModel = localBody()
	local localSig = nil
	if localModel then
		local entry = entryOf(localModel)
		localSig = entry.sig
	end
	if CFG.allEnemies then
		return map, "all-enemies", localSig
	end
	local override = string.lower(tostring(CFG.teamSig or ""))
	if override ~= "" then
		for _, model in ipairs(scanBodies()) do
			local entry = entryOf(model)
			if entry.sig then
				map[entry.sig] = (entry.sig == override) and "friendly" or "enemy"
			end
		end
		return map, "manual", localSig
	end
	local counts = {}
	for _, model in ipairs(scanBodies()) do
		local entry = entryOf(model)
		if entry.sig then counts[entry.sig] = (counts[entry.sig] or 0) + 1 end
	end
	local keys = {}
	for sig, count in pairs(counts) do
		if count >= 2 then keys[#keys + 1] = sig end
	end
	if #keys ~= 2 then return map, "none", localSig end
	table.sort(keys)
	local mine = localSig
	if mine ~= keys[1] and mine ~= keys[2] then
		-- No local body to anchor on: the larger group is not proof, so no claim.
		return map, "none", localSig
	end
	map[keys[1]] = (keys[1] == mine) and "friendly" or "enemy"
	map[keys[2]] = (keys[2] == mine) and "friendly" or "enemy"
	return map, "two-way", localSig
end

--==========================================================================
-- ESP
--==========================================================================
local espState = { count = 0, enemies = 0, unknown = 0, split = "none", localSig = nil }

local function updateESP()
	if not CFG.esp then
		if next(bodies) then dropAll() end
		espState.count, espState.enemies, espState.unknown = 0, 0, 0
		return
	end
	local list = scanBodies()
	local teams, source, localSig = splitTeams()
	espState.split, espState.localSig = source, localSig
	local mine = nativeSide()
	if mine then
		espState.split, espState.myTeam = "native", mine
	end
	-- Marker pass before the paint pass: the loop needs to know whether the
	-- game marked any body at all before it can call an unmarked body hostile.
	local localModel = localBody()
	local markerSignal = false
	if CFG.markerTeams then
		for _, model in ipairs(list) do
			local entry = entryOf(model)
			entry.marker = markerOf(entry)
			if entry.marker then markerSignal = true end
		end
		if markerSignal and not mine then espState.split = "marker" end
	end
	espState.count, espState.enemies, espState.unknown = 0, 0, 0
	local camera = getCamera()
	local camPos = camera and camera.CFrame.Position or Vector3.zero
	local seen = {}

	for _, model in ipairs(list) do
		local head = bodyPoint(model, BODY_HEAD) or headOf(model)
		if head and model.Parent then
			seen[model] = true
			local entry = entryOf(model)
			local distance = (head.Position - camPos).Magnitude
			local side = entry.native or (entry.sig and teams[entry.sig] or nil)
			if markerSignal then
				if entry.marker == "friendly" then
					side = "friendly"
				elseif entry.marker == "enemy" then
					side = "enemy"
				elseif side == nil and model ~= localModel then
					-- A marker exists in this match and this body has none. The game
					-- never marks your own body, so an unmarked body that is not yours
					-- is hostile. "Marker teams" turns this off.
					side = "enemy"
				end
			end
			local friendly = side == "friendly"
			local colour, label
			if friendly then
				colour, label = CFG.friendColor, "TEAM"
			elseif side == "enemy" then
				colour, label = CFG.enemyColor, "ENEMY"
			else
				colour, label = CFG.unknownColor, "PLAYER"
			end
			if CFG.markerNames and entry.marker and entry.markerName then
				label = entry.markerName
			end
			-- Your own body is never a target. A body skipped here (yourself, a
			-- teammate under Team check, or too far) must also lose the highlight
			-- and the tag, not keep the hidden defaults from entryOf.
			local skip = model == localModel or (friendly and CFG.teamCheck) or distance > CFG.maxDistance
			if skip then
				if entry.highlight then entry.highlight.Enabled = false end
				if entry.tag then entry.tag.gui.Enabled = false end
				hideDrawing(model)
			else
				paintEntry(entry, colour, label, distance)
				drawEntry(model, colour)
				espState.count = espState.count + 1
				if side == "enemy" then espState.enemies = espState.enemies + 1
				elseif side == nil then espState.unknown = espState.unknown + 1 end
			end
		end
	end

	for model, entry in pairs(bodies) do
		if not seen[model] or not model.Parent then
			if entry.highlight then pcall(function() entry.highlight:Destroy() end) end
			if entry.tag then pcall(function() entry.tag.gui:Destroy() end) end
			freeDrawing(model)
			bodies[model] = nil
		end
	end
end

--==========================================================================
-- AIM
--==========================================================================
local aim = { target = nil, at = 0, previousType = nil, name = nil, activeAt = nil }

--==========================================================================
-- SILENT AIM  (rewrite the bullet, not the view)
--==========================================================================
-- The game spawns the bullet on the client through exe_set with
-- exe_set_t.FPV_SOL_BULLET_SPAWN; the server simulates the velocity that
-- arrives. A camera write only moves the picture, so the direction is replaced
-- at the spawn call. Same method as the public Frontlines silent aim.
local silent = { ok = false, tried = false, on = CFG.silentAim, hits = 0, err = nil, event = nil }

local function installSilent()
	if silent.tried then return silent.ok end
	silent.tried = true
	if type(hookfunction) ~= "function" then
		silent.err = "hookfunction is not available"
		return false
	end
	if type(getrenv) ~= "function" then
		silent.err = "getrenv is not available"
		return false
	end
	local okEnv, renv = pcall(getrenv)
	if not okEnv or type(renv) ~= "table" then
		silent.err = "getrenv failed"
		return false
	end
	local envG = renv._G
	local exeSet = type(envG) == "table" and envG.exe_set or nil
	local exeSetT = type(envG) == "table" and envG.exe_set_t or nil
	if type(exeSet) ~= "function" or type(exeSetT) ~= "table" then
		silent.err = "exe_set / exe_set_t not found"
		return false
	end
	local spawnEvent = exeSetT.FPV_SOL_BULLET_SPAWN
	if spawnEvent == nil then
		silent.err = "FPV_SOL_BULLET_SPAWN is missing"
		return false
	end
	silent.event = spawnEvent
	local original
	local okHook, hooked = pcall(hookfunction, exeSet, function(event, ...)
		-- An executor that patches in place but returns nothing leaves no
		-- original to call: never throw inside the game's own dispatch.
		if type(original) ~= "function" then return end
		if event ~= spawnEvent then return original(event, ...) end
		local args = table.pack(...)
		local changed = false
		pcall(function()
			if not silent.on then return end
			local part = aim.target
			if not part or not part.Parent then return end
			local origin, velocity = args[3], args[4]
			local isOrigin = (type(typeof) == "function" and typeof(origin) == "Vector3") or type(origin) == "Vector3"
			local isSpeed = (type(typeof) == "function" and typeof(velocity) == "Vector3") or type(velocity) == "Vector3"
			if not (isOrigin and isSpeed) then return end
			local direction = part.Position - origin
			if direction.Magnitude < 0.05 then return end
			args[4] = direction.Unit * velocity.Magnitude
			changed = true
			silent.hits = silent.hits + 1
		end)
		if changed then return original(event, table.unpack(args, 1, args.n)) end
		return original(event, ...)
	end)
	original = hooked
	if not okHook or type(original) ~= "function" then
		silent.err = "hook failed: " .. tostring(original)
		return false
	end
	silent.ok = true
	return true
end

local function partOf(model)
	-- Aim points on the visible body: chest at root - 0.4, head at root + 1.6.
	if CFG.aimPart == "Torso" then
		local chest = bodyPoint(model, BODY_CHEST)
		if chest then return chest end
	end
	local head = bodyPoint(model, BODY_HEAD)
	if head then return head end
	return headOf(model) or torsoOf(model)
end

local function canSee(model, part)
	if not CFG.aimWallCheck then return true end
	local camera = getCamera()
	if not camera or type(RaycastParams) ~= "table" then return true end
	local ok, params = pcall(function() return RaycastParams.new() end)
	if not ok or not params then return true end
	pcall(function()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { LocalPlayer.Character }
	end)
	local origin = camera.CFrame.Position
	local hit = Workspace:Raycast(origin, part.Position - origin, params)
	if not hit then return true end
	return hit.Instance:IsDescendantOf(model)
end

local function acquire(camera)
	local origin = camera.CFrame.Position
	local look = camera.CFrame.LookVector
	local best, bestAngle = nil, CFG.aimAngle
	local bestModel = nil

	for _, model in ipairs(scanBodies()) do
		local entry = bodies[model]
		local part = partOf(model)
		-- Never lock a body the game itself says is on your side.
		if part and not (CFG.teamCheck and entry and entry.native == "friendly") then
			local distance = (part.Position - origin).Magnitude
			if distance > 2 and distance <= CFG.aimMaxDistance then
				local unit = (part.Position - origin).Unit
				local angle = math.deg(math.acos(clamp(dot(unit, look), -1, 1)))
				if angle <= bestAngle and canSee(model, part) then
					best, bestAngle, bestModel = part, angle, model
				end
			end
		end
	end
	return best, bestModel, bestAngle
end

local function releaseCamera()
	local camera = getCamera()
	if aim.previousType and camera then
		pcall(function() camera.CameraType = aim.previousType end)
	end
	aim.previousType = nil
	aim.target = nil
	aim.name = nil
end

-- Mouse aim. The gun fires along the real aim (sol_attitudes), which the mouse
-- turns; a camera write moves the picture only. mousemoverel turns the real
-- aim: measured in game at 0.2 degree per pixel at FOV 75 (hipfire) and 0.133
-- at FOV 50 (ADS), so k = 0.2 * FieldOfView / 75. The sub-pixel rest carries
-- to the next tick.
local aimMouse = { rx = 0, ry = 0 }

local function aimMouseTo(camera, part)
	if type(mousemoverel) ~= "function" then return false end
	local cp = camera.CFrame.Position
	local look = camera.CFrame.LookVector
	local dir = part.Position - cp
	if dir.Magnitude < 0.5 then return true end
	dir = dir.Unit
	local curYaw = math.atan2(look.X, -look.Z)
	local curPitch = math.asin(clamp(look.Y, -1, 1))
	local wantYaw = math.atan2(dir.X, -dir.Z)
	local wantPitch = math.asin(clamp(dir.Y, -1, 1))
	local errYaw = math.deg((wantYaw - curYaw + math.pi) % (2 * math.pi) - math.pi)
	local errPitch = math.deg(wantPitch - curPitch)
	local k = 0.2 * (tonumber(camera.FieldOfView) or 75) / 75
	if k < 0.02 then k = 0.02 end
	local frac = clamp(tonumber(CFG.aimSmooth) or 0.35, 0.05, 1)
	local stepYaw = clamp(errYaw * frac, -30, 30)
	local stepPitch = clamp(errPitch * frac, -30, 30)
	if math.abs(errYaw) < 0.35 then stepYaw = errYaw end
	if math.abs(errPitch) < 0.35 then stepPitch = errPitch end
	aimMouse.rx = aimMouse.rx + stepYaw / k
	aimMouse.ry = aimMouse.ry - stepPitch / k
	local ix = math.floor(aimMouse.rx + 0.5)
	local iy = math.floor(aimMouse.ry + 0.5)
	if ix == 0 and iy == 0 then return true end
	aimMouse.rx = aimMouse.rx - ix
	aimMouse.ry = aimMouse.ry - iy
	pcall(mousemoverel, ix, iy)
	return true
end

local function aimTick(dt)
	local camera = getCamera()
	if not camera then return end
	if not CFG.aim then
		if aim.previousType then releaseCamera() end
		aim.activeAt = nil
		return
	end

	local holding = false
	local okPressed, pressed = pcall(function()
		return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	end)
	if okPressed then holding = pressed end
	if not holding then
		if aim.previousType then releaseCamera() end
		aim.activeAt = nil
		return
	end

	local target, model, angle = acquire(camera)
	if not target then
		if aim.previousType then releaseCamera() end
		aim.activeAt = nil
		return
	end

	-- Keep the body we committed to unless another is clearly better.
	local now = os.clock()
	if aim.target and aim.name and aim.at and (now - aim.at) < 0.9 then
		local keep = false
		for _, other in ipairs(scanBodies()) do
			local part = partOf(other)
			if part and (part.Position - aim.target.Position).Magnitude < 2 then keep = true end
		end
		if keep and angle > 6 then
			local held = aim.target
			if held.Parent then target, model = held, aim.name end
		end
	end

	aim.target, aim.name, aim.at = target, model, now
	-- The bullet is rewritten at spawn: leave the camera to the game. Either
	-- the agent inside the Actor does it, or our own hook if this executor
	-- shares the game's environment.
	if CFG.silentAim ~= false and (agentAiming() or installSilent()) then return end

	-- Mouse mode (the default on Solara): turn the real aim with the mouse.
	if CFG.aimMode ~= "Camera" and type(mousemoverel) == "function" then
		aim.activeAt = now
		aimMouseTo(camera, target)
		return
	end

	local goal = CFrame.lookAt(camera.CFrame.Position, target.Position)
	local alpha = clamp(CFG.aimSmooth, 0.02, 1)
	if dt and dt > 0 then alpha = 1 - math.exp(-alpha * 12 * dt) end
	if not aim.previousType then
		local okType, camType = pcall(function() return camera.CameraType end)
		if okType and camType ~= Enum.CameraType.Scriptable then
			aim.previousType = camType
			pcall(function() camera.CameraType = Enum.CameraType.Scriptable end)
		end
	end
	camera.CFrame = camera.CFrame:Lerp(goal, alpha)
end

--==========================================================================
-- MOVEMENT
--==========================================================================
local fly = { body = nil, root = nil, hum = nil }

local function character()
	local char = LocalPlayer.Character
	if not char or not char.Parent then return nil, nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or (hum.Health or 1) <= 0 then return nil, nil end
	return char, hum
end

-- The old Fly put a BodyVelocity on LocalPlayer.Character, which in this game
-- is the 1x1x1 StarterCharacter stub: nothing moved. The body the game moves
-- is a soldier_model in workspace with a HumanoidRootPart and a Humanoid named
-- fpv_humanoid (that name is cloned only onto the local player's model). A
-- velocity written on that root every frame moves it. Live test: rose 10 studs,
-- stopped at the ceiling, held, moved sideways, landed with health 100.
local function flyBody()
	for _, model in ipairs(scanBodies()) do
		if model:FindFirstChild("fpv_humanoid") then return model end
	end
	return localBody()
end

local function stopFly()
	local hum = fly.hum
	if hum and hum.Parent then pcall(function() hum.PlatformStand = false end) end
	local root = fly.root
	if root and root.Parent then pcall(function() root.AssemblyLinearVelocity = ZERO end) end
	fly.body, fly.root, fly.hum = nil, nil, nil
end

local function startFly()
	local body = flyBody()
	local root = body and (body.PrimaryPart or body:FindFirstChild("HumanoidRootPart"))
	if not root then return false end
	stopFly()
	fly.body, fly.root = body, root
	fly.hum = body:FindFirstChildOfClass("Humanoid")
	if fly.hum then pcall(function() fly.hum.PlatformStand = true end) end
	return true
end

local function flyStep()
	if not CFG.fly then return end
	local camera = getCamera()
	local body, root = fly.body, fly.root
	if not body or not body.Parent or not root or not root.Parent then
		if not startFly() then return end
		body, root = fly.body, fly.root
	end
	local hum = fly.hum
	if hum and hum.Parent and not hum.PlatformStand then pcall(function() hum.PlatformStand = true end) end
	local direction = ZERO
	if camera then
		local look = camera.CFrame.LookVector
		local right = camera.CFrame.RightVector
		if UIS:IsKeyDown(Enum.KeyCode.W) then direction = direction + look end
		if UIS:IsKeyDown(Enum.KeyCode.S) then direction = direction - look end
		if UIS:IsKeyDown(Enum.KeyCode.D) then direction = direction + right end
		if UIS:IsKeyDown(Enum.KeyCode.A) then direction = direction - right end
	end
	if UIS:IsKeyDown(Enum.KeyCode.Space) then direction = direction + Vector3.new(0, 1, 0) end
	if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then direction = direction - Vector3.new(0, 1, 0) end
	local speed = clamp(tonumber(CFG.flySpeed) or 60, 5, 300)
	if direction.Magnitude > 0 then
		pcall(function() root.AssemblyLinearVelocity = direction.Unit * speed end)
	else
		-- Idle: a small lift cancels the measured 1.1 studs/s hover sag.
		pcall(function() root.AssemblyLinearVelocity = Vector3.new(0, 1.2, 0) end)
	end
end

local spin = { rx = 0 }

-- Freecam: the body stays where it is; the camera is held every frame from our
-- own CFrame (a write only when a key is down let the game snap it back).
-- Mouse look uses the same delta the game uses for the aim.
local freecam = { previous = nil, cf = nil }
local function stopFreecam()
	local camera = getCamera()
	if freecam.previous and camera then
		pcall(function() camera.CameraType = freecam.previous end)
	end
	freecam.previous = nil
	freecam.cf = nil
end
local function freecamTick(dt)
	if not CFG.freecam then
		if freecam.previous then stopFreecam() end
		return
	end
	local camera = getCamera()
	if not camera then return end
	if not freecam.previous then
		freecam.previous = camera.CameraType
		freecam.cf = camera.CFrame
		pcall(function() camera.CameraType = Enum.CameraType.Scriptable end)
	end
	local cf = freecam.cf or camera.CFrame
	local okDelta, delta = pcall(function() return UIS:GetMouseDelta() end)
	local dx, dy = 0, 0
	if okDelta and delta and type(delta) == "Vector3" then dx, dy = delta.X, delta.Y end
	if dx ~= 0 or dy ~= 0 then
		local k = 0.2 * (tonumber(camera.FieldOfView) or 75) / 75
		cf = cf * CFrame.Angles(0, -math.rad(dx * k), 0) * CFrame.Angles(-math.rad(dy * k), 0, 0)
	end
	local direction = ZERO
	local look = cf.LookVector
	local right = cf.RightVector
	if UIS:IsKeyDown(Enum.KeyCode.W) then direction = direction + look end
	if UIS:IsKeyDown(Enum.KeyCode.S) then direction = direction - look end
	if UIS:IsKeyDown(Enum.KeyCode.D) then direction = direction + right end
	if UIS:IsKeyDown(Enum.KeyCode.A) then direction = direction - right end
	if UIS:IsKeyDown(Enum.KeyCode.Space) then direction = direction + Vector3.new(0, 1, 0) end
	if UIS:IsKeyDown(Enum.KeyCode.LeftControl) then direction = direction - Vector3.new(0, 1, 0) end
	if direction.Magnitude > 0 then
		cf = cf + direction.Unit * (tonumber(CFG.freecamSpeed) or 60) * (dt or (1 / 60))
	end
	freecam.cf = cf
	camera.CFrame = cf
end

local function movementTick(dt)
	local step = dt or (1 / 60)
	flyStep()
	freecamTick(step)
	if CFG.speed then
		local _, hum = character()
		if hum and hum.WalkSpeed ~= CFG.speedValue then hum.WalkSpeed = CFG.speedValue end
	end
	if CFG.bhop then
		local body = flyBody()
		local hum = body and body:FindFirstChildOfClass("Humanoid")
		if hum and UIS:IsKeyDown(Enum.KeyCode.Space) and hum.FloorMaterial ~= Enum.Material.Air then
			hum.Jump = true
		end
	end
	if CFG.spin then
		-- Mouse spin: mousemoverel turns the real aim (0.2 deg/px at FOV 75),
		-- so the view and the model yaw (sol_attitudes.y) spin for real. The old
		-- root.CFrame write was overwritten by the game every step.
		if not (aim.activeAt and os.clock() - aim.activeAt < 0.12) and type(mousemoverel) == "function" then
			local camera = getCamera()
			local k = 0.2 * ((camera and tonumber(camera.FieldOfView)) or 75) / 75
			if k < 0.02 then k = 0.02 end
			local speed = clamp(tonumber(CFG.spinSpeed) or 720, 60, 3000)
			spin.rx = spin.rx + (speed * step) / k
			local n = math.floor(spin.rx + 0.5)
			spin.rx = spin.rx - n
			if n ~= 0 then pcall(mousemoverel, n, 0) end
		end
	end
end

--==========================================================================
-- DUMP
--==========================================================================
local dump = { running = false, stop = nil }

-- The dumper is 375 KB, so it is not pasted into the menu. The hub runs a
-- local copy when the executor has one, and downloads the published copy when
-- it does not. Every stage is reported: "nothing happened" is never an answer.
local DUMP_URLS = {
	"https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/frontlines/scripts/frontlines_dump.lua",
	"https://cdn.jsdelivr.net/gh/WiZClientDev/WizInjector@main/frontlines/scripts/frontlines_dump.lua",
}

local function fetchDump()
	for _, url in ipairs(DUMP_URLS) do
		local ok, body = pcall(function() return game:HttpGet(url) end)
		if ok and type(body) == "string" and #body > 100000
			and string.find(body, "FRONTLINES Deep Dumper", 1, true) then
			return body, url, nil
		end
		local why = ok and ("got " .. tostring(type(body) == "string" and #body or body) .. " from ") or "error from "
		print("[frontlines] dump download failed: " .. why .. url)
	end
	return nil, nil, "No local file, and both download URLs failed"
end

local function runDump()
	local path = tostring(CFG.dumpPath or "")
	local source, origin = nil, nil
	-- Local file first: a dump someone copied in on purpose beats the published one.
	if path ~= "" and type(readfile) == "function" then
		local ok, text = pcall(readfile, path)
		if ok and type(text) == "string" and #text > 1000 then
			source, origin = text, path
		end
	end
	if not source then
		local body, url, why = fetchDump()
		if not body then
			print("[frontlines] dump: " .. tostring(why))
			notify("Dump", tostring(why), "Error")
			return
		end
		source, origin = body, url
		print(string.format("[frontlines] dump downloaded: %d KB from %s", math.floor(#source / 1024), url))
		notify("Dump", string.format("Downloaded %d KB", math.floor(#source / 1024)), "Info")
	end
	env.FRONTLINES_DUMP_SECONDS = tonumber(CFG.dumpSeconds) or 60
	env.FRONTLINES_DUMP_QUIET = CFG.quiet == true
	env.FRONTLINES_ESP_ALL_ENEMIES = CFG.allEnemies == true
	env.FRONTLINES_ESP_HIGHLIGHT = CFG.highlight == true
	if tostring(CFG.teamSig or "") ~= "" then
		env.FRONTLINES_ESP_TEAM_SIG = string.lower(tostring(CFG.teamSig))
	end
	local compile = type(loadstring) == "function" and loadstring or load
	if type(compile) ~= "function" then
		notify("Dump", "This executor has no loadstring and no load", "Error")
		return
	end
	local chunk, compileError = compile(source, "frontlines_dump")
	if not chunk then
		print("[frontlines] dump compile error: " .. tostring(compileError))
		notify("Dump", "Compile error: " .. tostring(compileError), "Error")
		return
	end
	local okRun, runError = pcall(chunk)
	if not okRun then
		print("[frontlines] dump run error: " .. tostring(runError))
		notify("Dump", "Run error: " .. tostring(runError), "Error")
		return
	end
	dump.running = true
	notify("Dump", "Started: " .. tostring(origin):sub(-42), "Success")
end

local function stopDump()
	local api = env.FrontlinesDeepDump
	if api and type(api.Stop) == "function" then
		pcall(api.Stop)
		dump.running = false
		notify("Dump", "Stopped", "Info")
		return
	end
	notify("Dump", "No dump is running", "Warning")
end

-- The feature probe writes its own report. It answers the ammo labels, marker
-- names, click fire, movement and camera, then decompiles the whole client
-- Actor; the code pass makes it about 70 s. It needs no match.
local FEATURE_URLS = {
	"https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/frontlines/scripts/frontlines_features.lua",
	"https://cdn.jsdelivr.net/gh/WiZClientDev/WizInjector@main/frontlines/scripts/frontlines_features.lua",
}
local function fetchFeature()
	local path = "frontlines/scripts/frontlines_features.lua"
	if type(readfile) == "function" then
		local ok, text = pcall(readfile, path)
		if ok and type(text) == "string" and #text > 1000
			and string.find(text, "FRONTLINES FEATURE PROBE", 1, true) then
			return text, path
		end
	end
	for _, url in ipairs(FEATURE_URLS) do
		local ok, body = pcall(function() return game:HttpGet(url) end)
		if ok and type(body) == "string" and #body > 1000
			and string.find(body, "FRONTLINES FEATURE PROBE", 1, true) then
			return body, url
		end
	end
	return nil, nil
end
local function runFeatureProbe()
	local source, origin = fetchFeature()
	if not source then
		notify("Feature probe", "No local file and both download URLs failed", "Error")
		return
	end
	local compiler = type(loadstring) == "function" and loadstring or load
	local chunk, err = nil, nil
	if type(compiler) == "function" then chunk, err = compiler(source, "frontlines_features") end
	if not chunk then
		notify("Feature probe", "Compile error: " .. tostring(err), "Error")
		return
	end
	local okRun, runErr = pcall(chunk)
	if not okRun then
		notify("Feature probe", "Run error: " .. tostring(runErr), "Error")
		return
	end
	notify("Feature probe", "Done: report in frontlines/features_*.txt", "Success")
end

--==========================================================================
-- LOOP
--==========================================================================
local connections = {}
local lastESP = 0

local statusAt = 0

-- Rapid fire: this game fires once per click and took a click every 50 ms in
-- the feature probe (magazine 30 -> 19 over ten clicks). Held fire is slower,
-- so a click loop is the real rate increase. Only while the left button is held.
-- The magazine label in the combat HUD. It is the only client-side ammo
-- number: MagAmmoLabel went 30 -> 29 on one click in the 23:29 probe.
local function hudMag()
	local ok, value = pcall(function()
		local gui = LocalPlayer.PlayerGui:FindFirstChild("frontlines_gui")
		local ncf = gui and gui:FindFirstChild("NonCinematicFrame")
		local combat = ncf and ncf:FindFirstChild("CombatFrame")
		local hud = combat and combat:FindFirstChild("hud")
		local equipment = hud and hud:FindFirstChild("EquipmentFrame")
		local holder = equipment and equipment:FindFirstChild("EquipmentHolderFrame")
		local frame = holder and holder:FindFirstChild("AmmoFrame")
		local label = frame and frame:FindFirstChild("MagAmmoLabel")
		return label and tostring(label.Text) or "?"
	end)
	return ok and value or "?"
end

local rapid = { at = 0, till = 0, lastMag = nil, checkAt = 0 }
-- The mouse state is not reliable in every executor, so a drop in the HUD
-- magazine also counts as "the player is firing" and keeps the loop alive for
-- a moment. One held shot then dumps the magazine instead of stopping early.
local function rapidWatch()
	local clock = os.clock()
	if clock - (rapid.checkAt or 0) < 0.1 then return end
	rapid.checkAt = clock
	local mag = tonumber(hudMag())
	if mag and rapid.lastMag and mag < rapid.lastMag then
		rapid.till = clock + 0.35
	end
	rapid.lastMag = mag
end
local function rapidTick()
	if not CFG.rapidFire then return end
	local clock = os.clock()
	local okPress, pressed = pcall(function()
		return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
	end)
	local firing = (okPress and pressed) or clock < (rapid.till or 0)
	if not firing then return end
	if clock < rapid.at then return end
	rapid.at = clock + clamp(tonumber(CFG.rapidGap) or 50, 20, 200) / 1000
	local camera = getCamera()
	local vp = camera and camera.ViewportSize
	if not vp then return end
	-- mouse1click takes no position in Solara. The game fires on the button
	-- press wherever the cursor is (the 23:29 probe fired with the cursor in
	-- the top-left corner), so the plain call is the proven form.
	if type(mouse1click) == "function" then
		pcall(mouse1click)
	elseif type(mouse1press) == "function" and type(mouse1release) == "function" then
		-- No yield: this runs inside a render step. Release on the next tick.
		pcall(mouse1press)
		task.delay(0.01, function() pcall(mouse1release) end)
	else
		local okVim, vim = pcall(function() return game:GetService("VirtualInputManager") end)
		if okVim and vim then
			pcall(function() vim:SendMouseButtonEvent(vp.X / 2, vp.Y / 2, 0, true, game, 0) end)
			pcall(function() vim:SendMouseButtonEvent(vp.X / 2, vp.Y / 2, 0, false, game, 0) end)
		end
	end
end

-- Declared here so the frame loop sees the same variable the menu assigns later:
-- a local created after this function is a different, invisible binding.
local refreshStatus
local function frame(dt)
	-- Movement is per frame: bunnyhop and fly at 4 Hz is a stutter step.
	pcall(movementTick, dt)
	pcall(rapidWatch)
	statusAt = statusAt + (dt or 0)
	if statusAt >= 1 and refreshStatus then
		statusAt = 0
		pcall(refreshStatus)
		-- A match start can rebuild the config tree; a 5 s pass keeps the knobs
		-- on without walking every gun once a second.
		if os.clock() - (cfgAt or 0) >= 5 then
			cfgAt = os.clock()
			pcall(configApply)
		end
	end
	lastESP = lastESP + (dt or 0)
	if lastESP >= 0.25 then
		lastESP = 0
		pcall(updateESP)
	end
end

pcall(function()
	RunService:BindToRenderStep("FrontlinesHub", Enum.RenderPriority.Camera.Value + 1, function(dt)
		pcall(frame, dt)
		pcall(aimTick, dt)
		pcall(rapidTick)
	end)
end)

connections[#connections + 1] = Players.PlayerAdded:Connect(function()
	task.delay(1, function() pcall(updateESP) end)
end)
connections[#connections + 1] = LocalPlayer.CharacterAdded:Connect(function()
	task.delay(1, function()
		if CFG.fly then startFly() end
		pcall(updateESP)
	end)
end)

pcall(updateESP)

--==========================================================================
-- MENU  (Voodoo 1.6.0, called exactly as its README shows)
--==========================================================================
-- Every call is guarded. The library builds one row per call, and a single
-- missing method would stop the build halfway: the window would stay open with
-- an empty page and no tabs, which is what happened before. Now a failed call
-- is recorded, printed, and shown in About, and the rest of the menu builds.
local BUILD = "voodo frontlines 1.3"
local buildNotes = {}

local function noteBuild(text)
	text = tostring(text)
	buildNotes[#buildNotes + 1] = text
	print("[voodo] " .. text)
	-- A note is the only sign that one library call failed, and the console is
	-- not always readable. Keep the list on disk as it grows.
	pcall(function()
		if type(writefile) == "function" then
			writefile("frontlines/hub_build.txt", table.concat(buildNotes, "\n"))
		end
	end)
end

local okWindow, Window = pcall(function()
	return Library:Window({
		Title = "VOODO FRONTLINES",
		Subtitle = "frontlines · " .. tostring(Library.Version or "?"),
		Theme = "Voodoo",
		Accent = Color3.fromRGB(90, 230, 150),
		Size = UDim2.fromOffset(840, 600),
		ToggleKey = Enum.KeyCode.RightShift,
		SettingsTab = false,
		Splash = false,
		User = { Name = LocalPlayer.DisplayName or LocalPlayer.Name, Tag = "frontlines" },
	})
end)
if not okWindow or type(Window) ~= "table" then
	pcall(function()
		Library:Notify({
			Title = "Voodo Frontlines",
			Content = "The menu window did not build: " .. tostring(Window),
			Type = "Error",
			Duration = 8,
		})
	end)
	return
end

local function newTab(title, icon)
	if type(Window.Tab) ~= "function" then
		noteBuild("this library has no Window:Tab")
		return nil
	end
	local ok, tab = pcall(Window.Tab, Window, { Title = title, Icon = icon })
	if not ok or type(tab) ~= "table" then
		noteBuild("tab " .. title .. " failed: " .. tostring(tab))
		return nil
	end
	return tab
end

-- A section is optional: elements added straight to a tab land in an unnamed
-- card, so a missing Section costs the heading, not the controls.
local function newSection(tab, title)
	if not tab then return nil end
	if type(tab.Section) ~= "function" then
		noteBuild("no Section on tab " .. tostring(tab.Title))
		return tab
	end
	local ok, section = pcall(tab.Section, tab, { Title = title })
	if not ok or type(section) ~= "table" then
		noteBuild("section " .. title .. " failed: " .. tostring(section))
		return tab
	end
	return section
end

local function element(target, name, options)
	if not target then return nil end
	local factory = target[name]
	if type(factory) ~= "function" then
		noteBuild(name .. " is not in this library build")
		return nil
	end
	local ok, result = pcall(factory, target, options)
	if not ok then
		local label = type(options) == "table" and options.Title or tostring(options)
		noteBuild(tostring(name) .. " " .. tostring(label) .. " failed: " .. tostring(result))
		return nil
	end
	return result
end

local function setText(label, text)
	if label and type(label.Set) == "function" then
		pcall(label.Set, label, text)
	end
end

local function status()
	return string.format("bodies %d · drawn %d · enemy %d · unknown %d · split %s · my team %s · agent %s · aim %s · ammo %s · rapid %s",
		#scanBodies(), espState.count, espState.enemies, espState.unknown,
		espState.split, tostring(espState.myTeam or "?"),
		agentState.ok and tostring(agentState.via) or "off", aimState(),
		hudMag(), CFG.rapidFire and (tostring(CFG.rapidGap) .. "ms") or "off")
		.. string.format(" · hits %d", agentInfo().hits)
end

local function buildLine()
	local base = "menu: Voodoo " .. tostring(Library.Version or "?") .. " · " .. BUILD
	if #buildNotes == 0 then return base .. " · build ok" end
	return base .. " · " .. tostring(#buildNotes) .. " build note(s): " .. table.concat(buildNotes, " | ")
end

-- Aim ----------------------------------------------------------------------
local AimTab = newTab("Aim", "combat")
local AimSection = newSection(AimTab, "Aimbot")

element(AimSection, "Toggle", {
	Title = "Aimbot",
	Desc = "Hold right mouse: turns your real aim to the closest body with mouse movement",
	Default = CFG.aim,
	Callback = function(state) CFG.aim = state end,
})

element(AimSection, "Dropdown", {
	Title = "Aim mode",
	Desc = "Mouse: turns the real aim, the gun follows. Camera: moves the view only",
	Values = { "Mouse", "Camera" },
	Default = CFG.aimMode,
	Callback = function(value) CFG.aimMode = value end,
})

element(AimSection, "Slider", {
	Title = "Lock cone",
	Desc = "Degrees from the crosshair",
	Min = 2, Max = 60, Default = CFG.aimAngle, Step = 1, Suffix = "°",
	Callback = function(value) CFG.aimAngle = value end,
})

element(AimSection, "Slider", {
	Title = "Smooth",
	Min = 0.02, Max = 1, Default = CFG.aimSmooth, Step = 0.01,
	Callback = function(value) CFG.aimSmooth = value end,
})

element(AimSection, "Dropdown", {
	Title = "Aim part",
	Values = { "Head", "Torso" },
	Default = CFG.aimPart,
	Callback = function(value) CFG.aimPart = value end,
})

element(AimSection, "Toggle", {
	Title = "Wall check",
	Desc = "Skip bodies behind geometry",
	Default = CFG.aimWallCheck,
	Callback = function(state) CFG.aimWallCheck = state end,
})

element(AimSection, "Slider", {
	Title = "Max distance",
	Min = 50, Max = 2000, Default = CFG.aimMaxDistance, Step = 50,
	Callback = function(value) CFG.aimMaxDistance = value end,
})

element(AimSection, "Toggle", {
	Title = "Silent aim",
	Desc = "Turn the bullet at spawn; needs the agent inside the game's Actor (About)",
	Default = CFG.silentAim,
	Callback = function(state)
		CFG.silentAim = state
		silent.on = state
		applyGunKnobs()
		if state and not installSilent() then
			notify("Aim", "Silent aim did not install: " .. tostring(silent.err), "Warning")
		end
	end,
})

element(AimSection, "Toggle", {
	Title = "No spread",
	Desc = "Zero the live spread table; needs the agent inside the game's Actor (About)",
	Default = CFG.noSpread,
	Callback = function(state)
		CFG.noSpread = state
		applyGunKnobs()
	end,
})

element(AimSection, "Toggle", {
	Title = "No recoil",
	Desc = "Zero the live recoil table; needs the agent inside the game's Actor (About)",
	Default = CFG.noRecoil,
	Callback = function(state)
		CFG.noRecoil = state
		applyGunKnobs()
	end,
})

element(AimSection, "Toggle", {
	Title = "Rapid fire",
	Desc = "One click keeps firing until the magazine is empty; 50 ms between clicks",
	Default = CFG.rapidFire,
	Callback = function(state) CFG.rapidFire = state end,
})

element(AimSection, "Slider", {
	Title = "Rapid gap",
	Desc = "Milliseconds between clicks; 50 was proven in game",
	Min = 30, Max = 150, Default = CFG.rapidGap, Step = 10, Suffix = "ms",
	Callback = function(value) CFG.rapidGap = value end,
})

local ammoLabel = element(AimSection, "Label", "magazine: ?")

element(AimSection, "Paragraph", {
	Title = "Where the shot goes",
	Content = "Silent aim and the gun mods need the agent inside the game's Actor. Open About: if it says agent: off, the aim moves the camera only, and the game fires along its own aim.",
})

-- Visuals ------------------------------------------------------------------
local VisualsTab = newTab("Visuals", "eye")
local EspSection = newSection(VisualsTab, "ESP")

element(EspSection, "Toggle", {
	Title = "ESP",
	Desc = "Highlight and tag on every soldier model",
	Default = CFG.esp,
	Callback = function(state)
		CFG.esp = state
		if not state then dropAll() end
	end,
})

element(EspSection, "Toggle", {
	Title = "Team check",
	Desc = "Never box a body proven to be friendly",
	Default = CFG.teamCheck,
	Callback = function(state) CFG.teamCheck = state end,
})

element(EspSection, "Toggle", {
	Title = "Marker teams",
	Desc = "Use the game's own friendly marker for TEAM, and call unmarked bodies ENEMY",
	Default = CFG.markerTeams,
	Callback = function(state) CFG.markerTeams = state end,
})

element(EspSection, "Toggle", {
	Title = "All enemies",
	Desc = "Free-for-all: every other body is an enemy",
	Default = CFG.allEnemies,
	Callback = function(state)
		CFG.allEnemies = state
		env.FRONTLINES_ESP_ALL_ENEMIES = state
	end,
})

element(EspSection, "Input", {
	Title = "Team signature",
	Desc = "Friendly signature, from the report or the label below",
	Placeholder = "e.g. 964a9c3e",
	Default = CFG.teamSig,
	Callback = function(text)
		CFG.teamSig = tostring(text or "")
		env.FRONTLINES_ESP_TEAM_SIG = CFG.teamSig ~= "" and string.lower(CFG.teamSig) or nil
	end,
})

local sigLabel = element(EspSection, "Label", "Reading...")
element(EspSection, "Button", {
	Title = "Use my signature",
	Desc = "Take the signature of the body closest to you",
	Callback = function()
		local model = localBody()
		local entry = model and entryOf(model)
		if entry and entry.sig then
			CFG.teamSig = entry.sig
			env.FRONTLINES_ESP_TEAM_SIG = entry.sig
			notify("Teams", "Your signature: " .. entry.sig, "Success")
		else
			notify("Teams", "No local body found", "Warning")
		end
	end,
})

element(EspSection, "Toggle", {
	Title = "Highlight",
	Desc = "The stencil pass; turn off if the frame rate drops",
	Default = CFG.highlight,
	Callback = function(state) CFG.highlight = state end,
})
element(EspSection, "Toggle", {
	Title = "Name tag", Default = CFG.showName,
	Callback = function(state) CFG.showName = state end,
})
element(EspSection, "Toggle", {
	Title = "Distance", Default = CFG.showDistance,
	Callback = function(state) CFG.showDistance = state end,
})
element(EspSection, "Toggle", {
	Title = "Box",
	Desc = "2D box from the model bounds; needs the executor's Drawing API",
	Default = CFG.box,
	Callback = function(state) CFG.box = state end,
})
element(EspSection, "Toggle", {
	Title = "Snap line",
	Desc = "Line from the bottom of the screen to the body",
	Default = CFG.snapline,
	Callback = function(state) CFG.snapline = state end,
})
element(EspSection, "Toggle", {
	Title = "Marker names",
	Desc = "Show the player name the game writes on its friendly/enemy marker",
	Default = CFG.markerNames,
	Callback = function(state) CFG.markerNames = state end,
})
element(EspSection, "Slider", {
	Title = "Max distance", Min = 100, Max = 5000, Default = CFG.maxDistance, Step = 50,
	Callback = function(value) CFG.maxDistance = value end,
})
element(EspSection, "ColorPicker", {
	Title = "Enemy colour", Default = CFG.enemyColor,
	Callback = function(colour) CFG.enemyColor = colour end,
})
element(EspSection, "ColorPicker", {
	Title = "Team colour", Default = CFG.friendColor,
	Callback = function(colour) CFG.friendColor = colour end,
})

local Explain = newSection(VisualsTab, "How the split works")
element(Explain, "Paragraph", {
	Title = "Where the team comes from",
	Content = "This game gives the client no Player.Team, no team attribute and every uniform is 0.64/0.64/0.65. What it does give is its own billboard marker on each soldier: friendly_marker on your team, enemy_gui on a spotted enemy. The 14:05 dump showed four bodies with friendly_marker. Marker teams uses that first: a marked body is TEAM or ENEMY, and while a marker exists an unmarked body that is not your own is ENEMY. The agent inside the Actor, when it runs, outranks both with the game's real team number. Appearance is the last fallback.",
})

-- Movement -----------------------------------------------------------------
local MoveTab = newTab("Movement", "run")
local MoveSection = newSection(MoveTab, "Player")

element(MoveSection, "Toggle", {
	Title = "Speed", Default = CFG.speed,
	Callback = function(state)
		CFG.speed = state
		if not state then
			local _, hum = character()
			if hum then pcall(function() hum.WalkSpeed = CFG.baseWalk end) end
		end
	end,
})
element(MoveSection, "Slider", {
	Title = "Walk speed", Min = 16, Max = 200, Default = CFG.speedValue, Step = 1,
	Callback = function(value) CFG.speedValue = value end,
})
element(MoveSection, "Toggle", {
	Title = "High jump",
	Desc = "Raises SoldierMovement.jump.max_height, which the game reads on every jump",
	Default = CFG.highJump,
	Callback = function(state)
		CFG.highJump = state
		pcall(configApply)
	end,
})
element(MoveSection, "Slider", {
	Title = "Jump height", Min = 20, Max = 600, Default = CFG.jumpHeight, Step = 10,
	Callback = function(value)
		CFG.jumpHeight = value
		pcall(configApply)
	end,
})
element(MoveSection, "Toggle", {
	Title = "Fly", Desc = "WASD, Space up, LeftCtrl down · moves your real soldier body", Default = CFG.fly,
	Callback = function(state)
		CFG.fly = state
		if state then startFly() else stopFly() end
	end,
})
element(MoveSection, "Slider", {
	Title = "Fly speed", Min = 20, Max = 300, Default = CFG.flySpeed, Step = 5,
	Callback = function(value) CFG.flySpeed = value end,
})
element(MoveSection, "Toggle", {
	Title = "Freecam",
	Desc = "WASD, Space up, LeftControl down, mouse look; moves the view, not the body",
	Default = CFG.freecam,
	Callback = function(state)
		CFG.freecam = state
		if not state then stopFreecam() end
	end,
})
element(MoveSection, "Slider", {
	Title = "Freecam speed", Min = 20, Max = 300, Default = CFG.freecamSpeed, Step = 5,
	Callback = function(value) CFG.freecamSpeed = value end,
})
element(MoveSection, "Toggle", {
	Title = "Bunnyhop", Desc = "Hold Space", Default = CFG.bhop,
	Callback = function(state) CFG.bhop = state end,
})
element(MoveSection, "Toggle", {
	Title = "Spin",
	Desc = "Spins your real aim with mouse movement; the old body write was ignored by the game",
	Default = CFG.spin,
	Callback = function(state) CFG.spin = state end,
})
element(MoveSection, "Slider", {
	Title = "Spin speed", Min = 120, Max = 2400, Default = CFG.spinSpeed, Step = 60, Suffix = "°/s",
	Callback = function(value) CFG.spinSpeed = value end,
})

-- Dump ---------------------------------------------------------------------
local DumpTab = newTab("Dump", "misc")
local DumpSection = newSection(DumpTab, "Diagnostics")

element(DumpSection, "Input", {
	Title = "File path",
	Desc = "A local dump to use first; leave it and the hub downloads the published one",
	Default = CFG.dumpPath,
	Callback = function(text) CFG.dumpPath = tostring(text or "") end,
})
element(DumpSection, "Slider", {
	Title = "Dump seconds",
	Desc = "How long the dumper samples the match",
	Min = 10, Max = 180, Default = CFG.dumpSeconds, Step = 5, Suffix = "s",
	Callback = function(value) CFG.dumpSeconds = value end,
})
element(DumpSection, "Toggle", {
	Title = "Quiet live log",
	Desc = "Same as _G.FRONTLINES_DUMP_QUIET",
	Default = CFG.quiet,
	Callback = function(state) CFG.quiet = state end,
})
element(DumpSection, "Button", {
	Title = "Run dumper",
	Desc = "Reads the file above, or downloads the published dump, then runs its timed pass",
	Callback = function() pcall(runDump) end,
})
element(DumpSection, "Button", {
	Title = "Feature probe",
	Desc = "Ammo, markers, click fire, movement, camera and every client script (about 70 s)",
	Callback = function() pcall(runFeatureProbe) end,
})
element(DumpSection, "Button", {
	Title = "Stop dumper",
	Callback = function() stopDump() end,
})
element(DumpSection, "Divider", "Knobs")
element(DumpSection, "Button", {
	Title = "Copy signature",
	Desc = "Copy the local body signature to the clipboard",
	Callback = function()
		local model = localBody()
		local entry = model and entryOf(model)
		if entry and entry.sig and type(setclipboard) == "function" then
			pcall(setclipboard, entry.sig)
			notify("Signature", entry.sig .. " copied", "Success")
		else
			notify("Signature", "Nothing to copy yet", "Warning")
		end
	end,
})

-- About --------------------------------------------------------------------
local AboutTab = newTab("About", "star")
local AboutSection = newSection(AboutTab, "Status")
local aboutLabel = element(AboutSection, "Label", "Starting...")
element(AboutSection, "Button", {
	Title = "Start agent",
	Desc = "Runs inside the game's Actor: teams, silent aim, no spread, no recoil",
	Callback = function()
		runAgent()
		applyGunKnobs()
		if agentState.ok then
			notify("Agent", "Agent sent with " .. tostring(agentState.via) .. " · aim: " .. aimState(), "Info")
		else
			notify("Agent", tostring(agentState.err), "Error")
		end
	end,
})
local agentLabel = element(AboutSection, "Label", "agent: not started")
element(AboutSection, "Button", {
	Title = "Refresh status",
	Callback = function() setText(aboutLabel, status()) end,
})
element(AboutSection, "Button", {
	Title = "Unload",
	Desc = "Remove the menu, the ESP and the camera takeover",
	Callback = function()
		pcall(env.FRONTLINES_HUB_UNLOAD)
	end,
})
local buildLabel = element(AboutSection, "Label", buildLine())
element(AboutSection, "Paragraph", {
	Title = "Reading the dump",
	Content = "The dump writes a report and a live log under frontlines/dumps. Read FINAL VERDICT first: it says which click method fires the gun, which feature labels a teammate, the shoot remote it found and the part to aim at. Then RUN HEALTH and EXECUTOR / AGENT. If Run dumper says nothing, it now prints the reason in the console and in a notification.",
})
element(AboutSection, "Paragraph", {
	Title = "What works in this game",
	Content = "Clicks fire the gun: one click is one round, and a click every 50 ms kept firing in the 23:30 probe (magazine 30 to 19 over ten clicks). Fly moves your real soldier body: it writes a velocity on the game's own HumanoidRootPart every frame (the old Fly wrote to the stub Character, which is why it did nothing); live test: rose 10 studs, hovered, moved sideways and landed with health 100. Aimbot turns your real aim with mouse movement (0.2 degree per pixel at FOV 75, 0.133 in ADS) so the gun follows; Camera mode moves the view only. Spin spins the real aim the same way. ESP boxes, tags and aim use the visible body around the root (root - 3.5 to root + 2.4 studs): the 26 parts of a soldier model stay in a rest cluster about 4 studs higher, which is why older boxes floated above the body. The spread and recoil tables live in the Actor, so no spread and no recoil only work where the agent line says on.",
})

-- Open on our first page, never on an empty one.
if AimTab and type(Window.SelectTab) == "function" then
	pcall(Window.SelectTab, Window, AimTab)
end

-- The status text is refreshed from the frame loop, not from its own endless
-- thread: one fewer coroutine to leak on unload, and it cannot outlive the menu.
refreshStatus = function()
	pcall(function()
		setText(aboutLabel, status())
		setText(agentLabel, "agent: " .. (agentState.ok and tostring(agentState.via) or tostring(agentState.err or "off"))
			.. " · aim: " .. aimState())
		setText(buildLabel, buildLine())
		setText(ammoLabel, "magazine: " .. hudMag())
		local model = localBody()
		local entry = model and entryOf(model)
		if entry and entry.sig then
			setText(sigLabel, "Your body signature: " .. entry.sig)
		else
			setText(sigLabel, "No local body yet. Stand next to your body model.")
		end
	end)
end
refreshStatus()
if #buildNotes > 0 then
	notify("Voodo Frontlines", "The menu built with " .. tostring(#buildNotes) .. " note(s). Open About for the list.", "Warning")
end

-- If the library took no tab at all there is nothing to click. Show one plain
-- label with the reasons, so the run reports itself instead of leaving an empty
-- window and no clue (the failure in the report that led to this check).
if not (AimTab or VisualsTab or MoveTab or DumpTab or AboutTab) then
	pcall(function()
		local gui = Instance.new("ScreenGui")
		gui.Name = "VoodoFrontlinesBuild"
		gui.ResetOnSpawn = false
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromOffset(620, 200)
		label.Position = UDim2.new(0.5, -310, 0, 24)
		label.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
		label.BorderSizePixel = 0
		label.Font = Enum.Font.Code
		label.TextSize = 13
		label.TextWrapped = true
		label.TextColor3 = Color3.fromRGB(235, 235, 245)
		label.Text = "Voodo Frontlines could not add a tab to Voodoo "
			.. tostring(Library.Version or "?") .. ".\n" .. table.concat(buildNotes, "\n")
		label.Parent = gui
		gui.Parent = (type(gethui) == "function" and select(2, pcall(gethui))) or game:GetService("CoreGui")
		task.delay(20, function() pcall(function() gui:Destroy() end) end)
	end)
end

--==========================================================================
-- UNLOAD
--==========================================================================
local function unload()
	if env.FRONTLINES_HUB_UNLOAD == unload then env.FRONTLINES_HUB_UNLOAD = nil end
	for index = #connections, 1, -1 do
		pcall(function() connections[index]:Disconnect() end)
		connections[index] = nil
	end
	pcall(function() RunService:UnbindFromRenderStep("FrontlinesHub") end)
	releaseCamera()
	stopFly()
	stopFreecam()
	clearDrawings()
	CFG.speed, CFG.bhop, CFG.spin, CFG.fly, CFG.freecam, CFG.rapidFire
		= false, false, false, false, false, false
	CFG.noSpread, CFG.noRecoil, CFG.highJump = false, false, false
	pcall(configApply) -- put every config value back
	-- Clear the gun knobs too. The agent's loops live in the Actor and cannot
	-- be stopped from here, but every one of them checks these attributes
	-- first: false means pass the bullet through and stop zeroing the tables.
	pcall(function()
		workspace:SetAttribute("FL_NOSPREAD", false)
		workspace:SetAttribute("FL_NORECOIL", false)
		workspace:SetAttribute("FL_SILENT", false)
	end)
	local _, hum = character()
	if hum then pcall(function() hum.WalkSpeed = CFG.baseWalk end) end
	dropAll()
	pcall(function() Window:Destroy() end)
end
env.FRONTLINES_HUB_UNLOAD = unload

connections[#connections + 1] = UIS.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.Delete then unload() end
end)

runAgent()
applyGunKnobs()
pcall(configApply)
notify("Frontlines", "Hub loaded. Right Shift toggles the menu.", "Success")
print("[frontlines] hub loaded - RightShift menu, hold RMB aim, Delete unload")
