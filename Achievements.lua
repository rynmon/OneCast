-- OneCast: Fishing achievements. Things to fish for once you've done the rest, for all your
-- characters together: each one a name, what to do, and one or more steps (100 catches, then
-- 1,000, and so on). What's already been counted counts: the first look marks it earned without
-- a card, and after that a step earned shows as a card and a line in chat.
--
-- OneCastDB.achievements = { seeded, earned = { [id] = { [step] = time, 0 if it was earned before
-- OneCast was counting } }, chars = { [GUID] = what that character brings (see Snapshot) } }.
-- What needs only the collection is read from there, which has every character already.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local A = {}
ns.Achievements = A

local HOUR = 3600
local GOLD = 10000

-- The sets: every one of these, caught by any character.
local RUMS = { 20709, 21114, 21151 }
local DAY_AND_NIGHT = { 13760, 13759 }
local THE_RING = { 8350 }
local CONTEST_RARES = {}
for _, rare in ipairs(ns.Extravaganza.RARE_ORDER) do
	CONTEST_RARES[#CONTEST_RARES + 1] = rare[1]
end
local BLOATED = {}
for _, fish in ipairs(ns.FISH) do
	if fish.cat == "bloated" then
		BLOATED[#BLOATED + 1] = fish.id
	end
end

-- The same for places, by the names the game gives them (ZoneNames.lua has done the zone tables').
local function Zones(names)
	local english = GetLocale() == "enUS" or GetLocale() == "enGB"
	for i, zone in ipairs(names) do
		local name = not english and C_Map.GetAreaInfo(ns.ZONE_AREA_IDS[zone])
		names[i] = name and name ~= "" and name or zone
	end
	return names
end
local CITIES = Zones({ "Stormwind City", "Ironforge", "Darnassus", "Orgrimmar", "Thunder Bluff", "Undercity" })
-- Forever's own, the ones players' reports have fished in.
local NEW_ZONES = Zones({ "Riverglades", "Zephras Isle", "City of Dalaran", "The Drowned City", "Excavation Site: Wetlands" })
local HARDEST = {}
for zone, skill in pairs(ns.ZONE_FISHING_SKILL) do
	if skill >= 425 then
		HARDEST[#HARDEST + 1] = zone
	end
end
table.sort(HARDEST)

-- `text` says what to do, with the step's number in it; `set` is a list to catch, all of it one
-- step; `places` a list of zones to catch something in, with steps. `one` says it for a step of just one. `show` writes the numbers (plain ones if not given). `item` gives the picture, or `icon`.
A.LIST = ns.Retranslate({
	{ key = "fishing", label = L["Fishing"],
		{ id = "catches", title = L["Tight lines"], text = L["Make %s catches."], steps = { 100, 1000, 5000, 10000 },
			icon = "Interface\\Icons\\INV_Misc_Fish_02" },
		{ id = "skill", title = L["Up the ranks"], text = L["Reach %s Fishing."], steps = { 75, 150, 225, 300 },
			icon = "Interface\\Icons\\Trade_Fishing" },
		{ id = "session", title = L["Just one more cast"], text = L["Make %s catches in one session."], steps = { 50, 150, 300 },
			icon = "Interface\\Icons\\INV_Misc_PocketWatch_01" },
		{ id = "time", title = L["Patience"], text = L["Spend %s fishing."], steps = { HOUR, 10 * HOUR, 50 * HOUR, 100 * HOUR },
			show = "hours", icon = "Interface\\Icons\\Spell_Nature_TimeStop" },
		{ id = "gold", title = L["Paid in fish"], text = L["Bring in %s in one session."], steps = { 5 * GOLD, 25 * GOLD, 100 * GOLD },
			show = "gold", icon = "Interface\\Icons\\INV_Misc_Coin_01" },
		{ id = "friend", title = L["Old friends"], text = L["Catch the same fish %s times."], steps = { 100, 500, 1000 },
			icon = "Interface\\Icons\\INV_Misc_Fish_21" },
		{ id = "night", title = L["Night shift"], text = L["Catch %s fish between midnight and 6:00, realm time."], steps = { 25, 100, 500 },
			icon = "Interface\\Icons\\Spell_Arcane_StarFire" },
		{ id = "extra", title = L["Two for one"], text = L["Get %s extra fish from Luremaster."], steps = { 25, 100, 500 },
			item = 6529, icon = "Interface\\Icons\\INV_Misc_Orb_03" },
		{ id = "camp", title = L["Round the campfire"], text = L["Make %s catches with a camp's fishing buff on."], steps = { 10, 100 },
			icon = "Interface\\Icons\\Spell_Fire_Fire" },
	},
	{ key = "collection", label = L["Collection"],
		{ id = "variety", title = L["Filling the book"], text = L["Have %s different catches in your collection."], steps = { 10, 25, 50, 75 },
			icon = "Interface\\Icons\\INV_Misc_Book_09" },
		{ id = "trophies", title = L["This big, honest"], text = L["Catch %s different trophies, the fish named by their weight."], steps = { 1, 5, 10, 20 },
			one = L["Catch a trophy, one of the fish named by their weight."],
			item = 13917, icon = "Interface\\Icons\\INV_Misc_Fish_14" },
		{ id = "odds", title = L["Against the odds"], text = L["Catch %s different things that turn up less than once in 1,000 catches."], steps = { 1, 3, 10 },
			one = L["Catch something that turns up less than once in 1,000 catches."],
			item = 6360, icon = "Interface\\Icons\\INV_Misc_Fish_14" },
		{ id = "bloated", title = L["Fit to burst"], text = L["Catch all %s bloated fish."], set = BLOATED,
			item = 6645, icon = "Interface\\Icons\\INV_Misc_Fish_21" },
		{ id = "clock", title = L["Day and night"], text = L["Catch the salmon that likes the afternoon and the snapper that likes the small hours."], set = DAY_AND_NIGHT,
			item = 13760, icon = "Interface\\Icons\\INV_Misc_Fish_19" },
		{ id = "rum", title = L["Yo ho ho"], text = L["Fish up all %s of the Rumsey Rums."], set = RUMS,
			item = 21151, icon = "Interface\\Icons\\INV_Drink_04" },
		{ id = "ring", title = L["One ring"], text = L["Fish up The 1 Ring."], set = THE_RING,
			item = 8350, icon = "Interface\\Icons\\INV_Jewelry_Ring_03" },
	},
	{ key = "places", label = L["Places"],
		{ id = "zones", title = L["Well travelled"], text = L["Catch a fish in %s zones."], steps = { 5, 15, 30 },
			icon = "Interface\\Icons\\INV_Misc_Map_01" },
		{ id = "home", title = L["Home waters"], text = L["Make %s catches in one zone."], steps = { 250, 1000, 5000 },
			icon = "Interface\\Icons\\INV_Misc_Rune_01" },
		{ id = "cleared", title = L["Nothing left to find"], text = L["Catch all the everyday fish of %s zones: no trophies, treasure or rarities needed."],
			show = "left", steps = { 1, 5, 15 }, one = L["Catch all the everyday fish of a zone: no trophies, treasure or rarities needed."], icon = "Interface\\Icons\\INV_Misc_Spyglass_03" },
		{ id = "cities", title = L["City waters"], text = L["Catch something in %s capital cities."], steps = { 1, 3, 6 }, places = CITIES,
			one = L["Catch something in a capital city."], icon = "Interface\\Icons\\INV_Misc_Coin_05" },
		{ id = "newzones", title = L["Uncharted waters"], text = L["Catch something in %s zones that are new in Forever."], steps = { 1, 3 }, places = NEW_ZONES,
			one = L["Catch something in a zone that's new in Forever."], icon = "Interface\\Icons\\INV_Misc_Spyglass_01" },
		{ id = "hardest", title = L["In at the deep end"], text = L["Catch something in %s zones that need 425 Fishing."], steps = { 1, 3 }, places = HARDEST,
			one = L["Catch something in a zone that needs 425 Fishing."], icon = "Interface\\Icons\\Spell_Shadow_DemonBreath" },
	},
	{ key = "pools", label = L["Pools and treasure"],
		{ id = "pools", title = L["School's out"], text = L["Make %s catches from pools."], steps = { 25, 250, 1000 },
			icon = "Interface\\AddOns\\OneCast\\Media\\Pool" },
		{ id = "poolzones", title = L["Round the pools"], text = L["Catch from pools in %s zones."], steps = { 3, 8, 15 },
			icon = "Interface\\Icons\\INV_Misc_Spyglass_02" },
		{ id = "opened", title = L["What's in the box?"], text = L["Open %s things you fished up: trunks, crates, clams and the like."], steps = { 10, 50, 250 },
			item = 21228, icon = "Interface\\Icons\\INV_Box_01" },
		{ id = "finds", title = L["Finders keepers"], text = L["Find %s items of uncommon quality or better in what you open."], steps = { 5, 25, 100 },
			icon = "Interface\\Icons\\INV_Misc_Gem_Variety_01" },
	},
	{ key = "contest", label = L["Fishing Extravaganza"],
		{ id = "contests", title = L["On the starting line"], text = L["Catch something in %s Extravaganzas."], steps = { 1, 5 },
			one = L["Catch something in an Extravaganza."],
			icon = "Interface\\Icons\\INV_Misc_Fish_18" },
		{ id = "tasty", title = L["The full forty"], text = L["Catch %s Speckled Tastyfish in one Extravaganza."], steps = { 40 },
			item = 19807, icon = "Interface\\Icons\\INV_Misc_Fish_18" },
		{ id = "win", title = L["Master Angler"], text = L["Win the Extravaganza."], steps = { 1 },
			item = 19970, icon = "Interface\\Icons\\INV_Fishingpole_01" },
		{ id = "rares", title = L["Rare company"], text = L["Catch all %s of the Extravaganza's rare fish."], set = CONTEST_RARES,
			item = 19805, icon = "Interface\\Icons\\INV_Misc_Fish_14" },
	},
})

for _, group in ipairs(A.LIST) do
	for _, a in ipairs(group) do
		a.steps = a.steps or { #a.set }
	end
end

-- Counting --------------------------------------------------------------------------------

local function Store()
	local db = ns.db
	if not db then
		return nil
	end
	db.achievements = db.achievements or { earned = {}, chars = {} }
	return db.achievements
end

local function Sum(counts)
	local n = 0
	for _, count in pairs(counts or {}) do
		n = n + count
	end
	return n
end

-- What this character brings, kept for when you're on another. `session` and `gold` are the best
-- there's been, since a session's numbers go when the next one starts.
local function Snapshot(store)
	local charDB = OneCastCharDB
	local key = UnitGUID and UnitGUID("player")
	if not key or not (charDB and charDB.lifetime) then
		return
	end
	local life, old = charDB.lifetime, store.chars[key] or {}
	local me = { catches = life.catches or 0, time = life.activeTime or 0, opened = Sum(life.opened),
		extra = life.luremaster and life.luremaster.extra or 0,
		pools = life.ways and life.ways.pools and life.ways.pools.catches or 0,
		skill = math.max(old.skill or 0, charDB.skill and charDB.skill.rank or 0),
		session = math.max(old.session or 0, charDB.session and charDB.session.catches or 0),
		gold = old.gold or 0, finds = 0, camp = 0, contests = 0, tasty = 0, win = 0, zones = {}, poolzones = {} }
	for _, s in ipairs(charDB.history or {}) do
		me.session = math.max(me.session, s.catches or 0)
	end
	for _, kind in ipairs({ "vendor", "auction" }) do
		local best = charDB.bests and charDB.bests[kind]
		me.gold = math.max(me.gold, best and best.value or 0)
	end
	for _, found in pairs(life.contents or {}) do
		if (found.quality or 0) >= 2 then
			me.finds = me.finds + found.count
		end
	end
	for _, record in pairs(charDB.camp or {}) do
		me.camp = me.camp + (type(record) == "table" and record.catches or 0)
	end
	for zone, totals in pairs(charDB.zoneStats or {}) do
		if (totals.catches or 0) > 0 then
			me.zones[zone] = totals.catches
		end
		if totals.ways and totals.ways.pools and totals.ways.pools.catches > 0 then
			me.poolzones[zone] = true
		end
	end
	local contests = { ns.Extravaganza.Current() }
	for _, c in ipairs(ns.Extravaganza.History()) do
		if c ~= contests[1] then
			contests[#contests + 1] = c
		end
	end
	for _, c in ipairs(contests) do
		me.contests = me.contests + ((c.catches or 0) > 0 and 1 or 0)
		me.tasty = math.max(me.tasty, c.caught or 0)
		me.win = me.win + (c.won and 1 or 0)
	end
	-- Only the last dozen contests are kept, so these never go down.
	for _, what in ipairs({ "contests", "tasty", "win" }) do
		me[what] = math.max(me[what], old[what] or 0)
	end
	store.chars[key] = me
end

-- Each zone's everyday fish, from the collection's own list: { [zone] = { itemID, ... } }.
local everyday
local function EverydayFish()
	if not everyday then
		everyday = {}
		for _, fish in ipairs(ns.FISH) do
			if fish.cat == "fish" then
				local seen = {}
				local function Add(zone)
					if not seen[zone] then
						seen[zone] = true
						everyday[zone] = everyday[zone] or {}
						table.insert(everyday[zone], fish.id)
					end
				end
				for _, zone in ipairs(fish.zones or {}) do
					Add(zone)
				end
				for _, more in ipairs(fish.more or {}) do
					Add(more[1])
				end
			end
		end
	end
	return everyday
end

local FEW = 3 -- a zone with fewer everyday fish than this is done too easily to count
local ADD = { "catches", "time", "opened", "extra", "pools", "finds", "camp", "contests", "win" } -- every character's, together
local BEST = { "skill", "session", "gold", "tasty" }                                             -- the best any one has done

-- How far each achievement has come: { [id] = number }.
local function Progress()
	local v = {}
	local zones, poolZones = {}, {}
	for _, what in ipairs(ADD) do
		v[what] = 0
	end
	for _, what in ipairs(BEST) do
		v[what] = 0
	end
	for _, them in pairs(Store().chars) do
		for _, what in ipairs(ADD) do
			v[what] = v[what] + (them[what] or 0)
		end
		for _, what in ipairs(BEST) do
			v[what] = math.max(v[what], them[what] or 0)
		end
		for zone, n in pairs(them.zones or {}) do
			zones[zone] = (zones[zone] or 0) + n
		end
		for zone in pairs(them.poolzones or {}) do
			poolZones[zone] = true
		end
	end
	v.poolzones, v.home = 0, 0
	for _ in pairs(poolZones) do
		v.poolzones = v.poolzones + 1
	end
	for _, n in pairs(zones) do
		v.home = math.max(v.home, n)
	end

	-- From the collection: what's been caught, where and at what hour.
	v.variety, v.trophies, v.odds, v.friend, v.night, v.zones, v.cleared = 0, 0, 0, 0, 0, 0, 0
	local caught = {}
	for itemID, entry in pairs(ns.db.collection and ns.db.collection.items or {}) do
		local fish = ns.FISH_BY_ID[itemID]
		local treasure = fish and fish.cat == "treasure"
		local total = 0
		for _, mine in pairs(entry.byChar) do
			total = total + mine.count
			for hour = 1, treasure and 0 or 6 do -- midnight to 5:59
				v.night = v.night + (mine.hours and mine.hours[hour] or 0)
			end
		end
		if total > 0 then
			caught[itemID] = true
			v.variety = v.variety + 1
			if not treasure then
				v.friend = math.max(v.friend, total)
			end
			if fish and fish.cat == "trophy" and not fish.event then
				v.trophies = v.trophies + 1
			end
			local rarity = ns.Rarity(itemID)
			if rarity and rarity.key == "veryrare" then
				v.odds = v.odds + 1
			end
		end
	end
	v.caughtIn = ns.Collection.CaughtZones()
	for _ in pairs(v.caughtIn) do
		v.zones = v.zones + 1
	end
	for zone in pairs(zones) do -- treasure and junk too, for the achievements about places
		v.caughtIn[zone] = true
	end
	for _, list in pairs(EverydayFish()) do
		local all = #list >= FEW
		for _, id in ipairs(list) do
			if not caught[id] then
				all = false
				break
			end
		end
		if all then
			v.cleared = v.cleared + 1
		end
	end
	for _, group in ipairs(A.LIST) do
		for _, a in ipairs(group) do
			if a.set then
				v[a.id] = 0
				for _, id in ipairs(a.set) do
					v[a.id] = v[a.id] + (caught[id] and 1 or 0)
				end
			elseif a.places then
				v[a.id] = 0
				for _, zone in ipairs(a.places) do
					v[a.id] = v[a.id] + (v.caughtIn[zone] and 1 or 0)
				end
			end
		end
	end
	return v
end

-- Words -----------------------------------------------------------------------------------

local function Number(a, n)
	if a.show == "gold" then
		return ns.Stats.ShortGold(n)
	elseif a.show == "hours" and n > 0 and n < HOUR then
		return ns.Stats.FormatDuration(n)
	elseif a.show == "hours" then
		n = math.floor(n / HOUR)
		return string.format(n == 1 and L["%d hour"] or L["%d hours"], n)
	end
	return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

-- What a step asks for. (A few have no number in them, which string.format doesn't mind.)
local function Task(a, step)
	return ns.Clock(string.format(a.steps[step] == 1 and a.one or a.text, Number(a, a.steps[step])))
end

local function Icon(a)
	return a.item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(a.item) or a.icon
end

-- Earning ---------------------------------------------------------------------------------

local page
local values = {} -- how far each has come, from the last count (and values.caughtIn, the zones)

-- The step being worked on, or nil with all of them earned; and how many are.
local function Next(a)
	local mine = Store().earned[a.id] or {}
	local done, next = 0, nil
	for step in ipairs(a.steps) do
		if mine[step] then
			done = done + 1
		elseif not next then
			next = step
		end
	end
	return next, done
end

local function Announce(a, step)
	local task = Task(a, step)
	ns.Print(string.format(L["achievement earned: |cffffd100%s|r. %s"], a.title, task))
	if ns.Mini and ns.Mini.AchievementCard then
		ns.Mini.AchievementCard({ title = a.title, text = task, icon = Icon(a), step = step, steps = #a.steps })
	end
end

-- Count everything again and mark what's been reached. `quiet` at login: anything new then was
-- earned before OneCast was counting (or on an older version), so it's only added up in chat.
function A.Check(quiet)
	local store = Store()
	if not store then
		return
	end
	Snapshot(store)
	values = Progress()
	quiet = quiet or not store.seeded
	local alerts = ns.db.achievementAlerts ~= false
	local new = 0
	for _, group in ipairs(A.LIST) do
		for _, a in ipairs(group) do
			local reached
			for step, need in ipairs(a.steps) do
				if values[a.id] >= need and not (store.earned[a.id] and store.earned[a.id][step]) then
					store.earned[a.id] = store.earned[a.id] or {}
					store.earned[a.id][step] = quiet and 0 or GetServerTime()
					reached = step
					new = new + 1
				end
			end
			if reached and not quiet and alerts then
				Announce(a, reached) -- two steps at once: the higher
			end
		end
	end
	if not store.seeded and new > 0 and alerts then
		ns.Print(string.format(L["new: fishing achievements. Already earned from your fishing so far: %d. See them with /onecast achievements"], new))
	end
	store.seeded = true
	if page and page:IsShown() then
		A.Paint()
	end
end

-- After a catch, or something opened: once, a moment later, when everything's been counted (and
-- the catch's own card has had the first word).
local waiting = false
function A.Later()
	if waiting then
		return
	end
	waiting = true
	C_Timer.After(1, function()
		waiting = false
		A.Check()
	end)
end

-- The page --------------------------------------------------------------------------------
-- The kinds on the left, with how many of each you've earned, and the chosen kind's on the
-- right. It opens on "Nearly there": what's closest, and what you earned last.

local WIDTH = ns.UI.PAGE_WIDTH
local LIST_WIDTH = 246
local ROW_HEIGHT = 30
local EDGE, GAP, HEADER = 10, 8, 24
local TOP = -GAP - HEADER - 4
local CARD_HEIGHT, BAR_WIDTH = 56, 150
local FIT, LATEST = 9, 3 -- cards that fit without scrolling, and how many of those "Latest" takes at most
local GREY = "|cff9d9d9d"
local chosen = "near"

-- "Earned", or the day if OneCast saw it.
local function EarnedText(time)
	return time and time > 0 and date("%d %b %Y", time) or L["Earned"]
end

-- The zones with the fewest everyday fish left to catch: { { zone, left = { itemID, ... } }, ... }.
local function Closest(most)
	local list = {}
	for zone, fish in pairs(EverydayFish()) do
		local left = {}
		for _, id in ipairs(fish) do
			if not ns.Collection.HasCaught(id) then
				left[#left + 1] = id
			end
		end
		if #fish >= FEW and #left > 0 then
			list[#list + 1] = { zone = zone, left = left }
		end
	end
	table.sort(list, function(x, y)
		if #x.left ~= #y.left then
			return #x.left < #y.left
		end
		return x.zone < y.zone
	end)
	for i = #list, most + 1, -1 do
		list[i] = nil
	end
	return list
end

local function Tooltip(self)
	local a = self.a
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(a.title, 1, 0.82, 0)
	local function Line(text, state, done)
		GameTooltip:AddDoubleLine(text, state, 1, 1, 1, done and 0.12 or 0.6, done and 1 or 0.6, done and 0 or 0.6)
	end
	if a.set then
		GameTooltip:AddLine(Task(a, 1), 1, 1, 1, true)
		for _, id in ipairs(a.set) do
			local fish = ns.FISH_BY_ID[id]
			local have = ns.Collection.HasCaught(id)
			Line(ns.ItemName(id, fish and fish.name), have and L["caught"] or L["not yet"], have)
		end
	else
		local mine = Store().earned[a.id] or {}
		for step in ipairs(a.steps) do
			Line(Number(a, a.steps[step]), mine[step] and EarnedText(mine[step]) or L["not yet"], mine[step])
		end
		if a.places then
			GameTooltip:AddLine(" ")
			for _, zone in ipairs(a.places) do
				local been = values.caughtIn and values.caughtIn[zone]
				Line(zone, been and L["caught"] or L["not yet"], been)
			end
		elseif a.show == "left" then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(L["Closest, and what's left to catch:"], 1, 0.82, 0)
			for _, near in ipairs(Closest(3)) do
				local names = {}
				for i, id in ipairs(near.left) do
					names[i] = ns.ItemName(id, ns.FISH_BY_ID[id].name)
				end
				GameTooltip:AddLine(near.zone .. ": " .. GREY .. table.concat(names, ", ") .. "|r", 1, 1, 1, true)
			end
		end
	end
	GameTooltip:AddLine(L["All your characters count, each from the next time it logs in."], 0.6, 0.8, 1, true)
	GameTooltip:Show()
end

local function CreateCard(content)
	local c = CreateFrame("Frame", nil, content)
	c:SetHeight(CARD_HEIGHT - 4)
	c:EnableMouse(true)
	local bg = c:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(1, 1, 1, 0.05)
	c.edge = c:CreateTexture(nil, "BORDER")
	c.edge:SetPoint("TOPLEFT")
	c.edge:SetPoint("BOTTOMLEFT")
	c.edge:SetWidth(3)
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetSize(36, 36)
	c.icon:SetPoint("LEFT", 12, 0)
	c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	c.name:SetPoint("TOPLEFT", 58, -8)
	c.name:SetJustifyH("LEFT")
	c.name:SetWordWrap(false)
	c.text = c:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	c.text:SetPoint("TOPLEFT", 58, -25)
	c.text:SetJustifyH("LEFT")
	c.text:SetWordWrap(true)
	-- On the right: how far it's come, over a bar; or when it was earned.
	c.count = c:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	c.count:SetPoint("TOPRIGHT", -12, -10)
	c.count:SetJustifyH("RIGHT")
	c.barBack = c:CreateTexture(nil, "ARTWORK")
	c.barBack:SetSize(BAR_WIDTH, 6)
	c.barBack:SetPoint("TOPRIGHT", -12, -26)
	c.barBack:SetColorTexture(1, 1, 1, 0.12)
	c.bar = c:CreateTexture(nil, "OVERLAY")
	c.bar:SetPoint("TOPLEFT", c.barBack, "TOPLEFT", 0, 0)
	c.bar:SetHeight(6)
	c.bar:SetColorTexture(1, 0.82, 0, 0.9)
	c.step = c:CreateFontString(nil, "OVERLAY", "OneCastFontDisableSmall")
	c.step:SetPoint("TOPRIGHT", -12, -37)
	c:SetScript("OnEnter", Tooltip)
	c:SetScript("OnLeave", GameTooltip_Hide)
	return c
end

-- One achievement's card, `y` down the page. `step`: that step, as earned; else the one being
-- worked on (the last, if they're all earned).
local function Card(y, a, step)
	page.used = page.used + 1
	local c = page.cards[page.used]
	if not c then
		c = CreateCard(page.content)
		page.cards[page.used] = c
	end
	c.a = a
	c:ClearAllPoints()
	c:SetPoint("TOPLEFT", page.content, "TOPLEFT", 0, -y)
	c:SetPoint("TOPRIGHT", page.content, "TOPRIGHT", 0, -y)
	local next, done = Next(a)
	local earned = step ~= nil or not next
	step = step or next or #a.steps
	local textWidth = page.content:GetWidth() - 58 - BAR_WIDTH - 12 - 14
	c.icon:SetTexture(Icon(a))
	c.icon:SetDesaturated(not earned and done == 0 and (values[a.id] or 0) == 0) -- grey: not started
	c.name:SetWidth(textWidth)
	c.name:SetText(a.title)
	c.text:SetWidth(textWidth)
	c.text:SetText(Task(a, step))
	if earned then
		c.edge:SetColorTexture(0.12, 1, 0, 0.7)
		c.count:SetText("|cff20ff20" .. EarnedText((Store().earned[a.id] or {})[step]) .. "|r")
		c.bar:Hide()
	else
		local need, have = a.steps[step], math.min(values[a.id] or 0, a.steps[step])
		c.edge:SetColorTexture(1, 0.82, 0, done > 0 and 0.8 or 0.25)
		c.count:SetText(Number(a, have) .. GREY .. " / " .. Number(a, need) .. "|r")
		c.bar:SetShown(have > 0)
		c.bar:SetWidth(math.max(1, BAR_WIDTH * have / need))
	end
	c.barBack:SetShown(not earned)
	c.step:SetText(#a.steps > 1 and string.format(L["Step %d of %d"], step, #a.steps) or "")
	c:Show()
	return y + CARD_HEIGHT
end

-- The closest to being earned, and the latest that were.
local function Highlights()
	local near, latest = {}, {}
	for _, group in ipairs(A.LIST) do
		for _, a in ipairs(group) do
			local next = Next(a)
			local share = next and (values[a.id] or 0) / a.steps[next] or 0
			if share > 0 then
				near[#near + 1] = { a = a, by = share, order = #near }
			end
			for step, time in pairs(Store().earned[a.id] or {}) do
				if time > 0 and a.steps[step] then
					latest[#latest + 1] = { a = a, step = step, by = time, order = #latest }
				end
			end
		end
	end
	local function Most(x, y)
		if x.by ~= y.by then
			return x.by > y.by
		end
		return x.order < y.order
	end
	table.sort(near, Most)
	table.sort(latest, Most)
	return near, latest
end

function A.Paint()
	local total, earned = 0, 0
	for _, row in ipairs(page.rows) do
		if row.group then
			local all, mine = 0, 0
			for _, a in ipairs(row.group) do
				local _, done = Next(a)
				all, mine = all + #a.steps, mine + done
			end
			total, earned = total + all, earned + mine
			row.count:SetText(mine .. GREY .. " / " .. all .. "|r")
		end
		local on = row.key == chosen
		row.selectedBg:SetShown(on)
		row.selectedEdge:SetShown(on)
		local color = on and HIGHLIGHT_FONT_COLOR or NORMAL_FONT_COLOR
		row.label:SetTextColor(color.r, color.g, color.b)
	end
	page.summary:SetText(string.format(L["%d of %d earned, by all your characters together."], earned, total))

	for _, c in ipairs(page.cards) do
		c:Hide()
	end
	page.used = 0
	page.note:Hide()
	page.latest:Hide()
	local y = 0
	if chosen == "near" then
		local near, latest = Highlights()
		page.header.text:SetText(L["Nearly there"])
		-- Under "Latest", which takes its cards' room and one more for its header, what's left.
		local shown = math.min(LATEST, #latest)
		for i = 1, math.min(shown > 0 and FIT - 1 - shown or FIT, #near) do
			y = Card(y, near[i].a)
		end
		if #near == 0 then
			page.note:SetText(earned == total and L["You've earned every one. Nothing gets past you!"]
				or L["Go fishing, and what you're closest to shows here."])
			page.note:Show()
			y = y + 30
		end
		if #latest > 0 then
			y = y + 8
			page.latest:ClearAllPoints()
			page.latest:SetPoint("TOPLEFT", page.content, "TOPLEFT", 0, -y)
			page.latest:SetPoint("TOPRIGHT", page.content, "TOPRIGHT", 0, -y)
			page.latest:Show()
			y = y + HEADER + 4
			for i = 1, shown do
				y = Card(y, latest[i].a, latest[i].step)
			end
		end
	else
		for _, group in ipairs(A.LIST) do
			if group.key == chosen then
				page.header.text:SetText(group.label)
				for _, a in ipairs(group) do
					y = Card(y, a)
				end
			end
		end
	end
	page.content:SetHeight(math.max(1, y))
	page.ScrollTo(page.scroll:GetVerticalScroll() or 0)
end

local function CreatePage()
	local UI = ns.UI
	local f, inset = UI.CreateShell("OneCastAchievementsFrame", L["Fishing achievements"], "Interface\\Icons\\INV_Crown_01")
	f:SetSize(WIDTH, UI.PAGE_HEIGHT)
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	UI.RememberPosition(f, "achievements")
	f.cards = {}

	f.summary = f:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.summary:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 62, 6)

	-- Left: the kinds.
	local list = CreateFrame("Frame", nil, inset)
	list:SetPoint("TOPLEFT")
	list:SetPoint("BOTTOMLEFT")
	list:SetWidth(LIST_WIDTH)
	UI.SectionHeader(list, -GAP).text:SetText(L["Achievements"])
	f.rows = {}
	local function Row(key, label, group)
		local i = #f.rows + 1
		local row = CreateFrame("Button", nil, list)
		row:SetHeight(ROW_HEIGHT - 2)
		row:SetPoint("TOPLEFT", EDGE, TOP - (i - 1) * ROW_HEIGHT)
		row:SetPoint("TOPRIGHT", -EDGE, TOP - (i - 1) * ROW_HEIGHT)
		UI.RowBackground(row, i)
		row.selectedBg = row:CreateTexture(nil, "BACKGROUND", nil, 2)
		row.selectedBg:SetAllPoints()
		row.selectedBg:SetColorTexture(1, 0.82, 0, 0.12)
		row.selectedEdge = row:CreateTexture(nil, "BORDER")
		row.selectedEdge:SetPoint("TOPLEFT")
		row.selectedEdge:SetPoint("BOTTOMLEFT")
		row.selectedEdge:SetWidth(3)
		row.selectedEdge:SetColorTexture(1, 0.82, 0, 0.95)
		row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		row.count = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
		row.count:SetPoint("RIGHT", -10, 0)
		row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		row.label:SetPoint("LEFT", 12, 0)
		row.label:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
		row.label:SetJustifyH("LEFT")
		row.label:SetWordWrap(false)
		row.label:SetText(label)
		row.key, row.group = key, group
		row:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			chosen = key
			f.scroll:SetVerticalScroll(0)
			A.Paint()
		end)
		f.rows[i] = row
	end
	Row("near", L["Nearly there"])
	for _, group in ipairs(A.LIST) do
		Row(group.key, group.label, group)
	end

	-- Right: the chosen kind's, scrolling if they don't all fit.
	local right = CreateFrame("Frame", nil, inset)
	right:SetPoint("TOPLEFT", list, "TOPRIGHT", 0, 0)
	right:SetPoint("BOTTOMRIGHT")
	f.header = UI.SectionHeader(right, -GAP)
	local scroll = CreateFrame("ScrollFrame", "OneCastAchievementsScroll", right)
	scroll:SetPoint("TOPLEFT", EDGE, TOP)
	scroll:SetPoint("BOTTOMRIGHT", -EDGE - 14, EDGE)
	scroll:EnableMouseWheel(true)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(WIDTH - 10 - LIST_WIDTH - 2 * EDGE - 14, 1)
	scroll:SetScrollChild(content)
	local bar
	function f.ScrollTo(pixels)
		local most = math.max(0, math.floor((content:GetHeight() or 0) - (scroll:GetHeight() or 0)))
		scroll:SetVerticalScroll(math.max(0, math.min(most, pixels)))
		bar:Set(math.floor(scroll:GetVerticalScroll() or 0), most, scroll:GetHeight() or 0, content:GetHeight() or 0)
	end
	bar = UI.ScrollBar(right, f.ScrollTo)
	bar:SetPoint("TOPRIGHT", right, "TOPRIGHT", -EDGE + 2, TOP)
	bar:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -EDGE + 2, EDGE)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		f.ScrollTo((self:GetVerticalScroll() or 0) - delta * 40)
	end)
	f.scroll, f.content = scroll, content
	f.latest = UI.SectionHeader(content, 0)
	f.latest.text:SetText(L["Latest"])
	f.note = content:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.note:SetPoint("TOPLEFT", 4, -6)

	f:Hide()
	ns.Hub.Attach("achievements", f)
	return f
end

-- The page, from the window's tab, a card, the minimap button's menu or /onecast achievements.
function A.ShowPage()
	page = page or CreatePage()
	page:Show()
	A.Check() -- paints it too
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
	C_Timer.After(5, function() -- once this character's stats and the collection are in
		A.Check(true)
	end)
end)
