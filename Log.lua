-- The fishing log: the diary (Stats.lua, "The diary") to look back on. Every day you've fished down the
-- left, under its month, with a bar for how much you caught; on the right, what the chosen day, month or
-- all of it came to: catches, time, worth, both an hour, and its best catch, then the zones, the catch, and
-- what was inside it.
--
-- A day keeps only totals (no times, and no worth for each item), so that's all the page can say of it.
-- The diary began with 1.4: fishing from before isn't in it, as nothing kept it by day.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Log = {}
ns.Log = Log

local GREY, GREEN = "|cff9d9d9d", "|cff20ff20"
local ALL = "all" -- as `chosen`, every day; as `who`, every character

local page
local chosen -- a day (20261220), a month (202612) or ALL; nil: the newest day, whichever that is
local who    -- a character's GUID, or ALL; nil: the one you're on

-- What the diary says -----------------------------------------------------------------------

-- A diary day, or a month, as the game's clock would have it, to put into words. Midday, so an hour's
-- change for summer time can't make it another day.
local function TimeOf(day)
	if day < 1000000 then
		day = day * 100 + 1
	end
	return time({ year = math.floor(day / 10000), month = math.floor(day / 100) % 100, day = day % 100, hour = 12 })
end

local function DayText(day, long)
	local today = tonumber(date("%Y%m%d"))
	if day == today then
		return L["Today"]
	elseif day == tonumber(date("%Y%m%d", TimeOf(today) - 86400)) then
		return L["Yesterday"]
	end
	return date(long and "%A %d %B %Y" or "%a %d %b", TimeOf(day))
end

local function NewSum(key)
	return { key = key, days = 0, casts = 0, catches = 0, time = 0, vendor = 0, auction = 0, worth = 0,
		gained = 0, zones = {}, items = {}, got = {} }
end

local function AddCounts(to, from)
	for key, count in pairs(from or {}) do
		to[key] = (to[key] or 0) + count
	end
end

-- One character's day, as the diary keeps it, added to a sum. Its worth is the auction's where a
-- price addon had it that day, else the vendor's.
local function AddDay(sum, d, gained)
	sum.casts = sum.casts + (d.casts or 0)
	sum.catches = sum.catches + (d.catches or 0)
	sum.time = sum.time + (d.time or 0)
	sum.vendor = sum.vendor + (d.vendor or 0)
	sum.auction = sum.auction + (d.auction or 0)
	sum.worth = sum.worth + (d.auction or d.vendor or 0)
	if d.auction then
		sum.priced = true
	elseif (d.vendor or 0) > 0 then
		sum.unpriced = true
	end
	sum.skill = d.skill or sum.skill -- days are added oldest first, so the last one stands
	sum.gained = sum.gained + gained
	AddCounts(sum.zones, d.zones)
	AddCounts(sum.items, d.items)
	AddCounts(sum.got, d.got)
end

local function Fished(d)
	return d and ((d.casts or 0) > 0 or (d.catches or 0) > 0)
end

-- A character's days, oldest first, today's (or the last it fished, if it hasn't been on since) folded
-- up as the others are.
local function DaysOf(mine)
	local days = {}
	for _, d in ipairs(mine.days or {}) do
		days[#days + 1] = d
	end
	if Fished(mine.today) then
		days[#days + 1] = ns.Stats.FoldDay(mine.today)
	end
	return days
end

-- The characters with anything in the diary: { { guid, name }, ... }, by name.
local function Characters()
	local names = {}
	for _, c in pairs(ns.db.collection and ns.db.collection.chars or {}) do
		if c.guid then
			names[c.guid] = c.name
		end
	end
	local list = {}
	for guid, mine in pairs(ns.db.diary or {}) do
		if #DaysOf(mine) > 0 then
			list[#list + 1] = { guid = guid, name = names[guid] or UNKNOWN or "?" }
		end
	end
	table.sort(list, function(a, b)
		if a.name ~= b.name then
			return a.name < b.name
		end
		return a.guid < b.guid
	end)
	return list
end

-- Everything `character` (or ALL) has fished: { [day, month or ALL] = its sum }, and the days there
-- are, newest first.
function Log.Read(character)
	local sums, days = { [ALL] = NewSum(ALL) }, {}
	local function Sum(key)
		sums[key] = sums[key] or NewSum(key)
		return sums[key]
	end
	for guid, mine in pairs(ns.db.diary or {}) do
		if character == ALL or character == guid then
			local before -- its skill by the end of the day before
			for _, d in ipairs(DaysOf(mine)) do
				local gained = before and d.skill and math.max(0, d.skill - before) or 0
				before = d.skill or before
				if not sums[d.day] then
					days[#days + 1] = d.day
				end
				for _, key in ipairs({ d.day, math.floor(d.day / 100), ALL }) do
					AddDay(Sum(key), d, gained)
				end
			end
		end
	end
	table.sort(days, function(a, b)
		return a > b
	end)
	for _, day in ipairs(days) do
		for _, key in ipairs({ day, math.floor(day / 100), ALL }) do
			local sum = sums[key]
			sum.days = sum.days + 1
			if not sum.best or sums[day].catches > sums[sum.best].catches then
				sum.best = day
			end
		end
	end
	if character == ALL then
		for _, sum in pairs(sums) do
			sum.skill = nil -- one number can't stand for several characters
		end
	end
	return sums, days
end

-- The page --------------------------------------------------------------------------------

local WIDTH, HEIGHT = ns.UI.PAGE_WIDTH - 10, ns.UI.PAGE_HEIGHT - 60 - 28 -- inside the window's frame
local LIST_WIDTH, ZONES_WIDTH = 280, 210
local EDGE, GAP, HEADER = 10, 8, 24
local TOP = GAP + HEADER + 4
local TILE_HEIGHT = 44
local DAY_HEIGHT = 24
local COLUMNS_TOP = TOP + TILE_HEIGHT + GAP -- the zones and the catch, under the tiles

-- A scrolling list from `top` down to the bottom of the page.
local function ScrollList(parent, top, rowHeight, create, paint)
	return ns.UI.ScrollList(parent, top, HEIGHT - top - EDGE, rowHeight, create, paint)
end

local function Choose(key)
	chosen = key
	Log.Paint(true)
end

local BAR_LEFT, BAR_WIDTH = 116, 48 -- a day's bar, between its name and its count

local function CreateDayRow(list, i, y)
	local row = CreateFrame("Button", nil, list)
	row:SetHeight(DAY_HEIGHT - 2)
	row:SetPoint("TOPLEFT", EDGE, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y)
	ns.UI.RowBackground(row, i)
	row.selectedBg = row:CreateTexture(nil, "BACKGROUND", nil, 2)
	row.selectedBg:SetAllPoints()
	row.selectedBg:SetColorTexture(1, 0.82, 0, 0.12)
	row.selectedEdge = row:CreateTexture(nil, "BORDER")
	row.selectedEdge:SetPoint("TOPLEFT")
	row.selectedEdge:SetPoint("BOTTOMLEFT")
	row.selectedEdge:SetWidth(3)
	row.selectedEdge:SetColorTexture(1, 0.82, 0, 0.95)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.worth = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.worth:SetPoint("RIGHT", -8, 0)
	row.count = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.count:SetPoint("RIGHT", -62, 0) -- the counts under one another, whatever each was worth
	row.label = ns.UI.Text(row)
	row.label:SetPoint("RIGHT", row, "LEFT", BAR_LEFT - 4, 0)
	row.label:SetWordWrap(false)
	-- How much you caught, next to your best day.
	row.bar = row:CreateTexture(nil, "ARTWORK")
	row.bar:SetPoint("LEFT", BAR_LEFT, 0)
	row.bar:SetHeight(6)
	row.bar:SetColorTexture(0.72, 0.66, 0.55, 0.7)
	row:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Choose(self.key)
	end)
	return row
end

local function PaintDayRow(row, sum)
	local key = sum.key
	local period = key == ALL or key < 1000000 -- a month, or all of it: gold, over its days
	row.key = key
	row.label:SetPoint("LEFT", period and 10 or 24, 0)
	row.label:SetText(key == ALL and L["All days"] or period and date("%B %Y", TimeOf(key)) or DayText(key))
	local color = period and NORMAL_FONT_COLOR or HIGHLIGHT_FONT_COLOR
	row.label:SetTextColor(color.r, color.g, color.b)
	row.count:SetText(sum.catches)
	local best = page.best -- the most in a day
	row.bar:SetShown(not period and sum.catches > 0)
	row.bar:SetWidth(math.max(1, BAR_WIDTH * math.min(1, sum.catches / math.max(1, best))))
	row.label:SetPoint("RIGHT", row, "LEFT", period and 190 or BAR_LEFT - 4, 0)
	row.worth:SetText(sum.worth > 0 and ns.Stats.ShortGold(sum.worth) or GREY .. "-|r")
	local on = key == page.shown
	row.selectedBg:SetShown(on)
	row.selectedEdge:SetShown(on)
end

local function CreateZoneRow(list, i, y)
	local row = CreateFrame("Button", nil, list)
	row:SetHeight(ns.UI.ITEM_HEIGHT)
	row:SetPoint("TOPLEFT", EDGE, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y)
	ns.UI.RowBackground(row, i)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.count = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.count:SetPoint("RIGHT", -6, 0)
	row.name = ns.UI.Text(row)
	row.name:SetPoint("LEFT", 6, 0)
	row.name:SetPoint("RIGHT", row.count, "LEFT", -6, 0)
	row.name:SetWordWrap(false)
	row:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.zone, 1, 0.82, 0)
		GameTooltip:AddLine(L["Click: see everything caught there."], 0.6, 0.8, 1, true)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	row:SetScript("OnClick", function(self)
		ns.Book.Show()
		ns.Book.ShowZoneFish(self.zone)
	end)
	return row
end

local function PaintZoneRow(row, entry)
	row.zone = entry.key
	row.name:SetText(entry.key)
	row.count:SetText(entry.count)
end

-- The stats window's own row, with its clicks and tooltip; clear of the scroll bar.
local function CreateCatchRow(list, i, y)
	local row = ns.UI.ItemRow(list, i, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y)
	row.share = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.share:SetPoint("RIGHT", -6, 0)
	row.right:ClearAllPoints()
	row.right:SetPoint("RIGHT", -46, 0) -- the counts under one another, before the shares
	row.header = ns.UI.SectionHeader(row, 0)
	row.header:ClearAllPoints()
	row.header:SetAllPoints()
	row.sub = row.header:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.sub:SetPoint("RIGHT", -10, 0)
	return row
end

local function PaintCatchRow(row, entry)
	local id = entry.key
	row.header:SetShown(entry.header ~= nil)
	row.header.text:SetText(entry.header or "")
	row.sub:SetText(entry.sub or "")
	row:EnableMouse(entry.header == nil)
	for _, region in ipairs({ row.icon, row.border, row.name, row.right, row.share }) do
		region:SetShown(entry.header == nil)
	end
	if entry.header then
		row.itemID, row.itemName = nil, nil
		return
	end
	local color = ns.Stats.QualityColor(C_Item.GetItemQualityByID(id))
	local r, g, b = color and color.r or 1, color and color.g or 1, color and color.b or 1
	row.itemID, row.itemName = id, ns.ItemName(id)
	row.icon:SetTexture(C_Item.GetItemIconByID(id))
	row.border:SetVertexColor(r, g, b)
	row.name:SetText(row.itemName)
	row.name:SetTextColor(r, g, b)
	row.right:SetText("x" .. entry.count)
	row.share:SetText(entry.share and GREY .. string.format("%d%%|r", math.floor(entry.share * 100 + 0.5)) or "")
end

-- Rows of a catch, for the Camp page too: { key = item ID, count, share }, or { header, sub }.
Log.CreateCatchRow, Log.PaintCatchRow = CreateCatchRow, PaintCatchRow

-- { [key] = count } as { { key, count }, ... }, most first.
local function Most(counts)
	local list = {}
	for key, count in pairs(counts) do
		list[#list + 1] = { key = key, count = count }
	end
	table.sort(list, function(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		return a.key < b.key
	end)
	return list
end

-- The catch, with each one's share of it, then what came out of what was opened.
local function CatchEntries(sum)
	local list, total = Most(sum.items), 0
	for _, entry in ipairs(list) do
		total = total + entry.count
	end
	for _, entry in ipairs(list) do
		entry.share = entry.count / total
	end
	local inside = Most(sum.got)
	if #inside > 0 then
		list[#list + 1] = { header = L["Found inside"] }
	end
	for _, entry in ipairs(inside) do
		list[#list + 1] = entry
	end
	return list
end

-- The one thing worth most, caught or found inside: its ID and price, today's as a day doesn't keep each
-- item's. Nil with nothing priced.
local function BestCatch(sum)
	local best, most
	for _, counts in ipairs({ sum.items, sum.got }) do
		for id in pairs(counts) do
			local price = ns.Stats.ItemPrice(id)
			if price and (not most or price > most or (price == most and id < best)) then
				best, most = id, price
			end
		end
	end
	return best, most
end

local function PaintTiles(sum)
	local function Tile(i, value, caption, tooltip)
		local t = page.tiles[i]
		t.value:SetText(value or GREY .. "-|r")
		t.caption:SetText(caption)
		t.tooltip = tooltip
	end
	local Stats = ns.Stats
	local items = 0
	for _, count in pairs(sum.items) do
		items = items + count
	end
	page.items:SetText(items > 0 and string.format(items == 1 and L["%d item"] or L["%d items"], items) or "") -- a catch can hold several
	local timed = sum.time >= 60
	Tile(1, sum.catches, L["caught"],
		string.format(L["%d of %d casts brought something in."], sum.catches, sum.casts) .. "\n\n" .. L["One catch can bring in several of a thing."])
	Tile(2, timed and Stats.FormatDuration(sum.time), L["time fishing"], L["Breaks of over 2 minutes don't count."])
	Tile(3, timed and Stats.Rough(string.format("%.0f", sum.catches / sum.time * 3600), sum.time), L["catches/hr"],
		L["Catches per hour of fishing."] .. Stats.RoughNote(sum.time))
	local worth = L["What the catch was worth at each day's own prices, not today's."]
		.. "\n\n" .. string.format(L["To a vendor: %s"], Stats.ShortGold(sum.vendor))
	if sum.priced then
		worth = worth .. "\n" .. string.format(L["At auction: %s"], Stats.ShortGold(sum.auction))
		if sum.unpriced then
			worth = worth .. "\n\n" .. L["Days without auction prices count at the vendor's."]
		end
	end
	Tile(4, sum.worth > 0 and Stats.ShortGold(sum.worth), L["worth"], worth)
	local gained = sum.gained > 0 and GREEN .. "+" .. sum.gained .. "|r"
	Tile(5, timed and sum.worth > 0 and Stats.Rough(Stats.ShortGold(sum.worth / sum.time * 3600), sum.time), L["gold/hr"],
		L["What it was worth, for each hour of fishing."] .. Stats.RoughNote(sum.time))
	local best, price = BestCatch(sum)
	Tile(6, best and "|T" .. (C_Item.GetItemIconByID(best) or 134400) .. ":14:14:0:0:64:64:5:59:5:59|t " .. Stats.ShortGold(price), L["best catch"],
		best and string.format(L["%s, the one thing worth most, caught or found inside. At today's price."], ns.ItemName(best)) or L["Nothing with a price."])
	page.tiles[6].itemID = best
end

-- `moved`: another day or character, so its lists start from the top.
function Log.Paint(moved)
	local own = UnitGUID("player")
	local today = ns.Stats.Today() -- puts yesterday's away first, if this is a new day
	if Fished(today) then
		ns.Stats.PriceToday(today)
	end
	local characters = Characters()
	local name
	for _, c in ipairs(characters) do
		if c.guid == (who or own) then
			name = c.name
		end
	end
	page.characters = characters
	page.pick:SetShown(#characters > 1 or #characters == 1 and characters[1].guid ~= own)
	page.pick:SetLabel(nil, who == ALL and L["All characters"] or name or UnitName("player"))

	local sums, days = Log.Read(who or own)
	local shown = chosen and sums[chosen] and chosen or days[1]
	page.shown = shown
	local any = shown ~= nil
	page.note:SetShown(not any)
	page.right:SetShown(any)
	page.summary:SetText(any and string.format(L["Days fished: %d, since %s."], #days, date("%d %b %Y", TimeOf(days[#days]))) or "")

	local entries = {}
	page.best = 1
	for _, day in ipairs(days) do
		page.best = math.max(page.best, sums[day].catches)
	end
	if any then
		entries[1] = sums[ALL]
		local month
		for _, day in ipairs(days) do
			if math.floor(day / 100) ~= month then
				month = math.floor(day / 100)
				entries[#entries + 1] = sums[month]
			end
			entries[#entries + 1] = sums[day]
		end
	end
	page.days:SetEntries(entries)
	if not any then
		return
	end

	local sum = sums[shown]
	local period = shown == ALL or shown < 1000000
	page.header.text:SetText(shown == ALL and L["All days"] or period and date("%B %Y", TimeOf(shown)) or DayText(shown, true))
	page.note2:SetText(period and sum.days > 1 and string.format(L["Best day: %s (%d caught)"], DayText(sum.best), sums[sum.best].catches)
		or sum.gained > 0 and (ns.GetFishingName and ns.GetFishingName() or L["Fishing"]) .. " " .. (sum.skill or "") .. GREEN .. " +" .. sum.gained .. "|r" or "")
	PaintTiles(sum)
	page.zones:SetEntries(Most(sum.zones), moved)
	page.catch:SetEntries(CatchEntries(sum), moved)
	page.nothing:SetShown(sum.catches == 0)
end

-- After a cast or a catch, and when an item's name arrives: once, however many come together.
local waiting = false
function Log.Refresh()
	if waiting or not (page and page:IsShown()) then
		return
	end
	waiting = true
	C_Timer.After(0.2, function()
		waiting = false
		if page:IsShown() then
			Log.Paint()
		end
	end)
end

local function CharacterMenu()
	local entries = { { L["All characters"], function()
		who = ALL
		Log.Paint(true)
	end } }
	for _, c in ipairs(page.characters) do
		entries[#entries + 1] = { c.name, function()
			who = c.guid
			Log.Paint(true)
		end }
	end
	ns.UI.ShowMenu(L["Whose log"], entries)
end

local function CreatePage()
	local UI = ns.UI
	local f, inset = UI.CreatePage("OneCastLogFrame", L["Fishing log"], "Interface\\Icons\\INV_Misc_Book_11")

	f.summary = f:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.summary:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 62, 6)

	-- Left: the days.
	local left = CreateFrame("Frame", nil, inset)
	left:SetPoint("TOPLEFT")
	left:SetPoint("BOTTOMLEFT")
	left:SetWidth(LIST_WIDTH)
	local header = UI.SectionHeader(left, -GAP)
	header.text:SetText(L["Days"])
	f.pick = UI.HeaderButton(header, true)
	f.pick:SetPoint("RIGHT", -2, 0)
	f.pick:SetScript("OnClick", CharacterMenu)
	f.days = ScrollList(left, TOP, DAY_HEIGHT, CreateDayRow, PaintDayRow)
	f.note = UI.Text(inset)
	f.note:SetPoint("TOPLEFT", left, "TOPRIGHT", EDGE, -TOP)
	f.note:SetPoint("RIGHT", inset, "RIGHT", -2 * EDGE, 0)
	f.note:SetWordWrap(true)
	f.note:SetText(L["Nothing in the log yet. Go fishing, and each day is kept here: what you caught, where, for how long and what it was worth.\n\nIt starts with OneCast 1.4, as fishing from before then wasn't kept by day."])

	-- Right: the chosen day, month or all of it.
	local right = CreateFrame("Frame", nil, inset)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT")
	right:SetPoint("BOTTOMRIGHT")
	f.right = right
	f.header = UI.SectionHeader(right, -GAP)
	f.note2 = f.header:CreateFontString(nil, "OVERLAY", "OneCastFontDisableSmall")
	f.note2:SetPoint("RIGHT", -10, 0)
	f.tiles = {}
	local width = math.floor((WIDTH - LIST_WIDTH - 2 * EDGE - 5 * 5) / 6)
	for i = 1, 6 do
		local tile = UI.StatTile(right, i, -TOP)
		tile:SetWidth(width)
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", EDGE + (i - 1) * (width + 5), -TOP)
		tile.value:SetWidth(width - 4)
		tile.caption:SetWidth(width - 4)
		f.tiles[i] = tile
	end
	f.tiles[6]:SetScript("OnMouseUp", function(self)
		if self.itemID and ns.FISH_BY_ID[self.itemID] then
			ns.Book.Show()
			ns.Book.ShowFish(self.itemID)
		end
	end)
	local zones = CreateFrame("Frame", nil, right)
	zones:SetPoint("TOPLEFT")
	zones:SetPoint("BOTTOMLEFT")
	zones:SetWidth(ZONES_WIDTH)
	UI.SectionHeader(zones, -COLUMNS_TOP).text:SetText(L["Zones"])
	f.zones = ScrollList(zones, COLUMNS_TOP + HEADER + 4, UI.ITEM_HEIGHT, CreateZoneRow, PaintZoneRow)
	local catch = CreateFrame("Frame", nil, right)
	catch:SetPoint("TOPLEFT", zones, "TOPRIGHT")
	catch:SetPoint("BOTTOMRIGHT")
	local caught = UI.SectionHeader(catch, -COLUMNS_TOP)
	caught.text:SetText(L["Caught"])
	f.items = caught:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.items:SetPoint("RIGHT", -10, 0)
	f.catch = ScrollList(catch, COLUMNS_TOP + HEADER + 4, UI.ITEM_HEIGHT, CreateCatchRow, PaintCatchRow)
	f.nothing = UI.Text(catch)
	f.nothing:SetPoint("TOPLEFT", EDGE + 4, -(COLUMNS_TOP + HEADER + 10))
	f.nothing:SetText(L["Nothing caught."])

	f:RegisterEvent("ITEM_DATA_LOAD_RESULT") -- a name or a price that wasn't loaded yet
	f:SetScript("OnEvent", Log.Refresh)

	f:Hide()
	ns.Hub.Attach("log", f)
	return f
end

-- The page, from the window's tab, the minimap button's menu or /onecast log.
function Log.ShowPage()
	page = page or CreatePage()
	page:Show()
	Log.Paint()
end
