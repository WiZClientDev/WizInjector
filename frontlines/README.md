# FRONTLINES

Scripts for Roblox FRONTLINES (place `5938036553`): a **Voodo Frontlines** menu
on the Voodoo library, plus the dumper the menu was built from.

## Load

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/frontlines/scripts/frontlines_loader.lua"))()
```

That one line downloads the library, starts it, then downloads and runs the
menu. Run the menu alone if the library is already loaded:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/frontlines/scripts/frontlines_hub.lua"))()
```

The hub also downloads the library itself when `getgenv().Voodoo` is missing, so
either line works. raw.githubusercontent.com caches for a few minutes, so a
fresh push can briefly serve the old file.

## Files

| File | What it is |
| --- | --- |
| `frontlines_loader.lua` | one paste: library first, then the hub, with a small status card and a jsDelivr mirror |
| `frontlines_hub.lua` | the menu: Aim, Visuals, Movement, Dump, About |
| `frontlines_dump.lua` | the diagnostics dumper: report, packet capture, saved scripts, live log |

## The library

The menu uses **Voodoo 1.10.0**, the same file this repo keeps in
[`voodoo/scripts/Voodoo.lua`](../voodoo/scripts/Voodoo.lua), published to
[WiZClientDev/VodoRobloxStuff](https://github.com/WiZClientDev/VodoRobloxStuff)
in its `Voodoo/` folder. The hub accepts `getgenv().Voodoo` only when its
`Version` is `1.10.0`, and downloads it otherwise.

## Menu

- **Aim**: silent aim inside the game Actor (needs `run_on_actor` or
  `run_on_thread`), plus hold-to-aim with the camera.
- **Visuals**: ESP on the real `soldier_model` bodies, marker teams, all-enemies
  switch, team signature.
- **Movement**: fly, speed, bunnyhop, spin.
- **Dump**: runs `frontlines_dump.lua` and sets its `_G` knobs.
- **About**: build notes, library version, agent state, hits.

`_G.FRONTLINES_HUB` holds the settings table; `_G.FRONTLINES_HUB_UNLOAD()`
closes the menu and removes the ESP.

## Dumper

Run `frontlines_dump.lua` while a match is live. It writes
`frontlines/dumps/Frontlines_deepdump_<stamp>.txt`, `_packets_`, `_live_`, the
saved client scripts and `aimbotstuff.log`. Hooks are off by default
(`_G.FRONTLINES_DUMP_HOOKS = false`) and direct calls are off
(`_G.FRONTLINES_DIRECT = "off"`), because metamethod hooks on this game get
flagged. Read `QUICK READ`, `RUN HEALTH` and `EXECUTOR / AGENT` first.
