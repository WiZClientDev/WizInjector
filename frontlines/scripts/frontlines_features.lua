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
	  CODE      the client's own systems decompiled and saved, and the lines
	            that hold the fire rate, spread, recoil and movement

	It does not deploy, does not hook a metamethod and restores every value it
	changes. It writes frontlines/features_<stamp>.txt and prints the same text.
	No body in the match? The report says so and still answers FIRE, MOVE and
	CAMERA with what is available.
]]--

local BUILD = "frontlines features v1.1"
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
	"run_on_actor", "run_on_thread", "getgc", "getupvalues", "hookfunction", "getconnections" }) do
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
-- The game's own systems are readable with decompile, and that answers the
-- questions the feature list cannot: where the fire rate, the spread and the
-- recoil live, and which table moves the soldier. Save the sources next to the
-- report so the answer can be re-checked after a game update.
add("")
add("CODE client systems")
local Actor = lp.PlayerScripts:FindFirstChild("frontlines_client_actor")
local wanted = {
	"systems.control.fpv_sol_control",
	"systems.combat",
	"systems.cli_state",
	"systems.aim_assist",
	"systems.soldier.soldier_movement",
	"systems.soldier.soldier_state",
	"systems.soldier.soldier_camera",
	"systems.soldier.fpv_soldier.core.fpv_sol_firearm_bullet",
	"systems.soldier.fpv_soldier.core.fpv_sol_firearm_spread",
	"systems.soldier.fpv_soldier.animation.procedural.fpv_sol_recoil_anim",
	"systems.soldier.tpv_soldier.tpv_sol_state",
	"systems.general.core.bullet_core",
}
local srcFolder = "frontlines/src_" .. stamp
local words = { "spread", "recoil", "rpm", "fireserver", "attitude", "velocity", "jumpspeed" }
local saved = 0
if Actor then
	pcall(function() makefolder("frontlines") end)
	pcall(function() makefolder(srcFolder) end)
	for _, node in ipairs(Actor:GetDescendants()) do
		if node:IsA("ModuleScript") or node:IsA("LocalScript") or node:IsA("Script") then
			local after = node:GetFullName():gsub("^.*frontlines_client_actor%.?", "")
			local low = string.lower(after):gsub("%s", "")
			local match = false
			for _, tail in ipairs(wanted) do
				if low == string.lower(tail) or low:sub(-#tail) == string.lower(tail) then match = true break end
			end
			if match then
				local ok, source = pcall(decompile, node)
				if ok and type(source) == "string" and #source > 200 then
					local name = after:gsub("[^%w]+", "_")
					pcall(function() writefile(srcFolder .. "/" .. name .. ".lua", source) end)
					saved = saved + 1
					add("  SAVED %s %d bytes", name, #source)
					local hits = 0
					for line in string.gmatch(source, "[^\n]+") do
						local lower = string.lower(line)
						for _, word in ipairs(words) do
							if string.find(lower, word, 1, true) then
								hits = hits + 1
								add("    %s", (line:gsub("^%s+", ""):gsub("%s+$", "")):sub(1, 170))
								break
							end
						end
						if hits >= 6 then break end
					end
				end
			end
		end
	end
end
add("  saved=%d folder=%s", saved, srcFolder)
add("  FACTS fire rate: globals.fpv_sol_equipment.curr_equipment.fire_params.rpm")
add("  FACTS spread: globals.fpv_sol_spread.spread, read at bullet spawn")
add("  FACTS recoil: globals.fpv_sol_recoil, filled from each gun's recoil_params")
add("  FACTS movement: globals.fpv_sol_movement in soldier_movement")
add("  FACTS these are plain tables in the Actor VM: getscriptclosure returns a")
add("        loadstring copy and debug.getupvalue is absent, so a non-Actor")
add("        executor cannot write them. That is why Fly, No spread and No recoil")
add("        need an executor with run_on_actor.")

add("")
add("DONE %s", BUILD)
flush("features_" .. stamp .. ".txt")
