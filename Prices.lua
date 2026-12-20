-- OneCast auction prices via Auctionator: "scan now" hands every item this character has
-- caught to Auctionator's own search (Auctionator.API.v1.MultiSearchExact), which runs in
-- its Shopping tab and stores the prices in its database. The stats window then reads
-- them back with GetAuctionPriceByItemID, and refreshes when Auctionator's data changes.
-- The search needs the auction house open and is started by a click (the stats window
-- button, or /onecast scan).

local ADDON, ns = ...
local L = ns.L -- translations (Locale.lua)

local Prices = {}
ns.Prices = Prices

local auctionOpen = false
local registered = false

local function API()
	return Auctionator and Auctionator.API and Auctionator.API.v1
end

function Prices.CanScan()
	local api = API()
	return api ~= nil and (api.MultiSearchExact or api.MultiSearch) ~= nil
end

-- Naowh Forever scans the auction house itself.
function Prices.NaowhScans()
	return type(_G.NaowhForever) == "table" and type(_G.NaowhForever.AuctionPrice) == "function"
end

-- When Auctionator last scanned the whole auction house (server time), read from what it saves: it has
-- three kinds of full scan, each with its own note. Nil if it never has. The second value: whether
-- Auctionator is where prices come from at all, as the other price addons don't say how old theirs are.
Prices.OLD_DAYS = 3 -- old enough to say so
function Prices.LastScan()
	local sources = ns.Stats.PriceSources()
	local choice = ns.db and ns.db.auctionSource or "auto"
	local first = sources[1]
	for _, source in ipairs(sources) do
		if source.key == choice then
			first = source
		end
	end
	if not first or first.key ~= "auctionator" then
		return nil, false
	end
	local saved = type(AUCTIONATOR_SAVEDVARS) == "table" and AUCTIONATOR_SAVEDVARS or {}
	local last
	for _, key in ipairs({ "TimeOfLastBrowseScan", "TimeOfLastReplicateScan", "TimeOfLastGetAllScan" }) do
		if type(saved[key]) == "number" and (not last or saved[key] > last) then
			last = saved[key]
		end
	end
	return last, true
end

-- Whether it's time to scan again, and how many days it's been (nil if never).
function Prices.NeedsScan()
	local last, known = Prices.LastScan()
	if not known then
		return false
	end
	local days = last and math.floor((GetServerTime() - last) / 86400)
	return not days or days >= Prices.OLD_DAYS, days
end

-- How old the auction prices are, in words (orange once they're due a scan), and whether they are. Nil
-- where it can't be known.
function Prices.AgeText()
	local last, known = Prices.LastScan()
	if not known then
		return nil, false
	elseif not last then
		return "|cffff8040" .. L["Auction house never scanned"] .. "|r", true
	end
	local old = Prices.NeedsScan()
	return string.format(old and "|cffff8040" .. L["Auction prices: %s. Time to scan again"] .. "|r"
		or "|cff9d9d9d" .. L["Auction prices: %s"] .. "|r", ns.Stats.Since(last)), old
end

-- At the auction house, once a session, if the prices are old. A few seconds in, as Auctionator may be
-- set to scan by itself.
local reminded = false
local function Remind()
	if reminded or not auctionOpen or not (ns.db and ns.db.scanReminder) then
		return
	end
	local old, days = Prices.NeedsScan()
	if old then
		reminded = true
		ns.Print(days and string.format(L["your auction prices are %d days old. A full scan in Auctionator, on its own tab here, updates them."], days)
			or L["Auctionator has never scanned this auction house. A full scan, on its own tab here, gives OneCast prices for everything."])
	end
end

-- The prices, or where they come from, changed: everything worked out from them, again.
function Prices.Changed()
	if ns.Cooking then
		ns.Cooking.PricesChanged()
	end
	if ns.Stats and ns.Stats.RefreshIfShown then
		ns.Stats.RefreshIfShown()
	end
	if ns.Plan then
		ns.Plan.Refresh()
	end
end

function Prices.IsAuctionOpen()
	return auctionOpen
end

-- Every item this character has ever caught, by name, and what trunks and pools hold, for the Plan page.
local function CaughtItemNames()
	local names, seen = {}, {}
	local life = OneCastCharDB and OneCastCharDB.lifetime
	if life then
		for id, item in pairs(life.items) do
			local name = item.name or C_Item.GetItemNameByID(id)
			if name and not seen[id] then
				seen[id] = true
				names[#names + 1] = name
			end
		end
	end
	local function Add(id)
		if seen[id] then
			return
		end
		local name = C_Item.GetItemNameByID(id)
		if not name then
			ns.ItemName(id) -- asks the game for it, for next time
		else
			seen[id] = true
			names[#names + 1] = name
		end
	end
	for _, loot in pairs(ns.TRUNK_LOOT) do
		for _, entry in ipairs(loot) do
			Add(entry[1])
		end
	end
	for _, loot in pairs(ns.POOL_LOOT) do
		for _, entry in ipairs(loot) do
			for _, id in ipairs(entry.ids or { entry[1] }) do
				if not ns.TRUNK_LOOT[id] then
					Add(id)
				end
			end
		end
	end
	table.sort(names)
	return names
end

function Prices.Scan()
	if not Prices.CanScan() then
		if Prices.NaowhScans() then
			ns.Print(L["Naowh Forever scans the auction house itself: open it and its prices update."])
		elseif ns.Stats and ns.Stats.ProfiteerPrices and ns.Stats.ProfiteerPrices() then
			ns.Print(L["Forever Profiteer keeps its own prices, from its desktop app and its scans: there's nothing to scan here."])
		else
			ns.Print(L["scanning needs Auctionator installed."])
		end
		return
	end
	if not auctionOpen then
		ns.Print(L["open the auction house first, then scan."])
		return
	end
	local names = CaughtItemNames()
	if #names == 0 then
		ns.Print(L["nothing caught yet to price."])
		return
	end
	local api = API()
	local search = api.MultiSearchExact or api.MultiSearch
	local ok, err = pcall(search, ADDON, names)
	if ok then
		ns.Print(string.format(L["Auctionator is searching %d items. Prices update as it finishes."], #names))
	else
		ns.Print(L["Auctionator search failed: "] .. tostring(err))
	end
end

-- Redraw the stats window whenever Auctionator's price database changes.
local naowhHooked = false
local function RegisterForUpdates()
	-- Naowh Forever says when its prices change through its own namespace.
	local naowh = _G.NaowhForever
	if not naowhHooked and type(naowh) == "table" and type(naowh.AuctionPricesChanged) == "function" then
		naowhHooked = true
		hooksecurefunc(naowh, "AuctionPricesChanged", Prices.Changed)
	end
	local api = API()
	if registered or not api or not api.RegisterForDBUpdate then
		return
	end
	registered = pcall(api.RegisterForDBUpdate, ADDON, Prices.Changed)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		RegisterForUpdates()
		return
	end
	auctionOpen = event == "AUCTION_HOUSE_SHOW"
	if auctionOpen then
		RegisterForUpdates()
		if Prices.CanScan() then
			CaughtItemNames() -- the names it hasn't loaded yet, ready for a scan
		end
		C_Timer.After(5, Remind)
	end
	if ns.Stats and ns.Stats.RefreshIfShown then
		ns.Stats.RefreshIfShown()
	end
end)
