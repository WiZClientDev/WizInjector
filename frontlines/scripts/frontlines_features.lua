--[[
	FRONTLINES FEATURE PROBE  -  frontlines_features.lua

	One short run that answers the questions the feature list needs, with the
	proof written next to the answer:

	  AMMO      the exact HUD labels for magazine and reserve ammo
	  MARKERS   the game's friendly_marker / enemy_gui text (the real name)
	  FIRE      one click at the crosshair, magazine before and after
	  BURST     ten clicks 50 ms apart, and the magazine after each
	  MOVE      W-key walk, a CFrame write, a WalkSpeed write
	  CAMERA    a forced look, held by a render step, and its error
	  CODE      every client Actor script decompiled and saved (about 70 s),
	            the whole tree searched, and the writable config counted;
	            then the other client scripts (ReplicatedStorage packages,
	            PlayerScripts, GUIs, Lighting) are saved with prefix names
	            (rs_, sp_, ps_, ...)
	  CONFIG    the values of FrontlinesConfigurations saved to a text file
	  HOOKS     which hook tools this executor has and the game metatable
	            state (read only: nothing is hooked or written)

	It does not deploy, does not hook a metamethod and restores every value it
	changes. It writes frontlines/features_<stamp>.txt and prints the same text.
	No body in the match? The report says so and still answers FIRE, MOVE and
	CAMERA with what is available.
]]--

local BUILD = "frontlines features v1.3"
local out = {}
local function add(fmt, ...)
	local ok, line = pcall(string.format, fmt, ...)
	out[#out + 1] = ok and line or tostring(fmt)
end
local function flush(name)
	local text = table.concat(out, "\n")
	print(text)
	if type(writefile) == "function" then
		pcall(function() makefolder("frontlines") end)
		pcall(function() writefile("frontlines/" .. name, text) end)
	end
end

print("[" .. BUILD .. "] start")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local cam = workspace.CurrentCamera
local stamp = os.date("%Y%m%d_%H%M%S")

add("================================================================")
add("FRONTLINES FEATURE PROBE  -  " .. BUILD)
add("================================================================")
add("place=%s job=%s user=%s", tostring(game.PlaceId), tostring(game.JobId), tostring(lp.Name))

local function cls(value)
	if type(typeof) == "function" then
		local ok, name = pcall(typeof, value)
		if ok then return name end
	end
	return type(value)
end

-- what this executor can do
local names = {}
for _, name in ipairs({ "mouse1click", "mouse1press", "mouse1release", "keypress", "keyrelease",
	"writefile", "readfile", "getscriptbytecode", "getscriptclosure", "getreg", "decompile", "disassemble",
	"run_on_actor", "run_on_thread", "getgc", "getupvalues", "hookfunction", "getconnections",
	"getrawmetatable", "setreadonly", "isreadonly", "hookmetamethod", "getnamecallmethod", "newcclosure" }) do
	local value = rawget(getfenv(1), name) or rawget(_G, name)
	names[#names + 1] = name .. "=" .. cls(value)
end
add("EXEC " .. table.concat(names, " "))
add("DRAWING %s", tostring(rawget(getfenv(1), "Drawing") or rawget(_G, "Drawing")))

local function bodies()
	local list = {}
	for _, child in ipairs(workspace:GetChildren()) do
		if child:IsA("Model") and (child.Name:lower():find("soldier", 1, true)
			or child:FindFirstChild("TPVBodyVanillaTorso")) then
			list[#list + 1] = child
		end
	end
	return list
end

local function ammoFrame()
	local gui = lp.PlayerGui:FindFirstChild("frontlines_gui")
	local ncf = gui and gui:FindFirstChild("NonCinematicFrame")
	local combat = ncf and ncf:FindFirstChild("CombatFrame")
	local hud = combat and combat:FindFirstChild("hud")
	local equipment = hud and hud:FindFirstChild("EquipmentFrame")
	local holder = equipment and equipment:FindFirstChild("EquipmentHolderFrame")
	return holder and holder:FindFirstChild("AmmoFrame")
end

local function mag()
	local frame = ammoFrame()
	local label = frame and frame:FindFirstChild("MagAmmoLabel")
	return label and tonumber(label.Text) or nil
end

local function reserve()
	local frame = ammoFrame()
	local label = frame and frame:FindFirstChild("ReserveAmmoLabel")
	return label and tostring(label.Text) or nil
end

-- ------------------------------------------------------------------ bodies
local list = bodies()
add("")
add("BODIES %d", #list)
for index = 1, math.min(#list, 4) do
	local body = list[index]
	local head = body:FindFirstChild("Head") or body:FindFirstChild("TPVBodyVanillaHead")
	local part = head or body.PrimaryPart
	add("BODY%d %s parts=%d dist=%.0f", index, body.Name, #body:GetChildren(),
		part and (part.Position - cam.CFrame.Position).Magnitude or -1)
	local okAttrs, attrs = pcall(function() return body:GetAttributes() end)
	if okAttrs and type(attrs) == "table" then
		local rows = {}
		for key, value in pairs(attrs) do rows[#rows + 1] = tostring(key) .. "=" .. tostring(value) end
		table.sort(rows)
		if #rows > 0 then add("  attrs: " .. table.concat(rows, " ")) end
	end
	for _, node in ipairs(body:GetDescendants()) do
		if node:IsA("BillboardGui") then
			local texts = {}
			for _, child in ipairs(node:GetDescendants()) do
				if child:IsA("TextLabel") and tostring(child.Text) ~= "" then
					texts[#texts + 1] = tostring(child.Name) .. "=" .. tostring(child.Text)
				end
			end
			add("  MARKER %s [%s]", node.Name, table.concat(texts, " "))
		end
	end
end

-- ------------------------------------------------------------------- ammo
add("")
add("AMMO frame=%s mag=%s reserve=%s", tostring(ammoFrame()), tostring(mag()), tostring(reserve()))

-- ------------------------------------------------------------------- fire
local vp = cam.ViewportSize
local cx, cy = vp.X / 2, vp.Y / 2
local function click()
	if type(mouse1click) == "function" then
		pcall(mouse1click, cx, cy)
		return true
	end
	local ok, vim = pcall(function() return game:GetService("VirtualInputManager") end)
	if ok and vim then
		pcall(function() vim:SendMouseButtonEvent(cx, cy, 0, true, game, 0) end)
		task.wait(0.04)
		pcall(function() vim:SendMouseButtonEvent(cx, cy, 0, false, game, 0) end)
		return true
	end
	return false
end

add("")
add("FIRE at %.0f,%.0f", cx, cy)
local m0 = mag()
add("  mag before %s", tostring(m0))
click()
task.wait(0.35)
local m1 = mag()
add("  mag after 1 click %s -> fired=%s", tostring(m1), tostring(m0 ~= nil and m1 ~= nil and m1 == m0 - 1))

local samples = {}
for index = 1, 10 do
	click()
	task.wait(0.05)
	if index % 2 == 0 then samples[#samples + 1] = tostring(mag()) end
end
task.wait(0.35)
add("  burst 10 x 50ms mag %s -> %s samples=%s", tostring(m1), tostring(mag()), table.concat(samples, ","))

-- ------------------------------------------------------------------ move
add("")
local character = lp.Character
local root = character and character:FindFirstChild("HumanoidRootPart")
local humanoid = character and character:FindFirstChildOfClass("Humanoid")
if root and humanoid then
	local baseWalk, baseJump = humanoid.WalkSpeed, humanoid.JumpPower
	add(" CHARACTER walk=%.0f jump=%.0f", baseWalk, baseJump)
	local before = root.Position
	if type(keypress) == "function" then
		pcall(keypress, 0x57)
		task.wait(0.6)
		pcall(keyrelease, 0x57)
	end
	task.wait(0.2)
	add("  W key 0.6s moved=%.1f", (root.Position - before).Magnitude)

	local y0 = root.Position.Y
	pcall(function() root.CFrame = root.CFrame + Vector3.new(0, 8, 0) end)
	task.wait(0.4)
	add("  CFrame +8 y %.1f -> %.1f (kept=%s)", y0, root.Position.Y, tostring(math.abs(root.Position.Y - y0) > 1))

	pcall(function() humanoid.WalkSpeed = 60 end)
	task.wait(0.3)
	add("  WalkSpeed set 60 now %.0f", humanoid.WalkSpeed)
	pcall(function() humanoid.WalkSpeed = baseWalk end)
	pcall(function() humanoid.JumpPower = baseJump end)
else
	add(" NO CHARACTER to test movement")
end

-- ---------------------------------------------------------------- camera
add("")
local look = cam.CFrame.LookVector
local goal = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + Vector3.new(-10, 0, 8))
local writing = true
local okBind = pcall(function()
	RunService:BindToRenderStep("FL_FEATURE_CAM", 3000, function()
		if writing then pcall(function() cam.CFrame = goal end) end
	end)
end)
task.wait(0.7)
local held = math.deg(math.acos(math.clamp(cam.CFrame.LookVector:Dot(goal.LookVector), -1, 1)))
writing = false
pcall(function() RunService:UnbindFromRenderStep("FL_FEATURE_CAM") end)
task.wait(0.4)
local after = math.deg(math.acos(math.clamp(cam.CFrame.LookVector:Dot(goal.LookVector), -1, 1)))
add(" CAMERA bind=%s held_error=%.1f after_error=%.1f type=%s", tostring(okBind), held, after, tostring(cam.CameraType))

-- -------------------------------------------------------------------- code
-- Decompile the whole client Actor: every system it runs, saved next to the
-- report. Decompile only reads; nothing here runs game code.
add("")
add("CODE client systems (full)")
local Actor = lp.PlayerScripts:FindFirstChild("frontlines_client_actor")
local srcFolder = "frontlines/src_" .. stamp
local covers = { "fpv_sol_control", "soldier_movement", "soldier_state", "soldier_camera",
	"fpv_sol_firearm_bullet", "fpv_sol_firearm_spread", "fpv_sol_recoil_anim", "fpv_sol_state",
	"combat", "cli_state", "aim_assist", "bullet_core" }
local hunt = {
	{ key = "FireServer", words = { "fireserver" } },
	{ key = "InvokeServer", words = { "invokeserver" } },
	{ key = "SetNetworkOwner", words = { "setnetworkowner" } },
	{ key = "AssemblyLinearVelocity", words = { "assemblylinearvelocity" } },
	{ key = "BodyVelocity/VectorForce", words = { "bodyvelocity", "vectorforce" } },
	{ key = "WalkSpeed", words = { "walkspeed" } },
	{ key = "Server net movement", words = { "net_sol_movement", "set_net_sol_movement_targets" } },
	{ key = "Camera write", words = { "currentcamera.cframe" } },
}
local found = {}
for index = 1, #hunt do found[index] = {} end
local saved, bytes, skipped = 0, 0, 0
local used = {}
local FILE_CAP, BYTE_CAP = 300, 5 * 1024 * 1024
if Actor then
	pcall(function() makefolder("frontlines") end)
	pcall(function() makefolder(srcFolder) end)
	for _, node in ipairs(Actor:GetDescendants()) do
		local isScript = node:IsA("ModuleScript") or node:IsA("LocalScript") or node:IsA("Script")
		if isScript and saved < FILE_CAP and bytes < BYTE_CAP then
			local ok, source = pcall(decompile, node)
			if ok and type(source) == "string" and #source > 40 then
				local after = node:GetFullName():gsub("^.*frontlines_client_actor%.?", "")
				-- Two scripts can share a path after sanitising (dots and slashes
				-- both become _), so a repeat gets a counter instead of silently
				-- overwriting the earlier file.
				local base = after:gsub("[^%w]+", "_")
				local name, suffix = base, 1
				while used[name] do
					suffix = suffix + 1
					name = base .. "_" .. suffix
				end
				used[name] = true
				local okWrite = pcall(function() writefile(srcFolder .. "/" .. name .. ".lua", source) end)
				if okWrite then
					saved = saved + 1
					bytes = bytes + #source
					local lowerName = string.lower(after)
					for _, cover in ipairs(covers) do
						if string.find(lowerName, cover, 1, true) then
							add("  SAVED %s %d bytes", name, #source)
							break
						end
					end
					local lower = string.lower(source)
					for index, entry in ipairs(hunt) do
						if #found[index] < 4 then
							for _, word in ipairs(entry.words) do
								local at = string.find(lower, word, 1, true)
								if at then
									local nl, cr = string.char(10), string.char(13)
									local cut = lower:sub(1, at):match(".*()" .. nl) or 0
									local line = source:sub(cut + 1):match("^[^" .. cr .. nl .. "]*") or ""
									found[index][#found[index] + 1] = name .. ": "
										.. (line:gsub("^%s+", ""):gsub("%s+$", "")):sub(1, 160)
									break
								end
							end
						end
					end
				end
			end
		elseif isScript then
			skipped = skipped + 1
		end
	end
end
local onDisk = -1
if type(listfiles) == "function" then
	local okList, files = pcall(listfiles, srcFolder)
	if okList and type(files) == "table" then onDisk = #files end
end
add("  saved=%d bytes=%d skipped=%d ondisk=%d folder=%s", saved, bytes, skipped, onDisk, srcFolder)
for index, entry in ipairs(hunt) do
	add("  SEARCH %s hits=%d", entry.key, #found[index])
	for _, line in ipairs(found[index]) do add("    %s", line) end
end
flush("features_" .. stamp .. ".txt")

-- ---------------------------------------------------------------- world
-- The Actor holds the combat code, but not all of the client code: the shared
-- packages live in ReplicatedStorage (framework_shared.packages.arsenal_data
-- is the module that copies the gun config into the Actor's own tables). Save
-- the other client scripts too, with prefix names (rs_, sp_, ps_, ...), and
-- search the same words.
add("")
add("CODE world scripts (ReplicatedStorage, PlayerScripts, GUIs, Lighting)")
local worldCap, worldBytesCap = 500, 8 * 1024 * 1024
local wSaved, wBytes, wSkipped = 0, 0, 0
local whuntKeys = { "set_arsenal_data_by_path", "compile_arsenal_subgraph_data", "FrontlinesConfigurations",
	"spread_parameters", "recoil_params", "hipfire_spread", "SetNetworkOwner", "FireServer(", "hookmetamethod" }
local wHunt = {}
for index = 1, #whuntKeys do wHunt[index] = {} end
local wUsed = {}
local function wName(tag, full)
	local base = tag .. "_" .. full:gsub("[^%w]+", "_"):sub(-120)
	local name, suffix = base, 1
	while wUsed[name] do suffix = suffix + 1; name = base .. "_" .. suffix end
	wUsed[name] = true
	return name
end
local function wHuntScan(full, source)
	local lower = string.lower(source)
	for index, key in ipairs(whuntKeys) do
		if #wHunt[index] < 3 then
			local at = string.find(lower, string.lower(key), 1, true)
			if at then
				local nl = string.char(10)
				local cut = lower:sub(1, at):match(".*()" .. nl) or 0
				local line = source:sub(cut + 1):match("^[^\r\n]*") or ""
				wHunt[index][#wHunt[index] + 1] = full .. ": "
					.. (line:gsub("^%s+", ""):gsub("%s+$", "")):sub(1, 140)
			end
		end
	end
end
local function saveWorld(node, tag)
	if wSaved >= worldCap or wBytes >= worldBytesCap then
		wSkipped = wSkipped + 1
		return
	end
	local full = node:GetFullName()
	local ok, source = pcall(decompile, node)
	if ok and type(source) == "string" and #source > 20 then
		if pcall(function() writefile(srcFolder .. "/" .. wName(tag, full) .. ".lua", source) end) then
			wSaved = wSaved + 1
			wBytes = wBytes + #source
			wHuntScan(full, source)
			return
		end
	elseif not ok then
		-- bytecode-only modules: decompile fails, keep the bytes instead
		local okB, bytes = pcall(getscriptbytecode, node)
		if okB and type(bytes) == "string" and #bytes > 0 then
			pcall(function() writefile(srcFolder .. "/" .. wName(tag, full) .. ".luac", bytes) end)
		end
	end
	wSkipped = wSkipped + 1
end
local function saveTree(root, tag)
	if not root or wSaved >= worldCap or wBytes >= worldBytesCap then return end
	local okAll, nodes = pcall(function() return root:GetDescendants() end)
	if not okAll or type(nodes) ~= "table" then return end
	for _, node in ipairs(nodes) do
		local okClass, isScript = pcall(function()
			return node:IsA("ModuleScript") or node:IsA("LocalScript") or node:IsA("Script")
		end)
		if okClass and isScript then
			local inActor = false
			pcall(function() inActor = node:FindFirstAncestor("frontlines_client_actor") ~= nil end)
			if not inActor then saveWorld(node, tag) end
		end
	end
end
local worldRoots = {
	{ game:GetService("ReplicatedStorage"), "rs" },
	{ game:GetService("ReplicatedFirst"), "rf" },
	{ game:GetService("StarterPlayer"), "sp" },
	{ game:GetService("StarterGui"), "sg" },
	{ lp.PlayerScripts, "ps" },
	{ lp.PlayerGui, "pg" },
	{ game:GetService("Lighting"), "li" },
	{ lp:FindFirstChild("Backpack"), "bp" },
}
local okWorld, errWorld = pcall(function()
	for _, entry in ipairs(worldRoots) do
		pcall(saveTree, entry[1], entry[2])
	end
	local wOnDisk = -1
	if type(listfiles) == "function" then
		local okList, files = pcall(listfiles, srcFolder)
		if okList and type(files) == "table" then wOnDisk = #files end
	end
	add("  world saved=%d bytes=%d skipped=%d ondisk=%d", wSaved, wBytes, wSkipped, wOnDisk)
	for index, key in ipairs(whuntKeys) do
		add("  WHUNT %s hits=%d", key, #wHunt[index])
		for _, line in ipairs(wHunt[index]) do add("    %s", line) end
	end
end)
if not okWorld then add("  WORLD FAILED: %s", tostring(errWorld)) end
flush("features_" .. stamp .. ".txt")

local cfgRoot = game:GetService("ReplicatedStorage"):FindFirstChild("FrontlinesConfigurations")
local arsenalCfg = cfgRoot and cfgRoot:FindFirstChild("ArsenalData")
local guns, spreadN, recoilN, rpmN = 0, 0, 0, 0
if arsenalCfg then
	for _, gun in ipairs(arsenalCfg:GetChildren()) do
		guns = guns + 1
		for _, node in ipairs(gun:GetDescendants()) do
			local holder = node.Parent and node.Parent.Name or ""
			if holder == "spread_parameters" and node:IsA("NumberValue") then
				spreadN = spreadN + 1
			elseif holder == "recoil_params" and node:IsA("Vector3Value") then
				recoilN = recoilN + 1
			elseif holder == "fire_params" and node.Name == "rpm" and node:IsA("NumberValue") then
				rpmN = rpmN + 1
			end
		end
	end
end
local jumpCfg = cfgRoot and cfgRoot:FindFirstChild("SoldierMovement")
jumpCfg = jumpCfg and jumpCfg:FindFirstChild("jump")
local maxHeight = jumpCfg and jumpCfg:FindFirstChild("max_height")
add("  CONFIG guns=%d spread=%d recoil=%d rpm=%d jump_max_height=%s", guns, spreadN, recoilN, rpmN,
	tostring(maxHeight and maxHeight.Value))
if cfgRoot then
	local lines, count = {}, 0
	for _, node in ipairs(cfgRoot:GetDescendants()) do
		if node:IsA("ValueBase") then
			local ok, value = pcall(function() return node.Value end)
			if ok then
				count = count + 1
				lines[#lines + 1] = node:GetFullName():gsub("^ReplicatedStorage%.FrontlinesConfigurations%.?", "") .. " = " .. tostring(value)
			end
		end
	end
	table.sort(lines)
	table.insert(lines, 1, "count=" .. count)
	pcall(function() writefile("frontlines/config_" .. stamp .. ".txt", table.concat(lines, "\n")) end)
	add("  CONFIG VALUES %d nodes -> frontlines/config_%s.txt", count, stamp)
end
add("  FACTS fire rate: globals.fpv_sol_equipment.curr_equipment.fire_params.rpm")
add("  FACTS spread: globals.fpv_sol_spread.spread, read at bullet spawn")
add("  FACTS recoil: globals.fpv_sol_recoil.attitude_delta, added to sol_attitudes")
add("  FACTS movement: sol_positions interpolate toward SET_NET_SOL_MOVEMENT_TARGETS from the server")
add("  FACTS camera: CurrentCamera.CFrame = camera_bone.TransformedWorldCFrame every frame")
add("  FACTS bullets: muzzle attachment WorldCFrame; hits are client raycasts sent to the server")
local function reach(name)
	local ok, value = pcall(function() return rawget(getfenv(1), name) end)
	if ok and value ~= nil then return "yes" end
	ok, value = pcall(function() return rawget(_G, name) end)
	return (ok and value ~= nil) and "yes" or "no"
end
local debugUpvalue = "no"
if type(debug) == "table" and type(debug.getupvalue) == "function" then debugUpvalue = "yes" end
add("  HOOKS tools: getrawmetatable=%s setreadonly=%s isreadonly=%s hookmetamethod=%s hookfunction=%s getnamecallmethod=%s newcclosure=%s getconnections=%s", reach("getrawmetatable"), reach("setreadonly"), reach("isreadonly"), reach("hookmetamethod"), reach("hookfunction"), reach("getnamecallmethod"), reach("newcclosure"), reach("getconnections"))
if type(getrawmetatable) == "function" then
	local okMt, mt = pcall(getrawmetatable, game)
	if okMt and type(mt) == "table" then
		local ro = "?"
		if type(isreadonly) == "function" then
			local okRo, value = pcall(isreadonly, mt)
			if okRo then ro = tostring(value) end
		end
		add("  HOOKS game metatable: readonly=%s __namecall=%s __index=%s __newindex=%s", ro, type(rawget(mt, "__namecall")), type(rawget(mt, "__index")), type(rawget(mt, "__newindex")))
	else
		add("  HOOKS getrawmetatable(game) failed: %s", tostring(mt))
	end
else
	add("  HOOKS no getrawmetatable on this executor")
end
add("  REACH run_on_actor=%s getsenv=%s getgc=%s debug.getupvalue=%s", reach("run_on_actor"),
	reach("getsenv"), reach("getgc"), debugUpvalue)

add("")
add("DONE %s", BUILD)
flush("features_" .. stamp .. ".txt")
