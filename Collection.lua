-- OneCast collection: which fish you've caught, on which characters, how many, and where.
-- Shared by every character on the account (OneCastDB.collection). Each character's own
-- stats (OneCastCharDB, kept by Stats.lua) are the source of truth: at login and after
-- every catch they are copied in here under that character's name, so catches made
-- before the collection existed count too, and nothing is ever counted twice.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Collection = {}
ns.Collection = Collection

local function Store()
	ns.db.collection = ns.db.collection or { chars = {}, items = {} }
	return ns.db.collection
end

-- Who a character is. Its GUID ("Player-<server>-<id>") never changes; the realm's name doesn't
-- do: Forever's realm functions have given "" at some logins and the name at others (24 November
-- 2026), which saved one character as "Platinum-" and "Platinum-CAMWOWEU5Realm4PvP", listed and
-- counted twice. So entries are matched by GUID, and the key is fixed for the session.
local function Realm()
	local realm = GetNormalizedRealmName and GetNormalizedRealmName()
	if not realm or realm == "" then
		realm = GetRealmName and GetRealmName()
	end
	return (realm or ""):gsub("[%s%-]", "")
end

-- This character's name as the game shows it: Forever's characters have surnames, which its
-- UnitFullName gives where retail's gives the realm ("Platinum", "Andy").
local function FullName()
	local name = UnitName("player") or "?"
	local second = UnitFullName and select(2, UnitFullName("player"))
	if type(second) == "string" and second ~= "" and second:gsub("[%s%-]", "") ~= Realm() then
		return name .. " " .. second
	end
	return name
end

local function Server(guid)
	return guid and guid:match("^Player%-(%d+)%-")
end

-- This character's key, fixed for the session once the collection has it (SyncCharacter).
local sessionKey
local function CharKey()
	return sessionKey or ((UnitName("player") or "?") .. "-" .. Realm())
end

-- Other entries for this character: its name, and its GUID or none (saved before GUIDs were).
-- Their catches are only an older copy of this character's own stats, which SyncCharacter copies
-- in again, so they can go. A same-named character elsewhere with its own GUID stays; one saved
-- before GUIDs comes back with its next login.
local function DropStrayKeys(key, name, guid)
	local store = Store()
	local function Stray(other)
		if other == key or other:match("^(.-)%-") ~= name then
			return false
		end
		local who = store.chars[other]
		return not (who and who.guid) or who.guid == guid
	end
	local drop = {}
	for other in pairs(store.chars) do
		drop[other] = Stray(other) or nil
	end
	for _, entry in pairs(store.items) do
		for other in pairs(entry.byChar) do
			if drop[other] == nil and Stray(other) then
				drop[other] = true
			end
		end
	end
	if not next(drop) then
		return
	end
	for other in pairs(drop) do
		store.chars[other] = nil
	end
	for _, entry in pairs(store.items) do
		for other in pairs(drop) do
			entry.byChar[other] = nil
		end
		if entry.firstChar and drop[entry.firstChar] then
			entry.firstChar = key
		end
	end
end

-- A fish is one of the known fish (FishData.lua), or any "Meat" trade good you fish up
-- that isn't in that list yet: new Forever fish join the book as you catch them.
local function IsMeat(itemID)
	local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
	return classID == Enum.ItemClass.Tradegoods and subclassID == 8
end

function Collection.IsFish(itemID)
	return (ns.FISH_BY_ID and ns.FISH_BY_ID[itemID] ~= nil) or IsMeat(itemID)
end

local function Entry(itemID)
	local items = Store().items
	items[itemID] = items[itemID] or { byChar = {} }
	return items[itemID]
end

-- Copy this character's catches of `itemID` from its stats into the shared collection.
local function SyncItem(itemID, key, charDB)
	local item = charDB.lifetime.items[itemID]
	if not item then
		return
	end
	local entry = Entry(itemID)
	entry.name = entry.name or item.name
	entry.icon = entry.icon or item.icon
	entry.quality = entry.quality or item.quality
	-- hours[h + 1]: catches at realm hour h, logged from 0.3.0 on.
	local mine = { count = item.count, zones = {}, hours = item.hours }
	for zone, totals in pairs(charDB.zoneStats or {}) do
		local here = totals.items[itemID]
		if here and here.count > 0 then
			mine.zones[zone] = here.count
		end
	end
	entry.byChar[key] = mine
end

function Collection.SyncCharacter()
	local charDB = OneCastCharDB
	if not ns.db or not charDB or not charDB.lifetime then
		return
	end
	local name, guid = UnitName("player"), UnitGUID and UnitGUID("player")
	charDB.realm = nil -- a realm kept by a 1.2.1 test build, which was really the surname
	sessionKey = nil
	local key = CharKey()
	sessionKey = key
	local store = Store()
	DropStrayKeys(key, name, guid)
	store.chars[key] = { class = select(2, UnitClass("player")), name = name, full = FullName(), guid = guid }
	for itemID in pairs(charDB.lifetime.items) do
		if Collection.IsFish(itemID) then
			SyncItem(itemID, key, charDB)
		end
	end
end

-- Starting over: a character whose saved variables were copied from another's (its WTF folder)
-- brings the other's catches with it, and they'd count twice. Everything fished goes; settings
-- stay, and so do achievements, which belong to the account.
local FISHED = { "log", "lifetime", "session", "zoneStats", "history", "bests", "notable", "lastCaught", "skill",
	"lureRates", "containerLoot", "camp", "campDrops", "extravaganza", "journeyFinds", "newFinds", "cookRecipes",
	"messagesWhileFishing", "reportFindings", "reportID" }

-- This character out of the account's records, and a note for the next load to clear its own: the
-- pages hold on to those tables, so they go as OneCast loads, before anything reads them.
function Collection.StartOver()
	local key, guid, store = CharKey(), UnitGUID and UnitGUID("player"), Store()
	for itemID, entry in pairs(store.items) do
		entry.byChar[key] = nil
		if not next(entry.byChar) then
			store.items[itemID] = nil
		elseif entry.firstChar == key then
			entry.firstTime, entry.firstChar, entry.firstZone = nil, nil, nil
		end
	end
	store.chars[key] = nil
	local achievements = ns.db.achievements
	if achievements and achievements.chars and guid then
		achievements.chars[guid] = nil
	end
	if ns.db.diary and guid then
		ns.db.diary[guid] = nil
	end
	OneCastCharDB.startOver = true
end

function Collection.FinishStartOver()
	if not OneCastCharDB.startOver then
		return
	end
	for _, key in ipairs(FISHED) do
		OneCastCharDB[key] = nil
	end
	OneCastCharDB.startOver = nil
end

StaticPopupDialogs["ONECAST_START_OVER"] = ns.Retranslate({
	text = L["Clear %s's fishing history?\n\nIts catches, sessions and records go, here and in your collection's totals. Settings and earned achievements stay. This can't be undone, and reloads the game's interface."],
	button1 = L["Clear it"],
	button2 = CANCEL or "Cancel",
	OnAccept = function()
		Collection.StartOver()
		ReloadUI()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
})

Collection.testCards = 0 -- catches left that show the new catch card anyway (test mode)

-- Called by Stats.lua after a catch is counted. Returns how many fish were new.
function Collection.OnCatch(loot, zone)
	if not ns.db or not OneCastCharDB then
		return 0
	end
	local key = CharKey()
	local newFish = {}
	for _, l in ipairs(loot) do
		if Collection.IsFish(l.id) then
			local entry = Entry(l.id)
			-- New only if no character has it yet, including catches from before the book.
			if not next(entry.byChar) then
				entry.firstTime = GetServerTime()
				entry.firstChar = key
				entry.firstZone = zone
				newFish[#newFish + 1] = l
			end
			SyncItem(l.id, key, OneCastCharDB)
		end
	end
	if not (ns.db and ns.db.newCatchMessage == false) then
		for _, l in ipairs(newFish) do
			ns.Print(L["new for your collection: "] .. (l.link or l.name or "?") .. "!")
		end
	end
	-- And on screen for each, as "Show new catches as" says.
	if ns.Mini and ns.Mini.NewCatchAlert then
		-- Two new at once (Luremaster's extra fish): each card counts up to itself, 11 then 12.
		local caught, total = Collection.Progress()
		for i, l in ipairs(newFish) do
			ns.Mini.NewCatchAlert(l, nil, { caught - (#newFish - i), total })
		end
		-- Test mode (/onecast newcard test): a card for a catch that isn't new, the collection
		-- and chat left as they are.
		if Collection.testCards > 0 and #newFish == 0 then
			for _, l in ipairs(loot) do
				if Collection.IsFish(l.id) then
					Collection.testCards = Collection.testCards - 1
					ns.Mini.NewCatchAlert(l, true)
					break
				end
			end
		end
	end
	if ns.Book and ns.Book.RefreshIfShown then
		ns.Book.RefreshIfShown()
	end
	return #newFish
end

-- Everything known about one fish across the account:
-- { total, chars = { { key, name, class, count }, ... } most first, zones = { [zone] = n },
--   hours = { [h + 1] = catches at realm hour h }, first = { time, char, zone } or nil }
function Collection.Get(itemID)
	local entry = Store().items[itemID]
	local info = { total = 0, chars = {}, zones = {}, hours = {} }
	if not entry then
		return info
	end
	local chars = Store().chars
	for key, mine in pairs(entry.byChar) do
		if mine.count > 0 then
			info.total = info.total + mine.count
			local who = chars[key] or {}
			info.chars[#info.chars + 1] = { key = key, name = who.full or who.name or key, class = who.class, guid = who.guid, count = mine.count }
			for zone, n in pairs(mine.zones) do
				info.zones[zone] = (info.zones[zone] or 0) + n
			end
			for h, n in pairs(mine.hours or {}) do
				info.hours[h] = (info.hours[h] or 0) + n
			end
		end
	end
	table.sort(info.chars, function(a, b)
		return a.count > b.count
	end)
	if entry.firstTime then
		info.first = { time = entry.firstTime, char = chars[entry.firstChar] and (chars[entry.firstChar].full or chars[entry.firstChar].name)
			or entry.firstChar, zone = entry.firstZone }
	end
	return info
end

-- How many of it all your characters have caught from realm hour `from` to the end of `to`.
function Collection.CaughtAt(itemID, from, to)
	local entry, n = Store().items[itemID], 0
	for _, mine in pairs(entry and entry.byChar or {}) do
		for h = from + 1, mine.hours and to + 1 or 0 do
			n = n + (mine.hours[h] or 0)
		end
	end
	return n
end

-- How many all your characters have caught: Get's total without building the rest.
function Collection.Total(itemID)
	local entry, total = Store().items[itemID], 0
	for _, mine in pairs(entry and entry.byChar or {}) do
		total = total + mine.count
	end
	return total
end

-- Any character has caught it: Get's answer without building the rest, for lists of every fish.
function Collection.HasCaught(itemID)
	local entry = Store().items[itemID]
	if entry then
		for _, mine in pairs(entry.byChar) do
			if mine.count > 0 then
				return true
			end
		end
	end
	return false
end

-- Any character has caught it in `zone`: Get's answer for one zone, without adding up the rest.
function Collection.CaughtIn(itemID, zone)
	local entry = Store().items[itemID]
	if entry then
		for _, mine in pairs(entry.byChar) do
			if mine.count > 0 and mine.zones[zone] then
				return true
			end
		end
	end
	return false
end

-- Fish caught that aren't in FishData.lua, as { id, name, icon, quality } entries.
function Collection.Discovered()
	local list = {}
	for itemID, entry in pairs(Store().items) do
		if not (ns.FISH_BY_ID and ns.FISH_BY_ID[itemID]) and next(entry.byChar) then
			list[#list + 1] = { id = itemID, name = entry.name, icon = entry.icon, quality = entry.quality, discovered = true }
		end
	end
	return list
end

-- Fish collected and fish in the book, counting discovered ones.
function Collection.Progress()
	local caught, total = 0, 0
	for _, fish in ipairs(ns.FISH) do
		total = total + 1
		if Collection.HasCaught(fish.id) then
			caught = caught + 1
		end
	end
	local found = #Collection.Discovered()
	return caught + found, total + found
end

-- Every zone any character has caught a fish in.
function Collection.CaughtZones()
	local zones = {}
	for _, entry in pairs(Store().items) do
		for _, mine in pairs(entry.byChar) do
			for zone in pairs(mine.zones) do
				zones[zone] = true
			end
		end
	end
	return zones
end

-- Item tooltips anywhere (bags, chat links, the auction house): which of your characters caught
-- it, for anything in the collection. Account-wide, from the same record as the book.
local MAX_NAMES = 3

-- A character as Baganator shows one: its class icon, then its name in its class colour, with
-- its realm only if that's not the realm you're on.
local function CharLabel(char)
	local class = char.class
	local icon = ""
	local atlas = class and ("classicon-" .. class:lower())
	if atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) and CreateAtlasMarkup then
		icon = CreateAtlasMarkup(atlas, 12, 12) .. " "
	end
	local name = char.name or char.key or "?"
	-- The realm only for a character on another server: by GUID where both have one.
	local realm = char.key and char.key:match("%-(.+)$")
	local theirs, mine = Server(char.guid), Server(UnitGUID and UnitGUID("player"))
	if realm and theirs and mine and theirs ~= mine then
		name = name .. "-" .. realm
	end
	local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if color then
		name = string.format(L["|cff%02x%02x%02x%s|r"], math.floor(color.r * 255 + 0.5), math.floor(color.g * 255 + 0.5),
			math.floor(color.b * 255 + 0.5), name)
	end
	return icon .. name
end
local function AddCaughtLine(tooltip, data)
	if not (ns.db and ns.db.catchTooltip) or not data then
		return
	end
	-- The main tooltip and a chat link's, as Blizzard's own hooks do: not the comparison ones.
	if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then
		return
	end
	local itemID = data.id
	if type(itemID) ~= "number" or ns.Secret(itemID) then
		return
	end
	if not (ns.FISH_BY_ID and ns.FISH_BY_ID[itemID]) and not Store().items[itemID] then
		return
	end
	-- Laid out like other addons' tooltip blocks: a header, then gold labels and white values.
	local rarity = ns.Rarity and ns.Rarity(itemID)
	local info = Collection.Get(itemID)
	local collected = ns.FISH_BY_ID and ns.FISH_BY_ID[itemID]
	if not rarity and info.total == 0 and not collected then
		return
	end
	local GOLD_R, GOLD_G, GOLD_B = 1, 0.82, 0
	tooltip:AddDoubleLine(L["OneCast"], rarity and (ns.RARITY_COLOR[rarity.key] .. L[rarity.label] .. "|r") or "",
		0.44, 0.84, 1, 1, 1, 1)
	if rarity then
		-- How rare it is, from Classic's loot tables, and where it's likeliest.
		tooltip:AddDoubleLine(L["Odds (Classic)"], rarity.pct >= 50 and math.floor(rarity.pct + 0.5) .. "%" or ns.OneIn(rarity.pct) .. L[" catches"], GOLD_R, GOLD_G, GOLD_B, 1, 1, 1)
		local where = rarity.where .. (rarity.others > 0 and string.format(L[" +%d more"], rarity.others) or "")
		tooltip:AddDoubleLine(L["Best in"], where, GOLD_R, GOLD_G, GOLD_B, 1, 1, 1)
	end
	-- One that keeps hours: how it bites now.
	if ns.Biting then
		local text, color = ns.Biting.ShortText(itemID)
		if text then
			tooltip:AddDoubleLine(L["Right now"], text, GOLD_R, GOLD_G, GOLD_B, color[1], color[2], color[3])
		end
	end
	-- Catch to cook to sell: its best Cooking use against selling it raw.
	-- Green when cooking pays more than selling raw.
	local cooked, worth, better = nil, nil, false
	if ns.Cooking then
		cooked, worth, better = ns.Cooking.TipLine(itemID)
	end
	if cooked then
		if better then
			tooltip:AddDoubleLine(cooked, worth, 0.12, 1, 0, 1, 1, 1)
		else
			tooltip:AddDoubleLine(cooked, worth, GOLD_R, GOLD_G, GOLD_B, 1, 1, 1)
		end
	end
	-- How many you've caught. By more than one of your characters, or another one: which, as Baganator lists
	-- where items are, with its class icon, in its class colour.
	if info.total == 0 then
		if collected then
			tooltip:AddLine(L["Not caught yet"], 0.12, 1, 0)
		end
		return
	elseif #info.chars == 1 then
		local mine = info.chars[1].key == CharKey()
		tooltip:AddDoubleLine(mine and L["Caught"] or L["Caught by"], (mine and "" or CharLabel(info.chars[1]) .. "  ") .. info.total,
			GOLD_R, GOLD_G, GOLD_B, 1, 1, 1)
		return
	end
	tooltip:AddDoubleLine(L["Caught by"], tostring(info.total), GOLD_R, GOLD_G, GOLD_B, 1, 1, 1)
	for i, char in ipairs(info.chars) do
		if i > MAX_NAMES then
			tooltip:AddDoubleLine(string.format(L["and %d more"], #info.chars - MAX_NAMES), " ", 0.7, 0.7, 0.7)
			break
		end
		tooltip:AddDoubleLine(CharLabel(char), tostring(char.count), 1, 1, 1, 1, 1, 1)
	end
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, AddCaughtLine)
end
Collection.AddCaughtLine = AddCaughtLine

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
	Collection.SyncCharacter()
end)
