--[[
	FRONTLINES Deep Dumper
	Standalone. No loadstring, no UI library, no require chain.
	Run it in the executor while you are alive in a match.

	Why this one is built differently from a normal remote logger:
	- Hooks __namecall AND __index, but only when asked to. Games that cache
	  `remote.FireServer` and call it with a dot bypass __namecall completely, so
	  the __index wrapper is the only way to see those calls - it is also the
	  thing a net-string anti-cheat kicks for, so it defaults to off.
	- Decodes buffer arguments to hex. Frontlines-era games send packed buffers
	  instead of readable arguments, and a buffer is invisible in a normal dump.
	- Hooks every remote it can find before the timed window, not after, so a
	  tree output cap cannot hide the interesting ones.
	- Records Tool.Activated (the generic "weapon fired" signal) and every click
	  with camera/mouse/raycast, then correlates them with outgoing calls.
	- Reports which remotes actually have listeners via getconnections, so you
	  can tell a dead remote from a live one.

	Output:
	  frontlines/dumps/Frontlines_deepdump_<timestamp>.txt
	  frontlines/dumps/Frontlines_live_<timestamp>.log
	    written while you play: millisecond timestamps, batched appendfile
	    (0.2s) or a full rewrite every 2s, plus a 20 Hz movement trace in
	    the report. Timestamp includes milliseconds, so runs never collide.

	A small panel stays at the top of the screen for the whole run: it shows
	that logging is on, the live counters and the file being written.

	Length: _G.FRONTLINES_DUMP_SECONDS = 45
	Skip the wait-for-spawn: _G.FRONTLINES_DUMP_NOWAIT = true
	Disable the __index wrapper: _G.FRONTLINES_DUMP_NO_INDEX = true

	Hooks are OFF by default. Hooking the game metatable is the one thing in here
	the game can kick for ("net string tampering; client tick desync", error 267),
	and in every real run they captured 0 calls anyway. Opt in only if you can
	afford the kick: _G.FRONTLINES_DUMP_HOOKS = true

	Direct calls: the dumper does not only watch the hooks, it calls the remotes
	itself. Every remote the sweep finds gets FireServer/InvokeServer with the
	argument shapes a shooter needs, one call at a time, and the report says what
	the server did back (return value, error, event pushed back, hp/pos/score move).
	  _G.FRONTLINES_DIRECT = "off"       -- "off" | "light" | "full" | "all"  (off by default: the direct caller sends invented payloads, which can trip error 267)
	  _G.FRONTLINES_DIRECT_CALLS = 120    -- total call budget
	  _G.FRONTLINES_DIRECT_PER_REMOTE = 8 -- argument shapes per remote
	  _G.FRONTLINES_DIRECT_GAP = 0.2      -- seconds between calls
	  _G.FRONTLINES_DIRECT_SETTLE = 0.12  -- seconds to wait for a server reaction
	  _G.FRONTLINES_DIRECT_TIMEOUT = 2    -- InvokeServer that never returns
	"all" also replays the captured packet payloads back into their own remote.

	v3.3: the render tick no longer writes to disk. appendfile yields in Solara,
	so one append inside the frame stalled it: the 11:56 run logged flush max
	5942 ms, visuals 158 ms average and 1425% of the frame, and the aim ran late
	by the same time (the crosshair jump). Every append now runs on a worker
	thread, the aim log snapshots its queue the way the live log does, and the
	anti-flip target lock is actually assigned (it was read but never set, so the
	pick still hopped 95 -> 34 studs in 200 ms).

	v3.3 also fixes the click ray: the old RaycastParams test was
	type(...) == "function", which is never true in Roblox (type says "table"),
	so the ray never ran and every SHOT AUDIT row read onBody=no. It runs now and
	excludes the first-person viewmodel, which used to swallow the first four hits.

	v3.2: a report is always written. Every section is built inside its own
	pcall, so one bad line costs that section instead of the whole file (00:29
	lost an entire report to one boolean passed to %s), and if the builder itself
	fails the live log is saved as a fallback report. The live writer also takes
	its batch out of the queue before appending: a yielding appendfile plus a
	second flush re-sent the same eleven lines twelve times.

	New sections: RUN HEALTH (automatic diagnosis), SHOT AUDIT (every click and
	whether a kill/score change followed - non-lethal hits are unobservable on
	this client's stub rig), AIM TIMELINE (convergence per hold), TEAM
	SPLIT (appearance signatures and the per-body table), FRAME BUDGET (what this
	script costs per frame) and PACKET SLOTS (live server-position tracks).

	v3.6 adds EXECUTOR / AGENT, second in the report: whether this executor has
	run_on_actor or run_on_thread (the only way into the game's Actor, where
	sol_teams, soldier_models and append_exe_set live), what its file and UI
	helpers are, and the agent's live attributes (state, heartbeat age, my team,
	silent aim state, hits). One line at the end gives the verdict.

	v3.7 fixes that probe. It read _G[<name>], and in Solara _G is the game's
	table, so every helper reported "no" while the same script wrote its report
	with appendfile. The probe now reads the bare globals (plus getgenv when it
	exists) and also reports debug.getupvalue(s). v3.7 also prints the game's own
	marker per body and lets it win over appearance in TEAM SPLIT: the 14:05 run
	showed four bodies carrying friendly_marker while every other signal was dead.

	v4.0 answers the three questions v3.x left open, and answers them with a test
	instead of a guess. One run is enough to set the hub:
	  CLICK TEST    fires the equipped tool once per method (mouse1click,
	                mouse1press, VirtualInputManager, VirtualUser,
	                Tool:Activate) and keeps the one that made Tool.Activated,
	                an ammo value move, or a shot remote fire.
	                _G.FRONTLINES_DUMP_CLICK_TEST = false turns it off.
	  GUN ANATOMY   every tool value, plus the game's own Activated/Equipped
	                handlers with their upvalue strings: the shoot remote is
	                usually a string upvalue of the tool handler.
	  TEAM SCORE    every child name, attribute and tag per body, scored against
	                the game's own friendly_marker/enemy_gui labels, so a team
	                rule is proven with numbers, not guessed.
	  SOURCE HUNT   the client's decompiled code, searched for FireServer call
	                sites, team tests, damage and spread code, printed as
	                script:line. This is the payload the server accepted.
	  AIM GEOMETRY  the part to aim at per body, and whether the ray from the
	                camera reaches it or hits a wall first.
	  FINAL VERDICT one block at the top: what fires, what the rule is, where to
	                aim, and what to do next in the hub.
	_G.FRONTLINES_DUMP_DEEPER = false turns the whole v4.0 block off.

	Deep scan: the report also saves the client's own scripts (decompiled when the
	executor can), every config value and attribute, the weapon-shaped tables and
	constant strings found in getgc, the instances the tree cannot see, and the
	client log + script errors. Budgeted, so the game never freezes for it.
	  _G.FRONTLINES_DEEP = true           -- false disables the whole deep pass
	  _G.FRONTLINES_DEEP_SCRIPTS = 80     -- max script files saved
	  _G.FRONTLINES_DEEP_SOURCE = 400000  -- skip decompiled source above this size
	  _G.FRONTLINES_DEEP_SCRIPT_MS = 3000 -- budget: scripts + value/attribute scan
	  _G.FRONTLINES_DEEP_GC_MS = 1500     -- budget: getgc heap scan
	  _G.FRONTLINES_DEEP_GC_MAX = 40000   -- max heap objects inspected
]]--

-- Printed before anything else: if the executor never shows this line, the
-- script did not compile there, and the loader (frontlines_dump_load.lua) is
-- the tool that reports the compile error.
print("[Frontlines Dump] v4.0 start: building the panel, this takes a moment")

if _G.FrontlinesDeepDump and _G.FrontlinesDeepDump.Stop then
	pcall(_G.FrontlinesDeepDump.Stop)
end

-- A previous run may have left its panel behind. The old test read the
-- LocalPlayer global here, which is nil this early: the PlayerGui copy survived
-- every second run. Look in gethui first (where the panel prefers to live), then
-- CoreGui, then PlayerGui through Players.
pcall(function()
	local parents = {}
	local okHui, hui = pcall(function() return gethui and gethui() end)
	if okHui and hui then parents[#parents + 1] = hui end
	local okCore, core = pcall(function() return game:GetService("CoreGui") end)
	if okCore and core then parents[#parents + 1] = core end
	local okPlayer, player = pcall(function() return game:GetService("Players").LocalPlayer end)
	if okPlayer and player then
		local gui = player:FindFirstChild("PlayerGui")
		if gui then parents[#parents + 1] = gui end
	end
	for _, parent in ipairs(parents) do
		local old = parent:FindFirstChild("FrontlinesDumpNotice")
		if old then old:Destroy() end
	end
end)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera
local BUILD = "frontlines v4.0 (click test, tool/remote anatomy, scored team signals, source hunt)"

local function service(name)
	local ok, value = pcall(function() return game:GetService(name) end)
	if ok then return value end
	return nil
end
local DURATION = tonumber(_G.FRONTLINES_DUMP_SECONDS) or 30
if DURATION < 5 then DURATION = 5 end
if DURATION > 180 then DURATION = 180 end

-- Metamethod hooks are opt-in: they are what the 267 kick reacts to, and they
-- recorded 0 calls in every real Frontlines run (see DIRECT CALLS for the path
-- that actually works). Read inline, so this adds no chunk-level local.

local START = os.clock()
local function nowElapsed()
	return os.clock() - START
end

local function timestamp()
	local ok, value = pcall(os.date, "%Y%m%d_%H%M%S")
	if ok and value then
		-- Millisecond suffix: two runs in the same second never collide.
		return string.format("%s_%03d", value, math.floor((os.clock() % 1) * 1000))
	end
	return tostring(math.floor(os.time()))
end

-- Server clock: the packets are timestamped by the server, the log by the
-- client. Recording both makes the two comparable to the millisecond.
local function serverNow()
	local ok, value = pcall(function() return workspace:GetServerTimeNow() end)
	if ok then return value end
	return nil
end

-- Frame-level movement/aim trace plus input state. A ring buffer, so a long
-- run cannot grow memory without bound.
local TRACE = {
	max = math.max(50, math.min(tonumber(_G.FRONTLINES_DUMP_TRACE) or 1500, 50000)),
	hz = math.max(1, math.min(tonumber(_G.FRONTLINES_DUMP_TRACE_HZ) or 20, 60)),
	list = {}, seq = 0, last = -1, frames = 0,
	keys = {}, mouseX = 0, mouseY = 0, lastPos = nil, lastSpeed = 0,
	maxSpeed = 0, maxHeight = 0, teleports = 0, serverStart = nil, serverEnd = nil,
	-- Sampling window: opened after the wait-for-spawn, so anything that starts
	-- before it (the direct caller) budgets from the real window start.
	windowStarted = false, windowStart = 0,
}

local DUMP_DIR = "frontlines/dumps"
local STAMP = timestamp()
local REPORT_NAME = "Frontlines_deepdump_" .. STAMP .. ".txt"
local LIVE_NAME = "Frontlines_live_" .. STAMP .. ".log"
local REPORT_PATH = nil
local LIVE_PATH = nil
local fileStatus = "off (executor has no writefile)"

local canWrite = type(writefile) == "function"
local canAppend = type(appendfile) == "function"
local liveLines = {}
local lastLiveFlush = -100
local noticeInfo = "not built"
local PACKET_LIMIT = tonumber(_G.FRONTLINES_DUMP_PACKETS) or 400
local PACKET_PATH = nil
local packetLines = {}
-- Streamed packet capture: full payloads for the whole run, batched to disk,
-- so the 400-packet report sample is no longer the only record.
local PACKET_IO = {
	queue = {}, writes = 0, bytes = 0, dropped = 0, lost = 0, skipped = 0,
	queued = 0, rows = 0, last = -100, failed = false,
	seen = 0, first = nil, lastSeen = nil, lastWritten = nil,
}

-- Executors sandbox writefile to their own workspace folder. Ask the executor
-- where that is so "where is the log?" has a real answer.
local WORKSPACE_ROOT = nil
pcall(function()
	if type(getworkspace) == "function" then WORKSPACE_ROOT = getworkspace() end
	if not WORKSPACE_ROOT and type(getworkspacefolder) == "function" then WORKSPACE_ROOT = getworkspacefolder() end
end)

local function diskPath(relative)
	if not relative then return "?" end
	local root = tostring(WORKSPACE_ROOT or "")
	if root ~= "" then return root .. "/" .. relative end
	return relative
end

local function warnLine(text)
	if type(warn) == "function" then warn(text) else print(text) end
end

-- Not every executor can create subfolders, and a failed makefolder makes a
-- path write fail silently. Probe the paths in order and use the first one that
-- actually accepts a write: frontlines/dumps -> frontlines -> workspace root.
local function pickOutput()
	if not canWrite then return end
	if type(makefolder) == "function" then
		pcall(makefolder, "frontlines")
		pcall(makefolder, DUMP_DIR)
	end
	for _, dir in ipairs({ DUMP_DIR, "frontlines", "" }) do
		local prefix = dir ~= "" and (dir .. "/") or ""
		local probePath = prefix .. LIVE_NAME
		local ok, result = pcall(writefile, probePath, "")
		if ok and result ~= false and type(readfile) == "function" then
			-- Verify instead of trusting a no-op writefile stub.
			local okRead, content = pcall(readfile, probePath)
			if not okRead or content ~= "" then ok = false end
		end
		if ok and result ~= false then
			REPORT_PATH = prefix .. REPORT_NAME
			LIVE_PATH = prefix .. LIVE_NAME
			PACKET_PATH = prefix .. "Frontlines_packets_" .. STAMP .. ".txt"
			fileStatus = "on (" .. (dir ~= "" and dir or "workspace root") .. ")"
			return
		end
	end
	fileStatus = "off (writefile exists but no path is writable)"
end
pickOutput()

local function writeFile(path, text)
	if not canWrite or not path then return false end
	local ok = pcall(writefile, path, text)
	if not ok then warnLine("[Frontlines Dump] write failed: " .. tostring(path)) end
	return ok
end

-- The .log has to grow while you play, not only when the dump ends. Lines are
-- batched into one appendfile per flush window instead of one call per line:
-- a 60 Hz packet stream plus per-frame trace used to mean ~100 writes a second.
local IO = {
	queue = {}, writes = 0, bytes = 0, ms = 0, dropped = 0, lastFlush = 0,
	dupes = 0, flushing = false, trimmed = 0,
	flushEvery = tonumber(_G.FRONTLINES_DUMP_FLUSH) or 0.2,
	cap = math.max(10, math.min(tonumber(_G.FRONTLINES_DUMP_FLUSH_LINES) or 2000, 100000)),
}
if IO.flushEvery < 0 then IO.flushEvery = 0 end
if IO.flushEvery > 2 then IO.flushEvery = 2 end

-- appendfile YIELDS in Solara. A write issued from the render tick therefore
-- stalls the frame for the length of the disk call: the 11:56 run logged flush
-- max 5942 ms and visuals 158 ms average (1425% of the frame), and the aim ran
-- late by that same time - that is the crosshair jump the user sees. Every
-- append now goes to a worker thread; the tick only hands over a string.
function IO.append(sink, path, text)
	if type(appendfile) ~= "function" then return false end
	if sink.sealed then return false end
	sink.pending = (sink.pending or "") .. text
	if #sink.pending > 2000000 then
		-- A dead disk must not grow without bound: keep the newest half.
		sink.pending = string.sub(sink.pending, -1000000)
		sink.dropped = (sink.dropped or 0) + 1
	end
	if sink.writing then return true end
	sink.writing = true
	local function worker()
		while true do
			local chunk = sink.pending or ""
			sink.pending = ""
			if #chunk > 0 and not sink.sealed then
				if not pcall(appendfile, path, chunk) then sink.failed = true end
			end
			if sink.sealed or sink.pending == "" then break end
			-- Yield between chunks: a multi-megabyte packet drain must not become
			-- one long stall of its own.
			pcall(task.wait, 0)
		end
		sink.writing = false
	end
	local ok = pcall(function()
		if type(task) == "table" and type(task.spawn) == "function" then
			task.spawn(worker)
		else
			worker()
		end
	end)
	if not ok then sink.writing = false return false end
	return true
end

local function flushLive(force)
	if not canWrite or not LIVE_PATH then return end
	local now = nowElapsed()
	if canAppend then
		if #IO.queue == 0 then return end
		if IO.flushing then return end
		if not force and (now - IO.lastFlush) < IO.flushEvery then return end
		IO.lastFlush = now
		-- Take the batch OUT of the queue before the write. appendfile yields in
		-- Solara, and a flush from the render tick that ran while it was yielded
		-- saw the same queue and appended it again: the 00:29 log contains one
		-- eleven-line batch twelve times. Clearing first makes a flush one-shot
		-- no matter who calls it; IO.flushing stops the re-entry outright.
		local batch = IO.queue
		IO.queue = {}
		local text = table.concat(batch, "\n") .. "\n"
		local started = os.clock()
		IO.flushing = true
		IO.append(IO, LIVE_PATH, text)
		IO.flushing = false
		IO.ms = IO.ms + (os.clock() - started) * 1000
		IO.writes = IO.writes + 1
		IO.bytes = IO.bytes + #text
		if IO.failed then
			-- Every line is already in liveLines, so the rewrite path carries
			-- them; only the append channel is lost.
			canAppend = false
		end
		return
	end
	-- No appendfile: rewrite the whole file, but not more than every 2s.
	if not force and (now - lastLiveFlush < 2) then return end
	lastLiveFlush = now
	local started = os.clock()
	local ok = pcall(writefile, LIVE_PATH, table.concat(liveLines, "\n") .. "\n")
	IO.ms = IO.ms + (os.clock() - started) * 1000
	if ok then
		IO.writes = IO.writes + 1
		IO.bytes = IO.bytes + #table.concat(liveLines, "\n") + 1
	end
	-- liveLines is the source of truth for the rewrite path; the batch queue is
	-- only for appendfile, so it must not grow when appendfile is unavailable.
	IO.queue = {}
end

-- Packet rows go to their own file as they arrive; the report only embeds a
-- sample. Without appendfile the run falls back to the old bounded sample.
local function flushPackets(force)
	if not PACKET_PATH or not canAppend or PACKET_IO.failed then return end
	if #PACKET_IO.queue == 0 then return end
	if PACKET_IO.flushing then return end
	local now = nowElapsed()
	if not force and (now - PACKET_IO.last) < 0.25 then return end
	PACKET_IO.last = now
	-- Same snapshot rule as the live writer: appendfile yields, and a second
	-- flush must never see this batch again.
	local batch = PACKET_IO.queue
	PACKET_IO.queue = {}
	local count = #batch
	local text = table.concat(batch, "\n") .. "\n"
	PACKET_IO.flushing = true
	IO.append(PACKET_IO, PACKET_PATH, text)
	PACKET_IO.flushing = false
	if not PACKET_IO.failed then
		PACKET_IO.writes = PACKET_IO.writes + 1
		PACKET_IO.bytes = PACKET_IO.bytes + #text
		PACKET_IO.rows = PACKET_IO.rows + count
		PACKET_IO.lastWritten = now
		PACKET_IO.queue = {}
	else
		PACKET_IO.failed = true
		PACKET_IO.lost = PACKET_IO.lost + count
		PACKET_IO.queue = {}
	end
end

local function live(line)
	local text = string.format("%9.3fs %s", nowElapsed(), line)
	-- A signal that fires twice inside one frame used to put the same stamped
	-- line in the file twice. Identical millisecond + identical text is never
	-- wanted, so it is counted and dropped instead.
	if text == liveLines[#liveLines] then
		IO.dupes = IO.dupes + 1
		return
	end
	if _G.FRONTLINES_DUMP_QUIET ~= true then print("[Frontlines Dump] " .. text) end
	liveLines[#liveLines + 1] = text
	if #liveLines > 60000 then
		-- Drop 2000 at once. table.remove(liveLines, 1) per line is O(n) on the
		-- render thread, which is a lag bomb in a long run; one copy per 2000
		-- lines costs nothing and keeps the newest 58000.
		local keep = {}
		for index = 2001, #liveLines do keep[#keep + 1] = liveLines[index] end
		liveLines = keep
		IO.trimmed = IO.trimmed + 2000
	end
	IO.queue[#IO.queue + 1] = text
	if #IO.queue > IO.cap then
		-- Keep the newest lines and count the loss instead of stalling the game.
		local drop = #IO.queue - IO.cap
		IO.dropped = IO.dropped + drop
		for _ = 1, drop do table.remove(IO.queue, 1) end
	end
	flushLive()
end

--===========================================================================
-- PACKET DECODE (enemy positions from the incoming state stream)
--===========================================================================
-- Frontlines sends every player's position 60 times a second as records:
--   01 64 <poseA> <poseB> 05 <f32 x><f32 y><f32 z> <8 state bytes>
-- This scans each captured payload for those records and writes a readable
-- timeline, so the report alone carries enemy movement instead of raw hex.
local PKT = { rows = {}, pos = {}, seq = 0, cap = 4000, lastLog = -100, localPos = nil, players = 0, slots = {}, slotCount = 0 }

-- Payload shapes: PKT.decode understands the two layouts we reverse-engineered.
-- This is the safety net for a third one: every payload is bucketed by length +
-- first bytes, so a stream we have not decoded still gets documented with a
-- sample instead of appearing as "some binary".
PKT.shapes = { order = {}, byKey = {}, count = 0, capped = false, max = 64 }

-- The network callback must stay O(1). Hex, decode, the shape histogram and the
-- disk row all happen in PKT.drain() on the main loop instead of inside the
-- incoming-event handler: doing that work at 60 Hz is what stalls the client
-- thread and triggers the "client tick desync" kick (error 267).
PKT.pending = { list = {}, head = 1, count = 0, dropped = 0, cap = 4000 }
PKT.paths = setmetatable({}, { __mode = "k" })

function PKT.queue(path, payload)
	local queue = PKT.pending
	if queue.count >= queue.cap then
		queue.list[queue.head] = nil
		queue.head = queue.head + 1
		queue.count = queue.count - 1
		queue.dropped = queue.dropped + 1
		PACKET_IO.dropped = PACKET_IO.dropped + 1
	end
	queue.list[queue.head + queue.count] = { path = path, payload = payload, when = nowElapsed() }
	queue.count = queue.count + 1
	PACKET_IO.seen = PACKET_IO.seen + 1
	PACKET_IO.lastSeen = PACKET_IO.lastSeen or nowElapsed()
	PACKET_IO.first = PACKET_IO.first or PACKET_IO.lastSeen
end

function PKT.readFloat(text, index)
	-- Little-endian IEEE-754 single, decoded by hand: executors differ on
	-- string.unpack, and this runs on every captured packet.
	local b1, b2, b3, b4 = string.byte(text, index, index + 3)
	if not b4 then return nil end
	-- The .0 forces float math: some Lua builds use 32-bit integers and would
	-- wrap the sign bit.
	local bits = b1 + b2 * 256.0 + b3 * 65536.0 + b4 * 16777216.0
	local sign = 1
	if bits >= 2147483648.0 then
		sign = -1
		bits = bits - 2147483648.0
	end
	local exponent = math.floor(bits / 8388608)
	local mantissa = bits - exponent * 8388608
	if exponent == 0 then return sign * (mantissa / 8388608) * 2 ^ -126 end
	if exponent == 255 then return nil end
	return sign * (1 + mantissa / 8388608) * 2 ^ (exponent - 127)
end

-- Live enemy positions from the state stream. In this game Player.Character is
-- a 1x1x1 stub rig (one invisible HumanoidRootPart, no Head, no body), so a
-- character ESP draws on nothing and a character aimbot aims at a staging part
-- parked ~1000 studs under the map. The server stream is the only place the
-- real enemy positions reach the client, so the ESP boxes and the aim target
-- come from here.
--
-- This is the fallback feed now: ESP and aim use the Workspace soldier bodies
-- when they exist. The payload carries no identity, only positions, so each
-- record is matched to the closest known slot. Records arrive 10-30x/s and a
-- player moves a few studs at most between packets, so a 12-stud gate keeps one
-- slot per body without merging two neighbours.
function PKT.track(x, y, z, when)
	local slots = PKT.slots
	-- Pruning lives here, not in the render loop: with bodies present the packet
	-- markers are not drawn, but every slot still costs a scan per record, so an
	-- unpruned table grows for the whole match and the tracker gets slower by
	-- the minute.
	when = when or nowElapsed()
	if not PKT.prunedAt or when - PKT.prunedAt > 1 then
		PKT.prunedAt = when
		for id, state in pairs(slots) do
			if when - state.seen > 2 then slots[id] = nil end
		end
	end
	local best, bestDistance = nil, 12
	local packet = PKT.packetId or 0
	for id, state in pairs(slots) do
		-- One slot per record per packet: two bodies 5 studs apart would
		-- otherwise both feed the same slot and one of them never gets a box.
		if state.packet ~= packet then
			local dx, dy, dz = x - state.x, y - state.y, z - state.z
			local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
			if distance < bestDistance then best, bestDistance = id, distance end
		end
	end
	local state = best and slots[best] or nil
	when = when or nowElapsed()
	if not state then
		PKT.slotCount = PKT.slotCount + 1
		state = { id = PKT.slotCount, x = x, y = y, z = z, seen = when, hits = 0,
			lx = x, ly = y, lz = z, lt = when, speed = 0 }
		slots[state.id] = state
	else
		-- Speed from consecutive records, smoothed: one packet gap can produce a
		-- huge single-frame estimate, and a slot that really teleports keeps a
		-- high average. This is what tells a live track from a stale match.
		local dt = when - (state.lt or when)
		if dt > 0.001 then
			local dx, dy, dz = x - (state.lx or x), y - (state.ly or y), z - (state.lz or z)
			local speed = math.sqrt(dx * dx + dy * dy + dz * dz) / dt
			state.speed = (state.speed or speed) * 0.6 + speed * 0.4
		end
		-- state.lt must ADVANCE. Assigning it to itself measured every delta
		-- from slot creation, so speed decayed toward 0 on a moving player.
		state.lx, state.ly, state.lz, state.lt = state.x, state.y, state.z, when
		state.x, state.y, state.z = x, y, z
	end
	state.seen = when
	state.hits = state.hits + 1
	state.packet = packet
	return state
end

function PKT.decode(payload, when)
	local length = #payload
	if length < 25 then return end
	PKT.packetId = (PKT.packetId or 0) + 1
	local found, localText = 0, nil
	local index = 1
	while index <= length - 16 do
		local first, second = string.byte(payload, index, index + 1)
		if first == 1 and second == 100 then
			local x = PKT.readFloat(payload, index + 5)
			local y = PKT.readFloat(payload, index + 9)
			local z = PKT.readFloat(payload, index + 13)
			if x and y and z then
				found = found + 1
				if found == 1 then localText = string.format("%.1f,%.1f,%.1f", x, y, z) end
				if found <= 24 then PKT.track(x, y, z, when) end
				if found <= 12 then
					local bestName, bestDistance = "?", 8
					for name, cached in pairs(PKT.pos) do
						local dx, dy, dz = x - cached[1], y - cached[2], z - cached[3]
						local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
						if distance < bestDistance then bestName, bestDistance = name, distance end
					end
					PKT.seq = PKT.seq + 1
					PKT.rows[((PKT.seq - 1) % PKT.cap) + 1] = string.format(
						"%.3f %s pos=%.1f,%.1f,%.1f pose=%s/%s", when, bestName, x, y, z,
						tostring(string.byte(payload, index + 2)), tostring(string.byte(payload, index + 3)))
				end
				index = index + 25
			else
				index = index + 1
			end
		else
			index = index + 1
		end
	end
	if found > 0 then
		PKT.players = math.max(PKT.players, found)
		if localText then PKT.localPos = localText end
		if when - PKT.lastLog >= 1 then
			PKT.lastLog = when
			live(string.format("PKT records=%d local=%s", found, tostring(localText)))
		end
	end
end

--===========================================================================
-- VALUE FORMATTING
--===========================================================================
local function typeName(value)
	if type(typeof) == "function" then
		local ok, result = pcall(typeof, value)
		if ok and result then return result end
	end
	return type(value)
end

local function fullName(instance)
	local ok, name = pcall(function() return instance:GetFullName() end)
	if ok and name then return name end
	return tostring(instance)
end

local function xyz(value)
	return value.X or value.x or 0, value.Y or value.y or 0, value.Z or value.z or 0
end

local function bufferHex(value, limit)
	limit = limit or 48
	if type(buffer) ~= "table" or type(buffer.readu8) ~= "function" or type(buffer.len) ~= "function" then
		return "buffer"
	end
	local okLen, length = pcall(buffer.len, value)
	if not okLen or type(length) ~= "number" then return "buffer" end
	local bytes = {}
	for index = 0, math.min(length, limit) - 1 do
		local okByte, byte = pcall(buffer.readu8, value, index)
		bytes[#bytes + 1] = okByte and string.format("%02x", math.floor(tonumber(byte) or 0) % 256) or "??"
	end
	return string.format("buffer[%d](%s%s)", length, table.concat(bytes, " "), length > limit and " ..." or "")
end

local function stringBytes(value, limit)
	local parts = {}
	for index = 1, math.min(#value, limit or 40) do
		parts[#parts + 1] = string.format("%02X", string.byte(value, index))
	end
	local text = table.concat(parts, " ")
	if #value > (limit or 40) then text = text .. " ..." end
	return text
end

-- Needs stringBytes (defined above), so it lives here and not in the PKT block.
function PKT.shapeOf(payload)
	local length = #payload
	if length == 0 then return end
	local shapes = PKT.shapes
	shapes.count = shapes.count + 1
	local key = length .. "|" .. stringBytes(payload, math.min(length, 10))
	local bucket = shapes.byKey[key]
	if not bucket then
		if #shapes.order >= shapes.max then
			shapes.capped = true
			return
		end
		bucket = {
			length = length, count = 0, records = 0, scanned = 0,
			sample = stringBytes(payload, math.min(length, 40)),
			first = nowElapsed(), last = nowElapsed(),
		}
		shapes.byKey[key] = bucket
		shapes.order[#shapes.order + 1] = bucket
	end
	bucket.count = bucket.count + 1
	bucket.last = nowElapsed()
	-- Count 01 64 position records for the first few packets of a shape, then
	-- stop paying for it: records/count is what matters, not 60 Hz precision.
	if bucket.scanned < 20 then
		bucket.scanned = bucket.scanned + 1
		local found = 0
		pcall(function()
			local index = 1
			while index <= length - 1 do
				if string.byte(payload, index) == 1 and string.byte(payload, index + 1) == 100 then
					found = found + 1
					index = index + 25
				else
					index = index + 1
				end
			end
		end)
		bucket.records = bucket.records + found
	end
end

function PKT.drain(limit)
	local done = 0
	local queue = PKT.pending
	if queue.count == 0 then return 0 end
	local serverTime = serverNow() or -1
	while queue.count > 0 and done < (limit or 400) do
		local item = queue.list[queue.head]
		queue.list[queue.head] = nil
		queue.head = queue.head + 1
		queue.count = queue.count - 1
		if item then
			local payload = item.payload
			local row = string.format("%.3f\t%s\t%d\t%s\t%.3f", item.when, item.path, #payload,
				stringBytes(payload, #payload), serverTime)
			pcall(PKT.decode, payload, item.when)
			pcall(PKT.shapeOf, payload)
			if canAppend and not PACKET_IO.failed then
				PACKET_IO.queued = PACKET_IO.queued + 1
				PACKET_IO.queue[#PACKET_IO.queue + 1] = row
				if #PACKET_IO.queue > 4000 then
					local drop = #PACKET_IO.queue - 4000
					PACKET_IO.dropped = PACKET_IO.dropped + drop
					for _ = 1, drop do table.remove(PACKET_IO.queue, 1) end
				end
				flushPackets()
			end
			if #packetLines < PACKET_LIMIT then packetLines[#packetLines + 1] = row end
			done = done + 1
		end
	end
	if queue.count == 0 then queue.head = 1 end
	return done
end

local function hasBinaryBytes(value)
	local limit = math.min(#value, 256)
	for index = 1, limit do
		local byte = string.byte(value, index)
		if byte < 9 or (byte > 13 and byte < 32) or byte > 126 then return true end
	end
	return false
end

local function printableRuns(value, minLength)
	local runs = {}
	local current = {}
	for index = 1, #value do
		local byte = string.byte(value, index)
		if byte >= 32 and byte <= 126 then
			current[#current + 1] = string.char(byte)
		else
			if #current >= (minLength or 4) then runs[#runs + 1] = table.concat(current) end
			current = {}
		end
	end
	if #current >= (minLength or 4) then runs[#runs + 1] = table.concat(current) end
	return runs
end

-- Frontlines ships binary strings, not Luau buffers. Reading plausible float32s
-- out of a packet is what turns "unreadable bytes" into player positions.
local function floatScan(value, limit)
	local found = {}
	if type(string.unpack) ~= "function" then return found end
	for offset = 1, math.min(#value - 3, 96) do
		local ok, number = pcall(string.unpack, "<f", value, offset)
		if ok and type(number) == "number" and number == number
			and math.abs(number) > 0.05 and math.abs(number) < 10000
			and math.abs(number - math.floor(number)) > 0.0001 then
			found[#found + 1] = string.format("%d:%.2f", offset, number)
		end
		if #found >= (limit or 8) then break end
	end
	return found
end

local function fmt(value, depth)
	depth = depth or 0
	local kind = typeName(value)
	if kind == "Instance" then
		local ok, class = pcall(function() return value.ClassName end)
		return (ok and class or "Instance") .. "(" .. fullName(value) .. ")"
	elseif kind == "Vector3" then
		return string.format("V3(%.2f, %.2f, %.2f)", xyz(value))
	elseif kind == "Vector2" then
		return string.format("V2(%.1f, %.1f)", value.X, value.Y)
	elseif kind == "CFrame" then
		local ok, position = pcall(function() return value.Position end)
		if ok and position then return string.format("CF(%.2f, %.2f, %.2f)", xyz(position)) end
		return "CF(...)"
	elseif kind == "Color3" then
		return string.format("RGB(%d, %d, %d)", math.floor(value.R * 255 + 0.5), math.floor(value.G * 255 + 0.5), math.floor(value.B * 255 + 0.5))
	elseif kind == "EnumItem" then
		return tostring(value)
	elseif kind == "buffer" then
		return bufferHex(value)
	elseif kind == "table" then
		if depth >= 3 then return "{...}" end
		-- Stable key order matters for comparing two shot packets byte by byte.
		local keys = {}
		for key in pairs(value) do keys[#keys + 1] = key end
		table.sort(keys, function(a, b)
			local ta, tb = type(a), type(b)
			if ta == tb then
				if ta == "number" then return a < b end
				return tostring(a) < tostring(b)
			end
			return ta == "number"
		end)
		local parts = {}
		for index, key in ipairs(keys) do
			if index > 12 then
				parts[#parts + 1] = "..."
				break
			end
			parts[#parts + 1] = tostring(key) .. "=" .. fmt(value[key], depth + 1)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	elseif kind == "string" then
		if #value > 0 and hasBinaryBytes(value) then
			local ascii = printableRuns(value, 4)
			local floats = floatScan(value, 6)
			return string.format("bin[%d] hex=%s ascii=[%s] floats=[%s]", #value, stringBytes(value, 32),
				table.concat(ascii, ","), table.concat(floats, " "))
		end
		local text = value:gsub("\n", "\\n")
		if #text > 160 then text = text:sub(1, 160) .. "..." end
		return string.format("%q", text)
	elseif kind == "number" then
		return string.format("%.5g", value)
	end
	return tostring(value)
end

local function argsString(args, count, depth)
	local parts = {}
	for index = 1, (count or #args) do
		parts[#parts + 1] = fmt(args[index], depth)
	end
	return table.concat(parts, ", ")
end

local function typesString(args, count)
	local parts = {}
	for index = 1, (count or #args) do
		parts[#parts + 1] = typeName(args[index])
	end
	return table.concat(parts, ",")
end

local function sortedKeyValues(map)
	local keys = {}
	for key in pairs(map) do keys[#keys + 1] = tostring(key) end
	table.sort(keys)
	local lines = {}
	for _, key in ipairs(keys) do
		lines[#lines + 1] = string.format("%s=%s", key, fmt(map[key]))
	end
	return lines
end

local function attributesOf(instance)
	if type(instance.GetAttributes) ~= "function" then return nil end
	local ok, attributes = pcall(function() return instance:GetAttributes() end)
	if not ok or type(attributes) ~= "table" then return nil end
	if next(attributes) == nil then return nil end
	return sortedKeyValues(attributes)
end

local function tagsOf(instance)
	if not CollectionService or type(CollectionService.GetTags) ~= "function" then return nil end
	local ok, tags = pcall(function() return CollectionService:GetTags(instance) end)
	if not ok or type(tags) ~= "table" or #tags == 0 then return nil end
	return table.concat(tags, ",")
end

--===========================================================================
-- SHOT / HIT CLASSIFICATION
--===========================================================================
local SHOT_WORDS = {
	"fire", "shot", "shoot", "hit", "damage", "bullet", "kill", "attack",
	"swing", "trail", "miss", "pierce", "headshot", "weapon", "gun", "melee",
	"projectile", "impact", "explode", "grenade",
}

local function looksLikeShot(name)
	local lower = string.lower(tostring(name or ""))
	for _, word in ipairs(SHOT_WORDS) do
		if string.find(lower, word, 1, true) then return true end
	end
	return false
end

local function instanceIsA(value, class)
	if typeName(value) ~= "Instance" then return false end
	local ok, result = pcall(function() return value:IsA(class) end)
	return ok and result
end

local function playerOwning(value)
	if typeName(value) ~= "Instance" then return nil end
	if instanceIsA(value, "Player") then return value end
	for _, plr in ipairs(Players:GetPlayers()) do
		local character = plr.Character
		if character then
			local ok, inside = pcall(function() return value:IsDescendantOf(character) end)
			if ok and inside then return plr end
		end
	end
	return nil
end

local function classifyArgs(args)
	local hasPart, hasVector, hasCFrame, hasPlayer, hasBuffer, hasTable = false, false, false, false, false, false
	for index = 1, #args do
		local value = args[index]
		local kind = typeName(value)
		if kind == "Instance" then
			if instanceIsA(value, "BasePart") then hasPart = true end
			if instanceIsA(value, "Player") then hasPlayer = true end
		elseif kind == "Vector3" then
			hasVector = true
		elseif kind == "CFrame" then
			hasCFrame = true
		elseif kind == "buffer" then
			hasBuffer = true
		elseif kind == "table" then
			hasTable = true
		end
	end
	if hasBuffer then return "BUFFER", hasPlayer end
	if hasPart then return "PART-BASED", hasPlayer end
	if hasCFrame or (hasVector and #args >= 2) then return "ORIGIN/DIRECTION", hasPlayer end
	if hasTable then return "TABLE", hasPlayer end
	return "UNKNOWN", hasPlayer
end

local function tuningHint(kind)
	if kind == "PART-BASED" then
		return "swap the BasePart per target; other arguments can stay"
	elseif kind == "ORIGIN/DIRECTION" then
		return "keep origin, replace direction/CFrame with (target - origin).Unit"
	elseif kind == "BUFFER" then
		return "packed buffer - compare hex across calls; field offsets need a second dump with different aim"
	elseif kind == "TABLE" then
		return "table payload - expand it and look for a Player/Part field to swap"
	end
	return "no player part or direction; camera-snap fallback only"
end

--===========================================================================
-- TRACKING
--===========================================================================
local callStats = {}
local callTotal = 0
local shotTotal = 0
local shotLines = {}
local returnLines = {}
local incomingStats = {}
local incomingTotal = 0
local watched = {}
local incomingConnections = {}
local hitEvents = 0
local toolActivations = 0
local toolLines = {}
local clicks = {}
local clickTotal = 0
local fireClicks = 0
local clicksWithCall = 0
local lastClickAt = nil
local captureRunning = true
local inputConnections = {}
local weaponConnections = {}
local currentWeapon = nil
local currentWeaponSource = nil
local Mouse = nil
pcall(function() Mouse = LocalPlayer:GetMouse() end)

local function statFor(path)
	local stat = callStats[path]
	if not stat then
		stat = {
			path = path, count = 0, shotCount = 0, samples = {},
			arity = {}, kinds = {}, first = nowElapsed(), returns = {},
		}
		callStats[path] = stat
	end
	return stat
end

local function recordOutgoing(remote, method, args, results, resultCount)
	local path = fullName(remote)
	local stat = statFor(path)
	local count = #args
	callTotal = callTotal + 1
	stat.count = stat.count + 1
	stat.last = nowElapsed()
	stat.name = remote.Name
	local okClass, class = pcall(function() return remote.ClassName end)
	stat.class = okClass and class or "?"
	stat.method = method
	stat.arity[count] = (stat.arity[count] or 0) + 1
	stat.types = typesString(args, count)

	local isShot = looksLikeShot(remote.Name) or looksLikeShot(path) or looksLikeShot(method)
	local kind, hasPlayer = classifyArgs(args)
	if kind ~= "UNKNOWN" then isShot = true end
	if hasPlayer then isShot = true end

	if #stat.samples < 8 or stat.count % 25 == 0 then
		stat.samples[#stat.samples + 1] = string.format(
			"%.3fs #%d %s(%s)%s", nowElapsed(), stat.count, method, argsString(args, count, 2),
			resultCount > 0 and (" -> " .. argsString(results, resultCount, 1)) or "")
	end

	if isShot then
		stat.shotCount = stat.shotCount + 1
		shotTotal = shotTotal + 1
		stat.kinds[kind] = (stat.kinds[kind] or 0) + 1
		shotLines[#shotLines + 1] = string.format("%.3fs #%d %s:%s(%s)%s",
			nowElapsed(), shotTotal, remote.Name, method, argsString(args, count, 2),
			resultCount > 0 and (" -> " .. argsString(results, resultCount, 1)) or "")
		live(string.format("CALL %s:%s(%s)%s", remote.Name, method, argsString(args, count, 2),
			resultCount > 0 and (" -> " .. argsString(results, resultCount, 1)) or ""))
	else
		live(string.format("call %s:%s(%s) x%d", remote.Name, method, argsString(args, count, 2), stat.count))
	end

	if resultCount > 0 and #returnLines < 80 then
		returnLines[#returnLines + 1] = string.format("%.3fs %s:%s -> %s",
			nowElapsed(), remote.Name, method, argsString(results, resultCount, 2))
	end
end

local function watchRemote(remote)
	if watched[remote] then return end
	watched[remote] = true
	local okClass, class = pcall(function() return remote.ClassName end)
	if not okClass then return end
	local signal = nil
	if class == "RemoteEvent" or class == "UnreliableRemoteEvent" then
		pcall(function() signal = remote.OnClientEvent end)
	elseif class == "BindableEvent" then
		pcall(function() signal = remote.Event end)
	end
	-- RemoteFunction.OnClientInvoke is a callback, not a signal; observing it
	-- would mean replacing the game's handler, so it stays inventory-only.
	if not signal then return end
	pcall(function()
		local connection = signal:Connect(function(...)
			-- O(1) per packet: counters, one cached path, one queue push. The
			-- formatting, decoding and disk rows are done in PKT.drain().
			incomingTotal = incomingTotal + 1
			local first = ...
			local count = select("#", ...)
			local path = PKT.paths[remote]
			if not path then
				path = fullName(remote)
				PKT.paths[remote] = path
			end
			local stat = incomingStats[path]
			if not stat then
				stat = { path = path, count = 0, samples = {}, name = remote.Name }
				incomingStats[path] = stat
			end
			stat.count = stat.count + 1
			stat.last = nowElapsed()
			if looksLikeShot(remote.Name) then hitEvents = hitEvents + 1 end
			if count > 0 and type(first) == "string" then
				stat.sizes = stat.sizes or {}
				stat.sizes[#first] = (stat.sizes[#first] or 0) + 1
				stat.raw = stat.raw or {}
				if #first > 8 and #stat.raw < 3 then stat.raw[#stat.raw + 1] = first end
				if PACKET_PATH then PKT.queue(path, first) end
			elseif PACKET_PATH then
				PACKET_IO.skipped = PACKET_IO.skipped + 1
			end
			-- Types/classification/samples cost real time, so they run on a
			-- handful of packets instead of all of them.
			if stat.count <= 5 or stat.count % 50 == 0 then
				local args = { ... }
				stat.types = typesString(args, count)
				local kind = classifyArgs(args)
				stat.kinds = stat.kinds or {}
				stat.kinds[kind] = (stat.kinds[kind] or 0) + 1
				if #stat.samples < 8 then
					stat.samples[#stat.samples + 1] = string.format("%.3fs (%s)", nowElapsed(), argsString(args, count, 2))
				end
				if stat.count <= 5 or stat.count % 100 == 0 then
					live(string.format("IN %s(%s) x%d", remote.Name, argsString(args, count, 2), stat.count))
				end
			end
		end)
		incomingConnections[#incomingConnections + 1] = connection
	end)
end

-- Listener count for a remote, resolved by class. A RemoteFunction has
-- OnClientInvoke (a callback field), not OnClientEvent; reading OnClientEvent on
-- one throws, and in the 12:47 run that throw escaped from the report's tree
-- walk and killed the whole report. A single helper keeps every call site safe
-- without adding another main-chunk local (Lua 5.1 caps it at 200).
local function connectionCount(instance, class)
	if type(getconnections) ~= "function" then return nil end
	local property = nil
	if class == "RemoteEvent" or class == "UnreliableRemoteEvent" then
		property = "OnClientEvent"
	elseif class == "BindableEvent" then
		property = "Event"
	end
	if not property then return nil end
	local okSignal, signal = pcall(function() return instance[property] end)
	if not okSignal or not signal then return nil end
	local ok, connections = pcall(getconnections, signal)
	if ok and type(connections) == "table" then return #connections end
	return nil
end

--===========================================================================
-- HOOKS
--===========================================================================
local hooked = false
local namecallHook = false
local indexHook = false
local hookStatus = "not installed"
local oldNamecall = nil
local oldIndex = nil
local gameMetatable = nil
local namecallTotal = 0
local indexTotal = 0
local fireServerCalls = 0
local invokeServerCalls = 0
local dotLookups = 0
local wrappedCalls = 0
local namecallSelfTest = "not run"
local indexSelfTest = "not run"
local methodCounts = {}
local namecallVia = nil
local indexVia = nil

local function restoreMetatable()
	if not gameMetatable then return end
	if type(setreadonly) == "function" then pcall(setreadonly, gameMetatable, false) end
	if namecallHook then
		if namecallVia == "hookmetamethod" and type(unhookmetamethod) == "function" then
			pcall(unhookmetamethod, game, "__namecall")
		else
			pcall(rawset, gameMetatable, "__namecall", oldNamecall)
		end
	end
	if indexHook then
		if indexVia == "hookmetamethod" and type(unhookmetamethod) == "function" then
			pcall(unhookmetamethod, game, "__index")
		else
			pcall(rawset, gameMetatable, "__index", oldIndex)
		end
	end
	if type(setreadonly) == "function" then pcall(setreadonly, gameMetatable, true) end
	namecallHook = false
	indexHook = false
	hooked = false
end

local indexWrappers = setmetatable({}, { __mode = "k" })

local function wrapperFor(instance, key, original)
	local per = indexWrappers[instance]
	if not per then
		per = {}
		indexWrappers[instance] = per
	end
	local cached = per[key]
	if cached then return cached end
	local wrapper = function(self, ...)
		local target = self
		if target == nil then target = instance end
		local args = { ... }
		wrappedCalls = wrappedCalls + 1
		if key == "InvokeServer" then
			local results = { original(target, ...) }
			pcall(recordOutgoing, instance, key, args, results, #results)
			return table.unpack(results)
		end
		-- FireServer: record before forwarding, so a server-side rejection
		-- still shows the argument shape in the dump.
		pcall(recordOutgoing, instance, key, args, {}, 0)
		return original(target, ...)
	end
	per[key] = wrapper
	return wrapper
end

local function installHooks()
	if _G.FRONTLINES_DUMP_HOOKS ~= true then
		hookStatus = "off (skipped: _G.FRONTLINES_DUMP_HOOKS is false)"
		return false
	end
	if type(getrawmetatable) ~= "function" then
		hookStatus = "executor has no getrawmetatable"
		return false
	end
	local okMt, metatable = pcall(getrawmetatable, game)
	if not okMt or type(metatable) ~= "table" then
		hookStatus = "no game metatable"
		return false
	end
	gameMetatable = metatable
	if type(setreadonly) == "function" then pcall(setreadonly, metatable, false) end

	local existingNamecall = rawget(metatable, "__namecall")
	if type(existingNamecall) == "function" then
		local function namecallReplacement(self, ...)
			namecallTotal = namecallTotal + 1
			local okMethod, method = pcall(getnamecallmethod)
			if okMethod and method then
				local methodName = tostring(method)
				local lower = string.lower(methodName)
				methodCounts[methodName] = (methodCounts[methodName] or 0) + 1
				if lower == "fireserver" then
					fireServerCalls = fireServerCalls + 1
					if lastClickAt and nowElapsed() - lastClickAt <= 0.8 then
						clicksWithCall = clicksWithCall + 1
						lastClickAt = nil
					end
					pcall(recordOutgoing, self, methodName, { ... }, {}, 0)
					return existingNamecall(self, ...)
				elseif lower == "invokeserver" then
					local args = { ... }
					local results = { existingNamecall(self, ...) }
					invokeServerCalls = invokeServerCalls + 1
					if lastClickAt and nowElapsed() - lastClickAt <= 0.8 then
						clicksWithCall = clicksWithCall + 1
						lastClickAt = nil
					end
					pcall(recordOutgoing, self, methodName, args, results, #results)
					return table.unpack(results)
				end
			end
			return existingNamecall(self, ...)
		end
		-- Prefer the executor's own hook API. Some executors accept rawset while
		-- the C side keeps using the old function: that is exactly what
		-- "namecall=on" with zero captured calls looks like.
		if type(hookmetamethod) == "function" then
			local okHook, original = pcall(hookmetamethod, game, "__namecall", namecallReplacement)
			if okHook and type(original) == "function" then
				existingNamecall = original
				oldNamecall = original
				namecallHook = true
				namecallVia = "hookmetamethod"
			end
		end
		if not namecallHook then
			local okName = pcall(rawset, metatable, "__namecall", namecallReplacement)
			if okName then
				namecallHook = true
				oldNamecall = existingNamecall
				namecallVia = "rawset"
			end
		end
	end

	if _G.FRONTLINES_DUMP_NO_INDEX ~= true then
		local existingIndex = rawget(metatable, "__index")
		if type(existingIndex) == "function" then
			local function indexReplacement(self, key)
				indexTotal = indexTotal + 1
				local value = existingIndex(self, key)
				if (key == "FireServer" or key == "InvokeServer") and type(value) == "function" then
					dotLookups = dotLookups + 1
					local okWrap, wrapped = pcall(wrapperFor, self, key, value)
					if okWrap and wrapped then return wrapped end
				end
				return value
			end
			if type(hookmetamethod) == "function" then
				local okHook, original = pcall(hookmetamethod, game, "__index", indexReplacement)
				if okHook and type(original) == "function" then
					existingIndex = original
					oldIndex = original
					indexHook = true
					indexVia = "hookmetamethod"
				end
			end
			if not indexHook then
				local okIndex = pcall(rawset, metatable, "__index", indexReplacement)
				if okIndex then
					indexHook = true
					oldIndex = existingIndex
					indexVia = "rawset"
				end
			end
		end
	end

	if type(setreadonly) == "function" then pcall(setreadonly, metatable, true) end
	hooked = namecallHook or indexHook

	if namecallHook then
		local before = namecallTotal
		pcall(function() return workspace:GetChildren() end)
		namecallSelfTest = namecallTotal > before and "passed" or "pending (no namecall seen yet)"
	end
	if indexHook then
		local before = indexTotal
		pcall(function() return workspace.Name end)
		indexSelfTest = indexTotal > before and "passed" or "pending (no index read seen yet)"
	end

	hookStatus = table.concat({
		namecallHook and "namecall=on" or "namecall=off",
		indexHook and "index=on" or "index=off",
	}, " ")
	return hooked
end

local function finalizeHookStatus()
	if namecallHook then
		if namecallTotal > 0 then
			namecallSelfTest = "passed"
		else
			namecallSelfTest = "FAILED (hook set but never called - executor limitation)"
		end
	end
	if indexHook then
		if indexTotal > 0 then
			indexSelfTest = "passed"
		else
			indexSelfTest = "FAILED (hook set but never called - executor limitation)"
		end
	end
end

--===========================================================================
-- REMOTE SWEEP
--===========================================================================
local REMOTE_CLASSES = {
	RemoteEvent = true,
	UnreliableRemoteEvent = true,
	RemoteFunction = true,
	BindableEvent = true,
	BindableFunction = true,
}

local remoteList = {}
local remotePaths = {}
local moduleList = {}

local function noteRemote(instance)
	local okClass, class = pcall(function() return instance.ClassName end)
	if not okClass or not REMOTE_CLASSES[class] then return false end
	local path = fullName(instance)
	if remotePaths[path] then return false end
	remotePaths[path] = true
	-- Only RemoteEvents have OnClientEvent. Reading it on a RemoteFunction (e.g.
	-- ReplicatedStorage.CmdrClient.CmdrFunction) throws and used to kill the
	-- whole sweep, leaving remotes=0 and no traffic watched at all.
	local listeners = connectionCount(instance, class)
	remoteList[#remoteList + 1] = {
		instance = instance,
		path = path,
		class = class,
		attributes = attributesOf(instance),
		listeners = listeners,
	}
	watchRemote(instance)
	return true
end

local sweepErrors = 0

local function sweep(root, limit)
	if not root then return 0 end
	local ok, descendants = pcall(function() return root:GetDescendants() end)
	if not ok or type(descendants) ~= "table" then return 0 end
	local found = 0
	-- One pcall around the loop, not one per instance: a workspace sweep is tens
	-- of thousands of instances, and 30k pcall frames at startup is exactly the
	-- stall the client-tick anti-cheat reacts to.
	pcall(function()
		for _, instance in ipairs(descendants) do
			if found >= limit then break end
			if REMOTE_CLASSES[instance.ClassName] then
				local okNote, added = pcall(noteRemote, instance)
				if not okNote then
					sweepErrors = sweepErrors + 1
				elseif added then
					found = found + 1
				end
			end
		end
	end)
	return found
end

local function collectRemotes(quiet)
	local started = nowElapsed()
	sweep(ReplicatedStorage, 8000)
	sweep(service("ReplicatedFirst"), 2000)
	sweep(service("Players"), 1000)
	sweep(LocalPlayer, 5000)
	sweep(workspace, 10000)
	local message = string.format("remotes watched=%d (%.1fs)", #remoteList, nowElapsed() - started)
	if not quiet then print("[Frontlines Dump] " .. message) end
	if sweepErrors > 0 then
		live(string.format("sweep skipped %d unreadable instances", sweepErrors))
		sweepErrors = 0
	end
end

--===========================================================================
-- WEAPONS / CHARACTERS
--===========================================================================
local function getCharacter(plr)
	local ok, character = pcall(function() return plr.Character end)
	return ok and character or nil
end

local function getRoot(plr)
	local character = getCharacter(plr)
	if not character then return nil end
	return character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Torso")
end

local function toolsOf(plr)
	local names = {}
	local character = getCharacter(plr)
	local containers = { character, plr:FindFirstChild("Backpack") }
	for _, container in ipairs(containers) do
		if container then
			local ok, children = pcall(function() return container:GetChildren() end)
			if ok and children then
				for _, child in ipairs(children) do
					local okClass, class = pcall(function() return child.ClassName end)
					if okClass and class == "Tool" then names[#names + 1] = child end
				end
			end
		end
	end
	return names
end

local WEAPON_MODEL_HINTS = { "glock", "mp5", "ak", "m4", "m16", "shotgun", "sniper", "rifle", "pistol", "smg", "weapon", "viewmodel", "view model", "arms", "hands" }
local WEAPON_PART_HINTS = { "ref_", "sight", "receiver", "grip", "muzzle", "barrel", "magazine", "stock", "bolt", "slide", "trigger", "handguard", "suppressor" }
local weaponModelChecked = setmetatable({}, { __mode = "k" })

local function modelLooksLikeWeapon(model)
	local cached = weaponModelChecked[model]
	if cached ~= nil then return cached end
	local looks = false
	pcall(function()
		local seen = 0
		for _, descendant in ipairs(model:GetDescendants()) do
			seen = seen + 1
			if seen > 400 then break end
			local lower = string.lower(tostring(descendant.Name))
			for _, hint in ipairs(WEAPON_PART_HINTS) do
				if string.find(lower, hint, 1, true) then
					looks = true
					break
				end
			end
			if looks then break end
		end
	end)
	weaponModelChecked[model] = looks
	return looks
end

local function weaponModelFor(plr)
	local ok, models = pcall(function() return workspace:GetChildren() end)
	if not ok or not models then return nil end
	-- Frontlines keeps the gun in a workspace model that is only named "Model"
	-- (parts like Glock19Ref_Grip / MP5Ref_SightRear), so a name match alone
	-- misses it. Sniff the part names as a fallback.
	local fallback = nil
	for _, child in ipairs(models) do
		local okModel, isModel = pcall(function() return child:IsA("Model") end)
		local okOwner, owner = pcall(function() return Players:GetPlayerFromCharacter(child) end)
		if okModel and isModel and not (okOwner and owner) and not child:FindFirstChildOfClass("Humanoid") then
			local name = string.lower(tostring(child.Name))
			-- Cloned soldier rigs are not viewmodels even when a part name matches.
			local skipNames = { "soldier", "character", "ragdoll", "dummy", "npc", "corpse" }
			local skipModel = false
			for _, word in ipairs(skipNames) do
				if string.find(name, word, 1, true) then
					skipModel = true
					break
				end
			end
			local named = false
			for _, hint in ipairs(WEAPON_MODEL_HINTS) do
				if string.find(name, hint, 1, true) then
					named = true
					break
				end
			end
			if skipModel then
				-- checked only so the loop keeps going
			elseif named then
				return child
			elseif not fallback and modelLooksLikeWeapon(child) then
				fallback = child
			end
		end
	end
	return fallback
end

local function localWeapon()
	local character = getCharacter(LocalPlayer)
	if character then
		local tool = character:FindFirstChildOfClass("Tool")
		if tool then return tool, "tool" end
	end
	local backpack = LocalPlayer:FindFirstChild("Backpack")
	if backpack then
		local tool = backpack:FindFirstChildOfClass("Tool")
		if tool then return tool, "backpack-tool" end
	end
	local model = weaponModelFor(LocalPlayer)
	if model then return model, "model" end
	return nil, nil
end

local function watchWeapon()
	local weapon, source = localWeapon()
	if weapon == currentWeapon then return end
	for _, connection in ipairs(weaponConnections) do pcall(function() connection:Disconnect() end) end
	weaponConnections = {}
	currentWeapon = weapon
	currentWeaponSource = source
	if not weapon then return end
	pcall(function()
		weaponConnections[#weaponConnections + 1] = weapon.Activated:Connect(function()
			toolActivations = toolActivations + 1
			local line = string.format("%.3fs weapon=%s source=%s", nowElapsed(), weapon.Name, tostring(source))
			toolLines[#toolLines + 1] = line
			live("ACTIVATED " .. line)
		end)
	end)
end

local function characterSnapshot(character)
	if not character then return { "no character" } end
	local lines = {}
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local okHealth, health = pcall(function() return humanoid.Health end)
		local okMax, maxHealth = pcall(function() return humanoid.MaxHealth end)
		local okSpeed, walkSpeed = pcall(function() return humanoid.WalkSpeed end)
		local okState, state = pcall(function() return humanoid:GetState() end)
		lines[#lines + 1] = string.format("humanoid hp=%s/%s walk=%s state=%s",
			tostring(okHealth and health or "?"), tostring(okMax and maxHealth or "?"),
			tostring(okSpeed and walkSpeed or "?"), tostring(okState and state or "?"))
	end
	local root = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Torso")
	if root then
		local okPos, position = pcall(function() return root.Position end)
		if okPos and position then
			lines[#lines + 1] = string.format("root pos=%.2f,%.2f,%.2f", xyz(position))
		end
		local okVelocity, velocity = pcall(function() return root.Velocity end)
		if okVelocity and velocity then
			lines[#lines + 1] = string.format("velocity=%.1f,%.1f,%.1f", xyz(velocity))
		end
	end
	local tools = {}
	for _, child in ipairs(character:GetChildren()) do
		if child.ClassName == "Tool" then tools[#tools + 1] = child.Name end
	end
	lines[#lines + 1] = "tools=[" .. table.concat(tools, ",") .. "]"
	local backpack = character.Parent and character.Parent:FindFirstChild("Backpack")
	local backpackTools = {}
	if backpack then
		for _, child in ipairs(backpack:GetChildren()) do
			if child.ClassName == "Tool" then backpackTools[#backpackTools + 1] = child.Name end
		end
	end
	lines[#lines + 1] = "backpack=[" .. table.concat(backpackTools, ",") .. "]"

	local parts = {}
	local okDescendants, descendants = pcall(function() return character:GetDescendants() end)
	if okDescendants and descendants then
		for _, child in ipairs(descendants) do
			local okClass, class = pcall(function() return child.ClassName end)
			if okClass and (class == "Part" or class == "MeshPart" or class == "WedgePart" or class == "SpecialMesh") then
				local okSize, size = pcall(function() return child.Size end)
				local okPos, position = pcall(function() return child.Position end)
				if okSize and okPos and size and position then
					local px, py, pz = xyz(position)
					local sx, sy, sz = xyz(size)
					parts[#parts + 1] = string.format("%s %s pos=%.1f,%.1f,%.1f size=%.1f,%.1f,%.1f",
						child.Name, class, px, py, pz, sx, sy, sz)
				end
			end
			if #parts >= 30 then break end
		end
	end
	lines[#lines + 1] = "parts:"
	for _, part in ipairs(parts) do lines[#lines + 1] = "  " .. part end
	return lines
end

local function valueSnapshot(instance)
	local lines = {}
	local ok, children = pcall(function() return instance:GetChildren() end)
	if not ok or not children then return lines end
	for _, child in ipairs(children) do
		local okValue, value = pcall(function() return child.Value end)
		if okValue and value ~= nil then
			lines[#lines + 1] = child.Name .. "=" .. fmt(value)
		end
	end
	return lines
end

local function playerSnapshot(plr)
	local lines = {}
	local okName, display = pcall(function() return plr.DisplayName end)
	lines[#lines + 1] = string.format("%s (%s) userId=%s", plr.Name, tostring(okName and display or ""), tostring(plr.UserId))
	local okTeam, team = pcall(function() return plr.Team end)
	lines[#lines + 1] = "team=" .. (team and team.Name or "nil")
	lines[#lines + 1] = "attributes: " .. table.concat(attributesOf(plr) or { "none" }, " ")

	local okChildren, children = pcall(function() return plr:GetChildren() end)
	if okChildren and children then
		local folders = {}
		for _, child in ipairs(children) do
			local okClass, class = pcall(function() return child.ClassName end)
			if okClass and (class == "Folder" or class == "Configuration") then
				local values = valueSnapshot(child)
				if #values > 0 then
					lines[#lines + 1] = child.Name .. ": " .. table.concat(values, " ")
					folders[#folders + 1] = child.Name
				end
			end
		end
		if #folders == 0 then lines[#lines + 1] = "value folders: none" end
	end

	local backpack = plr:FindFirstChild("Backpack")
	if backpack then
		local names = {}
		for _, child in ipairs(backpack:GetChildren()) do
			if child.ClassName == "Tool" then names[#names + 1] = child.Name end
		end
		lines[#lines + 1] = "backpack=[" .. table.concat(names, ",") .. "]"
	end

	local character = getCharacter(plr)
	if character then
		local root = getRoot(plr)
		if root and Camera then
			local okPos, position = pcall(function() return root.Position end)
			local okCam, camPos = pcall(function() return Camera.CFrame.Position end)
			if okPos and okCam then
				lines[#lines + 1] = string.format("distance=%.1f", (position - camPos).Magnitude)
			end
		end
		for _, line in ipairs(characterSnapshot(character)) do lines[#lines + 1] = "  " .. line end
	else
		lines[#lines + 1] = "  no character"
	end
	return lines
end

local function localAlive()
	local character = getCharacter(LocalPlayer)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local health = humanoid and tonumber(humanoid.Health) or 0
	return character ~= nil and humanoid ~= nil and health > 0, health
end

-- The sampling window only opens after the wait-for-spawn. The direct caller
-- starts before that wait, so it budgets from the real window start
-- (TRACE.windowStart) instead of from script load: a slow spawn used to eat
-- the whole budget before the first call.
--===========================================================================
-- DIRECT CALLS  (stop waiting for the hooks: call every remote yourself)
--===========================================================================
-- Every real run so far ended with "0 calls" while thousands of packets arrived:
-- the executor's __namecall never fired, so watching remotes told us nothing.
-- This module stops watching. It resolves remote.FireServer / remote.InvokeServer
-- itself and calls every remote the sweep found, one call at a time, with the
-- argument shapes a shooter needs (part, origin+direction, camera, tool), then
-- records what the server does back: a return value, an error, an event pushed
-- to the same remote, or a change to health, position or leaderstats.
--
-- Capped on purpose. A junk call to a moderation or commerce remote is not worth
-- the account, so names matching BLOCK are never called and every skip is listed
-- in the report.
local DIRECT = (function()
	local function clampNumber(value, low, high, fallback)
		local number = tonumber(value)
		if not number then number = fallback end
		if number < low then return low end
		if number > high then return high end
		return number
	end

	-- Off by default. DIRECT sends invented argument shapes at every remote it
	-- finds, and a server-side serialization check reads that as "net string
	-- tampering" (error 267). The passive dump does not need it; turn it on
	-- with _G.FRONTLINES_DIRECT = "light" on an account you can lose.
	local mode = string.lower(tostring(_G.FRONTLINES_DIRECT or "off"))
	if mode ~= "off" and mode ~= "light" and mode ~= "full" and mode ~= "all" then mode = "off" end

	local config = {
		mode = mode,
		budget = math.floor(clampNumber(_G.FRONTLINES_DIRECT_CALLS, 0, 400, 120)),
		perRemote = math.floor(clampNumber(_G.FRONTLINES_DIRECT_PER_REMOTE, 1, 12, 8)),
		gap = clampNumber(_G.FRONTLINES_DIRECT_GAP, 0.05, 2, 0.2),
		settle = clampNumber(_G.FRONTLINES_DIRECT_SETTLE, 0.02, 1, 0.12),
		timeout = clampNumber(_G.FRONTLINES_DIRECT_TIMEOUT, 0.2, 5, 2),
	}

	-- Forward declaration: the probe loop logs statusText() when it ends, and
	-- that function is defined further down (a later `local function` would
	-- shadow this one and the call would resolve to a global).
	local statusText

	local state = {
		halted = false, finished = false, started = false,
		stopReason = "not started", startedAt = nil, endedAt = nil,
		remotes = 0, calls = 0, ok = 0, failed = 0, timeouts = 0,
		reacted = 0, skipped = 0, blocked = 0, answers = 0, pushes = 0,
		order = {}, byPath = {}, visited = {}, blockedList = {}, skipList = {},
	}

	local METHODS = {
		RemoteEvent = "FireServer",
		UnreliableRemoteEvent = "FireServer",
		RemoteFunction = "InvokeServer",
		BindableEvent = "Fire",
		BindableFunction = "Invoke",
	}

	-- Never worth a junk call: moderation, session and commerce paths.
	local BLOCK = {
		{ "kick", "kick/ban" }, { "ban", "kick/ban" }, { "report", "player report" },
		{ "admin", "admin command" }, { "command", "admin command" }, { "cmd", "admin command" },
		{ "chat", "chat/filter" }, { "moderat", "moderation" },
		{ "purchase", "commerce" }, { "buy", "commerce" }, { "robux", "commerce" },
		{ "market", "commerce" }, { "trade", "commerce" }, { "donate", "commerce" },
		{ "premium", "commerce" },
		{ "telemetry", "telemetry" }, { "analytics", "telemetry" },
		{ "anticheat", "anti-cheat" },
		{ "handshake", "session" }, { "session", "session" }, { "auth", "session" },
		{ "token", "session" }, { "verify", "session" }, { "captcha", "session" },
		-- Asset/rig/GUI/audio remotes are not gameplay and their payloads are
		-- typed: a Vector3 where a string belongs is what a net-string check
		-- rejects.
		{ "rig", "asset/rig package" }, { "assets", "asset package" },
		{ "animation", "animation" }, { "emote", "animation" }, { "sound", "audio" },
		{ "music", "audio" }, { "gui", "gui" }, { "camera", "camera" },
	}

	local function blockedReason(path)
		local lower = string.lower(tostring(path))
		for _, rule in ipairs(BLOCK) do
			if string.find(lower, rule[1], 1, true) then return rule[2] end
		end
		return nil
	end

	-- Lua errors carry the chunk name and line; the report only needs the reason.
	local function shortError(value)
		local text = tostring(value)
		text = text:gsub('%[string ".-"%]:%d+: ', '')
		if #text > 160 then text = text:sub(1, 160) .. "..." end
		return text
	end

	local function partFor(character)
		if not character then return nil end
		local part = nil
		pcall(function()
			part = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Torso")
		end)
		return part
	end

	local function positionOf(part)
		if not part then return nil end
		local ok, position = pcall(function() return part.Position end)
		if ok and position then return position end
		return nil
	end

	local function movedDistance(from, to)
		local ok, distance = pcall(function() return (to - from).Magnitude end)
		if ok and type(distance) == "number" then return distance end
		local ax, ay, az = xyz(from)
		local bx, by, bz = xyz(to)
		local dx, dy, dz = bx - ax, by - ay, bz - az
		return math.sqrt(dx * dx + dy * dy + dz * dz)
	end

	local function snapshot()
		local snap = { health = nil, state = nil, position = nil, stats = {} }
		local character = getCharacter(LocalPlayer)
		if character then
			local humanoid = nil
			pcall(function() humanoid = character:FindFirstChildOfClass("Humanoid") end)
			if humanoid then
				local okHealth, health = pcall(function() return humanoid.Health end)
				if okHealth then snap.health = tonumber(health) end
				local okState, humanoidState = pcall(function() return humanoid:GetState() end)
				if okState and humanoidState then snap.state = tostring(humanoidState) end
			end
			snap.position = positionOf(partFor(character))
		end
		local leaderstats = nil
		pcall(function() leaderstats = LocalPlayer:FindFirstChild("leaderstats") end)
		if leaderstats then
			local okChildren, children = pcall(function() return leaderstats:GetChildren() end)
			if okChildren and children then
				for _, child in ipairs(children) do
					local okValue, value = pcall(function() return child.Value end)
					if okValue and value ~= nil and type(value) ~= "table" and type(value) ~= "function" then
						snap.stats[child.Name] = value
					end
				end
			end
		end
		return snap
	end

	local function diff(before, after)
		local parts = {}
		if before.health and after.health and before.health ~= after.health then
			parts[#parts + 1] = string.format("hp %.0f->%.0f", before.health, after.health)
		end
		if before.state and after.state and before.state ~= after.state then
			parts[#parts + 1] = "state " .. before.state .. "->" .. after.state
		end
		if before.position and after.position then
			local moved = movedDistance(before.position, after.position)
			if moved > 6 then parts[#parts + 1] = string.format("moved %.0f", moved) end
		end
		for name, value in pairs(after.stats) do
			if before.stats[name] ~= nil and before.stats[name] ~= value then
				parts[#parts + 1] = string.format("%s %s->%s", name, tostring(before.stats[name]), tostring(value))
			end
		end
		return table.concat(parts, " ")
	end

	local function nearestEnemy()
		local localRoot = partFor(getCharacter(LocalPlayer))
		if not localRoot then return nil, nil end
		local localPosition = positionOf(localRoot)
		if not localPosition then return nil, nil end
		local localTeam = nil
		pcall(function() localTeam = LocalPlayer.Team end)
		local best, bestPart, bestDistance = nil, nil, math.huge
		local okPlayers, list = pcall(function() return Players:GetPlayers() end)
		if not okPlayers or type(list) ~= "table" then return nil, nil end
		for _, plr in ipairs(list) do
			if plr ~= LocalPlayer then
				local sameTeam = false
				pcall(function() sameTeam = localTeam ~= nil and plr.Team == localTeam end)
				local character = getCharacter(plr)
				local root = partFor(character)
				local position = positionOf(root)
				if root and position and not sameTeam then
					local distance = movedDistance(localPosition, position)
					if distance < bestDistance then
						best, bestDistance = plr, distance
						local head = nil
						pcall(function() head = character:FindFirstChild("Head") end)
						bestPart = head or root
					end
				end
			end
		end
		return best, bestPart
	end

	local function context()
		local ctx = { self = LocalPlayer }
		local character = getCharacter(LocalPlayer)
		ctx.character = character
		local humanoid = nil
		pcall(function() humanoid = character and character:FindFirstChildOfClass("Humanoid") end)
		ctx.humanoid = humanoid
		local root = partFor(character)
		ctx.root = root
		ctx.pos = positionOf(root)
		if Camera then
			local okCam, camCF = pcall(function() return Camera.CFrame end)
			if okCam and camCF then
				ctx.camera = camCF
				local okLook, look = pcall(function() return camCF.LookVector end)
				if okLook then ctx.look = look end
			end
		end
		local okTool, tool = pcall(localWeapon)
		if okTool and tool then
			ctx.tool = tool
			local okName, toolName = pcall(function() return tool.Name end)
			if okName and type(toolName) == "string" then ctx.toolName = toolName end
		end
		local okTarget, target, targetPart = pcall(nearestEnemy)
		if okTarget then
			ctx.target = target
			ctx.targetPart = targetPart
		end
		local targetPosition = positionOf(ctx.targetPart)
		ctx.targetPos = targetPosition
		if ctx.pos and targetPosition then
			local okDelta, delta = pcall(function() return targetPosition - ctx.pos end)
			if okDelta and delta then
				local okUnit, unit = pcall(function() return delta.Unit end)
				if okUnit then ctx.aim = unit end
			end
		end
		if ctx.camera and targetPosition then
			local okCamPos, camPos = pcall(function() return ctx.camera.Position end)
			if okCamPos and camPos then
				local okDelta, delta = pcall(function() return targetPosition - camPos end)
				if okDelta and delta then
					local okUnit, unit = pcall(function() return delta.Unit end)
					if okUnit then ctx.aimFromCamera = unit end
				end
			end
		end
		return ctx
	end

	-- Ordered by what a shooter needs first: a hit part, then origin+direction.
	local SHAPES = {
		{ "none", function(c) return {} end },
		{ "part", function(c) if c.targetPart then return { c.targetPart } end end },
		{ "part,origin,dir", function(c) if c.targetPart and c.pos and c.aim then return { c.targetPart, c.pos, c.aim } end end },
		{ "origin,dir", function(c) if c.pos and c.aim then return { c.pos, c.aim } end end },
		{ "camera,dir", function(c) if c.camera and c.aimFromCamera then return { c.camera, c.aimFromCamera } end end },
		{ "tool,origin,dir", function(c) if c.toolName and c.pos and c.aim then return { c.toolName, c.pos, c.aim } end end },
		{ "self", function(c) return { c.self } end },
		{ "target,damage", function(c) if c.targetPart then return { c.targetPart, 100 } end end },
		{ "tool", function(c) if c.toolName then return { c.toolName } end end },
		{ "self,tool,origin,dir", function(c) if c.toolName and c.pos and c.aim then return { c.self, c.toolName, c.pos, c.aim } end end },
		{ "part,part", function(c) if c.targetPart then return { c.targetPart, c.targetPart } end end },
		{ "origin,dir,part", function(c) if c.pos and c.aim and c.targetPart then return { c.pos, c.aim, c.targetPart } end end },
	}

	local function newRecord(entry, method, fn)
		local record = {
			path = entry.path, class = entry.class, method = method,
			instance = entry.instance, fn = fn,
			calls = 0, ok = 0, failed = 0, timeouts = 0, returns = 0, answers = 0,
			samples = {}, errors = {}, reactions = {}, verdict = nil, skipped = nil,
		}
		state.byPath[record.path] = record
		state.order[#state.order + 1] = record
		state.remotes = state.remotes + 1
		return record
	end

	local function recordAnswer(record, incomingBefore)
		local stat = incomingStats[record.path]
		local incomingAfter = stat and stat.count or 0
		local answered = incomingAfter - incomingBefore
		if answered > 0 then
			record.answers = record.answers + answered
			state.pushes = state.pushes + answered
		end
		return answered
	end

	-- A zero-length unit vector is NaN in Roblox, and a NaN/Inf argument is a
	-- serialization the server can call tampering. Never send one.
	local function finiteValue(value)
		local kind = typeName(value)
		if kind == "number" then
			return value == value and value ~= math.huge and value ~= -math.huge
		end
		if kind == "Vector3" then
			local x, y, z = xyz(value)
			return x == x and y == y and z == z
				and math.abs(x) < 1e7 and math.abs(y) < 1e7 and math.abs(z) < 1e7
		end
		if kind == "CFrame" then
			local ok, position = pcall(function() return value.Position end)
			if not ok or not position then return false end
			return finiteValue(position)
		end
		return true
	end

	local function attempt(record, shape)
		if not record.fn then return end
		local args = shape.args
		local count = #args
		for index = 1, count do
			if not finiteValue(args[index]) then
				state.skipped = state.skipped + 1
				state.skipList[#state.skipList + 1] = record.path .. "  non-finite argument (" .. shape.label .. ")"
				record.skipped = "non-finite argument in " .. shape.label
				return
			end
		end
		local before = snapshot()
		local stat = incomingStats[record.path]
		local incomingBefore = stat and stat.count or 0
		local started = nowElapsed()
		local argsText = argsString(args, count, 0)
		if #argsText > 140 then argsText = argsText:sub(1, 140) .. "..." end
		local resultText = "sent"
		local returned, resultCount = false, 0

		state.calls = state.calls + 1
		record.calls = record.calls + 1

		if record.class == "RemoteFunction" or record.class == "BindableFunction" then
			local done, results = false, nil
			task.spawn(function()
				results = { pcall(record.fn, record.instance, table.unpack(args, 1, count)) }
				done = true
			end)
			local waited = 0
			while not done and waited < config.timeout and not state.halted do
				task.wait(0.05)
				waited = waited + 0.05
			end
			if not done then
				state.timeouts = state.timeouts + 1
				record.timeouts = record.timeouts + 1
				resultText = string.format("no answer in %.1fs", config.timeout)
				record.errors[#record.errors + 1] = shape.label .. ": server never returned"
			elseif results and results[1] then
				returned = true
				resultCount = #results - 1
				state.ok = state.ok + 1
				record.ok = record.ok + 1
				if resultCount > 0 then
					record.returns = record.returns + 1
					state.answers = state.answers + 1
					local out = {}
					for index = 2, math.min(#results, 4) do out[#out + 1] = fmt(results[index], 1) end
					resultText = "returned " .. table.concat(out, ", ")
				else
					resultText = "returned nil"
				end
			else
				state.failed = state.failed + 1
				record.failed = record.failed + 1
				local failure = shortError(results and results[2])
				resultText = "ERROR " .. failure
				record.errors[#record.errors + 1] = shape.label .. ": " .. failure
			end
		else
			local okCall, callError = pcall(record.fn, record.instance, table.unpack(args, 1, count))
			if okCall then
				state.ok = state.ok + 1
				record.ok = record.ok + 1
			else
				state.failed = state.failed + 1
				record.failed = record.failed + 1
				local failure = shortError(callError)
				resultText = "ERROR " .. failure
				record.errors[#record.errors + 1] = shape.label .. ": " .. failure
			end
		end

		-- The server needs its round trip before a reaction is visible.
		task.wait(config.settle)
		local reaction = diff(before, snapshot())
		local pushed = recordAnswer(record, incomingBefore)
		if pushed > 0 then
			reaction = (reaction ~= "" and (reaction .. " ") or "") .. "pushed +" .. tostring(pushed)
		end
		if reaction ~= "" then
			state.reacted = state.reacted + 1
			record.reactions[#record.reactions + 1] = shape.label .. " -> " .. reaction
			record.verdict = "REACTS"
		end
		if returned and resultCount > 0 then record.verdict = "ANSWERS" end
		if #record.samples < 10 then
			record.samples[#record.samples + 1] = string.format("%.2fs %-22s %s", started, shape.label, resultText)
		end
		if reaction ~= "" and #record.samples < 14 then
			record.samples[#record.samples + 1] = string.format("%.2fs %-22s REACTION %s", started, shape.label, reaction)
		end
		live(string.format("DIRECT %s(%s) -> %s%s", record.method == "FireServer" and record.path or (record.path .. ":" .. record.method),
			argsText, resultText, reaction ~= "" and ("  [" .. reaction .. "]") or ""))
	end

	local function probeRemote(entry)
		-- visited, not byPath: a blocked or method-less remote never gets a
		-- record, and re-testing it every pass would spin the loop forever.
		if state.visited[entry.path] then return end
		state.visited[entry.path] = true
		local method = METHODS[entry.class]
		if not method then return end
		local reason = blockedReason(entry.path)
		if reason then
			state.blocked = state.blocked + 1
			state.blockedList[#state.blockedList + 1] = entry.path .. "  (" .. reason .. ")"
			return
		end
		local okFn, fn = pcall(function() return entry.instance[method] end)
		if not okFn or type(fn) ~= "function" then
			local record = newRecord(entry, method, nil)
			record.skipped = "no " .. method .. " (" .. tostring(okFn and "nil" or fn) .. ")"
			state.skipped = state.skipped + 1
			state.skipList[#state.skipList + 1] = entry.path .. "  no " .. method
			return
		end
		local record = newRecord(entry, method, fn)

		local ctx = context()
		local shapes = {}
		local limit = config.mode == "light" and math.min(4, config.perRemote) or config.perRemote
		for index = 1, #SHAPES do
			if #shapes >= limit then break end
			local okArgs, args = pcall(SHAPES[index][2], ctx)
			if okArgs and type(args) == "table" then
				shapes[#shapes + 1] = { label = SHAPES[index][1], args = args }
			end
		end
		if config.mode == "all" then
			local source = incomingStats[entry.path]
			local raw = source and source.raw or {}
			for index = 1, math.min(#raw, 2) do
				shapes[#shapes + 1] = { label = string.format("replay[%dB]", #raw[index]), args = { raw[index] } }
			end
		end
		if #shapes == 0 then
			record.skipped = "no usable argument shape (no character or no target)"
			state.skipped = state.skipped + 1
			state.skipList[#state.skipList + 1] = entry.path .. "  no context"
			return
		end
		for _, shape in ipairs(shapes) do
			if state.halted or state.calls >= config.budget then break end
			attempt(record, shape)
			task.wait(config.gap)
		end
	end

	local function start()
		if state.started then return end
		state.started = true
		if config.mode == "off" then
			state.finished = true
			state.stopReason = "off (_G.FRONTLINES_DIRECT = \"off\")"
			return
		end
		if config.budget <= 0 then
			state.finished = true
			state.stopReason = "budget 0"
			return
		end
		state.startedAt = nowElapsed()
		live(string.format("DIRECT mode=%s budget=%d perRemote=%d gap=%.2fs", config.mode, config.budget, config.perRemote, config.gap))

		task.spawn(function()
			-- Called when the sampling window opens, so this deadline and the
			-- window share one origin (a slow spawn used to put the whole
			-- budget behind its own deadline).
			local deadline = DURATION - 3
			if deadline <= nowElapsed() then deadline = DURATION end
			while not state.halted and nowElapsed() < deadline do
				if state.calls >= config.budget then break end
				if config.budget > 6 and state.calls >= 6 and state.failed == state.calls then
					state.stopReason = "every call failed - stopping instead of spamming the server"
					state.halted = true
					break
				end
				local seen = #remoteList
				local callsBefore = state.calls
				for index = 1, seen do
					if state.halted or state.calls >= config.budget or nowElapsed() >= deadline then break end
					local entry = remoteList[index]
					if entry and entry.instance and not state.visited[entry.path] then
						probeRemote(entry)
					end
				end
				if state.halted or state.calls >= config.budget or nowElapsed() >= deadline then break end
				-- Nothing callable in this pass: wait for a re-sweep, but never
				-- loop without advancing the clock.
				if state.calls == callsBefore then task.wait(1) end
			end
			state.finished = true
			state.endedAt = nowElapsed()
			if not state.halted then
				if state.calls >= config.budget then
					state.stopReason = string.format("call budget reached (%d)", config.budget)
				elseif nowElapsed() >= deadline then
					state.stopReason = "dump window ended"
				else
					state.stopReason = "every remote probed"
				end
			end
			live("DIRECT " .. statusText())
		end)
	end

	local function stop(reason)
		if state.halted then return end
		state.halted = true
		if not state.finished then
			state.finished = true
			state.endedAt = nowElapsed()
			state.stopReason = reason or "stopped before the budget ran out"
		end
	end

	local function verdictOf(record)
		if record.verdict then return record.verdict end
		if record.calls == 0 then return "skip" end
		return "silent"
	end

	local function score(record)
		return record.answers * 100 + record.returns * 40 + #record.reactions * 10
	end

	local function reportLines()
		local out = {}
		out[#out + 1] = string.format("mode=%s  budget=%d calls  perRemote=%d shapes  gap=%.2fs  settle=%.2fs  timeout=%.1fs",
			config.mode, config.budget, config.perRemote, config.gap, config.settle, config.timeout)
		out[#out + 1] = string.format("window %s..%s  remotes=%d  calls=%d  ok=%d  failed=%d  timeouts=%d  returns=%d  pushed=+%d  reactions=%d",
			state.startedAt and string.format("%.2fs", state.startedAt) or "-",
			state.endedAt and string.format("%.2fs", state.endedAt) or "-",
			state.remotes, state.calls, state.ok, state.failed, state.timeouts,
			state.answers, state.pushes, state.reacted)
		out[#out + 1] = string.format("skipped=%d (no method / no context)  blocked=%d (never called)  stop=%s",
			state.skipped, state.blocked, tostring(state.stopReason))
		out[#out + 1] = ""

		local reacting, quiet = {}, {}
		for _, record in ipairs(state.order) do
			if record.verdict then reacting[#reacting + 1] = record else quiet[#quiet + 1] = record end
		end
		table.sort(reacting, function(a, b) return score(a) > score(b) end)

		out[#out + 1] = string.format("VERDICT: %d of %d called remotes responded (return value, pushed event or state change)",
			#reacting, #state.order)
		if #reacting == 0 then
			out[#out + 1] = "  none. Every call was accepted and ignored: the server does not act on client-sent"
			out[#out + 1] = "  boxes through these remotes. Re-run with _G.FRONTLINES_DIRECT = \"all\" to replay"
			out[#out + 1] = "  the captured packets, or use frontlines.lua for aim/ESP damage instead."
		end
		out[#out + 1] = ""

		local function pushRecord(record)
			out[#out + 1] = string.format("  %-7s %-15s calls=%-2d ok=%-2d err=%-2d timeout=%d returns=%d pushed=+%d  %s",
				verdictOf(record), record.method, record.calls, record.ok, record.failed,
				record.timeouts, record.returns, record.answers, record.path)
			for _, sample in ipairs(record.samples) do out[#out + 1] = "      " .. sample end
			for index = 1, math.min(#record.errors, 3) do out[#out + 1] = "      ERR " .. record.errors[index] end
			if record.skipped then out[#out + 1] = "      skipped: " .. record.skipped end
		end

		if #reacting > 0 then
			out[#out + 1] = "REACTED (start here):"
			for _, record in ipairs(reacting) do pushRecord(record) end
			out[#out + 1] = ""
		end
		if #quiet > 0 then
			out[#out + 1] = "SILENT / SKIPPED:"
			for _, record in ipairs(quiet) do pushRecord(record) end
			out[#out + 1] = ""
		end
		if #state.blockedList > 0 then
			out[#out + 1] = "NEVER CALLED (name matches a moderation / session / commerce path):"
			for index = 1, math.min(#state.blockedList, 30) do out[#out + 1] = "  " .. state.blockedList[index] end
			out[#out + 1] = ""
		end
		out[#out + 1] = "READING THIS: REACTS = the server did something (hp / position / leaderstats moved, or it"
		out[#out + 1] = "pushed an event back). ANSWERS = a RemoteFunction returned a value. Everything else ignored"
		out[#out + 1] = "the call. Those paths are the ones worth a second run with a real payload."
		return out
	end

	statusText = function()
		return string.format("direct=%s calls=%d ok=%d err=%d react=%d %s", config.mode,
			state.calls, state.ok, state.failed, state.reacted,
			state.finished and ("(" .. tostring(state.stopReason) .. ")") or "")
	end

	local function quickLine()
		return string.format("direct calls=%d ok=%d failed=%d returns=%d pushed=+%d reactions=%d  mode=%s",
			state.calls, state.ok, state.failed, state.answers, state.pushes, state.reacted, config.mode)
	end

	local function digest()
		local parts = {}
		for _, record in ipairs(state.order) do
			if record.verdict then
				parts[#parts + 1] = string.format("%s %s:%s calls=%d returns=%d pushed=+%d", verdictOf(record),
					record.path, record.method, record.calls, record.returns, record.answers)
				for index = 1, math.min(#record.samples, 3) do parts[#parts + 1] = "  " .. record.samples[index] end
			end
		end
		if #parts == 0 then return nil end
		return table.concat(parts, "\n")
	end

	return {
		config = config, state = state,
		start = start, stop = stop,
		lines = reportLines, quickLine = quickLine, statusText = statusText, digest = digest,
	}
end)()

--===========================================================================
-- DAMAGE / VALUE EVIDENCE  (who lost hp, when, and right after which click)
--===========================================================================
local EV = {
	damage = {}, values = {}, movement = {}, connections = {},
	humanoids = {}, watched = {}, health = {}, value = {}, max = 240,
}

local function pushEvent(list, line)
	list[#list + 1] = line
	if #list > EV.max then table.remove(list, 1) end
end

local function distanceTo(plr)
	local root = getRoot(plr)
	local localRoot = getRoot(LocalPlayer)
	if not root or not localRoot then return nil end
	local ok, distance = pcall(function() return (root.Position - localRoot.Position).Magnitude end)
	if ok then return distance end
	return nil
end

-- REPORT owns every value the report reads or accumulates during the run:
-- aim samples, shot rows, frame timings and the body snapshot. `visuals` below
-- stays the live ESP/aim state the render loop mutates. Declared here, before
-- watchCombat and recordClick, because they record into it - a local declared
-- later in the chunk would leave those references pointing at a nil global.
local REPORT = {}

local function watchCombat()
	for _, plr in ipairs(Players:GetPlayers()) do
		local character = getCharacter(plr)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and not EV.humanoids[humanoid] then
			EV.humanoids[humanoid] = true
			EV.health[humanoid] = tonumber(humanoid.Health) or 0
			pcall(function()
				EV.connections[#EV.connections + 1] = humanoid.HealthChanged:Connect(function(newHealth)
					local old = EV.health[humanoid] or newHealth
					EV.health[humanoid] = newHealth
					local delta = newHealth - old
					if math.abs(delta) < 0.5 then return end
					local suffix = ""
					if lastClickAt then
						suffix = string.format(" %.3fs after click #%d", nowElapsed() - lastClickAt, clickTotal)
					end
					local distance = distanceTo(plr)
					local line = string.format("%.3fs %s hp %.0f -> %.0f (%+.0f) dist=%s%s",
						nowElapsed(), plr.Name, old, newHealth, delta,
						distance and string.format("%.0f", distance) or "?", suffix)
					pushEvent(EV.damage, line)
					live("DMG " .. line)
				end)
				EV.connections[#EV.connections + 1] = humanoid.Died:Connect(function()
					pushEvent(EV.damage, string.format("%.3fs %s DIED", nowElapsed(), plr.Name))
					live("DIED " .. plr.Name)
				end)
			end)
			-- Movement / anti-cheat telemetry: walkspeed, jump power, humanoid state.
			for _, prop in ipairs({ "WalkSpeed", "JumpPower", "JumpHeight", "HipHeight" }) do
				pcall(function()
					EV.connections[#EV.connections + 1] = humanoid:GetPropertyChangedSignal(prop):Connect(function()
						local okValue, value = pcall(function() return humanoid[prop] end)
						local line = string.format("%.3fs %s %s -> %s", nowElapsed(), plr.Name, prop, tostring(okValue and value or "?"))
						pushEvent(EV.movement, line)
						live("PROP " .. line)
					end)
				end)
			end
			pcall(function()
				EV.connections[#EV.connections + 1] = humanoid.StateChanged:Connect(function(_, newState)
					local line = string.format("%.3fs %s state %s", nowElapsed(), plr.Name, tostring(newState))
					pushEvent(EV.movement, line)
					live("STATE " .. line)
				end)
			end)
		end

		local leaderstats = plr:FindFirstChild("leaderstats")
		if leaderstats then
			local ok, children = pcall(function() return leaderstats:GetChildren() end)
			if ok and children then
				for _, value in ipairs(children) do
					local okValue, isValue = pcall(function() return value:IsA("ValueBase") end)
					if okValue and isValue and not EV.watched[value] then
						EV.watched[value] = true
						EV.value[value] = value.Value
						local okConnect = pcall(function()
							EV.connections[#EV.connections + 1] = value.Changed:Connect(function(newValue)
								local old = EV.value[value]
								EV.value[value] = newValue
								if old == newValue then return end
								local line = string.format("%.3fs %s.%s %s -> %s",
									nowElapsed(), plr.Name, value.Name, tostring(old), tostring(newValue))
								pushEvent(EV.values, line)
								live("VALUE " .. line)
								-- A local score change right after a click is the one
								-- hit signal this client has: player HP lives on the
								-- server and Player.Character is a stub rig.
								if plr == LocalPlayer then pcall(function() REPORT.shotScore(value.Name, old, newValue) end) end
							end)
						end)
						if okConnect then EV.connected = (EV.connected or 0) + 1 end
					end
				end
			end
		end
	end
end

--===========================================================================
-- CLICK EVIDENCE
--===========================================================================
local function playerFromPart(part)
	if not part then return nil end
	local current = part
	for _ = 1, 8 do
		if not current then break end
		local okPlayer, plr = pcall(function() return Players:GetPlayerFromCharacter(current) end)
		if okPlayer and plr then return plr end
		local okParent, parent = pcall(function() return current.Parent end)
		if not okParent then return nil end
		current = parent
	end
	return nil
end

local function rayScan(origin, direction, ignore, maxHits)
	local hits = {}
	local point = origin
	for _ = 1, maxHits do
		local found = nil
		pcall(function()
			local params = nil
			-- Roblox's RaycastParams is a table with .new (type() says "table"), and
			-- the old type()=="function" test was never true there. So the click
			-- ray never ran in game and every shot audit row said onBody=no, even
			-- when Mouse.Target was a soldier head. Accept both shapes.
			if Enum and Enum.RaycastFilterType and Enum.RaycastFilterType.Exclude
				and type(RaycastParams) == "table" and type(RaycastParams.new) == "function" then
				params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = ignore
			end
			if params then
				local result = workspace:Raycast(point, direction * 2000, params)
				if result then
					found = { part = result.Instance, position = result.Position, distance = (result.Position - point).Magnitude }
				end
			end
		end)
		if not found and type(Ray) == "function" then
			pcall(function()
				local part, hitPosition = workspace:FindPartOnRayWithIgnoreList(Ray.new(point, direction * 2000), ignore, false, true)
				if part then
					found = { part = part, position = hitPosition, distance = (hitPosition - point).Magnitude }
				end
			end)
		end
		if not found then break end
		hits[#hits + 1] = found
		-- Step past the surface so the next hit is the player/target behind it.
		point = found.position + direction * 0.5
	end
	return hits
end

-- Declared before recordClick: a local declared further down this chunk is a
-- DIFFERENT variable, and `pcall(visuals.aimLog, ...)` indexes it outside the
-- pcall. That is the "attempt to index nil with 'aimLog'" the 20:58 live log
-- caught at 11.950s: every CLICK threw before its shot line reached the aim log.
local visuals = {
	gui = nil,
	markers = {},
	bodies = {},
	bodyCache = {},
	bodyModels = nil,
	folder = nil,
	connection = nil,
	aiming = false,
	updates = 0,
	lastAim = nil,
	hits = 0,
}

local function recordClick(source)
	local now = nowElapsed()
	if lastClickAt and now - lastClickAt < 0.02 then return end
	clickTotal = clickTotal + 1
	lastClickAt = now

	local parts = {}
	-- Whether the crosshair itself was on a soldier body at the shot, not just
	-- near one: the shot audit needs that fact, and it is free here.
	local rayBody = nil
	local firstRay = nil
	local position, look = nil, nil
	if Camera then
		local okFrame, cframe = pcall(function() return Camera.CFrame end)
		if okFrame and cframe then
			local okPos, camPos = pcall(function() return cframe.Position end)
			local okLook, camLook = pcall(function() return cframe.LookVector end)
			if okPos and okLook then
				position, look = camPos, camLook
				local px, py, pz = xyz(camPos)
				parts[#parts + 1] = string.format("cam=(%.1f,%.1f,%.1f)", px, py, pz)
			end
		end
		local okFov, fov = pcall(function() return Camera.FieldOfView end)
		if okFov and fov then parts[#parts + 1] = string.format("fov=%.0f", fov) end
	end
	if Mouse then
		local okHit, hit = pcall(function() return Mouse.Hit end)
		if okHit and hit then
			local okPos, hitPos = pcall(function() return hit.Position end)
			if okPos and hitPos then
				local hx, hy, hz = xyz(hitPos)
				parts[#parts + 1] = string.format("mouse=(%.1f,%.1f,%.1f)", hx, hy, hz)
			end
		end
		local okTarget, target = pcall(function() return Mouse.Target end)
		if okTarget and target then parts[#parts + 1] = "target=" .. fullName(target) end
	end

	local weapon, weaponSource = localWeapon()
	if weapon then
		parts[#parts + 1] = string.format("weapon=%s(%s)", weapon.Name, tostring(weaponSource))
	end

	if position and look then
		-- The viewmodel lives in Workspace and sits in front of the camera, so it
		-- must be excluded or every ray just reports your own gun.
		local ignored = {}
		local character = getCharacter(LocalPlayer)
		if character then ignored[#ignored + 1] = character end
		local heldWeapon = localWeapon()
		if heldWeapon then ignored[#ignored + 1] = heldWeapon end
		-- The first-person viewmodel is a Workspace model about a stud in front of
		-- the camera. It swallowed the first ray hit, so every click read
		-- "target=Workspace.Model.mp5_default_upper_receiver..." and the shot audit
		-- said onBody=no while the crosshair was on a head. Anything that close
		-- that is not a soldier body is the viewmodel: exclude it.
		pcall(function()
			for _, node in ipairs(workspace:GetChildren()) do
				if node ~= character and node ~= heldWeapon then
					local okClass, class = pcall(function() return node.ClassName end)
					if okClass and class == "Model"
						and not string.find(string.lower(tostring(node.Name)), "soldier", 1, true) then
						local okPivot, pivot = pcall(function() return node:GetPivot().Position end)
						if okPivot and pivot and (pivot - position).Magnitude < 6 then
							ignored[#ignored + 1] = node
						end
					end
				end
			end
		end)
		local hits = rayScan(position, look, ignored, 4)
		local rayLabels = {}
		for index, hit in ipairs(hits) do
			local plr = playerFromPart(hit.part)
			if REPORT.partIsBody(hit.part) then rayBody = true end
			local label = string.format("#%d %s dist=%.0f", index, fullName(hit.part), hit.distance or 0)
			if plr then label = label .. " player=" .. plr.Name .. (plr == LocalPlayer and " SELF" or "") end
			if index == 1 then firstRay = label end
			rayLabels[#rayLabels + 1] = label
		end
		if #rayLabels > 0 then
			parts[#parts + 1] = "ray " .. table.concat(rayLabels, " ")
		end
	end

	local alive = localAlive()
	if alive and weapon then fireClicks = fireClicks + 1 end
	parts[#parts + 1] = string.format("alive=%s (%s)", tostring(alive), source)
	local line = string.format("#%d %s", clickTotal, table.concat(parts, " "))
	clicks[#clicks + 1] = line
	live("CLICK " .. line)
	-- The aim log gets the one line that answers "did the crosshair sit on the
	-- target when the shot went out": the aim's own last measurement.
	pcall(visuals.aimLog, string.format("shot #%d aiming=%s tgt=%s dist=%s ang=%s writes=%d mode=%s err=%s",
		clickTotal, tostring(visuals.aiming == true or visuals.polled == true),
		tostring(visuals.lastAim),
		visuals.aimDistance and string.format("%.0f", visuals.aimDistance) or "none",
		visuals.aimAngleNow and string.format("%.1f", visuals.aimAngleNow) or "none",
		visuals.camWrites or 0, tostring(visuals.mouseMode),
		visuals.writeErrorLast and string.format("%.1f", visuals.writeErrorLast) or "?"))
	pcall(REPORT.shotRecord, clickTotal, source, rayBody, firstRay)
end

local function connectInput()
	local okInput, UserInputService = pcall(function() return game:GetService("UserInputService") end)
	if okInput and UserInputService then
		pcall(function()
			inputConnections[#inputConnections + 1] = UserInputService.InputBegan:Connect(function(input, processed)
				if processed then return end
				local okType, inputType = pcall(function() return input.UserInputType end)
				if okType and inputType and string.find(tostring(inputType), "MouseButton1", 1, true) then
					recordClick("mouse")
				end
			end)
		end)
	end
	if Mouse then
		pcall(function()
			inputConnections[#inputConnections + 1] = Mouse.Button1Down:Connect(function()
				recordClick("mouse-fallback")
			end)
		end)
	end
	-- Bunnyhop / movement reversing: the jump request is the input the game sees.
	pcall(function()
		local inputService = game:GetService("UserInputService")
		inputConnections[#inputConnections + 1] = inputService.JumpRequest:Connect(function()
			pushEvent(EV.movement, string.format("%.3fs JUMP request", nowElapsed()))
			live("JUMP request")
		end)
	end)
end

--===========================================================================
-- CONTEXT / SNAPSHOTS
--===========================================================================
local function contextLines()
	local lines = {}
	lines[#lines + 1] = "placeId=" .. tostring(game.PlaceId)
	lines[#lines + 1] = "gameId=" .. tostring(game.GameId)
	lines[#lines + 1] = "jobId=" .. tostring(game.JobId)
	lines[#lines + 1] = "creatorId=" .. tostring(game.CreatorId)
	lines[#lines + 1] = "playerCount=" .. tostring(#Players:GetPlayers())
	lines[#lines + 1] = "respawnTime=" .. tostring(Players.RespawnTime)
	lines[#lines + 1] = "characterAutoLoads=" .. tostring(Players.CharacterAutoLoads)
	lines[#lines + 1] = "localPlayer=" .. LocalPlayer.Name .. " userId=" .. tostring(LocalPlayer.UserId)
	lines[#lines + 1] = "workspace.StreamingEnabled=" .. tostring(workspace.StreamingEnabled)
	lines[#lines + 1] = "workspace.attributes: " .. table.concat(attributesOf(workspace) or { "none" }, " ")
	local replicatedFirst = service("ReplicatedFirst")
	if replicatedFirst then
		-- Not every client build has this member; a raw index threw and killed
		-- the whole report at 20:20.
		local okFlag, flag = pcall(function() return replicatedFirst.RemoveDefaultLoadingGuiTree end)
		lines[#lines + 1] = "ReplicatedFirst.RemoveDefaultLoadingGuiTree=" .. (okFlag and tostring(flag) or "unavailable")
	end
	local ping = nil
	pcall(function()
		local stats = service("Stats")
		if stats then ping = stats.Network.ServerStatsItem["Data Ping"]:GetValue() end
	end)
	lines[#lines + 1] = "ping=" .. tostring(ping)
	if Camera then
		local okPos, position = pcall(function() return Camera.CFrame.Position end)
		if okPos then
			local px, py, pz = xyz(position)
			lines[#lines + 1] = string.format("camera pos=%.2f,%.2f,%.2f fov=%s", px, py, pz, tostring(Camera.FieldOfView))
		end
		local okViewport, viewport = pcall(function() return Camera.ViewportSize end)
		if okViewport and viewport then
			lines[#lines + 1] = string.format("viewport=%dx%d", viewport.X, viewport.Y)
		end
	end
	local executor = "unknown"
	pcall(function() executor = tostring(identifyexecutor()) end)
	lines[#lines + 1] = "executor=" .. executor
	return lines
end

local function lightingLines()
	local lines = {}
	for _, name in ipairs({ "Ambient", "OutdoorAmbient", "Brightness", "ClockTime", "GlobalShadows", "FogEnd", "FogStart", "FogColor" }) do
		local ok, value = pcall(function() return Lighting[name] end)
		if ok and value ~= nil then lines[#lines + 1] = name .. "=" .. fmt(value) end
	end
	return lines
end

local function teamLines()
	local lines = {}
	local teamsService = service("Teams")
	local ok, teams = false, nil
	if teamsService then
		ok, teams = pcall(function() return teamsService:GetChildren() end)
	end
	if not ok or not teams then return { "Teams unavailable" } end
	for _, team in ipairs(teams) do
		local members = {}
		local okPlayers, teamPlayers = pcall(function() return team:GetPlayers() end)
		if okPlayers and teamPlayers then
			for _, plr in ipairs(teamPlayers) do members[#members + 1] = plr.Name end
		end
		local okColor, color = pcall(function() return team.TeamColor end)
		lines[#lines + 1] = string.format("%s color=%s members=[%s]", team.Name,
			okColor and fmt(color) or "?", table.concat(members, ","))
	end
	if #lines == 0 then lines[#lines + 1] = "no teams" end
	return lines
end

local function remoteInventoryLines()
	local lines = {}
	local ordered = {}
	for _, entry in ipairs(remoteList) do ordered[#ordered + 1] = entry end
	table.sort(ordered, function(a, b) return a.path < b.path end)
	lines[#lines + 1] = string.format("REMOTE INVENTORY: %d (sweep)", #ordered)
	for _, entry in ipairs(ordered) do
		local stat = callStats[entry.path]
		local inStat = incomingStats[entry.path]
		local shotTag = looksLikeShot(entry.path) and " SHOT-CANDIDATE" or ""
		lines[#lines + 1] = string.format("  %-64s %-18s out=%-4d in=%-4d listeners=%s%s%s",
			entry.path, entry.class,
			stat and stat.count or 0, inStat and inStat.count or 0,
			tostring(entry.listeners), shotTag,
			entry.attributes and (" attrs[" .. table.concat(entry.attributes, " ") .. "]") or "")
	end
	return lines
end

local function moduleLines()
	local lines = {}
	lines[#lines + 1] = string.format("MODULESCRIPTS: %d", #moduleList)
	for _, entry in ipairs(moduleList) do
		lines[#lines + 1] = string.format("  %-84s bytecode=%s", entry.path, tostring(entry.bytecode))
	end
	if #moduleList == 0 then lines[#lines + 1] = "  none found" end
	return lines
end

local function gcLines()
	local lines = {}
	if type(getgc) ~= "function" then
		lines[#lines + 1] = "getgc unavailable in this executor"
		return lines
	end
	local loose = {}
	local ok = pcall(function()
		for _, object in ipairs(getgc(true)) do
			if type(object) == "table" then
				for _, value in pairs(object) do
					if typeName(value) == "Instance" then
						local okClass, class = pcall(function() return value.ClassName end)
						if okClass and REMOTE_CLASSES[class] then
							local okParent, parent = pcall(function() return value.Parent end)
							if not okParent or not parent then
								loose[#loose + 1] = class .. " " .. fullName(value)
							end
						end
					end
				end
			end
		end
	end)
	if not ok then
		lines[#lines + 1] = "gc scan failed"
		return lines
	end
	lines[#lines + 1] = string.format("UNPARENTED REMOTES: %d", #loose)
	for index = 1, math.min(#loose, 60) do lines[#lines + 1] = "  " .. loose[index] end
	return lines
end

local treeLines = {}
local treeCounter = { remotes = 0, modules = 0 }

local function walk(root, depth, maxDepth, lines, limit)
	if #lines >= limit then return end
	local ok, children = pcall(function() return root:GetChildren() end)
	if not ok or not children then return end
	for _, child in ipairs(children) do
		if #lines >= limit then
			lines[#lines + 1] = "... output cap reached"
			return
		end
		local okClass, class = pcall(function() return child.ClassName end)
		class = okClass and class or "?"
		local indent = string.rep("  ", depth)
		local extra = {}
		local attributes = attributesOf(child)
		if attributes then extra[#extra + 1] = "[" .. table.concat(attributes, " ") .. "]" end
		local tags = tagsOf(child)
		if tags then extra[#extra + 1] = "tags=" .. tags end
		if class == "Part" or class == "MeshPart" or class == "WedgePart" then
			local okPos, position = pcall(function() return child.Position end)
			if okPos and position then
				local px, py, pz = xyz(position)
				extra[#extra + 1] = string.format("pos=%.1f,%.1f,%.1f", px, py, pz)
			end
			local okSize, size = pcall(function() return child.Size end)
			if okSize and size then
				local sx, sy, sz = xyz(size)
				extra[#extra + 1] = string.format("size=%.1f,%.1f,%.1f", sx, sy, sz)
			end
		end
		lines[#lines + 1] = string.format("%s%s [%s]%s", indent, child.Name, class,
			#extra > 0 and (" " .. table.concat(extra, " ")) or "")
		if REMOTE_CLASSES[class] then
			treeCounter.remotes = treeCounter.remotes + 1
			noteRemote(child)
			lines[#lines + 1] = string.format("%s  -> REMOTE path=%s listeners=%s",
				indent, fullName(child), tostring(connectionCount(child, class)))
		elseif class == "ModuleScript" then
			treeCounter.modules = treeCounter.modules + 1
			local bytecode = nil
			if type(getscriptbytecode) == "function" then
				local okByte, code = pcall(getscriptbytecode, child)
				if okByte and type(code) == "string" then bytecode = #code end
			end
			moduleList[#moduleList + 1] = { path = fullName(child), bytecode = bytecode }
		end
		if depth < maxDepth then
			walk(child, depth + 1, maxDepth, lines, limit)
		end
	end
end

local function weaponLines()
	local lines = {}
	local weapon, source = localWeapon()
	if not weapon then
		lines[#lines + 1] = "no local weapon found (Tool or model named after you)"
	else
		lines[#lines + 1] = string.format("local weapon=%s (%s) class=%s", weapon.Name, tostring(source), tostring(weapon.ClassName))
		local attributes = attributesOf(weapon)
		if attributes then lines[#lines + 1] = "attributes: " .. table.concat(attributes, " ") end
		local okChildren, children = pcall(function() return weapon:GetChildren() end)
		if okChildren and children then
			local names = {}
			for index = 1, math.min(#children, 60) do
				names[#names + 1] = children[index].Name .. "[" .. tostring(children[index].ClassName) .. "]"
			end
			lines[#lines + 1] = "children: " .. (#names > 0 and table.concat(names, " ") or "none")
		end
	end
	lines[#lines + 1] = "tool activations: " .. tostring(toolActivations)
	for index = math.max(1, #toolLines - 14), #toolLines do lines[#lines + 1] = "  " .. toolLines[index] end
	return lines
end

local function shotsSeenLines()
	local lines = {}
	lines[#lines + 1] = string.format("outgoing FireServer=%d  InvokeServer=%d  dot-lookups=%d  wrapped=%d",
		fireServerCalls, invokeServerCalls, dotLookups, wrappedCalls)
	lines[#lines + 1] = string.format("incoming events=%d  shot/hit-like=%d", incomingTotal, hitEvents)
	lines[#lines + 1] = string.format("tool activations=%d  clicks=%d (%d while alive with a weapon)  clicks followed by a call=%d",
		toolActivations, clickTotal, fireClicks, clicksWithCall)
	if clickTotal > 0 then
		for index = math.max(1, #clicks - 9), #clicks do lines[#lines + 1] = "  " .. clicks[index] end
	end
	if clickTotal == 0 and toolActivations == 0 then
		lines[#lines + 1] = "No click and no Tool.Activated was seen - either no shot was fired or the game does not use Tools."
	elseif shotTotal == 0 and fireServerCalls == 0 then
		lines[#lines + 1] = "Shots happened but no outgoing remote was recorded; check HOOK DIAGNOSTICS and the incoming events."
	end
	return lines
end

local function callLines()
	local lines = {}
	local ordered = {}
	for _, stat in pairs(callStats) do ordered[#ordered + 1] = stat end
	table.sort(ordered, function(a, b)
		if a.shotCount ~= b.shotCount then return a.shotCount > b.shotCount end
		return a.count > b.count
	end)
	lines[#lines + 1] = string.format("TOTALS: %d outgoing calls, %d shot-like", callTotal, shotTotal)
	lines[#lines + 1] = ""
	for _, stat in ipairs(ordered) do
		local kinds = {}
		for kind, count in pairs(stat.kinds) do kinds[#kinds + 1] = kind .. "x" .. count end
		local arity = {}
		for count, times in pairs(stat.arity) do arity[#arity + 1] = count .. "x" .. times end
		table.sort(arity)
		lines[#lines + 1] = string.format("  %-58s %-18s calls=%-4d shots=%-3d types=%s arity=%s kinds=%s",
			stat.path, tostring(stat.class), stat.count, stat.shotCount, tostring(stat.types),
			table.concat(arity, ","), table.concat(kinds, " "))
		for _, sampleText in ipairs(stat.samples) do
			lines[#lines + 1] = "      " .. sampleText
		end
	end
	if #ordered == 0 then lines[#lines + 1] = "  none (no FireServer/InvokeServer reached the hooks)" end
	if #shotLines > 0 then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "LAST SHOT-LIKE CALLS (newest last):"
		for index = math.max(1, #shotLines - 39), #shotLines do lines[#lines + 1] = "  " .. shotLines[index] end
	end
	if #returnLines > 0 then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "INVOKE RETURNS (last " .. tostring(#returnLines) .. "):"
		for index = math.max(1, #returnLines - 29), #returnLines do lines[#lines + 1] = "  " .. returnLines[index] end
	end
	return lines
end

local function incomingLines()
	local lines = {}
	local ordered = {}
	for _, stat in pairs(incomingStats) do ordered[#ordered + 1] = stat end
	table.sort(ordered, function(a, b) return a.count > b.count end)
	lines[#lines + 1] = string.format("INCOMING EVENTS: %d total, shot/hit-like %d", incomingTotal, hitEvents)
	for _, stat in ipairs(ordered) do
		local kinds = {}
		for kind, count in pairs(stat.kinds or {}) do kinds[#kinds + 1] = kind .. "x" .. count end
		lines[#lines + 1] = string.format("  %-64s x%-5d types=%s %s", stat.path, stat.count,
			tostring(stat.types), table.concat(kinds, " "))
		for _, sampleText in ipairs(stat.samples) do
			lines[#lines + 1] = "      " .. sampleText
		end
	end
	if #ordered == 0 then lines[#lines + 1] = "  none" end
	return lines
end

local function shapeLines()
	local lines = {}
	local ordered = {}
	for _, stat in pairs(callStats) do
		if stat.shotCount > 0 then ordered[#ordered + 1] = stat end
	end
	table.sort(ordered, function(a, b) return a.shotCount > b.shotCount end)
	for _, stat in ipairs(ordered) do
		lines[#lines + 1] = string.format("%s  calls=%d shots=%d", stat.path, stat.count, stat.shotCount)
		for kind, count in pairs(stat.kinds) do
			lines[#lines + 1] = string.format("  KIND %s x%d -> %s", kind, count, tuningHint(kind))
		end
		lines[#lines + 1] = "  argument types: " .. tostring(stat.types)
		for _, sampleText in ipairs(stat.samples) do
			lines[#lines + 1] = "  sample: " .. sampleText
		end
		lines[#lines + 1] = ""
	end
	if #ordered == 0 then lines[#lines + 1] = "no shot-like outgoing calls to describe" end
	return lines
end

local function hookLines()
	local lines = {}
	lines[#lines + 1] = "hooks=" .. hookStatus
	lines[#lines + 1] = "hook api: namecall=" .. tostring(namecallVia or "none") .. "  index=" .. tostring(indexVia or "none") ..
		"  (hookmetamethod is the reliable one; rawset can be a silent no-op)"
	lines[#lines + 1] = "namecall self-test=" .. namecallSelfTest .. "  intercepted=" .. tostring(namecallTotal)
	lines[#lines + 1] = "index self-test=" .. indexSelfTest .. "  reads=" .. tostring(indexTotal) ..
		"  FireServer/InvokeServer lookups=" .. tostring(dotLookups)
	lines[#lines + 1] = string.format("FireServer recorded=%d  InvokeServer recorded=%d  via __index wrapper=%d",
		fireServerCalls, invokeServerCalls, wrappedCalls)
	local ordered = {}
	for name, count in pairs(methodCounts) do ordered[#ordered + 1] = { name = name, count = count } end
	table.sort(ordered, function(a, b) return a.count > b.count end)
	local top = {}
	for index = 1, math.min(#ordered, 15) do top[#top + 1] = ordered[index].name .. "x" .. ordered[index].count end
	lines[#lines + 1] = "methods seen: " .. (#top > 0 and table.concat(top, " ") or "none")
	if namecallHook and namecallSelfTest ~= "passed" then
		lines[#lines + 1] = "WARNING: __namecall is installed but never ran; namecall traffic is invisible."
	end
	if indexHook and indexSelfTest ~= "passed" then
		lines[#lines + 1] = "WARNING: __index is installed but never ran; dot-called FireServer is invisible."
	end
	if fireServerCalls == 0 and dotLookups == 0 and clickTotal > 0 then
		lines[#lines + 1] = "No FireServer was recorded despite clicks. Either shots go through a path these hooks do not see (server-side hitreg), or the game cached remote.FireServer before the dump started."
		lines[#lines + 1] = "Try again: rejoin, run this dump before the first shot, then shoot."
	end
	if fireServerCalls == 0 and clickTotal > 0 then
		local okWeapon, weaponNow = pcall(localWeapon)
		if not okWeapon or not weaponNow then
			lines[#lines + 1] = "No local weapon (Tool/viewmodel) existed during the run: clicks were unarmed. Pick/equip a gun, then run the dump again."
		end
	end
	if sweepErrors > 0 then
		lines[#lines + 1] = "sweep errors=" .. tostring(sweepErrors) .. " (unreadable instances were skipped, the rest still worked)"
	end
	return lines
end

local function remoteShapeNotes()
	local lines = {}
	local buffers = 0
	for _, stat in pairs(incomingStats) do
		if stat.types and string.find(stat.types, "buffer", 1, true) then
			buffers = buffers + 1
			lines[#lines + 1] = stat.path .. " carries buffers (custom netcode)"
		end
	end
	for _, stat in pairs(callStats) do
		if stat.types and string.find(stat.types, "buffer", 1, true) then
			buffers = buffers + 1
			lines[#lines + 1] = stat.path .. " outgoing carries buffers"
		end
	end
	if buffers == 0 then lines[#lines + 1] = "no buffer-typed traffic seen" end
	return lines
end

local function networkLines()
	local lines = {}
	local ordered = {}
	for path, stat in pairs(incomingStats) do ordered[#ordered + 1] = { path = path, stat = stat } end
	table.sort(ordered, function(a, b) return a.stat.count > b.stat.count end)
	lines[#lines + 1] = string.format("incoming streams=%d events=%d packet-capture samples=%d", #ordered, incomingTotal, #packetLines)
	for _, entry in ipairs(ordered) do
		local sizeText = {}
		if entry.stat.sizes then
			local sizes = {}
			for size, count in pairs(entry.stat.sizes) do sizes[#sizes + 1] = { size = size, count = count } end
			table.sort(sizes, function(a, b) return a.count > b.count end)
			for index = 1, math.min(#sizes, 6) do sizeText[#sizeText + 1] = sizes[index].size .. "B x" .. sizes[index].count end
		end
		lines[#lines + 1] = string.format("  %s  events=%d  types=%s  sizes=[%s]", entry.path, entry.stat.count,
			tostring(entry.stat.types), table.concat(sizeText, " "))
		for index = 1, math.min(#entry.stat.samples, 3) do
			lines[#lines + 1] = "    sample: " .. entry.stat.samples[index]
		end
	end
	if #ordered == 0 then lines[#lines + 1] = "no incoming events" end
	return lines
end

local function damageLines()
	local lines = {}
	if #EV.damage == 0 then
		lines[#lines + 1] = "no health changes seen (server-side hitreg, or nobody took damage in the window)"
		return lines
	end
	lines[#lines + 1] = string.format("%d hp/death events (newest last); a damage right after a click is hitreg on the normal path", #EV.damage)
	for index = math.max(1, #EV.damage - 60), #EV.damage do
		lines[#lines + 1] = "  " .. EV.damage[index]
	end
	return lines
end

local function valueLines()
	local lines = {}
	if #EV.values == 0 then
		lines[#lines + 1] = "no leaderstats changes seen"
		return lines
	end
	lines[#lines + 1] = string.format("%d leaderstats changes (newest last)", #EV.values)
	for index = math.max(1, #EV.values - 60), #EV.values do
		lines[#lines + 1] = "  " .. EV.values[index]
	end
	return lines
end

local function weaponModelLines()
	local lines = {}
	local ok, models = pcall(function() return workspace:GetChildren() end)
	if not ok or not models then return { "workspace unavailable" } end
	local found = 0
	for _, model in ipairs(models) do
		local okModel, isModel = pcall(function() return model:IsA("Model") end)
		if okModel and isModel and not model:FindFirstChildOfClass("Humanoid") and modelLooksLikeWeapon(model) then
			found = found + 1
			if found <= 20 then
				local partCount = 0
				local names = {}
				pcall(function()
					for _, descendant in ipairs(model:GetDescendants()) do
						if descendant:IsA("BasePart") then
							partCount = partCount + 1
							if #names < 10 then names[#names + 1] = descendant.Name end
						end
					end
				end)
				lines[#lines + 1] = string.format("%s parts=%d [%s]", fullName(model), partCount, table.concat(names, ", "))
			end
		end
	end
	if found == 0 then lines[#lines + 1] = "no viewmodel/weapon model in workspace (name or part names not recognised)" end
	return lines
end

-- ESP/aimbot state lives here so the report builders can read it.
local CONFIG = {
	esp = true, -- auto-toggled: always on, no key
	aimbot = true,
	aimKey = "MouseButton2", -- hold right mouse to aim
	aimFov = 260,
	aimAngle = 20, -- degrees from the crosshair; independent of WorldToViewportPoint
	aimSmooth = 0.45,
	aimSensitivity = 1, -- multiplier on the pixel delta sent to mousemoverel
	aimMaxPixel = 60, -- per-frame cap on that delta
	maxDistance = 1500,
	teamCheck = true, -- filters bodies whose uniform colour matches the local body
	silentAim = true, -- rewrite the bullet velocity at spawn: the only path that moves the shot
	moveView = false, -- also turn the camera; off keeps the picture still while silent aim fires
}

local function visualState()
	if not visuals.gui then return "off" end
	local count = 0
	for _ in pairs(visuals.bodies) do count = count + 1 end
	return string.format("on parent=%s frames=%d bodies=%d enemies=%d drawn=%d held=%s bound=%s err=%s",
		tostring(visuals.parent), visuals.updates, count, visuals.enemyCount or 0, visuals.bodyDrawn or 0,
		tostring(visuals.aiming or visuals.polled), tostring(visuals.bound), tostring(visuals.error))
end

local function visualLines()
	local lines = {}
	lines[#lines + 1] = string.format("esp=%s  aimbot=%s  hold=%s  fov=%dpx  smooth=%.2f  teamCheck=%s  maxDist=%d",
		tostring(CONFIG.esp), tostring(CONFIG.aimbot), CONFIG.aimKey, CONFIG.aimFov, CONFIG.aimSmooth,
		tostring(CONFIG.teamCheck), CONFIG.maxDistance)
	lines[#lines + 1] = string.format("overlay=%s  frames=%d  aim frames=%d  last target=%s",
		visualState(), visuals.updates, visuals.hits, tostring(visuals.lastAim))
	-- Slots come from PKT, not from the render loop, so the report still shows
	-- whether the stream was tracked even if the overlay never mounted.
	local liveSlots, newest = 0, nil
	for _, slot in pairs(PKT.slots) do
		liveSlots = liveSlots + 1
		if not newest or slot.seen > newest then newest = slot.seen end
	end
	lines[#lines + 1] = string.format("bodies: present=%d enemies=%d unknown=%d drawn=%d  local body found=%s  uniform-colour team signal=%s  marker team signal=%s  teamCheck=%s",
		visuals.bodyTotal or 0, visuals.enemyCount or 0, visuals.enemyUnknown or 0, visuals.bodyDrawn or 0,
		tostring(visuals.localBody), tostring(visuals.colourSignal), tostring(visuals.guiSignal),
		tostring(CONFIG.teamCheck))
	if not (visuals.colourSignal or visuals.localBody) then
		lines[#lines + 1] = "no team signal: bodies are drawn cyan and labelled PLAYER, never ENEMY; see GAME _G STATE for the source to read teams from"
	end
	lines[#lines + 1] = "team enum: " .. (visuals.teamEnum and table.concat(visuals.teamEnum, ", ")
		or "not readable (module absent, not loaded, or require failed)")
	lines[#lines + 1] = string.format("packet fallback: slots=%d tracked=%d drawn=%d  newest slot=%.1fs ago",
		liveSlots, PKT.slotCount, 		visuals.packetDrawn or 0,
		newest and (nowElapsed() - newest) or -1)
	lines[#lines + 1] = string.format("aim path: mouse=%s dead=%s mode=%s  asked=%.1f deg applied=%.1f deg  takeovers=%d camWrites=%d  phases=%s preRender=%s writes=%d flips=%d  maxPixel=%d  DepthMode=%s",
		type(mousemoverel) == "function" and "available" or "missing",
		tostring(visuals.mouseDead == true),
		visuals.mouseDead and "camera" or (visuals.mouseMode or "plain"),
		visuals.aimAskTotal or 0, visuals.aimAppliedTotal or 0,
		visuals.takeovers or 0, visuals.camWrites or 0,
		(string.gsub(visuals.phases or "", "^%+", "")),
		tostring(visuals.preRenderBound == true),
		visuals.preRenderWrites or 0, visuals.camTypeFlips or 0, CONFIG.aimMaxPixel or 60,
		visuals.depthMode or "not created")
	if (visuals.writeErrors or 0) > 0 then
		lines[#lines + 1] = string.format("view: avg=%.1f deg last=%.1f deg off target after our write (n=%d) - near 0 means the frame is rendered aimed",
			(visuals.writeError or 0) / visuals.writeErrors, visuals.writeErrorLast or 0, visuals.writeErrors)
	end
	lines[#lines + 1] = string.format("agent: %s  aim state: %s  hits: %s",
		tostring(workspace.GetAttribute and workspace:GetAttribute("FL_AGENT")),
		tostring(workspace.GetAttribute and workspace:GetAttribute("FL_AIMSTATE")),
		tostring(workspace.GetAttribute and workspace:GetAttribute("FL_SILENT_HITS")))
	lines[#lines + 1] = string.format("silent aim: installed=%s event=%s hits=%d err=%s",
		tostring(visuals.silentOk == true), tostring(visuals.silentEvent), visuals.silentHits or 0,
		tostring(visuals.silentErr))
	lines[#lines + 1] = "aim log file: " .. tostring(visuals.aimIO and visuals.aimIO.path or "off (executor cannot write)")
	if (visuals.aimVisible or 0) + (visuals.aimBlocked or 0) > 0 then
		lines[#lines + 1] = string.format("aim targets: visible=%d blocked=%d (a blocked body is deprioritised, never picked over a visible one)",
			visuals.aimVisible or 0, visuals.aimBlocked or 0)
	end
	if (visuals.takeovers or 0) > 0 then
		lines[#lines + 1] = "camera writes are applied in every sampleable phase (sim=Heartbeat, first=first render step, pre=PreRender); flips>0 means the game re-asserted CameraType and fought the takeover"
	end
	local cost = REPORT.cost
	if cost then
		local function avgCost(name)
			local entry = cost[name]
			if not entry or entry.n == 0 then return 0 end
			return entry.sum / entry.n
		end
		lines[#lines + 1] = string.format("frame cost: update=%.2f ms  aim=%.2f ms  trace=%.2f ms  flush=%.2f ms (avg over the run)",
			avgCost("visuals"), avgCost("aim"), avgCost("trace"), avgCost("flush"))
	end
	lines[#lines + 1] = "Player.Character is a 1x1x1 stub rig in this game; ESP and aim use the Workspace.soldier_model bodies, and the packet slots are only a fallback for when no body is replicated"
	if not visuals.gui then
		lines[#lines + 1] = "No overlay ScreenGui (the FOV ring is missing); ESP itself is world-space and still runs."
	end
	return lines
end

local function movementLines()
	local lines = {}
	if #EV.movement == 0 then
		lines[#lines + 1] = "no movement/state events (no jump requests, state changes or property writes seen)"
		return lines
	end
	lines[#lines + 1] = string.format("%d movement/state events (newest last)", #EV.movement)
	for index = math.max(1, #EV.movement - 60), #EV.movement do
		lines[#lines + 1] = "  " .. EV.movement[index]
	end
	return lines
end

--===========================================================================
-- Frame-level local state, independent of the per-second SAMPLE. This is the
-- data fly/bhop/spinbot tuning needs: position, velocity, view angles, floor
-- material and the server clock in one aligned row, at TRACE.hz per second.
local function traceLocal()
	local now = nowElapsed()
	if now - TRACE.last < 1 / TRACE.hz then return end
	TRACE.last = now
	local character = getCharacter(LocalPlayer)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and (character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Torso"))
	if not root then return end
	local okPos, position = pcall(function() return root.Position end)
	if not okPos or not position then return end
	local px, py, pz = xyz(position)
	local vx, vy, vz = 0, 0, 0
	local okVel, velocity = pcall(function() return root.AssemblyLinearVelocity or root.Velocity end)
	if okVel and velocity then vx, vy, vz = xyz(velocity) end
	local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
	local state = "?"
	local floor = "?"
	local health = 0
	if humanoid then
		local okState, humanoidState = pcall(function() return humanoid:GetState() end)
		if okState and humanoidState then state = tostring(humanoidState):gsub("Enum.HumanoidStateType.", "") end
		pcall(function() floor = tostring(humanoid.FloorMaterial):gsub("Enum.Material.", "") end)
		local okHealth, healthValue = pcall(function() return humanoid.Health end)
		if okHealth and healthValue then health = healthValue end
	end
	local lx, ly, lz, fov = 0, 0, 0, 0
	if Camera then
		pcall(function()
			lx, ly, lz = xyz(Camera.CFrame.LookVector)
			fov = Camera.FieldOfView
		end)
	end
	local mx, my, mz = 0, 0, 0
	if humanoid then
		pcall(function() mx, my, mz = xyz(humanoid.MoveDirection) end)
	end
	local line = string.format(
		"%9.3f srv=%.3f pos=%.2f,%.2f,%.2f vel=%.2f,%.2f,%.2f |v|=%.2f look=%.3f,%.3f,%.3f move=%.2f,%.2f,%.2f fov=%.0f state=%s hp=%.0f floor=%s",
		now, serverNow() or -1, px, py, pz, vx, vy, vz, speed, lx, ly, lz, mx, my, mz, fov, state, health, floor)
	TRACE.seq = TRACE.seq + 1
	TRACE.list[((TRACE.seq - 1) % TRACE.max) + 1] = line
	TRACE.frames = TRACE.frames + 1

	-- Anomalies worth seeing while playing: fly, speed and teleport signatures.
	if TRACE.lastPos then
		local dx = px - TRACE.lastPos[1]
		local dy = py - TRACE.lastPos[2]
		local dz = pz - TRACE.lastPos[3]
		local moved = math.sqrt(dx * dx + dy * dy + dz * dz)
		if moved > 25 then
			TRACE.teleports = TRACE.teleports + 1
			live(string.format("TELEPORT %.1f studs in one trace step at %.1f,%.1f,%.1f", moved, px, py, pz))
		end
	end
	TRACE.lastPos = { px, py, pz }
	if speed > TRACE.maxSpeed then TRACE.maxSpeed = speed end
	if speed > 45 and speed > TRACE.lastSpeed + 5 then
		live(string.format("SPEED %.1f studs/s (walk max 16) pos=%.1f,%.1f,%.1f", speed, px, py, pz))
	end
	TRACE.lastSpeed = speed
	if py > TRACE.maxHeight then TRACE.maxHeight = py end
end

function TRACE.lines(limit)
	local lines = {}
	limit = math.max(1, math.min(limit or TRACE.max, TRACE.max))
	local total = TRACE.seq
	local from = math.max(1, total - limit + 1)
	for seq = from, total do
		local line = TRACE.list[((seq - 1) % TRACE.max) + 1]
		if line then lines[#lines + 1] = line end
	end
	return lines
end

--===========================================================================
-- LIVE SAMPLING
--===========================================================================
local samples = {}

local function sample()
	pcall(watchWeapon)
	local alive, health = localAlive()
	local position = "?"
	local root = getRoot(LocalPlayer)
	if root then
		local okPos, value = pcall(function() return root.Position end)
		if okPos and value then position = string.format("%.0f,%.0f,%.0f", xyz(value)) end
	end
	local weapon = localWeapon()
	local players = 0
	local aliveCount = 0
	for _, plr in ipairs(Players:GetPlayers()) do
		players = players + 1
		local character = getCharacter(plr)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local hp = humanoid and tonumber(humanoid.Health) or 0
		if hp > 0 then aliveCount = aliveCount + 1 end
	end
	local fov = "?"
	if Camera then
		local okFov, value = pcall(function() return Camera.FieldOfView end)
		if okFov and value then fov = string.format("%.0f", value) end
	end
	local humanoid = getCharacter(LocalPlayer) and getCharacter(LocalPlayer):FindFirstChildOfClass("Humanoid")
	local velocity = 0
	if root then
		local okVelocity, value = pcall(function() return root.AssemblyLinearVelocity or root.Velocity end)
		if okVelocity and value then velocity = value.Magnitude end
	end
	local walkSpeed = humanoid and humanoid.WalkSpeed or 0
	local jumpPower = 0
	if humanoid then
		local okJump, value = pcall(function() return humanoid.JumpPower end)
		if okJump and value then jumpPower = value end
	end
	local state = "?"
	if humanoid then
		local okState, humanoidState = pcall(function() return humanoid:GetState() end)
		if okState and humanoidState then state = tostring(humanoidState):gsub("Enum.HumanoidStateType.", "") end
	end
	local elapsedNow = nowElapsed()
	local lookText = "-"
	if Camera then
		local okLook, look = pcall(function() return Camera.CFrame.LookVector end)
		if okLook and look then
			local lx, ly, lz = xyz(look)
			lookText = string.format("%.2f,%.2f,%.2f", lx, ly, lz)
		end
	end
	local moveText = "-"
	if humanoid then
		local okMove, move = pcall(function() return humanoid.MoveDirection end)
		if okMove and move then
			local mx, my, mz = xyz(move)
			moveText = string.format("%.2f,%.2f,%.2f", mx, my, mz)
		end
	end
	local floorText = "-"
	if humanoid then pcall(function() floorText = tostring(humanoid.FloorMaterial):gsub("Enum.Material.", "") end) end
	local srvValue = serverNow()
	local fps = (TRACE.ticks or 0) / math.max(elapsedNow, 0.001)
	local traceRate = TRACE.frames / math.max(elapsedNow, 0.001)
	local mouseText = string.format("%.0f,%.0f", TRACE.mouseX, TRACE.mouseY)
	TRACE.mouseX, TRACE.mouseY = 0, 0
	local line = string.format(
		"%5.1fs players=%d alive=%d hp=%.0f pos=%s fov=%s vel=%.0f ws=%.0f jp=%.0f state=%s look=%s move=%s floor=%s srv=%s fps=%.0f trate=%.1f mouse=%s trace=%d weapon=%s calls=%d shots=%d incoming=%d clicks=%d activations=%d io=%d+%d",
		elapsedNow, players, aliveCount, health, position, fov, velocity, walkSpeed, jumpPower, state,
		lookText, moveText, floorText, srvValue and string.format("%.3f", srvValue) or "n/a", fps, traceRate,
		mouseText, math.min(TRACE.seq, TRACE.max), weapon and weapon.Name or "none",
		callTotal, shotTotal, incomingTotal, clickTotal, toolActivations, IO.writes, #IO.queue)
	samples[#samples + 1] = line
	live("SAMPLE " .. line)

	-- Raw per-player positions every second: this is how packet records get names
	-- and how fly/bhop changes can be measured later.
	for _, plr in ipairs(Players:GetPlayers()) do
		local rootPart = getRoot(plr)
		if rootPart then
			local okPos, pos = pcall(function() return rootPart.Position end)
			local otherCharacter = getCharacter(plr)
			local otherHumanoid = otherCharacter and otherCharacter:FindFirstChildOfClass("Humanoid")
			if okPos and pos then
				local px, py, pz = xyz(pos)
				PKT.pos[plr.Name] = { px, py, pz }
				live(string.format("POS %s %.1f %.1f %.1f hp=%.0f", plr.Name, px, py, pz,
					otherHumanoid and otherHumanoid.Health or 0))
			end
		end
	end
end

--===========================================================================
-- DEEP SCAN  (client code, config values, client heap, hidden instances)
--===========================================================================
-- A remote-only dump stops at "some remote was called with bytes". This pass
-- closes the five gaps that leaves, all of it read-only:
--
--   1. CLIENT CODE   - the game's ModuleScripts/LocalScripts are saved to
--      frontlines/dumps/scripts_<timestamp>/ (decompiled source when the
--      executor can, bytecode otherwise) and the names each module exports are
--      listed, so the weapon logic is readable offline instead of guessed.
--   2. CONFIG VALUES - every StringValue/NumberValue/... and every attribute
--      with its VALUE: ammo, damage, fire rate, limits.
--   3. CLIENT HEAP   - getgc() tables shaped like weapon configs, plus the
--      constant strings inside the functions that use them.
--   4. HIDDEN STATE  - getnilinstances/getinstances/loaded modules/running
--      scripts; any remote found outside the tree joins the sweep and the
--      direct caller automatically.
--   5. WHY IT FAILS  - LogService history, live messages and ScriptContext
--      errors, which is where a rejected shot or an anti-cheat says so.
--
-- Budgets: _G.FRONTLINES_DEEP_MS (script + value pass) and
-- _G.FRONTLINES_DEEP_GC_MS (heap pass) keep the game from freezing.
local DEEP = (function()
	local function clamp(value, low, high, fallback)
		local number = tonumber(value)
		if not number then number = fallback end
		if number < low then return low end
		if number > high then return high end
		return number
	end

	local cfg = {
		enabled = _G.FRONTLINES_DEEP ~= false,
		scripts = math.floor(clamp(_G.FRONTLINES_DEEP_SCRIPTS, 0, 300, 40)),
		sourceBytes = math.floor(clamp(_G.FRONTLINES_DEEP_SOURCE, 2000, 2000000, 400000)),
		scriptMs = math.floor(clamp(_G.FRONTLINES_DEEP_SCRIPT_MS, 100, 10000, 3000)),
		gcMs = math.floor(clamp(_G.FRONTLINES_DEEP_GC_MS, 100, 8000, 1500)),
		gcMax = math.floor(clamp(_G.FRONTLINES_DEEP_GC_MAX, 1000, 200000, 40000)),
	}

	local state = {
		startedAt = nil, finishedAt = nil, finished = false, ms = 0, scriptMs = 0,
		found = 0, pending = {}, scripts = {}, envs = {}, listeners = {}, running = {},
		hidden = {}, hiddenByClass = {}, hiddenCount = 0, remotesFromHidden = 0,
		seenPaths = {}, runningSeen = {},
		values = {}, attrs = {}, valueSeen = {}, attrChecks = 0, log = {}, errors = {}, controls = {},
		configs = {}, funcs = {}, strings = {}, saved = 0, saveFail = 0, cut = {},
		gcScanned = 0, gcTables = 0, gcFuncs = 0, gcCut = false, gcNote = nil,
		logSeen = 0, logDropped = 0, logConn = nil, errConn = nil,
		dir = nil, dirTried = false, notes = {},
	}

	-- Key names that show up in weapon/stat configs. Used to score getgc tables
	-- and to rank the strings found in function constants.
	local CONFIG_WORDS = {
		"damage", "firerate", "fire_rate", "fireinterval", "cooldown", "rpm",
		"ammo", "magazine", "clip", "reserve", "reload", "spread", "recoil",
		"accuracy", "headshot", "multiplier", "pellets", "penetration", "wallbang",
		"bullet", "projectile", "muzzle", "range", "falloff", "walkspeed", "jump",
		"ads", "zoom", "equip", "automatic", "firemode", "burst", "health",
	}
	local REMOTE_WORDS = {
		"fireserver", "invokeserver", "remote", "replicatedstorage", "onclientevent",
		"fireallclients", "invokeclient",
	}

	local function hasWord(lower, words)
		for index = 1, #words do
			if string.find(lower, words[index], 1, true) then return words[index] end
		end
		return nil
	end

	local function field(object, name)
		local ok, value = pcall(function() return object[name] end)
		if ok then return value end
		return nil
	end

	local function hasApi(name)
		if name == "decompile" then return type(decompile) == "function" end
		if name == "getscriptbytecode" then return type(getscriptbytecode) == "function" end
		if name == "getscriptclosure" then return type(getscriptclosure) == "function" end
		if name == "getsenv" then return type(getsenv) == "function" end
		if name == "getgc" then return type(getgc) == "function" end
		if name == "getconnections" then return type(getconnections) == "function" end
		if name == "getnilinstances" then return type(getnilinstances) == "function" end
		if name == "getinstances" then return type(getinstances) == "function" end
		if name == "getloadedmodules" then return type(getloadedmodules) == "function" end
		if name == "getrunningscripts" then return type(getrunningscripts) == "function" end
		if name == "getconstants" then return type(debug) == "table" and type(debug.getconstants) == "function" end
		if name == "getupvalue" then return type(debug) == "table" and type(debug.getupvalue) == "function" end
		return false
	end

	local function sanitize(text)
		local name = tostring(text):gsub("^game%.?", ""):gsub("[^%w_%-%.]+", "_")
		if #name > 84 then name = name:sub(#name - 83) end
		if name == "" then name = "script" end
		return name
	end

	local function scriptDir()
		if state.dirTried then return state.dir end
		state.dirTried = true
		if not canWrite or not REPORT_PATH then return nil end
		local base = REPORT_PATH:match("^(.*)/[^/]+$") or ""
		local dir = base ~= "" and (base .. "/scripts_" .. STAMP) or ("scripts_" .. STAMP)
		if type(makefolder) == "function" then pcall(makefolder, dir) end
		state.dir = dir
		return dir
	end

	local function saveText(path, text)
		if not canWrite or not path then return false end
		local ok = pcall(writefile, path, text)
		if not ok then return false end
		if type(readfile) == "function" then
			local okRead, back = pcall(readfile, path)
			if not okRead or type(back) ~= "string" then return false end
			if #back == #text then return true end
			return #back > 0 and back:sub(1, 400) == text:sub(1, 400)
		end
		return true
	end

	-- ---------------------------------------------------------------- discovery

	local function collectScripts(fast)
		local seen, scripts, runningSeen = state.seenPaths, {}, state.runningSeen
		local function add(object, origin)
			if not object then return end
			local okClass, class = pcall(function() return object.ClassName end)
			if not okClass or type(class) ~= "string" then return end
			local isRemote = REMOTE_CLASSES[class] == true
			local isScript = class == "ModuleScript" or class == "LocalScript" or class == "Script"
			if not isRemote and not isScript then
				if origin == "getnilinstances" and state.hiddenCount < 400 then
					state.hiddenCount = state.hiddenCount + 1
					state.hiddenByClass[class] = (state.hiddenByClass[class] or 0) + 1
					state.hidden[#state.hidden + 1] = class .. "  " .. fullName(object)
				end
				return
			end
			-- Cap before fullName(): a nil-instance list can hold thousands of
			-- scripts, and a GetFullName pcall each is a startup stall.
			if isScript and #scripts >= 900 then
				state.scriptCut = (state.scriptCut or 0) + 1
				return
			end
			local path = fullName(object)
			local isRunSource = origin == "getrunningscripts" or origin == "getloadedmodules"
			if isRunSource and not runningSeen[path] then
				runningSeen[path] = true
				state.running[#state.running + 1] = { path = path, class = class }
			end
			if seen[path] then return end
			seen[path] = true
			if isRemote then
				-- A remote that is not in any tree still gets watched and probed.
				-- Only count the ones the sweep had not already found: getinstances()
				-- returns the tree remotes too.
				local okNote, added = pcall(noteRemote, object)
				if okNote and added and origin ~= "tree" then
					state.remotesFromHidden = state.remotesFromHidden + 1
				end
				return
			end
			scripts[#scripts + 1] = { path = path, class = class, instance = object, origin = origin }
		end

		local function fromApi(name, limit)
			local fn = nil
			if name == "getloadedmodules" then fn = getloadedmodules
			elseif name == "getrunningscripts" then fn = getrunningscripts
			elseif name == "getnilinstances" then fn = getnilinstances
			elseif name == "getinstances" then fn = getinstances end
			if type(fn) ~= "function" then return end
			local ok, list = pcall(fn)
			if not ok or type(list) ~= "table" then return end
			local capped = math.min(#list, limit)
			for index = 1, capped do add(list[index], name) end
		end

		local function fromTree(root, limit)
			if not root then return end
			local ok, list = pcall(function() return root:GetDescendants() end)
			if not ok or type(list) ~= "table" then return end
			local capped = math.min(#list, limit)
			for index = 1, capped do add(list[index], "tree") end
		end

		if fast then
			-- Startup: only the cheap APIs. The tree walks and getinstances()
			-- are deferred to finish(): a multi-thousand-node walk before the
			-- window is what made the script look stuck and starved the client.
			fromApi("getloadedmodules", 120)
			fromApi("getrunningscripts", 120)
			-- 3000 nil instances was ~1.3s of GetClassName pcalls before the
			-- window; the full 4000-entry pass still runs in finish().
			fromApi("getnilinstances", 600)
		else
			fromApi("getloadedmodules", 200)
			fromApi("getrunningscripts", 200)
			fromApi("getnilinstances", 4000)
			fromApi("getinstances", 20000)
			fromTree(ReplicatedStorage, 8000)
			fromTree(service("ReplicatedFirst"), 2000)
			fromTree(LocalPlayer, 4000)
			fromTree(workspace, 8000)
		end
		return scripts
	end

	local function inspectEnv(entry)
		if not hasApi("getsenv") then return nil end
		local ok, env = pcall(getsenv, entry.instance)
		if not ok or type(env) ~= "table" then return nil end
		local names = {}
		local okPairs = pcall(function()
			for key, value in pairs(env) do
				local kind = type(value)
				if kind == "function" or kind == "table" or kind == "string" then
					names[#names + 1] = tostring(key) .. (kind == "function" and "()" or (kind == "table" and "{}" or ""))
				end
				if #names >= 70 then break end
			end
		end)
		if not okPairs or #names == 0 then return nil end
		table.sort(names)
		return names
	end

	local function inspectScript(entry, index)
		local record = {
			path = entry.path, class = entry.class, origin = entry.origin,
			mode = "none", bytes = nil, saved = false, file = nil, note = nil,
		}
		local disabled = field(entry.instance, "Disabled")
		if disabled ~= nil then record.disabled = disabled end
		local dir = scriptDir()

		if hasApi("decompile") then
			local ok, source = pcall(decompile, entry.instance)
			-- Under ~200 bytes it is a flag stub, not code worth a file.
			if ok and type(source) == "string" and #source > 200 then
				if #source > cfg.sourceBytes then
					record.mode = string.format("decompiled (too big: %d bytes)", #source)
				else
					record.mode, record.bytes = "decompiled", #source
					if dir then
						record.file = string.format("%03d_%s.lua", index, sanitize(entry.path))
						record.saved = saveText(dir .. "/" .. record.file, source)
					end
					return record
				end
			end
		end

		if hasApi("getscriptbytecode") then
			local ok, code = pcall(getscriptbytecode, entry.instance)
			if ok and code ~= nil then
				local text = nil
				if type(code) == "string" then
					text = code
				elseif typeName(code) == "buffer" and type(buffer) == "table" and type(buffer.tostring) == "function" then
					local okStr, str = pcall(buffer.tostring, code)
					if okStr and type(str) == "string" then text = str end
				end
				if text and #text > 200 then
					record.bytes = #text
					if #text > 2000000 then
						record.mode = string.format("bytecode (too big: %d bytes)", #text)
					elseif dir then
						record.file = string.format("%03d_%s.luac", index, sanitize(entry.path))
						record.saved = saveText(dir .. "/" .. record.file, text)
						record.mode = record.saved and "bytecode" or "bytecode (write failed)"
					else
						record.mode = "bytecode (no file api)"
					end
				end
			end
		end

		-- String constants survive in bytecode and name the real interfaces.
		if hasApi("getscriptclosure") and hasApi("getconstants") then
			local ok, closure = pcall(getscriptclosure, entry.instance)
			if ok and type(closure) == "function" then
				local okC, constants = pcall(debug.getconstants, closure)
				if okC and type(constants) == "table" then
					local hits = {}
					for _, value in ipairs(constants) do
						if type(value) == "string" and #value >= 3 and #value <= 60 and not hasBinaryBytes(value) then
							hits[#hits + 1] = value
						end
						if #hits >= 12 then break end
					end
					if #hits > 0 then record.constants = hits end
				end
			end
		end
		return record
	end

	-- ---------------------------------------------------------------- listeners

	local function inspectListeners()
		if not hasApi("getconnections") then return end
		local used = 0
		for _, entry in ipairs(remoteList) do
			if used >= 30 then break end
			if (entry.listeners or 0) > 0 then
				local property = (entry.class == "BindableEvent") and "Event" or "OnClientEvent"
				local okSignal, signal = pcall(function() return entry.instance[property] end)
				if okSignal and signal then
					local ok, connections = pcall(getconnections, signal)
					if ok and type(connections) == "table" and #connections > 0 then
						used = used + 1
						local record = { path = entry.path, count = #connections, handlers = {} }
						for index = 1, math.min(#connections, 4) do
							local connection = connections[index]
							local handler = { fn = "?", upvalues = {} }
							local fn = field(connection, "Function")
							if type(fn) ~= "function" then fn = field(connection, "func") end
							if type(fn) == "function" then
								if type(debug) == "table" and type(debug.info) == "function" then
									local okInfo, source = pcall(debug.info, fn, "s")
									if okInfo and source then handler.fn = tostring(source) end
								end
								if hasApi("getupvalue") then
									for slot = 1, 12 do
										local okUp, name, value = pcall(debug.getupvalue, fn, slot)
										if not okUp or name == nil then break end
										local text = tostring(name) .. ":" .. typeName(value)
										if type(value) == "string" then text = text .. "=" .. fmt(value) end
										handler.upvalues[#handler.upvalues + 1] = text
									end
								end
							else
								handler.fn = "(? not a lua function - C hook or disconnected)"
							end
							record.handlers[#record.handlers + 1] = handler
						end
						state.listeners[#state.listeners + 1] = record
					end
				end
			end
		end
	end

	-- ------------------------------------------------------------------- log

	local function startLog()
		local logService = service("LogService")
		if logService then
			local ok, history = pcall(function() return logService:GetLogHistory() end)
			if ok and type(history) == "table" then
				local first = math.max(1, #history - 299)
				for index = first, #history do
					local entry = history[index]
					state.log[#state.log + 1] = string.format("[%s] %s",
						tostring(entry and entry.messageType), tostring(entry and entry.message or entry))
				end
			end
			pcall(function()
				state.logConn = logService.MessageOut:Connect(function(message, messageType)
					local text = tostring(message)
					-- Never log our own prints: live() prints, print reaches
					-- MessageOut, and logging that feeds itself forever (that
					-- loop is what made the old log repeat every line).
					if string.find(text, "[Frontlines Dump]", 1, true) then return end
					state.logSeen = state.logSeen + 1
					if #state.log < 800 then
						state.log[#state.log + 1] = string.format("[%s] %s", tostring(messageType), text)
					else
						state.logDropped = state.logDropped + 1
					end
				end)
			end)
		end
		local scriptContext = service("ScriptContext")
		if scriptContext then
			pcall(function()
				state.errConn = scriptContext.Error:Connect(function(message, stack)
					if #state.errors < 60 then
						state.errors[#state.errors + 1] = tostring(message)
							.. (stack and (" @ " .. tostring(stack):sub(1, 160)) or "")
					end
					live("SCRIPT ERROR " .. tostring(message))
				end)
			end)
		end
	end

	-- --------------------------------------------------------------- controls

	local function controls()
		local out = {}
		local uis = service("UserInputService")
		if uis then
			for _, name in ipairs({ "MouseDeltaSensitivity", "MouseIconEnabled", "KeyboardEnabled", "GamepadEnabled", "TouchEnabled", "VREnabled" }) do
				local value = field(uis, name)
				if value ~= nil then out[#out + 1] = name .. "=" .. fmt(value) end
			end
			local behavior = field(uis, "MouseBehavior")
			if behavior ~= nil then out[#out + 1] = "MouseBehavior=" .. tostring(behavior) end
			local okKeys, keys = pcall(function() return uis:GetKeysPressed() end)
			if okKeys and type(keys) == "table" then
				local names = {}
				for _, key in ipairs(keys) do names[#names + 1] = tostring(key.KeyCode) end
				out[#out + 1] = "keysDown=[" .. table.concat(names, ",") .. "]"
			end
		end
		pcall(function()
			local settings = UserSettings():GetService("UserGameSettings")
			out[#out + 1] = "MouseSensitivity=" .. tostring(settings.MouseSensitivity)
			out[#out + 1] = "RotationType=" .. tostring(settings.RotationType)
		end)
		if Camera then
			for _, name in ipairs({ "FieldOfView", "CameraType", "CameraMinZoomDistance", "CameraMaxZoomDistance" }) do
				local value = field(Camera, name)
				if value ~= nil then out[#out + 1] = "Camera." .. name .. "=" .. fmt(value) end
			end
			local subject = field(Camera, "CameraSubject")
			if subject then out[#out + 1] = "CameraSubject=" .. fullName(subject) end
		end
		local gravity = field(workspace, "Gravity")
		if gravity ~= nil then out[#out + 1] = "workspace.Gravity=" .. tostring(gravity) end
		local fps = field(workspace, "FallenPartsDestroyHeight")
		if fps ~= nil then out[#out + 1] = "FallenPartsDestroyHeight=" .. tostring(fps) end
		return out
	end

	-- -------------------------------------------------------- values / attrs

	local VALUE_CLASSES = {
		StringValue = true, NumberValue = true, IntValue = true, BoolValue = true,
		Color3Value = true, Vector3Value = true, ObjectValue = true, CFrameValue = true,
		BrickColorValue = true, RayValue = true,
	}
	-- Geometry carries no attributes worth reading; skipping it is what keeps
	-- the value/attribute pass inside its budget on a full map.
	local GEOMETRY_CLASSES = {
		Part = true, MeshPart = true, WedgePart = true, UnionOperation = true,
		CornerWedgePart = true, TrussPart = true, SpecialMesh = true, Decal = true,
		Texture = true, Attachment = true, Motor6D = true, Bone = true, Animator = true,
		Highlight = true, SelectionBox = true, BillboardGui = true, TextLabel = true,
		Frame = true, ImageLabel = true,
	}

	local function scanTree(root, maxDepth, limit, deadline)
		if not root then return end
		local stack = { { root, 0 } }
		local visited = 0
		while #stack > 0 do
			local frame = table.remove(stack)
			local node, depth = frame[1], frame[2]
			local okChildren, children = pcall(function() return node:GetChildren() end)
			if okChildren and type(children) == "table" then
				for index = 1, #children do
					local child = children[index]
					visited = visited + 1
					-- Yield often: this runs after the window, and a long block is
					-- the same client-tick stall the packet path avoids.
					if visited % 400 == 0 then task.wait() end
					if visited > limit or os.clock() > deadline then return end
					local okClass, class = pcall(function() return child.ClassName end)
					if okClass and type(class) == "string" then
						if VALUE_CLASSES[class] then
							local okValue, value = pcall(function() return child.Value end)
							if okValue and value ~= nil and #state.values < 240 then
								local path = fullName(child)
								if not state.valueSeen[path] then
									state.valueSeen[path] = true
									state.values[#state.values + 1] = string.format("%s [%s] = %s", path, class, fmt(value))
								end
							end
						end
						-- Attributes are the cheap way to find configs, but calling
						-- GetAttributes on every part in the map is what made this
						-- pass slow. Geometry deeper than depth 2 is skipped and the
						-- number of checks is capped; configs live on shallow nodes.
						local skipAttributes = depth > 2 and (GEOMETRY_CLASSES[class] == true)
						if not skipAttributes and #state.attrs < 240 and state.attrChecks < 6000 then
							state.attrChecks = state.attrChecks + 1
							local attrs = attributesOf(child)
							if attrs then
								state.attrs[#state.attrs + 1] = fullName(child) .. " { " .. table.concat(attrs, " ") .. " }"
							end
						end
						if depth < maxDepth then stack[#stack + 1] = { child, depth + 1 } end
					end
				end
			end
		end
	end

	-- ------------------------------------------------------------------- heap

	local function inspectGC()
		if not hasApi("getgc") then return "getgc unavailable" end
		if not hasApi("getconstants") then return "debug.getconstants unavailable (heap scan needs it)" end
		local ok, objects = pcall(getgc, true)
		if not ok then ok, objects = pcall(getgc) end
		if not ok or type(objects) ~= "table" then return "getgc failed" end
		local deadline = os.clock() + cfg.gcMs / 1000
		local seenText, strings = {}, {}
		local scanned = 0
		local capped = math.min(#objects, cfg.gcMax)
		for index = 1, capped do
			local object = objects[index]
			if index % 256 == 0 and os.clock() > deadline then
				state.gcCut = true
				break
			end
			scanned = scanned + 1
			if scanned % 512 == 0 then task.wait(0.02) end
			local kind = type(object)
			if kind == "table" then
				local numeric, hits, seen, parts = 0, 0, 0, {}
				local okPairs = pcall(function()
					for key, value in pairs(object) do
						seen = seen + 1
						if seen > 40 then break end
						if type(key) == "string" then
							if type(value) == "number" then
								numeric = numeric + 1
								if hasWord(string.lower(key), CONFIG_WORDS) then hits = hits + 1 end
								parts[#parts + 1] = key .. "=" .. string.format("%.4g", value)
							elseif (type(value) == "boolean" or type(value) == "string") and #parts < 24 then
								parts[#parts + 1] = key .. "=" .. tostring(value)
							end
						end
					end
				end)
				if okPairs and numeric >= 3 and hits >= 1 and #parts >= 3 then
					table.sort(parts)
					local text = table.concat(parts, " ")
					if #text > 460 then text = text:sub(1, 460) .. " ..." end
					if not seenText[text] and #state.configs < 400 then
						seenText[text] = true
						state.gcTables = state.gcTables + 1
						state.configs[#state.configs + 1] = { score = hits * 10 + numeric, text = text }
					end
				end
			elseif kind == "function" then
				local okC, constants = pcall(debug.getconstants, object)
				if okC and type(constants) == "table" then
					state.gcFuncs = state.gcFuncs + 1
					local hits, words = 0, {}
					for _, value in ipairs(constants) do
						if type(value) == "string" and #value >= 3 and #value <= 60 and not hasBinaryBytes(value) then
							local lower = string.lower(value)
							if hasWord(lower, CONFIG_WORDS) or hasWord(lower, REMOTE_WORDS) then
								hits = hits + 1
								if #words < 14 then words[#words + 1] = value end
								if strings[lower] == nil then
									if #state.strings < 2000 then strings[lower] = 0 end
								end
								if strings[lower] then strings[lower] = strings[lower] + 1 end
							end
						end
					end
					if hits >= 2 and #state.funcs < 300 then
						local source = "?"
						if type(debug.info) == "function" then
							local okInfo, info = pcall(debug.info, object, "s")
							if okInfo and info then source = tostring(info) end
						end
						local upvalues = nil
						if hasApi("getupvalue") then
							upvalues = {}
							for slot = 1, 6 do
								local okUp, name, value = pcall(debug.getupvalue, object, slot)
								if not okUp or name == nil then break end
								upvalues[#upvalues + 1] = tostring(name) .. ":" .. typeName(value)
							end
						end
						state.funcs[#state.funcs + 1] = { hits = hits, source = source, words = words, upvalues = upvalues }
					end
				end
			end
		end
		state.gcScanned = scanned
		table.sort(state.configs, function(a, b)
			if a.score == b.score then return a.text < b.text end
			return a.score > b.score
		end)
		table.sort(state.funcs, function(a, b)
			if a.hits == b.hits then return a.source < b.source end
			return a.hits > b.hits
		end)
		local ranked = {}
		for text, count in pairs(strings) do ranked[#ranked + 1] = { text = text, count = count } end
		table.sort(ranked, function(a, b)
			if a.count == b.count then return a.text < b.text end
			return a.count > b.count
		end)
		state.strings = ranked
		return nil
	end

	-- ------------------------------------------------------------------ start

	local function start()
		if not cfg.enabled then return end
		state.startedAt = nowElapsed()
		pcall(startLog)
		pcall(inspectListeners)
		local okControls, controlLines = pcall(controls)
		if okControls and type(controlLines) == "table" then state.controls = controlLines end
		local ok, scripts = pcall(collectScripts, true)
		if not ok then live("DEEP discovery failed: " .. tostring(scripts)) end
		if ok and type(scripts) == "table" then
			state.pending = scripts
			state.found = #scripts
		end
		local byOrigin = {}
		for _, entry in ipairs(state.pending) do
			byOrigin[entry.origin] = (byOrigin[entry.origin] or 0) + 1
		end
		local origins = {}
		for origin, count in pairs(byOrigin) do origins[#origins + 1] = origin .. "=" .. count end
		table.sort(origins)
		live(string.format("DEEP start: %d scripts [%s], %d running/loaded, %d listeners, %d hidden, %d remotes outside the tree",
			#state.pending, table.concat(origins, " "), #state.running, #state.listeners,
			state.hiddenCount, state.remotesFromHidden))
	end

	-- ----------------------------------------------------------------- finish

	local function finish()
		if not cfg.enabled or state.finished then return end
		state.finished = true
		local started = os.clock()
		local deadline = started + cfg.scriptMs / 1000

		-- Everything the startup pass skipped (tree scripts, getinstances) is
		-- collected here, where the dump window is already over.
		local okMore, more = pcall(collectScripts, false)
		if not okMore then live("DEEP discovery (full) failed: " .. tostring(more)) end
		if okMore and type(more) == "table" and #more > 0 then
			for _, entry in ipairs(more) do state.pending[#state.pending + 1] = entry end
			state.found = #state.pending
		end

		-- Rank real game code above Roblox's own UI modules: the 20:09 run spent
		-- its whole script budget on CoreGui AbuseReportMenu files.
		local function scriptScore(path)
			local lower = string.lower(path)
			local score = 0
			if string.find(lower, "coregui", 1, true) or string.find(lower, "robloxgui", 1, true)
				or string.find(lower, "usergeneratedview", 1, true) then
				score = score - 100
			end
			-- The game's own code is the only thing worth a script slot. The 20:21
			-- run saved eight files and every one was a Roblox platform module
			-- (AppChat, AppBlox, AccountUpgrade...), so platform paths are pushed
			-- far below any game module instead of merely scoring lower.
			for _, key in ipairs({ "corepackages", "packages._workspace", "packages/", "appchat", "appblox",
				"appobservability", "accountupgrade", "avatarexperience", "playerlist", "intexperience",
				".jest.", "reactrobuilds", "luau-polyfill" }) do
				if string.find(lower, key, 1, true) then score = score - 300 end
			end
			if string.find(lower, "frontlines_client_actor", 1, true)
				or string.find(lower, "framework_shared", 1, true)
				or string.find(lower, "replicatedfirst", 1, true) then
				score = score + 200
			end
			-- Roblox's own package/flag modules are 130-byte stubs, not game code.
			for _, key in ipairs({ "packages._index", "datahydration", "fflag", "._index" }) do
				if string.find(lower, key, 1, true) then score = score - 60 end
			end
			for _, key in ipairs({ "replicatedstorage", "serverstorage", "serverscriptservice", "starterplayer", "startergui", "starterpack", "playerscripts", "replicatedfirst", "workspace" }) do
				if string.find(lower, key, 1, true) then score = score + 25 break end
			end
			for _, key in ipairs({ "weapon", "gun", "combat", "damage", "shoot", "hit", "player", "character", "net", "remote", "config", "setting", "data", "stat", "inventory", "ammo", "reload" }) do
				if string.find(lower, key, 1, true) then score = score + 8 end
			end
			-- The aim pipeline is the whole reason to keep dumping: the client packs
			-- its own aim (fpv_sol_dir) into the soldier state it sends, so the
			-- modules that build that direction and the net message are worth more
			-- than another generic game module (12:59 saved fpv_sol_state by luck).
			for _, key in ipairs({ "fpv_sol", "sol_movement", "state_input_map", "combat_net", "net_msg", "ctrl_state", "userinput", "camera", "pitch", "yaw" }) do
				if string.find(lower, key, 1, true) then score = score + 20 break end
			end
			return score
		end
		local candidates = {}
		for _, entry in ipairs(state.pending) do
			if scriptScore(entry.path) >= 0 then
				candidates[#candidates + 1] = entry
			else
				state.cut.roblox = (state.cut.roblox or 0) + 1
			end
		end
		table.sort(candidates, function(a, b)
			local sa, sb = scriptScore(a.path), scriptScore(b.path)
			if sa == sb then return a.path < b.path end
			return sa > sb
		end)
		local limit = math.min(#candidates, cfg.scripts)
		local index = 0
		for position = 1, #candidates do
			if index >= limit or os.clock() > deadline then
				state.cut.scripts = #candidates - index
				break
			end
			local entry = candidates[position]
			index = index + 1
			local ok, record = pcall(inspectScript, entry, index)
			if ok and type(record) == "table" then
				if entry.class == "ModuleScript" and #state.envs < 60 then
					local envNames = inspectEnv(entry)
					if envNames then record.env = envNames end
				end
				state.scripts[#state.scripts + 1] = record
				if record.saved then
					state.saved = state.saved + 1
				elseif record.mode ~= "none" then
					state.saveFail = state.saveFail + 1
				end
				if record.env then state.envs[#state.envs + 1] = { path = record.path, names = record.env } end
			end
			if index % 6 == 0 then task.wait(0.05) end
			if index % 10 == 0 then live(string.format("DEEP scripts %d/%d saved=%d", index, limit, state.saved)) end
		end
		state.scriptMs = (os.clock() - started) * 1000

		for _, root in ipairs({ ReplicatedStorage, workspace, LocalPlayer }) do
			local okScan = pcall(scanTree, root, 5, 26000, deadline)
			if not okScan then live("DEEP value scan failed on " .. fullName(root)) end
		end

		state.gcNote = inspectGC()
		state.ms = (nowElapsed() - (state.startedAt or nowElapsed())) * 1000
		state.finishedAt = nowElapsed()
		local passMs = (os.clock() - started) * 1000
		live(string.format("DEEP done: pass %.0f ms, total %.0f ms, scripts=%d saved=%d robloxSkipped=%d configs=%d funcs=%d strings=%d values=%d log=%d",
			passMs, state.ms, #state.scripts, state.saved, state.cut.roblox or 0,
			#state.configs, #state.funcs, #state.strings, #state.values, #state.log))
	end

	-- An executor's writefile can refuse a multi-megabyte report, and a refused
	-- write used to leave no report at all. Split it instead.
	local function writeParts(path, text)
		local size = 300000
		local base = string.gsub(path, "%.txt$", "")
		local parts = 0
		for start = 1, #text, size do
			parts = parts + 1
			local target = parts == 1 and path or string.format("%s_part%d.txt", base, parts)
			if not writeFile(target, string.sub(text, start, start + size - 1)) then
				return false, parts - 1
			end
			task.wait()
		end
		return true, parts
	end

	-- Saving lives here so the main chunk does not need more locals (it sits at
	-- the 200-local ceiling). One file, or parts when an executor caps
	-- writefile, and it says which happened instead of failing silently.
	local function saveReport(text)
		if not text then return false end
		live(string.format("report bytes=%d", #text))
		if writeFile(REPORT_PATH, text) then
			print("[Frontlines Dump] DUMP WRITTEN: " .. diskPath(REPORT_PATH))
			print("[Frontlines Dump] LIVE LOG: " .. diskPath(LIVE_PATH))
			return true
		end
		local okParts, parts = writeParts(REPORT_PATH, text)
		if okParts then
			print(string.format("[Frontlines Dump] DUMP WRITTEN in %d parts: %s (+ _part2..%d)", parts, diskPath(REPORT_PATH), parts))
			print("[Frontlines Dump] LIVE LOG: " .. diskPath(LIVE_PATH))
			return true
		end
		live(string.format("report write failed after %d part(s)", parts or 0))
		warnLine("[Frontlines Dump] could not write file; printing report instead")
		print(text)
		return false
	end

	local function stop()
		if state.logConn then
			pcall(function() state.logConn:Disconnect() end)
			state.logConn = nil
		end
		if state.errConn then
			pcall(function() state.errConn:Disconnect() end)
			state.errConn = nil
		end
	end

	-- --------------------------------------------------------------- reporting

	local function apiLine()
		local names = { "decompile", "getscriptbytecode", "getscriptclosure", "getsenv", "getgc", "getconnections", "getnilinstances", "getinstances", "getloadedmodules", "getrunningscripts", "getconstants", "getupvalue" }
		local parts = {}
		for _, name in ipairs(names) do parts[#parts + 1] = name .. "=" .. (hasApi(name) and "y" or "n") end
		return table.concat(parts, " ")
	end

	local function quickLine()
		if not cfg.enabled then return "deep=off (_G.FRONTLINES_DEEP = false)" end
		return string.format("deep: scripts=%d saved=%d envs=%d listeners=%d configs=%d funcs=%d values=%d log=%d %.0fms",
			#state.scripts, state.saved, #state.envs, #state.listeners, #state.configs,
			#state.funcs, #state.values, #state.log, state.ms)
	end

	local function summaryLines()
		local out = {}
		out[#out + 1] = string.format("window %s..%s  deep pass=%.0f ms (scripts+values %.0f ms)  budgets: script %d ms, heap %d ms",
			state.startedAt and string.format("%.1fs", state.startedAt) or "-",
			state.finishedAt and string.format("%.1fs", state.finishedAt) or "-",
			state.ms, state.scriptMs, cfg.scriptMs, cfg.gcMs)
		out[#out + 1] = "api: " .. apiLine()
		out[#out + 1] = string.format("scripts=%d saved=%d failed=%d cut=%d  remotes outside the tree=%d  hidden instances=%d  listeners=%d",
			#state.scripts, state.saved, state.saveFail, state.cut.scripts or 0,
			state.remotesFromHidden, state.hiddenCount, #state.listeners)
		out[#out + 1] = string.format("heap: scanned=%d tables=%d config-shaped=%d functions=%d strings=%d cut=%s note=%s",
			state.gcScanned, state.gcTables, #state.configs, #state.funcs, #state.strings,
			tostring(state.gcCut), tostring(state.gcNote or "ok"))
		out[#out + 1] = string.format("values=%d attributes=%d game log=%d errors=%d dropped=%d",
			#state.values, #state.attrs, #state.log, #state.errors, state.logDropped)
		out[#out + 1] = "script files: " .. (state.dir and diskPath(state.dir) or "(no writable file api - nothing saved)")
		out[#out + 1] = "read order: CLIENT SCRIPTS -> CONFIG TABLES -> CONSTANT STRINGS -> VALUE OBJECTS -> HIDDEN -> GAME LOG"
		return out
	end

	local function scriptLines()
		local out = {}
		if #state.pending == 0 then
			out[#out + 1] = "no scripts discovered. The executor cannot enumerate scripts (getloadedmodules,"
			out[#out + 1] = "getrunningscripts, getinstances) and the trees had no ModuleScript/LocalScript."
			return out
		end
		out[#out + 1] = string.format("dir=%s", state.dir and diskPath(state.dir) or "(none)")
		out[#out + 1] = "format: #idx class mode bytes origin file  (saved files open in any Lua editor; .luac is raw bytecode)"
		for index = 1, math.min(#state.scripts, 90) do
			local record = state.scripts[index]
			out[#out + 1] = string.format("#%03d %-13s %-30s %-7s %s  %s%s", index, record.class, record.mode,
				record.bytes and tostring(record.bytes) or "-", record.origin or "?",
				record.path, record.file and ("  -> " .. record.file) or "")
			if record.env then out[#out + 1] = "      env: " .. table.concat(record.env, " ") end
			if record.constants then out[#out + 1] = "      consts: " .. table.concat(record.constants, " | ") end
		end
		if #state.scripts > 90 then out[#out + 1] = string.format("... %d more rows (files are all saved)", #state.scripts - 90) end
		if state.cut.scripts and state.cut.scripts > 0 then
			out[#out + 1] = string.format("%d scripts were not reached inside the %d ms budget", state.cut.scripts, cfg.scriptMs)
		end
		return out
	end

	local function envLines()
		local out = {}
		if #state.envs == 0 then
			out[#out + 1] = "getsenv unavailable or every module returned an empty environment"
			return out
		end
		out[#out + 1] = "names each ModuleScript exports (function() table{} string) - the client-side API of the game"
		for index = 1, math.min(#state.envs, 45) do
			local record = state.envs[index]
			out[#out + 1] = record.path
			out[#out + 1] = "  " .. table.concat(record.names, " ")
		end
		return out
	end

	local function listenerLines()
		local out = {}
		if #state.listeners == 0 then
			out[#out + 1] = "no remote had a readable getconnections() handler (or getconnections is unavailable)"
			return out
		end
		out[#out + 1] = "handler = debug.info source; upvalues = the tables/remotes that handler closes over"
		for index = 1, math.min(#state.listeners, 30) do
			local record = state.listeners[index]
			out[#out + 1] = string.format("%s  listeners=%d", record.path, record.count)
			for handlerIndex = 1, #record.handlers do
				local handler = record.handlers[handlerIndex]
				out[#out + 1] = "  fn=" .. handler.fn
				if #handler.upvalues > 0 then
					out[#out + 1] = "    upvalues: " .. table.concat(handler.upvalues, " ") 
				end
			end
		end
		return out
	end

	local function configLines()
		local out = {}
		if #state.configs == 0 then
			out[#out + 1] = state.gcNote or "no weapon-shaped table found in the scanned heap slice"
			if state.gcCut then out[#out + 1] = "(heap scan hit its budget - raise _G.FRONTLINES_DEEP_GC_MS or _G.FRONTLINES_DEEP_GC_MAX)" end
			return out
		end
		out[#out + 1] = string.format("%d tables with numeric weapon-like keys, best first (score = keyword keys x10 + number keys)", #state.configs)
		for index = 1, math.min(#state.configs, 30) do
			local record = state.configs[index]
			out[#out + 1] = string.format("[%d] {%s}", record.score, record.text)
		end
		if state.gcCut then out[#out + 1] = "(scan cut by the time budget - results are a prefix of the heap)" end
		return out
	end

	local function stringLines()
		local out = {}
		if #state.strings == 0 then
			out[#out + 1] = "no keyword-bearing string constant found"
			return out
		end
		out[#out + 1] = "string constants inside getgc functions, most repeated first: these name the remotes and stats"
		for index = 1, math.min(#state.strings, 40) do
			out[#out + 1] = string.format("%4d  %s", state.strings[index].count, state.strings[index].text)
		end
		return out
	end

	local function funcLines()
		local out = {}
		if #state.funcs == 0 then
			out[#out + 1] = "no function had two or more weapon/remote keywords in its constants"
			return out
		end
		out[#out + 1] = "functions whose constants look like weapon logic (open the source at that file:line)"
		for index = 1, math.min(#state.funcs, 20) do
			local record = state.funcs[index]
			out[#out + 1] = string.format("hits=%d  %s", record.hits, record.source)
			out[#out + 1] = "  consts: " .. table.concat(record.words, " | ")
			if record.upvalues and #record.upvalues > 0 then
				out[#out + 1] = "  upvalues: " .. table.concat(record.upvalues, " ")
			end
		end
		return out
	end

	local function valueLines()
		local out = {}
		if #state.values == 0 then
			out[#out + 1] = "no Value object with a readable value under ReplicatedStorage / workspace / LocalPlayer"
			return out
		end
		out[#out + 1] = string.format("%d value objects (ReplicatedStorage, workspace, LocalPlayer, depth 5)", #state.values)
		for index = 1, math.min(#state.values, 200) do out[#out + 1] = "  " .. state.values[index] end
		return out
	end

	local function attrLines()
		local out = {}
		if #state.attrs == 0 then
			out[#out + 1] = "no instance in the scanned trees carries attributes"
			return out
		end
		out[#out + 1] = string.format("%d instances with attributes, values included", #state.attrs)
		for index = 1, math.min(#state.attrs, 200) do out[#out + 1] = "  " .. state.attrs[index] end
		return out
	end

	local function hiddenLines()
		local out = {}
		out[#out + 1] = string.format("nil-parented instances: %d (cap 400)  remotes found outside the tree: %d (watched + direct-called)",
			state.hiddenCount, state.remotesFromHidden)
		local classes = {}
		for class, count in pairs(state.hiddenByClass) do classes[#classes + 1] = { class = class, count = count } end
		table.sort(classes, function(a, b) return a.count > b.count end)
		for _, entry in ipairs(classes) do out[#out + 1] = string.format("  %-20s %d", entry.class, entry.count) end
		for index = 1, math.min(#state.hidden, 60) do out[#out + 1] = "  " .. state.hidden[index] end
		return out
	end

	local function runningLines()
		local out = {}
		if #state.running == 0 then
			out[#out + 1] = "getrunningscripts/getloadedmodules returned nothing (most executors hide the game's scripts)"
			return out
		end
		out[#out + 1] = string.format("%d loaded/running scripts found outside the trees", #state.running)
		for index = 1, math.min(#state.running, 60) do
			out[#out + 1] = string.format("  %-13s %s", state.running[index].class, state.running[index].path)
		end
		return out
	end

	local function hitboxLines()
		local out = {}
		local players = Players:GetPlayers()
		local shown = 0
		for index = 1, #players do
			if shown >= 8 then break end
			local plr = players[index]
			local character = getCharacter(plr)
			if character then
				shown = shown + 1
				local okHum, humanoid = pcall(function() return character:FindFirstChildOfClass("Humanoid") end)
				out[#out + 1] = string.format("--- %s  hp=%s/%s ws=%s jp=%s hip=%s state=%s", plr.Name,
					tostring(okHum and humanoid and humanoid.Health), tostring(okHum and humanoid and humanoid.MaxHealth),
					tostring(okHum and humanoid and humanoid.WalkSpeed), tostring(okHum and humanoid and humanoid.JumpPower),
					tostring(okHum and humanoid and humanoid.HipHeight),
					tostring(okHum and humanoid and humanoid.GetState and humanoid:GetState() or "?"))
				local ok, descendants = pcall(function() return character:GetDescendants() end)
				if ok and type(descendants) == "table" then
					local parts, attachments = 0, {}
					for childIndex = 1, #descendants do
						local child = descendants[childIndex]
						local okClass, class = pcall(function() return child.ClassName end)
						if okClass and class then
							if class == "Part" or class == "MeshPart" or class == "UnionOperation" or class == "WedgePart" or class == "CornerWedgePart" or class == "TrussPart" then
								if parts < 24 then
									parts = parts + 1
									local size = field(child, "Size")
									local sx, sy, sz = 0, 0, 0
									if size ~= nil then sx, sy, sz = xyz(size) end
									local okPos, position = pcall(function() return child.Position end)
									local px, py, pz = 0, 0, 0
									if okPos and position then px, py, pz = xyz(position) end
									out[#out + 1] = string.format("  %-26s %-13s size=%.2f,%.2f,%.2f pos=%.1f,%.1f,%.1f trans=%s collide=%s",
										child.Name, class, sx, sy, sz, px, py, pz,
										tostring(field(child, "Transparency")), tostring(field(child, "CanCollide")))
								end
							elseif class == "Attachment" then
								attachments[#attachments + 1] = child.Name
							end
						end
					end
					if #attachments > 0 then
						out[#out + 1] = "  attachments=[" .. table.concat(attachments, ",") .. "]"
					end
				end
			end
		end
		if #out == 0 then out[#out + 1] = "no characters to measure" end
		return out
	end

	local function logLines()
		local out = {}
		out[#out + 1] = string.format("LogService history + live MessageOut: %d lines (dropped %d)  ScriptContext errors: %d",
			#state.log, state.logDropped, #state.errors)
		local first = math.max(1, #state.log - 199)
		for index = first, #state.log do out[#out + 1] = "  " .. state.log[index] end
		if #state.errors > 0 then
			out[#out + 1] = ""
			out[#out + 1] = "SCRIPT ERRORS:"
			for index = 1, math.min(#state.errors, 40) do out[#out + 1] = "  " .. state.errors[index] end
		end
		return out
	end

	local function controlLines()
		if #state.controls == 0 then return { "no input/camera settings readable" } end
		local out = {}
		for index = 1, #state.controls do out[#out + 1] = state.controls[index] end
		out[#out + 1] = string.format("SHAPES: %d payloads in %d distinct shapes%s", PKT.shapes.count, #PKT.shapes.order, PKT.shapes.capped and " (bucket cap hit)" or "")
		return out
	end

	local function shapeLines()
		local out = {}
		if #PKT.shapes.order == 0 then return { "no incoming string payload captured" } end
		local sorted = {}
		for index = 1, #PKT.shapes.order do sorted[index] = PKT.shapes.order[index] end
		table.sort(sorted, function(a, b) return a.count > b.count end)
		out[#out + 1] = "length + first bytes; avgRecords = 01/64 position records per payload (first 20 packets)"
		for index = 1, math.min(#sorted, 24) do
			local bucket = sorted[index]
			local average = bucket.scanned > 0 and (bucket.records / bucket.scanned) or 0
			out[#out + 1] = string.format("len=%-5d count=%-6d avgRecords=%.1f  %s",
				bucket.length, bucket.count, average, bucket.sample)
		end
		return out
	end

	local function sections()
		local parts = {}
		-- A section that throws must not cost the whole report: at 20:20 one
		-- invalid ReplicatedFirst member aborted the entire build.
		local function add(title, build)
			local ok, lines = pcall(build)
			if not ok then
				lines = { "section failed: " .. tostring(lines) }
			elseif type(lines) ~= "table" then
				lines = { tostring(lines) }
			end
			parts[#parts + 1] = { title, lines }
		end
		add("DEEP SCAN (client code, values, heap, hidden state)", summaryLines)
		add("CLIENT SCRIPTS (saved files)", scriptLines)
		add("SCRIPT ENVIRONMENTS (exported names)", envLines)
		add("REMOTE LISTENERS (which client function handles each event)", listenerLines)
		add("CONFIG TABLES (getgc, weapon-stat shaped)", configLines)
		add("CONSTANT STRINGS (getgc)", stringLines)
		add("INTERESTING FUNCTIONS (constants + upvalues)", funcLines)
		add("VALUE OBJECTS (live config values)", valueLines)
		add("ATTRIBUTES WITH VALUES", attrLines)
		add("HIDDEN / NIL INSTANCES", hiddenLines)
		add("RUNNING SCRIPTS", runningLines)
		add("CHARACTER PARTS (hitbox layout)", hitboxLines)
		add("GAME LOG / CLIENT ERRORS", logLines)
		add("CONTROLS / CAMERA", controlLines)
		add("PACKET SHAPES", shapeLines)
		return parts
	end

	return {
		start = start,
		finish = finish,
		writeParts = writeParts,
		saveReport = saveReport,
		stop = stop,
		sections = sections,
		quickLine = quickLine,
		apiLine = apiLine,
	}
end)()
--===========================================================================
-- REPORT
--===========================================================================
--===========================================================================
-- WHAT THE RUN MEANS  (report-only analysis, one producer per section)
--===========================================================================
-- Everything below runs at report time, after stop(), and is called through
-- safeSection: a throw costs its own section and nothing else. Nothing here
-- touches the game - it only reads what the run already recorded.
function REPORT.costAdd(name, ms)
	local cost = REPORT.cost
	if not cost then cost = {}; REPORT.cost = cost end
	local entry = cost[name]
	if not entry then entry = { n = 0, sum = 0, max = 0 }; cost[name] = entry end
	entry.n = entry.n + 1
	entry.sum = entry.sum + ms
	if ms > entry.max then entry.max = ms end
end

function REPORT.costLines()
	local lines = {}
	local cost = REPORT.cost
	if not cost then
		lines[#lines + 1] = "no frame timings: the render binding never ran (an executor without BindToRenderStep)"
		return lines
	end
	local elapsed = math.max(nowElapsed(), 0.001)
	local fps = (TRACE.ticks or 0) / elapsed
	lines[#lines + 1] = string.format("frames=%d  average %.1f fps  (a frame is 16.7 ms at 60 fps, 33.3 ms at 30)", TRACE.ticks or 0, fps)
	lines[#lines + 1] = "os.clock around each phase; 'aim' is inside 'update', so it is a share, not a sum"
	lines[#lines + 1] = string.format("%-8s %8s %8s %7s", "phase", "avg ms", "max ms", "frames")
	local names = { "visuals", "aim", "trace", "flush" }
	for _, name in ipairs(names) do
		local entry = cost[name]
		if entry and entry.n > 0 then
			lines[#lines + 1] = string.format("%-8s %8.2f %8.2f %7d", name, entry.sum / entry.n, entry.max, entry.n)
		end
	end
	local update = cost.visuals
	if update and update.n > 0 then
		local average = update.sum / update.n
		if average < 0.05 then
			lines[#lines + 1] = "visible cost is below os.clock resolution (<0.05 ms/frame): this script is not the frame cost"
		else
			local share = average / (1000 / math.max(fps, 1))
			lines[#lines + 1] = string.format("this script owns %.1f%% of the frame", share * 100)
		end
	end
	return lines
end

function REPORT.aimSample(ang, dist, target, mode, moved)
	if type(ang) ~= "number" or ang ~= ang then return end
	local samples = REPORT.aimSamples
	if not samples then samples = {}; REPORT.aimSamples = samples end
	samples[#samples + 1] = {
		t = nowElapsed(), ang = ang, dist = dist or 0,
		-- The aim loop's own hold start, so the timeline groups holds exactly
		-- instead of guessing from sample gaps (a slow frame is not a new hold).
		hold = visuals.aimHoldStart,
		tgt = tostring(target or "?"), mode = tostring(mode or "?"), moved = moved == true,
	}
	if #samples > 900 then table.remove(samples, 1) end
end

function REPORT.aimTimelineLines()
	local samples = REPORT.aimSamples
	local lines = {}
	if not samples or #samples == 0 then
		lines[#lines + 1] = "no aim samples: the aim was never held while a body was in range"
		lines[#lines + 1] = "columns would be: hold duration, first/min/avg angle, samples under 3 and 1.2 deg, settle time"
		return lines
	end
	-- Group by the hold the sample was taken in. A gap check is kept as the
	-- fallback for an executor where the hold start was never set.
	local holds, current = {}, nil
	for _, s in ipairs(samples) do
		if not current or (s.hold and current.hold and s.hold ~= current.hold)
			or (not s.hold and s.t - current.last > 1.5) then
			current = { hold = s.hold, start = s.t, last = s.t, n = 0, first = s.ang, min = s.ang, sum = 0,
				under3 = 0, under1 = 0, tgt = s.tgt, mode = s.mode, reached = nil }
			holds[#holds + 1] = current
		end
		current.last = s.t
		current.n = current.n + 1
		current.sum = current.sum + s.ang
		if s.ang < current.min then current.min = s.ang end
		if s.ang < 3 then current.under3 = current.under3 + 1 end
		if s.ang < 1.2 then
			current.under1 = current.under1 + 1
			if not current.reached then current.reached = s.t - current.start end
		end
	end
	local best, worst = nil, nil
	for _, hold in ipairs(holds) do
		if not best or hold.min < best.min then best = hold end
		if not worst or hold.min > worst.min then worst = hold end
	end
	lines[#lines + 1] = string.format("holds=%d  samples=%d  best hold min=%.1f deg  worst hold min=%.1f deg  (a miss that never gets under ~3 deg is a target/turn problem, a 0.2 deg miss is a shot-direction problem)",
		#holds, #samples, best and best.min or -1, worst and worst.min or -1)
	lines[#lines + 1] = "columns: # duration samples first min avg under3 under1 settle target mode"
	for index, hold in ipairs(holds) do
		if index > 24 then
			lines[#lines + 1] = string.format("... %d more holds", #holds - 24)
			break
		end
		lines[#lines + 1] = string.format("#%02d %6.2fs %4d %5.1f %5.1f %5.1f %4d %4d  %s  %s %s",
			index, hold.last - hold.start, hold.n, hold.first, hold.min, hold.sum / math.max(hold.n, 1),
			hold.under3, hold.under1,
			hold.reached and string.format("%.2fs", hold.reached) or "never", hold.tgt, hold.mode)
	end
	local last = holds[#holds]
	if last and last.n > 1 then
		local trace, seen, step = {}, 0, math.max(1, math.ceil(last.n / 40))
		for _, s in ipairs(samples) do
			if s.t >= last.start - 0.001 then
				seen = seen + 1
				if seen % step == 0 and #trace < 40 then trace[#trace + 1] = string.format("%.0f", s.ang) end
			end
		end
		lines[#lines + 1] = "last hold: " .. table.concat(trace, " ") .. "  (degrees, 5 Hz)"
	end
	return lines
end

function REPORT.shotRecord(index, source, onBody, firstRay)
	local rows = REPORT.shots
	if not rows then rows = {}; REPORT.shots = rows end
	local held = (visuals.aiming == true or visuals.polled == true)
	rows[#rows + 1] = {
		i = index, t = nowElapsed(), source = tostring(source or "?"),
		-- A click fired while the aim was released must not inherit the last
		-- hold's angle: an empty cell is honest, a stale one is not.
		ang = held and visuals.aimAngleNow or nil,
		dist = held and visuals.aimDistance or nil,
		tgt = held and tostring(visuals.lastAim or "none") or "none",
		mode = tostring(visuals.mouseMode or "plain"),
		held = held,
		onBody = onBody, ray = firstRay, result = "no feedback",
	}
	if #rows > 200 then table.remove(rows, 1) end
end

function REPORT.shotScore(name, oldValue, newValue)
	local rows = REPORT.shots
	if not rows then return end
	-- Only a kill-like counter counts. A Deaths increment right after firing is
	-- not a hit, and neither is a Time or Money tick; the old version accepted
	-- any local leaderstat change.
	local lower = string.lower(tostring(name))
	-- Deliberately no "win": a round-win counter ticking after a shot is not a
	-- kill, and "score" already covers the usual kill-counter names.
	local killLike = string.find(lower, "kill", 1, true) or string.find(lower, "frag", 1, true)
		or string.find(lower, "elim", 1, true) or string.find(lower, "score", 1, true)
	if not killLike then return end
	if type(oldValue) == "number" and type(newValue) == "number" and newValue <= oldValue then return end
	local now = nowElapsed()
	for index = #rows, math.max(1, #rows - 10), -1 do
		local row = rows[index]
		if now - row.t <= 2.5 then
			-- Only the newest click is a candidate, and only once: two counters
			-- moving for one kill (Kills then Score) must not label an older
			-- click as the hit.
			if row.result == "no feedback" then
				row.result = string.format("%s %s->%s", tostring(name), tostring(oldValue), tostring(newValue))
			end
			return
		end
	end
end

function REPORT.shotAuditLines()
	local rows = REPORT.shots
	local lines = {}
	if not rows or #rows == 0 then
		lines[#lines + 1] = "no clicks this run (InputBegan and Mouse.Button1Down both missed them, or you never fired)"
		return lines
	end
	local onBody, held, confirmed = 0, 0, 0
	for _, row in ipairs(rows) do
		if row.onBody then onBody = onBody + 1 end
		if row.held then held = held + 1 end
		if row.result ~= "no feedback" then confirmed = confirmed + 1 end
	end
	lines[#lines + 1] = string.format("clicks=%d  while aiming=%d  crosshair on a soldier body=%d  kill/score feedback=%d",
		#rows, held, onBody, confirmed)
	lines[#lines + 1] = "columns: # time ang dist target onBody mode result  ('result' is a kill-like score change within 2.5 s)"
	for index = math.max(1, #rows - 29), #rows do
		local row = rows[index]
		lines[#lines + 1] = string.format("#%d %6.2fs ang=%s dist=%s tgt=%s onBody=%s mode=%s  %s",
			row.i, row.t, row.ang and string.format("%.1f", row.ang) or "?",
			row.dist and string.format("%.0f", row.dist) or "?",
			row.tgt, (row.onBody == true and "yes" or "no"), row.mode, row.result)
	end
	local watched = 0
	for _ in pairs(EV.watched) do watched = watched + 1 end
	lines[#lines + 1] = ""
	lines[#lines + 1] = string.format("leaderstats values registered=%d  connected=%d  (kill feedback needs a kill-like counter such as Kills/Score/Frags)",
		watched, EV.connected or 0)
	if confirmed == 0 then
		lines[#lines + 1] = "No kill or score change followed any click."
		lines[#lines + 1] = "This client cannot observe a non-lethal hit: Player.Character is a 1x1x1 stub and its"
		lines[#lines + 1] = "Humanoid never lost HP in any run, so a body hit without a kill reads exactly like a miss."
		lines[#lines + 1] = "Read the ang column instead: a small ang with onBody=yes and no kill is the signature of a"
		lines[#lines + 1] = "shot that is not fired where the camera points."
	end
	return lines
end

function REPORT.teamSplitLines()
	local lines = {}
	local teams = visuals.teams
	local tableRows = REPORT.bodyTable or {}
	lines[#lines + 1] = string.format("bodies last seen=%d  split=%s  source=%s  local signature=%s  override=%s  allEnemies=%s",
		#tableRows,
		visuals.nativeSynced and "native" or (teams and "yes" or "none"),
		visuals.nativeSynced and "native (globals.cli_teams)" or (teams and tostring(teams.source or "?") or "-"),
		tostring(visuals.localSig or "?"), tostring(visuals.teamOverride or "none"), tostring(visuals.allEnemies == true))
	if visuals.nativeSynced then
		lines[#lines + 1] = "TEAMS: " .. tostring(visuals.nativeText) .. " - the game's own team numbers, not appearance"
	end
	local markerFriendly, markerEnemy = 0, 0
	for _, row in ipairs(tableRows) do
		if row.gui == "friendly" then markerFriendly = markerFriendly + 1
		elseif row.gui == "enemy" then markerEnemy = markerEnemy + 1 end
	end
	if markerFriendly + markerEnemy > 0 then
		lines[#lines + 1] = string.format("game markers: friendly=%d enemy=%d  (the game's own billboard on a soldier; the only team signal that has worked)", markerFriendly, markerEnemy)
	end
	if not teams and not visuals.nativeSynced then
		lines[#lines + 1] = ""
		if markerFriendly + markerEnemy > 0 then
			lines[#lines + 1] = "No appearance split formed, but the game's own markers did label bodies: a friendly marker"
			lines[#lines + 1] = "is a teammate. Bodies with no marker stay unknown on purpose (an unstreamed teammate"
			lines[#lines + 1] = "looks the same), so the hub must infer enemies, not this report."
		else
			lines[#lines + 1] = "No split formed. This game exposes no Player.Team, no team instance and no team"
			lines[#lines + 1] = "attribute, and no marker was found on a body in this run. Two ways to make it useful:"
			lines[#lines + 1] = "  _G.FRONTLINES_ESP_ALL_ENEMIES = true            -- free-for-all: every body is an enemy"
			lines[#lines + 1] = "  _G.FRONTLINES_ESP_TEAM_SIG = \"<a signature>\"     -- that signature is friendly, the rest enemy"
			lines[#lines + 1] = "Copy a signature from the table below (the one worn by your own body)."
		end
	end
	if teams and teams.counts then
		local sorted = {}
		for key, count in pairs(teams.counts) do
			sorted[#sorted + 1] = { key = key, count = count, side = teams[key] or "?" }
		end
		table.sort(sorted, function(a, b) return a.count > b.count end)
		for _, item in ipairs(sorted) do
			lines[#lines + 1] = string.format("  signature %s  bodies=%d  side=%s", item.key, item.count, item.side)
		end
	end
	if #tableRows > 0 then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "columns: body dist parts uniform signature side marker drawn"
		for index = 1, math.min(#tableRows, 24) do
			local row = tableRows[index]
			-- The marker outranks appearance: it is the game's own answer.
			local side = row.side
			if row.gui then side = row.gui end
			lines[#lines + 1] = string.format("  %s %5.0f %3d %s %s %s %s %s",
				row.name, row.dist or 0, row.parts or 0, tostring(row.uniform), tostring(row.sig),
				tostring(side or "?"), tostring(row.gui), row.drawn and "yes" or "no")
		end
	end
	return lines
end

function REPORT.packetSlotLines()
	local lines = {}
	local rows = {}
	for _, slot in pairs(PKT.slots) do rows[#rows + 1] = slot end
	if #rows == 0 then
		lines[#lines + 1] = string.format("no live track: decoded rows=%d  max players/packet=%d  local from stream=%s",
			PKT.seq, PKT.players, tostring(PKT.localPos))
		return lines
	end
	table.sort(rows, function(a, b) return (a.hits or 0) > (b.hits or 0) end)
	lines[#lines + 1] = string.format("live slots=%d  decoded rows=%d  max players/packet=%d  local from stream=%s",
		#rows, PKT.seq, PKT.players, tostring(PKT.localPos))
	lines[#lines + 1] = "columns: id age hits speed pos  (speed in studs/s, smoothed; a strike is ~100+)"
	local now = nowElapsed()
	for index = 1, math.min(#rows, 16) do
		local slot = rows[index]
		lines[#lines + 1] = string.format("  #%d %5.2fs %4d %7.0f  %.1f,%.1f,%.1f",
			slot.id, now - (slot.seen or now), slot.hits or 0, slot.speed or 0, slot.x, slot.y, slot.z)
	end
	return lines
end

-- Part -> the Workspace.soldier_model it belongs to. Used once per click, so a
-- short ancestor walk is fine; it is not on the per-frame path.
function REPORT.partIsBody(part)
	local current = part
	for _ = 1, 6 do
		if not current then return nil end
		local okClass, class = pcall(function() return current.ClassName end)
		local okName, name = pcall(function() return current.Name end)
		if okClass and class == "Model" and okName then
			local lower = string.lower(tostring(name))
			if string.find(lower, "soldier", 1, true)
				and not string.find(lower, "ragdoll", 1, true)
				and not string.find(lower, "corpse", 1, true) then
				return tostring(name)
			end
		end
		local okParent, parent = pcall(function() return current.Parent end)
		current = okParent and parent or nil
	end
	return nil
end

function REPORT.runHealthLines()
	local lines = {}
	local elapsed = math.max(nowElapsed(), 0.001)
	local fps = (TRACE.ticks or 0) / elapsed
	local problems, warnings = 0, 0
	local problems_list, notes = {}, {}
	local function cost(name)
		local entry = REPORT.cost and REPORT.cost[name]
		if entry and entry.n > 0 then return entry.sum / entry.n end
		return 0
	end
	local function problem(text)
		problems = problems + 1
		problems_list[#problems_list + 1] = "FAIL " .. text
	end
	local function warning(text)
		warnings = warnings + 1
		notes[#notes + 1] = "WARN " .. text
	end
	local function note(text) notes[#notes + 1] = "OK   " .. text end

	if visuals.error then problem("the render loop threw: " .. tostring(visuals.error)) end
	if fps > 0 and fps < 45 then
		warning(string.format("average %.1f fps over %.0fs; this script costs update %.2f + aim %.2f + trace %.2f + flush %.2f ms/frame",
			fps, elapsed, cost("visuals"), cost("aim"), cost("trace"), cost("flush")))
	end
	if cost("visuals") > 4 then
		warning(string.format("the visual loop costs %.2f ms/frame: _G.FRONTLINES_ESP_HIGHLIGHT=false removes the most expensive pass", cost("visuals")))
	end
	local bodies = #(REPORT.bodyTable or {})
	local markerFriendly, markerEnemy = 0, 0
	for _, row in ipairs(REPORT.bodyTable or {}) do
		if row.gui == "friendly" then markerFriendly = markerFriendly + 1
		elseif row.gui == "enemy" then markerEnemy = markerEnemy + 1 end
	end
	if bodies > 0 and (visuals.enemyCount or 0) == 0 then
		problem(string.format("%d soldier bodies were tracked but 0 were called ENEMY: the filter is hiding every body", bodies))
		if markerFriendly + markerEnemy > 0 then
			notes[#notes + 1] = string.format("     the game's own markers did work: friendly=%d enemy=%d (a marker is the one team signal this client gets)", markerFriendly, markerEnemy)
		elseif visuals.teams then
			notes[#notes + 1] = "     the split exists but no body was hostile - check TEAM SPLIT"
		else
			notes[#notes + 1] = "     _G.FRONTLINES_ESP_ALL_ENEMIES = true for this match, or set _G.FRONTLINES_ESP_TEAM_SIG"
		end
	elseif bodies >= 3 and not visuals.teams then
		warning("no team split and no explicit mode: every unmarked body is drawn PLAYER (see TEAM SPLIT)")
	end
	local asked, applied = visuals.aimAskTotal or 0, visuals.aimAppliedTotal or 0
	if asked > 20 then
		local ratio = applied / math.max(asked, 0.001)
		if ratio < 0.25 then
			problem(string.format("only %.0f%% of the requested turn arrived (asked %.0f deg, got %.0f deg): mousemoverel is not reaching the view", ratio * 100, asked, applied))
		elseif ratio < 0.6 then
			warning(string.format("only %.0f%% of the requested turn arrived (asked %.0f deg, got %.0f deg): the aim is fighting the game's camera smoothing", ratio * 100, asked, applied))
		else
			note(string.format("%.0f%% of the requested turn arrived (asked %.0f deg, got %.0f deg)", ratio * 100, asked, applied))
		end
	end
	if visuals.mouseDead then
		if visuals.silentOk then
			note(string.format("mousemoverel is dead here; silent aim rewrote the bullet at spawn %d time(s)", visuals.silentHits or 0))
		else
			warning("mousemoverel was declared dead and silent aim did not install: the aim moves the picture, not the shot - see the silent aim line")
		end
	end
	local shots = REPORT.shots or {}
	if #shots > 0 then
		local confirmed, onBody = 0, 0
		for _, row in ipairs(shots) do
			if row.result ~= "no feedback" then confirmed = confirmed + 1 end
			if row.onBody then onBody = onBody + 1 end
		end
		if confirmed == 0 then
			if onBody > 0 then
				warning(string.format("%d clicks with the crosshair on a body and no kill registered: either the shots are not landing or there is no kill counter to see (non-lethal hits are unobservable here)", #shots))
			else
				warning(string.format("%d clicks and no kill registered: no kill-like score change within 2.5 s (none had the crosshair on a body either)", #shots))
			end
		else
			note(string.format("%d of %d clicks produced a kill-like score change", confirmed, #shots))
		end
	end
	if PACKET_IO.dropped > 0 or PACKET_IO.lost > 0 then
		warning(string.format("packet capture dropped %d and lost %d rows: the decode is behind the stream", PACKET_IO.dropped, PACKET_IO.lost))
	end
	if IO.dupes > 0 then
		warning(string.format("%d duplicate live lines were suppressed (the old writer appended one flush batch twelve times)", IO.dupes))
	end
	if IO.dropped > 0 then
		warning(string.format("%d live lines were dropped when the write queue hit its cap", IO.dropped))
	end
	if visuals.gameGlobals then
		local reachable = false
		for _, line in ipairs(visuals.gameGlobals) do
			if string.find(tostring(line), "source=getrenv", 1, true) then reachable = true end
		end
		if reachable then
			note("the game's own _G was reachable (see GAME _G STATE)")
		else
			notes[#notes + 1] = "NOTE the game's own _G was not reachable from this executor, so the aim state could not be read (GAME _G STATE says what was tried)"
		end
	end

	lines[#lines + 1] = string.format("%d failure(s) and %d warning(s) in this run", problems, warnings)
	lines[#lines + 1] = "every line below is a fact about this run, in the order worth fixing them"
	lines[#lines + 1] = ""
	for _, line in ipairs(problems_list) do lines[#lines + 1] = line end
	for _, line in ipairs(notes) do lines[#lines + 1] = line end
	if problems == 0 and warnings == 0 then
		lines[#lines + 1] = "OK   nothing detected: logs, aim, team split and packet stream all behaved"
	end
	return lines
end

function REPORT.fallbackReport(errorText)
	local lines = {}
	lines[#lines + 1] = "FRONTLINES DEEP DUMP - FALLBACK REPORT"
	lines[#lines + 1] = "the full report builder failed: " .. tostring(errorText)
	lines[#lines + 1] = "build=" .. BUILD
	lines[#lines + 1] = "report=" .. tostring(REPORT_PATH)
	lines[#lines + 1] = string.format("place=%s job=%s player=%s",
		tostring(game.PlaceId), tostring(game.JobId), tostring(LocalPlayer and LocalPlayer.Name))
	lines[#lines + 1] = string.format("elapsed=%.1fs clicks=%d calls=%d shots=%d incoming=%d packets=%d",
		nowElapsed(), clickTotal, callTotal, shotTotal, incomingTotal, PACKET_IO.seen)
	lines[#lines + 1] = "the full run is below: this is the live log, verbatim"
	lines[#lines + 1] = ""
	lines[#lines + 1] = "LIVE LOG (" .. tostring(#liveLines) .. " lines)"
	local first = math.max(1, #liveLines - 4000)
	for index = first, #liveLines do lines[#lines + 1] = liveLines[index] end
	return table.concat(lines, "\n")
end

function REPORT.sealLiveLog()
	if not canWrite or not LIVE_PATH or #liveLines == 0 then return false end
	-- Stop the async writer BEFORE the rewrite: a chunk still in flight would
	-- land after this file and repeat the tail the rewrite just wrote.
	IO.sealed = true
	IO.queue = {}
	IO.pending = ""
	return writeFile(LIVE_PATH, table.concat(liveLines, "\n") .. "\n")
end

--===========================================================================
-- DEEPER  (v4.0)  - the one-run answer set
--
-- Three questions kept the hub from working: which method really fires the
-- gun, which signal says "friendly", and where the shot is sent. This block
-- answers all three in one run and ends with a verdict to copy into the hub.
--
-- It does four things the older dumper did not:
--   1. CLICK TEST - it fires the equipped tool once per method (mouse1click,
--      mouse1press, VirtualInputManager, VirtualUser, Tool:Activate) and keeps
--      the one that produced Tool.Activated, an ammo change or a remote call.
--      _G.FRONTLINES_DUMP_CLICK_TEST = false turns it off (it shoots).
--   2. TOOL / REMOTE ANATOMY - every tool value, and every client handler with
--      its upvalue strings, which is where a game's own shoot remote shows up.
--   3. TEAM SIGNALS - every marker, tag and attribute per body, scored against
--      the game's own friendly_marker/enemy_gui labels, so a rule is proven
--      instead of guessed.
--   4. SOURCE HUNT - the client's own decompiled code, searched for FireServer
--      call sites, team tests and damage code, printed as script:line.
-- _G.FRONTLINES_DUMP_DEEPER = false turns the whole block off.
--===========================================================================
REPORT.DEEPER = (function()
	local MARKER_WORDS = {
		"friendly", "enemy", "ally", "hostile", "team", "squad", "marker",
		"indicator", "billboard", "highlight", "health", "hp", "level", "plate",
	}
	local AMMO_WORDS = {
		"ammo", "clip", "magazine", "mag", "reserve", "bullet", "shell", "round", "reload",
	}
	local SHOT_WORDS = {
		"shoot", "fire", "shot", "bullet", "hit", "damage", "attack", "weapon", "gun",
	}

	local state = {
		clickRan = false, clickDone = false, clickAt = nil, clickNote = nil,
		clickRows = {}, clickWorked = nil,
		tools = {}, toolsAt = nil,
		rows = {}, models = {}, rules = {}, markerNames = {}, teamsAt = nil,
		remoteRows = {}, remotesAt = nil,
		source = nil, sourceStats = nil, sourceAt = nil,
		aim = nil, collected = false, collectedAt = nil, ms = 0,
	}

	local function field(object, name)
		if object == nil then return nil end
		local ok, value = pcall(function() return object[name] end)
		if ok then return value end
		return nil
	end

	local function low(value)
		return string.lower(tostring(value or ""))
	end

	local function hasWord(text, words)
		local lower = low(text)
		for index = 1, #words do
			if string.find(lower, words[index], 1, true) then return words[index] end
		end
		return nil
	end

	local function kids(object)
		if object == nil then return {} end
		local ok, list = pcall(function() return object:GetChildren() end)
		if ok and type(list) == "table" then return list end
		return {}
	end

	local function countOf(map)
		local total = 0
		for _ in pairs(map or {}) do total = total + 1 end
		return total
	end

	local function attrsLine(object, limit)
		local ok, attrs = pcall(function() return object:GetAttributes() end)
		if not ok or type(attrs) ~= "table" then return nil end
		local names = {}
		for key, value in pairs(attrs) do
			if #names >= (limit or 10) then break end
			names[#names + 1] = tostring(key) .. "=" .. tostring(value)
		end
		if #names == 0 then return nil end
		table.sort(names)
		return table.concat(names, ",")
	end

	local function tagsOf(object)
		local out = {}
		local ok, tags = pcall(function() return CollectionService:GetTags(object) end)
		if ok and type(tags) == "table" then
			for index = 1, math.min(#tags, 8) do out[#out + 1] = tostring(tags[index]) end
		end
		return out
	end

	-- One handler, described by what it closes over. A client script that sends a
	-- shot keeps the remote in an upvalue, so the remote's name is printed here
	-- even when the metatable hooks are off.
	local function handlerInfo(fn)
		local info = { name = "?", source = "?", ups = {} }
		if type(fn) ~= "function" then
			info.source = "(not a lua function)"
			return info
		end
		if type(debug) == "table" and type(debug.info) == "function" then
			local okName, name = pcall(debug.info, fn, "n")
			if okName and name then info.name = tostring(name) end
			local okSource, source = pcall(debug.info, fn, "s")
			if okSource and source then info.source = tostring(source) end
		end
		if type(debug) == "table" and type(debug.getupvalue) == "function" then
			for slot = 1, 10 do
				local ok, name, value = pcall(debug.getupvalue, fn, slot)
				if not ok or name == nil then break end
				local text = tostring(name) .. ":" .. typeName(value)
				if type(value) == "string" then
					text = text .. "=" .. string.format("%q", value):sub(1, 70)
				elseif typeName(value) == "Instance" then
					text = text .. "=" .. tostring(field(value, "Name"))
				elseif type(value) == "number" or type(value) == "boolean" then
					text = text .. "=" .. tostring(value)
				end
				info.ups[#info.ups + 1] = text
				if #info.ups >= 8 then break end
			end
		end
		return info
	end

	local function signalInfo(signal, maxHandlers)
		local out = { count = nil, handlers = {} }
		if not signal or type(getconnections) ~= "function" then return out end
		local ok, connections = pcall(getconnections, signal)
		if not ok or type(connections) ~= "table" then return out end
		out.count = #connections
		for index = 1, math.min(#connections, maxHandlers or 4) do
			local connection = connections[index]
			local fn = field(connection, "Function")
			if type(fn) ~= "function" then fn = field(connection, "func") end
			out.handlers[#out.handlers + 1] = handlerInfo(fn)
		end
		return out
	end

	-- ------------------------------------------------------------------ tools

	local function toolList()
		local out, seen = {}, {}
		local function add(container)
			if not container then return end
			for _, child in ipairs(kids(container)) do
				if field(child, "ClassName") == "Tool" and not seen[child] then
					seen[child] = true
					out[#out + 1] = child
				end
			end
		end
		local character = LocalPlayer and field(LocalPlayer, "Character")
		if character then
			add(character)
			-- Some games nest the weapon one folder down ("Loadout", "Holster").
			for _, child in ipairs(kids(character)) do
				if field(child, "ClassName") ~= "Tool" then add(child) end
			end
		end
		if LocalPlayer then add(LocalPlayer:FindFirstChild("Backpack")) end
		add(service("StarterPack"))
		return out
	end

	local function equippedTool()
		local character = LocalPlayer and field(LocalPlayer, "Character")
		if not character then return nil end
		for _, child in ipairs(kids(character)) do
			if field(child, "ClassName") == "Tool" then return child end
		end
		return nil
	end

	-- Any number or string whose name reads like ammo. A shot that the client
	-- cannot see as a Tool.Activated still shows up as one of these moving.
	local function ammoSnapshot()
		local tool = equippedTool()
		if not tool then return "no tool" end
		local parts, stack, guard = {}, { tool }, 0
		while #stack > 0 and guard < 160 do
			local node = table.remove(stack)
			guard = guard + 1
			for _, child in ipairs(kids(node)) do stack[#stack + 1] = child end
			local class = field(node, "ClassName")
			local name = tostring(field(node, "Name") or "?")
			if class == "StringValue" or class == "NumberValue" or class == "IntValue" then
				if hasWord(name, AMMO_WORDS) then
					parts[#parts + 1] = name .. "=" .. tostring(field(node, "Value"))
				end
			end
			local okAttr, attrs = pcall(function() return node:GetAttributes() end)
			if okAttr and type(attrs) == "table" then
				for key, value in pairs(attrs) do
					if hasWord(key, AMMO_WORDS) then
						parts[#parts + 1] = tostring(key) .. "=" .. tostring(value)
					end
				end
			end
		end
		if #parts == 0 then return "no ammo value" end
		table.sort(parts)
		return table.concat(parts, ",")
	end

	-- This game never creates a Tool: the gun lives in its own HUD and a shot
	-- shows as a one-shot gun sound starting. Without hooks these sounds are the
	-- only proof a click fired, so the sound list is read once and then polled.
	local function soundNodes()
		if state.sounds then return state.sounds end
		local list = {}
		local okAll, all = pcall(function() return workspace:GetDescendants() end)
		if okAll and type(all) == "table" then
			for _, node in ipairs(all) do
				local okKind, isSound = pcall(function() return node.ClassName == "Sound" end)
				if okKind and isSound then
					local okName, name = pcall(function() return node.Name end)
					local lower = string.lower(tostring(name or ""))
					if string.find(lower, "initial", 1, true) or string.find(lower, "fire", 1, true)
						or string.find(lower, "shoot", 1, true) or string.find(lower, "bolt", 1, true) then
						list[#list + 1] = node
					end
				end
			end
		end
		state.sounds = list
		return list
	end

	local function noiseSnapshot()
		local count = 0
		for _, sound in ipairs(soundNodes()) do
			local ok, playing = pcall(function() return sound.IsPlaying end)
			if ok and playing then count = count + 1 end
		end
		return tostring(count)
	end

	local function measure()
		return {
			act = toolActivations or 0, click = clickTotal or 0,
			call = callTotal or 0, fire = fireServerCalls or 0,
			ammo = ammoSnapshot(),
			noise = noiseSnapshot(),
		}
	end

	local function tryMethod(label, fn)
		local before = measure()
		local ok, err = pcall(fn)
		-- A gun that fires at all answers inside a frame or two. The wait also
		-- keeps the methods apart, so one shot cannot be credited to two.
		task.wait(0.9)
		local after = measure()
		local row = {
			label = label, ok = ok, err = (not ok) and tostring(err) or nil,
			act = (after.act or 0) - (before.act or 0),
			call = (after.call or 0) - (before.call or 0),
			fire = (after.fire or 0) - (before.fire or 0),
			ammo = after.ammo ~= before.ammo and (tostring(before.ammo) .. " -> " .. tostring(after.ammo)) or nil,
			noise = after.noise ~= before.noise and (tostring(before.noise) .. " -> " .. tostring(after.noise)) or nil,
			beforeAmmo = before.ammo,
		}
		-- Tool.Activated is the game's own "the weapon was used" signal, an ammo
		-- change is the client showing the shot, and a gun sound starting is the
		-- proof this game gives when there is no Tool at all. A bare outgoing
		-- call is only a hint: keepalives move it too.
		row.worked = (row.act > 0) or (row.ammo ~= nil) or (row.noise ~= nil)
		row.hint = (not row.worked) and (row.call > 0 or row.fire > 0) or false
		state.clickRows[#state.clickRows + 1] = row
		if row.worked and not state.clickWorked then state.clickWorked = label end
		live(string.format("CLICK TEST %s -> %s (act=%d calls=%d ammo=%s noise=%s)",
			label, row.worked and "FIRED" or "no shot", row.act, row.call, tostring(row.ammo), tostring(row.noise)))
		return row.worked
	end

	local function apiClickTest()
		if state.clickDone or state.clickRan then return end
		if _G.FRONTLINES_DUMP_CLICK_TEST == false then
			state.clickNote = "off (_G.FRONTLINES_DUMP_CLICK_TEST = false)"
			state.clickDone = true
			return
		end
		if not localAlive() then return end
		-- This game has no Tool class: the gun is drawn by the client, so waiting
		-- for a Tool meant this test never ran in any real match. Run it on the
		-- bare click and read the shot from the gun sounds instead.
		local tool = equippedTool()
		state.clickRan = true
		state.clickAt = nowElapsed()
		state.clickTool = tool and tostring(field(tool, "Name") or "?") or "none (no Tool class in this game)"
		local camera = workspace.CurrentCamera
		local viewport = camera and field(camera, "ViewportSize")
		local x = viewport and math.floor((viewport.X or 800) / 2) or 400
		local y = viewport and math.floor((viewport.Y or 600) / 2) or 300
		local methods = {}
		-- Order is deliberate: the cheapest executor-native click first, the
		-- game's own Tool API last. The first method that fires wins and the
		-- test stops, so the player only loses a few rounds of ammo.
		if type(mouse1click) == "function" then
			methods[#methods + 1] = { "mouse1click", function() mouse1click() end }
		end
		if type(mouse1press) == "function" and type(mouse1release) == "function" then
			methods[#methods + 1] = { "mouse1press+mouse1release", function()
				mouse1press()
				task.wait(0.08)
				mouse1release()
			end }
		end
		local vim = service("VirtualInputManager")
		if vim and type(field(vim, "SendMouseButtonEvent")) == "function" then
			methods[#methods + 1] = { "VirtualInputManager SendMouseButtonEvent", function()
				vim:SendMouseButtonEvent(x, y, 0, true, game, 1)
				task.wait(0.08)
				vim:SendMouseButtonEvent(x, y, 0, false, game, 1)
			end }
		end
		local virtualUser = service("VirtualUser")
		if virtualUser and type(Vector2) == "table" and type(Vector2.new) == "function" then
			methods[#methods + 1] = { "VirtualUser Button1Down+Button1Up", function()
				virtualUser:Button1Down(Vector2.new(x, y))
				task.wait(0.08)
				virtualUser:Button1Up(Vector2.new(x, y))
			end }
		end
		if tool then
			methods[#methods + 1] = { "Tool:Activate()", function()
				pcall(function() tool:Activate() end)
			end }
		end
		live("CLICK TEST start: it fires the gun on purpose, once per method")
		for _, method in ipairs(methods) do
			if not localAlive() then
				state.clickNote = "the character died during the test"
				break
			end
			if tryMethod(method[1], method[2]) then break end
		end
		state.clickDone = true
		if not state.clickWorked and not state.clickNote then
			state.clickNote = "no method fired the tool (see CLICK TEST for the counters of each)"
		end
	end

	local function apiCollectTools()
		local rows = {}
		for index, tool in ipairs(toolList()) do
			if index > 12 then break end
			local record = {
				name = tostring(field(tool, "Name") or "?"),
				path = fullName(tool),
				enabled = field(tool, "Enabled"),
				handle = field(tool, "RequiresHandle"),
				canBeDropped = field(tool, "CanBeDropped"),
				attrs = attrsLine(tool, 12),
				tags = tagsOf(tool),
				values = {}, children = {},
			}
			record.act = signalInfo(field(tool, "Activated"), 4)
			record.equip = signalInfo(field(tool, "Equipped"), 3)
			record.deact = signalInfo(field(tool, "Deactivated"), 2)
			for _, child in ipairs(kids(tool)) do
				local class = tostring(field(child, "ClassName") or "?")
				record.children[#record.children + 1] = tostring(field(child, "Name") or "?") .. "(" .. class .. ")"
				if class == "StringValue" or class == "NumberValue" or class == "IntValue" or class == "BoolValue" then
					record.values[#record.values + 1] = string.format("%s=%s",
						tostring(field(child, "Name")), tostring(field(child, "Value")))
				end
			end
			-- A second level, because ammo often sits under a Frame or a Folder.
			for _, child in ipairs(kids(tool)) do
				for _, grand in ipairs(kids(child)) do
					local class = tostring(field(grand, "ClassName") or "?")
					if class == "StringValue" or class == "NumberValue" or class == "IntValue" or class == "BoolValue" then
						if #record.values < 18 then
							record.values[#record.values + 1] = string.format("%s/%s=%s",
								tostring(field(child, "Name")), tostring(field(grand, "Name")),
								tostring(field(grand, "Value")))
						end
					end
				end
			end
			rows[#rows + 1] = record
		end
		state.tools = rows
		state.toolsAt = nowElapsed()
	end

	-- ------------------------------------------------------------------ teams

	-- Every descendant whose name reads like a team marker, with the state that
	-- decides whether it is actually shown.
	local function markerScan(model)
		local hits = {}
		local stack = { { model, 0 } }
		local guard = 0
		while #stack > 0 and guard < 500 do
			local frame = table.remove(stack)
			local node, depth = frame[1], frame[2]
			guard = guard + 1
			local name = tostring(field(node, "Name") or "")
			local class = tostring(field(node, "ClassName") or "?")
			local word = hasWord(name, MARKER_WORDS)
			if word then
				local entry = class .. " " .. name
				local enabled = field(node, "Enabled")
				if enabled ~= nil then entry = entry .. " enabled=" .. tostring(enabled) end
				local visible = field(node, "Visible")
				if visible ~= nil then entry = entry .. " visible=" .. tostring(visible) end
				local transparency = field(node, "Transparency")
				if type(transparency) == "number" then
					entry = entry .. string.format(" transparency=%.2f", transparency)
				end
				hits[#hits + 1] = entry
				state.markerNames[name] = (state.markerNames[name] or 0) + 1
			end
			if depth < 3 then
				for _, child in ipairs(kids(node)) do stack[#stack + 1] = { child, depth + 1 } end
			end
		end
		return hits
	end

	local function sideOfMarkers(markers)
		local friendly, enemy = false, false
		for _, text in ipairs(markers) do
			local lower = string.lower(text)
			if string.find(lower, "friendly", 1, true) or string.find(lower, "ally", 1, true) then friendly = true end
			if string.find(lower, "enemy", 1, true) or string.find(lower, "hostile", 1, true) then enemy = true end
		end
		if friendly and not enemy then return "friendly" end
		if enemy and not friendly then return "enemy" end
		return nil
	end

	local function bodyModels()
		local models = {}
		local ok, children = pcall(function() return workspace:GetChildren() end)
		if not ok or type(children) ~= "table" then return models end
		for _, model in ipairs(children) do
			local class, name = field(model, "ClassName"), tostring(field(model, "Name") or "")
			if class == "Model" and string.find(string.lower(name), "soldier", 1, true) then
				models[#models + 1] = model
			end
		end
		return models
	end

	local function cameraPosition()
		local camera = workspace.CurrentCamera
		if not camera then return nil end
		local ok, cframe = pcall(function() return camera.CFrame end)
		if ok and cframe then return field(cframe, "Position") end
		return nil
	end

	local function apiCollectTeams()
		local origin = cameraPosition()
		local rows = {}
		local localModel = LocalPlayer and field(LocalPlayer, "Character")
		local localMarkers = localModel and markerScan(localModel) or {}
		local localAttrs = localModel and attrsLine(localModel, 12) or nil
		local localTags = localModel and tagsOf(localModel) or {}
		local localParts = 0
		if localModel then
			for _, child in ipairs(kids(localModel)) do
				local partClass = field(child, "ClassName")
				if partClass == "Part" or partClass == "MeshPart" then localParts = localParts + 1 end
			end
		end
		local playerTeam = LocalPlayer and field(LocalPlayer, "Team") or nil
		state.mine = {
			name = LocalPlayer and tostring(LocalPlayer.Name) or "?",
			team = playerTeam and tostring(field(playerTeam, "Name")) or "none",
			playerAttrs = LocalPlayer and attrsLine(LocalPlayer, 12) or nil,
			playerTags = LocalPlayer and tagsOf(LocalPlayer) or {},
			charAttrs = localAttrs, charTags = localTags,
			markers = localMarkers, parts = localParts,
			uni = localModel and fullName(localModel) or "none",
		}
		local models = bodyModels()
		state.models = models
		for index, model in ipairs(models) do
			if index > 24 then break end
			local row = {
				name = tostring(field(model, "Name") or "?"),
				path = fullName(model),
				markers = markerScan(model),
				attrs = attrsLine(model, 12),
				tags = tagsOf(model),
				features = {}, parts = 0,
			}
			row.side = sideOfMarkers(row.markers)
			-- A soldier model is not a player character in this game, but when the
			-- game does map one, the name is the difference between "a body" and
			-- "that player".
			local okOwner, owner = pcall(function() return Players:GetPlayerFromCharacter(model) end)
			if okOwner and owner then row.owner = tostring(owner.Name) end
			for _, child in ipairs(kids(model)) do
				local partClass = tostring(field(child, "ClassName") or "?")
				local childName = tostring(field(child, "Name") or "?")
				row.features[#row.features + 1] = "child:" .. childName
				if partClass == "Part" or partClass == "MeshPart" then row.parts = row.parts + 1 end
				if partClass == "Humanoid" then
					row.health = field(child, "Health")
					row.maxHealth = field(child, "MaxHealth")
				end
				if partClass == "Part" or partClass == "MeshPart" then
					local okPosition, position = pcall(function() return child.Position end)
					if okPosition and position and origin then
						-- A mock or a stub part can carry a plain table, so the
						-- subtraction stays inside a pcall.
						local okDistance, distance = pcall(function() return (position - origin).Magnitude end)
						if okDistance and type(distance) == "number" then
							if not row.dist or distance < row.dist then row.dist = distance end
						end
					end
				end
			end
			local okAttr, attrs = pcall(function() return model:GetAttributes() end)
			if okAttr and type(attrs) == "table" then
				for key, value in pairs(attrs) do
					row.features[#row.features + 1] = "attr:" .. tostring(key) .. "=" .. tostring(value)
				end
			end
			for _, tag in ipairs(row.tags) do
				row.features[#row.features + 1] = "tag:" .. tag
			end
			rows[#rows + 1] = row
		end
		state.rows = rows
		state.teamsAt = nowElapsed()

		-- Score every feature against the game's own marker labels. A feature
		-- that is 100% one side on two or more bodies is a real rule; anything
		-- less is a coincidence and is printed with its number, not hidden.
		local buckets, ranked = {}, {}
		local labelled = 0
		for _, row in ipairs(rows) do
			if row.side then
				labelled = labelled + 1
				for _, feature in ipairs(row.features) do
					local bucket = buckets[feature]
					if not bucket then
						bucket = { friendly = 0, enemy = 0 }
						buckets[feature] = bucket
					end
					bucket[row.side] = bucket[row.side] + 1
				end
			end
		end
		for feature, bucket in pairs(buckets) do
			local total = bucket.friendly + bucket.enemy
			if total > 0 then
				local side = bucket.friendly >= bucket.enemy and "friendly" or "enemy"
				local hit = math.max(bucket.friendly, bucket.enemy)
				ranked[#ranked + 1] = {
					feature = feature, side = side, hit = hit, total = total,
					purity = hit / total,
				}
			end
		end
		table.sort(ranked, function(a, b)
			if a.purity ~= b.purity then return a.purity > b.purity end
			if a.total ~= b.total then return a.total > b.total end
			return a.feature < b.feature
		end)
		state.rules = ranked
		state.labelled = labelled
	end

	-- --------------------------------------------------------------- remotes

	local function apiCollectRemotes()
		local rows = {}
		for index, entry in ipairs(remoteList or {}) do
			if index > 90 then break end
			if (entry.listeners or 0) > 0 and entry.instance then
				local property = entry.class == "BindableEvent" and "Event" or "OnClientEvent"
				local okSignal, signal = pcall(function() return entry.instance[property] end)
				if okSignal and signal then
					local info = signalInfo(signal, 3)
					rows[#rows + 1] = {
						name = tostring(field(entry.instance, "Name") or "?"),
						path = entry.path, class = entry.class,
						listeners = entry.listeners, handlers = info.handlers,
					}
				end
			end
		end
		state.remoteRows = rows
		state.remotesAt = nowElapsed()
	end

	-- ------------------------------------------------------------------- aim

	local function partsOf(model)
		local parts = {}
		for _, child in ipairs(kids(model)) do
			local class = tostring(field(child, "ClassName") or "?")
			if class == "Part" or class == "MeshPart" then
				parts[#parts + 1] = {
					instance = child,
					name = tostring(field(child, "Name") or "?"),
					position = field(child, "Position"),
					size = field(child, "Size"),
				}
			end
		end
		return parts
	end

	-- The head is the part every aim needs: it is the smallest box that still
	-- gets a hit. Without a part called head, the highest part is the next best
	-- guess, and the report says which one it picked.
	local function bestAimPart(parts)
		for _, part in ipairs(parts) do
			if string.find(string.lower(part.name), "head", 1, true) then return part, "name contains head" end
		end
		local best = nil
		for _, part in ipairs(parts) do
			if part.position and (not best or part.position.Y > best.position.Y) then best = part end
		end
		if best then return best, "highest part" end
		return nil, "no part"
	end

	local function apiCollectAim()
		local origin = cameraPosition()
		local rows = {}
		local ignore = {}
		local character = LocalPlayer and field(LocalPlayer, "Character")
		if character then ignore[#ignore + 1] = character end
		if visuals.folder then ignore[#ignore + 1] = visuals.folder end
		for index, model in ipairs(state.models or {}) do
			if index > 10 then break end
			local parts = partsOf(model)
			local part, why = bestAimPart(parts)
			if part then
				local row = {
					name = tostring(field(model, "Name") or "?"),
					part = part.name, why = why, parts = #parts,
					size = part.size,
					dist = nil,
				}
				if origin and part.position then
					local okDistance, distance = pcall(function() return (part.position - origin).Magnitude end)
					if okDistance and type(distance) == "number" then row.dist = distance end
					local okDirection, direction = pcall(function() return (part.position - origin).Unit end)
					if not okDistance or type(distance) ~= "number" then direction = nil end
					if direction then
						local hits = rayScan(origin, direction, ignore, 3)
						local first = hits[1]
						if first then
							row.rayHit = fullName(first.part)
							row.rayDist = first.distance
							row.clear = (first.part == part.instance)
						else
							row.rayHit = "nothing"
						end
					end
				end
				rows[#rows + 1] = row
			end
		end
		state.aim = rows
	end

	-- ---------------------------------------------------------------- sources

	local HUNT_WORDS = {
		fire = { "fireserver(", "invokeserver(" },
		team = { "team", "friendly", "enemy", "ally", "squad" },
			hit = { "damage", "headshot", "hitbox", "applydamage", "takedamage" },
		aim = { "crosshair", "spread", "recoil", "aimpart", "aimtarget" },
	}

	local function scriptCandidates()
		local out, seen = {}, {}
		local function add(instance)
			if instance == nil or seen[instance] then return end
			seen[instance] = true
			local class = field(instance, "ClassName")
			if class == "LocalScript" or class == "ModuleScript" then out[#out + 1] = instance end
		end
		if type(getrunningscripts) == "function" then
			local ok, list = pcall(getrunningscripts)
			if ok and type(list) == "table" then
				for index = 1, math.min(#list, 80) do add(list[index]) end
			end
		end
		local roots = {
			LocalPlayer and LocalPlayer:FindFirstChild("PlayerScripts"),
			ReplicatedStorage, service("ReplicatedFirst"),
		}
		for _, root in ipairs(roots) do
			if root then
				local stack, guard = { root }, 0
				while #stack > 0 and guard < 1500 and #out < 120 do
					local node = table.remove(stack)
					guard = guard + 1
					add(node)
					for _, child in ipairs(kids(node)) do stack[#stack + 1] = child end
				end
			end
		end
		return out
		end

	local function apiCollectSources()
		if state.sourceAt then return end
		state.sourceAt = nowElapsed()
		local stats = { scripts = 0, tried = 0, bytes = 0, skipped = 0, lines = 0, ms = 0, note = nil }
		if type(decompile) ~= "function" then
			stats.note = "this executor has no decompile()"
			state.source, state.sourceStats = {}, stats
			return
		end
		local started = os.clock()
		local rows = {}
		local candidates = scriptCandidates()
		stats.scripts = #candidates
		for index, script in ipairs(candidates) do
			if os.clock() - started > 6 then
				stats.note = "stopped at the 6 s budget"
				break
			end
			stats.tried = stats.tried + 1
			local ok, source = pcall(decompile, script)
			if ok and type(source) == "string" and #source > 40 then
				if #source > 200000 then
					stats.skipped = stats.skipped + 1
				else
					stats.bytes = stats.bytes + #source
					local path = fullName(script)
					local kept = 0
					for line in string.gmatch(source, "[^\n]+") do
						stats.lines = stats.lines + 1
						if kept < 10 and #line < 400 then
							local lower = string.lower(line)
							local kind = nil
							for _, word in ipairs(HUNT_WORDS.fire) do
								if string.find(lower, word, 1, true) then kind = "fire" break end
							end
							if not kind and string.find(lower, "team", 1, true) then kind = "team" end
							if not kind and string.find(lower, "friendly", 1, true) then kind = "team" end
							if not kind and string.find(lower, "enemy", 1, true) then kind = "team" end
							if not kind then
								for _, word in ipairs(HUNT_WORDS.hit) do
									if string.find(lower, word, 1, true) then kind = "hit" break end
								end
							end
							if not kind then
								for _, word in ipairs(HUNT_WORDS.aim) do
									if string.find(lower, word, 1, true) then kind = "aim" break end
								end
							end
							if kind then
								kept = kept + 1
								local text = line
								text = text:gsub("^%s+", ""):gsub("%s+$", "")
								rows[#rows + 1] = { path = path, kind = kind, text = text:sub(1, 220) }
								if #rows >= 400 then break end
							end
						end
						if #rows >= 400 then break end
					end
				end
			end
			if index % 6 == 0 then task.wait() end
			if #rows >= 400 then stats.note = "match cap reached" break end
		end
		stats.ms = (os.clock() - started) * 1000
		state.source, state.sourceStats = rows, stats
		live(string.format("SOURCE HUNT: %d scripts, %d matches, %.0f ms", stats.tried, #rows, stats.ms))
	end

	-- ---------------------------------------------------------------- collect

	-- Rounds in this game end fast (two real runs collected 0 bodies because
	-- the soldiers were gone by the old 60% mark). Collect while the bodies are
	-- there, and re-collect later if that first pass found none.
	local function soldierCount()
		local count = 0
		local ok, children = pcall(function() return workspace:GetChildren() end)
		if not ok or type(children) ~= "table" then return 0 end
		for _, model in ipairs(children) do
			local okName, name = pcall(function() return model.Name end)
			local lower = string.lower(tostring(name or ""))
			if string.find(lower, "soldier", 1, true)
				and not string.find(lower, "ragdoll", 1, true)
				and not string.find(lower, "corpse", 1, true)
				and not string.find(lower, "dead", 1, true) then
				count = count + 1
			end
		end
		return count
	end

	local function apiCollect()
		if state.collected and not state.retry then return end
		state.collected = true
		state.retry = false
		-- Marker counts are per pass: without this they inflate on a retry.
		state.markerNames = {}
		state.collectedAt = nowElapsed()
		local started = os.clock()
		pcall(apiCollectTools)
		pcall(apiCollectTeams)
		pcall(apiCollectRemotes)
		pcall(apiCollectAim)
		state.ms = (os.clock() - started) * 1000
		local markers = 0
		for _ in pairs(state.markerNames) do markers = markers + 1 end
		live(string.format("DEEPER at %.1fs: tools=%d bodies=%d markers=%d rules=%d remotes=%d (%.0f ms)",
			state.collectedAt, #state.tools, #state.rows, markers, #state.rules, #state.remoteRows, state.ms))
		-- Nothing captured means the pass ran between rounds: keep the door open
		-- so the next second with bodies present collects for real. Capped, so an
		-- empty run cannot re-run the whole block every second.
		if #state.rows == 0 then
			state.retry = true
			state.retries = (state.retries or 0) + 1
		end
	end

	local function apiWantCollect(second)
		if _G.FRONTLINES_DUMP_DEEPER == false then return false end
		if state.collected and not state.retry then return false end
		if state.retry then
			-- Two extra passes at most, 8s apart: a full collect per second for the
			-- rest of an empty run is a freeze, not a retry.
			if (state.retries or 0) > 2 then return false end
			if second - math.floor(state.collectedAt or 0) < 8 then return false end
		end
		-- A living match outranks the clock: bodies on screen now are worth more
		-- than bodies that may be gone at 60% of the window.
		if soldierCount() >= 2 then return true end
		return second >= math.max(6, math.floor(DURATION * 0.6))
	end

	local function apiFinish()
		if _G.FRONTLINES_DUMP_DEEPER == false then return end
		pcall(apiCollect)
		pcall(apiCollectSources)
	end

	-- ----------------------------------------------------------------- report

	local function clickLines()
		local lines = {}
		local when = state.clickAt and string.format("%.1fs", state.clickAt) or "never"
		lines[#lines + 1] = string.format("ran=%s  tool=%s  verdict=%s  note=%s",
			state.clickRan and "yes" or "no", tostring(state.clickTool or "?"),
			state.clickWorked or "nothing fired", tostring(state.clickNote or "-"))
		if #state.clickRows == 0 then
			lines[#lines + 1] = "no method was tried: the character was dead or the panel never reached the test window (3-15s)"
			lines[#lines + 1] = "this game has no Tool class: the test now fires a bare click and reads the gun sound as proof"
			return lines
		end
		lines[#lines + 1] = string.format("test started at %s  (methods are tried in order until one fires)", when)
		lines[#lines + 1] = "columns: method -> activated  calls  fire-calls  ammo  error"
		for _, row in ipairs(state.clickRows) do
			lines[#lines + 1] = string.format("  %-38s %s act=%d call=%d fire=%d %s%s",
				row.label, (row.worked and "FIRED " or "no    "), row.act, row.call, row.fire,
				row.ammo and ("ammo " .. row.ammo) or "",
				row.err and ("  ERROR " .. row.err) or "")
			if row.hint then
				lines[#lines + 1] = "      (outgoing calls moved but the tool never activated - not a shot on its own)"
			end
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = "Tool.Activated is the game's own 'the weapon was used' signal; ammo is a value inside"
		lines[#lines + 1] = "the tool whose name reads like ammo and whose number moved. Either one proves a shot."
		lines[#lines + 1] = "_G.FRONTLINES_DUMP_CLICK_TEST = false turns this test off (it fires the gun on purpose)."
		return lines
	end

	local function toolLines()
		local lines = {}
		if #state.tools == 0 then
			lines[#lines + 1] = "no Tool found in the character, the Backpack or StarterPack at collect time"
			lines[#lines + 1] = "no Tool exists in every game: this one keeps the gun in its HUD, so the anatomy is empty by design"
			return lines
		end
		local equipped = equippedTool()
		lines[#lines + 1] = string.format("tools=%d  equipped now=%s  collected at %s",
			#state.tools, equipped and tostring(field(equipped, "Name")) or "nothing",
			state.toolsAt and string.format("%.1fs", state.toolsAt) or "?")
		lines[#lines + 1] = ""
		for _, tool in ipairs(state.tools) do
			lines[#lines + 1] = string.format("--- %s  (%s)", tool.name, tool.path)
			lines[#lines + 1] = string.format("    Enabled=%s RequiresHandle=%s CanBeDropped=%s",
				tostring(tool.enabled), tostring(tool.handle), tostring(tool.canBeDropped))
			if tool.attrs then lines[#lines + 1] = "    attributes: " .. tool.attrs end
			if #tool.tags > 0 then lines[#lines + 1] = "    tags: " .. table.concat(tool.tags, ",") end
			if #tool.values > 0 then lines[#lines + 1] = "    values: " .. table.concat(tool.values, "  ") end
			if #tool.children > 0 then lines[#lines + 1] = "    children: " .. table.concat(tool.children, "  ") end
			local function signalText(label, info)
				if not info then return end
				if info.count == nil then
					lines[#lines + 1] = string.format("    %s: connections unknown (no getconnections)", label)
					return
				end
				lines[#lines + 1] = string.format("    %s: %d connection(s)", label, info.count)
				for _, handler in ipairs(info.handlers) do
					lines[#lines + 1] = string.format("      %s  at %s", handler.name, handler.source)
					if #handler.ups > 0 then
						lines[#lines + 1] = "        upvalues: " .. table.concat(handler.ups, "; ")
					end
				end
			end
			signalText("Activated", tool.act)
			signalText("Equipped", tool.equip)
			signalText("Deactivated", tool.deact)
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = "A tool with 0 Activated connections does not act on a click at all: firing it has to"
		lines[#lines + 1] = "go through whatever remote its handler closes over (printed above as an upvalue)."
		return lines
	end

	local function remoteLines()
		local lines = {}
		if #state.remoteRows == 0 then
			lines[#lines + 1] = "no remote with a live client listener was found"
			lines[#lines + 1] = "(getconnections is unavailable, or the remotes have no OnClientEvent handler this run)"
			return lines
		end
		lines[#lines + 1] = string.format("%d remotes with client listeners, collected at %s",
			#state.remoteRows, state.remotesAt and string.format("%.1fs", state.remotesAt) or "?")
		local shotSounding = 0
		for _, row in ipairs(state.remoteRows) do
			if hasWord(row.name, SHOT_WORDS) then shotSounding = shotSounding + 1 end
		end
		lines[#lines + 1] = string.format("names that look like a shot: %d", shotSounding)
		lines[#lines + 1] = ""
		for _, row in ipairs(state.remoteRows) do
			local marker = hasWord(row.name, SHOT_WORDS) and "*" or " "
			lines[#lines + 1] = string.format("%s %s  (%s, listeners=%s)", marker, row.path, row.class, tostring(row.listeners))
			for _, handler in ipairs(row.handlers) do
				lines[#lines + 1] = string.format("    %s at %s", handler.name, handler.source)
				if #handler.ups > 0 then
					lines[#lines + 1] = "      upvalues: " .. table.concat(handler.ups, "; ")
				end
			end
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = "A '*' remote is worth trying by hand. A handler whose upvalues name the tool or the"
		lines[#lines + 1] = "gun is stronger evidence than the remote's own name."
		return lines
	end

	local function teamLines()
		local lines = {}
		local localRow = state.mine
		if not localRow then
			lines[#lines + 1] = "not collected yet (never reached 60% of the run alive)"
			return lines
		end
		lines[#lines + 1] = string.format("LOCAL %s  Player.Team=%s  body=%s  parts=%d",
			localRow.name, localRow.team, localRow.uni, localRow.parts)
		if localRow.playerAttrs then lines[#lines + 1] = "  player attributes: " .. localRow.playerAttrs end
		if #localRow.playerTags > 0 then lines[#lines + 1] = "  player tags: " .. table.concat(localRow.playerTags, ",") end
		if localRow.charAttrs then lines[#lines + 1] = "  character attributes: " .. localRow.charAttrs end
		if #localRow.charTags > 0 then lines[#lines + 1] = "  character tags: " .. table.concat(localRow.charTags, ",") end
		if #localRow.markers > 0 then
			lines[#lines + 1] = "  own markers: " .. table.concat(localRow.markers, " | ")
		else
			lines[#lines + 1] = "  own markers: none (your body carries no marker this run)"
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = string.format("bodies=%d  labelled by the game's own markers=%s",
			#state.rows, tostring(state.labelled or 0))
		if #state.rows == 0 then
			lines[#lines + 1] = "no Workspace.soldier_model at collect time"
		else
			lines[#lines + 1] = "columns: body dist parts health side  markers"
			for _, row in ipairs(state.rows) do
				lines[#lines + 1] = string.format("  %-22s %5s %3d %5s %-8s %s",
					row.name .. (row.owner and (" [" .. row.owner .. "]") or ""),
					row.dist and string.format("%.0f", row.dist) or "?",
					row.parts, tostring(row.health or "?"), tostring(row.side or "unknown"),
					#row.markers > 0 and table.concat(row.markers, " | ") or "-")
				if row.attrs then lines[#lines + 1] = "       attrs: " .. row.attrs end
				if #row.tags > 0 then lines[#lines + 1] = "       tags: " .. table.concat(row.tags, ",") end
			end
		end
		lines[#lines + 1] = ""
		local markerNames = {}
		for name, count in pairs(state.markerNames) do
			markerNames[#markerNames + 1] = { name = name, count = count }
		end
		table.sort(markerNames, function(a, b) return a.count > b.count end)
		if #markerNames > 0 then
			local parts = {}
			for index = 1, math.min(#markerNames, 16) do
				parts[#parts + 1] = markerNames[index].name .. "x" .. markerNames[index].count
			end
			lines[#lines + 1] = "marker names seen: " .. table.concat(parts, ", ")
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = "RULE SCORE  (each feature, scored only on bodies the game itself labelled)"
		lines[#lines + 1] = "columns: purity  hit/total  side  feature"
		local perfect = 0
		for index, rule in ipairs(state.rules) do
			if index > 20 then break end
			if rule.purity >= 0.999 and rule.total >= 2 then perfect = perfect + 1 end
			lines[#lines + 1] = string.format("  %5.2f  %d/%-3d %-8s %s",
				rule.purity, rule.hit, rule.total, rule.side, rule.feature)
		end
		if #state.rules == 0 then
			lines[#lines + 1] = "  no feature could be scored: no body carried a friendly/enemy marker this run"
		end
		lines[#lines + 1] = ""
		if perfect > 0 then
			lines[#lines + 1] = string.format("%d feature(s) split the labelled bodies perfectly. The top one is the rule the hub"
				.. " should use instead of guessing from the marker alone.", perfect)
		else
			lines[#lines + 1] = "No feature split the bodies perfectly. Keep the marker rule: friendly_marker = teammate,"
			lines[#lines + 1] = "an unmarked non-local body = enemy (that is what the hub does today)."
		end
		return lines
	end

	local function aimLines()
		local lines = {}
		if not state.aim then
			lines[#lines + 1] = "not collected yet"
			return lines
		end
		if #state.aim == 0 then
			lines[#lines + 1] = "no soldier body with a part at collect time"
			return lines
		end
		lines[#lines + 1] = "columns: body  aim part  why  size  dist  first ray hit  clear"
		local clear, blocked = 0, 0
		for _, row in ipairs(state.aim) do
			local size = "?"
			if row.size then
				size = string.format("%.1fx%.1fx%.1f", row.size.X or 0, row.size.Y or 0, row.size.Z or 0)
			end
			lines[#lines + 1] = string.format("  %-20s %-14s %-14s %-18s %5s  %s  %s",
				row.name, row.part, row.why, size,
				row.dist and string.format("%.0f", row.dist) or "?",
				tostring(row.rayHit or "not cast"),
				row.clear == true and "yes" or (row.clear == false and "no" or "?"))
			if row.clear == true then clear = clear + 1 elseif row.clear == false then blocked = blocked + 1 end
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = string.format("line of sight: clear=%d  blocked=%d  (ray from the camera to the chosen part)", clear, blocked)
		lines[#lines + 1] = "A blocked ray means an aim that only turns the camera cannot hit: the wall is in the way,"
		lines[#lines + 1] = "so the shot has to be re-aimed at the server (silent aim) or the target has to be visible."
		return lines
	end

	local function sourceLines()
		local lines = {}
		local stats = state.sourceStats
		if not stats then
			lines[#lines + 1] = "not run yet"
			return lines
		end
		lines[#lines + 1] = string.format("scripts=%d tried=%d bytes=%d lines=%d matches=%d skippedBig=%d %.0f ms %s",
			stats.scripts, stats.tried, stats.bytes, stats.lines, #(state.source or {}), stats.skipped, stats.ms,
			tostring(stats.note or ""))
		local order = { { "fire", "FIRESERVER / INVOKESERVER CALL SITES (the payload the game really sends)" },
			{ "team", "TEAM CODE" }, { "hit", "DAMAGE / HIT CODE" }, { "aim", "AIM / SPREAD CODE" } }
		for _, group in ipairs(order) do
			lines[#lines + 1] = ""
			lines[#lines + 1] = group[2]
			local shown = 0
			for _, row in ipairs(state.source or {}) do
				if row.kind == group[1] and shown < 60 then
					shown = shown + 1
					lines[#lines + 1] = "  " .. row.path:sub(-70) .. "  " .. row.text
				end
			end
			if shown == 0 then lines[#lines + 1] = "  (none)" end
		end
		return lines
	end

	-- ----------------------------------------------------------------- verdict

	local function remoteCandidates()
		local seen, ranked = {}, {}
		local function bump(name, reason, weight)
			if not name or name == "" then return end
			local row = seen[name]
			if not row then
				row = { name = name, score = 0, reasons = {} }
				seen[name] = row
				ranked[#ranked + 1] = row
			end
			row.score = row.score + weight
			if #row.reasons < 4 then row.reasons[#row.reasons + 1] = reason end
		end
		for _, row in ipairs(state.remoteRows) do
			for _, handler in ipairs(row.handlers) do
				for _, up in ipairs(handler.ups) do
					local lower = string.lower(up)
					for _, tool in ipairs(state.tools) do
						if #tool.name >= 3 and string.find(lower, string.lower(tool.name), 1, true) then
							bump(tostring(row.name), "handler closes over tool " .. tool.name, 3)
						end
					end
				end
			end
			if hasWord(row.name, SHOT_WORDS) then
				bump(tostring(row.name), "the name reads like a shot", 2)
			end
		end
		for _, item in ipairs(state.source or {}) do
			if item.kind == "fire" then
				local before = string.match(item.text, "([%w_]+)%s*:FireServer")
				if before then bump(before, "called in " .. item.path:sub(-46), 4) end
			end
		end
		table.sort(ranked, function(a, b) return a.score > b.score end)
		return ranked
	end

	local function verdictLines()
		local lines = {}
		local stamp = state.collectedAt and string.format("%.1fs", state.collectedAt) or "never"
		lines[#lines + 1] = string.format("collected=%s  bodies=%d  markers=%d  tools=%d  source matches=%d",
			stamp, #state.rows, countOf(state.markerNames), #state.tools, #(state.source or {}))
		lines[#lines + 1] = ""
		lines[#lines + 1] = "1. THE SHOT"
		if state.clickWorked then
			lines[#lines + 1] = "   WORKS: " .. tostring(state.clickWorked) .. " fired the tool."
			lines[#lines + 1] = "   Tell the hub to use that one method and leave the others out."
		elseif state.clickRan then
			lines[#lines + 1] = "   NOTHING FIRED THE GUN: no Tool.Activated, no ammo change, from any method."
			lines[#lines + 1] = "   The click is not what fires this weapon. Use the remote below instead."
		else
			lines[#lines + 1] = "   NOT TESTED: " .. tostring(state.clickNote or "the run never held a tool")
		end
		local candidates = remoteCandidates()
		if #candidates > 0 then
			lines[#lines + 1] = "   shoot remote, best first:"
			for index = 1, math.min(#candidates, 5) do
				lines[#lines + 1] = string.format("   %d. %s  score=%d  (%s)",
					index, candidates[index].name, candidates[index].score,
					table.concat(candidates[index].reasons, "; "))
			end
		else
			lines[#lines + 1] = "   no shoot remote candidate: no handler closed over a tool and no source call site was found."
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = "2. THE TEAM"
		local best = nil
		for _, rule in ipairs(state.rules) do
			if rule.purity >= 0.999 and rule.total >= 2 then best = rule break end
		end
		if best then
			lines[#lines + 1] = string.format("   RULE: %s means %s (%d of %d labelled bodies, no error).",
				best.feature, best.side, best.hit, best.total)
		elseif state.labelled and state.labelled > 0 then
			lines[#lines + 1] = string.format("   no clean rule on %d labelled bodies. Keep the marker rule.", state.labelled)
		else
			lines[#lines + 1] = "   no body carried a friendly or enemy marker: the label rule cannot be checked this run."
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = "3. THE AIM"
		if state.aim and #state.aim > 0 then
			local first = state.aim[1]
			local anyClear = 0
			for _, row in ipairs(state.aim) do if row.clear == true then anyClear = anyClear + 1 end end
			lines[#lines + 1] = string.format("   aim at %s (%s). %d of %d bodies have a clear ray from the camera.",
				first.part, first.why, anyClear, #state.aim)
		else
			lines[#lines + 1] = "   no body part was measured (no soldier body at collect time)."
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = "4. WHAT TO DO"
		if state.clickWorked then
			lines[#lines + 1] = "   The gun fires from the client. Aim only has to turn the camera to the target part"
			lines[#lines + 1] = "   and click with the method that worked here."
		else
			lines[#lines + 1] = "   The gun did not fire from a click. Fire the shoot remote by hand with the payload from"
			lines[#lines + 1] = "   SOURCE HUNT, or run the direct call against that one remote instead of all of them."
		end
		return lines
	end

	local function apiDigest()
		if not state.collected and #state.clickRows == 0 then return nil end
		local ok, text = pcall(function() return table.concat(verdictLines(), "\n") end)
		if ok then return text end
		return nil
	end

	local api = {
		clickTest = apiClickTest,
		collect = apiCollect,
		wantCollect = apiWantCollect,
		finish = apiFinish,
		clickLines = clickLines,
		toolLines = toolLines,
		remoteLines = remoteLines,
		teamLines = teamLines,
		aimLines = aimLines,
		sourceLines = sourceLines,
		verdictLines = verdictLines,
		digest = apiDigest,
	}
	return api
end)()

local function buildReport()
	local sections = {}
	local function section(title, lines)
		sections[#sections + 1] = "=========================================================================="
		sections[#sections + 1] = title
		sections[#sections + 1] = "=========================================================================="
		-- tostring, not line: one boolean or number in any producer used to kill
		-- table.concat at the very end, after every section had been built.
		for _, line in ipairs(lines) do sections[#sections + 1] = tostring(line) end
		sections[#sections + 1] = ""
	end

	-- One broken producer must cost one section, never the report. The 00:29
	-- run passed a boolean to %s and no report file was written at all.
	local function safeSection(title, producer)
		local ok, lines = pcall(function()
			if type(producer) == "function" then return producer() end
			return producer
		end)
		if not ok then
			section(title, { "(SECTION FAILED - the report continued without it: " .. tostring(lines) .. ")" })
			return
		end
		if type(lines) ~= "table" then
			section(title, { "(no data: producer returned " .. type(lines) .. ")" })
			return
		end
		section(title, lines)
	end

	-- A broken tree must cost that one section, not the report. One pcall per
	-- tree, not per node: the walk is already the expensive part.
	local function walkSafe(root, depth, lines, limit)
		if not root then
			lines[#lines + 1] = "(service not found)"
			return lines
		end
		local ok, err = pcall(walk, root, 0, depth, lines, limit)
		if not ok then
			lines[#lines + 1] = "TREE WALK FAILED: " .. tostring(err)
		end
		return lines
	end

	local function ioLines()
		local lines = {}
		local okWall, wall = pcall(os.date, "%Y-%m-%d %H:%M:%S")
		lines[#lines + 1] = string.format("clock=os.clock (1 ms)  elapsed=%.3fs  wall=%s",
			nowElapsed(), okWall and wall or "?")
		lines[#lines + 1] = string.format("live lines=%d  writes=%d  bytes=%d  avg write=%.3f ms  queued=%d  dropped=%d  dupes=%d  trimmed=%d",
			#liveLines, IO.writes, IO.bytes, IO.writes > 0 and IO.ms / IO.writes or 0, #IO.queue,
			IO.dropped, IO.dupes or 0, IO.trimmed or 0)
		lines[#lines + 1] = string.format("flush every %.3fs  batch cap=%d  appendfile=%s  writefile=%s",
			IO.flushEvery, IO.cap, tostring(type(appendfile) == "function"), tostring(canWrite))
		lines[#lines + 1] = string.format("server clock start=%s  end=%s  client elapsed=%.3fs",
			tostring(TRACE.serverStart), tostring(TRACE.serverEnd), nowElapsed())
		local complete = PACKET_IO.seen > 0 and not PACKET_IO.failed and PACKET_IO.dropped == 0
			and PACKET_IO.lost == 0 and PACKET_IO.rows == PACKET_IO.queued
		lines[#lines + 1] = string.format("packets seen=%d  written=%d  queued=%d  dropped=%d  lost=%d  skippedOther=%d  failed=%s",
			PACKET_IO.seen, PACKET_IO.rows, PACKET_IO.queued, PACKET_IO.dropped, PACKET_IO.lost, PACKET_IO.skipped, tostring(PACKET_IO.failed))
		lines[#lines + 1] = PACKET_IO.first
			and string.format("capture window %.3fs..%.3fs  file=%s (complete=%s)",
				PACKET_IO.first, PACKET_IO.lastWritten or PACKET_IO.first, diskPath(PACKET_PATH), tostring(complete))
			or "no packets reached the capture (or no packet path was writable)"
		lines[#lines + 1] = string.format("decoded packet rows=%d  max players/packet=%d  local(state0)=%s",
			PKT.seq, PKT.players, tostring(PKT.localPos))
		return lines
	end

	local function packetDecodeLines()
		local lines = {}
		lines[#lines + 1] = string.format("decoded state rows=%d  max players in one packet=%d  local first record=%s",
			PKT.seq, PKT.players, tostring(PKT.localPos))
		lines[#lines + 1] = "columns: t nearestName pos=x,y,z pose=A/B  (name matched from the newest 1 Hz POS sample within 8 studs)"
		local limit = math.max(20, math.min(tonumber(_G.FRONTLINES_DUMP_PKT_REPORT) or 200, PKT.cap))
		local total = PKT.seq
		for seq = math.max(1, total - limit + 1), total do
			local line = PKT.rows[((seq - 1) % PKT.cap) + 1]
			if line then lines[#lines + 1] = line end
		end
		if total == 0 then lines[#lines + 1] = "no state records decoded (capture empty, or the record layout changed)" end
		return lines
	end

	local function traceReport()
		local lines = {}
		local total = math.min(TRACE.seq, TRACE.max)
		lines[#lines + 1] = string.format("samples=%d  hz=%d  ticks=%d  avg fps=%.1f  max speed=%.1f studs/s  max Y=%.1f  teleports=%d",
			TRACE.seq, TRACE.hz, TRACE.ticks or 0, (TRACE.ticks or 0) / math.max(nowElapsed(), 0.001),
			TRACE.maxSpeed, TRACE.maxHeight, TRACE.teleports)
		lines[#lines + 1] = "columns: t srv=serverTime pos=xyz vel=xyz |v| look=xyz move=xyz fov state hp floor"
		local reportLimit = math.max(50, math.min(tonumber(_G.FRONTLINES_DUMP_TRACE_REPORT) or 300, TRACE.max))
		local records = TRACE.lines(reportLimit)
		for _, record in ipairs(records) do lines[#lines + 1] = record end
		if total > #records then
			lines[#lines + 1] = string.format("... %d older samples kept in the ring buffer", total - #records)
		end
		return lines
	end

	local function keyLines()
		local lines = {}
		if #TRACE.keys == 0 then
			lines[#lines + 1] = "no key or mouse transitions seen"
			return lines
		end
		lines[#lines + 1] = string.format("%d transitions (newest 150)", #TRACE.keys)
		for index = math.max(1, #TRACE.keys - 149), #TRACE.keys do lines[#lines + 1] = "  " .. TRACE.keys[index] end
		return lines
	end

	-- The hub needs one thing this executor may not have: a way to run a chunk
	-- inside the game's client Actor, where globals.sol_teams and append_exe_set
	-- live. This section answers that before any of the long trees, and shows the
	-- agent's own attributes, so one run says whether teams and silent aim can
	-- work at all here.
	local function executorAgentLines()
		local lines = {}
		local name, version = "unknown", "?"
		pcall(function()
			local a, b = identifyexecutor()
			if a then name = tostring(a) end
			if b then version = tostring(b) end
		end)
		lines[#lines + 1] = string.format("executor=%s version=%s  build=%s", name, version, BUILD)

		-- Direct reads, never _G[name]. In Solara _G is the game's table and the
		-- executor helpers sit behind the script environment's __index, so the
		-- v3.6 probe called every helper "no" while this same script wrote its
		-- report with appendfile. A bare global read is what the script really sees.
		local probes = {
			run_on_actor = run_on_actor, run_on_thread = run_on_thread,
			getactorthreads = getactorthreads, getrenv = getrenv, getgenv = getgenv,
			getfenv = getfenv, hookfunction = hookfunction, hookmetamethod = hookmetamethod,
			getgc = getgc, getscriptclosure = getscriptclosure, getsenv = getsenv,
			getconnections = getconnections, gethui = gethui, protect_gui = protect_gui,
			setclipboard = setclipboard, readfile = readfile, writefile = writefile,
			appendfile = appendfile, isfile = isfile, makefolder = makefolder,
			listfiles = listfiles, queue_on_teleport = queue_on_teleport,
		}
		local function fn(globalName)
			return type(probes[globalName]) == "function"
		end
		local function mark(value)
			if value then return "yes" end
			return "no"
		end

		local hasActor = fn("run_on_actor")
		local hasThread = fn("run_on_thread")
		local hasThreads = fn("getactorthreads")
		-- Some executors publish their helpers on getgenv() only; that table is the
		-- environment the script reads, so one more check costs nothing.
		if fn("getgenv") then
			local okEnv, genv = pcall(getgenv)
			if okEnv and type(genv) == "table" then
				hasActor = hasActor or type(genv.run_on_actor) == "function"
				hasThread = hasThread or type(genv.run_on_thread) == "function"
				hasThreads = hasThreads or type(genv.getactorthreads) == "function"
			end
		end
		lines[#lines + 1] = string.format("agent launch: run_on_actor=%s run_on_thread=%s getactorthreads=%s",
			mark(hasActor), mark(hasThread), mark(hasThreads))
		lines[#lines + 1] = string.format("environment: getrenv=%s getgenv=%s getfenv=%s hookfunction=%s hookmetamethod=%s getgc=%s getscriptclosure=%s getsenv=%s",
			mark(fn("getrenv")), mark(fn("getgenv")), mark(fn("getfenv")),
			mark(fn("hookfunction")), mark(fn("hookmetamethod")),
			mark(fn("getgc")), mark(fn("getscriptclosure")), mark(fn("getsenv")))
		lines[#lines + 1] = string.format("debug: getupvalue=%s getupvalues=%s setupvalue=%s (the execution-map swap needs one of the first two)",
			mark(type(debug) == "table" and type(debug.getupvalue) == "function"),
			mark(type(debug) == "table" and type(debug.getupvalues) == "function"),
			mark(type(debug) == "table" and type(debug.setupvalue) == "function"))
		lines[#lines + 1] = string.format("files: readfile=%s writefile=%s appendfile=%s isfile=%s makefolder=%s listfiles=%s",
			mark(fn("readfile")), mark(fn("writefile")), mark(fn("appendfile")),
			mark(fn("isfile")), mark(fn("makefolder")), mark(fn("listfiles")))
		lines[#lines + 1] = string.format("ui/tools: gethui=%s protect_gui=%s setclipboard=%s getconnections=%s firesignal=%s queue_on_teleport=%s",
			mark(fn("gethui")), mark(fn("protect_gui")), mark(fn("setclipboard")),
			mark(fn("getconnections")), mark(fn("firesignal")), mark(fn("queue_on_teleport")))

		local scripts = LocalPlayer and LocalPlayer:FindFirstChild("PlayerScripts")
		local names = {}
		if scripts then
			local ok, children = pcall(function() return scripts:GetChildren() end)
			if ok and type(children) == "table" then
				for index, child in ipairs(children) do
					if index > 10 then break end
					names[#names + 1] = tostring(child.Name) .. " (" .. tostring(child.ClassName) .. ")"
				end
			end
		end
		lines[#lines + 1] = "PlayerScripts: " .. (#names > 0 and table.concat(names, ", ") or "no PlayerScripts")
		local actor = scripts and scripts:FindFirstChild("frontlines_client_actor")
		lines[#lines + 1] = "frontlines_client_actor: " .. (actor and "yes" or "no")

		if hasThreads then
			local ok, threads = pcall(getactorthreads)
			lines[#lines + 1] = "actor threads: " .. tostring(ok and type(threads) == "table" and #threads or "?")
		end

		local function attr(attributeName)
			local ok, value = pcall(function() return workspace:GetAttribute(attributeName) end)
			return ok and value or nil
		end
		local function show(value)
			if value == nil then return "not set" end
			return tostring(value)
		end
		local stamp = attr("FL_AGENT_AT")
		local age = type(stamp) == "number" and (os.clock() - stamp) or nil
		lines[#lines + 1] = string.format("agent state=%s aim=%s heartbeat=%s my team=%s hits=%s",
			show(attr("FL_AGENT")), show(attr("FL_AIMSTATE")),
			age and string.format("%.2fs ago", age) or "none",
			show(attr("FL_MYTEAM")), show(attr("FL_SILENT_HITS")))
		lines[#lines + 1] = string.format("agent knobs: silent=%s no spread=%s no recoil=%s",
			show(attr("FL_SILENT")), show(attr("FL_NOSPREAD")), show(attr("FL_NORECOIL")))

		-- This script's _G is a different VM from the game's. The key count is the
		-- proof the dump has used since v3.4 (1 key = isolation, dozens = shared).
		local renvLine = "game _G from this script: not reachable (no getrenv)"
		if fn("getrenv") then
			local ok, detail = pcall(function()
				local renv = getrenv()
				local gameG = type(renv) == "table" and renv._G or nil
				if type(gameG) ~= "table" then return "getrenv()._G is not a table" end
				local count = 0
				for _ in pairs(gameG) do count = count + 1 end
				return string.format("keys=%d globals=%s exe_set_t=%s sol_teams=%s", count,
					type(gameG.globals) == "table" and "yes" or "no",
					type(gameG.exe_set_t) == "table" and "yes" or "no",
					type(gameG.globals) == "table" and (type(gameG.globals.sol_teams) == "table" and "yes" or "no") or "no")
			end)
			renvLine = "game _G from this script: " .. tostring(ok and detail or ("error: " .. tostring(detail)))
		end
		lines[#lines + 1] = renvLine

		if hasActor or (hasThread and hasThreads) then
			lines[#lines + 1] = "OK   the hub can start the agent: a run_on_actor or run_on_thread path is present"
		else
			lines[#lines + 1] = "FAIL no run_on_actor and no run_on_thread: the hub cannot reach the game Actor, so teams stay unknown and silent aim cannot install"
		end
		if age and age > 3 then
			lines[#lines + 1] = string.format("WARN the agent heartbeat is %.1fs old: it started, then stopped (press Start agent in the hub's About tab)", age)
		end
		return lines
	end

	section(string.format("FRONTLINES DEEP DUMP  %s  (%.1fs)", STAMP, nowElapsed()), {
		"report=" .. REPORT_PATH,
		"live log=" .. LIVE_PATH .. (canAppend and " (appends live)" or " (rewritten every 2s)"),
		"build=" .. BUILD,
		"hooks=" .. hookStatus,
		"duration=" .. tostring(DURATION) .. "s, samples=" .. tostring(#samples),
		"",
		"Read QUICK READ first, then OUTGOING CALLS. Paste-friendly order: the",
		"interesting sections are at the top, the trees are at the bottom.",
	})

	safeSection("QUICK READ", function() return {
		string.format("place=%s  job=%s", tostring(game.PlaceId), tostring(game.JobId)),
		string.format("remotes=%d  outgoing=%d  shot-like=%d  incoming=%d", #remoteList, callTotal, shotTotal, incomingTotal),
		string.format("FireServer=%d  InvokeServer=%d  via index=%d  dot-lookups=%d", fireServerCalls, invokeServerCalls, wrappedCalls, dotLookups),
		string.format("clicks=%d  activations=%d  hit-like events=%d", clickTotal, toolActivations, hitEvents),
		DIRECT.quickLine(),
		DEEP.quickLine(),
		"",
		"Namecall traffic can be hidden by an executor that does not run the hook;",
		"HOOK DIAGNOSTICS says whether each hook actually fired.",
	} end)

	-- A declared plan instead of eager calls: every producer runs inside
	-- safeSection, so a broken one cannot take the other thirty with it.
	local plan = {
		{ "RUN HEALTH (read this first)", REPORT.runHealthLines },
		{ "EXECUTOR / AGENT (can the hub start the agent?)", executorAgentLines },
		{ "FINAL VERDICT (read this, then set the hub)", REPORT.DEEPER.verdictLines },
		{ "CLICK TEST (which method fires the gun)", REPORT.DEEPER.clickLines },
		{ "GUN / TOOL ANATOMY (values and the game's own handlers)", REPORT.DEEPER.toolLines },
		{ "REMOTE HANDLERS (who listens, and what they close over)", REPORT.DEEPER.remoteLines },
		{ "TEAM SIGNALS (markers, tags, attributes, scored)", REPORT.DEEPER.teamLines },
		{ "AIM GEOMETRY (the part to aim at, and what the ray hits)", REPORT.DEEPER.aimLines },
		{ "SOURCE HUNT (the client's own shoot/team code)", REPORT.DEEPER.sourceLines },
		{ "SHOTS SEEN", shotsSeenLines },
		{ "SHOT AUDIT (every click and what the client saw)", REPORT.shotAuditLines },
		{ "AIM TIMELINE (did the crosshair converge)", REPORT.aimTimelineLines },
		{ "TEAM SPLIT (appearance signatures)", REPORT.teamSplitLines },
		{ "FRAME BUDGET (what this script costs per frame)", REPORT.costLines },
		{ "DIRECT CALLS (every remote, called by the dumper itself)", DIRECT.lines },
	}
	for _, item in ipairs(plan) do safeSection(item[1], item[2]) end
	local okDeep, deepParts = pcall(DEEP.sections)
	if okDeep and type(deepParts) == "table" then
		for _, part in ipairs(deepParts) do safeSection(part[1], part[2]) end
	else
		section("DEEP SCAN", { "(deep sections failed: " .. tostring(deepParts) .. ")" })
	end
	local plan2 = {
		{ "DAMAGE / HP EVENTS", damageLines },
		{ "VALUE CHANGES", valueLines },
		{ "WEAPON MODELS IN WORKSPACE", weaponModelLines },
		{ "OUTGOING CALLS (top, so a paste cannot truncate them)", callLines },
		{ "SHOT SHAPES", shapeLines },
		{ "INCOMING EVENTS", incomingLines },
		{ "NETWORK STREAMS (packet shapes)", networkLines },
		{ "HOOK DIAGNOSTICS", hookLines },
		{ "ESP / AIMBOT", visualLines },
		{ "TIMING / IO", ioLines },
		{ "MOVEMENT TRACE (frame-level local state)", traceReport },
		{ "PACKET DECODE (enemy positions, server stream)", packetDecodeLines },
		{ "PACKET SLOTS (live server-position tracks)", REPORT.packetSlotLines },
		{ "INPUT TRACE", keyLines },
		{ "MOVEMENT / STATE EVENTS", movementLines },
		{ "REMOTE SHAPE NOTES", remoteShapeNotes },
		{ "CONTEXT", contextLines },
		{ "LOCAL PLAYER", function() return playerSnapshot(LocalPlayer) end },
		{ "LOCAL WEAPON", weaponLines },
	}
	for _, item in ipairs(plan2) do safeSection(item[1], item[2]) end

	local players = {}
	for _, plr in ipairs(Players:GetPlayers()) do players[#players + 1] = plr end
	table.sort(players, function(a, b) return a.Name < b.Name end)
	safeSection("PLAYERS (" .. #players .. ")", function()
		local playerLines = {}
		for _, plr in ipairs(players) do
			playerLines[#playerLines + 1] = "--- " .. plr.Name .. (plr == LocalPlayer and " (local)" or "") .. " ---"
			for _, line in ipairs(playerSnapshot(plr)) do playerLines[#playerLines + 1] = line end
			playerLines[#playerLines + 1] = ""
		end
		return playerLines
	end)
	safeSection("REMOTES", remoteInventoryLines)
	safeSection("GC SCAN", gcLines)
	safeSection("MODULESCRIPTS", moduleLines)
	safeSection("TEAMS", teamLines)
	safeSection("LIGHTING", lightingLines)

	safeSection("REPLICATEDSTORAGE TREE", function()
		return walkSafe(ReplicatedStorage, 6, {}, 6000)
	end)
	safeSection("REPLICATEDFIRST TREE", function()
		return walkSafe(service("ReplicatedFirst"), 5, {}, 1500)
	end)
	safeSection("STARTERPACK / STARTERGUI (server-side weapons)", function()
		local out = {}
		walkSafe(service("StarterPack"), 3, out, 400)
		walkSafe(service("StarterGui"), 3, out, 400)
		return out
	end)
	safeSection("WORKSPACE TREE (depth 3, parts with pos/size)", function()
		return walkSafe(workspace, 3, {}, 4000)
	end)

	local function soldierBodyLines()
		local lines = {}
		local bodies = visuals.soldierBodies()
		lines[#lines + 1] = string.format("soldier_model bodies now=%d  bodies last frame=%d enemies=%d drawn=%d  uniform-colour team signal=%s  esp hidden=%s",
			#bodies, visuals.bodyTotal or 0, visuals.enemyCount or 0, visuals.bodyDrawn or 0,
			tostring(visuals.colourSignal), tostring(visuals.hidden))
		if #bodies == 0 then
			lines[#lines + 1] = "no Workspace.soldier_model at report time (left the match, or the bodies are streamed in later)"
			if visuals.bodySnapshot then
				lines[#lines + 1] = "last seen in match (5 s snapshot):"
				for _, row in ipairs(visuals.bodySnapshot) do lines[#lines + 1] = "  " .. row end
			end
			return lines
		end
		local camera = workspace.CurrentCamera
		local cameraPosition = camera and camera.CFrame.Position or nil
		for index, body in ipairs(bodies) do
			if index > 16 then
				lines[#lines + 1] = "... " .. tostring(#bodies - 16) .. " more"
				break
			end
			local headName = "?"
			pcall(function() headName = body.head.Name end)
			local colour = body.colour
				lines[#lines + 1] = string.format("%s parts=%d pivot=%.1f,%.1f,%.1f dist=%.0f head=%s uniform=%s sig=%s gui=%s attrs=%s",
				body.name, body.parts, body.pivot.X, body.pivot.Y, body.pivot.Z,
				cameraPosition and (body.pivot - cameraPosition).Magnitude or -1, headName,
				colour and string.format("%.2f/%.2f/%.2f", colour.R, colour.G, colour.B) or "?",
				tostring(body.sig), tostring(body.gui), tostring(body.attrs))
		end
		return lines
	end
	safeSection("SOLDIER BODIES (the real targets)", soldierBodyLines)
	safeSection("BILLBOARD GUIS (where the game's team markers live)", function()
		return visuals.guiProbeLines
			or { "not probed yet (the scan runs at start; it walks PlayerGui/CoreGui/workspace/ReplicatedStorage to depth 6)" }
	end)
	safeSection("GAME _G STATE (team + camera source)", function()
		return visuals.gameGlobals
			or { "not probed yet (the probe runs at start; empty means the game _G is not reachable)" }
	end)
	safeSection("LIVE SAMPLES", function() return samples end)
	safeSection("SUMMARY", function() return {
		"elapsed=" .. string.format("%.3fs", nowElapsed()),
		"outgoing calls=" .. tostring(callTotal),
		"shot-like calls=" .. tostring(shotTotal),
		DIRECT.quickLine(),
		DEEP.quickLine(),
		"incoming events=" .. tostring(incomingTotal),
		"remotes=" .. tostring(#remoteList),
		"modules=" .. tostring(#moduleList),
		"clicks=" .. tostring(clickTotal) .. " fire-clicks=" .. tostring(fireClicks),
		"tool activations=" .. tostring(toolActivations),
		"damage events=" .. tostring(#EV.damage) .. "  value changes=" .. tostring(#EV.values),
		"esp=" .. tostring(CONFIG.esp) .. "  aimbot=" .. tostring(CONFIG.aimbot) .. "  movement events=" .. tostring(#EV.movement),
		"buffer-typed remotes note: see REMOTE SHAPE NOTES",
		"hooks=" .. hookStatus,
		"files=" .. fileStatus,
		"notice=" .. noticeInfo,
		"live log lines=" .. tostring(#liveLines) .. "  writes=" .. tostring(IO.writes) .. "  dropped=" .. tostring(IO.dropped),
		"packets seen=" .. tostring(PACKET_IO.seen) .. "  written=" .. tostring(PACKET_IO.rows)
			.. "  dropped=" .. tostring(PACKET_IO.dropped) .. "  lost=" .. tostring(PACKET_IO.lost)
			.. "  streamFailed=" .. tostring(PACKET_IO.failed),
		"decoded state rows=" .. tostring(PKT.seq) .. "  max players/packet=" .. tostring(PKT.players),
		"trace samples=" .. tostring(TRACE.seq) .. "  max speed=" .. string.format("%.1f", TRACE.maxSpeed),
	} end)
	return table.concat(sections, "\n")
end

--===========================================================================
-- ON-SCREEN NOTICE  (shows that logging is on for the whole run)
--===========================================================================
local NOTICE = { instance = nil, blink = 0, parent = nil, rebuilds = 0, billboard = false }

-- Parent order matters: CoreGui writes are accepted by many executors but not
-- always rendered, which looks exactly like "the panel never showed up".
-- gethui() is the executor's protected UI, PlayerGui always renders, CoreGui is
-- the last resort.
local function guiParents()
	local list = {}
	if type(gethui) == "function" then
		local ok, value = pcall(gethui)
		if ok and value then list[#list + 1] = { name = "gethui", value = value } end
	end
	local playerGui = LocalPlayer:FindFirstChild("PlayerGui")
	if not playerGui then
		local ok, value = pcall(function() return LocalPlayer:WaitForChild("PlayerGui", 5) end)
		if ok then playerGui = value end
	end
	if playerGui then list[#list + 1] = { name = "PlayerGui", value = playerGui } end
	local okCore, coreGui = pcall(function() return game:GetService("CoreGui") end)
	if okCore and coreGui then list[#list + 1] = { name = "CoreGui", value = coreGui } end
	return list
end

local function protectGui(gui)
	if type(protectgui) == "function" then pcall(protectgui, gui) end
	if type(syn) == "table" and type(syn.protect_gui) == "function" then pcall(syn.protect_gui, gui) end
end

local function mountNotice(gui)
	for _, candidate in ipairs(guiParents()) do
		if pcall(function() gui.Parent = candidate.value end) then
			NOTICE.parent = candidate
			noticeInfo = "on (" .. candidate.name .. ")"
			return true
		end
	end
	return false
end

local function buildNotice()
	if type(Instance) == "nil" then
		noticeInfo = "off (no Instance)"
		return nil
	end
	local built = nil
	local ok, err = pcall(function()
		local gui = Instance.new("ScreenGui")
		gui.Name = "FrontlinesDumpNotice"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 2147483647
		gui.Enabled = true
		pcall(function() gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling end)

		if not mountNotice(gui) then
			pcall(function() gui:Destroy() end)
			noticeInfo = "off (no gui parent)"
			return
		end
		protectGui(gui)

		local frame = Instance.new("Frame")
		frame.Name = "Panel"
		frame.AnchorPoint = Vector2.new(0.5, 0)
		frame.Position = UDim2.new(0.5, 0, 0, 6)
		frame.Size = UDim2.new(0, 340, 0, 86)
		frame.BackgroundColor3 = Color3.fromRGB(12, 14, 18)
		frame.BackgroundTransparency = 0.08
		frame.BorderSizePixel = 0
		frame.Active = false
		frame.Parent = gui

		local corner = nil
		pcall(function()
			corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 8)
			corner.Parent = frame
		end)

		local stroke = nil
		pcall(function()
			stroke = Instance.new("UIStroke")
			stroke.Color = Color3.fromRGB(70, 220, 150)
			stroke.Thickness = 1
			stroke.Transparency = 0.25
			stroke.Parent = frame
		end)

		local font = nil
		pcall(function() font = Enum.Font.Code end)
		local left = nil
		pcall(function() left = Enum.TextXAlignment.Left end)

		local function label(name, y, height, size, color)
			local text = Instance.new("TextLabel")
			text.Name = name
			text.BackgroundTransparency = 1
			text.Position = UDim2.new(0, 10, 0, y)
			text.Size = UDim2.new(1, -20, 0, height)
			text.TextSize = size
			text.TextColor3 = color
			text.Text = ""
			if font then text.Font = font end
			if left then text.TextXAlignment = left end
			text.Parent = frame
			return text
		end

		built = {
			gui = gui,
			frame = frame,
			stroke = stroke,
			status = label("Status", 8, 22, 15, Color3.fromRGB(90, 230, 150)),
			stats = label("Stats", 32, 16, 12, Color3.fromRGB(222, 228, 236)),
			file = label("File", 50, 14, 11, Color3.fromRGB(140, 150, 165)),
			hooks = label("Hooks", 66, 14, 11, Color3.fromRGB(140, 150, 165)),
		}
		built.status.Text = "FRONTLINES DUMP"
		built.file.Text = tostring(LIVE_PATH or "console only")
	end)
	if not ok then noticeInfo = "off (" .. tostring(err) .. ")" end
	return built
end

-- If no ScreenGui can be created (executor blocks it, or anti-cheat), put the
-- same panel on a BillboardGui over your own head. That renders from workspace,
-- so it does not depend on the GUI container at all.
local function buildBillboard()
	local character = LocalPlayer.Character
	local head = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
	if not head then
		noticeInfo = "off (no ScreenGui, and no character head for a billboard)"
		return nil
	end
	local built = nil
	local ok, err = pcall(function()
		local bb = Instance.new("BillboardGui")
		bb.Name = "FrontlinesDumpNotice"
		bb.Size = UDim2.new(0, 300, 0, 64)
		bb.StudsOffset = Vector3.new(0, 3.5, 0)
		bb.AlwaysOnTop = true
		bb.Adornee = head
		bb.Parent = head

		local frame = Instance.new("Frame")
		frame.Size = UDim2.new(1, 0, 1, 0)
		frame.BackgroundColor3 = Color3.fromRGB(12, 14, 18)
		frame.BackgroundTransparency = 0.15
		frame.BorderSizePixel = 0
		frame.Parent = bb

		local stroke = nil
		pcall(function()
			stroke = Instance.new("UIStroke")
			stroke.Color = Color3.fromRGB(70, 220, 150)
			stroke.Thickness = 1
			stroke.Transparency = 0.25
			stroke.Parent = frame
		end)

		local font = nil
		pcall(function() font = Enum.Font.Code end)
		local leftText = nil
		pcall(function() leftText = Enum.TextXAlignment.Left end)

		local function label(y, height, size, color)
			local text = Instance.new("TextLabel")
			text.BackgroundTransparency = 1
			text.Position = UDim2.new(0, 8, 0, y)
			text.Size = UDim2.new(1, -16, 0, height)
			text.TextSize = size
			text.TextColor3 = color
			text.Text = ""
			if font then text.Font = font end
			if leftText then text.TextXAlignment = leftText end
			text.Parent = frame
			return text
		end

		built = {
			gui = bb,
			frame = frame,
			stroke = stroke,
			billboard = true,
			status = label(2, 18, 13, Color3.fromRGB(90, 230, 150)),
			stats = label(20, 14, 11, Color3.fromRGB(222, 228, 236)),
			file = label(34, 12, 10, Color3.fromRGB(140, 150, 165)),
			hooks = label(46, 12, 10, Color3.fromRGB(140, 150, 165)),
		}
		built.status.Text = "FRONTLINES DUMP - LOGGING"
		built.file.Text = tostring(LIVE_PATH or "console only")
	end)
	if not ok then
		noticeInfo = "off (billboard: " .. tostring(err) .. ")"
		return nil
	end
	return built
end

local function setNotice(status, detail, accent)
	if not NOTICE.instance then return end
	pcall(function()
		if status then NOTICE.instance.status.Text = status end
		if accent then
			NOTICE.instance.status.TextColor3 = accent
			if NOTICE.instance.stroke then NOTICE.instance.stroke.Color = accent end
		end
		if detail then NOTICE.instance.stats.Text = detail end
	end)
end

-- Everything the header knows, straight into the .log before the first shot.
local function logHeader()
	live("build=" .. BUILD)
	live("place=" .. tostring(game.PlaceId) .. " gameId=" .. tostring(game.GameId) .. " jobId=" .. tostring(game.JobId))
	live("player=" .. tostring(LocalPlayer.Name) .. " userId=" .. tostring(LocalPlayer.UserId))
	live("hooks=" .. hookStatus)
	live("remotes=" .. tostring(#remoteList))
	live(DIRECT.statusText())
	live("clock=os.clock ms-resolution flush=" .. string.format("%.3fs", IO.flushEvery) .. " batch=" .. tostring(IO.cap) .. " lines")
	live("trace=" .. tostring(TRACE.hz) .. "Hz cap=" .. tostring(TRACE.max) .. " samples")
	TRACE.serverStart = serverNow()
	live(string.format("serverTime=%s clientClock=%.3f", tostring(TRACE.serverStart), nowElapsed()))
	if PACKET_PATH then live("packets=" .. diskPath(PACKET_PATH)) end
	live("workspace=" .. diskPath(DUMP_DIR))
	live("report=" .. diskPath(REPORT_PATH))
	live("liveLog=" .. diskPath(LIVE_PATH))
	live("aimLog=" .. diskPath((visuals.aimIO and visuals.aimIO.path) or "aimbotstuff.log"))
	flushLive(true)
	if NOTICE.instance then pcall(function() NOTICE.instance.hooks.Text = "hooks " .. hookStatus end) end
end

--===========================================================================
-- ESP + AIMBOT
--===========================================================================
local function attachOverlay(gui)
	for _, candidate in ipairs(guiParents()) do
		if pcall(function() gui.Parent = candidate.value end) then return candidate.name end
	end
	return nil
end

local function buildOverlay()
	local built = nil
	local ok = pcall(function()
		local gui = Instance.new("ScreenGui")
		gui.Name = "FrontlinesDumpVisuals"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 2147483600
		gui.Enabled = CONFIG.esp
		pcall(function() gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling end)

		local fov = Instance.new("Frame")
		fov.Name = "AimFov"
		fov.AnchorPoint = Vector2.new(0.5, 0.5)
		fov.Position = UDim2.fromScale(0.5, 0.5)
		fov.Size = UDim2.fromOffset(CONFIG.aimFov * 2, CONFIG.aimFov * 2)
		fov.BackgroundTransparency = 1
		fov.BorderSizePixel = 0
		fov.Parent = gui
		pcall(function()
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(1, 0)
			corner.Parent = fov
			local ring = Instance.new("UIStroke")
			ring.Thickness = 1
			ring.Color = Color3.fromRGB(255, 90, 90)
			ring.Transparency = 0.35
			ring.Parent = fov
		end)
		visuals.fov = fov

		visuals.parent = attachOverlay(gui)
		if not visuals.parent then
			pcall(function() gui:Destroy() end)
			return
		end
		built = gui
	end)
	return ok and built or nil
end

local function newLabel(parent, height, size, color)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, height)
	label.TextSize = size
	label.TextColor3 = color
	label.Text = ""
	label.Font = Enum.Font.Code
	label.Parent = parent
	return label
end

-- ESP and aim build on the real bodies. Every Player.Character in this game is
-- a 1x1x1 stub rig (one invisible HumanoidRootPart, no Head, no body), and the
-- soldier actually rendered is a separate Workspace model called
-- "soldier_model" (26 TPV parts; 7 were present in one match). A Highlight
-- parented into that model stays glued to it for its whole life and renders
-- through walls with DepthMode AlwaysOnTop, which is what fixes boxes that
-- drift, flicker or vanish behind geometry. Packet slots are only a fallback
-- for when no body is replicated at all.
--
-- Helpers hang off `visuals` so they add no main-chunk locals (Lua 5.1 caps
-- that at 200 and this file is already there).

-- Enumerating and reading a soldier model is expensive (26 parts, ~5 pcall'd
-- property reads each) and this runs on RenderStepped. A pcall storm on the main
-- thread is exactly what tripped the 267 tick-desync kick before, so the model
-- list is rescanned 4x/s and each model's parts/colour/head are read once and
-- cached. Per frame each body costs one GetPivot and one head Position read.
-- The game marks soldiers itself: its soldier graphics folder ships
-- `enemy_gui` (health/name marker) and `friendly_marker` billboards and clones one
-- onto every soldier. That clone is the team signal the instances never carried
-- (Player.Team is nil, no attributes, and every uniform is 0.64/0.64/0.65), so
-- read it once per model instead of guessing from colour.
function visuals.bodyGui(model)
	local okChildren, children = pcall(function() return model:GetChildren() end)
	if not okChildren or type(children) ~= "table" then return nil end
	-- Descendants too: a marker parented to an Attachment or a child part (which
	-- the 20:21 run proved it is not, at least not as a direct child) would
	-- otherwise be missed. 26 parts, so this stays cheap and runs once per model.
	local okAll, all = pcall(function() return model:GetDescendants() end)
	if okAll and type(all) == "table" then
		for _, node in ipairs(all) do
			local okClass, class = pcall(function() return node.ClassName end)
			if okClass and (class == "BillboardGui" or class == "SurfaceGui") then
				local okName, name = pcall(function() return node.Name end)
				local lower = string.lower(tostring(name or ""))
				if string.find(lower, "enemy", 1, true) then return "enemy" end
				if string.find(lower, "friend", 1, true) then return "friendly" end
			end
		end
	end
	local function classify(gui)
		local okName, name = pcall(function() return gui.Name end)
		local lower = string.lower(tostring(name or ""))
		if string.find(lower, "enemy", 1, true) then return "enemy" end
		if string.find(lower, "friend", 1, true) then return "friendly" end
		return nil
	end
	for _, child in ipairs(children) do
		local okClass, class = pcall(function() return child.ClassName end)
		if okClass and class == "BillboardGui" then
			local found = classify(child)
			if found then return found end
		end
	end
	-- The marker can also hang off a body part rather than the model itself.
	for _, child in ipairs(children) do
		local okGui, gui = pcall(function() return child:FindFirstChildOfClass("BillboardGui") end)
		if okGui and gui then
			local found = classify(gui)
			if found then return found end
		end
	end
	return nil
end

-- The only team discriminator this game leaves on the client. Player.Team is
-- nil, there are no Team objects, no attributes, no name markers, and every
-- torso is 0.64/0.64/0.65 - but a soldier's Shirt/Pants texture id and its
-- accessory set are replicated instances, and two teams almost never share
-- them. Read once per model (one GetDescendants on 26 parts), never per frame.
function visuals.bodySig(model)
	local okAll, all = pcall(function() return model:GetDescendants() end)
	if not okAll or type(all) ~= "table" then return nil end
	local marks = {}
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
		elseif okClass and class == "Decal" then
			local okTexture, texture = pcall(function() return node.Texture end)
			if okTexture and texture and tostring(texture) ~= "" then
				marks[#marks + 1] = "decal:" .. tostring(texture)
			end
		end
	end
	if #marks == 0 then return nil end
	table.sort(marks)
	local joined = table.concat(marks, "|")
	local hash = 0
	for index = 1, #joined do hash = (hash * 31 + string.byte(joined, index)) % 4294967296 end
	-- 31-bit, not 32: some Lua builds carry 32-bit integers and refuse %x above
	-- 2147483647, which killed the whole team block in the test harness.
	return string.format("%08x", math.floor(hash) % 2147483648)
end

-- A clean two-way split of the appearance signatures is a team split: it needs
-- both sides to hold at least two bodies, so one odd soldier (a backpack, a
-- skin) cannot paint a whole team. If our own body is in the set it proves
-- which side is friendly; without it neither side is called friendly, so
-- nothing is ever hidden on a guess.
-- Two ways in: an explicit _G.FRONTLINES_ESP_TEAM_SIG (the user's own stated
-- knowledge of the match), or a strict two-way split. A free-for-all and
-- anything ambiguous stay nil, so nothing is ever hidden or painted on a guess.
function visuals.clusterTeams(bodies, localBody)
	local counts, order = {}, {}
	local localKey = nil
	for _, body in ipairs(bodies) do
		local key = body.sig2
		if key ~= nil then
			if not counts[key] then
				counts[key] = 0
				order[#order + 1] = key
			end
			counts[key] = counts[key] + 1
		end
		if body == localBody then localKey = key end
	end
	if #order == 0 then return nil end
	local forced = visuals.teamOverride
	if forced then
		local teams = { counts = counts, source = "manual" }
		for _, key in ipairs(order) do teams[key] = (key == forced) and "friendly" or "enemy" end
		return teams
	end
	if #order == 2 and (counts[order[1]] or 0) >= 2 and (counts[order[2]] or 0) >= 2 then
		local teams = { counts = counts, source = "two-way" }
		if localKey and counts[localKey] then
			for _, key in ipairs(order) do
				teams[key] = (key == localKey) and "friendly" or "enemy"
			end
		else
			teams[order[1]] = "teamA"
			teams[order[2]] = "teamB"
		end
		return teams
	end
	-- Deliberately no "my uniform is also worn by someone else, so every other
	-- signature is an enemy" rule: nothing in six runs shows clothing encodes
	-- teams, and one coincidental shared shirt would turn real teammates red -
	-- the one failure the ESP must never have. _G.FRONTLINES_ESP_TEAM_SIG is the
	-- explicit, user-owned way to say it instead.
	return nil
end

-- ===== native combat state =================================================
-- Player.Team is nil in this game, but its client keeps the real team numbers
-- in the game environment: globals.cli_names[id], globals.cli_teams[id]
-- (0 = lobby, 1 and 2 = the two sides), globals.cli_state.id and
-- globals.soldier_models[id]. The public Frontlines silent aim reads the same
-- tables. A team number is proof; appearance and uniform colour never were.
function visuals.nativeGlobals()
	local now = nowElapsed()
	if visuals.nativeG and visuals.nativeAt and now - visuals.nativeAt < 1 then return visuals.nativeG end
	visuals.nativeAt = now
	visuals.nativeG = nil
	if type(getrenv) ~= "function" then return nil end
	local okEnv, renv = pcall(getrenv)
	if not okEnv or type(renv) ~= "table" then return nil end
	local envG = renv._G
	local g = type(envG) == "table" and envG.globals or nil
	if type(g) ~= "table" or type(g.cli_teams) ~= "table" then return nil end
	visuals.nativeG = g
	return g
end

-- One pass over the bodies at ESP rate: soldier id from globals.soldier_models,
-- team from globals.cli_teams. Team 0 is the lobby, so it is not a side.
function visuals.nativeTeams(bodies)
	-- The hub's agent runs inside the game's Actor and publishes the real
	-- teams as attributes; that is the only path that works in this game.
	local mineAttr = workspace.GetAttribute and workspace:GetAttribute("FL_MYTEAM") or nil
	if type(mineAttr) == "number" and mineAttr > 0 then
		local syncedAttr = 0
		for _, body in ipairs(bodies) do
			local team = body.model.GetAttribute and body.model:GetAttribute("FL_TEAM") or nil
			body.team = type(team) == "number" and team or nil
			if body.team then syncedAttr = syncedAttr + 1 end
		end
		if syncedAttr > 0 then
			visuals.localTeam = mineAttr
			visuals.nativeSynced = true
			visuals.nativeText = string.format("agent teams: mine=%d synced=%d/%d", mineAttr, syncedAttr, #bodies)
			return visuals.nativeText
		end
	end
	local g = visuals.nativeGlobals()
	if not g then
		visuals.nativeSynced = false
		return nil
	end
	local models, teams, names = g.soldier_models, g.cli_teams, g.cli_names
	local state = g.cli_state
	local now = nowElapsed()
	local byModel = visuals.nativeByModel
	if not byModel or not visuals.nativeByModelAt or now - visuals.nativeByModelAt > 5 then
		byModel = {}
		if type(models) == "table" then
			for id, model in pairs(models) do byModel[model] = id end
		end
		visuals.nativeByModel, visuals.nativeByModelAt = byModel, now
	end
	local localId = type(state) == "table" and state.id or nil
	local localTeam = localId and teams[localId] or nil
	if type(localTeam) ~= "number" or localTeam <= 0 then localTeam = nil end
	local synced, checked = 0, 0
	for _, body in ipairs(bodies) do
		if not body.nativeAt or now - body.nativeAt > 3 then
			body.nativeAt = now
			local id = byModel[body.model]
			if id == nil and type(g.soldier_hitbox_hash) == "table" then
				local okHead, head = pcall(function() return body.model:FindFirstChild("TPVBodyVanillaHead") end)
				if okHead and head then id = g.soldier_hitbox_hash[head] end
			end
			body.soldierId = id
			local team = id and teams[id] or nil
			if type(team) == "number" and team > 0 then body.team = team else body.team = nil end
			body.name = id and names and names[id] or nil
			local healths = g.gbl_sol_healths
			if id and type(healths) == "table" and healths[id] ~= nil then
				body.nativeAlive = (healths[id] or 0) > 0
			end
		end
		checked = checked + 1
		if body.team ~= nil then synced = synced + 1 end
	end
	if localTeam == nil then
		local model = visuals.localModel
		local id = model and byModel[model] or nil
		local team = id and teams[id] or nil
		if type(team) == "number" and team > 0 then localTeam = team end
	end
	if localTeam then
		visuals.localTeam = localTeam
		visuals.nativeSynced = synced > 0
		visuals.nativeText = string.format("native teams: mine=%d synced=%d/%d", localTeam, synced, checked)
		return visuals.nativeText
	end
	visuals.nativeSynced = false
	return nil
end

-- ===== silent aim: rewrite the bullet, not the view ========================
-- The game spawns the bullet on the client:
--   exe_set(exe_set_t.FPV_SOL_BULLET_SPAWN, bulletId, bulletType, origin, velocity, ...)
-- The server simulates the velocity that arrives. Writing Camera.CFrame only
-- moves the picture (13 clicks, 0 hits proved that), so the direction is
-- replaced at the spawn call. Same method as the public Frontlines silent aim.
function visuals.installSilent()
	if visuals.silentTried then return visuals.silentOk == true end
	visuals.silentTried = true
	if type(hookfunction) ~= "function" then
		visuals.silentErr = "hookfunction is not available in this executor"
		return false
	end
	if type(getrenv) ~= "function" then
		visuals.silentErr = "getrenv is not available"
		return false
	end
	local okEnv, renv = pcall(getrenv)
	if not okEnv or type(renv) ~= "table" then
		visuals.silentErr = "getrenv failed"
		return false
	end
	local envG = renv._G
	local exeSet = type(envG) == "table" and envG.exe_set or nil
	local exeSetT = type(envG) == "table" and envG.exe_set_t or nil
	if type(exeSet) ~= "function" or type(exeSetT) ~= "table" then
		visuals.silentErr = "exe_set / exe_set_t not found in the game environment"
		return false
	end
	local spawnEvent = exeSetT.FPV_SOL_BULLET_SPAWN
	if spawnEvent == nil then
		visuals.silentErr = "exe_set_t.FPV_SOL_BULLET_SPAWN is missing"
		return false
	end
	visuals.silentEvent = spawnEvent
	local function aimPart()
		local model = visuals.aimTarget
		if not model or not model.Parent then return nil end
		local okPart, part = pcall(function() return model:FindFirstChild("TPVBodyVanillaHead") end)
		if okPart and part then return part end
		okPart, part = pcall(function() return model:FindFirstChild("HumanoidRootPart") end)
		return okPart and part or nil
	end
	local original
	local okHook, hooked = pcall(hookfunction, exeSet, function(event, ...)
		-- An executor that patches in place but returns nothing leaves no
		-- original to call: never throw inside the game's own dispatch.
		if type(original) ~= "function" then return end
		if event ~= spawnEvent then return original(event, ...) end
		local args = table.pack(...)
		local changed = false
		pcall(function()
			if CONFIG.silentAim == false then return end
			local origin, velocity = args[3], args[4]
			local isOrigin = (type(typeof) == "function" and typeof(origin) == "Vector3") or type(origin) == "Vector3"
			local isSpeed = (type(typeof) == "function" and typeof(velocity) == "Vector3") or type(velocity) == "Vector3"
			if not (isOrigin and isSpeed) then return end
			local part = aimPart()
			if not part then return end
			local direction = part.Position - origin
			if direction.Magnitude < 0.05 then return end
			args[4] = direction.Unit * velocity.Magnitude
			changed = true
			visuals.silentHits = (visuals.silentHits or 0) + 1
			visuals.silentLastPart = tostring(part)
		end)
		if changed then return original(event, table.unpack(args, 1, args.n)) end
		return original(event, ...)
	end)
	original = hooked
	if not okHook or type(original) ~= "function" then
		visuals.silentErr = "hookfunction failed: " .. tostring(original)
		return false
	end
	visuals.silentOk = true
	visuals.silentAimMode = "bullet spawn"
	return true
end

-- One line of evidence for the live log, so the next run says outright whether
-- a team split exists instead of leaving it to the post-match report.
function visuals.sigCensus(bodies)
	local keys = {}
	for _, body in ipairs(bodies) do
		if body.sig2 then keys[#keys + 1] = body.sig2 end
	end
	table.sort(keys)
	local parts, last, count = {}, nil, 0
	for _, key in ipairs(keys) do
		if key == last then
			count = count + 1
		else
			if last then parts[#parts + 1] = last .. ":" .. tostring(count) end
			last, count = key, 1
		end
	end
	if last then parts[#parts + 1] = last .. ":" .. tostring(count) end
	if #parts == 0 then return "none" end
	return table.concat(parts, ",")
end

function visuals.soldierBodies()
	local now = nowElapsed()
	local models = visuals.bodyModels
	if not models or not visuals.bodyScan or now - visuals.bodyScan > 0.25 then
		models = {}
		local okChildren, children = pcall(function() return workspace:GetChildren() end)
		if okChildren and type(children) == "table" then
			for _, model in ipairs(children) do
				local okClass, class, name = pcall(function() return model.ClassName, model.Name end)
				local lower = string.lower(tostring(name or ""))
				if okClass and class == "Model" and string.find(lower, "soldier", 1, true)
					and not string.find(lower, "ragdoll", 1, true)
					and not string.find(lower, "corpse", 1, true)
					and not string.find(lower, "dead", 1, true) then
					models[#models + 1] = model
				end
			end
		end
		visuals.bodyModels = models
		visuals.bodyScan = now
		-- Drop cache entries for models that left the world: strong keys would
		-- otherwise keep a destroyed model (and its parts) alive for the run.
		-- Only on a rescan, so no table is allocated per frame.
		local fresh = {}
		for _, model in ipairs(models) do fresh[model] = true end
		for model in pairs(visuals.bodyCache) do
			if not fresh[model] then visuals.bodyCache[model] = nil end
		end
	end

	local cache = visuals.bodyCache
	local out = {}
	for _, model in ipairs(models) do
		local entry = cache[model]
		if not entry then
			entry = { name = "soldier_model", parts = 0 }
			local okName, name = pcall(function() return model.Name end)
			entry.name = tostring(name or "soldier_model")
			local highest = nil
			local okParts, list = pcall(function() return model:GetChildren() end)
			for _, part in ipairs((okParts and type(list) == "table") and list or {}) do
				local okKind, kind = pcall(function() return part.ClassName end)
				if okKind and (kind == "Part" or kind == "MeshPart") then
					entry.parts = entry.parts + 1
					local okPartName, partName = pcall(function() return part.Name end)
					local lower = string.lower(tostring(partName or ""))
					if string.find(lower, "head", 1, true) then entry.head = part end
					if not entry.colour and not string.find(lower, "accessory", 1, true)
						and (string.find(lower, "torso", 1, true) or string.find(lower, "body", 1, true)) then
						local okColour, value = pcall(function() return part.Color end)
						if okColour then entry.colour = value end
					end
					local okPosition, position = pcall(function() return part.Position end)
					if okPosition and position and (not highest or position.Y > highest.Y) then highest = position end
				end
			end
			entry.highest = highest
			-- A team may also show up as an attribute or as a different accessory
			-- set (helmet/backpack), so record both once per model for the report.
			local okAttrs, attrs = pcall(function() return model:GetAttributes() end)
			if okAttrs and type(attrs) == "table" then
				local names = {}
				for key, value in pairs(attrs) do
					if #names < 6 then names[#names + 1] = tostring(key) .. "=" .. tostring(value) end
				end
				table.sort(names)
				entry.attrs = #names > 0 and table.concat(names, ",") or nil
			end
			local okSig, parts = pcall(function() return model:GetChildren() end)
			if okSig and type(parts) == "table" then
				local names = {}
				for _, part in ipairs(parts) do
					local okName, partName = pcall(function() return part.Name end)
					if okName then names[#names + 1] = tostring(partName) end
				end
				table.sort(names)
				local joined = table.concat(names, ",")
				local hash = 0
				for index = 1, #joined do hash = (hash * 31 + string.byte(joined, index)) % 4294967296 end
				-- math.floor + 31-bit mask: one bad format here killed the whole block.
				entry.sig = string.format("%08x", math.floor(hash) % 2147483648)
			end
			-- Read once per model: the marker does not move between frames.
			entry.gui = visuals.bodyGui(model)
			-- What the client gets about this soldier beyond its part names: the
			-- clothing texture ids and accessory set. Two teams in a game with no
			-- Player.Team and one uniform colour still differ here.
			entry.sig2 = visuals.bodySig(model)
			cache[model] = entry
		end
		if entry.parts >= 6 then
			local pivot = nil
			local okPivot, centre = pcall(function() return model:GetPivot().Position end)
			if okPivot then pivot = centre end
			if not pivot then
				local okPrimary, primary = pcall(function() return model.PrimaryPart end)
				if okPrimary and primary then
					local okPosition, position = pcall(function() return primary.Position end)
					if okPosition then pivot = position end
				end
			end
			local headPosition = nil
			if entry.head then
				local okPosition, position = pcall(function() return entry.head.Position end)
				if okPosition then headPosition = position end
			end
			if pivot then
				out[#out + 1] = {
					model = model,
					name = entry.name,
					pivot = pivot,
					parts = entry.parts,
					head = entry.head,
					headPosition = headPosition,
					highest = entry.highest,
					colour = entry.colour,
					attrs = entry.attrs,
					sig = entry.sig,
					sig2 = entry.sig2,
					gui = entry.gui,
				}
			end
		end
	end
	return out
end

-- Which body is ours. Camera.CameraSubject is authoritative (it is the local
-- Humanoid in this game), then StarterCharacter's pivot, and only then camera
-- proximity - a teammate standing on you is closer to the camera than your own
-- model's pivot, so proximity alone can pick the wrong body.
function visuals.findLocalBody(bodies, cameraPosition, localPosition)
	local okSubject, subject = pcall(function() return workspace.CurrentCamera.CameraSubject end)
	if okSubject and subject then
		local node = subject
		for _ = 1, 4 do
			local okName, name = pcall(function() return node.Name end)
			if okName and tostring(name) == "soldier_model" then
				for _, body in ipairs(bodies) do
					if body.model == node then return body end
				end
				break
			end
			local okParent, parent = pcall(function() return node.Parent end)
			if not okParent or not parent then break end
			node = parent
		end
	end
	-- First person: your own body's head sits at the camera. This game's
	-- CameraSubject is StarterCharacter.Humanoid, which is not a body, so the
	-- head is the reliable signal (the 13:36 run had one body's head 0 studs from
	-- the camera while its pivot was 5.5 studs down).
	local nearestHead, nearestHeadDistance = nil, 2.5
	for _, body in ipairs(bodies) do
		if body.headPosition then
			local distance = (body.headPosition - cameraPosition).Magnitude
			if distance < nearestHeadDistance then nearestHead, nearestHeadDistance = body, distance end
		end
	end
	if nearestHead then return nearestHead end
	-- The stub HumanoidRootPart is the local player's real position even though
	-- the visible body is separate, so a body pivoting on it is ours.
	if localPosition then
		local rootNearest, rootDistance = nil, 4
		for _, body in ipairs(bodies) do
			local distance = (body.pivot - localPosition).Magnitude
			if distance < rootDistance then rootNearest, rootDistance = body, distance end
		end
		if rootNearest then return rootNearest end
	end
	local okStarter, starter = pcall(function() return workspace:FindFirstChild("StarterCharacter") end)
	if okStarter and starter then
		local okPivot, pivot = pcall(function() return starter:GetPivot().Position end)
		if okPivot and pivot then
			local nearest, nearestDistance = nil, 10
			for _, body in ipairs(bodies) do
				local distance = (body.pivot - pivot).Magnitude
				if distance < nearestDistance then nearest, nearestDistance = body, distance end
			end
			if nearest then return nearest end
		end
	end
	local nearest, nearestDistance = nil, 6
	for _, body in ipairs(bodies) do
		local distance = (body.pivot - cameraPosition).Magnitude
		if distance < nearestDistance then nearest, nearestDistance = body, distance end
	end
	return nearest
end

-- Uniform colour when the local body itself was not found: StarterCharacter's
-- torso is the same uniform, so team filtering still has a reference.
function visuals.starterColour()
	local okStarter, starter = pcall(function() return workspace:FindFirstChild("StarterCharacter") end)
	if not okStarter or not starter then return nil end
	local okParts, list = pcall(function() return starter:GetChildren() end)
	for _, part in ipairs((okParts and type(list) == "table") and list or {}) do
		local okKind, kind = pcall(function() return part.ClassName end)
		if okKind and (kind == "Part" or kind == "MeshPart") then
			local okName, name = pcall(function() return part.Name end)
			local lower = string.lower(tostring(name or ""))
			if string.find(lower, "torso", 1, true) or string.find(lower, "body", 1, true) then
				local okColour, value = pcall(function() return part.Color end)
				if okColour then return value end
			end
		end
	end
	return nil
end

-- Single owner of "give the camera back". Called from the render loop, from the
-- error path and from stopVisuals: a run that ends (or throws) while the aim has
-- the camera Scriptable must never leave the player unable to look.
function visuals.releaseCamera(camera)
	if not camera then
		local ok, current = pcall(function() return workspace.CurrentCamera end)
		camera = ok and current or nil
	end
	if not camera then return false end
	-- Keep the saved type until the write actually lands: clearing it first would
	-- lose the only record of what to restore after a failed write.
	local previous = visuals.previousCameraType or Enum.CameraType.Custom
	local okWrite = pcall(function() camera.CameraType = previous end)
	if not okWrite then return false end
	visuals.previousCameraType = nil
	-- Stop the PreRender write in the same breath as the release, or it would
	-- keep turning a camera the game has already taken back.
	visuals.wantCamera = nil
	visuals.eyePosition = nil
	visuals.eyeOffset = nil
	-- An unlocked cursor (the aim unlocks it to make mouse delta real) must go
	-- back to LockCenter with the camera, or the player is left with a free
	-- cursor and no mouse look.
	if visuals.mouseUnlocked then
		visuals.mouseUnlocked = false
		visuals.setMouseBehaviour("LockCenter")
	end
	live("AIM camera released back to " .. tostring(previous))
	return true
end

-- PreRender fires after every BindToRenderStep callback, which is where the
-- game's camera sets Camera.CFrame. The 19:53 run wrote from priority Last and
-- still measured asked=1464.5 deg against applied=4.4: the write was undone
-- later in the same frame and never drawn. This is the write that survives.
function visuals.applyCamera()
	local want = visuals.wantCamera
	if not want then return false end
	local okCamera, camera = pcall(function() return workspace.CurrentCamera end)
	if not okCamera or not camera then return false end
	if visuals.previousCameraType and camera.CameraType ~= Enum.CameraType.Scriptable then
		-- The game re-asserts its own CameraType every frame; count it so the
		-- report can tell a stolen camera from one that was never taken.
		visuals.camTypeFlips = (visuals.camTypeFlips or 0) + 1
		pcall(function() camera.CameraType = Enum.CameraType.Scriptable end)
	end
	local skippedWrite = false
	local okWrite = pcall(function()
		-- Assigning the CFrame that is already there still invalidates the camera
		-- for that frame. At a lock the old code re-wrote the same CFrame in three
		-- phases (3040 writes in the 14s of the 20:58 run) for 0.0deg of error.
		-- One comparison, then an assignment only when it would change something.
		local wanted = CFrame.new(want.position, want.point)
		local current = camera.CFrame
		if (current.Position - wanted.Position).Magnitude < 0.02
			and current.LookVector:Dot(wanted.LookVector) > 0.99999 then
			skippedWrite = true
			visuals.camSkipped = (visuals.camSkipped or 0) + 1
			return
		end
		if want.snap then
			-- No lerp on this path: the game rewrites Camera.CFrame from its own
			-- angles every frame, so a partial step is always thrown away and the
			-- view only ever gets 45% of the way. Snap; the hold is the smoothing.
			camera.CFrame = CFrame.new(want.position, want.point)
		else
			camera.CFrame = camera.CFrame:Lerp(CFrame.new(want.position, want.point), want.smooth)
		end
	end)
	if not okWrite then return false end
	-- Sample the readback on every call, not only on applied writes: at a lock
	-- almost every write is skipped now, and err= would otherwise stop updating.
	visuals.camCalls = (visuals.camCalls or 0) + 1
	if not skippedWrite then visuals.camWrites = (visuals.camWrites or 0) + 1 end
	-- Read the write back: if the aim lands last in the frame this is the angle
	-- the frame is actually rendered at, which is the only real proof the aim
	-- works (asked/applied cannot see a camera the game rewrites after us).
	-- Sampled, not every write: this ran three times a frame (one per phase) with
	-- its own pcall, and the average is just as meaningful from every 5th.
	if visuals.camCalls % 5 ~= 0 then return true end
	local okError, errorDegrees = pcall(function()
		local direction = want.point - want.position
		if direction.Magnitude < 1e-3 then return nil end
		local look = camera.CFrame.LookVector
		return math.deg(math.acos(math.clamp(look:Dot(direction.Unit), -1, 1)))
	end)
	if okError and errorDegrees then
		visuals.writeError = (visuals.writeError or 0) + errorDegrees
		visuals.writeErrors = (visuals.writeErrors or 0) + 1
		visuals.writeErrorLast = errorDegrees
	end
	return true
end

-- LockCenter is why `mousemoverel` no-ops: the game reads raw mouse delta and a
-- cursor move is not one. Unlocking for the length of the call lets the engine
-- turn the move into real mouse delta, which moves the game's OWN camera/aim
-- state - the thing the weapon fires along, not just the picture.
function visuals.setMouseBehaviour(name)
	local okService, inputService = pcall(function() return game:GetService("UserInputService") end)
	if not okService or not inputService then return false end
	return pcall(function() inputService.MouseBehavior = Enum.MouseBehavior[name] end)
end

-- Every BillboardGui in the places a nametag can live, with its Adornee. The
-- game ships enemy_gui/friendly_marker templates but never puts them on the
-- soldier models (20:21: gui=nil on all nine bodies), so the live markers have to
-- be somewhere else - PlayerGui, a workspace folder, or the templates with a
-- per-frame Adornee. This lists what exists and what it points at.
-- A dedicated aim log. The live .log is mostly ESP and packet lines and the
-- report only exists after the match, but the question "why does the aimbot
-- miss" needs a small file that can be read (or handed over) on its own, while
-- playing. Same batching rule as the live log: one appendfile per window.
function visuals.flushAim(force)
	local sink = visuals.aimIO
	if not sink or not canWrite or type(appendfile) ~= "function" then return end
	if #sink.queue == 0 then return end
	local now = nowElapsed()
	if not force and (now - sink.last) < 0.3 then return end
	sink.last = now
	-- Same rule as the live writer: snap and clear the queue BEFORE the write.
	-- The 11:56 aim log repeats six-line blocks and its timestamps go backwards
	-- (5.721s then 4.194s) - that is a re-sent queue, not a stale reader.
	local text = table.concat(sink.queue, "\n") .. "\n"
	sink.queue = {}
	IO.append(sink, sink.path, text)
end

function visuals.aimLog(line)
	if not visuals.aimIO then
		local dir = ""
		if LIVE_PATH then dir = (string.gsub(LIVE_PATH, "Frontlines_live_[^/]*$", "")) end
		visuals.aimIO = { path = dir .. "aimbotstuff.log", queue = {}, last = -100, dropped = 0, bytes = 0 }
	end
	local sink = visuals.aimIO
	sink.queue[#sink.queue + 1] = string.format("%9.3fs %s", nowElapsed(), tostring(line))
	if #sink.queue > 8000 then
		-- Never stall the frame to keep the log: drop the oldest and count it.
		local drop = #sink.queue - 8000
		sink.dropped = sink.dropped + drop
		for _ = 1, drop do table.remove(sink.queue, 1) end
	end
	visuals.flushAim()
end

function visuals.aimBanner()
	local camera = workspace.CurrentCamera
	local mouseBehaviour, cameraType, viewport = "?", "?", "?"
	local okMb, mb = pcall(function() return game:GetService("UserInputService").MouseBehavior end)
	if okMb then mouseBehaviour = tostring(mb) end
	if camera then
		local okCt, ct = pcall(function() return camera.CameraType end)
		if okCt then cameraType = tostring(ct) end
		local okVp, size = pcall(function() return camera.ViewportSize end)
		if okVp and size then viewport = string.format("%dx%d", size.X, size.Y) end
	end
	visuals.aimLog(string.format("start | key=%s angle=%.1f teamCheck=%s esp=%s", CONFIG.aimKey, CONFIG.aimAngle, tostring(CONFIG.teamCheck), tostring(CONFIG.esp)))
	visuals.aimLog(string.format("input | mousemoverel=%s mousemoveabs=%s MouseBehavior=%s CameraType=%s viewport=%s",
		tostring(type(mousemoverel) == "function"), tostring(type(mousemoveabs) == "function"),
		mouseBehaviour, cameraType, viewport))
	visuals.aimLog(string.format("engine | writefile=%s appendfile=%s path=%s", tostring(canWrite), tostring(type(appendfile) == "function"), tostring(visuals.aimIO and visuals.aimIO.path)))
end

function visuals.guiProbe()
	if visuals.guiProbeRan then return visuals.guiProbeLines end
	visuals.guiProbeRan = true
	local spawn = task and task.spawn
	if type(spawn) ~= "function" then return nil end
	pcall(spawn, function()
		local lines = {}
		local function fullName(node)
			local ok, name = pcall(function() return node:GetFullName() end)
			return ok and tostring(name) or "?"
		end
		local roots = {}
		local function addRoot(root, label)
			if root then roots[#roots + 1] = { node = root, label = label } end
		end
		pcall(function() addRoot(game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui"), "PlayerGui") end)
		pcall(function() addRoot(game:GetService("CoreGui"), "CoreGui") end)
		local okHui, hui = pcall(function() return gethui and gethui() end)
		if okHui and hui then addRoot(hui, "gethui") end
		pcall(function() addRoot(workspace, "workspace") end)
		pcall(function() addRoot(game:GetService("ReplicatedStorage"), "ReplicatedStorage") end)
		local found = 0
		for _, entry in ipairs(roots) do
			if found >= 30 then break end
			local queue = { { node = entry.node, depth = 0 } }
			local visited = 0
			while #queue > 0 and visited < 1500 and found < 20 do
				local item = table.remove(queue, 1)
				visited = visited + 1
				local node = item.node
				local okClass, class = pcall(function() return node.ClassName end)
				if okClass and class == "BillboardGui" then
					found = found + 1
					local okName, name = pcall(function() return node.Name end)
					local okEnabled, enabled = pcall(function() return node.Enabled end)
					local okAdornee, adornee = pcall(function() return node.Adornee end)
					lines[#lines + 1] = string.format("%s [%s] enabled=%s adornee=%s",
						fullName(node), tostring(name), tostring(okEnabled and enabled),
						okAdornee and adornee and fullName(adornee) or "nil")
				end
				if item.depth < 5 then
					local okKids, kids = pcall(function() return node:GetChildren() end)
					if okKids and type(kids) == "table" then
						for _, kid in ipairs(kids) do
							queue[#queue + 1] = { node = kid, depth = item.depth + 1 }
						end
					end
				end
			end
		end
		if #lines == 0 then
			lines[1] = "no BillboardGui found in PlayerGui/CoreGui/workspace/ReplicatedStorage (depth 5)"
		end
		visuals.guiProbeLines = lines
	end)
	return visuals.guiProbeLines
end

-- Single place that takes the camera, so the eye offset is captured once and
-- the takeover logging stays in one spot.
function visuals.takeCamera(camera, localPosition)
	if not camera then return false end
	-- The property read itself is pcall'd: a camera that is being replaced on
	-- the same frame can throw here, and one throw in the render loop used to
	-- leave visuals.error set for the rest of the run (fl_probe_workmouse).
	local okType, camType = pcall(function() return camera.CameraType end)
	if not okType or camType == nil then return false end
	if camType == Enum.CameraType.Scriptable then return false end
	visuals.previousCameraType = camType
	visuals.everTookOver = true
	visuals.lastTakeoverAt = nowElapsed()
	local okEye, eye = pcall(function() return camera.CFrame.Position end)
	if okEye and eye then
		visuals.eyePosition = eye
		if localPosition then
			local offset = eye - localPosition
			-- A sane first-person eye is a couple of studs over the root; a larger
			-- offset means the camera was already somewhere odd, so do not track.
			if offset.Magnitude < 6 then visuals.eyeOffset = offset end
		end
	end
	pcall(function() camera.CameraType = Enum.CameraType.Scriptable end)
	visuals.takeovers = (visuals.takeovers or 0) + 1
	live("AIM camera takeover: Scriptable (the game camera was overwriting CFrame)")
	return true
end

-- The game ships `ReplicatedStorage.framework_shared.enums.team_enum`, which is
-- the real team model, but it was not decompiled in the 13:36 dump. Read it once
-- on its own thread (require can yield; a render step must never yield) and keep
-- the names so the report can show whether a real signal is available.
function visuals.probeTeamEnum()
	if visuals.teamEnumProbed then return visuals.teamEnum end
	visuals.teamEnumProbed = true
	local spawn = task and task.spawn
	if type(spawn) ~= "function" then return nil end
	pcall(spawn, function()
		local okModule, module = pcall(function()
			local replicated = game:GetService("ReplicatedStorage")
			local shared = replicated:FindFirstChild("framework_shared")
			local enums = shared and shared:FindFirstChild("enums")
			return enums and enums:FindFirstChild("team_enum")
		end)
		if not okModule or not module then return end
		local okValue, value = pcall(require, module)
		if not okValue or type(value) ~= "table" then return end
		local names = {}
		for key, entry in pairs(value) do
			if #names >= 12 then break end
			names[#names + 1] = tostring(key) .. "=" .. tostring(entry)
		end
		table.sort(names)
		visuals.teamEnum = names
	end)
	return visuals.teamEnum
end

-- The game keeps its client state in _G (its framework modules read _G.globals,
-- _G.consts, _G.exe_set_t), and that is where the per-player team and the
-- camera angles live. Solara runs in a different environment, so read the
-- game's _G through getrenv when it exists; names always, scalar values too.
function visuals.probeGameGlobals()
	if visuals.gameGlobalsProbed then return visuals.gameGlobals end
	visuals.gameGlobalsProbed = true
	local spawn = task and task.spawn
	if type(spawn) ~= "function" then return nil end
	pcall(spawn, function()
		local out = {}
		local env = nil
		local okGet, getrenvFn = pcall(function() return getrenv end)
		if okGet and type(getrenvFn) == "function" then
			pcall(function() env = getrenvFn() end)
		end
		local root = nil
		if env then pcall(function() root = env._G end) end
		if type(root) ~= "table" then
			local okShared, shared = pcall(function() return _G end)
			if okShared and type(shared) == "table" then root = shared end
		end
		if type(root) ~= "table" then
			out[#out + 1] = "game _G not reachable (no getrenv, and the executor _G is a copy)"
			visuals.gameGlobals = out
			return
		end
		out[#out + 1] = "source=" .. (env and "getrenv" or "own _G (executor copy)" )
		local keys = {}
		for key in pairs(root) do
			if #keys < 40 then keys[#keys + 1] = tostring(key) end
		end
		table.sort(keys)
		out[#out + 1] = "_G keys: " .. table.concat(keys, ", ")
		local shown = 0
		for _, name in ipairs(keys) do
			local lower = string.lower(name)
			local hit = string.find(lower, "team", 1, true) or string.find(lower, "cam", 1, true)
				or string.find(lower, "rot", 1, true) or string.find(lower, "look", 1, true)
				or string.find(lower, "yaw", 1, true) or string.find(lower, "cli", 1, true)
			if hit and shown < 20 then
				shown = shown + 1
				local okValue, value = pcall(function() return root[name] end)
				if okValue then
					out[#out + 1] = string.format("_G.%s = %s", name,
						type(value) == "table" and "table" or tostring(value))
				end
			end
		end
		-- globals holds cli_state, which carries the local soldier and its team.
		local okGlobals, globals = pcall(function() return root.globals end)
		if okGlobals and type(globals) == "table" then
			local names = {}
			for key in pairs(globals) do
				if #names < 40 then names[#names + 1] = tostring(key) end
			end
			table.sort(names)
			out[#out + 1] = "globals keys: " .. table.concat(names, ", ")
			local okCli, cli = pcall(function() return globals.cli_state end)
			if okCli and type(cli) == "table" then
				local fields = {}
				for key, value in pairs(cli) do
					if #fields < 24 then
						fields[#fields + 1] = tostring(key) .. "="
							.. tostring(type(value) == "table" and "table" or value)
					end
				end
				table.sort(fields)
				out[#out + 1] = "cli_state: " .. table.concat(fields, ", ")
			end
			-- Named outright by the game's own captured modules. These are the
			-- tables the first-person soldier runs on, and fpv_sol_movement.att_y
			-- plus fpv_sol_joint_trs[CAMERA] are what the view - and therefore the
			-- shot - is built from.
			local function tableKeys(value, limit)
				if type(value) ~= "table" then return tostring(value) end
				local names = {}
				for key in pairs(value) do
					if #names >= limit then break end
					names[#names + 1] = tostring(key)
				end
				table.sort(names)
				return table.concat(names, ",")
			end
			local okMove, move = pcall(function() return globals.fpv_sol_movement end)
			out[#out + 1] = "fpv_sol_movement: " .. tableKeys(okMove and move or nil, 24)
			local okEquip, equip = pcall(function() return globals.fpv_sol_equipment end)
			out[#out + 1] = "fpv_sol_equipment: " .. tableKeys(okEquip and equip or nil, 24)
			local okJoints, joints = pcall(function() return globals.fpv_sol_joint_trs end)
			out[#out + 1] = "fpv_sol_joint_trs: " .. tableKeys(okJoints and joints or nil, 24)
			local okUtils, utilsTable = pcall(function() return root.utils end)
			local okWrite, writeCf = pcall(function() return utilsTable.keyframe_anim_util.write_cf end)
			out[#out + 1] = "utils.keyframe_anim_util.write_cf: " .. tostring(okWrite and type(writeCf) or "nil")
			local okSet, setTable = pcall(function() return root.exe_set_t end)
			out[#out + 1] = "exe_set_t: " .. tableKeys(okSet and setTable or nil, 24)
		end
		visuals.gameGlobals = out
		-- Print it. This probe used to land only in the post-match report, so two
		-- runs went by with nobody seeing that the game's own tables are reachable.
		for index = 1, math.min(#out, 14) do live("GLOBALS " .. out[index]) end
	end)
	return visuals.gameGlobals
end

-- Read-only report of the game's own aim yaw. The captured modules
-- (fpv_sol_cycle_mode, cam_shake, tpv_sol_state) run off _G.globals and read
-- globals.fpv_sol_movement / globals.fpv_sol_joint_trs[CAMERA], so that table -
-- not the camera - is what the weapon is fired along. This never writes it: it
-- only says whether our environment can reach it and what it holds, which is
-- the one fact needed to aim the real shot instead of the picture.
function visuals.attProbe()
	local okOwn, own = pcall(function() return _G.globals end)
	if not okOwn or type(own) ~= "table" then return "no" end
	local okMovement, movement = pcall(function() return own.fpv_sol_movement end)
	if not okMovement or type(movement) ~= "table" then return "nomove" end
	local okY, attY = pcall(function() return movement.att_y end)
	if not okY or type(attY) ~= "number" then return "noatt" end
	return string.format("%.1f", math.deg(attY))
end

function visuals.colourText(colour)
	if not colour then return "?" end
	return string.format("%.2f/%.2f/%.2f", colour.R, colour.G, colour.B)
end

-- Is the target actually in front of something, or behind the map? The 20:21
-- run locked a body 203 studs away through terrain (aimAngle only measures the
-- angle from the crosshair), which is why the aim felt like it did nothing.
-- Cached per model: a raycast per body per frame is the most expensive thing
-- this script does (the report of lag after the first LOS build is that). The
-- line of sight of a soldier does not change in 200 ms.
function visuals.visible(targetModel, from, to)
	local cache = visuals.losCache
	if not cache then
		cache = {}
		visuals.losCache = cache
	end
	local now = nowElapsed()
	local previous = targetModel and cache[targetModel]
	if previous and (now - previous.at) < 0.2 then return previous.ok end
	local ok = visuals.raycastVisible(targetModel, from, to)
	if targetModel then cache[targetModel] = { at = now, ok = ok } end
	return ok
end

function visuals.raycastVisible(targetModel, from, to)
	local direction = to - from
	if direction.Magnitude < 1e-3 then return true end
	local params = visuals.rayParams
	if not params then
		local okParams, created = pcall(function()
			local p = RaycastParams.new()
			p.FilterType = Enum.RaycastFilterType.Exclude
			p.IgnoreWater = true
			return p
		end)
		if not okParams or not created then return true end
		visuals.rayParams = created
		params = created
	end
	-- One reused filter table: this ran up to eight times a frame and allocated
	-- two tables per call.
	local now = nowElapsed()
	if not visuals.starterAt or now - visuals.starterAt > 3 then
		visuals.starterAt = now
		local okStarter, starter = pcall(function() return workspace:FindFirstChild("StarterCharacter") end)
		visuals.starterModel = (okStarter and starter) or nil
	end
	local filter = visuals.rayFilter
	if not filter then
		filter = {}
		visuals.rayFilter = filter
	end
	local count = 0
	if targetModel then count = count + 1 filter[count] = targetModel end
	if visuals.localModel then count = count + 1 filter[count] = visuals.localModel end
	if visuals.starterModel then count = count + 1 filter[count] = visuals.starterModel end
	for index = #filter, count + 1, -1 do filter[index] = nil end
	local okSet = pcall(function() params.FilterDescendantsInstances = filter end)
	if not okSet then return true end
	local okHit, hit = pcall(function() return workspace:Raycast(from, direction, params) end)
	if not okHit then return true end
	if not hit then return true end
	-- Something closer than the target is in the way.
	return (hit.Position - from).Magnitude >= direction.Magnitude - 1.5
end

function visuals.bodyHead(body)
	if body.headPosition then return body.headPosition, body.head end
	if body.head then
		local ok, position = pcall(function() return body.head.Position end)
		if ok and position then return position, body.head end
	end
	if body.highest then return body.highest, nil end
	return body.pivot + Vector3.new(0, 2, 0), nil
end

function visuals.bodyEntry(model)
	local entry = visuals.bodies[model]
	if entry then return entry end
	local ok, created = pcall(function()
		local highlight = Instance.new("Highlight")
		highlight.Name = "FLBodyHighlight"
		highlight.FillColor = Color3.fromRGB(255, 60, 60)
		highlight.FillTransparency = 0.72
		highlight.OutlineColor = Color3.fromRGB(255, 60, 60)
		highlight.OutlineTransparency = 0
		pcall(function() highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop end)
		-- Read it back: on a version where this write fails the highlight is
		-- occluded by walls, which is the "sometimes not visible through wall"
		-- symptom. The report prints what actually stuck.
		local okDepth, depth = pcall(function() return highlight.DepthMode.Name end)
		visuals.depthMode = (okDepth and depth) and tostring(depth) or "?"
		highlight.Adornee = model
		-- A Highlight that is not parented into the world exists but never renders.
		highlight.Parent = model

		local tag = Instance.new("BillboardGui")
		tag.Name = "FLBodyTag"
		tag.Size = UDim2.fromOffset(150, 30)
		tag.StudsOffset = Vector3.new(0, 1.4, 0)
		tag.AlwaysOnTop = true
		tag.MaxDistance = 2500
		tag.Parent = model
		local nameLabel = newLabel(tag, 16, 14, Color3.fromRGB(255, 140, 140))
		nameLabel.Position = UDim2.new(0, 0, 0, 0)
		local distanceLabel = newLabel(tag, 14, 12, Color3.fromRGB(235, 235, 235))
		distanceLabel.Position = UDim2.new(0, 0, 1, -14)
		return { highlight = highlight, tag = tag, nameLabel = nameLabel, distanceLabel = distanceLabel }
	end)
	if ok then visuals.bodies[model] = created end
	return created
end

-- One marker per tracked packet slot: a transparent part (a SelectionBox still
-- draws its box through walls) plus a distance tag. Only used when no soldier
-- body is replicated.
function visuals.markerFolder()
	if visuals.folder and visuals.folder.Parent then return visuals.folder end
	local ok, folder = pcall(function()
		local created = Instance.new("Folder")
		created.Name = "FL_ESP"
		created.Parent = workspace
		return created
	end)
	if ok then visuals.folder = folder end
	return ok and folder or nil
end

function visuals.marker(slot)
	local marker = visuals.markers[slot.id]
	if marker then return marker end
	local folder = visuals.markerFolder()
	if not folder then return nil end
	local ok, created = pcall(function()
		local part = Instance.new("Part")
		part.Name = "FLSlot" .. tostring(slot.id)
		part.Size = Vector3.new(3, 6, 3)
		part.Transparency = 1
		part.Anchored = true
		part.CanCollide = false
		part.Massless = true
		part.Parent = folder
		pcall(function() part.CanQuery = false end)
		pcall(function() part.CanTouch = false end)

		local box = Instance.new("SelectionBox")
		box.Name = "FLBox"
		box.Adornee = part
		box.LineThickness = 0.04
		box.Color3 = Color3.fromRGB(255, 60, 60)
		pcall(function() box.SurfaceTransparency = 1 end)
		box.Parent = part

		local tag = Instance.new("BillboardGui")
		tag.Name = "FLTag"
		tag.Size = UDim2.fromOffset(140, 26)
		tag.StudsOffset = Vector3.new(0, 4, 0)
		tag.AlwaysOnTop = true
		tag.MaxDistance = 3000
		tag.Adornee = part
		tag.Parent = part
		local label = newLabel(tag, 14, 14, Color3.fromRGB(255, 120, 120))
		label.Position = UDim2.new(0, 0, 0, 0)

		return { part = part, box = box, tag = tag, label = label }
	end)
	if ok then visuals.markers[slot.id] = created end
	return created
end

local function updateVisuals()
	local camera = workspace.CurrentCamera or Camera
	if not camera then return end
	visuals.updates = visuals.updates + 1

	local cameraCFrame = camera.CFrame
	local cameraPosition = cameraCFrame.Position
	local look = cameraCFrame.LookVector
	local localCharacter = getCharacter(LocalPlayer)
	local localRoot = localCharacter and localCharacter:FindFirstChild("HumanoidRootPart")
	local localPosition = localRoot and localRoot.Position or nil
	-- While the aim owns the camera nothing else moves it, so the eye is kept:
	-- the offset captured at takeover is re-applied to the moving root, which
	-- keeps aiming from the same eye. Reading the root straight into
	-- cameraPosition put the camera at the player's feet mid-aim.
	if visuals.previousCameraType then
		if localPosition and visuals.eyeOffset then
			visuals.eyePosition = localPosition + visuals.eyeOffset
		end
		if visuals.eyePosition then cameraPosition = visuals.eyePosition end
	end
	local localTeam = nil
	-- Player.Team does not change mid-match; reading it 60 times a second was
	-- just another pcall per frame.
	if not visuals.teamAt or nowElapsed() - visuals.teamAt > 2 then
		visuals.teamAt = nowElapsed()
		pcall(function() localTeam = LocalPlayer.Team end)
		visuals.localTeam = localTeam
	else
		localTeam = visuals.localTeam
	end

	local bodies = visuals.soldierBodies()
	visuals.bodyTotal = #bodies

	local localBody = visuals.findLocalBody(bodies, cameraPosition, localPosition)
	local localColour = localBody and localBody.colour or visuals.starterColour()

	-- Uniform colour is the only team signal the client gets here: Player.Team is
	-- nil, no instance carries attributes, and the game has no Team objects. If
	-- every body shares one uniform the signal is useless, so it disables itself
	-- rather than hiding everyone.
	local colourSignal = localColour ~= nil
	if colourSignal then
		local checked, matching = 0, 0
		for _, body in ipairs(bodies) do
			if body ~= localBody and body.colour then
				checked = checked + 1
				local a, b = body.colour, localColour
				body.sameColour = math.max(math.abs(a.R - b.R), math.abs(a.G - b.G), math.abs(a.B - b.B)) < 0.06
				if body.sameColour then matching = matching + 1 end
			end
		end
		-- Two bodies are enough to prove the colour is useless: a 3-body view
		-- never reached the old 3-check gate, so every body matched the local
		-- uniform, every body was filtered as a teammate and nothing was drawn.
		if checked >= 2 and matching >= checked then colourSignal = false end
	end
	visuals.colourSignal = colourSignal
	visuals.localBody = localBody ~= nil
	visuals.localModel = localBody and localBody.model or nil

	-- A team signal is either Player.Team or a uniform colour that actually
	-- differs between bodies. This game gives neither (19:53 run: every body
	-- uniform=0.64/0.64/0.65, Player.Team nil, no attributes), so hiding the ESP
	-- for want of a signal left it blank - drawn=0 while seven bodies were on
	-- screen. Unknown bodies are drawn in a neutral colour labelled PLAYER, so
	-- nothing is ever called an enemy on a guess and the boxes are always there.
	local guiSignal = false
	for _, body in ipairs(bodies) do
		if body.gui then guiSignal = true break end
	end
	-- The ESP overlay does not need 60 Hz: the BillboardGui is parented to the
	-- head and moves with it by itself, and only the text/colour is rewritten
	-- here. 10 Hz removes six pcalls and two string formats per body per frame,
	-- which is what made the script feel heavy. _G.FRONTLINES_ESP_RATE restores
	-- per-frame behaviour. The aim below still runs every frame.
	local espRate = tonumber(_G.FRONTLINES_ESP_RATE) or 10
	local espDue = not visuals.espAt or (nowElapsed() - visuals.espAt) >= (1 / math.max(espRate, 1))
	if espDue then
		visuals.espAt = nowElapsed()
		visuals.nativeTeams(bodies)
		-- Re-clustered at ESP rate, not per frame: it walks every body and the
		-- answer only changes when a soldier streams in or out.
		visuals.teams = visuals.clusterTeams(bodies, localBody)
		-- The game's own team numbers outrank appearance. The key lookups stay
		-- valid; only the label the report prints changes.
		if visuals.nativeSynced and visuals.teams then visuals.teams.source = "native" end
	end
	local aimActive = (visuals.aiming == true) or (visuals.polled == true)
	visuals.guiSignal = guiSignal
	local teamKnown = colourSignal or (localTeam ~= nil) or guiSignal
	visuals.hidden = false
	local bestAngle, bestPoint, bestName = CONFIG.aimAngle, nil, nil
	local bestModel = nil
	local seen, enemies, unknown, drawn = {}, 0, 0, 0
	for _, body in ipairs(bodies) do
		if body == localBody then visuals.localSig = body.sig2 end
		if body ~= localBody then
			local headPosition, headPart = visuals.bodyHead(body)
			local distance = (headPosition - cameraPosition).Magnitude
			local sameTeam = false
			local side = nil
			if visuals.teams and body.sig2 then side = visuals.teams[body.sig2] end
			-- _G.FRONTLINES_ESP_ALL_ENEMIES covers the case this game may really
			-- be in: ten identical soldiers, no teams, no markers - a free-for-all,
			-- where every other body IS an enemy and "PLAYER" on all of them is the
			-- wrong answer.
			if CONFIG.teamCheck and not visuals.allEnemies then
				if body.gui == "friendly" then
					-- The game put its friendly marker on it: that is a teammate.
					sameTeam = true
				elseif body.gui ~= "enemy" then
					if side == "friendly" then
						-- Same appearance signature as our own body: a teammate, and
						-- hiding it is right - but only on this positive evidence.
						sameTeam = true
					elseif side == nil and teamKnown then
						sameTeam = (localTeam ~= nil and body.team ~= nil and body.team == localTeam)
							or (colourSignal and body.sameColour == true)
					end
				end
			end
			if distance >= 1 and distance <= CONFIG.maxDistance and not sameTeam then
				-- With the game's markers present only a marker may call a body an
				-- enemy: an unmarked body is a teammate whose marker has not streamed,
				-- or our own model, and boxing that red is the old complaint.
				local hostile
				if body.gui == "enemy" then
					hostile = true
				elseif side == "enemy" then
					-- The appearance split says this signature is not ours.
					hostile = true
				elseif visuals.allEnemies then
					hostile = true
				elseif body.gui == nil and not guiSignal then
					-- With the game's own team number only a body that has one can be
					-- hostile, and then it differs from ours by definition. A body
					-- without a number is never called ENEMY.
					if visuals.nativeSynced then
						hostile = body.team ~= nil
					else
						hostile = teamKnown
					end
				else
					hostile = false
				end
				seen[body.model] = true
				-- Aim candidates are collected whatever the ESP colour is: the user
				-- holds a button to aim and a missing colour must not kill the aimbot.
				local toTarget = headPosition - cameraPosition
				local angle = math.deg(math.acos(math.clamp(look:Dot(toTarget.Unit), -1, 1)))
				-- Score: a target with nothing in front of it always beats one behind
				-- terrain, then the closest to the crosshair wins. A body at angle 3
				-- through a wall used to beat the enemy standing in the open.
				local blocked = 0
				if angle < CONFIG.aimAngle then
					-- Only while the user is actually aiming: this was a raycast per
					-- body per frame all match long, for a score nothing read.
					if aimActive and visuals.visible(body.model, cameraPosition, headPosition) == false then
						visuals.aimBlocked = (visuals.aimBlocked or 0) + 1
						blocked = 1000
					else
						if aimActive then visuals.aimVisible = (visuals.aimVisible or 0) + 1 end
					end
				else
					blocked = 1000
				end
				local score = angle + blocked
				-- Keep the body we already committed to. Without this the pick flips
				-- between two bodies every frame (00:29: dist 95 -> 34 -> 145 inside
				-- 300 ms) and the crosshair never settles on either one.
				if body.model == visuals.aimTarget and visuals.aimTargetAt
					and nowElapsed() - visuals.aimTargetAt < 0.8 then
					-- 2.5 deg was too small to survive a nearer body at the same angle.
					score = score - 6
				end
				if score < bestAngle then
					bestAngle, bestPoint, bestName = score, headPosition, "body"
					bestModel = body.model
				end
				if espDue then
					if hostile then enemies = enemies + 1 else unknown = unknown + 1 end
					local entry = visuals.bodyEntry(body.model)
					if entry then
						local colour = hostile and Color3.fromRGB(255, 60, 60) or Color3.fromRGB(90, 200, 255)
						-- Two unproven sides still get their own colours: the user asked
						-- for team colours, and two distinct hues say "these differ"
						-- without claiming which one is yours.
						if not hostile and side == "teamA" then colour = Color3.fromRGB(255, 190, 60) end
						if not hostile and side == "teamB" then colour = Color3.fromRGB(80, 220, 130) end
						-- Skip the write when nothing about the body changed: a pcall with
						-- six property writes per body per frame is pure heat.
						local key = (hostile and "H" or "U") .. tostring(headPart)
						if body.paintKey ~= key then
							body.paintKey = key
							pcall(function()
								entry.highlight.Adornee = body.model
								-- Highlights are the most expensive thing on screen (one stencil
								-- pass each). _G.FRONTLINES_ESP_HIGHLIGHT=false keeps the boxes
								-- and names and drops them when the frame rate matters.
								entry.highlight.Enabled = CONFIG.esp and _G.FRONTLINES_ESP_HIGHLIGHT ~= false
								entry.highlight.FillColor = colour
								entry.highlight.OutlineColor = colour
								if headPart and entry.tag.Adornee ~= headPart then
									entry.tag.Adornee = headPart
									entry.tag.Parent = headPart
								end
								entry.tag.Enabled = CONFIG.esp
								entry.nameLabel.TextColor3 = colour
							end)
							entry.nameLabel.Text = hostile and "ENEMY"
								or (side == "teamA" and "TEAM A") or (side == "teamB" and "TEAM B") or "PLAYER"
						end
						local metres = math.floor(distance / 3)
						if body.metres ~= metres then
							body.metres = metres
							entry.distanceLabel.Text = string.format("%dm", metres)
						end
						drawn = drawn + 1
					end
				end
			end
		end
	end
	if espDue then
		visuals.enemyCount = enemies
		visuals.enemyUnknown = unknown
		visuals.bodyDrawn = drawn
	end
	for model, entry in pairs(visuals.bodies) do
		local parent = nil
		pcall(function() parent = model.Parent end)
		if not seen[model] or parent == nil then
			pcall(function() entry.highlight:Destroy() end)
			pcall(function() entry.tag:Destroy() end)
			visuals.bodies[model] = nil
		end
	end

	-- Slots age out even when the stream stops and even when bodies are drawn:
	-- pruning inside PKT.track only runs when a packet arrives, so a dead stream
	-- would leave the table and the report showing old entries forever.
	local now = nowElapsed()
	-- Remember what the bodies looked like during the match: the report is built
	-- after the match ends, when every soldier_model is gone, and without this
	-- the uniform/team evidence needed to explain a filter failure is lost.
	if not visuals.bodySnapshotAt or now - visuals.bodySnapshotAt > 5 then
		visuals.bodySnapshotAt = now
		local rows = {}
		for _, body in ipairs(bodies) do
			local headPosition = body.headPosition or body.pivot
			rows[#rows + 1] = string.format("%s parts=%d pivot=%.1f,%.1f,%.1f uniform=%s dist=%.0f sig=%s gui=%s attrs=%s%s",
				tostring(body.name), body.parts, body.pivot.X, body.pivot.Y, body.pivot.Z,
				visuals.colourText(body.colour), (headPosition - cameraPosition).Magnitude,
				tostring(body.sig), tostring(body.gui), tostring(body.attrs),
				(body == localBody and " SELF") or (body.sameColour and " SAMECOLOUR") or "")
		end
		visuals.bodySnapshot = rows
		-- The same snapshot as data, not prose: TEAM SPLIT formats it, and a
		-- string row cannot tell the report which side a body was drawn as.
		local tableRows = {}
		for _, body in ipairs(bodies) do
			local headPosition = body.headPosition or body.pivot
			tableRows[#tableRows + 1] = {
				name = tostring(body.name),
				dist = headPosition and (headPosition - cameraPosition).Magnitude or 0,
				parts = body.parts or 0,
				uniform = visuals.colourText(body.colour),
				sig = tostring(body.sig2 or body.sig or "?"),
				side = (visuals.teams and body.sig2 and visuals.teams[body.sig2]) or "?",
				gui = tostring(body.gui),
				drawn = body.paintKey ~= nil,
			}
		end
		REPORT.bodyTable = tableRows
	end
	for id, slot in pairs(PKT.slots) do
		if now - slot.seen > 2 then
			PKT.slots[id] = nil
			local stale = visuals.markers[id]
			visuals.markers[id] = nil
			if stale then pcall(function() stale.part:Destroy() end) end
		end
	end
	-- Packet fallback: only when no body is replicated at all (lobby, streaming
	-- edge). With bodies present this would put ghost boxes on teammates.
	local packetSlots, packetDrawn = 0, 0
	if #bodies == 0 then
		for id, slot in pairs(PKT.slots) do
			local marker = visuals.markers[id]
			if now - slot.seen > 2 then
				PKT.slots[id] = nil
				visuals.markers[id] = nil
				if marker then pcall(function() marker.part:Destroy() end) end
			elseif slot.hits >= 2 then
				local target = Vector3.new(slot.x, slot.y, slot.z)
				local distance = (target - cameraPosition).Magnitude
				local nearSelf = (target - cameraPosition).Magnitude < 20
					or (localPosition ~= nil and (target - localPosition).Magnitude < 20)
				if not nearSelf and distance > 1 and distance <= CONFIG.maxDistance then
					packetSlots = packetSlots + 1
					local entry = visuals.marker(slot)
					if entry then
						packetDrawn = packetDrawn + 1
						pcall(function() entry.part.CFrame = CFrame.new(target) end)
						entry.label.Text = string.format("%dm", math.floor(distance / 3))
						pcall(function() entry.box.Visible = CONFIG.esp end)
						pcall(function() entry.tag.Enabled = CONFIG.esp end)
					end
					local aimPoint = target + Vector3.new(0, 2, 0)
					local aimTo = aimPoint - cameraPosition
					local angle = math.deg(math.acos(math.clamp(look:Dot(aimTo.Unit), -1, 1)))
					if angle < bestAngle then
						bestAngle, bestPoint, bestName = angle, aimPoint, "pkt" .. tostring(id)
					end
				end
			end
		end
	end
	visuals.packetSlots = packetSlots
	visuals.packetDrawn = packetDrawn
	if now - (visuals.slotLog or 0) >= 5 then
		visuals.slotLog = now
		live(string.format("ESP bodies=%d enemies=%d unknown=%d drawn=%d teamSignal=%s local=%s uniform=%s aim=%s",
			#bodies, visuals.enemyCount or 0, visuals.enemyUnknown or 0, visuals.bodyDrawn or 0, tostring(colourSignal), tostring(visuals.localBody),
			visuals.colourText(localColour), tostring(visuals.lastAim)))
		live("ESP sigs=" .. visuals.sigCensus(bodies) .. " teams=" .. tostring(visuals.teams and "split" or "none")
			.. " att=" .. visuals.attProbe()
			.. (visuals.teams and "" or (visuals.allEnemies and " allEnemies" or " (no split: _G.FRONTLINES_ESP_ALL_ENEMIES=true marks all)")))
	end

	-- Mouse input can be marked processed by the game (ADS), so also poll the
	-- button state directly: this is what actually keeps the aim on RMB hold.
	local aimHeld = visuals.aiming
	local okPressed, pressed = pcall(function()
		return game:GetService("UserInputService"):IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	end)
	if okPressed then
		if pressed ~= visuals.polled then
			visuals.polled = pressed
			live("AIM mouse " .. (pressed and "down" or "up"))
		end
		-- InputEnded can be swallowed (alt-tab, focus loss), and a stale hold flag
		-- would leave the camera Scriptable with no way back. The polled button is
		-- the truth: 250 ms of "up" clears it.
		if not pressed then
			visuals.aimUpAt = visuals.aimUpAt or nowElapsed()
			if nowElapsed() - visuals.aimUpAt > 0.25 then visuals.aiming = false end
		else
			visuals.aimUpAt = nil
		end
		aimHeld = aimHeld or pressed
	end
	-- Last-resort repair if the restore flag was ever lost: we are the only code
	-- that sets Scriptable here, so a Scriptable camera with no flag is ours.
	if visuals.everTookOver and not visuals.previousCameraType
		and visuals.lastTakeoverAt and nowElapsed() - visuals.lastTakeoverAt < 2 then
		pcall(function()
			if camera.CameraType == Enum.CameraType.Scriptable then camera.CameraType = Enum.CameraType.Custom end
		end)
	end
	-- The measured-turn window is per hold, not per session: without this the
	-- first frame after a pause would count the turn the player made while not
	-- aiming, and the report would credit the aim with it.
	if not aimHeld then
		if visuals.aimHoldStart then
			-- Clear first: a write that yields (or throws) here used to leave the
			-- hold open and log the same hold end twice, 10 ms apart (11:56 log).
			local holdFor = nowElapsed() - visuals.aimHoldStart
			local askedTotal = visuals.aimAskTotal or 0
			local appliedTotal = visuals.aimAppliedTotal or 0
			visuals.aimHoldStart, visuals.aimLogAt, visuals.aimAskTotal, visuals.aimAppliedTotal = nil, nil, 0, 0
			visuals.aimLog(string.format("hold end %.2fs askedTotal=%.0f appliedTotal=%.1f writes=%d takeovers=%d mode=%s",
				holdFor, askedTotal, appliedTotal,
				visuals.camWrites or 0, visuals.takeovers or 0, tostring(visuals.mouseMode)))
		end
		visuals.aimPrevYaw, visuals.aimAskSum, visuals.aimAskSigned, visuals.aimApplied, visuals.aimFrameCount = nil, 0, 0, 0, 0
		visuals.aimTarget = nil
		visuals.wantCamera = nil
	end

	if CONFIG.aimbot and aimHeld and bestPoint then
		visuals.aimStartedAt = os.clock()
		-- Turn the game's own view, not just the camera object: Frontlines runs a
		-- Custom camera driven by mouse delta, so a Camera.CFrame write is
		-- recomputed from the game's own angles each frame and the aim looks dead.
		-- mousemoverel() feeds the same input path the game already reads.
		local yaw, pitch, viewport
		local function atan2(y, x)
			if math.atan2 then return math.atan2(y, x) end
			return math.atan(y, x)
		end
		local delta = bestPoint - cameraPosition
		local unit = delta.Unit
		local targetYaw = atan2(-unit.X, -unit.Z)
		local targetPitch = math.asin(math.clamp(unit.Y, -1, 1))
		local lookYaw = atan2(-look.X, -look.Z)
		local lookPitch = math.asin(math.clamp(look.Y, -1, 1))
		yaw = math.deg(targetYaw - lookYaw)
		if yaw > 180 then yaw = yaw - 360 elseif yaw < -180 then yaw = yaw + 360 end
		pitch = math.deg(targetPitch - lookPitch)
		viewport = camera.ViewportSize
		-- Camera.FieldOfView is vertical, so yaw needs the horizontal FOV or it
		-- under-rotates by the aspect ratio and the aim crawls sideways.
		local width = (viewport and viewport.X) or 1280
		local height = (viewport and viewport.Y) or 720
		local verticalFov = math.max(camera.FieldOfView or 70, 1)
		local aspect = width / math.max(height, 1)
		local horizontalFov = math.deg(2 * math.atan(math.tan(math.rad(verticalFov / 2)) * aspect))
		local pixelsPerDegreeYaw = width / math.max(horizontalFov, 1)
		local pixelsPerDegreePitch = height / verticalFov
		-- Learned from the measured turn, never assumed: the game turns raw mouse
		-- delta into degrees at its own sensitivity, so one pixel is not 1/FOV.
		local gain = CONFIG.aimSmooth * (CONFIG.aimSensitivity or 1) * (visuals.aimGainTrim or 1)
		local dx = -yaw * pixelsPerDegreeYaw * gain
		local dy = -pitch * pixelsPerDegreePitch * gain
		-- A big snap is sent in chunks: an over-large delta either overshoots the
		-- target or gets discarded by the game, and both look like a dead aimbot.
		local limit = CONFIG.aimMaxPixel or 60
		if dx > limit then dx = limit elseif dx < -limit then dx = -limit end
		if dy > limit then dy = limit elseif dy < -limit then dy = -limit end
		-- Measure the turn we actually got against the turn we asked for. A
		-- mousemoverel that no-ops while the camera drifts for other reasons
		-- (player mouse, recoil, smoothing) still passes a "did the camera move"
		-- test, which is exactly how "the aimbot does nothing" hides. Comparing
		-- applied yaw against requested yaw over a window catches that.
		if visuals.aimPrevYaw then
			local applied = math.deg(lookYaw - visuals.aimPrevYaw)
			if applied > 180 then applied = applied - 360 elseif applied < -180 then applied = applied + 360 end
			visuals.aimApplied = (visuals.aimApplied or 0) + applied
			visuals.aimAppliedTotal = (visuals.aimAppliedTotal or 0) + applied
		end
		visuals.aimPrevYaw = lookYaw
		visuals.aimAskSum = (visuals.aimAskSum or 0) + math.abs(yaw)
		visuals.aimAskSigned = (visuals.aimAskSigned or 0) + yaw
		visuals.aimAskTotal = (visuals.aimAskTotal or 0) + math.abs(yaw)
		visuals.aimFrameCount = (visuals.aimFrameCount or 0) + 1
		if visuals.aimFrameCount >= 12 then
			local asked = visuals.aimAskSum or 0
			local askedSigned = visuals.aimAskSigned or 0
			local applied = visuals.aimApplied or 0
			local appliedAbs = math.abs(applied)
			if asked > 4 then
				-- 20:58 asked 54.1deg and got 8.3: that is the game's sensitivity,
				-- not a dead input. The 00:29 build then re-tuned hard on every
				-- window and the gain flipped 1.00 -> 4.50 -> 2.25 -> 1.12 -> 4.56
				-- -> 6.28 -> 2.41 -> 1.21 while the error never fell below 6deg.
				-- The camera smooths its rotation, so every short window reports
				-- less turn than we asked for and a hard re-tune chases that noise.
				-- Trim slowly, and only inside 0.2x..3x: the mouse path already
				-- turns the view, it needs a nudge, not a multiplier hunt.
				if appliedAbs > 0.6 and (applied * askedSigned) > 0 then
					local before = visuals.aimGainTrim or 1
					local ratio = asked / appliedAbs
					local trim = before
					if ratio > 1.4 then
						trim = math.min(before * 1.35, 3)
					elseif ratio < 0.7 then
						trim = math.max(before * 0.75, 0.2)
					end
					visuals.aimGainTrim = trim
					visuals.mouseGain = trim
					visuals.mouseDead = false
					if math.abs(trim - before) > 0.03 then
						visuals.aimLog(string.format("aim trim %.2f -> %.2f (asked=%.1f applied=%.1f over %d frames)",
							before, trim, asked, applied, visuals.aimFrameCount))
					end
				elseif appliedAbs <= 0.6 and asked > 12 then
					if visuals.mouseMode ~= "unlock" then
					-- First failure: the cursor is locked (MouseBehavior=LockCenter), so
					-- try the same call with the cursor unlocked before giving up on the
					-- real input path - only that path moves the weapon's aim too.
					visuals.aimLog("mousemoverel no-op with the cursor locked - retrying unlocked")
					visuals.mouseMode = "unlock"
					live("AIM mousemoverel no-op with the cursor locked - retrying unlocked (this moves the game's own aim, so shots follow)")
					elseif not visuals.mouseDead then
						visuals.aimLog(string.format("mousemoverel dead even unlocked: asked=%.1f applied=%.1f over %d frames - camera only",
							asked, applied, visuals.aimFrameCount))
						visuals.mouseDead = true
						-- Never latch for the whole session: a stutter or a spin can fail
						-- one window, so try the real input path again later.
						visuals.mouseRetryAt = nowElapsed() + 10
						live("AIM mousemoverel is not turning the view even unlocked - camera CFrame only (view only, shots keep the game's aim)")
					end
				end
			end
			visuals.aimAskSum, visuals.aimAskSigned, visuals.aimApplied, visuals.aimFrameCount = 0, 0, 0, 0
		end
		if visuals.mouseDead and not visuals.previousCameraType
			and visuals.mouseRetryAt and nowElapsed() > visuals.mouseRetryAt then
			visuals.mouseDead = false
			visuals.mouseRetryAt = nil
			visuals.aimAskSum, visuals.aimAskSigned, visuals.aimApplied, visuals.aimFrameCount = 0, 0, 0, 0
			live("AIM retrying mousemoverel")
		end
		-- Silent aim rewrites the bullet at spawn, so the shot follows the target
		-- even when the view does not turn. Fighting the game's camera for a turn
		-- the shot does not need is what made the picture spin.
		local silent = visuals.installSilent() and CONFIG.silentAim ~= false and CONFIG.moveView ~= true
		local useMouse = type(mousemoverel) == "function" and not visuals.mouseDead
			and _G.FRONTLINES_AIM_MOUSE ~= false and not silent
		local moved = false
		if useMouse and (math.abs(dx) > 0.05 or math.abs(dy) > 0.05) then
			if visuals.mouseMode == "unlock" then
				if (visuals.setMouseBehaviour("Default")) then visuals.mouseUnlocked = true end
			end
			moved = pcall(mousemoverel, dx, dy)
			if visuals.mouseUnlocked then
				visuals.mouseUnlocked = false
				visuals.setMouseBehaviour("LockCenter")
			end
		end
		if not moved and not silent then
			visuals.takeCamera(camera, localPosition)
			-- Hand the target to the PreRender write instead of writing here: the
			-- game's camera runs later in the frame than priority Last, so a write
			-- from this callback is always replaced before it is drawn.
			visuals.wantCamera = { position = cameraPosition, point = bestPoint, smooth = CONFIG.aimSmooth, snap = true }
			-- No write here: this callback runs at priority Last, before PreRender,
			-- and only the PreRender write is drawn. Writing in both was two camera
			-- assignments a frame for one visible result - half of the 300/s that
			-- made the aim feel heavy. Keep this only as the fallback when the
			-- PreRender binding did not install.
			if not visuals.preRenderBound then visuals.applyCamera() end
			visuals.lastAimAt = nowElapsed()
		end
		visuals.hits = visuals.hits + 1
		if visuals.aimStartedAt then
			REPORT.costAdd("aim", (os.clock() - visuals.aimStartedAt) * 1000)
			visuals.aimStartedAt = nil
		end
		local targetName = tostring(bestName or "body")
		local targetDistance = (bestPoint - cameraPosition).Magnitude
		visuals.aimDistance = targetDistance
		-- Keep the body we committed to. The anti-flip bias below has read
		-- visuals.aimTarget since 00:29, but nothing ever assigned it, so the pick
		-- still flipped between bodies (11:56 log: dist 95 -> 34 inside 200 ms)
		-- and the crosshair never settled. Assign it here, where the aim commits.
		visuals.aimTarget = bestModel
		visuals.aimTargetAt = nowElapsed()
		visuals.aimAngleNow = bestAngle
		visuals.aimPixels = { dx, dy }
		if not visuals.aimHoldStart then
			visuals.aimHoldStart = nowElapsed()
			visuals.aimLog(string.format("hold start tgt=%s dist=%.0f writes=%d mode=%s", targetName, targetDistance, visuals.camWrites or 0, tostring(visuals.mouseMode)))
		end
		-- 5 Hz: enough to see the aim converge or stall, small enough to read.
		if not visuals.aimLogAt or nowElapsed() - visuals.aimLogAt > 0.2 then
			visuals.aimLogAt = nowElapsed()
			visuals.aimLog(string.format("aim tgt=%s dist=%.0f ang=%.1f asked=%.1f,%.1f mode=%s moved=%s cam=%s writes=%d err=%s dead=%s gain=%.2f esp=%dE/%dU skip=%d",
				targetName, targetDistance, bestAngle, yaw, pitch,
				(moved and "mouse") or (silent and "silent") or "camera", tostring(moved),
				visuals.previousCameraType and "held" or "none", visuals.camWrites or 0,
				visuals.writeErrorLast and string.format("%.1f", visuals.writeErrorLast) or "?",
				tostring(visuals.mouseDead), visuals.mouseGain or 1,
				visuals.enemyCount or 0, visuals.enemyUnknown or 0, visuals.camSkipped or 0))
			-- 5 Hz is enough to see convergence and cheap enough to keep: the
			-- timeline below is the difference between "the aim is off" and
			-- "the aim got there but the shot still missed".
			pcall(REPORT.aimSample, bestAngle, targetDistance, targetName,
				(moved and "mouse") or (silent and "silent") or "camera", moved)
		end
		if visuals.lastAim ~= targetName then
			visuals.lastAim = targetName
			live(string.format("AIM lock %s dist=%.0f", targetName, targetDistance))
			visuals.aimLog(string.format("lock %s dist=%.0f ang=%.1f", targetName, targetDistance, bestAngle))
		end
	end
	if visuals.previousCameraType then
		-- A single frame without a target (body behind you, one scan gap) must not
		-- drop the camera and snap the view back mid-fight, so hold it briefly.
		local keep = CONFIG.aimbot and aimHeld
			and (bestPoint ~= nil or (visuals.lastAimAt and nowElapsed() - visuals.lastAimAt < 0.3))
		if not keep then pcall(visuals.releaseCamera, camera) end
	end
end

local function startVisuals()
	-- Read once: the game gives no team signal at all, so the user has to be able
	-- to say "this match is free-for-all" without editing the script.
	visuals.allEnemies = _G.FRONTLINES_ESP_ALL_ENEMIES == true
	-- The census prints every signature, so a user whose uniform split did not
	-- form can name their own team's signature and get real colours next run.
	visuals.teamOverride = type(_G.FRONTLINES_ESP_TEAM_SIG) == "string"
		and string.lower(_G.FRONTLINES_ESP_TEAM_SIG) or nil
	pcall(visuals.probeTeamEnum)
	pcall(visuals.probeGameGlobals)
	pcall(visuals.guiProbe)
	pcall(visuals.aimBanner)
	visuals.gui = buildOverlay()
	if visuals.allEnemies then
		live("ESP all bodies will be drawn as ENEMY (_G.FRONTLINES_ESP_ALL_ENEMIES)")
	end
	if visuals.teamOverride then
		live("ESP team signature override: " .. visuals.teamOverride .. " (drawn friendly)")
	end
	if visuals.gui then
		live("esp=on")
	else
		live("esp=off (could not create the overlay)")
	end

	local okRun, runService = pcall(function() return game:GetService("RunService") end)
	if okRun and runService then
		local function tick()
			TRACE.ticks = (TRACE.ticks or 0) + 1
			-- Timed phases: "the script is laggy" needs a number, and this is the
			-- only place that can attribute the frame to ESP, trace and disk.
			local started = os.clock()
			local ok, err = pcall(updateVisuals)
			REPORT.costAdd("visuals", (os.clock() - started) * 1000)
			if not ok then
				visuals.error = tostring(err)
				-- Any throw after a takeover would otherwise freeze the camera for the
				-- rest of the session.
				pcall(function() visuals.releaseCamera(workspace.CurrentCamera) end)
			end
			started = os.clock()
			local okTrace, traceError = pcall(traceLocal)
			REPORT.costAdd("trace", (os.clock() - started) * 1000)
			if not okTrace then live("trace failed: " .. tostring(traceError)) end
			started = os.clock()
			flushLive()
			REPORT.costAdd("flush", (os.clock() - started) * 1000)
		end
		visuals.tick = tick
		pcall(function()
			-- Last priority: the game's camera module and its own aim/ADS code both
			-- run at Camera priority, and a write before them is never rendered.
			runService:BindToRenderStep("FrontlinesDumpAim", Enum.RenderPriority.Last.Value, tick)
			visuals.bound = true
		end)
		-- The client packs its own aim (`globals.fpv_sol_dir`) into the soldier
		-- state it sends (fpv_sol_state: c_prep_net_msg(combat_net_msg_state,
		-- SET_SOLDIER_STATE, pack_sol_state(...))), and that pack is driven by the
		-- client's per-frame update, not by what the frame renders. So the aim is
		-- written in every phase a sampler can read: simulation (Heartbeat), the
		-- first render step, and PreRender (last write before the frame is drawn).
		-- CameraType is Scriptable while aiming, so nothing else writes it back.
		-- The 20:58 run wrote the camera in three phases (sim, first render step,
		-- PreRender) every frame: 3000+ writes and the same 0.0deg error in every
		-- sample. PreRender is the last write of the frame and the only one that is
		-- drawn, so the other two were stutter for nothing.
		-- _G.FRONTLINES_AIM_PHASES=true brings them back for a run that needs them.
		if _G.FRONTLINES_AIM_PHASES == true then
		pcall(function()
			visuals.simConnection = runService.PostSimulation:Connect(function() pcall(visuals.applyCamera) end)
			visuals.phases = (visuals.phases or "") .. "+sim"
		end)
		pcall(function()
			runService:BindToRenderStep("FrontlinesDumpAimEarly", Enum.RenderPriority.First.Value,
				function() pcall(visuals.applyCamera) end)
			visuals.earlyBound = true
			visuals.phases = (visuals.phases or "") .. "+first"
		end)
		end
		-- PreRender runs after every render step, including the game camera's, so
		-- the aim write is re-applied there and is the last write of the frame.
		if _G.FRONTLINES_AIM_PRERENDER == false then
			live("AIM PreRender write disabled by _G.FRONTLINES_AIM_PRERENDER")
		else
		pcall(function()
			visuals.preRender = runService.PreRender:Connect(function()
				local okWrite = pcall(visuals.applyCamera)
				if okWrite then visuals.preRenderWrites = (visuals.preRenderWrites or 0) + 1 end
			end)
			visuals.preRenderBound = true
			visuals.phases = (visuals.phases or "") .. "+pre"
		end)
		end
		if not visuals.bound then
			pcall(function()
				visuals.connection = runService.RenderStepped:Connect(tick)
			end)
		end
	end
	if not visuals.connection and not visuals.bound then
		live("esp=on (no render step; updating once per second)")
	end

	local okInput, inputService = pcall(function() return game:GetService("UserInputService") end)
	if okInput and inputService then
		local function inputName(input)
			local okKey, key = pcall(function() return input.KeyCode.Name end)
			if okKey and key and key ~= "Unknown" then return key end
			local okType, inputType = pcall(function() return input.UserInputType.Name end)
			if okType and inputType then return inputType end
			return nil
		end
		-- Each connection gets its own pcall: one failing signal must not stop
		-- InputEnded from installing, or the aim would latch on.
		local function connect(signal, handler)
			if not signal then return end
			pcall(function() inputConnections[#inputConnections + 1] = signal:Connect(handler) end)
		end
		connect(inputService.InputBegan, function(input, processed)
			-- processed is true while the game is ADS on RMB; do not skip it.
			local name = inputName(input)
			local aimKey = tostring(_G.FRONTLINES_AIM_KEY or CONFIG.aimKey)
			if name == aimKey and not visuals.aiming then
				visuals.aiming = true
				live("AIM hold on")
			end
			if name then
				TRACE.keys[#TRACE.keys + 1] = string.format("%.3fs %s down", nowElapsed(), name)
				if #TRACE.keys > 800 then table.remove(TRACE.keys, 1) end
				live("KEY " .. name .. " down")
			end
		end)
		connect(inputService.InputChanged, function(input)
			local okType, inputType = pcall(function() return input.UserInputType.Name end)
			if okType and inputType == "MouseMovement" then
				local okDelta, delta = pcall(function() return input.Delta end)
				if okDelta and delta then
					local dx, dy = xyz(delta)
					TRACE.mouseX = TRACE.mouseX + dx
					TRACE.mouseY = TRACE.mouseY + dy
				end
			end
		end)
		connect(inputService.InputEnded, function(input)
			local name = inputName(input)
			local aimKey = tostring(_G.FRONTLINES_AIM_KEY or CONFIG.aimKey)
			if name == aimKey and visuals.aiming then
				visuals.aiming = false
				live("AIM hold off")
			end
			if name then
				TRACE.keys[#TRACE.keys + 1] = string.format("%.3fs %s up", nowElapsed(), name)
				if #TRACE.keys > 800 then table.remove(TRACE.keys, 1) end
				live("KEY " .. name .. " up")
			end
		end)
		-- Focus loss swallows the mouse-up event, so treat it as a release.
		pcall(function()
			visuals.focusConnection = inputService.WindowFocusReleased:Connect(function()
				visuals.aiming = false
				visuals.aimUpAt = nil
				pcall(function() visuals.releaseCamera(workspace.CurrentCamera) end)
			end)
		end)
	end
end

local function stopVisuals()
	pcall(function() visuals.releaseCamera(workspace.CurrentCamera) end)
	if visuals.bound then
		local okRun, runService = pcall(function() return game:GetService("RunService") end)
		if okRun and runService then pcall(function() runService:UnbindFromRenderStep("FrontlinesDumpAim") end) end
		visuals.bound = false
	end
	if visuals.preRender then
		pcall(function() visuals.preRender:Disconnect() end)
		visuals.preRender = nil
	end
	if visuals.simConnection then
		pcall(function() visuals.simConnection:Disconnect() end)
		visuals.simConnection = nil
	end
	if visuals.earlyBound then
		local okEarly, earlyRun = pcall(function() return game:GetService("RunService") end)
		if okEarly and earlyRun then
			pcall(function() earlyRun:UnbindFromRenderStep("FrontlinesDumpAimEarly") end)
		end
		visuals.earlyBound = false
	end
	if visuals.focusConnection then
		pcall(function() visuals.focusConnection:Disconnect() end)
		visuals.focusConnection = nil
	end
	if visuals.connection then
		pcall(function() visuals.connection:Disconnect() end)
		visuals.connection = nil
	end
	if visuals.gui then
		pcall(function() visuals.gui:Destroy() end)
		visuals.gui = nil
	end
	visuals.markers = {}
	for _, entry in pairs(visuals.bodies) do
		pcall(function() entry.highlight:Destroy() end)
		pcall(function() entry.tag:Destroy() end)
	end
	visuals.bodies = {}
	if visuals.folder then
		pcall(function() visuals.folder:Destroy() end)
		visuals.folder = nil
	end
	visuals.fov = nil
end

--===========================================================================
-- RUN
--===========================================================================
local stopped = false
local function stop()
	if stopped then return end
	stopped = true
	captureRunning = false
	pcall(DIRECT.stop, "unloaded")
	pcall(DEEP.stop)
	restoreMetatable()
	for _, connection in ipairs(incomingConnections) do pcall(function() connection:Disconnect() end) end
	incomingConnections = {}
	for _, connection in ipairs(inputConnections) do pcall(function() connection:Disconnect() end) end
	inputConnections = {}
	for _, connection in ipairs(weaponConnections) do pcall(function() connection:Disconnect() end) end
	weaponConnections = {}
	for _, connection in ipairs(EV.connections) do pcall(function() connection:Disconnect() end) end
	EV.connections = {}
	stopVisuals()
	currentWeapon = nil
end

_G.FrontlinesDeepDump = { Stop = stop }

-- Put the panel up first, before anything that can fail, so it is visible even
-- if a later step throws.
NOTICE.instance = buildNotice()
if not NOTICE.instance then
	local screenFailure = noticeInfo
	NOTICE.instance = buildBillboard()
	if NOTICE.instance then
		NOTICE.billboard = true
		noticeInfo = "on your character (billboard)"
	else
		noticeInfo = screenFailure .. " / " .. noticeInfo
	end
end
setNotice("● STARTING  installing hooks", "hooks=" .. hookStatus)
print("[Frontlines Dump] notice: " .. noticeInfo)
startVisuals()

-- One broken step must not kill the whole dump, and it must say so.
local function step(name, fn)
	local ok, err = pcall(fn)
	if not ok then
		warnLine("[Frontlines Dump] " .. name .. " failed: " .. tostring(err))
		live(name .. " failed: " .. tostring(err))
		return false
	end
	return true
end

local installed = installHooks()
if not installed then
	if _G.FRONTLINES_DUMP_HOOKS == true then
		warnLine("[Frontlines Dump] hooks: " .. hookStatus .. " - traffic may be incomplete")
	else
		live("hooks=off by design (metamethod hooks can trip the 267 tick-desync kick)")
	end
end

step("collectRemotes", collectRemotes)
step("connectInput", connectInput)
step("watchWeapon", watchWeapon)
step("deepStart", DEEP.start)

setNotice("● LOGGING  waiting for spawn", "hooks=" .. hookStatus)
logHeader()
live("notice=" .. noticeInfo)

print("[Frontlines Dump] files=" .. fileStatus)
if REPORT_PATH then
	print("[Frontlines Dump] report: " .. diskPath(REPORT_PATH))
	print("[Frontlines Dump] live log: " .. diskPath(LIVE_PATH))
else
	warnLine("[Frontlines Dump] this executor has no writable file API - the full report will be printed here at the end")
end

if _G.FRONTLINES_DUMP_NOWAIT ~= true then
	local waited = 0
	local spawned = false
	while waited < 90 do
		if localAlive() then
			spawned = true
			break
		end
		if waited % 5 == 0 then
			local message = string.format("waiting for a spawn (%ds) - be alive in a match; passive capture only, no hooks", waited)
			print("[Frontlines Dump] " .. message)
			live(message)
			setNotice("● LOGGING  waiting for spawn", string.format("%ds - alive in a match", waited))
		end
		task.wait(1)
		waited = waited + 1
	end
	local message = spawned and string.format("alive after %ds", waited)
		or string.format("still dead after %ds - starting anyway", waited)
	print("[Frontlines Dump] " .. message)
	live(message)
end

TRACE.windowStarted = true
TRACE.windowStart = nowElapsed()
step("startDirectCalls", DIRECT.start)

print("[Frontlines Dump] FIRE 3-5 SHOTS NOW, then reload once if you can")
print(string.format("[Frontlines Dump] dumping for %d seconds...", DURATION))

for second = 1, DURATION do
	task.wait(1)
	local okSample, sampleError = pcall(sample)
	if not okSample then live("sample failed: " .. tostring(sampleError)) end
	pcall(watchCombat)
	-- Deferred packet work: format/decode/stream batches of the queue we built
	-- inside the network callback, in a few ms per second instead of per packet.
	pcall(PKT.drain, 400)
	-- v4.0: one controlled click test (it fires the gun on purpose), then the
	-- anatomy/team/aim pass at 60% of the run. Both are one-shot and both catch
	-- their own errors, so a game quirk cannot cost the whole dump.
	if second >= 3 and second <= 15 then pcall(REPORT.DEEPER.clickTest) end
	if REPORT.DEEPER.wantCollect(second) then pcall(REPORT.DEEPER.collect) end
	if not visuals.bound and not visuals.connection then pcall(updateVisuals) end
	-- Safety net: one guaranteed trace per second even if the render binding
	-- silently fails on this executor.
	local okTrace, traceError = pcall(traceLocal)
	if not okTrace then live("trace failed: " .. tostring(traceError)) end
	if second % 5 == 0 then
		live("VIS " .. visualState())
		live(DIRECT.statusText())
	end
	if second % 10 == 0 then
		-- Late-created remotes (weapons, match state) only show up on a re-sweep.
		local before = #remoteList
		pcall(collectRemotes, true)
		if #remoteList > before then
			live(string.format("re-sweep found %d new remotes", #remoteList - before))
		end
	end
	NOTICE.blink = NOTICE.blink + 1
	-- Some anti-cheats strip foreign GUIs out of PlayerGui; put it back.
	if NOTICE.instance and not NOTICE.instance.gui.Parent then
		if NOTICE.billboard then
			local character = LocalPlayer.Character
			local head = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
			if head then
				pcall(function()
					NOTICE.instance.gui.Adornee = head
					NOTICE.instance.gui.Parent = head
				end)
			end
		elseif NOTICE.parent then
			if pcall(function() NOTICE.instance.gui.Parent = NOTICE.parent.value end) then
				live("NOTICE.instance remounted on " .. NOTICE.parent.name)
			elseif NOTICE.rebuilds < 3 then
				NOTICE.rebuilds = NOTICE.rebuilds + 1
				if NOTICE.rebuilds >= 2 then
					-- Stripped twice: stop fighting PlayerGui, use the 3D billboard.
					NOTICE.instance = buildBillboard()
					NOTICE.billboard = NOTICE.instance ~= nil
				else
					NOTICE.instance = buildNotice()
				end
				live("NOTICE.instance rebuilt " .. noticeInfo)
			end
		end
	end
	setNotice(
		string.format("%s LOGGING  %ds / %ds", (NOTICE.blink % 2 == 1) and "●" or "○", second, DURATION),
		string.format("calls %d   shots %d   in %d   clicks %d", callTotal, shotTotal, incomingTotal, clickTotal))
	if second % 5 == 0 or second == 1 then
		print(string.format("[Frontlines Dump] %d/%ds calls=%d shots=%d incoming=%d clicks=%d",
			second, DURATION, callTotal, shotTotal, incomingTotal, clickTotal))
	end
	flushLive()
end

TRACE.serverEnd = serverNow()
finalizeHookStatus()
DIRECT.stop()
pcall(PKT.drain, 1000000)
-- Before stop(): the deep pass still wants the log/error connections, and it
-- writes its own capped files under frontlines/dumps/scripts_<timestamp>/.
-- Before deepFinish: it stops the log connection the source hunt does not use.
step("deeperFinish", REPORT.DEEPER.finish)
step("deepFinish", DEEP.finish)
stop()
flushLive(true)

live("hooks=" .. hookStatus)
live(string.format("done: %d calls, %d shots, %d incoming, %d clicks",
	callTotal, shotTotal, incomingTotal, clickTotal))
live("report=" .. tostring(REPORT_PATH or "console only"))
flushLive(true) -- seal the log first, so the report is the last file write
setNotice("● SAVING REPORT", string.format("calls %d   shots %d   in %d", callTotal, shotTotal, incomingTotal))

if (string.find(hookStatus, "namecall=on", 1, true) and namecallSelfTest ~= "passed")
	or (string.find(hookStatus, "index=on", 1, true) and indexSelfTest ~= "passed") then
	warnLine("[Frontlines Dump] one or both hooks never ran - see HOOK DIAGNOSTICS in the report")
	live("WARNING: a hook never ran - see HOOK DIAGNOSTICS")
end

pcall(visuals.aimLog, "dump end")
pcall(visuals.flushAim, true)
-- Seal the log after the last live() line (including the hook warning), and
-- before the report overwrites nothing.
pcall(PKT.drain, 1000000)
flushLive(true)
flushPackets(true)
local okReport, reportOrError = pcall(buildReport)
local report = okReport and reportOrError or nil
if not report then
	local reportError = tostring(reportOrError)
	live("REPORT BUILD FAILED: " .. reportError)
	warnLine("[Frontlines Dump] report build failed: " .. reportError)
	-- Still produce a file: the whole run is in liveLines, and a run with no
	-- report is exactly what 00:29 ended with.
	local okFallback, fallback = pcall(REPORT.fallbackReport, reportError)
	if okFallback and type(fallback) == "string" then
		report = fallback
		live("REPORT FALLBACK: live log embedded in the report file")
	end
	flushLive(true)
end
-- Rewrite the live log from memory once: whatever an interrupted or re-entrant
-- append did during the run, the saved file is ordered and duplicate-free.
pcall(REPORT.sealLiveLog)
flushPackets(true)
if PACKET_PATH and PACKET_IO.writes > 0 then
	print(string.format("[Frontlines Dump] PACKET CAPTURE: %s (%d batches, %d bytes, %d dropped)",
		diskPath(PACKET_PATH), PACKET_IO.writes, PACKET_IO.bytes, PACKET_IO.dropped))
elseif PACKET_PATH and #packetLines > 0 and writeFile(PACKET_PATH, table.concat(packetLines, "\n") .. "\n") then
	print("[Frontlines Dump] PACKET CAPTURE: " .. diskPath(PACKET_PATH) .. " (" .. tostring(#packetLines) .. " packets, sample only - no appendfile)")
end
if report then
	DEEP.saveReport(report)
end
flushLive(true)
if not report then
	live("WARNING: report build failed - the error is in the console")
	flushLive(true)
	print(tostring(reportOrError))
end
print(string.format("[Frontlines Dump] done: %d calls, %d shots, %d incoming, %d clicks",
	callTotal, shotTotal, incomingTotal, clickTotal))
local directDigest = DIRECT.digest()
if type(setclipboard) == "function" and directDigest then
	pcall(setclipboard, directDigest)
	print("[Frontlines Dump] DIRECT CALLS digest copied to clipboard")
elseif type(setclipboard) == "function" and #shotLines > 0 then
	local first = math.max(1, #shotLines - 14)
	local clip = {}
	for index = first, #shotLines do clip[#clip + 1] = shotLines[index] end
	pcall(setclipboard, table.concat(clip, "\n"))
	print("[Frontlines Dump] last shot-like calls copied to clipboard")
end

-- v4.0: the verdict is the one block to read after the run. Print it and put
-- it on the clipboard, so it can be pasted without opening the report.
local deepDigest = REPORT.DEEPER.digest()
if deepDigest then
	print(deepDigest)
	if type(setclipboard) == "function" then
		pcall(setclipboard, deepDigest)
		print("[Frontlines Dump] FINAL VERDICT copied to clipboard")
	end
end
setNotice("● DUMP SAVED", string.format("calls %d   shots %d   in %d", callTotal, shotTotal, incomingTotal),
	Color3.fromRGB(120, 235, 160))
if NOTICE.instance then
	pcall(function() NOTICE.instance.file.Text = REPORT_PATH end)
	for _ = 1, 5 do task.wait(1) end
	pcall(function() NOTICE.instance.gui:Destroy() end)
	NOTICE.instance = nil
end
