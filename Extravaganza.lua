-- OneCast: the Stranglethorn Fishing Extravaganza. A countdown to the next contest, a race view
-- while it runs (Tastyfish, pace, and whether 40 comes in time), a checklist before it starts,
-- the rare fish and prizes, where Tastyfish have bitten for you, and each contest's result kept
-- as records. It has a page of its own in the window.
--
-- Every Sunday, 14:00 to 16:00 realm time, Speckled Tastyfish and the contest's rare fish bite
-- in Stranglethorn Vale: Classic's schedule, which Forever kept (warcraft.wiki.gg's Forever
-- pages, 14 November 2026).
--
-- The prizes are Forever's (its client data, Wowhead and warcraft.wiki.gg, 16 November 2026):
-- the first 250 players on each ruleset to hand 40 Tastyfish to Riggle Bassbait in Booty Bay get
-- the Arcanite Fishing Pole, an Extravagant Extravaganza Coin and the Master Angler! title for a
-- week. It was 50 at launch; the 13 November hotfix raised it, and Riggle's quest text says 250
-- (seen in game, 22 November 2026). Tastyfish bite from schools along Stranglethorn's coasts.
-- Jang trades one coin for any one of her prizes.
-- Fishbot 5000 trades each rare fish for a piece of fishing gear.
--
-- A win is seen three ways, any one enough: Riggle's quest (Master Angler, 8193 in Classic)
-- turned in, or a coin or an Arcanite Fishing Pole arriving in the bags during the contest or
-- the hour after. Riggle's yells are counted as winners only if they say "winner": Classic's
-- words, which Forever may not keep.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local X = {}
ns.Extravaganza = X

X.ZONE = "Stranglethorn Vale"
X.TASTYFISH = 19807
X.GOAL = 40
X.SCHEDULE = L["Sundays 14:00-16:00 realm time"]
X.WINNERS = 250
X.COIN = 274026
X.POLE = 19970 -- Arcanite Fishing Pole
X.QUEST = 8193 -- Master Angler, Riggle's
X.RIGGLE_NAME = "Riggle Bassbait"
-- Jang's prizes, a coin each: the swim-form trinket, water-walking shoes, the cosmetic hat and
-- bucket, and a pet. { item, its name until the game has it }.
X.JANG = { { 19979, L["Hook of the Master Angler"] }, { 276274, "Surfer Shoes" }, { 276272, "Master Angler's Fishing Hat" },
	{ 276273, "Empty Fish Bucket" }, { 276275, "Bitter Baitling" } }
-- Fishbot 5000's trades: rare fish -> { item, its name until the game has it }.
X.RARE = {
	[19805] = { 19972, "Lucky Fishing Hat" },
	[19806] = { 19971, "High Test Eternium Fishing Line" },
	[19803] = { 19969, "Nat Pagle's Extreme Anglin' Boots" },
}
-- The rare fish in the order shown, with their names until the game has them.
X.RARE_ORDER = { { 19805, "Keefer's Angelfish" }, { 19806, "Dezian Queenfish" }, { 19803, "Brownell's Blue Striped Racer" } }

local WEEKDAY = 1          -- calendar weekday: 1 is Sunday
local START_HOUR = 14
local LENGTH = 2 * 3600
local WEEK = 7 * 86400
local REMIND_BEFORE = 15 * 60
local READY_BEFORE = 60 * 60 -- the checklist in chat, an hour before
local LAST_CALL = 10 * 60    -- holding 40 with this little left: say hurry, once
local GRACE = 3600           -- after the end, wins still count and the result waits
local HISTORY = 12           -- contests kept
local BAG_ROOM = 4           -- free slots worth having: 40 Tastyfish and the rest of the catch

-- Realm time as seconds since Sunday 00:00 of this week, or nil if the calendar isn't ready.
local function WeekSeconds()
	local t = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
	if not (t and t.weekday and t.hour) then
		return nil
	end
	return (t.weekday - 1) * 86400 + t.hour * 3600 + (t.minute or 0) * 60 + GetServerTime() % 60
end

-- running, seconds: while the contest runs, true and the seconds left; otherwise false and
-- the seconds until it starts. nil if realm time isn't known.
function X.Status()
	local now = WeekSeconds()
	if not now then
		return nil
	end
	local start = (WEEKDAY - 1) * 86400 + START_HOUR * 3600
	if now >= start and now < start + LENGTH then
		return true, start + LENGTH - now
	end
	return false, (start - now) % WEEK
end

-- The server time the latest contest started (the one running, or the last one), to the
-- minute, so every check names it the same; and the seconds since it ended (0 while it runs).
local function LatestStart()
	local running, seconds = X.Status()
	if running == nil then
		return nil
	end
	local now = GetServerTime()
	local start = running and (now + seconds - LENGTH) or (now + seconds - WEEK)
	start = math.floor((start + 30) / 60) * 60
	return start, running and 0 or math.max(0, now - start - LENGTH), running
end

-- "2d 4h", "3h 12m" or "12m".
function X.FormatWait(seconds)
	seconds = math.max(0, math.floor(seconds))
	local d, h, m = math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600), math.floor(seconds % 3600 / 60)
	if d > 0 then
		return string.format(L["%dd %dh"], d, h)
	elseif h > 0 then
		return string.format(L["%dh %02dm"], h, m)
	end
	return string.format(L["%dm"], math.max(m, 1))
end

function X.TastyfishInBags()
	return ns.ItemCount(X.TASTYFISH)
end

local function Reminders()
	return ns.db and ns.db.extravaganza
end

-- Speckled Tastyfish as a chat link, or its name until the game has the item.
local function Tastyfish()
	return ns.ItemLink(X.TASTYFISH, "Speckled Tastyfish")
end

local ItemName = ns.ItemName

-- What OneCast keeps: { current = this contest's, history = { newest first } }. A contest is
-- { start, caught (Tastyfish), catches, first (first catch), firstFish, goalAt, won, winners,
-- over, rares = { [id] = n }, coins, poles }.
local function Store()
	local charDB = OneCastCharDB
	if not charDB then
		return nil
	end
	charDB.extravaganza = charDB.extravaganza or {}
	local s = charDB.extravaganza
	s.history = s.history or {}
	return s
end

-- The contest running now, or the one that just ended (for the hour Riggle still takes fish);
-- nil otherwise, or if nothing has been kept for it.
function X.Current()
	local s = Store()
	local start, since = LatestStart()
	local c = s and s.current
	if c and start and c.start == start and since < GRACE then
		return c
	end
end

function X.History()
	local s = Store()
	return s and s.history or {}
end

-- Personal records over every contest kept: { contests, best (Tastyfish), fastest (seconds from
-- the first catch to 40), wins }.
function X.Records()
	local r = { contests = 0, best = 0, wins = 0 }
	for _, c in ipairs(X.History()) do
		r.contests = r.contests + 1
		r.best = math.max(r.best, c.caught or 0)
		if c.goalTime and (not r.fastest or c.goalTime < r.fastest) then
			r.fastest = c.goalTime
		end
		if c.won then
			r.wins = r.wins + 1
		end
	end
	return r
end

local RefreshPage -- set by the page below

-- What came in at a contest, how fast 40 came, and whether you won.
function X.Facts(c)
	local parts = { string.format(L["%d Tastyfish"], c.caught or 0) }
	for _, rare in ipairs(X.RARE_ORDER) do
		local n = c.rares and c.rares[rare[1]]
		if n and n > 0 then
			parts[#parts + 1] = ItemName(rare[1], rare[2])
		end
	end
	local text = table.concat(parts, ", ")
	if c.goalTime then
		text = text .. string.format(L["; 40 in %s"], X.FormatWait(c.goalTime))
	end
	if c.won then
		text = text .. L["; you won"]
	end
	return text
end

-- The contest's result, with any record broken. Nil if you didn't fish it.
function X.SummaryText(c)
	if not (c and (c.catches or 0) > 0) then
		return nil
	end
	local text = X.Facts(c)
	local r = X.Records()
	local news = {}
	if (c.caught or 0) > r.best then
		news[#news + 1] = L["best haul"]
	end
	if c.goalTime and r.fastest and c.goalTime < r.fastest then
		news[#news + 1] = L["fastest 40"]
	end
	if #news > 0 then
		text = text .. L[". New record: "] .. table.concat(news, L[" and "])
	end
	return text .. "."
end

-- Into the history, newest first, if there's anything to keep.
local function Finish(c)
	local s = Store()
	if not s then
		return
	end
	if c and ((c.catches or 0) > 0 or c.won) then
		table.insert(s.history, 1, { start = c.start, caught = c.caught or 0, catches = c.catches or 0,
			goalTime = c.goalTime, won = c.won and true or nil, rares = c.rares })
		while #s.history > HISTORY do
			table.remove(s.history)
		end
	end
	if s.current == c then
		s.current = nil
	end
end

-- This contest's record, started the first time it's needed while the contest runs. The bags'
-- coins and poles are counted at the start, so one arriving later is a win.
local function EnsureCurrent()
	local s = Store()
	local start, _, running = LatestStart()
	if not (s and start and running) then
		return nil
	end
	local c = s.current
	if c and c.start ~= start then
		Finish(c)
		c = nil
	end
	if not c then
		c = { start = start, caught = 0, catches = 0, rares = {}, winners = 0,
			coins = ns.ItemCount(X.COIN), poles = ns.ItemCount(X.POLE) }
		s.current = c
	end
	return c
end

-- Tastyfish an hour this contest, from the first one to now, once there are a few to go by.
function X.Pace()
	local c = X.Current()
	if not (c and c.firstFish and (c.caught or 0) >= 3) then
		return nil
	end
	local span = GetServerTime() - c.firstFish
	if span < 300 then
		return nil
	end
	return (c.caught - 1) / span * 3600
end

-- Whether 40 comes in time: "ready" (you hold 40), "ahead" with the seconds 40 will take at your
-- pace, or "behind" with the pace 40 would need. Nil while it isn't running or there's no pace.
function X.Forecast()
	local running, left = X.Status()
	if not running then
		return nil
	end
	local c = X.Current()
	if c and c.won then
		return "won"
	end
	local need = X.GOAL - X.TastyfishInBags()
	if need <= 0 then
		return "ready"
	end
	local rate = X.Pace()
	if not rate or rate <= 0 then
		return nil
	end
	local eta = need / rate * 3600
	if eta <= left then
		return "ahead", eta
	end
	if left <= 0 then
		return nil -- its last second: no pace to give
	end
	return "behind", need / left * 3600
end

-- The forecast in words, for the mini bar and the stats window.
function X.PaceLine()
	local kind, value = X.Forecast()
	if kind == "won" then
		return L["|cff20ff20won this week|r"]
	elseif kind == "ready" then
		return L["|cff20ff20hand them to Riggle in Booty Bay|r"]
	elseif kind == "ahead" then
		return string.format(L["|cff20ff20ahead|r, 40 in about %s"], X.FormatWait(value))
	elseif kind == "behind" then
		return string.format(L["|cffff8040behind|r, 40 needs %.0f/hr"], value)
	end
end

-- One line for the mini bar and the minimap tooltip, or nil when the contest isn't worth
-- mentioning: shown while it runs, in Stranglethorn Vale, or in the last few hours before it.
function X.StatusLine(zone)
	local running, seconds = X.Status()
	if running == nil then
		return nil
	end
	if running then
		return string.format(L["Tastyfish %d/%d  ·  |cff9d9d9d%s left|r"], X.TastyfishInBags(), X.GOAL, X.FormatWait(seconds))
	end
	if zone == X.ZONE or seconds <= 3 * 3600 then
		return L["starts in "] .. X.FormatWait(seconds)
	end
end

-- The stats window's rows, one fact each: { label, value }.
function X.StatusRows(zone)
	local running, seconds = X.Status()
	if running == nil then
		return {}
	end
	if not running then
		local line = X.StatusLine(zone)
		return line and { { L["Extravaganza"], line } } or {}
	end
	local rows = { { L["Tastyfish"], string.format("%d/%d", X.TastyfishInBags(), X.GOAL) } }
	local pace = X.PaceLine()
	if pace then
		rows[#rows + 1] = { L["Race"], pace }
	end
	rows[#rows + 1] = { L["Contest ends"], string.format(L["in %s"], X.FormatWait(seconds)) }
	return rows
end

-- A sentence for the fish's page in the book: when it bites, and what it's handed in for.
function X.Describe(fishID)
	local running, seconds = X.Status()
	local text = L["Bites only during the Stranglethorn Fishing Extravaganza, "] .. ns.Clock(L[X.SCHEDULE]) .. "."
	local rare = fishID and X.RARE[fishID]
	if rare then
		text = text .. L[" Fishbot 5000 in Booty Bay trades it for "] .. ItemName(rare[1], rare[2]) .. "."
	elseif fishID == X.TASTYFISH then
		text = text .. string.format(L[" The first %d on your ruleset to bring Riggle Bassbait %d win the Arcanite Fishing Pole and a coin for one of Jang's prizes; Jang buys any you have left in fives."], X.WINNERS, X.GOAL)
	end
	if running then
		return text .. string.format(L[" It's on now: %s left."], X.FormatWait(seconds))
	elseif running == false then
		return text .. L[" Next contest in "] .. X.FormatWait(seconds) .. "."
	end
	return text
end

-- A waypoint to the Booty Bay dock, where Riggle Bassbait takes the Tastyfish (Fishbot 5000 and
-- Jang stand with him), without opening the map: the arrow points the way. Classic's spot.
X.RIGGLE = { x = 0.276, y = 0.776 }
function X.Waypoint()
	if InCombatLockdown() or not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then
		return false
	end
	local mapID = ns.Book and ns.Book.ZoneMapID and ns.Book.ZoneMapID(X.ZONE)
	if not mapID or (C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(mapID)) then
		return false
	end
	local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, X.RIGGLE.x, X.RIGGLE.y))
	if ok and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
		pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
	end
	if ok then
		ns.Print(L["waypoint set: Riggle Bassbait, Booty Bay."])
	end
	return ok
end

-- Whether an item is worn for its Fishing: having had its look isn't having it.
local function IsGear(itemID)
	for _, g in ipairs(ns.Journey and ns.Journey.GEAR or {}) do
		if g.id == itemID then
			return true
		end
	end
	return false
end

-- Whether you have an item: in the bags or bank, worn, or learned (a toy, a pet, or for what isn't fishing
-- gear, an appearance).
function X.Owned(itemID)
	local count = C_Item.GetItemCount and C_Item.GetItemCount(itemID, true) or 0
	if (tonumber(count) or 0) > 0 then
		return true
	end
	if C_Item.IsEquippedItem and C_Item.IsEquippedItem(itemID) == true then
		return true
	end
	if PlayerHasToy and PlayerHasToy(itemID) == true then
		return true
	end
	local pets = C_PetJournal
	if pets and pets.GetPetInfoByItemID and pets.GetNumCollectedInfo then
		local species = select(13, pets.GetPetInfoByItemID(itemID))
		local owned = species and pets.GetNumCollectedInfo(species)
		if (tonumber(owned) or 0) > 0 then
			return true
		end
	end
	local looks = C_TransmogCollection
	if looks and not IsGear(itemID) and looks.PlayerHasTransmog and looks.PlayerHasTransmog(itemID) == true then
		return true
	end
	return false
end

local function FreeBagSlots()
	local free = 0
	for bag = 0, NUM_BAG_SLOTS or 4 do
		local slots, family = C_Container.GetContainerNumFreeSlots(bag)
		if (family or 0) == 0 then
			free = free + (slots or 0)
		end
	end
	return free
end

-- The best lure in the bags you can use, whatever the tackle box is set to.
local function BestLure()
	local best
	for _, lure in ipairs(ns.Lure and ns.Lure.LIST or {}) do
		if ns.Lure.Count(lure) > 0 and ns.Lure.SkillOK(lure) and (not best or lure.bonus > best.bonus) then
			best = lure
		end
	end
	return best
end

-- Before the contest: { label, value, ok, tip, opens } a row. `ok` is true (ready), false (a problem)
-- or nil (worth having, not needed); `opens` is where to see to it: "gear", "tackle" or nil.
function X.Checklist()
	local rows = {}
	local G, R, GREY = "|cffffffff", "|cffff4040", "|cff9d9d9d" -- the tick says what's well
	-- Fishing for Stranglethorn, with what you wear and any lure or food already on.
	local rank, _, modifier = ns.Stats.FishingSkill()
	local needed = ns.ZONE_FISHING_SKILL and ns.ZONE_FISHING_SKILL[X.ZONE]
	if not rank then
		rows[#rows + 1] = { L["Fishing"], GREY .. L["not learned|r"], false, L["Learn Fishing from a trainer first."] }
	elseif needed then
		local effective = rank + (modifier or 0)
		local ok = effective >= needed
		rows[#rows + 1] = { L["Fishing"], string.format(L["%s%d|r of %d"], ok and G or R, effective, needed), ok,
			string.format(L["Stranglethorn's waters need %d Fishing to keep every catch. Yours is %d, with your gear and anything on you now."], needed, effective), "gear" }
	else
		rows[#rows + 1] = { L["Fishing"], tostring(rank + (modifier or 0)), nil, L["Your Fishing, with your gear and anything on you now."] }
	end
	-- A pole.
	local poles = ns.Gear and ns.Gear.Poles and ns.Gear.Poles() or {}
	local worn = poles[1] and poles[1].worn
	rows[#rows + 1] = { L["Fishing pole"], #poles == 0 and (R .. L["none|r"]) or (G .. (worn and L["in hand"] or L["in your bags"]) .. "|r"),
		#poles > 0, L["A fishing pole, worn or in your bags: OneCast puts it on when you cast."], "gear" }
	-- Lures: they last 10 minutes, so a contest takes about a dozen.
	local left = ns.Lure and ns.Lure.Left() or 0
	local best = BestLure()
	local count = best and ns.Lure.Count(best) or 0
	if best then
		rows[#rows + 1] = { L["Lures"], string.format("%s%d|r %s", G, count, ns.Lure.Name(best)), count >= 12 or nil,
			L["Lures last about 10 minutes: the two hours take about 12."], "tackle" }
	else
		local ok -- one on now: worth having more, but nothing's wrong
		if left <= 0 then
			ok = false
		end
		rows[#rows + 1] = { L["Lures"], left > 0 and (G .. L["one on now|r"]) or (R .. L["none in your bags|r"]), ok,
			L["Lures last about 10 minutes: the two hours take about 12. A lure raises your Fishing and catches come quicker."], "tackle" }
	end
	-- Fishing food.
	local food = ns.Food and ns.Food.Best()
	local active = ns.Food and ns.Food.Active()
	if active then
		rows[#rows + 1] = { L["Fishing food"], G .. L["Well Fed now|r"], true, L["Fishing food's bonus lasts 15 minutes."], "tackle" }
	elseif food then
		rows[#rows + 1] = { L["Fishing food"], string.format("%s%d|r %s", G, ns.Food.Count(food), ns.Food.Name(food)), true,
			string.format(L["+%d Fishing for 15 minutes. Eat it when the contest starts."], food[2]), "tackle" }
	else
		rows[#rows + 1] = { L["Fishing food"], GREY .. L["none|r"], nil, L["Fishing food raises your Fishing for 15 minutes. Not needed, but it helps."], "tackle" }
	end
	-- Room for the catch.
	local free = FreeBagSlots()
	rows[#rows + 1] = { L["Bag space"], string.format(L["%s%d|r free"], free >= BAG_ROOM and G or R, free), free >= BAG_ROOM,
		string.format(L["40 Tastyfish and the rest of the catch: keep at least %d slots free."], BAG_ROOM) }
	return rows
end

-- Where Tastyfish have bitten for this character in Stranglethorn: { name, count, rate, spot }
-- a spot, best per hour first.
function X.Spots()
	local charDB = OneCastCharDB
	local z = charDB and charDB.zoneStats and charDB.zoneStats[X.ZONE]
	local list = {}
	for name, t in pairs(z and z.spots or {}) do
		local item = t.items and t.items[X.TASTYFISH]
		if item and item.count > 0 then
			local rate = (t.activeTime or 0) >= 300 and item.count / t.activeTime * 3600 or nil
			list[#list + 1] = { name = name, count = item.count, rate = rate, spot = t }
		end
	end
	table.sort(list, function(a, b)
		if (a.rate or -1) ~= (b.rate or -1) then
			return (a.rate or -1) > (b.rate or -1)
		end
		return a.count > b.count
	end)
	return list
end

-- Won: say so once, and stop the race's alerts.
local announcedGoal, lastCall = false, false
local bagWatch = CreateFrame("Frame")
local function Won()
	local c = X.Current()
	if not c or c.won then
		return
	end
	c.won = GetServerTime()
	announcedGoal = true
	bagWatch:UnregisterEvent("BAG_UPDATE_DELAYED")
	ns.Print(L["you're a Master Angler! Take your Extravagant Extravaganza Coin to Jang in Booty Bay for one of her prizes."])
	if ns.Achievements then
		ns.Achievements.Later()
	end
	if RefreshPage then
		RefreshPage()
	end
end

-- A coin or the pole arriving since the contest started.
local function CheckWin()
	local c = X.Current()
	if c and not c.won and ((c.coins and ns.ItemCount(X.COIN) > c.coins) or (c.poles and ns.ItemCount(X.POLE) > c.poles)) then
		Won()
	end
end

-- The moment you hold 40 Tastyfish during the contest, say where to go. Checked when the bags
-- change rather than at the catch, since the fish isn't in the bags until it's looted.
local function CheckGoal()
	CheckWin()
	local c = X.Current()
	if c and not c.goalAt and X.Status() and X.TastyfishInBags() >= X.GOAL then
		c.goalAt = GetServerTime()
		c.goalTime = c.first and math.max(0, c.goalAt - c.first) or nil
	end
	if announcedGoal or not Reminders() or not X.Status() or X.TastyfishInBags() < X.GOAL or (c and c.won) then
		return
	end
	announcedGoal = true
	ns.Print(string.format(L["%d %s! Hand them to Riggle Bassbait in Booty Bay: the first %d win the Arcanite Fishing Pole and a coin for one of Jang's prizes."], X.GOAL, Tastyfish(), X.WINNERS))
	ns.RaidWarning(X.GOAL .. L[" Tastyfish: hurry to Booty Bay!"])
	PlaySound(SOUNDKIT.RAID_WARNING)
	X.Waypoint()
end
bagWatch:SetScript("OnEvent", function()
	CheckGoal()
	if RefreshPage then
		RefreshPage()
	end
end)

-- Called by Stats.lua after a catch: this contest's tally, and the bags watched once a
-- Tastyfish bites.
function X.OnCatch(loot)
	if not X.Status() then
		return
	end
	local c = EnsureCurrent()
	if not c then
		return
	end
	local now = GetServerTime()
	c.catches = c.catches + 1
	c.first = c.first or now
	for _, l in ipairs(loot) do
		local n = l.quantity or 1
		if l.id == X.TASTYFISH then
			c.caught = c.caught + n
			c.firstFish = c.firstFish or now
			if Reminders() and not announcedGoal and not c.won then
				bagWatch:RegisterEvent("BAG_UPDATE_DELAYED")
			end
		elseif X.RARE[l.id] then
			c.rares[l.id] = (c.rares[l.id] or 0) + n
			if Reminders() then
				local prize = X.RARE[l.id]
				ns.Print(string.format(L["%s! Fishbot 5000 in Booty Bay trades it for %s, today only."],
					ns.ItemLink(l.id, L["a rare fish"]), ns.ItemLink(prize[1], prize[2])))
			end
		end
	end
	if RefreshPage then
		RefreshPage()
	end
end

-- What's missing before the contest, in a few words each, or nil if nothing is.
function X.Missing()
	local missing = {}
	for _, row in ipairs(X.Checklist()) do
		if row[3] == false then
			missing[#missing + 1] = row[1]:lower() .. " (" .. row[2]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. ")"
		end
	end
	return #missing > 0 and table.concat(missing, ", ") or nil
end

-- Chat reminders: the checklist an hour before, shortly before the start, at the start, once at
-- login while it runs, and with 40 in the bags near the end. The result when it ends.
local wasRunning, remindedSoon, remindedReady
local function Tick()
	local running, seconds = X.Status()
	if running == nil then
		return
	end
	local s = Store()
	if running then
		EnsureCurrent()
		CheckGoal()
	else
		CheckWin()
	end
	local c = X.Current()
	-- The contest has ended: its result now, into the history after the hour for wins.
	if not running and s and s.current and s.current ~= c then
		Finish(s.current)
	end
	if not running then
		announcedGoal, lastCall = false, false
		bagWatch:UnregisterEvent("BAG_UPDATE_DELAYED")
	end
	if not Reminders() then
		wasRunning = running
		return
	end
	if running and not wasRunning and not (c and c.won) then
		ns.Print(string.format(L["the Stranglethorn Fishing Extravaganza is on%s! Catch %d %s in Stranglethorn Vale and hand them to Riggle Bassbait in Booty Bay."],
			wasRunning == nil and string.format(L[" (%s left)"], X.FormatWait(seconds)) or "", X.GOAL, Tastyfish()))
	elseif not running and wasRunning and c and not c.summarized then
		c.summarized = true
		local summary = X.SummaryText(c)
		if summary then
			ns.Print(L["the Extravaganza is over: "] .. summary)
		end
	elseif running and seconds <= LAST_CALL and not lastCall and not (c and c.won) and X.TastyfishInBags() >= X.GOAL then
		lastCall = true
		ns.Print(string.format(L["%s left: hand your %d Tastyfish to Riggle Bassbait before it ends."], X.FormatWait(seconds), X.GOAL))
	elseif not running and seconds <= READY_BEFORE and seconds > REMIND_BEFORE and not remindedReady then
		remindedReady = true
		local missing = X.Missing()
		ns.Print(L["the Stranglethorn Fishing Extravaganza starts in "] .. X.FormatWait(seconds)
			.. (missing and (L[". Before you go: "] .. missing .. ".") or L[": you're ready."]))
	elseif not running and seconds <= REMIND_BEFORE and not remindedSoon then
		remindedSoon = true
		ns.Print(L["the Stranglethorn Fishing Extravaganza starts in "] .. X.FormatWait(seconds) .. ".")
	end
	if not running and seconds > READY_BEFORE then
		remindedSoon, remindedReady = false, false
	end
	wasRunning = running
	if RefreshPage then
		RefreshPage()
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
ns.RegisterAnyEvent(events, { "QUEST_TURNED_IN" })
ns.RegisterAnyEvent(events, { "CHAT_MSG_MONSTER_YELL" })
events:SetScript("OnEvent", function(_, event, a, b)
	if event == "PLAYER_LOGIN" then
		-- Give the login chat a moment, then check every 30 seconds.
		C_Timer.After(6, function()
			Tick()
			C_Timer.NewTicker(30, Tick)
		end)
	elseif event == "QUEST_TURNED_IN" then
		if a == X.QUEST then
			Won()
		else
			CheckWin()
		end
	elseif event == "CHAT_MSG_MONSTER_YELL" then
		-- Riggle naming a winner, in Classic's words. The client can hide a yell's text and speaker
		-- from addons (secret values, which error when compared), and then it can't be counted.
		if ns.Secret(a) or ns.Secret(b) then
			return
		end
		local c = X.Current()
		if c and b == X.RIGGLE_NAME and type(a) == "string" and a:lower():find("winner", 1, true) then
			c.winners = (c.winners or 0) + 1
			if RefreshPage then
				RefreshPage()
			end
		end
	end
end)

---------------------------------------------------------------------------------------------
-- The Extravaganza page, which follows the contest: getting ready before it, the race while it runs
-- and your result for the rest of its day at the left, over where the schools appear; the rare fish,
-- Jang's prizes and your contests at the right.

local EDGE, GAP, PAD = 10, 8, 10
local ROW, TILE, STRIP, BAR = 20, 44, 24, 26
local TOP = GAP + TILE + 6 + STRIP + GAP -- the columns, under the tiles and the strip
local GREY, SOFT, GOOD = "|cff9d9d9d", "|cffb8a88c", "|cff20ff20"
local RESULT_FOR = 86400 -- how long after its start a contest's result stays in the race's place
local ZONE_MAP = 1434    -- Stranglethorn Vale
local PLACE_ROWS = 14
local page

local function Text(...) return ns.UI.Text(...) end -- ns.UI is built by Stats.lua, which loads later

local function ItemIcon(itemID)
	return C_Item.GetItemIconByID(itemID) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function Place(...) return ns.UI.Place(...) end

local function PlaceHeader(...) return ns.UI.PlaceHeader(...) end

local function SetLine(...) return ns.UI.SetLine(...) end

local function BoothWaypoint()
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	if not X.Waypoint() then
		ns.Print(L["couldn't set a waypoint here."])
	end
end

-- The contest's hours by your own clock, when they aren't the realm's: "15:00 to 17:00", with the day
-- if it isn't Sunday for you.
function X.YourTime()
	local running, seconds = X.Status()
	if running == nil then
		return nil
	end
	local start = GetServerTime() + (running and seconds - LENGTH or seconds)
	start = math.floor(start / 900 + 0.5) * 900 -- time zones are quarters of an hour apart
	local sunday = date("%w", start) == "0"
	if sunday and tonumber(date("%H", start)) == START_HOUR and date("%M", start) == "00" then
		return nil
	end
	return ns.Clock(string.format(L["%s to %s"], date(sunday and "%H:%M" or "%a %H:%M", start), date("%H:%M", start + LENGTH)))
end

-- Where schools of Tastyfish can appear (PoolSpots.lua, Classic's), by the nearest named place: { name,
-- places, x, y (the one nearest the middle of them) }, the most places first.
local areas
local function SchoolAreas()
	if areas then
		return areas
	end
	local letter
	for l, name in pairs(ns.POOL_LETTERS or {}) do
		if name == "School of Tastyfish" then
			letter = l
		end
	end
	local byID, list = {}, {}
	for _, spot in ipairs(letter and ns.POOL_SPOTS and ns.POOL_SPOTS[ZONE_MAP] or {}) do
		if spot[3]:find(letter, 1, true) then
			local near, least
			for areaID, place in pairs(ns.AREA_PLACES or {}) do
				if place[1] == ZONE_MAP then
					local dx, dy = (place[2] - spot[1]) * 1.5, place[3] - spot[2] -- a map is half as wide again as it's tall
					local far = dx * dx + dy * dy
					if not least or far < least or far == least and areaID < near then
						near, least = areaID, far
					end
				end
			end
			local name = near and C_Map.GetAreaInfo and C_Map.GetAreaInfo(near)
			if name and name ~= "" then
				if not byID[near] then
					byID[near] = { id = near, name = name, spots = {} }
					list[#list + 1] = byID[near]
				end
				table.insert(byID[near].spots, spot)
			end
		end
	end
	for _, area in ipairs(list) do
		local x, y = 0, 0
		for _, spot in ipairs(area.spots) do
			x, y = x + spot[1] / #area.spots, y + spot[2] / #area.spots
		end
		local least
		for _, spot in ipairs(area.spots) do
			local far = (spot[1] - x) ^ 2 + (spot[2] - y) ^ 2
			if not least or far < least then
				least, area.x, area.y = far, spot[1], spot[2]
			end
		end
		area.places = #area.spots
	end
	table.sort(list, function(a, b)
		if a.places ~= b.places then
			return a.places > b.places
		end
		return a.id < b.id
	end)
	if #list > 0 then
		areas = list
	end
	return list
end

-- Your own best spots, then the other places schools appear: { label, value, tip, where }.
local function PlaceLines()
	local lines, own = {}, {}
	local schools = {}
	for _, area in ipairs(SchoolAreas()) do
		schools[area.name] = area
	end
	local function Places(area)
		return string.format(area.places == 1 and L["%d place"] or L["%d places"], area.places)
	end
	for _, spot in ipairs(X.Spots()) do
		own[spot.name] = true
		local t, area = spot.spot, schools[spot.name]
		lines[#lines + 1] = { spot.name, spot.rate and string.format(L["%.0f/hr"], spot.rate) or string.format(L["%d caught"], spot.count),
			string.format(L["%d Tastyfish caught here."], spot.count),
			t.mapID and t.x and { t.mapID, t.x, t.y } or area and { ZONE_MAP, area.x, area.y } }
	end
	for _, area in ipairs(SchoolAreas()) do
		if not own[area.name] then
			lines[#lines + 1] = { area.name, SOFT .. Places(area) .. "|r",
				L["Places near here where a school of Tastyfish can appear during the contest, by Classic's data."],
				{ ZONE_MAP, area.x, area.y } }
		end
	end
	return lines
end

-- What a click on a checklist row opens, by the key X.Checklist gives it.
local OPENS = {
	gear = { L["Click: the gear guide"], function() ns.Wardrobe.ShowGear() end },
	tackle = { L["Click: the tackle box"], function() ns.TackleBox.ShowWindow() end },
}

-- The contest to show: "race" while it runs, "result" for the rest of its day, else "ready"; and its record.
local function Phase()
	local c = X.Current()
	if X.Status() then
		return "race", c
	end
	local last = c or X.History()[1]
	if last and last.start and ((last.catches or 0) > 0 or last.won) and GetServerTime() - last.start < RESULT_FOR then
		return "result", last
	end
	return "ready"
end

local function PaintTiles(phase, c, ready, rows)
	local _, seconds = X.Status()
	local tiles
	if phase == "race" then
		local pace, kind, value = X.Pace(), X.Forecast()
		local finish, caption = GREY .. "-|r", L["when you reach 40"]
		if kind == "won" then
			finish, caption = GOOD .. L["You won"] .. "|r", L["this week"]
		elseif kind == "ready" then
			finish, caption = GOOD .. L["Now"] .. "|r", L["hand them in"]
		elseif kind == "ahead" then
			finish = GOOD .. "~" .. X.FormatWait(value) .. "|r"
		elseif kind == "behind" then
			finish, caption = "|cffff8040" .. string.format(L["%.0f/hr"], value) .. "|r", L["needed to reach 40"]
		end
		tiles = {
			{ X.FormatWait(seconds), L["left"] },
			{ c and c.caught or 0, L["Tastyfish caught"], L["Speckled Tastyfish you've caught since it started."] },
			{ pace and string.format("%.0f", pace) or GREY .. "-|r", L["an hour"], L["Tastyfish an hour, from your first this contest. It shows after a few."] },
			{ finish, caption, L["Whether 40 comes before the end, at your pace."] },
		}
	elseif phase == "result" then
		tiles = {
			{ c.caught or 0, L["Tastyfish caught"] },
			{ c.goalTime and X.FormatWait(c.goalTime) or GREY .. "-|r", L["to reach 40"], L["From your first catch that contest."] },
			{ c.won and GOOD .. L["Won"] .. "|r" or GREY .. L["No prize"] .. "|r", L["your result"] },
			{ seconds and X.FormatWait(seconds) or GREY .. "-|r", L["until the next one"] },
		}
	else
		local r = X.Records()
		tiles = {
			{ seconds and X.FormatWait(seconds) or GREY .. "-|r", L["until it starts"], seconds == nil and L["Realm time isn't known yet."] or nil },
			{ string.format(L["%d of %d"], ready, rows), L["ready"], L["What's ticked under Get ready."] },
			{ r.best > 0 and r.best or GREY .. "-|r", L["best haul"], L["The most Tastyfish you've caught in one contest."] },
			{ r.wins, L["wins"], L["Contests you've won the Arcanite Fishing Pole in."] },
		}
	end
	for i, tile in ipairs(page.tiles) do
		tile.value:SetText(tiles[i][1])
		tile.caption:SetText(tiles[i][2])
		tile.tooltip = tiles[i][3]
	end
end

-- The strip under the tiles: when it is, or what to do now.
local function StripText(phase, c)
	if c and c.won and phase ~= "ready" then
		return L["You're a Master Angler. Trade your Extravagant Extravaganza Coin with Jang in Booty Bay."]
	elseif phase == "race" then
		if X.TastyfishInBags() >= X.GOAL then
			return string.format(L["You have your %d: hand them to Riggle Bassbait in Booty Bay now."], X.GOAL)
		end
		return string.format(L["Catch %d Speckled Tastyfish and hand them to Riggle Bassbait: the first %d win."], X.GOAL, X.WINNERS)
	end
	local yours = X.YourTime()
	return ns.Clock(L["Sundays, 14:00 to 16:00 realm time"]) .. (yours and SOFT .. "  " .. string.format(L["(%s your time)"], yours) .. "|r" or "")
end

-- The checklist, from `y`: where it ends.
local function PaintReady(checklist, ready, y)
	local f = page
	y = PlaceHeader(f.readyHeader, y)
	f.readyHeader.sub:SetText(string.format(L["%d of %d"], ready, #checklist))
	for i, row in ipairs(f.ready) do
		local line = checklist[i]
		row:SetShown(line ~= nil)
		if line then
			local mark = line[3] == true and "Ready" or line[3] == false and "NotReady" or "Waiting"
			SetLine(row, line[1], line[2], "Interface\\RaidFrame\\ReadyCheck-" .. mark, line[4])
			row.icon:SetTexCoord(0, 1, 0, 1)
			row.open = OPENS[line[5]]
			row.hint = row.open and row.open[1]
			Place(row, f.left, y, ROW)
			y = y + ROW
		end
	end
	return y + GAP
end

-- The race, or what else the contest brought once it's over, from `y`: where it ends.
local function PaintRace(phase, c, y)
	local f = page
	local racing = phase == "race"
	local lines = {}
	if c and c.goalTime and racing then
		lines[#lines + 1] = { L["40 reached in"], X.FormatWait(c.goalTime), L["From your first catch this contest."] }
	end
	if c and (c.winners or 0) > 0 then
		lines[#lines + 1] = { L["Winners heard"], tostring(c.winners), L["Winners Riggle Bassbait has announced where you could hear him."] }
	end
	for _, rare in ipairs(X.RARE_ORDER) do
		local n = c and c.rares and c.rares[rare[1]] or 0
		if n > 0 then
			lines[#lines + 1] = { ItemName(rare[1], rare[2]), "x" .. n, nil, rare[1] }
		end
	end
	f.raceHeader:SetShown(racing or #lines > 0)
	f.bar:SetShown(racing)
	if racing or #lines > 0 then
		f.raceHeader.text:SetText(racing and L["The race"] or L["Your result"])
		y = PlaceHeader(f.raceHeader, y)
	end
	if racing then
		local bags = X.TastyfishInBags()
		f.bar:SetRank(math.min(1, bags / X.GOAL), string.format("%d / %d", bags, X.GOAL))
		Place(f.bar, f.left, y)
		y = y + BAR
	end
	for i, row in ipairs(f.race) do
		local line = lines[i]
		row:SetShown(line ~= nil)
		if line then
			SetLine(row, line[1], line[2], line[4] and ItemIcon(line[4]), line[3], line[4])
			Place(row, f.left, y, ROW)
			y = y + ROW
		end
	end
	return (racing or #lines > 0) and y + GAP or y
end

-- Where to fish, from `y` for as many rows as fit above `bottom`.
local function PaintPlaces(y, bottom)
	local f = page
	y = PlaceHeader(f.spotsHeader, y)
	local lines = PlaceLines()
	for i, row in ipairs(f.spots) do
		local line = lines[i]
		local show = line ~= nil and y + ROW <= bottom
		row:SetShown(show)
		if show then
			SetLine(row, line[1], line[2], nil, line[3])
			row.where = line[4]
			row.hint = row.where and L["Click: show it on the map."]
			Place(row, f.left, y, ROW)
			y = y + ROW
		end
	end
	f.spotsNote:SetShown(#lines == 0)
	f.spotsNote:SetPoint("TOPLEFT", EDGE + 4, -y - 4)
	return y + GAP
end

-- What Fishbot 5000 gives, short enough to sit beside the fish's whole name (its own is on hover): its icon,
-- what it's for and its Fishing.
local function PrizeText(prize)
	for _, g in ipairs(ns.Journey and ns.Journey.GEAR or {}) do
		if g.id == prize[1] then
			local bonus = g.bonus or ns.Gear.ItemBonus(g.id) or 0
			return "|T" .. (ItemIcon(g.id) or 134400) .. ":14:14:0:0:64:64:5:59:5:59|t " .. ns.Gear.SlotName(g.kind)
				.. (bonus > 0 and "  " .. string.format(L["%s+%d Fishing|r"], GOOD, bonus) or "")
		end
	end
	return ItemName(prize[1], prize[2])
end

-- The rare fish and what Fishbot 5000 gives for each, those you still need first.
local function PaintRares(c, y)
	local f = page
	y = PlaceHeader(f.rareHeader, y)
	local rares = {}
	for i, rare in ipairs(X.RARE_ORDER) do
		rares[i] = { id = rare[1], name = rare[2], prize = X.RARE[rare[1]], place = i }
		rares[i].have = X.Owned(rares[i].prize[1])
	end
	table.sort(rares, function(a, b)
		if a.have ~= b.have then
			return b.have
		end
		return a.place < b.place
	end)
	for i, row in ipairs(f.rares) do
		local rare = rares[i]
		local prize = ItemName(rare.prize[1], rare.prize[2])
		local today = c and c.rares and c.rares[rare.id] or 0
		local caught = ns.Collection and ns.Collection.Get(rare.id).total or 0
		SetLine(row, ItemName(rare.id, rare.name) .. (today > 0 and "  " .. GOOD .. string.format(L["%d today|r"], today) or ""),
			rare.have and GREY .. L["have it"] .. "|r" or PrizeText(rare.prize), ItemIcon(rare.id),
			string.format(L["Fishbot 5000 in Booty Bay trades it for %s, during the contest.%s"], prize, rare.have and L[" You have it."] or "")
				.. (caught > 0 and "\n" .. string.format(L["You've caught %d."], caught) or ""), rare.id)
		row.hint = L["Click: a waypoint to Booty Bay."]
		Place(row, f.right, y, ROW)
		y = y + ROW
	end
	return y + GAP
end

-- Jang's prizes, a coin each, and what she does with Tastyfish left over.
local function PaintJang(y)
	local f = page
	y = PlaceHeader(f.jangHeader, y)
	local missing = 0
	local first = y
	y = y + ROW
	for i, prize in ipairs(X.JANG) do
		local row = f.jang[i]
		local have = X.Owned(prize[1])
		missing = missing + (have and 0 or 1)
		SetLine(row, ItemName(prize[1], L[prize[2]]), have and GREY .. L["have it"] .. "|r" or L["a coin"], ItemIcon(prize[1]), nil, prize[1])
		Place(row, f.right, y, ROW)
		y = y + ROW
	end
	SetLine(f.coin, ItemName(X.COIN, "Extravagant Extravaganza Coin"), ns.ItemCount(X.COIN) .. (missing > 0 and GREY .. " / " .. missing .. "|r" or ""),
		ItemIcon(X.COIN), L["Winners get one. Jang in Booty Bay trades it for any one of her prizes."]
			.. (missing > 0 and "\n" .. string.format(L["Coins you have, of the %d for every prize you're missing."], missing) or ""), X.COIN)
	Place(f.coin, f.right, first, ROW)
	SetLine(f.leftover, L["Leftover Tastyfish"], L["Jang buys them in fives"], ItemIcon(X.TASTYFISH),
		string.format(L["You have %d. Riggle Bassbait takes %d during the contest; Jang in Booty Bay buys the rest, five at a time."], X.TastyfishInBags(), X.GOAL), X.TASTYFISH)
	Place(f.leftover, f.right, y, ROW)
	f.jangHeader.sub:SetText(missing == 0 and GREY .. L["have them all"] .. "|r" or string.format(L["%d left to get"], missing))
	return y + ROW + GAP
end

local function Paint()
	local f = page
	if not (f and f:IsShown()) then
		return
	end
	local phase, c = Phase()
	local checklist, ready = X.Checklist(), 0
	for _, line in ipairs(checklist) do
		ready = ready + (line[3] == true and 1 or 0)
	end
	PaintTiles(phase, c, ready, #checklist)
	f.strip.text:SetText(StripText(phase, c))

	local bottom = ns.UI.PAGE_HEIGHT - 88 - GAP
	local y = TOP
	if phase ~= "ready" then
		y = PaintRace(phase, c, y)
		-- The checklist goes to the foot: where to fish comes first now.
		local foot = 26 + #checklist * ROW + GAP
		PaintPlaces(y, bottom - foot)
		PaintReady(checklist, ready, bottom - foot + GAP)
	else
		f.raceHeader:Hide()
		f.bar:Hide()
		for _, row in ipairs(f.race) do
			row:Hide()
		end
		PaintPlaces(PaintReady(checklist, ready, y), bottom)
	end

	y = PaintRares(phase == "race" and c, TOP)
	PaintJang(y)
	local history = X.History()
	f.contests:SetEntries(history)
	f.contestsNote:SetShown(#history == 0)
	local r = X.Records()
	f.contestsHeader.sub:SetText(r.fastest and string.format(L["fastest 40: %s"], X.FormatWait(r.fastest)) or "")
end
X.PaintPage = Paint

-- Repaints at most twice a second: catches, bags and the clock all ask.
local pending = false
RefreshPage = function()
	if not (page and page:IsShown()) or pending then
		return
	end
	pending = true
	C_Timer.After(0.5, function()
		pending = false
		Paint()
	end)
end

-- One of your contests: its day, Tastyfish, how long 40 took, and the result.
local function CreateContest(list, i, y)
	local row = CreateFrame("Frame", nil, list)
	row:SetHeight(ROW)
	row:SetPoint("TOPLEFT", EDGE, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y) -- clear of the scroll bar
	ns.UI.RowBackground(row, i)
	row.day = Text(row)
	row.day:SetPoint("LEFT", PAD, 0)
	row.result = Text(row)
	row.result:SetPoint("RIGHT", -PAD, 0)
	row.result:SetJustifyH("RIGHT")
	row.time = Text(row)
	row.time:SetPoint("RIGHT", -90, 0)
	row.time:SetJustifyH("RIGHT")
	row.caught = Text(row)
	row.caught:SetPoint("RIGHT", -190, 0)
	row.caught:SetJustifyH("RIGHT")
	row:EnableMouse(true)
	row:SetScript("OnEnter", function(self)
		local c = self.contest
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(ns.Date("%d %b %Y", c.start), 1, 0.82, 0)
		GameTooltip:AddLine(X.Facts(c) .. ".", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	return row
end

local function PaintContest(row, c)
	row.contest = c
	row.day:SetText(ns.Date("%d %b", c.start))
	row.caught:SetText(string.format("%d", c.caught or 0))
	row.time:SetText(c.goalTime and string.format(L["40 in %s"], X.FormatWait(c.goalTime)) or GREY .. "-|r")
	row.result:SetText(c.won and GOOD .. L["won|r"] or GREY .. L["no prize|r"])
end

-- A section header with words at its right, in header.sub.
local function Header(parent, text)
	local h = ns.UI.SectionHeader(parent, 0)
	h.text:SetText(text)
	h.sub = h:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	h.sub:SetPoint("RIGHT", -10, 0)
	return h
end

local function Note(parent, text)
	local note = Text(parent)
	note:SetTextColor(0.66, 0.66, 0.66)
	note:SetWordWrap(true)
	note:SetPoint("RIGHT", -EDGE - 4, 0)
	note:SetText(text)
	return note
end

local function CreatePage()
	local UI = ns.UI
	local f, inset = UI.CreatePage("OneCastContestFrame", L["Fishing Extravaganza"], ItemIcon(X.TASTYFISH))
	page = f

	f.tiles = {}
	local width = math.floor((UI.PAGE_WIDTH - 10 - 2 * EDGE - 15) / 4)
	for i = 1, 4 do
		local tile = UI.StatTile(inset, i, -GAP)
		tile:SetWidth(width)
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", EDGE + (i - 1) * (width + 5), -GAP)
		tile.value:SetWidth(width - 10)
		tile.caption:SetWidth(width - 10)
		f.tiles[i] = tile
	end

	local strip = CreateFrame("Frame", nil, inset)
	UI.RowBackground(strip, 1)
	Place(strip, inset, GAP + TILE + 6, STRIP)
	local waypoint = UI.HeaderButton(strip)
	waypoint:SetPoint("RIGHT", -4, 0)
	waypoint:SetLabel(nil, L["Waypoint: Booty Bay"])
	waypoint:SetScript("OnClick", BoothWaypoint)
	waypoint:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L["Waypoint: Booty Bay"], 1, 0.82, 0)
		GameTooltip:AddLine(L["Riggle Bassbait takes the Tastyfish on the dock; Fishbot 5000 and Jang are with him."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	waypoint:SetScript("OnLeave", GameTooltip_Hide)
	strip.text = Text(strip)
	strip.text:SetPoint("LEFT", PAD, 0)
	strip.text:SetPoint("RIGHT", waypoint, "LEFT", -8, 0)
	strip.text:SetWordWrap(false)
	strip:EnableMouse(true)
	strip:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Fishing Extravaganza"], 1, 0.82, 0)
		GameTooltip:AddLine(string.format(L["Catch %d Speckled Tastyfish in Stranglethorn Vale and bring them to Riggle Bassbait in Booty Bay. The first %d win."], X.GOAL, X.WINNERS), 1, 1, 1, true)
		GameTooltip:AddLine(L["Winners get the Arcanite Fishing Pole, a coin for one of Jang's prizes and a title for a week."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	strip:SetScript("OnLeave", GameTooltip_Hide)
	strip.waypoint = waypoint
	f.strip = strip

	f.left = CreateFrame("Frame", nil, inset)
	f.left:SetPoint("TOPLEFT")
	f.left:SetPoint("BOTTOMRIGHT", inset, "BOTTOM", 0, 0)
	f.right = CreateFrame("Frame", nil, inset)
	f.right:SetPoint("TOPLEFT", inset, "TOP", 0, 0)
	f.right:SetPoint("BOTTOMRIGHT")
	local Left, R = f.left, f.right

	f.raceHeader = Header(Left, L["The race"])
	f.bar = UI.RankBar(Left, L["Tastyfish in your bags"])
	f.bar:SetScript("OnEnter", nil) -- its tooltip is the Fishing skill's
	f.race = UI.Lines(Left, 2 + #X.RARE_ORDER)

	f.readyHeader = Header(Left, L["Get ready"])
	f.ready = UI.Lines(Left, 5, function(self)
		if self.open then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			self.open[2]()
		end
	end)

	f.spotsHeader = Header(Left, L["Where Tastyfish schools appear"])
	f.spotsHeader.sub:SetText(SOFT .. L["Classic data"] .. "|r")
	f.spots = UI.Lines(Left, PLACE_ROWS, function(self)
		local w = self.where
		if w then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			ns.UI.ShowOnMap(w[1], w[2], w[3], self.label:GetText())
		end
	end)
	f.spotsNote = Note(Left, L["None caught yet. They bite from schools along Stranglethorn's coasts during the contest: your best spots show here, from your own catches."])

	f.rareHeader = Header(R, L["Rare fish"])
	f.rareHeader.sub:SetText(SOFT .. L["Fishbot 5000 gives"] .. "|r")
	f.rares = UI.Lines(R, #X.RARE_ORDER, BoothWaypoint)

	f.jangHeader = Header(R, L["Jang's prizes"])
	f.jang = UI.Lines(R, 2 + #X.JANG)
	f.coin = table.remove(f.jang, 1) -- the first line: then the prizes, and the leftovers
	f.leftover = table.remove(f.jang)

	f.contestsHeader = Header(R, L["Your contests"])
	local y = TOP + 26 + #X.RARE_ORDER * ROW + GAP + 26 + (2 + #X.JANG) * ROW + GAP
	y = PlaceHeader(f.contestsHeader, y)
	f.contests = UI.ScrollList(R, y, UI.PAGE_HEIGHT - 88 - GAP - y, ROW, CreateContest, PaintContest)
	f.contestsNote = Note(R, L["Your Tastyfish, pace and result show here when you fish a contest."])
	f.contestsNote:SetPoint("TOPLEFT", EDGE + 4, -y - 4)

	-- The clock and the bags change while it's open.
	local since = 0
	f:SetScript("OnUpdate", function(_, elapsed)
		since = since + elapsed
		if since >= 5 then
			since = 0
			Paint()
		end
	end)
	f:SetScript("OnShow", Paint)
	f:Hide()
	ns.Hub.Attach("contest", f)
	return f
end

-- The Extravaganza page, from the window's tab or /onecast contest.
function X.ShowPage()
	page = page or CreatePage()
	if page:IsShown() then
		Paint()
	else
		page:Show() -- and paints
	end
end
