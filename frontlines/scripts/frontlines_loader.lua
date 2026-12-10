--[[
	FRONTLINES LOADER  -  frontlines_loader.lua

	One paste. It downloads the Voodoo library, starts it, then downloads and
	runs the Voodo Frontlines hub.

		loadstring(game:HttpGet("https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/frontlines/scripts/frontlines_loader.lua"))()

	The library is this repo's own voodoo/scripts/Voodoo.lua. Every download is
tried twice per address: raw GitHub first, then the jsDelivr copy, then (for
the library) the VodoRobloxStuff copy, because raw caches for a few minutes
and is blocked on some networks.

	Knobs (set them before you run this):
		_G.FRONTLINES_NO_LOADER_CARD = true   -- no progress text at all
]]

local Config = {
	Hub = "https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/frontlines/scripts/frontlines_hub.lua",
	HubMirror = "https://cdn.jsdelivr.net/gh/WiZClientDev/WizInjector@main/frontlines/scripts/frontlines_hub.lua",
	Library = "https://raw.githubusercontent.com/WiZClientDev/WizInjector/main/voodoo/scripts/Voodoo.lua",
	LibraryMirror = "https://cdn.jsdelivr.net/gh/WiZClientDev/WizInjector@main/voodoo/scripts/Voodoo.lua",
	LibraryFallback = "https://raw.githubusercontent.com/WiZClientDev/VodoRobloxStuff/main/Voodoo/Voodoo.lua",
	Required = "1.10.0",
	Retries = 2,
	RetryDelay = 0.6,
}

local env = (type(getgenv) == "function" and getgenv()) or _G

local function httpGet(url)
	local attempts = {}
	attempts[#attempts + 1] = function()
		return game:HttpGet(url, true)
	end
	if type(request) == "function" then
		attempts[#attempts + 1] = function()
			return request({ Url = url, Method = "GET" }).Body
		end
	end
	if type(http_request) == "function" then
		attempts[#attempts + 1] = function()
			return http_request({ Url = url, Method = "GET" }).Body
		end
	end
	attempts[#attempts + 1] = function()
		return game:HttpGet(url)
	end
	local lastError
	for _, method in ipairs(attempts) do
		local ok, body = pcall(method)
		if ok and type(body) == "string" and #body > 1024 and body:sub(1, 1) ~= "<" then
			return body
		end
		lastError = ok and ("the answer was not a script: " .. tostring(body):sub(1, 40)) or body
	end
	return nil, lastError
end

-- A card, not a menu: it only has to show that something is happening and to
-- name the URL that failed.
local card, cardLabel
local function note(text)
	print("[frontlines] " .. tostring(text))
	if env.FRONTLINES_NO_LOADER_CARD then return end
	pcall(function()
		if not card or not card.Parent then
			card = Instance.new("ScreenGui")
			card.Name = "FrontlinesLoader"
			card.IgnoreGuiInset = true
			card.ResetOnSpawn = false
			card.DisplayOrder = 2147483647
			card.Parent = (type(gethui) == "function" and select(2, pcall(gethui))) or game:GetService("CoreGui")
			cardLabel = Instance.new("TextLabel")
			cardLabel.Size = UDim2.fromOffset(520, 64)
			cardLabel.Position = UDim2.new(0.5, -260, 0, 24)
			cardLabel.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
			cardLabel.BackgroundTransparency = 0.05
			cardLabel.BorderSizePixel = 0
			cardLabel.Font = Enum.Font.Gotham
			cardLabel.TextSize = 13
			cardLabel.TextWrapped = true
			cardLabel.TextColor3 = Color3.fromRGB(235, 235, 245)
			cardLabel.TextXAlignment = Enum.TextXAlignment.Left
			cardLabel.Parent = card
		end
		cardLabel.Text = "Voodo Frontlines\n" .. tostring(text)
	end)
end

local function closeCard()
	pcall(function()
		if card then card:Destroy() end
	end)
	card, cardLabel = nil, nil
end

local function fail(reason)
	note(tostring(reason))
	pcall(function()
		if not cardLabel then return end
		cardLabel.TextColor3 = Color3.fromRGB(255, 120, 120)
		cardLabel.Text = "Voodo Frontlines did not start.\n" .. tostring(reason)
			.. "\nOpen the URL in a browser to see the error, then run this again."
		task.delay(15, closeCard)
	end)
	if not cardLabel then
		pcall(function()
			warn("[frontlines] " .. tostring(reason))
		end)
	end
end

local function download(label, urls)
	local lastError
	for _, base in ipairs(urls) do
		for attempt = 1, Config.Retries do
			note("downloading " .. label .. (attempt > 1 and (" (try " .. attempt .. ")") or ""))
			local body, err = httpGet(base .. "?cb=" .. tostring(os.time()) .. tostring(attempt))
			if body then return body end
			lastError = err
			if attempt < Config.Retries then task.wait(Config.RetryDelay) end
		end
	end
	return nil, "could not download " .. label .. ": " .. tostring(lastError)
end

-- The library first: the hub reuses getgenv().Voodoo instead of downloading it
-- a second time.
if not (type(env.Voodoo) == "table" and tostring(env.Voodoo.Version) == Config.Required) then
	local source, err = download("the library", { Config.Library, Config.LibraryMirror, Config.LibraryFallback })
	if not source then
		fail(err)
		return
	end
	local chunk, compileError = loadstring(source)
	if not chunk then
		fail("the library did not compile: " .. tostring(compileError))
		return
	end
	note("starting the library")
	env.VoodooSkipLoader = true
	local ok, library = pcall(chunk)
	env.VoodooSkipLoader = nil
	if not ok or type(library) ~= "table" then
		fail("the library stopped while it started: " .. tostring(library))
		return
	end
	env.Voodoo = library
	if tostring(library.Version) ~= Config.Required then
		note("library " .. tostring(library.Version) .. ", the hub expects " .. Config.Required)
	end
end

local hubSource, hubError = download("the hub", { Config.Hub, Config.HubMirror })
if not hubSource then
	fail(hubError)
	return
end
local hubChunk, hubCompileError = loadstring(hubSource)
if not hubChunk then
	fail("the hub did not compile: " .. tostring(hubCompileError))
	return
end
note("opening the menu")
local ran, hubError2 = pcall(hubChunk)
if not ran then
	fail("the hub stopped: " .. tostring(hubError2))
	return
end
closeCard()
print("[frontlines] ready")
