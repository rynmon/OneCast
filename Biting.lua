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
local GREEN, GOLD, ORANGE, GREY = { 0.35, 0.9, 0.35 }, { 1, 0.82, 0 }, { 0.95, 0.6, 0.25 }, { 0.62, 0.62, 0.62 }
local COLOUR = { [NONE] = GREY, [FEW] = ORANGE, [SOME] = GOLD, [BEST] = GREEN }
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
-- The fish that keep hours, each with its day drawn as four bars and a line where it is now; and
-- under them, everything that bites where you are, at this hour; or with nothing known of it, where
-- to go instead.

local WIDTH = ns.UI.PAGE_WIDTH
local EDGE, GAP, HEADER = 10, 8, 24
local CARD_HEIGHT, CARD_GAP = 62, 4
local DAY_WIDTH, BAR_HEIGHT = 240, 26 -- the drawing of the day, and its tallest bar
local ROW_HEIGHT, COLUMNS, ROWS = 24, 2, 6
local HEIGHT_OF = { [NONE] = 2, [FEW] = 8, [SOME] = 16, [BEST] = BAR_HEIGHT }

local function OpenFish(id)
	ns.Book.ShowCollection()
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

local function CreateCard(parent, fish)
	local c = CreateFrame("Button", nil, parent)
	c.fish = fish
	c:SetHeight(CARD_HEIGHT)
	local bg = c:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(1, 1, 1, 0.05)
	c:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	c.edge = c:CreateTexture(nil, "BORDER")
	c.edge:SetPoint("TOPLEFT")
	c.edge:SetPoint("BOTTOMLEFT")
	c.edge:SetWidth(3)
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetSize(40, 40)
	c.icon:SetPoint("LEFT", 12, 0)
	c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	local textWidth = WIDTH - 10 - 2 * EDGE - 62 - DAY_WIDTH - 62
	c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	c.name:SetPoint("TOPLEFT", 62, -8)
	c.state = c:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	c.state:SetPoint("TOPLEFT", 62, -26)
	c.where = c:CreateFontString(nil, "OVERLAY", "OneCastFontDisableSmall")
	c.where:SetPoint("TOPLEFT", 62, -42)
	for _, fs in ipairs({ c.name, c.state, c.where }) do
		fs:SetWidth(textWidth)
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
	end
	-- Its day: four bars, taller for more, so it reads without the colours.
	local day = CreateFrame("Frame", nil, c)
	day:SetSize(DAY_WIDTH, BAR_HEIGHT)
	day:SetPoint("TOPRIGHT", -50, -10)
	c.bars, c.labels = {}, {}
	local width = DAY_WIDTH / 4
	for block = 1, 4 do
		local bar = day:CreateTexture(nil, "ARTWORK")
		bar:SetPoint("BOTTOMLEFT", (block - 1) * width, 0)
		bar:SetWidth(width - 2)
		c.bars[block] = bar
		local label = day:CreateFontString(nil, "OVERLAY", "OneCastFontDisableSmall")
		label:SetPoint("TOPLEFT", day, "BOTTOMLEFT", (block - 1) * width, -3)
		c.labels[block] = label
	end
	c.line = day:CreateTexture(nil, "OVERLAY")
	c.line:SetSize(2, BAR_HEIGHT + 6)
	c.line:SetColorTexture(1, 1, 1, 0.95)
	c.day = day
	c.check = CreateFrame("CheckButton", nil, c, "UICheckButtonTemplate")
	c.check:SetSize(24, 24)
	c.check:SetPoint("RIGHT", -10, 0)
	c.check:SetScript("OnClick", function(self)
		local on = self:GetChecked() and true or nil
		ns.db.biteWatch = ns.db.biteWatch or {}
		ns.db.biteWatch[fish.id] = on
		before[fish.id] = on and Now(fish) or nil
		PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
	end)
	c.check:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L["Tell me when it bites"])
		GameTooltip:AddLine(L["A card and a line in chat when it starts biting, and when it's at its best."], 1, 1, 1, true)
		if ns.db.biteAlerts == false then
			GameTooltip:AddLine(L["These alerts are off in Options > Alerts."], 1, 0.3, 0.3, true)
		end
		GameTooltip:Show()
	end)
	c.check:SetScript("OnLeave", GameTooltip_Hide)
	c:SetScript("OnEnter", CardTooltip)
	c:SetScript("OnLeave", GameTooltip_Hide)
	c:SetScript("OnClick", function()
		OpenFish(fish.id)
	end)
	return c
end

local function PaintCard(c, here, reach)
	local fish, now = c.fish, Now(c.fish)
	c:SetShown(now ~= nil)
	if not now then
		return
	end
	local hour, minute = Clock()
	local colour = COLOUR[now.level]
	c.edge:SetColorTexture(colour[1], colour[2], colour[3], 0.85)
	c.icon:SetTexture(C_Item.GetItemIconByID(fish.id))
	c.icon:SetDesaturated(now.level == NONE)
	local season = SeasonText(now)
	c.name:SetText(Name(fish.id) .. (season and "  |cff9d9d9d" .. season .. "|r" or ""))
	c.state:SetText(StateText(now))
	c.state:SetTextColor(colour[1], colour[2], colour[3])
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
	for block, bar in ipairs(c.bars) do
		local level = now.season == "out" and NONE or InBlock(fish, block)
		local shade = COLOUR[level]
		c.labels[block]:SetText(StartText(block))
		bar:SetHeight(HEIGHT_OF[level])
		bar:SetColorTexture(shade[1], shade[2], shade[3], block == now.block and 0.95 or 0.4)
	end
	c.line:ClearAllPoints()
	c.line:SetPoint("BOTTOM", c.day, "BOTTOMLEFT", (hour + minute / 60) / 24 * DAY_WIDTH, -3)
	c.check:SetChecked(Watched(fish.id) and true or false)
end

-- Everything that bites in a zone now, commonest first: { { id, share }, ... }, and whose numbers.
local function BitesHere(zone)
	local list, mix, source = {}, nil, nil
	if zone then
		mix, source = ns.Plan.Mix(zone)
	end
	for id, share in pairs(mix or {}) do
		if ns.FISH_BY_ID[id] and share > 0 then
			list[#list + 1] = { id = id, share = share }
		end
	end
	table.sort(list, function(x, y)
		if x.share ~= y.share then
			return x.share > y.share
		end
		return x.id < y.id
	end)
	return list, source
end

-- For a zone nobody has recorded: the ones in reach where the fish that keep hours bite most now,
-- best first. Each: { zone, share (of them all together), fish = { { id, share }, ... } most first }.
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

function B.Paint()
	local hour, minute = Clock()
	local here = ns.Stats.CurrentZone()
	local reach = ns.Plan.InReach()
	for _, c in ipairs(page.cards) do
		PaintCard(c, here, reach)
	end
	if hour then
		local block = BlockOf(hour)
		page.summary:SetText(string.format(L["It's %s, realm time. The water changes at %s, in %s."], ns.Clock(string.format("%02d:%02d", hour, minute)),
			StartText(block % 4 + 1), ns.Extravaganza.FormatWait((block * BLOCK - hour) * 3600 - minute * 60)))
	else
		page.summary:SetText("")
	end

	local list, source = BitesHere(here)
	local places = #list == 0 and BestPlaces(reach) or {}
	local elsewhere = #places > 0
	if elsewhere then
		page.here.text:SetText(L["Best places to go now"])
		page.source:SetText(here and string.format(L["nobody has recorded %s yet"], here) or "")
	else
		page.here.text:SetText(here and string.format(L["Biting in %s now"], here) or L["Biting here now"])
		page.source:SetText(source and SOURCE[source] or "")
	end
	page.note:SetShown(#list == 0 and not elsewhere)
	for i, row in ipairs(page.rows) do
		local place, bite = places[i], list[i]
		row:SetShown((place or bite) ~= nil)
		row.place, row.id = place, bite and bite.id
		-- A fish has its icon before its name; a place, its fishes' after.
		row.icon:SetShown(not place)
		row.name:SetPoint("LEFT", place and 10 or 32, 0)
		row.name:SetPoint("RIGHT", place and -52 - #B.FISH * 22 or -52, 0)
		for n, icon in ipairs(row.fish) do
			local fish = place and place.fish[n]
			icon:SetShown(fish ~= nil)
			if fish then
				icon:SetTexture(C_Item.GetItemIconByID(fish.id))
			end
		end
		if place then
			row.share:SetText(Percent(place.share))
			row.name:SetText(place.zone)
		elseif bite then
			row.icon:SetTexture(C_Item.GetItemIconByID(bite.id))
			row.share:SetText(Percent(bite.share))
			local fish = BY_ID[bite.id]
			local now = fish and Now(fish)
			row.name:SetText(Name(bite.id) .. (now and now.level == BEST and "  |cff59e659" .. LEVEL_NAME[BEST] .. "|r" or ""))
		end
	end
	local more = #list - #page.rows
	page.more:SetShown(more > 0)
	if more > 0 then
		page.more:SetLabel("", string.format(L["+%d more in the collection"], more))
	end
end

local function CreateRow(parent, i)
	local row = CreateFrame("Button", nil, parent)
	local column, line = math.floor((i - 1) / ROWS), (i - 1) % ROWS
	local width = (WIDTH - 10 - 2 * EDGE - GAP) / COLUMNS
	row:SetSize(width, ROW_HEIGHT - 2)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", column * (width + GAP), -line * ROW_HEIGHT)
	ns.UI.RowBackground(row, line + 1)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(18, 18)
	row.icon:SetPoint("LEFT", 6, 0)
	row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	row.share = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.share:SetPoint("RIGHT", -10, 0)
	row.name = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.name:SetPoint("LEFT", 32, 0)
	row.name:SetPoint("RIGHT", -52, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.fish = {}
	for n = 1, #B.FISH do
		local icon = row:CreateTexture(nil, "ARTWORK")
		icon:SetSize(18, 18)
		icon:SetPoint("RIGHT", -52 - (n - 1) * 22, 0)
		icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		row.fish[n] = icon
	end
	row:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if self.place then
			GameTooltip:SetText(self.place.zone, 1, 0.82, 0)
			GameTooltip:AddLine(L["How much of a catch there these should be, at this hour:"], 1, 1, 1, true)
			for _, fish in ipairs(self.place.fish) do
				GameTooltip:AddDoubleLine(Name(fish.id), Percent(fish.share), 1, 1, 1, 1, 1, 1)
			end
			GameTooltip:AddLine(L["Click: see everything caught there."], 0.6, 0.8, 1, true)
		else
			GameTooltip:SetItemByID(self.id)
			GameTooltip:AddLine(L["Click: open its page in the collection."], 0.6, 0.8, 1, true)
		end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	row:SetScript("OnClick", function(self)
		if self.place then
			ns.Book.ShowCollection()
			ns.Book.ShowZoneFish(self.place.zone)
		else
			OpenFish(self.id)
		end
	end)
	return row
end

local function CreatePage()
	local UI = ns.UI
	local f, inset = UI.CreateShell("OneCastBitingFrame", L["What's biting now"], "Interface\\Icons\\INV_Misc_PocketWatch_01")
	f:SetSize(WIDTH, UI.PAGE_HEIGHT)
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	UI.RememberPosition(f, "biting")

	f.summary = f:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.summary:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 62, 6)

	local top = UI.SectionHeader(inset, -GAP)
	top.text:SetText(L["Fish that keep hours"])
	local alert = top:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	alert:SetPoint("RIGHT", -10, 0)
	alert:SetText(L["Tell me"])
	local y = GAP + HEADER + CARD_GAP
	f.cards = {}
	for i, fish in ipairs(B.FISH) do
		local c = CreateCard(inset, fish)
		c:SetPoint("TOPLEFT", inset, "TOPLEFT", EDGE, -y)
		c:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -EDGE, -y)
		f.cards[i] = c
		y = y + CARD_HEIGHT + CARD_GAP
	end

	y = y + GAP - CARD_GAP
	f.here = UI.SectionHeader(inset, -y)
	f.source = f.here:CreateFontString(nil, "OVERLAY", "OneCastFontDisableSmall")
	f.source:SetPoint("LEFT", f.here.text, "RIGHT", 8, 0)
	f.more = UI.HeaderButton(f.here)
	f.more:SetPoint("RIGHT", -2, 0)
	f.more:SetScript("OnClick", function()
		ns.Book.ShowCollection()
		ns.Book.ShowZoneFish(ns.Stats.CurrentZone())
	end)
	y = y + HEADER + CARD_GAP
	local list = CreateFrame("Frame", nil, inset)
	list:SetPoint("TOPLEFT", EDGE, -y)
	list:SetPoint("TOPRIGHT", -EDGE, -y)
	list:SetHeight(ROWS * ROW_HEIGHT)
	f.list = list
	f.rows = {}
	for i = 1, ROWS * COLUMNS do
		f.rows[i] = CreateRow(list, i)
	end
	f.note = list:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.note:SetPoint("TOPLEFT", 4, -6)
	f.note:SetText(L["OneCast doesn't know what bites here yet. Fish here a while, and it will."])

	-- Where you are can change while it's open; the time, Tick sees to.
	f:SetScript("OnEvent", function(self)
		if self:IsShown() then
			B.Paint()
		end
	end)
	f:RegisterEvent("ZONE_CHANGED_NEW_AREA")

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
