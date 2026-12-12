--[[
	═══════════════════════════════════════════════════════════════════════════
		V O O D O O   —   a complete, self-contained Roblox UI library
	═══════════════════════════════════════════════════════════════════════════

	Version : 1.10.0
	Style   : Voodoo — dark glass, sliding tab indicator, dense rows, accent
	          button styles, floating dropdowns, HSV colour picker, configs,
	          keybind manager.
	Motion  : a startup splash with drifting clouds, an orbit, live captions and
	          a percentage; a staggered window entrance; page crossfades and card
	          cascades; popups, dialogs, notifications, hover sheens, accordions
	          and element transitions all run on one shared motion table;
	          Library:SetAnimations(false) applies every final value immediately.
	Loader  : Loader/loader.lua is a small bootstrap script in its own folder.
	          This file starts it first: it is fetched with loadstring before
	          anything is built, draws its own progress card, fetches this file
	          with retries and a cache-bust, checks the build, then runs it and
	          a menu script. Loader/bootstrap.lua is the one paste that starts
	          that loader. Set getgenv().VoodooSkipLoader = true to build this
	          file with no loader at all.
	Loading : Library:Loading({ Title = "..." }) returns a card you drive with
	          :Step(text, progress) and :Close(); use it for your own slow work.
	Made for: executors (Solara / Wave / Delta / Fluxus / Synapse) and Studio.

	Loading
	───────
		loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/VoodoRobloxStuff/main/Voodoo/Voodoo.lua"))()
		local Library = getgenv().Voodoo   -- set by the loader when it is done

	The loader runs first, whatever you paste: this file fetches
	Loader/loader.lua with loadstring, that loader shows the progress card and
	downloads this file again, then the library is built and the menu starts.

	Run the loader directly, or its one-paste bootstrap:

		loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/VoodoRobloxStuff/main/Loader/loader.lua"))()
		loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/VoodoRobloxStuff/main/Loader/bootstrap.lua"))()

		local Window = Library:Window({
			Title = "VOODOO",
			Subtitle = "v1.10.0 — made by you",
			Icon = "rbxassetid://0",
			ToggleKey = Enum.KeyCode.RightShift,
			Theme = "Voodoo",                 -- see Library.Themes
			Accent = Color3.fromRGB(139, 92, 246),
			Size = UDim2.fromOffset(800, 540),
			Tabs = true,                      -- Main, Combat, Visuals, Movement, Misc
		})

		local Tabs = Window:DefaultTabs()     -- the same tabs, read by name
		local Section = Tabs.Combat:Section({ Title = "Aim" })

		Section:Toggle({ Title = "Aimbot", Desc = "Locks on the closest enemy",
			Default = false, Flag = "aimbot", Callback = function(state) end })

	Everything is also available in the short positional style:

		local Main = Window:Tab("Main")
		Main:Section("Combat")
		Main:Toggle("Aimbot", false, function(state) end)
		Main:Slider("FOV", 10, 400, 120, function(value) end)
		Main:Dropdown("Aim part", { "Head", "Torso" }, function(part) end)

	Element index
	─────────────
		Window :Tab / :SettingsTab / :Notify / :Dialog / :SetVisible / :Toggle
		       :SetTitle / :SetSubtitle / :SetAccent / :SetTheme / :SaveConfig
		Container (Tab / Section / Tabbox page) :
		       :Section  :Tabbox  :Label  :Paragraph  :Divider  :Button
		       :Toggle   :Slider  :Dropdown  :MultiDropdown  :Input
		       :Keybind  :ColorPicker  :PlayerList  :Progress  :Image  :Space

	Value elements return :Set(value, silent) and :Get(); layout elements expose
	their own helpers. Every element has :Destroy(), and flagged elements have a
	.Flag you can read with Library:Get(flag) / Library:Set(flag, value).

	The library is defensive: callbacks run in pcall with a notification on error,
	missing executor functions degrade instead of crashing, and :Unload() removes
	every instance, connection and Lighting effect it created.
	═══════════════════════════════════════════════════════════════════════════
]]

-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 0 — the loader starts first
-- ═══════════════════════════════════════════════════════════════════════════
-- The loader keeps its own folder (Loader/loader.lua) and is fetched here with
-- loadstring. This file starts it before it builds anything, so every way into
-- Voodoo goes through the loader's progress card, retries and mirror host.
--
-- The loader marks the copy it downloads with VoodooFromLoader, so that copy
-- builds the library instead of starting a second loader. When the loader is
-- done, getgenv().Voodoo holds the library and getgenv().VoodooLoader says how
-- the load went. Set getgenv().VoodooSkipLoader = true to build with no loader.

local VOODOO_ENV = (getgenv and getgenv()) or _G
local VOODOO_LOADER_URL = "https://raw.githubusercontent.com/WiZClientDev/VoodoRobloxStuff/main/Loader/loader.lua"

local function voodooHttpGet(url)
	local methods = {}
	if game and game.HttpGet then
		table.insert(methods, function()
			return game:HttpGet(url, true)
		end)
	end
	if request then
		table.insert(methods, function()
			return request({ Url = url, Method = "GET" }).Body
		end)
	end
	if http_request then
		table.insert(methods, function()
			return http_request({ Url = url, Method = "GET" }).Body
		end)
	end
	if syn and syn.request then
		table.insert(methods, function()
			return syn.request({ Url = url, Method = "GET" }).Body
		end)
	end
	if game and game.HttpGet then
		table.insert(methods, function()
			return game:HttpGet(url)
		end)
	end
	for _, method in ipairs(methods) do
		local ok, body = pcall(method)
		if ok and type(body) == "string" and #body > 0 then
			return body
		end
	end
	return nil
end

-- True when this run has handed over to the loader.
local function voodooPreflight()
	if not VOODOO_ENV then
		return false
	end
	if VOODOO_ENV.VoodooFromLoader then
		-- This copy came from the loader. Clear the mark, so the next direct run
		-- starts the loader again instead of building quietly.
		VOODOO_ENV.VoodooFromLoader = nil
		VOODOO_ENV.VoodooLoaderHops = nil
		return false
	end
	if VOODOO_ENV.VoodooSkipLoader then
		warn("[Voodoo] getgenv().VoodooSkipLoader is set; building without the loader")
		return false
	end
	-- Plain Studio has no game:HttpGet, so there the file has to build itself.
	if not (game and game.HttpGet) then
		return false
	end
	-- A loader that does not set VoodooFromLoader must not bounce this file
	-- back to itself forever: two hops, then the library builds on its own.
	local hops = tonumber(VOODOO_ENV.VoodooLoaderHops) or 0
	if hops >= 2 then
		warn("[Voodoo] the loader started twice; building the library directly")
		VOODOO_ENV.VoodooLoaderHops = nil
		return false
	end
	VOODOO_ENV.VoodooLoaderHops = hops + 1

	local body = voodooHttpGet(VOODOO_LOADER_URL .. "?cb=" .. tostring(os.time()))
	if not body then
		warn("[Voodoo] could not download the loader from " .. VOODOO_LOADER_URL)
		warn("[Voodoo] building the library directly")
		return false
	end
	local chunk, compileError = loadstring(body)
	if not chunk then
		warn("[Voodoo] the loader did not compile: " .. tostring(compileError))
		return false
	end
	local ran, result = pcall(chunk)
	if not ran then
		warn("[Voodoo] the loader stopped: " .. tostring(result))
		warn("[Voodoo] building the library directly")
		return false
	end
	return true
end

if voodooPreflight() then
	do
		-- The loader owns this run: it fetches this file again with the mark set,
		-- builds the library, then starts the menu.
		return nil
	end
end

-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 1 — core namespace, services, small helpers
-- ═══════════════════════════════════════════════════════════════════════════

local V = {}

V.Name = "Voodoo"
	V.Version = "1.10.0"
V.Build = "2026.12.09"
V.Debug = false

V.Elements = {}        -- element factory functions, filled in by later sections
V.Themes = {}          -- theme presets
V.Icons = {}           -- glyph fallbacks for tab icons
V.Flags = {}           -- flag -> live value
V.Keybinds = {}        -- every keybind element ever created
V.Configs = {}         -- config manager (built later)
V.Windows = {}         -- every window object
V.UnloadHooks = {}     -- functions called by Library:Unload()
V.Notifications = {}   -- live notification objects

V.State = {
	Loaded = false,
	Unloaded = false,
	Visible = true,
	Scale = 1,
	BlurEnabled = false,
	WatermarkVisible = false,
	KeybindListVisible = false,
}

V.Util = {}
V.Util.Name = "Util"

local Util = V.Util

-- typeof is a Roblox global; keep a safe fallback so the file also parses under
-- vanilla Lua (used by the offline test harness).
V.typeof = (typeof ~= nil) and typeof or type

local function getService(name)
	local ok, service = pcall(function()
		return game:GetService(name)
	end)
	if ok and service ~= nil then
		return service
	end
	ok, service = pcall(function()
		return game:FindService(name)
	end)
	if ok then
		return service
	end
	return nil
end

V.GetService = getService

local SERVICE_NAMES = {
	"Players",
	"RunService",
	"UserInputService",
	"TweenService",
	"HttpService",
	"Lighting",
	"Workspace",
	"CoreGui",
	"TextService",
	"GuiService",
	"StarterGui",
	"SoundService",
	"ContextActionService",
	"VRService",
	"ContentProvider",
	"Stats",
}

V.Services = {}
for _, serviceName in ipairs(SERVICE_NAMES) do
	V.Services[serviceName] = getService(serviceName)
end

V.Players = V.Services.Players
V.Player = V.Players and V.Players.LocalPlayer
V.Camera = V.Services.Workspace and V.Services.Workspace.CurrentCamera

-- Keep the camera/player references fresh: they are replaced on respawn and on
-- some executors after injection finishes.
if V.Services.Players then
	pcall(function()
		V.Players:GetPropertyChangedSignal("LocalPlayer"):Connect(function()
			V.Player = V.Players.LocalPlayer
		end)
	end)
end

if V.Services.Workspace then
	pcall(function()
		V.Services.Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
			V.Camera = V.Services.Workspace.CurrentCamera
		end)
	end)
end

-- Executor capability probes. Every one is wrapped: on Studio or inside a
-- sandboxed environment these simply report false and the library falls back.
V.Executor = {}

function V.Probe(name, value)
	V.Executor[name] = value ~= nil
	return value
end

V.Probe("gethui", (gethui ~= nil) and gethui or nil)
V.Probe("syn", (syn ~= nil) and syn or nil)
V.Probe("protect_gui", (protect_gui ~= nil) and protect_gui or nil)
V.Probe("setclipboard", (setclipboard ~= nil) and setclipboard or nil)
V.Probe("writefile", (writefile ~= nil) and writefile or nil)
V.Probe("readfile", (readfile ~= nil) and readfile or nil)
V.Probe("isfile", (isfile ~= nil) and isfile or nil)
V.Probe("listfiles", (listfiles ~= nil) and listfiles or nil)
V.Probe("makefolder", (makefolder ~= nil) and makefolder or nil)
V.Probe("delfile", (delfile ~= nil) and delfile or nil)
V.Probe("getcustomasset", (getcustomasset ~= nil) and getcustomasset or nil)
V.Probe("setfpscap", (setfpscap ~= nil) and setfpscap or nil)
V.Probe("queue_on_teleport", (queue_on_teleport ~= nil) and queue_on_teleport or nil)
V.Probe("hookfunction", (hookfunction ~= nil) and hookfunction or nil)
V.Probe("getconnections", (getconnections ~= nil) and getconnections or nil)

-- Clamp helper used everywhere; avoids depending on math.clamp (Luau-only name
-- differences aside, this keeps the file portable).
function Util.Clamp(value, minimum, maximum)
	if value < minimum then
		return minimum
	end
	if value > maximum then
		return maximum
	end
	return value
end

function Util.Lerp(a, b, t)
	return a + (b - a) * t
end

function Util.Round(value, step)
	if not step or step <= 0 then
		return value
	end
	local result = math.floor(value / step + 0.5) * step
	-- kill floating point dust such as 0.30000000000000004
	local magnitude = 10 ^ math.max(0, math.ceil(-(math.log(step) / math.log(10))))
	if magnitude > 1 then
		result = math.floor(result * magnitude + 0.5) / magnitude
	end
	return result
end

function Util.RoundToDecimals(value, decimals)
	decimals = decimals or 0
	local magnitude = 10 ^ decimals
	return math.floor(value * magnitude + 0.5) / magnitude
end

function Util.FormatNumber(value, decimals)
	if type(value) ~= "number" then
		return tostring(value)
	end
	if value ~= value then -- NaN
		return "0"
	end
	if value == math.huge then
		return "∞"
	end
	if value == -math.huge then
		return "-∞"
	end
	if decimals then
		return string.format("%." .. tostring(decimals) .. "f", value)
	end
	local text = string.format("%.6f", value)
	text = text:gsub("0+$", "")
	text = text:gsub("%.$", "")
	if text == "" or text == "-" then
		text = "0"
	end
	return text
end

function Util.CommaNumber(value)
	local formatted = tostring(math.floor(value + 0.5))
	local sign = ""
	if formatted:sub(1, 1) == "-" then
		sign = "-"
		formatted = formatted:sub(2)
	end
	local reversed = formatted:reverse():gsub("(%d%d%d)", "%1,")
	reversed = reversed:gsub("^,", "")
	return sign .. reversed:reverse()
end

function Util.Time()
	if tick then
		return tick()
	end
	return os.clock()
end

-- ── colour helpers ─────────────────────────────────────────────────────────

function Util.ToHex(color)
	local r = math.floor(Util.Clamp(color.R, 0, 1) * 255 + 0.5)
	local g = math.floor(Util.Clamp(color.G, 0, 1) * 255 + 0.5)
	local b = math.floor(Util.Clamp(color.B, 0, 1) * 255 + 0.5)
	return string.format("#%02X%02X%02X", r, g, b)
end

function Util.FromHex(hex)
	if type(hex) ~= "string" then
		return nil
	end
	hex = hex:gsub("%s", ""):gsub("#", "")
	if hex:sub(1, 2):lower() == "0x" then
		hex = hex:sub(3)
	end
	if #hex == 3 then
		hex = hex:sub(1, 1) .. hex:sub(1, 1)
			.. hex:sub(2, 2) .. hex:sub(2, 2)
			.. hex:sub(3, 3) .. hex:sub(3, 3)
	end
	if #hex < 6 then
		return nil
	end
	local r = tonumber(hex:sub(1, 2), 16)
	local g = tonumber(hex:sub(3, 4), 16)
	local b = tonumber(hex:sub(5, 6), 16)
	if not r or not g or not b then
		return nil
	end
	return Color3.fromRGB(r, g, b)
end

function Util.LerpColor(a, b, alpha)
	return Color3.new(
		Util.Lerp(a.R, b.R, alpha),
		Util.Lerp(a.G, b.G, alpha),
		Util.Lerp(a.B, b.B, alpha)
	)
end

function Util.Darken(color, amount)
	amount = amount or 0.1
	return Util.LerpColor(color, Color3.new(0, 0, 0), Util.Clamp(amount, 0, 1))
end

function Util.Lighten(color, amount)
	amount = amount or 0.1
	return Util.LerpColor(color, Color3.new(1, 1, 1), Util.Clamp(amount, 0, 1))
end

function Util.ContrastText(color)
	local luminance = 0.2126 * color.R + 0.7152 * color.G + 0.0722 * color.B
	if luminance > 0.55 then
		return Color3.fromRGB(18, 18, 22)
	end
	return Color3.fromRGB(255, 255, 255)
end

function Util.IsColor(value)
	if V.typeof(value) == "Color3" then
		return true
	end
	return type(value) == "table" and value.R ~= nil and value.G ~= nil and value.B ~= nil
end

function Util.IsEnumItem(value)
	return V.typeof(value) == "EnumItem"
end

-- ── instance helpers ───────────────────────────────────────────────────────

function Util.New(className, properties)
	local instance = Instance.new(className)
	if properties then
		for property, value in pairs(properties) do
			if property ~= "Parent" then
				local ok = pcall(function()
					instance[property] = value
				end)
				if not ok and V.Debug then
					warn("[Voodoo] could not set " .. tostring(property) .. " on " .. className)
				end
			end
		end
	end
	return instance
end

function Util.Set(instance, properties)
	for property, value in pairs(properties) do
		pcall(function()
			instance[property] = value
		end)
	end
	return instance
end

function Util.Corner(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 6)
	corner.Parent = instance
	return corner
end

function Util.Stroke(instance, color, thickness, transparency)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.fromRGB(255, 255, 255)
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = instance
	return stroke
end

-- A CanvasGroup lets a whole subtree fade as one layer (tab pages, the splash
-- wordmark). Returns nil on clients without the class, so callers keep a plain
-- Frame path instead of assuming GroupTransparency exists.
function Util.Canvas(parent, name)
	local ok, group = pcall(function()
		return Instance.new("CanvasGroup")
	end)
	if not ok or not group then
		return nil
	end
	group.Name = name or "Canvas"
	group.BackgroundTransparency = 1
	group.BorderSizePixel = 0
	group.Size = UDim2.fromScale(1, 1)
	group.Position = UDim2.fromOffset(0, 0)
	group.ZIndex = 1
	if parent then
		group.Parent = parent
	end
	return group
end

function Util.Pad(instance, all, overrides)
	overrides = overrides or {}
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, overrides.Top or all)
	padding.PaddingBottom = UDim.new(0, overrides.Bottom or all)
	padding.PaddingLeft = UDim.new(0, overrides.Left or all)
	padding.PaddingRight = UDim.new(0, overrides.Right or all)
	padding.Parent = instance
	return padding
end

function Util.List(instance, padding, direction)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, padding or 0)
	layout.FillDirection = direction or Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.Parent = instance
	return layout
end

function Util.Clear(parent)
	for _, child in ipairs(parent:GetChildren()) do
		-- Layout and padding objects belong to the container, not to the rows
		-- being cleared. Recreating them on every refresh would either stack
		-- every row at (0, 0) or lose the padding.
		local keep = false
		if child.IsA then
			keep = child:IsA("UIListLayout")
				or child:IsA("UIGridLayout")
				or child:IsA("UIPageLayout")
				or child:IsA("UITableLayout")
				or child:IsA("UIPadding")
		end
		if not keep then
			pcall(function()
				child:Destroy()
			end)
		end
	end
end

function Util.IsA(instance, className)
	if not instance then
		return false
	end
	local ok, result = pcall(function()
		return instance:IsA(className)
	end)
	if ok then
		return result
	end
	return instance.ClassName == className
end

-- ── tweening ───────────────────────────────────────────────────────────────
-- All animation goes through this one function so a missing TweenService (or a
-- broken one) still results in the final property values being applied.

-- Applies every property at once. Used when motion is off or the executor has
-- no TweenService, so callers always end up at their final state.
local function applyImmediate(instance, properties)
	for property, value in pairs(properties) do
		pcall(function()
			instance[property] = value
		end)
	end
end

-- Animates exactly as asked: no motion switch and no speed multiplier. Only
-- timers that must stay honest use this (a notification's lifetime).
-- TweenInfo.new throws when the style or direction is not an EnumItem of the
-- right type, and one wrong caller then kills the whole window build. Both
-- slots are checked here, so a bad value falls back instead.
local function easingStyle(value)
	local ok, enumType = pcall(function() return value.EnumType end)
	if ok and enumType == Enum.EasingStyle then return value end
	return Enum.EasingStyle.Quad
end

local function easingDirection(value)
	local ok, enumType = pcall(function() return value.EnumType end)
	if ok and enumType == Enum.EasingDirection then return value end
	return Enum.EasingDirection.Out
end

function Util.TweenRaw(instance, properties, duration, style, direction, delayTime)
	duration = duration or 0.14
	if not V.Services.TweenService then
		applyImmediate(instance, properties)
		return nil
	end
	local info = TweenInfo.new(
		duration,
		easingStyle(style),
		easingDirection(direction),
		0,
		false,
		delayTime or 0
	)
	local ok, tween = pcall(function()
		return V.Services.TweenService:Create(instance, info, properties)
	end)
	if not ok or not tween then
		applyImmediate(instance, properties)
		return nil
	end
	pcall(function()
		tween:Play()
	end)
	return tween
end

-- Every animated transition in the library goes through here, so the motion
-- switch and speed multiplier apply to hover fades too, not only Motion.To.
function Util.Tween(instance, properties, duration, style, direction, delayTime)
	duration = duration or 0.14
	if V.Motion then
		if not V.Motion.Enabled then
			applyImmediate(instance, properties)
			return nil
		end
		local speed = V.Motion.Speed or 1
		if speed > 0 then
			duration = duration / speed
		end
	end
	return Util.TweenRaw(instance, properties, duration, style, direction, delayTime)
end

-- ── motion ─────────────────────────────────────────────────────────────────
-- Every duration and easing lives here. Turning motion off applies each final
-- value immediately, and the speed multiplier scales the whole UI at once.

V.Motion = {
	Enabled = true,
	Speed = 1,
	Fast = 0.1,
	Base = 0.16,
	Slow = 0.26,
	Ease = Enum.EasingStyle.Quint,
	Soft = Enum.EasingStyle.Quad,
	Pop = Enum.EasingStyle.Back,
}

function V.Motion.Duration(seconds)
	if not V.Motion.Enabled then
		return 0
	end
	local speed = V.Motion.Speed or 1
	if speed <= 0 then
		speed = 1
	end
	return math.max(0.01, (seconds or V.Motion.Base) / speed)
end

-- Schedules a callback on the same scaled clock as the tween it accompanies
-- (restoring AutomaticSize, hiding a faded frame, destroying a popup).
function V.Motion.After(seconds, callback)
	if not callback then
		return
	end
	if not V.Motion.Enabled then
		task.delay(0, callback)
		return
	end
	task.delay(V.Motion.Duration(seconds), callback)
end

function V.Motion.Apply(instance, properties)
	applyImmediate(instance, properties)
end

-- Tween on the shared clock. Returns the tween so callers can cancel it.
function V.Motion.To(instance, properties, seconds, style, direction, delayTime)
	if not instance then
		return nil
	end
	if not V.Motion.Enabled then
		V.Motion.Apply(instance, properties)
		return nil
	end
	return V.Util.Tween(
		instance,
		properties,
		seconds or V.Motion.Base,
		style or V.Motion.Ease,
		direction or Enum.EasingDirection.Out,
		delayTime
	)
end

-- One UIScale per instance, reused so repeated pops do not stack scales.
function V.Motion.ScaleOf(instance)
	if not instance then
		return nil
	end
	local scale = instance:FindFirstChild("VoodooMotionScale")
	if not scale then
		scale = V.Util.New("UIScale", { Name = "VoodooMotionScale", Scale = 1 })
		scale.Parent = instance
	end
	return scale
end

function V.Motion.Pop(instance, from, seconds)
	local scale = V.Motion.ScaleOf(instance)
	if not scale then
		return nil
	end
	scale.Scale = from or 0.94
	return V.Motion.To(scale, { Scale = 1 }, seconds or 0.2, V.Motion.Pop)
end

-- A circle that grows out of the click point and fades away, clipped by the
-- button it belongs to. Used by buttons, tabs and the header controls.
function V.Motion.Ripple(instance, x, y, color)
	if not instance or not V.Motion.Enabled then
		return nil
	end
	local size = instance.AbsoluteSize or Vector2.new(80, 24)
	local diameter = math.max(12, math.max(size.X, size.Y) * 1.9)
	local circle = V.Util.New("Frame", {
		Name = "Ripple",
		BackgroundColor3 = color or V.Theme.Colors.Text,
		BackgroundTransparency = 0.82,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(x or 0, y or 0),
		Size = UDim2.fromOffset(2, 2),
		ZIndex = 0,
	})
	V.Util.Corner(circle, 999)
	circle.Parent = instance
	V.Motion.To(circle, {
		Size = UDim2.fromOffset(math.floor(diameter), math.floor(diameter)),
		BackgroundTransparency = 1,
	}, 0.45, V.Motion.Soft)
	V.Motion.After(0.5, function()
		pcall(function()
			circle:Destroy()
		end)
	end)
	return circle
end

-- A narrow band of light that crosses a clipped surface once. Buttons call it
-- on hover, so a pointer earns a small sweep instead of only a flat recolour.
function V.Motion.Shine(instance, color)
	if not instance or not V.Motion.Enabled then
		return nil
	end
	local existing = instance:FindFirstChild("SheenSweep")
	if existing then
		return existing
	end
	local absolute = instance.AbsoluteSize
	if V.typeof(absolute) ~= "Vector2" then
		absolute = Vector2.new(80, 32)
	end
	local width = math.max(80, absolute.X)
	local height = math.max(28, absolute.Y * 2.2)
	local sweep = V.Util.New("Frame", {
		Name = "SheenSweep",
		BackgroundColor3 = color or Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.9,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, -30, 0.5, 0),
		Size = UDim2.fromOffset(15, math.floor(height)),
		Rotation = 18,
		ZIndex = 0,
	})
	sweep.Parent = instance
	V.Motion.To(sweep, {
		Position = UDim2.new(0, width + 30, 0.5, 0),
		BackgroundTransparency = 1,
	}, 0.45, V.Motion.Soft)
	V.Motion.After(0.5, function()
		pcall(function()
			sweep:Destroy()
		end)
	end)
	return sweep
end

-- Slides a container's visible children in one after another. Used when a tab
-- page opens, so a page reads as a stack of cards settling rather than a
-- single block of text appearing at once.
function V.Motion.Cascade(container, from, step, seconds, maxItems)
	if not container or not V.Motion.Enabled then
		return
	end
	local count = 0
	step = step or 0.02
	for _, child in ipairs(container:GetChildren()) do
		if count >= (maxItems or 12) then
			break
		end
		if child:IsA("GuiObject") and child.Visible ~= false then
			count = count + 1
			local scale = V.Motion.ScaleOf(child)
			if scale then
				scale.Scale = from or 0.985
				V.Motion.To(scale, { Scale = 1 }, seconds or 0.22, V.Motion.Soft,
					Enum.EasingDirection.Out, V.Motion.Duration((count - 1) * step))
			end
		end
	end
end


-- ── signals ────────────────────────────────────────────────────────────────

local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _handlers = {}, _next = 0 }, Signal)
end

function Signal:Connect(callback)
	if type(callback) ~= "function" then
		error("Signal:Connect expects a function", 2)
	end
	local self_ = self
	self._next = self._next + 1
	local handler = {
		Index = self._next,
		Callback = callback,
		Connected = true,
	}
	function handler:Disconnect()
		if not self.Connected then
			return
		end
		self.Connected = false
		self_. _handlers[self.Index] = nil
	end
	self._handlers[handler.Index] = handler
	return handler
end

function Signal:Fire(...)
	local handlers = {}
	for _, handler in pairs(self._handlers) do
		if handler.Connected then
			table.insert(handlers, handler)
		end
	end
	table.sort(handlers, function(a, b)
		return a.Index < b.Index
	end)
	for _, handler in ipairs(handlers) do
		local ok, err = pcall(handler.Callback, ...)
		if not ok then
			warn("[Voodoo] signal handler error: " .. tostring(err))
		end
	end
end

function Signal:Once(callback)
	local connection
	connection = self:Connect(function(...)
		if connection then
			connection:Disconnect()
		end
		callback(...)
	end)
	return connection
end

function Signal:DisconnectAll()
	for index, handler in pairs(self._handlers) do
		handler.Connected = false
		self._handlers[index] = nil
	end
end

Util.Signal = Signal

-- ── maid (cleanup bag) ─────────────────────────────────────────────────────

local Maid = {}
Maid.__index = Maid

function Maid.new()
	return setmetatable({ _tasks = {} }, Maid)
end

function Maid:Add(item)
	if item == nil then
		return item
	end
	table.insert(self._tasks, item)
	return item
end

function Maid:Clean()
	local tasks = self._tasks
	self._tasks = {}
	for index = #tasks, 1, -1 do
		local task_ = tasks[index]
		local kind = type(task_)
		if kind == "function" then
			pcall(task_)
		elseif kind == "table" then
			if type(task_.Disconnect) == "function" then
				pcall(function()
					task_:Disconnect()
				end)
			elseif type(task_.Destroy) == "function" then
				pcall(function()
					task_:Destroy()
				end)
			elseif type(task_.Clean) == "function" then
				pcall(function()
					task_:Clean()
				end)
			end
		end
	end
end

Util.Maid = Maid

-- ── connections ────────────────────────────────────────────────────────────

V.Connections = {}

-- Connect a Roblox signal and keep the connection for :Unload(). The callback
-- is pcall'd so one broken listener cannot break the whole library, and the
-- connection is dropped automatically if the instance is destroyed.
function V.Connect(signal, callback)
	if not signal or not signal.Connect then
		return nil
	end
	local connection
	local ok, result = pcall(function()
		return signal:Connect(function(...)
			local success, err = pcall(callback, ...)
			if not success then
				warn("[Voodoo] connection error: " .. tostring(err))
			end
		end)
	end)
	if ok then
		connection = result
		table.insert(V.Connections, connection)
		if V.State.PendingConnections then
			table.insert(V.State.PendingConnections, connection)
		end
	end
	return connection
end

-- Connections are normally global. A capture groups those created while one
-- window/element is built, so destroying it can disconnect only its own.
function V.BeginConnectionCapture()
	local token = { Previous = V.State.PendingConnections, Connections = {} }
	V.State.PendingConnections = token.Connections
	return token
end

function V.EndConnectionCapture(token, owner)
	if not token then
		return
	end
	V.State.PendingConnections = token.Previous
	if owner and type(owner) == "table" then
		owner._Connections = owner._Connections or {}
		for _, connection in ipairs(token.Connections) do
			table.insert(owner._Connections, connection)
		end
	end
end

function V.ReleaseConnections(owner)
	local list = owner and owner._Connections
	if not list then
		return
	end
	owner._Connections = nil
	for _, connection in ipairs(list) do
		pcall(function()
			if connection.Disconnect then
				connection:Disconnect()
			end
		end)
		for index = #V.Connections, 1, -1 do
			if V.Connections[index] == connection then
				table.remove(V.Connections, index)
			end
		end
	end
end

-- Wraps an element factory so every connection it creates is owned by the
-- element it returns and is dropped on Destroy.
function V.CaptureFactory(factory)
	return function(...)
		local token = V.BeginConnectionCapture()
		local results = { pcall(factory, ...) }
		local ok = results[1]
		local value = results[2]
		V.EndConnectionCapture(token, ok and type(value) == "table" and value or nil)
		if not ok then
			error(value, 0)
		end
		return value
	end
end

function V.DisconnectAll()
	for _, connection in ipairs(V.Connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	V.Connections = {}
end

-- ── safe callback execution ────────────────────────────────────────────────

V.CallbackErrorHandler = nil

-- Runs a user callback. Any error becomes a console warning plus (optionally) a
-- notification, never a broken UI thread.
function V.Call(element, ...)
	local callback = type(element) == "table" and element.Callback or element
	if type(callback) ~= "function" then
		return
	end
	local title = (type(element) == "table" and element.Title) or "callback"
	local ok, err = pcall(callback, ...)
	if not ok then
		warn("[Voodoo] error in '" .. tostring(title) .. "': " .. tostring(err))
		if V.CallbackErrorHandler then
			pcall(V.CallbackErrorHandler, err, element)
		end
	end
end

-- ── misc ───────────────────────────────────────────────────────────────────

function Util.DeepCopy(value, seen)
	if type(value) ~= "table" then
		return value
	end
	seen = seen or {}
	if seen[value] then
		return seen[value]
	end
	local copy = {}
	seen[value] = copy
	for key, item in pairs(value) do
		copy[Util.DeepCopy(key, seen)] = Util.DeepCopy(item, seen)
	end
	return copy
end

function Util.Count(table_)
	local count = 0
	for _ in pairs(table_) do
		count = count + 1
	end
	return count
end

function Util.Keys(table_)
	local keys = {}
	for key in pairs(table_) do
		table.insert(keys, key)
	end
	return keys
end

function Util.IndexOf(list, value)
	for index, item in ipairs(list) do
		if item == value then
			return index
		end
	end
	return nil
end

function Util.TextWidth(font, size, text)
	local textService = V.Services.TextService
	if textService then
		local ok, bounds = pcall(function()
			return textService:GetTextSize(text, size, font, Vector2.new(10000, 10000))
		end)
		if ok and bounds then
			return bounds.X
		end
	end
	return #tostring(text) * size * 0.52
end

function Util.TextHeight(font, size, text, width)
	local textService = V.Services.TextService
	if textService then
		local ok, bounds = pcall(function()
			return textService:GetTextSize(text, size, font, Vector2.new(width, 10000))
		end)
		if ok and bounds then
			return bounds.Y
		end
	end
	return size + 4
end

-- Truncates a string to fit inside a pixel width, adding an ellipsis.
function Util.Truncate(text, font, size, maxWidth)
	text = tostring(text or "")
	if Util.TextWidth(font, size, text) <= maxWidth then
		return text
	end
	local low, high = 1, #text
	while low < high do
		local middle = math.floor((low + high) / 2)
		local candidate = text:sub(1, middle) .. "…"
		if Util.TextWidth(font, size, candidate) <= maxWidth then
			low = middle + 1
		else
			high = middle
		end
	end
	return text:sub(1, math.max(1, low - 1)) .. "…"
end

-- ── input key helpers ──────────────────────────────────────────────────────

local KEY_SHORT = {
	MouseButton1 = "MB1",
	MouseButton2 = "MB2",
	MouseButton3 = "MB3",
	LeftAlt = "LAlt",
	RightAlt = "RAlt",
	LeftControl = "LCtrl",
	RightControl = "RCtrl",
	LeftShift = "LShift",
	RightShift = "RShift",
	Insert = "INS",
	Delete = "DEL",
	Home = "HOME",
	End = "END",
	PageUp = "PGUP",
	PageDown = "PGDN",
	CapsLock = "CAPS",
	Escape = "ESC",
	Backspace = "BKSP",
	Return = "ENTER",
	Space = "SPACE",
	Tab = "TAB",
	Up = "UP",
	Down = "DOWN",
	Left = "LEFT",
	Right = "RIGHT",
}

function Util.KeyName(keyCode)
	if keyCode == nil then
		return "None"
	end
	local name
	if Util.IsEnumItem(keyCode) or (type(keyCode) == "table" and keyCode.EnumType ~= nil) then
		name = keyCode.Name
	elseif type(keyCode) == "string" then
		name = keyCode
	elseif type(keyCode) == "table" and keyCode.Name then
		name = keyCode.Name
	else
		return "None"
	end
	return KEY_SHORT[name] or name
end

local KEY_ALIAS = {
	MB1 = "MouseButton1",
	MB2 = "MouseButton2",
	MB3 = "MouseButton3",
	M1 = "MouseButton1",
	M2 = "MouseButton2",
}

function Util.KeyFromName(name)
	if not name or name == "None" then
		return nil
	end
	if KEY_ALIAS[name] then
		name = KEY_ALIAS[name]
	end
	if V.typeof(name) == "EnumItem" or (type(name) == "table" and name.EnumType ~= nil) then
		return name
	end
	local ok, keyCode = pcall(function()
		return Enum.KeyCode[name]
	end)
	if ok and keyCode ~= nil then
		return keyCode
	end
	local ok2, inputType = pcall(function()
		return Enum.UserInputType[name]
	end)
	if ok2 and inputType ~= nil then
		return inputType
	end
	return nil
end

-- Human readable name used in the keybind list overlay.
function Util.KeyLongName(keyCode)
	if keyCode == nil then
		return "None"
	end
	if type(keyCode) == "string" then
		return keyCode
	end
	return keyCode.Name or tostring(keyCode)
end

-- ── popup math ─────────────────────────────────────────────────────────────

-- Converts an instance's absolute position into the coordinate space of a
-- container that may be scaled by a UIScale (the window root).
function Util.AbsoluteIn(instance, container)
	local scale = V.State.Scale or 1
	local position = instance.AbsolutePosition
	local origin = container.AbsolutePosition
	if instance.AbsoluteSize == nil then
		return Vector2.new(0, 0)
	end
	return Vector2.new(
		(position.X - origin.X) / scale,
		(position.Y - origin.Y) / scale
	)
end

-- Places a popup so it grows from `anchor` (an element control) and stays
-- inside the window. Returns the chosen position and whether it opened upwards.
function Util.PlacePopup(popup, anchor, container, options)
	options = options or {}
	local gap = options.Gap or 6
	local popupSize = options.Size or Vector2.new(200, 160)
	local localAnchor = Util.AbsoluteIn(anchor, container)
	local anchorWidth = (anchor.AbsoluteSize.X / (V.State.Scale or 1))
	local containerWidth = container.AbsoluteSize.X / (V.State.Scale or 1)
	local containerHeight = container.AbsoluteSize.Y / (V.State.Scale or 1)

	local x = localAnchor.X + anchorWidth - popupSize.X
	local y = localAnchor.Y + anchor.AbsoluteSize.Y / (V.State.Scale or 1) + gap

	local opensUp = false
	if y + popupSize.Y > containerHeight - 10 then
		local above = localAnchor.Y - popupSize.Y - gap
		if above >= 10 then
			y = above
			opensUp = true
		end
	end

	x = Util.Clamp(x, 8, math.max(8, containerWidth - popupSize.X - 8))
	y = Util.Clamp(y, 8, math.max(8, containerHeight - popupSize.Y - 8))

	popup.Position = UDim2.fromOffset(math.floor(x), math.floor(y))
	return Vector2.new(x, y), opensUp
end

-- ── executor helpers ───────────────────────────────────────────────────────

function Util.Clipboard(text)
	if setclipboard then
		local ok = pcall(setclipboard, tostring(text))
		if ok then
			return true
		end
	end
	if V.Executor.syn and syn.setclipboard then
		local ok = pcall(syn.setclipboard, tostring(text))
		if ok then
			return true
		end
	end
	return false
end

function Util.HasFileIO()
	return writefile ~= nil and readfile ~= nil
end

function Util.IsMobile()
	local userInput = V.Services.UserInputService
	if not userInput then
		return false
	end
	return userInput.TouchEnabled and not userInput.MouseEnabled
end

-- ── option normalisation ───────────────────────────────────────────────────
-- The library accepts both option tables and the classic positional argument
-- style. These helpers turn the positional form into an options table so every
-- element only has to understand one shape.

function Util.IsOptions(value)
	return type(value) == "table" and (value.Title ~= nil or value.Name ~= nil or value.Text ~= nil)
end

function Util.NormalizeTitle(options, fallback)
	local title = options.Title or options.Name or options.Text or fallback
	if type(title) ~= "string" then
		title = tostring(title or "")
	end
	return title
end

function Util.TableToList(values)
	local list = {}
	if type(values) ~= "table" then
		return list
	end
	for key, value in pairs(values) do
		if type(key) == "number" then
			table.insert(list, { Label = tostring(value), Value = value })
		else
			table.insert(list, { Label = tostring(key), Value = value })
		end
	end
	table.sort(list, function(a, b)
		return tostring(a.Label) < tostring(b.Label)
	end)
	return list
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 2 — fonts, icons and the theme engine
-- ═══════════════════════════════════════════════════════════════════════════

V.Font = Enum.Font.Gotham
V.FontMedium = Enum.Font.GothamMedium
V.FontBold = Enum.Font.GothamBold
V.FontMono = Enum.Font.Code

V.TextSize = 14
V.TextSizeSmall = 12
V.TextSizeTiny = 11
V.TextSizeTitle = 15

-- Small set of glyphs so a tab can have an icon without shipping an image
-- asset that might be moderated. Pass "rbxassetid://..." as an Icon instead and
-- the library renders an ImageLabel automatically.
V.Icons = {
	star = "✦",
	home = "⌂",
	combat = "⚔",
	sword = "⚔",
	eye = "◉",
	aim = "◎",
	player = "☺",
	players = "☺",
	person = "☺",
	move = "➤",
	speed = "»",
	run = "»",
	jump = "↑",
	fly = "✈",
	world = "▣",
	map = "▣",
	visual = "◈",
	visuals = "◈",
	esp = "◈",
	misc = "☰",
	settings = "⚙",
	gear = "⚙",
	config = "⌸",
	code = "⌨",
	info = "i",
	help = "?",
	shield = "◈",
	skull = "☠",
	coin = "◉",
	bag = "▤",
	box = "▣",
	search = "⌕",
	key = "⚿",
	paint = "◐",
	theme = "◐",
	slash = "✖",
	check = "✔",
	close = "✖",
	chevron = "▾",
	dot = "•",
	bolt = "⚡",
	fire = "▲",
	heart = "♥",
	lock = "⚿",
	unlock = "⚿",
	clock = "◔",
	save = "▤",
	load = "▥",
	trash = "✖",
	plus = "+",
	minus = "−",
	warning = "!",
	error = "✖",
	success = "✔",
}

function V.Glyph(name, fallback)
	if type(name) ~= "string" then
		return fallback or ""
	end
	return V.Icons[name:lower()] or fallback or name
end

-- ── the standard tabs ──────────────────────────────────────────────────────
-- The rows a normal hub opens with, in this order. `Window({ Tabs = true })`
-- builds them with the window, and `Window:DefaultTabs()` builds them (or
-- returns the ones already there) later. Each entry is a title, or
-- `{ Title = "...", Icon = "..." }` to give one tab its own icon. The icon is
-- looked up in V.DefaultTabIcons, so editing that table changes the glyph
-- without touching the list. Edit either table before you make a window.
V.DefaultTabs = { "Main", "Combat", "Visuals", "Movement", "Misc" }
V.DefaultTabIcons = {
	Main = "star",
	Combat = "combat",
	Visuals = "eye",
	Movement = "run",
	Player = "players",
	Players = "players",
	Misc = "misc",
	Extras = "plus",
	Settings = "settings",
}

-- ── theme presets ──────────────────────────────────────────────────────────

V.Themes = {
	Voodoo = {
		Background = Color3.fromHex("#0D0E14"),
		Sidebar = Color3.fromHex("#14161D"),
		Panel = Color3.fromHex("#1A1E27"),
		PanelAlt = Color3.fromHex("#222632"),
		Hover = Color3.fromHex("#2C3140"),
		Outline = Color3.fromHex("#3A4155"),
		Divider = Color3.fromHex("#262B37"),
		Text = Color3.fromHex("#F3F4F9"),
		Muted = Color3.fromHex("#9BA2B4"),
		Dim = Color3.fromHex("#6C7387"),
		Accent = Color3.fromHex("#8B5CF6"),
		Success = Color3.fromHex("#3DDC84"),
		Warning = Color3.fromHex("#F5B53D"),
		Danger = Color3.fromHex("#F05252"),
		Shadow = Color3.fromHex("#000000"),
		Overlay = Color3.fromHex("#000000"),
		InputBg = Color3.fromHex("#141720"),
		Selection = Color3.fromHex("#32265C"),
		Scrollbar = Color3.fromHex("#111319"),
		ScrollbarThumb = Color3.fromHex("#454D64"),
	},
	Midnight = {
		Background = Color3.fromHex("#070B14"),
		Sidebar = Color3.fromHex("#050810"),
		Panel = Color3.fromHex("#0E1626"),
		PanelAlt = Color3.fromHex("#142033"),
		Hover = Color3.fromHex("#1B2A42"),
		Outline = Color3.fromHex("#1E2D45"),
		Divider = Color3.fromHex("#16233A"),
		Text = Color3.fromHex("#E6F0FF"),
		Muted = Color3.fromHex("#8FA3BF"),
		Dim = Color3.fromHex("#5F7391"),
		Accent = Color3.fromHex("#3B82F6"),
		Success = Color3.fromHex("#34D399"),
		Warning = Color3.fromHex("#FBBF24"),
		Danger = Color3.fromHex("#F87171"),
		Shadow = Color3.fromHex("#000308"),
		Overlay = Color3.fromHex("#000000"),
		InputBg = Color3.fromHex("#091120"),
		Selection = Color3.fromHex("#1B3358"),
		Scrollbar = Color3.fromHex("#0B1422"),
		ScrollbarThumb = Color3.fromHex("#24395A"),
	},
	Graphite = {
		Background = Color3.fromHex("#0E0E0E"),
		Sidebar = Color3.fromHex("#0A0A0A"),
		Panel = Color3.fromHex("#171717"),
		PanelAlt = Color3.fromHex("#1F1F1F"),
		Hover = Color3.fromHex("#282828"),
		Outline = Color3.fromHex("#2E2E2E"),
		Divider = Color3.fromHex("#222222"),
		Text = Color3.fromHex("#F4F4F5"),
		Muted = Color3.fromHex("#A1A1AA"),
		Dim = Color3.fromHex("#71717A"),
		Accent = Color3.fromHex("#D4D4D8"),
		Success = Color3.fromHex("#4ADE80"),
		Warning = Color3.fromHex("#FACC15"),
		Danger = Color3.fromHex("#EF4444"),
		Shadow = Color3.fromHex("#000000"),
		Overlay = Color3.fromHex("#000000"),
		InputBg = Color3.fromHex("#111111"),
		Selection = Color3.fromHex("#333333"),
		Scrollbar = Color3.fromHex("#141414"),
		ScrollbarThumb = Color3.fromHex("#3A3A3A"),
	},
	Blood = {
		Background = Color3.fromHex("#120808"),
		Sidebar = Color3.fromHex("#0D0505"),
		Panel = Color3.fromHex("#1B0D0D"),
		PanelAlt = Color3.fromHex("#241111"),
		Hover = Color3.fromHex("#311616"),
		Outline = Color3.fromHex("#3A1A1A"),
		Divider = Color3.fromHex("#2A1212"),
		Text = Color3.fromHex("#FCEDED"),
		Muted = Color3.fromHex("#C08F8F"),
		Dim = Color3.fromHex("#8A6060"),
		Accent = Color3.fromHex("#E03131"),
		Success = Color3.fromHex("#51CF66"),
		Warning = Color3.fromHex("#FFA94D"),
		Danger = Color3.fromHex("#FF6B6B"),
		Shadow = Color3.fromHex("#080000"),
		Overlay = Color3.fromHex("#000000"),
		InputBg = Color3.fromHex("#150909"),
		Selection = Color3.fromHex("#4A1818"),
		Scrollbar = Color3.fromHex("#180B0B"),
		ScrollbarThumb = Color3.fromHex("#4A2020"),
	},
	Ocean = {
		Background = Color3.fromHex("#06121A"),
		Sidebar = Color3.fromHex("#040D13"),
		Panel = Color3.fromHex("#0B1E29"),
		PanelAlt = Color3.fromHex("#102A38"),
		Hover = Color3.fromHex("#16374A"),
		Outline = Color3.fromHex("#1A4055"),
		Divider = Color3.fromHex("#123040"),
		Text = Color3.fromHex("#E3F6FF"),
		Muted = Color3.fromHex("#86AFC4"),
		Dim = Color3.fromHex("#5A7F92"),
		Accent = Color3.fromHex("#14B8A6"),
		Success = Color3.fromHex("#2DD4BF"),
		Warning = Color3.fromHex("#FBBF24"),
		Danger = Color3.fromHex("#FB7185"),
		Shadow = Color3.fromHex("#010A0F"),
		Overlay = Color3.fromHex("#000000"),
		InputBg = Color3.fromHex("#071821"),
		Selection = Color3.fromHex("#154C4A"),
		Scrollbar = Color3.fromHex("#081A23"),
		ScrollbarThumb = Color3.fromHex("#1E4C5E"),
	},
	Rose = {
		Background = Color3.fromHex("#150A12"),
		Sidebar = Color3.fromHex("#10070D"),
		Panel = Color3.fromHex("#1F0F1B"),
		PanelAlt = Color3.fromHex("#2A1424"),
		Hover = Color3.fromHex("#3A1B31"),
		Outline = Color3.fromHex("#451F3A"),
		Divider = Color3.fromHex("#331526"),
		Text = Color3.fromHex("#FFECF7"),
		Muted = Color3.fromHex("#CB93B4"),
		Dim = Color3.fromHex("#94677F"),
		Accent = Color3.fromHex("#F472B6"),
		Success = Color3.fromHex("#4ADE80"),
		Warning = Color3.fromHex("#FCD34D"),
		Danger = Color3.fromHex("#FB7185"),
		Shadow = Color3.fromHex("#0A0308"),
		Overlay = Color3.fromHex("#000000"),
		InputBg = Color3.fromHex("#170A13"),
		Selection = Color3.fromHex("#4E2040"),
		Scrollbar = Color3.fromHex("#190B15"),
		ScrollbarThumb = Color3.fromHex("#542546"),
	},
	Amethyst = {
		Background = Color3.fromHex("#0E0918"),
		Sidebar = Color3.fromHex("#0A0612"),
		Panel = Color3.fromHex("#170F26"),
		PanelAlt = Color3.fromHex("#201533"),
		Hover = Color3.fromHex("#2B1C45"),
		Outline = Color3.fromHex("#33224F"),
		Divider = Color3.fromHex("#251738"),
		Text = Color3.fromHex("#F1E9FF"),
		Muted = Color3.fromHex("#B49BD6"),
		Dim = Color3.fromHex("#7E679C"),
		Accent = Color3.fromHex("#A855F7"),
		Success = Color3.fromHex("#4ADE80"),
		Warning = Color3.fromHex("#FBBF24"),
		Danger = Color3.fromHex("#FB7185"),
		Shadow = Color3.fromHex("#040109"),
		Overlay = Color3.fromHex("#000000"),
		InputBg = Color3.fromHex("#110A1D"),
		Selection = Color3.fromHex("#3B1F63"),
		Scrollbar = Color3.fromHex("#120B1E"),
		ScrollbarThumb = Color3.fromHex("#3D2A5C"),
	},
	Forest = {
		Background = Color3.fromHex("#08120C"),
		Sidebar = Color3.fromHex("#050D08"),
		Panel = Color3.fromHex("#0F1F16"),
		PanelAlt = Color3.fromHex("#152C1F"),
		Hover = Color3.fromHex("#1C3B2A"),
		Outline = Color3.fromHex("#204632"),
		Divider = Color3.fromHex("#183524"),
		Text = Color3.fromHex("#E9FBEF"),
		Muted = Color3.fromHex("#8FBFA2"),
		Dim = Color3.fromHex("#639076"),
		Accent = Color3.fromHex("#22C55E"),
		Success = Color3.fromHex("#4ADE80"),
		Warning = Color3.fromHex("#FACC15"),
		Danger = Color3.fromHex("#F87171"),
		Shadow = Color3.fromHex("#010703"),
		Overlay = Color3.fromHex("#000000"),
		InputBg = Color3.fromHex("#0A1610"),
		Selection = Color3.fromHex("#1C5433"),
		Scrollbar = Color3.fromHex("#0A1710"),
		ScrollbarThumb = Color3.fromHex("#25543A"),
	},
	Light = {
		Background = Color3.fromHex("#F4F4F8"),
		Sidebar = Color3.fromHex("#FFFFFF"),
		Panel = Color3.fromHex("#FFFFFF"),
		PanelAlt = Color3.fromHex("#F0F0F5"),
		Hover = Color3.fromHex("#E8E8F0"),
		Outline = Color3.fromHex("#DCDCE6"),
		Divider = Color3.fromHex("#E8E8EF"),
		Text = Color3.fromHex("#16161C"),
		Muted = Color3.fromHex("#5F5F70"),
		Dim = Color3.fromHex("#9494A5"),
		Accent = Color3.fromHex("#7C3AED"),
		Success = Color3.fromHex("#16A34A"),
		Warning = Color3.fromHex("#D97706"),
		Danger = Color3.fromHex("#DC2626"),
		Shadow = Color3.fromHex("#8A8A99"),
		Overlay = Color3.fromHex("#101018"),
		InputBg = Color3.fromHex("#F7F7FB"),
		Selection = Color3.fromHex("#EDE4FF"),
		Scrollbar = Color3.fromHex("#F1F1F6"),
		ScrollbarThumb = Color3.fromHex("#C9C9D6"),
	},
	Mono = {
		Background = Color3.fromHex("#0A0A0A"),
		Sidebar = Color3.fromHex("#060606"),
		Panel = Color3.fromHex("#131313"),
		PanelAlt = Color3.fromHex("#1A1A1A"),
		Hover = Color3.fromHex("#242424"),
		Outline = Color3.fromHex("#2A2A2A"),
		Divider = Color3.fromHex("#1F1F1F"),
		Text = Color3.fromHex("#FAFAFA"),
		Muted = Color3.fromHex("#A3A3A3"),
		Dim = Color3.fromHex("#737373"),
		Accent = Color3.fromHex("#FFFFFF"),
		Success = Color3.fromHex("#D4D4D4"),
		Warning = Color3.fromHex("#E5E5E5"),
		Danger = Color3.fromHex("#F5F5F5"),
		Shadow = Color3.fromHex("#000000"),
		Overlay = Color3.fromHex("#000000"),
		InputBg = Color3.fromHex("#0D0D0D"),
		Selection = Color3.fromHex("#303030"),
		Scrollbar = Color3.fromHex("#101010"),
		ScrollbarThumb = Color3.fromHex("#3A3A3A"),
	},
}

V.ThemeOrder = {
	"Voodoo",
	"Midnight",
	"Amethyst",
	"Ocean",
	"Rose",
	"Forest",
	"Blood",
	"Graphite",
	"Mono",
	"Light",
}

V.AccentPresets = {
	Color3.fromHex("#8B5CF6"),
	Color3.fromHex("#6366F1"),
	Color3.fromHex("#3B82F6"),
	Color3.fromHex("#0EA5E9"),
	Color3.fromHex("#06B6D4"),
	Color3.fromHex("#14B8A6"),
	Color3.fromHex("#22C55E"),
	Color3.fromHex("#84CC16"),
	Color3.fromHex("#EAB308"),
	Color3.fromHex("#F97316"),
	Color3.fromHex("#EF4444"),
	Color3.fromHex("#EC4899"),
	Color3.fromHex("#F472B6"),
	Color3.fromHex("#A855F7"),
	Color3.fromHex("#D4D4D8"),
	Color3.fromHex("#FFFFFF"),
}

-- ── theme state ────────────────────────────────────────────────────────────

V.Theme = {
	Name = "Voodoo",
	Colors = V.Themes.Voodoo,
}

V.ThemeChanged = Util.Signal.new()

function V.AccentText()
	return V.Theme.Colors.AccentText or Util.ContrastText(V.Theme.Colors.Accent)
end

-- Every instance that should follow the theme is registered here. Switching a
-- theme walks this list once, so even a large menu recolours instantly.
V.ThemeObjects = {}
V.ThemeHooks = {}

local function resolveColor(key)
	local colors = V.Theme.Colors
	local value = colors[key]
	if value == nil then
		-- allow composite keys such as "AccentSoft"
		if key == "AccentSoft" then
			return Util.LerpColor(colors.Accent, colors.Panel, 0.72)
		elseif key == "AccentDark" then
			return Util.Darken(colors.Accent, 0.28)
		elseif key == "AccentText" then
			return Util.ContrastText(colors.Accent)
		elseif key == "Selection" then
			return Util.LerpColor(colors.Accent, colors.Panel, 0.82)
		elseif key == "PanelHover" then
			return colors.Hover
		end
		return nil
	end
	return value
end

-- Registers an instance property as themeable and applies the current value.
-- Returns the colour so callers can reuse it.
function V.Theme_(instance, property, key, transparency)
	local color = resolveColor(key)
	if color == nil then
		return nil
	end
	pcall(function()
		instance[property] = color
	end)
	table.insert(V.ThemeObjects, {
		Object = instance,
		Property = property,
		Key = key,
	})
	if transparency ~= nil then
		pcall(function()
			instance.Transparency = transparency
		end)
	end
	return color
end

V.BindTheme = V.Theme_

-- Registers a custom function that receives the colour table after a theme
-- change. Used by gradients and other multi-colour properties.
function V.ThemeHook(callback)
	table.insert(V.ThemeHooks, callback)
	pcall(callback, V.Theme.Colors)
	return callback
end

-- Re-applies the active palette to every registered object.
function V.RefreshTheme()
	local colors = V.Theme.Colors
	for index = #V.ThemeObjects, 1, -1 do
		local record = V.ThemeObjects[index]
		local object = record.Object
		if object == nil or (object.Parent == nil and record.Sticky ~= true) then
			table.remove(V.ThemeObjects, index)
		else
			local color = resolveColor(record.Key)
			if color then
				pcall(function()
					object[record.Property] = color
				end)
			end
		end
	end
	for _, hook in ipairs(V.ThemeHooks) do
		local ok = pcall(hook, colors)
		if not ok then
			warn("[Voodoo] theme hook failed")
		end
	end
	if V.ThemeChanged then
		V.ThemeChanged:Fire(V.Theme.Name, colors)
	end
end

-- Public theme API -----------------------------------------------------------

function V.SetTheme(name, silent)
	local colors
	local themeName = name

	if type(name) == "table" then
		colors = name
		themeName = name.Name or "Custom"
	else
		colors = V.Themes[name]
	end

	if type(colors) ~= "table" then
		return false
	end

	V.Theme.Colors = colors
	V.Theme.Name = themeName
	V.RefreshTheme()
	return true
end

function V.AddTheme(name, colors)
	if type(name) ~= "string" or type(colors) ~= "table" then
		return false
	end
	V.Themes[name] = colors
	if not Util.IndexOf(V.ThemeOrder, name) then
		table.insert(V.ThemeOrder, name)
	end
	return true
end

function V.SetAccent(color)
	if not Util.IsColor(color) then
		return false
	end
	V.Theme.Colors.Accent = color
	V.Theme.Colors.Selection = Util.LerpColor(color, V.Theme.Colors.Panel, 0.82)
	V.Theme.Colors.AccentText = Util.ContrastText(color)
	V.RefreshTheme()
	return true
end

function V.GetAccent()
	return V.Theme.Colors.Accent
end

-- Copies the current palette so callers cannot mutate the live theme by
-- accident.
function V.GetTheme()
	return Util.DeepCopy(V.Theme.Colors)
end

function V.GetThemeName()
	return V.Theme.Name
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 3 — root ScreenGui, layers, blur, watermark, keybind overlay
-- ═══════════════════════════════════════════════════════════════════════════

V.Layers = {}
V.Root = nil
V.Gui = nil
V.Blur = nil
V.BlurOriginal = nil

local function pickGuiParent()
	if gethui then
		local ok, hidden = pcall(gethui)
		if ok and hidden then
			return hidden
		end
	end
	local coreGui = V.Services.CoreGui
	if coreGui then
		return coreGui
	end
	if V.Player then
		local ok, playerGui = pcall(function()
			return V.Player:FindFirstChildOfClass("PlayerGui")
		end)
		if ok and playerGui then
			return playerGui
		end
	end
	return nil
end

local function protect(gui)
	if syn and syn.protect_gui then
		pcall(syn.protect_gui, gui)
		return true
	end
	if protect_gui then
		pcall(protect_gui, gui)
		return true
	end
	return false
end

-- Ensures the ScreenGui + layers exist. Safe to call many times.
function V.EnsureRoot()
	if V.Gui and V.Gui.Parent then
		return V.Gui
	end
	if V.State.Unloaded then
		return nil
	end

	local gui = V.Util.New("ScreenGui", {
		Name = "Voodoo",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 9999,
		Enabled = true,
	})

	local parent = pickGuiParent()
	local attached = false
	if parent then
		local ok = pcall(function()
			gui.Parent = parent
		end)
		attached = ok and gui.Parent ~= nil
	end
	if not attached and V.Player then
		pcall(function()
			gui.Parent = V.Player:WaitForChild("PlayerGui", 5)
		end)
	end

	protect(gui)

	local root = V.Util.New("Frame", {
		Name = "Root",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 0),
	})
	root.Parent = gui

	local scale = V.Util.New("UIScale")
	scale.Scale = V.State.Scale
	scale.Parent = root

	local windows = V.Util.New("Frame", {
		Name = "Windows",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
	})
	windows.Parent = root

	local notifications = V.Util.New("Frame", {
		Name = "Notifications",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 18),
		Size = UDim2.fromOffset(360, 640),
		ZIndex = 400,
	})
	notifications.Parent = root

	local overlays = V.Util.New("Frame", {
		Name = "Overlays",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 500,
	})
	overlays.Parent = root

	V.Gui = gui
	V.Root = root
	V.UIScale = scale
	V.Layers.Windows = windows
	V.Layers.Notifications = notifications
	V.Layers.Overlays = overlays

	-- Keep the scale in sync if somebody changes it through the settings tab.
	V.Connect(scale:GetPropertyChangedSignal("Scale"), function()
		V.State.Scale = scale.Scale
	end)

	V.SetBlur(V.State.BlurEnabled)
	return gui
end

-- ── blur ───────────────────────────────────────────────────────────────────

function V.SetBlur(enabled)
	V.State.BlurEnabled = enabled and true or false
	local lighting = V.Services.Lighting
	if not lighting then
		return
	end
	local existing = lighting:FindFirstChild("VoodooBlur")
	if enabled then
		if not existing then
			local blur = V.Util.New("BlurEffect", {
				Name = "VoodooBlur",
				Size = 24,
				Transparency = 0,
			})
			blur.Parent = lighting
			V.Blur = blur
		else
			V.Blur = existing
		end
	elseif existing then
		pcall(function()
			existing:Destroy()
		end)
		V.Blur = nil
	end
end

function V.SetScale(scale)
	scale = V.Util.Clamp(tonumber(scale) or 1, 0.6, 1.6)
	V.State.Scale = scale
	if V.UIScale then
		V.Motion.To(V.UIScale, { Scale = scale }, 0.24)
	end
	-- A larger scale shrinks the logical viewport, so existing windows may need
	-- to shrink/re-centre to keep the title bar and grip reachable.
	if V.Windows then
		for _, window in ipairs(V.Windows) do
			if window.ClampToViewport then
				pcall(window.ClampToViewport, window)
			end
		end
	end
end

function V.SetAnimations(enabled)
	-- V.Motion owns this state outright; the getters read it directly so that a
	-- manual Library.Motion.Enabled = false is reflected everywhere at once.
	V.Motion.Enabled = enabled and true or false
	return V.Motion.Enabled
end

function V.SetAnimationSpeed(speed)
	speed = V.Util.Clamp(tonumber(speed) or 1, 0.25, 3)
	V.Motion.Speed = speed
	return V.Motion.Speed
end

function V.GetAnimations()
	return V.Motion.Enabled
end

function V.GetAnimationSpeed()
	return V.Motion.Speed
end

-- ── watermark ──────────────────────────────────────────────────────────────

local watermarkFrame
local watermarkLabel
local watermarkAccent
local fpsFrames = 0
local fpsClock = 0
local fpsValue = 0

local function buildWatermark()
	if watermarkFrame and watermarkFrame.Parent then
		return watermarkFrame
	end
	V.EnsureRoot()
	if not V.Layers.Overlays then
		return nil
	end

	local frame = V.Util.New("Frame", {
		Name = "Watermark",
		BackgroundColor3 = V.Theme.Colors.Sidebar,
		BackgroundTransparency = 0.08,
		Position = UDim2.fromOffset(18, 18),
		Size = UDim2.fromOffset(10, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 600,
		Visible = V.State.WatermarkVisible,
	})
	V.Util.Corner(frame, 6)
	V.BindTheme(frame, "BackgroundColor3", "Sidebar")
	local stroke = V.Util.Stroke(frame, V.Theme.Colors.Outline, 1, 0.35)
	local padding = V.Util.Pad(frame, 4, { Left = 9, Right = 10, Top = 0, Bottom = 0 })
	frame.Parent = V.Layers.Overlays

	local accent = V.Util.New("Frame", {
		Name = "Dot",
		Size = UDim2.fromOffset(6, 6),
		Position = UDim2.new(0, 0, 0.5, -2),
		BackgroundColor3 = V.Theme.Colors.Accent,
		BorderSizePixel = 0,
	})
	V.Util.Corner(accent, 3)
	V.BindTheme(accent, "BackgroundColor3", "Accent")
	accent.Parent = frame

	local label = V.Util.New("TextLabel", {
		Name = "Text",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(11, 0),
		Size = UDim2.new(0, 0, 1, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = V.FontMedium,
		TextSize = 12,
		TextColor3 = V.Theme.Colors.Text,
		Text = "VOODOO",
		TextXAlignment = Enum.TextXAlignment.Left,
		RichText = true,
	})
	V.BindTheme(label, "TextColor3", "Text")
	label.Parent = frame

	watermarkFrame = frame
	watermarkLabel = label
	watermarkAccent = accent

	V.Connect(V.Services.RunService.RenderStepped, function(delta)
		if not frame.Visible then
			return
		end
		fpsFrames = fpsFrames + 1
		fpsClock = fpsClock + delta
		if fpsClock >= 0.5 then
			fpsValue = math.floor(fpsFrames / fpsClock + 0.5)
			fpsFrames = 0
			fpsClock = 0
		end
	end)

	local refreshClock = 0
	V.Connect(V.Services.RunService.Heartbeat, function(delta)
		if not frame.Visible then
			return
		end
		refreshClock = refreshClock + delta
		if refreshClock < 0.5 then
			return
		end
		refreshClock = 0

		local pingText = ""
		local stats = V.Services.Stats
		if stats and stats.Network and stats.Network.ServerStatsItem then
			local ok, item = pcall(function()
				return stats.Network.ServerStatsItem["Data Ping"]
			end)
			if ok and item then
				local value = item:GetValue()
				if value then
					pingText = " · " .. math.floor(value + 0.5) .. "ms"
				end
			end
		end
		local playerName = "player"
		if V.Player then
			playerName = V.Player.DisplayName or V.Player.Name or playerName
		end
		if V.State.WatermarkText then
			watermarkLabel.Text = V.State.WatermarkText
			return
		end
		local accentHex = V.Util.ToHex(V.Theme.Colors.Accent)
		accentHex = accentHex:gsub("#", "")
		watermarkLabel.Text = string.format(
			"<font color=\"#%s\"><b>VOODOO</b></font>  ·  %s  ·  %d FPS%s",
			accentHex,
			playerName,
			fpsValue,
			pingText
		)
	end)

	return frame
end

function V.SetWatermark(enabled, text)
	V.State.WatermarkVisible = enabled and true or false
	-- A visibility toggle (settings, config load) passes no text and must not
	-- discard a custom watermark. Pass false to return to the built-in readout.
	if text == false then
		V.State.WatermarkText = nil
	elseif text ~= nil then
		V.State.WatermarkText = tostring(text)
	end
	local frame = buildWatermark()
	if frame then
		if V.State.WatermarkVisible and not frame.Visible then
			frame.Visible = true
			V.Motion.Pop(frame, 0.9, 0.2)
		else
			frame.Visible = V.State.WatermarkVisible
		end
		if V.State.WatermarkText and watermarkLabel then
			watermarkLabel.Text = V.State.WatermarkText
		end
	end
	return frame
end

-- ── keybind list overlay ───────────────────────────────────────────────────

local keybindListFrame
local keybindListRows
local keybindRefreshClock = 0

local function buildKeybindList()
	if keybindListFrame and keybindListFrame.Parent then
		return keybindListFrame
	end
	V.EnsureRoot()
	if not V.Layers.Overlays then
		return nil
	end

	local frame = V.Util.New("Frame", {
		Name = "KeybindList",
		BackgroundColor3 = V.Theme.Colors.Sidebar,
		BackgroundTransparency = 0.08,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 18, 1, -18),
		Size = UDim2.fromOffset(232, 10),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 600,
		Visible = false,
	})
	V.Util.Corner(frame, 8)
	V.BindTheme(frame, "BackgroundColor3", "Sidebar")
	V.Util.Stroke(frame, V.Theme.Colors.Outline, 1, 0.35)
	V.Util.Pad(frame, 8)
	frame.Parent = V.Layers.Overlays

	local title = V.Util.New("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18),
		Font = V.FontBold,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Muted,
		Text = "KEYBINDS",
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	V.BindTheme(title, "TextColor3", "Muted")
	title.Parent = frame

	local container = V.Util.New("Frame", {
		Name = "Rows",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 20),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	container.Parent = frame

	local layout = V.Util.List(container, 3)
	layout.SortOrder = Enum.SortOrder.LayoutOrder

	local empty = V.Util.New("TextLabel", {
		Name = "Empty",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 16),
		Font = V.Font,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Dim,
		Text = "No active keybinds",
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 1,
	})
	V.BindTheme(empty, "TextColor3", "Dim")
	empty.Parent = container

	keybindListFrame = frame
	keybindListRows = container

	V.Connect(V.Services.RunService.Heartbeat, function(delta)
		if not frame.Visible then
			return
		end
		keybindRefreshClock = keybindRefreshClock + delta
		if keybindRefreshClock > 0.25 then
			keybindRefreshClock = 0
			V.RefreshKeybindList()
		end
	end)

	return frame
end

function V.RefreshKeybindList()
	if not keybindListFrame or not keybindListFrame.Visible then
		return
	end
	local container = keybindListRows
	if not container then
		return
	end

	V.Util.Clear(container)
	local shown = 0
	for _, keybind in ipairs(V.Keybinds) do
		if keybind and keybind.Visible ~= false and keybind.Key ~= nil then
			shown = shown + 1
			local row = V.Util.New("Frame", {
				Name = "Bind" .. shown,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 22),
				LayoutOrder = shown,
			})

			local chip = V.Util.New("TextLabel", {
				Name = "Key",
				BackgroundColor3 = V.Theme.Colors.PanelAlt,
				BackgroundTransparency = 0,
				Size = UDim2.fromOffset(48, 18),
				Font = V.FontMedium,
				TextSize = 11,
				TextColor3 = V.Theme.Colors.Text,
				Text = V.Util.KeyName(keybind.Key),
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			V.Util.Corner(chip, 4)
			V.BindTheme(chip, "BackgroundColor3", "PanelAlt")
			V.BindTheme(chip, "TextColor3", "Text")
			chip.Parent = row

			local active = keybind:IsActive()
			local label = V.Util.New("TextLabel", {
				Name = "Title",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(56, 0),
				Size = UDim2.new(1, -82, 1, 0),
				Font = V.Font,
				TextSize = 12,
				TextColor3 = active and V.Theme.Colors.Text or V.Theme.Colors.Muted,
				Text = tostring(keybind.Title or "Keybind"),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			label.Parent = row

			local state = V.Util.New("Frame", {
				Name = "State",
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(6, 6),
				BackgroundColor3 = active and V.Theme.Colors.Accent or V.Theme.Colors.Dim,
				BackgroundTransparency = 0,
				BorderSizePixel = 0,
			})
			V.Util.Corner(state, 3)
			state.Parent = row

			row.Parent = container
		end
	end

	if shown == 0 then
		local empty = V.Util.New("TextLabel", {
			Name = "Empty",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 16),
			Font = V.Font,
			TextSize = 11,
			TextColor3 = V.Theme.Colors.Dim,
			Text = "No active keybinds",
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 1,
		})
		V.BindTheme(empty, "TextColor3", "Dim")
		empty.Parent = container
	end
end

function V.SetKeybindListVisible(visible)
	V.State.KeybindListVisible = visible and true or false
	local frame = buildKeybindList()
	if frame then
		if V.State.KeybindListVisible and not frame.Visible then
			frame.Visible = true
			V.Motion.Pop(frame, 0.9, 0.2)
		else
			frame.Visible = V.State.KeybindListVisible
		end
		V.RefreshKeybindList()
	end
end

function V.ToggleKeybindList()
	V.SetKeybindListVisible(not V.State.KeybindListVisible)
end

-- ── teardown ───────────────────────────────────────────────────────────────

function V.DestroyRoot()
	if V.Gui then
		pcall(function()
			V.Gui:Destroy()
		end)
	end
	if V.Blur then
		pcall(function()
			V.Blur:Destroy()
		end)
	end
	V.Gui = nil
	V.Root = nil
	V.UIScale = nil
	V.Layers = {}
	watermarkFrame = nil
	watermarkLabel = nil
	keybindListFrame = nil
	keybindListRows = nil
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 4 — window chrome, sidebar, tabs, search
-- ═══════════════════════════════════════════════════════════════════════════

V.Layout = {
	SidebarWidth = 216,
	HeaderHeight = 64,
	Corner = 14,
	RowPadding = 14,
	TabHeight = 42,
	TabGap = 6,
	ContentPad = 22,
	TabIconSize = 18,
	TabTileSize = 26,
	TabPipHeight = 18,
	DragThreshold = 4,
	SnapDistance = 12,
}

-- Builds a glyph label or an image label depending on the icon string.
function V.MakeIcon(icon, size, parent)
	if type(icon) ~= "string" or icon == "" then
		return nil
	end
	local isImage = icon:match("^rbxassetid://") ~= nil
		or icon:match("^https?://") ~= nil
		or icon:match("^rbxthumb://") ~= nil

	local instance
	if isImage then
		instance = V.Util.New("ImageLabel", {
			Name = "Icon",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(size or 16, size or 16),
			Image = icon,
			ImageColor3 = V.Theme.Colors.Text,
			ScaleType = Enum.ScaleType.Fit,
		})
	else
		instance = V.Util.New("TextLabel", {
			Name = "Icon",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(size or 16, size or 16),
			Font = V.FontMedium,
			TextSize = math.floor((size or 16) * 0.86),
			TextColor3 = V.Theme.Colors.Text,
			Text = V.Glyph(icon, icon),
			RichText = false,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
		})
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

-- A white-to-grey sheen multiplied over whatever colour an instance already
-- has. Because a UIGradient multiplies the background colour instead of
-- replacing it, the surface follows the theme on its own: an accent chip gains
-- a lit top edge on every palette, and a restyle never needs a hook.
function V.Sheen(instance, rotation, strength)
	local existing = instance:FindFirstChild("Sheen")
	if existing then
		return existing
	end
	local tint = math.floor(255 * (1 - V.Util.Clamp(strength or 0.22, 0, 0.9)))
	local gradient = V.Util.New("UIGradient", {
		Name = "Sheen",
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(tint, tint, tint)),
		Rotation = rotation or 90,
	})
	gradient.Parent = instance
	return gradient
end

-- ═══════════════════════════════════════════════════════════════════════════
--  STARTUP SPLASH
-- ═══════════════════════════════════════════════════════════════════════════
-- A short full-screen intro shown once per load: the VoodooLibrary wordmark
-- rises over a dim backdrop, a progress bar fills, then the menu grows in
-- underneath it. It is skipped with `Splash = false` or when the executor has
-- no TweenService; with animations off it holds as a static card. Click or
-- press any key to skip.

V.Splash = {
	Enabled = true,
	Shown = false,
	Title = "VoodooLibrary",
	Subtitle = "By Nubbihax",
	-- Short captions that tick across the progress bar. Replace the table to
	-- make the intro report your own load steps.
	Steps = { "Loading modules", "Building interface", "Polishing details", "Ready" },
	Duration = 2.4,
	Active = false,
	Waiting = {},
	Frame = nil,
}

function V.SetSplash(enabled)
	V.Splash.Enabled = enabled and true or false
	return V.Splash.Enabled
end

function V.SetSplashText(title, subtitle)
	if title ~= nil then
		V.Splash.Title = tostring(title)
	end
	if subtitle ~= nil then
		V.Splash.Subtitle = tostring(subtitle)
	end
end

-- Pick the caption for a 0..1 progress value. The last caption is reserved for
-- a completed bar, and any table length works: a three-step intro ends on its
-- third caption, not on a fallback. Returns the text and its index.
function V.Splash.StepFor(progress)
	progress = V.Util.Clamp(tonumber(progress) or 0, 0, 1)
	local steps = V.Splash.Steps
	local count = type(steps) == "table" and #steps or 0
	if count == 0 then
		return nil, 0
	end
	local index
	if progress >= 1 then
		index = count
	elseif count == 1 then
		index = 1
	else
		-- The first count-1 captions split the climb; the final one appears
		-- only when the bar is full.
		index = math.min(count - 1, math.floor(progress * (count - 1)) + 1)
	end
	return steps[index], index
end

-- Notifications fired while the intro is up would otherwise spend their whole
-- lifetime hidden behind it; they are built when the splash leaves instead.
function V.Splash.Queue(callback)
	if not V.Splash.Active or type(callback) ~= "function" then
		return false
	end
	table.insert(V.Splash.Waiting, callback)
	return true
end

function V.Splash.Skip()
	if V.Splash.Active and V.Splash.Finish then
		V.Splash.Finish()
	end
end

function V.Splash.Play(callback, force)
	local splash = V.Splash
	local function handOver()
		if callback then
			pcall(callback)
		end
	end
	if splash.Active then
		handOver()
		return
	end
	if (not force and not splash.Enabled)
		or (not force and splash.Shown)
		or not V.Services.TweenService then
		handOver()
		return
	end

	V.EnsureRoot()
	local overlays = V.Layers.Overlays
	if not overlays then
		handOver()
		return
	end
	local instant = not V.Motion.Enabled

	-- A replay can arrive while the previous overlay is still fading out; the
	-- stale frame is destroyed here so two wordmarks never stack on screen.
	if splash.Frame then
		pcall(function()
			splash.Frame:Destroy()
		end)
		splash.Frame = nil
	end

	splash.Shown = true
	splash.Active = true
	local token = {}
	splash.Token = token

	local overlay = V.Util.New("TextButton", {
		Name = "VoodooSplash",
		BackgroundColor3 = V.Theme.Colors.Background,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Text = "",
		AutoButtonColor = false,
		Modal = true,
		ZIndex = 950,
	})
	V.BindTheme(overlay, "BackgroundColor3", "Background")
	overlay.Parent = overlays
	splash.Frame = overlay

	-- Two soft accent clouds drift behind the wordmark. They are plain frames
	-- with a round corner, so they work without an image or a shader.
	local glowA = V.Util.New("Frame", {
		Name = "GlowA",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BackgroundTransparency = 0.9,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(280, 280),
		ZIndex = 949,
	})
	V.Util.Corner(glowA, 999)
	V.BindTheme(glowA, "BackgroundColor3", "Accent")
	glowA.Parent = overlay

	local glowB = V.Util.New("Frame", {
		Name = "GlowB",
		BackgroundColor3 = V.Util.Lighten(V.Theme.Colors.Accent, 0.25),
		BackgroundTransparency = 0.93,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 90, 0.5, -30),
		Size = UDim2.fromOffset(190, 190),
		ZIndex = 949,
	})
	V.Util.Corner(glowB, 999)
	glowB.Parent = overlay

	local hasGroup = false
	local holder = V.Util.Canvas(overlay, "Wordmark")
	if holder then
		hasGroup = true
		holder.Size = UDim2.fromOffset(360, 264)
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = UDim2.fromScale(0.5, 0.5)
		holder.ZIndex = 951
		holder.GroupTransparency = 1
	else
		holder = V.Util.New("Frame", {
			Name = "Wordmark",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(360, 264),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ZIndex = 951,
		})
		holder.Parent = overlay
	end

	local tile = V.Util.New("Frame", {
		Name = "Tile",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(66, 66),
		ZIndex = 952,
	})
	V.Util.Corner(tile, 19)
	V.BindTheme(tile, "BackgroundColor3", "Accent")
	local tileStroke = V.Util.Stroke(tile, Color3.fromRGB(255, 255, 255), 1, 0.78)
	tile.Parent = holder

	local sweep = V.Util.New("UIGradient", {
		Color = ColorSequence.new(
			V.Util.Lighten(V.Theme.Colors.Accent, 0.42),
			V.Util.Darken(V.Theme.Colors.Accent, 0.32)
		),
		Rotation = 0,
	})
	sweep.Parent = tile

	local glyph = V.Util.New("TextLabel", {
		Name = "Glyph",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Font = V.FontBold,
		TextSize = 31,
		TextColor3 = V.AccentText(),
		Text = "V",
		ZIndex = 953,
	})
	glyph.Parent = tile

	-- A rounded badge glow behind the tile and a thin orbit that carries one
	-- spark around it. The orbit turns on the shared clock while the intro is up.
	local tileGlow = V.Util.New("Frame", {
		Name = "TileGlow",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BackgroundTransparency = 0.86,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 47),
		Size = UDim2.fromOffset(84, 84),
		ZIndex = 951,
	})
	V.Util.Corner(tileGlow, 24)
	V.BindTheme(tileGlow, "BackgroundColor3", "Accent")
	tileGlow.Parent = holder

	local orbit = V.Util.New("Frame", {
		Name = "Orbit",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 47),
		Size = UDim2.fromOffset(90, 90),
		ZIndex = 953,
	})
	V.Util.Corner(orbit, 999)
	local orbitStroke = V.Util.Stroke(orbit, V.Theme.Colors.Accent, 1, 0.58)
	V.BindTheme(orbitStroke, "Color", "Accent")
	orbit.Parent = holder

	local spark = V.Util.New("Frame", {
		Name = "Spark",
		BackgroundColor3 = V.Util.Lighten(V.Theme.Colors.Accent, 0.4),
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(5, 5),
		ZIndex = 954,
	})
	V.Util.Corner(spark, 999)
	spark.Parent = orbit

	local wordmark = V.Util.New("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 108),
		Size = UDim2.new(1, 0, 0, 40),
		Font = V.FontBold,
		TextSize = 32,
		TextColor3 = V.Theme.Colors.Text,
		Text = splash.Title,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
		ZIndex = 952,
	})
	local wordmarkSweep = V.Util.New("UIGradient", {
		Color = ColorSequence.new(
			V.Theme.Colors.Text,
			V.Util.LerpColor(V.Theme.Colors.Text, V.Theme.Colors.Accent, 0.65)
		),
		Rotation = 0,
	})
	wordmarkSweep.Parent = wordmark
	wordmark.Parent = holder

	local byline = V.Util.New("TextLabel", {
		Name = "Byline",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 150),
		Size = UDim2.new(1, 0, 0, 18),
		Font = V.FontMedium,
		TextSize = 12,
		TextColor3 = V.Theme.Colors.Muted,
		Text = splash.Subtitle,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
		ZIndex = 952,
	})
	V.BindTheme(byline, "TextColor3", "Muted")
	byline.Parent = holder

	local track = V.Util.New("Frame", {
		Name = "Progress",
		BackgroundColor3 = V.Theme.Colors.Outline,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 204),
		-- Full width from the first frame: the fill percentage stays honest
		-- while the track simply fades in.
		Size = UDim2.fromOffset(252, 3),
		ZIndex = 952,
	})
	V.Util.Corner(track, 2)
	V.BindTheme(track, "BackgroundColor3", "Outline")
	track.Parent = holder

	local fill = V.Util.New("Frame", {
		Name = "Fill",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 953,
	})
	V.Util.Corner(fill, 2)
	V.BindTheme(fill, "BackgroundColor3", "Accent")
	-- The fill clips a narrow band of light that crosses it while the bar
	-- climbs, so a slow intro still reads as work happening.
	fill.ClipsDescendants = true
	fill.Parent = track

	local barSheen = V.Util.New("Frame", {
		Name = "Sheen",
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.65,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(-0.3, 0, 0.5, 0),
		Size = UDim2.new(0, 30, 1, 8),
		Rotation = 20,
		ZIndex = 954,
	})
	barSheen.Parent = fill

	local versionLabel = V.Util.New("TextLabel", {
		Name = "Version",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 216),
		Size = UDim2.new(1, 0, 0, 14),
		Font = V.Font,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Dim,
		Text = "v" .. V.Version,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
		ZIndex = 952,
	})
	V.BindTheme(versionLabel, "TextColor3", "Dim")
	versionLabel.Parent = holder

	local statusLabel = V.Util.New("TextLabel", {
		Name = "Status",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.new(0.5, -126, 0, 186),
		Size = UDim2.fromOffset(160, 12),
		Font = V.FontMedium,
		TextSize = 10,
		TextColor3 = V.Theme.Colors.Muted,
		Text = string.upper(splash.Steps[1] or "Loading"),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTransparency = 1,
		ZIndex = 952,
	})
	V.BindTheme(statusLabel, "TextColor3", "Muted")
	statusLabel.Parent = holder

	local percentLabel = V.Util.New("TextLabel", {
		Name = "Percent",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(0.5, 126, 0, 186),
		Size = UDim2.fromOffset(44, 12),
		Font = V.FontMono,
		TextSize = 10,
		TextColor3 = V.Theme.Colors.Accent,
		Text = "0%",
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTransparency = 1,
		ZIndex = 952,
	})
	V.BindTheme(percentLabel, "TextColor3", "Accent")
	percentLabel.Parent = holder

	-- A live elapsed clock next to the version, so a long intro shows that it
	-- is still moving even when the bar is short.
	local elapsedLabel = V.Util.New("TextLabel", {
		Name = "Elapsed",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(0.5, 126, 0, 216),
		Size = UDim2.fromOffset(60, 14),
		Font = V.FontMono,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Dim,
		Text = "0.0s",
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTransparency = 1,
		ZIndex = 952,
	})
	V.BindTheme(elapsedLabel, "TextColor3", "Dim")
	elapsedLabel.Parent = holder

	local hint = V.Util.New("TextLabel", {
		Name = "Hint",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 238),
		Size = UDim2.new(1, 0, 0, 12),
		Font = V.Font,
		TextSize = 10,
		TextColor3 = V.Theme.Colors.Dim,
		Text = "Click or press any key to skip",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTransparency = 1,
		ZIndex = 952,
	})
	V.BindTheme(hint, "TextColor3", "Dim")
	hint.Parent = holder

	-- Entrance: the panel fades up, the tile springs to full size, the wordmark
	-- and byline rise into place, then the bar fills. Click or any key skips.
	local holderScale = V.Motion.ScaleOf(holder)
	holderScale.Scale = 0.9
	local tileScale = V.Motion.ScaleOf(tile)
	tileScale.Scale = 0.6
	-- The mark flips upright as the tile springs in.
	tile.Rotation = -75
	local glowScaleA = V.Motion.ScaleOf(glowA)
	glowScaleA.Scale = 0.55
	local glowScaleB = V.Motion.ScaleOf(glowB)
	glowScaleB.Scale = 0.7
	V.Motion.To(overlay, { BackgroundTransparency = 0 }, 0.3)
	if hasGroup then
		V.Motion.To(holder, { GroupTransparency = 0 }, 0.4)
	end
	V.Motion.To(holderScale, { Scale = 1 }, 0.6, V.Motion.Pop)
	V.Motion.To(glowScaleA, { Scale = 1 }, 1.1, V.Motion.Pop)
	V.Motion.To(glowScaleB, { Scale = 1 }, 1.2, V.Motion.Pop)
	V.Motion.To(tileScale, { Scale = 1 }, 0.55, V.Motion.Pop, Enum.EasingDirection.Out, V.Motion.Duration(0.1))
	V.Motion.To(tile, { Rotation = 0 }, 0.6, V.Motion.Pop, Enum.EasingDirection.Out, V.Motion.Duration(0.1))
	V.Motion.To(sweep, { Rotation = 180 }, splash.Duration - 0.2, V.Motion.Soft)
	V.Motion.To(wordmarkSweep, { Rotation = 160 }, math.max(0.8, splash.Duration - 0.4), V.Motion.Soft)
	-- TweenInfo delays are absolute while durations are scaled, so every stagger
	-- delay goes through Motion.Duration too; otherwise the fill and the hold
	-- drift apart at any speed other than 100%.
	V.Motion.To(wordmark, {
		TextTransparency = 0,
		Position = UDim2.fromOffset(0, 100),
	}, 0.5, V.Motion.Quint, Enum.EasingDirection.Out, V.Motion.Duration(0.24))
	V.Motion.To(byline, {
		TextTransparency = 0,
		Position = UDim2.fromOffset(0, 142),
	}, 0.5, V.Motion.Quint, Enum.EasingDirection.Out, V.Motion.Duration(0.34))
	-- Fill time follows the configured intro length, so a shorter or longer
	-- splash still ends with a complete bar instead of showing 40%.
	local fillStart = math.max(0.05, splash.Duration * 0.26)
	local fillSpan = math.max(0.2, splash.Duration * 0.62)
	V.Motion.To(track, { BackgroundTransparency = 0.5 }, 0.35, V.Motion.Soft, Enum.EasingDirection.Out, V.Motion.Duration(0.3))
	V.Motion.To(fill, { Size = UDim2.fromScale(1, 1) }, fillSpan, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, V.Motion.Duration(fillStart))
	V.Motion.To(versionLabel, { TextTransparency = 0.45 }, 0.4, V.Motion.Soft, Enum.EasingDirection.Out, V.Motion.Duration(0.8))
	V.Motion.To(elapsedLabel, { TextTransparency = 0.4 }, 0.4, V.Motion.Soft, Enum.EasingDirection.Out, V.Motion.Duration(0.9))
	V.Motion.To(statusLabel, { TextTransparency = 0 }, 0.35, V.Motion.Soft, Enum.EasingDirection.Out, V.Motion.Duration(0.45))
	V.Motion.To(percentLabel, { TextTransparency = 0 }, 0.35, V.Motion.Soft, Enum.EasingDirection.Out, V.Motion.Duration(0.45))
	V.Motion.To(hint, { TextTransparency = 0.55 }, 0.45, V.Motion.Soft, Enum.EasingDirection.Out, V.Motion.Duration(0.9))

	-- One render loop drives everything that has to keep moving while the intro
	-- is up: the orbit, the drifting clouds, the breathing tile glow and the
	-- honest percentage. It is owned by this splash token and disconnected in
	-- finish(), so a replay or a skip cannot leave it running.
	local tickConnection
	if not instant and V.Services.RunService and V.Services.RunService.RenderStepped then
		local started = os.clock()
		local fillDelay = V.Motion.Duration(fillStart)
		local fillTime = V.Motion.Duration(fillSpan)
		local lastStep = 0
		tickConnection = V.Connect(V.Services.RunService.RenderStepped, function()
			if splash.Token ~= token or not splash.Active then
				return
			end
			local elapsed = os.clock() - started
			local wave = elapsed
			orbit.Rotation = (wave * 70) % 360
			glowA.Position = UDim2.new(0.5, math.floor(math.sin(wave * 0.8) * 64), 0.5, math.floor(math.cos(wave * 0.6) * 42))
			glowB.Position = UDim2.new(0.5, math.floor(math.cos(wave * 0.55) * 116), 0.5, math.floor(math.sin(wave * 0.75) * 58))
			glowA.BackgroundTransparency = 0.9 + math.sin(wave * 1.4) * 0.03
			glowB.BackgroundTransparency = 0.92 + math.cos(wave * 1.2) * 0.025
			tileGlow.BackgroundTransparency = 0.84 + math.sin(wave * 2.2) * 0.04
			spark.BackgroundTransparency = 0.05 + math.sin(wave * 3) * 0.15

			local progress = 0
			if elapsed > fillDelay then
				progress = V.Util.Clamp((elapsed - fillDelay) / math.max(0.05, fillTime), 0, 1)
			end
			percentLabel.Text = math.floor(progress * 100 + 0.5) .. "%"
			elapsedLabel.Text = string.format("%.1fs", elapsed)
			hint.TextTransparency = 0.5 + math.sin(wave * 1.7) * 0.12
			barSheen.Position = UDim2.new(-0.35 + ((wave * 0.6) % 1) * 1.7, 0, 0.5, 0)
			barSheen.BackgroundTransparency = 0.62 + math.sin(wave * 3.6) * 0.12
			local caption, stepIndex = V.Splash.StepFor(progress)
			if stepIndex ~= lastStep then
				lastStep = stepIndex
				statusLabel.Text = string.upper(tostring(caption or "Loading"))
				-- Each new caption lands with a short fade instead of a swap.
				statusLabel.TextTransparency = 0.45
				V.Motion.To(statusLabel, { TextTransparency = 0 }, 0.26, V.Motion.Soft)
			end
		end)
	end

	local connections = {}
	local function bind(signal, handler)
		local connection = V.Connect(signal, handler)
		if connection then
			table.insert(connections, connection)
		end
	end
	bind(overlay.MouseButton1Click, function()
		splash.Skip()
	end)
	bind(V.Services.UserInputService and V.Services.UserInputService.InputBegan, function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.Keyboard
			or input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			splash.Skip()
		end
	end)

	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		if tickConnection then
			pcall(function()
				tickConnection:Disconnect()
			end)
			tickConnection = nil
		end
		splash.Active = false
		if splash.Token == token then
			splash.Token = nil
		end
		for _, connection in ipairs(connections) do
			pcall(function()
				connection:Disconnect()
			end)
		end
		connections = {}
		local waiting = splash.Waiting
		splash.Waiting = {}
		if not V.State.Unloaded then
			-- The reveal delay below starts the window entrance a beat into the
			-- fade, so it is not spent behind an opaque overlay.
			if callback then
				local ok, err = pcall(callback)
				if not ok then
					warn("[Voodoo] splash callback error: " .. tostring(err))
				end
				callback = nil
			end
			-- Queued toasts obey the same cap as every other notification.
			for _, fn in ipairs(waiting) do
				V.DeliverNotification(fn)
			end
		end
		local function dispose()
			if splash.Frame == overlay then
				splash.Frame = nil
			end
			if splash.Finish == finish then
				splash.Finish = nil
			end
			pcall(function()
				overlay:Destroy()
			end)
		end
		if instant then
			dispose()
			return
		end
		V.Motion.To(overlay, { BackgroundTransparency = 1 }, 0.34, V.Motion.Soft, Enum.EasingDirection.In)
		V.Motion.To(holderScale, { Scale = 1.03 }, 0.3, V.Motion.Soft, Enum.EasingDirection.In)
		-- The clouds sit beside the holder, so they need their own exit fade in
		-- both the CanvasGroup and the fallback path.
		V.Motion.To(glowA, { BackgroundTransparency = 1 }, 0.24)
		V.Motion.To(glowB, { BackgroundTransparency = 1 }, 0.24)
		if hasGroup then
			V.Motion.To(holder, { GroupTransparency = 1 }, 0.26)
		else
			-- No CanvasGroup: fade the pieces so the fallback exit is not a pop.
			local pieces = {
				{ wordmark, "TextTransparency" },
				{ byline, "TextTransparency" },
				{ versionLabel, "TextTransparency" },
				{ statusLabel, "TextTransparency" },
				{ percentLabel, "TextTransparency" },
				{ elapsedLabel, "TextTransparency" },
				{ barSheen, "BackgroundTransparency" },
				{ hint, "TextTransparency" },
				{ glyph, "TextTransparency" },
				{ tile, "BackgroundTransparency" },
				{ tileStroke, "Transparency" },
				{ tileGlow, "BackgroundTransparency" },
				{ orbitStroke, "Transparency" },
				{ spark, "BackgroundTransparency" },
				{ track, "BackgroundTransparency" },
				{ fill, "BackgroundTransparency" },
			}
			for _, piece in ipairs(pieces) do
				V.Motion.To(piece[1], { [piece[2]] = 1 }, 0.22)
			end
		end
		V.Motion.After(0.36, dispose)
	end
	splash.Finish = finish

	if instant then
		-- Animations are off: hold the finished card for the configured time,
		-- then hand over without a transition. The dynamic labels still show a
		-- complete state instead of a frozen zero.
		percentLabel.Text = "100%"
		statusLabel.Text = "READY"
		hint.TextTransparency = 0.55
		elapsedLabel.TextTransparency = 0.4
		elapsedLabel.Text = string.format("%.1fs", splash.Duration)
		barSheen.BackgroundTransparency = 0.7
		orbit.Rotation = 45
		task.delay(splash.Duration, function()
			if splash.Token == token then
				finish()
			end
		end)
	else
		V.Motion.After(splash.Duration, function()
			if splash.Token == token then
				finish()
			end
		end)
	end
end

-- ═══════════════════════════════════════════════════════════════════════════
--  LOADING CARD
-- ═══════════════════════════════════════════════════════════════════════════
-- A small blocking card for work a script does after the menu is up: fetch a
-- module, build a list, wait for an asset. It shows a turning ring, a caption,
-- a percentage and a bar. The caller drives it one step at a time:
--
--     local card = Library:Loading({ Title = "Fetching data" })
--     card:Step("Downloading", 0.4)
--     card:Step("Parsing", 0.8)
--     card:Close()
--
-- One card is live at a time; a second call replaces the first without a
-- transition. `Cancel` adds an Escape binding that calls back and closes.

V.Loading = {
	Active = nil,
	Title = "Loading",
	Text = "Working",
}

local Loading = {}
Loading.__index = Loading
V.LoadingClass = Loading

function Loading:SetTitle(text)
	if self.TitleLabel and not self.Closed then
		self.TitleLabel.Text = tostring(text or "")
	end
	return self
end

function Loading:SetText(text)
	if not self.TextLabel or self.Closed then
		return self
	end
	self.TextLabel.Text = tostring(text or "")
	-- A caption that fades in reads as a new step, not a flicker.
	self.TextLabel.TextTransparency = 0.45
	V.Motion.To(self.TextLabel, { TextTransparency = 0 }, 0.24, V.Motion.Soft)
	return self
end

function Loading:SetProgress(value, text)
	value = V.Util.Clamp(tonumber(value) or 0, 0, 1)
	self.Progress = value
	if self.PercentLabel then
		self.PercentLabel.Text = math.floor(value * 100 + 0.5) .. "%"
	end
	if self.Fill and not self.Closed then
		V.Motion.To(self.Fill, { Size = UDim2.fromScale(value, 1) }, 0.28, V.Motion.Soft)
	end
	if text ~= nil then
		self:SetText(text)
	end
	return self
end

function Loading:SetHint(text)
	if self.HintLabel and not self.Closed then
		self.HintLabel.Text = tostring(text or "")
	end
	return self
end

function Loading:GetElapsed()
	return (self.Opened and (os.clock() - self.Opened)) or 0
end

function Loading:Step(text, progress)
	if progress ~= nil then
		return self:SetProgress(progress, text)
	end
	return self:SetText(text)
end

function Loading:GetProgress()
	return self.Progress or 0
end

function Loading:IsOpen()
	return not self.Closed
end

function Loading:Destroy()
	-- Used by unload and by a replacement card: no fade, no callback.
	self.Closed = true
	if self.Connection then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
	if self.CancelConnection then
		pcall(function()
			self.CancelConnection:Disconnect()
		end)
		self.CancelConnection = nil
	end
	if V.Loading.Active == self then
		V.Loading.Active = nil
	end
	local overlay = self.Frame
	self.Frame = nil
	if overlay then
		pcall(function()
			overlay:Destroy()
		end)
	end
	return self
end

function Loading:Close(callback)
	if self.Closed then
		if callback then
			pcall(callback)
		end
		return self
	end
	self.Closed = true
	if self.Connection then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
	if self.CancelConnection then
		pcall(function()
			self.CancelConnection:Disconnect()
		end)
		self.CancelConnection = nil
	end
	if V.Loading.Active == self then
		V.Loading.Active = nil
	end
	if self.PercentLabel then
		self.PercentLabel.Text = "100%"
	end
	local overlay, group, card = self.Frame, self.Group, self.Card
	local function dispose()
		if self.Frame then
			self.Frame = nil
			if overlay then
				pcall(function()
					overlay:Destroy()
				end)
			end
		end
		if callback then
			pcall(callback)
		end
	end
	if not overlay or not V.Motion.Enabled then
		dispose()
		return self
	end
	V.Motion.To(overlay, { BackgroundTransparency = 1 }, 0.2)
	if group then
		V.Motion.To(group, { GroupTransparency = 1 }, 0.2)
	else
		for _, piece in ipairs(self.Pieces) do
			V.Motion.To(piece[1], { [piece[2]] = 1 }, 0.18)
		end
	end
	if card then
		local scale = card:FindFirstChild("VoodooMotionScale")
		if scale then
			V.Motion.To(scale, { Scale = 0.96 }, 0.2, V.Motion.Soft)
		end
	end
	V.Motion.After(0.26, dispose)
	return self
end

function V.CreateLoading(options)
	if type(options) ~= "table" then
		options = { Title = options and tostring(options) or V.Loading.Title }
	end

	local previous = V.Loading.Active
	if previous then
		previous:Destroy()
	end

	local handle = setmetatable({
		Progress = 0,
		Closed = false,
		Opened = os.clock(),
		Options = options,
		Pieces = {},
	}, Loading)

	V.EnsureRoot()
	local overlays = V.Layers.Overlays
	if not overlays then
		-- Nothing to draw on: the handle still answers every call, so a caller
		-- can run the same code with or without a GUI root.
		return handle
	end

	local overlay = V.Util.New("TextButton", {
		Name = "VoodooLoading",
		BackgroundColor3 = Color3.fromRGB(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Text = "",
		AutoButtonColor = false,
		Modal = true,
		ZIndex = 880,
	})
	overlay.Parent = overlays
	handle.Frame = overlay

	-- The splash sits above this card (ZIndex 950), so a loading card shown
	-- before the intro plays never covers the wordmark.
	local group = V.Util.Canvas(overlay, "LoadingGroup")
	if group then
		group.ZIndex = 881
		group.GroupTransparency = 1
		handle.Group = group
	end
	local parent = group or overlay

	local card = V.Util.New("Frame", {
		Name = "Card",
		BackgroundColor3 = V.Theme.Colors.Background,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(348, 128),
		ZIndex = 882,
	})
	V.Util.Corner(card, 12)
	local cardStroke = V.Util.Stroke(card, V.Theme.Colors.Outline, 1, 0.3)
	V.BindTheme(card, "BackgroundColor3", "Background")
	V.BindTheme(cardStroke, "Color", "Outline")
	card.Parent = parent
	handle.Card = card

	-- The ring is a corner-rounded frame with an accent stroke and one dot at
	-- its top edge. Rotating the frame turns the dot around the ring.
	local ring = V.Util.New("Frame", {
		Name = "Spinner",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(20, 20),
		Size = UDim2.fromOffset(30, 30),
		ZIndex = 883,
	})
	V.Util.Corner(ring, 999)
	local ringStroke = V.Util.Stroke(ring, V.Theme.Colors.Accent, 2, 0.72)
	V.BindTheme(ringStroke, "Color", "Accent")
	local dot = V.Util.New("Frame", {
		Name = "Dot",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(6, 6),
		ZIndex = 884,
	})
	V.Util.Corner(dot, 999)
	V.BindTheme(dot, "BackgroundColor3", "Accent")
	dot.Parent = ring
	ring.Parent = card

	local titleLabel = V.Util.New("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(62, 19),
		Size = UDim2.new(1, -112, 0, 18),
		Font = V.FontBold,
		TextSize = 14,
		TextColor3 = V.Theme.Colors.Text,
		Text = tostring(options.Title or V.Loading.Title),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 883,
	})
	V.BindTheme(titleLabel, "TextColor3", "Text")
	titleLabel.Parent = card
	handle.TitleLabel = titleLabel

	local percentLabel = V.Util.New("TextLabel", {
		Name = "Percent",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 21),
		Size = UDim2.fromOffset(48, 14),
		Font = V.FontMono,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Accent,
		Text = "0%",
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 883,
	})
	V.BindTheme(percentLabel, "TextColor3", "Accent")
	percentLabel.Parent = card
	handle.PercentLabel = percentLabel

	local textLabel = V.Util.New("TextLabel", {
		Name = "Status",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(62, 40),
		Size = UDim2.new(1, -112, 0, 14),
		Font = V.FontMedium,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Muted,
		Text = tostring(options.Text or V.Loading.Text),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 883,
	})
	V.BindTheme(textLabel, "TextColor3", "Muted")
	textLabel.Parent = card
	handle.TextLabel = textLabel

	local track = V.Util.New("Frame", {
		Name = "Track",
		BackgroundColor3 = V.Theme.Colors.Outline,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(20, 78),
		Size = UDim2.new(1, -40, 0, 4),
		ZIndex = 883,
	})
	V.Util.Corner(track, 2)
	V.BindTheme(track, "BackgroundColor3", "Outline")
	track.ClipsDescendants = true
	track.Parent = card

	local fill = V.Util.New("Frame", {
		Name = "Fill",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 884,
	})
	V.Util.Corner(fill, 2)
	V.BindTheme(fill, "BackgroundColor3", "Accent")
	fill.ClipsDescendants = true
	fill.Parent = track
	handle.Fill = fill

	local sheen = V.Util.New("Frame", {
		Name = "Sheen",
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(-0.4, 0, 0.5, 0),
		Size = UDim2.new(0, 26, 1, 8),
		Rotation = 20,
		ZIndex = 885,
	})
	sheen.Parent = fill

	local hintText = options.Hint
	if hintText == nil then
		hintText = (type(options.Cancel) == "function") and "Press Escape to cancel" or ""
	end
	local hintLabel = V.Util.New("TextLabel", {
		Name = "Hint",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(20, 94),
		Size = UDim2.new(1, -130, 0, 12),
		Font = V.Font,
		TextSize = 10,
		TextColor3 = V.Theme.Colors.Dim,
		Text = hintText,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 883,
	})
	V.BindTheme(hintLabel, "TextColor3", "Dim")
	hintLabel.Parent = card
	handle.HintLabel = hintLabel

	-- A live clock answers the first question a blocked user asks: how long has
	-- this been running? The hint keeps the left side, the clock the right.
	local clockLabel = V.Util.New("TextLabel", {
		Name = "Elapsed",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, 94),
		Size = UDim2.fromOffset(90, 12),
		Font = V.FontMono,
		TextSize = 10,
		TextColor3 = V.Theme.Colors.Dim,
		Text = "0.0s",
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 883,
	})
	V.BindTheme(clockLabel, "TextColor3", "Dim")
	clockLabel.Parent = card
	handle.ClockLabel = clockLabel

	handle.Pieces = {
		{ titleLabel, "TextTransparency" },
		{ textLabel, "TextTransparency" },
		{ percentLabel, "TextTransparency" },
		{ hintLabel, "TextTransparency" },
		{ clockLabel, "TextTransparency" },
		{ card, "BackgroundTransparency" },
		{ cardStroke, "Transparency" },
		{ ringStroke, "Transparency" },
		{ dot, "BackgroundTransparency" },
		{ track, "BackgroundTransparency" },
		{ fill, "BackgroundTransparency" },
		{ sheen, "BackgroundTransparency" },
	}

	V.Loading.Active = handle

	-- Entrance: the dim layer fades in, the card springs from 94% and its
	-- contents fade as one layer when the client has CanvasGroup.
	V.Motion.To(overlay, { BackgroundTransparency = 0.55 }, 0.22)
	if group then
		V.Motion.To(group, { GroupTransparency = 0 }, 0.24)
	end
	local scale = V.Motion.ScaleOf(card)
	scale.Scale = 0.94
	V.Motion.To(scale, { Scale = 1 }, 0.26, V.Motion.Pop)

	if type(options.Cancel) == "function" and V.Services.UserInputService then
		handle.CancelConnection = V.Connect(V.Services.UserInputService.InputBegan, function(input, processed)
			if processed or handle.Closed then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				pcall(options.Cancel)
				handle:Close()
			end
		end)
	end

	if V.Services.RunService and V.Services.RunService.RenderStepped and V.Motion.Enabled then
		local started = os.clock()
		handle.Connection = V.Connect(V.Services.RunService.RenderStepped, function()
			if handle.Closed then
				return
			end
			local wave = os.clock() - started
			ring.Rotation = (wave * 230) % 360
			dot.BackgroundTransparency = 0.05 + math.sin(wave * 5) * 0.12
			sheen.Position = UDim2.new(-0.4 + ((wave * 0.55) % 1) * 1.8, 0, 0.5, 0)
			clockLabel.Text = string.format("%.1fs", os.clock() - (handle.Opened or started))
		end)
	end

	handle:SetProgress(options.Progress or 0)
	return handle
end

local function normalizeWindowOptions(first, second)
	local options = {}

	if type(first) == "string" then
		options.Title = first
		options.Subtitle = second
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	options.Title = options.Title or options.Name or "Voodoo"
	options.Subtitle = options.Subtitle or options.SubTitle or options.Description or ""
	options.Theme = options.Theme or V.Theme.Name
	options.Accent = options.Accent
	options.Icon = options.Icon or options.Logo
	options.Size = options.Size or UDim2.fromOffset(800, 540)
	options.MinSize = options.MinSize or Vector2.new(600, 420)
	options.MaxSize = options.MaxSize or Vector2.new(1620, 1120)
	-- A maximum smaller than the minimum would invert every clamp that folds
	-- the two together. Put the pair in order instead of refusing the window.
	local minX = math.min(options.MinSize.X, options.MaxSize.X)
	local minY = math.min(options.MinSize.Y, options.MaxSize.Y)
	local maxX = math.max(options.MinSize.X, options.MaxSize.X)
	local maxY = math.max(options.MinSize.Y, options.MaxSize.Y)
	options.MinSize = Vector2.new(minX, minY)
	options.MaxSize = Vector2.new(maxX, maxY)
	options.ToggleKey = options.ToggleKey
	options.MouseIcon = (options.MouseIcon ~= false)
	options.User = options.User or {}

	if options.ToggleKey == nil then
		options.ToggleKey = V.Util.KeyFromName("RightShift")
	end

	return options
end

-- ── tab creation ───────────────────────────────────────────────────────────

local function createTab(window, first, second)
	local _capture = V.BeginConnectionCapture()
	local options = {}
	if type(first) == "string" then
		options.Title = first
		options.Icon = second
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end
	options.Title = options.Title or options.Name or "Tab"
	options.Icon = options.Icon
	options.Desc = options.Desc or options.Description
	options.IsSettingsTab = options.IsSettingsTab == true

	local tab = {
		Window = window,
		Title = options.Title,
		Name = options.Title,
		Icon = options.Icon,
		Desc = options.Desc,
		Sections = {},
		Order = 0,
		Selected = false,
		IsSettingsTab = options.IsSettingsTab,
		Locked = options.Locked or false,
		Index = #window.Tabs + 1,
	}

	-- The page: one ScrollingFrame per tab, so every tab remembers its scroll.
	local page = V.Util.New("ScrollingFrame", {
		Name = "Page_" .. options.Title,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 0),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = V.Theme.Colors.ScrollbarThumb,
		ScrollBarImageTransparency = 0.2,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
		Visible = false,
	})

	-- Pages fade through each other on clients that have CanvasGroup; elsewhere
	-- the group is nil and tabs swap exactly as before.
	local pageGroup = V.Util.Canvas(window.Body, "PageGroup_" .. options.Title)
	if pageGroup then
		pageGroup.Visible = false
		page.Parent = pageGroup
		tab.PageGroup = pageGroup
	else
		page.Parent = window.Body
	end

	local content = V.Util.New("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	content.Parent = page
	V.Util.Pad(content, 0, { Left = V.Layout.ContentPad, Right = 14, Top = 14, Bottom = 24 })
	local layout = V.Util.List(content, V.Layout.RowPadding)
	layout.SortOrder = Enum.SortOrder.LayoutOrder

	tab.Page = page
	tab.Content = content
	tab.Layout = layout
	tab.Window = window

	-- An empty tab used to be a void the size of the window. Give it a quiet
	-- placeholder that removes itself from the layout once content arrives.
	local emptyState = V.Util.New("Frame", {
		Name = "EmptyState",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 230),
		LayoutOrder = 0,
	})

	local emptyIcon = V.Util.New("TextLabel", {
		Name = "Icon",
		BackgroundColor3 = V.Theme.Colors.Panel,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 26),
		Size = UDim2.fromOffset(44, 44),
		Font = V.FontBold,
		TextSize = 20,
		TextColor3 = V.Theme.Colors.Accent,
		Text = "✦",
	})
	V.Util.Corner(emptyIcon, 12)
	V.BindTheme(emptyIcon, "BackgroundColor3", "Panel")
	V.BindTheme(emptyIcon, "TextColor3", "Accent")
	emptyIcon.Parent = emptyState

	local emptyTitle = V.Util.New("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 84),
		Size = UDim2.new(1, -40, 0, 18),
		Font = V.FontBold,
		TextSize = 14,
		TextColor3 = V.Theme.Colors.Muted,
		Text = "Nothing here yet",
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	V.BindTheme(emptyTitle, "TextColor3", "Muted")
	emptyTitle.Parent = emptyState

	local emptyHint = V.Util.New("TextLabel", {
		Name = "Hint",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 106),
		Size = UDim2.new(1, -60, 0, 16),
		Font = V.Font,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Dim,
		Text = "Add content with Tab:Section({ Title = \"Combat\" })",
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	V.BindTheme(emptyHint, "TextColor3", "Dim")
	emptyHint.Parent = emptyState

	emptyState.Parent = content

	local function refreshEmptyState()
		local filled = false
		for _, child in ipairs(content:GetChildren()) do
			if child ~= emptyState
				and not V.Util.IsA(child, "UIListLayout")
				and not V.Util.IsA(child, "UIPadding") then
				filled = true
				break
			end
		end
		-- Sized to zero while hidden: a populated tab must not depend on the
		-- engine ignoring an invisible child for its scroll height.
		if filled then
			emptyState.Size = UDim2.new(1, 0, 0, 0)
			emptyState.Visible = false
		else
			emptyState.Size = UDim2.new(1, 0, 0, 230)
			emptyState.Visible = true
		end
	end

	V.Connect(layout:GetPropertyChangedSignal("AbsoluteContentSize"), function()
		page.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 34)
		refreshEmptyState()
	end)
	task.defer(refreshEmptyState)

	-- The side tab: an icon tile, the label, and the shared accent pip that
	-- slides between rows. A per-tab Height is honoured here and in the pip's
	-- offset maths, so a custom row never leaves the bar pointing at the wrong
	-- tab.
	local tabHeight = tonumber(options.Height) or V.Layout.TabHeight
	tab.TabHeight = tabHeight
	local button = V.Util.New("Frame", {
		Name = "Tab_" .. options.Title,
		BackgroundColor3 = V.Theme.Colors.Selection,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, tabHeight),
		LayoutOrder = tab.Index,
		ClipsDescendants = true,
	})
	button.Parent = window.TabList
	V.Util.Corner(button, 10)
	V.BindTheme(button, "BackgroundColor3", "Selection")

	local icon = V.MakeIcon(options.Icon, V.Layout.TabIconSize, button)
	local tile
	if icon then
		tile = V.Util.New("Frame", {
			Name = "IconTile",
			BackgroundColor3 = V.Theme.Colors.Hover,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 8, 0.5, 0),
			Size = UDim2.fromOffset(V.Layout.TabTileSize, V.Layout.TabTileSize),
			ZIndex = 1,
		})
		V.Util.Corner(tile, 7)
		V.BindTheme(tile, "BackgroundColor3", "Accent")
		tile.Parent = button
		V.Sheen(tile, 90, 0.25)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Parent = tile
		V.BindTheme(icon, icon.ClassName == "ImageLabel" and "ImageColor3" or "TextColor3", "Muted")
		tab.IconLabel = icon
		tab.IconTile = tile
	end

	local labelX = icon and 42 or 16
	local label = V.Util.New("TextLabel", {
		Name = "Label",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(labelX, 0),
		Size = UDim2.new(1, -(labelX + 8), 1, 0),
		Font = V.FontMedium,
		TextSize = 14,
		TextColor3 = V.Theme.Colors.Muted,
		Text = options.Title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	V.BindTheme(label, "TextColor3", "Muted")
	label.Parent = button

	tab.TabButton = button
	tab.TabLabel = label

	local hovered = false
	local function refreshTabColors()
		local active = tab.Selected
		V.Util.Tween(button, {
			BackgroundTransparency = active and 0.1 or (hovered and 0.55 or 1),
		}, 0.13)
		V.Util.Tween(label, {
			TextColor3 = active and V.Theme.Colors.Text or V.Theme.Colors.Muted,
		}, 0.13)
		-- The selected label gains weight as well as colour, so the active row
		-- reads at a glance before the rail has even moved.
		label.Font = active and V.FontBold or V.FontMedium
		if tab.IconLabel then
			V.Util.Tween(tab.IconLabel, {
				[tab.IconLabel.ClassName == "ImageLabel" and "ImageColor3" or "TextColor3"] =
					active and V.Theme.Colors.Accent or V.Theme.Colors.Muted,
			}, 0.13)
		end
		if tab.IconTile then
			-- The tile is themed to the accent; only how much of it shows changes,
			-- so a palette switch needs no second pass here. A hovered tab shows
			-- a fainter wash than the open one.
			V.Util.Tween(tab.IconTile, {
				BackgroundTransparency = active and 0.86 or (hovered and 0.9 or 1),
			}, 0.16)
		end
	end

	V.Connect(button.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			if not tab.Locked then
				local mouse = V.Services.UserInputService:GetMouseLocation()
				local origin = button.AbsolutePosition
				V.Motion.Ripple(button, mouse.X - origin.X, mouse.Y - origin.Y, V.Theme.Colors.Accent)
				V.Motion.Pop(button, 0.97, 0.16)
				window:SelectTab(tab)
			end
		end
	end)
	V.Connect(button.MouseEnter, function()
		hovered = true
		refreshTabColors()
		-- The row slides its label two pixels toward the page, so a hovered tab
		-- reads as "pulled out" of the sidebar.
		V.Motion.To(label, { Position = UDim2.fromOffset(labelX + 2, 0) }, 0.18)
		if tile then
			V.Motion.Pop(tile, 1.06, 0.2)
		end
	end)
	V.Connect(button.MouseLeave, function()
		hovered = false
		refreshTabColors()
		V.Motion.To(label, { Position = UDim2.fromOffset(labelX, 0) }, 0.18)
	end)
	tab.RefreshColors = refreshTabColors

	table.insert(window.Tabs, tab)
	V.AttachContainer(tab)

	-- The built-in settings tab is created before the script's own tabs, so it
	-- would otherwise be the page the menu opens on. The first real tab takes
	-- over the selection once; the settings page stays reachable in the sidebar.
	local selectable = options.Visible ~= false
	local replacesSettings = selectable
		and window.SelectedTab
		and window.SelectedTab.IsSettingsTab
		and not tab.IsSettingsTab
		and not window.FirstUserTabSelected
	if selectable and (options.Default or options.Selected or #window.Tabs == 1 or replacesSettings) then
		window:SelectTab(tab)
		if replacesSettings then
			window.FirstUserTabSelected = true
		end
	end

	if options.Visible == false then
		button.Visible = false
		if window.SelectedTab == tab and window.UpdateTabPip then
			window.UpdateTabPip(tab, true)
		end
	end

	V.EndConnectionCapture(_capture, tab)
	return tab
end

-- ── window ─────────────────────────────────────────────────────────────────

-- The last visible, non-minimized window is the one on top: V.Windows is kept
-- in draw order and Index is reused after a destroy. Keyboard shortcuts that
-- belong to one window all use this rule.
function V.TopWindow()
	local target
	for _, candidate in ipairs(V.Windows) do
		if candidate.Visible and not candidate.Minimized and not candidate.Destroyed then
			target = candidate
		end
	end
	return target
end

function V.CreateWindow(first, second)
	if V.State.Unloaded then
		return nil
	end
	V.EnsureRoot()
	if not V.Gui then
		return nil
	end

	-- One global listener keeps every window inside the viewport when the game
	-- window is resized or a phone rotates.
	if not V.State.ViewportListener and V.Camera and V.Camera.GetPropertyChangedSignal then
		V.State.ViewportListener = V.Connect(V.Camera:GetPropertyChangedSignal("ViewportSize"), function()
			for _, window in ipairs(V.Windows) do
				if window.ClampToViewport then
					pcall(window.ClampToViewport, window)
				end
			end
		end)
	end

	local _capture = V.BeginConnectionCapture()
	local options = normalizeWindowOptions(first, second)
	if type(options.ToggleKey) == "string" then
		options.ToggleKey = V.Util.KeyFromName(options.ToggleKey)
	end

	-- Applying theme/accent options before the window is built means every
	-- element picks up the right colours from the first pixel.
	if options.Theme then
		V.SetTheme(options.Theme)
	end
	if options.Accent then
		V.SetAccent(options.Accent)
	end

	local user = {
		Name = options.User.Name or (V.Player and V.Player.DisplayName) or "player",
		Tag = options.User.Tag or options.User.Role or "",
		Avatar = options.User.Avatar,
		UserId = options.User.UserId or (V.Player and V.Player.UserId),
	}

	local window = {
		Title = options.Title,
		Subtitle = options.Subtitle,
		Icon = options.Icon,
		Tabs = {},
		Options = options,
		User = user,
		Minimized = false,
		Visible = true,
		SearchText = "",
		SearchResults = {},
		Index = #V.Windows + 1,
	}
	V.Windows[#V.Windows + 1] = window

	-- container: holds shadow + window so dragging moves everything together
	local container = V.Util.New("Frame", {
		Name = "Window" .. window.Index,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = options.Size,
		ZIndex = 2,
	})
	container.Parent = V.Layers.Windows

	-- Keep the window usable on any viewport: shrink oversized defaults and
	-- never let the title bar or the resize grip end up off-screen.
	local function viewportSize()
		local viewport = (V.Camera and V.Camera.ViewportSize) or Vector2.new(1280, 720)
		local scale = V.State.Scale or 1
		return Vector2.new(math.max(1, viewport.X) / scale, math.max(1, viewport.Y) / scale)
	end

	-- One place for the legal size of this window: MinSize/MaxSize folded into
	-- the current viewport. Every runtime resize goes through it.
	local function clampSize(width, height)
		local viewport = viewportSize()
		local maxWidth = math.max(160, math.min(options.MaxSize.X, viewport.X))
		local maxHeight = math.max(120, math.min(options.MaxSize.Y, viewport.Y))
		local minWidth = math.min(options.MinSize.X, maxWidth)
		local minHeight = math.min(options.MinSize.Y, maxHeight)
		width = V.Util.Clamp(tonumber(width) or container.Size.X.Offset, minWidth, maxWidth)
		height = V.Util.Clamp(tonumber(height) or container.Size.Y.Offset, minHeight, maxHeight)
		return math.floor(width), math.floor(height)
	end

	local function fitWindowToViewport()
		local viewport = viewportSize()
		-- A collapsed window is a title bar, not a resizable window: forcing
		-- MinSize here used to turn an 78 px bar into a 420 px empty panel on a
		-- rotation or a scale change. Only the width follows the viewport.
		if window.Minimized then
			local width = math.min(math.max(container.Size.X.Offset, 320), math.max(160, viewport.X - 24))
			container.Size = UDim2.fromOffset(math.floor(width), V.Layout.HeaderHeight + 14)
			if window.RestoreSize then
				local rw, rh = clampSize(window.RestoreSize.X, window.RestoreSize.Y)
				window.RestoreSize = Vector2.new(rw, rh)
			end
			return
		end
		-- A maximized window fills the screen, not MaxSize: it follows the new
		-- viewport instead of being folded back into the window's own ceiling.
		if window.Maximized then
			container.Size = UDim2.fromOffset(
				math.floor(math.max(320, viewport.X - 28)),
				math.floor(math.max(240, viewport.Y - 28)))
			container.Position = UDim2.new(0.5, 0, 0.5, 0)
			return
		end
		local width = container.Size.X.Offset + container.Size.X.Scale * viewport.X
		local height = container.Size.Y.Offset + container.Size.Y.Scale * viewport.Y
		-- Fold the window's own MinSize/MaxSize in first, so a custom size
		-- outside that range is brought into it at creation too, then keep the
		-- 24 px margin from the screen edge.
		width, height = clampSize(width, height)
		local maxWidth = math.max(160, viewport.X - 24)
		local maxHeight = math.max(120, viewport.Y - 24)
		width = math.min(width, maxWidth)
		height = math.min(height, maxHeight)
		container.Size = UDim2.fromOffset(width, height)
	end

	local function clampWindowPosition(overrideWidth, overrideHeight)
		local viewport = viewportSize()
		-- A caller that is about to grow the window (restoring from minimize) can
		-- pass the target size so the position is legal before the tween ends.
		local width = overrideWidth or container.Size.X.Offset
		local height = overrideHeight or container.Size.Y.Offset
		-- Positions are centre-relative (the container is anchored 0.5, 0.5), so
		-- the offset that keeps the window fully on screen runs from
		-- -(viewport - size) / 2 to +(viewport - size) / 2. Clamping the offset as
		-- if it were a left edge used to push every window into the bottom-right
		-- quadrant, leaving the close button off-screen.
		local limitX = math.max(0, (viewport.X - width) / 2)
		local limitY = math.max(0, (viewport.Y - height) / 2)
		local x = V.Util.Clamp(container.Position.X.Offset, -limitX, limitX)
		local y = V.Util.Clamp(container.Position.Y.Offset, -limitY, limitY)
		container.Position = UDim2.new(0.5, math.floor(x), 0.5, math.floor(y))
	end

	fitWindowToViewport()
	clampWindowPosition()

	-- soft shadow made of stacked translucent frames (no external assets)
	local shadowBack = V.Util.New("Frame", {
		Name = "ShadowBack",
		BackgroundColor3 = V.Theme.Colors.Shadow,
		BackgroundTransparency = 0.88,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(-10, 12),
		Size = UDim2.new(1, 20, 1, 32),
		ZIndex = 1,
	})
	V.Util.Corner(shadowBack, V.Layout.Corner + 4)
	V.BindTheme(shadowBack, "BackgroundColor3", "Shadow")
	shadowBack.Parent = container

	local shadow = V.Util.New("Frame", {
		Name = "Shadow",
		BackgroundColor3 = V.Theme.Colors.Shadow,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 1, 16),
		ZIndex = 2,
	})
	V.Util.Corner(shadow, V.Layout.Corner + 1)
	V.BindTheme(shadow, "BackgroundColor3", "Shadow")
	shadow.Parent = container

	local main = V.Util.New("Frame", {
		Name = "Main",
		BackgroundColor3 = V.Theme.Colors.Background,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		ClipsDescendants = false,
	})
	V.Util.Corner(main, V.Layout.Corner)
	V.BindTheme(main, "BackgroundColor3", "Background")
	-- White-to-grey vertical sheen multiplied over the theme colour: the window
	-- gets a darker bottom edge without hardcoding any palette value.
	local mainSheen = V.Util.New("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(206, 206, 206)),
		Rotation = 90,
	})
	mainSheen.Parent = main
	main.Parent = container

	local mainStroke = V.Util.Stroke(main, V.Theme.Colors.Outline, 1, 0.15)
	V.BindTheme(mainStroke, "Color", "Outline")

	-- sidebar ───────────────────────────────────────────────────────────────
	local sidebar = V.Util.New("Frame", {
		Name = "Sidebar",
		BackgroundColor3 = V.Theme.Colors.Sidebar,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(0, V.Layout.SidebarWidth, 1, -16),
		ZIndex = 4,
	})
	V.Util.Corner(sidebar, 10)
	V.BindTheme(sidebar, "BackgroundColor3", "Sidebar")
	V.Util.Stroke(sidebar, V.Theme.Colors.Outline, 1, 0.3)
	-- Faint vertical sheen: the sidebar should read as a raised surface rather
	-- than a second window painted the same black as the first.
	local sidebarSheen = V.Util.New("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(196, 196, 210)),
		Rotation = 90,
	})
	sidebarSheen.Parent = sidebar
	sidebar.Parent = main

	-- One-pixel seam between sidebar and page: the two surfaces should read as
	-- separate panels, not one continuous black rectangle.
	local sidebarSeam = V.Util.New("Frame", {
		Name = "Seam",
		BackgroundColor3 = V.Theme.Colors.Outline,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Position = UDim2.new(0, V.Layout.SidebarWidth + 8, 0, 12),
		Size = UDim2.new(0, 1, 1, -24),
		ZIndex = 3,
	})
	V.BindTheme(sidebarSeam, "BackgroundColor3", "Outline")
	sidebarSeam.Parent = main

	-- logo
	local logoFrame = V.Util.New("Frame", {
		Name = "Logo",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 70),
		ZIndex = 5,
	})
	logoFrame.Parent = sidebar

	local logoIcon
	if options.Icon then
		logoIcon = V.Util.New("ImageLabel", {
			Name = "LogoIcon",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(14, 16),
			Size = UDim2.fromOffset(38, 38),
			Image = options.Icon,
			ScaleType = Enum.ScaleType.Fit,
		})
	else
		logoIcon = V.Util.New("Frame", {
			Name = "LogoIcon",
			BackgroundColor3 = V.Theme.Colors.Accent,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(14, 16),
			Size = UDim2.fromOffset(38, 38),
		})
		V.Util.Corner(logoIcon, 11)
		V.BindTheme(logoIcon, "BackgroundColor3", "Accent")
		local glyph = V.Util.New("TextLabel", {
			Name = "Glyph",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Font = V.FontBold,
			TextSize = 20,
			TextColor3 = V.Util.ContrastText(V.Theme.Colors.Accent),
			Text = "V",
		})
		glyph.Parent = logoIcon
		window.LogoGlyph = glyph
	end
	logoIcon.Parent = logoFrame
	if not options.Icon then
		-- A soft accent halo under the tile: the mark glows instead of sitting
		-- flat on the sidebar.
		local logoGlow = V.Util.New("Frame", {
			Name = "LogoGlow",
			BackgroundColor3 = V.Theme.Colors.Accent,
			BackgroundTransparency = 0.86,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(9, 11),
			Size = UDim2.fromOffset(48, 48),
			ZIndex = 0,
		})
		V.Util.Corner(logoGlow, 15)
		V.BindTheme(logoGlow, "BackgroundColor3", "Accent")
		logoGlow.Parent = logoFrame
		logoIcon.ZIndex = 2
		V.Sheen(logoIcon, 90, 0.3)
	end

	local titleLabel = V.Util.New("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(64, 17),
		Size = UDim2.new(1, -76, 0, 20),
		Font = V.FontBold,
		TextSize = 16,
		TextColor3 = V.Theme.Colors.Text,
		Text = options.Title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	V.BindTheme(titleLabel, "TextColor3", "Text")
	titleLabel.Parent = logoFrame

	local subtitleLabel = V.Util.New("TextLabel", {
		Name = "Subtitle",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(64, 38),
		Size = UDim2.new(1, -76, 0, 15),
		Font = V.Font,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Muted,
		Text = options.Subtitle,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	V.BindTheme(subtitleLabel, "TextColor3", "Muted")
	subtitleLabel.Parent = logoFrame

	-- search
	local searchBox = V.Util.New("Frame", {
		Name = "Search",
		BackgroundColor3 = V.Theme.Colors.InputBg,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(10, 78),
		Size = UDim2.new(1, -20, 0, 38),
		ZIndex = 5,
	})
	V.Util.Corner(searchBox, 8)
	V.BindTheme(searchBox, "BackgroundColor3", "InputBg")
	local searchStroke = V.Util.Stroke(searchBox, V.Theme.Colors.Outline, 1, 0.4)
	V.BindTheme(searchStroke, "Color", "Outline")
	searchBox.Parent = sidebar

	local searchGlyph = V.Util.New("TextLabel", {
		Name = "Glyph",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.fromOffset(18, 38),
		Font = V.FontMedium,
		TextSize = 16,
		TextColor3 = V.Theme.Colors.Dim,
		Text = V.Glyph("search", "⌕"),
	})
	V.BindTheme(searchGlyph, "TextColor3", "Dim")
	searchGlyph.Parent = searchBox

	local searchInput = V.Util.New("TextBox", {
		Name = "Input",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(36, 0),
		Size = UDim2.new(1, -46, 1, 0),
		Font = V.Font,
		TextSize = 13,
		TextColor3 = V.Theme.Colors.Text,
		PlaceholderColor3 = V.Theme.Colors.Dim,
		PlaceholderText = "Search anything…",
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	})
	V.BindTheme(searchInput, "TextColor3", "Text")
	V.BindTheme(searchInput, "PlaceholderColor3", "Dim")
	searchInput.Parent = searchBox

	-- Focus state: the field's border and glyph warm up to the accent colour.
	V.Connect(searchInput.Focused, function()
		V.Motion.To(searchStroke, { Color = V.Theme.Colors.Accent, Transparency = 0 }, 0.16)
		V.Motion.To(searchGlyph, { TextColor3 = V.Theme.Colors.Accent }, 0.16)
	end)
	V.Connect(searchInput.FocusLost, function()
		V.Motion.To(searchStroke, { Color = V.Theme.Colors.Outline, Transparency = 0.4 }, 0.16)
		V.Motion.To(searchGlyph, { TextColor3 = V.Theme.Colors.Dim }, 0.16)
	end)

	-- tab list
	local tabScroll = V.Util.New("ScrollingFrame", {
		Name = "TabScroll",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(10, 142),
		Size = UDim2.new(1, -20, 1, -226),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 5,
	})
	tabScroll.Parent = sidebar

	-- Small caption above the side tabs, so the list reads as navigation.
	local navLabel = V.Util.New("TextLabel", {
		Name = "NavLabel",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(14, 124),
		Size = UDim2.new(1, -28, 0, 14),
		Font = V.FontBold,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Dim,
		Text = "NAVIGATION",
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 5,
	})
	V.BindTheme(navLabel, "TextColor3", "Dim")
	navLabel.Parent = sidebar
	window.NavLabel = navLabel

	local tabList = V.Util.New("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	tabList.Parent = tabScroll
	V.Util.List(tabList, V.Layout.TabGap)

	-- One accent bar for the whole list, sliding between the selected rows.
	-- It lives in the scroll frame (not the list) so it never takes part in the
	-- layout, and it scrolls with the tabs.
	local tabPip = V.Util.New("Frame", {
		Name = "TabPip",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(2, 12),
		Size = UDim2.fromOffset(3, V.Layout.TabPipHeight),
		Visible = false,
		ZIndex = 6,
	})
	V.Util.Corner(tabPip, 2)
	V.BindTheme(tabPip, "BackgroundColor3", "Accent")
	V.Sheen(tabPip, 90, 0.35)
	tabPip.Parent = tabScroll
	window.TabPip = tabPip

	local function updateTabPip(tab, instant)
		if not tab or not tab.TabButton or tab.TabButton.Visible == false then
			tabPip.Visible = false
			return
		end
		local y = 0
		for _, other in ipairs(window.Tabs) do
			if other == tab then
				break
			end
			if other.TabButton and other.TabButton.Visible then
				y = y + (other.TabHeight or V.Layout.TabHeight) + V.Layout.TabGap
			end
		end
		local height = tab.TabHeight or V.Layout.TabHeight
		local target = UDim2.fromOffset(2, y + math.floor((height - V.Layout.TabPipHeight) / 2))
		tabPip.Visible = true
		if instant or not V.Motion.Enabled then
			tabPip.Position = target
		else
			V.Motion.To(tabPip, { Position = target }, 0.28, V.Motion.Pop)
		end
	end
	window.UpdateTabPip = updateTabPip

	-- One owner for the page/page-group pair, so search, minimize and selection
	-- cannot leave a hidden page's group visible or vice versa.
	local function setPageShown(tab, shown)
		if not tab or not tab.Page then
			return
		end
		tab.Page.Visible = shown and true or false
		if tab.PageGroup then
			tab.PageGroup.Visible = shown and true or false
			if not shown then
				tab.PageGroup.GroupTransparency = 0
			end
		end
	end
	window.SetPageShown = setPageShown

	-- footer / user card
	local footer = V.Util.New("Frame", {
		Name = "Footer",
		BackgroundColor3 = V.Theme.Colors.PanelAlt,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -10),
		Size = UDim2.new(1, -20, 0, 62),
		ZIndex = 5,
	})
	V.Util.Corner(footer, 10)
	V.BindTheme(footer, "BackgroundColor3", "PanelAlt")
	footer.Parent = sidebar

	local avatar = V.Util.New("ImageLabel", {
		Name = "Avatar",
		BackgroundColor3 = V.Theme.Colors.Hover,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(10, 13),
		Size = UDim2.fromOffset(36, 36),
		Image = user.Avatar or (user.UserId and ("rbxthumb://type=AvatarHeadShot&id=" .. tostring(user.UserId) .. "&w=64&h=64")) or "",
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 6,
	})
	V.Util.Corner(avatar, 18)
	avatar.Parent = footer

	local userName = V.Util.New("TextLabel", {
		Name = "Name",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(56, 13),
		Size = UDim2.new(1, -122, 0, 16),
		Font = V.FontMedium,
		TextSize = 13,
		TextColor3 = V.Theme.Colors.Text,
		Text = user.Name,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 6,
	})
	V.BindTheme(userName, "TextColor3", "Text")
	userName.Parent = footer

	local userTag = V.Util.New("TextLabel", {
		Name = "Tag",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(56, 33),
		Size = UDim2.new(1, -122, 0, 14),
		Font = V.Font,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Accent,
		Text = user.Tag,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 6,
	})
	V.BindTheme(userTag, "TextColor3", "Accent")
	userTag.Parent = footer

	-- footer quick toggles: keybind list + watermark
	local function footerButton(glyph, order, onClick, tooltip)
		local button = V.Util.New("TextButton", {
			Name = "QuickButton" .. order,
			BackgroundColor3 = V.Theme.Colors.Hover,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10 - ((order - 1) * 28), 0.5, 0),
			Size = UDim2.fromOffset(24, 24),
			Font = V.FontMedium,
			TextSize = 13,
			TextColor3 = V.Theme.Colors.Muted,
			Text = glyph,
			AutoButtonColor = false,
			ClipsDescendants = true,
			ZIndex = 6,
		})
		V.Util.Corner(button, 4)
		button.Parent = footer
		button.MouseButton1Down:Connect(function()
			local mouse = V.Services.UserInputService:GetMouseLocation()
			local origin = button.AbsolutePosition
			V.Motion.Ripple(button, mouse.X - origin.X, mouse.Y - origin.Y, V.Theme.Colors.Text)
		end)
		button.MouseEnter:Connect(function()
			V.Util.Tween(button, { BackgroundTransparency = 0.2 }, 0.1)
		end)
		button.MouseLeave:Connect(function()
			V.Util.Tween(button, { BackgroundTransparency = 1 }, 0.1)
		end)
		button.MouseButton1Click:Connect(function()
			onClick()
		end)
		if tooltip then
			V.AttachTooltip(button, tooltip)
		end
		return button
	end

	local keybindButton = footerButton(V.Glyph("key", "⚿"), 2, function()
		V.ToggleKeybindList()
	end, "Keybind list")

	local watermarkButton = footerButton(V.Glyph("eye", "◉"), 1, function()
		V.SetWatermark(not V.State.WatermarkVisible)
	end, "Watermark")

	-- header / content ───────────────────────────────────────────────────────
	local content = V.Util.New("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, V.Layout.SidebarWidth + 8, 0, 0),
		Size = UDim2.new(1, -(V.Layout.SidebarWidth + 8), 1, 0),
		ZIndex = 4,
	})
	content.Parent = main

	local header = V.Util.New("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, V.Layout.HeaderHeight),
		ZIndex = 5,
	})
	header.Parent = content

	local headerDivider = V.Util.New("Frame", {
		Name = "Divider",
		BackgroundColor3 = V.Theme.Colors.Outline,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 22, 1, 0),
		Size = UDim2.new(1, -46, 0, 1),
		ZIndex = 5,
	})
	V.BindTheme(headerDivider, "BackgroundColor3", "Outline")
	headerDivider.Parent = header

	local headerAccent = V.Util.New("Frame", {
		Name = "AccentBar",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(11, 20),
		Size = UDim2.fromOffset(3, 24),
		ZIndex = 5,
	})
	V.Util.Corner(headerAccent, 2)
	V.BindTheme(headerAccent, "BackgroundColor3", "Accent")
	V.Sheen(headerAccent, 90, 0.25)
	headerAccent.Parent = header

	local headerTitle = V.Util.New("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(22, 15),
		Size = UDim2.new(1, -124, 0, 20),
		Font = V.FontBold,
		TextSize = 17,
		TextColor3 = V.Theme.Colors.Text,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 5,
	})
	V.BindTheme(headerTitle, "TextColor3", "Text")
	headerTitle.Parent = header

	local headerSubtitle = V.Util.New("TextLabel", {
		Name = "Subtitle",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(22, 39),
		Size = UDim2.new(1, -124, 0, 15),
		Font = V.Font,
		TextSize = 12,
		TextColor3 = V.Theme.Colors.Muted,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 5,
	})
	V.BindTheme(headerSubtitle, "TextColor3", "Muted")
	headerSubtitle.Parent = header

	local function headerButton(glyph, offset, onClick, tooltip)
		local button = V.Util.New("TextButton", {
			Name = "HeaderButton" .. offset,
			BackgroundColor3 = V.Theme.Colors.Hover,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -offset, 0.5, 0),
			Size = UDim2.fromOffset(30, 30),
			Font = V.FontMedium,
			TextSize = 14,
			TextColor3 = V.Theme.Colors.Muted,
			Text = glyph,
			AutoButtonColor = false,
			ClipsDescendants = true,
			ZIndex = 6,
		})
		V.Util.Corner(button, 5)
		button.Parent = header
		button.MouseButton1Down:Connect(function()
			local mouse = V.Services.UserInputService:GetMouseLocation()
			local origin = button.AbsolutePosition
			V.Motion.Ripple(button, mouse.X - origin.X, mouse.Y - origin.Y, V.Theme.Colors.Text)
		end)
		button.MouseEnter:Connect(function()
			V.Util.Tween(button, { BackgroundTransparency = 0.2, TextColor3 = V.Theme.Colors.Text }, 0.1)
		end)
		button.MouseLeave:Connect(function()
			V.Util.Tween(button, { BackgroundTransparency = 1, TextColor3 = V.Theme.Colors.Muted }, 0.1)
		end)
		button.MouseButton1Click:Connect(function()
			onClick()
		end)
		if tooltip then
			V.AttachTooltip(button, tooltip)
		end
		return button
	end

		headerButton(V.Glyph("close", "✖"), 14, function()
		-- Closing hides the window; the toggle key (or Window:Toggle) brings it
		-- back. Window:Destroy is the irreversible version and is part of the API.
		window:SetVisible(false)

	end, "Close")
	window.MinimizeButton = headerButton("—", 50, function()
		window:Minimize(not window.Minimized)
	end, "Minimize")

	-- pages live here
	local body = V.Util.New("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, V.Layout.HeaderHeight),
		Size = UDim2.new(1, 0, 1, -V.Layout.HeaderHeight),
		-- Keeps the search page's slide-in inside the window's rounded corner.
		ClipsDescendants = true,
		ZIndex = 5,
	})
	body.Parent = content

	-- search results page
	local searchPage = V.Util.New("ScrollingFrame", {
		Name = "SearchPage",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = V.Theme.Colors.ScrollbarThumb,
		Visible = false,
	})
	searchPage.Parent = body
	V.Util.Pad(searchPage, 0, { Left = V.Layout.ContentPad, Right = 14, Top = 14, Bottom = 20 })

	local searchContent = V.Util.New("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	searchContent.Parent = searchPage
	local searchLayout = V.Util.List(searchContent, 4)
	searchLayout.SortOrder = Enum.SortOrder.LayoutOrder

	window.Container = container
	window.Main = main
	window.Sidebar = sidebar
	window.Content = content
	window.Header = header
	window.HeaderAccent = headerAccent
	window.HeaderTitle = headerTitle
	window.HeaderSubtitle = headerSubtitle

	function window:ClampToViewport()
		fitWindowToViewport()
		clampWindowPosition()
	end
	window.Body = body
	window.Page = body
	window.TabScroll = tabScroll
	window.TabList = tabList
	window.SearchPage = searchPage
	window.SearchContent = searchContent
	window.SearchLayout = searchLayout
	window.SearchInput = searchInput
	window.TitleLabel = titleLabel
	window.SubtitleLabel = subtitleLabel
	window.Shadow = shadow
	window.ShadowBack = shadowBack
	window.MainStroke = mainStroke
	window.HeaderDivider = headerDivider
	window.Avatar = avatar
	window.KeybindButton = keybindButton
	window.WatermarkButton = watermarkButton

	-- ── dragging ───────────────────────────────────────────────────────────
	-- The window can be grabbed by its header, logo, sidebar, footer or the
	-- empty part of the tab rail. A small threshold keeps a click on a tab or a
	-- footer button from nudging the window, and a focused text field or the
	-- search box never starts a drag.
	local dragging = false
	local dragStart
	local startPosition
	local dragMoved = false
	local lastDragX = 0
	local lastTilt = 0

	-- One owner for the lift/restore used by both moving and resizing.
	local function liftWindow()
		V.Motion.To(shadow, { BackgroundTransparency = 0.62 }, 0.15)
		V.Motion.To(shadowBack, { BackgroundTransparency = 0.8 }, 0.15)
		V.Motion.To(mainStroke, { Transparency = 0.04 }, 0.15)
	end

	local function settleWindow(time)
		V.Motion.To(shadow, { BackgroundTransparency = 0.72 }, time or 0.22)
		V.Motion.To(shadowBack, { BackgroundTransparency = 0.88 }, time or 0.22)
		V.Motion.To(mainStroke, { Transparency = 0.15 }, time or 0.22)
	end

	local function overSearch(input)
		local position = input.Position
		local at = searchBox.AbsolutePosition
		local size = searchBox.AbsoluteSize
		if not position or V.typeof(at) ~= "Vector2" or V.typeof(size) ~= "Vector2" then
			return false
		end
		return position.X >= at.X and position.X <= at.X + size.X
			and position.Y >= at.Y and position.Y <= at.Y + size.Y
	end

	local function beginDrag(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		-- A maximized window has nowhere legal to go; letting it start a drag
		-- would only add a tilt and a snap back to the centre.
		if window.Maximized then
			return
		end
		if V.Splash.Active then
			return
		end
		local inputService = V.Services.UserInputService
		if inputService and inputService.GetFocusedTextBox and inputService:GetFocusedTextBox() then
			return
		end
		if overSearch(input) then
			return
		end
		if V.CloseAllPopups then
			V.CloseAllPopups()
		end
		dragging = true
		dragMoved = false
		dragStart = Vector2.new(input.Position.X, input.Position.Y)
		startPosition = Vector2.new(container.Position.X.Offset, container.Position.Y.Offset)
		-- Seeded from the resting position, so the first frame of a drag does
		-- not read the whole window offset as a sideways flick.
		lastDragX = startPosition.X
		lastTilt = 0
		-- Lift the window while it is held, like a card picked up.
		liftWindow()
	end

	local function updateDrag(input)
		if not dragging then
			return
		end
		local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStart
		if not dragMoved then
			if math.sqrt(delta.X * delta.X + delta.Y * delta.Y) < V.Layout.DragThreshold then
				return
			end
			dragMoved = true
		end
		local scale = V.State.Scale or 1
		local newX = startPosition.X + delta.X / scale
		local newY = startPosition.Y + delta.Y / scale
		-- Magnetic edges: within a few pixels of a docked position the window
		-- finishes the trip by itself, so it can sit flush against the screen
		-- instead of stopping a hand's width short. A window with less than a
		-- snap distance of travel left has nothing to snap to, so the magnet
		-- only engages once there is real room on that axis.
		local viewport = viewportSize()
		local halfX = math.max(0, (viewport.X - container.Size.X.Offset) / 2)
		local halfY = math.max(0, (viewport.Y - container.Size.Y.Offset) / 2)
		local snap = V.Layout.SnapDistance
		-- Three times the magnet, so a window that nearly fills the screen is
		-- not yanked to an edge by every tiny drag.
		if halfX > snap * 3 then
			if math.abs(newX - halfX) <= snap then
				newX = halfX
			elseif math.abs(newX + halfX) <= snap then
				newX = -halfX
			end
		end
		if halfY > snap * 3 then
			if math.abs(newY - halfY) <= snap then
				newY = halfY
			elseif math.abs(newY + halfY) <= snap then
				newY = -halfY
			end
		end
		container.Position = UDim2.new(0.5, math.floor(newX), 0.5, math.floor(newY))
		-- A degree of tilt follows the horizontal travel, so the window reads as
		-- a card being carried rather than a rectangle being snapped.
		if V.Motion.Enabled then
			local tilt = V.Util.Clamp((newX - lastDragX) * 0.06, -1.4, 1.4)
			lastDragX = newX
			-- A deadband keeps a slow drag from creating a tween every frame for
			-- changes too small to see.
			if math.abs(tilt - lastTilt) >= 0.12 then
				lastTilt = tilt
				V.Motion.To(container, { Rotation = tilt }, 0.14, V.Motion.Soft)
			end
		end
		clampWindowPosition()
	end

	local function endDrag()
		if not dragging then
			return
		end
		dragging = false
		settleWindow()
		if V.Motion.Enabled then
			V.Motion.To(container, { Rotation = 0 }, 0.34, V.Motion.Pop)
		else
			-- Turning animations off mid-drag must not leave the window tilted.
			container.Rotation = 0
		end
	end

	-- A surface that can move the window. `doubleClick` adds the title-bar
	-- behaviour: a second press within a third of a second fills the screen and
	-- restores on the next one, without starting another drag.
	local lastHeaderPress = 0
	local function dragSurface(surface, touch, doubleClick)
		V.Connect(surface.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				if doubleClick then
					local now = os.clock()
					if lastHeaderPress > 0 and now - lastHeaderPress <= 0.32 then
						lastHeaderPress = 0
						window:ToggleMaximize()
						return
					end
					lastHeaderPress = now
				end
				beginDrag(input)
			elseif touch and input.UserInputType == Enum.UserInputType.Touch then
				beginDrag(input)
			end
		end)
	end

	dragSurface(header, true, true)
	dragSurface(logoFrame, true)
	dragSurface(sidebar)
	dragSurface(footer)
	dragSurface(tabScroll)

	V.Connect(V.Services.UserInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			updateDrag(input)
		end
	end)
	V.Connect(V.Services.UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			endDrag()
		end
	end)

	-- ── resizing ───────────────────────────────────────────────────────────
	local grip = V.Util.New("TextLabel", {
		Name = "ResizeGrip",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -3, 1, -2),
		Size = UDim2.fromOffset(16, 16),
		Font = V.Font,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Dim,
		Text = "◢",
		ZIndex = 10,
	})
	V.BindTheme(grip, "TextColor3", "Dim")
	grip.Parent = main
	window.ResizeGrip = grip
	local resizing = false
	V.Connect(grip.MouseEnter, function()
		V.Motion.To(grip, { TextColor3 = V.Theme.Colors.Accent }, 0.16)
		V.Motion.Pop(grip, 1.18, 0.18)
	end)
	V.Connect(grip.MouseLeave, function()
		if not resizing then
			V.Motion.To(grip, { TextColor3 = V.Theme.Colors.Dim }, 0.16)
		end
	end)

	local resizeStart
	local startSize

	V.Connect(grip.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			resizing = true
			resizeStart = Vector2.new(input.Position.X, input.Position.Y)
			startSize = Vector2.new(container.Size.X.Offset, container.Size.Y.Offset)
			liftWindow()
			V.Motion.To(grip, { Rotation = 45 }, 0.18)
		end
	end)
	V.Connect(V.Services.UserInputService.InputChanged, function(input)
		if not resizing then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local delta = Vector2.new(input.Position.X, input.Position.Y) - resizeStart
		local scale = V.State.Scale or 1
		local viewport = viewportSize()
		local maxWidth = math.max(260, viewport.X - 16)
		local maxHeight = math.max(180, viewport.Y - 16)
		local minWidth = math.min(options.MinSize.X, maxWidth)
		local minHeight = math.min(options.MinSize.Y, maxHeight)
		local width = V.Util.Clamp(startSize.X + delta.X / scale, minWidth, math.min(options.MaxSize.X, maxWidth))
		local height = V.Util.Clamp(startSize.Y + delta.Y / scale, minHeight, math.min(options.MaxSize.Y, maxHeight))
		container.Size = UDim2.fromOffset(math.floor(width), math.floor(height))
		clampWindowPosition()
	end)
	V.Connect(V.Services.UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			if resizing then
				resizing = false
				settleWindow()
				V.Motion.To(grip, { Rotation = 0, TextColor3 = V.Theme.Colors.Dim }, 0.22, V.Motion.Pop)
			end
		end
	end)

	-- ── visibility ─────────────────────────────────────────────────────────
 	local visibilityToken = 0

	local function applyVisible(visible, instant, delayTime)
		visible = visible and true or false
		visibilityToken = visibilityToken + 1
		local token = visibilityToken
		window.Visible = visible
		V.State.Visible = visible
		if not visible and V.CloseAllPopups then
			V.CloseAllPopups()
		end
		if options.MouseIcon and V.Services.UserInputService then
			pcall(function()
				V.Services.UserInputService.MouseIconEnabled = true
			end)
		end
		-- A short scale transition on the way in/out: the window grows out of its
		-- centre instead of blinking, and shrinks back before it is hidden.
		local scale = window.OpenScale
		if visible then
			container.Visible = true
			if scale and not instant then
				if V.Motion.Enabled then
					scale.Scale = 0.94
					V.Motion.To(scale, { Scale = 1 }, 0.24, V.Motion.Pop, nil, delayTime)
				else
					scale.Scale = 1
				end
			end
		elseif scale and not instant and V.Motion.Enabled then
			V.Motion.To(scale, { Scale = 0.94 }, 0.12, V.Motion.Soft, Enum.EasingDirection.In)
			V.Motion.After(0.12, function()
				if visibilityToken == token and not window.Visible then
					container.Visible = false
				end
			end)
		else
			container.Visible = false
		end
	end

	-- A brief assemble on first reveal: the window drops and tilts into place,
	-- the sidebar slides in from the left, the page from the right, the header
	-- draws itself, and the user card settles upward. Only once per window.
	local function playEntrance(delayTime)
		if window.EntrancePlayed or not V.Motion.Enabled then
			return
		end
		window.EntrancePlayed = true
		delayTime = delayTime or 0
		local step = V.Motion.Duration(0.04)

		local base = container.Position
		container.Position = UDim2.new(base.X.Scale, base.X.Offset, base.Y.Scale, base.Y.Offset + 10)
		container.Rotation = -0.35
		V.Motion.To(container, {
			Position = UDim2.new(base.X.Scale, base.X.Offset, base.Y.Scale, base.Y.Offset),
			Rotation = 0,
		}, 0.46, V.Motion.Quint, Enum.EasingDirection.Out, delayTime)

		sidebar.Position = UDim2.fromOffset(0, 8)
		V.Motion.To(sidebar, { Position = UDim2.fromOffset(8, 8) }, 0.34, V.Motion.Quint, nil, delayTime)
		content.Position = UDim2.new(0, V.Layout.SidebarWidth + 18, 0, 0)
		V.Motion.To(content, { Position = UDim2.new(0, V.Layout.SidebarWidth + 8, 0, 0) }, 0.34, V.Motion.Quint, nil, delayTime)
		footer.Position = UDim2.new(0, 10, 1, 0)
		V.Motion.To(footer, { Position = UDim2.new(0, 10, 1, -10) }, 0.4, V.Motion.Quint, Enum.EasingDirection.Out, delayTime + step)

		searchBox.Position = UDim2.fromOffset(6, 78)
		V.Motion.To(searchBox, { Position = UDim2.fromOffset(10, 78) }, 0.32, V.Motion.Quint, nil, delayTime + step)
		navLabel.TextTransparency = 1
		V.Motion.To(navLabel, { TextTransparency = 0 }, 0.3, V.Motion.Soft, nil, delayTime + step * 2)

		headerTitle.Position = UDim2.fromOffset(20, 19)
		V.Motion.To(headerTitle, { Position = UDim2.fromOffset(20, 14) }, 0.4, V.Motion.Quint, Enum.EasingDirection.Out, delayTime + step * 2)
		headerSubtitle.TextTransparency = 1
		V.Motion.To(headerSubtitle, { TextTransparency = 0 }, 0.32, V.Motion.Soft, nil, delayTime + step * 3)
		headerDivider.Size = UDim2.new(0, 0, 0, 1)
		V.Motion.To(headerDivider, { Size = UDim2.new(1, -46, 0, 1) }, 0.42, V.Motion.Quint, nil, delayTime + step * 3)
		headerAccent.Size = UDim2.fromOffset(3, 0)
		V.Motion.To(headerAccent, { Size = UDim2.fromOffset(3, 24) }, 0.36, V.Motion.Pop, nil, delayTime + step * 4)

		local avatarScale = V.Motion.ScaleOf(avatar)
		avatarScale.Scale = 0.72
		V.Motion.To(avatarScale, { Scale = 1 }, 0.4, V.Motion.Pop, nil, delayTime + step * 2)
		userName.TextTransparency = 1
		userTag.TextTransparency = 1
		V.Motion.To(userName, { TextTransparency = 0 }, 0.3, V.Motion.Soft, nil, delayTime + step * 3)
		V.Motion.To(userTag, { TextTransparency = 0 }, 0.3, V.Motion.Soft, nil, delayTime + step * 4)

		-- Side tabs arrive one after another, so the rail builds itself instead
		-- of appearing as one block under the logo.
		for index, tab in ipairs(window.Tabs) do
			if tab.TabButton and tab.TabLabel then
				local wait = delayTime + V.Motion.Duration(0.08 + math.min(index - 1, 12) * 0.028)
				local tabScale = V.Motion.ScaleOf(tab.TabButton)
				tabScale.Scale = 0.93
				V.Motion.To(tabScale, { Scale = 1 }, 0.3, V.Motion.Pop, nil, wait)
				tab.TabLabel.TextTransparency = 1
				V.Motion.To(tab.TabLabel, { TextTransparency = 0 }, 0.24, V.Motion.Soft, nil, wait)
				if tab.IconLabel then
					local iconProperty = tab.IconLabel.ClassName == "ImageLabel" and "ImageTransparency" or "TextTransparency"
					tab.IconLabel[iconProperty] = 1
					V.Motion.To(tab.IconLabel, { [iconProperty] = 0 }, 0.24, V.Motion.Soft, nil, wait)
				end
			end
		end
	end

	local function revealWindow(delayTime)
		if window.Destroyed then
			return
		end
		-- The user can hide the window while the intro is up; the reveal must not
		-- override that choice (and the toggle key is ignored during the splash).
		if not window.Visible then
			container.Visible = false
			return
		end
		-- TweenInfo delays are not scaled by the motion speed, so scale the
		-- hand-off here to keep it proportional to the faster fade.
		local scaled = delayTime and delayTime > 0 and V.Motion.Duration(delayTime) or 0
		applyVisible(true, false, scaled)
		playEntrance(scaled)
	end

	-- ── toggle key ─────────────────────────────────────────────────────────
	if options.ToggleKey then
		V.Connect(V.Services.UserInputService.InputBegan, function(input, processed)
			if processed then
				return
			end
			if input.KeyCode == options.ToggleKey then
				-- During the intro this key is also a skip; hiding the window here
				-- would leave the reveal with nothing to show.
				if V.Splash.Active then
					return
				end
				window:SetVisible(not window.Visible)
			end
		end)
	end

	-- ── methods ────────────────────────────────────────────────────────────
	function window:SelectTab(tab)
		if type(tab) == "number" then
			tab = self.Tabs[tab]
		elseif type(tab) == "string" then
			-- Selecting by title is handy from keybinds and configs.
			for _, candidate in ipairs(self.Tabs) do
				if candidate.Title == tab or candidate.Name == tab then
					tab = candidate
					break
				end
			end
		end
		if not tab or tab.Window ~= self then
			return
		end
		if self.SelectedTab == tab and tab.Selected then
			return
		end
		if V.CloseAllPopups then
			V.CloseAllPopups()
		end

		local previous = self.SelectedTab
		local canCrossfade = V.Motion.Enabled
			and tab.PageGroup ~= nil
			and previous ~= nil and previous ~= tab
			and previous.PageGroup ~= nil

		for _, other in ipairs(self.Tabs) do
			other.Selected = (other == tab)
			if other.Page then
				if other.PageGroup then
					if other == tab then
						setPageShown(other, true)
						other.PageGroup.ZIndex = 2
					elseif other == previous and canCrossfade then
						other.Page.Visible = true
					else
						setPageShown(other, false)
					end
				else
					other.Page.Visible = other.Selected
				end
			end
			if other.RefreshColors then
				other.RefreshColors()
			end
		end

		self.SelectedTab = tab
		updateTabPip(tab, not self.PipShown)
		self.PipShown = true
		if self.HeaderAccent and V.Motion.Enabled then
			-- The accent bar gives a small kick, so the header acknowledges the
			-- switch at the same moment the rail slides.
			V.Motion.Pop(self.HeaderAccent, 1.35, 0.22)
		end
		if self.HeaderTitle then
			self.HeaderTitle.Text = tab.Title
			self.HeaderSubtitle.Text = tab.Desc or ""
			if V.Motion.Enabled then
				-- The header title rises into place so a tab switch reads as a move,
				-- not as a repaint.
				self.HeaderTitle.Position = UDim2.fromOffset(20, 19)
				V.Motion.To(self.HeaderTitle, { Position = UDim2.fromOffset(20, 14) }, 0.22)
			else
				self.HeaderTitle.Position = UDim2.fromOffset(20, 14)
			end
		end
		if tab.Page then
			tab.Page.CanvasPosition = tab.Page.CanvasPosition
			if canCrossfade then
				-- Fade the new page in over the old one, then take the old page out
				-- of the render tree. A token keeps rapid switches from hiding the
				-- page that ended up last.
				local token = (self.PageToken or 0) + 1
				self.PageToken = token
				tab.PageGroup.GroupTransparency = 1
				tab.PageGroup.ZIndex = 2
				previous.PageGroup.ZIndex = 1
				V.Motion.To(tab.PageGroup, { GroupTransparency = 0 }, 0.24)
				V.Motion.To(previous.PageGroup, { GroupTransparency = 1 }, 0.2, V.Motion.Soft, Enum.EasingDirection.In)
				V.Motion.After(0.26, function()
					if self.PageToken == token and self.SelectedTab ~= previous then
						previous.PageGroup.Visible = false
						previous.PageGroup.GroupTransparency = 0
					end
				end)
			end
			if V.Motion.Enabled then
				tab.Page.Position = UDim2.fromOffset(0, 10)
				V.Motion.To(tab.Page, { Position = UDim2.fromOffset(0, 0) }, 0.24)
				if previous and previous ~= tab then
					V.Motion.Cascade(tab.Content, 0.985, 0.018, 0.22, 10)
				end
			else
				tab.Page.Position = UDim2.fromOffset(0, 0)
			end
		end
		if self.SearchInput and self.SearchInput.Text ~= "" then
			self.SearchInput.Text = ""
		end
		if self.OnTabChanged then
			V.Call({ Callback = self.OnTabChanged, Title = "OnTabChanged" }, tab)
		end
		return tab
	end

	function window:Tab(options, second)
		return createTab(self, options, second)
	end

	window.CreateTab = window.Tab
	window.AddTab = window.Tab

	-- The usual hub tabs, in one call. A title that a tab on this window already
	-- uses is not added a second time: that tab is returned instead, so calling
	-- this next to a hand-made tab never doubles a row. The result is an array
	-- in sidebar order plus one key per title, so both loops and `tabs.Combat`
	-- work. `names` replaces the list for this call only.
	function window:DefaultTabs(names)
		if type(names) ~= "table" then
			names = V.DefaultTabs
		end
		local tabs = {}
		for index, entry in ipairs(names) do
			local title, icon
			if type(entry) == "table" then
				title = entry.Title or entry.Name
				icon = entry.Icon
			else
				title = entry
			end
			title = tostring(title or "Tab")
			local key = title:lower()
			if not icon then
				icon = V.DefaultTabIcons[title] or (V.Icons[key] and key) or nil
			end
			local tab
			for _, existing in ipairs(self.Tabs) do
				if not existing.IsSettingsTab and existing.Title == title then
					tab = existing
					break
				end
			end
			if not tab then
				tab = createTab(self, { Title = title, Icon = icon })
				tab.IsDefault = true
			end
			tabs[index] = tab
			tabs[title] = tab
			tabs[key] = tab
		end
		-- Settings is the last row. The standard tabs belong above it whether they
		-- were built with the window (Tabs = true) or after the settings tab, so
		-- the order is fixed here and only here.
		local ordered = {}
		for _, tab in ipairs(self.Tabs) do
			if not tab.IsSettingsTab then
				table.insert(ordered, tab)
			end
		end
		for _, tab in ipairs(self.Tabs) do
			if tab.IsSettingsTab then
				table.insert(ordered, tab)
			end
		end
		if #ordered == #self.Tabs then
			local moved = false
			for index, tab in ipairs(ordered) do
				if self.Tabs[index] ~= tab then
					moved = true
				end
				self.Tabs[index] = tab
				tab.Index = index
				if tab.TabButton and tab.TabButton.LayoutOrder ~= index then
					tab.TabButton.LayoutOrder = index
				end
			end
			if moved and self.SelectedTab and self.UpdateTabPip then
				self.UpdateTabPip(self.SelectedTab, true)
			end
		end
		return tabs
	end
	window.AddDefaultTabs = window.DefaultTabs
	window.CreateDefaultTabs = window.DefaultTabs

	function window:SetVisible(visible)
		applyVisible(visible and true or false)
		return self
	end

	function window:Toggle()
		applyVisible(not self.Visible)
		return self
	end

	function window:Minimize(minimized)
		if self.Minimized == minimized then
			return self
		end
		local wasMaximized = self.Maximized
		if minimized and wasMaximized then
			-- The two flags are exclusive: collapsing from the filled state gives
			-- up the fill and returns to the normal restore size.
			self.Maximized = false
		end
		self.Minimized = minimized
		if self.MinimizeButton then
			self.MinimizeButton.Text = minimized and "+" or "—"
		end
		if self.ResizeGrip then
			self.ResizeGrip.Visible = (not minimized) and (not self.Maximized)
		end
		if minimized then
			-- From the maximized state the frame is viewport-sized; the size to
			-- come back to is the one maximize remembered, not that frame.
			self.RestoreSize = (wasMaximized and self.MaxRestoreSize)
				or Vector2.new(container.Size.X.Offset, container.Size.Y.Offset)

			V.Util.Tween(container, { Size = UDim2.fromOffset(self.RestoreSize.X, V.Layout.HeaderHeight + 14) }, 0.2)
			sidebar.Visible = false
			for _, tab in ipairs(self.Tabs) do
				if self.SetPageShown then
					self.SetPageShown(tab, false)
				elseif tab.Page then
					tab.Page.Visible = false
				end
			end
			V.Util.Tween(content, {
				Position = UDim2.new(0, 12, 0, 0),
				Size = UDim2.new(1, -24, 1, 0),
			}, 0.2)
			self.SearchPage.Visible = false
		else
			if self.RestoreSize then
				-- The viewport may have shrunk since the window was collapsed, so the
				-- stored size is re-clamped before it comes back.
				local width, height = clampSize(self.RestoreSize.X, self.RestoreSize.Y)
				self.RestoreSize = Vector2.new(width, height)
				V.Util.Tween(container, { Size = UDim2.fromOffset(width, height) }, 0.2)
				-- The clamp during the collapsed state used the title-bar height, so
				-- restoring the full height can leave the window below the screen.
				clampWindowPosition(width, height)
			end
			sidebar.Visible = true
			V.Util.Tween(content, {
				Position = UDim2.new(0, V.Layout.SidebarWidth + 8, 0, 0),
				Size = UDim2.new(1, -(V.Layout.SidebarWidth + 8), 1, 0),
			}, 0.2)
			if self.SelectedTab and self.SelectedTab.Page then
				if self.SetPageShown then
					self.SetPageShown(self.SelectedTab, true)
				else
					self.SelectedTab.Page.Visible = true
				end
			end
		end
		return self
	end

	-- Fill the viewport (minus a margin) and come back to the exact previous
	-- size and position. Double-clicking the title bar calls this.
	function window:ToggleMaximize()
		if self.Destroyed or self.Minimized then
			return self
		end
		local viewport = viewportSize()
		if not self.Maximized then
			self.MaxRestorePosition = Vector2.new(container.Position.X.Offset, container.Position.Y.Offset)
			self.MaxRestoreSize = Vector2.new(container.Size.X.Offset, container.Size.Y.Offset)
			self.Maximized = true
			local targetSize = UDim2.fromOffset(
				math.floor(math.max(320, viewport.X - 28)),
				math.floor(math.max(240, viewport.Y - 28))
			)
			if V.Motion.Enabled then
				V.Motion.To(container, { Size = targetSize, Position = UDim2.new(0.5, 0, 0.5, 0) }, 0.28, V.Motion.Quint)
			else
				container.Size = targetSize
				container.Position = UDim2.new(0.5, 0, 0.5, 0)
			end
			if self.ResizeGrip then
				self.ResizeGrip.Visible = false
			end
		else
			self.Maximized = false
			local size = self.MaxRestoreSize
			-- A viewport that shrank while the window was maximized would restore
			-- a size wider or taller than the screen; clamp it and the position
			-- together, and keep the corrected values for the next toggle.
			if size then
				local width, height = clampSize(size.X, size.Y)
				size = Vector2.new(width, height)
				self.MaxRestoreSize = size
			end
			local position = self.MaxRestorePosition
			if size and position then
				local viewport = viewportSize()
				local limitX = math.max(0, (viewport.X - size.X) / 2)
				local limitY = math.max(0, (viewport.Y - size.Y) / 2)
				position = Vector2.new(
					V.Util.Clamp(position.X, -limitX, limitX),
					V.Util.Clamp(position.Y, -limitY, limitY))
				self.MaxRestorePosition = position
			end
			if V.Motion.Enabled then
				if size then
					V.Motion.To(container, { Size = UDim2.fromOffset(size.X, size.Y) }, 0.28, V.Motion.Quint)
				end
				if position then
					V.Motion.To(container, { Position = UDim2.new(0.5, position.X, 0.5, position.Y) }, 0.28, V.Motion.Quint)
				end
			else
				if size then
					container.Size = UDim2.fromOffset(size.X, size.Y)
				end
				if position then
					container.Position = UDim2.new(0.5, position.X, 0.5, position.Y)
				end
			end
			if self.ResizeGrip then
				self.ResizeGrip.Visible = true
			end
		end
		return self
	end

	function window:Maximize(maximized)
		if (maximized ~= false) ~= self.Maximized then
			return self:ToggleMaximize()
		end
		return self
	end

	function window:SetTitle(title, subtitle)
		self.Title = tostring(title or self.Title)
		if self.TitleLabel then
			self.TitleLabel.Text = self.Title
		end
		if subtitle ~= nil then
			self.Subtitle = tostring(subtitle)
			if self.SubtitleLabel then
				self.SubtitleLabel.Text = self.Subtitle
			end
		end
		return self
	end

	function window:SetSubtitle(subtitle)
		self.Subtitle = tostring(subtitle or "")
		if self.SubtitleLabel then
			self.SubtitleLabel.Text = self.Subtitle
		end
		return self
	end

	-- Resize the window from code, clamped to MinSize/MaxSize and the viewport.
	-- A collapsed window stores the size for its restore instead of growing; a
	-- maximized one stores it as the size to come back to, so the flag and the
	-- frame never disagree.
	function window:SetSize(width, height)
		local viewport = viewportSize()
		width, height = clampSize(width, height)
		if self.Maximized then
			self.MaxRestoreSize = Vector2.new(width, height)
			-- The restore position has to stay legal for the new size.
			local position = self.MaxRestorePosition
			if position then
				local limitX = math.max(0, (viewport.X - width) / 2)
				local limitY = math.max(0, (viewport.Y - height) / 2)
				self.MaxRestorePosition = Vector2.new(
					V.Util.Clamp(position.X, -limitX, limitX),
					V.Util.Clamp(position.Y, -limitY, limitY))
			end
			return self
		end
		self.RestoreSize = Vector2.new(width, height)
		if self.Minimized then
			return self
		end
		container.Size = UDim2.fromOffset(width, height)
		clampWindowPosition()
		return self
	end

	-- Move the window by its centre offset; the clamp keeps it on screen. While
	-- maximized the requested position is the one the window returns to.
	function window:SetPosition(x, y)
		local target = Vector2.new(math.floor(tonumber(x) or 0), math.floor(tonumber(y) or 0))
		if self.Maximized then
			-- Store the position the window returns to, already clamped for the
			-- stored restore size, so it cannot come back off-screen.
			local size = self.MaxRestoreSize or Vector2.new(container.Size.X.Offset, container.Size.Y.Offset)
			local viewport = viewportSize()
			local limitX = math.max(0, (viewport.X - size.X) / 2)
			local limitY = math.max(0, (viewport.Y - size.Y) / 2)
			self.MaxRestorePosition = Vector2.new(
				V.Util.Clamp(target.X, -limitX, limitX),
				V.Util.Clamp(target.Y, -limitY, limitY))
			return self
		end
		container.Position = UDim2.new(0.5, target.X, 0.5, target.Y)
		clampWindowPosition()
		return self
	end

	-- Put the window back in the middle of the screen. The position is the
	-- centre offset, so zero on both axes is the exact middle.
	function window:Center(instant)
		if self.Destroyed then
			return self
		end
		if self.Maximized then
			self.MaxRestorePosition = Vector2.new(0, 0)
			return self
		end
		local target = UDim2.new(0.5, 0, 0.5, 0)
		if V.Motion.Enabled and not instant then
			V.Motion.To(container, { Position = target }, 0.24, V.Motion.Quint)
		else
			container.Position = target
		end
		return self
	end

	-- Dock the window to an edge or a corner. `edge` accepts Left, Right, Top,
	-- Bottom, TopLeft, TopRight, BottomLeft, BottomRight or Center. `margin`
	-- keeps a gap from the screen edge (default flush).
	function window:Dock(edge, margin)
		if self.Destroyed or self.Maximized then
			return self
		end
		local side = tostring(edge or "Left"):lower():gsub("[%s_%-]", "")
		margin = math.max(0, tonumber(margin) or 0)
		local viewport = viewportSize()
		local width = container.Size.X.Offset
		local height = container.Size.Y.Offset
		local halfX = math.max(0, (viewport.X - width) / 2)
		local halfY = math.max(0, (viewport.Y - height) / 2)
		local x, y = 0, 0
		if side ~= "center" and side ~= "middle" then
			if side:find("left", 1, true) then
				x = -(halfX - margin)
			elseif side:find("right", 1, true) then
				x = halfX - margin
			end
			if side:find("top", 1, true) then
				y = -(halfY - margin)
			elseif side:find("bottom", 1, true) then
				y = halfY - margin
			end
		end
		return self:SetPosition(x, y)
	end

	-- A small attention bounce: the window scales, the accent rail kicks and a
	-- temporary accent stroke flashes over the border. The flash is its own
	-- instance, so the resting/dragged stroke keeps whatever transparency the
	-- drag owner gave it.
	function window:Pulse()
		if self.Destroyed or not self.Visible then
			return self
		end
		if self.OpenScale then
			self.OpenScale.Scale = 0.985
			V.Motion.To(self.OpenScale, { Scale = 1 }, 0.3, V.Motion.Pop)
		end
		if self.Main and V.Motion.Enabled then
			local previous = self.Main:FindFirstChild("PulseStroke")
			if previous then
				pcall(function()
					previous:Destroy()
				end)
			end
			local flash = V.Util.Stroke(self.Main, V.Theme.Colors.Accent, 1, 0.08)
			flash.Name = "PulseStroke"
			V.Motion.To(flash, { Transparency = 1 }, 0.5, V.Motion.Soft)
			V.Motion.After(0.55, function()
				pcall(function()
					flash:Destroy()
				end)
			end)
		end
		if self.HeaderAccent then
			V.Motion.Pop(self.HeaderAccent, 1.3, 0.24)
		end
		return self
	end

	-- Replay the window's own assemble. Library:PlaySplash uses this after the
	-- splash leaves so the whole startup animation runs again, not just the card.
	function window:ReplayEntrance(delayTime)
		if self.Destroyed or not self.Visible or self.Minimized then
			return self
		end
		self.EntrancePlayed = false
		delayTime = tonumber(delayTime) or 0
		if self.OpenScale and V.Motion.Enabled then
			self.OpenScale.Scale = 0.94
			V.Motion.To(self.OpenScale, { Scale = 1 }, 0.24, V.Motion.Pop, nil, delayTime)
		end
		playEntrance(delayTime)
		return self
	end

	-- Cycle through the visible tabs. direction 1 goes forward and -1 backward;
	-- the ends wrap. Hidden and locked tabs are skipped.
	function window:NextTab(direction)
		direction = tonumber(direction) or 1
		if direction == 0 then
			direction = 1
		end
		local list = {}
		for _, tab in ipairs(self.Tabs) do
			if not tab.Locked and tab.TabButton and tab.TabButton.Visible ~= false then
				table.insert(list, tab)
			end
		end
		if #list == 0 then
			return self
		end
		local current = 0
		for index, tab in ipairs(list) do
			if tab == self.SelectedTab then
				current = index
				break
			end
		end
		local step = direction > 0 and 1 or -1
		local distance = math.max(1, math.floor(math.abs(direction)))
		local nextIndex
		if current == 0 then
			nextIndex = step > 0 and 1 or #list
		else
			nextIndex = ((current - 1 + step * distance) % #list) + 1
		end
		self:SelectTab(list[nextIndex])
		return self
	end

	function window:PreviousTab()
		return self:NextTab(-1)
	end

	function window:SetAccent(color)
		V.SetAccent(color)
		return self
	end

	function window:SetTheme(name)
		V.SetTheme(name)
		return self
	end

	function window:GetTabs()
		return self.Tabs
	end

	function window:Destroy()
		if self.Destroyed then
			return
		end
		self.Destroyed = true
		if V.CloseAllPopups then
			V.CloseAllPopups(self)
		end
		-- Release every element this window owned so configs, search and the
		-- flag table do not keep pointing at destroyed rows. The instances stay
		-- alive until the close animation ends, otherwise the window blanks out
		-- and then shrinks.
		local function releaseElements()
			for index = #V.Registry, 1, -1 do
				local element = V.Registry[index]
				if element and element.Window == self then
					pcall(element.Destroy, element)
				end
			end
		end
		local function dispose()
			releaseElements()
			pcall(function()
				container:Destroy()
			end)
		end
		-- Close with the same motion as hide, then remove the instances.
		if V.Motion.Enabled and window.OpenScale then
			V.Motion.To(window.OpenScale, { Scale = 0.94 }, 0.12, V.Motion.Soft, Enum.EasingDirection.In)
			V.Motion.After(0.12, dispose)
		else
			dispose()
		end
		for _, tab in ipairs(self.Tabs) do
			V.ReleaseConnections(tab)
		end
		V.ReleaseConnections(self)
		for index = #V.Windows, 1, -1 do
			if V.Windows[index] == self then
				table.remove(V.Windows, index)
			end
		end
		if #V.Windows == 0 then
			V.State.Visible = false
		end
		if self.OnClose then
			V.Call({ Callback = self.OnClose, Title = "OnClose" }, self)
		end
	end

	function window:Close()
		self:Destroy()
	end

	function window:Notify(notification)
		return V.Notify(notification)
	end

	function window:Dialog(dialog)
		return V.CreateDialog(dialog, self)
	end

	function window:SaveConfig(name)
		return V.SaveConfig(name)
	end

	function window:LoadConfig(name)
		return V.LoadConfig(name)
	end

	function window:SettingsTab(options)
		return V.BuildSettingsTab(self, options)
	end

	function window:Search(query)
		return V.Search(self, query)
	end

	-- ── search wiring ──────────────────────────────────────────────────────
	V.Connect(searchInput:GetPropertyChangedSignal("Text"), function()
		window:Search(searchInput.Text)
	end)

	-- Escape clears the search and hands keyboard focus back to the game.
	V.Connect(V.Services.UserInputService.InputBegan, function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape and searchInput:IsFocused() then
			searchInput.Text = ""
			searchInput:ReleaseFocus()
		end
	end)
	-- Ctrl+F jumps straight into the search field from anywhere in the menu.
	V.Connect(V.Services.UserInputService.InputBegan, function(input, processed)
		if processed or input.KeyCode ~= Enum.KeyCode.F then
			return
		end
		local inputService = V.Services.UserInputService
		if inputService.GetFocusedTextBox and inputService:GetFocusedTextBox() then
			return
		end
		local control = false
		pcall(function()
			control = inputService:IsKeyDown(Enum.KeyCode.LeftControl)
				or inputService:IsKeyDown(Enum.KeyCode.RightControl)
		end)
		if not control then
			return
		end
		-- Several windows can be open: the topmost one owns the shortcut, so
		-- focus never lands on a window hidden behind another.
		if V.TopWindow() == window then
			searchInput:CaptureFocus()
		end
	end)

	-- Ctrl+Tab cycles the tabs of the topmost window; Shift reverses it. This is
	-- the same ownership rule as Ctrl+F, so two windows never both react.
	V.Connect(V.Services.UserInputService.InputBegan, function(input, processed)
		if processed or input.KeyCode ~= Enum.KeyCode.Tab then
			return
		end
		local inputService = V.Services.UserInputService
		if inputService.GetFocusedTextBox and inputService:GetFocusedTextBox() then
			return
		end
		local control = false
		pcall(function()
			control = inputService:IsKeyDown(Enum.KeyCode.LeftControl)
				or inputService:IsKeyDown(Enum.KeyCode.RightControl)
		end)
		if not control then
			return
		end
		local shift = false
		pcall(function()
			shift = inputService:IsKeyDown(Enum.KeyCode.LeftShift)
				or inputService:IsKeyDown(Enum.KeyCode.RightShift)
		end)
		if V.TopWindow() == window then
			window:NextTab(shift and -1 or 1)
		end
	end)

	-- first tab
	if #window.Tabs > 0 then
		window:SelectTab(window.Tabs[1])
	else
		headerTitle.Text = window.Title
		headerSubtitle.Text = window.Subtitle
	end

	-- auto-build the settings tab when asked
	-- One UIScale drives the entrance and every later show/hide, so the menu
	-- grows out of its own centre rather than popping into place.
	local openScale = V.Util.New("UIScale", { Name = "VoodooOpenScale", Scale = 0.94 })
	openScale.Parent = container
	window.OpenScale = openScale

	-- A window can open with the usual hub tabs in place: `Tabs = true` builds
	-- Library.DefaultTabs, and a table builds those titles instead. They are
	-- built before the settings tab, so the sidebar reads Main, Combat, ... and
	-- Settings last, and the menu opens on the first standard tab.
	if options.Tabs then
		window:DefaultTabs(type(options.Tabs) == "table" and options.Tabs or nil)
	end

	if options.SettingsTab then
		window:SettingsTab(options.SettingsTabOptions)
	end

	-- Re-apply per-tab text colours after a theme switch (they are tweened on
	-- selection, so the raw theme binding alone would lose the active state).
	if V.ThemeChanged then
		V.Connect(V.ThemeChanged, function()
			for _, tab in ipairs(window.Tabs) do
				if tab.RefreshColors then
					tab.RefreshColors()
				end
			end
		end)
	end

	-- End the window-owned capture before the intro starts: its skip listeners
	-- belong to the splash, not the window, so destroying the window during the
	-- intro cannot strand a modal overlay on screen.
	V.EndConnectionCapture(_capture, window)

	-- Build behind the intro: the window only animates in when the splash
	-- starts leaving, so both transitions never run at the same time.
	local wantsSplash = options.Splash
	if wantsSplash == nil then
		wantsSplash = V.Splash.Enabled
	end
	if wantsSplash and V.Splash.Play then
		window.Visible = true
		container.Visible = false
		V.Splash.Play(function()
			-- Start the entrance a beat into the splash fade, so it is seen.
			revealWindow(0.16)
		end)
	else
		revealWindow(0)
	end
	V.State.Loaded = true

	return window
end

-- ── search ─────────────────────────────────────────────────────────────────

function V.ScoreMatch(query, text)
	if query == "" then
		return 0
	end
	query = query:lower()
	text = tostring(text or ""):lower()
	if text == "" then
		return 0
	end
	if text == query then
		return 100
	end
	if text:sub(1, #query) == query then
		return 80
	end
	if text:find(query, 1, true) then
		return 60
	end
	-- word-prefix match
	for word in text:gmatch("[%w_]+") do
		if word:sub(1, #query) == query then
			return 50
		end
	end
	return 0
end

function V.CollectSearchResults(window, query)
	local results = {}
	if query == "" then
		return results
	end

	for _, entry in ipairs(V.SearchIndex or {}) do
		if entry.Window == window and (not entry.Element or entry.Element.Visible ~= false) then
			local score = V.ScoreMatch(query, entry.Title)
			local descScore = V.ScoreMatch(query, entry.Desc) * 0.6
			local flagScore = V.ScoreMatch(query, entry.Flag) * 0.5
			local best = math.max(score, descScore, flagScore)
			if best > 0 then
				table.insert(results, { Entry = entry, Score = best })
			end
		end
	end

	for _, tab in ipairs(window.Tabs) do
		local score = V.ScoreMatch(query, tab.Title)
		if score > 0 then
			table.insert(results, {
				Score = score + 10,
				Tab = tab,
				Title = tab.Title,
				IsTab = true,
			})
		end
	end

	table.sort(results, function(a, b)
		if a.Score == b.Score then
			local aTitle = a.Entry and a.Entry.Title or a.Title or ""
			local bTitle = b.Entry and b.Entry.Title or b.Title or ""
			return aTitle < bTitle
		end
		return a.Score > b.Score
	end)

	return results
end

local ELEMENT_GLYPHS = {
	Toggle = "◉",
	Slider = "≡",
	Dropdown = "▾",
	MultiDropdown = "▾",
	Input = "⌨",
	Keybind = "⚿",
	ColorPicker = "◐",
	Button = "▢",
	Label = "•",
	Paragraph = "▤",
	PlayerList = "☺",
	Progress = "▭",
	Divider = "—",
	Tabbox = "▣",
	Image = "▧",
}

local function createSearchRow(window, result, order)
	local title
	local subtitle
	local glyph
	local onClick

	if result.IsTab then
		title = result.Tab.Title
		subtitle = "Tab"
		glyph = result.Tab.Icon and nil or "▣"
		onClick = function()
			window.SearchInput.Text = ""
			window:SelectTab(result.Tab)
		end
	else
		local entry = result.Entry
		local element = entry.Element
		if not element or element.Destroyed then
			return nil
		end
		title = entry.Title
		local sectionName = entry.Section and entry.Section.Title
		subtitle = (entry.Tab and entry.Tab.Title or "Tab")
		if sectionName and sectionName ~= "" then
			subtitle = subtitle .. "  ›  " .. sectionName
		end
		glyph = ELEMENT_GLYPHS[entry.Type] or "•"
		onClick = function()
			window.SearchInput.Text = ""
			if entry.Tab then
				window:SelectTab(entry.Tab)
			end
			if V.HighlightElement then
				V.HighlightElement(element)
			end
		end
	end

	local row = V.Util.New("TextButton", {
		Name = "Result" .. order,
		BackgroundColor3 = V.Theme.Colors.Panel,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 38),
		LayoutOrder = order,
		Text = "",
		AutoButtonColor = false,
	})
	V.Util.Corner(row, 6)
	row.Parent = window.SearchContent

	local glyphLabel = V.Util.New("TextLabel", {
		Name = "Glyph",
		BackgroundColor3 = V.Theme.Colors.PanelAlt,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 9),
		Size = UDim2.fromOffset(20, 20),
		Font = V.FontMedium,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Muted,
		Text = glyph or "•",
	})
	V.Util.Corner(glyphLabel, 5)
	V.BindTheme(glyphLabel, "BackgroundColor3", "PanelAlt")
	V.BindTheme(glyphLabel, "TextColor3", "Muted")
	glyphLabel.Parent = row

	local titleLabel = V.Util.New("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(36, 5),
		Size = UDim2.new(1, -48, 0, 15),
		Font = V.FontMedium,
		TextSize = 12,
		TextColor3 = V.Theme.Colors.Text,
		Text = tostring(title),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	V.BindTheme(titleLabel, "TextColor3", "Text")
	titleLabel.Parent = row

	local subtitleLabel = V.Util.New("TextLabel", {
		Name = "Subtitle",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(36, 20),
		Size = UDim2.new(1, -48, 0, 12),
		Font = V.Font,
		TextSize = 10,
		TextColor3 = V.Theme.Colors.Dim,
		Text = tostring(subtitle or ""),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	V.BindTheme(subtitleLabel, "TextColor3", "Dim")
	subtitleLabel.Parent = row

	row.MouseEnter:Connect(function()
		V.Util.Tween(row, { BackgroundTransparency = 0.5 }, 0.1)
	end)
	row.MouseLeave:Connect(function()
		V.Util.Tween(row, { BackgroundTransparency = 1 }, 0.1)
	end)
	row.MouseButton1Click:Connect(function()
		onClick()
	end)

	return row
end

function V.Search(window, query)
	query = tostring(query or ""):gsub("^%s+", ""):gsub("%s+$", "")
	window.SearchText = query

	if query == "" then
		window.SearchPage.Visible = false
		if window.SelectedTab and window.SelectedTab.Page then
			if window.SetPageShown then
				window.SetPageShown(window.SelectedTab, true)
			else
				window.SelectedTab.Page.Visible = true
			end
			if window.HeaderTitle then
				window.HeaderTitle.Text = window.SelectedTab.Title
				window.HeaderSubtitle.Text = window.SelectedTab.Desc or ""
			end
		end
		return
	end

	-- Entering search slides the results page in once; later keystrokes just
	-- rebuild rows in place instead of re-running the transition.
	local wasSearching = window.SearchPage.Visible
	window.SearchPage.Visible = true
	if not wasSearching and V.Motion.Enabled then
		window.SearchPage.Position = UDim2.fromOffset(0, 8)
		V.Motion.To(window.SearchPage, { Position = UDim2.fromOffset(0, 0) }, 0.18, V.Motion.Soft)
	end
	for _, tab in ipairs(window.Tabs) do
		if window.SetPageShown then
			window.SetPageShown(tab, false)
		elseif tab.Page then
			tab.Page.Visible = false
		end
	end
	if window.HeaderTitle then
		window.HeaderTitle.Text = "Search"
		window.HeaderSubtitle.Text = tostring(#query) .. " characters"
	end

	V.Util.Clear(window.SearchContent)
	local results = V.CollectSearchResults(window, query)
	window.SearchResults = results

	local header = V.Util.New("TextLabel", {
		Name = "ResultsHeader",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18),
		Font = V.FontBold,
		TextSize = 10,
		TextColor3 = V.Theme.Colors.Muted,
		Text = string.upper(string.format("%d result%s", #results, #results == 1 and "" or "s")),
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 1,
	})
	V.BindTheme(header, "TextColor3", "Muted")
	header.Parent = window.SearchContent

	if #results == 0 then
		local empty = V.Util.New("TextLabel", {
			Name = "Empty",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 40),
			Font = V.Font,
			TextSize = 12,
			TextColor3 = V.Theme.Colors.Dim,
			Text = "No elements match \"" .. query .. "\"",
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = 2,
		})
		V.BindTheme(empty, "TextColor3", "Dim")
		empty.Parent = window.SearchContent
		return
	end

	local shown = 0
	for _, result in ipairs(results) do
		if shown >= 80 then
			break
		end
		shown = shown + 1
		createSearchRow(window, result, shown + 1)
	end
end

-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 5 — containers, sections and the basic elements
-- ═══════════════════════════════════════════════════════════════════════════

V.Registry = {}       -- every live element object
V.SearchIndex = {}    -- flattened entries used by the search page
V.FlagOwner = {}      -- flag -> element

local function slugify(text)
	text = tostring(text or ""):lower()
	text = text:gsub("[^%w]+", "_")
	text = text:gsub("^_+", ""):gsub("_+$", "")
	if text == "" then
		text = "flag"
	end
	return text
end

-- Returns the flag for an element. Explicit flags win; otherwise a unique slug
-- is generated from the title so configs work without any extra setup.
function V.ResolveFlag(options, title)
	if options.Flag == false or options.NoFlag then
		return nil
	end
	if options.Flag ~= nil then
		return tostring(options.Flag)
	end
	local base = slugify(title)
	local flag = base
	local index = 1
	while V.FlagOwner[flag] ~= nil do
		index = index + 1
		flag = base .. "_" .. index
	end
	return flag
end

function V.RegisterElement(element)
	table.insert(V.Registry, element)
	if element.Flag then
		V.FlagOwner[element.Flag] = element
		if V.Flags[element.Flag] == nil then
			V.Flags[element.Flag] = element.Value
		end
	end
	if not element.NoSearch then
		table.insert(V.SearchIndex, {
			Window = element.Window,
			Tab = element.Tab,
			Section = element.Section,
			Title = element.Title,
			Desc = element.Desc,
			Flag = element.Flag,
			Type = element.Type,
			Element = element,
		})
	end
	return element
end

function V.UnregisterElement(element)
	if V.ReleaseConnections then
		V.ReleaseConnections(element)
	end
	for index = #V.Registry, 1, -1 do
		if V.Registry[index] == element then
			table.remove(V.Registry, index)
		end
	end
	for index = #V.SearchIndex, 1, -1 do
		if V.SearchIndex[index].Element == element then
			table.remove(V.SearchIndex, index)
		end
	end
	if element.Flag and V.FlagOwner[element.Flag] == element then
		V.FlagOwner[element.Flag] = nil
		V.Flags[element.Flag] = nil
	end
	element.Destroyed = true
end

-- ── row factory ────────────────────────────────────────────────────────────

-- Creates the standard row used by almost every element:
--
--   [ Title                                   <control> ]
--   [ Description                                        ]
--
-- Returns a table with the pieces so elements can finish the layout.
function V.CreateRow(container, options)
	local target = container
	if container.GetRowTarget then
		target = container:GetRowTarget()
	end

	local hasDesc = options.Desc ~= nil and options.Desc ~= ""
	local height = options.Height or (hasDesc and 58 or 46)
	local controlWidth = options.ControlWidth or 0
	-- The control column is capped against the card width, so a narrow window
	-- (min size, split-screen, phone) keeps room for the row label. Factories
	-- that draw inside a control read the capped value back from the row.
	local windowWidth = 800
	if container.Window and container.Window.Container and container.Window.Container.Size then
		windowWidth = container.Window.Container.Size.X.Offset
	end
	local cardWidth = windowWidth - V.Layout.SidebarWidth - 8 - V.Layout.ContentPad - 14 - 24
	local maxControl = math.max(80, math.floor(cardWidth * 0.52))
	controlWidth = math.min(controlWidth, maxControl)

	local frame = V.Util.New("Frame", {
		Name = options.Type .. "Row",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = target:NextOrder(),
		ClipsDescendants = false,
		Active = true,
	})

	local hover = V.Util.New("Frame", {
		Name = "Hover",
		BackgroundColor3 = V.Theme.Colors.Hover,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(4, 1),
		Size = UDim2.new(1, -8, 1, -2),
		ZIndex = 0,
	})
	V.Util.Corner(hover, 5)
	hover.Parent = frame

	local titleY = hasDesc and 10 or 0
	local title = V.Util.New("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, titleY),
		Size = UDim2.new(1, -(controlWidth + 30), hasDesc and 19 or height, 0),
		Font = V.FontMedium,
		TextSize = V.TextSize,
		TextColor3 = V.Theme.Colors.Text,
		Text = tostring(options.Title or ""),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 1,
	})
	V.BindTheme(title, "TextColor3", "Text")
	title.Parent = frame

	local desc
	if hasDesc then
		desc = V.Util.New("TextLabel", {
			Name = "Desc",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(12, 32),
			Size = UDim2.new(1, -(options.ControlWidth or 30) - 28, 0, 15),
			Font = V.Font,
			TextSize = V.TextSizeSmall,
			TextColor3 = V.Theme.Colors.Muted,
			Text = tostring(options.Desc),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 1,
		})
		V.BindTheme(desc, "TextColor3", "Muted")
		desc.Parent = frame
	end

	local control = V.Util.New("Frame", {
		Name = "Control",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.new(0, controlWidth, 1, 0),
		ZIndex = 2,
	})
	control.Parent = frame

	local divider = V.Util.New("Frame", {
		Name = "Divider",
		BackgroundColor3 = V.Theme.Colors.Divider,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 10, 1, -1),
		Size = UDim2.new(1, -20, 0, 1),
		ZIndex = 1,
		Visible = false,
	})
	V.BindTheme(divider, "BackgroundColor3", "Divider")
	divider.Parent = frame

	local row = {
		Frame = frame,
		Hover = hover,
		Title = title,
		Desc = desc,
		Control = control,
		Divider = divider,
		Height = height,
		ControlWidth = controlWidth,
	}

	-- Subtle hover highlight. Buttons opt out with Hover = false. The label
	-- leans two pixels toward the control, which makes a dense row feel alive
	-- without moving the control itself.
	if options.Hover ~= false then
		frame.MouseEnter:Connect(function()
			V.Util.Tween(hover, { BackgroundTransparency = 0.45 }, 0.12)
			V.Motion.To(title, { Position = UDim2.fromOffset(14, titleY) }, 0.14)
			if desc then
				V.Motion.To(desc, { Position = UDim2.fromOffset(14, 32) }, 0.14)
			end
		end)
		frame.MouseLeave:Connect(function()
			V.Util.Tween(hover, { BackgroundTransparency = 1 }, 0.12)
			V.Motion.To(title, { Position = UDim2.fromOffset(12, titleY) }, 0.14)
			if desc then
				V.Motion.To(desc, { Position = UDim2.fromOffset(12, 32) }, 0.14)
			end
		end)
	end

	target:AddRow(row)
	return row
end

-- ── container API ──────────────────────────────────────────────────────────

local ELEMENT_ALIASES = {
	Section = "Section",
	Groupbox = "Section",
	Group = "Section",
	Label = "Label",
	Paragraph = "Paragraph",
	Button = "Button",
	Toggle = "Toggle",
	Slider = "Slider",
	Dropdown = "Dropdown",
	MultiDropdown = "MultiDropdown",
	Input = "Input",
	TextBox = "Input",
	Textbox = "Input",
	Keybind = "Keybind",
	KeyPicker = "Keybind",
	ColorPicker = "ColorPicker",
	Colorpicker = "ColorPicker",
	PlayerList = "PlayerList",
	Progress = "Progress",
	Image = "Image",
	Space = "Space",
	Divider = "Divider",
	Tabbox = "Tabbox",
}

function V.AttachContainer(container)
	container.Order = container.Order or 0
	container.Type = container.Type or "Tab"

	function container:NextOrder()
		self.Order = self.Order + 1
		return self.Order
	end

	function container:AddRow(row)
		row.Frame.Parent = self.Content
		if self.LastRow and self.LastRow.Divider then
			self.LastRow.Divider.Visible = false
		end
		if row.Divider then
			row.Divider.Visible = self.ShowDividers ~= false
		end
		self.LastRow = row
		self.LastElement = row
	end

	-- Tab-like containers route rows into the most recent section, creating an
	-- unnamed one on demand so `Tab:Toggle` works without a Section first.
	function container:GetRowTarget()
		if self.Type == "Section" or self.Type == "TabboxPage" then
			return self
		end
		if not self.DefaultSection then
			self.DefaultSection = V.CreateSection(self, { Title = nil, Silent = true })
		end
		return self.CurrentSection or self.DefaultSection
	end

	for apiName, factoryName in pairs(ELEMENT_ALIASES) do
		container[apiName] = function(self, ...)
			local factory = V.Elements[factoryName]
			if not factory then
				warn("[Voodoo] element '" .. tostring(factoryName) .. "' is unavailable")
				return nil
			end
			return factory(self, ...)
		end
		container["Add" .. apiName] = container[apiName]
		container["Create" .. apiName] = container[apiName]
	end
end

-- ── sections ───────────────────────────────────────────────────────────────

function V.CreateSection(parent, first, second)
	local _capture = V.BeginConnectionCapture()
	local options = {}
	if type(first) == "string" then
		options.Title = first
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end
	options.Title = options.Title or options.Name
	options.Side = options.Side or options.Column

	local headerless = options.Silent == true or options.Title == nil or options.Title == ""

	local section = {
		Type = "Section",
		Title = options.Title or "General",
		Headerless = headerless,
		Collapsed = false,
		Window = parent.Window,
		Tab = parent.Tab or parent,
		Parent = parent,
		Order = 0,
	}

	local holder = V.Util.New("Frame", {
		Name = "Section_" .. (options.Title or "General"),
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = parent:NextOrder(),
	})
	holder.Parent = parent.Content

	local y = 0
	if not headerless then
		local header = V.Util.New("Frame", {
			Name = "Header",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 32),
			Position = UDim2.fromOffset(0, 0),
		})
		header.Parent = holder

		-- Small accent tick before the label: the section title reads as a
		-- heading instead of another dim line of body text.
		local marker = V.Util.New("Frame", {
			Name = "Marker",
			BackgroundColor3 = V.Theme.Colors.Accent,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, 11),
			Size = UDim2.fromOffset(2, 12),
		})
		V.Util.Corner(marker, 1)
		V.BindTheme(marker, "BackgroundColor3", "Accent")
		marker.Parent = header

		local headerLabel = V.Util.New("TextLabel", {
			Name = "Title",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(12, 9),
			Size = UDim2.new(1, -44, 0, 15),
			Font = V.FontBold,
			TextSize = 12,
			TextColor3 = V.Theme.Colors.Muted,
			Text = string.upper(tostring(options.Title)),
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		V.BindTheme(headerLabel, "TextColor3", "Muted")
		headerLabel.Parent = header

		local chevron = V.Util.New("TextButton", {
			Name = "Collapse",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -6, 0.5, 0),
			Size = UDim2.fromOffset(16, 16),
			Font = V.FontMedium,
			TextSize = 12,
			TextColor3 = V.Theme.Colors.Dim,
			Text = "▾",
			AutoButtonColor = false,
		})
		V.BindTheme(chevron, "TextColor3", "Dim")
		chevron.Parent = header
		V.Connect(chevron.MouseEnter, function()
			V.Motion.To(chevron, { TextColor3 = V.Theme.Colors.Accent }, 0.16)
		end)
		V.Connect(chevron.MouseLeave, function()
			V.Motion.To(chevron, { TextColor3 = V.Theme.Colors.Dim }, 0.16)
		end)

		section.HeaderFrame = header
		section.HeaderLabel = headerLabel
					section.Chevron = chevron
		y = 32
	end

	local card = V.Util.New("Frame", {
		Name = "Card",
		BackgroundColor3 = V.Theme.Colors.Panel,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, y),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	V.Util.Corner(card, 12)
	V.BindTheme(card, "BackgroundColor3", "Panel")
	V.Util.Stroke(card, V.Theme.Colors.Outline, 1, 0.2)
	card.Parent = holder

	-- A one-pixel light edge along the top of the card gives the panel a lit
	-- rim instead of a flat fill.
	local cardEdge = V.Util.New("Frame", {
		Name = "Edge",
		BackgroundColor3 = Color3.fromHex("#FFFFFF"),
		BackgroundTransparency = 0.94,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -16, 0, 1),
		ZIndex = 2,
	})
	cardEdge.Parent = card

	local content = V.Util.New("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	content.Parent = card
	V.Util.Pad(content, 0, { Top = 12, Bottom = 12, Left = 12, Right = 12 })
	V.Util.List(content, 0)

	section.Frame = holder
	section.Card = card
	section.Content = content

	V.AttachContainer(section)

	if section.Chevron then
		V.Connect(section.Chevron.MouseButton1Click, function()
			section:Collapse(not section.Collapsed)
		end)
	end

	-- Every named section becomes the "current" one for the tab that owns it,
	-- so `Tab:Section(...)` followed by `Tab:Toggle(...)` flows naturally.
	if not headerless and (parent.Type == "Tab" or parent.Type == "TabboxPage") then
		parent.CurrentSection = section
	end
	if not headerless and section.Tab and section.Tab.Sections then
		table.insert(section.Tab.Sections, section)
	end

	-- Accordion: the card is measured, then its height is tweened while the
	-- content is clipped, and AutomaticSize is restored afterwards.
	function section:Collapse(collapsed)
		collapsed = collapsed and true or false
		if self.Collapsed == collapsed then
			return self
		end
		self.Collapsed = collapsed
		if self.Chevron then
			self.Chevron.Text = collapsed and "▸" or "▾"
			V.Motion.Pop(self.Chevron, 0.8, 0.18)
		end
		if self.HeaderFrame then
			self.HeaderFrame.Visible = true
		end
		local card = self.Card
		local content = self.Content
		if not card or not content or not V.Motion.Enabled then
			-- Motion turned off mid-fold: cancel the tween and its restore step,
			-- then put the card straight into its resting state.
			if self.HeightTween then
				pcall(function()
					self.HeightTween:Cancel()
				end)
				self.HeightTween = nil
			end
			self.HeightToken = (self.HeightToken or 0) + 1
			if card then
				card.AutomaticSize = Enum.AutomaticSize.Y
				card.Size = UDim2.new(1, 0, 0, 0)
				card.ClipsDescendants = false
			end
			if content then
				content.Visible = not collapsed
			end
			return self
		end
		-- Cancel the previous fold and invalidate its restore callback, so fast
		-- toggles never leave two Size tweens fighting over the card.
		if self.HeightTween then
			pcall(function()
				self.HeightTween:Cancel()
			end)
		end
		self.HeightToken = (self.HeightToken or 0) + 1
		local token = self.HeightToken
		if collapsed then
			local height = math.floor(card.AbsoluteSize.Y)
			card.ClipsDescendants = true
			card.AutomaticSize = Enum.AutomaticSize.None
			card.Size = UDim2.new(1, 0, 0, math.max(0, height))
			self.HeightTween = V.Motion.To(card, { Size = UDim2.new(1, 0, 0, 0) }, 0.2)
			V.Motion.After(0.2, function()
				if self.HeightToken == token and self.Collapsed then
					content.Visible = false
					card.Size = UDim2.new(1, 0, 0, 0)
					card.AutomaticSize = Enum.AutomaticSize.Y
					card.ClipsDescendants = false
				end
			end)
		else
			content.Visible = true
			local height = math.floor(content.AbsoluteSize.Y)
			card.ClipsDescendants = true
			card.AutomaticSize = Enum.AutomaticSize.None
			card.Size = UDim2.new(1, 0, 0, 0)
			self.HeightTween = V.Motion.To(card, { Size = UDim2.new(1, 0, 0, math.max(0, height)) }, 0.24)
			V.Motion.After(0.24, function()
				if self.HeightToken == token and not self.Collapsed then
					card.AutomaticSize = Enum.AutomaticSize.Y
					card.Size = UDim2.new(1, 0, 0, 0)
					card.ClipsDescendants = false
				end
			end)
		end
		return self
	end

	function section:SetTitle(title)
		self.Title = tostring(title)
		if self.HeaderLabel then
			self.HeaderLabel.Text = string.upper(self.Title)
		end
	end

	function section:Destroy()
		if self.Destroyed then
			return
		end
		for index = #V.Registry, 1, -1 do
			local element = V.Registry[index]
			if element and not element.Destroyed and V.ContainedBy(element, self) then
				pcall(element.Destroy, element)
			end
		end
		pcall(function()
			holder:Destroy()
		end)
		V.ReleaseConnections(self)
		self.Destroyed = true
	end

	V.EndConnectionCapture(_capture, section)
	return section
end

-- ── tabbox ─────────────────────────────────────────────────────────────────

-- True when `element` is placed anywhere inside `node` (section, tabbox page,
-- nested section). Used when a section is destroyed to release its children.
function V.ContainedBy(element, node)
	local current = element and element.Container
	while current do
		if current == node then
			return true
		end
		current = current.Parent
	end
	return false
end

function V.CreateTabbox(parent, options)
	if type(options) == "string" then
		options = { Title = options }
	elseif type(options) ~= "table" then
		options = {}
	end

	local box = {
		Type = "Tabbox",
		Title = options.Title or options.Name,
		Pages = {},
		Window = parent.Window,
		Parent = parent,
		OwnerTab = parent.Tab or parent,
		SelectedPage = nil,
	}
	box.Window = parent.Window

	local holder = V.Util.New("Frame", {
		Name = "Tabbox",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = parent:NextOrder(),
	})
	holder.Parent = parent.Content

	local card = V.Util.New("Frame", {
		Name = "Card",
		BackgroundColor3 = V.Theme.Colors.Panel,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	V.Util.Corner(card, 12)
	V.BindTheme(card, "BackgroundColor3", "Panel")
	V.Util.Stroke(card, V.Theme.Colors.Outline, 1, 0.2)
	card.Parent = holder

	local header = V.Util.New("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 34),
	})
	header.Parent = card
	V.Util.Pad(header, 0, { Left = 8, Right = 8, Top = 6, Bottom = 0 })

	local headerList = V.Util.New("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 0),
	})
	headerList.Parent = header
	local headerLayout = V.Util.List(headerList, 4, Enum.FillDirection.Horizontal)

	local underlineHolder = V.Util.New("Frame", {
		Name = "Underline",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 31),
		Size = UDim2.new(1, 0, 0, 2),
	})
	underlineHolder.Parent = card

	local content = V.Util.New("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	content.Parent = card
	V.Util.Pad(content, 0, { Top = 20, Bottom = 4, Left = 0, Right = 0 })

	box.Frame = holder
	box.Card = card
	box.Content = content
	box.Header = headerList
	box.PagesHolder = content

	local underline = V.Util.New("Frame", {
		Name = "Bar",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BorderSizePixel = 0,
		Size = UDim2.new(0, 0, 1, 0),
		Position = UDim2.new(0, 8, 0, 0),
	})
	V.Util.Corner(underline, 1)
	V.BindTheme(underline, "BackgroundColor3", "Accent")
	underline.Parent = underlineHolder
	box.Underline = underline

	function box:Tab(first, second)
		local pageOptions = {}
		if type(first) == "string" then
			pageOptions.Title = first
		elseif type(first) == "table" then
			for key, value in pairs(first) do
				pageOptions[key] = value
			end
		end
		pageOptions.Title = pageOptions.Title or pageOptions.Name or ("Tab " .. (#self.Pages + 1))

		local page = {
			Type = "TabboxPage",
			Title = pageOptions.Title,
			Window = self.Window,
			Tab = self.OwnerTab,
			Box = self,
			Order = 0,
			Index = #self.Pages + 1,
			Parent = self,
		}

		local frame = V.Util.New("Frame", {
			Name = "Page_" .. pageOptions.Title,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = page.Index,
			Visible = false,
		})
		frame.Parent = self.PagesHolder

		local list = V.Util.New("Frame", {
			Name = "Content",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		})
		list.Parent = frame
		V.Util.List(list, 0)

		page.Frame = frame
		page.Content = list

		local button = V.Util.New("TextButton", {
			Name = "Tab_" .. pageOptions.Title,
			BackgroundColor3 = V.Theme.Colors.PanelAlt,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(10, 30),
			AutomaticSize = Enum.AutomaticSize.X,
			Font = V.FontMedium,
			TextSize = 12,
			TextColor3 = V.Theme.Colors.Muted,
			Text = pageOptions.Title,
			AutoButtonColor = false,
			LayoutOrder = page.Index,
		})
		V.Util.Corner(button, 7)
		V.Util.Pad(button, 0, { Left = 12, Right = 12, Top = 0, Bottom = 0 })
		V.BindTheme(button, "BackgroundColor3", "PanelAlt")
		button.Parent = self.Header
		page.TabButton = button

		V.AttachContainer(page)

		V.Connect(button.MouseButton1Click, function()
			self:SelectPage(page)
		end)
		V.Connect(button.MouseEnter, function()
			if self.SelectedPage ~= page then
				V.Util.Tween(button, { BackgroundTransparency = 0.6 }, 0.1)
			end
		end)
		V.Connect(button.MouseLeave, function()
			if self.SelectedPage ~= page then
				V.Util.Tween(button, { BackgroundTransparency = 1 }, 0.1)
			end
		end)

		table.insert(self.Pages, page)
		if #self.Pages == 1 then
			self:SelectPage(page)
		end
		return page
	end

	box.AddTab = box.Tab

	local function refreshUnderline()
		local page = box.SelectedPage
		if not page or not page.TabButton or not box.Card then
			return
		end
		local scale = V.State.Scale or 1
		local x = (page.TabButton.AbsolutePosition.X - box.Card.AbsolutePosition.X) / scale
		local width = page.TabButton.AbsoluteSize.X / scale
		V.Motion.To(underline, {
			Position = UDim2.new(0, math.floor(x + 4), 0, 0),
			Size = UDim2.new(0, math.max(0, math.floor(width - 8)), 1, 0),
		}, 0.18)
	end
	box.RefreshUnderline = refreshUnderline

	-- Auto-sized tab buttons settle a frame after creation, and the UI scale can
	-- change at any time, so the underline follows their real geometry.
	V.Connect(headerLayout:GetPropertyChangedSignal("AbsoluteContentSize"), refreshUnderline)
	V.Connect(card:GetPropertyChangedSignal("AbsoluteSize"), refreshUnderline)

	function box:SelectPage(page)
		if type(page) == "number" then
			page = self.Pages[page]
		end
		if not page then
			return
		end
		for _, other in ipairs(self.Pages) do
			local active = other == page
			other.Frame.Visible = active
			V.Util.Tween(other.TabButton, {
				TextColor3 = active and V.Theme.Colors.Text or V.Theme.Colors.Muted,
				BackgroundTransparency = active and 0.25 or 1,
			}, 0.12)
		end
		self.SelectedPage = page
		refreshUnderline()
	end

	-- Selected/unselected text colours are state-dependent, so re-apply them
	-- after a theme or accent change instead of binding a single colour.
	V.Connect(V.ThemeChanged, function()
		if box.SelectedPage then
			box:SelectPage(box.SelectedPage)
		end
	end)

	return box
end

-- ── element base ───────────────────────────────────────────────────────────

-- Returns the Tab an element belongs to, whether the container is a Tab, a
-- Section inside a Tab or a page inside a Tabbox.
function V.OwnerTab(container)
	if not container then
		return nil
	end
	if container.Type == "Tab" then
		return container
	end
	local tab = container.Tab
	if tab ~= nil and type(tab) ~= "function" then
		return tab
	end
	return nil
end

function V.NewElement(elementType, container, options)
	options = options or {}
	local target = container.GetRowTarget and container:GetRowTarget() or container
	local title = V.Util.NormalizeTitle(options, options.Title or "")

	local element = {
		Type = elementType,
		Container = target,
		Parent = container,
		Tab = V.OwnerTab(container),
		Window = container.Window,
		Title = title,
		Desc = options.Desc or options.Description,
		Callback = options.Callback,
		Options = options,
	}
	element.Flag = V.ResolveFlag(options, title)
	element.Section = (target.Type == "Section" and not target.Headerless) and target or nil

	return element
end

-- Shared destroy implementation: removes the row and drops registrations.
function V.AttachDestroy(element)
	-- Hiding is not destroying: the element keeps its flag, value and callbacks,
	-- so a toggle can reveal a slider later without rebuilding anything.
	function element:SetVisible(visible)
		self.Visible = visible ~= false
		if self.RowFrame then
			self.RowFrame.Visible = self.Visible
		end
		return self
	end

	function element:IsVisible()
		return self.Visible ~= false
	end

	function element:Destroy()
		if self.Destroyed then
			return
		end
		if self._entry then
			pcall(function()
				self._entry:Close()
			end)
			self._entry = nil
		end
		if self._keybinds then
			for _, keybind in ipairs(self._keybinds) do
				if not keybind.Destroyed then
					pcall(keybind.Destroy, keybind)
				end
			end
		end
		if self.RowFrame then
			pcall(function()
				self.RowFrame:Destroy()
			end)
		end
		V.UnregisterElement(self)
	end
	return element
end

-- ── label ──────────────────────────────────────────────────────────────────

V.Elements.Label = function(container, first, second)
	local options = {}
	if type(first) == "string" then
		options.Text = first
		if type(second) == "table" then
			for key, value in pairs(second) do
				options[key] = value
			end
		elseif second ~= nil then
			options.Color = second
		end
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	local text = options.Text or options.Title or ""
	local target = container.GetRowTarget and container:GetRowTarget() or container

	local frame = V.Util.New("Frame", {
		Name = "LabelRow",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, options.Height or 24),
		LayoutOrder = target:NextOrder(),
	})
	frame.Parent = target.Content

	local label = V.Util.New("TextLabel", {
		Name = "Label",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 3),
		Size = UDim2.new(1, -24, 1, -6),
		Font = options.Bold and V.FontBold or V.Font,
		TextSize = options.TextSize or 11,
		TextColor3 = options.Color or V.Theme.Colors.Muted,
		Text = tostring(text),
		TextXAlignment = options.Align == "Center" and Enum.TextXAlignment.Center
			or (options.Align == "Right" and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left),
		TextWrapped = options.Wrapped == true,
		RichText = options.RichText == true,
	})
	if not options.Color then
		V.BindTheme(label, "TextColor3", "Muted")
	end
	label.Parent = frame

	local element = {
		Type = "Label",
		Container = target,
		Tab = V.OwnerTab(container),
		Window = container.Window,
		Title = tostring(text),
		RowFrame = frame,
		Object = label,
		Value = text,
		NoSearch = true,
	}
	if options.Flag then
		element.Flag = tostring(options.Flag)
	end

	function element:SetText(value)
		self.Value = tostring(value)
		label.Text = self.Value
	end
	element.Set = element.SetText
	function element:Get()
		return self.Value
	end
	function element:Destroy()
		pcall(function()
			frame:Destroy()
		end)
		V.ReleaseConnections(element)
		element.Destroyed = true
	end

	return element
end

-- ── paragraph ──────────────────────────────────────────────────────────────

V.Elements.Paragraph = function(container, first, second)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		options.Content = second
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end
	options.Title = options.Title or options.Name or "Note"
	options.Content = options.Content or options.Text or options.Desc or ""

	local target = container.GetRowTarget and container:GetRowTarget() or container

	local frame = V.Util.New("Frame", {
		Name = "ParagraphRow",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 10),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = target:NextOrder(),
	})
	frame.Parent = target.Content

	local title = V.Util.New("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 15),
		Font = V.FontMedium,
		TextSize = 12,
		TextColor3 = V.Theme.Colors.Text,
		Text = tostring(options.Title),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	V.BindTheme(title, "TextColor3", "Text")
	title.Parent = frame

	local content = V.Util.New("TextLabel", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 25),
		Size = UDim2.new(1, -24, 0, 14),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = V.Font,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Muted,
		Text = tostring(options.Content),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
	})
	V.BindTheme(content, "TextColor3", "Muted")
	content.Parent = frame

	local element = {
		Type = "Paragraph",
		Container = target,
		Tab = V.OwnerTab(container),
		Window = container.Window,
		Title = options.Title,
		Desc = options.Content,
		RowFrame = frame,
		Object = content,
	}

	local divider = V.Util.New("Frame", {
		Name = "Divider",
		BackgroundColor3 = V.Theme.Colors.Divider,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 12, 1, -1),
		Size = UDim2.new(1, -24, 0, 1),
		Visible = false,
	})
	V.BindTheme(divider, "BackgroundColor3", "Divider")
	divider.Parent = frame
	target:AddRow({ Frame = frame, Divider = divider })

	function element:SetText(value)
		content.Text = tostring(value)
		self.Desc = content.Text
	end

	function element:SetTitle(value)
		title.Text = tostring(value)
		self.Title = title.Text
	end

	function element:Destroy()
		pcall(function()
			frame:Destroy()
		end)
		V.ReleaseConnections(element)
		element.Destroyed = true
	end

	return element
end

-- ── divider ────────────────────────────────────────────────────────────────

V.Elements.Divider = function(container, options)
	if type(options) == "string" then
		options = { Text = options }
	elseif type(options) ~= "table" then
		options = {}
	end

	local target = container.GetRowTarget and container:GetRowTarget() or container
	local hasText = options.Text ~= nil and options.Text ~= ""

	local frame = V.Util.New("Frame", {
		Name = "DividerRow",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, hasText and 28 or 14),
		LayoutOrder = target:NextOrder(),
	})
	frame.Parent = target.Content

	local line = V.Util.New("Frame", {
		Name = "Line",
		BackgroundColor3 = V.Theme.Colors.Divider,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.new(1, -24, 0, 1),
	})
	V.BindTheme(line, "BackgroundColor3", "Divider")
	line.Parent = frame

	if hasText then
		local label = V.Util.New("TextLabel", {
			Name = "Text",
			BackgroundColor3 = V.Theme.Colors.Panel,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 0),
			Size = UDim2.fromOffset(math.max(60, V.Util.TextWidth(V.FontMedium, 10, string.upper(options.Text)) + 16), 16),
			Font = V.FontMedium,
			TextSize = 10,
			TextColor3 = V.Theme.Colors.Dim,
			Text = string.upper(tostring(options.Text)),
		})
		V.BindTheme(label, "BackgroundColor3", "Panel")
		V.BindTheme(label, "TextColor3", "Dim")
		label.Parent = frame
	end

	local element = {
		Type = "Divider",
		Container = target,
		Tab = V.OwnerTab(container),
		Window = container.Window,
		Title = options.Text or "Divider",
		RowFrame = frame,
		NoSearch = true,
	}
	function element:Destroy()
		pcall(function()
			frame:Destroy()
		end)
		V.ReleaseConnections(element)
		element.Destroyed = true
	end
	return element
end

-- ── space ──────────────────────────────────────────────────────────────────

V.Elements.Space = function(container, height)
	local pixels = tonumber(height) or 8
	local target = container.GetRowTarget and container:GetRowTarget() or container
	local frame = V.Util.New("Frame", {
		Name = "Space",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, pixels),
		LayoutOrder = target:NextOrder(),
	})
	frame.Parent = target.Content
	return {
		Type = "Space",
		Container = target,
		Tab = V.OwnerTab(container),
		Window = container.Window,
		Title = "Space",
		RowFrame = frame,
		NoSearch = true,
		Destroy = function(self)
			pcall(function()
				frame:Destroy()
			end)
			V.ReleaseConnections(self)
			self.Destroyed = true
		end,
	}
end

-- ── button ─────────────────────────────────────────────────────────────────

V.Elements.Button = function(container, first, second)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		options.Callback = second
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	local title = options.Title or options.Text or "Button"
	if options.Callback == nil and type(options.Callback) ~= "function" then
		options.Callback = options.Click
	end

	-- Style picks a palette role: Default (surface), Accent (primary action),
	-- Danger (destructive) or Ghost (outline only). An explicit Color still
	-- wins over every style, so the old API keeps working unchanged.
	local style = tostring(options.Style or options.Variant or "Default")
	style = style:sub(1, 1):upper() .. style:sub(2):lower()
	if style ~= "Accent" and style ~= "Danger" and style ~= "Ghost" then
		style = "Default"
	end

	local function palette()
		local colors = V.Theme.Colors
		if options.Color then
			return {
				base = options.Color,
				hover = V.Util.Lighten(options.Color, 0.08),
				text = V.Util.ContrastText(options.Color),
				idle = 0,
				hovered = 0,
			}
		elseif style == "Accent" then
			return {
				base = colors.Accent,
				hover = V.Util.Lighten(colors.Accent, 0.14),
				text = V.AccentText(),
				idle = 0,
				hovered = 0,
			}
		elseif style == "Danger" then
			return {
				base = colors.Danger,
				hover = V.Util.Lighten(colors.Danger, 0.1),
				text = V.Util.ContrastText(colors.Danger),
				idle = 0,
				hovered = 0,
			}
		elseif style == "Ghost" then
			-- Outline at rest, with a faint surface only under the pointer.
			return {
				base = colors.Panel,
				hover = colors.Hover,
				text = colors.Text,
				idle = 1,
				hovered = 0.88,
			}
		end
		return {
			base = colors.PanelAlt,
			hover = V.Util.LerpColor(colors.PanelAlt, colors.Hover, 0.8),
			text = colors.Text,
			idle = 0,
			hovered = 0,
		}
	end

	local colors = palette()
	local hovered = false

	local baseTarget = container.GetRowTarget and container:GetRowTarget() or container

	local hasDesc = options.Desc ~= nil and options.Desc ~= ""
	local height = options.Height or (hasDesc and 52 or 38)

	local rowFrame = V.Util.New("Frame", {
		Name = "ButtonRow",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height + 8),
		LayoutOrder = baseTarget:NextOrder(),
	})
	rowFrame.Parent = baseTarget.Content

	local button = V.Util.New("TextButton", {
		Name = "Button",
		BackgroundColor3 = colors.base,
		BackgroundTransparency = colors.idle,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 1, -8),
		Font = V.FontMedium,
		TextSize = 13,
		TextColor3 = colors.text,
		Text = "",
		AutoButtonColor = false,
		ClipsDescendants = true,
	})
	V.Util.Corner(button, 8)
	button.Parent = rowFrame

	if style == "Ghost" then
		local stroke = V.Util.Stroke(button, V.Theme.Colors.Outline, 1, 0.2)
		V.BindTheme(stroke, "Color", "Outline")
	elseif style ~= "Default" or options.Color then
		-- A lit top edge on the filled styles, so a primary button does not read
		-- as a flat rectangle.
		V.Sheen(button, 90, 0.2)
	end

	local label = V.Util.New("TextLabel", {
		Name = "Label",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, hasDesc and 9 or 0),
		Size = UDim2.new(1, -24, hasDesc and 17 or 1, hasDesc and 0 or 0),
		Font = V.FontMedium,
		TextSize = V.TextSize,
		TextColor3 = colors.text,
		Text = tostring(title),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 1,
	})
	label.Parent = button

	local desc
	if hasDesc then
		label.Size = UDim2.new(1, -24, 0, 17)
		desc = V.Util.New("TextLabel", {
			Name = "Desc",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(12, 27),
			Size = UDim2.new(1, -24, 0, 15),
			Font = V.Font,
			TextSize = 12,
			TextColor3 = V.Theme.Colors.Muted,
			Text = tostring(options.Desc),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 1,
		})
		desc.Parent = button
	end

	-- On a filled style the description sits in a softened version of the label
	-- colour rather than the muted grey, which would sink into the accent.
	local function descColor()
		if style == "Accent" or style == "Danger" or options.Color then
			return V.Util.LerpColor(colors.text, colors.base, 0.32)
		end
		return V.Theme.Colors.Muted
	end

	local icon
	if options.Icon then
		icon = V.MakeIcon(options.Icon, 14, button)
		if icon then
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.new(0, 10, 0.5, 0)
			label.Position = UDim2.fromOffset(32, label.Position.Y.Offset)
			label.Size = UDim2.new(1, -46, label.Size.Y.Scale, label.Size.Y.Offset)
			if hasDesc then
				-- keep description aligned under the title
				desc.Position = UDim2.fromOffset(32, 27)
				desc.Size = UDim2.new(1, -46, 0, 15)
			end
		end
	end

	local function setIconColor(color)
		if not icon then
			return
		end
		if icon.ClassName == "ImageLabel" then
			icon.ImageColor3 = color
		else
			icon.TextColor3 = color
		end
	end

	local function applyTextColors()
		label.TextColor3 = colors.text
		if desc then
			desc.TextColor3 = descColor()
		end
		setIconColor(colors.text)
	end
	applyTextColors()

	local element = {
		Type = "Button",
		Container = baseTarget,
		Tab = V.OwnerTab(container),
		Window = container.Window,
		Title = title,
		Desc = options.Desc,
		Callback = options.Callback,
		RowFrame = rowFrame,
		Object = button,
		Style = style,
		Disabled = false,
		NoSearch = true,
	}

	-- Click ripple. A small circle grows from the click position and fades.
	local function ripple(x, y)
		V.Motion.Ripple(button, x, y, colors.text)
	end

	-- One owner for the button's look: "press", "hover" or "idle". A disabled
	-- button always lands in the idle branch, so a theme change or a stray
	-- hover can never make it look enabled.
	local function applyState(state)
		if element.Disabled then
			state = "idle"
		end
		if state == "press" then
			V.Motion.To(button, {
				Position = UDim2.fromOffset(10, 5),
				BackgroundTransparency = colors.hovered + 0.12,
			}, 0.08, V.Motion.Soft)
		elseif state == "hover" then
			V.Motion.To(button, {
				BackgroundColor3 = colors.hover,
				BackgroundTransparency = colors.hovered,
				Position = UDim2.fromOffset(10, 3),
			}, 0.16)
		else
			V.Motion.To(button, {
				BackgroundColor3 = colors.base,
				BackgroundTransparency = colors.idle + (element.Disabled and 0.25 or 0),
				Position = UDim2.fromOffset(10, 4),
			}, 0.18)
		end
	end

	V.Connect(button.MouseEnter, function()
		hovered = true
		-- Two pixels of lift, so the row reads as interactive before it is
		-- clicked, plus one pass of light.
		applyState("hover")
		if not element.Disabled then
			V.Motion.Shine(button, colors.text)
		end
	end)
	V.Connect(button.MouseLeave, function()
		hovered = false
		applyState("idle")
	end)
	V.Connect(button.MouseButton1Down, function()
		if element.Disabled then
			return
		end
		local mouse = V.Services.UserInputService:GetMouseLocation()
		local relative = mouse - button.AbsolutePosition
		ripple(relative.X, relative.Y)
		applyState("press")
	end)
	V.Connect(button.MouseButton1Up, function()
		V.Motion.To(button, { Position = UDim2.fromOffset(10, 3) }, 0.14, V.Motion.Pop)
		applyState(hovered and "hover" or "idle")
	end)
	V.Connect(button.MouseButton1Click, function()
		if element.Disabled then
			return
		end
		V.Call(element)
	end)

	-- Switching a theme rewrites every palette role, so a primary button has to
	-- re-read its colours instead of staying the old accent.
	V.Connect(V.ThemeChanged, function()
		colors = palette()
		applyTextColors()
		applyState(hovered and "hover" or "idle")
	end)

	function element:SetText(value)
		label.Text = tostring(value)
		self.Title = label.Text
		if self.Flag then
			V.Flags[self.Flag] = self.Title
		end
	end

	function element:SetDisabled(disabled)
		self.Disabled = disabled and true or false
		button.Active = not self.Disabled
		V.Util.Tween(label, { TextTransparency = self.Disabled and 0.5 or 0 }, 0.12)
		if desc then
			V.Util.Tween(desc, { TextTransparency = self.Disabled and 0.6 or 0 }, 0.12)
		end
		applyState(hovered and "hover" or "idle")
	end

	element.Set = element.SetText
	function element:Get()
		return self.Title
	end

	V.RegisterElement(element)
	V.AttachDestroy(element)
	return element
end
-- ── progress bar ───────────────────────────────────────────────────────────

V.Elements.Progress = function(container, first, second)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		options.Value = second
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	local element = V.NewElement("Progress", container, {
		Title = options.Title or "Progress",
		Desc = options.Desc,
		Flag = options.Flag,
	})

	local row = V.CreateRow(element.Container, {
		Type = "Progress",
		Title = element.Title,
		Desc = element.Desc,
		Height = element.Desc and 66 or 54,
		Hover = false,
	})

	local track = V.Util.New("Frame", {
		Name = "Track",
		BackgroundColor3 = V.Theme.Colors.InputBg,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 12, 1, -18),
		Size = UDim2.new(1, -24, 0, 7),
		ClipsDescendants = true,
		ZIndex = 2,
	})
	V.Util.Corner(track, 4)
	V.BindTheme(track, "BackgroundColor3", "InputBg")
	track.Parent = row.Frame

	local fill = V.Util.New("Frame", {
		Name = "Fill",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 3,
	})
	V.Util.Corner(fill, 4)
	V.BindTheme(fill, "BackgroundColor3", "Accent")
	fill.Parent = track
	-- White-to-grey sheen: it multiplies the themed accent, so the fill keeps
	-- its colour on every palette while gaining a top-lit edge.
	local fillSheen = V.Util.New("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(196, 196, 196)),
		Rotation = 90,
	})
	fillSheen.Parent = fill

	local valueLabel = V.Util.New("TextLabel", {
		Name = "Value",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(80, 14),
		Font = V.FontMono,
		TextSize = 10,
		TextColor3 = V.Theme.Colors.Muted,
		Text = "0%",
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 3,
	})
	V.BindTheme(valueLabel, "TextColor3", "Muted")
	valueLabel.Parent = row.Frame

	element.RowFrame = row.Frame
	element.Fill = fill
	element.Value = tonumber(options.Value) or 0

	function element:Set(value, text, silent)
		if text == true or text == false then
			-- ApplyConfig calls Set(value, true): the boolean is the silent flag,
			-- not a replacement label.
			silent = text
			text = nil
		end
		value = V.Util.Clamp(tonumber(value) or 0, 0, 1)
		self.Value = value
		local suffix = text or (math.floor(value * 100 + 0.5) .. "%")
		valueLabel.Text = tostring(suffix)
		V.Motion.To(fill, { Size = UDim2.fromScale(value, 1) }, 0.28)
		if self.Flag then
			V.Flags[self.Flag] = value
		end
		if not self.Silent and not silent then
			V.Call(self, value, text)
		end
	end

	function element.SaveValue(self)
		return self.Value
	end

	function element.LoadValue(self, value)
		self:Set(value, nil, true)
	end

	function element:Get()
		return self.Value
	end

	element.Silent = true
	element:Set(element.Value, options.Text)
	element.Silent = false
	V.RegisterElement(element)
	V.AttachDestroy(element)
	return element
end

-- ── image ──────────────────────────────────────────────────────────────────

V.Elements.Image = function(container, first, second)
	local options = {}
	if type(first) == "string" then
		options.Image = first
		options.Height = second
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	local target = container.GetRowTarget and container:GetRowTarget() or container
	local frame = V.Util.New("Frame", {
		Name = "ImageRow",
		BackgroundColor3 = V.Theme.Colors.PanelAlt,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, options.Height or 120),
		LayoutOrder = target:NextOrder(),
		ClipsDescendants = true,
	})
	V.Util.Corner(frame, 6)
	V.BindTheme(frame, "BackgroundColor3", "PanelAlt")
	frame.Parent = target.Content

	local image = V.Util.New("ImageLabel", {
		Name = "Image",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Image = options.Image or "",
		ScaleType = Enum.ScaleType.Fit,
	})
	image.Parent = frame

	local element = {
		Type = "Image",
		Container = target,
		Tab = V.OwnerTab(container),
		Window = container.Window,
		Title = options.Title or "Image",
		RowFrame = frame,
		Object = image,
	}
	function element:SetImage(imageId)
		image.Image = tostring(imageId)
	end
	element.Set = element.SetImage
	function element:Destroy()
		pcall(function()
			frame:Destroy()
		end)
		V.ReleaseConnections(element)
		element.Destroyed = true
	end
	return element
end

-- ── container factories + helpers ──────────────────────────────────────────

V.Elements.Section = function(container, first, second)
	return V.CreateSection(container, first, second)
end

V.Elements.Tabbox = function(container, options)
	return V.CreateTabbox(container, options)
end

-- Scrolls the element into view and flashes it. Used by search results and by
-- scripts that want to draw attention to a setting.
function V.HighlightElement(element)
	if not element or element.Destroyed then
		return
	end
	local tab = element.Tab
	if tab and tab.Window then
		tab.Window:SelectTab(tab)
	end

	local function flash()
		local row = element.RowFrame
		if not row or not row.Parent then
			return
		end
		local page = tab and tab.Page
		if page then
			local ok, offset = pcall(function()
				return row.AbsolutePosition.Y - page.AbsolutePosition.Y + page.CanvasPosition.Y
			end)
			if ok and offset then
				V.Util.Tween(page, { CanvasPosition = Vector2.new(0, math.max(0, offset - 80)) }, 0.2)
			end
		end

		local overlay = V.Util.New("Frame", {
			Name = "Highlight",
			BackgroundColor3 = V.Theme.Colors.Accent,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(4, 0),
			Size = UDim2.new(1, -8, 1, 0),
			ZIndex = 0,
		})
		V.Util.Corner(overlay, 5)
		overlay.Parent = row
		V.Util.Tween(overlay, { BackgroundTransparency = 1 }, 1.1)
		V.Motion.After(1.2, function()
			pcall(function()
				overlay:Destroy()
			end)
		end)
	end

	if task and task.defer then
		task.defer(flash)
	else
		flash()
	end
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 6 — toggle and slider
-- ═══════════════════════════════════════════════════════════════════════════

-- Re-applies a visual state after a theme switch without firing callbacks.
local function onThemeChanged(callback)
	if V.ThemeChanged then
		return V.ThemeChanged:Connect(callback)
	end
	return nil
end

V.OnThemeChanged = onThemeChanged

-- ── toggle ─────────────────────────────────────────────────────────────────

V.Elements.Toggle = function(container, first, second, third)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		options.Default = second
		options.Callback = third
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	local element = V.NewElement("Toggle", container, {
		Title = options.Title or "Toggle",
		Desc = options.Desc,
		Callback = options.Callback or options.Changed,
		Flag = options.Flag,
		NoFlag = options.NoFlag,
	})

	local row = V.CreateRow(element.Container, {
		Type = "Toggle",
		Title = element.Title,
		Desc = element.Desc,
		ControlWidth = 58,
		Height = options.Height,
	})

	local switch = V.Util.New("Frame", {
		Name = "Switch",
		BackgroundColor3 = V.Theme.Colors.InputBg,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(48, 26),
		ZIndex = 2,
	})
	V.Util.Corner(switch, 13)
	switch.Parent = row.Frame

	local switchStroke = V.Util.Stroke(switch, V.Theme.Colors.Outline, 1, 0.2)
	V.BindTheme(switchStroke, "Color", "Outline")

	local knob = V.Util.New("Frame", {
		Name = "Knob",
		BackgroundColor3 = V.Theme.Colors.Muted,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.fromOffset(22, 22),
		ZIndex = 3,
	})
	V.Util.Corner(knob, 11)
	knob.Parent = switch

	-- A soft accent glow behind the switch when enabled.
	local glow = V.Util.New("Frame", {
		Name = "Glow",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 8, 1, 8),
		ZIndex = 1,
	})
	V.Util.Corner(glow, 14)
	V.BindTheme(glow, "BackgroundColor3", "Accent")
	glow.Parent = switch

	element.RowFrame = row.Frame
	element.Value = (options.Default ~= nil and options.Default) or (options.Value ~= nil and options.Value) or false
	element.Value = element.Value and true or false
	element.Switch = switch
	element.Knob = knob
	element.Changed = V.Util.Signal.new()

	local function applyVisual(value)
		V.Motion.To(switch, {
			BackgroundColor3 = value and V.Theme.Colors.Accent or V.Theme.Colors.InputBg,
		}, 0.18)
		-- Back easing gives the knob a small overshoot, so the switch feels
		-- physical instead of sliding on rails.
		V.Motion.To(knob, {
			Position = UDim2.new(0, value and 24 or 2, 0, 2),
			BackgroundColor3 = value and V.AccentText() or V.Theme.Colors.Muted,
		}, 0.24, V.Motion.Pop)
		V.Motion.To(glow, {
			BackgroundTransparency = value and 0.82 or 1,
		}, 0.24)
	end

	function element:Set(value, silent)
		value = value and true or false
		local changed = value ~= self.Value
		self.Value = value
		self.Options.Value = value
		if self.Flag then
			V.Flags[self.Flag] = value
		end
		applyVisual(value)
		if changed then
			self.Changed:Fire(value)
		end
		if not silent then
			V.Call(self, value)
		end
		return self
	end

	function element:Get()
		return self.Value
	end

	function element:Toggle(silent)
		return self:Set(not self.Value, silent)
	end

	function element:SetText(text)
		self.Title = tostring(text)
		row.Title.Text = self.Title
	end

	local function activate()
		if element.Destroyed then
			return
		end
		-- A quick squeeze on the whole switch, so a click has weight even before
		-- the knob finishes its travel.
		V.Motion.Pop(switch, 0.93, 0.2)
		element:Toggle(false)
	end

	V.Connect(row.Frame.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			activate()
		end
	end)

	-- Every toggle can own a synced keybind. With the Keybind option one is
	-- created immediately; otherwise call :AddKeybind(key, mode) later. The bind
	-- has no row of its own: it lives in the keybind list overlay and configs.
	function element:AddKeybind(key, mode)
		if not V.AttachToggleKeybind then
			return nil
		end
		return V.AttachToggleKeybind(self, key, mode)
	end

	if options.Keybind or options.KeyBind or options.Key then
		local key = options.Keybind or options.KeyBind or options.Key
		element:AddKeybind(key, options.KeybindMode)
	end

	element:Set(element.Value, true)
	onThemeChanged(function()
		if not element.Destroyed then
			applyVisual(element.Value)
		end
	end)

	-- The docked keybind belongs to the toggle, so its key and mode are stored
	-- with the toggle's value instead of becoming a separate config entry.
	function element.SaveValue(self)
		local keybind = self._keybinds and self._keybinds[1]
		if keybind and not keybind.Destroyed and keybind.Key ~= nil then
			return {
				Value = self.Value,
				Key = keybind.Key.Name,
				Mode = keybind.Mode,
			}
		end
		return self.Value
	end

	function element.LoadValue(self, value)
		if type(value) == "table" then
			self:Set(value.Value == true, true)
			local keybind = self._keybinds and self._keybinds[1]
			if keybind and not keybind.Destroyed then
				if value.Key ~= nil then
					keybind:SetKey(value.Key, true)
				end
				if value.Mode ~= nil then
					keybind:SetMode(value.Mode, true)
				end
			end
		else
			self:Set(value, true)
		end
	end

	V.RegisterElement(element)
	V.AttachDestroy(element)
	return element
end

-- ── slider ─────────────────────────────────────────────────────────────────

local function decimalsFor(step)
	if not step or step <= 0 then
		return 0
	end
	local text = string.format("%.8f", step)
	local dot = text:find("%.")
	if not dot then
		return 0
	end
	local fraction = text:sub(dot + 1):gsub("0+$", "")
	return #fraction
end

V.Elements.Slider = function(container, first, second, third, fourth, fifth)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		options.Min = second
		options.Max = third
		options.Default = fourth
		options.Callback = fifth
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	options.Min = tonumber(options.Min) or 0
	options.Max = tonumber(options.Max) or 100
	if options.Max < options.Min then
		options.Min, options.Max = options.Max, options.Min
	end
	options.Default = tonumber(options.Default) or options.Min
	options.Default = V.Util.Clamp(options.Default, options.Min, options.Max)

	if options.Step == nil then
		local range = options.Max - options.Min
		if range <= 1 then
			options.Step = 0.01
		elseif range <= 10 then
			options.Step = 0.1
		else
			options.Step = 1
		end
	end

	local element = V.NewElement("Slider", container, {
		Title = options.Title or "Slider",
		Desc = options.Desc,
		Callback = options.Callback,
		Flag = options.Flag,
		NoFlag = options.NoFlag,
	})

	local controlWidth = 210
	local row = V.CreateRow(element.Container, {
		Type = "Slider",
		Title = element.Title,
		Desc = element.Desc,
		ControlWidth = controlWidth,
		Height = options.Height,
	})
	-- Follow the width the row actually granted, not the requested one.
	controlWidth = row.ControlWidth or controlWidth

	-- Value readout doubles as a text input for exact values.
	local valueBox = V.Util.New("TextBox", {
		Name = "Value",
		BackgroundColor3 = V.Theme.Colors.InputBg,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(58, 28),
		Font = V.FontMono,
		TextSize = 13,
		TextColor3 = V.Theme.Colors.Text,
		Text = "",
		PlaceholderText = "0",
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 3,
	})
	V.Util.Corner(valueBox, 5)
	V.BindTheme(valueBox, "BackgroundColor3", "InputBg")
	V.BindTheme(valueBox, "TextColor3", "Text")
	V.BindTheme(valueBox, "PlaceholderColor3", "Dim")
	valueBox.Parent = row.Control

	local valueStroke = V.Util.Stroke(valueBox, V.Theme.Colors.Outline, 1, 0.4)
	V.BindTheme(valueStroke, "Color", "Outline")

	local trackWidth = controlWidth - 68
	local track = V.Util.New("Frame", {
		Name = "Track",
		BackgroundColor3 = V.Theme.Colors.InputBg,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, 0),
		Size = UDim2.fromOffset(trackWidth, 7),
		ClipsDescendants = false,
		ZIndex = 2,
		Active = true,
	})
	V.Util.Corner(track, 4)
	V.BindTheme(track, "BackgroundColor3", "InputBg")
	track.Parent = row.Control

	local trackStroke = V.Util.Stroke(track, V.Theme.Colors.Outline, 1, 0.65)
	V.BindTheme(trackStroke, "Color", "Outline")

	local fill = V.Util.New("Frame", {
		Name = "Fill",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
		ZIndex = 3,
	})
	V.Util.Corner(fill, 4)
	V.BindTheme(fill, "BackgroundColor3", "Accent")
	fill.Parent = track
	-- White-to-grey sheen: it multiplies the themed accent, so the fill keeps
	-- its colour on every palette while gaining a top-lit edge.
	local fillSheen = V.Util.New("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(196, 196, 196)),
		Rotation = 90,
	})
	fillSheen.Parent = fill

	local knob = V.Util.New("Frame", {
		Name = "Knob",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(14, 14),
		ZIndex = 4,
	})
	V.Util.Corner(knob, 7)
	V.BindTheme(knob, "BackgroundColor3", "Accent")
	knob.Parent = track

	local knobInner = V.Util.New("Frame", {
		Name = "Inner",
		BackgroundColor3 = V.Theme.Colors.Background,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(5, 5),
		ZIndex = 4,
	})
	V.Util.Corner(knobInner, 3)
	V.BindTheme(knobInner, "BackgroundColor3", "Background")
	knobInner.Parent = knob

	-- Soft accent halo behind the knob: invisible at rest, warming up on hover
	-- and blooming while the slider is held.
	local halo = V.Util.New("Frame", {
		Name = "Halo",
		BackgroundColor3 = V.Theme.Colors.Accent,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(28, 28),
		ZIndex = 3,
	})
	V.Util.Corner(halo, 14)
	V.BindTheme(halo, "BackgroundColor3", "Accent")
	halo.Parent = knob

	element.RowFrame = row.Frame
	element.Value = options.Default
	element.Min = options.Min
	element.Max = options.Max
	element.Step = options.Step
	element.Suffix = options.Suffix or options.ValueName or ""
	element.Decimals = options.Decimals or decimalsFor(options.Step)
	element.Changed = V.Util.Signal.new()

	local function format(value)
		local text
		if options.Format then
			local ok, result = pcall(options.Format, value)
			text = ok and tostring(result) or V.Util.FormatNumber(value, element.Decimals)
		else
			local decimals = element._displayDecimals or element.Decimals
			if element._dragStep then
				decimals = decimalsFor(element._dragStep)
			end
			text = V.Util.FormatNumber(value, decimals)
		end
		return text .. (element.Suffix ~= "" and element.Suffix or "")
	end

	local function alphaOf(value)
		if element.Max == element.Min then
			return 0
		end
		return (value - element.Min) / (element.Max - element.Min)
	end

	local dragging = false

	-- Shift drags in tenths of a step, Ctrl drags in ten-step jumps. The fine
	-- value survives the release, so a precise setting is not rounded away.
	local function modifierStep()
		local inputService = V.Services.UserInputService
		if not inputService or not inputService.IsKeyDown then
			return nil
		end
		local shift = false
		pcall(function()
			shift = inputService:IsKeyDown(Enum.KeyCode.LeftShift)
				or inputService:IsKeyDown(Enum.KeyCode.RightShift)
		end)
		if shift then
			return element.Step / 10
		end
		local control = false
		pcall(function()
			control = inputService:IsKeyDown(Enum.KeyCode.LeftControl)
				or inputService:IsKeyDown(Enum.KeyCode.RightControl)
		end)
		if control then
			return element.Step * 10
		end
		return nil
	end

	local function render(value, animate)
		local alpha = V.Util.Clamp(alphaOf(value), 0, 1)
		local fillTarget = UDim2.fromScale(alpha, 1)
		local knobTarget = UDim2.fromScale(alpha, 0.5)
		if animate and V.Motion.Enabled and not dragging then
			-- Programmatic sets glide into place; dragging stays 1:1 with the mouse.
			V.Motion.To(fill, { Size = fillTarget }, 0.18)
			V.Motion.To(knob, { Position = knobTarget }, 0.18)
		else
			fill.Size = fillTarget
			knob.Position = knobTarget
		end
		if not valueBox:IsFocused() then
			element.Rendering = true
			valueBox.Text = format(value)
			element.Rendering = false
		end
	end

	function element:Set(value, silent)
		value = tonumber(value)
		if value == nil then
			return self
		end
		value = V.Util.Clamp(value, self.Min, self.Max)
		-- A modifier drag may quantise more finely (Shift) or more coarsely
		-- (Ctrl) than the slider's own step.
		value = V.Util.Round(value, self._dragStep or self.Step)
		value = V.Util.Clamp(value, self.Min, self.Max)
		-- Back on the slider's own grid: the extra precision borrowed by a fine
		-- drag is no longer needed, so the readout returns to its normal format.
		if self._displayDecimals and not self._dragStep and V.Util.Round(value, self.Step) == value then
			self._displayDecimals = nil
		end
		local changed = value ~= self.Value
		self.Value = value
		if self.Flag then
			V.Flags[self.Flag] = value
		end
		render(value, not dragging)
		if changed then
			self.Changed:Fire(value)
		end
		if not silent then
			V.Call(self, value)
		end
		return self
	end

	function element:Get()
		return self.Value
	end

	function element:SetMinMax(minimum, maximum)
		self.Min = tonumber(minimum) or self.Min
		self.Max = tonumber(maximum) or self.Max
		if self.Max < self.Min then
			self.Min, self.Max = self.Max, self.Min
		end
		self._displayDecimals = nil
		self:Set(self.Value, true)
		return self
	end

	function element:SetStep(step)
		self.Step = tonumber(step) or self.Step
		self.Decimals = decimalsFor(self.Step)
		self._displayDecimals = nil
		self:Set(self.Value, true)
		return self
	end

	function element:SetText(text)
		self.Title = tostring(text)
		row.Title.Text = self.Title
		return self
	end

	-- dragging ─────────────────────────────────────────────────────────────
	local function valueFromMouse()
		local mouse = V.Services.UserInputService:GetMouseLocation()
		local position = track.AbsolutePosition
		local size = track.AbsoluteSize
		local alpha = 0
		if size.X > 0 then
			alpha = (mouse.X - position.X) / size.X
		end
		alpha = V.Util.Clamp(alpha, 0, 1)
		return element.Min + alpha * (element.Max - element.Min)
	end

	V.Connect(track.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			V.Motion.To(knob, { Size = UDim2.fromOffset(17, 17) }, 0.14, V.Motion.Pop)
			V.Motion.To(halo, { BackgroundTransparency = 0.62 }, 0.16)
			element._dragStep = modifierStep()
			element:Set(valueFromMouse(), false)
		end
	end)
	V.Connect(V.Services.UserInputService.InputChanged, function(input)
		if not dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch then
			element._dragStep = modifierStep()
			element:Set(valueFromMouse(), false)
		end
	end)
	V.Connect(V.Services.UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			if dragging then
				dragging = false
				local fine = element._dragStep
				element._dragStep = nil
				V.Motion.To(knob, { Size = UDim2.fromOffset(14, 14) }, 0.16)
				V.Motion.To(halo, { BackgroundTransparency = 1 }, 0.22)
				if fine then
					-- Keep the fine reading and show enough decimals for it, then run
					-- the callback one last time without re-quantising. A value that
					-- landed back on the slider's own grid needs no extra decimals.
					if V.Util.Round(element.Value, element.Step) ~= element.Value then
						element._displayDecimals = math.max(element.Decimals, decimalsFor(fine))
					else
						element._displayDecimals = nil
					end
					render(element.Value, false)
					V.Call(element, element.Value)
				else
					element:Set(element.Value, false)
				end
			end
		end
	end)

	V.Connect(track.MouseEnter, function()
		V.Motion.To(knob, { Size = UDim2.fromOffset(16, 16) }, 0.18, V.Motion.Pop)
		V.Motion.To(halo, { BackgroundTransparency = 0.82 }, 0.2)
	end)
	V.Connect(track.MouseLeave, function()
		if not dragging then
			V.Motion.To(knob, { Size = UDim2.fromOffset(14, 14) }, 0.16)
			V.Motion.To(halo, { BackgroundTransparency = 1 }, 0.2)
		end
	end)

	-- typing an exact value ─────────────────────────────────────────────────
	V.Connect(valueBox.Focused, function()
		V.Util.Tween(valueStroke, { Color = V.Theme.Colors.Accent, Transparency = 0 }, 0.12)
		element.Rendering = true
		valueBox.Text = V.Util.FormatNumber(element.Value, element.Decimals)
		element.Rendering = false
	end)
	V.Connect(valueBox.FocusLost, function(enterPressed)
		V.Util.Tween(valueStroke, { Color = V.Theme.Colors.Outline, Transparency = 0.4 }, 0.12)
		local parsed = tonumber((valueBox.Text:gsub("[^%d%-%.]", "")))
		if parsed then
			element:Set(parsed, false)
		else
			render(element.Value)
		end
		if enterPressed then
			valueBox:ReleaseFocus()
		end
	end)
	V.Connect(valueBox:GetPropertyChangedSignal("Text"), function()
		if element.Rendering or valueBox:IsFocused() then
			return
		end
		local parsed = tonumber((valueBox.Text:gsub("[^%d%-%.]", "")))
		if parsed and parsed >= element.Min and parsed <= element.Max then
			element:Set(parsed, true)
		end
	end)

	element:Set(element.Value, true)
	onThemeChanged(function()
		if not element.Destroyed then
			render(element.Value)
		end
	end)

	V.RegisterElement(element)
	V.AttachDestroy(element)
	return element
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 7 — floating popups, dropdowns (single + multi)
-- ═══════════════════════════════════════════════════════════════════════════

V.Popups = {}

function V.CloseAllPopups(window)
	for index = #V.Popups, 1, -1 do
		local entry = V.Popups[index]
		if entry then
			if window == nil or entry.Window == window then
				local ok, err = pcall(function()
					entry:Close()
				end)
				if not ok then
					warn("[Voodoo] popup close error: " .. tostring(err))
				end
			end
		end
	end
end

-- Creates the little floating panel used by dropdowns, keybind modes and the
-- colour picker, plus an invisible catcher that closes it when you click
-- anywhere else. Returns the popup frame and its registry entry.
function V.CreatePopup(window, anchor, size, options)
	options = options or {}
	V.CloseAllPopups()

	if not window or not window.Main then
		return nil, nil
	end

	local _capture = V.BeginConnectionCapture()
	local catcher = V.Util.New("TextButton", {
		Name = "PopupCatcher",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 0),
		Text = "",
		AutoButtonColor = false,
		ZIndex = 90,
	})
	catcher.Parent = window.Main

	local popup = V.Util.New("Frame", {
		Name = "Popup",
		BackgroundColor3 = V.Theme.Colors.Panel,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(size.X, size.Y),
		ClipsDescendants = true,
		ZIndex = 91,
	})
	V.Util.Corner(popup, 8)
	V.BindTheme(popup, "BackgroundColor3", "Panel")
	V.Util.Stroke(popup, V.Theme.Colors.Outline, 1, 0.15)
	popup.Parent = window.Main

	local entry = {
		Popup = popup,
		Catcher = catcher,
		Window = window,
		Anchor = anchor,
	}
	function entry:Close(instant)
		if self.Closed then
			return
		end
		self.Closed = true
		V.ReleaseConnections(self)
		for index = #V.Popups, 1, -1 do
			if V.Popups[index] == self then
				table.remove(V.Popups, index)
			end
		end
		local function dispose()
			pcall(function()
				popup:Destroy()
			end)
			pcall(function()
				catcher:Destroy()
			end)
			if options.OnClose then
				pcall(options.OnClose)
			end
		end
		if instant or options.NoAnimation or not V.Motion.Enabled then
			dispose()
			return
		end
		-- Shrink back toward the anchor instead of vanishing.
		catcher.Visible = false
		local motionScale = popup:FindFirstChild("VoodooMotionScale")
		if motionScale then
			V.Motion.To(motionScale, { Scale = 0.95 }, 0.1, V.Motion.Soft, Enum.EasingDirection.In)
		end
		V.Motion.To(popup, { BackgroundTransparency = 0.4 }, 0.1, V.Motion.Soft, Enum.EasingDirection.In)
		V.Motion.After(0.1, dispose)
	end

	table.insert(V.Popups, entry)
	V.Connect(catcher.MouseButton1Click, function()
		entry:Close()
	end)

	local position = V.Util.PlacePopup(popup, anchor, window.Main, {
		Size = size,
		Gap = 4,
	})
	if not options.NoAnimation then
		local target = popup.Position
		popup.Position = UDim2.new(target.X.Scale, target.X.Offset, target.Y.Scale, target.Y.Offset - 6)
		popup.BackgroundTransparency = 0.2
		V.Motion.Pop(popup, 0.96, 0.2)
		V.Motion.To(popup, {
			Position = target,
			BackgroundTransparency = 0,
		}, 0.18)
	end

	V.EndConnectionCapture(_capture, entry)
	return popup, entry
end

-- ── value normalisation ────────────────────────────────────────────────────

function V.NormalizeOptions(raw)
	local list = {}
	if type(raw) == "table" then
		local numeric = 0
		for _ in pairs(raw) do
			numeric = numeric + 1
		end
		local arrayLike = #raw > 0
		if arrayLike then
			for _, item in ipairs(raw) do
				if type(item) == "table" and (item.Label ~= nil or item.Value ~= nil or item.Name ~= nil) then
					table.insert(list, {
						Label = tostring(item.Label or item.Name or item.Value),
						Value = (item.Value ~= nil) and item.Value or item.Label or item.Name,
						Disabled = item.Disabled,
						Icon = item.Icon,
					})
				else
					table.insert(list, { Label = tostring(item), Value = item })
				end
			end
		else
			local pairs_ = {}
			for key, value in pairs(raw) do
				table.insert(pairs_, { Key = key, Value = value })
			end
			table.sort(pairs_, function(a, b)
				return tostring(a.Key) < tostring(b.Key)
			end)
			for _, pair in ipairs(pairs_) do
				if type(pair.Value) == "table" then
					table.insert(list, {
						Label = tostring(pair.Value.Label or pair.Value.Name or pair.Key),
						Value = (pair.Value.Value ~= nil) and pair.Value.Value or pair.Key,
						Disabled = pair.Value.Disabled,
					})
				else
					table.insert(list, { Label = tostring(pair.Key), Value = pair.Value })
				end
			end
		end
	end
	return list
end

local function labelFor(list, value)
	for _, option in ipairs(list) do
		if option.Value == value then
			return option.Label
		end
	end
	return nil
end

-- ── dropdown ───────────────────────────────────────────────────────────────

V.Elements.Dropdown = function(container, first, second, third, fourth)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		options.Values = second
		if type(third) == "function" then
			options.Callback = third
		else
			options.Default = third
			options.Callback = fourth
		end
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	options.Values = options.Values or options.Options or options.List or options.Items or {}
	options.Multi = options.Multi == true or options.MultiSelect == true or options.Multiple == true

	local element = V.NewElement("Dropdown", container, {
		Title = options.Title or "Dropdown",
		Desc = options.Desc,
		Callback = options.Callback or options.Changed,
		Flag = options.Flag,
		NoFlag = options.NoFlag,
	})
	element.Type = options.Multi and "MultiDropdown" or "Dropdown"

	local row = V.CreateRow(element.Container, {
		Type = "Dropdown",
		Title = element.Title,
		Desc = element.Desc,
		ControlWidth = 190,
		Height = options.Height,
	})

	local button = V.Util.New("TextButton", {
		Name = "Dropdown",
		BackgroundColor3 = V.Theme.Colors.InputBg,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.new(1, -8, 0, 32),
		Font = V.Font,
		TextSize = 12,
		TextColor3 = V.Theme.Colors.Text,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 3,
	})
	V.Util.Corner(button, 6)
	V.BindTheme(button, "BackgroundColor3", "InputBg")
	button.Parent = row.Control

	local buttonStroke = V.Util.Stroke(button, V.Theme.Colors.Outline, 1, 0.4)
	V.BindTheme(buttonStroke, "Color", "Outline")

	local textLabel = V.Util.New("TextLabel", {
		Name = "Value",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -30, 1, 0),
		Font = V.Font,
		TextSize = 13,
		TextColor3 = V.Theme.Colors.Text,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
	})
	V.BindTheme(textLabel, "TextColor3", "Text")
	textLabel.Parent = button

	local chevron = V.Util.New("TextLabel", {
		Name = "Chevron",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		Font = V.FontMedium,
		TextSize = 12,
		TextColor3 = V.Theme.Colors.Muted,
		Text = "▾",
		ZIndex = 3,
	})
	V.BindTheme(chevron, "TextColor3", "Muted")
	chevron.Parent = button

	element.RowFrame = row.Frame
	element.Button = button
	element.OptionList = V.NormalizeOptions(options.Values)
	element.Multi = options.Multi
	element.Selected = {}
	element.Value = nil
	element.Changed = V.Util.Signal.new()

	local selectedMap = {} -- index -> true, keeps duplicate values distinct

	local function buildValueTable()
		local values = {}
		for index = 1, #element.OptionList do
			if selectedMap[index] then
				table.insert(values, element.OptionList[index].Value)
			end
		end
		return values
	end

	local function updateText()
		local display
		if element.Multi then
			local selected = buildValueTable()
			if #selected == 0 then
				display = options.Placeholder or "Select…"
			elseif #selected == 1 then
				display = labelFor(element.OptionList, selected[1]) or tostring(selected[1])
			else
				display = tostring(#selected) .. " selected"
			end
			element.Selected = selected
			element.Value = selected
		else
			if element.Value ~= nil then
				display = labelFor(element.OptionList, element.Value) or tostring(element.Value)
			else
				display = options.Placeholder or "Select…"
			end
		end
		textLabel.Text = tostring(display)
		textLabel.TextColor3 = (element.Multi and #element.Selected == 0 or (not element.Multi and element.Value == nil))
			and V.Theme.Colors.Dim or V.Theme.Colors.Text
	end

	local function findIndex(value)
		for index, option in ipairs(element.OptionList) do
			if option.Value == value then
				return index
			end
		end
		return nil
	end

	local function selectIndex(index)
		local option = element.OptionList[index]
		if not option or option.Disabled then
			return
		end

		local changed = false
		if element.Multi then
			selectedMap[index] = not selectedMap[index] or nil
			changed = true
		else
			if element.Value ~= option.Value then
				changed = true
			end
			selectedMap = { [index] = true }
			element.Value = option.Value
		end

		updateText()
		for _, optionButton in ipairs(element._optionButtons or {}) do
			local isSelected = selectedMap[optionButton.Index]
			if isSelected then
				optionButton.Check.Visible = true
				V.Motion.Pop(optionButton.Check, 0.5, 0.18)
			else
				optionButton.Check.Visible = false
			end
			V.Motion.To(optionButton.Background, { BackgroundTransparency = isSelected and 0.72 or 1 }, 0.14)
		end

		if changed then
			element.Changed:Fire(element:Get())
			if element.Flag then
				V.Flags[element.Flag] = element:Get()
			end
		end

		if not element.Multi then
			element:Close()
		end

		if not element.Silent then
			V.Call(element, element:Get())
		end
	end

	local buildPopup

	function element:Open()
		if element.DropdownOpen then
			return element
		end
		element.DropdownOpen = true
		buildPopup()
		V.Motion.To(chevron, { Rotation = 180 }, 0.2, V.Motion.Pop)
		return element
	end

	function element:Close()
		element.DropdownOpen = false
		if element._entry then
			element._entry:Close()
			element._entry = nil
		end
		V.Motion.To(chevron, { Rotation = 0 }, 0.2, V.Motion.Pop)
		return element
	end

	function element:IsOpen()
		return element.DropdownOpen == true
	end

	function element:Set(value, silent)
		selectedMap = {}
		if element.Multi then
			local list = {}
			if type(value) == "table" then
				list = value
			elseif value ~= nil then
				list = { value }
			end
			for _, item in ipairs(list) do
				local index = findIndex(item)
				if index then
					selectedMap[index] = true
				end
			end
			element.Value = buildValueTable()
			element.Selected = element.Value
		else
			local index = findIndex(value)
			if index then
				selectedMap[index] = true
				element.Value = value
			elseif value == nil then
				element.Value = nil
			else
				element.Value = value
			end
		end
		updateText()
		if element.Flag then
			V.Flags[element.Flag] = element:Get()
		end
		if not silent then
			V.Call(element, element:Get())
		end
		return element
	end

	function element:Get()
		if self.Multi then
			return buildValueTable()
		end
		return self.Value
	end

	function element:SetValue(value, silent)
		return self:Set(value, silent)
	end

	function element:SelectOnly(value, silent)
		return self:Set(value, silent)
	end

	-- Replaces the option list. Existing selections survive when the value is
	-- still present.
	function element:Refresh(values)
		local previous = element:Get()
		element.OptionList = V.NormalizeOptions(values or {})
		element:Close()
		element:Set(previous, true)
		return element
	end

	element.RefreshOptions = element.Refresh

	function element:SelectAll(silent)
		if not element.Multi then
			return element
		end
		selectedMap = {}
		for index = 1, #element.OptionList do
			selectedMap[index] = true
		end
		updateText()
		if element.Flag then
			V.Flags[element.Flag] = element:Get()
		end
		if element._entry then
			element:Close()
			element:Open()
		end
		if not silent then
			V.Call(element, element:Get())
		end
		return element
	end

	function element:Clear(silent)
		selectedMap = {}
		element.Value = element.Multi and {} or nil
		element.Selected = {}
		updateText()
		if element.Flag then
			V.Flags[element.Flag] = element:Get()
		end
		if element._entry then
			element:Close()
			element:Open()
		end
		if not silent then
			V.Call(element, element:Get())
		end
		return element
	end

	buildPopup = function()
		local optionCount = #element.OptionList
		local searchEnabled = options.Search ~= false and optionCount > 7
		local maxList = options.MaxHeight or 210
		local listHeight = V.Util.Clamp(optionCount * 30, 30, maxList)
		local actionsHeight = element.Multi and 30 or 0
		local searchHeight = searchEnabled and 34 or 0
		local width = options.Width or 240
		local height = 12 + searchHeight + listHeight + actionsHeight

		local popup, entry = V.CreatePopup(container.Window, button, Vector2.new(width, height), {
			OnClose = function()
				element.DropdownOpen = false
				V.Motion.To(chevron, { Rotation = 0 }, 0.2, V.Motion.Pop)
			end,
		})
		if not popup then
			return
		end
		element._entry = entry

		local y = 6

		local searchBox
		if searchEnabled then
			searchBox = V.Util.New("TextBox", {
				Name = "Search",
				BackgroundColor3 = V.Theme.Colors.InputBg,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(6, y),
				Size = UDim2.new(1, -12, 0, 28),
				Font = V.Font,
				TextSize = 12,
				TextColor3 = V.Theme.Colors.Text,
				PlaceholderText = "Search…",
				PlaceholderColor3 = V.Theme.Colors.Dim,
				Text = "",
				ClearTextOnFocus = false,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 92,
			})
			V.Util.Corner(searchBox, 5)
			V.Util.Pad(searchBox, 0, { Left = 8, Right = 8, Top = 0, Bottom = 0 })
			V.BindTheme(searchBox, "BackgroundColor3", "InputBg")
			V.BindTheme(searchBox, "TextColor3", "Text")
			V.BindTheme(searchBox, "PlaceholderColor3", "Dim")
			searchBox.Parent = popup
			y = y + 34
		end

		local list = V.Util.New("ScrollingFrame", {
			Name = "List",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(6, y),
			Size = UDim2.new(1, -12, 0, listHeight),
			CanvasSize = UDim2.new(0, 0, 0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 2,
			ScrollBarImageColor3 = V.Theme.Colors.ScrollbarThumb,
			ZIndex = 92,
		})
		list.Parent = popup

		local listContent = V.Util.New("Frame", {
			Name = "Content",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
		})
		listContent.Parent = list
		V.Util.List(listContent, 1)

		element._optionButtons = {}

		local function renderOptions(filter)
			V.Util.Clear(listContent)
			element._optionButtons = {}
			filter = (filter or ""):lower()
			local shown = 0

			local emptyLabel = V.Util.New("TextLabel", {
				Name = "Empty",
				BackgroundTransparency = 1,
										Size = UDim2.new(1, 0, 0, 44),
						Font = V.Font,
						TextSize = 12,
				TextColor3 = V.Theme.Colors.Dim,
				Text = "No options",
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
				Visible = false,
				LayoutOrder = 100000,
				ZIndex = 92,
			})
			V.BindTheme(emptyLabel, "TextColor3", "Dim")
			emptyLabel.Parent = listContent

			for index, option in ipairs(element.OptionList) do
				local matches = filter == "" or tostring(option.Label):lower():find(filter, 1, true) ~= nil
				if matches then
					shown = shown + 1
					local optionButton = V.Util.New("TextButton", {
						Name = "Option" .. index,
						BackgroundColor3 = V.Theme.Colors.Accent,
						BackgroundTransparency = 1,
						Size = UDim2.new(1, 0, 0, 29),
						LayoutOrder = shown,
						Font = V.Font,
						TextSize = 13,
						TextColor3 = option.Disabled and V.Theme.Colors.Dim or V.Theme.Colors.Text,
						Text = "",
						AutoButtonColor = false,
						ZIndex = 92,
					})
					V.Util.Corner(optionButton, 5)
					optionButton.Parent = listContent

					if option.Icon then
						local icon = V.MakeIcon(option.Icon, 15, optionButton)
						if icon then
							icon.AnchorPoint = Vector2.new(0, 0.5)
							icon.Position = UDim2.new(0, 8, 0.5, 0)
						end
					end

					local label = V.Util.New("TextLabel", {
						Name = "Label",
						BackgroundTransparency = 1,
						Position = UDim2.fromOffset(option.Icon and 28 or 10, 0),
						Size = UDim2.new(1, option.Icon and -44 or -32, 1, 0),
						Font = V.Font,
						TextSize = 13,
						TextColor3 = option.Disabled and V.Theme.Colors.Dim or V.Theme.Colors.Text,
						Text = tostring(option.Label),
						TextXAlignment = Enum.TextXAlignment.Left,
						TextTruncate = Enum.TextTruncate.AtEnd,
						ZIndex = 92,
					})
					V.BindTheme(label, "TextColor3", option.Disabled and "Dim" or "Text")
					label.Parent = optionButton

					local check = V.Util.New("TextLabel", {
						Name = "Check",
						BackgroundTransparency = 1,
						AnchorPoint = Vector2.new(1, 0.5),
						Position = UDim2.new(1, -8, 0.5, 0),
						Size = UDim2.fromOffset(16, 16),
						Font = V.FontBold,
						TextSize = 13,
						TextColor3 = V.Theme.Colors.Accent,
						Text = "✔",
						Visible = selectedMap[index] == true,
						ZIndex = 92,
					})
					V.BindTheme(check, "TextColor3", "Accent")
					check.Parent = optionButton

					local record = {
						Index = index,
						Check = check,
						Background = optionButton,
						Button = optionButton,
					}
					table.insert(element._optionButtons, record)

					if selectedMap[index] then
						optionButton.BackgroundTransparency = 0.72
					end

					V.Connect(optionButton.MouseEnter, function()
						V.Util.Tween(optionButton, { BackgroundTransparency = selectedMap[index] and 0.6 or 0.82 }, 0.1)
					end)
					V.Connect(optionButton.MouseLeave, function()
						V.Util.Tween(optionButton, { BackgroundTransparency = selectedMap[index] and 0.72 or 1 }, 0.1)
					end)
					V.Connect(optionButton.MouseButton1Click, function()
						if option.Disabled then
							return
						end
						selectIndex(index)
						if element.Multi and searchBox then
							-- keep the filter but refresh the checkmarks
						end
					end)
				end
			end

			emptyLabel.Visible = shown == 0
			emptyLabel.Text = filter == "" and "No options" or "No matches"
			local contentHeight = math.max(26, shown * 26)
			list.CanvasSize = UDim2.new(0, 0, 0, contentHeight)
		end

		renderOptions("")

		if searchBox then
			V.Connect(searchBox:GetPropertyChangedSignal("Text"), function()
				renderOptions(searchBox.Text)
			end)
			V.Connect(searchBox.Focused, function()
				V.Util.Tween(searchBox, { BackgroundColor3 = V.Theme.Colors.PanelAlt }, 0.1)
			end)
			V.Connect(searchBox.FocusLost, function()
				V.Util.Tween(searchBox, { BackgroundColor3 = V.Theme.Colors.InputBg }, 0.1)
			end)
		end

		if element.Multi then
			local actions = V.Util.New("Frame", {
				Name = "Actions",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(6, height - 26),
				Size = UDim2.new(1, -12, 0, 22),
				ZIndex = 92,
			})
			actions.Parent = popup

			local function actionButton(label, order, callback)
				local action = V.Util.New("TextButton", {
					Name = label,
					BackgroundColor3 = V.Theme.Colors.PanelAlt,
					BackgroundTransparency = 0.3,
					Size = UDim2.new(0.5, -2, 1, 0),
					Position = UDim2.fromOffset(order == 1 and 0 or 200, 0),
					Font = V.FontMedium,
					TextSize = 10,
					TextColor3 = V.Theme.Colors.Muted,
					Text = label,
					AutoButtonColor = false,
					ZIndex = 92,
				})
				action.Size = UDim2.new(0.5, order == 1 and -2 or -2, 1, 0)
				action.AnchorPoint = Vector2.new(order == 1 and 0 or 1, 0)
				action.Position = UDim2.new(order == 1 and 0 or 1, order == 1 and 0 or -2, 0, 0)
				V.Util.Corner(action, 5)
				V.BindTheme(action, "BackgroundColor3", "PanelAlt")
				V.BindTheme(action, "TextColor3", "Muted")
				action.Parent = actions
				V.Connect(action.MouseEnter, function()
					V.Util.Tween(action, { BackgroundTransparency = 0.1 }, 0.1)
				end)
				V.Connect(action.MouseLeave, function()
					V.Util.Tween(action, { BackgroundTransparency = 0.3 }, 0.1)
				end)
				V.Connect(action.MouseButton1Click, callback)
				return action
			end

			actionButton("Select All", 1, function()
				for index = 1, #element.OptionList do
					if not element.OptionList[index].Disabled then
						selectedMap[index] = true
					end
				end
				updateText()
				renderOptions(searchBox and searchBox.Text or "")
				if element.Flag then
					V.Flags[element.Flag] = element:Get()
				end
				if not element.Silent then
					V.Call(element, element:Get())
				end
			end)

			actionButton("Clear", 2, function()
				selectedMap = {}
				updateText()
				renderOptions(searchBox and searchBox.Text or "")
				if element.Flag then
					V.Flags[element.Flag] = nil
				end
				if not element.Silent then
					V.Call(element, element:Get())
				end
			end)
		end

		if searchBox and optionCount > 12 then
			if task and task.defer then
				task.defer(function()
					pcall(function()
						searchBox:CaptureFocus()
					end)
				end)
			end
		end
	end

	V.Connect(button.MouseEnter, function()
		if element.DropdownOpen then
			return
		end
		V.Util.Tween(button, { BackgroundColor3 = V.Theme.Colors.PanelAlt }, 0.1)
		V.Util.Tween(buttonStroke, { Color = V.Theme.Colors.Accent, Transparency = 0.4 }, 0.1)
	end)
	V.Connect(button.MouseLeave, function()
		if element.DropdownOpen then
			return
		end
		V.Util.Tween(button, { BackgroundColor3 = V.Theme.Colors.InputBg }, 0.1)
		V.Util.Tween(buttonStroke, { Color = V.Theme.Colors.Outline, Transparency = 0.4 }, 0.1)
	end)
	V.Connect(button.MouseButton1Click, function()
		if element.DropdownOpen then
			element:Close()
		else
			element:Open()
		end
	end)

	-- initial value
	local initial = options.Default
	if initial == nil then
		initial = options.Value
	end
	if initial ~= nil then
		element.Silent = true
		element:Set(initial, true)
		element.Silent = false
	else
		updateText()
	end

	element.RefreshDisplay = updateText
	onThemeChanged(function()
		if not element.Destroyed then
			updateText()
		end
	end)

	V.RegisterElement(element)
	V.AttachDestroy(element)
	return element
end

V.Elements.MultiDropdown = function(container, first, second, third, fourth)
	if type(first) == "table" then
		local options = {}
		for key, value in pairs(first) do
			options[key] = value
		end
		options.Multi = true
		return V.Elements.Dropdown(container, options)
	end
	return V.Elements.Dropdown(container, {
		Title = first,
		Values = second,
		Default = third,
		Callback = fourth,
		Multi = true,
	})
end

V.Elements.MultiSelect = V.Elements.MultiDropdown
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 8 — text inputs
-- ═══════════════════════════════════════════════════════════════════════════

V.Elements.Input = function(container, first, second, third, fourth)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		if type(second) == "function" then
			-- CreateTextBox("Title", callback)
			options.Callback = second
		else
			options.Placeholder = second
			if type(third) == "function" then
				options.Callback = third
			else
				options.Default = third
				options.Callback = fourth
			end
		end
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	options.Default = options.Default or options.Value

	local element = V.NewElement("Input", container, {
		Title = options.Title or "Input",
		Desc = options.Desc,
		Callback = options.Callback or options.Changed,
		Flag = options.Flag,
		NoFlag = options.NoFlag,
	})

	local controlWidth = options.Width or 190
	local row = V.CreateRow(element.Container, {
		Type = "Input",
		Title = element.Title,
		Desc = element.Desc,
		ControlWidth = controlWidth,
		Height = options.Height,
	})

	local box = V.Util.New("TextBox", {
		Name = "Input",
		BackgroundColor3 = V.Theme.Colors.InputBg,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.new(1, -8, 0, 32),
		Font = V.Font,
		TextSize = 13,
		TextColor3 = V.Theme.Colors.Text,
		PlaceholderText = options.Placeholder or "Type here…",
		PlaceholderColor3 = V.Theme.Colors.Dim,
		Text = tostring(options.Default or ""),
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
	})
	V.Util.Corner(box, 6)
	V.Util.Pad(box, 0, { Left = 10, Right = 10, Top = 0, Bottom = 0 })
	V.BindTheme(box, "BackgroundColor3", "InputBg")
	V.BindTheme(box, "TextColor3", "Text")
	V.BindTheme(box, "PlaceholderColor3", "Dim")
	box.Parent = row.Control

	local stroke = V.Util.Stroke(box, V.Theme.Colors.Outline, 1, 0.4)
	V.BindTheme(stroke, "Color", "Outline")

	element.RowFrame = row.Frame
	element.Object = box
	element.Value = tostring(options.Default or "")
	element.Changed = V.Util.Signal.new()
	element.Numeric = options.Numeric or options.Number or false
	element.Min = tonumber(options.Min)
	element.Max = tonumber(options.Max)

	local function sanitize(text)
		text = tostring(text or "")
		if element.Numeric then
			text = text:gsub("[^%d%-%.]", "")
			-- keep only the first dot and the first minus sign
			local dotSeen = false
			local minusSeen = false
			local out = {}
			for index = 1, #text do
				local char = text:sub(index, index)
				if char == "-" then
					if not minusSeen and index == 1 then
						minusSeen = true
						table.insert(out, char)
					end
				elseif char == "." then
					if not dotSeen then
						dotSeen = true
						table.insert(out, char)
					end
				else
					table.insert(out, char)
				end
			end
			text = table.concat(out)
		end
		if options.MaxLength and #text > options.MaxLength then
			text = text:sub(1, options.MaxLength)
		end
		return text
	end

	local function clampNumeric(text)
		if not element.Numeric then
			return text
		end
		local number = tonumber(text)
		if number == nil then
			return text
		end
		if element.Min then
			number = math.max(number, element.Min)
		end
		if element.Max then
			number = math.min(number, element.Max)
		end
		return V.Util.FormatNumber(number, options.Decimals or 3)
	end

	function element:Set(value, silent)
		value = tostring(value == nil and "" or value)
		if element.Numeric then
			value = clampNumeric(sanitize(value))
		end
		local changed = value ~= self.Value
		self.Value = value
		if self.Flag then
			V.Flags[self.Flag] = value
		end
		if not self.Rendering then
			self.Rendering = true
			box.Text = value
			self.Rendering = false
		end
		if changed then
			self.Changed:Fire(value)
		end
		if not silent then
			V.Call(self, value)
		end
		return self
	end

	function element:Get()
		return self.Value
	end

	function element:SetPlaceholder(text)
		box.PlaceholderText = tostring(text)
		return self
	end

	function element:SetText(text)
		self.Title = tostring(text)
		row.Title.Text = self.Title
		return self
	end

	function element:Focus()
		local ok = pcall(function()
			box:CaptureFocus()
		end)
		return self
	end

	function element:Clear(silent)
		return self:Set("", silent)
	end

	-- live typing ────────────────────────────────────────────────────────────
	V.Connect(box:GetPropertyChangedSignal("Text"), function()
		if element.Rendering then
			return
		end
		local text = sanitize(box.Text)
		if text ~= box.Text then
			element.Rendering = true
			box.Text = text
			element.Rendering = false
		end
		element.Value = text
		if element.Flag then
			V.Flags[element.Flag] = text
		end
		if options.Live then
			V.Call(element, text)
		end
	end)

	V.Connect(box.Focused, function()
		V.Util.Tween(stroke, { Color = V.Theme.Colors.Accent, Transparency = 0 }, 0.12)
		V.Util.Tween(box, { BackgroundColor3 = V.Theme.Colors.PanelAlt }, 0.12)
	end)

	V.Connect(box.FocusLost, function(enterPressed)
		V.Util.Tween(stroke, { Color = V.Theme.Colors.Outline, Transparency = 0.4 }, 0.12)
		V.Util.Tween(box, { BackgroundColor3 = V.Theme.Colors.InputBg }, 0.12)
		local text = clampNumeric(sanitize(box.Text))
		element:Set(text, false)
		if enterPressed and options.OnSubmit then
			V.Call({ Callback = options.OnSubmit, Title = element.Title }, text)
		end
	end)

	V.Connect(box.ReturnPressedFromOnScreenKeyboard, function()
		pcall(function()
			box:ReleaseFocus()
		end)
	end)

	box.Text = element.Value

	onThemeChanged(function()
		if not element.Destroyed then
			-- keep the current text, only the colours are re-applied by the theme
		end
	end)

	V.RegisterElement(element)
	V.AttachDestroy(element)
	return element
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 9 — keybinds, modes and the global input dispatcher
-- ═══════════════════════════════════════════════════════════════════════════

V.KeybindModes = { "Toggle", "Hold", "Always" }
V.ListeningKeybind = nil

local MOUSE_TYPES = {
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.MouseButton2] = true,
	[Enum.UserInputType.MouseButton3] = true,
}

local function isMouseInput(input)
	return MOUSE_TYPES[input.UserInputType] == true
end

local function keyMatches(input, key)
	if key == nil then
		return false
	end
	if type(key) == "string" then
		key = V.Util.KeyFromName(key)
		if key == nil then
			return false
		end
	end
	local ok, enumType = pcall(function()
		return key.EnumType
	end)
	if ok and enumType ~= nil then
		if enumType == Enum.KeyCode then
			return input.KeyCode == key
		end
		if enumType == Enum.UserInputType then
			return input.UserInputType == key
		end
	end
	return input.KeyCode == key
end

function V.EnsureKeybindListener()
	if V.KeybindListenerInstalled then
		return
	end
	V.KeybindListenerInstalled = true

	V.Connect(V.Services.UserInputService.InputBegan, function(input, processed)
		local listening = V.ListeningKeybind
		if listening then
			V.ListeningKeybind = nil
			listening:StopListening()
			if input.UserInputType == Enum.UserInputType.Keyboard then
				if input.KeyCode == Enum.KeyCode.Escape then
					listening:SetKey(nil, true)
				elseif input.KeyCode ~= Enum.KeyCode.Unknown then
					listening:SetKey(input.KeyCode, false)
				end
			elseif isMouseInput(input) then
				listening:SetKey(input.UserInputType, false)
			end
			return
		end

		if processed then
			return
		end

		for _, keybind in ipairs(V.Keybinds) do
			if not keybind.Destroyed and keybind.Key ~= nil and keyMatches(input, keybind.Key) then
				keybind:_Pressed(input)
			end
		end
	end)

	V.Connect(V.Services.UserInputService.InputEnded, function(input)
		for _, keybind in ipairs(V.Keybinds) do
			if not keybind.Destroyed and keybind.Key ~= nil and keyMatches(input, keybind.Key) then
				keybind:_Released(input)
			end
		end
	end)

	-- Escape closes whichever floating panel is open.
	V.Connect(V.Services.UserInputService.InputBegan, function(input, processed)
		if input.KeyCode == Enum.KeyCode.Escape and not processed then
			V.CloseAllPopups()
		end
	end)
end

-- ── keybind element ────────────────────────────────────────────────────────

V.Elements.Keybind = function(container, first, second, third, fourth)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		if type(second) == "function" then
			options.Callback = second
		else
			options.Default = second
			options.Callback = third
		end
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	local noUI = options.NoUI == true

	local element = V.NewElement("Keybind", container, {
		Title = options.Title or "Keybind",
		Desc = options.Desc,
		Callback = options.Callback or options.Changed,
		Flag = options.Flag,
		NoFlag = options.NoFlag,
	})
	element.NoSearch = noUI
	element.Mode = "Toggle"
	element.State = false
	element.Visible = options.Visible ~= false
	element._held = false
	element.Changed = V.Util.Signal.new()

	V.EnsureKeybindListener()

	local keyButton
	local modeChip
	local keyStroke

	if not noUI then
		local row = V.CreateRow(element.Container, {
			Type = "Keybind",
			Title = element.Title,
			Desc = element.Desc,
			ControlWidth = 132,
			Height = options.Height,
		})
		element.RowFrame = row.Frame

		modeChip = V.Util.New("TextButton", {
			Name = "Mode",
			BackgroundColor3 = V.Theme.Colors.InputBg,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -72, 0.5, 0),
			Size = UDim2.fromOffset(48, 26),
			Font = V.FontBold,
			TextSize = 10,
			TextColor3 = V.Theme.Colors.Muted,
			Text = "TOGGLE",
			AutoButtonColor = false,
			ZIndex = 3,
		})
		V.Util.Corner(modeChip, 5)
		V.BindTheme(modeChip, "BackgroundColor3", "InputBg")
		V.BindTheme(modeChip, "TextColor3", "Muted")
		modeChip.Parent = row.Control
		element.ModeChip = modeChip

		keyButton = V.Util.New("TextButton", {
			Name = "Key",
			BackgroundColor3 = V.Theme.Colors.InputBg,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -4, 0.5, 0),
			Size = UDim2.fromOffset(60, 28),
			Font = V.FontMono,
			TextSize = 11,
			TextColor3 = V.Theme.Colors.Text,
			Text = "None",
			AutoButtonColor = false,
			ZIndex = 3,
		})
		V.Util.Corner(keyButton, 6)
		V.BindTheme(keyButton, "BackgroundColor3", "InputBg")
		V.BindTheme(keyButton, "TextColor3", "Text")
		keyButton.Parent = row.Control
		element.KeyButton = keyButton

		keyStroke = V.Util.Stroke(keyButton, V.Theme.Colors.Outline, 1, 0.4)
		V.BindTheme(keyStroke, "Color", "Outline")

		V.Connect(keyButton.MouseEnter, function()
			if V.ListeningKeybind ~= element then
				V.Util.Tween(keyButton, { BackgroundColor3 = V.Theme.Colors.PanelAlt }, 0.1)
			end
		end)
		V.Connect(keyButton.MouseLeave, function()
			if V.ListeningKeybind ~= element then
				V.Util.Tween(keyButton, { BackgroundColor3 = V.Theme.Colors.InputBg }, 0.1)
			end
		end)
		V.Connect(keyButton.MouseButton1Click, function()
			if V.ListeningKeybind == element then
				element:StopListening()
				V.ListeningKeybind = nil
			else
				element:StartListening()
			end
		end)

		V.Connect(modeChip.MouseButton1Click, function()
			element:ShowModeMenu()
		end)
	end

	element.Key = V.Util.KeyFromName(options.Default or options.Key or options.Value)

	local function refreshStateVisual()
		if element.Destroyed then
			return
		end
		local active = element.State
		if modeChip then
			modeChip.TextColor3 = active and V.Theme.Colors.Accent or V.Theme.Colors.Muted
			modeChip.BackgroundTransparency = active and 0.1 or 0.35
		end
		if keyButton then
			local listening = V.ListeningKeybind == element
			keyButton.Text = listening and "…" or (element.Key and V.Util.KeyName(element.Key) or "None")
			keyButton.TextColor3 = element.Key and V.Theme.Colors.Text or V.Theme.Colors.Dim
			if keyStroke and not listening then
				keyStroke.Color = active and V.Theme.Colors.Accent or V.Theme.Colors.Outline
				keyStroke.Transparency = active and 0.2 or 0.4
			end
		end
	end

	local function refreshModeChip()
		if modeChip then
			modeChip.Text = string.upper(element.Mode)
		end
	end

	-- Register after `refreshStateVisual` exists, otherwise the closure captures
	-- a nil global and every theme change warns.
	if V.ThemeChanged then
		V.Connect(V.ThemeChanged, function()
			refreshStateVisual()
		end)
	end

	function element:SetKey(key, silent)
		if type(key) == "string" then
			key = V.Util.KeyFromName(key)
		end
		self.Key = key
		if self.Flag then
			V.Flags[self.Flag] = key and key.Name or nil
		end
		refreshStateVisual()
		V.RefreshKeybindList()
		if not silent and self.Options.KeyChanged then
			V.Call({ Callback = self.Options.KeyChanged, Title = self.Title .. " key" }, key)
		end
		return self
	end

	function element:GetKey()
		return self.Key
	end

	function element:SetMode(mode, silent)
		if type(mode) == "string" then
			local normalized
			for _, valid in ipairs(V.KeybindModes) do
				if valid:lower() == mode:lower() then
					normalized = valid
				end
			end
			mode = normalized or self.Mode
		end
		self.Mode = mode
		if self.State and self.Mode ~= "Always" then
			-- keep state, only the label changes
		end
		refreshModeChip()
		if not silent and self.Options.ModeChanged then
			V.Call({ Callback = self.Options.ModeChanged, Title = self.Title .. " mode" }, mode)
		end
		return self
	end

	function element:GetMode()
		return self.Mode
	end

	function element:SetState(state, silent)
		local changed = self.State ~= (state and true or false)
		self.State = state and true or false
		refreshStateVisual()
		if changed then
			self.Changed:Fire(self.State)
		end
		return self
	end

	function element:GetState()
		return self.State
	end
	element.IsActive = element.GetState

	function element:StartListening()
		if V.ListeningKeybind and V.ListeningKeybind ~= self then
			V.ListeningKeybind:StopListening()
		end
		V.ListeningKeybind = self
		refreshStateVisual()
		if keyStroke then
			keyStroke.Color = V.Theme.Colors.Accent
			keyStroke.Transparency = 0
		end
		if keyButton then
			keyButton.TextColor3 = V.Theme.Colors.Accent
		end
	end

	function element:StopListening()
		if V.ListeningKeybind == self then
			V.ListeningKeybind = nil
		end
		refreshStateVisual()
		if keyStroke then
			keyStroke.Transparency = 0.4
		end
	end

	function element:ShowModeMenu()
		local popup, entry = V.CreatePopup(container.Window, modeChip, Vector2.new(140, 3 * 30 + 12), {})
		if not popup then
			return
		end
		for index, mode in ipairs(V.KeybindModes) do
			local row = V.Util.New("TextButton", {
				Name = mode,
				BackgroundColor3 = V.Theme.Colors.Accent,
				BackgroundTransparency = element.Mode == mode and 0.72 or 1,
				Position = UDim2.fromOffset(6, 6 + (index - 1) * 30),
				Size = UDim2.new(1, -12, 0, 28),
				Font = V.Font,
				TextSize = 12,
				TextColor3 = V.Theme.Colors.Text,
				Text = mode,
				TextXAlignment = Enum.TextXAlignment.Left,
				AutoButtonColor = false,
				ZIndex = 92,
			})
			V.Util.Corner(row, 5)
			V.Util.Pad(row, 0, { Left = 9, Right = 6, Top = 0, Bottom = 0 })
			row.Parent = popup

			local check = V.Util.New("TextLabel", {
				Name = "Check",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -4, 0.5, 0),
				Size = UDim2.fromOffset(14, 14),
				Font = V.FontBold,
				TextSize = 11,
				TextColor3 = V.Theme.Colors.Accent,
				Text = "✔",
				Visible = element.Mode == mode,
				ZIndex = 92,
			})
			check.Parent = row

			row.MouseEnter:Connect(function()
				V.Util.Tween(row, { BackgroundTransparency = 0.6 }, 0.1)
			end)
			row.MouseLeave:Connect(function()
				V.Util.Tween(row, { BackgroundTransparency = element.Mode == mode and 0.72 or 1 }, 0.1)
			end)
			row.MouseButton1Click:Connect(function()
				element:SetMode(mode, false)
				entry:Close()
			end)
		end
	end

	function element:_Pressed(input)
		local mode = self.Mode
		if mode == "Toggle" then
			local state = not self.State
			self:SetState(state, true)
			self:_Fire(state)
		elseif mode == "Hold" then
			if not self._held then
				self._held = true
				self:SetState(true, true)
				self:_Fire(true)
			end
		elseif mode == "Always" then
			if not self._held then
				self._held = true
				self:SetState(true, true)
				self:_Fire(true)
			end
		end
	end

	function element:_Released(input)
		if self.Mode == "Hold" then
			if self._held then
				self._held = false
				self:SetState(false, true)
				self:_Fire(false)
			end
		elseif self.Mode == "Always" then
			if self._held then
				self._held = false
				self:SetState(false, true)
			end
		end
	end

	function element:_Fire(state)
		if self.SyncElement and not self.SyncElement.Destroyed then
			self.SyncElement:Set(state)
		else
			V.Call(self, state)
		end
	end

	function element:Fire(state)
		self:SetState(state, true)
		self:_Fire(state)
	end

	function element:SetText(text)
		self.Title = tostring(text)
		if self.RowFrame then
			local title = self.RowFrame:FindFirstChild("Title")
			if title then
				title.Text = self.Title
			end
		end
		return self
	end

	-- Configuration representation
	function element.SaveValue(self)
		return {
			Key = self.Key and self.Key.Name or nil,
			Mode = self.Mode,
		}
	end

	function element.LoadValue(self, value)
		if type(value) == "table" then
			if value.Key ~= nil then
				self:SetKey(value.Key, true)
			end
			if value.Mode ~= nil then
				self:SetMode(value.Mode, true)
			end
		elseif type(value) == "string" then
			self:SetKey(value, true)
		elseif value == nil then
			self:SetKey(nil, true)
		end
	end

	-- defaults
	if options.Mode then
		element:SetMode(options.Mode, true)
	else
		refreshModeChip()
	end
	if element.Key then
		refreshStateVisual()
	end

	table.insert(V.Keybinds, element)
	V.RegisterElement(element)
	V.AttachDestroy(element)

	local originalDestroy = element.Destroy
	function element:Destroy()
		for index = #V.Keybinds, 1, -1 do
			if V.Keybinds[index] == self then
				table.remove(V.Keybinds, index)
			end
		end
		if V.ListeningKeybind == self then
			V.ListeningKeybind = nil
		end
		originalDestroy(self)
		V.RefreshKeybindList()
	end

	V.RefreshKeybindList()
	return element
end

-- ── toggle <-> keybind bridge ──────────────────────────────────────────────

function V.AttachToggleKeybind(toggle, key, mode)
	if not toggle or toggle.Destroyed then
		return nil
	end
	local keybind = V.Elements.Keybind(toggle.Container, {
		Title = toggle.Title,
		Default = key,
		Mode = mode or "Toggle",
		NoUI = true,
		Visible = true,
		Flag = false,
	})
	if not keybind then
		return nil
	end
	keybind.SyncElement = toggle
	toggle._keybinds = toggle._keybinds or {}
	table.insert(toggle._keybinds, keybind)
	keybind:SetState(toggle.Value, true)
	toggle.Changed:Connect(function(state)
		if not keybind.Destroyed then
			keybind:SetState(state, true)
		end
	end)
	return keybind
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 10 — colour picker (HSV square, hue, alpha, hex, presets)
-- ═══════════════════════════════════════════════════════════════════════════

V.Elements.ColorPicker = function(container, first, second, third, fourth)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		options.Default = second
		if type(third) == "function" then
			options.Callback = third
		else
			options.DefaultAlpha = third
			options.Callback = fourth
		end
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	options.Default = options.Default or options.Color or Color3.fromRGB(139, 92, 246)
	if not V.Util.IsColor(options.Default) then
		options.Default = Color3.fromRGB(139, 92, 246)
	end
	options.Alpha = options.Alpha ~= false
	options.DefaultAlpha = tonumber(options.DefaultAlpha) or 1

	local element = V.NewElement("ColorPicker", container, {
		Title = options.Title or "Color",
		Desc = options.Desc,
		Callback = options.Callback or options.Changed,
		Flag = options.Flag,
		NoFlag = options.NoFlag,
	})

	local row = V.CreateRow(element.Container, {
		Type = "ColorPicker",
		Title = element.Title,
		Desc = element.Desc,
		ControlWidth = 70,
		Height = options.Height,
	})

	local swatch = V.Util.New("TextButton", {
		Name = "Swatch",
		BackgroundColor3 = options.Default,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(50, 28),
		Text = "",
		AutoButtonColor = false,
		ZIndex = 3,
	})
	V.Util.Corner(swatch, 6)
	swatch.Parent = row.Control

	local swatchStroke = V.Util.Stroke(swatch, V.Theme.Colors.Outline, 1, 0.1)
	V.BindTheme(swatchStroke, "Color", "Outline")

	-- little inner highlight so the swatch reads as a chip instead of a block
	local sheen = V.Util.New("Frame", {
		Name = "Sheen",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.86,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 0, 9),
		ZIndex = 3,
	})
	V.Util.Corner(sheen, 4)
	sheen.Parent = swatch

	element.RowFrame = row.Frame
	element.Swatch = swatch
	element.Color = options.Default
	element.Alpha = V.Util.Clamp(options.DefaultAlpha, 0, 1)
	element.Changed = V.Util.Signal.new()

	local hue, saturation, value = element.Color:ToHSV()

	local function paintSwatch()
		swatch.BackgroundColor3 = element.Color
		sheen.BackgroundTransparency = 0.86
	end

	function element:Set(color, alpha, silent)
		if V.Util.IsColor(color) then
			self.Color = color
		end
		if alpha ~= nil then
			self.Alpha = V.Util.Clamp(tonumber(alpha) or self.Alpha, 0, 1)
		end
		hue, saturation, value = self.Color:ToHSV()
		paintSwatch()
		if self.Flag then
			V.Flags[self.Flag] = self.Color
		end
		self.Changed:Fire(self.Color, self.Alpha)
		if not silent then
			V.Call(self, self.Color, self.Alpha)
		end
		if self._refreshPopup then
			self._refreshPopup()
		end
		return self
	end

	function element:Get()
		return self.Color
	end

	function element:GetAlpha()
		return self.Alpha
	end

	function element:SetAlpha(alpha, silent)
		return self:Set(self.Color, alpha, silent)
	end

	function element:SetColor(color, silent)
		return self:Set(color, self.Alpha, silent)
	end

	function element:SetText(text)
		self.Title = tostring(text)
		row.Title.Text = self.Title
		return self
	end

	function element:Open()
		if element._entry then
			return element
		end
		element:_BuildPopup()
		return element
	end

	function element:Close()
		if element._entry then
			element._entry:Close()
			element._entry = nil
		end
		return element
	end

	function element:_BuildPopup()
		local width = 224
		local svHeight = 110
		local alphaHeight = options.Alpha and 26 or 0
		local height = 6 + svHeight + 8 + 12 + (options.Alpha and 8 or 0)
			+ alphaHeight + 8 + 24 + 8 + 20 + 20 + 6

		local popup, entry = V.CreatePopup(container.Window, swatch, Vector2.new(width, height), {
			OnClose = function()
				element._entry = nil
				element._refreshPopup = nil
			end,
		})
		if not popup then
			return
		end
		element._entry = entry

		-- ── saturation / value square ─────────────────────────────────────
		local sv = V.Util.New("Frame", {
			Name = "SV",
			BackgroundColor3 = Color3.fromHSV(hue, 1, 1),
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(6, 6),
			Size = UDim2.fromOffset(width - 12, svHeight),
			ClipsDescendants = true,
			ZIndex = 92,
			Active = true,
		})
		V.Util.Corner(sv, 5)
		sv.Parent = popup

		local whiteGradient = V.Util.New("Frame", {
			Name = "White",
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 92,
		})
		local white = Instance.new("UIGradient")
		white.Color = ColorSequence.new(Color3.new(1, 1, 1))
		white.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		white.Parent = whiteGradient
		whiteGradient.Parent = sv

		local blackGradient = V.Util.New("Frame", {
			Name = "Black",
			BackgroundColor3 = Color3.new(0, 0, 0),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 92,
		})
		local black = Instance.new("UIGradient")
		black.Color = ColorSequence.new(Color3.new(0, 0, 0))
		black.Rotation = 90
		black.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0),
		})
		black.Parent = blackGradient
		blackGradient.Parent = sv

		local svCursor = V.Util.New("Frame", {
			Name = "Cursor",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(12, 12),
			ZIndex = 93,
		})
		local cursorOutline = V.Util.Stroke(svCursor, Color3.new(1, 1, 1), 2, 0)
		V.Util.Corner(svCursor, 6)
		svCursor.Parent = sv

		-- ── hue bar ───────────────────────────────────────────────────────
		local hueBar = V.Util.New("Frame", {
			Name = "Hue",
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(6, 6 + svHeight + 8),
			Size = UDim2.fromOffset(width - 12, 12),
			ZIndex = 92,
			Active = true,
		})
		V.Util.Corner(hueBar, 4)
		hueBar.Parent = popup

		local hueGradient = Instance.new("UIGradient")
		hueGradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0.000, Color3.fromRGB(255, 0, 0)),
			ColorSequenceKeypoint.new(0.167, Color3.fromRGB(255, 255, 0)),
			ColorSequenceKeypoint.new(0.333, Color3.fromRGB(0, 255, 0)),
			ColorSequenceKeypoint.new(0.500, Color3.fromRGB(0, 255, 255)),
			ColorSequenceKeypoint.new(0.667, Color3.fromRGB(0, 0, 255)),
			ColorSequenceKeypoint.new(0.833, Color3.fromRGB(255, 0, 255)),
			ColorSequenceKeypoint.new(1.000, Color3.fromRGB(255, 0, 0)),
		})
		hueGradient.Parent = hueBar

		local hueCursor = V.Util.New("Frame", {
			Name = "Cursor",
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromOffset(4, 16),
			ZIndex = 93,
		})
		V.Util.Corner(hueCursor, 2)
		hueCursor.Parent = hueBar

		-- ── alpha ─────────────────────────────────────────────────────────
		local alphaBar
		local alphaFill
		local alphaCursor
		local alphaLabel
		local alphaBox

		if options.Alpha then
			local alphaY = 6 + svHeight + 8 + 12 + 8
			alphaBar = V.Util.New("Frame", {
				Name = "Alpha",
				BackgroundColor3 = Color3.fromRGB(58, 58, 66),
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(6, alphaY),
				Size = UDim2.fromOffset(width - 70, 12),
				ClipsDescendants = true,
				ZIndex = 92,
				Active = true,
			})
			V.Util.Corner(alphaBar, 4)
			alphaBar.Parent = popup

			-- checkerboard stripes (static colours, no external assets)
			local stripeCount = 14
			for stripe = 0, stripeCount - 1 do
				if stripe % 2 == 0 then
					local stripeFrame = V.Util.New("Frame", {
						Name = "Stripe" .. stripe,
						BackgroundColor3 = Color3.fromRGB(34, 34, 40),
						BorderSizePixel = 0,
						Position = UDim2.fromScale(stripe / stripeCount, 0),
						Size = UDim2.fromScale(1 / stripeCount, 1),
						ZIndex = 92,
					})
					stripeFrame.Parent = alphaBar
				end
			end

			alphaFill = V.Util.New("Frame", {
				Name = "Fill",
				BackgroundColor3 = element.Color,
				BorderSizePixel = 0,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 92,
			})
			local alphaGradient = Instance.new("UIGradient")
			alphaGradient.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(1, 0),
			})
			alphaGradient.Parent = alphaFill
			alphaFill.Parent = alphaBar

			alphaCursor = V.Util.New("Frame", {
				Name = "Cursor",
				BackgroundColor3 = Color3.new(1, 1, 1),
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromOffset(4, 16),
				ZIndex = 93,
			})
			V.Util.Corner(alphaCursor, 2)
			alphaCursor.Parent = alphaBar

			alphaLabel = V.Util.New("TextLabel", {
				Name = "Label",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(width - 60, alphaY - 1),
				Size = UDim2.fromOffset(54, 14),
				Font = V.FontMedium,
				TextSize = 10,
				TextColor3 = V.Theme.Colors.Muted,
				Text = "ALPHA",
				TextXAlignment = Enum.TextXAlignment.Right,
				ZIndex = 92,
			})
			V.BindTheme(alphaLabel, "TextColor3", "Muted")
			alphaLabel.Parent = popup
		end

		-- ── hex row ───────────────────────────────────────────────────────
		local hexY = 6 + svHeight + 8 + 12 + (options.Alpha and (8 + 26) or 8)
		local hexBox = V.Util.New("TextBox", {
			Name = "Hex",
			BackgroundColor3 = V.Theme.Colors.InputBg,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(6, hexY),
			Size = UDim2.fromOffset(96, 26),
			Font = V.FontMono,
			TextSize = 11,
			TextColor3 = V.Theme.Colors.Text,
			Text = V.Util.ToHex(element.Color),
			ClearTextOnFocus = false,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 92,
		})
		V.Util.Corner(hexBox, 5)
		V.BindTheme(hexBox, "BackgroundColor3", "InputBg")
		V.BindTheme(hexBox, "TextColor3", "Text")
		hexBox.Parent = popup
		local hexStroke = V.Util.Stroke(hexBox, V.Theme.Colors.Outline, 1, 0.4)
		V.BindTheme(hexStroke, "Color", "Outline")

		if options.Alpha then
			alphaBox = V.Util.New("TextBox", {
				Name = "AlphaValue",
				BackgroundColor3 = V.Theme.Colors.InputBg,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(106, hexY),
				Size = UDim2.fromOffset(58, 26),
				Font = V.FontMono,
				TextSize = 11,
				TextColor3 = V.Theme.Colors.Text,
				Text = tostring(math.floor(element.Alpha * 100 + 0.5)) .. "%",
				ClearTextOnFocus = false,
				TextXAlignment = Enum.TextXAlignment.Center,
				ZIndex = 92,
			})
			V.Util.Corner(alphaBox, 5)
			V.BindTheme(alphaBox, "BackgroundColor3", "InputBg")
			V.BindTheme(alphaBox, "TextColor3", "Text")
			alphaBox.Parent = popup
		end

		local copyButton = V.Util.New("TextButton", {
			Name = "Copy",
			BackgroundColor3 = V.Theme.Colors.PanelAlt,
			BackgroundTransparency = 0.3,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(width - 58, hexY),
			Size = UDim2.fromOffset(52, 26),
			Font = V.FontMedium,
			TextSize = 10,
			TextColor3 = V.Theme.Colors.Muted,
			Text = "COPY",
			AutoButtonColor = false,
			ZIndex = 92,
		})
		V.Util.Corner(copyButton, 5)
		V.BindTheme(copyButton, "BackgroundColor3", "PanelAlt")
		V.BindTheme(copyButton, "TextColor3", "Muted")
		copyButton.Parent = popup
		V.Connect(copyButton.MouseButton1Click, function()
			if V.Util.Clipboard(V.Util.ToHex(element.Color)) then
				copyButton.Text = "COPIED"
				task.delay(1, function()
					pcall(function()
						copyButton.Text = "COPY"
					end)
				end)
			end
		end)

		-- ── presets ───────────────────────────────────────────────────────
		local presetsY = hexY + 30
		for index, preset in ipairs(V.AccentPresets) do
			local column = (index - 1) % 8
			local rowIndex = math.floor((index - 1) / 8)
			local presetButton = V.Util.New("TextButton", {
				Name = "Preset" .. index,
				BackgroundColor3 = preset,
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(6 + column * 27, presetsY + rowIndex * 20),
				Size = UDim2.fromOffset(24, 16),
				Text = "",
				AutoButtonColor = false,
				ZIndex = 92,
			})
			V.Util.Corner(presetButton, 3)
			presetButton.Parent = popup
			V.Connect(presetButton.MouseEnter, function()
				V.Util.Tween(presetButton, { Size = UDim2.fromOffset(26, 18) }, 0.1)
			end)
			V.Connect(presetButton.MouseLeave, function()
				V.Util.Tween(presetButton, { Size = UDim2.fromOffset(24, 16) }, 0.1)
			end)
			V.Connect(presetButton.MouseButton1Click, function()
				element:Set(preset, element.Alpha, false)
			end)
		end

		-- ── shared refresh ────────────────────────────────────────────────
		local function refresh(fromSet)
			if sv.Parent == nil then
				return
			end
			sv.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
			svCursor.Position = UDim2.fromScale(saturation, 1 - value)
			hueCursor.Position = UDim2.fromScale(hue / 360, 0.5)
			if alphaBar then
				alphaFill.BackgroundColor3 = element.Color
				alphaCursor.Position = UDim2.fromScale(element.Alpha, 0.5)
			end
			if not hexBox:IsFocused() then
				hexBox.Text = V.Util.ToHex(element.Color)
			end
			if alphaBox and not alphaBox:IsFocused() then
				alphaBox.Text = tostring(math.floor(element.Alpha * 100 + 0.5)) .. "%"
			end
			cursorOutline.Color = (value > 0.65 and saturation < 0.35) and Color3.new(0.1, 0.1, 0.1) or Color3.new(1, 1, 1)
			paintSwatch()
		end

		element._refreshPopup = function()
			-- external :Set() while the popup is open: pull its values in
			refresh()
		end

		local function applySilent()
			element.Color = Color3.fromHSV(hue, saturation, value)
			paintSwatch()
			if element.Flag then
				V.Flags[element.Flag] = element.Color
			end
			element.Changed:Fire(element.Color, element.Alpha)
			refresh()
			V.Call(element, element.Color, element.Alpha)
		end

		refresh()
		if element.Alpha == nil then
			element.Alpha = 1
		end

		-- ── dragging ──────────────────────────────────────────────────────
		local dragMode = nil

		local function updateFromPointer()
			local mouse = V.Services.UserInputService:GetMouseLocation()
			if dragMode == "sv" then
				local position = sv.AbsolutePosition
				local size = sv.AbsoluteSize
				if size.X > 0 and size.Y > 0 then
					saturation = V.Util.Clamp((mouse.X - position.X) / size.X, 0, 1)
					value = 1 - V.Util.Clamp((mouse.Y - position.Y) / size.Y, 0, 1)
					applySilent()
				end
			elseif dragMode == "hue" then
				local position = hueBar.AbsolutePosition
				local size = hueBar.AbsoluteSize
				if size.X > 0 then
					hue = V.Util.Clamp((mouse.X - position.X) / size.X, 0, 0.9999) * 360
					applySilent()
				end
			elseif dragMode == "alpha" and alphaBar then
				local position = alphaBar.AbsolutePosition
				local size = alphaBar.AbsoluteSize
				if size.X > 0 then
					element.Alpha = V.Util.Clamp((mouse.X - position.X) / size.X, 0, 1)
					applySilent()
				end
			end
		end

		local function beginDrag(mode)
			return function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch then
					dragMode = mode
					updateFromPointer()
				end
			end
		end

		V.Connect(sv.InputBegan, beginDrag("sv"))
		V.Connect(hueBar.InputBegan, beginDrag("hue"))
		if alphaBar then
			V.Connect(alphaBar.InputBegan, beginDrag("alpha"))
		end
		V.Connect(V.Services.UserInputService.InputChanged, function(input)
			if dragMode and (input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch) then
				updateFromPointer()
			end
		end)
		V.Connect(V.Services.UserInputService.InputEnded, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragMode = nil
			end
		end)

		-- ── typing ────────────────────────────────────────────────────────
		V.Connect(hexBox.Focused, function()
			hexBox.Text = V.Util.ToHex(element.Color):gsub("#", "")
		end)
		V.Connect(hexBox.FocusLost, function()
			local parsed = V.Util.FromHex(hexBox.Text)
			if parsed then
				element:Set(parsed, element.Alpha, false)
			else
				hexBox.Text = V.Util.ToHex(element.Color)
			end
		end)

		if alphaBox then
			V.Connect(alphaBox.FocusLost, function()
				local number = tonumber((alphaBox.Text:gsub("[^%d%.]", "")))
				if number then
					element:Set(element.Color, V.Util.Clamp(number / 100, 0, 1), false)
				else
					alphaBox.Text = tostring(math.floor(element.Alpha * 100 + 0.5)) .. "%"
				end
			end)
			V.Connect(alphaBox.Focused, function()
				alphaBox.Text = tostring(math.floor(element.Alpha * 100 + 0.5))
			end)
		end

		V.BindTheme(popup, "BackgroundColor3", "Panel")
	end

	V.Connect(swatch.MouseEnter, function()
		V.Util.Tween(swatchStroke, { Color = V.Theme.Colors.Accent, Transparency = 0.1 }, 0.12)
	end)
	V.Connect(swatch.MouseLeave, function()
		V.Util.Tween(swatchStroke, { Color = V.Theme.Colors.Outline, Transparency = 0.1 }, 0.12)
	end)
	V.Connect(swatch.MouseButton1Click, function()
		if element._entry then
			element:Close()
		else
			element:Open()
		end
	end)

	function element.SaveValue(self)
		return {
			Color = V.Util.ToHex(self.Color),
			Alpha = self.Alpha,
		}
	end

	function element.LoadValue(self, value)
		if type(value) == "table" then
			local color = V.Util.FromHex(value.Color or value.Hex or "#FFFFFF")
			if color then
				self:Set(color, tonumber(value.Alpha) or 1, true)
			end
		elseif type(value) == "string" then
			local color = V.Util.FromHex(value)
			if color then
				self:Set(color, 1, true)
			end
		end
	end

	paintSwatch()
	if element.Flag then
		V.Flags[element.Flag] = element.Color
	end
	V.RegisterElement(element)
	V.AttachDestroy(element)
	return element
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 11 — player list
-- ═══════════════════════════════════════════════════════════════════════════

local function playerHealth(player)
	if not player then
		return nil, nil
	end
	local character = player.Character
	if not character then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil, nil
	end
	return humanoid.Health, humanoid.MaxHealth
end

local function teamColor(player)
	local ok, color = pcall(function()
		return player.TeamColor and player.TeamColor.Color
	end)
	if ok then
		return color
	end
	return nil
end

V.Elements.PlayerList = function(container, first, second)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		options.Callback = second
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	local target = container.GetRowTarget and container:GetRowTarget() or container
	local listHeight = options.Height or options.ListHeight or 168

	local holder = V.Util.New("Frame", {
		Name = "PlayerList",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = target:NextOrder(),
	})
	holder.Parent = target.Content

	local header = V.Util.New("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 30),
	})
	header.Parent = holder

	local title = V.Util.New("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 5),
		Size = UDim2.new(1, -140, 0, 16),
		Font = V.FontMedium,
		TextSize = 12,
		TextColor3 = V.Theme.Colors.Text,
		Text = options.Title or "Players",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	V.BindTheme(title, "TextColor3", "Text")
	title.Parent = header

	local count = V.Util.New("TextLabel", {
		Name = "Count",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(96, 14),
		Font = V.Font,
		TextSize = 11,
		TextColor3 = V.Theme.Colors.Dim,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	V.BindTheme(count, "TextColor3", "Dim")
	count.Parent = header

	local searchBox
	if options.Search then
		searchBox = V.Util.New("TextBox", {
			Name = "Search",
			BackgroundColor3 = V.Theme.Colors.InputBg,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -70, 0.5, 0),
			Size = UDim2.fromOffset(124, 26),
			Font = V.Font,
			TextSize = 11,
			TextColor3 = V.Theme.Colors.Text,
			PlaceholderText = "Filter…",
			PlaceholderColor3 = V.Theme.Colors.Dim,
			Text = "",
			ClearTextOnFocus = false,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 3,
		})
		V.Util.Corner(searchBox, 5)
		V.Util.Pad(searchBox, 0, { Left = 7, Right = 7, Top = 0, Bottom = 0 })
		V.BindTheme(searchBox, "BackgroundColor3", "InputBg")
		V.BindTheme(searchBox, "TextColor3", "Text")
		V.BindTheme(searchBox, "PlaceholderColor3", "Dim")
		searchBox.Parent = header
		count.Position = UDim2.new(1, -184, 0.5, 0)
	end

	local list = V.Util.New("ScrollingFrame", {
		Name = "List",
		BackgroundColor3 = V.Theme.Colors.InputBg,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(10, 30),
		Size = UDim2.new(1, -20, 0, listHeight),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = V.Theme.Colors.ScrollbarThumb,
		ZIndex = 2,
	})
	V.Util.Corner(list, 6)
	V.BindTheme(list, "BackgroundColor3", "InputBg")
	list.Parent = holder

	local content = V.Util.New("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	content.Parent = list
	V.Util.List(content, 1)
	V.Util.Pad(content, 0, { Top = 3, Bottom = 3 })

	local element = {
		Type = "PlayerList",
		Container = target,
		Tab = V.OwnerTab(container),
		Window = container.Window,
		Title = options.Title or "Players",
		Desc = options.Desc,
		RowFrame = holder,
		Object = list,
		Callback = options.Callback,
		Options = options,
	}
	element.Flag = nil
	element.Value = {}
	element.Section = (target.Type == "Section" and not target.Headerless) and target or nil

	local function copy(text, label)
		if V.Util.Clipboard(text) then
			if V.Notify then
				V.Notify({
					Title = "Copied",
					Content = tostring(label or text),
					Type = "Success",
					Duration = 2,
				})
			end
		end
	end

	local function buildRow(player, order)
		local name = player.DisplayName or player.Name
		local row = V.Util.New("TextButton", {
			Name = "Player_" .. player.Name,
			BackgroundColor3 = V.Theme.Colors.PanelAlt,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 40),
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = order,
			ZIndex = 3,
		})
		V.Util.Corner(row, 5)
		row.Parent = content

		local avatar = V.Util.New("ImageLabel", {
			Name = "Avatar",
			BackgroundColor3 = V.Theme.Colors.Hover,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(6, 7),
			Size = UDim2.fromOffset(26, 26),
			Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(player.UserId) .. "&w=48&h=48",
			ScaleType = Enum.ScaleType.Crop,
			ZIndex = 3,
		})
		V.Util.Corner(avatar, 13)
		avatar.Parent = row

		local nameLabel = V.Util.New("TextLabel", {
			Name = "Name",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(40, 4),
			Size = UDim2.new(1, -122, 0, 16),
			Font = V.FontMedium,
			TextSize = 13,
			TextColor3 = V.Theme.Colors.Text,
			Text = tostring(name),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
		})
		V.BindTheme(nameLabel, "TextColor3", "Text")
		nameLabel.Parent = row

		local username = V.Util.New("TextLabel", {
			Name = "Username",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(40, 20),
			Size = UDim2.new(1, -122, 0, 14),
			Font = V.Font,
			TextSize = 11,
			TextColor3 = V.Theme.Colors.Dim,
			Text = "@" .. tostring(player.Name),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
		})
		V.BindTheme(username, "TextColor3", "Dim")
		username.Parent = row

		local health = V.Util.New("Frame", {
			Name = "Health",
			BackgroundColor3 = V.Theme.Colors.InputBg,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(66, 4),
			ZIndex = 3,
		})
		V.Util.Corner(health, 2)
		V.BindTheme(health, "BackgroundColor3", "InputBg")
		health.Parent = row

		local healthFill = V.Util.New("Frame", {
			Name = "Fill",
			BackgroundColor3 = V.Theme.Colors.Success,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 3,
		})
		V.Util.Corner(healthFill, 2)
		V.BindTheme(healthFill, "BackgroundColor3", "Success")
		healthFill.Parent = health

		local color = teamColor(player)
		if color then
			local dot = V.Util.New("Frame", {
				Name = "Team",
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -8, 0.5, 0),
				Size = UDim2.fromOffset(6, 6),
				ZIndex = 4,
			})
			V.Util.Corner(dot, 3)
			dot.Parent = row
			health.Position = UDim2.new(1, -20, 0.5, 0)
			health.Size = UDim2.fromOffset(46, 3)
		end

		element._healthBars = element._healthBars or {}
		element._healthBars[player] = healthFill

		V.Connect(row.MouseEnter, function()
			V.Util.Tween(row, { BackgroundTransparency = 0.7 }, 0.1)
		end)
		V.Connect(row.MouseLeave, function()
			V.Util.Tween(row, { BackgroundTransparency = 1 }, 0.1)
		end)
		V.Connect(row.MouseButton1Click, function()
			if element.Callback then
				V.Call(element, player)
			end
		end)
		V.Connect(row.MouseButton2Click, function()
			copy(player.Name, "Username: " .. player.Name)
		end)

		return row
	end

	local function updateHealth()
		if not element._healthBars then
			return
		end
		for player, fill in pairs(element._healthBars) do
			if fill.Parent == nil then
				element._healthBars[player] = nil
			else
				local health, maxHealth = playerHealth(player)
				local alpha = 0
				if health and maxHealth and maxHealth > 0 then
					alpha = V.Util.Clamp(health / maxHealth, 0, 1)
				end
				V.Motion.To(fill, { Size = UDim2.fromScale(alpha, 1) }, 0.35)
				if alpha > 0.5 then
					fill.BackgroundColor3 = V.Theme.Colors.Success
				elseif alpha > 0.25 then
					fill.BackgroundColor3 = V.Theme.Colors.Warning
				else
					fill.BackgroundColor3 = V.Theme.Colors.Danger
				end
			end
		end
	end

	function element:Refresh()
		V.Util.Clear(content)
		element._healthBars = {}

		local players = {}
		if V.Players then
			local ok, list_ = pcall(function()
				return V.Players:GetPlayers()
			end)
			if ok and list_ then
				players = list_
			end
		end

		local filter = searchBox and searchBox.Text ~= "" and searchBox.Text:lower() or nil
		local filtered = {}
		for _, player in ipairs(players) do
			if player ~= V.Player or options.IncludeLocal ~= false then
				local name = player.Name
				local display = player.DisplayName or name
				if not filter or name:lower():find(filter, 1, true) or display:lower():find(filter, 1, true) then
					table.insert(filtered, player)
				end
			end
		end

		table.sort(filtered, function(a, b)
			return (a.DisplayName or a.Name):lower() < (b.DisplayName or b.Name):lower()
		end)

		for index, player in ipairs(filtered) do
			buildRow(player, index)
		end

		count.Text = tostring(#filtered) .. (#filtered == 1 and " player" or " players")

		if #filtered == 0 then
			local empty = V.Util.New("TextLabel", {
				Name = "Empty",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 40),
				Font = V.Font,
				TextSize = 12,
				TextColor3 = V.Theme.Colors.Dim,
				Text = filter and "No players match" or "No players",
				TextXAlignment = Enum.TextXAlignment.Center,
				TextYAlignment = Enum.TextYAlignment.Center,
			})
			V.BindTheme(empty, "TextColor3", "Dim")
			empty.Parent = content
		end

		list.CanvasSize = UDim2.new(0, 0, 0, math.max(listHeight, #filtered * 41 + 6))
		updateHealth()
		element.Value = filtered
		return element
	end

	function element:GetPlayers()
		return self.Value or {}
	end

	function element:SetHeight(height)
		listHeight = tonumber(height) or listHeight
		list.Size = UDim2.new(1, -20, 0, listHeight)
		return self
	end

	if searchBox then
		V.Connect(searchBox:GetPropertyChangedSignal("Text"), function()
			element:Refresh()
		end)
	end

	V.Connect(V.Players.PlayerAdded, function()
		element:Refresh()
	end)
	V.Connect(V.Players.PlayerRemoving, function()
		element:Refresh()
	end)

	local healthClock = 0
	V.Connect(V.Services.RunService.Heartbeat, function(delta)
		if element.Destroyed or not list.Parent then
			return
		end
		healthClock = healthClock + delta
		if healthClock >= 1 then
			healthClock = 0
			updateHealth()
		end
	end)

	function element:Destroy()
		if element.Destroyed then
			return
		end
		element._healthBars = {}
		pcall(function()
			holder:Destroy()
		end)
		V.UnregisterElement(element)
	end

	element:Refresh()
	V.RegisterElement(element)
	return element
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 12 — notifications, tooltips and dialogs
-- ═══════════════════════════════════════════════════════════════════════════

V.NotificationQueue = {}
V.ActiveNotifications = {}
V.MaxNotifications = 5
V.NotificationCounter = 0

V.NotificationTypes = {
	Info = { Key = "Accent", Glyph = "i" },
	Success = { Key = "Success", Glyph = "✔" },
	Warning = { Key = "Warning", Glyph = "!" },
	Error = { Key = "Danger", Glyph = "✖" },
}

local function canvasGroup()
	local ok, group = pcall(function()
		return Instance.new("CanvasGroup")
	end)
	if ok and group then
		return group
	end
	return Instance.new("Frame")
end

local function notificationColor(kind)
	local record = V.NotificationTypes[kind] or V.NotificationTypes.Info
	return V.Theme.Colors[record.Key] or V.Theme.Colors.Accent, record.Glyph
end

function V.GetNotificationLayer()
	V.EnsureRoot()
	local layer = V.Layers.Notifications
	if not layer then
		return nil
	end
	if not layer:FindFirstChildOfClass("UIListLayout") then
		local layout = V.Util.List(layer, 8)
		layout.VerticalAlignment = Enum.VerticalAlignment.Top
		layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	end
	return layer
end

function V.PumpNotifications()
	while #V.ActiveNotifications < V.MaxNotifications and #V.NotificationQueue > 0 do
		local next_ = table.remove(V.NotificationQueue, 1)
		if next_ then
			next_()
		end
	end
end

-- One owner for the five-card cap: builds now when a slot is free, otherwise
-- holds the builder in the overflow queue. Shared by Notify and the splash.
function V.DeliverNotification(build)
	if #V.ActiveNotifications < V.MaxNotifications then
		pcall(build)
		return true
	end
	table.insert(V.NotificationQueue, build)
	return false
end

-- Handle for a notification that is waiting rather than on screen, so its
-- :Close() can find it in the splash hold or the overflow queue.
local function queuedHandle(build)
	return {
		Queued = true,
		Close = function()
			for _, list in ipairs({ V.NotificationQueue, V.Splash.Waiting }) do
				for index = #list, 1, -1 do
					if list[index] == build then
						table.remove(list, index)
					end
				end
			end
		end,
	}
end

-- ── notification ───────────────────────────────────────────────────────────

function V.Notify(first, second, third)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		options.Content = second
		options.Duration = third
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	local layer = V.GetNotificationLayer()
	if not layer then
		return nil
	end

	local descriptor = {
		Title = options.Title or options.Name or "Notification",
		Content = options.Content or options.Description or options.Text or "",
		Type = options.Type or options.Kind or "Info",
		Duration = tonumber(options.Duration) or 4,
		Icon = options.Icon,
		Callback = options.Callback,
	}
	if descriptor.Duration < 0 then
		descriptor.Duration = 0
	end

	local created
	local function build()
		local accentColor, glyph = notificationColor(descriptor.Type)
		local titleText = tostring(descriptor.Title)
		local contentText = tostring(descriptor.Content)

		-- Clamped to the scaled viewport so the card cannot hang off a phone.
		local viewport = (V.Camera and V.Camera.ViewportSize) or Vector2.new(1280, 720)
		local uiScale = V.State.Scale or 1
		local cardWidth = math.floor(math.max(80, math.min(340, viewport.X / uiScale - 48)))
		local contentHeight = 0
		if contentText ~= "" then
			contentHeight = V.Util.TextHeight(V.Font, 12, contentText, cardWidth - 72)
		end
		local height = 44 + (contentText ~= "" and contentHeight + 4 or 8)

		local frame = canvasGroup()
		frame.Name = "Notification"
		frame.BackgroundColor3 = V.Theme.Colors.Panel
		frame.BackgroundTransparency = 0.02
		frame.BorderSizePixel = 0
		frame.Size = UDim2.fromOffset(cardWidth, math.floor(height))
		frame.AutomaticSize = Enum.AutomaticSize.None
		frame.Active = true
		frame.ZIndex = 401
		V.NotificationCounter = V.NotificationCounter + 1
		V.Util.Corner(frame, 8)
		V.BindTheme(frame, "BackgroundColor3", "Panel")
		V.Util.Stroke(frame, V.Theme.Colors.Outline, 1, 0.2)

		-- The list layout owns the holder's Position, so the card slides inside
		-- it: it can animate in from the right without fighting the layout.
		local holder = V.Util.New("Frame", {
			Name = "NotificationHolder",
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(cardWidth, math.floor(height)),
			LayoutOrder = -V.NotificationCounter,
		})
		holder.Parent = layer
		frame.Parent = holder

		if pcall(function()
				frame.GroupTransparency = 1
			end) then
			-- CanvasGroup available: fade in from transparent
		end

		local bar = V.Util.New("Frame", {
			Name = "Bar",
			BackgroundColor3 = accentColor,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(0, 8),
			Size = UDim2.new(0, 3, 1, -16),
			ZIndex = 402,
		})
		V.Util.Corner(bar, 2)
		bar.Parent = frame

		local icon = V.Util.New("Frame", {
			Name = "Icon",
			BackgroundColor3 = accentColor,
			BackgroundTransparency = 0.84,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(25, 25),
			Size = UDim2.fromOffset(24, 24),
			ZIndex = 402,
		})
		V.Util.Corner(icon, 12)
		icon.Parent = frame

		local iconGlyph = V.Util.New("TextLabel", {
			Name = "Glyph",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Font = V.FontBold,
			TextSize = 12,
			TextColor3 = accentColor,
			Text = descriptor.Icon and V.Glyph(descriptor.Icon, glyph) or glyph,
			ZIndex = 403,
		})
		iconGlyph.Parent = icon

		local title = V.Util.New("TextLabel", {
			Name = "Title",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(46, 11),
			Size = UDim2.new(1, -68, 0, 18),
			Font = V.FontBold,
			TextSize = 13,
			TextColor3 = V.Theme.Colors.Text,
			Text = titleText,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 402,
		})
		V.BindTheme(title, "TextColor3", "Text")
		title.Parent = frame

		if contentText ~= "" then
			local content = V.Util.New("TextLabel", {
				Name = "Content",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(46, 30),
				Size = UDim2.new(1, -60, 0, contentHeight),
				Font = V.Font,
				TextSize = 12,
				TextColor3 = V.Theme.Colors.Muted,
				Text = contentText,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				TextWrapped = true,
				ZIndex = 402,
			})
			V.BindTheme(content, "TextColor3", "Muted")
			content.Parent = frame
		end

		local close = V.Util.New("TextButton", {
			Name = "Close",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -9, 0, 10),
			Size = UDim2.fromOffset(18, 18),
			Font = V.FontMedium,
			TextSize = 12,
			TextColor3 = V.Theme.Colors.Dim,
			Text = "✖",
			AutoButtonColor = false,
			ZIndex = 403,
		})
		V.BindTheme(close, "TextColor3", "Dim")
		close.Parent = frame

		local progressTrack = V.Util.New("Frame", {
			Name = "Progress",
			BackgroundColor3 = V.Theme.Colors.Outline,
			BackgroundTransparency = 0.6,
			BorderSizePixel = 0,
			Position = UDim2.new(0, 10, 1, -6),
			Size = UDim2.new(1, -20, 0, 2),
			ZIndex = 402,
		})
		V.Util.Corner(progressTrack, 1)
		progressTrack.Parent = frame

		local progressFill = V.Util.New("Frame", {
			Name = "Fill",
			BackgroundColor3 = accentColor,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 403,
		})
		V.Util.Corner(progressFill, 1)
		progressFill.Parent = progressTrack

		local notification = {
			Frame = frame,
			Closed = false,
			ProgressTween = nil,
			Descriptor = descriptor,
		}

		local function remove()
			if notification.Closed then
				return
			end
			notification.Closed = true
			for index = #V.ActiveNotifications, 1, -1 do
				if V.ActiveNotifications[index] == notification then
					table.remove(V.ActiveNotifications, index)
				end
			end
			if notification.ProgressTween then
				pcall(function()
					notification.ProgressTween:Cancel()
				end)
			end
			local supportsGroup = pcall(function()
				return frame.GroupTransparency
			end)
			if supportsGroup then
				V.Motion.To(frame, { GroupTransparency = 1 }, 0.16, V.Motion.Soft, Enum.EasingDirection.In)
			end
			local motionScale = frame:FindFirstChild("VoodooMotionScale")
			if motionScale then
				V.Motion.To(motionScale, { Scale = 0.94 }, 0.16, V.Motion.Soft, Enum.EasingDirection.In)
			end
			V.Motion.To(frame, { BackgroundTransparency = 0.4 }, 0.16)
			V.Motion.To(frame, { Position = UDim2.fromOffset(14, 0) }, 0.16, V.Motion.Soft, Enum.EasingDirection.In)
			-- Collapse the holder as the card leaves, so the notifications below
			-- slide up into the gap instead of jumping when the holder is removed.
			holder.ClipsDescendants = true
			V.Motion.To(holder, { Size = UDim2.fromOffset(cardWidth, 0) }, 0.2,
				V.Motion.Soft, Enum.EasingDirection.In)
			V.Motion.After(0.24, function()
				pcall(function()
					holder:Destroy()
				end)
				V.PumpNotifications()
			end)
		end

		function notification:Close()
			remove()
		end

		V.Connect(close.MouseButton1Click, remove)
		V.Connect(close.MouseEnter, function()
			V.Motion.To(close, { TextColor3 = V.Theme.Colors.Accent, TextTransparency = 0 }, 0.14)
		end)
		V.Connect(close.MouseLeave, function()
			V.Motion.To(close, { TextColor3 = V.Theme.Colors.Dim, TextTransparency = 0 }, 0.14)
		end)
		if descriptor.Callback then
			V.Connect(frame.InputBegan, function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 then
					V.Call({ Callback = descriptor.Callback, Title = descriptor.Title }, notification)
				end
			end)
		end

		if descriptor.Duration > 0 then
			-- Linear, so the bar is an honest timer instead of easing out.
			local tween = V.Util.TweenRaw(progressFill, { Size = UDim2.fromScale(0, 1) }, descriptor.Duration,
				Enum.EasingStyle.Linear)
			notification.ProgressTween = tween
			if tween then
				V.Connect(tween.Completed, function()
					remove()
				end)
			else
				task.delay(descriptor.Duration, remove)
			end

			V.Connect(frame.MouseEnter, function()
				if notification.ProgressTween then
					pcall(function()
						notification.ProgressTween:Pause()
					end)
				end
				V.Motion.To(V.Motion.ScaleOf(frame), { Scale = 1.015 }, 0.18, V.Motion.Pop)
			end)
			V.Connect(frame.MouseLeave, function()
				if notification.ProgressTween then
					pcall(function()
						notification.ProgressTween:Play()
					end)
				end
				V.Motion.To(V.Motion.ScaleOf(frame), { Scale = 1 }, 0.16)
			end)
		else
			progressTrack.Visible = false
		end

		-- entrance: the card slides in from the right inside its holder while it
		-- fades and springs to full scale.
		frame.Position = UDim2.fromOffset(16, 0)
		V.Motion.To(frame, { Position = UDim2.fromOffset(0, 0) }, 0.26, V.Motion.Quint)
		V.Motion.Pop(frame, 0.96, 0.22)
		V.Motion.Pop(icon, 0.55, 0.3)
		local groupOk = pcall(function()
			frame.GroupTransparency = 1
		end)
		if groupOk then
			V.Motion.To(frame, { GroupTransparency = 0 }, 0.2)
		end

		table.insert(V.ActiveNotifications, notification)
		created = notification
		return notification
	end

	-- A toast fired during the intro would otherwise tick away behind it; hold
	-- it until the splash leaves instead.
	if V.Splash and V.Splash.Queue and V.Splash.Queue(build) then
		return queuedHandle(build)
	end

	if not V.DeliverNotification(build) then
		return queuedHandle(build)
	end

	return created
end

-- ── tooltip ────────────────────────────────────────────────────────────────

local tooltipFrame
local tooltipLabel
local tooltipOwner
local tooltipToken

local function buildTooltip()
	if tooltipFrame and tooltipFrame.Parent then
		return tooltipFrame
	end
	V.EnsureRoot()
	if not V.Layers.Overlays then
		return nil
	end

	local frame = V.Util.New("Frame", {
		Name = "Tooltip",
		BackgroundColor3 = V.Theme.Colors.Panel,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(10, 10),
		ZIndex = 700,
		Visible = false,
	})
	V.Util.Corner(frame, 5)
	V.BindTheme(frame, "BackgroundColor3", "Panel")
	V.Util.Stroke(frame, V.Theme.Colors.Outline, 1, 0.1)
	frame.Parent = V.Layers.Overlays

	local label = V.Util.New("TextLabel", {
		Name = "Text",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(8, 6),
		Size = UDim2.new(1, -16, 1, -12),
		Font = V.Font,
		TextSize = 12,
		TextColor3 = V.Theme.Colors.Text,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
	})
	V.BindTheme(label, "TextColor3", "Text")
	label.Parent = frame

	tooltipFrame = frame
	tooltipLabel = label
	return frame
end

function V.ShowTooltip(text, owner)
	local frame = buildTooltip()
	if not frame then
		return
	end
	local width = math.min(290, math.max(70, V.Util.TextWidth(V.Font, 12, text) + 20))
	local height = V.Util.TextHeight(V.Font, 12, text, width - 18) + 14
	tooltipLabel.Text = tostring(text)
	frame.Size = UDim2.fromOffset(math.floor(width), math.floor(height))
	frame.Visible = true
	-- A short rise + fade reads as a tooltip rather than a popup.
	V.Motion.Pop(frame, 0.92, 0.16)
	V.Motion.To(frame, { BackgroundTransparency = 0 }, 0.14)
	V.Motion.To(tooltipLabel, { TextTransparency = 0 }, 0.14)
	tooltipToken = {}
	tooltipOwner = owner
end

function V.HideTooltip()
	tooltipOwner = nil
	local frame = tooltipFrame
	if not frame then
		return
	end
	if not V.Motion.Enabled then
		frame.Visible = false
		return
	end
	tooltipToken = {}
	local token = tooltipToken
	V.Motion.To(frame, { BackgroundTransparency = 0.35 }, 0.1, V.Motion.Soft, Enum.EasingDirection.In)
	V.Motion.To(tooltipLabel, { TextTransparency = 0.5 }, 0.1)
	V.Motion.After(0.1, function()
		if tooltipToken == token then
			frame.Visible = false
			frame.BackgroundTransparency = 0
			tooltipLabel.TextTransparency = 0
		end
	end)
end

-- Keeps the tooltip glued to the cursor without spawning a connection per
-- tooltip.
function V.InstallTooltipFollower()
	if V.TooltipFollowerInstalled then
		return
	end
	V.TooltipFollowerInstalled = true
	V.Connect(V.Services.RunService.RenderStepped, function()
		if not tooltipFrame or not tooltipFrame.Visible then
			return
		end
		local mouse = V.Services.UserInputService:GetMouseLocation()
		local scale = V.State.Scale or 1
		local origin = (V.Root and V.Root.AbsolutePosition) or Vector2.new(0, 0)
		local viewport = (V.Camera and V.Camera.ViewportSize) or Vector2.new(1280, 720)
		local rootSize = (V.Root and V.Root.AbsoluteSize) or viewport
		local localX = (mouse.X - origin.X) / scale
		local localY = (mouse.Y - origin.Y) / scale
		local x = localX + 16
		local y = localY + 20
		if x + tooltipFrame.AbsoluteSize.X / scale > rootSize.X / scale - 8 then
			x = localX - tooltipFrame.AbsoluteSize.X / scale - 12
		end
		if y + tooltipFrame.AbsoluteSize.Y / scale > rootSize.Y / scale - 8 then
			y = localY - tooltipFrame.AbsoluteSize.Y / scale - 12
		end
		tooltipFrame.Position = UDim2.fromOffset(math.floor(x), math.floor(y))
	end)
end

function V.AttachTooltip(instance, text)
	if not instance or type(text) ~= "string" or text == "" then
		return
	end
	V.InstallTooltipFollower()
	V.Connect(instance.MouseEnter, function()
		tooltipToken = {}
		local token = tooltipToken
		task.delay(0.3, function()
			if tooltipToken == token and instance.Parent ~= nil then
				V.ShowTooltip(text, instance)
			end
		end)
	end)
	V.Connect(instance.MouseLeave, function()
		tooltipToken = nil
		if tooltipOwner == instance then
			V.HideTooltip()
		end
	end)
	V.Connect(instance.Destroying, function()
		if tooltipOwner == instance then
			V.HideTooltip()
		end
	end)
end

-- ── dialog ─────────────────────────────────────────────────────────────────

function V.CreateDialog(first, second)
	local options = {}
	if type(first) == "string" then
		options.Title = first
		options.Content = second
	elseif type(first) == "table" then
		for key, value in pairs(first) do
			options[key] = value
		end
	end

	V.EnsureRoot()
	if not V.Layers.Overlays then
		return nil
	end

	local buttons = options.Buttons or { "OK" }
	local closable = options.Closable ~= false

	local overlay = V.Util.New("TextButton", {
		Name = "DialogOverlay",
		BackgroundColor3 = V.Theme.Colors.Overlay,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Text = "",
		AutoButtonColor = false,
		Modal = true,
		ZIndex = 800,
	})
	overlay.Parent = V.Layers.Overlays

	-- A fixed 380 px card would hang off both sides of a phone. The width is
	-- clamped against the scaled viewport instead.
	local viewport = (V.Camera and V.Camera.ViewportSize) or Vector2.new(1280, 720)
	local uiScale = V.State.Scale or 1
	local dialogWidth = math.floor(math.max(80, math.min(380, viewport.X / uiScale - 48)))

	local card = V.Util.New("Frame", {
		Name = "Dialog",
		Active = true,
		BackgroundColor3 = V.Theme.Colors.Panel,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(dialogWidth, 10),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 801,
	})
	V.Util.Corner(card, 12)
	V.BindTheme(card, "BackgroundColor3", "Panel")
	V.Util.Stroke(card, V.Theme.Colors.Outline, 1, 0.1)
	V.Util.Pad(card, 20)
	card.Parent = overlay

	local scale = V.Util.New("UIScale", { Scale = 0.9 })
	scale.Parent = card
	V.Motion.To(scale, { Scale = 1 }, 0.22, V.Motion.Pop)
	V.Motion.To(overlay, { BackgroundTransparency = 0.45 }, 0.22)

	local title = V.Util.New("TextLabel", {
		Name = "Title",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 20),
		Font = V.FontBold,
		TextSize = 15,
		TextColor3 = V.Theme.Colors.Text,
		Text = tostring(options.Title or "Confirm"),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	V.BindTheme(title, "TextColor3", "Text")
	title.Parent = card

	local contentText = tostring(options.Content or options.Description or "")
	local contentHeight = contentText ~= "" and V.Util.TextHeight(V.Font, 12, contentText, dialogWidth - 40) or 0

	if contentText ~= "" then
		local content = V.Util.New("TextLabel", {
			Name = "Content",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, 28),
			Size = UDim2.new(1, 0, 0, contentHeight),
			Font = V.Font,
			TextSize = 12,
			TextColor3 = V.Theme.Colors.Muted,
			Text = contentText,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		})
		V.BindTheme(content, "TextColor3", "Muted")
		content.Parent = card
	end

	local buttonsRow = V.Util.New("Frame", {
		Name = "Buttons",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 28 + contentHeight + 16),
		Size = UDim2.new(1, 0, 0, 34),
	})
	buttonsRow.Parent = card

	local layout = V.Util.List(buttonsRow, 6, Enum.FillDirection.Horizontal)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.VerticalAlignment = Enum.VerticalAlignment.Center

	local dialog = { Closed = false, Frame = card, Overlay = overlay }

	local function close(result)
		if dialog.Closed then
			return
		end
		dialog.Closed = true
		V.Motion.To(overlay, { BackgroundTransparency = 1 }, 0.16)
		V.Motion.To(card, { BackgroundTransparency = 1 }, 0.16)
		V.Motion.To(scale, { Scale = 0.94 }, 0.16, V.Motion.Soft, Enum.EasingDirection.In)
		V.Motion.After(0.18, function()
			pcall(function()
				overlay:Destroy()
			end)
		end)
		if dialog.DisconnectEscape then
			dialog.DisconnectEscape()
		end
		if options.Callback then
			V.Call({ Callback = options.Callback, Title = "Dialog" }, result)
		end
	end

	function dialog:Close()
		close(nil)
	end

	V.Connect(overlay.MouseButton1Click, function()
		if closable then
			close(nil)
		end
	end)
	local escapeConnection = V.Connect(V.Services.UserInputService.InputBegan, function(input, processed)
		if input.KeyCode == Enum.KeyCode.Escape and not processed and closable then
			close(nil)
		end
	end)
	dialog.DisconnectEscape = function()
		if escapeConnection then
			pcall(function()
				escapeConnection:Disconnect()
			end)
			escapeConnection = nil
		end
	end

	for index, button in ipairs(buttons) do
		local label
		local callback
		local primary = index == 1
		if type(button) == "table" then
			label = tostring(button.Text or button.Label or button.Title or "OK")
			callback = button.Callback
			if button.Primary ~= nil then
				primary = button.Primary
			end
		else
			label = tostring(button)
		end

		local action = V.Util.New("TextButton", {
			Name = "Button" .. index,
			BackgroundColor3 = primary and V.Theme.Colors.Accent or V.Theme.Colors.PanelAlt,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(math.max(72, V.Util.TextWidth(V.FontMedium, 12, label) + 28), 32),
			Font = V.FontMedium,
			TextSize = 12,
			TextColor3 = primary and V.AccentText() or V.Theme.Colors.Text,
			Text = label,
			AutoButtonColor = false,
			LayoutOrder = index,
			ZIndex = 802,
		})
		V.Util.Corner(action, 7)
		if not primary then
			V.BindTheme(action, "BackgroundColor3", "PanelAlt")
			V.BindTheme(action, "TextColor3", "Text")
		end
		action.Parent = buttonsRow

		V.Connect(action.MouseEnter, function()
			V.Util.Tween(action, { BackgroundTransparency = 0 }, 0.1)
		end)
		V.Connect(action.MouseLeave, function()
			V.Util.Tween(action, { BackgroundTransparency = 0 }, 0.1)
		end)
		V.Connect(action.MouseButton1Click, function()
			if callback then
				V.Call({ Callback = callback, Title = "Dialog" }, index, label)
			end
			close(index)
		end)
	end

	return dialog
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 13 — configuration files
-- ═══════════════════════════════════════════════════════════════════════════

V.ConfigFolder = "Voodoo/configs"
V.MemoryConfigs = {}
V.AutoSaveName = nil
V.AutoSaveInterval = 30

-- ── value (de)serialisation ────────────────────────────────────────────────
-- Roblox data types cannot be JSON encoded directly, so they are tagged and
-- rebuilt on load. Plain arrays keep their numeric keys.

function V.Serialize(value)
	local kind = V.typeof(value)
	if kind == "Color3" then
		return { __t = "Color3", hex = Util.ToHex(value) }
	elseif kind == "ColorSequence" then
		return { __t = "ColorSequence" }
	elseif kind == "EnumItem" then
		return { __t = "Enum", value = tostring(value) }
	elseif kind == "Vector2" then
		return { __t = "Vector2", x = value.X, y = value.Y }
	elseif kind == "UDim2" then
		return { __t = "UDim2", xs = value.X.Scale, xo = value.X.Offset, ys = value.Y.Scale, yo = value.Y.Offset }
	elseif type(value) == "table" then
		local out = {}
		local count = #value
		if count > 0 then
			for index = 1, count do
				out[index] = V.Serialize(value[index])
			end
			return out
		end
		for key, item in pairs(value) do
			out[tostring(key)] = V.Serialize(item)
		end
		return out
	end
	return value
end

function V.Deserialize(value)
	if type(value) ~= "table" then
		return value
	end
	if value.__t == "Color3" then
		return Util.FromHex(value.hex or "#FFFFFF") or Color3.new(1, 1, 1)
	elseif value.__t == "Enum" then
		local enumType, item = tostring(value.value):match("^Enum%.([%w_]+)%.([%w_]+)$")
		if enumType and item then
			local ok, enumItem = pcall(function()
				return Enum[enumType][item]
			end)
			if ok then
				return enumItem
			end
		end
		return nil
	elseif value.__t == "Vector2" then
		return Vector2.new(tonumber(value.x) or 0, tonumber(value.y) or 0)
	elseif value.__t == "UDim2" then
		return UDim2.new(tonumber(value.xs) or 0, tonumber(value.xo) or 0, tonumber(value.ys) or 0, tonumber(value.yo) or 0)
	end
	local out = {}
	for key, item in pairs(value) do
		if type(key) == "number" then
			out[key] = V.Deserialize(item)
		else
			local numeric = tonumber(key)
			if numeric and tostring(numeric) == key then
				out[numeric] = V.Deserialize(item)
			else
				out[key] = V.Deserialize(item)
			end
		end
	end
	return out
end

-- ── file helpers ───────────────────────────────────────────────────────────

local function sanitizeName(name)
	name = tostring(name or "default")
	name = name:gsub("[^%w_%-%s%.]", "")
	name = name:gsub("^%s+", ""):gsub("%s+$", "")
	if name == "" then
		name = "default"
	end
	return name
end

function V.EnsureFolder(path)
	if not makefolder then
		return false
	end
	local current = nil
	for part in tostring(path):gmatch("[^/\\]+") do
		current = current and (current .. "/" .. part) or part
		pcall(makefolder, current)
	end
	return true
end

function V.ConfigPath(name)
	return V.ConfigFolder .. "/" .. sanitizeName(name) .. ".json"
end

function V.ConfigExists(name)
	name = sanitizeName(name)
	if Util.HasFileIO() and isfile then
		local ok, exists = pcall(isfile, V.ConfigPath(name))
		if ok then
			return exists == true
		end
	end
	return V.MemoryConfigs[name] ~= nil
end

-- ── collect / apply ────────────────────────────────────────────────────────

function V.CollectConfig()
	local data = {
		__meta = {
			Name = "Voodoo",
			Version = V.Version,
			Theme = V.Theme.Name,
			Accent = Util.ToHex(V.Theme.Colors.Accent),
			Scale = V.State.Scale,
			Animations = V.Motion.Enabled,
			AnimationSpeed = V.Motion.Speed,
			Watermark = V.State.WatermarkVisible,
			Blur = V.State.BlurEnabled,
			KeybindList = V.State.KeybindListVisible,
			Created = os.date and os.date("%Y-%m-%d %H:%M:%S") or "",
		},
		Elements = {},
	}

	if V.Windows[1] then
		local container = V.Windows[1].Container
		if container then
			data.__meta.WindowSize = {
				Width = math.floor(container.Size.X.Offset),
				Height = math.floor(container.Size.Y.Offset),
			}
			data.__meta.WindowPosition = {
				X = math.floor(container.Position.X.Offset),
				Y = math.floor(container.Position.Y.Offset),
			}
		end
	end

	for _, element in ipairs(V.Registry) do
		if element.Flag and not element.Destroyed then
			local value
			if type(element.SaveValue) == "function" then
				local ok, result = pcall(element.SaveValue, element)
				if ok then
					value = result
				end
			elseif type(element.Get) == "function" then
				local ok, result = pcall(element.Get, element)
				if ok then
					value = result
				end
			else
				value = element.Value
			end
			if value ~= nil then
				data.Elements[element.Flag] = V.Serialize(value)
			end
		end
	end

	return data
end

function V.ApplyConfig(data, silent)
	if type(data) ~= "table" then
		return false, "invalid config"
	end

	local meta = data.__meta or {}
	if meta.Theme then
		V.SetTheme(meta.Theme)
	end
	if meta.Accent then
		local accent = Util.FromHex(meta.Accent)
		if accent then
			V.SetAccent(accent)
		end
	end
	if meta.Scale then
		V.SetScale(meta.Scale)
	end
	if meta.Animations ~= nil then
		V.SetAnimations(meta.Animations == true)
	end
	if meta.AnimationSpeed then
		V.SetAnimationSpeed(meta.AnimationSpeed)
	end
	if meta.Blur ~= nil then
		V.SetBlur(meta.Blur == true)
	end
	if meta.Watermark ~= nil then
		V.SetWatermark(meta.Watermark == true)
	end
	if meta.KeybindList ~= nil then
		V.SetKeybindListVisible(meta.KeybindList == true)
	end
	if meta.WindowSize and V.Windows[1] and V.Windows[1].Container then
		local width = tonumber(meta.WindowSize.Width)
		local height = tonumber(meta.WindowSize.Height)
		if width and height then
			local options = V.Windows[1].Options
			width = Util.Clamp(width, options.MinSize.X, options.MaxSize.X)
			height = Util.Clamp(height, options.MinSize.Y, options.MaxSize.Y)
			V.Windows[1].Container.Size = UDim2.fromOffset(width, height)
			if V.Windows[1].ClampToViewport then
				pcall(V.Windows[1].ClampToViewport, V.Windows[1])
			end
		end
	end

	if meta.WindowPosition and V.Windows[1] and V.Windows[1].Container then
		local x = tonumber(meta.WindowPosition.X)
		local y = tonumber(meta.WindowPosition.Y)
		if x and y then
			-- ClampToViewport keeps a config written on a bigger screen usable.
			V.Windows[1].Container.Position = UDim2.new(0.5, math.floor(x), 0.5, math.floor(y))
			if V.Windows[1].ClampToViewport then
				pcall(V.Windows[1].ClampToViewport, V.Windows[1])
			end
		end
	end

	local loaded, missing = 0, 0
	local elements = data.Elements or {}
	for flag, raw in pairs(elements) do
		local element = V.FlagOwner[flag]
		if element and not element.Destroyed then
			local value = V.Deserialize(raw)
			local ok
			if type(element.LoadValue) == "function" then
				ok = pcall(element.LoadValue, element, value)
			elseif type(element.Set) == "function" then
				ok = pcall(element.Set, element, value, true)
			end
			if ok then
				loaded = loaded + 1
			end
		else
			missing = missing + 1
		end
	end

	if not silent and V.Notify then
		V.Notify({
			Title = "Config loaded",
			Content = string.format("%d values restored%s", loaded,
				missing > 0 and string.format(", %d unknown", missing) or ""),
			Type = "Success",
			Duration = 3,
		})
	end

	return true, loaded
end

-- ── public config API ──────────────────────────────────────────────────────

function V.SaveConfig(name)
	name = sanitizeName(name)
	local data = V.CollectConfig()
	local encoded

	local httpService = V.Services.HttpService
	if httpService then
		local ok, result = pcall(function()
			return httpService:JSONEncode(data)
		end)
		if ok then
			encoded = result
		end
	end

	if not encoded then
		return false, "could not encode config"
	end

	if Util.HasFileIO() then
		V.EnsureFolder(V.ConfigFolder)
		local ok, err = pcall(writefile, V.ConfigPath(name), encoded)
		if not ok then
			V.MemoryConfigs[name] = data
			return false, tostring(err)
		end
	else
		V.MemoryConfigs[name] = data
	end

	return true
end

function V.LoadConfig(name)
	name = sanitizeName(name)
	local data

	if Util.HasFileIO() and isfile then
		local exists, dataOk = pcall(isfile, V.ConfigPath(name))
		if exists and dataOk then
			local ok, contents = pcall(readfile, V.ConfigPath(name))
			if ok and contents then
				local httpService = V.Services.HttpService
				if httpService then
					local decodeOk, decoded = pcall(function()
						return httpService:JSONDecode(contents)
					end)
					if decodeOk then
						data = decoded
					end
				end
			end
		end
	end

	if data == nil then
		data = V.MemoryConfigs[name]
	end

	if data == nil then
		return false, "config not found"
	end

	return V.ApplyConfig(data, false)
end

function V.ListConfigs()
	local names = {}
	local seen = {}

	if Util.HasFileIO() and listfiles then
		local ok, files = pcall(listfiles, V.ConfigFolder)
		if ok and files then
			for _, path in ipairs(files) do
				local name = tostring(path):match("([^/\\]+)%.json$")
				if name and not seen[name] then
					seen[name] = true
					table.insert(names, name)
				end
			end
		end
	end

	for name in pairs(V.MemoryConfigs) do
		if not seen[name] then
			seen[name] = true
			table.insert(names, name)
		end
	end

	table.sort(names)
	return names
end

function V.DeleteConfig(name)
	name = sanitizeName(name)
	local deleted = false

	if Util.HasFileIO() and isfile and delfile then
		local checked, exists = pcall(isfile, V.ConfigPath(name))
		if checked and exists then
			local ok = pcall(delfile, V.ConfigPath(name))
			deleted = ok
		end
	end

	if V.MemoryConfigs[name] ~= nil then
		V.MemoryConfigs[name] = nil
		deleted = true
	end

	return deleted
end

function V.EnableAutoSave(name, interval)
	V.AutoSaveName = name and sanitizeName(name) or nil
	V.AutoSaveInterval = math.max(5, tonumber(interval) or V.AutoSaveInterval or 30)

	if V.AutoSaveConnection then
		pcall(function()
			V.AutoSaveConnection:Disconnect()
		end)
		V.AutoSaveConnection = nil
	end

	if not V.AutoSaveName then
		return false
	end

	local clock = 0
	V.AutoSaveConnection = V.Connect(V.Services.RunService.Heartbeat, function(delta)
		clock = clock + delta
		if clock >= V.AutoSaveInterval then
			clock = 0
			V.SaveConfig(V.AutoSaveName)
		end
	end)
	return true
end

function V.SetConfigFolder(folder)
	if type(folder) == "string" and folder ~= "" then
		V.ConfigFolder = folder
	end
	return V.ConfigFolder
end

-- Metadata shown in a config dropdown row
function V.ConfigSummary(name)
	local data = V.MemoryConfigs[name]
	if not data and Util.HasFileIO() and isfile then
		local ok, contents = pcall(readfile, V.ConfigPath(name))
		if ok and contents and V.Services.HttpService then
			local decodeOk, decoded = pcall(function()
				return V.Services.HttpService:JSONDecode(contents)
			end)
			if decodeOk then
				data = decoded
			end
		end
	end
	if type(data) == "table" and data.__meta then
		return data.__meta
	end
	return nil
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 14 — the ready-made settings tab
-- ═══════════════════════════════════════════════════════════════════════════

function V.BuildSettingsTab(window, options)
	if type(options) ~= "table" then
		options = {}
	end
	if window.SettingsPage and not window.SettingsPage.Destroyed then
		return window.SettingsPage
	end

	local tab = window:Tab({
		Title = options.Title or "Settings",
		Icon = options.Icon or "settings",
		Desc = options.Desc or "Interface and configuration",
		IsSettingsTab = true,
	})

	local interface = tab:Section({ Title = "Interface" })

	interface:Dropdown({
		Title = "Theme",
		Desc = "Colour palette used by every element",
		Values = V.ThemeOrder,
		Default = V.Theme.Name,
		NoFlag = true,
		Callback = function(themeName)
			V.SetTheme(themeName)
		end,
	}):Set(V.Theme.Name, true)

	interface:ColorPicker({
		Title = "Accent",
		Desc = "Highlight colour for toggles, sliders and tabs",
		Default = V.Theme.Colors.Accent,
		Alpha = false,
		NoFlag = true,
		Callback = function(color)
			V.SetAccent(color)
		end,
	})

	interface:Slider({
		Title = "UI Scale",
		Desc = "Scales the whole menu",
		Min = 0.6,
		Max = 1.6,
		Default = V.State.Scale,
		Step = 0.05,
		NoFlag = true,
		Format = function(value)
			return string.format("%d%%", math.floor(value * 100 + 0.5))
		end,
		Callback = function(value)
			V.SetScale(value)
		end,
	})

	interface:Toggle({
		Title = "Animations",
		Desc = "Fade, slide and spring instead of snapping",
		Default = V.Motion.Enabled,
		NoFlag = true,
		Callback = function(state)
			V.SetAnimations(state)
		end,
	})

	interface:Toggle({
		Title = "Startup Intro",
		Desc = "Play the VoodooLibrary splash on the next launch",
		Default = V.Splash.Enabled,
		NoFlag = true,
		Callback = function(state)
			V.SetSplash(state)
		end,
	})

	interface:Button({
		Title = "Replay Intro",
		Desc = "Play the splash animation again",
		Callback = function()
			V.Splash.Play(nil, true)
		end,
	})

	interface:Slider({
		Title = "Animation Speed",
		Desc = "Higher is faster; 100% is the default",
		Min = 0.25,
		Max = 3,
		Default = V.Motion.Speed,
		Step = 0.05,
		NoFlag = true,
		Format = function(value)
			return string.format("%d%%", math.floor(value * 100 + 0.5))
		end,
		Callback = function(value)
			V.SetAnimationSpeed(value)
		end,
	})

	interface:Slider({
		Title = "Window Transparency",
		Min = 0,
		Max = 0.45,
		Default = 0,
		Step = 0.01,
		NoFlag = true,
		Format = function(value)
			return string.format("%d%%", math.floor(value / 0.45 * 100 + 0.5))
		end,
		Callback = function(value)
			if window.Main then
				V.Util.Tween(window.Main, { BackgroundTransparency = value }, 0.12)
			end
		end,
	})

	local keybind = interface:Keybind({
		Title = "Menu Key",
		Desc = "Show or hide the window",
		Default = window.Options.ToggleKey,
		NoFlag = true,
	})

	if keybind then
		keybind.Options.KeyChanged = function(key)
			window.Options.ToggleKey = key
			V.Flags.__menuKey = key and key.Name or nil
		end
	end

	interface:Toggle({
		Title = "Background Blur",
		Desc = "Blur the game behind the menu",
		Default = V.State.BlurEnabled,
		NoFlag = true,
		Callback = function(state)
			V.SetBlur(state)
		end,
	})

	interface:Toggle({
		Title = "Watermark",
		Default = V.State.WatermarkVisible,
		NoFlag = true,
		Callback = function(state)
			V.SetWatermark(state)
		end,
	})

	interface:Toggle({
		Title = "Keybind List",
		Default = V.State.KeybindListVisible,
		NoFlag = true,
		Callback = function(state)
			V.SetKeybindListVisible(state)
		end,
	})

	interface:Button({
		Title = "Reset Window",
		Desc = "Recentre and restore the default size",
		Callback = function()
			if window.Container then
				window.Container.Position = UDim2.fromScale(0.5, 0.5)
				window.Container.Size = window.Options.Size
			end
			if window.Minimized then
				window:Minimize(false)
			end
		end,
	})

	-- ── configs ────────────────────────────────────────────────────────────
	local configSection = tab:Section({ Title = "Configurations" })
	local currentName = "default"

	local nameInput = configSection:Input({
		Title = "Config Name",
		Placeholder = "default",
		Default = "default",
		NoFlag = true,
		Live = false,
		Callback = function(text)
			if text ~= "" then
				currentName = text
			end
		end,
	})

	local configList = configSection:Dropdown({
		Title = "Saved Configs",
		Values = V.ListConfigs(),
		Default = nil,
		NoFlag = true,
		Callback = function(name)
			if name and name ~= "" then
				currentName = name
				if nameInput then
					nameInput:Set(name, true)
				end
			end
		end,
	})

	local function refreshConfigList()
		if configList then
			configList:Refresh(V.ListConfigs())
		end
	end

	local actions = configSection:Tabbox({ Title = "Actions" })
	local manage = actions:Tab("Manage")

	manage:Button({
		Title = "Save Config",
		Desc = "Write every flagged element to disk",
		Callback = function()
			local name = nameInput and nameInput:Get() or currentName
			if name == "" then
				name = "default"
			end
			local ok = V.SaveConfig(name)
			refreshConfigList()
			V.Notify({
				Title = ok and "Config saved" or "Could not save config",
				Content = tostring(name),
				Type = ok and "Success" or "Error",
				Duration = 3,
			})
		end,
	})

	manage:Button({
		Title = "Load Config",
		Desc = "Restore every element from the chosen config",
		Callback = function()
			local name = nameInput and nameInput:Get() or currentName
			local ok, err = V.LoadConfig(name)
			if not ok then
				V.Notify({
					Title = "Could not load config",
					Content = tostring(err or name),
					Type = "Error",
					Duration = 3,
				})
			end
		end,
	})

	manage:Button({
		Title = "Delete Config",
		Desc = "Remove the config file",
		Callback = function()
			local name = nameInput and nameInput:Get() or currentName
			if V.DeleteConfig(name) then
				refreshConfigList()
				V.Notify({ Title = "Config deleted", Content = tostring(name), Type = "Warning", Duration = 2 })
			end
		end,
	})

	manage:Button({
		Title = "Refresh List",
		Callback = refreshConfigList,
	})

	local autoSave = configSection:Toggle({
		Title = "Auto Save",
		Desc = "Periodically write the current config",
		Default = V.AutoSaveName ~= nil,
		NoFlag = true,
		Callback = function(state)
			if state then
				local name = nameInput and nameInput:Get() or currentName
				V.EnableAutoSave(name ~= "" and name or "default", V.AutoSaveInterval)
			else
				V.EnableAutoSave(nil)
			end
		end,
	})

	configSection:Slider({
		Title = "Auto Save Interval",
		Min = 5,
		Max = 120,
		Default = V.AutoSaveInterval,
		Step = 5,
		NoFlag = true,
		Suffix = "s",
		Callback = function(value)
			if V.AutoSaveName then
				V.EnableAutoSave(V.AutoSaveName, value)
			else
				V.AutoSaveInterval = value
			end
		end,
	})

	-- ── about ──────────────────────────────────────────────────────────────
	local about = tab:Section({ Title = "About" })
	about:Paragraph({
		Title = "Voodoo " .. V.Version,
		Content = "A self-contained interface library. Everything you see is created with Instance.new — no external UI dependency, no loadstring chain.",
	})
	about:Label("Elements: " .. tostring(#V.Registry) .. "   ·   Themes: " .. tostring(#V.ThemeOrder))
	about:Button({
		Title = "Copy Debug Info",
		Desc = "Version, executor and element counts",
		Callback = function()
			local info = table.concat({
				"Voodoo " .. V.Version,
				"executor: " .. (identifyexecutor and (select(1, identifyexecutor())) or "unknown"),
				"elements: " .. tostring(#V.Registry),
				"theme: " .. V.Theme.Name,
				"scale: " .. tostring(V.State.Scale),
				"configs: " .. tostring(#V.ListConfigs()),
			}, "\n")
			if V.Util.Clipboard(info) then
				V.Notify({ Title = "Copied", Content = "Debug info in clipboard", Type = "Success", Duration = 2 })
			else
				print(info)
			end
		end,
	})

	window.SettingsPage = tab
	return tab
end
-- ═══════════════════════════════════════════════════════════════════════════
--  SECTION 15 — public API, aliases and teardown
-- ═══════════════════════════════════════════════════════════════════════════

local Library = {}

Library.Name = V.Name
Library.Version = V.Version
Library.Build = V.Build
Library.Author = "Voodoo"
Library.Themes = V.Themes
Library.ThemeOrder = V.ThemeOrder
Library.AccentPresets = V.AccentPresets
Library.Flags = V.Flags
Library.Registry = V.Registry
Library.Keybinds = V.Keybinds
Library.Windows = V.Windows
Library.Icons = V.Icons
Library.DefaultTabs = V.DefaultTabs
Library.DefaultTabIcons = V.DefaultTabIcons
Library.Motion = V.Motion
Library.Splash = V.Splash
Library.State = V.State
Library.ConfigFolder = V.ConfigFolder

V.Library = Library

-- ── windows ────────────────────────────────────────────────────────────────

function Library:Window(first, second)
	return V.CreateWindow(first, second)
end

function Library:CreateWindow(first, second)
	return V.CreateWindow(first, second)
end

function Library:GetWindows()
	return V.Windows
end

function Library:GetWindow()
	return V.Windows[1]
end

function Library:Show()
	for _, window in ipairs(V.Windows) do
		window:SetVisible(true)
	end
end

function Library:Hide()
	for _, window in ipairs(V.Windows) do
		window:SetVisible(false)
	end
end

function Library:Toggle()
	local window = V.Windows[1]
	if window then
		window:Toggle()
	end
end

-- ── notifications and dialogs ──────────────────────────────────────────────

function Library:Notify(first, second, third)
	return V.Notify(first, second, third)
end

function Library:Dialog(first, second)
	return V.CreateDialog(first, second)
end

function Library:Confirm(options)
	if type(options) == "string" then
		options = { Title = "Confirm", Content = options }
	end
	options = options or {}
	options.Buttons = options.Buttons or { "Confirm", "Cancel" }
	return V.CreateDialog(options)
end

-- ── loading card ───────────────────────────────────────────────────────────

function Library:Loading(options)
	return V.CreateLoading(options)
end

Library.ShowLoading = Library.Loading

-- ── theme ──────────────────────────────────────────────────────────────────

function Library:SetTheme(name)
	return V.SetTheme(name)
end

function Library:GetTheme()
	return V.GetTheme()
end

function Library:GetThemeName()
	return V.Theme.Name
end

function Library:AddTheme(name, colors)
	return V.AddTheme(name, colors)
end

function Library:SetAccent(color)
	return V.SetAccent(color)
end

function Library:GetAccent()
	return V.GetAccent()
end

-- ── interface ──────────────────────────────────────────────────────────────

function Library:SetScale(scale)
	V.SetScale(scale)
	return V.State.Scale
end

function Library:GetScale()
	return V.State.Scale
end

function Library:SetAnimations(enabled)
	return V.SetAnimations(enabled)
end

function Library:GetAnimations()
	return V.GetAnimations()
end

function Library:ToggleAnimations()
	return V.SetAnimations(not V.GetAnimations())
end

function Library:SetAnimationSpeed(speed)
	return V.SetAnimationSpeed(speed)
end

function Library:GetAnimationSpeed()
	return V.GetAnimationSpeed()
end

function Library:SetBlur(enabled)
	V.SetBlur(enabled)
	return V.State.BlurEnabled
end

function Library:SetWatermark(enabled, text)
	return V.SetWatermark(enabled, text)
end

function Library:SetKeybindList(enabled)
	V.SetKeybindListVisible(enabled)
end

function Library:SetSplash(enabled)
	return V.SetSplash(enabled)
end

function Library:SetSplashText(title, subtitle)
	V.SetSplashText(title, subtitle)
end

function Library:PlaySplash(callback)
	V.Splash.Play(function()
		for _, window in ipairs(V.Windows) do
			if window.ReplayEntrance then
				pcall(window.ReplayEntrance, window, V.Motion.Duration(0.16))
			end
		end
		if callback then
			pcall(callback)
		end
	end, true)
end

Library.ShowSplash = Library.PlaySplash

function Library:ToggleKeybindList()
	V.ToggleKeybindList()
end

function Library:CreateSettingsTab(window, options)
	window = window or V.Windows[1]
	if not window then
		return nil
	end
	return V.BuildSettingsTab(window, options)
end

-- ── values ─────────────────────────────────────────────────────────────────

function Library:Get(flag)
	if flag == nil then
		return nil
	end
	local element = V.FlagOwner[flag]
	if V.Flags[flag] ~= nil then
		return V.Flags[flag]
	end
	if element then
		if type(element.Get) == "function" then
			return element:Get()
		end
		return element.Value
	end
	return nil
end

function Library:Set(flag, value, silent)
	local element = V.FlagOwner[flag]
	if not element or element.Destroyed then
		return false
	end
	if type(element.LoadValue) == "function" then
		element:LoadValue(value)
		return true
	end
	if type(element.Set) == "function" then
		element:Set(value, silent ~= false)
		return true
	end
	return false
end

function Library:GetElement(flag)
	return V.FlagOwner[flag]
end

function Library:GetElements()
	return V.Registry
end

function Library:GetFlags()
	return V.Flags
end

function Library:FindElements(query)
	local results = {}
	query = tostring(query or ""):lower()
	for _, element in ipairs(V.Registry) do
		if tostring(element.Title or ""):lower():find(query, 1, true) then
			table.insert(results, element)
		end
	end
	return results
end

-- ── configs ────────────────────────────────────────────────────────────────

function Library:SaveConfig(name)
	return V.SaveConfig(name)
end

function Library:LoadConfig(name)
	return V.LoadConfig(name)
end

function Library:ListConfigs()
	return V.ListConfigs()
end

function Library:DeleteConfig(name)
	return V.DeleteConfig(name)
end

function Library:EnableAutoSave(name, interval)
	return V.EnableAutoSave(name, interval)
end

function Library:SetConfigFolder(folder)
	local result = V.SetConfigFolder(folder)
	Library.ConfigFolder = result
	return result
end

-- ── misc ───────────────────────────────────────────────────────────────────

function Library:GetVersion()
	return V.Version
end

function Library:IsLoaded()
	return V.State.Loaded and not V.State.Unloaded
end

function Library:OnUnload(callback)
	if type(callback) == "function" then
		table.insert(V.UnloadHooks, callback)
	end
	return callback
end

function Library:Copy(text, label)
	local ok = V.Util.Clipboard(text)
	if ok and label ~= false then
		V.Notify({
			Title = "Copied",
			Content = tostring(label or text),
			Type = "Success",
			Duration = 2,
		})
	end
	return ok
end

function Library:SetDebug(enabled)
	V.Debug = enabled and true or false
end

-- ── unload ─────────────────────────────────────────────────────────────────

function V.Unload()
	if V.State.Unloaded then
		return false
	end
	V.State.Unloaded = true
	V.State.Loaded = false

	for _, hook in ipairs(V.UnloadHooks) do
		pcall(hook)
	end
	V.UnloadHooks = {}

	if V.CloseAllPopups then
		V.CloseAllPopups()
	end

	for index = #V.Windows, 1, -1 do
		local window = V.Windows[index]
		pcall(function()
			window:Destroy()
		end)
		V.Windows[index] = nil
	end

	V.DisconnectAll()

	if V.AutoSaveConnection then
		pcall(function()
			V.AutoSaveConnection:Disconnect()
		end)
		V.AutoSaveConnection = nil
	end

	pcall(function()
		V.SetBlur(false)
	end)

	V.DestroyRoot()

	for index = #V.ThemeObjects, 1, -1 do
		V.ThemeObjects[index] = nil
	end
	for index = #V.ThemeHooks, 1, -1 do
		V.ThemeHooks[index] = nil
	end
	for index = #V.Registry, 1, -1 do
		V.Registry[index] = nil
	end
	for index = #V.SearchIndex, 1, -1 do
		V.SearchIndex[index] = nil
	end
	for index = #V.Keybinds, 1, -1 do
		V.Keybinds[index] = nil
	end
	for flag in pairs(V.Flags) do
		V.Flags[flag] = nil
	end
	for flag in pairs(V.FlagOwner) do
		V.FlagOwner[flag] = nil
	end

	V.State.KeybindListVisible = false
	V.State.WatermarkVisible = false
	V.State.BlurEnabled = false
	V.ListeningKeybind = nil
	V.TooltipFollowerInstalled = false
	V.Splash.Active = false
	V.Splash.Waiting = {}
	V.Splash.Frame = nil
	V.Splash.Finish = nil

	if V.Loading.Active then
		V.Loading.Active:Destroy()
		V.Loading.Active = nil
	end

	if getgenv then
		pcall(function()
			if getgenv().Voodoo == Library then
				getgenv().Voodoo = nil
			end
		end)
	end
	if _G then
		pcall(function()
			if _G.Voodoo == Library then
				_G.Voodoo = nil
			end
		end)
	end

	return true
end

function Library:Unload()
	return V.Unload()
end

function Library:Destroy()
	return V.Unload()
end

-- ── aliases used by older Voodoo-style scripts ─────────────────────────────

Library.Create = Library.Window
Library.new = Library.Window
Library.NotifyUser = Library.Notify

-- Expose internals for advanced scripts (drawing modules, custom elements).
Library.Internal = V
Library.Util = V.Util
Library.Services = V.Services
Library.Connect = V.Connect
Library.UnloadHook = Library.OnUnload

-- Version + author fields are also available on the library table.
Library.__index = Library

-- Announce on load.
V.State.Loaded = true

if V.Services.UserInputService then
	pcall(function()
		V.Services.UserInputService.MouseIconEnabled = true
	end)
end

-- Surface callback errors as a notification instead of only a console warning.
V.CallbackErrorHandler = function(err, element)
	if V.Notify and not V.State.Unloaded then
		pcall(V.Notify, {
			Title = "Callback error",
			Content = tostring(err),
			Type = "Error",
			Duration = 6,
		})
	end
end

-- Every element factory now captures the connections it creates, so a
-- destroyed element disconnects its own listeners instead of relying on unload.
for name, factory in pairs(V.Elements) do
	if type(factory) == "function" then
		V.Elements[name] = V.CaptureFactory(factory)
	end
end

-- Registers the library globally so other scripts can cooperate with it.
if getgenv then
	pcall(function()
		getgenv().Voodoo = Library
	end)
end
if _G then
	pcall(function()
		_G.Voodoo = Library
	end)
end

return Library
