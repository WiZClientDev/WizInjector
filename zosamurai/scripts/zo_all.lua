--[[===========================================================================
	Zo Samurai - menu loader
	---------------------------------------------------------------------------
	Copy this file to your executor, or load it from its raw link:

		loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/zosamurai/scripts/zo_all.lua"))()

	It downloads zosamurai.lua from the same repo and runs it. That file loads the
	Voodoo library 1.10.0 from its raw URL and builds the menu.

	There is no dumper here. The dumper is a separate file in the same folder
	(zosamurai_dump.lua) and this loader does not start it.

	Tabs: Server, Visuals (ESP, fullbright), Movement, Targets, Combat, Skins,
	Money, Misc. Right Shift opens and closes the window.

	Setting (optional):
		_G.ZOSAMURAI_MENU = false    do not start the menu
		_G.ZOSAMURAI_MENU_URL = "…"  use a different copy of zosamurai.lua
]]--

local BASE = "https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/zosamurai/scripts"
-- raw.githubusercontent caches a branch for a few minutes after a push. When the
-- download fails or comes back short, try the same file at a fixed commit so a
-- fresh push never breaks the loadstring.
local FALLBACK = "https://raw.githubusercontent.com/WiZClientDev/WizInjector/a0e3a0aec792b447b5ce844cb44c1cd5bb1c9112/zosamurai/scripts"
local RETRIES = 2

local FILE = "zosamurai.lua"

local function say(text)
	print("[ZoAll] " .. text)
end

if _G.ZOSAMURAI_MENU == false then
	say("menu skipped (_G.ZOSAMURAI_MENU = false)")
	return
end

if _G.ZOSAMURAI_LOADED then
	say("already loaded in this session (set _G.ZOSAMURAI_LOADED = nil to load again)")
	return
end

if type(game) ~= "userdata" and type(game) ~= "table" then
	say("no game table: run this inside Roblox, not in a plain Lua host")
	return
end
if type(game.HttpGet) ~= "function" then
	say("this executor has no game:HttpGet, so the loader cannot download the menu")
	return
end
if type(loadstring) ~= "function" then
	say("this executor has no loadstring, so the loader cannot run the menu")
	return
end

local function download(url)
	local lastError = "no attempt"
	for attempt = 1, RETRIES do
		local ok, body = pcall(function() return game:HttpGet(url, true) end)
		if ok and type(body) == "string" and #body > 500 then
			return body, nil
		end
		lastError = ok and ("short body, " .. tostring(type(body) == "string" and #body or body)) or tostring(body)
		if attempt < RETRIES then task.wait(1) end
	end
	return nil, lastError
end

_G.ZOSAMURAI_LOADED = true
say("start  place " .. tostring(game.PlaceId) .. "  executor " .. tostring((identifyexecutor and identifyexecutor()) or "unknown"))

local url = _G.ZOSAMURAI_MENU_URL or (BASE .. "/" .. FILE)
local body, why = download(url)
if body == nil and FALLBACK ~= nil then
	say("main branch failed (" .. tostring(why) .. "), trying the fixed commit")
	url = FALLBACK .. "/" .. FILE
	body, why = download(url)
end
if body == nil then
	say("download failed (" .. tostring(why) .. ")")
	say("  url " .. url)
	_G.ZOSAMURAI_LOADED = nil
	return
end

local chunk, compileError = loadstring(body, "=" .. FILE)
if type(chunk) ~= "function" then
	say("the menu did not compile: " .. tostring(compileError))
	_G.ZOSAMURAI_LOADED = nil
	return
end

say(string.format("menu: %d bytes, running", #body))
local ok, err = pcall(chunk)
if not ok then
	say("menu stopped with an error: " .. tostring(err))
	_G.ZOSAMURAI_LOADED = nil
	return
end
say("menu: loaded  (Right Shift opens the window)")
