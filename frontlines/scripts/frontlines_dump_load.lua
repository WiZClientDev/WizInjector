--[[
	FRONTLINES dump loader

	One small script that downloads the deep dumper, compiles it and runs it,
	and SAYS what happened at every stage. If the dump "does nothing", this is
	the script that tells you why: the bytes it got, the compile error, or the
	run error - on screen and in the console.

	Usage:
	  loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/frontlines/scripts/frontlines_dump_load.lua"))()

	Settings (set before the line above):
	  _G.FRONTLINES_DUMP_SECONDS = 60   -- sampling window
	  _G.FRONTLINES_DUMP_URL = "..."    -- use your own copy of the dumper
]]--

local BUILD = "frontlines dump loader v1"
local URLS = {
	_G.FRONTLINES_DUMP_URL,
	"https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/frontlines/scripts/frontlines_dump.lua",
	"https://cdn.jsdelivr.net/gh/WiZClientDev/WizInjector@main/frontlines/scripts/frontlines_dump.lua",
}

-- A small always-on-screen panel, so a failure is visible even when the
-- executor hides its console.
local panel, panelText = nil, nil
local function show(text)
	if type(warn) == "function" then pcall(warn, "[fl-dump] " .. text) end
	pcall(print, "[fl-dump] " .. text)
	if panelText then pcall(function() panelText.Text = text end) end
end

local function buildPanel()
	if type(Instance) ~= "table" and type(Instance) ~= "userdata" then return end
	pcall(function()
		local player = game:GetService("Players").LocalPlayer
		local gui = Instance.new("ScreenGui")
		gui.Name = "FrontlinesDumpLoad"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 2147483647
		local parent = nil
		if type(gethui) == "function" then
			local ok, value = pcall(gethui)
			if ok then parent = value end
		end
		if not parent and player then parent = player:FindFirstChild("PlayerGui") end
		if not parent then
			local ok, value = pcall(function() return game:GetService("CoreGui") end)
			if ok then parent = value end
		end
		gui.Parent = parent
		local frame = Instance.new("Frame")
		frame.Size = UDim2.new(0, 460, 0, 34)
		frame.Position = UDim2.new(0.5, -230, 0, 8)
		frame.BackgroundColor3 = Color3.fromRGB(12, 14, 18)
		frame.BackgroundTransparency = 0.1
		frame.BorderSizePixel = 0
		frame.Parent = gui
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -16, 1, 0)
		label.Position = UDim2.new(0, 8, 0, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.Code
		label.TextSize = 14
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextColor3 = Color3.fromRGB(150, 230, 170)
		label.Text = "fl-dump: starting"
		label.Parent = frame
		panel, panelText = gui, label
	end)
end

show("start (" .. BUILD .. ")")
buildPanel()

-- Some executors return a table instead of the body string.
local function bodyOf(value)
	if type(value) == "string" then return value end
	if type(value) == "table" then
		return value.Body or value.body or value.Data or value.data
	end
	return nil
end

local source, usedUrl = nil, nil
for _, url in ipairs(URLS) do
	if type(url) == "string" and #url > 10 then
		local ok, body = pcall(function() return game:HttpGet(url) end)
		local text = ok and bodyOf(body) or nil
		if not ok then
			show("fetch failed: " .. tostring(body):sub(1, 90))
		elseif not text then
			show("fetch returned " .. typeof(body) .. ", not text")
		elseif not string.find(text, "FRONTLINES Deep Dumper", 1, true) then
			show(string.format("fetch %d bytes, but it is not the dumper (wrong URL or a 404 page)", #text))
		elseif #text < 100000 then
			show(string.format("fetch %d bytes, too small: the download was cut short", #text))
		else
			show(string.format("downloaded %d bytes", #text))
			source, usedUrl = text, url
			break
		end
	end
end

if not source then
	show("FAIL: could not download the dumper. Check the internet, then try the jsDelivr line below.")
	show("jsdelivr: https://cdn.jsdelivr.net/gh/WiZClientDev/WizInjector@main/frontlines/scripts/frontlines_dump.lua")
	return
end
show("source " .. #source .. " bytes from " .. usedUrl:sub(1, 46))

local compile = nil
if type(loadstring) == "function" then
	compile = loadstring
elseif type(load) == "function" then
	compile = load
end
if not compile then
	show("FAIL: this executor has no loadstring and no load: the dumper cannot be compiled")
	return
end

local chunk, compileError = compile(source, "frontlines_dump")
if not chunk then
	show("FAIL compile: " .. tostring(compileError))
	show("send this line to the author; the dumper file itself is broken for this executor")
	return
end
show("compiled OK, running the dumper")

if _G.FRONTLINES_DUMP_SECONDS == nil then _G.FRONTLINES_DUMP_SECONDS = 60 end
local ok, runError = pcall(chunk)
if ok then
	show("dumper finished: read FINAL VERDICT in the console, the clipboard, or the report file")
else
	show("FAIL run: " .. tostring(runError))
end

if panel then
	pcall(function()
		task.wait(8)
		panel:Destroy()
	end)
end
