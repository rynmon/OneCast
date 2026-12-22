-- What's biting now: the fish that keep hours or a season, how long each goes on, a word when one
-- you're waiting for starts, and the page.
--
-- Classic's water changes four times a day, at 0:00, 6:00, 12:00 and 18:00 realm time. Most fish
-- don't mind. The hours below are from players' long counts in Classic (legacy-wow.com's eighteen
-- hours at Feathermoon, and the guides after it); your own catches overrule a "never".

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local B = {}
ns.Biting = B

local NONE, FEW, SOME, BEST = 0, 1, 2, 3
local BLOCK = 6 -- hours

-- Each fish's four blocks of the day, from midnight; and the season it bites in: "winter" from
-- autumn to spring and gone in summer, "summer" the other way round.
B.FISH = {
	{ id = 13759, hours = { BEST, SOME, NONE, SOME } }, -- Raw Nightfin Snapper
	{ id = 13760, hours = { NONE, SOME, BEST, SOME } }, -- Raw Sunscale Salmon
	{ id = 13422, hours = { BEST, SOME, FEW, SOME } }, -- Stonescale Eel
	{ id = 13755, hours = { FEW, SOME, BEST, SOME }, season = "winter" }, -- Raw Winter Squid
	{ id = 13756, hours = { FEW, SOME, BEST, SOME }, season = "summer" }, -- Raw Summer Bass
}
local BY_ID = {}
for _, fish in ipairs(B.FISH) do
	BY_ID[fish.id] = fish
end

-- How much of an average hour's catch each level brings, and a season's ends against its height.
local WEIGHT = { [NONE] = 0, [FEW] = 0.5, [SOME] = 1, [BEST] = 1.7 }
local SEASON_WEIGHT = { full = 1, part = 0.5, out = 0 }

-- The year's quarters by the day each starts, as month * 100 + day.
local WINTER, SPRING, SUMMER, AUTUMN = 1221, 321, 621, 923
local DATE = ns.Retranslate({ [WINTER] = L["21 December"], [SPRING] = L["21 March"], [SUMMER] = L["21 June"], [AUTUMN] = L["23 September"] })

-- The clock --------------------------------------------------------------------------------

-- Realm time: the hour and minute, or nil before the game knows.
local function Clock()
	local hour, minute = GetGameTime()
	if type(hour) ~= "number" then
		return nil
	end
	return hour, minute or 0
end

local function BlockOf(hour)
	return math.floor(hour / BLOCK) + 1
end

-- "18:00", or "6:00 PM": when a block starts.
local function StartText(block)
	return ns.Clock(string.format("%02d:00", (block - 1) * BLOCK))
end

-- A fish's season today: "full", "part" (the quarter before or after) or "out"; the day that
-- changes, in words; and for "part", whether it's the quarter before. Nil for one that bites all
-- year, or with no calendar yet.
local function Season(fish)
	local t = fish.season and C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
	if not (t and t.month and t.monthDay) then
		return nil
	end
	local day = t.month * 100 + t.monthDay
	local winter = fish.season == "winter"
	if day >= WINTER or day < SPRING then
		return winter and "full" or "out", DATE[SPRING]
	elseif day < SUMMER then
		return "part", DATE[SUMMER], not winter
	elseif day < AUTUMN then
		return winter and "out" or "full", DATE[AUTUMN]
	end
	return "part", DATE[WINTER], winter
end

-- How many times your account has caught it in this block of the day.
local function CaughtIn(id, block)
	return ns.Collection.CaughtAt(id, (block - 1) * BLOCK, block * BLOCK - 1)
end

-- How it bites in a block of the day, season aside.
local function InBlock(fish, block)
	local level = fish.hours[block]
	if level == NONE and CaughtIn(fish.id, block) > 0 then
		return FEW
	end
	return level
end

-- How a fish bites now: { level, block, left (seconds until that changes), better (the next block
-- it bites more in), wait (seconds to that), season, date, rising (as Season gives them) }.
local function Now(fish)
	local hour, minute = Clock()
	if not hour then
		return nil
	end
	local block = BlockOf(hour)
	local toNext = (block * BLOCK - hour) * 3600 - minute * 60
	local now = { block = block, level = InBlock(fish, block) }
	for i = 1, 3 do
		local ahead = (block - 1 + i) % 4 + 1
		local level, wait = InBlock(fish, ahead), toNext + (i - 1) * BLOCK * 3600
		if not now.left and level ~= now.level then
			now.left = wait
		end
		if not now.better and level > now.level then
			now.better, now.wait = ahead, wait
		end
	end
	now.season, now.date, now.rising = Season(fish)
	if now.season == "out" then
		now.level = NONE
	end
	return now
end

-- For the rest of OneCast --------------------------------------------------------------------

-- How much more or less than usual this one bites now: 1 for a fish that keeps no hours, 0 for not
-- at all. `hoursOnly`: leave a season's slow ends out of it, for numbers caught lately.
function B.Weight(id, hoursOnly)
	local fish = BY_ID[id]
	local now = fish and Now(fish)
	if not now then
		return 1
	end
	return WEIGHT[now.level] * (not hoursOnly and now.season and SEASON_WEIGHT[now.season] or 1)
end

-- When it bites, in a sentence or two; nil for one that's always about.
function B.Describe(id)
	local fish = BY_ID[id]
	if not fish then
		return nil
	end
	local best, worst = 1, 1
	for block = 2, 4 do
		best = fish.hours[block] > fish.hours[best] and block or best
		worst = fish.hours[block] < fish.hours[worst] and block or worst
	end
	local text = string.format(fish.hours[worst] == NONE
		and L["In Classic it bites best from %s to %s and not at all from %s to %s, realm time."]
		or L["In Classic it bites best from %s to %s and least from %s to %s, realm time."],
		StartText(best), StartText(best % 4 + 1), StartText(worst), StartText(worst % 4 + 1))
	if fish.season == "winter" then
		text = text .. " " .. L["It's a winter fish, gone from 21 June to 22 September."]
	elseif fish.season == "summer" then
		text = text .. " " .. L["It's a summer fish, gone from 21 December to 20 March."]
	end
	return text
end

-- The words for a fish's state, and their colour.
local GREEN, GOLD, TAN, GREY = { 0.35, 0.9, 0.35 }, { 1, 0.82, 0 }, { 0.72, 0.66, 0.55 }, { 0.62, 0.62, 0.62 }
local COLOUR = { [NONE] = GREY, [FEW] = TAN, [SOME] = GOLD, [BEST] = GREEN } -- green only at its best
local LEVEL_NAME = ns.Retranslate({ [NONE] = L["Not biting"], [FEW] = L["A few bite"], [SOME] = L["Biting"], [BEST] = L["At its best"] })

local function StateText(now)
	local wait = now.wait and ns.Extravaganza.FormatWait(now.wait)
	if now.season == "out" then
		return string.format(L["Out of season until %s"], now.date)
	elseif now.level == BEST then
		return string.format(L["At its best for another %s"], ns.Extravaganza.FormatWait(now.left))
	elseif now.level == SOME then
		return string.format(L["Biting. At its best from %s, in %s"], StartText(now.better), wait)
	elseif now.level == FEW then
		return string.format(L["A few bite. Better from %s, in %s"], StartText(now.better), wait)
	end
	return string.format(L["Not biting. Back at %s, in %s"], StartText(now.better), wait)
end

-- The same for the page, which says once at the top how long until the water changes.
local function ShortState(now)
	if now.season == "out" then
		return StateText(now)
	elseif now.level == BEST then
		return string.format(L["At its best until %s"], StartText((now.block + math.floor(now.left / 3600 / BLOCK)) % 4 + 1))
	end
	return string.format(now.level == SOME and L["Biting. At its best from %s"] or now.level == FEW and L["A few bite. Better from %s"]
		or L["Not biting. Back at %s"], StartText(now.better))
end

local function SeasonText(now)
	if now.season == "full" then
		return string.format(L["In season until %s"], now.date)
	elseif now.season == "part" then
		return string.format(now.rising and L["Fewer about until its season, from %s"] or L["Fewer about, and gone from %s"], now.date)
	end
	return nil
end

-- How one bites now, in words, with its season where that makes fewer of them; nil for a fish
-- that keeps no hours.
function B.NowText(id)
	local now = BY_ID[id] and Now(BY_ID[id])
	if not now then
		return nil
	end
	return StateText(now) .. (now.season == "part" and "  ·  " .. SeasonText(now) or "")
end

-- The same in a few words, with its colour, for an item's tooltip: "At its best until 18:00".
function B.ShortText(id)
	local now = BY_ID[id] and Now(BY_ID[id])
	if now then
		return ShortState(now), COLOUR[now.level]
	end
end

local function Name(id)
	return ns.ItemName(id, ns.FISH_BY_ID[id] and ns.FISH_BY_ID[id].name)
end

-- The zones you could catch it in with your Fishing: the one you're in first, then where it's
-- commonest by Classic's odds; and whether you're in one.
local function Where(id, here, reach)
	local list, seen = {}, {}
	local fish, odds = ns.FISH_BY_ID[id], ns.ODDS[id] and ns.ODDS[id].water or {}
	local function Add(zone)
		if not seen[zone] and (reach[zone] or zone == here) then
			seen[zone] = true
			list[#list + 1] = { zone = zone, share = odds[zone] or 0 }
		end
	end
	for _, zone in ipairs(fish and fish.zones or {}) do
		Add(zone)
	end
	for zone in pairs(odds) do
		Add(zone)
	end
	table.sort(list, function(x, y)
		if (x.zone == here) ~= (y.zone == here) then
			return x.zone == here
		elseif x.share ~= y.share then
			return x.share > y.share
		end
		return x.zone < y.zone
	end)
	return list, here and seen[here] or false
end

-- Alerts ----------------------------------------------------------------------------------
-- A fish you've ticked: a card and a line in chat when it starts biting, and when it's at its best.

local page
local before = {} -- how each ticked fish was biting at the last look, as Now gives it

local function Watched(id)
	return ns.db and ns.db.biteWatch and ns.db.biteWatch[id] or false
end

local function Tick()
	if not ns.db then
		return
	end
	for _, fish in ipairs(B.FISH) do
		local now = Watched(fish.id) and Now(fish) or nil
		local was = before[fish.id]
		before[fish.id] = now
		-- Only when the hours change it: not for a catch of yours that shows a "never" wrong.
		if now and was and now.block ~= was.block and now.level > was.level and (now.level == BEST or was.level == NONE) and ns.db.biteAlerts ~= false then
			local text = StateText(now)
			ns.Print(Name(fish.id) .. ": " .. text .. ".")
			if ns.Mini then
				ns.Mini.NoticeCard({ header = now.level == BEST and L["At its best now"] or L["Biting now"], title = Name(fish.id), text = text,
					icon = C_Item.GetItemIconByID(fish.id), hint = L["Click: see what's biting. Right-click: dismiss."], open = B.ShowPage })
			end
		end
	end
	if page and page:IsShown() then
		B.Paint()
	end
	ns.Book.RefreshBiting()
end
B.Tick = Tick

-- The page --------------------------------------------------------------------------------
-- What bites where you are, with what an hour of it is worth; beside it, the zones to go to now for the
-- fish that keep hours; and under both, those fish, each with its day drawn as four bars, and one line down
-- through them all where the day is now.

local HEIGHT = ns.UI.PAGE_HEIGHT - 92 -- inside the window's frame
local EDGE, GAP, HEADER = 10, 8, 24
local UNDER = GAP + HEADER + 4 -- where what's under a header starts
local HERE_WIDTH = 480
local FISH_HEIGHT = 40
local FISH_TOP = HEIGHT - EDGE - #B.FISH * FISH_HEIGHT - HEADER - 4 -- the fishes' header
local LIST_HEIGHT = FISH_TOP - GAP - UNDER
local DAY_WIDTH, DAY_RIGHT, BAR_HEIGHT = 256, 48, 24 -- the drawing of the day, and its tallest bar
local HEIGHT_OF = { [NONE] = 2, [FEW] = 7, [SOME] = 14, [BEST] = BAR_HEIGHT }
local RARE, WORTH_SAYING = 0.01, 0.02 -- under this share of the catch, and of its worth, a fish is folded away
local openRare -- they're listed one by one

local function OpenFish(id)
	ns.Book.Show()
	ns.Book.ShowFish(id)
end

-- A fish's day, block by block, with its season: for its card here and its page in the collection.
function B.FillTooltip(id)
	local fish = BY_ID[id]
	local now = fish and Now(fish)
	if not now then
		return
	end
	GameTooltip:SetText(Name(id), 1, 0.82, 0)
	for block = 1, 4 do
		local level, mine = InBlock(fish, block), CaughtIn(fish.id, block)
		local c = COLOUR[level]
		GameTooltip:AddDoubleLine(StartText(block) .. " - " .. StartText(block % 4 + 1),
			LEVEL_NAME[level] .. (mine > 0 and string.format(L[" (you've caught %d)"], mine) or ""), 1, 1, 1, c[1], c[2], c[3])
	end
	local season = now.season == "out" and StateText(now) or SeasonText(now)
	if season then
		GameTooltip:AddLine(season, 1, 1, 1, true)
	end
	GameTooltip:AddLine(L["Realm time. The hours are Classic's, with your own catches added."], 0.6, 0.6, 0.6, true)
end

local function CardTooltip(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	B.FillTooltip(self.fish.id)
	GameTooltip:AddLine(L["Click: open its page in the collection."], 0.6, 0.8, 1, true)
	GameTooltip:Show()
end

local function CreateFishRow(parent, i)
	local c = CreateFrame("Button", nil, parent)
	c:SetHeight(FISH_HEIGHT)
	ns.UI.RowBackground(c, i)
	c:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	c.icon = ns.UI.Icon(c, 28)
	c.icon:SetPoint("LEFT", 6, 0)
	c.name = ns.UI.Text(c)
	c.name:SetPoint("TOPLEFT", 44, -7)
	c.state = ns.UI.Text(c)
	c.state:SetPoint("TOPLEFT", 44, -22)
	for _, fs in ipairs({ c.name, c.state }) do
		fs:SetWidth(220)
		fs:SetWordWrap(false)
	end
	c.where = ns.UI.Text(c, "OneCastFontDisableSmall")
	c.where:SetPoint("LEFT", 272, 0)
	c.where:SetPoint("RIGHT", -DAY_WIDTH - DAY_RIGHT - 12, 0)
	c.where:SetWordWrap(true)
	c.where:SetMaxLines(2)
	-- Its day: four bars, taller for more, so it reads without the colours.
	local width = DAY_WIDTH / 4
	c.bars = {}
	for block = 1, 4 do
		local bar = c:CreateTexture(nil, "ARTWORK")
		bar:SetPoint("BOTTOMLEFT", c, "BOTTOMRIGHT", -DAY_RIGHT - DAY_WIDTH + (block - 1) * width, 8)
		bar:SetWidth(width - 2)
		c.bars[block] = bar
	end
	-- A bell, lit while it's to tell you.
	c.bell = CreateFrame("Button", nil, c)
	c.bell:SetSize(24, 24)
	c.bell:SetPoint("RIGHT", -10, 0)
	c.bell.icon = ns.UI.Icon(c.bell, 22)
	c.bell.icon:SetPoint("CENTER")
	c.bell.border = c.bell:CreateTexture(nil, "OVERLAY")
	c.bell.border:SetAllPoints(c.bell.icon)
	c.bell.border:SetTexture("Interface\\Common\\WhiteIconFrame")
	c.bell.icon:SetTexture("Interface\\Icons\\INV_Misc_Bell_01")
	c.bell:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	function c.bell:Light()
		local on = Watched(c.fish.id)
		self.icon:SetDesaturated(not on)
		self.icon:SetAlpha(on and 1 or 0.8)
		self.border:SetVertexColor(on and 1 or 0.45, on and 0.82 or 0.42, on and 0 or 0.36)
	end
	local function BellTooltip(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L["Tell me when it bites"])
		GameTooltip:AddLine(L["A card and a line in chat when it starts biting, and when it's at its best."], 1, 1, 1, true)
		if ns.db.biteAlerts == false then
			GameTooltip:AddLine(L["These alerts are off in Options > Alerts."], 1, 0.3, 0.3, true)
		end
		GameTooltip:AddLine(Watched(c.fish.id) and L["Click: stop telling me"] or L["Click: tell me"], 0.6, 0.8, 1, true)
		GameTooltip:Show()
	end
	c.bell:SetScript("OnClick", function(self)
		local fish = c.fish
		local on = not Watched(fish.id) or nil
		ns.db.biteWatch = ns.db.biteWatch or {}
		ns.db.biteWatch[fish.id] = on
		before[fish.id] = on and Now(fish) or nil
		PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		self:Light()
		BellTooltip(self)
	end)
	c.bell:SetScript("OnEnter", BellTooltip)
	c.bell:SetScript("OnLeave", GameTooltip_Hide)
	c:SetScript("OnEnter", CardTooltip)
	c:SetScript("OnLeave", GameTooltip_Hide)
	c:SetScript("OnClick", function(self)
		OpenFish(self.fish.id)
	end)
	return c
end

-- `here`: the zone you're in, if this one bites there now.
local function PaintFishRow(c, fish, now, here, reach)
	c.fish = fish
	local out = now.season == "out"
	local colour = COLOUR[now.level]
	c.icon:SetTexture(C_Item.GetItemIconByID(fish.id))
	c.icon:SetDesaturated(now.level == NONE)
	c.icon:SetAlpha(out and 0.5 or 1)
	c.name:SetText((out and "|cff9d9d9d" or "|cffffd100") .. Name(fish.id) .. "|r"
		.. (now.season == "part" and "  |cff9d9d9d" .. L["fewer about"] .. "|r" or ""))
	c.state:SetText(ShortState(now))
	if now.level == SOME then
		c.state:SetTextColor(1, 1, 1)
	else
		c.state:SetTextColor(colour[1], colour[2], colour[3])
	end
	local zones, isHere = Where(fish.id, here, reach)
	local names = {}
	for i = 1, math.min(3, #zones) do
		names[i] = zones[i].zone
	end
	if isHere then
		names[1] = "|cff59e659" .. string.format(L["Here in %s"], names[1]) .. "|r"
	end
	local more = #zones - #names
	c.where:SetText(#names == 0 and L["Not in reach of your Fishing yet"]
		or table.concat(names, ", ") .. (more > 0 and string.format(L[" +%d more"], more) or ""))
	c.where:SetAlpha(out and 0.6 or 1)
	for block, bar in ipairs(c.bars) do
		local level = out and NONE or InBlock(fish, block)
		local shade = level == BEST and GREEN or level == NONE and GREY or GOLD
		bar:SetHeight(HEIGHT_OF[level])
		bar:SetColorTexture(shade[1], shade[2], shade[3], block == now.block and 0.9 or 0.35)
	end
	c.bell:Light()
end

-- The fish that keep hours, the best biting first, and those out of season last. `bites`: what bites
-- where you are now, as BitesHere gives it.
local function PaintFish(here, bites, reach)
	local list, found = {}, {}
	for _, bite in ipairs(bites) do
		found[bite.id] = true
	end
	for i, fish in ipairs(B.FISH) do
		local now = Now(fish)
		if now then
			list[#list + 1] = { fish = fish, now = now, index = i, wait = now.season == "out" and math.huge or now.level == BEST and 0 or now.wait or 0 }
		end
	end
	table.sort(list, function(x, y)
		if (x.now.season == "out") ~= (y.now.season == "out") then
			return y.now.season == "out"
		elseif x.now.level ~= y.now.level then
			return x.now.level > y.now.level
		elseif x.wait ~= y.wait then
			return x.wait < y.wait
		end
		return x.index < y.index
	end)
	for i, row in ipairs(page.fish) do
		local entry = list[i]
		row:SetShown(entry ~= nil)
		if entry then
			PaintFishRow(row, entry.fish, entry.now, found[entry.fish.id] and here or nil, reach)
		end
	end
	local hour, minute = Clock()
	page.line:SetShown(hour ~= nil)
	if hour then
		page.line:SetPoint("TOP", page.fishHeader, "BOTTOMRIGHT", -DAY_RIGHT - DAY_WIDTH + (hour + minute / 60) / 24 * DAY_WIDTH, 0)
	end
	for block, label in ipairs(page.times) do
		label:SetText(StartText(block))
	end
end

-- Everything that bites in a zone now, commonest first: { { id, share, worth }, ... }, whose numbers, and
-- what all an hour's catch is worth. The shares are of what's caught, so with Luremaster's extra fish
-- in the numbers they still make a whole.
local function BitesHere(zone, priced)
	local list, mix, source = {}, nil, nil
	if zone then
		mix, source = ns.Plan.Mix(zone)
	end
	local total, rate, worth = 0, priced and mix and ns.Plan.Pace(zone) or 0, 0
	for _, share in pairs(mix or {}) do
		total = total + share
	end
	for id, share in pairs(mix or {}) do
		local gold = priced and ns.Plan.Price(id) * share * rate or 0
		worth = worth + gold
		if ns.FISH_BY_ID[id] and share > 0 then
			list[#list + 1] = { id = id, share = share / total, worth = gold }
		end
	end
	table.sort(list, function(x, y)
		if x.share ~= y.share then
			return x.share > y.share
		end
		return x.id < y.id
	end)
	return list, source, worth
end

-- The zones in reach where the fish that keep hours bite most now, best first. Each: { zone, share (of them all together), fish = { { id, share }, ... } most first }.
local function BestPlaces(reach)
	local list = {}
	for zone in pairs(reach) do
		local place = { zone = zone, share = 0, fish = {} }
		for _, bite in ipairs((BitesHere(zone))) do
			local now = BY_ID[bite.id] and Now(BY_ID[bite.id])
			if now and now.level >= SOME then
				place.share = place.share + bite.share
				place.fish[#place.fish + 1] = bite
			end
		end
		if #place.fish > 0 then
			list[#list + 1] = place
		end
	end
	table.sort(list, function(x, y)
		if x.share ~= y.share then
			return x.share > y.share
		end
		return x.zone < y.zone
	end)
	return list
end

local function Percent(share)
	return share >= 0.01 and string.format("%.0f%%", share * 100) or "<1%"
end

local SOURCE = ns.Retranslate({ you = L["by your own catches"], players = L["by other players' catches"], classic = L["by Classic's odds"] })

-- What bites here as the list's entries: those too rare to count on, and worth little, in one that opens.
local function HereEntries(list, worth)
	local entries, rare = {}, {}
	for _, bite in ipairs(list) do
		local now = BY_ID[bite.id] and Now(BY_ID[bite.id])
		local entry = { id = bite.id, name = Name(bite.id), best = now and now.level == BEST, share = bite.share, worth = bite.worth,
			cells = { "", Percent(bite.share), bite.worth > 0 and bite.worth or "" } }
		table.insert(bite.share < RARE and bite.worth <= worth * WORTH_SAYING and rare or entries, entry)
	end
	if #rare < 3 then
		for _, entry in ipairs(rare) do
			entries[#entries + 1] = entry
		end
	else
		local share, gold = 0, 0
		for _, entry in ipairs(rare) do
			share, gold = share + entry.share, gold + entry.worth
		end
		entries[#entries + 1] = { group = true, name = string.format(L["%d rare ones"], #rare), cells = { "", Percent(share), gold > 0 and gold or "" } }
		for _, entry in ipairs(openRare and rare or {}) do
			entry.child = true
			entries[#entries + 1] = entry
		end
	end
	ns.Stats.EvenWorth(entries)
	return entries
end

local function PaintHere(row, entry)
	ns.Stats.SetRight(row, entry)
	row.group, row.itemID, row.itemName = entry.group, entry.id, entry.name
	row.note = entry.id and L["Its share of the catch, and what an hour of it is worth, at this time of day."] or nil
	local color = entry.id and ns.Stats.QualityColor(C_Item.GetItemQualityByID(entry.id))
	local r, g, b = color and color.r or 1, color and color.g or 1, color and color.b or 1
	if entry.group then
		r, g, b = 0.72, 0.66, 0.55
		row.border:SetAlpha(0)
	end
	row.icon:SetTexture(entry.id and C_Item.GetItemIconByID(entry.id) or "Interface\\Icons\\INV_Misc_Bag_08")
	row.border:SetVertexColor(r, g, b)
	row.name:SetText(entry.name .. (entry.best and "  |cff59e659" .. LEVEL_NAME[BEST] .. "|r" or ""))
	row.name:SetTextColor(r, g, b)
end

local function PaintPlace(row, place)
	row.place = place
	row.name:SetText(place.zone .. (place.zone == ns.Stats.CurrentZone() and " |TInterface\\COMMON\\Indicator-Green:14:14|t" or ""))
	row.share:SetText(Percent(place.share))
	for n, icon in ipairs(row.fish) do
		local fish = place.fish[n]
		icon:SetShown(fish ~= nil)
		if fish then
			icon:SetTexture(C_Item.GetItemIconByID(fish.id))
		end
	end
end

function B.Paint()
	local hour, minute = Clock()
	local here = ns.Stats.CurrentZone()
	local reach = ns.Plan.InReach()
	if hour then
		local block = BlockOf(hour)
		page.summary:SetText(string.format(L["It's %s, realm time. The water changes at %s, in %s."], ns.Clock(string.format("%02d:%02d", hour, minute)),
			StartText(block % 4 + 1), ns.Extravaganza.FormatWait((block * BLOCK - hour) * 3600 - minute * 60)))
	else
		page.summary:SetText("")
	end
	local list, source, worth = BitesHere(here, true)
	PaintFish(here, list, reach)
	page.here.text:SetText(here and string.format(L["Biting in %s now"], here) or L["Biting here now"])
	page.source:SetText(source and SOURCE[source] or "")
	page.worth:SetText(#list > 0 and worth > 0 and string.format(L["%s an hour"], ns.Plan.OpenText(worth, here, source)) or "")
	page.note:SetShown(#list == 0)
	page.bites:SetEntries(HereEntries(list, worth), page.zone ~= here)
	page.zone = here

	local places = BestPlaces(reach)
	page.places:SetEntries(places)
	page.noPlaces:SetShown(#places == 0)
end

-- The stats window's own row, with its clicks and tooltip; the one for the rare ones opens.
local function CreateHereRow(list, i, y)
	local row = ns.UI.ItemRow(list, i, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y)
	local click = row:GetScript("OnClick")
	row:SetScript("OnClick", function(self, button)
		if self.group then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			openRare = not openRare
			GameTooltip:Hide()
			B.Paint()
		else
			click(self, button)
		end
	end)
	row:HookScript("OnEnter", function(self)
		if self.group then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.itemName, 1, 0.82, 0)
			GameTooltip:AddLine(L["Each is less than one in a hundred of the catch."], 1, 1, 1, true)
			GameTooltip:AddLine(openRare and L["Click: hide them"] or L["Click: list them"], 0.6, 0.8, 1, true)
			GameTooltip:Show()
		end
	end)
	return row
end

local function CreatePlaceRow(list, i, y)
	local row = CreateFrame("Button", nil, list)
	row:SetHeight(ns.UI.ITEM_HEIGHT)
	row:SetPoint("TOPLEFT", EDGE, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y)
	ns.UI.RowBackground(row, i)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.share = ns.UI.Text(row)
	row.share:SetPoint("RIGHT", -6, 0)
	row.fish = {}
	for n = 1, #B.FISH do
		local icon = ns.UI.Icon(row, 16)
		icon:SetPoint("RIGHT", -42 - (n - 1) * 19, 0)
		row.fish[n] = icon
	end
	row.name = ns.UI.Text(row)
	row.name:SetPoint("LEFT", 6, 0)
	row.name:SetPoint("RIGHT", -42 - #B.FISH * 19, 0)
	row.name:SetWordWrap(false)
	row:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.place.zone, 1, 0.82, 0)
		GameTooltip:AddLine(L["How much of a catch there these should be, at this hour:"], 1, 1, 1, true)
		for _, fish in ipairs(self.place.fish) do
			GameTooltip:AddDoubleLine(Name(fish.id), Percent(fish.share), 1, 1, 1, 1, 1, 1)
		end
		GameTooltip:AddLine(L["Click: plan for this zone."], 0.6, 0.8, 1, true)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	row:SetScript("OnClick", function(self)
		ns.Plan.ShowPage(self.place.zone)
	end)
	return row
end

local function CreatePage()
	local UI = ns.UI
	local f, inset = UI.CreatePage("OneCastBitingFrame", L["What's biting now"], "Interface\\Icons\\INV_Misc_PocketWatch_01")

	f.summary = UI.Text(f)
	f.summary:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 62, 6)

	-- Where you are, and beside it where to go.
	local left = CreateFrame("Frame", nil, inset)
	left:SetPoint("TOPLEFT")
	left:SetSize(HERE_WIDTH, FISH_TOP)
	f.here = UI.SectionHeader(left, -GAP)
	f.source = UI.Text(f.here, "OneCastFontDisableSmall")
	f.source:SetPoint("LEFT", f.here.text, "RIGHT", 8, 0)
	f.worth = UI.Text(f.here)
	f.worth:SetPoint("RIGHT", -10, 0)
	f.bites = UI.ScrollList(left, UNDER, LIST_HEIGHT, UI.ITEM_HEIGHT, CreateHereRow, PaintHere)
	f.bites.painted = ns.Stats.AlignRows
	f.note = UI.Text(left)
	f.note:SetPoint("TOPLEFT", EDGE + 4, -UNDER - 6)
	f.note:SetPoint("RIGHT", -EDGE, 0)
	f.note:SetWordWrap(true)
	f.note:SetText(L["OneCast doesn't know what bites here yet. Fish here a while, and it will."])

	local right = CreateFrame("Frame", nil, inset)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT")
	right:SetPoint("BOTTOMRIGHT", inset, "TOPRIGHT", 0, -FISH_TOP)
	UI.SectionHeader(right, -GAP).text:SetText(L["Best zones for the fish below"])
	f.places = UI.ScrollList(right, UNDER, LIST_HEIGHT, UI.ITEM_HEIGHT, CreatePlaceRow, PaintPlace)
	f.noPlaces = UI.Text(right)
	f.noPlaces:SetPoint("TOPLEFT", EDGE + 4, -UNDER - 6)
	f.noPlaces:SetPoint("RIGHT", -EDGE, 0)
	f.noPlaces:SetWordWrap(true)
	f.noPlaces:SetText(L["None of them bite in reach of your Fishing right now."])

	-- The fish that keep hours, the day's times over their bars.
	f.fishHeader = UI.SectionHeader(inset, -FISH_TOP)
	f.fishHeader.text:SetText(L["Fish that keep hours"])
	f.times = {}
	for block = 1, 4 do
		local label = UI.Text(f.fishHeader, "OneCastFontDisableSmall")
		label:SetPoint("LEFT", f.fishHeader, "RIGHT", -DAY_RIGHT - DAY_WIDTH + (block - 1) * DAY_WIDTH / 4, 0)
		f.times[block] = label
	end
	f.fish = {}
	for i = 1, #B.FISH do
		local row = CreateFishRow(inset, i)
		UI.Place(row, inset, FISH_TOP + HEADER + 4 + (i - 1) * FISH_HEIGHT)
		f.fish[i] = row
	end
	-- Over the rows, so it runs unbroken.
	local over = CreateFrame("Frame", nil, inset)
	over:SetAllPoints()
	over:SetFrameLevel((f.fish[1]:GetFrameLevel() or 1) + 5)
	f.line = over:CreateTexture(nil, "OVERLAY")
	f.line:SetSize(2, #B.FISH * FISH_HEIGHT + 4)
	f.line:SetColorTexture(1, 1, 1, 0.8)

	-- Where you are can change while it's open, and prices and names arrive late; the time, Tick sees to.
	local waiting = false
	f:SetScript("OnEvent", function(self, _, _, success)
		if waiting or success == false or not self:IsShown() then
			return
		end
		waiting = true
		C_Timer.After(0.3, function()
			waiting = false
			if self:IsShown() then
				B.Paint()
			end
		end)
	end)
	f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	f:RegisterEvent("ITEM_DATA_LOAD_RESULT")

	f:Hide()
	ns.Hub.Attach("biting", f)
	return f
end

-- The page, from the window's tab, a card, the minimap button's menu or /onecast biting.
function B.ShowPage()
	page = page or CreatePage()
	page:Show()
	B.Paint()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
	C_Timer.After(7, function()
		Tick() -- how each stands at login: only a change after this says anything
		C_Timer.NewTicker(30, Tick)
	end)
end)
