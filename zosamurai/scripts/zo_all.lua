--[[===========================================================================
	Zo Samurai - one loader
	---------------------------------------------------------------------------
	Copy this file to your executor, or load it from its raw link:

		loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/zosamurai/scripts/zo_all.lua"))()

	It pulls the two scripts we keep for Zo Samurai from the same repo and runs
	them in order:

		zosamurai.lua       the menu. Loads the Voodoo library 1.4.0 from its raw
		                    URL and builds the hub. Right Shift opens the window.
		zosamurai_dump.lua  the dumper (v8). Read-only. Writes its report, live
		                    log, event file and saved scripts under
		                    zosamurai/dumps/ in the executor workspace.

	Settings you can set before you run it (all optional):

		_G.ZOSAMURAI_MENU = false    do not start the menu
		_G.ZOSAMURAI_DUMP = false    do not start the dumper
		_G.ZOSAMURAI_ONLY = "menu"   "menu" or "dump", starts that one only

	Every setting the dumper knows (ZOSAMURAI_DUMP_SWEEP, ..._MINE, ..._DEEP,
	..._SECONDS, ...) still works: it reads them from your executor before it
	starts, and this loader does not touch them.

	If one file fails to download, the other still runs. The console says which
	file failed and why.
]]--

local BASE = "https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/zosamurai/scripts"
-- raw.githubusercontent caches a branch for a few minutes after a push. When a
-- download fails or comes back short, try the same files at a fixed commit so a
-- fresh push never breaks the loadstring.
local FALLBACK = "https://raw.githubusercontent.com/WiZClientDev/WizInjector/0d22d3c2f40d13e21f363eff27298b47e248b305/zosamurai/scripts"
local RETRIES = 2

local FILES = {
	{ key = "menu", name = "menu  (Voodoo 1.4.0 + hub)", file = "zosamurai.lua" },
	{ key = "dump", name = "dumper v8 (read-only)", file = "zosamurai_dump.lua" },
}

local function say(text)
	print("[ZoAll] " .. text)
end

-- what to start
local only = _G.ZOSAMURAI_ONLY
local want = {
	menu = _G.ZOSAMURAI_MENU ~= false,
	dump = _G.ZOSAMURAI_DUMP ~= false,
}
if only == "menu" then
	want.menu, want.dump = true, false
elseif only == "dump" then
	want.menu, want.dump = false, true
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
	say("this executor has no game:HttpGet, so the loader cannot download the scripts")
	say("open zo_all.lua, paste the two files in by hand, or use an executor with HttpGet")
	return
end
if type(loadstring) ~= "function" then
	say("this executor has no loadstring, so the loader cannot run the scripts")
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

local function runOne(entry)
	local url = BASE .. "/" .. entry.file
	local body, why = download(url)
	if body == nil and FALLBACK ~= nil then
		say(entry.name .. ": main branch failed (" .. tostring(why) .. "), trying the fixed commit")
		url = FALLBACK .. "/" .. entry.file
		body, why = download(url)
	end
	if body == nil then
		say(entry.name .. ": download failed (" .. tostring(why) .. ")")
		say("  url " .. url)
		return false
	end
	local chunk, compileError = loadstring(body, "=" .. entry.file)
	if type(chunk) ~= "function" then
		say(entry.name .. ": the file did not compile: " .. tostring(compileError))
		return false
	end
	say(entry.name .. ": " .. tostring(#body) .. " bytes, running")
	local ok, err = pcall(chunk)
	if not ok then
		say(entry.name .. ": stopped with an error: " .. tostring(err))
		return false
	end
	say(entry.name .. ": finished")
	return true
end

_G.ZOSAMURAI_LOADED = true
say("start  place " .. tostring(game.PlaceId) .. "  executor " .. tostring((identifyexecutor and identifyexecutor()) or "unknown"))

local started, failed = 0, 0
for _, entry in ipairs(FILES) do
	if want[entry.key] then
		if runOne(entry) then
			started = started + 1
		else
			failed = failed + 1
		end
		-- the dumper installs hooks; give the frame back before the next file
		task.wait(0.2)
	else
		say(entry.name .. ": skipped by setting")
	end
end

say(string.format("done  started=%d failed=%d", started, failed))
if started == 0 then
	_G.ZOSAMURAI_LOADED = nil
end
