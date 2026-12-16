# FRONTLINES

Deep dumper for [FRONTLINES](https://www.roblox.com/games/5938036553/FRONTLINES)
(place `5938036553`, by MAXIMILLIAN). Frontlines is a 7v7 CoD-like FPS with an
anti-cheat layer, so the dumper is built to answer the first question before any
script is written: **where does a shot actually go?**

## The hub (menu)

`scripts/frontlines_hub.lua` is the daily driver, and the menu is called
**Voodo Frontlines**: a Voodoo 1.10.0 menu with ESP on the real soldier models,
the aim, movement features and a button that runs the dumper. It loads the
library that sits in this repo (`voodoo/scripts/Voodoo.lua`), published to
WiZClientDev/WizInjector, with the jsDelivr copy and the older VoodoRobloxStuff
copy as fallbacks.

Published one-paste loader (WizInjector, `frontlines/scripts/`):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/frontlines/scripts/frontlines_loader.lua"))()
```

`scripts/frontlines_loader.lua` downloads the library, starts it, then downloads
and runs the hub. Set `getgenv().Voodoo` first and the loader skips the library
download. The hub also loads the library itself, so it runs alone too.

Every call follows that library's README: `Library:Window`, `Window:Tab`,
`Tab:Section`, then `Toggle`, `Slider`, `Dropdown`, `Input`, `ColorPicker`,
`Button`, `Label` and `Paragraph` on the section. Each call is guarded. A
missing method is printed as `[voodo] ...` and listed in About as a build note,
so the menu still builds instead of stopping on one empty page. The window opens
on the Aim tab, never on an empty one, and the built-in Settings tab is off.

- Visuals: ESP, team check, marker teams, free-for-all switch, team signature
  box, colours, 2D box, snap line, the player name from the game's marker
- Aim: hold right mouse; cone, smooth, part, wall check, max distance; rapid
  fire; no spread; no recoil
- Movement: speed, fly, bunnyhop, spin, freecam (view only)
- Dump: file path, run/stop, quiet log, copy signature, feature probe

## v1.1: what the in-game probes proved

The 23:29 to 23:33 probes in place 5938036553 answered the feature list on the
real game:

- **Clicks fire the gun.** One click is one round: the HUD magazine went 30 to
  29. Ten clicks 50 ms apart fired all ten (30 to 19), so **Rapid fire** uses a
  50 ms click loop. The game reloads by itself when the magazine is empty.
- **The body is locked.** A CFrame write (+8 studs), a per-frame velocity write
  and `Humanoid:Move` were all reverted in the same frame. WalkSpeed stays where
  it is set. The v1.3 run showed that the real body is the `soldier_model` with
  `fpv_humanoid` and that a velocity write on its root every frame does move it
  (see v1.3). **Freecam** gives the view without the body.
- **The camera holds when it is written every frame.** A forced look stayed at
  0 degrees of error while a render step wrote it, so **Aimbot** moves the view.
  Silent aim and the spread/recoil tables live in the Actor and only work where
  the agent line says `on`.
- **The markers carry names.** A `friendly_marker` holds
  `name_label=AllaryNathan`, so ESP shows the real player name.
- **The executor has Drawing**, so the box and snap line can be drawn in screen
  space. The toggles are there; I did not capture a screenshot of them, so check
  them in a match. The Highlight and the tag work without Drawing.
- **The client's own code is readable.** `decompile` returns the systems under
  `frontlines_client_actor`. The fire rate is
  `globals.fpv_sol_equipment.curr_equipment.fire_params.rpm`
  (`systems.control.fpv_sol_control`: MANUAL fires per trigger, AUTO fires while
  held, and the third cycle mode waits `60 / rpm` seconds between shots). Spread
  is `globals.fpv_sol_spread.spread`, read at bullet
  spawn (`fpv_sol_firearm_bullet`). Recoil is `globals.fpv_sol_recoil`, filled
  from each gun's `recoil_params` (`fpv_sol_recoil_anim`). Movement is
  `globals.fpv_sol_movement` (`soldier_movement`). These are plain tables in the
  Actor's VM: `debug.getupvalue` is absent and `getscriptclosure` returns a
  `loadstring` copy, so an executor without `run_on_actor` cannot write them.
  That is the proof behind the Fly, No spread and No recoil labels.
- **The gun settings are ordinary Value objects, and they are writable, but
  writing them does not reach the gun (see v1.2).**
  `ReplicatedStorage.FrontlinesConfigurations.ArsenalData` holds 18 guns with
  spread, recoil and rpm values; a live write test changed `hipfire_spread` to
  0 and a recoil vector to `0,0,0` with no error, and the value stayed at 0
  through a 4 s hold. `SoldierMovement.jump.max_height` is read on every jump,
  so **High jump** works at once: the live test moved it 4 to 200 and back.
- **The library had one bug.** `TweenInfo.new` received a bad easing value and
  the window build stopped after an empty frame: five windows, zero tabs. Now
  `Util.TweenRaw` checks both enum slots and falls back, and the hub reads
  `scripts/Voodoo.lua` first when the executor has a local copy.

`scripts/frontlines_features.lua` is the probe behind those numbers.
`Feature probe` in the menu runs it and writes
`frontlines/features_<timestamp>.txt`; run it again after a game update. Since
v1.3 it saves **every** client script under a unique name in
`frontlines/src_<timestamp>/`: the 281 Actor scripts (2.06 MB) and the other
client scripts (`rs_*`, `sp_*`, `ps_*`; 249 saved, 1 skipped, 1.29 MB in the
01:55 run, 530 files on disk). It searches both trees for remotes, `SetNetworkOwner`, movement
writes, `WalkSpeed`, camera writes, `FrontlinesConfigurations` and
`arsenal_data`, writes the full config values to
`frontlines/config_<timestamp>.txt` (2169 nodes), and reports which hook tools
the executor has and whether the game metatable is read-only (read only: the
probe never hooks or writes anything).

The ESP follows what the dumps proved: `Player.Character` is a 1x1x1 stub, so
the boxes go on the `soldier_model` bodies. Three team sources, strongest
first: the agent's real team number, the game's own billboard marker
(`friendly_marker` / `enemy_gui`, `Marker teams`), then appearance. While a
marker exists, an unmarked body that is not your own is drawn `ENEMY`. With no
signal at all a body stays `PLAYER`. Your own body is never drawn, and a
teammate hidden by Team check loses the highlight and the tag. Delete unloads
the script.

## v1.2: the live match run (BlehIsVoodo)

The second live run in the game (the first account was banned before it could
join; this one is `BlehIsVoodo`) tested the v1.1 claims in a real match and
corrected one of them.

- **Config No spread and No recoil are a dud, and they are dropped.** The live
  dump of `ReplicatedStorage.framework_shared.packages.arsenal_data` shows the
  client copies `FrontlinesConfigurations.ArsenalData` into its own
  `_G.arsenal_data` tables **once, at module load**: the module reads the Value
  objects (`local ArsenalData = game.ReplicatedStorage.FrontlinesConfigurations.ArsenalData`)
  and stores plain Lua tables. A gun is compiled from `_G.arsenal_data` by
  `_G.compile_arsenal_subgraph_data` on `S_SPAWN_EQUIPMENT`, and a shot reads
  `spread_parameters.hipfire_spread` and `recoil_params` from that compiled
  descriptor. Nothing reads the config Values again: `_set_arsenal_data_by_path`
  only copies a server-sent value into both. Zeroing all 40 spread nodes live
  (and restoring 49) showed no measurable change in the fired groups, but that
  test was noisy (the player died and respawned every few seconds); the module
  dump is the proof, not the shots. The hub no longer writes the gun config, so
  **No spread** and **No recoil** are agent-only again (`run_on_actor`); their
  menu text says so.
- **High jump stays.** `fpv_sol_movement_core` reads
  `SoldierMovement.jump.max_height.Value` on every jump, so the config knob
  (4 to 120) still reaches the game.
- **Clicks fire live.** `mouse1click()` after DEPLOY took the magazine 30 to 29,
  one round per click. The first-person tracer is a `MeshPart` named `tracer` in
  `workspace`, cloned from
  `ReplicatedStorage.frontlines_assets.arsenal.universal.meshes.tracer`.
- **The real mouse turns the real aim.** Ten `mousemoverel(30,0)` calls turned
  the view 44.8 degrees and eight `mousemoverel(40,0)` turned yaw 255 degrees;
  `mousemoverel(0, +/-40)` did not move pitch. A camera write moves the picture
  only (13:03 log), so spaced `mousemoverel` calls are the input that turns the
  real view.
- **Two ESP bugs found live and fixed.** The first in-match check showed the hub
  drawing your own body as `PLAYER` (tag `4 studs | PLAYER`, highlight on) and
  leaving a team-checked teammate with the default red highlight and an empty
  tag. The ESP now skips your own body, creates the highlight and tag hidden,
  and hides both and the drawing for every skipped body. Re-checked live: your
  own body stays `highlight=false`, tag disabled, and an unmarked body is drawn
  `PLAYER` with the unknown colour and its distance (`57 studs`). The next two
  checks had no friendly marker, so the teammate hide was not seen again; it is
  the same skip branch.
- **More dumps, same script.** `scripts/frontlines_features.lua` v1.3 (the
  `Feature probe` button) saves the other client scripts too: 249 saved, 1
  skipped (`rs_*` 161, `sp_*` 44, `ps_*` 44), 1.29 MB, next to the 281 Actor
  scripts, 530 files in `frontlines/src_<stamp>/`. It writes the full
  `FrontlinesConfigurations` values (2169 nodes) to
  `frontlines/config_<stamp>.txt` and a read-only hook report.
- **Hooks stay off.** Solara has `getrawmetatable`, `setreadonly`, `isreadonly`,
  `getnamecallmethod` and `newcclosure`, but no `hookfunction`,
  `hookmetamethod` or `getconnections`. The game metatable is read-only with
  function `__namecall`, `__index` and `__newindex`. Writing `__namecall` or
  `__index` through `getrawmetatable` is the hook that came with the Error Code
  267 kick in the old dumper, so the probe only reads the metatable and the hub
  installs nothing. The safe listener stays
  `ReplicatedStorage.remote.OnClientEvent`.

## v1.3: fly, spin, mouse aim and the box fix (BlehIsVoodo)

The third live run tested hub build `voodo frontlines 1.3` in real matches and
found why the 2D boxes floated above the bodies.

- **Fly moves the real body.** The old Fly put a BodyVelocity on
  `LocalPlayer.Character`, which in this game is the `StarterCharacter` stub, so
  it did nothing. The hub now finds the soldier model that has `fpv_humanoid`
  (the game clones that name only onto your own model), sets `PlatformStand` and
  writes `HumanoidRootPart.AssemblyLinearVelocity` every frame: speed up and
  down with Space and LeftCtrl, camera forward and right with WASD, plus a
  small idle lift of 1.2 studs/s to stop the sag. Live test at speed 25: rose
  6 studs in 0.8 s, held height with no drift, landed with health 100. The Fly
  toggle runs the stop function (velocity to zero, `PlatformStand` false), and
  unload calls it too.
- **Spin turns the real aim.** The old `root.CFrame` spin was overwritten every
  step by `step_sol_cframe`, so it did nothing. Spin now sends `mousemoverel`
  yaw at the Spin speed slider: measured 854 degrees in 1.20 s = 710 deg/s at
  720, and 0.00 degrees drift after switching it off.
- **Aimbot turns the real aim with the mouse.** Mode `Mouse` (default) uses
  `mousemoverel` in a closed loop: scale `k = 0.2 * FOV / 75` (measured: 0.2
  degree per pixel at FOV 75, 0.133 at FOV 50 in ADS), a carried sub-pixel
  remainder, Smooth as the step fraction, max 30 degrees per tick and a snap
  under 0.35 degree. Live: 12.1 degrees off, hold right mouse, error 12.1 ->
  7.9 -> 1.8 -> 0.4 degrees in 0.28 s, then 0.2-0.4 held on the moving target.
  In ADS the FOV goes 75 -> 53 -> 50 and the error held 0.39-0.66. Mode `Camera`
  stays as the fallback. `mousemoverel` data: dx=20 turned +4.00 degrees yaw,
  dy=10 turned -2.00 pitch, 60 x 1 px calls summed to 12.01 degrees, ADS dx=20
  turned 2.67 degrees.
- **ESP boxes: the real cause.** The 26 parts of a `soldier_model` (Head, Torso,
  arms, legs, accessories) do not follow the visible pose: they stay in a rest
  cluster on the root (root + 0.3 .. root + 7.2 studs; the 3x3x3
  `HumanoidRootPart` reaches root - 1.5), while the game poses the visible
  body with joint transforms. Measured on screen on live enemies: the visible
  body wraps the root, from root + 2.4 (head top) down to root - 3.5 (boots),
  about 4.2 studs wide. The box took every part corner, root cube included, so
  it was about 1.4x too tall and floated about 4 studs above the body; two
  in-match screenshots gave the same body-to-box ratio (1.4) and the same
  offset from the root. The box is now built
  from the root with those measured offsets, the width along the camera's right
  vector (the body's own right vector is edge-on when a body faces you, which
  gave a zero-width box in the first test), the tag is on the root at root +
  3.8, and the ESP distance is measured to the visible head. A controlled test
  with a local fake soldier model (cyan parts in front of the camera) showed
  the hub box and tag hugging the model exactly, so the Drawing and projection
  path is right; the offset was in the game's parts. Live screenshots after the
  fix did not catch a clean standing enemy (the player died or the match ended
  first), so the new box is checked by the measurements above, not by a final
  in-match picture.
- **Aim point fixed the same way.** The aimbot aimed at the head part at root +
  6.5, about 4 studs above the visible head. `Head` now aims at root + 1.6 and
  `Torso` at root - 0.4; the agent's closest-enemy lookup (the silent aim path)
  uses the same point.
- **`localBody()` is exact now.** It returns the model with `fpv_humanoid` when
  one exists; the old closest-root guess is only the fallback.
- **Freecam holds its camera.** Freecam writes its own CFrame every frame
  instead of only while a key is down, and turns with
  `UserInputService:GetMouseDelta()`. This is implemented but not tested live.

## Run

1. Join a match and spawn in. The dumper waits up to 90 seconds for a live
   character before starting the timed window.
2. Paste `scripts/frontlines_dump.lua` into the executor and run it.
3. Fire 3-5 shots, reload, swap weapon, and let someone shoot near you.
4. Wait for `DUMP WRITTEN`.

It writes three things:

- `frontlines/dumps/Frontlines_deepdump_<timestamp>.txt` - the report
- `frontlines/dumps/Frontlines_live_<timestamp>.log` - every call/event live
- `frontlines/dumps/scripts_<timestamp>/` - the client's own scripts, from the deep pass

## v4.0: one final dump answers everything

The v3.x dump recorded what happened. v4.0 tests the three things that decide
whether the hub can work, and puts the answers in one block at the top of the
report.

| Section | Question it answers |
| --- | --- |
| `FINAL VERDICT` | the four answers together: what fires the gun, which feature labels a teammate, which part to aim at, and what to do next |
| `CLICK TEST` | which mouse method really fires the gun: `mouse1click`, `mouse1press`, `VirtualInputManager`, `VirtualUser`, then `Tool:Activate`. Each is tried once, in that order, until one produces `Tool.Activated`, an ammo change, or a shot call |
| `GUN / TOOL ANATOMY` | every tool value (ammo, damage, fire rate) and the game's own `Activated`/`Equipped` handlers **with the strings they close over** - the shoot remote usually appears there |
| `REMOTE HANDLERS` | every remote with a client listener, its handler's `file:line` and its upvalues |
| `TEAM SIGNALS` | each body's markers, tags, attributes and child names, scored against the game's own `friendly_marker`/`enemy_gui`, so a team rule is **proven** (`1.00 2/2 friendly child:friendly_marker`) or rejected |
| `AIM GEOMETRY` | the part to aim at per body, its size and distance, and whether a ray from the camera reaches it or a wall hits first |
| `SOURCE HUNT` | the client's decompiled code, searched for `FireServer(` call sites, team tests, damage and spread code, printed as `script:line` - the payload the server accepted |

The click test fires the gun on purpose: 1-4 shots, 0.9 s apart. Set
`_G.FRONTLINES_DUMP_CLICK_TEST = false` to keep the run passive.
`_G.FRONTLINES_DUMP_DEEPER = false` turns the whole v4.0 block off.

The verdict is also printed to the console and copied to the clipboard, so it
can be pasted without opening the report:

```
collected=18.2s  bodies=9  markers=4  tools=1  source matches=37

1. THE SHOT
   WORKS: mouse1click fired the tool.
   shoot remote, best first:
   1. Shoot  score=6  (the name reads like a shot; called in ...WeaponClient:214)
2. THE TEAM
   RULE: child:friendly_marker means friendly (4 of 4 labelled bodies, no error).
3. THE AIM
   aim at TPVBodyVanillaHead (name contains head). 3 of 9 bodies have a clear ray.
4. WHAT TO DO
```

### Running it

Three ways, all with the same dumper:

| How | Line |
| --- | --- |
| The loader (recommended) | `loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/frontlines/scripts/frontlines_dump_load.lua"))()` |
| The dump directly | `loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/frontlines/scripts/frontlines_dump.lua"))()` |
| The menu | Dump tab -> **Run dumper** |

The loader (`scripts/frontlines_dump_load.lua`) is small and prints every stage:
bytes downloaded, whether the chunk compiled, and the exact run error. It shows
the same lines on a small panel at the top of the screen, so a silent executor
console is no longer a dead end. When the direct line seems to do nothing, run
the loader and send the first lines it prints.

**Run dumper** in the menu reads the local path when a file is there, and
downloads the published copy when it is not. A fresh executor install used to
end with nothing happening; it now names the failing stage in the console and in
a notification.

## Live logging and the on-screen panel

The `.log` file is written **while you play**, not dumped at the end. With
`appendfile` lines reach it in batches at most 0.2 s after they happen (see
below); without it the whole log is rewritten every 2 seconds. It starts with a
header (build, place, job, player, hooks, remote count, both output paths), then
gets a `SAMPLE` line every second plus `CALL`, `IN`, `CLICK` and `ACTIVATED`
lines as they occur. `IN` lines are a shortened hex preview (first 5 packets,
then every 100th) so the log stays readable; the full bytes of every packet go
to the capture file instead.

Time is `os.clock()` to the millisecond: every line is stamped `123.456s`, and
the file name carries milliseconds too, so two runs never collide. Lines are
batched into one `appendfile` per 0.2 s window (a 60 Hz packet stream used to
be one write per line); if the executor has no `appendfile`, the whole file is
rewritten every 2 s instead. The report's `TIMING / IO` section records line
count, write count, bytes, average write time, queue depth and dropped lines.

A small panel stays at the top of the screen for the whole run: a blinking
`LOGGING` status, elapsed/total seconds, live call/shot/incoming/click counters,
the hook status and the log path. When the run ends it turns green with
`DUMP SAVED`, shows the report path, and removes itself 5 seconds later.

The panel is mounted on `gethui()` when the executor has it, otherwise on
`PlayerGui` (CoreGui writes are accepted by some executors but never drawn, so it
is only the last resort), with `protectgui`/`syn.protect_gui` when available. If
the game strips it out mid-run it is put back, and rebuilt up to three times.
The log and the report's SUMMARY always record the result, e.g.
`notice=on (PlayerGui)` or `notice=off (<reason>)`; if `notice=off` appears the
dump still runs normally, it just has no panel.

### Where the files are

Executors sandbox `writefile` to their own workspace, so the paths in the
script are relative to that folder, not to this repo. Look for:

- `frontlines/dumps/Frontlines_deepdump_<timestamp>.txt` (the report)
- `frontlines/dumps/Frontlines_live_<timestamp>.log` (live, written as you play)
- `frontlines/dumps/Frontlines_packets_<timestamp>.txt` (binary packet capture: client time, path, length, full hex, server time). With `appendfile` **every packet of the whole run is streamed** to this file in 0.25 s batches; `_G.FRONTLINES_DUMP_PACKETS` only limits how many rows are embedded in the report sample.

In the executor, open its Workspace / Files browser and go to
`frontlines/dumps/`. The console also prints the real location when the
executor exposes `getworkspace()` or `getworkspacefolder()`
(`[Frontlines Dump] executor workspace: ...`); without those APIs the files sit
in the executor's install folder, usually
`%LOCALAPPDATA%\<Executor>\Workspace` on Windows, or the app's files folder on
Android. Copy the `.txt` and `.log` into `frontlines/dumps/` in this repo so the
dump is kept.

If the executor cannot create subfolders, the dumper probes `frontlines/dumps`,
then `frontlines`, then the workspace root, and uses the first path that
accepts (and, when `readfile` exists, verifies) a write. The console prints
`files=on (<path>)` or `files=off (<reason>)` at start, and the report SUMMARY
repeats it. With `files=off` the executor has no usable file API and the whole
report is printed to the console at the end instead.

Settings (set before running):

| Global | Default | Meaning |
| --- | --- | --- |
| `_G.FRONTLINES_DUMP_SECONDS` | `30` | sampling window, clamped 5-180 |
| `_G.FRONTLINES_DUMP_NOWAIT` | `false` | skip the wait-for-spawn |
| `_G.FRONTLINES_DUMP_NO_INDEX` | `false` | disable the `__index` wrapper (only matters with hooks on) |
| `_G.FRONTLINES_DUMP_HOOKS` | `false` | install the `__namecall`/`__index` hooks. **Off by default** - this is the one thing that got the account kicked |
| `_G.FRONTLINES_DUMP_PACKETS` | `400` | packet rows embedded in the report (the capture file always streams every packet when `appendfile` exists) |
| `_G.FRONTLINES_DUMP_FLUSH` | `0.2` | seconds between live-log batches (0 = every line) |
| `_G.FRONTLINES_DUMP_FLUSH_LINES` | `2000` | max queued lines before the oldest are dropped |
| `_G.FRONTLINES_DUMP_TRACE` | `1500` | movement-trace ring size (samples kept in memory) |
| `_G.FRONTLINES_DUMP_TRACE_HZ` | `20` | movement-trace sample rate per second |
| `_G.FRONTLINES_DUMP_TRACE_REPORT` | `300` | newest trace rows written into the report (clamped to the ring size) |
| `_G.FRONTLINES_DUMP_PKT_REPORT` | `200` | newest decoded packet rows written into `PACKET DECODE` |
| `_G.FRONTLINES_DIRECT` | `"off"` | direct-call mode: `off`, `light`, `full`, `all`. **Off by default** - it sends invented payloads at every remote, which is what tripped the 267 kick |
| `_G.FRONTLINES_DIRECT_CALLS` | `120` | total direct-call budget for the run |
| `_G.FRONTLINES_DIRECT_PER_REMOTE` | `8` | argument shapes tried per remote |
| `_G.FRONTLINES_ESP_ALL_ENEMIES` | `false` | `true` draws **every** body as `ENEMY`. Use it for a free-for-all match; with team data present the normal team check is better |
| `_G.FRONTLINES_ESP_TEAM_SIG` | `nil` | a signature hash from the `ESP sigs=` line (or the `TEAM SPLIT` table). Bodies wearing it are treated as your team and never boxed; every other body is `ENEMY`. Fallback for when the game's own team table is not readable |
| `_G.FRONTLINES_DUMP_CLICK_TEST` | `true` | v4.0 click test: fires the equipped gun once per method to find the one this game accepts. `false` keeps the dump passive |
| `_G.FRONTLINES_DUMP_DEEPER` | `true` | the whole v4.0 block: click test, tool anatomy, remote handlers, team score, aim geometry, source hunt, verdict |
| `_G.FRONTLINES_DUMP_QUIET` | `false` | `true` stops the per-line `print` to the executor console; the live log and the report are unchanged. Use it if the console itself costs frames |
| `_G.FRONTLINES_AIM_PRERENDER` | `true` | apply the aim's camera CFrame in `RunService.PreRender`; `false` reproduces the old priority-Last write, and the view stops turning |
| `_G.FRONTLINES_DIRECT_GAP` | `0.2` | seconds between two direct calls |
| `_G.FRONTLINES_DIRECT_SETTLE` | `0.12` | seconds waited for a server reaction before the next call |
| `_G.FRONTLINES_DIRECT_TIMEOUT` | `2` | an `InvokeServer` that never returns is abandoned after this |
| `_G.FRONTLINES_DEEP` | `true` | `false` disables the whole deep pass |
| `_G.FRONTLINES_DEEP_SCRIPTS` | `80` | max client scripts saved to disk |
| `_G.FRONTLINES_DEEP_SOURCE` | `400000` | skip decompiled source above this many bytes |
| `_G.FRONTLINES_DEEP_SCRIPT_MS` | `3000` | budget for the script + value/attribute pass |
| `_G.FRONTLINES_DEEP_GC_MS` | `1500` | budget for the `getgc` heap scan |
| `_G.FRONTLINES_DEEP_GC_MAX` | `40000` | max heap objects inspected |

## Why the dump no longer gets you kicked

The first deep build was kicked with:

```
net string tampering; client tick desync 4786:4786 (Error Code: 267)
```

right after the panel said `installing hooks`. Three things in that build were
wrong for a tick-policed anti-cheat, and all three are fixed:

| What it did | Why it kicked | What it does now |
| --- | --- | --- |
| Hooked `__namecall` / `__index` on the game metatable | returns a Lua closure where the engine expects its C remote method, so the outgoing net-string index/ordering changes | **hooks are opt-in** (`_G.FRONTLINES_DUMP_HOOKS = true`); the default build never touches the metatable |
| Formatted hex, decoded records and queued disk rows **inside** the 60 Hz `OnClientEvent` callback | every packet stalled the client thread; the tick the server checks drifted | the callback is O(1): counters + one queue push. Hex/decode/disk happen in `PKT.drain()` once per second |
| Swept every instance with a `pcall` each, walked 30k nodes before the window | seconds of main-thread stall at start, which also reads as "it never installed anything" | one `pcall` per sweep, tree walk moved after the window, script discovery capped at 900, and every long loop yields |
| `DIRECT` called every remote with invented shapes: NaN unit vectors, parts, CFrames, Players | a server-side serialization check reads arbitrary payloads as tampering | **`DIRECT` is off by default**; when enabled it refuses non-finite numbers and skips rig/asset/GUI/audio remotes |
| The LogService capture logged the dumper's own `print()` output | each line re-entered the logger and printed again - an amplifying loop that also burned CPU | messages containing `[Frontlines Dump]` are ignored, and the handler never calls `live()` |
| `collectScripts(fast)` had no `fast` parameter, so `if fast` was always false | every run still walked `getinstances` and four trees before the window (~1.5 s) | fast mode is real: startup only calls `getloadedmodules`, `getrunningscripts`, `getnilinstances`; the trees run in `finish()` |
| The deep pass took the first 40 paths alphabetically | they were Roblox's CoreGui `AbuseReportMenu` modules, so a 126 s run saved two useless files | candidates are ranked by path - game containers and weapon/net words first, `CoreGui`/`RobloxGui` skipped and counted as `robloxSkipped` |
| The report was built but never appeared on disk (20:09 run) | one large `writefile` can be refused, and the failure only went to the console | falls back to `_part2.txt`, `_part3.txt` chunks, and logs `report bytes=` / `report write failed` to the live log |
| A raw `ReplicatedFirst.RemoveDefaultLoadingGuiTree` index threw where that member does not exist | the 20:20 build died with `REPORT BUILD FAILED` and wrote no report at all | read through `pcall`, and every section is now built inside its own `pcall` so one bad section prints `section failed: ...` and the rest of the report still lands |
| `getnilinstances` was walked to 3000 entries in the startup pass | ~1.3 s of `ClassName` pcalls before the window | startup samples 600; the full 4000-entry pass runs in `finish()` |
| The script saver took 130-byte Roblox `Packages._Index` / `FFlag` stubs as "decompiled" | three useless files per run | package paths are scored down, and sources under 200 bytes are not saved |
| The report's tree walk read `child.OnClientEvent` on every remote, `RemoteFunction` included | the 12:47 build threw at 41 s - `REPORT BUILD FAILED: OnClientEvent is not a valid member of RemoteFunction "ReplicatedStorage.CmdrClient.CmdrFunction"` - so a 40 s run wrote no report at all | one class-aware `connectionCount(instance, class)` reads `OnClientEvent` / `Event` only for the classes that have them, and each tree walk is wrapped in `pcall`, so a broken tree prints `TREE WALK FAILED: ...` and the rest of the report still lands |

The 20:09 and 20:20 runs are the controls that prove the diagnosis: `hooks=off`,
`direct=off`, 126 s and 171 s in live matches, 7556 and 10243 packets captured,
**no kick in either**. The 12:47 run is the control for the `RemoteFunction`
fix: it reached `DEEP done: pass 3509 ms, total 40048 ms, scripts=3 saved=3`
with no kick, and only the report build failed.

If you enable hooks anyway, expect the 267 kick and know they recorded `0
calls` in every real run - `DIRECT CALLS` is the path that actually works.

## ESP and aimbot (part of the dump run)

The dumper also draws a simple ESP and holds a camera aimbot, so one run gives
you the dump **and** live targets:

- **ESP** - auto-toggled, world-space, and built on the **real bodies**.
  Every `Player.Character` in this game is a 1x1x1 stub rig (one invisible
  `HumanoidRootPart`, no `Head`, no body parts), and the soldier you actually
  see is a separate `Workspace` model named `soldier_model` (26 TPV parts; 7
  were present in one match). A `Highlight` with
  `DepthMode = AlwaysOnTop` parented into that model is glued to it for its
  whole life, renders through walls, and cannot drift off the body - that is
  what fixes boxes that wandered, flickered or disappeared. The local body
  (the one sitting on the camera) is skipped, so you never box yourself.
- **Teammates** - the game's own markers are the signal that actually exists.
  Its `soldier/graphics` folder ships `enemy_gui` (health + name marker) and
  `friendly_marker` billboards and clones one onto every soldier, so a body
  carrying `friendly_marker` is skipped and one carrying `enemy_gui` is boxed
  **red**; no other body is ever called an enemy. When markers exist, only a
  marker decides - a body with none is drawn cyan/`PLAYER` (its marker may not
  have streamed yet, and guessing red is exactly the old complaint). Every body row prints
  `gui=enemy/friendly/none` and the report prints `marker team signal=`. The
  20:21 run answered the first half of that: the markers are **not** parented to
  the soldier models (`gui=nil` on all nine, no attributes), so the probe now
  also walks descendants and the report has a **`BILLBOARD GUIS`** section: every
  BillboardGui under PlayerGui / CoreGui / `gethui` / workspace /
  ReplicatedStorage to depth 6 with its `Adornee` and `Enabled`. That is what
  says whether the game keeps one shared marker per target or clones nametags
  somewhere we have not looked. The
  second signal is uniform colour: `Player.Team` is nil, no instance carries
  attributes and the game has no `Team` objects, so the local body's colour is
  the reference and bodies within 0.06 per channel are teammates. When neither
  signal exists nothing is filtered and the bodies are drawn **cyan and labelled
  `PLAYER`**, never `ENEMY`, so a guess can never mark a teammate as hostile and
  the ESP is never blank. The 19:53 run drew nothing (`bodies=7 drawn=0`)
  because the old code hid everything when the signal was missing - every body
  was `uniform=0.64/0.64/0.65` in both the 19:53 and 20:12 runs, which is why
  the marker is now the first signal read. The live line and the report print
  `teamSignal=`,
  `unknown=` (drawn without a team signal) and `drawn=`, so a blank ESP is never
  a mystery. The local body is found in this order: `Camera.CameraSubject` -> its
  model, then the body whose **head sits at the camera** (first person), then the
  body pivoting on the stub `HumanoidRootPart` (within 4), then
  `Workspace.StarterCharacter` (10), then camera proximity (6). The report also
  `ReplicatedStorage.framework_shared.enums.team_enum` (the game's real
  team model), and every body row carries a `sig=` (hash of its part-name set)
  and `attrs=` - if uniforms turn out not to separate teams, those are the next
  signal.
- **Team split** - `Player.Team`, `Team` objects, attributes and name markers
  are all absent in this game. The hub's actor agent now publishes the game's
  own `sol_teams` numbers (see "The actor agent" below), so the ESP uses real
  teams whenever the agent runs. Without the agent, the last discriminator is
  what the client still receives about each soldier: its
  `Shirt`/`Pants`/`ShirtGraphic` texture ids, its `Decal`s and its accessory
  names (`sig2=`). A **clean two-way split** (exactly two signatures, each on at
  least two bodies) is treated as a team split; one odd body cannot paint a
  team. If that does not form, nothing is guessed: the `TEAM SPLIT` report
  section prints every signature, and `_G.FRONTLINES_ESP_TEAM_SIG` turns the
  one you know into a split. A body is never painted `ENEMY` on a rule that
  could be a coincidence. If our own body is in the set, its signature is the friendly side and
  those bodies are not drawn (never box a teammate); the other side is `ENEMY`
  in red. Without our own body the two sides still get their own colours
  (`TEAM A` amber, `TEAM B` green) but neither is called friendly, so nothing is
  hidden on a guess. The live line prints `ESP sigs=<sig>:<count>,... teams=split|none`
  every 5 s, so one run says whether a split exists. If it says `teams=none`,
  the match has no client-visible team data. Two ways to fix it in one line:
  `_G.FRONTLINES_ESP_ALL_ENEMIES = true` draws every body as `ENEMY` (the
  correct answer for a free-for-all), and
  `_G.FRONTLINES_ESP_TEAM_SIG = "<your signature>"` keeps your uniform
  friendly and calls the rest enemies. Both are printed in `RUN HEALTH` and
  `TEAM SPLIT` of the report. The 13:36 run
  proved the head rule is the one that works here: `CameraSubject` was
  `StarterCharacter.Humanoid` (not a body) and the local body's head was 0 studs
  from the camera while its pivot was 5.5 studs down. The report's
  `SOLDIER BODIES` section prints each body's `uniform=R/G/B`, and the last
  in-match snapshot of that list survives the match ending.
- **Aimbot** - hold **right mouse** (`MouseButton2`) to pull the view to the
  nearest enemy body inside the lock cone (`aimAngle = 20` degrees from the
  crosshair, 1500 studs max, 0.45 smoothing). It turns the game's own view
  through `mousemoverel()` - the same mouse-delta path the game already reads -
  but this game locks the cursor (`MouseBehavior = LockCenter`), where that call
  moves nothing. The move is capped at 60 px per frame (`aimMaxPixel`), and the
  aim **measures itself**: over an 8-frame window it compares the yaw it asked
  for with the yaw the view actually applied. If less than 20% landed it retries
  the same call with the cursor **unlocked** (`MouseBehavior = Default` for the
  length of the call, restored immediately): that produces a real mouse delta,
  which moves the game's *own* camera and aim state - the path whose direction
  the weapon fires along - where the camera write only moves the picture. The
  report's `mode=` says which one is live (`plain`, `unlock`, `camera`). If even
  the unlocked call does nothing it switches to the **camera takeover**, which is
  **view only**: the crosshair sits on the target but the gun keeps whatever aim
  the game itself has, so shots fired through the game's own fire path can still
  miss. The 12:59 dump's decompile of `fpv_soldier.core.fpv_sol_state` shows
  why that is possible: the client packs its own direction
  (`globals.fpv_sol_dir`) into the soldier state it sends
  (`c_prep_net_msg(combat_net_msg_state, SET_SOLDIER_STATE, pack_sol_state(...))`),
  and `FIREARM_OPERATION[DISCHARGE]` is only a timing state machine (rpm,
  cycle_mode, `ctrl_states.fire`, ammo) with no direction in it at all. That pack
  runs off the client's per-frame update, not off what the frame renders, so the
  takeover camera is now written in every phase a sampler can read:
  `PostSimulation` (heartbeat), `RenderPriority.First` and `PreRender`. The
  report prints `phases=sim+first+pre`. The 19:53 run was the proof that the
  write has to happen in `RunService.PreRender`: writing from
  `RenderPriority.Last` (which runs *before* `PreRender`) asked 1464.5 deg and
  applied 4.4, because the game's own camera sets `Camera.CFrame` later in the
  same frame. The target is now handed to a `PreRender` handler - the last write
  of the frame - and the camera is **snapped** onto it instead of lerped, since
  the game's per-frame rewrite throws a partial step away and a 0.45 lerp only
  ever closed 45% of the gap. While the aim owns the camera the eye is frozen at
  the real camera's height and follows the player's root, instead of reading the
  root straight into the camera position. The original `CameraType` is restored
  the moment the hold ends (held for 0.3 s across a one-frame target gap so it
  cannot flicker). The camera is
  always handed back: on release, on focus loss, on a swallowed mouse-up (the
  polled button being up for 250 ms clears a stale hold), on a throw, and in
  `stopVisuals`, so a run that ends or crashes cannot leave you unable to look.
  Expect the view to return to where you were looking when you release - the
  module's own yaw/pitch are not driven by the takeover. Note this is the same
  button the game uses for ADS: while the aim holds the camera you cannot drag
  your view, so aim, release, look. `_G.FRONTLINES_AIM_MOUSE = false` forces the
  camera path; `_G.FRONTLINES_AIM_KEY = "MouseButton1"` (or any
  `Enum.UserInputType` name) changes the hold key. A working `mousemoverel`
  keeps the mouse path. The
  button is polled with `IsMouseButtonPressed` because the game marks RMB as
  processed while aiming down sights. It never fires, so clicks stay yours. The
  report prints `asked=` / `applied=` degrees, `mode=`, `takeovers=` / `camWrites=`,
  `preRender=` with `writes=` (writes that landed in the PreRender handler) and a
  `view: avg=.. last=.. off target` line measured from `Camera.CFrame`
  immediately after our write - near 0 there means the frame really is rendered
  aimed. `applied=` alone cannot show that, because the game rewrites the camera
  after any render-step write. Target choice is not just the smallest angle any
  more: each body inside the cone is raycast from the eye (`workspace:Raycast`
  excluding the local body and the target) and scored `angle + 1000` when
  something is in front of it, so a body behind the map cannot win over the one
  standing in the open - the 20:21 log locked a body 203 studs away through
  terrain. The report prints `aim targets: visible=.. blocked=..`.
- The packet stream (`ReplicatedStorage.remote`, record
  `01 64 <poseA> <poseB> 05 <f32 x> <f32 y> <f32 z>`, 25-byte stride) is kept as
  a **fallback only**: it draws marker parts when no soldier body is replicated
  at all (lobby, streaming edge). With bodies present it would put ghost boxes
  on teammates, so it stays off.
- The body scan is cached: the model list is rescanned 4x/s and each model's
  parts, head and colour are read once, so a frame costs two property reads per
  body instead of the ~700 pcalls an uncached scan would - a pcall storm on the
  main thread is what tripped the 267 tick-desync kick before.
- The FOV circle is the only extra overlay element; it is drawn from
  `CONFIG.aimFov`, so changing that number resizes both the circle and the
  lock radius.
- **Answered by the 19:53 run: uniforms do not separate teams here.** Every
  body, the local one included, was `uniform=0.64/0.64/0.65`, so no body is
  filtered by colour and everything is drawn cyan/`PLAYER`. The `SOLDIER BODIES`
  rows still carry `sig=` (part-name hash) and `attrs=`, and the report's new
  `GAME _G STATE` section lists the game's own `_G` / `_G.globals` /
  `cli_state` keys when `getrenv` is available - the game's client code keeps
  its state there (`_G.globals`, `_G.exe_set_t`), and that is the most likely
  source of a real team id.

There are no ESP/aimbot toggle keys or settings GUI: ESP starts on and the
aimbot is hold-to-aim. The overlay is mounted the same way as the notice panel (`gethui()`, then
`PlayerGui`, then `CoreGui`) and its result is in the report's `ESP / AIMBOT`
section (`overlay=on/off`, frame and aim counters, last target).

## The `aimbotstuff.log` file

Every run writes a second file next to the others,
`frontlines/dumps/aimbotstuff.log`, dedicated to the aim. It is small, written
while you play (one appendfile per 0.3 s), and it is the file to hand over when
the aim misbehaves:

```
    0.058s start | key=MouseButton2 angle=20.0 teamCheck=true esp=true
    0.073s input | mousemoverel=true mousemoveabs=true MouseBehavior=LockCenter CameraType=Custom viewport=1920x1009
    2.720s hold start tgt=body dist=93 writes=0 mode=nil
    2.960s aim tgt=body dist=86 ang=19.1 asked=5.3,-18.4 mode=mouse moved=true cam=none writes=0 err=0.0 dead=nil gain=1.00 esp=0E/2U skip=0
    3.180s aim trim 1.00 -> 1.35 (asked=85.3 applied=52.4 over 12 frames)
    3.201s aim tgt=body dist=75 ang=1.4 asked=1.4,0.1 mode=mouse moved=true cam=none writes=0 err=0.0 dead=false gain=1.35 esp=0E/2U skip=0
    3.520s shot #3 aiming=true tgt=body dist=74 ang=0.6 writes=0 mode=mouse err=0.0
    4.715s hold end 1.99s askedTotal=99 appliedTotal=61.9 writes=0 takeovers=0 mode=mouse
```

`ang=` is the angle between the crosshair and the target after the aim turned (0
means the view really is on him), `asked`/`moved` says whether the real mouse path
ran, `gain=` is the mouse gain learned from the turn it actually got, `mode=` is
which path did the work (`mouse`, `unlock`, `camera`), `writes`/`err` are camera
writes and their measured error, `skip=` counts camera writes skipped because the
camera was already there, `esp=` is enemy/unknown body counts, and each `shot`
line says whether the crosshair was on the target when you fired.

`gain` is the important one. In the 20:58 run a hold asked 54.1 deg and the view
turned 8.3 deg; the script called that a dead input and switched to the camera,
which cannot move the bullet - the game fires along its own `fpv_sol_dir`. That
8.3/54.1 is just the game's own mouse sensitivity, so it is measured over a
12-frame window and trimmed towards it. The 00:29 run showed why the first
version of that was worse than nothing: it re-tuned hard on every window and the
gain flipped `1.00 -> 4.50 -> 2.25 -> 1.12 -> 4.56 -> 6.28 -> 2.41 -> 1.21`
while `ang` never fell below 6 deg. The camera smooths its rotation, so a short
window always reports less turn than was asked and a hard re-tune chases that
noise. It is now trimmed **slowly** (one 1.35x up or 0.75x down per window) and
clamped to `0.2 .. 3.0`, so `ang` falls monotonically to ~0 with `mode=mouse`.
If `mode=camera` and `err=0.0` while shots still miss, the camera is all that is
being aimed and the mouse path is not moving the game's aim at all.

`aim target` is sticky: the body being aimed at keeps a 2.5 deg bonus, because
without it the pick flipped between bodies every frame (00:29: `dist` 95 -> 34
-> 145 inside 300 ms) and the crosshair never settled on either one.

## Frame cost (`_G` switches)

The ESP overlay writes run at 10 Hz instead of every frame (the BillboardGui is
parented to the head and follows it by itself; only text and colour are
rewritten), the line-of-sight raycast runs only while aiming and is cached for
200 ms per body, and the camera error readback samples every 5th call. The camera
is written in `PreRender` only - the sim and first-render writes put the same
CFrame down three times a frame (3040 writes in 14 s of the 20:58 run) and were
never the one drawn - and a CFrame that is already on the camera is never
re-assigned. The aim loop at priority Last no longer writes as well: it only sets
the target for the PreRender handler (the standalone call stays as a fallback if
the `PreRender` binding did not install), which halves the camera assignments per
frame. The aim itself still runs every frame. Knobs:

- `_G.FRONTLINES_ESP_RATE` - overlay writes per second (default 10; `60` restores
  the old per-frame behaviour).
- `_G.FRONTLINES_ESP_HIGHLIGHT=false` - drop the `Highlight` fill, keep the boxes
  and names; Highlights are the most expensive part of the overlay.
- `_G.FRONTLINES_AIM_PHASES=true` - put the camera write back in `PostSimulation`
  and the first render step as well as `PreRender` (three writes a frame, the
  old behaviour). Only worth it if a run shows `view` error that PreRender
  cannot close.
- `_G.FRONTLINES_DUMP_QUIET=true` - no per-line `print` to the executor
  console. The file writing is unchanged.

The report now answers "is it the script?" with numbers instead of a feeling:
`FRAME BUDGET` times the visual update, the aim, the trace and the disk flush.
Every disk append runs on a worker thread: `appendfile` yields, and a write from
the render tick stalled the frame (11:56: flush max 5942 ms, visuals 158 ms
average). If `flush` shows a large max, the executor is not giving the worker a
thread.

`FRAME BUDGET` times the visual update, the aim, the trace and the disk flush
with `os.clock` every frame and prints average/max plus the share of a frame
the script owns. `RUN HEALTH` turns that into a sentence ("the visual loop costs
3.4 ms/frame: `_G.FRONTLINES_ESP_HIGHLIGHT=false` removes the most expensive
pass"). If the budget says the script is cheap, the lag is the game's, not the
dumper's.

## `frontlines.lua` - the play script (separate from the dumper)

`scripts/frontlines.lua` is the script you actually play with: ESP, aimbot and the
client-side movement features, standalone (no dumper, no library, no `require`).
It can run alone or next to a dump run.

| Key | Action |
| --- | --- |
| `RightShift` | ESP on/off (starts on) |
| `RightCtrl` | aimbot armed/disarmed |
| Right mouse (hold) | aim at the nearest enemy inside the FOV circle |
| `LeftAlt` | fly - WASD, `Space` up, `LeftCtrl` down |
| `BackSlash` | speed boost, WalkSpeed 55 (back to 16 when off) |
| `LeftBracket` | auto-bhop while `Space` is held |
| `RightBracket` | spinbot |
| `Delete` | unload everything |

What is in it and why:

- **ESP** - `Highlight` + `SelectionBox` on the character plus a `BillboardGui`
  tag (name, health bar, distance). The Highlight is parented into the
  character; the first dumper version created it with an `Adornee` but no
  parent, so `VIS ... drawn=6` was counting objects the engine never rendered.
- **Aimbot** - pixel FOV (220 px by default) measured from the screen centre,
  the same radius as the drawn ring, so the ring is the actual lock zone. The
  dumper used a 20-degree camera cone instead, which almost never catches a
  target when the teams are ~1000 studs apart. The camera is written at
  `RenderPriority.Camera + 1`.
- **Fly / speed / bhop / spinbot** - client-side only (`BodyVelocity`,
  `WalkSpeed`, `Humanoid.Jump`, root yaw). No remote is fired, so it is safe to
  run alongside a dump that is trying to see outgoing traffic.

Not in here: rapid fire and wallbang. Both need the outgoing shot remote, and
that is still `calls=0` in every real run.

## Extra telemetry for movement work

To make fly / bhop / spinbot measurable, every run also logs:

| Line | Meaning |
| --- | --- |
| `SAMPLE ... vel= ws= jp= state=` | local velocity, WalkSpeed, JumpPower, humanoid state each second |
| `POS <player> x y z hp=` | every player's position each second, for packet-record matching |
| `PROP <player> WalkSpeed -> 32` | WalkSpeed/JumpPower/JumpHeight/HipHeight writes (game or you) |
| `STATE <player> Running` | humanoid state changes (Running/Freefall/Landed/...) |
| `JUMP request` | every jump input the game receives - the bhop baseline |
| `AIM hold on` / `AIM hold off` | right mouse press/release reached the aimbot |
| `VIS ... parent= frames= entries= targets= drawn= held= bound= err=` | ESP health every 5 s: `targets` = enemies in range, `drawn` = highlight+tag applied, `err=` is the exact failure |
| `KEY <name> down/up` | every key and mouse-button transition, with its timestamp |
| `SAMPLE ... look= move= floor= srv= fps= mouse= trace= io=` | look/move vectors, floor material, server time, fps, mouse delta since the last sample, trace size, log writes/queue |
| `TELEPORT / SPEED` | more than 25 studs in one 20 Hz step, or more than 45 studs/s |

The report gets `MOVEMENT / STATE EVENTS` with the newest 60 of those. Rapid
fire and wall-bang still depend on the outgoing shot remote, so with
`calls=0` those two cannot be built yet; fly and bhop only need the movement
values above.

## Movement trace (the timing data)

Every run keeps a ring buffer of local state at `TRACE_HZ` (default 20/s) and
writes it to the report as `MOVEMENT TRACE`:

```
t srv=serverTime pos=xyz vel=xyz |v| look=xyz move=xyz fov state hp floor
```

That is the row needed to build fly, bhop and spinbot: exact velocity, view
vector, move vector, humanoid state, floor material, FOV (ADS) and the server
clock, all on the same timeline as the packet capture. `INPUT TRACE` keeps the
newest key/mouse transitions, and `SAMPLE` adds mouse delta per second, so aim
smoothing and spin speed are measurable.

## Direct calls (the dumper calls every remote itself)

> **Off by default since the 19:32 run.** The live log from that run is why:
> `V3(-nan(ind), -nan(ind), -nan(ind))` was sent to 31 remotes, including
> `frontlines_assets.r15_rig.RemoteEvent`, along with parts, CFrames and bare
> Players. Invented payloads through engine remotes are exactly what a
> "net string tampering" check rejects, so the passive dump no longer calls
> anything. Turn it on for a throwaway account with
> `_G.FRONTLINES_DIRECT = "light"` (4 shapes per remote, not 8), and read
> `DIRECT CALLS` in the report.

Hooks are the passive path and on this game they came back empty: every real run
said `calls=0` with `namecall=on`, while the packet capture saw 2277 incoming
events. An executor can sit in front of `__namecall` and still never see the
game's own calls, so watching remotes told us nothing.

`DIRECT CALLS` is the active answer. After the sweep the dumper resolves
`remote.FireServer` / `remote.InvokeServer` itself and calls every remote it
found with the argument shapes a shooter needs, one call at a time, then records
what the server did back:

| Shape | Arguments |
| --- | --- |
| `none` | no arguments - the cheapest "is this remote alive" poke |
| `part` | the nearest enemy's `Head` / `HumanoidRootPart` |
| `part,origin,dir` | that part, your root position, `(target - you).Unit` |
| `origin,dir` | your position and the aim direction |
| `camera,dir` | the camera `CFrame` and the direction from the camera |
| `tool,origin,dir` | your current tool/viewmodel name plus origin and direction |
| `target,damage` | the target part and `100` |
| `tool`, `self`, `self,tool,origin,dir`, `part,part`, `origin,dir,part` | the rest, from `full` onwards |

Every call is classified by what comes back:

- **ANSWERS** - a `RemoteFunction` returned a value (printed, tables expanded).
- **REACTS** - the server did something: hp, position or a leaderstat changed
  inside the settle window, or the remote pushed an event back (`pushed=+N`).
- **silent** - accepted and ignored.
- `ERR ...` - the exact reason, so a wrong argument shape is recognizable.

Safety, because calling every remote is not free:

- Names matching `kick`, `ban`, `report`, `admin`, `command`, `cmd`, `chat`,
  `moderat`, `purchase`/`buy`/`robux`/`market`/`trade`/`donate`/`premium`,
  `telemetry`, `analytics`, `anticheat`, `handshake`/`session`/`auth`/`token`/
  `verify`/`captcha` are **never called**; they are listed under `NEVER CALLED`
  with the reason they were skipped.
- 120 calls per run, at most 8 shapes per remote, 0.2 s apart, and the prober
  stops at `DURATION - 3` seconds so the report still gets written.
- If the first six calls all error, it stops instead of hammering the server.
- `mode="light"` tries only `none`, `part`, `part,origin,dir` and `origin,dir`;
  `mode="off"` calls nothing and only reports the inventory.
- `mode="all"` additionally replays the first captured packet payloads back
  into the remote that produced them - the closest thing to re-sending a shot.

The section sits second in the report, right after `SHOTS SEEN`, and its digest
is copied to the clipboard at the end when any remote answered.

## Deep scan (client code, values, heap, hidden state)

A remote dump answers "what was sent". It cannot answer "what does the rifle
actually do", because that lives in the client's own code and config tables.
The deep pass answers that, read-only, and it runs at two points:

- **At start** (cheap): listeners, loaded/running scripts, `getnilinstances`,
  hidden remotes, LogService history.
- **After the timed window** (budgeted): script files, config values, the heap.

What it produces, in report order:

| Section | What it gives you |
| --- | --- |
| `DEEP SCAN` | what the executor could actually do (`decompile=y`, `getgc=n`...), time spent, how much was cut by the budget |
| `CLIENT SCRIPTS` | every `ModuleScript`/`LocalScript` found, with the file it was saved to |
| `SCRIPT ENVIRONMENTS` | names each module exports (`Fire()`, `Config{}`) - the client-side API |
| `REMOTE LISTENERS` | for each event with handlers: the handler's `file:line` and the upvalues it closes over |
| `CONFIG TABLES` | `getgc` tables shaped like weapon stats: `{Ammo=30 Damage=34 FireRate=0.09 ...}` |
| `CONSTANT STRINGS` | string constants inside functions, counted - they name the remotes and stats |
| `INTERESTING FUNCTIONS` | functions whose constants look like weapon logic, with their `file:line` |
| `VALUE OBJECTS` | every `StringValue`/`NumberValue`/... under ReplicatedStorage, workspace and the local player, **with its value** |
| `ATTRIBUTES WITH VALUES` | every instance carrying attributes, values included |
| `HIDDEN / NIL INSTANCES` | `getnilinstances` finds, plus remotes outside the tree (which join the sweep and the direct caller) |
| `RUNNING SCRIPTS` | what `getrunningscripts`/`getloadedmodules` reported |
| `CHARACTER PARTS` | per player: every part with size/position/transparency plus attachments - the hitbox layout |
| `GAME LOG / CLIENT ERRORS` | `LogService` history + live messages + `ScriptContext.Error` |
| `CONTROLS / CAMERA` | mouse sensitivity, `MouseBehavior`, camera FOV/zoom, gravity |
| `PACKET SHAPES` | every incoming payload bucketed by length + first bytes, with a hex sample and how many position records it carries |

Scripts are written to `frontlines/dumps/scripts_<timestamp>/`:

- `NNN_<path>.lua` when the executor exposes `decompile` (readable source)
- `NNN_<path>.luac` when it only exposes `getscriptbytecode` (raw bytecode)

Writes are verified with `readfile` when it exists, so `saved=80/80` means the
files are really there. If `decompile` and `getscriptbytecode` are both missing,
the row still appears with `mode=none` so the gap is visible.

The heap scan is what usually finds the numbers: it keeps tables with at least
three numeric values whose keys match weapon words (`damage`, `firerate`,
`ammo`, `spread`, `headshot`, ...) and ranks them. If it reports `cut=true`,
raise `_G.FRONTLINES_DEEP_GC_MS` and `_G.FRONTLINES_DEEP_GC_MAX` and run again;
the scan is a prefix of the heap, so a bigger budget sees more.

## What it captures

- **Remote hooks, opt-in.** `__namecall` catches normal `remote:FireServer(...)`;
  `__index` wraps `remote.FireServer` / `remote.InvokeServer` so the common
  "cache the method and call it with a dot" pattern is still recorded, with
  return values. Both hooks self-test and say so in `HOOK DIAGNOSTICS`. They
  are off unless `_G.FRONTLINES_DUMP_HOOKS = true`, because they are what the
  net-string/tick anti-cheat reacts to (see above).
- **Every remote before the timed window** (`ReplicatedStorage`,
  `ReplicatedFirst`, `LocalPlayer`, `workspace`), with `getconnections`
  listener counts, attributes and class.
- **Argument decoding** for every call/event: types, arity histogram, samples,
  tables expanded, and `buffer` values as hex. Packed buffers are the usual
  reason a Frontlines-style dump looks empty in other dumpers.
- **Shot classification**: `PART-BASED`, `ORIGIN/DIRECTION`, `BUFFER`, `TABLE`
  or `UNKNOWN`, with a tuning hint per kind.
- **Shot evidence**: `Tool.Activated` (the generic weapon-fired signal) and
  every left click with camera position, `Mouse.Hit`/`Target`, crosshair
  raycast (new and legacy APIs) and whether an outgoing call followed.
- **World state**: every player (values, attributes, tools, hitbox parts with
  sizes), the local viewmodel/weapon if one exists, teams, Lighting, module
  scripts with bytecode sizes, ReplicatedStorage/ReplicatedFirst/StarterPack
  trees, and one live sample per second.
- **Decoded enemy movement**: the incoming state stream is decoded inside the
  script (no Python needed) into a `PACKET DECODE` timeline - timestamp,
  nearest player name, position and pose id per record - on the same client and
  server clock as everything else. Names come from the newest 1 Hz `POS`
  sample within 8 studs, so a fast-moving player can show as `?`.
- **Capture coverage**: `TIMING / IO` states packets `seen`, `written`,
  `queued`, `dropped`, `lost`, `skippedOther` and a `complete=` flag, so a run
  that lost packets says so instead of looking clean.

## Reading the report

0. `RUN HEALTH` - read this first. It is an automatic diagnosis: every line is
   either `FAIL`, `WARN` or `OK`, and each failure names the fix (aim path,
   team filter, hit registration, frame cost, packet health). If the run felt
   broken, one line here says why.
   `EXECUTOR / AGENT` comes second: whether this executor has `run_on_actor` or
   `run_on_thread` (the only way into the game's Actor), its file and UI
   helpers, and the agent's live attributes - state, heartbeat age, my team,
   silent aim state and hits - with one `OK` or `FAIL` verdict line.
   `FINAL VERDICT` is third and is the one to read: it says which click method
   fired, which feature labels a teammate, the best shoot remote with the
   evidence for it, the aim part, and the next step.
   Then the evidence sections it refers to: `SHOT AUDIT` (every click: angle,
   distance, whether the crosshair was on a body, and whether a kill-like
   score change followed - non-lethal hits cannot be seen on this client), `AIM TIMELINE` (per hold: did the angle converge, how fast,
   did it settle), `TEAM SPLIT` (every appearance signature and the side each
   body was drawn as), `FRAME BUDGET` (what each phase costs per frame) and
   `PACKET SLOTS` (live server-position tracks with a speed estimate).
1. `QUICK READ` - totals at a glance, including the `deep:` line.
2. `DIRECT CALLS` - what the dumper called by itself and what answered. A
   `REACTS` or `ANSWERS` line is the remote worth a second run; `NEVER CALLED`
   lists what was skipped on purpose and why.
3. `DEEP SCAN` and `CLIENT SCRIPTS` - what the client code is, where the saved
   files are, and which tables in `CONFIG TABLES` hold the weapon numbers.
   `VALUE OBJECTS` plus `ATTRIBUTES WITH VALUES` is the same data live.
4. `HOOK DIAGNOSTICS` - if `namecall self-test` or `index self-test` failed,
   the executor is hiding traffic and nothing else on that path matters.
   `dot-lookups > 0` means the game reads `FireServer` off the remote and calls
   it cached, which is exactly the case a namecall-only dumper misses.
5. `OUTGOING CALLS` - per remote: calls, shot-like count, types, arity,
   samples, and `InvokeServer` returns.
6. `SHOT SHAPES` - the classification that decides what a future aimbot has to
   change: a part to swap, an origin/direction to recompute, or a buffer whose
   offsets need a second dump.

Every section producer runs inside its own `pcall`: one broken line costs that
one section (`(SECTION FAILED ...)`) and the rest of the report is still written. If
the builder itself fails, the report file is still written from the live log and
starts with `FALLBACK REPORT`. A run no longer ends with no file - the 00:29 run
did exactly that, from a single boolean passed to `%s`.

If a section is empty, send `SHOTS SEEN`, `DIRECT CALLS`, `DEEP SCAN`,
`HOOK DIAGNOSTICS` and the first 40 lines of `OUTGOING CALLS`; the trees are
several thousand lines and are not needed for the first pass. For weapon
numbers, send `CONFIG TABLES` and `VALUE OBJECTS` - and the files in
`frontlines/dumps/scripts_<timestamp>/` if the executor saved them.

## The actor agent (teams, silent aim, gun mods)

The 13:21 dump settled the question: `getrenv()._G` from a normal script holds
only our own keys (`_G keys: FrontlinesDeepDump`). The game's combat code runs
inside the Actor `PlayerScripts.frontlines_client_actor`, which has its own Lua
VM. The hub now starts an agent there with `run_on_actor`, or with
`run_on_thread(getactorthreads()[1])` when the executor only has that. The agent:

- publishes `globals.sol_teams` on every `soldier_model` as the attribute
  `FL_TEAM`, and your own team as `FL_MYTEAM` on Workspace. The menu reads the
  attributes, so ESP colours are real team numbers, not appearance.
- writes `globals.fpv_sol_spread = {spread = 0}` and zeroes
  `globals.fpv_sol_recoil.attitude_delta` while those toggles are on.
- replaces `ExecutionMap[exe_func_t.SPAWN_FPV_SOL_BULLET]` with a wrapper that
  aims the bullet at the closest enemy head within 60 degrees of the view. That
  is a table entry, not a metamethod hook, so the net string order is untouched
  and the 267 tick kick has nothing to see.

If the executor has neither function, the About tab says so and nothing else
changes: the ESP falls back to appearance and the aim to the camera.

### Silent aim (the gun fix)

The 13:03 aim log showed the old failure: `mousemoverel` never turned the view
(asked 1501 degrees, got -69), the camera write moved the picture only, and 13
clicks gave 0 kills. (v1.2: spaced `mousemoverel` calls did turn the view:
10 x `mousemoverel(30,0)` turned 44.8 degrees.) The shot is not fired along
the camera. The client spawns
the bullet itself, and the agent replaces the velocity at that spawn. The speed
is kept and only the direction changes, and the camera is left alone, so the
picture no longer spins.

### Script sources

`frontlines/research/SOURCES.md` lists 11 usable sources with URLs and what each
one proves. Two are VM-obfuscated (bracehub, catto) and were not deobfuscated:
the readable ones show the same `sol_teams` and `SPAWN_FPV_SOL_BULLET` calls, so
the hub follows those. Nothing from them is copied into the hub.
