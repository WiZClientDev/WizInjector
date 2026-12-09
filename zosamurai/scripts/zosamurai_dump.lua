--[[===========================================================================
	Zo Samurai - deep dump
	---------------------------------------------------------------------------
	A dump you run while you play. It creates its own folder in the executor
	workspace, streams a log the whole time, and writes a full report:

		zosamurai/dumps/ZoSamurai_dump_<stamp>.txt     report, rewritten as it goes
		zosamurai/dumps/ZoSamurai_live_<stamp>.log     live log, written while you play
		zosamurai/dumps/ZoSamurai_events_<stamp>.txt   every call/event with full args
		zosamurai/dumps/scripts_<stamp>/               client modules, when the executor can

	It probes the paths it can actually write and says which one it used. If the
	executor has no usable file API, everything is printed to the console and
	the panel says `files off`.

	One file, two modes
		dump     run it in a server and play. This is the default; it writes the
		         report and all the sections below.
		strings  set _G.ZOSAMURAI_DUMP_FILE to a script path and run it. It reads
		         that file as text and lists its protector, verbs, remote-like
		         names, asset ids and strings. It never runs the file.

	What it captures
		context        place, job, executor, ping, camera, lighting
		local player   humanoid, root, velocity, parts, tool, backpack
		players        team, leaderstats, values, attributes, distance
		teams          the Teams service and its members
		remotes        every Remote*/Bindable* with class, path, listeners, attrs
		listeners      who is connected to each remote, with file:line
		incoming       every OnClientEvent argument (live), grouped by remote
		outgoing       every FireServer / InvokeServer with arguments
		clicks         every left click and Tool.Activated with the hit target,
		               			               its humanoid health and owner, plus every
		               			               humanoid inside the swing cone - the attack evidence
		combat         swings, every hp change on every humanoid (damage you take
		               and damage dealt), kills/deaths, block/parry/feint state,
		               damage popups, combat-named remotes, per-weapon stats
		money          every money value/attribute with old->new deltas, the
		               leaderstats balance, balance labels, and which call or
		               event paid out (credited within 3 s of a gain)
		skins          every tool's mesh/texture/colour/effects diffed on change,
		               the character look, skin-named remotes, every asset id
		targets        every live humanoid (players and NPCs) with path, health
		               and distance; a kill order with line of sight and camera
		               yaw/pitch per target; which remote and argument carried
		               which target and which calls preceded a kill (weapon parts too)
		code mining    the FireServer/InvokeServer call sites in the decompiled
		               client with the receiver's definition (capped), the remote
		               names the source uses, combat config numbers, the hit path
		               and string constants - the payload hooks cannot see
		actions        parry / block calls with their arguments and the key that was
		               pressed, plus every outgoing attack call after which a
		               humanoid lost health - the auto parry / kill all recipes
		build plan     per goal (parry, kill, kill all, skin changer, auto money)
		               which checks pass and the exact thing still missing

		scripts        every Script/LocalScript/ModuleScript, best ones saved
		config tables  getgc tables shaped like combat/economy config
		strings        string constants inside functions (remote and state names)
		values         every *Value object and what it holds
		attributes     every scanned instance carrying attributes
		tags           CollectionService tags
		gui            PlayerGui tree (killfeed, shop, round UI)
		workspace      class census, models, spawns, part names
		trace          position/velocity/health/tool at TRACE_HZ
		samples        new and removed children every SAMPLE_EVERY seconds
		game log       LogService history, live messages, script errors

	v6 adds stage logging and a watchdog. Every step prints `STAGE <name>` and
	`STAGE <name> done in <sec>`; a stall prints `STALL <sec> during stage=<name>`
	and a long stage prints `WAIT stage=<name>`. A run that used to sit on
	"starting" now names the stage it is in. The heavy walks yield every 24 nodes
	or 40 ms and stop at a wall-clock budget, so one big workspace cannot freeze
	the client.

	v8 timing fix: the budgets used os.clock, which counts CPU time in Roblox. A
	walk that yields a lot uses little CPU, so a 15 s budget could mean minutes and
the panel sat at "0.7 s" inside the sweep. Deadlines, stage times and durations
	use the wall clock (DateTime) when the executor has it. `getscriptbytecode` is
off by default because it was the slowest call in the walk.

	AUTO PARRY / KILL ALL data: every remote call whose name (or string argument)
	says parry, block or guard is kept with its exact arguments and the key that was
	pressed within one second. Every outgoing attack call followed by a health drop
	on an NPC is kept as a proven chain. The report prints the path, a ready call
	text and the argument that carried the target. The dump still sends nothing.

	Read-only, with one exception: outgoing calls are recorded by wrapping
	`__namecall` (via hookmetamethod, then rawset). Some executors install that
	and never route a call through it - Solara 3.0 does exactly that - so when the
	self-test sees no namecall, every remote's FireServer/InvokeServer is wrapped
	with hookfunction instead. Either way the report's `capture=` line says what
	is live, everything is restored at the end, and a watchdog restores it if the
	thread is stopped. `_G.ZOSAMURAI_DUMP_CALLS = false` turns it all off.

	Settings, before running:
		_G.ZOSAMURAI_DUMP_SECONDS       45   live window, 10-300
		_G.ZOSAMURAI_DUMP_SAMPLE_EVERY  3    seconds between tree diffs
		_G.ZOSAMURAI_DUMP_TRACE_HZ      10   trace rows per second
		_G.ZOSAMURAI_DUMP_CALLS         true wrap __namecall for outgoing calls
		_G.ZOSAMURAI_DUMP_INDEX         false also wrap __index (dot-cached calls)
		_G.ZOSAMURAI_DUMP_DEEP          true getgc / listeners / script save
		_G.ZOSAMURAI_DUMP_SCRIPTS_MAX   40   max client modules saved
		_G.ZOSAMURAI_DUMP_MINE          true mine the decompiled client source
		_G.ZOSAMURAI_DUMP_MINE_MAX      40   max scripts mined (saved set)
		_G.ZOSAMURAI_DUMP_MINE_MS       8000 mining time budget
		_G.ZOSAMURAI_DUMP_LOS           true line-of-sight raycasts for kill order
		_G.ZOSAMURAI_DUMP_GC_MS         1500 heap scan budget
		_G.ZOSAMURAI_DUMP_PANEL         true on-screen status panel
		_G.ZOSAMURAI_DUMP_PRINT         true echo every log line to the console
		_G.ZOSAMURAI_DUMP_VERBOSE       true log every call, event and key press
		_G.ZOSAMURAI_DUMP_FILE          nil  a script path: strings mode instead
		_G.ZOSAMURAI_STRINGS_MAX_BYTES  8 MB largest file strings mode will read
		_G.ZOSAMURAI_DUMP_SWEEP         true walk the whole tree (false = skip it)
		_G.ZOSAMURAI_BYTECODE           false getscriptbytecode sizes (slowest call)
		_G.ZOSAMURAI_DUMP_SWEEP_MS      6000 sweep budget in ms, wall clock
		_G.ZOSAMURAI_DUMP_REPORT_MS     4000 slowest report rewrite interval

	Run it in a server, fight for the window, then copy the files from the
	executor workspace into zosamurai/dumps/ in this repo.
=============================================================================]]--

print("[ZoSamurai] deep dump v8 starting")

if type(_G.ZoSamuraiDump) == "table" and type(_G.ZoSamuraiDump.Stop) == "function" then
	pcall(_G.ZoSamuraiDump.Stop)
end

local D = {}

--===========================================================================
-- settings
--===========================================================================

D.GAME = "ZoSamurai"
D.BUILD = "deep dump v8 (dump + strings mode)"

local ENV = _G
do
	local ok, fn = pcall(function() return getgenv end)
	if ok and type(fn) == "function" then
		local okEnv, value = pcall(fn)
		if okEnv and type(value) == "table" then ENV = value end
	end
end

function D.has(name)
	-- getgenv() and _G can be different tables on some executors (Solara keeps
	-- getrawmetatable in the executor env, not in _G), so check both.
	if type(ENV[name]) == "function" then return true end
	return type(_G[name]) == "function"
end

function D.setting(name, fallback)
	local value = ENV[name]
	if value == nil then value = _G[name] end
	if value == nil then return fallback end
	return value
end

D.ROOT = "zosamurai"
D.SECONDS = tonumber(D.setting("ZOSAMURAI_DUMP_SECONDS", 45)) or 45
if D.SECONDS < 10 then D.SECONDS = 10 end
if D.SECONDS > 300 then D.SECONDS = 300 end

D.SAMPLE_EVERY = tonumber(D.setting("ZOSAMURAI_DUMP_SAMPLE_EVERY", 3)) or 3
D.FLUSH = tonumber(D.setting("ZOSAMURAI_DUMP_FLUSH", 0.2)) or 0.2
D.TRACE_HZ = tonumber(D.setting("ZOSAMURAI_DUMP_TRACE_HZ", 10)) or 10
D.GC_MS = tonumber(D.setting("ZOSAMURAI_DUMP_GC_MS", 1500)) or 1500
D.MAX_SCRIPTS = tonumber(D.setting("ZOSAMURAI_DUMP_SCRIPTS_MAX", 40)) or 40
D.MAX_CALLS = 300
D.MAX_EVENTS = 400
D.MAX_MINE = tonumber(D.setting("ZOSAMURAI_DUMP_MINE_MAX", D.MAX_SCRIPTS)) or D.MAX_SCRIPTS
D.MINE = D.setting("ZOSAMURAI_DUMP_MINE", true) ~= false
D.MINE_MS = tonumber(D.setting("ZOSAMURAI_DUMP_MINE_MS", 8000)) or 8000
D.LOS = D.setting("ZOSAMURAI_DUMP_LOS", true) ~= false
D.NODE_CAP = 22000
D.MAX_ATTRS = 400
D.MAX_TAGS = 400
D.MAX_KEYWORDS = 1200
D.MAX_TRACE = 1500
D.MAX_CALL_REMOTES = 400
D.TRACK_CALLS = D.setting("ZOSAMURAI_DUMP_CALLS", true) ~= false
D.TRACK_INDEX = D.setting("ZOSAMURAI_DUMP_INDEX", false) == true
D.DEEP = D.setting("ZOSAMURAI_DUMP_DEEP", true) ~= false
D.SAVE_SCRIPTS = D.setting("ZOSAMURAI_DUMP_SAVE_SCRIPTS", true) ~= false
D.SHOW_PANEL = D.setting("ZOSAMURAI_DUMP_PANEL", true) ~= false
D.PRINT_LIVE = D.setting("ZOSAMURAI_DUMP_PRINT", true) ~= false
D.VERBOSE = D.setting("ZOSAMURAI_DUMP_VERBOSE", true) ~= false
-- strings mode: set one of these to a file path and the script reads that file
-- as text instead of running the live dump
D.FILE = D.setting("ZOSAMURAI_DUMP_FILE", nil)
if D.FILE == nil or D.FILE == "" then
	local mode = D.setting("ZOSAMURAI_MODE", nil)
	if type(mode) == "string" and string.lower(mode) == "strings" then D.FILE = "" end
end
D.SWEEP_MS = tonumber(D.setting("ZOSAMURAI_DUMP_SWEEP_MS", 6000)) or 6000
D.SWEEP = D.setting("ZOSAMURAI_DUMP_SWEEP", true) ~= false
D.BYTECODE = D.setting("ZOSAMURAI_BYTECODE", false) == true
D.REPORT_MS = tonumber(D.setting("ZOSAMURAI_DUMP_REPORT_MS", 4000)) or 4000

-- Words that find a samurai fighting game's plumbing. The dump greps every
-- path, value, attribute and heap table for these.
D.WORDS = {
	"sword", "blade", "katana", "samurai", "slash", "swing", "combo", "parry",
	"block", "guard", "dodge", "dash", "kick", "feint", "stamina", "health",
	"damage", "hit", "hurt", "kill", "attack", "weapon", "tool", "skin",
	"enemy", "mob", "boss", "wave", "round", "match", "arena", "duel",
	"level", "xp", "exp", "coin", "cash", "gold", "yen", "money", "soul",
	"shard", "shop", "price", "cost", "buy", "upgrade", "enchant", "rebirth",
	"rank", "quest", "reward", "loot", "drop", "rarity", "trading", "trade",
	"clan", "spawn", "respawn", "team", "score", "point", "gui", "ui",
	-- confirmed Zo Samurai paths: hitbox config, finishers, combat/weapon shops
	"hbox", "hitbox", "finisher", "config", "slayers", "crucible", "stat",
}

D.CONFIG_WORDS = {
	"damage", "combo", "parry", "block", "stamina", "cooldown", "range",
	"speed", "price", "cost", "yen", "soul", "shard", "rarity", "drop",
	"durability", "hitbox", "windup", "recovery", "knockback", "guardbreak",
}

--===========================================================================
-- time
--===========================================================================

-- os.clock() in Roblox counts CPU time, not real time. A walk that yields
-- often uses very little CPU, so a "15 s" budget could run for minutes and the
-- panel sat at "0.7 s" while the sweep was still working. When the executor has
-- DateTime, use the wall clock for every deadline, stage time and duration.
D.CLOCK = function() return os.clock() end
do
	local ok, ms = pcall(function() return DateTime.now().UnixTimestampMillis end)
	if ok and type(ms) == "number" then
		D.WALL = true
		D.CLOCK = function()
			local good, value = pcall(function() return DateTime.now().UnixTimestampMillis end)
			if good and type(value) == "number" then return value / 1000 end
			return os.clock()
		end
	end
end

D.start = D.CLOCK()

function D.now()
	return D.CLOCK() - D.start
end

function D.two(value)
	if value < 10 then return "0" .. tostring(value) end
	return tostring(value)
end

function D.stamp()
	-- An executor sandbox can hide os.date. Format the UTC time with os.time
	-- first, then try os.date, then a plain counter - never a bare number.
	local okTime, nowTime = pcall(function() return os.time() end)
	if okTime and type(nowTime) == "number" then
		local millis = math.floor((os.clock() % 1) * 1000)
		local okDate, value = pcall(function()
			if type(os.date) ~= "function" then error("no os.date") end
			return os.date("%Y%m%d_%H%M%S", nowTime)
		end)
		if okDate and type(value) == "string" then
			return string.format("%s_%03d", value, millis)
		end
		-- no os.date: 86400 seconds per day, the real calendar date can skip,
		-- but the name stays unique and sortable
		local days = math.floor(nowTime / 86400)
		local secs = nowTime % 86400
		return string.format("%d_%s%s%s_%03d", days,
			D.two(math.floor(secs / 3600)), D.two(math.floor((secs % 3600) / 60)), D.two(secs % 60), millis)
	end
	return string.format("run_%d", math.floor((os.clock() or 0) * 1000))
end

function D.sleep(seconds)
	if type(task) == "table" and type(task.wait) == "function" then
		task.wait(seconds)
	elseif type(wait) == "function" then
		wait(seconds)
	end
end

function D.atan2(y, x)
	local ok, value = pcall(function() return math.atan2(y, x) end)
	if ok and type(value) == "number" then return value end
	ok, value = pcall(function() return math.atan(y, x) end)
	if ok and type(value) == "number" then return value end
	if x > 0 then return math.atan(y / x) end
	if x < 0 and y >= 0 then return math.atan(y / x) + math.pi end
	if x < 0 then return math.atan(y / x) - math.pi end
	if y > 0 then return math.pi / 2 end
	if y < 0 then return -math.pi / 2 end
	return 0
end

function D.acos(value)
	if value > 1 then value = 1 elseif value < -1 then value = -1 end
	local ok, result = pcall(function() return math.acos(value) end)
	if ok and type(result) == "number" then return result end
	return math.pi / 2 - math.atan(value / math.sqrt(1 - value * value))
end

function D.safe(label, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then
		D.state.errors = (D.state.errors or 0) + 1
		if D.log then
			D.log.add("ERR " .. tostring(label) .. ": " .. tostring(err))
		end
		return false, err
	end
	return true
end

D.STAMP = D.stamp()

--===========================================================================
-- stages, frames, watchdog
--===========================================================================

-- v6: every step of the run names itself before it starts. If the client freezes
-- or a stage yields forever, the live log and the panel show exactly which stage
-- was running, so "stuck on starting" becomes a named stage with a time.

D.stages = { rows = {}, times = {}, order = {}, current = nil, startedAt = 0, lastNote = 0 }

function D.deadline(ms)
	local at = D.CLOCK() + (math.max(0, tonumber(ms) or 0) / 1000)
	return function() return D.CLOCK() > at end
end

-- one frame, so the client can draw and the panel can tick
function D.frame()
	if type(task) == "table" and type(task.wait) == "function" then
		pcall(task.wait)
	elseif type(wait) == "function" then
		pcall(wait)
	end
end

function D.stages.start(name)
	name = tostring(name)
	D.stages.current = name
	D.stages.startedAt = D.CLOCK()
	D.stages.lastNote = D.CLOCK()
	D.stages.order[#D.stages.order + 1] = name
	local text = string.format("STAGE %s  (t=%.2fs)", name, D.now())
	if D.log then
		D.log.add(text)
	else
		print("[ZoSamurai] " .. text)
	end
	if D.panel and D.panel.setStatus then pcall(D.panel.setStatus, ">> " .. name) end
end

function D.stages.done(name)
	name = name or D.stages.current
	local spent = 0
	if name ~= nil and D.stages.current == name then
		spent = D.CLOCK() - D.stages.startedAt
		D.stages.current = nil
	end
	if name ~= nil then
		D.stages.times[name] = (D.stages.times[name] or 0) + spent
		if D.log then
			D.log.add(string.format("STAGE %s done in %.3fs", tostring(name), spent))
			if spent >= 1 then
				D.log.add(string.format("SLOW %s took %.2fs", tostring(name), spent))
			end
		end
	end
	return spent
end

function D.stages.run(name, fn, ...)
	D.stages.start(name)
	local ok, err = pcall(fn, ...)
	D.stages.done(name)
	if not ok then
		D.state.errors = (D.state.errors or 0) + 1
		if D.log then D.log.add("ERR " .. tostring(name) .. ": " .. tostring(err)) end
	end
	return ok, err
end

-- D.stage("name") starts a stage; D.stage.done() ends it
D.stage = setmetatable(D.stages, {
	__call = function(self, name) return self.start(name) end,
})

-- Runs beside the main thread. It cannot stop a C call, but it says when the
-- client froze and how long a stage has been running, and it keeps the panel
-- moving so the window never sits on "starting" for no reason.
D.alive = { beats = 0, worst = 0, stalls = 0, started = false }

function D.alive.start()
	if D.alive.started then return end
	D.alive.started = true
	if type(task) ~= "table" or type(task.spawn) ~= "function" then
		if D.log then D.log.add("watchdog: no task.spawn, stage times are still logged") end
		return
	end
	pcall(task.spawn, function()
		while D.state.running do
			local before = D.CLOCK()
			task.wait(0.5)
			local gap = D.CLOCK() - before
			D.alive.beats = D.alive.beats + 1
			if gap > 1 then
				D.alive.stalls = D.alive.stalls + 1
				D.state.stalls = D.alive.stalls
				if gap > D.alive.worst then D.alive.worst = gap end
				if D.log then
					D.log.add(string.format("STALL %.2fs during stage=%s (the client froze; rows before it are saved)",
						gap, tostring(D.stages.current)))
				end
			end
			if D.stages.current and D.CLOCK() - D.stages.lastNote >= 3 then
				D.stages.lastNote = D.CLOCK()
				if D.log then
					D.log.add(string.format("WAIT stage=%s %.1fs  nodes=%d remotes=%d calls=%d",
						tostring(D.stages.current), D.CLOCK() - D.stages.startedAt,
						D.data.nodes, #D.data.remotes, D.calls.count))
				end
			end
			pcall(D.panel.update)
			pcall(D.log.flush)
		end
	end)
end

D.state = {
	running = true,
	calls = 0,
	incoming = 0,
	clicks = 0,
	samples = 0,
	anims = 0,
	codeScripts = 0,
	fireSites = 0,
	codeRefs = 0,
	samplePasses = 0,
	swings = 0,
	hits = 0,
	kills = 0,
	deaths = 0,
	taken = 0,
	money = 0,
	skinChanges = 0,
	targetCalls = 0,
	npcs = 0,
	errors = 0,
	reportWrites = 0,
	reportBytes = 0,
	reportOk = false,
	split = false,
	stopped = false,
	stalls = 0,
}

D.panel = {}

--===========================================================================
-- basics
--===========================================================================

function D.cls(inst)
	local ok, value = pcall(function() return inst.ClassName end)
	if ok and value ~= nil then return tostring(value) end
	return "?"
end

function D.nm(inst)
	local ok, value = pcall(function() return inst.Name end)
	if ok and value ~= nil then return tostring(value) end
	return "?"
end

function D.full(inst)
	local ok, value = pcall(function() return inst:GetFullName() end)
	if ok and value ~= nil then return value end
	return D.nm(inst)
end

function D.kids(inst)
	local ok, value = pcall(function() return inst:GetChildren() end)
	if ok and type(value) == "table" then return value end
	return {}
end

function D.svc(name)
	local ok, value = pcall(function() return game:GetService(name) end)
	if ok then return value end
	return nil
end

function D.get(inst, key)
	if inst == nil then return nil end
	local ok, value = pcall(function() return inst[key] end)
	if ok then return value end
	return nil
end

function D.pcallValue(inst, key)
	local ok, value = pcall(function() return inst[key] end)
	if ok then return value, true end
	return nil, false
end

function D.attrText(inst)
	if inst == nil or type(inst.GetAttributes) ~= "function" then return nil end
	local ok, map = pcall(function() return inst:GetAttributes() end)
	if not ok or type(map) ~= "table" then return nil end
	local keys = {}
	for key in pairs(map) do keys[#keys + 1] = tostring(key) end
	if #keys == 0 then return nil end
	table.sort(keys)
	local parts = {}
	for _, key in ipairs(keys) do
		parts[#parts + 1] = key .. "=" .. D.fmt(map[key])
	end
	return table.concat(parts, " ")
end

D.CollectionService = D.svc("CollectionService")

function D.tagText(inst)
	if D.CollectionService == nil then return nil end
	local ok, list = pcall(function() return D.CollectionService:GetTags(inst) end)
	if not ok or type(list) ~= "table" or #list == 0 then return nil end
	return table.concat(list, ",")
end

function D.conn(inst, class)
	if type(getconnections) ~= "function" then return nil end
	local target = inst
	if class == "RemoteEvent" or class == "UnreliableRemoteEvent" then
		target = D.get(inst, "OnClientEvent") or inst
	elseif class == "BindableEvent" then
		target = D.get(inst, "Event") or inst
	elseif class == "RemoteFunction" or class == "BindableFunction" then
		target = D.get(inst, "OnClientInvoke") or inst
	end
	local ok, list = pcall(getconnections, target)
	if ok and type(list) == "table" then return #list end
	return nil
end

--===========================================================================
-- formatting
--===========================================================================

function D.fmt(value, depth)
	depth = depth or 0
	if value == nil then return "nil" end
	local kind = type(value)
	if kind == "string" then
		local text = value:gsub("\n", "\\n"):gsub("\r", "\\r"):gsub("\t", "\\t")
		if #text > 160 then text = string.sub(text, 1, 160) .. "..." end
		return '"' .. text .. '"'
	elseif kind == "number" then
		if value ~= value then return "nan" end
		if value == math.floor(value) and math.abs(value) < 1e15 then
			return string.format("%d", value)
		end
		return string.format("%.4g", value)
	elseif kind == "boolean" then
		return tostring(value)
	elseif kind == "table" then
		if depth >= 2 then return "{...}" end
		local parts = {}
		local seen = 0
		for key, item in pairs(value) do
			seen = seen + 1
			if seen > 8 then
				parts[#parts + 1] = "..."
				break
			end
			parts[#parts + 1] = tostring(key) .. "=" .. D.fmt(item, depth + 1)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end

	local okType, typeName = pcall(function() return typeof(value) end)
	if okType and typeName == "Instance" then
		return D.cls(value) .. "(" .. D.full(value) .. ")"
	elseif okType and typeName == "Vector3" then
		return string.format("V3(%.1f, %.1f, %.1f)", value.X, value.Y, value.Z)
	elseif okType and typeName == "Vector2" then
		return string.format("V2(%.1f, %.1f)", value.X, value.Y)
	elseif okType and typeName == "CFrame" then
		local p = value.Position
		return string.format("CF(%.1f, %.1f, %.1f)", p.X, p.Y, p.Z)
	elseif okType and typeName == "Color3" then
		return string.format("RGB(%d,%d,%d)",
			math.floor(value.R * 255 + 0.5),
			math.floor(value.G * 255 + 0.5),
			math.floor(value.B * 255 + 0.5))
	elseif okType and typeName == "EnumItem" then
		return tostring(value)
	elseif okType and typeName == "buffer" then
		return "buffer(" .. tostring(D.hex(value, 24)) .. ")"
	end
	local okString, text = pcall(tostring, value)
	if okString then return text end
	return "?"
end

function D.hex(value, limit)
	if type(buffer) ~= "table" and type(buffer) ~= "userdata" then return "?" end
	local okLen, size = pcall(function() return #value end)
	if not okLen then
		local okBuffer, length = pcall(function() return buffer.len(value) end)
		if okBuffer then size = length end
	end
	if type(size) ~= "number" then return "?" end
	local cap = math.min(size, limit or 64)
	local ok, text = pcall(function()
		local parts = {}
		for index = 0, cap - 1 do
			parts[#parts + 1] = string.format("%02x", buffer.readu8(value, index))
		end
		if size > cap then parts[#parts + 1] = "..." end
		return table.concat(parts, " ")
	end)
	if ok then return text end
	return "?"
end

function D.argsText(args, count)
	local parts = {}
	for index = 1, (count or #args) do
		parts[#parts + 1] = D.fmt(args[index])
	end
	return table.concat(parts, ", ")
end

function D.argsTypes(args, count)
	local parts = {}
	for index = 1, (count or #args) do
		local ok, name = pcall(function() return typeof(args[index]) end)
		parts[#parts + 1] = ok and tostring(name) or type(args[index])
	end
	return table.concat(parts, ",")
end

--===========================================================================
-- file io: this is the part that has to survive a strict executor
--===========================================================================

D.io = {
	mode = "off",
	reason = "not tried",
	dir = nil,
	report = nil,
	live = nil,
	events = nil,
	scripts = nil,
	writes = 0,
	bytes = 0,
	probeLog = {},
}

function D.io.ensurePath(path)
	if path == nil or path == "" then return true end
	if type(makefolder) ~= "function" then return true end
	-- An existing folder makes some executors throw on makefolder; that is not an
	-- error. Only a missing folder after the attempt is.
	local built = ""
	for segment in string.gmatch(path, "[^/\\]+") do
		if built == "" then
			built = segment
		else
			built = built .. "/" .. segment
		end
		pcall(makefolder, built)
		if type(isfolder) == "function" then
			local ok, isDir = pcall(isfolder, built)
			if ok and isDir == false then
				return false, "isfolder(" .. built .. ")=false"
			end
		end
	end
	return true
end

function D.io.probe(dir)
	if type(writefile) ~= "function" then
		return false, "no writefile (executor cannot write files)"
	end
	local okPath, why = D.io.ensurePath(dir)
	if not okPath then return false, tostring(why) end
	local probePath = (dir == "" and "zosamurai_probe.tmp" or (dir .. "/zosamurai_probe.tmp"))
	local okWrite, err = pcall(writefile, probePath, "zosamurai probe")
	if not okWrite then
		return false, "writefile failed: " .. tostring(err)
	end
	if type(readfile) == "function" then
		local okRead, text = pcall(readfile, probePath)
		if not okRead then
			return false, "readfile failed: " .. tostring(text)
		end
		if text ~= "zosamurai probe" then
			return false, "readfile returned different bytes"
		end
	end
	if type(delfile) == "function" then pcall(delfile, probePath) end
	return true
end

function D.io.setup()
	local candidates = { D.ROOT .. "/dumps", D.ROOT, "" }
	D.io.probeLog = {}
	for _, dir in ipairs(candidates) do
		local label = (dir == "" and "workspace root" or dir)
		local ok, why = D.io.probe(dir)
		D.io.probeLog[#D.io.probeLog + 1] = string.format("%-20s %s%s", label, ok and "ok" or "no",
			ok and "" or (" (" .. tostring(why) .. ")"))
		if ok then
			D.io.dir = dir
			D.io.mode = "on"
			D.io.reason = label
			break
		end
	end
	if D.io.mode ~= "on" then
		D.io.mode = "off"
		D.io.dir = nil
		return false
	end
	local prefix = (D.io.dir == "" and "" or (D.io.dir .. "/"))
	D.io.report = prefix .. D.GAME .. "_dump_" .. D.STAMP .. ".txt"
	D.io.live = prefix .. D.GAME .. "_live_" .. D.STAMP .. ".log"
	D.io.events = prefix .. D.GAME .. "_events_" .. D.STAMP .. ".txt"
	D.io.scripts = prefix .. "scripts_" .. D.STAMP
	return true
end

function D.io.write(path, text)
	if type(writefile) ~= "function" then return false, "no writefile" end
	local ok, err = pcall(writefile, path, text)
	if ok then
		D.io.writes = D.io.writes + 1
		D.io.bytes = D.io.bytes + #text
		return true
	end
	return false, tostring(err)
end

function D.io.saveReport(text)
	if D.io.mode ~= "on" then return false, "files off" end
	local ok, err = D.io.write(D.io.report, text)
	if ok then
		D.state.reportOk = true
		D.state.reportBytes = #text
		D.state.reportWrites = D.state.reportWrites + 1
		return true
	end
	-- A single large write can be refused. Split it so the run still keeps data.
	local chunkSize = 200000
	local parts = 0
	local index = 1
	while index <= #text do
		local piece = string.sub(text, index, index + chunkSize - 1)
		local name = string.format("%s.part%d", D.io.report, parts + 1)
		if not D.io.write(name, piece) then
			return false, "split write failed at part " .. (parts + 1)
		end
		parts = parts + 1
		index = index + chunkSize
	end
	D.state.reportOk = parts > 0
	D.state.split = true
	D.state.reportBytes = #text
	D.state.reportWrites = D.state.reportWrites + 1
	return parts > 0, "written in " .. parts .. " parts"
end

--===========================================================================
-- live log
--===========================================================================

D.log = {
	queue = {},
	events = {},
	all = {},
	total = 0,
	dropped = 0,
	eventsDropped = 0,
	flushes = 0,
	bytes = 0,
	lastRewrite = -10,
	pending = "",
}

function D.log.add(text)
	local row = string.format("%8.3fs %s", D.now(), text)
	D.log.total = D.log.total + 1
	if #D.log.all < 30000 then
		D.log.all[#D.log.all + 1] = row
	end
	if #D.log.queue >= 4000 then
		D.log.dropped = D.log.dropped + 1
	else
		D.log.queue[#D.log.queue + 1] = row
	end
	if D.PRINT_LIVE then
		print("[ZoSamurai] " .. row)
	end
end

function D.log.event(text)
	local row = string.format("%8.3fs %s", D.now(), text)
	if #D.log.all < 30000 then
		D.log.all[#D.log.all + 1] = row
	end
	if #D.log.events >= 4000 then
		D.log.eventsDropped = D.log.eventsDropped + 1
		return
	end
	D.log.events[#D.log.events + 1] = row
end

function D.log.flush()
	if D.io.mode ~= "on" then
		-- Files are off: keep the rows so the console dump still has them, and
		-- retry the file setup a few times in case the game was still loading.
		D.log.offline = (D.log.offline or 0) + 1
		if D.log.offline % 20 == 0 then
			D.io.setup()
			if D.io.mode == "on" then
				D.log.add("files came on late: " .. tostring(D.io.reason))
			end
		end
		return
	end
	if #D.log.queue > 0 then
		local text = table.concat(D.log.queue, "\n") .. "\n"
		if type(appendfile) == "function" then
			pcall(appendfile, D.io.live, text)
		else
			D.log.pending = D.log.pending .. text
		end
		D.log.bytes = D.log.bytes + #text
		D.log.flushes = D.log.flushes + 1
		D.log.queue = {}
	end
	if #D.log.events > 0 then
		local text = table.concat(D.log.events, "\n") .. "\n"
		if type(appendfile) == "function" then
			pcall(appendfile, D.io.events, text)
		else
			-- no appendfile: the rows are in D.log.all, so the live rewrite keeps them
			D.log.pending = D.log.pending .. text
		end
		D.log.events = {}
	end
	if type(appendfile) ~= "function" then
		-- no appendfile: rewrite the accumulated log every 2 seconds
		if D.now() - D.log.lastRewrite >= 2 then
			D.log.lastRewrite = D.now()
			D.io.write(D.io.live, table.concat(D.log.all, "\n") .. "\n")
		end
	end
end

function D.log.header()
	D.log.add(string.format("BUILD %s  place=%s  executor=%s",
		D.BUILD, tostring(D.get(game, "PlaceId")), tostring(D.executor)))
	D.log.add("files=" .. D.io.mode .. " (" .. tostring(D.io.reason) .. ")")
	D.log.add("report=" .. tostring(D.io.report))
	D.log.add("live=" .. tostring(D.io.live))
	D.log.add("events=" .. tostring(D.io.events))
	D.log.add("window=" .. tostring(D.SECONDS) .. "s  calls=" .. tostring(D.TRACK_CALLS)
		.. "  deep=" .. tostring(D.DEEP))
	D.log.flush()
end

--===========================================================================
-- on-screen panel (proof that it is running, and where it writes)
--===========================================================================

function D.panel.parents()
	local list = {}
	if type(gethui) == "function" then
		local ok, gui = pcall(gethui)
		if ok and gui then list[#list + 1] = gui end
	end
	local players = D.svc("Players")
	local player = players and D.get(players, "LocalPlayer")
	if player then
		local gui = D.get(player, "PlayerGui")
		if gui then list[#list + 1] = gui end
	end
	local okCore, core = pcall(function() return game:GetService("CoreGui") end)
	if okCore and core then list[#list + 1] = core end
	return list
end

function D.panel.build()
	if D.SHOW_PANEL == false then return end
	if type(Instance) ~= "table" and type(Instance) ~= "userdata" then return end
	local ok = pcall(function()
		local parents = D.panel.parents()
		if #parents == 0 then return end
		local gui = Instance.new("ScreenGui")
		gui.Name = "ZoSamuraiDumpPanel"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 10

		local frame = Instance.new("Frame")
		frame.Name = "Panel"
		frame.Size = UDim2.new(0, 330, 0, 138)
		frame.Position = UDim2.new(1, -340, 0, 10)
		frame.BackgroundColor3 = Color3.new(0.05, 0.05, 0.07)
		frame.BackgroundTransparency = 0.12
		frame.BorderSizePixel = 0

		local status = Instance.new("TextLabel")
		status.Size = UDim2.new(1, -16, 0, 20)
		status.Position = UDim2.new(0, 8, 0, 6)
		status.BackgroundTransparency = 1
		status.TextXAlignment = Enum.TextXAlignment.Left
		status.TextColor3 = Color3.new(0.4, 1, 0.5)
		status.Font = Enum.Font.Code
		status.TextSize = 14
		status.Text = "LOGGING"

		local counters = Instance.new("TextLabel")
		counters.Size = UDim2.new(1, -16, 0, 64)
		counters.Position = UDim2.new(0, 8, 0, 26)
		counters.BackgroundTransparency = 1
		counters.TextXAlignment = Enum.TextXAlignment.Left
		counters.TextColor3 = Color3.new(0.85, 0.85, 0.9)
		counters.Font = Enum.Font.Code
		counters.TextSize = 13
		counters.Text = "starting"

		local paths = Instance.new("TextLabel")
		paths.Size = UDim2.new(1, -16, 0, 38)
		paths.Position = UDim2.new(0, 8, 0, 92)
		paths.BackgroundTransparency = 1
		paths.TextXAlignment = Enum.TextXAlignment.Left
		paths.TextYAlignment = Enum.TextYAlignment.Top
		paths.TextColor3 = Color3.new(0.7, 0.7, 0.75)
		paths.Font = Enum.Font.Code
		paths.TextSize = 12
		paths.TextWrapped = true
		paths.Text = tostring(D.io.report)

		frame.Parent = gui
		status.Parent = frame
		counters.Parent = frame
		paths.Parent = frame
		gui.Parent = parents[1]

		if type(syn) == "table" and type(syn.protect_gui) == "function" then
			pcall(syn.protect_gui, gui)
		elseif type(protectgui) == "function" then
			pcall(protectgui, gui)
		end

		D.panel.refs = { gui = gui, frame = frame, status = status, counters = counters, paths = paths }
		D.panel.mode = (parents[1] == D.panel.parents()[3]) and "CoreGui" or "gui"
	end)
	if not ok then
		D.panel.refs = nil
	end
end

function D.panel.setStatus(text)
	D.panel.statusText = tostring(text)
	if D.panel.refs and D.panel.refs.status then
		pcall(function()
			D.panel.refs.status.Text = string.format("%s  %5.1fs / %ds", tostring(text), D.now(), D.SECONDS)
		end)
	end
end

function D.panel.update(final)
	if D.SHOW_PANEL == false then return end
	local ok = pcall(function()
		if D.panel.refs == nil then
			D.panel.build()
			return
		end
		local refs = D.panel.refs
		if refs.frame.Parent == nil then
			D.panel.build()
			return
		end
		local label = D.panel.statusText or "LOGGING"
		local blink = (math.floor(D.now() * 2) % 2 == 0) and label or (label .. " .")
		if final then blink = "DUMP SAVED" end
		refs.status.Text = string.format("%s   %5.1fs / %ds", blink, D.now(), D.SECONDS)
		refs.status.TextColor3 = final and Color3.new(0.4, 0.8, 1) or Color3.new(0.4, 1, 0.5)
		local capture = "DEAD"
		if D.state.calls > 0 then capture = "LIVE" elseif (D.hook.functionHooks or 0) > 0 then capture = "HOOKED" end
		local top = D.targets.killOrder and D.targets.killOrder[1]
		refs.counters.Text = string.format("remotes=%d calls=%d in=%d clicks=%d\nswings=%d anim=%d kills=%d errors=%d\nmoney=%d skins=%d npc=%d targeted=%d\ncap=%s top=%s",
			#D.data.remotes, D.state.calls, D.state.incoming, D.state.clicks,
			D.state.swings, D.state.anims, D.state.kills, D.state.errors,
			D.state.money, D.state.skinChanges, D.state.npcs, D.state.targetCalls,
			capture, top and string.format("%s@%.1f", top.name, top.dist or 0) or "-")
		local state = D.io.mode == "on" and "writes=" or "files off: "
		refs.paths.Text = (D.io.mode == "on")
			and (tostring(D.io.report) .. "\n" .. tostring(D.io.live))
			or (state .. tostring(D.io.reason))
	end)
end

function D.panel.destroy()
	if D.panel.refs and D.panel.refs.gui then
		pcall(function() D.panel.refs.gui:Destroy() end)
	end
	D.panel.refs = nil
end
--===========================================================================
-- sweep: remotes, modules, values, attributes, tags, census
--===========================================================================

D.sweep = {}

D.data = {
	remotes = {},
	remotePaths = {},
	modules = {},
	values = {},
	attrs = {},
	tags = {},
	keywords = {},
	parts = {},
	models = {},
	classes = {},
	nodes = 0,
	attrChecks = 0,
}

D.REMOTE_CLASSES = {
	RemoteEvent = true,
	UnreliableRemoteEvent = true,
	RemoteFunction = true,
	BindableEvent = true,
	BindableFunction = true,
}

D.COSMETIC = {
	ParticleEmitter = true, Trail = true, Beam = true, Sound = true,
	Smoke = true, Fire = true, Sparkles = true, Attachment = true,
	Weld = true, WeldConstraint = true, Motor6D = true, HingeConstraint = true,
	SpecialMesh = true, Decal = true, Texture = true, Shirt = true,
	Pants = true, ShirtGraphic = true, SurfaceAppearance = true,
	Animation = true, AnimationController = true, HumanoidDescription = true,
}

D.incoming = { rows = {}, count = 0, byRemote = {}, watched = {} }

function D.incoming.keys(args, count)
	local keys = {}
	for index = 1, math.min(count, 6) do
		local value = args[index]
		local key
		local ok, typeName = pcall(function() return typeof(value) end)
		if ok and typeName == "Instance" then
			key = D.nm(value)
		elseif ok and (typeName == "string" or typeName == "number" or typeName == "boolean") then
			key = tostring(value)
		elseif ok and typeName == "table" and type(value) == "table" then
			local inner = {}
			for innerKey in pairs(value) do inner[#inner + 1] = tostring(innerKey) end
			table.sort(inner)
			key = "{" .. table.concat(inner, ",") .. "}"
		end
		if key ~= nil then
			if #key > 40 then key = string.sub(key, 1, 40) end
			keys[#keys + 1] = key
		end
	end
	return table.concat(keys, "|")
end

function D.incoming.push(remote, args, count)
	D.incoming.count = D.incoming.count + 1
	D.state.incoming = D.incoming.count
	local path = D.nm(remote)
	local stat = D.incoming.byRemote[path]
	if stat == nil then
		stat = { path = path, count = 0, types = {}, keys = {}, samples = {} }
		D.incoming.byRemote[path] = stat
	end
	stat.count = stat.count + 1
	local typeText = D.argsTypes(args, count)
	stat.types[typeText] = (stat.types[typeText] or 0) + 1
	local keyText = D.incoming.keys(args, count)
	if keyText ~= "" then
		stat.keys[keyText] = (stat.keys[keyText] or 0) + 1
	end
	if #stat.samples < 4 then
		stat.samples[#stat.samples + 1] = string.format("(%s) %s", typeText, D.argsText(args, count))
	end
	-- full args go to the events file; the live log keeps a short line
	if D.VERBOSE or D.incoming.count <= 40 or D.incoming.count % 25 == 0 or stat.count <= 8 then
		D.log.add(string.format("IN  %s(%s)", path, D.argsText(args, count)))
	end
	D.log.event(string.format("IN  %s [%s] (%s)", path, typeText, D.argsText(args, count)))
	if D.actions then pcall(D.actions.note, remote, "OnClientEvent", args, count, "in") end
	if D.parry then pcall(D.parry.incoming, remote, args, count) end
	pcall(D.combat.incoming, remote, args, count)
	pcall(D.money.incoming, remote, args, count)
	pcall(D.skins.incoming, remote, args, count)
end

function D.incoming.watch(remote, class)
	local path = D.full(remote)
	if D.incoming.watched[path] then return end
	D.incoming.watched[path] = true
	if class ~= "RemoteEvent" and class ~= "UnreliableRemoteEvent" then return end
	local ok = pcall(function()
		remote.OnClientEvent:Connect(function(...)
			local count = select("#", ...)
			local args = { ... }
			pcall(D.incoming.push, remote, args, count)
		end)
	end)
	if not ok then
		D.incoming.watched[path] = nil
	end
end

function D.sweep.inspect(inst, path, class)
	if D.REMOTE_CLASSES[class] and not D.data.remotePaths[path] then
		D.data.remotePaths[path] = true
		D.data.remotes[#D.data.remotes + 1] = {
			inst = inst,
			path = path,
			class = class,
			listeners = D.conn(inst, class),
			attributes = D.attrText(inst),
		}
		if D.hook.remoteSet then D.hook.remoteSet[inst] = true end
		D.incoming.watch(inst, class)
	end

	if class == "Script" or class == "LocalScript" or class == "ModuleScript" then
		local bytes = nil
		-- getscriptbytecode on every module is the slowest call in the walk and
		-- it is the one that froze clients here. Off by default; the module list
		-- is still complete, only the byte sizes are missing.
		if D.BYTECODE and type(getscriptbytecode) == "function" then
			local ok, code = pcall(getscriptbytecode, inst)
			if ok and type(code) == "string" then bytes = #code end
		end
		D.data.modules[#D.data.modules + 1] = {
			inst = inst,
			path = path,
			class = class,
			bytes = bytes,
			name = D.nm(inst),
		}
	end

	if string.sub(class, -5) == "Value" then
		local ok, value = pcall(function() return inst.Value end)
		D.data.values[#D.data.values + 1] = {
			path = path,
			class = class,
			value = ok and value or nil,
		}
		if D.money then pcall(D.money.value, inst, path) end
	end

	if class == "Tool" and D.skins then pcall(D.skins.tool, inst, path) end
	if class == "Tool" and D.parry then pcall(D.parry.add, inst) end

	if D.data.attrChecks < 3500 then
		D.data.attrChecks = D.data.attrChecks + 1
		local attributes = D.attrText(inst)
		if attributes and #D.data.attrs < D.MAX_ATTRS then
			D.data.attrs[#D.data.attrs + 1] = path .. "  [" .. attributes .. "]"
		end
	end

	local tags = D.tagText(inst)
	if tags and #D.data.tags < D.MAX_TAGS then
		D.data.tags[#D.data.tags + 1] = tags .. "  " .. path
	end

	if #D.data.keywords < D.MAX_KEYWORDS then
		local lower = string.lower(path)
		for _, word in ipairs(D.WORDS) do
			if string.find(lower, word, 1, true) then
				D.data.keywords[#D.data.keywords + 1] = string.format("%-12s %-16s %s", word, class, path)
				break
			end
		end
	end

	if class == "Part" or class == "WedgePart" or class == "MeshPart" or class == "TrussPart" or class == "UnionOperation" then
		D.data.parts[D.nm(inst)] = (D.data.parts[D.nm(inst)] or 0) + 1
	end
end

-- budget is per root, so one huge container cannot starve the rest.
-- v6: yield every 180 nodes and stop at the sweep deadline. A big workspace
-- used to run the whole walk on the first frame, which froze the client at
-- "starting" and looked like a stuck script.
function D.sweep.walk(root, depth, maxDepth, budget)
	if depth > maxDepth or budget <= 0 then return 0 end
	if D.sweep.expired and D.sweep.expired() then return 0 end
	local used = 0
	local lastYield = D.CLOCK()
	for _, child in ipairs(D.kids(root)) do
		if used >= budget or D.data.nodes >= D.NODE_CAP then return used end
		if D.sweep.expired and D.sweep.expired() then
			D.sweep.cut = true
			return used
		end
		-- small chunks on purpose: a slow node cannot hold the frame for long
		if D.data.nodes % 24 == 0 or (D.CLOCK() - lastYield) >= 0.04 then
			lastYield = D.CLOCK()
			D.frame()
			pcall(D.panel.update)
		end
		used = used + 1
		D.data.nodes = D.data.nodes + 1
		local class = D.cls(child)
		local path = D.full(child)
		D.safe("inspect", D.sweep.inspect, child, path, class)
		if not D.COSMETIC[class] then
			used = used + D.sweep.walk(child, depth + 1, maxDepth, budget - used)
		end
	end
	return used
end

function D.sweep.roots()
	local list = {}
	local players = D.svc("Players")
	local player = players and D.get(players, "LocalPlayer")
	local roots = {
		{ D.svc("ReplicatedStorage"), 8, 9000 },
		{ workspace, 4, 6000 },
		{ player, 6, 4000 },
		{ D.svc("ReplicatedFirst"), 4, 800 },
		{ D.svc("StarterPack"), 4, 600 },
		{ D.svc("StarterGui"), 3, 400 },
		{ D.svc("Lighting"), 2, 300 },
		{ D.svc("Teams"), 3, 100 },
	}
	for _, entry in ipairs(roots) do
		if entry[1] ~= nil then
			list[#list + 1] = { inst = entry[1], depth = entry[2], budget = entry[3] }
		end
	end
	return list
end

function D.sweep.run()
	D.sweep.expired = D.deadline(D.SWEEP_MS)
	D.sweep.cut = false
	local began = D.CLOCK()
	D.log.add(string.format("sweep start (budget %dms wall clock)", D.SWEEP_MS))
	local roots = D.sweep.roots()
	for _, entry in ipairs(roots) do
		if D.sweep.expired() then
			D.sweep.cut = true
			D.log.add("sweep budget hit before root " .. D.nm(entry.inst))
			break
		end
		local t0 = D.CLOCK()
		D.safe("root", function()
			local class = D.cls(entry.inst)
			D.sweep.inspect(entry.inst, D.full(entry.inst), class)
		end)
		local nodesBefore = D.data.nodes
		local remotesBefore = #D.data.remotes
		local modulesBefore = #D.data.modules
		D.sweep.walk(entry.inst, 1, entry.depth, entry.budget)
		D.log.add(string.format("sweep %s: +%d nodes, +%d remotes, +%d modules (%.2fs)",
			D.nm(entry.inst), D.data.nodes - nodesBefore,
			#D.data.remotes - remotesBefore, #D.data.modules - modulesBefore,
			D.CLOCK() - t0))
		D.frame()
	end
	D.log.add(string.format("sweep done in %.2fs: nodes=%d remotes=%d modules=%d values=%d attrs=%d tags=%d keywords=%d cut=%s",
		D.CLOCK() - began, D.data.nodes, #D.data.remotes, #D.data.modules, #D.data.values,
		#D.data.attrs, #D.data.tags, #D.data.keywords, tostring(D.sweep.cut)))
	if D.sweep.cut then
		D.log.add("sweep was cut by its budget; raise _G.ZOSAMURAI_DUMP_SWEEP_MS for a full walk (the log says where it stopped)")
	end
	D.log.flush()
end

--===========================================================================
-- outgoing calls
--===========================================================================

D.calls = { rows = {}, count = 0, byRemote = {} }

function D.calls.record(remote, method, ...)
	D.calls.count = D.calls.count + 1
	D.state.calls = D.calls.count
	local count = select("#", ...)
	local args = { ... }
	local path = D.full(remote)
	local stat = D.calls.byRemote[path]
	if stat == nil then
		stat = { path = path, count = 0, types = {}, arity = {}, samples = {}, name = D.nm(remote) }
		D.calls.byRemote[path] = stat
	end
	stat.count = stat.count + 1
	stat.method = method
	local typeText = D.argsTypes(args, count)
	stat.types[typeText] = (stat.types[typeText] or 0) + 1
	stat.arity[count] = (stat.arity[count] or 0) + 1
	if #stat.samples < 4 then
		stat.samples[#stat.samples + 1] = string.format("%s:%s(%s)", D.nm(remote), method, D.argsText(args, count))
	end
	if #D.calls.rows < D.MAX_CALLS then
		D.calls.rows[#D.calls.rows + 1] = string.format("#%d %s:%s(%s)",
			D.calls.count, path, method, D.argsText(args, count))
	end
	if D.VERBOSE or D.calls.count <= 20 or D.calls.count % 20 == 0 then
		D.log.add(string.format("CALL %s:%s(%s)", D.nm(remote), method, D.argsText(args, count)))
	end
	D.log.event(string.format("CALL %s:%s(%s)", path, method, D.argsText(args, count)))
	if D.actions then pcall(D.actions.note, remote, method, args, count, "out") end
	pcall(D.targets.call, remote, method, args, count)
	pcall(D.money.call, remote, method, args, count)
	pcall(D.skins.call, remote, method, args, count)
end

D.hook = {
	status = "off",
	tier = "none",
	installed = false,
	metatable = nil,
	original = nil,
	metatableOriginal = nil,
	indexOriginal = nil,
	namecalls = 0,
	unknownMethod = 0,
	dotLookups = 0,
	functionHooks = 0,
	remoteSet = setmetatable({}, { __mode = "k" }),
	proven = false,
	functioned = {},
	wrapped = {},
	originals = {},
	shared = 0,
	costBefore = nil,
	costAfter = nil,
}

function D.hook.verdict()
	if not D.TRACK_CALLS then return "off (setting)" end
	if D.calls.count > 0 then return "WORKING (" .. D.calls.count .. " calls)" end
	if D.hook.namecalls > 0 then return "namecall seen, no FireServer/InvokeServer yet" end
	if (D.hook.functionHooks or 0) > 0 then
		return "namecall dead, " .. D.hook.functionHooks .. " remote methods hooked"
	end
	return "DEAD on this executor"
end

function D.hook.selfTest()
	local before = D.hook.namecalls
	pcall(function() return D.kids(workspace) end)
	D.hook.proven = D.hook.namecalls > before
	return D.hook.proven
end

function D.hook.noteNamecall(self, ...)
	D.hook.namecalls = D.hook.namecalls + 1
	local okMethod, method = pcall(getnamecallmethod)
	local lower = nil
	if okMethod and method ~= nil then lower = string.lower(tostring(method)) end
	if lower == "fireserver" or lower == "invokeserver" or lower == "fire" then
		pcall(D.calls.record, self, method, ...)
		return
	end
	if lower ~= nil then return end
	-- The method name is not available on this executor (Solara 3.0 returns
	-- nil), but the receiver still tells us this is a remote call. Record it
	-- as `call?` so the arguments are not lost; the report says the name is
	-- unknown instead of pretending it is FireServer.
	if D.hook.remoteSet and D.hook.remoteSet[self] then
		D.hook.unknownMethod = D.hook.unknownMethod + 1
		pcall(D.calls.record, self, "call?", ...)
	end
end

function D.hook.tryHookmetamethod()
	if type(hookmetamethod) ~= "function" then return false, "no hookmetamethod" end
	local holder = {}
	local function replacement(self, ...)
		D.hook.noteNamecall(self, ...)
		local original = holder.original
		if type(original) ~= "function" then return nil end
		return original(self, ...)
	end
	local ok, original = pcall(hookmetamethod, game, "__namecall", replacement)
	if not ok or type(original) ~= "function" then
		return false, "hookmetamethod failed: " .. tostring(original)
	end
	holder.original = original
	D.hook.metatableOriginal = original
	D.hook.tier = "hookmetamethod"
	return true
end

-- Used when the metatable route is inert (Solara 3.0 does that): wrap the
-- remote method itself, so FireServer/InvokeServer is recorded at the call site.
-- The same C function is shared by every instance of a class, so each function
-- is wrapped once and that one wrapper covers all remotes (v6: no double hooks,
-- no wrapper storm). Bindables are hooked too - the skin bindable and the local
-- hit path both live there.
function D.hook.methodsOf(class)
	if class == "RemoteEvent" or class == "UnreliableRemoteEvent" then return { "FireServer" } end
	if class == "RemoteFunction" then return { "InvokeServer" } end
	if class == "BindableEvent" then return { "Fire" } end
	if class == "BindableFunction" then return { "Invoke" } end
	return nil
end

function D.hook.hookFunctions()
	if not D.TRACK_CALLS then return 0 end
	-- Do not trust `proven`: on Solara the rawset __namecall runs (namecalls > 0)
	-- but getnamecallmethod/method routing never yields FireServer. Per-remote
	-- hooks are the only other route, so always try them once.
	if type(hookfunction) ~= "function" then
		if not D.hook.noFunctionApi then
			D.hook.noFunctionApi = true
			D.log.add("hooks: no hookfunction available, outgoing capture stays dead")
		end
		return D.hook.functionHooks or 0
	end
	-- bounded pass: hook at most 60 methods and stop after 250 ms of work. The
	-- loop calls this again every 2 s, so a late remote is still caught without
	-- one pass holding the frame.
	local began = D.CLOCK()
	local seen = 0
	local added = 0
	for _, remote in ipairs(D.data.remotes) do
		seen = seen + 1
		if added >= 60 or (D.CLOCK() - began) > 0.25 then
			D.hook.deferred = true
			break
		end
		if seen % 8 == 0 then D.frame() end
		local methods = D.hook.methodsOf(remote.class)
		if methods ~= nil then
			for _, method in ipairs(methods) do
				local key = remote.path .. ":" .. method
				if not D.hook.functioned[key] then
					D.hook.functioned[key] = true
					local okGet, fn = pcall(function() return remote.inst[method] end)
					if okGet and type(fn) == "function" then
						if D.hook.wrapped[fn] then
							D.hook.shared = D.hook.shared + 1
						else
							local original
							local bound = fn
							local okHook = pcall(function()
								original = hookfunction(bound, function(self, ...)
									pcall(D.calls.record, self, method, ...)
									return original(self, ...)
								end)
							end)
							if okHook and type(original) == "function" then
								D.hook.wrapped[fn] = true
								D.hook.originals[#D.hook.originals + 1] = { fn = fn, original = original }
								added = added + 1
								D.log.add(string.format("hook %s -> %s", key, D.nm(remote.inst)))
							else
								D.log.add("hook failed " .. key .. ": " .. tostring(original))
							end
						end
					end
				end
			end
		end
	end
	D.hook.functionHooks = (D.hook.functionHooks or 0) + added
	local count = D.hook.functionHooks
	if count > 0 then
		D.hook.tier = "hookfunction"
		D.hook.status = "active (" .. count .. " methods hooked, " .. D.hook.shared .. " shared remotes covered)"
	end
	if added > 0 then
		D.log.add("hooks " .. D.hook.status .. " (v6 pass added " .. added .. ")")
	end
	return count
end

function D.hook.restoreFunctions()
	if type(restorefunction) == "function" then
		for _, entry in ipairs(D.hook.originals) do
			pcall(restorefunction, entry.fn)
		end
	elseif type(hookfunction) == "function" then
		-- no restorefunction: put the original back over the wrapper
		for _, entry in ipairs(D.hook.originals) do
			pcall(hookfunction, entry.fn, entry.original)
		end
	end
	D.hook.originals = {}
	D.hook.wrapped = {}
end

-- How much does a hook cost? 200 tree reads before and after. A __namecall
-- wrapper that makes the client crawl is worse than no capture at all, so if the
-- cost jumps the wrapper comes off and the per-remote hooks stay.
function D.hook.cost()
	local t0 = os.clock()
	pcall(function()
		for _ = 1, 200 do D.kids(workspace) end
	end)
	return (os.clock() - t0) * 1000
end

function D.hook.installBase()
	if not D.TRACK_CALLS then
		D.hook.status = "off (ZOSAMURAI_DUMP_CALLS=false)"
		return
	end
	if D.hook.proven then return end
	local okMeta = D.hook.tryHookmetamethod()
	if okMeta and D.hook.selfTest() then
		D.hook.status = "active (hookmetamethod, self-test passed)"
		D.log.add("hooks " .. D.hook.status)
		return
	end
	if okMeta then
		D.log.add("hooks: hookmetamethod installed but no namecall was seen")
	end
	-- getnamecallmethod is not required: without it the receiver's class is used
	-- and the call is logged as `call?` (see noteNamecall).
	if type(getrawmetatable) ~= "function" then
		D.hook.status = "unavailable (no getrawmetatable)"
		return
	end
	local okMt, metatable = pcall(getrawmetatable, game)
	if not okMt or type(metatable) ~= "table" then
		D.hook.status = "unavailable (no game metatable)"
		return
	end
	local existing = rawget(metatable, "__namecall")
	if type(existing) ~= "function" then
		D.hook.status = "unavailable (no __namecall)"
		return
	end
	local function replacement(self, ...)
		D.hook.noteNamecall(self, ...)
		return existing(self, ...)
	end
	if type(setreadonly) == "function" then pcall(setreadonly, metatable, false) end
	local okSet = pcall(rawset, metatable, "__namecall", replacement)
	if type(setreadonly) == "function" then pcall(setreadonly, metatable, true) end
	if not okSet then
		D.hook.status = "locked (metatable is readonly)"
		return
	end
	D.hook.metatable = metatable
	D.hook.original = existing
	D.hook.installed = true
	D.hook.status = "active"

	if D.TRACK_INDEX then
		local okIndex, index = pcall(function() return rawget(metatable, "__index") end)
		if okIndex and type(index) == "function" then
			local function indexReplacement(self, key)
				if key == "FireServer" or key == "InvokeServer" then
					local value = index(self, key)
					if type(value) == "function" then
						return function(_, ...)
							pcall(D.calls.record, self, tostring(key), ...)
							return value(self, ...)
						end
					end
					return value
				end
				return index(self, key)
			end
			if type(setreadonly) == "function" then pcall(setreadonly, metatable, false) end
			local okIndexSet = pcall(rawset, metatable, "__index", indexReplacement)
			if type(setreadonly) == "function" then pcall(setreadonly, metatable, true) end
			if okIndexSet then
				D.hook.indexOriginal = index
				D.hook.status = "active (namecall+index)"
			end
		end
	end

	D.hook.tier = "rawset"
	if D.hook.selfTest() then
		D.hook.status = "active (rawset, self-test passed)"
	else
		D.hook.status = "DEAD (hook installed, no namecall intercepted - executor limitation)"
	end
	D.log.add("hooks " .. D.hook.status)
end

function D.hook.restore()
	if D.hook.metatableOriginal ~= nil and type(hookmetamethod) == "function" then
		pcall(hookmetamethod, game, "__namecall", D.hook.metatableOriginal)
		D.hook.metatableOriginal = nil
	end
	if D.hook.metatable == nil then return end
	if type(setreadonly) == "function" then pcall(setreadonly, D.hook.metatable, false) end
	if D.hook.original then
		pcall(rawset, D.hook.metatable, "__namecall", D.hook.original)
	end
	if D.hook.indexOriginal then
		pcall(rawset, D.hook.metatable, "__index", D.hook.indexOriginal)
	end
	if type(setreadonly) == "function" then pcall(setreadonly, D.hook.metatable, true) end
	D.hook.metatable = nil
	D.hook.original = nil
	D.hook.indexOriginal = nil
	D.hook.installed = false
	D.hook.restoreFunctions()
end

function D.hook.install()
	local before = D.hook.cost()
	D.hook.costBefore = before
	D.hook.installBase()
	if D.hook.installed or D.hook.metatableOriginal ~= nil then
		local after = D.hook.cost()
		D.hook.costAfter = after
		D.log.add(string.format("hook cost: 200 tree reads %.2fms before, %.2fms after", before, after))
		if after > 30 and after > before * 5 then
			D.log.add(string.format("hook too slow (%.2fms -> %.2fms): removing the namecall wrapper, per-remote hooks stay", before, after))
			D.hook.restore()
			D.hook.status = "removed (too slow), per-remote hooks only"
		end
	end
end

--===========================================================================
-- clicks and attacks (the shot evidence of a sword game)
--===========================================================================

D.clicks = { rows = {}, count = 0, lastAt = {}, confirmed = 0 }

function D.clicks.character()
	local players = D.svc("Players")
	local player = players and D.get(players, "LocalPlayer")
	return player, player and D.get(player, "Character") or nil
end

function D.clicks.target()
	local camera = D.get(workspace, "CurrentCamera")
	local players = D.svc("Players")
	local player = players and D.get(players, "LocalPlayer")
	if camera == nil or player == nil then return nil end
	local mouse = nil
	pcall(function() mouse = player:GetMouse() end)
	if mouse == nil then return nil end
	local x, y = D.get(mouse, "X"), D.get(mouse, "Y")
	if type(x) ~= "number" or type(y) ~= "number" then return nil end
	local ray = nil
	pcall(function() ray = camera:ScreenPointToRay(x, y) end)
	if ray == nil then return nil end
	local params = nil
	pcall(function()
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local character = D.get(player, "Character")
		params.FilterDescendantsInstances = character and { character } or {}
	end)
	local hit = nil
	pcall(function()
		hit = workspace:Raycast(ray.Origin, ray.Direction * 800, params)
	end)
	return hit
end

function D.clicks.note(source)
	local now = D.now()
	local key = tostring(source)
	-- dedupe per source only: a mouse click and the Tool.Activated it causes are
	-- both kept, because that is the evidence pair this dump is looking for
	if D.clicks.lastAt[key] and now - D.clicks.lastAt[key] < 0.05 then return end
	D.clicks.lastAt[key] = now
	D.clicks.count = D.clicks.count + 1
	D.state.clicks = D.clicks.count

	local rows = {}
	rows[#rows + 1] = "source=" .. tostring(source)
	local camera = D.get(workspace, "CurrentCamera")
	local cf = camera and D.get(camera, "CFrame")
	if cf then
		local p = cf.Position
		rows[#rows + 1] = string.format("cam=(%.1f,%.1f,%.1f)", p.X, p.Y, p.Z)
	end
	local player = D.clicks.character()
	if player then
		local tool = nil
		pcall(function() tool = player.Character:FindFirstChildOfClass("Tool") end)
		if tool then rows[#rows + 1] = "tool=" .. D.nm(tool) end
	end
	local hit = D.clicks.target()
	if hit then
		local instance = D.get(hit, "Instance")
		if instance then
			rows[#rows + 1] = "hit=" .. D.full(instance)
			local node = instance
			for _ = 1, 6 do
				if node == nil then break end
				local humanoid = nil
				pcall(function() humanoid = node:FindFirstChildOfClass("Humanoid") end)
				if humanoid then
					rows[#rows + 1] = string.format("hp=%s/%s",
						D.fmt(D.get(humanoid, "Health")), D.fmt(D.get(humanoid, "MaxHealth")))
					local owner = nil
					pcall(function()
						local players = D.svc("Players")
						owner = players and players:GetPlayerFromCharacter(node)
					end)
					if owner then rows[#rows + 1] = "player=" .. D.nm(owner) end
					break
				end
				pcall(function() node = node.Parent end)
			end
		end
		local position = D.get(hit, "Position")
		if position then
			rows[#rows + 1] = string.format("hitPos=(%.1f,%.1f,%.1f)", position.X, position.Y, position.Z)
		end
	else
		rows[#rows + 1] = "hit=none"
	end
	local cone = D.targets.cone(20, 60)
	if cone then rows[#rows + 1] = "near=[" .. cone .. "]" end
	local line = "CLICK " .. table.concat(rows, " ")
	D.clicks.rows[#D.clicks.rows + 1] = line
	if #D.clicks.rows > 300 then table.remove(D.clicks.rows, 1) end
	D.log.add(line)
	D.log.event(line)
	pcall(D.combat.swing, source)
	D.clicks.lastAt[key] = now
end

function D.clicks.connect()
	local inputService = D.svc("UserInputService")
	if inputService == nil then
		D.log.add("clicks: no UserInputService")
		return
	end
	local ok = pcall(function()
		inputService.InputBegan:Connect(function(input, processed)
			local okType, typeName = pcall(function() return input.UserInputType.Name end)
			-- every key is logged with the time, so a parry call can name the key
			if D.actions then pcall(D.actions.key, input, processed) end
			if okType and typeName == "MouseButton1" then
				pcall(D.clicks.note, "mouse")
			end
		end)
	end)
	if not ok then D.log.add("clicks: InputBegan connect failed") end

	-- Tool.Activated is the generic "weapon fired" signal; follow the tools.
	local players = D.svc("Players")
	local player = players and D.get(players, "LocalPlayer")
	if player == nil then return end
	local function watchTool(tool)
		if D.cls(tool) ~= "Tool" then return end
		pcall(function()
			tool.Activated:Connect(function()
				pcall(D.clicks.note, "tool:" .. D.nm(tool))
			end)
		end)
	end
	pcall(function()
		local character = player.Character
		if character then
			for _, child in ipairs(character:GetChildren()) do watchTool(child) end
		end
		player.CharacterAdded:Connect(function(character)
			pcall(function()
				for _, child in ipairs(character:GetChildren()) do watchTool(child) end
			end)
		end)
	end)
	D.log.add("clicks: watching mouse + Tool.Activated")
end

--===========================================================================
-- animations: attack detection when Tool.Activated never fires
--===========================================================================

-- In this game a swing does not activate the Tool (the first v4 run counted 0
-- swings while 100 hp changes happened). The animation track still plays, so
-- new tracks named like attacks are logged and treated as a swing candidate:
-- an hp change within 1.5s of one is tagged with it, exactly like a real
-- Tool.Activated. Attack names only; idle/walk/run are counted but not tagged.

D.anims = {
	rows = {},
	counted = setmetatable({}, { __mode = "k" }),
	attached = setmetatable({}, { __mode = "k" }),
	count = 0,
	attacks = 0,
	samples = 0,
	names = {},
	sampleAt = -10,
	said = false,
}

D.anims.ATTACK_WORDS = {
	"attack", "slash", "swing", "combo", "stab", "thrust", "kick", "punch",
	"strike", "hit", "finisher", "execute", "spin",
}

function D.anims.track(track, character)
	if track == nil or D.anims.counted[track] then return end
	if D.anims.count >= 5000 then return end
	D.anims.counted[track] = true
	pcall(function()
		track.Stopped:Connect(function() D.anims.counted[track] = nil end)
	end)
	D.anims.count = D.anims.count + 1
	D.state.anims = D.anims.count
	local animation = D.get(track, "Animation")
	local name = animation and D.nm(animation) or D.nm(track)
	local stat = D.anims.names[name]
	if stat == nil then
		stat = { name = name, count = 0, first = D.now(), length = D.get(track, "Length") }
		D.anims.names[name] = stat
	end
	stat.count = stat.count + 1
	if D.combat.worth(D.combat.flat(name), D.anims.ATTACK_WORDS) then
		-- an attack track on another humanoid is the swing a parry has to answer
		local _, mineCharacter = D.clicks.character()
		if character ~= nil and character ~= mineCharacter and D.parry then
			pcall(D.parry.enemySwing, name, character)
		end
		D.anims.attacks = D.anims.attacks + 1
		D.combat.anims = D.combat.anims + 1
		D.combat.lastSwing = D.now()
		local tool = character and D.combat.toolOf(character)
		if tool then
			D.combat.lastSwingTool = D.nm(tool)
			pcall(D.targets.hitbox, tool)
		end
		local speed = D.get(track, "Speed")
		local weight = D.get(track, "WeightCurrent")
		local line = string.format("name=%s length=%s speed=%s weight=%s tool=%s",
			name, D.fmt(D.get(track, "Length")), D.fmt(speed), D.fmt(weight),
			D.combat.lastSwingTool or "-")
		D.anims.rows[#D.anims.rows + 1] = string.format("%7.2f %s", D.now(), line)
		if #D.anims.rows > 200 then table.remove(D.anims.rows, 1) end
		D.log.add("ANM " .. line)
		D.log.event("ANM " .. line)
	end
end

-- AnimationPlayed catches a short slash that a 0.15s poll can miss; polling
-- stays as the fallback when the event is not available.
function D.anims.attach(humanoid)
	if humanoid == nil or D.anims.attached[humanoid] then return end
	D.anims.attached[humanoid] = true
	pcall(function()
		humanoid.AnimationPlayed:Connect(function(track)
			pcall(D.anims.track, track, humanoid.Parent)
		end)
	end)
end

function D.anims.sample()
	if D.now() - D.anims.sampleAt < 0.15 then return end
	D.anims.sampleAt = D.now()
	local _, character = D.clicks.character()
	local humanoid = character and D.combat.humanoid(character)
	if humanoid == nil then return end
	D.anims.attach(humanoid)
	local ok, tracks = pcall(function() return humanoid:GetPlayingAnimationTracks() end)
	if not ok or type(tracks) ~= "table" then return end
	D.anims.samples = D.anims.samples + 1
	if not D.anims.said then
		D.anims.said = true
		D.log.add("anims: AnimationPlayed + playing tracks (attack names count as swings)")
	end
	for _, track in ipairs(tracks) do
		pcall(D.anims.track, track, character)
	end
end

--===========================================================================
-- action recipes: the exact call the client sends to parry, and the one it
-- sends to hit. This is the data an auto parry / kill all script must repeat.
--===========================================================================

-- The dump cannot invent these calls. It records the remote, the method and the
-- arguments that the game itself used when the player parried, and every
-- outgoing call after which an NPC lost health. Nothing here sends anything.

D.actions = {
	writes = {},
	sent = {},
	keys = {},
	lastKey = nil,
	lastKeyAt = -10,
	lastCall = nil,
	parries = 0,
	attackProof = 0,
	chains = {},
	keyCount = 0,
	-- remotes that public source names for this game. They are only hints: the
	-- live call is still what counts.
	KNOWN = {
		WeaponR = "public 2021-era script: FireServer(\"Swing\", tool). The remote exists in both real dumps; no saved client script names it.",
	},
}

D.actions.PARRY_WORDS = {
	"parry", "parried", "block", "blocked", "guard", "guarded", "deflect",
	"riposte", "counter", "shield", "stance", "brace", "perfect", "hold",
}

D.actions.ATTACK_WORDS = {
	"attack", "swing", "slash", "strike", "damage", "dmg", "combo", "crit",
	"execute", "finisher", "hbox", "hitbox", "kill",
}

-- equip and shop remotes are not attacks, even when their name is tempting
D.actions.NOT_ATTACK = { "equip", "skin", "shop", "buy", "purchase", "preview", "select" }
D.actions.SERVICES = {
	["ReplicatedStorage"] = true, ["ReplicatedFirst"] = true, ["Workspace"] = true,
	["Players"] = true, ["Lighting"] = true, ["Teams"] = true, ["StarterPack"] = true,
	["StarterGui"] = true, ["SoundService"] = true, ["CollectionService"] = true,
	["CoreGui"] = true, ["ServerStorage"] = true, ["ServerScriptService"] = true,
}

function D.actions.kind(name)
	local lower = string.lower(tostring(name or ""))
	for _, word in ipairs(D.actions.PARRY_WORDS) do
		if string.find(lower, word, 1, true) then return "parry" end
	end
	local attack = false
	for _, word in ipairs(D.actions.ATTACK_WORDS) do
		if string.find(lower, word, 1, true) then attack = true break end
	end
	if not attack then return nil end
	for _, word in ipairs(D.actions.NOT_ATTACK) do
		if string.find(lower, word, 1, true) then return nil end
	end
	return "attack"
end

-- the call text with the observed values, ready to paste after the path below
function D.actions.valueText(value)
	local kind = type(value)
	if kind == "string" then
		if #value > 40 then return string.format("%q", string.sub(value, 1, 40)) end
		return string.format("%q", value)
	end
	if kind == "number" or kind == "boolean" then return tostring(value) end
	if kind == "nil" then return "nil" end
	local ok, typeName = pcall(function() return typeof(value) end)
	if not ok then return "nil" end
	if typeName == "Instance" then return string.format("nil --[[ %s ]]", D.full(value)) end
	if typeName == "Vector3" then
		return string.format("Vector3.new(%.1f, %.1f, %.1f)", value.X, value.Y, value.Z)
	end
	if typeName == "CFrame" then
		local p = value.Position
		return string.format("CFrame.new(%.1f, %.1f, %.1f)", p.X, p.Y, p.Z)
	end
	return "nil"
end

function D.actions.argText(args, count)
	local parts = {}
	for index = 1, math.min(count or 0, 10) do
		parts[#parts + 1] = D.actions.valueText(args[index])
	end
	return table.concat(parts, ", ")
end

-- "ReplicatedStorage.Foo.Bar" -> a few paste-ready lines that end with `r`
function D.actions.instancePath(path)
	local parts = {}
	for part in string.gmatch(tostring(path), "[^%.]+") do parts[#parts + 1] = part end
	if #parts > 0 and parts[1] == "Game" then table.remove(parts, 1) end
	if #parts == 0 then return "local r = nil" end
	local text
	if D.actions.SERVICES[parts[1]] then
		text = string.format("local r = game:GetService(\"%s\")", parts[1])
	else
		text = string.format("local r = game:FindFirstChild(\"%s\", true)", parts[1])
	end
	for index = 2, #parts do
		text = text .. string.format("\nr = r:WaitForChild(\"%s\")", parts[index])
	end
	return text
end

-- instancePath returns several lines; add them as separate report rows
function D.actions.addPath(prefix, path)
	local text = D.actions.instancePath(path)
	for line in string.gmatch(text, "[^\n]+") do
		D.report.add(prefix .. line)
	end
end

-- short, one-line argument text: an Instance prints as its name, not its table
function D.actions.shortText(value)
	local ok, typeName = pcall(function() return typeof(value) end)
	if ok and typeName == "Instance" then return D.nm(value) end
	if type(value) == "string" then
		if #value > 24 then return string.format("%q", string.sub(value, 1, 24) .. "..") end
		return string.format("%q", value)
	end
	if type(value) == "number" or type(value) == "boolean" then return tostring(value) end
	if ok and typeName == "Vector3" then
		return string.format("V3(%.1f,%.1f,%.1f)", value.X, value.Y, value.Z)
	end
	if ok and typeName == "CFrame" then
		local p = value.Position
		return string.format("CF(%.1f,%.1f,%.1f)", p.X, p.Y, p.Z)
	end
	if type(value) == "table" then return "{table}" end
	return tostring(ok and typeName or type(value))
end

function D.actions.shortArgs(args, count)
	if args == nil then return "" end
	local parts = {}
	for index = 1, math.min(count or 0, 8) do
		parts[#parts + 1] = D.actions.shortText(args[index])
	end
	if (count or 0) > 8 then parts[#parts + 1] = "..." end
	return table.concat(parts, ", ")
end

function D.actions.stat(kind, key, path, method)
	local stat = D.actions.writes[kind .. "|" .. key]
	if stat == nil then
		stat = {
			kind = kind, key = key, path = path, method = method,
			count = 0, outCount = 0, inCount = 0, arity = {}, samples = {},
			keys = {}, proven = 0, targetArg = nil, template = nil, verb = nil,
			first = D.now(), last = D.now(),
		}
		D.actions.writes[kind .. "|" .. key] = stat
	end
	return stat
end

function D.actions.note(remote, method, args, count, dir)
	if remote == nil then return nil end
	local name = D.nm(remote)
	local path = D.full(remote)
	local kind = D.actions.kind(name)
	-- a short string argument is often the verb: WeaponR:FireServer("Swing", tool).
	-- A parry verb wins over an attack-named remote.
	local verb = nil
	if args ~= nil then
		for index = 1, math.min(count or 0, 6) do
			local value = args[index]
			if type(value) == "string" and #value >= 2 and #value <= 16 then
				if verb == nil then verb = value end
				local other = D.actions.kind(value)
				if other == "parry" then
					kind = "parry"
					verb = value
					break
				elseif other == "attack" and kind == nil then
					kind = "attack"
					verb = value
					break
				end
			end
		end
	end
	if kind == nil and D.actions.KNOWN[name] ~= nil then kind = "attack" end
	if kind == nil then return nil end
	local key = path .. ":" .. tostring(method) .. (verb ~= nil and (":" .. verb) or "")
	local stat = D.actions.stat(kind, key, path, method)
	if verb ~= nil and stat.verb == nil then stat.verb = verb end
	stat.count = stat.count + 1
	stat.last = D.now()
	if dir == "out" then
		stat.outCount = stat.outCount + 1
		if stat.template == nil then stat.template = D.actions.argText(args, count) end
	else
		stat.inCount = stat.inCount + 1
	end
	stat.arity[count] = (stat.arity[count] or 0) + 1
	if #stat.samples < 6 then
		stat.samples[#stat.samples + 1] = string.format("%s %s:%s(%s)", dir, name, tostring(method), D.actions.shortArgs(args, count))
	end
	if D.actions.lastKey ~= nil and (D.now() - D.actions.lastKeyAt) <= 1.0 then
		stat.keys[D.actions.lastKey] = (stat.keys[D.actions.lastKey] or 0) + 1
	end
	if kind == "parry" then
		D.actions.parries = D.actions.parries + 1
		if stat.count == 1 or stat.count % 5 == 0 then
			local line = string.format("PARRY %s %s:%s(%s)", dir, name, tostring(method), D.actions.shortArgs(args, count))
			D.log.add(line)
			D.log.event(line)
		end
	elseif dir == "out" then
		-- remember the last attack call so an NPC hp drop can be tied to it
		D.actions.lastCall = { stat = stat, at = D.now(), args = args, count = count,
			remote = remote, method = method, dir = dir }
	end
	return stat
end

function D.actions.key(input, processed)
	local name = nil
	pcall(function()
		if input.KeyCode ~= nil and input.KeyCode.Name ~= nil then
			name = input.KeyCode.Name
		elseif input.UserInputType ~= nil then
			name = input.UserInputType.Name
		end
	end)
	if name == nil then return end
	D.actions.lastKey = name
	D.actions.lastKeyAt = D.now()
	D.actions.keyCount = D.actions.keyCount + 1
	local row = { name = name, t = D.now(), processed = processed == true }
	D.actions.keys[#D.actions.keys + 1] = row
	if #D.actions.keys > 40 then table.remove(D.actions.keys, 1) end
	-- keys typed in chat are logged as processed, so they cannot be mistaken for
	-- a parry keybind
	if D.VERBOSE then
		local line = string.format("KEY %s%s", name, processed and " (chat/ui)" or "")
		D.log.add(line)
		D.log.event(line)
	end
end

-- called from D.combat.damaged for every non-local humanoid hp drop
function D.actions.hit(name, delta)
	local call = D.actions.lastCall
	if call == nil or call.stat == nil then return end
	local since = D.now() - call.at
	if since > 1.2 then return end
	local stat = call.stat
	if stat.kind ~= "attack" then return end
	stat.proven = stat.proven + 1
	D.actions.attackProof = D.actions.attackProof + 1
	local argNote = "no target in the args"
	if call.args ~= nil then
		for index = 1, math.min(call.count or 0, 8) do
			local value = call.args[index]
			local resolved = D.targets.resolve and D.targets.resolve(value) or nil
			if resolved ~= nil then
				stat.targetArg = index
				argNote = string.format("target in arg %d (%s)", index, tostring(resolved))
				break
			end
			if type(value) == "string" and string.lower(value) == string.lower(tostring(name)) then
				stat.targetArg = index
				argNote = string.format("target name in arg %d", index)
				break
			end
		end
	end
	-- the linked call is the better replay template: it is the one that hit
	if stat.targetArg ~= nil and call.args ~= nil then
		stat.template = D.actions.argText(call.args, call.count)
	end
	local row = string.format("CHAIN %s:%s(%s) -> %s hp %+.1f in %.2fs [%s]",
		D.nm(call.remote), tostring(call.method), D.actions.shortArgs(call.args, call.count),
		tostring(name), delta, since, argNote)
	D.actions.chains[#D.actions.chains + 1] = row
	if #D.actions.chains > 200 then table.remove(D.actions.chains, 1) end
	D.log.add(row)
	D.log.event(row)
end

function D.actions.best(kind)
	local best, bestScore = nil, -1
	for _, stat in pairs(D.actions.writes) do
		if stat.kind == kind then
			local score = stat.count + stat.proven * 10 + stat.outCount * 2
			if score > bestScore then best, bestScore = stat, score end
		end
	end
	return best, bestScore
end

function D.actions.keyList(stat)
	local list = {}
	for key, count in pairs(stat.keys or {}) do list[#list + 1] = string.format("%s x%d", key, count) end
	table.sort(list)
	return list
end

function D.actions.report()
	local add = D.report.add
	add(string.format("parryCalls=%d attackProofs=%d keys=%d lastKey=%s",
		D.actions.parries, D.actions.attackProof, D.actions.keyCount, tostring(D.actions.lastKey)))
	-- known remotes from public source, matched against what this server has
	local known = {}
	for describe in pairs(D.actions.KNOWN) do known[#known + 1] = describe end
	table.sort(known)
	for _, describe in ipairs(known) do
		local flat = D.combat.flat(describe)
		local found = nil
		for _, remote in ipairs(D.data.remotes) do
			if D.combat.flat(D.nm(remote.inst)) == flat then found = remote break end
		end
		add(string.format("known %-14s %s  (%s)", describe,
			found and found.path or "not in this server", D.actions.KNOWN[describe]))
	end
	for _, kind in ipairs({ "parry", "attack" }) do
		add("")
		add(string.upper(kind) .. " RECIPE")
		local keys = {}
		for key in pairs(D.actions.writes) do
			if D.actions.writes[key].kind == kind then keys[#keys + 1] = key end
		end
		table.sort(keys)
		if #keys == 0 then
			add(kind == "parry"
				and "  none seen: hold block/parry (Q, E, F, R, right mouse) during the window"
				or "  none seen: hit an NPC with the sword during the window")
		end
		for _, key in ipairs(keys) do
			local stat = D.actions.writes[key]
			add(string.format("  %s:%s calls=%d out=%d in=%d linked=%d targetArg=%s%s",
				stat.path, tostring(stat.method), stat.count,
				stat.outCount, stat.inCount, stat.proven, tostring(stat.targetArg),
				stat.verb ~= nil and (" verb=" .. string.format("%q", stat.verb)) or ""))
			local keyList = D.actions.keyList(stat)
			if #keyList > 0 then add("    keys=[" .. table.concat(keyList, ", ") .. "]") end
			for _, sample in ipairs(stat.samples) do add("    " .. sample) end
			if stat.template ~= nil and stat.outCount > 0 then
				add("    replay:")
				D.actions.addPath("      ", stat.path)
				add(string.format("      r:%s(%s)", tostring(stat.method), stat.template))
				if stat.targetArg ~= nil then
					add(string.format("      -- argument %d is the target: put the enemy here", stat.targetArg))
				end
			end
		end
	end
	if #D.actions.chains > 0 then
		add("")
		add("ATTACK CHAINS (an outgoing call, then a humanoid lost health)")
		for index = math.max(1, #D.actions.chains - 14), #D.actions.chains do
			add("  " .. D.actions.chains[index])
		end
	else
		add("")
		add("no attack chain yet: the sword swing must hit something inside the window")
	end
	add("")
	add("note=a chain links a call to an hp drop within 1.2 s; the client cannot see who dealt the damage, so try it in a private server")
end

--===========================================================================
-- parry, block and stun tracking - the live timing data for an auto parry
--===========================================================================

-- The game puts the parry numbers on the weapon itself. The 2026-12-08 dump
-- shows these attributes on a Katana tool:
--   PerfectBlockWindow=0.3  Parry=false  Blocking=false  Stunned=false
--   LastBlockTick=0  TotalDmgPoints=0  CannotParry=true (NPC weapons)
-- Those are the game's own values, not a guess. Every change is logged with a
-- time, so the report shows the real window, how long a block lasted, how long
-- an enemy stayed stunned, and how long the server took to answer a block.

D.parry = {
	tools = {},
	seen = setmetatable({}, { __mode = "k" }),
	prev = {},
	blockOn = {},
	stunOn = {},
	blocks = 0,
	ourBlocks = 0,
	durations = {},
	stunDurations = {},
	results = {},
	reactions = {},
	pings = {},
	parries = 0,
	ourBlocking = false,
	watched = 0,
	lastResultAt = -10,
	windows = {},
	weaponWindow = {},
	rows = {},
	count = 0,
	lastOurBlockAt = nil,
	lastEnemySwing = nil,
	lastEnemySwingName = nil,
	sampleAt = -10,
	ping = nil,
}

function D.parry.note(kind, text)
	local row = string.format("%7.2f %-8s %s", D.now(), kind, text)
	D.parry.rows[#D.parry.rows + 1] = row
	if #D.parry.rows > 300 then table.remove(D.parry.rows, 1) end
	D.log.add("PRY " .. row)
	D.log.event("PRY " .. row)
end

function D.parry.changed(tool)
	local ok, attrs = pcall(function() return tool:GetAttributes() end)
	if ok and type(attrs) == "table" then D.safe("parry.read", D.parry.read, tool, attrs) end
end

function D.parry.add(inst)
	if inst == nil or D.parry.seen[inst] then return end
	if D.parry.count >= 240 then return end
	D.parry.seen[inst] = true
	D.parry.count = D.parry.count + 1
	D.parry.tools[#D.parry.tools + 1] = inst
	-- A perfect block can be shorter than any poll. These attributes change on
	-- the frame it happens, so listen for the change instead of sampling it.
	local hooked = false
	for _, name in ipairs({ "Blocking", "Stunned", "Parry", "PerfectBlockWindow", "LastBlockTick" }) do
		local ok = pcall(function()
			inst:GetAttributeChangedSignal(name):Connect(function()
				pcall(D.parry.changed, inst)
			end)
		end)
		if ok then hooked = true end
	end
	if hooked then D.parry.watched = D.parry.watched + 1 end
end

function D.parry.pushPing(value)
	if type(value) ~= "number" or value <= 0 or value > 5000 then return end
	D.parry.pings[#D.parry.pings + 1] = value
	if #D.parry.pings > 7 then table.remove(D.parry.pings, 1) end
	local sorted = {}
	for index, item in ipairs(D.parry.pings) do sorted[index] = item end
	table.sort(sorted)
	D.parry.ping = sorted[math.ceil(#sorted / 2)]
end

function D.parry.pingNow()
	local players = D.svc("Players")
	local player = players and D.get(players, "LocalPlayer")
	local value = nil
	pcall(function() value = player:GetNetworkPing() end)
	if type(value) == "number" and value > 0 then
		D.parry.pushPing(value * 1000)
		return D.parry.ping
	end
	pcall(function()
		local stats = game:GetService("Stats")
		D.parry.pushPing(stats.Network.ServerStatsItem["Data Ping"]:GetValue())
	end)
	return D.parry.ping
end

function D.parry.owner(tool)
	local parent = D.get(tool, "Parent")
	if parent == nil then return "?", false end
	if D.cls(parent) == "Backpack" then
		local who = D.get(parent, "Parent")
		return (who and D.nm(who) or "backpack") .. " (bag)", false
	end
	local humanoid = nil
	pcall(function() humanoid = parent:FindFirstChildOfClass("Humanoid") end)
	if humanoid then
		local _, mine = D.clicks.character()
		return D.combat.who(parent), parent == mine
	end
	return D.nm(parent), false
end

function D.parry.read(tool, attrs)
	local key = D.full(tool)
	local who, ours = D.parry.owner(tool)
	local name = tostring(attrs.DisplayName or D.nm(tool))
	local window = tonumber(attrs.PerfectBlockWindow)
	if window ~= nil and window > 0 and D.parry.weaponWindow[name] ~= window then
		D.parry.weaponWindow[name] = window
		D.parry.windows[window] = (D.parry.windows[window] or 0) + 1
		D.parry.note("WINDOW", string.format("who=%s tool=%s PerfectBlockWindow=%s", who, name, D.fmt(window)))
	end
	local blocking = attrs.Blocking == true
	local stunned = attrs.Stunned == true
	local parryFlag = attrs.Parry == true
	local prev = D.parry.prev[key]
	if prev == nil then
		D.parry.prev[key] = { blocking = blocking, stunned = stunned, parry = parryFlag }
		return
	end
	if blocking ~= prev.blocking then
		if blocking then
			D.parry.blocks = D.parry.blocks + 1
			D.parry.blockOn[key] = D.now()
			D.parry.note("BLOCK", string.format("on  who=%s tool=%s window=%s", who, name, D.fmt(window)))
			if ours then
				D.parry.ourBlocks = D.parry.ourBlocks + 1
				D.parry.ourBlocking = true
				D.parry.lastOurBlockAt = D.now()
				if D.parry.lastEnemySwing ~= nil then
					local delta = D.now() - D.parry.lastEnemySwing
					if delta >= 0 and delta <= 1.5 then
						D.parry.reactions[#D.parry.reactions + 1] = delta
					end
				end
			end
		else
			if ours then D.parry.ourBlocking = false end
			local since = D.parry.blockOn[key]
			local held = since and (D.now() - since) or nil
			if held ~= nil then D.parry.durations[#D.parry.durations + 1] = held end
			D.parry.note("BLOCK", string.format("off who=%s tool=%s held=%s", who, name,
				held ~= nil and string.format("%.2fs", held) or "?"))
		end
	end
	if stunned ~= prev.stunned then
		if stunned then
			D.parry.stunOn[key] = D.now()
			D.parry.note("STUN", string.format("on  who=%s tool=%s", who, name))
		else
			local since = D.parry.stunOn[key]
			local lasted = since and (D.now() - since) or nil
			if lasted ~= nil then D.parry.stunDurations[#D.parry.stunDurations + 1] = lasted end
			D.parry.note("STUN", string.format("off who=%s tool=%s lasted=%s", who, name,
				lasted ~= nil and string.format("%.2fs", lasted) or "?"))
		end
	end
	if parryFlag ~= prev.parry then
		if parryFlag then D.parry.parries = D.parry.parries + 1 end
		D.parry.note("PARRYFLAG", string.format("%s who=%s tool=%s", tostring(parryFlag), who, name))
	end
	D.parry.prev[key] = { blocking = blocking, stunned = stunned, parry = parryFlag }
end

-- Called when the server answers a swing: GotBlocked / GotParried / GotPBlocked
-- and any other block- or parry-named event. If our own block opened just before
-- it, the gap is our block-to-answer latency - the number a parry script has to
-- subtract from the window at this ping.
-- A block- or parry-named event is a result event, not proof that it answers our
-- own block: GotBlocked / GotParried is also what the server sends when an enemy
-- blocks our swing. It is only counted while our own tool shows Blocking=true,
-- and the report calls it a result gap, not a confirmation latency.
function D.parry.incoming(remote, args, count)
	local name = string.lower(D.nm(remote))
	-- "parr" covers parry, parried, parries; "block" covers GotBlocked/GotPBlocked
	if not (string.find(name, "block", 1, true) or string.find(name, "parr", 1, true)) then return end
	if not D.parry.ourBlocking then return end
	local at = D.now()
	if at - D.parry.lastResultAt < 0.25 then return end
	if D.parry.lastOurBlockAt == nil then return end
	local gap = at - D.parry.lastOurBlockAt
	if gap >= 0 and gap <= 2 then
		D.parry.lastResultAt = at
		D.parry.results[#D.parry.results + 1] = gap
		D.parry.note("BLOCKRESULT", string.format("%s after our block opened +%.3fs (%s)",
			D.nm(remote), gap, D.actions.shortArgs(args, count)))
	end
end

-- Only a swing near us can be the one we answered. Anything across the map is
-- not a reaction time.
D.parry.REACH = 18

function D.parry.enemySwing(name, character)
	if character ~= nil then
		local distance = D.combat.distance(character)
		if distance == nil or distance > D.parry.REACH then return end
	end
	D.parry.lastEnemySwing = D.now()
	D.parry.lastEnemySwingName = tostring(name)
end

function D.parry.scan()
	-- the attribute signals do the real work; this poll only covers tools whose
	-- signal could not be connected
	if D.now() - D.parry.sampleAt < 1.0 then return end
	D.parry.sampleAt = D.now()
	local players = D.svc("Players")
	if players then
		for _, player in ipairs(players:GetPlayers()) do
			local character = D.get(player, "Character")
			if character then
				for _, child in ipairs(D.kids(character)) do
					if D.cls(child) == "Tool" then D.parry.add(child) end
				end
			end
			local backpack = D.get(player, "Backpack")
			if backpack then
				for _, child in ipairs(D.kids(backpack)) do
					if D.cls(child) == "Tool" then D.parry.add(child) end
				end
			end
		end
	end
	if D.parry.pingAt == nil or D.now() - D.parry.pingAt >= 2 then
		D.parry.pingAt = D.now()
		D.parry.pingNow()
	end
	for _, tool in ipairs(D.parry.tools) do
		local ok, attrs = pcall(function() return tool:GetAttributes() end)
		if ok and type(attrs) == "table" then
			D.safe("parry.read", D.parry.read, tool, attrs)
		end
	end
end

function D.parry.stats(list)
	if #list == 0 then return nil end
	local total, low, high = 0, nil, nil
	for _, value in ipairs(list) do
		total = total + value
		if low == nil or value < low then low = value end
		if high == nil or value > high then high = value end
	end
	return total / #list, low, high, #list
end

function D.parry.report()
	local add = D.report.add
	local windows = {}
	for window, count in pairs(D.parry.windows) do
		windows[#windows + 1] = string.format("%.2fs x%d", window, count)
	end
	table.sort(windows)
	add("ping=" .. D.fmt(D.parry.ping) .. "ms  window=" .. (#windows > 0 and table.concat(windows, ", ")
		or "no PerfectBlockWindow attribute seen yet"))
	local weapons = {}
	for name, window in pairs(D.parry.weaponWindow) do
		weapons[#weapons + 1] = string.format("%s=%.2f", name, window)
	end
	table.sort(weapons)
	if #weapons > 0 then add("perWeapon=" .. table.concat(weapons, " ")) end
	add(string.format("blocks=%d parryFlags=%d ours=%d tools=%d watched=%d",
		D.parry.blocks, D.parry.parries, D.parry.ourBlocks, #(D.parry.tools or {}), D.parry.watched))
	local avg, low, high, n = D.parry.stats(D.parry.durations)
	if avg ~= nil then
		add(string.format("blockHeld n=%d avg=%.2fs min=%.2fs max=%.2fs", n, avg, low, high))
	else
		add("blockHeld n=0 (hold RMB during the window)")
	end
	local savg, slow, shigh, sn = D.parry.stats(D.parry.stunDurations)
	if savg ~= nil then
		add(string.format("stun n=%d avg=%.2fs min=%.2fs max=%.2fs", sn, savg, slow, shigh))
	else
		add("stun n=0")
	end
	local aavg, alow, ahigh, an = D.parry.stats(D.parry.results)
	if aavg ~= nil then
		add(string.format("blockResultGap n=%d avg=%.3fs max=%.3fs (a block/parry result event while our block was open; it does not say which block it answers)", an, aavg, ahigh))
	else
		add("blockResultGap n=0 (needs our own Blocking=true when a block/parry event arrives)")
	end
	local ravg, rlow, rhigh, rn = D.parry.stats(D.parry.reactions)
	if ravg ~= nil then
		add(string.format("enemySwingToOurBlock n=%d avg=%.2fs min=%.2fs max=%.2fs (within %d studs)",
			rn, ravg, rlow, rhigh, D.parry.REACH))
	else
		add("enemySwingToOurBlock n=0 (swing near a player during the window)")
	end
	add("use=the window is the game's own number; a parry script must block inside it and lead by ping/2")
	if #D.parry.rows == 0 then
		add("no block, stun or window row yet")
	else
		for index = math.max(1, #D.parry.rows - 20), #D.parry.rows do add("  " .. D.parry.rows[index]) end
	end
end

--===========================================================================
-- game profile: what is known, and what this server confirms
--===========================================================================

D.facts = {}

D.facts.ROWS = {
	{ "server", "25 players, open world FFA; no round or wave mode found in any public source", "research" },
	{ "controls", "LMB attack, RMB block, F kick (guard break), R dash, LMB then RMB feint, 1 draw", "official" },
	{ "perfect block", "block timed to the hit: no damage, attacker stunned about 2 s", "player wiki" },
	{ "parry window", "tool attribute PerfectBlockWindow, 0.3 s on a Katana in the 2026-12-08 dump", "live attribute" },
	{ "blocked hit", "still costs HP, about 35% of max (Kanabo on Tanto about 60%)", "player wiki" },
	{ "unblocked hit", "one shot kill with any weapon", "player wiki" },
	{ "kick", "breaks a block and disarms, stun about 1 s; a kick can be perfect blocked", "player wiki" },
	{ "feint", "LMB then RMB cancels the swing to bait a parry", "official" },
	{ "yen", "paid on a kill through ExpConnection, no collect remote", "live dump" },
	{ "souls", "1 per kill, doubled with Premium after 20 minutes in the server", "patch note" },
	{ "modes", "1v1 duels with wagers and Elo (1v1System), KOTH, clans, black market, PvE zone", "live dump" },
	{ "world", "Nobu castle mobs (Ninja, Ronin, Nobu Guard), quest NPCs, no named boss fight", "player wiki" },
}

D.facts.LIVE = {
	{ "PingCheck remote", function()
		local rs = D.svc("ReplicatedStorage")
		return rs ~= nil and rs:FindFirstChild("PingCheck") ~= nil
	end },
	{ "1v1 duel UI", function()
		local players = D.svc("Players")
		local player = players and D.get(players, "LocalPlayer")
		local gui = player and D.get(player, "PlayerGui")
		return gui ~= nil and gui:FindFirstChild("1v1System") ~= nil
	end },
	{ "ShopData", function()
		local rs = D.svc("ReplicatedStorage")
		return rs ~= nil and rs:FindFirstChild("ShopData") ~= nil
	end },
	{ "KOTH NPC", function() return D.get(workspace, "KOTH_Man") ~= nil end },
	{ "Clans NPC", function() return D.get(workspace, "Clans") ~= nil end },
	{ "PvE zone", function() return D.get(workspace, "PvEZone") ~= nil end },
	{ "Blood Moon values", function()
		local rs = D.svc("ReplicatedStorage")
		return rs ~= nil and rs:FindFirstChild("BloodMoonTerrainProperties") ~= nil
	end },
	{ "Parry=true tools", function()
		local count = 0
		for _, tool in ipairs(D.parry.tools) do
			local ok, attrs = pcall(function() return tool:GetAttributes() end)
			if ok and type(attrs) == "table" and attrs.Parry == true then count = count + 1 end
		end
		return count > 0 and (count .. " tools") or false
	end },
	{ "PerfectBlockWindow", function()
		local first = nil
		for window in pairs(D.parry.windows) do
			if first == nil or window < first then first = window end
		end
		return first ~= nil and string.format("%.2fs", first) or false
	end },
}

function D.facts.report()
	local add = D.report.add
	add("source: official = Roblox page or patch note, player wiki = fan wiki, live = seen in a real dump")
	for _, row in ipairs(D.facts.ROWS) do
		add(string.format("%s: %s  [%s]", row[1], row[2], row[3]))
	end
	add("")
	add("LIVE CHECKS (this server)")
	for _, row in ipairs(D.facts.LIVE) do
		local ok, found = pcall(row[2])
		local text = "no"
		if ok and found then text = type(found) == "string" and found or "yes" end
		add(string.format("  %-26s %s", row[1], text))
	end
end

--===========================================================================
-- combat: damage, kills, blocks, popups, weapon stats
--===========================================================================

-- A client cannot read the server's damage math, but it sees the result:
-- every humanoid's HealthChanged and Died, damage popups (TextLabels with
-- numbers), block/parry/feint attributes, the equipped tool and every
-- combat-named remote. All of it is logged in order. An hp change that lands
-- within 1.5s of our own swing is tagged "swing=+Ns" as a candidate hit; the
-- client cannot prove who dealt it, so it is never reported as a certainty.

D.combat = {
	rows = {},
	count = 0,
	swings = 0,
	hits = 0,
	taken = 0,
	kills = 0,
	deaths = 0,
	blocks = 0,
	parries = 0,
	feints = 0,
	popups = 0,
	receives = 0,
	anims = 0,
	popupValues = {},
	byTool = {},
	byTarget = {},
	health = {},
	watched = {},
	seen = {},
	keyAt = {},
	targets = {},
	sampleAt = -10,
	lastSwing = nil,
	lastSwingTool = nil,
}

D.combat.FLAG_WORDS = {
	"block", "guard", "parry", "parried", "feint", "stance", "combo",
	"stun", "stagger", "iframe", "invuln", "dodge", "attack", "swing",
	"cooldown", "lastweaponkill", "lastkill", "killer", "hitbox", "hbox",
	"damage", "dmg", "health", "weapon", "busy", "cancel", "knock",
}

D.combat.REMOTE_WORDS = {
	"kill", "death", "damage", "dmg", "hit", "hurt", "slash", "swing",
	"attack", "combat", "block", "parry", "feint", "stagger", "stun",
	"crit", "execut", "finish", "weapon", "hbox", "hitbox", "blood",
	"combo", "iframe", "invuln", "knock", "health", "eliminat",
}

function D.combat.push(kind, text)
	D.combat.count = D.combat.count + 1
	local line = string.format("%7.2f %-7s %s", D.now(), kind, text)
	D.combat.rows[#D.combat.rows + 1] = line
	if #D.combat.rows > 600 then table.remove(D.combat.rows, 1) end
	D.log.add("CMB " .. line)
	D.log.event("CMB " .. line)
	return line
end

function D.combat.flat(name)
	return string.lower((string.gsub(tostring(name), "[^%w]", "")))
end

function D.combat.worth(text, words)
	local lower = string.lower(tostring(text))
	for _, word in ipairs(words) do
		if string.find(lower, word, 1, true) then return true end
	end
	return false
end

function D.combat.humanoid(character)
	local humanoid = nil
	pcall(function()
		humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
	end)
	return humanoid
end

function D.combat.toolOf(character)
	local tool = nil
	pcall(function()
		tool = character and character:FindFirstChildOfClass("Tool") or nil
	end)
	return tool
end

function D.combat.who(character)
	if character == nil then return "?" end
	local players = D.svc("Players")
	local player = nil
	pcall(function()
		player = players and players:GetPlayerFromCharacter(character) or nil
	end)
	if player then return D.nm(player) end
	return D.nm(character)
end

function D.combat.distance(character)
	local _, mine = D.clicks.character()
	if character == nil or mine == nil or character == mine then return nil end
	local a, b = nil, nil
	pcall(function()
		a = mine:FindFirstChild("HumanoidRootPart") or mine:FindFirstChild("Head")
		b = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
	end)
	local pa = a and D.get(a, "Position")
	local pb = b and D.get(b, "Position")
	if pa == nil or pb == nil then return nil end
	return (pa - pb).Magnitude
end

function D.combat.nearest(character)
	local players = D.svc("Players")
	if players == nil then return nil, nil end
	local best, bestDistance = nil, nil
	for _, player in ipairs(players:GetPlayers()) do
		local other = D.get(player, "Character")
		if other and other ~= character then
			local distance = D.combat.distance(other)
			if distance and (bestDistance == nil or distance < bestDistance) then
				best, bestDistance = D.nm(player), distance
			end
		end
	end
	return best, bestDistance
end

function D.combat.toolStat(name)
	local stat = D.combat.byTool[name]
	if stat == nil then
		stat = { name = name, swings = 0, hits = 0, damage = 0 }
		D.combat.byTool[name] = stat
	end
	return stat
end

function D.combat.targetStat(name)
	local stat = D.combat.byTarget[name]
	if stat == nil then
		stat = { name = name, hits = 0, damage = 0, taken = 0, kills = 0, firstAt = nil, lastAt = nil }
		D.combat.byTarget[name] = stat
	end
	return stat
end

function D.combat.flagsOf(inst, source)
	if inst == nil or type(inst.GetAttributes) ~= "function" then return end
	local ok, attrs = pcall(function() return inst:GetAttributes() end)
	if not ok or type(attrs) ~= "table" then return end
	local names = {}
	for name in pairs(attrs) do names[#names + 1] = tostring(name) end
	table.sort(names)
	local now = D.now()
	for _, name in ipairs(names) do
		local flat = D.combat.flat(name)
		if D.combat.worth(flat, D.combat.FLAG_WORDS) then
			local key = source .. "/" .. name
			local text = D.fmt(attrs[name])
			if D.combat.seen[key] ~= text then
				D.combat.seen[key] = text
				if D.combat.keyAt[key] == nil or now - D.combat.keyAt[key] >= 0.1 then
					D.combat.keyAt[key] = now
					D.combat.push("STATE", string.format("%s %s=%s", source, name, text))
					-- block and parry counts have one owner: D.parry reads the tool
					-- attributes. Here only the feint flag is counted.
					if string.find(flat, "feint", 1, true) then
						D.combat.feints = D.combat.feints + 1
					end
				end
			end
		end
	end
end

function D.combat.damaged(character, name, isLocal, health)
	local old = D.combat.health[character]
	D.combat.health[character] = health
	if type(old) ~= "number" or type(health) ~= "number" then return end
	local delta = health - old
	if math.abs(delta) < 0.01 then return end
	local rows = {
		"who=" .. tostring(name),
		string.format("hp=%s->%s", D.fmt(old), D.fmt(health)),
		string.format("delta=%+.1f", delta),
	}
	local distance = D.combat.distance(character)
	if distance then rows[#rows + 1] = string.format("dist=%.1f", distance) end
	if isLocal then
		D.combat.taken = D.combat.taken + 1
		D.state.taken = D.combat.taken
		local nearest, nearestDistance = D.combat.nearest(character)
		if nearest then
			rows[#rows + 1] = string.format("nearest=%s@%.1f", nearest, nearestDistance)
			local attacker = D.combat.targetStat(nearest)
			attacker.taken = attacker.taken + math.abs(delta)
		end
		D.combat.push("TAKEN", table.concat(rows, " "))
		return
	end
	D.combat.hits = D.combat.hits + 1
	D.state.hits = D.combat.hits
	local target = D.combat.targetStat(tostring(name))
	target.hits = target.hits + 1
	target.firstAt = target.firstAt or D.now()
	target.lastAt = D.now()
	if delta < 0 then target.damage = target.damage + math.abs(delta) end
	if D.combat.lastSwing then
		local since = D.now() - D.combat.lastSwing
		if since <= 1.5 then
			rows[#rows + 1] = string.format("swing=+%.2fs", since)
			if D.combat.lastSwingTool then
				rows[#rows + 1] = "tool=" .. D.combat.lastSwingTool
				local stat = D.combat.toolStat(D.combat.lastSwingTool)
				stat.hits = stat.hits + 1
				if delta < 0 then stat.damage = stat.damage + math.abs(delta) end
			end
		end
	end
	pcall(D.actions.hit, name, delta)
	D.combat.push("DAMAGE", table.concat(rows, " "))
end

function D.combat.died(character, name, isLocal)
	local rows = { "who=" .. tostring(name) }
	if isLocal then
		D.combat.deaths = D.combat.deaths + 1
		D.state.deaths = D.combat.deaths
		D.combat.push("DEATH", table.concat(rows, " "))
		return
	end
	D.combat.kills = D.combat.kills + 1
	D.state.kills = D.combat.kills
	local target = D.combat.targetStat(tostring(name))
	target.kills = target.kills + 1
	if target.firstAt then
		rows[#rows + 1] = string.format("ttk=%.2fs", D.now() - target.firstAt)
	end
	pcall(D.money.noteKill, name)
	pcall(D.targets.noteKill, name)
	if D.combat.lastSwing then
		local since = D.now() - D.combat.lastSwing
		if since <= 2 then
			rows[#rows + 1] = string.format("swing=+%.2fs", since)
			if D.combat.lastSwingTool then rows[#rows + 1] = "tool=" .. D.combat.lastSwingTool end
		end
	end
	local distance = D.combat.distance(character)
	if distance then rows[#rows + 1] = string.format("dist=%.1f", distance) end
	D.combat.push("KILL", table.concat(rows, " "))
end

function D.combat.watch(character)
	if character == nil or D.combat.watched[character] then return end
	if (D.combat.watchCount or 0) >= 400 then return end
	local humanoid = D.combat.humanoid(character)
	if humanoid == nil then return end
	D.combat.watched[character] = true
	D.combat.watchCount = (D.combat.watchCount or 0) + 1
	local name = D.combat.who(character)
	local _, mine = D.clicks.character()
	local isLocal = (character == mine)
	D.combat.health[character] = D.get(humanoid, "Health")
	pcall(function()
		humanoid.HealthChanged:Connect(function(health)
			pcall(D.combat.damaged, character, name, isLocal, health)
		end)
	end)
	pcall(function()
		humanoid.Died:Connect(function()
			pcall(D.combat.died, character, name, isLocal)
		end)
	end)
end

function D.combat.connectPlayers()
	local players = D.svc("Players")
	if players == nil then return end
	local function watchPlayer(player)
		pcall(function()
			local character = D.get(player, "Character")
			if character then D.combat.watch(character) end
			player.CharacterAdded:Connect(function(newCharacter)
				D.combat.watched[newCharacter] = nil
				pcall(D.combat.watch, newCharacter)
			end)
		end)
	end
	pcall(function()
		for _, player in ipairs(players:GetPlayers()) do watchPlayer(player) end
		players.PlayerAdded:Connect(watchPlayer)
	end)
	D.log.add("combat: watching every player's humanoid (damage, kills, deaths)")
end

function D.combat.popupText(inst)
	local class = D.cls(inst)
	if class ~= "TextLabel" and class ~= "TextButton" then return nil end
	local text = D.get(inst, "Text")
	if type(text) ~= "string" then return nil end
	text = string.gsub(text, "^%s*(.-)%s*$", "%1")
	if #text == 0 or #text > 16 then return nil end
	if string.match(text, "%d") == nil then return nil end
	return text
end

function D.combat.popup(inst)
	local text = D.combat.popupText(inst)
	if text == nil then return nil end
	D.combat.popups = D.combat.popups + 1
	local number = tonumber(string.match(text, "%-?%d+%.?%d*"))
	if number then
		D.combat.popupValues[number] = (D.combat.popupValues[number] or 0) + 1
	end
	if D.combat.popups > 400 then return nil end
	local rows = { "text=" .. text }
	local adornee = nil
	pcall(function()
		local node = inst
		for _ = 1, 3 do
			node = D.get(node, "Parent")
			if node == nil then break end
			local value = D.get(node, "Adornee")
			if value ~= nil then
				adornee = value
				break
			end
		end
	end)
	if adornee then rows[#rows + 1] = "at=" .. D.full(adornee) end
	rows[#rows + 1] = "path=" .. D.full(inst)
	return D.combat.push("POPUP", table.concat(rows, " "))
end

function D.combat.watchPopups()
	local function connect(root)
		if root == nil then return end
		pcall(function()
			root.DescendantAdded:Connect(function(inst)
				pcall(D.combat.popup, inst)
			end)
		end)
	end
	local players = D.svc("Players")
	local player = players and D.get(players, "LocalPlayer")
	connect(player and D.get(player, "PlayerGui"))
	connect(workspace)
	D.log.add("combat: watching damage popups (TextLabel with numbers)")
end

function D.combat.incoming(remote, args, count)
	local name = D.nm(remote)
	if not D.combat.worth(name, D.combat.REMOTE_WORDS) then return end
	if D.combat.receives >= 300 then return end
	D.combat.receives = D.combat.receives + 1
	D.combat.push("IN", string.format("%s(%s)", name, D.argsText(args, count)))
end

function D.combat.swing(source)
	local text = tostring(source)
	if string.sub(text, 1, 5) ~= "tool:" then return end
	local name = string.sub(text, 6)
	D.combat.swings = D.combat.swings + 1
	D.state.swings = D.combat.swings
	D.combat.lastSwing = D.now()
	D.combat.lastSwingTool = name
	local stat = D.combat.toolStat(name)
	stat.swings = stat.swings + 1
	local _, character = D.clicks.character()
	local tool = D.combat.toolOf(character)
	if tool then
		stat.attrs = D.attrText(tool) or stat.attrs
		stat.class = D.cls(tool)
		pcall(D.targets.hitbox, tool)
	end
	D.combat.push("SWING", string.format("tool=%s #%d%s", name, stat.swings,
		stat.attrs and (" [" .. stat.attrs .. "]") or ""))
end

function D.combat.scanTargets()
	local players = D.svc("Players")
	if players == nil then return end
	local _, mine = D.clicks.character()
	local list = {}
	for _, player in ipairs(players:GetPlayers()) do
		local character = D.get(player, "Character")
		if character and character ~= mine then
			local humanoid = D.combat.humanoid(character)
			local tool = D.combat.toolOf(character)
			local team = D.get(player, "Team")
			list[#list + 1] = {
				name = D.nm(player),
				hp = humanoid and D.get(humanoid, "Health") or nil,
				maxHp = humanoid and D.get(humanoid, "MaxHealth") or nil,
				dist = D.combat.distance(character),
				tool = tool and D.nm(tool) or nil,
				team = team and D.nm(team) or nil,
			}
		end
	end
	table.sort(list, function(a, b)
		if a.dist == nil then return false end
		if b.dist == nil then return true end
		return a.dist < b.dist
	end)
	D.combat.targets = list
end

function D.combat.sample()
	if D.now() - D.combat.sampleAt < 0.2 then return end
	D.combat.sampleAt = D.now()
	local player, character = D.clicks.character()
	if player then D.combat.flagsOf(player, "player") end
	if character == nil then return end
	D.combat.watch(character)
	D.combat.flagsOf(character, "char")
	local humanoid = D.combat.humanoid(character)
	if humanoid then D.combat.flagsOf(humanoid, "humanoid") end
	local tool = D.combat.toolOf(character)
	if tool then
		local name = D.nm(tool)
		D.combat.flagsOf(tool, "tool:" .. name)
		local stat = D.combat.toolStat(name)
		stat.attrs = D.attrText(tool) or stat.attrs
		stat.class = D.cls(tool)
	end
end

function D.combat.report()
	local add = D.report.add
	add(string.format("swings=%d hpChanges=%d kills=%d deaths=%d taken=%d popups=%d combatRemotes=%d",
		D.combat.swings, D.combat.hits, D.combat.kills, D.combat.deaths,
		D.combat.taken, D.combat.popups, D.combat.receives))
	local blocks = (D.parry and D.parry.blocks) or D.combat.blocks
	local parries = (D.parry and D.parry.parries) or D.combat.parries
	add(string.format("blockState=%d parryState=%d feintState=%d rows=%d (block and parry come from the tool attributes)",
		blocks, parries, D.combat.feints, D.combat.count))
	add(string.format("animSwings=%d animations=%d animSamples=%d",
		D.combat.anims, D.anims.count, D.anims.samples))
	if D.combat.swings == 0 and D.combat.anims > 0 then
		add("Tool.Activated never fired; animation-named attack tracks are the swing evidence for this game")
	elseif D.combat.anims == 0 and D.anims.samples > 0 then
		add("no animation track was returned by GetPlayingAnimationTracks")
	end

	local animNames = {}
	for name in pairs(D.anims.names) do animNames[#animNames + 1] = name end
	if #animNames > 0 then
		table.sort(animNames, function(a, b)
			return D.anims.names[a].count > D.anims.names[b].count
		end)
		add("-- animation tracks (attack-named tracks are counted as swing candidates)")
		for index = 1, math.min(#animNames, 20) do
			local stat = D.anims.names[animNames[index]]
			add(string.format("%-34s plays=%-3d length=%s", stat.name, stat.count, D.fmt(stat.length)))
		end
	end

	local popupValues = {}
	for value in pairs(D.combat.popupValues) do popupValues[#popupValues + 1] = value end
	if #popupValues > 0 then
		table.sort(popupValues)
		table.sort(popupValues, function(a, b)
			if D.combat.popupValues[a] ~= D.combat.popupValues[b] then
				return D.combat.popupValues[a] > D.combat.popupValues[b]
			end
			return a < b
		end)
		add("-- damage popup values (what the client printed on a hit)")
		local shown = {}
		for index = 1, math.min(#popupValues, 14) do
			local value = popupValues[index]
			shown[#shown + 1] = string.format("%s x%d", D.fmt(value), D.combat.popupValues[value])
		end
		add("  " .. table.concat(shown, "  "))
	end

	local tools = {}
	for name in pairs(D.combat.byTool) do tools[#tools + 1] = name end
	table.sort(tools)
	if #tools == 0 then
		add("no weapon seen: equip a sword and swing during the window")
		if D.clicks.count > 0 then
			add(string.format("%d clicks but no Tool.Activated: this game attacks through its own client code, not the tool - read CLICKS and the IN rows, and SKINS for the equipped weapon", D.clicks.count))
		end
	else
		add("-- weapons (nearHits/nearDamage: hp change within 1.5s of a swing)")
		for _, name in ipairs(tools) do
			local stat = D.combat.byTool[name]
			add(string.format("%-26s swings=%-3d nearHits=%-3d nearDamage=%6.0f%s",
				name, stat.swings, stat.hits, stat.damage,
				stat.attrs and ("  [" .. stat.attrs .. "]") or ""))
		end
	end

	local names = {}
	for name in pairs(D.combat.byTarget) do names[#names + 1] = name end
	table.sort(names, function(a, b)
		return D.combat.byTarget[a].damage > D.combat.byTarget[b].damage
	end)
	if #names > 0 then
		add("-- hp changes by target (client-side view)")
		for _, name in ipairs(names) do
			local stat = D.combat.byTarget[name]
			add(string.format("%-20s hpChanges=%-3d damage=%6.0f taken=%6.0f kills=%d",
				name, stat.hits, stat.damage, stat.taken, stat.kills))
		end
	end

	D.combat.scanTargets()
	if #D.combat.targets > 0 then
		add("-- players in the server, nearest first")
		for index = 1, math.min(#D.combat.targets, 30) do
			local target = D.combat.targets[index]
			add(string.format("%-18s hp=%s/%s dist=%s tool=%s%s",
				target.name, D.fmt(target.hp), D.fmt(target.maxHp),
				target.dist and string.format("%.1f", target.dist) or "?",
				tostring(target.tool or "none"),
				target.team and (" team=" .. target.team) or ""))
		end
	end

	local remotes = {}
	for _, remote in ipairs(D.data.remotes) do
		if D.combat.worth(remote.path, D.combat.REMOTE_WORDS) then
			remotes[#remotes + 1] = remote
		end
	end
	if #remotes > 0 then
		add(string.format("-- combat remotes (%d): names, classes, listener counts", #remotes))
		for index = 1, math.min(#remotes, 200) do
			local remote = remotes[index]
			add(string.format("%-22s %-56s listeners=%s", remote.class, remote.path,
				tostring(remote.listeners or "?")))
		end
	end

	if #D.combat.rows > 0 then
		add("-- combat log (oldest first)")
		for _, row in ipairs(D.combat.rows) do add(row) end
	else
		add("no combat rows: nothing was equipped or nothing changed health in the window")
	end
end

--===========================================================================
-- money: where the balance lives, and what pays it out
--===========================================================================

-- An auto-money loop needs three things: the object that holds the balance,
-- the event that grants it, and the size of a gain. So every money-named
-- Value object and attribute is watched with old->new deltas, a 3 second ring
-- of what the client just did (incoming remotes, outgoing calls) is kept, and
-- every gain is credited to that ring. The report then ranks the remotes that
-- paid out instead of asking anyone to guess. Leaderstats and money-looking
-- TextLabels are followed too, because the number on screen is ground truth.

D.money = {
	rows = {},
	count = 0,
	changes = 0,
	gains = 0,
	spends = 0,
	stats = {},
	stat = {},
	watched = {},
	labelsWatched = {},
	labels = {},
	labelAt = {},
	recent = {},
	near = {},
	remotes = {},
	attrLast = {},
	killAt = -10,
	killName = nil,
	sampleAt = -10,
}

D.money.WORDS = {
	"yen", "coin", "cash", "money", "gold", "soul", "shard", "gem", "credit",
	"token", "balance", "wallet", "currency", "bounty", "loot", "stash", "bank",
	"reward", "price", "pay", "profit", "income", "salary", "dollar", "yuan",
}

-- word matching, not substring: "storaGEMode" must not count as a gem
function D.money.segments(text)
	local out = {}
	local spaced = string.gsub(tostring(text), "(%l)(%u)", "%1 %2")
	spaced = string.gsub(spaced, "(%u)(%u%l)", "%1 %2")
	for segment in string.gmatch(spaced, "[%w]+") do
		out[#out + 1] = string.lower(segment)
	end
	return out
end

function D.money.want(text)
	if text == nil then return false end
	for _, segment in ipairs(D.money.segments(text)) do
		for _, word in ipairs(D.money.WORDS) do
			if segment == word then return true end
			if #segment > #word then
				if string.sub(segment, 1, #word) == word then return true end
				if string.sub(segment, -#word) == word then return true end
			end
		end
	end
	return false
end

function D.money.push(kind, text)
	D.money.count = D.money.count + 1
	local line = string.format("%7.2f %-7s %s", D.now(), kind, text)
	D.money.rows[#D.money.rows + 1] = line
	if #D.money.rows > 500 then table.remove(D.money.rows, 1) end
	D.log.add("MON " .. line)
	D.log.event("MON " .. line)
	return line
end

function D.money.statFor(path, name)
	local stat = D.money.stat[path]
	if stat == nil then
		stat = { path = path, name = name or "?", last = nil, first = nil,
			changes = 0, gains = 0, spends = 0, net = 0, inst = nil }
		D.money.stat[path] = stat
		D.money.stats[#D.money.stats + 1] = stat
	end
	return stat
end

function D.money.value(inst, path)
	if inst == nil or D.money.watched[inst] then return end
	if not D.money.want(path) and not D.money.want(D.nm(inst)) then return end
	local ok, value = pcall(function() return inst.Value end)
	if not ok then return end
	local kind = type(value)
	if kind ~= "number" and kind ~= "string" then return end
	D.money.watched[inst] = true
	local stat = D.money.statFor(path, D.nm(inst))
	stat.inst = inst
	stat.last = value
	if stat.first == nil then stat.first = value end
	pcall(function()
		inst:GetPropertyChangedSignal("Value"):Connect(function()
			pcall(D.money.changed, inst, path)
		end)
	end)
	pcall(function()
		inst.Changed:Connect(function(prop)
			if prop == "Value" then pcall(D.money.changed, inst, path) end
		end)
	end)
end

-- the ring: everything the client did in the last few seconds, so a gain can
-- be credited to the call or event that caused it
function D.money.note(key, dir, name, sample)
	D.money.recent[#D.money.recent + 1] = { t = D.now(), key = key, dir = dir, name = name, near = 0, delta = 0 }
	while #D.money.recent > 96 do table.remove(D.money.recent, 1) end
	if D.combat.worth(D.combat.flat(name), D.money.WORDS) then
		local id = dir .. " " .. tostring(name)
		local stat = D.money.remotes[id]
		if stat == nil then
			stat = { id = id, name = tostring(name), dir = dir, count = 0, samples = {} }
			D.money.remotes[id] = stat
		end
		stat.count = stat.count + 1
		if #stat.samples < 3 then
			stat.samples[#stat.samples + 1] = sample
			D.money.push(dir, string.format("%s %s", name, sample))
		end
	end
end

function D.money.correlate(delta)
	local now = D.now()
	for index = #D.money.recent, 1, -1 do
		local entry = D.money.recent[index]
		if now - entry.t > 3 then
			table.remove(D.money.recent, index)
		else
			entry.near = entry.near + 1
			entry.delta = entry.delta + delta
			local stat = D.money.near[entry.key]
			if stat == nil then
				stat = { key = entry.key, name = entry.name, inCount = 0, outCount = 0,
					near = 0, delta = 0, best = nil, sample = nil }
				D.money.near[entry.key] = stat
			end
			if entry.dir == "IN" then stat.inCount = stat.inCount + 1 else stat.outCount = stat.outCount + 1 end
			local gap = now - entry.t
			if stat.best == nil or gap < stat.best then stat.best = gap end
			stat.near = stat.near + 1
			stat.delta = stat.delta + delta
			if stat.sample == nil then
				stat.sample = string.format("first at %.2fs after, delta=%+.0f", now - entry.t, delta)
			end
		end
	end
end

-- rank a correlated call: an incoming event that names money is the payout;
-- an outgoing shop/equip call near a balance change is usually the spend that
-- let the UI refresh, not the source of the gain
function D.money.score(stat)
	local flat = string.lower(tostring(stat.name or stat.key or ""))
	local score, named = 0, false
	if (stat.inCount or 0) > 0 then score = score + 10 end
	for _, word in ipairs({ "exp", "reward", "payout", "income", "bonus", "bounty",
		"earn", "cash", "yen", "coin", "money", "profit" }) do
		if string.find(flat, word, 1, true) then
			score = score + 3
			named = true
		end
	end
	-- incoming is better than outgoing, but a generic event that happens to
	-- land near a gain is not a payout unless it names money or is immediate
	local strong = named or ((stat.inCount or 0) > 0 and (stat.best or 99) <= 0.25)
	if string.find(flat, "buy", 1, true) or string.find(flat, "equip", 1, true)
		or string.find(flat, "shop", 1, true) or string.find(flat, "preview", 1, true)
		or string.find(flat, "fetch", 1, true) or string.match(flat, "^get")
		or string.find(flat, "balance", 1, true) then
		score = score - 8
		strong = false
	end
	return score, strong
end

function D.money.changed(inst, path)
	local stat = D.money.stat[path]
	if stat == nil or stat.inst ~= inst then return end
	local ok, value = pcall(function() return inst.Value end)
	if not ok then return end
	local old = stat.last
	if old == value then return end
	stat.last = value
	stat.changes = stat.changes + 1
	D.money.changes = D.money.changes + 1
	D.state.money = D.money.changes
	local delta = nil
	if type(old) == "number" and type(value) == "number" then
		delta = value - old
		stat.net = stat.net + delta
		if delta > 0 then
			stat.gains = stat.gains + delta
			D.money.gains = D.money.gains + delta
		elseif delta < 0 then
			stat.spends = stat.spends + math.abs(delta)
			D.money.spends = D.money.spends + math.abs(delta)
		end
	end
	local rows = { "path=" .. path }
	if delta then
		rows[#rows + 1] = string.format("old=%s new=%s delta=%+.0f", D.fmt(old), D.fmt(value), delta)
	else
		rows[#rows + 1] = string.format("old=%s new=%s", D.fmt(old), D.fmt(value))
	end
	if D.money.killAt >= 0 and D.now() - D.money.killAt <= 5 then
		rows[#rows + 1] = string.format("sinceKill=+%.2fs", D.now() - D.money.killAt)
		if D.money.killName then rows[#rows + 1] = "killed=" .. D.money.killName end
	end
	local kind = "SET"
	if delta and delta > 0 then kind = "GAIN" elseif delta and delta < 0 then kind = "SPEND" end
	D.money.push(kind, table.concat(rows, " "))
	if delta and delta > 0 then D.money.correlate(delta) end
end

function D.money.attrs(inst, source)
	if inst == nil or type(inst.GetAttributes) ~= "function" then return end
	local ok, attrs = pcall(function() return inst:GetAttributes() end)
	if not ok or type(attrs) ~= "table" then return end
	for name, value in pairs(attrs) do
		if type(value) == "number" and D.money.want(name) then
			local key = tostring(source) .. "/" .. tostring(name)
			local old = D.money.attrLast[key]
			D.money.attrLast[key] = value
			if old ~= nil and old ~= value then
				D.money.push("ATTR", string.format("%s %s->%s delta=%+.0f", key, D.fmt(old), D.fmt(value), value - old))
			end
		end
	end
end

function D.money.noteKill(name)
	D.money.killAt = D.now()
	D.money.killName = tostring(name)
end

function D.money.labelWanted(text)
	if type(text) ~= "string" or #text == 0 or #text > 32 then return false end
	if string.match(text, "%d") == nil then return false end
	if string.find(text, "¥", 1, true) or string.find(text, "$", 1, true) then return true end
	return D.money.want(text)
end

function D.money.label(inst, path)
	if inst == nil or D.money.labelsWatched[inst] then return end
	local text = D.get(inst, "Text")
	if type(text) ~= "string" then return end
	if not D.money.labelWanted(text) and not D.money.want(D.nm(inst)) then return end
	D.money.labelsWatched[inst] = true
	D.money.labels[path] = text
	pcall(function()
		inst:GetPropertyChangedSignal("Text"):Connect(function()
			pcall(D.money.labelChanged, inst, path)
		end)
	end)
end

function D.money.labelChanged(inst, path)
	local text = D.get(inst, "Text")
	if type(text) ~= "string" then return end
	local old = D.money.labels[path]
	if old == text then return end
	D.money.labels[path] = text
	if not D.money.labelWanted(text) or D.now() - (D.money.labelAt[path] or -10) < 0.3 then return end
	D.money.labelAt[path] = D.now()
	D.money.push("LABEL", string.format("%s \"%s\" -> \"%s\"", path, tostring(old or ""), text))
end

function D.money.scanLabels(root, cap)
	if root == nil then return end
	local budget = cap or 1200
	local function walk(inst, depth, path)
		if depth > 5 or budget <= 0 then return end
		for _, child in ipairs(D.kids(inst)) do
			if budget <= 0 then return end
			budget = budget - 1
			local childPath = path .. "/" .. D.nm(child)
			local class = D.cls(child)
			if class == "TextLabel" or class == "TextButton" then
				D.money.label(child, childPath)
				D.skins.asset(child, childPath)
			elseif class == "ImageLabel" or class == "ImageButton" then
				D.skins.asset(child, childPath)
			end
			walk(child, depth + 1, childPath)
		end
	end
	walk(root, 1, D.full(root))
end

function D.money.incoming(remote, args, count)
	local name = D.nm(remote)
	D.money.note(name .. "()", "IN", name, string.format("%s(%s)", name, D.argsText(args, count)))
end

function D.money.call(remote, method, args, count)
	local name = D.nm(remote)
	local key = name .. ":" .. method
	D.money.note(key, "OUT", name, string.format("%s(%s)", key, D.argsText(args, count)))
end

function D.money.connect()
	local players = D.svc("Players")
	local player = players and D.get(players, "LocalPlayer")
	if player == nil then return end
	local function watchLeaderstats()
		pcall(function()
			local leaderstats = player:FindFirstChild("leaderstats")
			if leaderstats == nil then return end
			for _, child in ipairs(D.kids(leaderstats)) do
				D.money.value(child, "leaderstats/" .. D.nm(child))
			end
		end)
	end
	watchLeaderstats()
	pcall(function()
		player.ChildAdded:Connect(function(child)
			if D.nm(child) == "leaderstats" then watchLeaderstats() end
		end)
	end)
	local gui = D.get(player, "PlayerGui")
	D.money.scanLabels(gui, 1500)
	if gui then
		pcall(function()
			gui.DescendantAdded:Connect(function(inst)
				pcall(D.money.label, inst, D.full(inst))
				pcall(D.skins.asset, inst, D.full(inst))
			end)
		end)
	end
	D.log.add("money: watching leaderstats, money values, money attributes and balance labels")
end

function D.money.sample()
	if D.now() - D.money.sampleAt < 0.5 then return end
	D.money.sampleAt = D.now()
	local player = D.clicks.character()
	if player then D.money.attrs(player, "player") end
	local players = D.svc("Players")
	local localPlayer = players and D.get(players, "LocalPlayer")
	if localPlayer then
		pcall(function()
			local leaderstats = localPlayer:FindFirstChild("leaderstats")
			if leaderstats then
				for _, child in ipairs(D.kids(leaderstats)) do
					D.money.value(child, "leaderstats/" .. D.nm(child))
				end
			end
		end)
	end
end

function D.money.report()
	local add = D.report.add
	local remoteCount = 0
	for _ in pairs(D.money.remotes) do remoteCount = remoteCount + 1 end
	add(string.format("trackedValues=%d changes=%d gains=%.0f spends=%.0f net=%+.0f moneyRemotes=%d",
		#D.money.stats, D.money.changes, D.money.gains, D.money.spends,
		D.money.gains - D.money.spends, remoteCount))

	if #D.money.stats == 0 then
		add("no money value found: open the shop or the leaderboard during the window")
	else
		local stats = {}
		for index = 1, #D.money.stats do stats[index] = D.money.stats[index] end
		table.sort(stats, function(a, b)
			if a.gains ~= b.gains then return a.gains > b.gains end
			return a.path < b.path
		end)
		add("-- balances (path first -> last, gains, spends)")
		for index = 1, math.min(#stats, 60) do
			local stat = stats[index]
			add(string.format("%-58s %s -> %s  net=%+.0f gains=%.0f spends=%.0f changes=%d",
				stat.path, D.fmt(stat.first), D.fmt(stat.last),
				stat.net, stat.gains, stat.spends, stat.changes))
		end
	end

	local remotes = {}
	for key in pairs(D.money.remotes) do remotes[#remotes + 1] = key end
	table.sort(remotes)
	if #remotes > 0 then
		add("-- money-named remotes")
		for _, key in ipairs(remotes) do
			local stat = D.money.remotes[key]
			add(string.format("%s %-34s events=%d", stat.dir, stat.name, stat.count))
			for _, sample in ipairs(stat.samples) do add("  " .. sample) end
		end
	end

	local near = {}
	for key in pairs(D.money.near) do near[#near + 1] = key end
	if #near > 0 then
		table.sort(near, function(a, b)
			local x, y = D.money.near[a], D.money.near[b]
			if (x.best or 99) ~= (y.best or 99) then return (x.best or 99) < (y.best or 99) end
			return x.near > y.near
		end)
		add("-- candidates: calls/events within 3s before a gain, nearest first")
		for index = 1, math.min(#near, 25) do
			local stat = D.money.near[near[index]]
			add(string.format("%-46s gains=%-2d total=%.0f nearest=+%.2fs  %s",
				stat.key, stat.near, stat.delta, stat.best or 0, tostring(stat.sample or "")))
		end
	end

	if #D.money.rows > 0 then
		add("-- balance log (oldest first)")
		local start = math.max(1, #D.money.rows - 200 + 1)
		for index = start, #D.money.rows do add(D.money.rows[index]) end
	else
		add("no balance rows: no money value changed in the window")
	end
end

--===========================================================================
-- skins: what a weapon looks like, and every asset id around it
--===========================================================================

-- A skin changer either edits the weapon model (MeshId/TextureId/Color) or
-- fires an apply/equip remote. Both are captured here: each Tool gets a
-- cosmetic snapshot that is diffed on every change signal and on every sample,
-- the character's own look is followed the same way, every asset id in a tool
-- or in the GUI is listed with its path, and skin-named remotes keep their
-- first argument samples. Diff rows say exactly which property moved, which is
-- the write a skin script has to repeat.

D.skins = {
	rows = {},
	count = 0,
	changes = 0,
	tools = {},
	order = {},
	watched = {},
	assetMap = {},
	assetCount = 0,
	catalog = {},
	catalogCount = 0,
	catalogAt = -10,
	catalogRoot = nil,
	remotes = {},
	lastAt = {},
	look = nil,
	sampleAt = -10,
}

D.skins.WORDS = {
	"skin", "mesh", "texture", "decal", "material", "color", "colour", "trail",
	"effect", "cosmetic", "shirt", "pants", "accessory", "weapon", "sword",
	"blade", "katana", "glow", "vfx", "appearance", "outfit", "charm", "wrap",
	"camo", "pattern", "shiny", "neon", "animation", "emote",
}

D.skins.ASSET_PROPS = {
	Tool = { "TextureId" },
	MeshPart = { "MeshId", "TextureID" },
	SpecialMesh = { "MeshId", "TextureId" },
	Decal = { "Texture" },
	Texture = { "Texture" },
	Shirt = { "Template" },
	Pants = { "Template" },
	ShirtGraphic = { "Graphic" },
	ImageLabel = { "Image" },
	ImageButton = { "Image" },
	Sound = { "SoundId" },
	Animation = { "AnimationId" },
	ParticleEmitter = { "Texture" },
	Trail = { "Texture" },
	Beam = { "Texture" },
	SurfaceAppearance = { "ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap" },
}

function D.skins.push(kind, text)
	D.skins.count = D.skins.count + 1
	local line = string.format("%7.2f %-7s %s", D.now(), kind, text)
	D.skins.rows[#D.skins.rows + 1] = line
	if #D.skins.rows > 500 then table.remove(D.skins.rows, 1) end
	D.log.add("SKN " .. line)
	D.log.event("SKN " .. line)
	return line
end

function D.skins.asset(inst, path)
	local props = D.skins.ASSET_PROPS[D.cls(inst)]
	if props == nil or D.skins.assetCount >= 600 then return end
	for _, key in ipairs(props) do
		local ok, value = pcall(function() return inst[key] end)
		if ok and type(value) == "string" and #value > 0 then
			local id = string.match(value, "rbxassetid://%d+")
			if id == nil then id = string.match(value, "rbxasset://[^%s]+") end
			if id and D.skins.assetMap[id] == nil then
				D.skins.assetMap[id] = path
				D.skins.assetCount = D.skins.assetCount + 1
			end
		end
	end
end

function D.skins.assets(root, cap)
	if root == nil then return end
	D.skins.asset(root, D.full(root))
	local budget = cap or 400
	local function walk(inst, depth, path)
		if depth > 4 or budget <= 0 then return end
		for _, child in ipairs(D.kids(inst)) do
			if budget <= 0 then return end
			budget = budget - 1
			local childPath = path .. "/" .. D.nm(child)
			D.skins.asset(child, childPath)
			walk(child, depth + 1, childPath)
		end
	end
	walk(root, 1, D.full(root))
end

-- the game's own skin catalog is a model per skin under
-- ReplicatedStorage.ShopData["Weapon Skins"]<weapon>.<skin>; its parts carry the
-- mesh and texture ids a skin changer has to write, so they are read here.
D.skins.NAMED_REMOTES = {
	"EquipWeapon", "GetWeaponSkinPreview", "ForceSelectShopItem", "WeaponVFX",
	"InitialWeaponEvent", "ChangeFakeWeaponTransparency", "WeaponR",
}

function D.skins.isNamed(name)
	local flat = D.combat.flat(name)
	for _, entry in ipairs(D.skins.NAMED_REMOTES) do
		if D.combat.flat(entry) == flat then return true end
	end
	return false
end

function D.skins.partsOf(model)
	local parts = {}
	local function walk(inst, depth)
		if depth > 4 or #parts >= 12 then return end
		for _, child in ipairs(D.kids(inst)) do
			local class = D.cls(child)
			if class == "MeshPart" or class == "Part" then
				local mesh = D.get(child, "MeshId")
				local tex = D.get(child, "TextureID")
				local color = D.get(child, "Color")
				local material = D.get(child, "Material")
				local size = D.get(child, "Size")
				parts[#parts + 1] = string.format("%s mesh=%s tex=%s color=%s mat=%s size=%s",
					D.nm(child), tostring(mesh or "-"), tostring(tex or "-"), D.fmt(color),
					tostring(material or "-"),
					size and string.format("%.2f,%.2f,%.2f", size.X, size.Y, size.Z) or "-")
			else
				walk(child, depth + 1)
			end
		end
	end
	walk(model, 0)
	return parts
end

function D.skins.scanCatalog()
	if D.skins.catalogAt >= 0 and D.now() - D.skins.catalogAt < 10 then return end
	D.skins.catalogAt = D.now()
	local rs = D.svc("ReplicatedStorage")
	local shop = rs and D.get(rs, "ShopData")
	local skins = shop and D.get(shop, "Weapon Skins")
	if skins == nil then return end
	D.skins.catalogRoot = D.full(skins)
	for _, weapon in ipairs(D.kids(skins)) do
		for _, skin in ipairs(D.kids(weapon)) do
			if D.skins.catalogCount >= 200 then return end
			local path = D.full(skin)
			if D.skins.catalog[path] == nil then
				D.skins.catalogCount = D.skins.catalogCount + 1
				D.skins.catalog[path] = {
					path = path,
					name = D.nm(skin),
					weapon = D.nm(weapon),
					tags = D.tagText(skin),
					attrs = D.attrText(skin),
					parts = D.skins.partsOf(skin),
				}
			end
		end
	end
end

function D.skins.read(tool)
	local map = {}
	map.class = D.cls(tool)
	local textureId = D.get(tool, "TextureId")
	if type(textureId) == "string" then map.textureId = textureId end
	local handle = D.get(tool, "Handle")
	if handle then
		map.handle = D.cls(handle)
		local meshId = D.get(handle, "MeshId")
		if type(meshId) == "string" then map.mesh = meshId end
		local tex = D.get(handle, "TextureID")
		if type(tex) == "string" then map.tex = tex end
		local color = D.get(handle, "Color")
		if color ~= nil then map.color = D.fmt(color) end
		local material = D.get(handle, "Material")
		if material ~= nil then map.material = tostring(material) end
		local size = D.get(handle, "Size")
		if size then map.size = string.format("%.2f,%.2f,%.2f", size.X, size.Y, size.Z) end
	end
	for _, child in ipairs(D.kids(tool)) do
		local class = D.cls(child)
		local name = D.nm(child)
		if class == "SpecialMesh" then
			map["mesh:" .. name] = tostring(D.get(child, "MeshId")) .. "|" .. tostring(D.get(child, "TextureId"))
		elseif class == "Decal" or class == "Texture" then
			map["tex:" .. name] = tostring(D.get(child, "Texture"))
		elseif class == "ParticleEmitter" or class == "Trail" or class == "Beam" then
			map["fx:" .. name] = tostring(D.get(child, "Texture")) .. "|" .. tostring(D.get(child, "Enabled"))
		elseif class == "Sound" then
			map["sfx:" .. name] = tostring(D.get(child, "SoundId"))
		elseif class == "Attachment" then
			map["att:" .. name] = "1"
		end
	end
	return map
end

function D.skins.text(map)
	local keys = {}
	for key in pairs(map) do keys[#keys + 1] = key end
	table.sort(keys)
	local parts = {}
	for _, key in ipairs(keys) do parts[#parts + 1] = key .. "=" .. tostring(map[key]) end
	local text = table.concat(parts, " ")
	if #text > 300 then text = string.sub(text, 1, 300) .. "..." end
	return text
end

function D.skins.diff(old, new)
	local out = {}
	for key, value in pairs(new) do
		if old[key] ~= value then
			out[#out + 1] = string.format("%s: %s -> %s", key, tostring(old[key] or "nil"), tostring(value))
		end
	end
	for key, value in pairs(old) do
		if new[key] == nil then
			out[#out + 1] = string.format("%s: %s -> gone", key, tostring(value))
		end
	end
	table.sort(out)
	return out
end

function D.skins.check(tool, path)
	local stat = D.skins.tools[path]
	if stat == nil then return end
	if D.now() - (D.skins.lastAt[path] or -10) < 0.1 then return end
	D.skins.lastAt[path] = D.now()
	local map = D.skins.read(tool)
	local diff = D.skins.diff(stat.map, map)
	stat.map = map
	if #diff > 0 then
		stat.changes = stat.changes + 1
		D.skins.changes = D.skins.changes + 1
		D.state.skinChanges = D.skins.changes
		D.skins.push("CHANGE", path .. "  " .. table.concat(diff, " | "))
	end
end

function D.skins.watch(tool, path)
	local function bump() pcall(D.skins.check, tool, path) end
	local function watchPart(part)
		pcall(function() part:GetPropertyChangedSignal("MeshId"):Connect(bump) end)
		pcall(function() part:GetPropertyChangedSignal("TextureID"):Connect(bump) end)
		pcall(function() part:GetPropertyChangedSignal("TextureId"):Connect(bump) end)
		pcall(function() part:GetPropertyChangedSignal("Texture"):Connect(bump) end)
		pcall(function() part:GetPropertyChangedSignal("Color"):Connect(bump) end)
		pcall(function() part:GetPropertyChangedSignal("Material"):Connect(bump) end)
	end
	pcall(function() tool:GetPropertyChangedSignal("TextureId"):Connect(bump) end)
	local handle = D.get(tool, "Handle")
	if handle then watchPart(handle) end
	pcall(function()
		tool.DescendantAdded:Connect(function(child)
			local class = D.cls(child)
			if class == "SpecialMesh" or class == "Decal" or class == "Texture"
				or class == "ParticleEmitter" or class == "Trail" or class == "Beam" then
				watchPart(child)
			end
			bump()
		end)
	end)
end

function D.skins.tool(tool, path)
	if tool == nil or D.skins.watched[tool] then return end
	if D.cls(tool) ~= "Tool" then return end
	D.skins.watched[tool] = true
	path = path or D.full(tool)
	local map = D.skins.read(tool)
	local stat = D.skins.tools[path]
	if stat == nil then
		stat = { path = path, name = D.nm(tool), inst = tool, map = map,
			snapshot = D.skins.text(map), attrs = D.attrText(tool), changes = 0 }
		D.skins.tools[path] = stat
		D.skins.order[#D.skins.order + 1] = stat
		D.skins.push("TOOL", string.format("%s  %s%s", path, stat.snapshot,
			stat.attrs and ("  [" .. stat.attrs .. "]") or ""))
	else
		stat.inst = tool
	end
	D.skins.assets(tool, 300)
	D.skins.watch(tool, path)
end

function D.skins.readLook(character)
	local map = {}
	for _, child in ipairs(D.kids(character)) do
		local class = D.cls(child)
		if class == "Shirt" or class == "Pants" then
			map[class] = tostring(D.get(child, "Template"))
		elseif class == "ShirtGraphic" then
			map.graphic = tostring(D.get(child, "Graphic"))
		elseif class == "BodyColors" then
			map.head = D.fmt(D.get(child, "HeadColor"))
			map.torso = D.fmt(D.get(child, "TorsoColor"))
			map.arms = D.fmt(D.get(child, "LeftArmColor"))
			map.legs = D.fmt(D.get(child, "LeftLegColor"))
		elseif class == "Accessory" or class == "Hat" then
			map["acc:" .. D.nm(child)] = "1"
		end
	end
	return map
end

function D.skins.remote(name, dir, sample)
	local id = dir .. " " .. tostring(name)
	local stat = D.skins.remotes[id]
	if stat == nil then
		stat = { id = id, name = tostring(name), dir = dir, count = 0, samples = {} }
		D.skins.remotes[id] = stat
	end
	stat.count = stat.count + 1
	if #stat.samples < 3 then
		stat.samples[#stat.samples + 1] = sample
		D.skins.push(dir, string.format("%s %s", name, sample))
	end
end

function D.skins.incoming(remote, args, count)
	local name = D.nm(remote)
	if not D.combat.worth(D.combat.flat(name), D.skins.WORDS) and not D.skins.isNamed(name) then return end
	D.skins.remote(name, "IN", string.format("%s(%s)", name, D.argsText(args, count)))
end

function D.skins.call(remote, method, args, count)
	local name = D.nm(remote)
	if not D.combat.worth(D.combat.flat(name), D.skins.WORDS) and not D.skins.isNamed(name) then return end
	D.skins.remote(name, "OUT", string.format("%s:%s(%s)", name, method, D.argsText(args, count)))
end

function D.skins.connect()
	local players = D.svc("Players")
	local player = players and D.get(players, "LocalPlayer")
	if player == nil then return end
	local function watchTool(tool)
		if D.cls(tool) ~= "Tool" then return end
		pcall(D.skins.tool, tool, D.full(tool))
	end
	local function watchContainer(container)
		if container == nil then return end
		pcall(function()
			for _, child in ipairs(container:GetChildren()) do watchTool(child) end
			container.ChildAdded:Connect(function(child)
				pcall(watchTool, child)
			end)
		end)
	end
	pcall(function()
		local backpack = player:FindFirstChildOfClass("Backpack") or player:FindFirstChild("Backpack")
		watchContainer(backpack)
		local character = D.get(player, "Character")
		if character then watchContainer(character) end
		player.CharacterAdded:Connect(function(newCharacter)
			watchContainer(newCharacter)
		end)
		player.ChildAdded:Connect(function(child)
			if D.cls(child) == "Backpack" then watchContainer(child) end
		end)
	end)
	local gui = D.get(player, "PlayerGui")
	if gui then
		D.skins.assets(gui, 900)
		pcall(function()
			gui.DescendantAdded:Connect(function(inst)
				pcall(D.skins.asset, inst, D.full(inst))
			end)
		end)
	end
	pcall(D.skins.scanCatalog)
	D.log.add("skins: watching tool meshes, textures, effects, GUI assets, the skin catalog and the character look")
end

function D.skins.sample()
	if D.now() - D.skins.sampleAt < 0.5 then return end
	D.skins.sampleAt = D.now()
	pcall(D.skins.scanCatalog)
	local _, character = D.clicks.character()
	if character then
		local look = D.skins.readLook(character)
		if D.skins.look == nil then
			D.skins.look = look
		else
			local diff = D.skins.diff(D.skins.look, look)
			if #diff > 0 then
				D.skins.look = look
				D.skins.changes = D.skins.changes + 1
				D.state.skinChanges = D.skins.changes
				D.skins.push("CHAR", table.concat(diff, " | "))
			end
		end
		local tool = D.combat.toolOf(character)
		if tool then pcall(D.skins.tool, tool, D.full(tool)) end
	end
	for _, stat in ipairs(D.skins.order) do
		if stat.inst then pcall(D.skins.check, stat.inst, stat.path) end
	end
end

function D.skins.report()
	local add = D.report.add
	local remoteCount = 0
	for _ in pairs(D.skins.remotes) do remoteCount = remoteCount + 1 end
	add(string.format("tools=%d assets=%d changes=%d skinRemotes=%d",
		#D.skins.order, D.skins.assetCount, D.skins.changes, remoteCount))

	if #D.skins.order == 0 then
		add("no tool seen: equip the weapon during the window")
	else
		add("-- tools (cosmetic fields; every one of these is a skin write)")
		for _, stat in ipairs(D.skins.order) do
			add(stat.path)
			add("  " .. stat.snapshot)
			if stat.attrs then add("  attrs: " .. stat.attrs) end
		end
	end

	if D.skins.look and next(D.skins.look) ~= nil then
		add("-- character look")
		add("  " .. D.skins.text(D.skins.look))
	end

	local remotes = {}
	for key in pairs(D.skins.remotes) do remotes[#remotes + 1] = key end
	table.sort(remotes)
	if #remotes > 0 then
		add("-- skin-named remotes")
		for _, key in ipairs(remotes) do
			local stat = D.skins.remotes[key]
			add(string.format("%s %-34s events=%d", stat.dir, stat.name, stat.count))
			for _, sample in ipairs(stat.samples) do add("  " .. sample) end
		end
	end

	if D.skins.catalogCount > 0 then
		add(string.format("-- skin catalog: %d skins under %s", D.skins.catalogCount, tostring(D.skins.catalogRoot)))
		local names = {}
		for path in pairs(D.skins.catalog) do names[#names + 1] = path end
		table.sort(names)
		for index = 1, math.min(#names, 100) do
			local skin = D.skins.catalog[names[index]]
			add(string.format("%-16s %-24s %s%s", skin.weapon, skin.name,
				#skin.parts > 0 and table.concat(skin.parts, "; ") or "no mesh parts",
				skin.tags and (" tags=[" .. skin.tags .. "]") or ""))
			if skin.attrs then add("  attrs: " .. skin.attrs) end
		end
	end

	local named = {}
	for _, remote in ipairs(D.data.remotes) do
		if D.skins.isNamed(D.nm(remote.inst)) then named[#named + 1] = remote end
	end
	if #named > 0 then
		add("-- equip / preview remotes (the skin path this game uses)")
		for _, remote in ipairs(named) do
			add(string.format("%-14s %-56s listeners=%s", remote.class, remote.path,
				tostring(remote.listeners or "?")))
		end
	end

	local ids = {}
	for id in pairs(D.skins.assetMap) do ids[#ids + 1] = id end
	table.sort(ids)
	if #ids > 0 then
		add(string.format("-- asset ids (%d, capped): id  where", #ids))
		for index = 1, math.min(#ids, 120) do
			add(string.format("%s  %s", ids[index], D.skins.assetMap[ids[index]]))
		end
	end

	if #D.skins.rows > 0 then
		add("-- cosmetic log (oldest first): TOOL, CHANGE, CHAR, IN, OUT")
		local start = math.max(1, #D.skins.rows - 150 + 1)
		for index = start, #D.skins.rows do add(D.skins.rows[index]) end
	else
		add("no cosmetic rows: nothing equipped or nothing changed")
	end
end

--===========================================================================
-- targets: every humanoid, and which call carried which one
--===========================================================================

-- Auto kill and kill-all both need the same two facts: the list of live
-- humanoids (players and NPCs, with path, health and distance) and the exact
-- remote+argument that carries a target. The client cannot invent a hit, so
-- this module records every outgoing call whose arguments contain a player
-- character, a humanoid or a player name, keeps a 2 second ring of calls and
-- credits it when any humanoid dies - that is how the actual damage remote and
-- any area effect show up without guessing.

D.targets = {
	rows = {},
	count = 0,
	list = {},
	types = {},
	byPath = {},
	byRemote = {},
	recent = {},
	killsBy = {},
	boxes = {},
	killOrder = {},
	calls = 0,
	kills = 0,
	npcCount = 0,
	playerCount = 0,
	sampleAt = -10,
}

function D.targets.push(kind, text)
	D.targets.count = D.targets.count + 1
	local line = string.format("%7.2f %-7s %s", D.now(), kind, text)
	D.targets.rows[#D.targets.rows + 1] = line
	if #D.targets.rows > 400 then table.remove(D.targets.rows, 1) end
	D.log.add("TGT " .. line)
	D.log.event("TGT " .. line)
	return line
end

function D.targets.typeStat(name)
	local stat = D.targets.types[name]
	if stat == nil then
		stat = { name = name, count = 0, kills = 0, lastHp = nil, dist = nil, tags = nil, attrs = nil }
		D.targets.types[name] = stat
	end
	return stat
end

function D.targets.entry(model, humanoid)
	local players = D.svc("Players")
	local player = nil
	pcall(function() player = players and players:GetPlayerFromCharacter(model) end)
	local root = nil
	pcall(function()
		root = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("Head")
	end)
	local position = root and D.get(root, "Position")
	local head = nil
	pcall(function() head = model:FindFirstChild("Head") end)
	local headPos = head and D.get(head, "Position")
	local team = D.get(model, "Team") or D.get(model, "TeamName")
	local hp = D.get(humanoid, "Health")
	local maxHp = D.get(humanoid, "MaxHealth")
	local entry = {
		inst = model,
		path = D.full(model),
		name = D.nm(model),
		kind = player and "player" or "npc",
		hp = hp,
		maxHp = maxHp,
		rootPos = position,
		headPos = headPos,
		killable = type(hp) == "number" and hp > 0 and hp < 1e9,
		dist = D.combat.distance(model),
		pos = position and string.format("%.1f,%.1f,%.1f", position.X, position.Y, position.Z) or nil,
		team = team and tostring(team) or nil,
		tags = D.tagText(model),
		attrs = D.attrText(model),
		tool = nil,
	}
	local tool = nil
	pcall(function() tool = model:FindFirstChildOfClass("Tool") end)
	entry.tool = tool and D.nm(tool) or nil
	return entry
end

-- the angles an auto-kill script needs, taken from the live camera: yaw and
-- pitch in degrees, plus the straight-line distance. Nothing is written.
function D.targets.aim(entry, cameraCf)
	if entry == nil then return nil end
	local cf = cameraCf or D.get(D.get(workspace, "CurrentCamera"), "CFrame")
	if cf == nil then return nil end
	local position = entry.headPos or entry.rootPos
	if position == nil then return nil end
	local cameraPos = D.get(cf, "Position")
	if cameraPos == nil then return nil end
	local delta = position - cameraPos
	local flat = math.sqrt(delta.X * delta.X + delta.Z * delta.Z)
	if flat < 0.01 then flat = 0.01 end
	return {
		dist = math.sqrt(flat * flat + delta.Y * delta.Y),
		yaw = math.deg(D.atan2(-delta.X, -delta.Z)),
		pitch = math.deg(D.atan2(delta.Y, flat)),
	}
end

-- true when nothing blocks the camera -> head ray; nil when the executor has
-- no Raycast, so the report can say "unknown" instead of guessing
function D.targets.visible(entry)
	if entry == nil or entry.inst == nil then return nil end
	local camera = D.get(workspace, "CurrentCamera")
	local cf = camera and D.get(camera, "CFrame")
	local cameraPos = cf and D.get(cf, "Position")
	local targetPos = entry.headPos or entry.rootPos
	if cameraPos == nil or targetPos == nil then return nil end
	local params = nil
	pcall(function()
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local _, mine = D.clicks.character()
		params.FilterDescendantsInstances = mine and { mine } or {}
	end)
	if params == nil then return nil end
	local okCast, hit = pcall(function()
		return workspace:Raycast(cameraPos, targetPos - cameraPos, params)
	end)
	if not okCast then return nil end
	if hit == nil then return true end
	local node = D.get(hit, "Instance")
	for _ = 1, 6 do
		if node == nil then break end
		if node == entry.inst then return true end
		node = D.get(node, "Parent")
	end
	return false
end

-- what a swing could reach right now: humanoids within range and inside the
-- view cone. This is why a click that raycasts into the floor can still be an
-- attack - a sword hitbox does not need the crosshair to touch a body.
function D.targets.cone(maxDist, maxAngle)
	local camera = D.get(workspace, "CurrentCamera")
	local cf = camera and D.get(camera, "CFrame")
	if cf == nil then return nil end
	local position = D.get(cf, "Position")
	local look = D.get(cf, "LookVector")
	if position == nil or look == nil then return nil end
	local list = {}
	for _, entry in ipairs(D.targets.list) do
		local targetPos = entry.headPos or entry.rootPos
		if targetPos and entry.dist ~= nil then
			local delta = targetPos - position
			local dist = delta.Magnitude
			if dist > 0.05 and dist <= (maxDist or 20) then
				local dot = (delta.X * look.X + delta.Y * look.Y + delta.Z * look.Z) / dist
				local angle = math.deg(D.acos(dot))
				if angle <= (maxAngle or 60) then
					list[#list + 1] = {
						name = entry.name, kind = entry.kind,
						dist = dist, angle = angle,
					}
				end
			end
		end
	end
	if #list == 0 then return nil end
	table.sort(list, function(a, b)
		if a.angle ~= b.angle then return a.angle < b.angle end
		return a.dist < b.dist
	end)
	local parts = {}
	for index = 1, math.min(#list, 3) do
		local item = list[index]
		parts[#parts + 1] = string.format("%s:%s@%.1f(%.0fdeg)", item.kind, item.name, item.dist, item.angle)
	end
	return table.concat(parts, " "), list
end

function D.targets.scan()
	local models = {}
	local list = {}
	local npcCount, playerCount = 0, 0
	local budget = 5000
	local function visit(inst, depth)
		if depth > 4 or budget <= 0 then return end
		for _, child in ipairs(D.kids(inst)) do
			if budget <= 0 then return end
			budget = budget - 1
			local class = D.cls(child)
			if class == "Model" or class == "Folder" or class == "Actor" or class == "Configuration" then
				local humanoid = D.combat.humanoid(child)
				if humanoid then
					local entry = D.targets.entry(child, humanoid)
					models[entry.path] = entry
					list[#list + 1] = entry
					if entry.kind == "npc" then
						npcCount = npcCount + 1
						pcall(D.combat.watch, child)
						local stat = D.targets.typeStat(entry.name)
						stat.count = stat.count + 1
						stat.lastHp = entry.hp
						stat.lastMax = entry.maxHp
						stat.tags = stat.tags or entry.tags
						stat.attrs = stat.attrs or entry.attrs
						if entry.dist and (stat.dist == nil or entry.dist < stat.dist) then stat.dist = entry.dist end
					else
						playerCount = playerCount + 1
					end
				else
					visit(child, depth + 1)
				end
			end
		end
	end
	visit(workspace, 1)
	table.sort(list, function(a, b)
		if a.dist == nil then return false end
		if b.dist == nil then return true end
		return a.dist < b.dist
	end)
	local camera = D.get(workspace, "CurrentCamera")
	local cameraCf = camera and D.get(camera, "CFrame")
	local killOrder = {}
	for _, entry in ipairs(list) do
		entry.aim = D.targets.aim(entry, cameraCf)
		if entry.killable and entry.dist ~= nil then killOrder[#killOrder + 1] = entry end
	end
	table.sort(killOrder, function(a, b)
		if a.dist ~= b.dist then return a.dist < b.dist end
		return a.name < b.name
	end)
	if D.LOS and cameraCf then
		for index = 1, math.min(#killOrder, 15) do
			killOrder[index].los = D.targets.visible(killOrder[index])
		end
	end
	D.targets.killOrder = killOrder
	D.state.aimTargets = #killOrder
	D.targets.byPath = models
	D.targets.list = list
	D.targets.npcCount = npcCount
	D.targets.playerCount = playerCount
	D.state.npcs = npcCount
end

function D.targets.sample()
	if D.now() - D.targets.sampleAt < 1.5 then return end
	D.targets.sampleAt = D.now()
	D.targets.scan()
end

-- what did an argument point at? a character, a humanoid, a part inside one,
-- or a name that matches a player / a known NPC type
function D.targets.resolve(value)
	if value == nil then return nil end
	local ok, typeName = pcall(function() return typeof(value) end)
	if not ok then return nil end
	local players = D.svc("Players")
	if typeName == "Instance" then
		local player = nil
		pcall(function() player = players and players:GetPlayerFromCharacter(value) end)
		if player then return "player:" .. D.nm(player) end
		local humanoid = nil
		local node = value
		for _ = 1, 4 do
			if node == nil then break end
			if D.cls(node) == "Humanoid" then humanoid = node break end
			pcall(function()
				local found = node:FindFirstChildOfClass("Humanoid")
				if found then humanoid = found end
			end)
			if humanoid then break end
			pcall(function() node = node.Parent end)
		end
		if humanoid then
			local model = D.get(humanoid, "Parent")
			if model then
				pcall(function() player = players and players:GetPlayerFromCharacter(model) end)
				if player then return "player:" .. D.nm(player) end
				return string.format("npc:%s@%s", D.nm(model), D.fmt(D.get(humanoid, "Health")))
			end
		end
		return nil
	elseif typeName == "string" then
		if players then
			for _, player in ipairs(players:GetPlayers()) do
				if D.nm(player) == value then return "player:" .. value end
			end
		end
		if D.targets.types[value] then return "npc:" .. value end
	end
	return nil
end

function D.targets.noteCall(key)
	D.targets.recent[#D.targets.recent + 1] = { t = D.now(), key = key, near = 0 }
	while #D.targets.recent > 12 do table.remove(D.targets.recent, 1) end
end

function D.targets.call(remote, method, args, count)
	local name = D.nm(remote)
	local key = name .. ":" .. method
	local stat = D.targets.byRemote[key]
	if stat == nil then
		stat = { key = key, name = name, method = method, count = 0, near = 0, target = nil, samples = {} }
		D.targets.byRemote[key] = stat
	end
	stat.count = stat.count + 1
	D.targets.noteCall(key)
	for index = 1, math.min(count, 8) do
		local found = D.targets.resolve(args[index])
		if found then
			D.targets.calls = D.targets.calls + 1
			D.state.targetCalls = D.targets.calls
			stat.target = found
			if #stat.samples < 3 then
				stat.samples[#stat.samples + 1] = string.format("arg%d=%s", index, found)
			end
			if D.targets.calls <= 40 or D.targets.calls % 10 == 0 then
				D.targets.push("TARGET", string.format("%s arg%d=%s", key, index, found))
			end
			return
		end
	end
end

function D.targets.noteKill(name)
	local key = tostring(name)
	D.targets.killsBy[key] = (D.targets.killsBy[key] or 0) + 1
	D.targets.kills = D.targets.kills + 1
	local stat = D.targets.types[key]
	if stat then stat.kills = stat.kills + 1 end
	local best = nil
	for _, entry in ipairs(D.targets.recent) do
		if D.now() - entry.t <= 2 then
			entry.near = entry.near + 1
			local persistent = D.targets.byRemote[entry.key]
			if persistent then persistent.near = persistent.near + 1 end
			if best == nil or entry.near > best.near then best = entry end
		end
	end
	if best then
		D.targets.push("KILL", string.format("who=%s after=%s", key, best.key))
	end
end

-- which parts of a weapon can hit: name, class and size are what an
-- auto-kill script needs to reason about range without firing anything
function D.targets.hitbox(tool)
	if tool == nil then return end
	local name = D.nm(tool)
	if D.targets.boxes[name] then return end
	local parts = {}
	local function basePart(part)
		local ok, value = pcall(function() return part:IsA("BasePart") end)
		return ok and value
	end
	local function add(part)
		local flat = D.combat.flat(D.nm(part))
		if string.find(flat, "hitbox", 1, true) or string.find(flat, "hbox", 1, true)
			or string.find(flat, "damage", 1, true) or string.find(flat, "slash", 1, true)
			or string.find(flat, "blade", 1, true) or string.find(flat, "sword", 1, true)
			or string.find(flat, "weapon", 1, true) or string.find(flat, "handle", 1, true) then
			local size = D.get(part, "Size")
			if size then
				parts[#parts + 1] = string.format("%s(%s) %s", D.nm(part), D.cls(part),
					string.format("%.1fx%.1fx%.1f", size.X, size.Y, size.Z))
			end
		end
	end
	local function walk(node, depth)
		if depth > 3 or #parts >= 8 then return end
		for _, child in ipairs(D.kids(node)) do
			if basePart(child) then
				add(child)
			else
				local class = D.cls(child)
				if class == "Model" or class == "Folder" or class == "Configuration" then
					walk(child, depth + 1)
				end
			end
		end
	end
	walk(tool, 0)
	if #parts > 0 then
		D.targets.boxes[name] = { name = name, parts = parts, attrs = D.attrText(tool), class = D.cls(tool) }
	end
end

function D.targets.report()
	local add = D.report.add
	local typeCount = 0
	for _ in pairs(D.targets.types) do typeCount = typeCount + 1 end
	add(string.format("npcs=%d players=%d types=%d targetedCalls=%d kills=%d killable=%d",
		D.targets.npcCount, D.targets.playerCount, typeCount,
		D.targets.calls, D.targets.kills, #(D.targets.killOrder or {})))
	if D.targets.calls == 0 and D.calls.count == 0 then
		add("no outgoing call reached the hook, so no TARGET rows: the humanoid list, paths and health below are still live and are what an auto-kill loop iterates")
	elseif D.targets.calls == 0 then
		add("outgoing calls were captured, but none carried a player, humanoid or part in its arguments (see OUTGOING CALLS)")
	end

	if typeCount > 0 then
		local names = {}
		for name in pairs(D.targets.types) do names[#names + 1] = name end
		table.sort(names)
		add("-- npc types (count, last health, nearest, kills, tags)")
		for _, name in ipairs(names) do
			local stat = D.targets.types[name]
			add(string.format("%-26s count=%-3d hp=%s/%s nearest=%s kills=%d%s",
				name, stat.count, D.fmt(stat.lastHp), D.fmt(stat.lastMax),
				stat.dist and string.format("%.1f", stat.dist) or "?", stat.kills or 0,
				stat.tags and (" tags=[" .. stat.tags .. "]") or ""))
		end
	end

	if #D.targets.list > 0 then
		add("-- live humanoids nearest first (path, hp, distance)")
		local shown = 0
		for _, entry in ipairs(D.targets.list) do
			if shown >= 40 then break end
			shown = shown + 1
			add(string.format("%-8s %-20s hp=%s/%s dist=%s pos=%s%s%s",
				entry.kind, entry.name, D.fmt(entry.hp), D.fmt(entry.maxHp),
				entry.dist and string.format("%.1f", entry.dist) or "?",
				tostring(entry.pos or "?"),
				entry.tool and (" tool=" .. entry.tool) or "",
				entry.tags and (" tags=[" .. entry.tags .. "]") or ""))
			add("         " .. entry.path)
		end
	end

	if #(D.targets.killOrder or {}) > 0 then
		add("-- kill order (nearest killable first; aim is from the live camera, hp >= 1e9 skipped)")
		for index = 1, math.min(#D.targets.killOrder, 20) do
			local entry = D.targets.killOrder[index]
			local aim = entry.aim
			add(string.format("%2d %-7s %-18s hp=%s/%s dist=%s los=%s aim=%s%s",
				index, entry.kind, entry.name, D.fmt(entry.hp), D.fmt(entry.maxHp),
				entry.dist and string.format("%.1f", entry.dist) or "?",
				entry.los == nil and "?" or (entry.los and "yes" or "no"),
				aim and string.format("yaw=%.1f pitch=%.1f", aim.yaw, aim.pitch) or "?",
				entry.tool and (" tool=" .. entry.tool) or ""))
			add("   " .. entry.path)
		end
	end

	local keys = {}
	for key in pairs(D.targets.byRemote) do keys[#keys + 1] = key end
	if #keys > 0 then
		table.sort(keys, function(a, b)
			if D.targets.byRemote[a].near ~= D.targets.byRemote[b].near then
				return D.targets.byRemote[a].near > D.targets.byRemote[b].near
			end
			return D.targets.byRemote[a].count > D.targets.byRemote[b].count
		end)
		add("-- calls and the kills that followed them (the damage path)")
		for _, key in ipairs(keys) do
			local stat = D.targets.byRemote[key]
			local target = stat.target or "none"
			add(string.format("%-44s calls=%-3d killsAfter=%-3d target=%s",
				key, stat.count, stat.near, target))
			for _, sample in ipairs(stat.samples) do add("  " .. sample) end
		end
	end

	local boxNames = {}
	for name in pairs(D.targets.boxes) do boxNames[#boxNames + 1] = name end
	if #boxNames > 0 then
		table.sort(boxNames)
		add("-- weapon parts (name, class, size; includes handle/blade/hitbox names)")
		for _, name in ipairs(boxNames) do
			local box = D.targets.boxes[name]
			add(string.format("%s (%s) %s%s", box.name, box.class,
				table.concat(box.parts, ", "),
				box.attrs and ("  [" .. box.attrs .. "]") or ""))
		end
	end

	local killedNames = {}
	for name in pairs(D.targets.killsBy) do killedNames[#killedNames + 1] = name end
	if #killedNames > 0 then
		table.sort(killedNames, function(a, b) return D.targets.killsBy[a] > D.targets.killsBy[b] end)
		add("-- kills by target (client-side view)")
		for _, name in ipairs(killedNames) do
			add(string.format("%-26s kills=%d", name, D.targets.killsBy[name]))
		end
	end

	if #D.targets.rows > 0 then
		add("-- target log (oldest first): TARGET, KILL")
		local start = math.max(1, #D.targets.rows - 120 + 1)
		for index = start, #D.targets.rows do add(D.targets.rows[index]) end
	end
end

--===========================================================================
-- code mining: the decompiled client is evidence too
--===========================================================================

-- The one gap on this executor is outgoing capture: no hookfunction, so the
-- arguments of a FireServer never reach the dump. The client source does hold
-- them. Every script the deep pass decompiles is scanned here, line by line,
-- for:
--   * FireServer / InvokeServer / Fire call sites (with the receiver's
--     definition when it is a local variable assigned in the same file),
--   * every remote name referenced by a script,
--   * numeric assignments whose key looks like a combat knob (Damage, Range,
--     Cooldown, Hitbox, ...),
--   * the hit path (GetPartBoundsInBox, Raycast, TakeDamage, OnHit, ...),
--   * string constants that look like remote names, states or handshakes.
-- It never executes any of that source.

D.code = {
	scripts = {},
	mined = 0,
	lines = 0,
	fireSites = {},
	fireSeen = {},
	refs = {},
	refSeen = {},
	configs = {},
	configSeen = {},
	hits = {},
	hitSeen = {},
	strings = {},
	stringCount = {},
	requires = {},
	requireSeen = {},
	remoteNames = {},
	valueNames = {},
	truncated = 0,
	cut = false,
	done = false,
	lastAt = -10,
}

D.code.KEY_WORDS = {
	"damage", "dmg", "range", "cooldown", "speed", "duration", "knockback",
	"stun", "hitbox", "hbox", "size", "combo", "health", "hp", "attack",
	"slash", "parry", "block", "windup", "recovery", "lunge", "reach",
	"delay", "rate", "cost", "price", "reward", "multiplier", "multiply",
}

D.code.HIT_WORDS = {
	"GetPartBoundsInBox", "GetPartsInPart", "GetPartBoundsInRadius",
	"workspace:Raycast", "Raycast(", "TakeDamage(", "OnHit:Fire",
	"Touched:Connect",
}

D.code.TARGET_WORDS = {
	"humanoid", "character", "char", "target", "victim", "npc", "player",
	"rootpart", "head", "torso", "entity", "enemy", "monster", "mob",
}

D.code.STRING_WORDS = {
	"skin", "weapon", "sword", "blade", "katana", "samurai", "slash", "swing",
	"combo", "parry", "block", "guard", "hitbox", "hbox", "damage", "dmg",
	"kill", "blood", "vfx", "effect", "trail", "mesh", "texture", "remote",
	"event", "attack", "finisher", "execut", "stun", "knock",
}

D.code.GENERIC_NAMES = {
	Event = true, Events = true, Remote = true, Remotes = true, Function = true,
	Signal = true, Changed = true, Activated = true, OnClientEvent = true,
	OnClientInvoke = true, Fire = true, Invoke = true, BindableEvent = true,
	BindableFunction = true, RemoteEvent = true, RemoteFunction = true,
}

function D.code.trim(text)
	local value = string.gsub(tostring(text), "^%s+", "")
	value = string.gsub(value, "%s+$", "")
	return value
end

function D.code.short(path)
	local text = tostring(path or "?")
	text = string.gsub(text, "^Game%.", "")
	if #text > 110 then text = string.sub(text, 1, 107) .. "..." end
	return text
end

function D.code.escape(text)
	return string.gsub(tostring(text), "([%%%.%[%]%-%(%)%+%*%?%^%$])", "%%%1")
end

function D.code.quoted(line)
	local out = {}
	for value in string.gmatch(line, '"([^"\n]-)"') do out[#out + 1] = value end
	for value in string.gmatch(line, "'([^'\n]-)'") do out[#out + 1] = value end
	return out
end

-- walk one call's arguments with balanced parentheses and quotes so a nested
-- require such as WaitForChild("Utils") keeps its closing bracket
function D.code.args(text, from)
	local depth, quote, index = 1, nil, from
	while index <= #text do
		local char = string.sub(text, index, index)
		if quote then
			if char == "\\" then
				index = index + 1
			elseif char == quote then
				quote = nil
			end
		elseif char == '"' or char == "'" then
			quote = char
		elseif char == "(" then
			depth = depth + 1
		elseif char == ")" then
			depth = depth - 1
			if depth == 0 then return D.code.trim(string.sub(text, from, index - 1)) end
		end
		index = index + 1
	end
	return D.code.trim(string.sub(text, from))
end

function D.code.requireArgs(text)
	local _, to = string.find(text, "require%s*%(")
	if not to then return nil end
	return D.code.args(text, to + 1)
end

-- count top-level arguments (commas inside strings/tables/parentheses do not
-- count), used to prove that an equip call actually carries weapon + skin
function D.code.argCount(text)
	local value = D.code.trim(tostring(text or ""))
	if value == "" then return 0 end
	local count, depth, quote, index = 1, 0, nil, 1
	while index <= #value do
		local char = string.sub(value, index, index)
		if quote then
			if char == "\\" then
				index = index + 1
			elseif char == quote then
				quote = nil
			end
		elseif char == '"' or char == "'" then
			quote = char
		elseif char == "(" or char == "{" or char == "[" then
			depth = depth + 1
		elseif char == ")" or char == "}" or char == "]" then
			depth = depth - 1
		elseif char == "," and depth == 0 then
			count = count + 1
		end
		index = index + 1
	end
	return count
end

-- only the arguments of the call, not the receiver's strings
function D.code.callArgs(text)
	for _, marker in ipairs({ ":FireServer", ":InvokeServer", ":Fire" }) do
		local _, to = string.find(text, marker, 1, true)
		if to then
			local open = string.find(text, "(", to + 1, true)
			if open then return D.code.args(text, open + 1) end
		end
	end
	return nil
end

function D.code.wordIn(text, word)
	return string.find(text, "%f[%w_]" .. word .. "%f[^%w_]") ~= nil
end

function D.code.hasTargetArg(text)
	local flat = D.combat.flat(text)
	for _, word in ipairs(D.code.TARGET_WORDS) do
		if D.code.wordIn(flat, word) then return true end
	end
	return false
end

-- handshake = a server call whose only arguments are strings; target = an
-- argument names a humanoid/character/part; local = BindableEvent:Fire
function D.code.siteKind(text, method, args, def)
	local flat = D.combat.flat(text .. " " .. (def or ""))
	if method == "Fire" then return "local" end
	if string.find(flat, "equip", 1, true)
		or string.find(flat, "getweaponskinpreview", 1, true)
		or string.find(flat, "forceselectshopitem", 1, true)
		or string.find(flat, "buyskin", 1, true) then
		return "equip"
	end
	args = args or D.code.callArgs(text) or ""
	if D.code.hasTargetArg(args) then return "target" end
	for _, value in ipairs(D.code.quoted(args)) do
		if #value >= 8 and (string.find(value, "$", 1, true) or string.find(value, "%", 1, true)) then
			return "handshake"
		end
	end
	return "other"
end

function D.code.argText(site)
	local out = {}
	for _, value in ipairs(site.strings or {}) do
		local text = tostring(value)
		if #text > 70 then text = string.sub(text, 1, 67) .. "..." end
		out[#out + 1] = '"' .. text .. '"'
	end
	return table.concat(out, ", ")
end

function D.code.keyName(key)
	local flat = string.lower(tostring(key))
	local last = string.match(flat, "([%w_]+)$")
	return last or flat
end

function D.code.wantedKey(key)
	local name = D.code.keyName(key)
	if #name < 2 then return false end
	for _, word in ipairs(D.code.KEY_WORDS) do
		if name == word then return true end
		if #name > #word then
			if string.sub(name, 1, #word) == word then return true end
			if string.sub(name, -#word) == word then return true end
		end
	end
	return false
end

function D.code.wantedString(text)
	if type(text) ~= "string" then return false end
	if #text < 3 or #text > 48 then return false end
	if string.find(text, "%s%s") then return false end
	if D.code.remoteNames[text] then return true end
	if #text >= 6 and string.find(text, "[%$%%]") then return true end
	if #text >= 16 and not string.match(text, "%s") then
		local _, upper = string.gsub(text, "%u", "")
		if upper >= 4 then return true end
	end
	if D.combat.worth(string.lower(text), D.code.STRING_WORDS) then return true end
	return false
end

function D.code.receiver(text)
	local pos = string.find(text, ":FireServer", 1, true)
	local method = "FireServer"
	if not pos then
		pos = string.find(text, ":InvokeServer", 1, true)
		method = "InvokeServer"
	end
	if not pos then
		pos = string.find(text, ":Fire(", 1, true)
		method = "Fire"
	end
	if not pos then return nil, nil end
	local before = string.sub(text, 1, pos - 1)
	local receiver = string.match(before, "([%a_][%w_%.]*)%s*$")
	local expr = nil
	if receiver == nil then
		-- a nested call such as
		-- game:GetService("ReplicatedStorage"):WaitForChild(...):FireServer(...)
		-- has no simple token; keep the expression so the report still names it
		expr = D.code.trim(string.sub(before, math.max(1, #before - 150)))
		if #expr > 150 then expr = string.sub(expr, #expr - 149) end
	end
	return receiver, method, expr
end

function D.code.definition(source, token)
	if token == nil or token == "" then return nil end
	local escaped = D.code.escape(token)
	local init = 1
	for _ = 1, 3 do
		local from, to = string.find(source, escaped .. "%s*=%s*", init)
		if from == nil then return nil end
		local lineStart = from
		while lineStart > 1 do
			local char = string.sub(source, lineStart - 1, lineStart - 1)
			if char == "\n" then break end
			lineStart = lineStart - 1
		end
		local lineEnd = string.find(source, "\n", to)
		local line = string.sub(source, lineStart, (lineEnd or (to + 120)) - 1)
		line = D.code.trim(line)
		if #line > 0 then
			if #line > 150 then line = string.sub(line, 1, 147) .. "..." end
			return line
		end
		init = to + 1
	end
	return nil
end

function D.code.remember(entry, text)
	if D.MINE == false or D.code.done then return end
	if entry == nil or type(text) ~= "string" or #text == 0 then return end
	if #D.code.scripts >= D.MAX_MINE then return end
	for _, existing in ipairs(D.code.scripts) do
		if existing.path == entry.path then return end
	end
	if #text > 200000 then
		text = string.sub(text, 1, 200000)
		D.code.truncated = D.code.truncated + 1
	end
	D.code.scripts[#D.code.scripts + 1] = {
		path = entry.path,
		name = entry.name or D.nm(entry.inst) or "?",
		source = text,
		file = entry.saved,
	}
end

function D.code.buildRemoteIndex()
	D.code.remoteNames = {}
	for _, remote in ipairs(D.data.remotes) do
		local name = D.nm(remote.inst)
		if #name >= 3 and not D.code.GENERIC_NAMES[name] and D.code.remoteNames[name] == nil then
			D.code.remoteNames[name] = remote.path
		end
	end
end

-- Value objects name the real remote indirectly in this game:
-- ReplicatedStorage.AirDensityMapIdentifier.Value is the joke remote name.
-- Index every Value object by its last path segment so a fire site can link to
-- the actual remote instance instead of stopping at the identifier.
function D.code.buildValueIndex()
	D.code.valueNames = {}
	for _, entry in ipairs(D.data.values) do
		local name = string.match(entry.path, "([^%.%[%]]+)$")
		if name and #name >= 3 and D.code.valueNames[name] == nil then
			D.code.valueNames[name] = entry
		end
	end
end

function D.code.siteMatching(word, kind)
	local flat = D.combat.flat(word)
	if flat == "" then return nil end
	for _, site in ipairs(D.code.fireSites) do
		local hay = (site.text or "") .. " " .. (site.def or "") .. " "
			.. (site.receiver or "") .. " " .. (site.expr or "")
		if (kind == nil or site.kind == kind)
			and string.find(D.combat.flat(hay), flat, 1, true) then return site end
	end
	return nil
end

D.code.DAMAGE_WORDS = {
	"damage", "dmg", "attack", "hit", "hitbox", "hbox", "swing", "weapon",
	"combat", "slash", "strike", "kill", "hurt", "target", "parry", "block",
}

-- a call site is combat-relevant only when its file or line says so; this keeps
-- a Teleport/party call from being promoted to the AUTO KILL damage call
function D.code.damageLike(site)
	local flat = D.combat.flat((site.file or site.script or "") .. " " .. (site.text or ""))
	return D.combat.worth(flat, D.code.DAMAGE_WORDS)
end

function D.code.hitConfirmed()
	for _, row in ipairs(D.code.hits) do
		if string.find(row.text, "GetPartBoundsInBox", 1, true)
			or string.find(row.text, "GetPartsInPart", 1, true)
			or string.find(row.text, "GetPartBoundsInRadius", 1, true)
			or string.find(row.text, "TakeDamage(", 1, true)
			or string.find(row.text, "OnHit:Fire", 1, true) then
			return true
		end
		if string.find(row.text, "Touched:Connect", 1, true)
			or string.find(row.text, "Raycast(", 1, true) then
			local flat = D.combat.flat((row.file or row.script or "") .. " " .. row.text)
			if D.combat.worth(flat, D.code.DAMAGE_WORDS) then return true end
		end
	end
	return false
end

function D.code.links(text)
	local out, seen = {}, {}
	for _, name in ipairs(D.code.quoted(text)) do
		local value = D.code.valueNames[name]
		if value and not seen[name] then
			seen[name] = true
			out[#out + 1] = string.format("%s = %s", value.path, D.fmt(value.value))
			if type(value.value) == "string" then
				local resolved = D.code.remoteNames[value.value]
				if resolved and not seen[resolved] then
					seen[resolved] = true
					out[#out + 1] = "remote " .. resolved
				end
			end
		else
			local remote = D.code.remoteNames[name]
			if remote and not seen[remote] then
				seen[remote] = true
				out[#out + 1] = "remote " .. remote
			end
		end
		if #out >= 4 then break end
	end
	return out
end

function D.code.mine()
	if D.code.done then return end
	if D.MINE == false then
		D.deep.note("code mining", "off (setting)")
		return
	end
	if #D.code.scripts == 0 then
		D.deep.note("code mining", "no source (decompile unavailable or nothing saved)")
		return
	end
	D.code.buildRemoteIndex()
	D.code.buildValueIndex()
	local totalLines = 0
	local deadline = D.CLOCK() + (D.MINE_MS / 1000)
	for _, script in ipairs(D.code.scripts) do
		if script.source == nil then break end
		local lineNo = 0
		for line in string.gmatch(script.source, "[^\n]*") do
			lineNo = lineNo + 1
			if lineNo % 400 == 0 and D.CLOCK() > deadline then
				D.code.cut = true
				break
			end
			local text = D.code.trim(line)
			if #text == 0 then
				-- keep the line counter but do no work
			else
				local receiver, method, expr = D.code.receiver(text)
				if method ~= nil then
					local key = script.path .. "|" .. text
					if not D.code.fireSeen[key] and #D.code.fireSites < 120 then
						D.code.fireSeen[key] = true
						local def = receiver and D.code.definition(script.source, receiver) or nil
						local args = D.code.callArgs(text)
						local row = text
						if #row > 320 then row = string.sub(row, 1, 317) .. "..." end
						local site = {
							script = script.path,
							file = script.file,
							line = lineNo,
							text = row,
							receiver = receiver,
							expr = expr,
							def = def,
							method = method,
							kind = D.code.siteKind(text, method, args, def),
							links = D.code.links(text),
							args = args,
							strings = D.code.quoted(args or text),
						}
						site.damage = D.code.damageLike(site)
						D.code.fireSites[#D.code.fireSites + 1] = site
					end
				end

				-- remote references: tokenise the line and look each word up
				if #D.code.refs < 240 then
					for token in string.gmatch(text, "[%a_][%w_]*") do
						local target = D.code.remoteNames[token]
						if target then
							local key = target .. "|" .. script.path
							if not D.code.refSeen[key] then
								D.code.refSeen[key] = true
								D.code.refs[#D.code.refs + 1] = {
									name = token,
									path = target,
									script = script.path,
									file = script.file,
									line = lineNo,
								}
							end
						end
					end
				end

				local hit, hitScore = false, 1
				for _, word in ipairs(D.code.HIT_WORDS) do
					if string.find(text, word, 1, true) then hit = true break end
				end
				if hit then
					if string.find(text, "GetPartBoundsInBox", 1, true)
						or string.find(text, "GetPartsInPart", 1, true)
						or string.find(text, "TakeDamage(", 1, true) then
						hitScore = 3
					elseif string.find(text, "OnHit:Fire", 1, true)
						or string.find(text, "Touched:Connect", 1, true)
						or string.find(text, "Raycast(", 1, true) then
						hitScore = 2
					end
				end
				if hit and #D.code.hits < 90 then
					local key = script.path .. "|" .. text
					if not D.code.hitSeen[key] then
						D.code.hitSeen[key] = true
						local row = text
						if #row > 180 then row = string.sub(row, 1, 177) .. "..." end
						D.code.hits[#D.code.hits + 1] = {
							script = script.path,
							file = script.file,
							line = lineNo,
							text = row,
							score = hitScore,
						}
					end
				end

				if #D.code.requires < 90 then
					local req = D.code.requireArgs(text)
					if req then
						if #req > 0 and #req <= 120 and not D.code.requireSeen[req] then
							D.code.requireSeen[req] = true
							D.code.requires[#D.code.requires + 1] = {
								script = script.path,
								file = script.file,
								line = lineNo,
								text = req,
							}
						end
					end
				end

				local key, op, number = string.match(text, "([%a_][%w_%.%-]*)%s*([=<>~]?=)%s*([%-]?%d[%d%.eE%+%-]*)")
				if key and op == "=" and number and D.code.wantedKey(key) and #D.code.configs < 140 then
					local row = text
					if #row > 160 then row = string.sub(row, 1, 157) .. "..." end
					if not D.code.configSeen[row] then
						D.code.configSeen[row] = true
						D.code.configs[#D.code.configs + 1] = {
							script = script.path,
							file = script.file,
							line = lineNo,
							text = row,
						}
					end
				end

				if #D.code.stringCount < 140 then
					for _, value in ipairs(D.code.quoted(text)) do
						if D.code.wantedString(value) then
							local stat = D.code.strings[value]
							if stat == nil then
								D.code.strings[value] = {
									value = value,
									count = 1,
									script = script.path,
									file = script.file,
									line = lineNo,
								}
								D.code.stringCount[#D.code.stringCount + 1] = value
							else
								stat.count = stat.count + 1
							end
						end
					end
				end
			end
		end
		totalLines = totalLines + lineNo
		if D.code.cut then break end
	end
	-- the extracted rows are enough for the report; drop the source text so a
	-- long run does not keep tens of megabytes of decompiled code in memory
	for _, script in ipairs(D.code.scripts) do script.source = nil end
	D.code.done = true
	D.code.mined = #D.code.scripts
	D.code.lines = totalLines
	D.state.codeScripts = D.code.mined
	D.state.fireSites = #D.code.fireSites
	D.state.codeRefs = #D.code.refs
	if D.goals then D.goals.cache = nil end
	D.log.add(string.format("code mining: scripts=%d lines=%d fireSites=%d refs=%d configs=%d hits=%d strings=%d cut=%s",
		D.code.mined, D.code.lines, #D.code.fireSites, #D.code.refs,
		#D.code.configs, #D.code.hits, #D.code.stringCount, tostring(D.code.cut)))
	D.deep.note("code mining", string.format("scripts=%d fireSites=%d refs=%d configs=%d hits=%d cut=%s",
		D.code.mined, #D.code.fireSites, #D.code.refs, #D.code.configs, #D.code.hits, tostring(D.code.cut)))
end

function D.code.report()
	local add = D.report.add
	add(string.format("scriptsMined=%d lines=%d fireSites=%d remoteRefs=%d requires=%d configLines=%d hitLines=%d strings=%d truncated=%d cut=%s",
		D.code.mined, D.code.lines, #D.code.fireSites, #D.code.refs, #D.code.requires,
		#D.code.configs, #D.code.hits, #D.code.stringCount, D.code.truncated, tostring(D.code.cut)))
	if D.MINE == false then
		add("mining off (ZOSAMURAI_DUMP_MINE=false)")
		return
	end
	if D.DEEP == false or D.SAVE_SCRIPTS == false then
		add("mining reads the deep pass's saved scripts: set DEEP=true and SAVE_SCRIPTS=true")
		return
	end
	if D.code.mined == 0 then
		add("no source was mined: this executor has no decompile, or no script was saved")
		add("with outgoing capture dead and no source, the only way forward is an executor with hookfunction or decompile")
		return
	end

	if #D.code.fireSites > 0 then
		add("-- fire sites (client calls in the saved source; this is the payload hooks could not see)")
		add("-- Fire = local BindableEvent; FireServer/InvokeServer = the server calls")
		local rank = { target = 1, handshake = 2, other = 3, ["local"] = 4, equip = 5 }
		local sites = {}
		for index = 1, #D.code.fireSites do sites[index] = D.code.fireSites[index] end
		table.sort(sites, function(a, b)
			local ra = rank[a.kind] or 3
			local rb = rank[b.kind] or 3
			if ra ~= rb then return ra < rb end
			if a.script ~= b.script then return a.script < b.script end
			return a.line < b.line
		end)
		for index = 1, math.min(#sites, 90) do
			local site = sites[index]
			add(string.format("%s:%d  %s", D.code.short(site.file or site.script), site.line, site.text))
			if site.kind == "handshake" then
				add("    kind=handshake (string arguments only: no target, not a standalone kill call)")
			elseif site.kind == "target" then
				add("    kind=target (an argument names a humanoid/character/part)")
			elseif site.kind == "local" then
				add("    kind=local BindableEvent (client-side, not a server call)")
			elseif site.kind == "equip" then
				add("    kind=equip/shop call")
			end
			if (site.kind == "handshake" or site.kind == "target") and #(site.strings or {}) > 0 then
				add("    args=" .. D.code.argText(site))
			end
			if site.def then
				add("    def: " .. site.def)
			elseif site.expr then
				add("    remote: " .. site.expr)
			end
			for _, link in ipairs(site.links or {}) do add("    " .. link) end
		end
	else
		add("-- fire sites: none found in the saved source")
	end

	if #D.code.refs > 0 then
		add(string.format("-- remote references (%d script/remote pairs)", #D.code.refs))
		for index = 1, math.min(#D.code.refs, 90) do
			local ref = D.code.refs[index]
			add(string.format("%-28s <- %s:%d", ref.name, D.code.short(ref.file or ref.script), ref.line))
		end
	end

	if #D.code.requires > 0 then
		add("-- requires (modules the client pulls in; useful when building a script)")
		for index = 1, math.min(#D.code.requires, 60) do
			local row = D.code.requires[index]
			add(string.format("%-58s %s:%d", D.code.trim(row.text), D.code.short(row.file or row.script), row.line))
		end
	end

	if #D.code.configs > 0 then
		add("-- config numbers (damage / range / cooldown and friends, as written in the client)")
		for index = 1, math.min(#D.code.configs, 90) do
			local row = D.code.configs[index]
			add(string.format("%s:%d  %s", D.code.short(row.file or row.script), row.line, row.text))
		end
	end

	if #D.code.hits > 0 then
		add("-- hit path (client-side hit detection evidence)")
		local hits = {}
		for index = 1, #D.code.hits do hits[index] = D.code.hits[index] end
		table.sort(hits, function(a, b)
			if (a.score or 1) ~= (b.score or 1) then return (a.score or 1) > (b.score or 1) end
			if a.script ~= b.script then return a.script < b.script end
			return a.line < b.line
		end)
		for index = 1, math.min(#hits, 60) do
			local row = hits[index]
			add(string.format("%s:%d  %s", D.code.short(row.file or row.script), row.line, row.text))
		end
	end

	if #D.code.stringCount > 0 then
		table.sort(D.code.stringCount, function(a, b)
			local x, y = D.code.strings[a], D.code.strings[b]
			if (x and x.count or 0) ~= (y and y.count or 0) then
				return (x and x.count or 0) > (y and y.count or 0)
			end
			return a < b
		end)
		add("-- string constants (remote names, states, handshakes)")
		for index = 1, math.min(#D.code.stringCount, 70) do
			local value = D.code.stringCount[index]
			local stat = D.code.strings[value]
			if stat then
				add(string.format("%-46s x%-3d %s:%d", '"' .. stat.value .. '"', stat.count,
					D.code.short(stat.file or stat.script), stat.line))
			end
		end
	end
end

--===========================================================================
-- build plan: what each goal has, and the one thing it still needs
--===========================================================================

D.goals = { cache = nil, at = -10 }

function D.goals.remote(name)
	local flat = D.combat.flat(name)
	for _, remote in ipairs(D.data.remotes) do
		if D.combat.flat(D.nm(remote.inst)) == flat then return remote end
	end
	return nil
end

function D.goals.mark(checks)
	local ok = 0
	for _, check in ipairs(checks) do
		if check.ok then ok = ok + 1 end
	end
	local status = "PARTIAL"
	if ok == #checks then status = "READY" elseif ok == 0 then status = "BLOCKED" end
	return status, ok, #checks
end

-- one bad goal must not take the whole report down
function D.goals.safely(title, build)
	local ok, value = pcall(build)
	if ok and type(value) == "table" then return value end
	return { title = title, status = "BLOCKED", ok = 0, total = 0,
		lines = { "error: " .. tostring(value) } }
end

function D.goals.weapons()
	local map, names = {}, {}
	for _, skin in pairs(D.skins.catalog) do
		local weapon = tostring(skin.weapon or "?")
		if map[weapon] == nil then
			map[weapon] = { name = weapon, skins = 0 }
			names[#names + 1] = weapon
		end
		map[weapon].skins = map[weapon].skins + 1
	end
	table.sort(names)
	return map, names
end

-- the equipped tool first, then one inside the character, then the first
-- snapshot. IsEquipped is the same attribute the v4 dump found on the katana.
function D.goals.localTool()
	for _, stat in ipairs(D.skins.order) do
		if stat.attrs and string.find(stat.attrs, "IsEquipped=true", 1, true) then return stat end
	end
	local _, character = D.clicks.character()
	if character then
		local path = D.full(character)
		for _, stat in ipairs(D.skins.order) do
			if string.find(stat.path, path, 1, true) then return stat end
		end
	end
	return D.skins.order[1]
end

-- the best mined client -> server call for damage. OnHit:Fire is a local
-- bindable and not a damage call, so it is skipped.
function D.goals.damageSite()
	local best, bestScore = nil, -1
	for _, site in ipairs(D.code.fireSites) do
		if site.damage and site.kind ~= "local" and site.kind ~= "equip"
			and (site.method == "FireServer" or site.method == "InvokeServer") then
			local flat = D.combat.flat((site.file or site.script) .. " " .. site.text)
			local score = 1
			if site.kind == "target" then
				score = score + 6
			elseif site.kind == "handshake" then
				score = score + 2
			end
			if string.find(flat, "weaponhbox", 1, true) or string.find(flat, "hitbox", 1, true)
				or string.find(flat, "weapon", 1, true) then
				score = score + 4
			end
			if string.find(flat, "damage", 1, true) or string.find(flat, "attack", 1, true)
				or string.find(flat, "swing", 1, true) then
				score = score + 2
			end
			if string.find(flat, "airdensity", 1, true) then score = score + 2 end
			-- a handshake string such as "GNIUE$..." is how this game's combat
			-- remote is told apart from ordinary UI calls
			for _, value in ipairs(site.strings or {}) do
				if #value >= 8 and (string.find(value, "$", 1, true) or string.find(value, "%", 1, true)) then
					score = score + 2
					break
				end
			end
			if score > bestScore then best, bestScore = site, score end
		end
	end
	return best
end

function D.goals.killableCount()
	local count = 0
	for _, entry in ipairs(D.targets.killOrder or {}) do
		if entry.killable then count = count + 1 end
	end
	return count
end

-- a target-bearing call is only damage evidence when its name says so; near
-- deaths are ranking/display only, because another player can cause them
function D.goals.capturedDamage()
	local best = nil
	for _, stat in pairs(D.targets.byRemote) do
		if stat.target ~= nil and (stat.count or 0) > 0 then
			local named = D.combat.worth(D.combat.flat(stat.key), D.code.DAMAGE_WORDS)
			if named
				and (best == nil or (stat.near or 0) > (best.near or 0)) then
				best = stat
			end
		end
	end
	return best
end

function D.goals.skin()
	local map, names = D.goals.weapons()
	local equip = D.goals.remote("EquipWeapon")
	local preview = D.goals.remote("GetWeaponSkinPreview")
	local tool = D.goals.localTool()
	local mesh = tool and (tool.map.mesh or tool.map.tex or tool.map.textureId) or nil
	if mesh ~= nil and tostring(mesh) == "" then mesh = nil end
	local hasParts = false
	for _, skin in pairs(D.skins.catalog) do
		if #(skin.parts or {}) > 0 then hasParts = true break end
	end
	local equipSite = D.code.siteMatching("EquipWeapon", "equip")
	local equipArgs = equipSite and D.code.argCount(equipSite.args) or 0
	local shopSite = D.code.siteMatching("ForceSelectShopItem")
	local shopArgs = shopSite and D.code.argCount(shopSite.args) or 0
	local checks = {
		{ ok = D.skins.catalogCount > 0, text = "catalog" },
		{ ok = hasParts, text = "catalog parts" },
		{ ok = equip ~= nil, text = "equip remote" },
		{ ok = tool ~= nil and mesh ~= nil, text = "tool handle" },
		{ ok = (equipSite ~= nil and equipArgs >= 2) or (shopSite ~= nil and shopArgs >= 2),
			text = "equip path with 2 args" },
	}
	local status, ok, total = D.goals.mark(checks)
	local lines = {}
	if D.skins.catalogCount > 0 then
		local shown = {}
		for index = 1, math.min(#names, 8) do
			shown[#shown + 1] = string.format("%s(%d)", names[index], map[names[index]].skins)
		end
		lines[#lines + 1] = string.format("catalog=%d skins / %d weapons: %s",
			D.skins.catalogCount, #names, table.concat(shown, " "))
	else
		lines[#lines + 1] = "catalog=none (open the shop during the window if it streams in late)"
	end
	lines[#lines + 1] = string.format("equip=%s  preview=%s",
		equip and D.full(equip.inst) or "missing",
		preview and D.full(preview.inst) or "missing")
	lines[#lines + 1] = "parts=" .. (hasParts and "present" or "missing (no MeshPart data in ShopData yet)")
	local active = nil
	if mesh ~= nil and #tostring(mesh) > 0 then
		for _, skin in pairs(D.skins.catalog) do
			for _, part in ipairs(skin.parts) do
				if string.find(part, tostring(mesh), 1, true) then
					active = tostring(skin.weapon) .. "/" .. tostring(skin.name)
					break
				end
			end
			if active then break end
		end
	end
	if tool then
		lines[#lines + 1] = string.format("current=%s mesh=%s attrs=%s",
			D.code.short(tool.path), tostring(mesh or "-"), tostring(tool.attrs or "none"))
		lines[#lines + 1] = "active=" .. tostring(active or "unknown (handle mesh not in the catalog)")
	else
		lines[#lines + 1] = "current=no tool snapshot (equip the weapon)"
	end
	lines[#lines + 1] = "write=handle.MeshId / handle.TextureID / handle.Color / handle.Material from ShopData[\"Weapon Skins\"][weapon][skin] (see SKINS)"
	if equip then
		local note = "[arg count needs one live test]"
		if equipSite and equipArgs >= 2 then
			note = "[2 args mined]"
		elseif shopSite and shopArgs >= 2 then
			note = "[shop bindable mined; EquipWeapon argc unproven]"
		end
		lines[#lines + 1] = string.format("call=%s:InvokeServer(\"<weapon>\", \"<skin>\")  %s",
			D.full(equip.inst), note)
	end
	if equipSite then
		lines[#lines + 1] = string.format("mined=%s argc=%d [%s:%d]", equipSite.text, equipArgs,
			D.code.short(equipSite.file or equipSite.script), equipSite.line)
		if equipArgs < 2 then
			lines[#lines + 1] = string.format("gap=that EquipWeapon call passes %d argument(s); weapon + skin needs 2, so one live test is still required", equipArgs)
		end
	end
	if shopSite then
		lines[#lines + 1] = string.format("shop=%s argc=%d [%s:%d] (local BindableEvent)", shopSite.text, shopArgs,
			D.code.short(shopSite.file or shopSite.script), shopSite.line)
		if shopArgs < 2 then
			lines[#lines + 1] = string.format("gap=that shop call passes %d argument(s); weapon + skin needs 2", shopArgs)
		end
	end
	if not equipSite and not shopSite then
		lines[#lines + 1] = "argc=unproven: EquipWeapon call site not in the saved scripts; one private-server test"
	end
	if D.calls.count == 0 then
		lines[#lines + 1] = "capture=no outgoing call reached the hook: the equip payload comes from CODE MINING or a private-server test"
	end
	return { title = "SKIN CHANGER", status = status, ok = ok, total = total, lines = lines }
end

function D.goals.money()
	local top = nil
	for _, stat in ipairs(D.money.stats) do
		if top == nil or stat.gains > top.gains then top = stat end
	end
	local list = {}
	for _, stat in pairs(D.money.near) do list[#list + 1] = stat end
	table.sort(list, function(a, b)
		local sa = D.money.score(a)
		local sb = D.money.score(b)
		if sa ~= sb then return sa > sb end
		return (a.best or 99) < (b.best or 99)
	end)
	local near = list[1]
	local strong = false
	if near then
		local _, isStrong = D.money.score(near)
		strong = isStrong
	end
	local exp = D.incoming.byRemote["ExpConnection"]
	local sinceKill, gains = 0, 0
	for _, row in ipairs(D.money.rows) do
		if string.find(row, "GAIN", 1, true) then gains = gains + 1 end
		if string.find(row, "sinceKill=", 1, true) then sinceKill = sinceKill + 1 end
	end
	local checks = {
		{ ok = top ~= nil, text = "balance" },
		{ ok = D.money.gains > 0, text = "gain" },
		{ ok = near ~= nil and strong, text = "attributed source" },
	}
	local status, ok, total = D.goals.mark(checks)
	local lines = {}
	if top then
		lines[#lines + 1] = string.format("balance=%s %s -> %s  gains=%.0f spends=%.0f",
			D.code.short(top.path), D.fmt(top.first), D.fmt(top.last), top.gains, top.spends)
	else
		lines[#lines + 1] = "balance=none tracked (open the leaderboard or the shop)"
	end
	if near and strong then
		lines[#lines + 1] = string.format("payout=%s %s gains=%d total=%.0f nearest=+%.2fs",
			near.key, (near.inCount or 0) > 0 and "IN" or "OUT", near.near, near.delta, near.best or 0)
	elseif near then
		lines[#lines + 1] = string.format("payout=none attributable: closest was %s %s at +%.2fs",
			near.name or near.key, (near.inCount or 0) > 0 and "IN" or "OUT", near.best or 0)
		local shown = {}
		for index = 1, math.min(#list, 3) do
			local stat = list[index]
			shown[#shown + 1] = string.format("%s %s +%.2fs", stat.name or stat.key,
				(stat.inCount or 0) > 0 and "IN" or "OUT", stat.best or 0)
		end
		lines[#lines + 1] = "candidates=" .. table.concat(shown, "  ")
	else
		lines[#lines + 1] = "payout=none correlated: kill or claim something and MONEY ranks the 3s before the gain"
	end
	lines[#lines + 1] = string.format("killReward=ExpConnection events=%s  killGains=%d  kills=%d last5s=%d",
		exp and tostring(exp.count) or "0", gains, D.combat.kills, sinceKill)
	if D.money.gains > 0 and D.now() > 5 then
		lines[#lines + 1] = string.format("rate=+%.0f/min", D.money.gains / D.now() * 60)
	end
	lines[#lines + 1] = "loop=kill -> ExpConnection: money is kill-driven, there is no claim/collect remote to repeat"
	return { title = "AUTO MONEY", status = status, ok = ok, total = total, lines = lines }
end

function D.goals.kill()
	local totalTargets = #D.targets.list
	local killable = D.goals.killableCount()
	local hitbox = D.code.hitConfirmed()
	local site = D.goals.damageSite()
	local targetCall = site ~= nil and site.kind == "target"
	local captured = D.goals.capturedDamage()
	local damageEvidence = captured ~= nil or targetCall or D.actions.attackProof > 0
	local nearest = D.targets.killOrder and D.targets.killOrder[1]
	local checks = {
		{ ok = killable > 0, text = "targets" },
		{ ok = hitbox, text = "hit path" },
		{ ok = damageEvidence, text = "target-bearing damage call" },
	}
	local status, ok, count = D.goals.mark(checks)
	local lines = {}
	if nearest then
		lines[#lines + 1] = string.format("targets=%d killable=%d nearest=%s hp=%s/%s dist=%s",
			totalTargets, killable, nearest.name, D.fmt(nearest.hp), D.fmt(nearest.maxHp),
			nearest.dist and string.format("%.1f", nearest.dist) or "?")
	else
		lines[#lines + 1] = string.format("targets=%d killable=%d (walk into the arena during the window)",
			totalTargets, killable)
	end
	lines[#lines + 1] = hitbox
		and "hitpath=client-side hitbox evidence in CODE MINING"
		or "hitpath=not found in the saved source"
	if captured then
		lines[#lines + 1] = string.format("call=%s calls=%d killsAfter=%d (captured live)",
			captured.key, captured.count, captured.near)
		if site and captured.near == 0 then
			lines[#lines + 1] = string.format("mined=%s [%s:%d]", site.text,
				D.code.short(site.file or site.script), site.line)
		end
	elseif site then
		local kind = site.kind or "other"
		local label = kind == "target" and "target call"
			or kind == "handshake" and "handshake, no target argument"
			or kind .. " call"
		lines[#lines + 1] = string.format("call=%s  [mined %s from %s:%d]", site.text, label,
			D.code.short(site.file or site.script), site.line)
		if not targetCall then
			lines[#lines + 1] = "gap=the mined server call carries no target; reproduce the client hit path (GetPartBoundsInBox/OnHit) and send the call with the hit result"
		end
	else
		if D.combat.kills > 0 then
			lines[#lines + 1] = string.format("observedDeaths=%d (all humanoid deaths seen; not local damage evidence)", D.combat.kills)
		end
		lines[#lines + 1] = "call=unresolved: no captured target call and no mined target site"
	end
	local liveAttack = D.actions.best("attack")
	if liveAttack ~= nil and liveAttack.proven > 0 then
		lines[#lines + 1] = string.format("live=%s:%s linked=%d targetArg=%s (ACTION RECIPES has the full chain)",
			liveAttack.path, tostring(liveAttack.method), liveAttack.proven, tostring(liveAttack.targetArg))
	end
	lines[#lines + 1] = "next=read CODE MINING: reproduce the hit path, then replay the server call with its exact arguments once in a private server"
	return { title = "AUTO KILL", status = status, ok = ok, total = count, lines = lines }
end

function D.goals.killAll()
	local killable = D.goals.killableCount()
	local site = D.goals.damageSite()
	local targetCall = site ~= nil and site.kind == "target"
	local captured = D.goals.capturedDamage()
	local damageEvidence = captured ~= nil or targetCall or D.actions.attackProof > 0
	local checks = {
		{ ok = killable >= 2, text = "multiple targets" },
		{ ok = damageEvidence, text = "target-bearing damage call" },
		{ ok = D.code.hitConfirmed(), text = "hit path" },
		{ ok = #(D.targets.killOrder or {}) > 0, text = "kill order" },
	}
	local status, ok, total = D.goals.mark(checks)
	local lines = {
		string.format("targets=%d killable=%d npcs=%d players=%d",
			#D.targets.list, killable, D.targets.npcCount, D.targets.playerCount),
		"order=TARGETS kill order is sorted by distance, with los/yaw/pitch per humanoid",
		"loop=for each entry: aim(yaw, pitch) -> attack -> wait for the hp change; skip hp >= 1e9",
	}
	lines[#lines + 1] = D.code.hitConfirmed()
		and "hitpath=client-side hitbox evidence in CODE MINING"
		or "hitpath=not found in the saved source"
	if captured then
		lines[#lines + 1] = string.format("call=%s calls=%d killsAfter=%d (captured target call)",
			captured.key, captured.count, captured.near)
	elseif targetCall then
		lines[#lines + 1] = string.format("call=%s [mined target call]", site.text)
	end
	if not damageEvidence then
		lines[#lines + 1] = "limit=the target-bearing damage call still has to be proven (see AUTO KILL); the target list and aim angles are ready"
	end
	local liveAttack = D.actions.best("attack")
	if liveAttack ~= nil and liveAttack.proven > 0 then
		lines[#lines + 1] = string.format("live=%s:%s linked=%d targetArg=%s (ACTION RECIPES has the chain)",
			liveAttack.path, tostring(liveAttack.method), liveAttack.proven, tostring(liveAttack.targetArg))
	end
	return { title = "KILL ALL", status = status, ok = ok, total = total, lines = lines }
end

function D.goals.parry()
	local stat = D.actions.best("parry")
	local outCount = stat ~= nil and stat.outCount or 0
	local keyList = stat ~= nil and D.actions.keyList(stat) or {}
	local checks = {
		{ ok = stat ~= nil, text = "parry-named call" },
		{ ok = outCount > 0, text = "client sends it" },
		{ ok = #keyList > 0, text = "key observed" },
	}
	local status, ok, total = D.goals.mark(checks)
	local lines = {}
	if stat ~= nil then
		lines[#lines + 1] = string.format("call=%s:%s calls=%d out=%d in=%d",
			stat.path, tostring(stat.method), stat.count, outCount, stat.inCount)
		lines[#lines + 1] = stat.template ~= nil and ("args=" .. stat.template)
			or "args=only server->client events seen: the client call is still hidden"
		lines[#lines + 1] = #keyList > 0 and ("key=[" .. table.concat(keyList, ", ") .. "]")
			or "key=none yet: hold every candidate (Q, E, F, R, right mouse) while blocking"
	else
		lines[#lines + 1] = "no parry/block/guard call seen yet"
		lines[#lines + 1] = "next=hold block during the window; INPUT KEYS and ACTION RECIPES keep the exact call"
	end
	lines[#lines + 1] = "use=a parry script waits for the enemy swing (animation or hbox call) then repeats this call; the key line says which key a human pressed"
	return { title = "AUTO PARRY", status = status, ok = ok, total = total, lines = lines }
end

function D.goals.evaluate()
	if D.goals.cache ~= nil and D.now() - D.goals.at < 1 then return D.goals.cache end
	D.goals.at = D.now()
	D.goals.cache = {
		skin = D.goals.safely("SKIN CHANGER", D.goals.skin),
		money = D.goals.safely("AUTO MONEY", D.goals.money),
		kill = D.goals.safely("AUTO KILL", D.goals.kill),
		killAll = D.goals.safely("KILL ALL", D.goals.killAll),
		parry = D.goals.safely("AUTO PARRY", D.goals.parry),
	}
	return D.goals.cache
end

function D.goals.report(goals)
	local add = D.report.add
	goals = goals or D.goals.evaluate()
	for _, key in ipairs({ "parry", "kill", "killAll", "skin", "money" }) do
		local goal = goals[key]
		add(string.format("%-14s %-8s %d/%d checks", goal.title, goal.status, goal.ok, goal.total))
		for _, line in ipairs(goal.lines) do add("  " .. line) end
	end
	add(string.format("CAPTURE        %s", D.hook.verdict()))
	if D.calls.count == 0 then
		add("  outgoing args are unavailable here; CODE MINING reads the client's own FireServer calls out of the decompiled source instead")
	end
end

--===========================================================================
-- state trace (what the client looks like while you play)
--===========================================================================

D.trace = { rows = {}, index = 0, lastAt = -10 }

function D.trace.sample()
	if D.now() - D.trace.lastAt < (1 / D.TRACE_HZ) then return end
	D.trace.lastAt = D.now()
	local player, character = D.clicks.character()
	if character == nil then return end
	local root = nil
	pcall(function()
		root = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
	end)
	local humanoid = nil
	pcall(function() humanoid = character:FindFirstChildOfClass("Humanoid") end)
	local tool = nil
	pcall(function() tool = character:FindFirstChildOfClass("Tool") end)
	local position = root and D.get(root, "Position")
	local velocity = root and D.get(root, "Velocity")
	local camera = D.get(workspace, "CurrentCamera")
	local look = nil
	local cf = camera and D.get(camera, "CFrame")
	if cf then look = cf.LookVector end
	if position == nil and humanoid == nil then return end

	local humanoidState = nil
	if humanoid then
		pcall(function() humanoidState = humanoid:GetState() end)
	end

	local row = string.format("%7.2f pos=%s vel=%s look=%s hp=%s tool=%s state=%s",
		D.now(),
		position and string.format("%.1f,%.1f,%.1f", position.X, position.Y, position.Z) or "?",
		velocity and string.format("%.1f,%.1f,%.1f", velocity.X, velocity.Y, velocity.Z) or "?",
		look and string.format("%.2f,%.2f,%.2f", look.X, look.Y, look.Z) or "?",
		D.fmt(humanoid and D.get(humanoid, "Health")),
		tool and D.nm(tool) or "-",
		tostring(humanoidState))
	D.trace.index = D.trace.index + 1
	D.trace.rows[D.trace.index % D.MAX_TRACE] = row
end

function D.trace.list(limit)
	local out = {}
	local start = math.max(1, D.trace.index - D.MAX_TRACE + 1)
	for index = start, D.trace.index do
		local row = D.trace.rows[index % D.MAX_TRACE]
		if row then out[#out + 1] = row end
	end
	if limit and #out > limit then
		local trimmed = {}
		for index = #out - limit + 1, #out do trimmed[#trimmed + 1] = out[index] end
		return trimmed
	end
	return out
end

--===========================================================================
-- per-second state sample and per-pass tree diff
--===========================================================================

D.samples = { rows = {}, last = -10, passLast = -10, previous = nil, number = 0 }

function D.samples.state()
	local player, character = D.clicks.character()
	local rows = {}
	local players = D.svc("Players")
	local count = players and #players:GetPlayers() or 0
	rows[#rows + 1] = "players=" .. tostring(count)
	rows[#rows + 1] = "remotes=" .. tostring(#D.data.remotes)
	rows[#rows + 1] = "calls=" .. tostring(D.calls.count)
	rows[#rows + 1] = "in=" .. tostring(D.incoming.count)
	rows[#rows + 1] = "clicks=" .. tostring(D.clicks.count)
	rows[#rows + 1] = string.format("combat=%d/%d kills=%d deaths=%d anim=%d",
		D.combat.swings, D.combat.hits, D.combat.kills, D.combat.deaths, D.combat.anims)
	rows[#rows + 1] = string.format("money=%d skins=%d npcs=%d targeted=%d killable=%d",
		D.money.changes, D.skins.changes, D.targets.npcCount, D.targets.calls,
		#(D.targets.killOrder or {}))
	if character then
		local humanoid = nil
		pcall(function() humanoid = character:FindFirstChildOfClass("Humanoid") end)
		if humanoid then
			rows[#rows + 1] = "hp=" .. D.fmt(D.get(humanoid, "Health"))
			rows[#rows + 1] = "ws=" .. D.fmt(D.get(humanoid, "WalkSpeed"))
			local state = nil
			pcall(function() state = humanoid:GetState() end)
			rows[#rows + 1] = "state=" .. tostring(state)
		end
		local root = nil
		pcall(function() root = character:FindFirstChild("HumanoidRootPart") end)
		local position = root and D.get(root, "Position")
		if position then
			rows[#rows + 1] = string.format("pos=%.1f,%.1f,%.1f", position.X, position.Y, position.Z)
		end
	else
		rows[#rows + 1] = "character=nil"
	end
	local playerGui = player and D.get(player, "PlayerGui")
	if playerGui then
		local names = {}
		for _, child in ipairs(D.kids(playerGui)) do
			if D.get(child, "Enabled") ~= false and #names < 6 then names[#names + 1] = D.nm(child) end
		end
		rows[#rows + 1] = "gui=[" .. table.concat(names, ",") .. "]"
	end
	D.log.add("SAMPLE " .. table.concat(rows, " "))
end

function D.samples.roots()
	local list = {}
	local players = D.svc("Players")
	local player = players and D.get(players, "LocalPlayer")
	local roots = { D.svc("ReplicatedStorage"), D.svc("ReplicatedFirst"), workspace }
	if player then
		local gui = D.get(player, "PlayerGui")
		if gui then list[#list + 1] = gui end
		pcall(function()
			local scripts = player:FindFirstChild("PlayerScripts")
			if scripts then list[#list + 1] = scripts end
		end)
	end
	for _, root in ipairs(roots) do
		if root then list[#list + 1] = root end
	end
	return list
end

function D.samples.snapshot()
	local map = {}
	local total = 0
	for _, root in ipairs(D.samples.roots()) do
		local rootPath = D.full(root)
		for _, child in ipairs(D.kids(root)) do
			if total >= 3000 then return map, total end
			-- a 3000 node pass on a full server used to run in one go; give the
			-- frame back every 400 nodes so the client never freezes here
			if total > 0 and total % 400 == 0 then D.frame() end
			local childPath = rootPath .. "/" .. D.nm(child)
			map[childPath] = D.cls(child)
			total = total + 1
			for _, grand in ipairs(D.kids(child)) do
				if total >= 3000 then break end
				if total % 400 == 0 then D.frame() end
				map[childPath .. "/" .. D.nm(grand)] = D.cls(grand)
				total = total + 1
			end
		end
	end
	return map, total
end

function D.samples.take(force)
	if not force and D.now() - D.samples.passLast < D.SAMPLE_EVERY then return end
	D.samples.passLast = D.now()
	D.samples.number = D.samples.number + 1
	D.state.samples = D.samples.number

	local map, total = D.samples.snapshot()
	local added, removed = {}, {}
	if D.samples.previous then
		for key, class in pairs(map) do
			if D.samples.previous[key] == nil and #added < 150 then
				added[#added + 1] = class .. "  " .. key
			end
		end
		for key, class in pairs(D.samples.previous) do
			if map[key] == nil and #removed < 150 then
				removed[#removed + 1] = class .. "  " .. key
			end
		end
		table.sort(added)
		table.sort(removed)
	end
	D.samples.previous = map
	D.samples.rows[#D.samples.rows + 1] = {
		t = D.now(),
		total = total,
		added = added,
		removed = removed,
		number = D.samples.number,
	}
	D.log.add(string.format("TREE sample %d: nodes=%d added=%d removed=%d",
		D.samples.number, total, #added, #removed))
	for index = 1, math.min(#added, 6) do
		D.log.add("  + " .. added[index])
	end
	for index = 1, math.min(#removed, 6) do
		D.log.add("  - " .. removed[index])
	end
end
--===========================================================================
-- deep scan
--===========================================================================

D.deep = {
	stats = {},
	tables = {},
	constants = {},
	listeners = {},
	scripts = {},
	logLines = {},
	errors = {},
	saved = 0,
	mode = "none",
}

function D.deep.note(name, value)
	D.deep.stats[#D.deep.stats + 1] = string.format("%-18s %s", tostring(name), tostring(value))
end

function D.deep.capabilities()
	D.deep.note("decompile", D.has("decompile") and "y" or "n")
	D.deep.note("getscriptbytecode", D.has("getscriptbytecode") and "y" or "n")
	D.deep.note("getgc", D.has("getgc") and "y" or "n")
	D.deep.note("getconnections", D.has("getconnections") and "y" or "n")
	D.deep.note("getnilinstances", D.has("getnilinstances") and "y" or "n")
	D.deep.note("getloadedmodules", D.has("getloadedmodules") and "y" or "n")
	D.deep.note("getrunningscripts", D.has("getrunningscripts") and "y" or "n")
	local hasConstants = type(debug) == "table" and type(debug.getconstants) == "function"
	D.deep.note("debug.getconstants", hasConstants and "y" or "n")
	D.deep.note("readfile", D.has("readfile") and "y" or "n")
	D.deep.note("appendfile", D.has("appendfile") and "y" or "n")
	D.deep.note("gethui", D.has("gethui") and "y" or "n")
	D.deep.note("hookmetamethod", D.has("hookmetamethod") and "y" or "n")
	D.deep.note("hookfunction", D.has("hookfunction") and "y" or "n")
	for _, name in ipairs({ "getrawmetatable", "setreadonly", "checkcaller", "getnamecallmethod", "getsenv" }) do
		D.deep.note(name, D.has(name) and "y" or "n")
	end
end

function D.deep.logsConnect()
	local okService, logService = pcall(function() return game:GetService("LogService") end)
	if not okService or logService == nil then return end
	D.logService = logService
	pcall(function()
		logService.MessageOut:Connect(function(message)
			local text = tostring(message)
			if string.find(text, "[ZoSamurai]", 1, true) then return end
			if #D.deep.logLines < 500 then
				D.deep.logLines[#D.deep.logLines + 1] = "LIVE    " .. text
			end
		end)
	end)
	local okContext, scriptContext = pcall(function() return game:GetService("ScriptContext") end)
	if okContext and scriptContext then
		pcall(function()
			scriptContext.Error:Connect(function(message, stack, source)
				if #D.deep.errors < 80 then
					D.deep.errors[#D.deep.errors + 1] = string.format("%s | %s | %s",
						tostring(message), tostring(source), tostring(stack))
				end
			end)
		end)
	end
end

function D.deep.logHistory()
	if D.logService == nil then return end
	local ok, history = pcall(function() return D.logService:GetLogHistory() end)
	if not ok or type(history) ~= "table" then
		D.deep.note("GetLogHistory", "failed")
		return
	end
	local count = 0
	for _, entry in ipairs(history) do
		local text = tostring(D.get(entry, "message") or "")
		if text ~= "" and not string.find(text, "[ZoSamurai]", 1, true) then
			count = count + 1
			D.deep.logLines[#D.deep.logLines + 1] = "HISTORY " .. text
		end
	end
	D.deep.note("log history", count .. " lines")
end

function D.deep.runtime()
	if type(getnilinstances) == "function" then
		local ok, list = pcall(getnilinstances)
		if ok and type(list) == "table" then
			local limit = math.min(#list, 1500)
			local found = 0
			for index = 1, limit do
				local inst = list[index]
				local class = D.cls(inst)
				if D.REMOTE_CLASSES[class] then
					local path = D.full(inst)
					if not D.data.remotePaths[path] then
						D.data.remotePaths[path] = true
						D.data.remotes[#D.data.remotes + 1] = {
							inst = inst,
							path = path .. "  (nil parent)",
							class = class,
							listeners = nil,
							attributes = D.attrText(inst),
						}
						if D.hook.remoteSet then D.hook.remoteSet[inst] = true end
						found = found + 1
					end
				end
			end
			D.deep.note("getnilinstances", string.format("inspected=%d hiddenRemotes=%d", limit, found))
		else
			D.deep.note("getnilinstances", "failed")
		end
	end
	for _, pair in ipairs({ { "getloadedmodules", 80 }, { "getrunningscripts", 80 } }) do
		local name = pair[1]
		local fn = ENV[name] or _G[name]
		if type(fn) == "function" then
			local ok, list = pcall(fn)
			if ok and type(list) == "table" then
				D.deep.note(name, tostring(#list))
				for index = 1, math.min(#list, pair[2]) do
					D.deep.scripts[#D.deep.scripts + 1] = { inst = list[index], path = name .. ":" .. D.full(list[index]) }
				end
			end
		end
	end
end

function D.deep.listenersRows()
	if type(getconnections) ~= "function" then
		D.deep.note("listeners", "unavailable")
		return
	end
	local rows = {}
	for _, remote in ipairs(D.data.remotes) do
		local target = remote.inst
		if remote.class == "RemoteEvent" or remote.class == "UnreliableRemoteEvent" then
			target = D.get(remote.inst, "OnClientEvent") or remote.inst
		elseif remote.class == "BindableEvent" then
			target = D.get(remote.inst, "Event") or remote.inst
		elseif remote.class == "RemoteFunction" or remote.class == "BindableFunction" then
			target = D.get(remote.inst, "OnClientInvoke") or remote.inst
		end
		local ok, list = pcall(getconnections, target)
		if ok and type(list) == "table" and #list > 0 then
			for _, connection in ipairs(list) do
				local fn = D.get(connection, "Function")
				local source = "?"
				if fn ~= nil then
					if type(debug) == "table" and type(debug.info) == "function" then
						local okInfo, file, line = pcall(debug.info, fn, "sl")
						if okInfo and file then
							source = tostring(file) .. ":" .. tostring(line)
						end
					elseif type(getinfo) == "function" then
						local okInfo, info = pcall(getinfo, fn)
						if okInfo and type(info) == "table" then
							source = tostring(info.source) .. ":" .. tostring(info.linedefined)
						end
					end
				end
				rows[#rows + 1] = remote.path .. "  <-  " .. source
			end
		end
	end
	D.deep.listeners = rows
	D.deep.note("listener rows", #rows)
end

function D.deep.heap()
	if type(getgc) ~= "function" then
		D.deep.note("getgc", "unavailable")
		return
	end
	local ok, heap = pcall(getgc, true)
	if not ok or type(heap) ~= "table" then
		ok, heap = pcall(getgc)
	end
	if not ok or type(heap) ~= "table" then
		D.deep.note("getgc", "failed")
		return
	end
	local hasConstants = type(debug) == "table" and type(debug.getconstants) == "function"
	local deadline = D.CLOCK() + (D.GC_MS / 1000)
	local tables, constants = {}, {}
	local tableShapes, seenShape = {}, {}
	local inspected, cut = 0, false
	for _, item in ipairs(heap) do
		inspected = inspected + 1
		if inspected % 200 == 0 and D.CLOCK() > deadline then
			cut = true
			break
		end
		local kind = type(item)
		if kind == "table" then
			local numeric, matched = 0, {}
			pcall(function()
				local seen = 0
				for key, value in pairs(item) do
					seen = seen + 1
					if seen > 80 then break end
					if type(value) == "number" then numeric = numeric + 1 end
					if type(key) == "string" then
						local lower = string.lower(key)
						for _, word in ipairs(D.CONFIG_WORDS) do
							if string.find(lower, word, 1, true) then
								matched[#matched + 1] = { key = key, value = value }
								break
							end
						end
					end
				end
			end)
			if numeric >= 2 and #matched >= 2 then
				local names, sample = {}, {}
				for _, entry in ipairs(matched) do
					names[#names + 1] = tostring(entry.key)
					sample[#sample + 1] = tostring(entry.key) .. "=" .. D.fmt(entry.value)
				end
				table.sort(names)
				local shape = table.concat(names, ",")
				if seenShape[shape] then
					seenShape[shape].count = seenShape[shape].count + 1
				elseif #tableShapes < 40 then
					local row = { shape = shape, text = table.concat(sample, ", "), count = 1, keys = #names }
					seenShape[shape] = row
					tableShapes[#tableShapes + 1] = row
				end
			end
		elseif kind == "function" and hasConstants and #constants < 150 then
			local okC, list = pcall(debug.getconstants, item)
			if okC and type(list) == "table" then
				local hits = {}
				for _, value in ipairs(list) do
					if type(value) == "string" and #value >= 3 and #value <= 48 then
						local lower = string.lower(value)
						for _, word in ipairs(D.WORDS) do
							if string.find(lower, word, 1, true) then
								hits[#hits + 1] = value
								break
							end
						end
					end
				end
				if #hits > 0 then
					local text = table.concat(hits, ",")
					if #text > 140 then text = string.sub(text, 1, 140) .. "..." end
					constants[#constants + 1] = string.format("%s  (%d hits)", text, #hits)
				end
			end
		end
	end
	table.sort(tableShapes, function(a, b)
		if a.keys ~= b.keys then return a.keys > b.keys end
		if a.count ~= b.count then return a.count > b.count end
		return a.shape < b.shape
	end)
	for _, row in ipairs(tableShapes) do
		tables[#tables + 1] = string.format("{%s}  keys=%d seen=%d", row.text, row.keys, row.count)
	end
	D.deep.tables = tables
	D.deep.constants = constants
	D.deep.note("getgc", string.format("inspected=%d shapes=%d constants=%d cut=%s",
		inspected, #tables, #constants, tostring(cut)))
end

function D.deep.score(entry)
	local lower = string.lower(entry.path)
	local score = 0
	if string.find(lower, "replicatedstorage", 1, true) then score = score + 3 end
	if string.find(lower, "playerscripts", 1, true) then score = score + 3 end
	-- the combat numbers live in config modules and hitbox/finisher scripts
	if string.find(lower, "config", 1, true) then score = score + 4 end
	if string.find(lower, "hitbox", 1, true) or string.find(lower, "hbox", 1, true) then score = score + 4 end
	if string.find(lower, "finisher", 1, true) then score = score + 2 end
	-- the skin changer lives in the initial-weapon / shop path; without these
	-- the 40-script cap can drop the one file that names the equip call
	for _, word in ipairs({ "equipweapon", "forceselectshopitem", "getweaponskinpreview",
		"initialweapon", "weaponskin" }) do
		if string.find(lower, word, 1, true) then
			score = score + 8
			break
		end
	end
	if string.find(lower, "starterplayer", 1, true) then score = score + 1 end
	for _, word in ipairs(D.WORDS) do
		if string.find(lower, word, 1, true) then
			score = score + 2
			break
		end
	end
	if string.find(lower, "coregui", 1, true) or string.find(lower, "robloxgui", 1, true) then
		score = score - 20
	end
	if string.find(lower, "packages", 1, true) or string.find(lower, "fflag", 1, true) then
		score = score - 8
	end
	if entry.bytes and entry.bytes < 200 then score = score - 6 end
	return score
end

function D.deep.safeName(path)
	local name = string.gsub(path, "[^%w%._%-]", "_")
	if #name > 140 then name = string.sub(name, 1, 140) end
	return name
end

function D.deep.saveScripts()
	if D.SAVE_SCRIPTS == false then
		D.deep.mode = "off (setting)"
		return
	end
	if type(decompile) ~= "function" and type(getscriptbytecode) ~= "function" then
		D.deep.mode = "none (executor has no decompile/getscriptbytecode)"
		D.deep.note("scripts", D.deep.mode)
		return
	end
	if D.io.mode == "on" then D.io.ensurePath(D.io.scripts) end
	local candidates = {}
	local seen = {}
	local function consider(entry)
		if entry == nil or entry.inst == nil then return end
		local path = entry.path
		if seen[path] then return end
		seen[path] = true
		if D.deep.score(entry) > 0 then
			candidates[#candidates + 1] = entry
		end
	end
	for _, entry in ipairs(D.data.modules) do consider(entry) end
	for _, entry in ipairs(D.deep.scripts) do
		consider({ inst = entry.inst, path = entry.path, bytes = nil })
	end
	table.sort(candidates, function(a, b)
		local sa, sb = D.deep.score(a), D.deep.score(b)
		if sa ~= sb then return sa > sb end
		return a.path < b.path
	end)
	local saved = 0
	for index = 1, math.min(#candidates, D.MAX_SCRIPTS) do
		local entry = candidates[index]
		local text, mode = nil, nil
		if type(decompile) == "function" then
			local ok, source = pcall(decompile, entry.inst)
			if ok and type(source) == "string" and #source > 0 then
				text, mode = source, "lua"
			end
		end
		if text == nil and type(getscriptbytecode) == "function" then
			local ok, code = pcall(getscriptbytecode, entry.inst)
			if ok and type(code) == "string" and #code > 0 then
				text, mode = code, "luac"
			end
		end
		if text ~= nil and D.io.mode == "on" then
			local name = string.format("%03d_%s.%s", index, D.deep.safeName(entry.path), mode)
			local ok = D.io.write(D.io.scripts .. "/" .. name, text)
			if ok then
				saved = saved + 1
				entry.saved = name
			else
				D.log.add("script write failed: " .. entry.path)
			end
		end
		if text ~= nil and mode == "lua" then
			D.safe("code.remember", D.code.remember, entry, text)
		end
	end
	D.deep.saved = saved
	D.deep.mode = "saved=" .. saved .. "/" .. #candidates .. " candidates=" .. #candidates
	D.deep.note("scripts", D.deep.mode)
	D.log.add("scripts " .. D.deep.mode)
end

function D.deep.run()
	if D.DEEP == false then
		D.deep.note("deep", "off (setting)")
		return
	end
	D.log.add("deep scan start")
	D.deep.capabilities()
	D.safe("deep.runtime", D.deep.runtime)
	D.safe("deep.listeners", D.deep.listenersRows)
	D.safe("deep.scripts", D.deep.saveScripts)
	D.safe("code.mine", D.code.mine)
	D.safe("deep.heap", D.deep.heap)
	D.safe("deep.logs", D.deep.logHistory)
	D.log.add("deep scan done")
	D.log.flush()
end

--===========================================================================
-- census
--===========================================================================

function D.census()
	local classes, models = {}, {}
	if workspace == nil then return classes, models end
	for _, child in ipairs(D.kids(workspace)) do
		local class = D.cls(child)
		classes[class] = (classes[class] or 0) + 1
		if class == "Model" then
			local count = #D.kids(child)
			if count >= 4 and #models < 80 then
				models[#models + 1] = string.format("%-32s children=%d", D.nm(child), count)
			end
		end
	end
	return classes, models
end

--===========================================================================
-- report
--===========================================================================

D.report = { lines = {}, text = "" }

function D.report.reset()
	D.report.lines = {}
end

function D.report.add(text)
	D.report.lines[#D.report.lines + 1] = tostring(text)
end

function D.report.head(title)
	D.report.lines[#D.report.lines + 1] = ""
	local pad = 72 - #title
	if pad < 3 then pad = 3 end
	D.report.lines[#D.report.lines + 1] = "-- " .. title .. " " .. string.rep("-", pad)
end

function D.report.players()
	local players = D.svc("Players")
	if players == nil then return end
	local camera = D.get(workspace, "CurrentCamera")
	local cameraCf = camera and D.get(camera, "CFrame")
	for _, player in ipairs(players:GetPlayers()) do
		local team = D.get(player, "Team")
		D.report.add(string.format("%s (%s) userId=%s team=%s",
			D.nm(player), tostring(D.get(player, "DisplayName")), tostring(D.get(player, "UserId")),
			tostring(team and D.nm(team) or "nil")))
		local leaderstats = nil
		pcall(function() leaderstats = player:FindFirstChild("leaderstats") end)
		if leaderstats then
			local stats = {}
			for _, child in ipairs(D.kids(leaderstats)) do
				stats[#stats + 1] = D.nm(child) .. "=" .. D.fmt(D.get(child, "Value"))
			end
			D.report.add("  leaderstats: " .. table.concat(stats, " "))
		end
		local attributes = D.attrText(player)
		if attributes then D.report.add("  attributes: " .. attributes) end
		local character = D.get(player, "Character")
		if character then
			local humanoid = nil
			pcall(function() humanoid = character:FindFirstChildOfClass("Humanoid") end)
			D.report.add(string.format("  character=%s [%s] children=%d hp=%s/%s",
				D.nm(character), D.cls(character), #D.kids(character),
				D.fmt(humanoid and D.get(humanoid, "Health")),
				D.fmt(humanoid and D.get(humanoid, "MaxHealth"))))
			local root = nil
			pcall(function()
				root = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
			end)
			local position = root and D.get(root, "Position")
			if position and cameraCf then
				D.report.add(string.format("  pos=%.1f,%.1f,%.1f dist=%.1f",
					position.X, position.Y, position.Z, (position - cameraCf.Position).Magnitude))
			elseif position then
				D.report.add(string.format("  pos=%.1f,%.1f,%.1f", position.X, position.Y, position.Z))
			end
			local tool = nil
			pcall(function() tool = character:FindFirstChildOfClass("Tool") end)
			D.report.add("  tool=" .. tostring(tool and D.nm(tool) or "none"))
		else
			D.report.add("  character=nil")
		end
	end
end

function D.report.build()
	D.report.reset()
	local add = D.report.add
	local head = D.report.head
	local okGoals, goalValue = pcall(D.goals.evaluate)
	local goals = okGoals and type(goalValue) == "table" and goalValue or nil

	add("# " .. D.GAME .. " deep dump  build=" .. D.BUILD)
	add("# generated after " .. string.format("%.1fs", D.now()) .. "  window=" .. D.SECONDS .. "s")
	add("# report=" .. tostring(D.io.report))
	add("# live=" .. tostring(D.io.live))
	add("# events=" .. tostring(D.io.events))

	head("QUICK READ")
	add(string.format("remotes=%d modules=%d values=%d attributes=%d tags=%d keywordPaths=%d nodes=%d",
		#D.data.remotes, #D.data.modules, #D.data.values, #D.data.attrs,
		#D.data.tags, #D.data.keywords, D.data.nodes))
	add(string.format("calls=%d incoming=%d clicks=%d samples=%d errors=%d",
		D.calls.count, D.incoming.count, D.clicks.count, D.samples.number, D.state.errors))
	add(string.format("combat: swings=%d animSwings=%d hpChanges=%d kills=%d deaths=%d taken=%d popups=%d",
		D.combat.swings, D.combat.anims, D.combat.hits, D.combat.kills, D.combat.deaths,
		D.combat.taken, D.combat.popups))
	add(string.format("money=%d skins=%d npcs=%d targetedCalls=%d",
		D.money.changes, D.skins.changes, D.targets.npcCount, D.targets.calls))
	add(string.format("hooks=%s  capture=%s  deep=%s  files=%s (%s)",
		D.hook.status, D.hook.verdict(), tostring(D.DEEP), D.io.mode, tostring(D.io.reason)))
	add(string.format("actions: parryCalls=%d attackProofs=%d keys=%d stalls=%d stage=%s",
		D.actions.parries, D.actions.attackProof, D.actions.keyCount,
		D.alive.stalls or 0, tostring(D.stages.current or "idle")))
	local windowText = "?"
	for window in pairs(D.parry.windows) do windowText = string.format("%.2fs", window) break end
	add(string.format("parry: window=%s blocks=%d ours=%d results=%d stunN=%d ping=%s",
		windowText, D.parry.blocks, D.parry.ourBlocks, #D.parry.results,
		#D.parry.stunDurations, D.fmt(D.parry.ping)))
	add(string.format("code: scriptsMined=%d lines=%d fireSites=%d remoteRefs=%d requires=%d configLines=%d hitLines=%d",
		D.code.mined, D.code.lines, #D.code.fireSites, #D.code.refs,
		#D.code.requires, #D.code.configs, #D.code.hits))
	if goals then
		add(string.format("goals: parry=%s kill=%s killAll=%s skin=%s money=%s",
			goals.parry.status, goals.kill.status, goals.killAll.status,
			goals.skin.status, goals.money.status))
	else
		add("goals: unavailable: " .. tostring(goalValue))
	end

	head("BUILD PLAN")
	if goals then
		D.safe("build plan", D.goals.report, goals)
	else
		D.safe("build plan", function() add("build plan unavailable: " .. tostring(goalValue)) end)
	end

	head("CONTEXT")
	D.safe("context", function()
		add("placeId=" .. tostring(D.get(game, "PlaceId")))
		add("gameId=" .. tostring(D.get(game, "GameId")))
		add("jobId=" .. tostring(D.get(game, "JobId")))
		add("creatorId=" .. tostring(D.get(game, "CreatorId")))
		add("executor=" .. tostring(D.executor))
		local players = D.svc("Players")
		if players then
			add("players=" .. tostring(#players:GetPlayers()) .. "/" .. tostring(D.get(players, "MaxPlayers")))
			add("respawnTime=" .. D.fmt(D.get(players, "RespawnTime")))
		end
		add("workspace.Gravity=" .. D.fmt(D.get(workspace, "Gravity")))
		add("workspace.FallenPartsDestroyHeight=" .. D.fmt(D.get(workspace, "FallenPartsDestroyHeight")))
		add("workspace attributes: " .. tostring(D.attrText(workspace) or "none"))
		local camera = D.get(workspace, "CurrentCamera")
		if camera then
			local cf = D.get(camera, "CFrame")
			if cf then
				local p = cf.Position
				add(string.format("camera pos=%.1f,%.1f,%.1f fov=%s type=%s",
					p.X, p.Y, p.Z, D.fmt(D.get(camera, "FieldOfView")), D.fmt(D.get(camera, "CameraType"))))
			end
		end
		local lighting = D.svc("Lighting")
		if lighting then
			add(string.format("lighting clock=%s brightness=%s ambient=%s",
				D.fmt(D.get(lighting, "ClockTime")), D.fmt(D.get(lighting, "Brightness")),
				D.fmt(D.get(lighting, "Ambient"))))
		end
		local ping = nil
		pcall(function()
			local stats = game:GetService("Stats")
			ping = stats.Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		add("ping=" .. D.fmt(ping))
	end)

	head("GAME PROFILE")
	D.safe("facts", D.facts.report)

	head("LOCAL PLAYER")
	D.safe("local player", function()
		local players = D.svc("Players")
		local player = players and D.get(players, "LocalPlayer")
		if player == nil then
			add("no LocalPlayer")
			return
		end
		add(string.format("name=%s display=%s userId=%s team=%s",
			D.nm(player), tostring(D.get(player, "DisplayName")), tostring(D.get(player, "UserId")),
			tostring(D.get(D.get(player, "Team"), "Name") or "nil")))
		add("attributes: " .. tostring(D.attrText(player) or "none"))
		local character = D.get(player, "Character")
		if character == nil then
			add("character=nil")
			return
		end
		local humanoid = nil
		pcall(function() humanoid = character:FindFirstChildOfClass("Humanoid") end)
		if humanoid then
			local state = nil
			pcall(function() state = humanoid:GetState() end)
			add(string.format("humanoid hp=%s/%s walk=%s jump=%s state=%s",
				D.fmt(D.get(humanoid, "Health")), D.fmt(D.get(humanoid, "MaxHealth")),
				D.fmt(D.get(humanoid, "WalkSpeed")), D.fmt(D.get(humanoid, "JumpPower")),
				tostring(state)))
		end
		local root = nil
		pcall(function() root = character:FindFirstChild("HumanoidRootPart") end)
		if root then
			local p = D.get(root, "Position")
			local v = D.get(root, "Velocity")
			if p then add(string.format("root pos=%.2f,%.2f,%.2f", p.X, p.Y, p.Z)) end
			if v then add(string.format("root vel=%.1f,%.1f,%.1f", v.X, v.Y, v.Z)) end
		end
		local parts = {}
		pcall(function()
			for _, child in ipairs(character:GetDescendants()) do
				local class = D.cls(child)
				if class == "Part" or class == "MeshPart" then
					local size, position = D.get(child, "Size"), D.get(child, "Position")
					if size and position then
						parts[#parts + 1] = string.format("%s [%s] pos=%.1f,%.1f,%.1f size=%.1f,%.1f,%.1f",
							D.nm(child), class, position.X, position.Y, position.Z,
							size.X, size.Y, size.Z)
						if #parts >= 40 then
							parts[#parts + 1] = "..."
							break
						end
					end
				end
			end
		end)
		add("character parts (" .. #parts .. "):")
		for _, row in ipairs(parts) do add("  " .. row) end
		local backpack = D.get(player, "Backpack")
		if backpack then
			local items = {}
			for _, child in ipairs(D.kids(backpack)) do items[#items + 1] = D.nm(child) end
			add("backpack=[" .. table.concat(items, ", ") .. "]")
		end
	end)

	head("PLAYERS")
	D.safe("players", D.report.players)

	head("TEAMS")
	D.safe("teams", function()
		local teams = D.svc("Teams")
		local list = teams and D.kids(teams) or {}
		if #list == 0 then
			add("no Team objects")
			return
		end
		for _, team in ipairs(list) do
			local members = {}
			local ok, players = pcall(function() return team:GetPlayers() end)
			if ok and type(players) == "table" then
				for _, player in ipairs(players) do members[#members + 1] = D.nm(player) end
			end
			add(string.format("%s color=%s members=[%s]",
				D.nm(team), D.fmt(D.get(team, "TeamColor")), table.concat(members, ",")))
		end
	end)

	head("REMOTES")
	D.safe("remotes", function()
		add("count=" .. tostring(#D.data.remotes))
		local sorted = {}
		for index = 1, #D.data.remotes do sorted[index] = D.data.remotes[index] end
		table.sort(sorted, function(a, b) return a.path < b.path end)
		for _, remote in ipairs(sorted) do
			add(string.format("%-22s %-52s listeners=%s%s",
				remote.class, remote.path, tostring(remote.listeners or "?"),
				remote.attributes and ("  [" .. remote.attributes .. "]") or ""))
		end
	end)

	head("REMOTE LISTENERS")
	if #D.deep.listeners == 0 then
		add("no listener rows (deep pass off, or getconnections unavailable)")
	else
		for _, row in ipairs(D.deep.listeners) do add(row) end
	end

	head("OUTGOING CALLS")
	D.safe("calls", function()
		add(string.format("captured=%d namecalls=%d hook=%s", D.calls.count, D.hook.namecalls, D.hook.status))
		add(string.format("capture=%s tier=%s dotLookups=%d hookedMethods=%d unknownMethod=%d",
			D.hook.verdict(), tostring(D.hook.tier), D.hook.dotLookups, D.hook.functionHooks or 0,
			D.hook.unknownMethod or 0))
		if (D.hook.unknownMethod or 0) > 0 then
			add("method names were unavailable (getnamecallmethod returned nil); these remote calls are logged as `call?` with their real arguments")
		end
		if D.calls.count == 0 then
			add("no outgoing call was captured: if capture=DEAD the executor's __namecall is inert.")
			add("Run again with _G.ZOSAMURAI_DUMP_INDEX = true, or on an executor with hookfunction.")
		end
		local paths = {}
		for path in pairs(D.calls.byRemote) do paths[#paths + 1] = path end
		table.sort(paths)
		for _, path in ipairs(paths) do
			local stat = D.calls.byRemote[path]
			local types = {}
			for text, count in pairs(stat.types) do types[#types + 1] = text .. "x" .. count end
			table.sort(types)
			local arity = {}
			for count, times in pairs(stat.arity) do arity[#arity + 1] = count .. "x" .. times end
			table.sort(arity)
			add(string.format("%s  calls=%d types=[%s] arity=[%s]",
				path, stat.count, table.concat(types, " "), table.concat(arity, " ")))
			for _, sample in ipairs(stat.samples) do add("  " .. sample) end
		end
		if #D.calls.rows > 0 then
			add("-- first calls")
			for _, row in ipairs(D.calls.rows) do add(row) end
		end
	end)

	head("INCOMING EVENTS")
	D.safe("incoming", function()
		add("captured=" .. tostring(D.incoming.count))
		local names = {}
		for name in pairs(D.incoming.byRemote) do names[#names + 1] = name end
		table.sort(names)
		for _, name in ipairs(names) do
			local stat = D.incoming.byRemote[name]
			local types = {}
			for text, count in pairs(stat.types) do types[#types + 1] = text .. "x" .. count end
			table.sort(types)
			local keys = {}
			for text, count in pairs(stat.keys) do keys[#keys + 1] = text .. "x" .. count end
			table.sort(keys)
			add(string.format("%s  events=%d types=[%s]", name, stat.count, table.concat(types, " ")))
			if #keys > 0 then
				add("  keys: " .. table.concat(keys, " "))
			end
			for _, sample in ipairs(stat.samples) do add("  " .. sample) end
		end
	end)

	head("COMBAT")
	D.safe("combat", D.combat.report)

	head("MONEY")
	D.safe("money", D.money.report)

	head("SKINS")
	D.safe("skins", D.skins.report)

	head("TARGETS")
	D.safe("targets", D.targets.report)

	head("ACTION RECIPES (PARRY / ATTACK)")
	D.safe("actions", D.actions.report)

	head("PARRY TIMING")
	D.safe("parry timing", D.parry.report)

	head("CLICKS / ATTACKS")
	if #D.clicks.rows == 0 then
		add("no clicks recorded")
	else
		for _, row in ipairs(D.clicks.rows) do add(row) end
	end

	head("CLIENT SCRIPTS")
	D.safe("modules", function()
		add(string.format("count=%d  %s", #D.data.modules, D.deep.mode))
		local sorted = {}
		for index = 1, #D.data.modules do sorted[index] = D.data.modules[index] end
		table.sort(sorted, function(a, b) return a.path < b.path end)
		for _, entry in ipairs(sorted) do
			add(string.format("%-14s %8s  %s%s", entry.class,
				entry.bytes and tostring(entry.bytes) or "?", entry.path,
				entry.saved and ("  -> " .. entry.saved) or ""))
		end
		for _, entry in ipairs(D.deep.scripts) do
			add(string.format("%-14s %8s  %s", "runtime", "?", entry.path))
		end
	end)

	head("CODE MINING")
	D.safe("code mining report", D.code.report)

	head("CONFIG TABLES (getgc)")
	if #D.deep.tables == 0 then
		add("no config-shaped tables found")
	else
		for _, row in ipairs(D.deep.tables) do add(row) end
	end

	head("CONSTANT STRINGS")
	if #D.deep.constants == 0 then
		add("no interesting string constants")
	else
		for _, row in ipairs(D.deep.constants) do add(row) end
	end

	head("VALUE OBJECTS")
	D.safe("values", function()
		add("count=" .. tostring(#D.data.values))
		local sorted = {}
		for index = 1, #D.data.values do sorted[index] = D.data.values[index] end
		table.sort(sorted, function(a, b) return a.path < b.path end)
		for _, entry in ipairs(sorted) do
			add(string.format("%-16s %s = %s", entry.class, entry.path, D.fmt(entry.value)))
		end
	end)

	head("ATTRIBUTES")
	add("count=" .. tostring(#D.data.attrs))
	for _, row in ipairs(D.data.attrs) do add(row) end

	head("TAGS")
	add("count=" .. tostring(#D.data.tags))
	for _, row in ipairs(D.data.tags) do add(row) end

	head("PLAYER GUI")
	D.safe("gui", function()
		local players = D.svc("Players")
		local player = players and D.get(players, "LocalPlayer")
		local gui = player and D.get(player, "PlayerGui")
		if gui == nil then
			add("no PlayerGui")
			return
		end
		local produced = 0
		local function walk(inst, depth)
			if produced >= 500 then return end
			local list = D.kids(inst)
			table.sort(list, function(a, b) return D.nm(a) < D.nm(b) end)
			for _, child in ipairs(list) do
				if produced >= 500 then
					add("... cap reached")
					return
				end
				produced = produced + 1
				local text = string.rep("  ", depth) .. D.nm(child) .. " [" .. D.cls(child) .. "]"
				if D.get(child, "Enabled") == false then text = text .. " enabled=false" end
				add(text)
				if depth < 4 then walk(child, depth + 1) end
			end
		end
		walk(gui, 0)
		add("nodes=" .. tostring(produced))
	end)

	head("WORKSPACE")
	D.safe("workspace", function()
		local classes, models = D.census()
		local classRows = {}
		for class, count in pairs(classes) do
			classRows[#classRows + 1] = string.format("%-30s %d", class, count)
		end
		table.sort(classRows)
		add("children by class:")
		for _, row in ipairs(classRows) do add("  " .. row) end
		table.sort(models)
		add("models with 4+ children:")
		for _, row in ipairs(models) do add("  " .. row) end
		local spawns = 0
		pcall(function()
			for _, child in ipairs(workspace:GetChildren()) do
				local class = D.cls(child)
				if class == "SpawnLocation" then
					spawns = spawns + 1
					local p = D.get(child, "Position")
					add(string.format("  spawn %s pos=%s", D.nm(child),
						p and string.format("%.1f,%.1f,%.1f", p.X, p.Y, p.Z) or "?"))
				end
			end
		end)
		add("spawns=" .. tostring(spawns))
		local names = {}
		for name, count in pairs(D.data.parts) do
			names[#names + 1] = string.format("%-40s %d", name, count)
		end
		table.sort(names)
		add("part names (top 60):")
		for index = 1, math.min(#names, 60) do add("  " .. names[index]) end
	end)

	head("KEYWORD PATHS")
	add("count=" .. tostring(#D.data.keywords))
	local keywordRows = {}
	for index = 1, #D.data.keywords do keywordRows[index] = D.data.keywords[index] end
	table.sort(keywordRows)
	for _, row in ipairs(keywordRows) do add(row) end

	head("MOVEMENT TRACE")
	local traceRows = D.trace.list(400)
	add("rows=" .. tostring(D.trace.index) .. " shown=" .. tostring(#traceRows))
	for _, row in ipairs(traceRows) do add(row) end

	head("SAMPLES")
	if #D.samples.rows == 0 then
		add("no samples yet")
	else
		for _, sample in ipairs(D.samples.rows) do
			add(string.format("-- %+.1fs  nodes=%d added=%d removed=%d",
				sample.t, sample.total, #sample.added, #sample.removed))
			for _, row in ipairs(sample.added) do add("  + " .. row) end
			for _, row in ipairs(sample.removed) do add("  - " .. row) end
		end
	end

	head("GAME LOG / ERRORS")
	add("history lines=" .. tostring(#D.deep.logLines))
	for _, row in ipairs(D.deep.logLines) do add(row) end
	if #D.deep.errors > 0 then
		add("-- script errors")
		for _, row in ipairs(D.deep.errors) do add(row) end
	end

	head("DEEP SCAN")
	for _, row in ipairs(D.deep.stats) do add(row) end

	head("TIMING / IO")
	add(string.format("window=%.1fs  now=%.1fs", D.SECONDS, D.now()))
	add(string.format("log lines=%d flushes=%d bytes=%d dropped=%d eventDropped=%d",
		D.log.total, D.log.flushes, D.log.bytes, D.log.dropped, D.log.eventsDropped))
	add(string.format("report writes=%d bytes=%d ok=%s split=%s",
		D.state.reportWrites, D.state.reportBytes, tostring(D.state.reportOk), tostring(D.state.split)))
	add(string.format("io writes=%d bytes=%d dir=%s", D.io.writes, D.io.bytes, tostring(D.io.reason)))
	for _, row in ipairs(D.io.probeLog) do add("probe " .. row) end
	add(string.format("reportBuildMs=%.0f (rewrite every %.1fs)", D.report.buildMs or 0,
		D.report.interval or D.SAMPLE_EVERY))
	add(string.format("watchdog beats=%d stalls=%d worstGap=%.2fs",
		D.alive.beats or 0, D.alive.stalls or 0, D.alive.worst or 0))
	add("stages (start order, total time):")
	for _, name in ipairs(D.stages.order) do
		add(string.format("  %-28s %.3fs", tostring(name), D.stages.times[name] or 0))
	end
	if D.stages.current ~= nil then
		add("  still in stage: " .. tostring(D.stages.current))
	end

	D.report.text = table.concat(D.report.lines, "\n") .. "\n"
	return D.report.text
end

function D.report.write()
	local t0 = D.CLOCK()
	local text = D.report.build()
	D.report.buildMs = (D.CLOCK() - t0) * 1000
	if D.report.buildMs > 1000 then
		D.log.add(string.format("report build %.0fms for %d bytes (named so a slow write is not a mystery)",
			D.report.buildMs, #text))
	end
	-- A big dump takes time to build. Give the play window the time back instead
	-- of rewriting the same megabytes every few seconds.
	local interval = D.SAMPLE_EVERY
	if D.report.buildMs > 600 then
		interval = math.max(D.SAMPLE_EVERY, (D.report.buildMs / 1000) * 3)
		if interval > (D.REPORT_MS / 1000) then interval = D.REPORT_MS / 1000 end
	end
	D.report.interval = interval
	local ok, why = D.io.saveReport(text)
	if not ok then
		if D.io.mode ~= "on" then
			return false, "files off"
		end
		D.log.add("report write failed: " .. tostring(why))
	end
	return ok, why
end

--===========================================================================
-- run
--===========================================================================

--===========================================================================
-- strings mode: read one file as text
--===========================================================================

-- The safe look at an obfuscated script. Obfuscators keep a readable loader,
-- and remote names, verbs and asset ids usually survive as plain text even when
-- the code is a VM. This mode never runs the file it reads: no loadstring, no
-- dofile, and no HttpGet.

--   _G.ZOSAMURAI_DUMP_FILE = "zosamurai/downloads/script.lua"

-- It is part of this one script on purpose: one tool to run, one file to keep.

D.strings = {
	MIN = 4,
	MAX = 200,
	MAX_BYTES = tonumber(D.setting("ZOSAMURAI_STRINGS_MAX_BYTES", 8 * 1024 * 1024)) or (8 * 1024 * 1024),
	CHUNK = 262144,
	MAX_STRINGS = 60000,
	VERBS = {
		"swing", "block", "parry", "parried", "kick", "dash", "feint", "equip",
		"attack", "hit", "damage", "dmg", "combo", "crit", "finish", "execute",
		"guard", "stun", "dodge", "buy", "purchase", "claim", "collect", "reward",
	},
	WORDS = {
		"remote", "event", "function", "bindable", "weapon", "katana", "skin",
		"shop", "yen", "soul", "money", "kill", "health", "humanoid", "hitbox",
		"hbox", "parry", "block", "swing", "attack", "damage", "sell", "price",
		"reward", "quest", "wave", "boss", "clan", "trade", "rarity", "unlock",
		"chance", "cooldown", "range", "speed", "walk", "jump", "camera", "mouse",
		"key", "input", "fire", "invoke", "trigger", "spawn", "respawn", "team",
	},
	PROTECTORS = {
		{ name = "Luraph v15+", pattern = "LPH_", note = "no verified free break on v15.x" },
		{ name = "Luraph", pattern = "lura.ph", note = "v14.7 can be unwrapped (interpreter + constants), not decompiled" },
		{ name = "PSU", pattern = "PSU", note = "version-locked tools exist (PSU 4.0/4.5 to Lua 5.1 bytecode)" },
		{ name = "MoonSec", pattern = "MoonSec", note = "MoonSec V3 has an open tool (to Lua 5.1 bytecode, then unluac)" },
		{ name = "IronBrew", pattern = "IronBrew", note = "IronBrew2 and AztupBrew have open deobfuscators" },
		{ name = "WeAreDevs", pattern = "WeAreDevs", note = "old obfuscator, static tools exist" },
		{ name = "bytecode", pattern = "\27Lua", note = "compiled Lua bytecode, not source" },
		{ name = "Luau bytecode", pattern = "LBC", note = "compiled Luau; needs a Luau decompiler" },
		{ name = "loadstring", pattern = "loadstring", note = "the loader runs a string: read that string before trusting the file" },
	},
}

function D.strings.read(path)
	if type(readfile) ~= "function" then return nil, "this executor has no readfile" end
	local ok, text = pcall(readfile, path)
	if not ok or type(text) ~= "string" then return nil, "readfile failed: " .. tostring(text) end
	if #text > D.strings.MAX_BYTES then
		return nil, string.format("file is %d bytes, over the %d byte cap (raise ZOSAMURAI_STRINGS_MAX_BYTES only if you accept the freeze)",
			#text, D.strings.MAX_BYTES)
	end
	return text
end

-- chunked: a 5 MB payload is never copied twice or expanded into one table
function D.strings.extract(text)
	local counts, order = {}, {}
	local runs = 0
	local carry = ""
	local index = 1
	local total = #text
	while index <= total do
		local body = carry .. string.sub(text, index, index + D.strings.CHUNK - 1)
		index = index + D.strings.CHUNK
		local keep = ""
		if index <= total then
			local startAt = nil
			local low = math.max(1, #body - (D.strings.MAX + 32))
			for pos = #body, low, -1 do
				local byte = string.byte(body, pos)
				if byte ~= nil and byte >= 32 and byte <= 126 then
					startAt = pos
				else
					break
				end
			end
			if startAt ~= nil then
				keep = string.sub(body, startAt)
				body = string.sub(body, 1, startAt - 1)
			end
		end
		for run in string.gmatch((string.gsub(body, "[^\32-\126]", "\n")), "[^\n]+") do
			runs = runs + 1
			if #run >= D.strings.MIN and #run <= D.strings.MAX then
				local seen = counts[run]
				if seen ~= nil then
					counts[run] = seen + 1
				elseif #order < D.strings.MAX_STRINGS then
					counts[run] = 1
					order[#order + 1] = run
				end
			end
		end
		carry = keep
	end
	if #carry >= D.strings.MIN and #carry <= D.strings.MAX then
		runs = runs + 1
		if counts[carry] ~= nil then
			counts[carry] = counts[carry] + 1
		elseif #order < D.strings.MAX_STRINGS then
			counts[carry] = 1
			order[#order + 1] = carry
		end
	end
	return counts, order, runs
end

function D.strings.classify(order, counts)
	local verbs, remotes, assets, words = {}, {}, {}, {}
	for _, value in ipairs(order) do
		local lower = string.lower(value)
		if string.match(value, "^rbxassetid://%d+$") then
			if #assets < 60 then assets[#assets + 1] = value end
		else
			local isVerb = false
			for _, verb in ipairs(D.strings.VERBS) do
				if lower == verb then
					verbs[#verbs + 1] = value
					isVerb = true
					break
				end
			end
			if not isVerb then
				if string.find(lower, "remote", 1, true) or string.find(lower, "event", 1, true)
					or string.find(lower, "bindable", 1, true) then
					if #remotes < 80 then remotes[#remotes + 1] = value end
				end
				for _, word in ipairs(D.strings.WORDS) do
					if string.find(lower, word, 1, true) then
						if #words < 200 then words[#words + 1] = value end
						break
					end
				end
			end
		end
	end
	return verbs, remotes, assets, words
end

function D.strings.basename(path)
	return string.match(tostring(path), "([^/\\]+)$") or tostring(path)
end

function D.strings.run()
	D.io.setup()
	if D.FILE == nil or D.FILE == "" then
		print("[ZoSamurai] strings mode needs _G.ZOSAMURAI_DUMP_FILE = \"path/to/script.lua\"")
		D.state.running = false
		if _G.ZoSamuraiDump then _G.ZoSamuraiDump.running = false end
		return
	end
	local text, why = D.strings.read(D.FILE)
	if text == nil then
		print("[ZoSamurai] cannot read " .. tostring(D.FILE) .. ": " .. tostring(why))
		D.state.running = false
		if _G.ZoSamuraiDump then _G.ZoSamuraiDump.running = false end
		return
	end
	local began = os.clock()
	local counts, order, runs = D.strings.extract(text)
	local verbs, remotes, assets, words = D.strings.classify(order, counts)
	local lines = {}
	local function add(row) lines[#lines + 1] = tostring(row) end
	add("# Zo Samurai string reader (part of " .. D.BUILD .. ")")
	add("# file=" .. tostring(D.FILE))
	add(string.format("# bytes=%d runs=%d kept=%d min=%d max=%d",
		#text, runs, #order, D.strings.MIN, D.strings.MAX))
	add("# read in " .. string.format("%.2fs", os.clock() - began) .. " - text only, nothing executed")
	add("")
	add("PROTECTOR")
	local found = false
	for _, entry in ipairs(D.strings.PROTECTORS) do
		if string.find(text, entry.pattern, 1, true) then
			found = true
			add(string.format("  %-16s %s", entry.name, entry.note))
		end
	end
	if not found then add("  none of the known markers; read the string list below") end
	add("")
	add("VERBS (" .. #verbs .. ")")
	for index = 1, math.min(#verbs, 40) do
		add(string.format("  %-24s x%d", verbs[index], counts[verbs[index]] or 1))
	end
	add("")
	add("REMOTE-LIKE (" .. #remotes .. ")")
	for index = 1, math.min(#remotes, 80) do
		add(string.format("  %-40s x%d", remotes[index], counts[remotes[index]] or 1))
	end
	add("")
	add("ASSET IDS (" .. #assets .. ")")
	for index = 1, math.min(#assets, 60) do add("  " .. assets[index]) end
	add("")
	add("WORD MATCHES (" .. #words .. ")")
	for index = 1, math.min(#words, 200) do
		add(string.format("  %-44s x%d", words[index], counts[words[index]] or 1))
	end
	add("")
	add("ALL KEPT STRINGS (" .. #order .. ")")
	for index = 1, math.min(#order, 400) do
		add(string.format("  %-52s x%d", order[index], counts[order[index]] or 1))
	end
	add("")
	add("WHAT A DEOBFUSCATOR CAN DO")
	add("  Luraph / MoonSec / PSU output runs its own interpreter; the original source is gone.")
	add("  Free tools recover constants, the interpreter and (per version) bytecode, not source.")
	add("  Luraph v15.x has no verified free break. Never run a downloaded script to test it.")
	local body = table.concat(lines, "\n") .. "\n"
	print(body)
	local prefix = (D.io.dir == nil or D.io.dir == "") and "" or (D.io.dir .. "/")
	local name = prefix .. "strings_" .. D.strings.basename(D.FILE) .. "_" .. D.STAMP .. ".txt"
	if D.io.mode == "on" then
		local ok, err = D.io.write(name, body)
		if ok then
			print("[ZoSamurai] written: " .. name)
		else
			print("[ZoSamurai] write failed: " .. tostring(err))
		end
	else
		print("[ZoSamurai] files off (" .. tostring(D.io.reason) .. ") - the text above is the report")
	end
	D.state.running = false
	if _G.ZoSamuraiDump then _G.ZoSamuraiDump.running = false end
end

--===========================================================================
-- background work: a job gets its own thread so no single job can hold the run
--===========================================================================

D.back = { jobs = {}, order = {}, probe = nil }

function D.back.spawnable()
	if D.back.probe ~= nil then return D.back.probe end
	D.back.probe = false
	if type(task) == "table" and type(task.spawn) == "function" then
		local flag = {}
		local ok = pcall(task.spawn, function() flag.ran = true end)
		if ok and flag.ran then D.back.probe = true end
	end
	return D.back.probe
end

function D.back.start(name, fn)
	local job = { name = name, startedAt = D.now(), done = false }
	D.back.jobs[name] = job
	D.back.order[#D.back.order + 1] = job
	local function body()
		local began = D.CLOCK()
		local ok, err = pcall(fn)
		job.done = true
		job.seconds = D.CLOCK() - began
		if ok then
			D.log.add(string.format("BACK %s done in %.2fs", name, job.seconds))
		else
			D.state.errors = (D.state.errors or 0) + 1
			D.log.add(string.format("BACK %s failed in %.2fs: %s", name, job.seconds, tostring(err)))
		end
		pcall(D.log.flush)
	end
	if D.back.spawnable() then
		local ok = pcall(task.spawn, body)
		if ok then
			D.log.add("BACK " .. name .. " started in its own thread")
			return true
		end
	end
	body()
	return false
end

function D.back.pending()
	local count = 0
	for _, job in ipairs(D.back.order) do
		if not job.done then count = count + 1 end
	end
	return count
end

function D.back.label()
	local parts = {}
	for _, job in ipairs(D.back.order) do
		if job.done then
			parts[#parts + 1] = string.format("%s=done %.2fs", job.name, job.seconds or 0)
		else
			parts[#parts + 1] = string.format("%s=running %.1fs", job.name, D.now() - job.startedAt)
		end
	end
	if #parts == 0 then return "background=none" end
	return "background=[" .. table.concat(parts, " ") .. "]"
end

function D.digest()
	local parryWindow = nil
	for window in pairs(D.parry.windows) do
		if parryWindow == nil or window < parryWindow then parryWindow = window end
	end
	parryWindow = parryWindow and string.format("%.2fs", parryWindow) or nil
	return table.concat({
		string.format("%s dump %s", D.GAME, D.BUILD),
		string.format("files=%s (%s)", D.io.mode, tostring(D.io.reason)),
		string.format("report=%s", tostring(D.io.report)),
		string.format("live=%s", tostring(D.io.live)),
		string.format("remotes=%d modules=%d calls=%d in=%d clicks=%d",
			#D.data.remotes, #D.data.modules, D.calls.count, D.incoming.count, D.clicks.count),
		string.format("combat swings=%d hpChanges=%d kills=%d deaths=%d",
			D.combat.swings, D.combat.hits, D.combat.kills, D.combat.deaths),
		string.format("money=%d skins=%d npcs=%d targeted=%d",
			D.money.changes, D.skins.changes, D.targets.npcCount, D.targets.calls),
		string.format("hooks=%s scripts=%s", D.hook.status, D.deep.mode),
		D.back.label(),
		string.format("actions parryCalls=%d attackProofs=%d keys=%d stalls=%d",
			D.actions.parries, D.actions.attackProof, D.actions.keyCount, D.alive.stalls or 0),
		string.format("parry window=%s blocks=%d ours=%d stunN=%d ping=%s",
			(parryWindow or "none"), D.parry.blocks, D.parry.ourBlocks, #D.parry.stunDurations, D.fmt(D.parry.ping)),
		string.format("code mined=%d fireSites=%d refs=%d configs=%d",
			D.code.mined, #D.code.fireSites, #D.code.refs, #D.code.configs),
		string.format("anims tracks=%d attacks=%d killable=%d",
			D.anims.count, D.anims.attacks, #(D.targets.killOrder or {})),
	}, "\n")
end

function D.executorName()
	local name, version = "unknown", ""
	if type(identifyexecutor) == "function" then
		local ok, a, b = pcall(identifyexecutor)
		if ok then
			name = tostring(a or "?")
			if b ~= nil then version = tostring(b) end
		end
	end
	if version ~= "" then return name .. " " .. version end
	return name
end

function D.finish()
	D.state.running = false
	D.hook.restore()

	D.log.add("window over, deep pass")
	D.deep.run()
	D.samples.take(true)
	D.goals.cache = nil
	D.report.write()
	D.log.add(string.format("DUMP WRITTEN: %s (%d bytes)", tostring(D.io.report), D.state.reportBytes))
	D.log.add(string.format("done: remotes=%d modules=%d calls=%d in=%d clicks=%d traces=%d",
		#D.data.remotes, #D.data.modules, D.calls.count, D.incoming.count,
		D.clicks.count, D.trace.index))
	D.log.add(string.format("combat: swings=%d hpChanges=%d kills=%d deaths=%d taken=%d popups=%d",
		D.combat.swings, D.combat.hits, D.combat.kills, D.combat.deaths,
		D.combat.taken, D.combat.popups))
	D.log.add(string.format("money: changes=%d gains=%.0f spends=%.0f",
		D.money.changes, D.money.gains, D.money.spends))
	D.log.add(string.format("skins: tools=%d assets=%d changes=%d",
		#D.skins.order, D.skins.assetCount, D.skins.changes))
	D.log.add(string.format("targets: npcs=%d targetedCalls=%d kills=%d killable=%d",
		D.targets.npcCount, D.targets.calls, D.targets.kills, #(D.targets.killOrder or {})))
	D.log.add(string.format("code: scripts=%d fireSites=%d refs=%d configs=%d hits=%d",
		D.code.mined, #D.code.fireSites, #D.code.refs, #D.code.configs, #D.code.hits))
	D.log.add(string.format("anims: tracks=%d attackTracks=%d", D.anims.count, D.anims.attacks))
	D.log.add(string.format("actions: parryCalls=%d attackProofs=%d keys=%d",
		D.actions.parries, D.actions.attackProof, D.actions.keyCount))
	D.log.add(string.format("parry: blocks=%d parryFlags=%d ours=%d results=%d stun=%d windowSeen=%d ping=%s",
		D.parry.blocks, D.parry.parries, D.parry.ourBlocks, #D.parry.results,
		#D.parry.stunDurations, #D.parry.windows, D.fmt(D.parry.ping)))
	D.log.add(string.format("watchdog: beats=%d stalls=%d worstGap=%.2fs",
		D.alive.beats or 0, D.alive.stalls or 0, D.alive.worst or 0))
	for _, name in ipairs(D.stages.order) do
		D.log.add(string.format("stage time %-24s %.3fs", tostring(name), D.stages.times[name] or 0))
	end
	D.log.flush()
	D.panel.update(true)

	if D.io.mode ~= "on" then
		print("[ZoSamurai] files are off (" .. tostring(D.io.reason) .. ") - printing the report")
		print(D.report.text)
	else
		print("[ZoSamurai] DUMP WRITTEN: " .. tostring(D.io.report))
		print("[ZoSamurai] live log: " .. tostring(D.io.live))
	end

	if type(setclipboard) == "function" then
		pcall(setclipboard, D.digest())
	end
	if type(task) == "table" and type(task.delay) == "function" then
		pcall(task.delay, 6, function() D.panel.destroy() end)
	end
end

function D.run()
	-- one script, two modes: a path in ZOSAMURAI_DUMP_FILE means strings mode
	if D.FILE ~= nil then
		D.stage("strings")
		D.safe("strings", D.strings.run)
		D.stage.done("strings")
		return
	end

	D.stage("executor")
	D.executor = D.executorName()
	D.stage.done("executor")

	D.stage("files")
	D.io.setup()
	D.stage.done("files")
	-- A loop that never yields can look like "ran but saved nothing". Prove the
	-- waits work here, and say so in the console when the executor is busy.
	local t0 = D.now()
	D.sleep(0.1)
	if D.now() - t0 < 0.05 then
		print("[ZoSamurai] WARNING: task.wait is not yielding, the window may run at once")
	end

	print(string.format("[ZoSamurai] %s  executor=%s", D.BUILD, tostring(D.executor)))
	print(string.format("[ZoSamurai] files=%s (%s)", D.io.mode, tostring(D.io.reason)))
	if D.io.mode == "on" then
		print("[ZoSamurai] report: " .. tostring(D.io.report))
		print("[ZoSamurai] live:   " .. tostring(D.io.live))
		print("[ZoSamurai] events: " .. tostring(D.io.events))
	end
	for _, row in ipairs(D.io.probeLog) do
		print("[ZoSamurai] probe " .. row)
	end

	D.stage("panel")
	D.panel.build()
	D.panel.update()
	D.stage.done("panel")

	-- the watchdog keeps the panel and the live log moving while a stage works
	D.alive.start()

	D.stage("log header")
	D.log.header()
	D.stage.done("log header")

	D.stage.run("hooks (namecall)", D.hook.install)
	D.stage.run("log service", D.deep.logsConnect)
	D.stage.run("input", D.clicks.connect)
	D.stage.run("combat players", D.combat.connectPlayers)
	D.stage.run("popups", D.combat.watchPopups)
	D.stage.run("money", D.money.connect)
	D.stage.run("skins", D.skins.connect)
	D.stage.run("targets", D.targets.scan)
	D.frame()

	if D.SWEEP then
		if D.back.spawnable() then
			-- own thread: the sweep yields, the run goes on, the report picks the
			-- results up on its next write. A slow node can never hold the window.
			D.stage("sweep (background)")
			D.back.start("sweep", D.sweep.run)
			D.stage.done("sweep (background)")
		else
			D.stage("sweep")
			D.safe("sweep", D.sweep.run)
			D.stage.done("sweep")
		end
	else
		D.log.add("sweep skipped (ZOSAMURAI_DUMP_SWEEP = false)")
	end
	D.frame()

	D.stage("hooks (methods)")
	D.safe("hooks.function", D.hook.hookFunctions)
	D.stage.done("hooks (methods)")
	D.frame()

	D.stage("first sample")
	D.samples.take(true)
	D.stage.done("first sample")

	D.stage("baseline report")
	D.report.write()
	D.log.add("baseline report written")
	D.log.flush()
	D.stage.done("baseline report")
	D.panel.setStatus("LOGGING")

	local lastState = -10
	local lastReport = D.now() - D.SAMPLE_EVERY
	local lastPanel = -10
	local lastHook = D.now()
	local consecutiveErrors = 0
	while D.state.running and D.now() < D.SECONDS do
		D.sleep(0.15)
		if not D.state.running then break end
		local errorsBefore = D.state.errors
		if D.state.errors == nil then D.state.errors = 0 end
		D.safe("trace", D.trace.sample)
		D.safe("anims", D.anims.sample)
		D.safe("combat", D.combat.sample)
		D.safe("money", D.money.sample)
		D.safe("skins", D.skins.sample)
		D.safe("targets", D.targets.sample)
		D.safe("parry", D.parry.scan)
		if D.now() - lastState >= 1 then
			lastState = D.now()
			D.safe("state sample", D.samples.state)
		end
		D.safe("tree sample", D.samples.take)
		if D.now() - lastPanel >= 0.5 then
			lastPanel = D.now()
			-- a background job shows on the panel: "stuck" must never be silent
			if D.stages.current == nil and D.back.pending() > 0 then
				D.panel.setStatus(">> " .. D.back.label())
			end
			D.panel.update()
		end
		-- remotes that appear while you play get hooked without another run
		if D.now() - lastHook >= 2 then
			lastHook = D.now()
			pcall(D.hook.hookFunctions)
		end
		D.log.flush()
		if D.now() - lastReport >= (D.report.interval or D.SAMPLE_EVERY) then
			lastReport = D.now()
			D.report.write()
		end
		if errorsBefore ~= nil and D.state.errors > errorsBefore then
			consecutiveErrors = consecutiveErrors + 1
			if consecutiveErrors >= 5 then
				D.log.add("too many errors, ending the window early to keep the files")
				break
			end
		else
			consecutiveErrors = 0
		end
	end

	D.safe("finish", D.finish)
	if not D.state.reportOk then
		-- last resort: one small file the user can find, even if the big write failed
		D.io.write("zosamurai_dump_fallback.txt", D.report.text or D.digest())
	end
end

D.Stop = function()
	D.state.running = false
	D.hook.restore()
	D.panel.destroy()
	if _G.ZoSamuraiDump then _G.ZoSamuraiDump.running = false end
	print("[ZoSamurai] stopped at stage=" .. tostring(D.stages.current) .. " after " .. string.format("%.1fs", D.now()))
end

_G.ZoSamuraiDump = { running = true, Stop = D.Stop, dumper = D }
-- published before the run so a crash can still be inspected from the console:
-- _G.ZoSamuraiDump.dumper.io / .report.text

local ok, err = xpcall(D.run, function(message)
	local text = tostring(message)
	if type(debug) == "table" and type(debug.traceback) == "function" then
		local okTrace, trace = pcall(debug.traceback, text)
		if okTrace and trace then return trace end
	end
	return text
end)

if not ok then
	D.state.running = false
	pcall(D.hook.restore)
	pcall(D.panel.destroy)
	print("[ZoSamurai] RUN FAILED: " .. tostring(err))
	if D.io and D.io.mode == "on" then
		pcall(D.report.write)
	else
		print("[ZoSamurai] files=off: " .. tostring(D.io and D.io.reason))
		pcall(function() print(D.digest()) end)
	end
end
