-- OneCast stats: casts, catches, fish per hour, value and what was caught, per character.
-- The window has three tabs: Now (this session, your skill's progress and what's biting),
-- Farm (this zone and its spots, or where one fish bites best) and Records (personal bests,
-- notable catches and lifetime totals).
--
-- A cast is counted when the Fishing channel starts (OneCast.lua calls Stats.OnCast).
-- A catch is counted on the first LOOT_READY after that cast where IsFishingLoot() is
-- true, so a reel that loses the fish counts as a cast without a catch. "Your fish got
-- away" (ERR_FISH_ESCAPED) is counted separately: it means your skill is too low here.
--
-- Each zone's totals also keep `spots` by sub-zone (GetSubZoneText at the cast), lifetime
-- items keep `hours` (catches by realm hour, for the book's time of day), and `charDB.skill`
-- counts catches since the last Fishing skill-up to estimate the next one.

local ADDON, ns = ...
local L = ns.L -- translations (Locale.lua)

local Stats = {}
ns.Stats = Stats

local ACTIVE_GAP = 2 * 60         -- gaps between casts longer than this aren't fishing time
-- How many are kept: catches in the log, finished sessions, and fishing messages noted.
local KEEP = { log = 100, history = 40, noted = 8 }
local SCALE = { min = 50, max = 200, step = 5 } -- the window's scale, in percent

-- Layout, in pixels from the top of the inset panel: the skill bar, the zone strip, the section
-- header, three headline tiles, a few detail rows, then the list, which takes the rest.
-- One set of spacings throughout: EDGE from the sides, GAP between parts, HEADER_GAP from a
-- section header to what's under it, and PAD for text inside a row.
local WINDOW_WIDTH, WINDOW_HEIGHT = 340, 646 -- every page of the window is this tall (ns.UI.PAGE_HEIGHT)
local INSET_WIDTH, INSET_HEIGHT = WINDOW_WIDTH - 10, WINDOW_HEIGHT - 60 - 28
local EDGE, GAP, HEADER_GAP, PAD = 10, 8, 4, 6
local HEADER_HEIGHT = 24
local BAR_TOP, BAR_HEIGHT = -GAP, 29 -- the professions window's bar art is 29 tall
local STRIP_TOP, STRIP_HEIGHT = BAR_TOP - BAR_HEIGHT - GAP, 36 -- two lines: the place in full, then how it's going
local SUMMARY_TOP = STRIP_TOP - STRIP_HEIGHT - GAP
local TILES_TOP, TILE_HEIGHT, TILE_GAP = SUMMARY_TOP - HEADER_HEIGHT - HEADER_GAP, 44, 5
local STATS_TOP = TILES_TOP - TILE_HEIGHT - HEADER_GAP
local STAT_ROWS, STAT_HEIGHT = 8, 21 -- room around each line: one fact a row, the rest on hover
local MAX_ROWS, ITEM_HEIGHT = 28, 22 -- enough for the list with the summary folded away
local LATEST_HEIGHT = 40 -- the latest catch's card, above the session's list
local VIEWS = ns.Retranslate({
	{ key = "session", label = L["Session"], tip = L["This session: what you've caught, gold and fish per hour, and your skill."] },
	{ key = "farm", label = L["Spots"], tip = L["Whether this zone is worth fishing, its spots best first, and where each fish bites best."] },
	{ key = "records", label = L["Records"], tip = L["All-time records: your personal bests, notable catches, lifetime totals and past sessions."] },
})
local TABS_LEFT, TAB_GAP = 62, 2 -- top tabs start right of the portrait, and share the rest evenly
local NOTABLE_SIZE = 40
local BEST_MIN_TIME = 15 * 60 -- fishing in a session before its rates can be a personal best

local charDB
local awaitingLoot = false
local FULL_REDRAW_SECONDS = 30 -- the open session tab redraws in full this often
local CLEAN_CATCHES = 10 -- catches in a row with no getaway that clear a zone's getaways
local castLured = "without" -- which of charDB.lureRates this cast counts towards
local castZone, castSpot -- where the line went out, for the catch it brings in
local summaryTimer
local autoLootOffered = false -- once per login
local frame -- the stats window, created on first open
-- Set when the window opened by itself on a cast: only then does it close itself when the
-- weapons go back on (closeOnDone). Opening it any other way clears it.
local autoOpened = false

local function NewTotals()
	return { casts = 0, catches = 0, escapes = 0, activeTime = 0, items = {}, zones = {} }
end

local function Session()
	return charDB.session
end

-- The dungeon you're in, by its map ID, under the name the zone tables use (ns.INSTANCE_ZONES).
function Stats.InstanceZone()
	if not (GetInstanceInfo and ns.INSTANCE_ZONES) then
		return nil
	end
	local _, instanceType, _, _, _, _, _, mapID = GetInstanceInfo()
	if instanceType and instanceType ~= "none" and mapID then
		return ns.INSTANCE_ZONES[mapID]
	end
end

-- Empty while the zone is still loading; never key stats under "".
local function CurrentZone()
	local zone = GetRealZoneText()
	local dungeon = Stats.InstanceZone()
	if dungeon then
		-- Stats kept under the game's own name for it before 0.7.0 move across once.
		if charDB and zone and zone ~= dungeon and charDB.zoneStats[zone] and not charDB.zoneStats[dungeon] then
			charDB.zoneStats[dungeon], charDB.zoneStats[zone] = charDB.zoneStats[zone], nil
		end
		return dungeon
	end
	if not zone or zone == "" then
		return UNKNOWN or "Unknown"
	end
	return ns.ZONE_ALIASES and ns.ZONE_ALIASES[zone] or zone
end

local function ZoneTotals(zone)
	local totals = charDB.zoneStats[zone]
	if not totals then
		totals = NewTotals()
		charDB.zoneStats[zone] = totals
	end
	return totals
end

-- The named spot within the zone (a lake, a coast), or the zone itself where there's none.
local function CurrentSpot(zone)
	local sub = GetSubZoneText and GetSubZoneText()
	if not sub or sub == "" or sub == zone then
		return zone
	end
	return sub
end

local function SpotTotals(zoneTotals, spot)
	zoneTotals.spots = zoneTotals.spots or {}
	local t = zoneTotals.spots[spot]
	if not t then
		t = { casts = 0, catches = 0, activeTime = 0, items = {} }
		zoneTotals.spots[spot] = t
	end
	return t
end

local function RefreshIfShown()
	if frame and frame:IsShown() then
		Stats.Refresh()
	end
	if ns.CatchWindow then
		ns.CatchWindow.Refresh()
	end
	if ns.Mini then
		ns.Mini.Refresh()
	end
end
Stats.RefreshIfShown = RefreshIfShown

-- For events that come in bursts (item data loading, skill lines): one redraw shortly after.
local refreshPending = false
function Stats.ScheduleRefresh()
	if refreshPending or not (frame and frame:IsShown()) then
		return
	end
	refreshPending = true
	C_Timer.After(0.2, function()
		refreshPending = false
		RefreshIfShown()
	end)
end

local ArchiveSession -- below: keeps the session in the history before it's replaced

-- "Start a new session": whether the session that's going should give way to a new one now,
-- by the rule chosen (`event`: "cast", "login" or "done"), and why, for chat.
function Stats.SessionOver(event, now)
	local s = charDB and charDB.session
	if not (s and ns.db) or (s.casts or 0) == 0 then
		return nil
	end
	local rule = ns.db.sessionStart or "manual"
	now = now or GetServerTime()
	if rule == "break" and event == "cast" and s.lastCast then
		local minutes = math.max(1, tonumber(ns.db.sessionBreak) or 30)
		if now - s.lastCast > minutes * 60 then
			return string.format(L["after a break of over %s"], Stats.FormatDuration(minutes * 60):gsub(" 00s$", ""):gsub("^0h ", ""))
		end
	elseif rule == "day" and event == "cast" and s.lastCast and date
		and date("%Y%m%d", s.lastCast) ~= date("%Y%m%d", now) then
		return L["for a new day"]
	elseif rule == "login" and event == "login" then
		return L["for a new login"]
	elseif rule == "done" and event == "done" then
		return L["after Done fishing"]
	end
end

-- A new session by the chosen rule, if it's time: the last one kept in the history.
function Stats.AutoNewSession(event)
	local why = Stats.SessionOver(event)
	if why then
		Stats.ResetSession()
		ns.Print(L["started a new session "] .. why .. L[". The last one is in your session history (Records tab)."])
		return true
	end
end

function Stats.ResetSession()
	if ArchiveSession then
		ArchiveSession(charDB.session)
	end
	charDB.session = NewTotals()
	awaitingLoot = false
	RefreshIfShown()
end

function Stats.FormatDuration(seconds)
	seconds = math.floor(seconds or 0)
	local h = math.floor(seconds / 3600)
	local m = math.floor(seconds % 3600 / 60)
	if h > 0 then
		return string.format(L["%dh %02dm"], h, m)
	end
	return string.format(L["%dm %02ds"], m, seconds % 60)
end

-- The highest Fishing skill there is: the last rank's cap (Artisan's 300 in Forever).
function Stats.TopSkill()
	local ranks = ns.Journey and ns.Journey.RANKS
	return ranks and ranks[#ranks] and ranks[#ranks].cap or 300
end

local function PerHour(totals)
	if totals.activeTime < 60 then
		return nil
	end
	return totals.catches / totals.activeTime * 3600
end

function Stats.QualityColor(quality)
	return quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
end

-- The wanted list, per character: what you're fishing for. A fish on it gets an alert when you
-- catch it, or, with a number ("20 Stonescale Eels"), a count towards it, a word halfway and an
-- alert when it's reached. Shown on its rows in the stats (a gold star, or the count) and on the
-- mini bar. Catch goals and the account's wanted marks from before 1.0 come over at login.
-- charDB.wanted[itemID] = { name, got (since it was added), target (optional) }
local function Wanted(itemID)
	return charDB and charDB.wanted and charDB.wanted[itemID]
end

local function IsWanted(itemID)
	return Wanted(itemID) ~= nil
end

-- Older lists: catch goals (this character's) and wanted marks (the account's) become wanted.
local function MigrateWanted()
	charDB.wanted = charDB.wanted or {}
	for id, g in pairs(charDB.goals or {}) do
		charDB.wanted[id] = { name = g.name, got = g.got or 0, target = g.target }
	end
	charDB.goals = nil
	if ns.db and ns.db.wanted and not charDB.wantedFromAccount then
		for id in pairs(ns.db.wanted) do
			charDB.wanted[id] = charDB.wanted[id] or { got = 0 }
		end
		charDB.wantedFromAccount = true
	end
end

function Stats.ToggleWanted(itemID, name)
	charDB.wanted = charDB.wanted or {}
	if charDB.wanted[itemID] then
		charDB.wanted[itemID] = nil
		ns.Print((name or (L["item "] .. itemID)) .. L[" is off your wanted list."])
	else
		charDB.wanted[itemID] = { name = name, got = 0 }
		ns.Print((name or (L["item "] .. itemID)) .. L[" is on your wanted list: you'll get an alert when you catch it."])
	end
	RefreshIfShown()
end

-- A row's wanted mark: the count towards its number, or a gold star.
local function WantedText(itemID)
	local w = Wanted(itemID)
	if not w then
		return ""
	elseif not w.target then
		return " |cffffd100*|r"
	end
	return w.got >= w.target and string.format(L[" |cff20ff20%d/%d|r"], w.got, w.target)
		or string.format(L[" |cff71d5ff%d/%d|r"], w.got, w.target)
end

-- How many you want: a number puts it on the list too; 0 (or nothing) keeps it on, no number.
local function SetWantedCount(itemID, target, name)
	charDB.wanted = charDB.wanted or {}
	local w = charDB.wanted[itemID] or { name = name }
	charDB.wanted[itemID] = w
	w.name, w.got = w.name or name, 0
	if target and target > 0 then
		w.target = target
		ns.Print(string.format(L["wanted: %d %s. Progress shows on its row in the stats and on the mini bar."], target,
			name or (L["item "] .. itemID)))
	else
		w.target = nil
		ns.Print((name or (L["item "] .. itemID)) .. L[" is on your wanted list, with no number."])
	end
	RefreshIfShown()
end

-- A rare or wanted catch said on screen: the raid warning's `text` (and `sound`), or with
-- "Show catch alerts as" on Card, the card with `header` over the catch's name.
function Stats.CatchAlert(l, text, header, sound)
	if ns.db and ns.db.alertStyle == "card" and ns.Mini and ns.Mini.AlertCard then
		ns.Mini.AlertCard(l, header)
		return
	end
	ns.RaidWarning(text)
	if sound and not (ns.db and ns.db.alertSound == false) then -- Play sounds with alerts
		PlaySound(sound)
	end
end

local function CountWanted(loot)
	for _, l in ipairs(loot) do
		local w = Wanted(l.id)
		if w then
			local before = w.got or 0
			w.got = before + (l.quantity or 1)
			local name = w.name or l.name or "?"
			local quiet = ns.db and ns.db.goalAlerts == false -- counted all the same
			if not quiet and not w.target then
				Stats.CatchAlert(l, L["Caught "] .. name .. "!", L["Wanted catch!"], SOUNDKIT.RAID_WARNING)
				ns.Print(L["wanted catch: "] .. (l.link or name))
			elseif not quiet and before < w.target and w.got >= w.target then
				Stats.CatchAlert(l, string.format(L["Got your %d %s!"], w.target, name),
					string.format(L["All %d you wanted!"], w.target), SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01 or SOUNDKIT.RAID_WARNING)
				ns.Print(string.format(L["you've caught the %d %s you wanted. Right-click it to want more, or take it off the list."],
					w.target, name))
			elseif not quiet and before < w.target / 2 and w.got >= w.target / 2 and w.target >= 6 then
				ns.Print(string.format(L["halfway: %d/%d %s."], w.got, w.target, name))
			end
		end
	end
end

StaticPopupDialogs["ONECAST_GOAL"] = ns.Retranslate({
	text = L["How many %s do you want? (0 for no number)"],
	button1 = OKAY or "OK",
	button2 = CANCEL or "Cancel",
	hasEditBox = true,
	OnShow = function(self, data)
		local box = (self.GetEditBox and self:GetEditBox()) or self.editBox
		if box then
			box:SetNumeric(true)
			box:SetText(tostring(data and data.default or 20))
			box:HighlightText()
		end
	end,
	OnAccept = function(self, data)
		local box = (self.GetEditBox and self:GetEditBox()) or self.editBox
		if data then
			SetWantedCount(data.itemID, tonumber(box and box:GetText() or ""), data.name)
		end
	end,
	-- The game hands these the dialog's data: the edit box's parent isn't always the dialog.
	EditBoxOnEnterPressed = function(self, data)
		if data then
			SetWantedCount(data.itemID, tonumber(self:GetText() or ""), data.name)
		end
		StaticPopup_Hide("ONECAST_GOAL")
	end,
	EditBoxOnEscapePressed = function()
		StaticPopup_Hide("ONECAST_GOAL")
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
})

-- Fishing skill: rank, max rank and bonus (lure, pole), or nil if not found.
local GameSkill

-- Your Fishing and what adds to it: rank, cap, and the bonus from gear, lure, food and anything
-- else, as { rank, maxRank, modifier, parts = { { kind, label, bonus } }, gearAdded }.
-- The game's own modifier counts a lure and fishing food, but Forever leaves equipped fishing gear
-- out of it (a +3 pole, reported 23 November 2026), so the gear's Fishing is added here: unless
-- the game's number is already big enough to hold it, so it's never counted twice.
local function SkillParts()
	local rank, maxRank, modifier = GameSkill()
	if not rank then
		return nil
	end
	-- The items' own Fishing is what the game leaves out; enchants on them (the fishing line) it
	-- counts already (Nat Pagle's rod with the line showed only the line's +5, 23 November 2026).
	local gear, enchants, gearParts = 0, 0, {}
	if ns.Gear and ns.Gear.EquippedBonus then
		gear, enchants, gearParts = ns.Gear.EquippedBonus()
	end
	local lure, lureName, lureUnknown = 0, nil, false
	if ns.Lure and ns.Lure.IsActive and ns.Lure.IsActive() then
		local shown = ns.Lure.Shown()
		if shown then
			lure, lureName = shown.bonus or 0, ns.Lure.Name(shown)
		else
			lureUnknown = true
		end
	end
	local food = ns.Food and ns.Food.Active and ns.Food.Active() or 0
	-- Forever's Shiny Silver Coin: a +30 Fishing buff (spell 1321323, build 1.60.1.71037), named
	-- here so it's never taken for gear the game counts.
	local coinOn, coinBonus = ns.PlayerAura(1321323)
	local coin = coinOn and (coinBonus or 30) or 0
	local gearInGame = gear > 0 and not lureUnknown and modifier >= lure + food + coin + enchants + gear
	local added = (gear > 0 and not gearInGame) and gear or 0
	local parts = {}
	for _, p in ipairs(gearParts or {}) do
		if p.bonus > 0 then
			parts[#parts + 1] = { kind = "gear", link = p.link, bonus = p.bonus }
		end
		if p.enchant > 0 then
			local name = p.link:match("|h%[(.-)%]|h")
			parts[#parts + 1] = { kind = "enchant", bonus = p.enchant,
				label = p.slot == 16 and L["Fishing line"] or string.format(L["Enchant on %s"], name or L["your gear"]) }
		end
	end
	-- What the game's number holds that isn't a lure, food or an enchant OneCast can see.
	local other = modifier - food - coin - enchants - (gearInGame and gear or 0) - (lureUnknown and 0 or lure)
	if lure > 0 or lureUnknown then
		parts[#parts + 1] = { kind = "lure", label = lureName or L["A lure"], bonus = lureUnknown and math.max(0, other) or lure }
		if lureUnknown then
			other = 0
		end
	end
	if food > 0 then
		parts[#parts + 1] = { kind = "food", label = L["Fishing food"], bonus = food }
	end
	if coin > 0 then
		parts[#parts + 1] = { kind = "coin", label = L["Shiny Silver Coin"], bonus = coin }
	end
	if other > 0 then
		parts[#parts + 1] = { kind = "other", label = L["Other bonuses"], bonus = other }
	end
	return { rank = rank, maxRank = maxRank, modifier = modifier + added, parts = parts, gearAdded = added > 0 }
end

local function FishingSkill()
	local s = SkillParts()
	if s then
		return s.rank, s.maxRank, s.modifier
	end
end

-- The breakdown, for the Fishing bar's tooltip.
function Stats.SkillTooltip(tooltip)
	local s = SkillParts()
	tooltip:SetText(ns.GetFishingName and ns.GetFishingName() or L["Fishing"])
	if not s then
		tooltip:AddLine(L["Your Fishing skill isn't known yet."], 1, 1, 1, true)
		return
	end
	tooltip:AddDoubleLine(L["Your skill"], string.format("%d/%d", s.rank, s.maxRank), 1, 0.82, 0, 1, 1, 1)
	for _, p in ipairs(s.parts) do
		local label = p.link and (p.link:match("|h%[(.-)%]|h") or p.link) or p.label
		local r, g, b = 1, 1, 1
		if p.link then
			local quality = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(p.link)
			local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
			if color then
				r, g, b = color.r, color.g, color.b
			end
		end
		tooltip:AddDoubleLine(label, "+" .. p.bonus, r, g, b, 0.12, 1, 0)
	end
	if #s.parts == 0 then
		tooltip:AddLine(L["Nothing adds to it right now: no fishing gear, lure or food."], 0.62, 0.62, 0.62, true)
	end
	tooltip:AddDoubleLine(L["In all"], tostring(s.rank + s.modifier), 1, 0.82, 0, 1, 1, 1)
end

-- Hovering a Fishing bar shows the breakdown. Only the mouse's movement is taken where the game
-- allows it, so the window can still be dragged by the bar.
local function SkillHover(bar)
	if bar.SetMouseMotionEnabled then
		bar:SetMouseMotionEnabled(true)
	else
		bar:EnableMouse(true)
	end
	bar:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		Stats.SkillTooltip(GameTooltip)
		GameTooltip:Show()
	end)
	bar:SetScript("OnLeave", GameTooltip_Hide)
	return bar
end

-- The rank cap that holds a skill, for when the game gives none.
local RANK_CAPS = { 75, 150, 225, 300 }
local function CapFor(rank)
	for _, cap in ipairs(RANK_CAPS) do
		if rank <= cap then
			return cap
		end
	end
	return rank
end

GameSkill = function()
	local found
	if GetProfessions and GetProfessionInfo then
		local _, _, _, fishing = GetProfessions()
		if fishing then
			local _, _, rank, maxRank, _, _, _, modifier = GetProfessionInfo(fishing)
			if rank then
				found = { rank, maxRank, modifier or 0 }
			end
		end
	end
	-- Classic-style skill list, in case Forever keeps fishing there, or gave a cap of 0 above
	-- (a player's "Fishing 198/0", 23 November 2026).
	if not (found and (found[2] or 0) > 0) then
		local fishingName = ns.GetFishingName and ns.GetFishingName()
		if fishingName and GetNumSkillLines and GetSkillLineInfo then
			for i = 1, GetNumSkillLines() do
				local name, isHeader, _, rank, _, modifier, maxRank = GetSkillLineInfo(i)
				if not isHeader and name == fishingName and rank then
					found = { rank, maxRank, modifier or 0 }
				end
			end
		end
	end
	if found then
		if (found[2] or 0) <= 0 then
			found[2] = CapFor(found[1])
		end
		return found[1], found[2], found[3]
	end
end

-- Rough catches per Fishing skill point, the long-standing Classic estimate: one each up
-- to 75, then one more for every 25 points (about 10 per point near 300).
function Stats.CatchesPerPoint(rank)
	if rank <= 75 then
		return 1
	end
	return math.ceil((rank - 75) / 25) + 1
end

-- Effective skill (gear, lure and food included) in steps of 25, for the record of what happened at
-- which skill in each zone: { [bucket] = count } under totals.skillCatches and .skillGetaways.
-- Kept for good (a clean run doesn't clear it), as evidence of a zone's real level.
local SKILL_STEP = 25
function Stats.CountAtSkill(totals, key)
	local rank, _, modifier = FishingSkill()
	if not rank then
		return
	end
	local bucket = math.floor((rank + modifier) / SKILL_STEP) * SKILL_STEP
	totals[key] = totals[key] or {}
	totals[key][bucket] = (totals[key][bucket] or 0) + 1
end
Stats.SKILL_STEP = SKILL_STEP

-- Auto loot the game didn't do: Forever's gamepad interface opens its own loot window for a catch
-- even with auto loot on, and says so (LOOT_READY's autoLoot is false). Wanted is the game's
-- setting, turned around while its loot key (Shift by default) is held, as the game does it.
local function AutoLootWanted()
	local on = C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("autoLootDefault") == "1"
	if IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE") then
		on = not on
	end
	return on
end

function Stats.FastLoot(autoLoot)
	if not LootSlot then
		return
	end
	if autoLoot then
		if not (ns.db and ns.db.fastLoot) then
			return -- the game's own auto loot has it
		end
	elseif not AutoLootWanted() then
		return -- auto loot is off: the loot window is wanted
	end
	for slot = GetNumLootItems(), 1, -1 do
		LootSlot(slot)
	end
end

-- Notice skill-ups: the catch count toward the next point starts again at each one.
local function CheckSkill()
	local rank, maxRank = FishingSkill()
	if not rank then
		return
	end
	local track = charDB.skill
	if track.rank ~= rank then
		-- A skill-up: say so on screen (not on the first look, when there's nothing to compare).
		if track.rank and rank > track.rank and ns.Mini and ns.Mini.SkillToast then
			ns.Mini.SkillToast(rank - track.rank, rank, maxRank)
		end
		track.rank, track.catches = rank, 0
	end
	track.catches = track.catches or 0
end

-- About how many catches until the skill reaches `rank + points`.
local function CatchesToGo(rank, points)
	local total = 0
	for i = 0, points - 1 do
		total = total + Stats.CatchesPerPoint(rank + i)
	end
	return math.max(1, total - (charDB.skill.rank == rank and charDB.skill.catches or 0))
end

local function SkillGained(s)
	local rank = FishingSkill()
	return rank and s.skillStart and rank - s.skillStart or 0
end

-- Coin values. Vendor price comes from the item data; auction price from Auctionator
-- or TradeSkillMaster when one is installed, since the game has no price API of its own.
local function Coins(copper)
	local format = GetCoinTextureString or (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString)
	return format and format(math.floor(copper)) or string.format(L["%.2fg"], copper / 10000)
end

local itemRequests = {} -- itemID -> true while loading, false if it can't be loaded
local function VendorPrice(itemID)
	local sellPrice = select(11, C_Item.GetItemInfo(itemID))
	if sellPrice == nil and C_Item.RequestLoadItemDataByID and itemRequests[itemID] == nil then
		itemRequests[itemID] = true
		C_Item.RequestLoadItemDataByID(itemID)
	end
	return sellPrice
end

-- Naowh Forever's auction prices: its own scans and the prices it ships for every auction
-- house (NaowhForever_QoL's Auction Prices), read straight from its namespace.
local function NaowhPrices()
	local naowh = _G.NaowhForever
	return type(naowh) == "table" and type(naowh.AuctionPrice) == "function" and naowh or nil
end

-- Forever Profiteer's prices: what one sells for now (its hourly prices from the Forever Profiteer
-- desktop app, and its own scans), read from its namespace (ForeverProfiteer.Prices.Sell).
function Stats.ProfiteerPrices()
	local fp = _G.ForeverProfiteer
	local prices = type(fp) == "table" and fp.Prices
	return type(prices) == "table" and type(prices.Sell) == "function" and prices or nil
end

-- Auctionator itself, not Naowh Forever's stand-in for it ("Prices for Other Addons"), which
-- answers Auctionator's API when Auctionator isn't installed: those prices are Naowh's.
function Stats.RealAuctionator()
	local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Auctionator")
	return Auctionator and Auctionator.API and (loaded or not NaowhPrices()) and Auctionator.API.v1
end

-- Each source: whether it's installed, and an item's price from it.
local SOURCES = {
	{ key = "auctionator", name = "Auctionator",
		installed = function() return Stats.RealAuctionator() ~= nil and Stats.RealAuctionator() ~= false end,
		price = function(itemID)
			local api = Stats.RealAuctionator()
			if api and api.GetAuctionPriceByItemID then
				local ok, price = pcall(api.GetAuctionPriceByItemID, ADDON, itemID)
				return ok and price or nil
			end
		end },
	{ key = "tsm", name = "TSM",
		installed = function() return TSM_API ~= nil end,
		price = function(itemID)
			if TSM_API and TSM_API.GetCustomPriceValue then
				local ok, price = pcall(TSM_API.GetCustomPriceValue, "dbmarket", "i:" .. itemID)
				return ok and price or nil
			end
		end },
	{ key = "naowh", name = "Naowh Forever",
		installed = function() return NaowhPrices() ~= nil end,
		price = function(itemID)
			local naowh = NaowhPrices()
			if naowh then
				local ok, price = pcall(naowh.AuctionPrice, itemID)
				return ok and type(price) == "number" and price > 0 and price or nil
			end
		end },
	{ key = "profiteer", name = "Forever Profiteer",
		installed = function() return Stats.ProfiteerPrices() ~= nil end,
		price = function(itemID)
			local prices = Stats.ProfiteerPrices()
			if prices then
				local ok, price = pcall(prices.Sell, itemID)
				return ok and type(price) == "number" and price > 0 and price or nil
			end
		end },
}
Stats.PRICE_SOURCES = SOURCES

-- The installed price addons, in the automatic order, for the options' list.
function Stats.PriceSources()
	local list = {}
	for _, source in ipairs(SOURCES) do
		if source.installed() then
			list[#list + 1] = source
		end
	end
	return list
end

-- Auction price per unit and where it came from. "Auction prices from" (auctionSource) picks
-- one source; Automatic, or a choice that isn't installed, takes the first with a price:
-- Auctionator, then TradeSkillMaster, then Naowh Forever, then Forever Profiteer.
local function AuctionPrice(itemID)
	local choice = ns.db and ns.db.auctionSource or "auto"
	if choice ~= "auto" then
		for _, source in ipairs(SOURCES) do
			if source.key == choice and source.installed() then
				local price = source.price(itemID)
				return price, price and source.name or nil
			end
		end
	end
	for _, source in ipairs(SOURCES) do
		local price = source.price(itemID)
		if price then
			return price, source.name
		end
	end
end

-- What's inside the catch -------------------------------------------------------------------
-- Trunks, crates, clams and bloated fish are opened from the bags, a loot of their own that isn't
-- fishing loot. OneCast notes which bag item was just used (a hook on the game's own function,
-- after it runs), and if it's one of those catches, the loot that follows is its contents. In
-- the session that caught it, and in the all-time totals, the contents' worth then stands in
-- for the container's own (which is usually nothing): totals.opened[containerID] = how many were
-- opened, totals.contents[itemID] = { count, name, quality }. Coins inside aren't counted: the
-- game gives them only as text. Every opening is kept for the data report as well, by container:
-- charDB.containerLoot[containerID] = { opened, items = { [itemID] = { count, name } } }.
local Containers = {} -- the pending opening, the loot handler and the count of what's opened
local Worth           -- below: the items to price for a set of totals
do
local openable -- itemID -> true for fished-up containers, from the collection's data
-- Treasure that doesn't open: the rums are drinks, the bottle's junk and the ring's worn.
local NOT_CONTAINER = { [20709] = true, [21114] = true, [21151] = true, [6651] = true, [8350] = true }
Stats.NOT_CONTAINER = NOT_CONTAINER
local function Openable(itemID)
	if not openable then
		openable = {}
		for _, fish in ipairs(ns.FISH or {}) do
			local name = fish.name or ""
			if (fish.cat == "treasure" or fish.cat == "bloated" or (name:find("Clam") and not name:find("Meat")))
				and not NOT_CONTAINER[fish.id] then
				openable[fish.id] = true
			end
		end
	end
	return itemID and openable[itemID] or false
end

Containers.WINDOW = 3 -- seconds from using it to its loot

-- The fished-up container just used from the bags: Containers.pending = { id, at }.
local function NoteOpened(bag, slot)
	local id = C_Container and C_Container.GetContainerItemID and C_Container.GetContainerItemID(bag, slot)
	if not Openable(id) then
		return
	end
	-- The game knows whether an item holds loot: a locked chest doesn't until it's picked.
	local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
	if type(info) == "table" and info.hasLoot == false then
		return
	end
	Containers.pending = { id = id, at = GetTime() }
end

-- Before 1.0.1, drinking a rum could file the next loot under it, as if it had been opened:
-- what it "held" comes out of the totals again.
local function ForgetNotContainers(totals)
	if not totals then
		return
	end
	for id in pairs(NOT_CONTAINER) do
		local held = totals.inside and totals.inside[id]
		for itemID, entry in pairs(held or {}) do
			local all = totals.contents and totals.contents[itemID]
			if all then
				all.count = all.count - entry.count
				if all.count <= 0 then
					totals.contents[itemID] = nil
				end
			end
		end
		if totals.inside then
			totals.inside[id] = nil
		end
		if totals.opened then
			totals.opened[id] = nil
		end
	end
end
Stats.ForgetNotContainers = ForgetNotContainers
if C_Container and C_Container.UseContainerItem then
	hooksecurefunc(C_Container, "UseContainerItem", NoteOpened)
end
Stats.NoteOpened = NoteOpened -- for the tests

-- Open with the cast key (openWithCast): a press of the cast key opens the next fished-up clam,
-- bloated fish or unlocked crate in the bags before it casts again. Only one that holds loot (a
-- locked trunk doesn't until it's picked), with a free bag slot for what's inside (with the bags
-- full it says why, once) and no loot window open. One still in its slot after it was opened
-- (its loot didn't fit, or was left) is skipped for a minute, so a press can never keep you from
-- fishing.
local OPEN_RETRY = 60 -- seconds one that didn't open is left alone
local skipUntil = {}  -- "bag:slot" -> GetTime() until which it's skipped
local tried           -- the last one opened: { key, id, count, at }
local fullWarned      -- told the bags are too full to open one, until there's room again

local function FreeBagSlots()
	local free = 0
	for bag = 0, NUM_BAG_SLOTS or 4 do
		local n, family = C_Container.GetContainerNumFreeSlots(bag)
		if (family or 0) == 0 then
			free = free + (n or 0)
		end
	end
	return free
end

-- A press of the cast key, out of combat with the pole on: a macro that opens one, or nil to cast.
function Stats.OpenPress()
	if not (ns.db and ns.db.openWithCast and C_Container and C_Container.GetContainerItemInfo) then
		return nil
	end
	if GetNumLootItems and GetNumLootItems() > 0 then
		return nil
	end
	local full = FreeBagSlots() < 1
	if not full then
		fullWarned = false
	end
	local now = GetTime()
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local id = C_Container.GetContainerItemID(bag, slot)
			if id and Openable(id) then
				local key = bag .. ":" .. slot
				local info = C_Container.GetContainerItemInfo(bag, slot)
				local count = type(info) == "table" and info.stackCount or 1
				-- Opened a moment ago and still all there: it didn't open, so it waits.
				if tried and tried.key == key and tried.id == id and count >= tried.count
					and now - tried.at > Containers.WINDOW and now - tried.at < OPEN_RETRY then
					skipUntil[key] = now + OPEN_RETRY
					tried = nil
				end
				if (skipUntil[key] or 0) <= now and type(info) == "table" and info.hasLoot ~= false
					and not info.isLocked then
					if full then
						-- No room for what's inside: say so once (with the bag warning), and cast.
						if not fullWarned and ns.db.bagWarning and ns.Print then
							fullWarned = true
							ns.Print(string.format(L["your bags are full, so the cast key can't open %s. Make room and it will."],
								info.hyperlink or C_Item.GetItemNameByID(id) or "?"))
						end
						return nil
					end
					tried = { key = key, id = id, count = count, at = now }
					NoteOpened(bag, slot) -- what's inside counts for it, as if opened by hand
					return string.format("/use %d %d", bag, slot)
				end
			end
		end
	end
	return nil
end

-- The items to price for a set of totals: the containers that were opened swapped for what they held.
Worth = function(totals)
	if not (totals.opened or totals.contents) then
		return totals.items
	end
	local items = {}
	for id, item in pairs(totals.items) do
		local count = item.count - (totals.opened and totals.opened[id] or 0)
		if count > 0 then
			items[id] = { count = count, name = item.name, quality = item.quality }
		end
	end
	for id, item in pairs(totals.contents or {}) do
		local entry = items[id] or { count = 0, name = item.name, quality = item.quality }
		entry.count = entry.count + item.count
		items[id] = entry
	end
	return items
end

Stats.Worth = Worth

-- How many containers a set of totals has had opened.
function Containers.OpenedCount(totals)
	local n = 0
	for _, count in pairs(totals.opened or {}) do
		n = n + count
	end
	return n
end

function Containers.Loot(containerID)
	local loot = {}
	for slot = 1, GetNumLootItems() do
		if GetLootSlotType(slot) == Enum.LootSlotType.Item then
			local _, name, quantity, _, quality = GetLootSlotInfo(slot)
			local link = GetLootSlotLink(slot)
			local id = link and tonumber(link:match("item:(%d+)"))
			if id then
				loot[#loot + 1] = { id = id, name = name, quality = quality, quantity = quantity or 1 }
			end
		end
	end
	-- Counted where the container was: this session's catch, and the character's all-time.
	local function Add(totals)
		local caught = totals.items[containerID]
		totals.opened = totals.opened or {}
		if not caught or (totals.opened[containerID] or 0) >= caught.count then
			return
		end
		totals.opened[containerID] = (totals.opened[containerID] or 0) + 1
		totals.contents = totals.contents or {}
		totals.inside = totals.inside or {}
		totals.inside[containerID] = totals.inside[containerID] or {}
		local held = totals.inside[containerID]
		for _, l in ipairs(loot) do
			local entry = totals.contents[l.id] or { count = 0, name = l.name, quality = l.quality }
			entry.count = entry.count + l.quantity
			totals.contents[l.id] = entry
			local mine = held[l.id] or { count = 0, name = l.name, quality = l.quality }
			mine.count = mine.count + l.quantity
			held[l.id] = mine
		end
	end
	Add(Session())
	Add(charDB.lifetime)
	local today = Stats.Today()
	if today then
		Add(today)
		Stats.PriceToday(today)
	end
	-- And in the zone where it was last caught, for that zone's worth on the Spots tab.
	local caughtIn = charDB.lastCaught and charDB.lastCaught[containerID]
	if caughtIn and caughtIn.zone and charDB.zoneStats[caughtIn.zone] then
		Add(charDB.zoneStats[caughtIn.zone])
	end
	-- And for the report, by container.
	charDB.containerLoot = charDB.containerLoot or {}
	local record = charDB.containerLoot[containerID] or { opened = 0, items = {} }
	charDB.containerLoot[containerID] = record
	record.opened = record.opened + 1
	for _, l in ipairs(loot) do
		local entry = record.items[l.id] or { count = 0, name = l.name }
		entry.count = entry.count + l.quantity
		record.items[l.id] = entry
	end
	if ns.Achievements then
		ns.Achievements.Later()
	end
	RefreshIfShown()
end
end

local WhatCaught -- below
-- Total value of `items`, whether any were unpriced, and the price sources used.
local function TotalValue(items, priceOf)
	local total, missing, sources = 0, false, {}
	for id, item in pairs(items) do
		local price, source = priceOf(id)
		if price then
			total = total + price * item.count
			if source then
				sources[source] = true
			end
		else
			missing = true
		end
	end
	return total, missing, sources
end

-- What `items` are worth, priced once: { vendor, auction, loading (a vendor price still
-- loading), unpriced (something with no auction price yet), sources (the price addons used),
-- priced (any auction price at all) }. The auction worth is what you'd really get: grey junk
-- and what can't be auctioned (bound on pickup, quest items) at the vendor's price, the rest at
-- its auction price, or the vendor's when that's more or there's no auction price.
local function Value(items)
	local v = { vendor = 0, auction = 0, loading = false, unpriced = false, sources = {} }
	for id, item in pairs(items) do
		local vendor = VendorPrice(id)
		if vendor then
			v.vendor = v.vendor + vendor * item.count
		elseif itemRequests[id] then -- not one the game has no data for, which would load for ever
			v.loading = true
		end
		local _, _, quality, _, _, _, _, _, _, _, _, _, _, bindType = C_Item.GetItemInfo(id)
		local tradable = quality ~= 0 and bindType ~= 1 and bindType ~= 4
		local ah, source
		if tradable then
			ah, source = AuctionPrice(id)
		end
		if ah and ah >= (vendor or 0) then
			v.auction = v.auction + ah * item.count
			v.sources[source] = true
		else
			v.auction = v.auction + (vendor or 0) * item.count
			if tradable and not ah then
				v.unpriced = true
			end
		end
	end
	v.priced = next(v.sources) ~= nil
	return v
end
Stats.Value = Value

-- What one of an item sells for, the price addon it's from (nil: a vendor's price), and how many days
-- old that is (nil where the addon doesn't say).
function Stats.PriceInfo(itemID)
	local v = Value({ [itemID] = { count = 1 } })
	local source = next(v.sources)
	local age
	if source == "Auctionator" then
		local api = Stats.RealAuctionator()
		if api and api.GetAuctionAgeByItemID then
			local ok, days = pcall(api.GetAuctionAgeByItemID, ADDON, itemID)
			age = ok and type(days) == "number" and days or nil
		end
	end
	return v.auction, source, age
end

-- The diary: what each day's fishing came to, by character, for a fishing log to look back on.
-- OneCastDB.diary[GUID] = { today = totals as a session's, with its `day`, days = { { day = 20261220
-- (your own clock's), casts, catches, time, vendor, auction (nil with no prices), skill (your Fishing
-- by the end of it), zones = { [zone] = catches }, items = { [itemID] = how many },
-- got = { [itemID] = how many came out of what you opened } }, ... } }, oldest first.
local function FoldDay(t)
	local function Counts(list)
		local counts = {}
		for id, item in pairs(list or {}) do
			counts[id] = item.count
		end
		return next(counts) and counts or nil
	end
	return { day = t.day, casts = t.casts, catches = t.catches, time = t.activeTime, vendor = t.vendor, auction = t.auction,
		skill = t.skill, zones = next(t.zones) and t.zones or nil, items = Counts(t.items), got = Counts(t.contents) }
end

-- Today's totals; the day before's are put away first, small, at what they were worth then.
function Stats.Today()
	local guid = UnitGUID and UnitGUID("player")
	if not (ns.db and guid) then
		return nil
	end
	ns.db.diary = ns.db.diary or {}
	local mine = ns.db.diary[guid] or { days = {} }
	ns.db.diary[guid] = mine
	local day = tonumber(date("%Y%m%d"))
	if mine.today and mine.today.day ~= day then
		if mine.today.casts > 0 or mine.today.catches > 0 then
			mine.days[#mine.days + 1] = FoldDay(mine.today)
		end
		mine.today = nil
	end
	if not mine.today then
		mine.today = NewTotals()
		mine.today.day = day
	end
	return mine.today
end

-- What today's is worth, at today's prices.
function Stats.PriceToday(today)
	local value = Value(Worth(today))
	today.vendor, today.auction = value.vendor, value.priced and value.auction or nil
	today.skill = FishingSkill() or today.skill
end

local function AddCatch(totals, zone, loot)
	totals.catches = totals.catches + 1
	totals.zones[zone] = (totals.zones[zone] or 0) + 1
	for _, l in ipairs(loot) do
		local item = totals.items[l.id]
		if not item then
			item = { name = l.name, icon = l.icon, quality = l.quality, count = 0 }
			totals.items[l.id] = item
		end
		item.count = item.count + l.quantity
	end
end

local function AddToLog(zone, loot)
	local now = GetServerTime()
	for _, l in ipairs(loot) do
		table.insert(charDB.log, 1, { time = now, zone = zone, id = l.id, name = l.name,
			icon = l.icon, quality = l.quality, quantity = l.quantity })
		charDB.lastCaught[l.id] = { time = now, zone = zone }
	end
	for i = #charDB.log, KEEP.log + 1, -1 do
		charDB.log[i] = nil
	end
end

-- Worth remembering on the Records tab: uncommon or better, wanted, or new for the collection.
function Stats.NotableReason(l, isNew)
	if isNew then
		return "new"
	elseif IsWanted(l.id) then
		return "wanted"
	elseif l.quality and l.quality >= 2 then
		return "rare"
	end
end

-- This session's catches that were new for the collection, newest first, from the notable list.
function Stats.SessionNew(s)
	local list = {}
	for _, n in ipairs(charDB.notable or {}) do
		if n.why == "new" and s.start and n.time >= s.start then
			list[#list + 1] = n
		end
	end
	return list
end

local function AddNotable(zone, l, why)
	table.insert(charDB.notable, 1, { time = GetServerTime(), zone = zone, id = l.id, name = l.name,
		icon = l.icon, quality = l.quality, quantity = l.quantity, why = why })
	for i = #charDB.notable, NOTABLE_SIZE + 1, -1 do
		charDB.notable[i] = nil
	end
end

-- Personal bests, kept as the session goes: { value, time, zone } under charDB.bests.
local function Best(key, value, zone)
	if not value or value <= 0 then
		return
	end
	local best = charDB.bests[key]
	if not best or value > best.value then
		charDB.bests[key] = { value = value, time = GetServerTime(), zone = zone }
	end
end

local function UpdateBests(zone)
	local s = Session()
	if s.activeTime >= BEST_MIN_TIME then
		Best("rate", PerHour(s), zone)
		local v = Value(Worth(s))
		Best("vendor", v.vendor / s.activeTime * 3600, zone)
		Best("auction", v.priced and v.auction / s.activeTime * 3600, zone)
	end
	Best("skill", SkillGained(s), zone)
	Best("time", s.activeTime, zone)
end

-- Rare catch alert: anything at or above the alert quality (wanted fish have their own).
local function AlertIfRare(loot)
	local db = ns.db
	if not db or not db.alert then
		return
	end
	for _, l in ipairs(loot) do
		if not IsWanted(l.id) and l.quality and l.quality >= db.alertQuality then
			local color = Stats.QualityColor(l.quality)
			local text = (color and color.hex or "|cffffffff") .. (l.name or "?") .. "|r"
			Stats.CatchAlert(l, L["Caught "] .. text .. "!", L["Rare catch!"], db.alertSound ~= false and SOUNDKIT.RAID_WARNING)
			ns.Print(L["rare catch: "] .. (l.link or text))
		end
	end
end

-- Sum up the session in chat once the player has stopped for a while.
function Stats.SessionSummaryText(s)
	local parts = { string.format(s.catches == 1 and L["%d catch"] or L["%d catches"], s.catches) }
	local rate = PerHour(s)
	if rate then
		parts[#parts + 1] = string.format(L["%.0f/hr"], rate)
	end
	local vendor = TotalValue(Worth(s), VendorPrice)
	if vendor > 0 then
		parts[#parts + 1] = Coins(vendor) .. L[" vendor"]
	end
	local gained = SkillGained(s)
	if gained > 0 then
		parts[#parts + 1] = string.format("+%d %s", gained, ns.GetFishingName and ns.GetFishingName() or L["Fishing"])
	end
	if (s.newFish or 0) > 0 then
		parts[#parts + 1] = string.format(L["%d new for your collection"], s.newFish)
	end
	local cooking = ns.Cooking and ns.Cooking.SummaryText()
	if cooking then
		parts[#parts + 1] = cooking
	end
	return table.concat(parts, ", ")
end

-- Session history: each finished session, newest first, for the All-time records tab. A session
-- ends when a new one starts (after a long break, or a reset).
-- charDB.history = { { start, time, casts, catches, zone, vendor, auction, skill, best, top, items }, ... }
ArchiveSession = function(s)
	if not s or (s.catches or 0) == 0 then
		return
	end
	local zone, most = nil, 0
	for z, n in pairs(s.zones or {}) do
		local count = type(n) == "table" and (n.catches or n.count or 0) or n
		if type(count) == "number" and count > most then
			zone, most = z, count
		end
	end
	local top, topCount, best, bestScore = nil, 0, nil, nil
	local items = {}
	for id, item in pairs(s.items or {}) do
		items[#items + 1] = { id = id, count = item.count }
		if item.count > topCount then
			top, topCount = id, item.count
		end
		-- The best catch: the highest quality, then the rarest by Classic's odds.
		local r = ns.Rarity and ns.Rarity(id)
		local score = (item.quality or 1) * 1000 - (r and r.pct or 100)
		if not bestScore or score > bestScore then
			best, bestScore = id, score
		end
	end
	table.sort(items, function(a, b)
		return a.count > b.count
	end)
	for i = #items, 7, -1 do
		items[i] = nil
	end
	charDB.history = charDB.history or {}
	local value = Value(Worth(s)) -- at today's auction prices: kept, as they'll have moved by the time you look
	table.insert(charDB.history, 1, {
		start = s.start, time = s.activeTime, casts = s.casts, catches = s.catches, zone = zone,
		vendor = value.vendor, auction = value.priced and value.auction or nil, skill = SkillGained(s), best = best, top = top, items = items,
	})
	for i = #charDB.history, KEEP.history + 1, -1 do
		charDB.history[i] = nil
	end
end

-- Done fishing: the session so far summed up in chat (whatever "Session summary in chat" says:
-- you asked). With `close`, the stats put away; without, kept open, even through the weapons
-- going back on. The session itself carries on until you reset it.
function Stats.EndSession(close)
	if summaryTimer then
		summaryTimer:Cancel()
		summaryTimer = nil
	end
	local s = Session()
	if s.catches > 0 then
		ns.Print(L["done fishing. Session so far: "] .. Stats.SessionSummaryText(s) .. ".")
	end
	Stats.AutoNewSession("done") -- "Start a new session" when you press Done fishing
	if close and frame and frame:IsShown() then
		frame:Hide()
	end
	-- Kept open: no longer one that closes itself when the weapons go back on.
	autoOpened = false
end

function Stats.PrintSessionSummary()
	summaryTimer = nil
	local s = Session()
	if not (ns.db and ns.db.sessionSummary) or s.catches <= (s.summarized or 0) then
		return
	end
	local lead = (s.summarized or 0) > 0 and L["session so far: "] or L["session: "]
	s.summarized = s.catches
	ns.Print(lead .. Stats.SessionSummaryText(s) .. ".")
end

StaticPopupDialogs["ONECAST_RESET_SESSION"] = ns.Retranslate({
	text = L["Reset this session's stats?\n\nIts catches still count towards your zone and lifetime totals."],
	button1 = RESET or "Reset",
	button2 = CANCEL or "Cancel",
	OnAccept = function()
		Stats.ResetSession()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
})

StaticPopupDialogs["ONECAST_AUTOLOOT"] = ns.Retranslate({
	text = L["Auto loot is off, so every catch opens a loot window you have to click.\n\nTurn on auto loot while you fish, so catches go straight to your bags? It goes back off when your weapons go back on. To keep it on all the time, use Options > Controls."],
	button1 = L["While fishing"],
	button2 = L["Not now"],
	button3 = L["Don't ask again"],
	OnAccept = function()
		ns.db.autoLootFishing = true
		if ns.UpdateLoot then
			ns.UpdateLoot()
		end
		ns.Print(L["auto loot is on while you fish. Change it under Fishing in OneCast's options."])
	end,
	OnAlt = function()
		ns.db.autoLootHint = false
		ns.Print(L["won't offer auto loot again. Turn the offer back on in OneCast's options."])
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
})

function Stats.OfferAutoLoot(autoLooted)
	if autoLootOffered or autoLooted or not (ns.db and ns.db.autoLootHint) or ns.db.autoLootFishing then
		return
	end
	if C_CVar.GetCVar("autoLootDefault") == "1" then
		return
	end
	autoLootOffered = true
	StaticPopup_Show("ONECAST_AUTOLOOT")
end

-- Pools and open water, counted apart: totals.ways = { pools = { catches, time, items = { [itemID] =
-- { count } } }, open = the same }, for the session, each zone and all time. The time between two casts
-- belongs to the first. From one pool to the next it counts for longer than a break does, as the way
-- round is part of fishing them.
local ROUND_GAP = 5 * 60
local way -- the last cast's: { kind = "pools" or "open", at, zone, session }

local function Way(totals, kind)
	totals.ways = totals.ways or {}
	totals.ways[kind] = totals.ways[kind] or { catches = 0, time = 0, items = {} }
	return totals.ways[kind]
end

function Stats.WayTime(now, s)
	local kind = ns.Pools and ns.Pools.AtPool and ns.Pools.AtPool() and "pools" or "open"
	local gap = way and now - way.at
	if gap and gap <= (way.kind == "pools" and kind == "pools" and ROUND_GAP or ACTIVE_GAP) then
		for _, totals in ipairs({ charDB.lifetime, ZoneTotals(way.zone), way.session == s and s or nil }) do
			local t = Way(totals, way.kind)
			t.time = t.time + gap
		end
	end
	way = { kind = kind, at = now, zone = CurrentZone(), session = s }
end

function Stats.WayCatch(fromPool, loot, s, zone)
	local kind = fromPool and "pools" or "open"
	if way then
		way.kind = kind -- what was caught says where the line really was
	end
	for _, totals in ipairs({ s, charDB.lifetime, ZoneTotals(zone) }) do
		local t = Way(totals, kind)
		t.catches = t.catches + 1
		for _, l in ipairs(loot) do
			t.items[l.id] = t.items[l.id] or { count = 0 }
			t.items[l.id].count = t.items[l.id].count + l.quantity
		end
	end
end

function Stats.OnCast()
	local now = GetServerTime()
	Stats.AutoNewSession("cast") -- "Start a new session": after a break, or each new day
	local s = Session()
	castZone = CurrentZone()
	castSpot = CurrentSpot(castZone)
	local zoneTotals = ZoneTotals(castZone)
	local spotTotals = SpotTotals(zoneTotals, castSpot)
	-- Where in the spot you fish from, averaged over your casts (up to the last 50), so the spot
	-- can be shown on the map with a waypoint.
	local mapID, px, py
	if ns.Pools and ns.Pools.ZonePosition then
		mapID, px, py = ns.Pools.ZonePosition()
	end
	if mapID then
		if spotTotals.mapID ~= mapID or not spotTotals.x then
			spotTotals.mapID, spotTotals.x, spotTotals.y, spotTotals.fixes = mapID, px, py, 1
		else
			local n = math.min((spotTotals.fixes or 1) + 1, 50)
			spotTotals.x = spotTotals.x + (px - spotTotals.x) / n
			spotTotals.y = spotTotals.y + (py - spotTotals.y) / n
			spotTotals.fixes = n
		end
	end
	Stats.WayTime(now, s)
	local today = Stats.Today()
	if s.lastCast and now - s.lastCast <= ACTIVE_GAP then
		local gap = now - s.lastCast
		s.activeTime = s.activeTime + gap
		charDB.lifetime.activeTime = charDB.lifetime.activeTime + gap
		zoneTotals.activeTime = zoneTotals.activeTime + gap
		spotTotals.activeTime = spotTotals.activeTime + gap
		if today then
			today.activeTime = today.activeTime + gap
		end
	end
	-- Fish per hour with and without a lure: this stretch counts as whatever is on now.
	local lured = ns.Lure and ns.Lure.IsActive()
	local wasLured = castLured == "with"
	castLured = lured and "with" or "without"
	-- The lure just ran out: with Luremaster, say once what that costs.
	local luremaster = not lured and wasLured and ns.Lure.Luremaster and ns.Lure.Luremaster()
	if luremaster and ns.Lure.Choice() ~= ns.Lure.NONE then
		ns.Print(string.format(L["your lure is off, so Luremaster's %d%% chance of an extra fish is too. "]
			.. L["The tackle box puts another on."], luremaster))
	end
	local rates = charDB.lureRates
	if s.lastCast and now - s.lastCast <= ACTIVE_GAP then
		rates[castLured].time = rates[castLured].time + (now - s.lastCast)
	end
	s.start = s.start or now
	s.lastCast = now
	s.casts = s.casts + 1
	charDB.lifetime.casts = charDB.lifetime.casts + 1
	zoneTotals.casts = zoneTotals.casts + 1
	spotTotals.casts = spotTotals.casts + 1
	if today then
		today.casts = today.casts + 1
	end
	if s.skillStart == nil then
		s.skillStart = FishingSkill()
	end
	awaitingLoot = true

	if summaryTimer then
		summaryTimer:Cancel()
	end
	summaryTimer = C_Timer.NewTimer(ACTIVE_GAP + 1, Stats.PrintSessionSummary)

	-- Open on every cast: closing the window (or the mini bar) only hides it until the next one.
	-- In mini mode, the slim bar opens instead. Another OneCast page that's open stays open.
	if ns.db and ns.db.statsMini and ns.Mini then
		if ns.db.openOnCast then
			ns.Mini.OnCast()
		end
		RefreshIfShown()
	elseif ns.db and ns.db.openOnCast and not (frame and frame:IsShown())
		and not ns.Hub.IsOpen() then
		Stats.Show()
		autoOpened = true
	else
		RefreshIfShown()
	end
end

-- "Open stats when your pole goes on": each time a fishing pole is equipped, the stats (or the
-- mini bar) open, closed by hand earlier or not. A pole already on at login wasn't just put on:
-- what's equipped is only noted once you're in the world, when the game has it.
local hadPole
function Stats.NotePole()
	hadPole = ns.HasFishingPole and ns.HasFishingPole() or false
end
function Stats.CheckPoleOn()
	local has = ns.HasFishingPole and ns.HasFishingPole() or false
	local was = hadPole
	hadPole = has
	if not has or was ~= false or not (ns.db and ns.db.openOnPole) then
		return
	end
	if ns.db.statsMini and ns.Mini then
		if not ns.Mini.IsShown() then
			ns.Mini.Show(true)
		end
	elseif not (frame and frame:IsShown()) and not ns.Hub.IsOpen() then
		Stats.Show()
		autoOpened = true
	end
end

local function OnLootReady(autoLooted)
	if not awaitingLoot or not IsFishingLoot() then
		return
	end
	awaitingLoot = false

	local loot = {}
	for slot = 1, GetNumLootItems() do
		if GetLootSlotType(slot) == Enum.LootSlotType.Item then
			local icon, name, quantity, _, quality = GetLootSlotInfo(slot)
			local link = GetLootSlotLink(slot)
			local id = link and tonumber(link:match("item:(%d+)"))
			if id then
				loot[#loot + 1] = { id = id, name = name, icon = icon, quality = quality,
					quantity = quantity or 1, link = link }
			end
		end
	end

	local zone = CurrentZone()
	local s = Session()
	-- Luremaster: on a lured cast, every fish past the first is its extra fish.
	if castLured == "with" and ns.Lure and ns.Lure.Luremaster and ns.Lure.Luremaster() then
		local fish = 0
		for _, l in ipairs(loot) do
			if ns.Collection and ns.Collection.IsFish(l.id) then
				fish = fish + l.quantity
			end
		end
		for _, totals in ipairs({ s, charDB.lifetime }) do
			totals.luremaster = totals.luremaster or { lured = 0, extra = 0 }
			totals.luremaster.lured = totals.luremaster.lured + 1
			totals.luremaster.extra = totals.luremaster.extra + math.max(0, fish - 1)
		end
	end
	AddCatch(s, zone, loot)
	AddCatch(charDB.lifetime, zone, loot)
	AddCatch(ZoneTotals(zone), zone, loot)
	local today = Stats.Today()
	if today then
		AddCatch(today, zone, loot)
	end
	local zoneTotals = ZoneTotals(zone)
	zoneTotals.cleanCatches = (zoneTotals.cleanCatches or 0) + 1
	Stats.CountAtSkill(zoneTotals, "skillCatches")
	AddToLog(zone, loot)
	if ns.Camp then
		ns.Camp.OnCatch(zone, loot)
	end
	if ns.Pools and ns.Pools.OnLoot then
		Stats.WayCatch(ns.Pools.OnLoot(loot), loot, s, zone)
	end

	-- The spot the line went out at, and the realm hour, for each item.
	local spot = SpotTotals(ZoneTotals(zone), zone == castZone and castSpot or CurrentSpot(zone))
	spot.catches = spot.catches + 1
	local hour = GetGameTime()
	for _, l in ipairs(loot) do
		spot.items[l.id] = spot.items[l.id] or { count = 0 }
		spot.items[l.id].count = spot.items[l.id].count + l.quantity
		local item = charDB.lifetime.items[l.id]
		item.hours = item.hours or {}
		item.hours[hour + 1] = (item.hours[hour + 1] or 0) + 1
	end

	CheckSkill()
	charDB.skill.catches = (charDB.skill.catches or 0) + 1
	charDB.lureRates[castLured].catches = charDB.lureRates[castLured].catches + 1

	-- Which are new for the collection, asked before the catch is added to it.
	local new = {}
	if ns.Collection then
		for _, l in ipairs(loot) do
			new[l.id] = ns.Collection.IsFish(l.id) and not ns.Collection.HasCaught(l.id)
		end
		s.newFish = (s.newFish or 0) + (ns.Collection.OnCatch(loot, zone) or 0)
	end
	for _, l in ipairs(loot) do
		local why = Stats.NotableReason(l, new[l.id])
		if why then
			AddNotable(zone, l, why)
		end
	end
	UpdateBests(zone)
	if today then
		Stats.PriceToday(today)
	end
	if ns.Extravaganza then
		ns.Extravaganza.OnCatch(loot)
	end
	AlertIfRare(loot)
	CountWanted(loot)
	Stats.OfferAutoLoot(autoLooted)
	if ns.Achievements then
		ns.Achievements.Later()
	end
	if ns.Report then
		ns.Report.Check()
	end
	RefreshIfShown()
end

-- Which fishing message this is, if any: "escaped" (a fish got away) or "notHooked" (reeled
-- before a bite). By the game's own ID for the message where it gives one, which holds in every
-- language, else by its text.
local MESSAGE_IDS = { ERR_FISH_ESCAPED = "escaped", ERR_FISH_NOT_HOOKED = "notHooked" }

local function GameMessageKind(messageType, message)
	if messageType and GetGameMessageInfo and not ns.Secret(messageType) then
		local ok, id = pcall(GetGameMessageInfo, messageType)
		if ok and id and MESSAGE_IDS[id] then
			return MESSAGE_IDS[id]
		end
	end
	if type(message) ~= "string" or ns.Secret(message) then
		return nil
	end
	if ERR_FISH_ESCAPED and message == ERR_FISH_ESCAPED then
		return "escaped"
	elseif ERR_FISH_NOT_HOOKED and message == ERR_FISH_NOT_HOOKED then
		return "notHooked"
	elseif (SPELL_FAILED_NOT_FISHABLE and message == SPELL_FAILED_NOT_FISHABLE)
		or message:find("didn't land in fishable water", 1, true) then
		return "notFishable"
	end
end

-- A cast that didn't land in water: it was counted when the line went out, so it comes off again.
local function UndoCast()
	if not (awaitingLoot and charDB) then
		return
	end
	awaitingLoot = false
	local s = Session()
	s.casts = math.max(0, s.casts - 1)
	charDB.lifetime.casts = math.max(0, charDB.lifetime.casts - 1)
	local today = Stats.Today()
	if today then
		today.casts = math.max(0, today.casts - 1)
	end
	if castZone then
		local zoneTotals = ZoneTotals(castZone)
		zoneTotals.casts = math.max(0, zoneTotals.casts - 1)
		local spotTotals = SpotTotals(zoneTotals, castSpot)
		spotTotals.casts = math.max(0, spotTotals.casts - 1)
	end
end

-- Other fishing messages that arrive while a line is out, kept (the last few) for the report:
-- if a fishing message is ever missed, it shows there and can be matched. Only ones about
-- fishing, by the game's ID for them or their words, so a zone being discovered or a key pressed
-- out of turn doesn't fill it up.
local FISHY = { "fish", "hook", "bobber", "lure", "catch", "caught", "line", "reel", "bite", "pool", "school" }

local function AboutFishing(id, message)
	if id and id:find("FISH") then
		return true
	end
	local lower = message:lower()
	-- A cast that couldn't see its target, not a fishing line: the game's own text for it.
	if (SPELL_FAILED_LINE_OF_SIGHT and message == SPELL_FAILED_LINE_OF_SIGHT) or lower:find("line of sight", 1, true) then
		return false
	end
	-- Fishing in the client's own words ("Angeln", "Pêche"), then the English ones.
	local fishing = ns.GetFishingName and ns.GetFishingName()
	if type(fishing) == "string" and fishing ~= "" and lower:find(fishing:lower(), 1, true) then
		return true
	end
	for _, word in ipairs(FISHY) do
		if lower:find(word, 1, true) then
			return true
		end
	end
	return false
end

local function NoteMessage(event, messageType, message)
	if type(message) ~= "string" or ns.Secret(message) or message == "" then
		return
	end
	local okID, id = false, nil
	if messageType and GetGameMessageInfo then
		okID, id = pcall(GetGameMessageInfo, messageType)
	end
	id = okID and type(id) == "string" and id or nil
	if not AboutFishing(id, message) then
		return
	end
	charDB.messagesWhileFishing = charDB.messagesWhileFishing or {}
	local list = charDB.messagesWhileFishing
	for _, seen in ipairs(list) do
		if seen.text == message then
			seen.count = seen.count + 1
			return
		end
	end
	table.insert(list, 1, { text = message, event = event, id = id, count = 1 })
	list[KEEP.noted + 1] = nil
end

local function OnFishEscaped()
	if not awaitingLoot then
		return
	end
	awaitingLoot = false
	local s = Session()
	s.escapes = (s.escapes or 0) + 1
	charDB.lifetime.escapes = (charDB.lifetime.escapes or 0) + 1
	local zone = CurrentZone()
	local rank, _, modifier = FishingSkill()
	-- Short of a sub-zone's own higher level, a getaway is expected there and says nothing
	-- about the rest of the zone. The spot is where the line went out, not where you are now.
	local spot = zone == castZone and castSpot or CurrentSpot(zone)
	local spotNeeded = ns.SPOT_FISHING_SKILL and ns.SPOT_FISHING_SKILL[spot]
	if spotNeeded and rank and rank + modifier < spotNeeded then
		RefreshIfShown()
		return
	end
	local z = ZoneTotals(zone)
	z.escapes = (z.escapes or 0) + 1
	Stats.CountAtSkill(z, "skillGetaways")
	-- The highest skill a fish has got away at, lure included: later skill-ups can outgrow it.
	-- An old value a clean run has already cleared doesn't count.
	if (z.cleanCatches or 0) >= CLEAN_CATCHES then
		z.escapeSkill = nil
	end
	z.cleanCatches = 0
	if rank then
		z.escapeSkill = math.max(z.escapeSkill or 0, rank + modifier)
	end
	if ns.Report then
		ns.Report.Check()
	end
	RefreshIfShown()
end

-- Fish per hour with and without a lure, each only after enough fishing to mean something.
local LURE_RATE_MIN_TIME = 5 * 60

function Stats.LureRates()
	local rates = { }
	for _, key in ipairs({ "with", "without" }) do
		local r = charDB.lureRates[key]
		if r.time >= LURE_RATE_MIN_TIME then
			rates[key] = r.catches / r.time * 3600
		end
	end
	return rates
end

-- The session for the minimap tooltip: "12 of 15 caught · 40/hr", or nil before the first cast.
function Stats.Summary()
	local s = Session()
	if s.casts == 0 then
		return nil
	end
	local rate = PerHour(s)
	return string.format(L["%d of %d caught%s"], s.catches, s.casts,
		rate and string.format(L["  ·  %.0f/hr"], rate) or "")
end

-- Most caught first, or by `sort`: "value" (what the stack is worth), "latest" (the last you
-- caught first) or "name". Ties go most caught, then by name.
local function SortedItems(items, sort, totals)
	local list = {}
	for id, item in pairs(items) do
		local r = { id = id, name = item.name, icon = item.icon, quality = item.quality, count = item.count }
		r.name = r.name or C_Item.GetItemNameByID(id)
		if sort == "value" then
			r.key = Stats.CatchWorth(totals, id, r.count) or 0
		elseif sort == "latest" then
			local last = charDB and charDB.lastCaught and charDB.lastCaught[id]
			r.key = last and last.time or 0
		end
		list[#list + 1] = r
	end
	table.sort(list, function(a, b)
		if sort == "name" and a.name ~= b.name then
			return (a.name or "") < (b.name or "")
		end
		if a.key and a.key ~= b.key then
			return a.key > b.key
		end
		if a.count ~= b.count then
			return a.count > b.count
		end
		return (a.name or "") < (b.name or "")
	end)
	return list
end

-- Summary rows for a view: { label, value } pairs, shown like the character sheet's stats.
local GREY = "|cff9d9d9d"
local GREEN = "|cff20ff20"
local RED = "|cffff2020"
local SEP = GREY .. "  ·  |r"

-- Rates per place need some fishing behind them to mean anything.
local MIN_RATE_TIME = 5 * 60
local function Rate(count, seconds)
	if count and count > 0 and seconds and seconds >= MIN_RATE_TIME then
		return count / seconds * 3600
	end
end

-- "12m", "2h 40m": for estimates, where seconds would be false precision.
local function ShortDuration(seconds)
	local minutes = math.max(1, math.floor(seconds / 60 + 0.5))
	if minutes < 60 then
		return minutes .. "m"
	end
	return string.format(L["%dh %02dm"], math.floor(minutes / 60), minutes % 60)
end

local function Ago(time)
	local seconds = math.max(0, GetServerTime() - time)
	if seconds < 3600 then
		return math.max(1, math.floor(seconds / 60)) .. L["m ago"]
	elseif seconds < 86400 then
		return math.floor(seconds / 3600) .. L["h ago"]
	end
	return math.floor(seconds / 86400) .. L["d ago"]
end

-- The latest catch this session: { id, name, icon, quality, quantity, time }, or nil.
function Stats.LatestCatch()
	local s = Session()
	local last = charDB and charDB.log and charDB.log[1]
	if not (last and s.start and last.time and last.time >= s.start) then
		return nil
	end
	return last
end

-- "just now" for the first minute, then as Ago.
function Stats.Since(time)
	if GetServerTime() - time < 60 then
		return L["just now"]
	end
	return Ago(time)
end

local function Append(list, more)
	for _, entry in ipairs(more) do
		list[#list + 1] = entry
	end
	return list
end

local function CountKeys(t)
	local n = 0
	for _ in pairs(t) do
		n = n + 1
	end
	return n
end

local function ItemTotal(items)
	local n = 0
	for _, item in pairs(items) do
		n = n + item.count
	end
	return n
end

-- A headline number for the tiles under the skill bar: { value, caption, tooltip }.
local function Tile(value, caption, tooltip)
	return { value = value or (GREY .. "-|r"), caption = caption, tooltip = tooltip }
end

-- Gold for a big number: "4.1g", "35s", "80c", in the coins' own colours.
local function ShortGold(copper)
	if copper >= 1000000 then
		return string.format(L["|cffffd100%.0fg|r"], copper / 10000)
	elseif copper >= 10000 then
		return string.format(L["|cffffd100%.1fg|r"], copper / 10000)
	elseif copper >= 100 then
		return string.format(L["|cffc7c7cf%ds|r"], math.floor(copper / 100))
	end
	return string.format(L["|cffeda55f%dc|r"], math.floor(copper))
end

local function PriceSources(sources)
	local names = {}
	for _, source in ipairs(Stats.PRICE_SOURCES) do
		if sources[source.name] then
			names[#names + 1] = source.name
		end
	end
	return table.concat(names, L[" and "])
end

-- What the session's value covers: its catch, and what was inside what you opened.
WhatCaught = function(s)
	local opened = Containers.OpenedCount(s)
	if opened == 0 then
		return L["this session's catch"]
	end
	return string.format(opened == 1 and L["this session's catch (with what was inside the trunk, clam or bloated fish you opened)"]
		or L["this session's catch (with what was inside the %d trunks, clams or bloated fish you opened)"], opened)
end

-- What it sells for at auction, said once for the tiles: grey junk and bound items count at the
-- vendor's price, and so does anything worth more there or with no auction price yet.
local AUCTION_NOTE = L["\n\nJunk, bound items and anything with no auction price (or worth more to a vendor) count at the vendor's price."]

-- How old the auction prices are, as a tooltip's last line.
local function AgeNote()
	local age = ns.Prices and ns.Prices.AgeText()
	return age and "\n\n" .. age or ""
end

-- Gold per hour of fishing: at auction prices where an addon has them, else the vendor's.
local function GoldTile(value, seconds, what)
	local auction = value.priced
	local copper = auction and value.auction or value.vendor
	local shown = copper > 0 and seconds and seconds >= 60 and ShortGold(copper / seconds * 3600)
	return Tile(shown, auction and L["gold/hr (AH)"] or L["gold/hr (vendor)"],
		string.format(auction and L["What %s is worth per hour of fishing, at auction prices."]
			or L["What %s is worth per hour of fishing, at vendor prices."], what)
		.. (auction and (L["\n\nAuction prices from: "] .. PriceSources(value.sources) .. L[AUCTION_NOTE] .. AgeNote())
			or L[" Auctionator, TSM, Naowh Forever or Forever Profiteer add auction prices."]))
end

-- Vendor and auction gold per hour of fishing, as two tiles.
local function VendorTile(value, seconds, what)
	local copper = value.vendor
	return Tile(copper > 0 and seconds and seconds >= 60 and ShortGold(copper / seconds * 3600), L["vendor/hr"],
		string.format(L["What %s sells to a vendor for, per hour of fishing."], what))
end


local function AuctionTile(value, seconds, what)
	local copper, priced = value.auction, value.priced
	local tip = L["Needs Auctionator, TradeSkillMaster, Naowh Forever or Forever Profiteer, with prices from the auction house."]
	if priced then
		tip = string.format(L["What %s is worth at auction, per hour of fishing.\n\nPrices from: %s"], what, PriceSources(value.sources))
			.. L[AUCTION_NOTE] .. (value.unpriced and L["\nScan at the auction house to price the rest."] or "") .. AgeNote()
	elseif #Stats.PriceSources() > 0 then
		local names = {}
		for _, source in ipairs(Stats.PriceSources()) do
			names[#names + 1] = source.name
		end
		tip = L["No auction prices yet for "] .. what .. L[". Price addon: "] .. table.concat(names, ", ")
			.. L[". Scan at the auction house to fill them in."]
	end
	return Tile(priced and copper > 0 and seconds and seconds >= 60 and ShortGold(copper / seconds * 3600),
		L["auction/hr"], tip)
end

-- What items are worth, to a vendor and at auction: "1g 73s vendor  ·  9g 75s AH".
local function WorthText(value, items)
	local text = ShortGold(value.vendor) .. GREY .. (value.loading and L[" vendor (loading)|r"] or L[" vendor|r"])
	if value.priced then
		text = text .. SEP .. ShortGold(value.auction) .. GREY .. L[" AH|r"]
		-- Old prices: an orange mark, with how old on hover.
		if ns.Prices and select(2, ns.Prices.AgeText()) then
			text = text .. " |cffff8040!|r"
		end
	elseif next(items) and ns.Prices and ns.Prices.CanScan() then
		text = text .. SEP .. GREY .. L["scan at the AH|r"]
	end
	return text
end

-- The Worth row: short gold on the row, every coin on hover.
local function WorthRow(value, items)
	return { L["Worth"], WorthText(value, items), {
		tip = function(tooltip)
			tooltip:SetText(L["What it's worth"])
			tooltip:AddDoubleLine(L["To a vendor"], Coins(value.vendor), 1, 0.82, 0, 1, 1, 1)
			if value.priced then
				tooltip:AddDoubleLine(L["At auction"], Coins(value.auction), 1, 0.82, 0, 1, 1, 1)
			end
			local age = value.priced and ns.Prices and ns.Prices.AgeText()
			if age then
				tooltip:AddLine(age)
			end
			-- Catch to cook to sell: the fish worth more cooked, with recipes you know.
			local gain, fish = 0, 0
			if ns.Cooking then
				gain, fish = ns.Cooking.Gain(items)
			end
			if gain > 0 then
				tooltip:AddDoubleLine(L["Cooked where it pays"], "+" .. Coins(gain), 1, 0.82, 0, 0.12, 1, 0)
				tooltip:AddLine(string.format(L["Cook %d of these fish with recipes you know, rather than sell them raw. "]
					.. L["Each fish's tooltip says how."], fish), 0.8, 0.8, 0.8, true)
			end
		end,
	} }
end

-- The pools' row: what they've given and their gold an hour, with open water's beside it on hover. A
-- trunk counts at what one usually holds, opened or not. Nil until a catch has come from a pool.
local WAY_TIME = 5 * 60 -- seconds of fishing one way before its gold an hour means anything
function Stats.WaysRow(totals)
	local ways = totals.ways
	if not (ways and ways.pools and ways.pools.catches > 0 and ns.Plan) then
		return nil
	end
	local function Text(t)
		if not t then
			return GREY .. "-|r"
		end
		local text = string.format(t.catches == 1 and L["%d catch"] or L["%d catches"], t.catches)
		if t.time >= WAY_TIME then
			local worth = 0
			for id, item in pairs(t.items) do
				worth = worth + ns.Plan.Price(id) * item.count
			end
			text = text .. SEP .. string.format(L["%s an hour"], ShortGold(worth / t.time * 3600))
		end
		return text
	end
	return { L["From pools"], Text(ways.pools), {
		tip = function(tooltip)
			tooltip:SetText(L["Pools or open water"])
			tooltip:AddDoubleLine(L["Round the pools"], Text(ways.pools), 1, 0.82, 0, 1, 1, 1)
			tooltip:AddDoubleLine(L["Open water"], Text(ways.open), 1, 0.82, 0, 1, 1, 1)
			tooltip:AddLine(" ")
			tooltip:AddLine(L["The way from pool to pool is counted, and a trunk is worth what one usually holds. Gold an hour shows after five minutes."], 1, 1, 1, true)
			tooltip:AddLine(L["Point at a pool before you cast at it, so OneCast knows it's one."], 0.6, 0.8, 1, true)
		end,
	} }
end

-- About how long `catches` more will take, at this session's pace (or your usual one).
local function CatchesAndTime(catches)
	local text = string.format(catches == 1 and L["about %d catch"] or L["about %d catches"], catches)
	local rate = PerHour(Session()) or PerHour(charDB.lifetime)
	if rate and rate > 0 then
		text = text .. GREY .. "  (" .. ShortDuration(catches / rate * 3600) .. ")|r"
	end
	return text
end

-- What a stack is worth, short: at auction if a price addon has it, else the vendor's. "" if nothing.
local function StackWorth(itemID, count)
	local price = AuctionPrice(itemID) or VendorPrice(itemID)
	if not price or price <= 0 then
		return ""
	end
	return "  " .. ShortGold(price * count)
end

Stats.ShortGold = ShortGold

-- One item's price: its auction price, else the vendor's; nil if it has neither.
function Stats.ItemPrice(itemID)
	local price = AuctionPrice(itemID) or VendorPrice(itemID)
	return price and price > 0 and price or nil
end

function Stats.CatchWorth(totals, id, count)
	local Price = Stats.ItemPrice
	local held = totals and totals.inside and totals.inside[id]
	if not held then
		local price = Price(id)
		return price and price * count
	end
	local worth = 0
	for itemID, entry in pairs(held) do
		worth = worth + (Price(itemID) or 0) * entry.count
	end
	local unopened = math.max(0, count - (totals.opened and totals.opened[id] or 0))
	worth = worth + (Price(id) or 0) * unopened
	return worth > 0 and worth or nil
end

-- Items as rows with their count, share of the catch and worth: "x43  77%  1.2g". `totals`,
-- when given, has what was inside the trunks: a trunk is worth what came out of it.
local function ShareRows(items, sort, totals)
	local list = SortedItems(items, sort, totals)
	local total = ItemTotal(items)
	for _, r in ipairs(list) do
		-- Sorted by value, the sort has worked it out already.
		local worth
		if sort == "value" then
			worth = r.key > 0 and r.key or nil
		else
			worth = Stats.CatchWorth(totals, r.id, r.count)
		end
		r.right = string.format("x%d" .. GREY .. "  %d%%|r", r.count, math.floor(r.count / math.max(total, 1) * 100 + 0.5))
			.. (worth and ("  " .. ShortGold(worth)) or "")
		r.opened = totals and totals.inside and totals.inside[r.id] and true or nil
	end
	return list
end

-- The catch's rows with what each container held under it, indented: { child = true }, the last
-- of each { last = true }, for the list to draw as a tree.
local function WithContents(rows, totals)
	local out = {}
	for _, r in ipairs(rows) do
		out[#out + 1] = r
		local held = totals.inside and totals.inside[r.id]
		if held then
			local children = SortedItems(held, charDB.catchSort)
			for i, c in ipairs(children) do
				c.icon = c.icon or C_Item.GetItemIconByID(c.id)
				c.child, c.last = true, i == #children
				c.right = string.format("x%d", c.count) .. StackWorth(c.id, c.count)
				out[#out + 1] = c
			end
		end
	end
	return out
end

-- What was inside what you opened, under the catch: "x2  inside  45s". For what was opened
-- before OneCast kept it by container.
local function ContentRows(totals)
	local list = SortedItems(totals.contents or {})
	for _, r in ipairs(list) do
		r.icon = r.icon or C_Item.GetItemIconByID(r.id)
		r.right = string.format("x%d" .. GREY .. L["  inside|r"], r.count) .. StackWorth(r.id, r.count)
	end
	return list
end

-- Each spot in a zone, best fish per hour first: { name, icon, right, spot, zone }.
local function SpotRows(z, zone)
	local rows = {}
	for name, t in pairs(z.spots or {}) do
		if t.casts > 0 then
			local topID, topCount
			for id, item in pairs(t.items) do
				if not topCount or item.count > topCount then
					topID, topCount = id, item.count
				end
			end
			local rate = PerHour(t)
			rows[#rows + 1] = { name = name, spot = t, zone = zone, rate = rate,
				icon = topID and C_Item.GetItemIconByID(topID) or "Interface\\Icons\\INV_Misc_Fish_68",
				right = string.format(L["%d caught%s"], t.catches, rate and string.format(L["  %.0f/hr"], rate) or "") }
		end
	end
	table.sort(rows, function(a, b)
		if (a.rate or -1) ~= (b.rate or -1) then
			return (a.rate or -1) > (b.rate or -1)
		end
		return a.spot.catches > b.spot.catches
	end)
	return rows
end

-- Where one item has been caught, best rate first: zones, and spots (each with its zone).
local function PlacesFor(itemID)
	local zones, spots = {}, {}
	local function ByRate(a, b)
		if (a.rate or -1) ~= (b.rate or -1) then
			return (a.rate or -1) > (b.rate or -1)
		end
		return a.count > b.count
	end
	for zoneName, z in pairs(charDB.zoneStats) do
		local item = z.items and z.items[itemID]
		if item and item.count > 0 then
			zones[#zones + 1] = { name = zoneName, count = item.count, rate = Rate(item.count, z.activeTime) }
		end
		for spotName, t in pairs(z.spots or {}) do
			local s = t.items and t.items[itemID]
			if s and s.count > 0 then
				spots[#spots + 1] = { name = spotName, zone = zoneName, spot = t, count = s.count,
					rate = Rate(s.count, t.activeTime) }
			end
		end
	end
	table.sort(zones, ByRate)
	table.sort(spots, ByRate)
	return zones, spots
end

local function PlaceText(place)
	if not place then
		return GREY .. "-|r"
	end
	return place.name .. GREY .. "  " .. (place.rate and string.format(L["%.0f/hr"], place.rate) or ("x" .. place.count)) .. "|r"
end

local function SessionTitle(s)
	return L["Session  "] .. Stats.FormatDuration(s.start and GetServerTime() - s.start or 0)
end

-- Now: this session, your skill's progress, and what's biting.
local function NowView(zone)
	local s = Session()
	local rank, maxRank = FishingSkill()
	local gained = SkillGained(s)
	local rate = PerHour(s)
	local skillRate = gained > 0 and Rate(gained, s.activeTime)
	-- What's priced: the catch, with what was inside what you opened in place of the containers.
	local worth, what = Worth(s), WhatCaught(s)
	local value = Value(worth) -- priced once, for the tiles and the Worth row
	-- The fish an hour, against your best.
	local best = charDB.bests and charDB.bests.rate
	local rateTip = L["Catches per hour of fishing this session. Breaks of over 2 minutes don't count."]
	if best then
		rateTip = rateTip .. string.format(L["\n\nYour best: %.0f an hour, %s%s."], best.value, date("%d %b %Y", best.time) or "?",
			best.zone and string.format(L[" in %s"], best.zone) or "")
		if rate and s.activeTime >= BEST_MIN_TIME then
			rateTip = rateTip .. (rate >= best.value and L["\nThis session is your best yet."]
				or string.format(L["\nThis session: %.0f%% of it."], rate / best.value * 100))
		end
	end
	local tiles = {
		Tile(rate and string.format("%.0f", rate), L["fish/hr"], rateTip),
		VendorTile(value, s.activeTime, what),
		AuctionTile(value, s.activeTime, what),
	}

	-- Caught, and how many got away: the share of bites lost says if the zone's too much for you.
	local caught = string.format(L["%d of %d casts"], s.catches, s.casts)
	local escapes = s.escapes or 0
	if escapes > 0 then
		caught = caught .. SEP .. RED .. string.format(L["%d got away (%d%%)"], escapes,
			math.floor(escapes / math.max(escapes + s.catches, 1) * 100 + 0.5)) .. "|r"
	end
	local stats = { { L["Caught"], caught } }
	-- Luremaster's extra fish, once a lured catch has been counted.
	local lm = s.luremaster
	if lm and lm.lured > 0 then
		stats[#stats + 1] = { L["Luremaster"], string.format(L["%s+%d extra fish|r"], lm.extra > 0 and GREEN or "", lm.extra), {
			tip = function(tooltip)
				tooltip:SetText(L["Luremaster"])
				tooltip:AddLine(L["Your Legacy tree talent: while a lure is on, a chance of an extra fish. "]
					.. L["These are the extra fish it's given you this session, out of your catches with a lure on."], 1, 1, 1, true)
				tooltip:AddLine(" ")
				tooltip:AddDoubleLine(L["This session"], string.format(L["+%d from %d lured catches"], lm.extra, lm.lured),
					1, 0.82, 0, 1, 1, 1)
				local life = charDB.lifetime.luremaster
				if life then
					tooltip:AddDoubleLine(L["All time"], string.format(L["+%d from %d lured catches"], life.extra, life.lured),
						1, 0.82, 0, 1, 1, 1)
				end
			end,
		} }
	end
	-- What's new for the collection this session, each fish on hover.
	local news = Stats.SessionNew(s)
	if #news > 0 then
		stats[#stats + 1] = { L["New for you"], GREEN .. string.format(L["%d new|r"], #news), {
			tip = function(tooltip)
				tooltip:SetText(L["New for your collection"])
				for _, n in ipairs(news) do
					local color = Stats.QualityColor(n.quality)
					tooltip:AddLine((n.icon and ("|T" .. n.icon .. ":14:14|t ") or "") .. (color and color.hex or "|cffffffff")
						.. (n.name or "?") .. "|r", 1, 1, 1)
				end
				tooltip:AddLine(" ")
				tooltip:AddLine(L["Click: open the collection"], 0.6, 0.8, 1)
			end,
			click = function()
				if ns.Book then
					ns.Book.Show()
					if news[1] then
						ns.Book.ShowFish(news[1].id)
					end
				end
			end,
		} }
	end
	local capped = rank and maxRank and rank >= maxRank and maxRank >= Stats.TopSkill()
	if capped then
		-- At the highest Fishing there is, skill-ups are over: what's left is whether your gear
		-- is enough for these waters, and what's still to catch in them.
		Append(stats, Stats.CappedRows(zone))
	elseif rank then
		stats[#stats + 1] = { L["Skill gained"], (gained > 0 and (GREEN .. "+" .. gained .. "|r") or "+0")
			.. (skillRate and (SEP .. string.format(L["%.0f/hr"], skillRate)) or "") }
		if rank >= maxRank then
			stats[#stats + 1] = { L["Skill cap"], GREY .. string.format(L["at %d"], maxRank) .. L[": train to go higher|r"] }
		else
			stats[#stats + 1] = { L["Next point"], CatchesAndTime(CatchesToGo(rank, 1)) }
			stats[#stats + 1] = { string.format(L["To %d"], maxRank), CatchesAndTime(CatchesToGo(rank, maxRank - rank)) }
		end
	end
	-- What it's worth, vendor and auction in one row.
	stats[#stats + 1] = WorthRow(value, worth)
	stats[#stats + 1] = Stats.WaysRow(s)
	if ns.Extravaganza then
		Append(stats, ns.Extravaganza.StatusRows(zone))
	end
	local camp = ns.Camp and ns.Camp.StatusText()
	if camp then
		stats[#stats + 1] = { L["Camp"], GREEN .. camp .. "|r" }
	end
	-- What the fish in your bags would do for your Cooking (Cooking.lua), when there's room.
	if #stats < STAT_ROWS and ns.Cooking then
		stats[#stats + 1] = ns.Cooking.SessionRow()
	end

	local rows, listTitle
	if s.catches > 0 then
		rows, listTitle = ShareRows(s.items, charDB.catchSort, s), L["Caught this session"]
		-- What was inside the trunks, crates and clams you opened: under each, as a tree.
		if s.inside then
			rows = WithContents(rows, s)
		else
			Append(rows, ContentRows(s))
		end

	else
		local z = charDB.zoneStats[zone]
		rows, listTitle = z and ShareRows(z.items, charDB.catchSort) or {}, L["Caught here before"]
	end
	-- The Cooking row clicked: the list is "Cook your catch" (Cooking.lua) until Back.
	if Stats.CookListShown() then
		local cookRows, cookTitle, cookEmpty = ns.Cooking.ListRows()
		return SessionTitle(s), tiles, stats, cookRows, cookTitle, cookEmpty
	end
	return SessionTitle(s), tiles, stats, rows, listTitle, L["Nothing caught here yet. Cast to start."]
end

-- The session list shows "Cook your catch" in place of the catch (the Cooking row's click).
function Stats.CookListShown()
	return charDB and charDB.sessionList == "cook" and ns.Cooking ~= nil and not (ns.db and ns.db.cookHints == false)
end

function Stats.ShowCookList(on)
	charDB.sessionList = on and "cook" or nil
	if frame then
		Stats.Refresh()
	end
end

-- Farm, for one fish: where it comes up most, and how it's going here.
local function FarmTargetView(itemID, zone)
	local life = charDB.lifetime.items[itemID]
	local name = life and life.name or ns.ItemName(itemID)
	local color = Stats.QualityColor(life and life.quality or C_Item.GetItemQualityByID(itemID))
	local zones, spots = PlacesFor(itemID)

	local z = charDB.zoneStats[zone]
	local hereCount = z and z.items[itemID] and z.items[itemID].count or 0
	local hereRate = z and Rate(hereCount, z.activeTime)
	local share = z and hereCount > 0 and math.floor(hereCount / math.max(ItemTotal(z.items), 1) * 100 + 0.5)
	local best = zones[1]
	local tiles = {
		Tile(hereRate and string.format("%.0f", hereRate), L["per hour here"],
			L["How many you catch per hour of fishing in "] .. zone .. L[". Shows after 5 minutes of fishing here."]),
		Tile(share and (share .. "%"), L["of catches here"], L["Its share of everything you've caught in "] .. zone .. "."),
		Tile(best and best.rate and string.format("%.0f", best.rate), L["per hour at best"],
			best and (L["Your best zone for it: "] .. best.name .. ".") or L["Where you've caught it most often, per hour."]),
	}

	local s = Session()
	local sessionCount = s.items[itemID] and s.items[itemID].count or 0
	local sessionRate = Rate(sessionCount, s.activeTime)
	local last = charDB.lastCaught and charDB.lastCaught[itemID]
	local price = VendorPrice(itemID)
	local ah, source = AuctionPrice(itemID)
	-- With more than one price addon, which one this price is from; with one, just "AH".
	local ahLabel = #Stats.PriceSources() > 1 and source and (" " .. source .. "|r") or L[" AH|r"]
	local stats = {
		{ L["This session"], "x" .. sessionCount .. (sessionRate and (SEP .. string.format(L["%.0f/hr"], sessionRate)) or "") },
		{ L["Best zone"], PlaceText(zones[1]) },
		{ L["Best spot"], PlaceText(spots[1]) },
		{ L["Caught"], tostring(life and life.count or 0)
			.. (last and (SEP .. string.format(L["last %s"], Ago(last.time)) .. GREY .. ", " .. (last.zone or "?") .. "|r") or "") },
		{ L["Price each"], (price and Coins(price) or "-") .. (ah and (SEP .. Coins(ah) .. GREY .. ahLabel) or "") },
	}

	local icon = life and life.icon or C_Item.GetItemIconByID(itemID)
	local rows = {}
	for _, place in ipairs(spots) do
		rows[#rows + 1] = { name = place.name, spot = place.spot, zone = place.zone, icon = icon,
			label = place.name ~= place.zone and (place.name .. GREY .. "  " .. place.zone .. "|r") or place.name,
			right = (place.rate and string.format(L["%.0f/hr  "], place.rate) or "") .. "x" .. place.count }
	end
	local title = (color and color.hex or "|cffffffff") .. name .. "|r"
	return title, tiles, stats, rows, L["Where it bites, best first"], L["Not caught at a spot yet."]
end

-- Farm: is this zone worth it, its spots, or a fish to farm.
local function FarmView(zone)
	if charDB.farmTarget then
		return FarmTargetView(charDB.farmTarget, zone)
	end
	local z = charDB.zoneStats[zone] or NewTotals()
	local rate = PerHour(z)
	local zoneWorth = Worth(z)
	local value = Value(zoneWorth)
	local spots = SpotRows(z, zone)
	local bestSpot = spots[1]
	local tiles = {
		Tile(rate and string.format("%.0f", rate), L["fish/hr here"],
			L["Catches per hour of all your fishing in "] .. zone .. "."),
		GoldTile(value, z.activeTime, L["your catch here"]),
		Tile(bestSpot and bestSpot.rate and string.format("%.0f", bestSpot.rate), L["best spot/hr"],
			bestSpot and (L["Your best spot here: "] .. bestSpot.name .. ".") or L["Your best spot here, per hour."]),
	}
	local caught = tostring(z.catches)
	if (z.escapes or 0) > 0 then
		caught = caught .. SEP .. RED .. z.escapes .. L[" got away|r"]
	end
	local stats = {
		{ L["Caught here"], caught },
		{ L["Fishing time"], Stats.FormatDuration(z.activeTime) },
		{ L["Best spot"], bestSpot and bestSpot.name or (GREY .. "-|r") },
		WorthRow(value, zoneWorth),
	}
	stats[#stats + 1] = Stats.WaysRow(z)

	if charDB.farmList == "fish" then
		local rows = SortedItems(charDB.lifetime.items)
		for _, r in ipairs(rows) do
			local best = PlacesFor(r.id)[1]
			r.pick = true
			r.right = best and (best.name .. GREY .. "  " .. (best.rate and string.format(L["%.0f/hr"], best.rate) or ("x" .. best.count)) .. "|r")
				or ("x" .. r.count)
		end
		return zone, tiles, stats, rows, L["Pick a fish to farm"], L["Nothing caught yet."]
	end
	return zone, tiles, stats, spots, L["Spots here, best first"], L["No spots here yet. Cast to start."]
end

-- Records: personal bests, the notable catches, and lifetime totals.
local function BestTip(text, best)
	if not best then
		return text .. L[" Set once a session has 15 minutes of fishing."]
	end
	return text .. string.format(L[" Set %s%s."], date("%d %b %Y", best.time), best.zone and string.format(L[" in %s"], best.zone) or "")
end

local function RecordsView()
	local life = charDB.lifetime
	local bests = charDB.bests or {}
	local tiles = {
		Tile(bests.rate and string.format("%.0f", bests.rate.value), L["best fish/hr"],
			BestTip(L["Your most fish per hour in a session."], bests.rate)),
		bests.auction and Tile(ShortGold(bests.auction.value), L["best gold/hr"],
			BestTip(L["Your most gold per hour in a session, at auction prices that day."], bests.auction)
			.. (bests.vendor and string.format(L["\n\nYour best at vendor prices: %s."], ShortGold(bests.vendor.value)) or ""))
		or Tile(bests.vendor and ShortGold(bests.vendor.value), L["best gold/hr"],
			BestTip(L["Your most vendor gold per hour in a session."], bests.vendor)),
		Tile(bests.skill and (GREEN .. "+" .. bests.skill.value .. "|r"), L["best skill gain"],
			BestTip(L["Your most Fishing skill gained in one session."], bests.skill)),
	}
	local rate = PerHour(life)
	local stats = {
		{ L["Fish caught"], tostring(life.catches) .. (rate and (SEP .. string.format(L["%.0f/hr"], rate)) or "") },
		{ L["Fishing time"], Stats.FormatDuration(life.activeTime) },
		{ L["Longest session"], bests.time and (Stats.FormatDuration(bests.time.value) .. GREY .. "  " .. date("%d %b", bests.time.time) .. "|r")
			or (GREY .. "-|r") },
	}
	if ns.Collection then
		local caught, total = ns.Collection.Progress()
		stats[#stats + 1] = { L["Collection"], string.format(L["%d of %d caught"], caught, total) }
	end
	stats[#stats + 1] = { L["Zones fished"], tostring(CountKeys(life.zones)) }
	local rows = {}
	if charDB.recordsList == "sessions" then
		-- Recent sessions: when and where, catches and fish per hour; the rest in the tooltip.
		for i, h in ipairs(charDB.history or {}) do
			local hourly = h.time and h.time >= 60 and h.catches / h.time * 3600
			rows[i] = { icon = h.top and C_Item.GetItemIconByID(h.top) or 133888, session = h,
				name = (h.start and date("%a %d %b", h.start) or "?") .. GREY .. "  " .. (h.zone or "?") .. "|r",
				right = tostring(h.catches) .. (hourly and (SEP .. string.format(L["%.0f/hr"], hourly)) or "") }
		end
		return L["All-time records"], tiles, stats, rows, L["Recent sessions"],
			L["No finished sessions yet. A session ends when you reset it (the Reset session button, or /onecast reset)."]
	end
	for i, e in ipairs(charDB.notable or {}) do
		rows[i] = { id = e.id, icon = e.icon, quality = e.quality, right = date("%d %b", e.time),
			name = (e.name or "?") .. (e.quantity and e.quantity > 1 and (" x" .. e.quantity) or ""),
			note = (e.why == "new" and L["New for your collection. "] or e.why == "wanted" and L["Wanted. "] or "")
				.. string.format(L["Caught in %s, %s."], e.zone or "?", ns.Clock(date("%d %b %H:%M", e.time))) }
	end
	return L["All-time records"], tiles, stats, rows, L["Notable catches"],
		L["Nothing yet. Rare catches, wanted fish and new fish for your collection show here."]
end

-- The tabs' names in /onecast commands.
local VIEW_ALIAS = { spots = "farm", alltime = "records" }
local function CurrentView()
	local view = charDB.view or "session"
	view = VIEW_ALIAS[view] or view
	if view ~= "farm" and view ~= "records" then
		view = "session"
	end
	return view
end

-- A view's section title, summary pairs, item rows, list title and empty-list text. A row is
-- { id, name, icon, quality, right } where `right` is the right-hand text; spot rows have `spot` and
-- `zone`, fish to pick have `pick`, fish not caught yet have `missing`.
local function BuildView(view)
	local zone = CurrentZone()
	if view == "farm" then
		return FarmView(zone)
	elseif view == "records" then
		return RecordsView()
	end
	return NowView(zone)
end

-- What's known about fishing in a zone, for this character. `kind` is:
--   "note"     a reported quirk (ZONE_FISHING_NOTE), until a fish gets away there
--   "getaways" fish have got away here at this skill or higher, whatever the level says
--   "outgrown" no known level, and fish got away, but only at lower skill than this
--   "clear"    no known level, and 10 or more catches with no getaways
--   "unknown"  no known level, and too little to go on
--   "level"    a known level, but this character's skill can't be read
--   "ok"       skill meets the known level
--   "short"    skill is `short` points below the known level
-- Shared by the stats window and the book's Zones view, so the two can't disagree. `spot`,
-- the sub-zone you're standing in, uses its own level where it has one (SPOT_FISHING_SKILL);
-- `place` is then the spot's name rather than the zone's.
function Stats.ZoneStatus(zone, spot)
	local rank, _, modifier = FishingSkill()
	local here = charDB.zoneStats[zone]
	-- Enough catches in a row since the last getaway and it no longer counts against the zone:
	-- it could have come from a lure's bonus, or from before a skill-up.
	local cleared = here and (here.cleanCatches or 0) >= CLEAN_CATCHES
	local spotNeeded = spot and ns.SPOT_FISHING_SKILL and ns.SPOT_FISHING_SKILL[spot]
	local status = {
		place = spotNeeded and spot or zone,
		needed = spotNeeded or ns.ZONE_FISHING_SKILL and ns.ZONE_FISHING_SKILL[zone],
		note = ns.ZONE_FISHING_NOTE and ns.ZONE_FISHING_NOTE[zone],
		escapes = not cleared and here and here.escapes or 0,
		catches = here and here.catches or 0,
		escapeSkill = not cleared and here and here.escapeSkill or nil, -- nil for getaways from before 0.5.0
	}
	local effective = rank and rank + modifier
	local outgrown = status.escapeSkill and effective and effective > status.escapeSkill
	if status.note and status.escapes == 0 then
		-- A reported quirk, not a measured level, so it gives way to real getaways.
		status.kind = "note"
	elseif not status.needed then
		-- No data for this zone: judge from what has actually happened here.
		if outgrown then
			status.kind = "outgrown"
		elseif status.escapes > 0 then
			status.kind = "getaways"
		elseif status.catches >= 10 then
			status.kind = "clear"
		else
			status.kind = "unknown"
		end
	elseif not rank then
		status.kind = "level"
	elseif effective >= status.needed then
		-- The level is Classic's: a getaway at this skill or higher says Forever's is higher.
		if status.escapeSkill and effective <= status.escapeSkill then
			status.kind = "getaways"
		else
			status.kind = "ok"
		end
	else
		status.kind = "short"
		status.short = status.needed - rank - modifier
	end
	return status
end

-- At the highest Fishing there is, in place of skill gained and the cap: your Fishing with your
-- gear and lure against what these waters need, and what none of your characters has caught here.
function Stats.CappedRows(zone)
	local rows = {}
	local rank, _, modifier = FishingSkill()
	local effective = rank + (modifier or 0)
	local status = Stats.ZoneStatus(zone, GetSubZoneText and GetSubZoneText() or nil)
	local verdict
	if status.needed and effective >= status.needed then
		verdict = GREEN .. L["enough here|r"]
	elseif status.needed then
		verdict = RED .. (status.needed - effective) .. L[" short of "] .. status.needed .. "|r"
	end
	rows[#rows + 1] = { L["With gear"], tostring(effective) .. (verdict and (SEP .. verdict) or ""), {
		tip = function(tooltip)
			-- The same breakdown as the Fishing bar's: each piece of gear, the lure and food.
			Stats.SkillTooltip(tooltip)
			if status.needed then
				tooltip:AddLine(" ")
				tooltip:AddLine(string.format(L["%s needs %d for no fish to get away."], status.place, status.needed), 1, 1, 1, true)
			end
			tooltip:AddLine(L["Past 300, only fishing gear, a lure and fishing food add more: the wardrobe's Gear guide has the best gear."], 0.7, 0.7, 0.7, true)
		end,
		click = function()
			if ns.Wardrobe and ns.Wardrobe.ShowGear then
				ns.Wardrobe.ShowGear()
			end
		end,
	} }
	-- What's left to catch in these waters, by every character.
	local missing = {}
	for _, fish in ipairs(ns.FISH or {}) do
		if ns.Collection and not ns.Collection.HasCaught(fish.id) then
			local here = false
			for _, z in ipairs(fish.zones or {}) do
				here = here or z == zone
			end
			for _, more in ipairs(fish.more or {}) do
				here = here or more[1] == zone
			end
			if here then
				missing[#missing + 1] = fish
			end
		end
	end
	if #missing == 0 then
		rows[#rows + 1] = { L["Still to catch"], GREEN .. L["all caught here|r"] }
	else
		rows[#rows + 1] = { L["Still to catch"], #missing .. GREY .. L[" here|r"], {
			tip = function(tooltip)
				tooltip:SetText(L["Still to catch in "] .. zone)
				for _, fish in ipairs(missing) do
					local icon = C_Item.GetItemIconByID(fish.id)
					tooltip:AddLine((icon and ("|T" .. icon .. ":14:14|t ") or "") .. (C_Item.GetItemNameByID(fish.id) or fish.name), 1, 1, 1)
				end
				tooltip:AddLine(" ")
				tooltip:AddLine(L["Click: this zone in the collection"], 0.6, 0.8, 1)
			end,
			click = function()
				if ns.Book and ns.Book.ShowZoneFish then
					ns.Book.ShowZoneFish(zone, "missing") -- what's still to catch here, as the row says
				elseif ns.Book then
					ns.Book.Show()
				end
			end,
		} }
	end
	return rows
end

-- The zone's status as a coloured sentence, for dark backgrounds.
local function Verdict(zone, spot)
	local rank, maxRank = FishingSkill()
	if not rank then
		return GREY .. L["Fishing skill not found.|r"]
	end
	local status = Stats.ZoneStatus(zone, spot)
	zone = status.place
	if status.kind == "note" then
		return string.format(L["|cff20ff20%s: %s.|r"], zone, status.note)
	elseif status.kind == "getaways" and status.needed then
		return string.format(L["|cffff2020%s is listed at %d, but fish got away here at %d skill: it may need more.|r"],
			zone, status.needed, status.escapeSkill)
	elseif status.kind == "getaways" then
		return string.format(L["|cffff2020%s: level unknown, but %d fish got away here: skill too low.|r"],
			zone, status.escapes)
	elseif status.kind == "outgrown" then
		return string.format(L["%s%s: level unknown. Fish got away at %d skill, and you're above that now.|r"],
			GREY, zone, status.escapeSkill)
	elseif status.kind == "clear" then
		return string.format(L["|cff20ff20%s: level unknown, but no fish got away in %d catches.|r"],
			zone, status.catches)
	elseif status.kind == "unknown" then
		return GREY .. zone .. L[": fishing level unknown. Getaways here will show if your skill is too low.|r"]
	elseif status.kind == "ok" then
		return string.format(L["|cff20ff20%s needs %d: no fish should get away.|r"], zone, status.needed)
	end
	-- A lure in the bags that would close the gap is the more useful thing to say.
	local hint = ns.Lure and ns.Lure.CoverHint(status.short) or ns.Food and ns.Food.CoverHint(status.short)
	if hint then
		return string.format(L["|cffff2020%s needs %d: %d short, fish will get away.|r |cffffd100%s|r"],
			zone, status.needed, status.short, hint)
	end
	-- Past the highest rank's cap, no skill gets there: only lures and fishing gear can.
	local top = Stats.TopSkill()
	if rank >= top then
		return string.format(L["|cffff2020%s needs %d: %d short, fish will get away.|r %sA lure or fishing gear makes up the rest.|r"],
			zone, status.needed, status.short, GREY)
	elseif rank + status.short > top then
		return string.format(L["|cffff2020%s needs %d: %d short, fish will get away.|r %sabout %d catches to go (train first), then a lure or fishing gear for the last %d.|r"],
			zone, status.needed, status.short, GREY, CatchesToGo(rank, top - rank), rank + status.short - top)
	end
	return string.format(L["|cffff2020%s needs %d: %d short, fish will get away.|r %sabout %d catches to go%s.|r"],
		zone, status.needed, status.short, GREY, CatchesToGo(rank, status.short),
		rank + status.short > maxRank and L[" (train first)"] or "")
end

-- The verdict, and under it what Forever's players have seen there (Atlas.lua), for tooltips.
function Stats.ZoneVerdict(zone, spot)
	local verdict = Verdict(zone, spot)
	local atlas = ns.Atlas and ns.Atlas.ZoneLine(zone)
	return atlas and (verdict .. "\n" .. GREY .. atlas .. "|r") or verdict
end

-- The zone's status in short parts, for the strip under the skill bar: `mood` ("good", "bad",
-- "warn" or "unknown"), the place, what it needs, and a word or two on how you stand. The full
-- sentence (ZoneVerdict) goes in its tooltip.
function Stats.ZoneBadge(zone, spot)
	local status = Stats.ZoneStatus(zone, spot)
	local badge = { place = status.place, needed = status.needed }
	local kind = status.kind
	if status.needed and kind ~= "getaways" then
		badge.need = string.format(L["needs %d"], status.needed)
	elseif status.needed then
		badge.need = L["listed at "] .. status.needed
	elseif kind ~= "note" then
		badge.need = L["level unknown"]
	end
	if kind == "ok" then
		badge.mood, badge.status = "good", L["No fish get away"]
	elseif kind == "short" then
		if (ns.Lure and ns.Lure.CoverHint(status.short)) or (ns.Food and ns.Food.CoverHint(status.short)) then
			badge.mood, badge.status = "warn", status.short .. L[" skill short"] -- yellow: a lure in your bags covers it
		else
			badge.mood, badge.status = "bad", status.short .. L[" skill short"]
		end
	elseif kind == "getaways" then
		badge.mood, badge.status = "bad", L["Fish get away"]
	elseif kind == "clear" then
		badge.mood, badge.status = "good", L["None got away yet"]
	elseif kind == "note" then
		badge.mood, badge.status = "good", L["No minimum skill"]
	elseif kind == "outgrown" then
		badge.mood, badge.status = "unknown", L["Past the last getaway"]
	elseif kind == "level" then
		badge.mood, badge.status = "unknown", L["Skill not found"]
	else
		badge.mood, badge.status = "unknown", L["Watching for getaways"]
	end
	return badge
end

Stats.FishingSkill = FishingSkill
Stats.CatchesToGo = CatchesToGo
Stats.CurrentZone = CurrentZone

-- Skill bar fraction and value text.
local function SkillStatus()
	local rank, maxRank, modifier = FishingSkill()
	if not rank then
		return 0, "?"
	end
	local value = modifier > 0 and string.format(L["%d|cff20ff20+%d|r/%d"], rank, modifier, maxRank)
		or string.format("%d/%d", rank, maxRank)
	return rank / math.max(maxRank, 1), value
end

local function SelectView(view)
	charDB.view = view
	Stats.Refresh()
end

-- Window ----------------------------------------------------------------------------
-- Built from Blizzard's own templates (portrait frame, inset, red panel buttons, top tabs,
-- character-sheet section headers), so it wears Forever's bronze skin like the native
-- Options and Character windows. Each template falls back to a plain look if missing.

local function TryCreate(frameType, name, parent, template)
	local ok, f = pcall(CreateFrame, frameType, name, parent, template)
	if ok then
		return f
	end
end

local function HasAtlas(atlas)
	return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) ~= nil
end

local function SetTitle(f, text)
	if f.SetTitle then
		f:SetTitle(text)
	elseif f.TitleContainer and f.TitleContainer.TitleText then
		f.TitleContainer.TitleText:SetText(text)
	elseif f.TitleText then
		f.TitleText:SetText(text)
	end
end

-- Share of the portrait circle the icon fills. A square fits wholly inside a circle at
-- 1/sqrt(2) of its diameter, so nothing of the picture is cut off.
local PORTRAIT_ICON_SCALE = 0.7

local function SetPortrait(f, texture)
	-- Black circle in the portrait, the icon drawn smaller on top, so the whole picture shows
	-- inside the ring instead of the icon being cropped to the circle.
	local portrait = (f.PortraitContainer and f.PortraitContainer.portrait) or f.portrait
	if portrait and portrait.GetParent then
		local holder = portrait:GetParent()
		local layer, sublevel = portrait:GetDrawLayer()
		portrait:SetColorTexture(0, 0, 0, 1)
		local icon = holder:CreateTexture(nil, layer, nil, math.min(7, (sublevel or 0) + 1))
		icon:SetPoint("CENTER", portrait)
		local width = portrait:GetWidth()
		local size = (width > 10 and width or 60) * PORTRAIT_ICON_SCALE -- templates use 60
		icon:SetSize(size, size)
		icon:SetTexture(texture)
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- trim the icon's own bevelled border
		-- Masked to the portrait's own circle, not the icon's, so only the ring bounds it.
		local mask = holder:CreateMaskTexture()
		mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(portrait)
		icon:AddMaskTexture(mask)
		return
	end
	if f.SetPortraitToAsset then
		f:SetPortraitToAsset(texture)
	elseif f.portrait and SetPortraitToTexture then
		SetPortraitToTexture(f.portrait, texture)
	end
end
ns.SetPortrait = SetPortrait -- shared with the collection book

-- The game's close button (X) closes its window through the game's panel manager (HideUIPanel),
-- which an addon's window can't use in combat: "Interface action failed because of an AddOn".
-- A window's own close callback comes first; this one just hides the window, which is fine then.
local function CloseOwn(frame)
	frame.onCloseCallback = function()
		frame:Hide()
		return false -- closed: the panel manager isn't needed
	end
end

local function CreateShell(name, titleText, icon)
	local f = TryCreate("Frame", name, UIParent, "ButtonFrameTemplate")
	if f then
		CloseOwn(f)
		SetTitle(f, titleText)
		SetPortrait(f, icon)
		f.Inset:ClearAllPoints()
		f.Inset:SetPoint("TOPLEFT", 4, -60)
		f.Inset:SetPoint("BOTTOMRIGHT", -6, 28)
		ns.Theme.Frame(f, f.Inset)
		return f, f.Inset
	end

	-- Fallback: classic dialog frame with a plain inset.
	f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
	CloseOwn(f)
	f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 24,
		insets = { left = 6, right = 6, top = 6, bottom = 6 } })
	local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOP", 0, -12)
	title:SetText(titleText)
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -2, -2)
	f.CloseButton = close
	local inset = TryCreate("Frame", nil, f, "InsetFrameTemplate") or CreateFrame("Frame", nil, f)
	inset:SetPoint("TOPLEFT", 10, -60)
	inset:SetPoint("BOTTOMRIGHT", -10, 32)
	ns.Theme.Frame(f, inset)
	return f, inset
end

-- Profession rank bar, after Forever's professions window: gold title above a blue bar
-- with "Fishing 188/225" centred on it and a bright glint at the fill's edge. Recreated
-- here because Blizzard's bar belongs to its professions UI. Animated: the glint pulses,
-- a shine sweeps along the fill now and then, and a skill-up slides the bar and flashes.
local RANK_BLUE = { 0.16, 0.36, 0.86 }
-- Seconds: between shine sweeps, for the bar to slide to a new rank, and for the water to slide.
local BAR_TIME = { shine = 4, grow = 0.6, water = 0.5 }

-- Forever's own profession rank bar, for Fishing: the professions window's frame and backing,
-- with Fishing's animated water fill (a 60-frame flipbook) and the bright flare at its edge,
-- revealed up to your skill by the bar's mask. Built from the game's atlases, after
-- Blizzard_ProfessionsRankBar.xml, since that template belongs to the professions UI.
local WATER_FILL, WATER_FLARE = "Skillbar_Fill_Flipbook_Fishing", "Skillbar_Flare_Fishing"
local WATER_FRAME_HEIGHT = 34 -- each flipbook frame's height in the atlas

local function WaterBar(parent, name)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetPoint("TOPLEFT", EDGE, BAR_TOP)
	holder:SetPoint("TOPRIGHT", -EDGE, BAR_TOP)
	holder:SetHeight(BAR_HEIGHT)

	local back = holder:CreateTexture(nil, "ARTWORK", nil, 1)
	back:SetAtlas("Professions-skillbar-bg")
	back:SetPoint("TOPLEFT")
	back:SetPoint("BOTTOMRIGHT")

	local fill = holder:CreateTexture(nil, "ARTWORK", nil, 2)
	fill:SetAtlas(WATER_FILL)
	fill:SetPoint("TOPLEFT", 5, -3)
	fill:SetPoint("TOPRIGHT", -3, -3) -- the frame's right side is thinner: a full bar reaches it
	fill:SetHeight(18)

	local flare = holder:CreateTexture(nil, "ARTWORK", nil, 2)
	flare:SetSize(53, 16)
	flare:SetBlendMode("ADD")
	if HasAtlas(WATER_FLARE) then
		flare:SetAtlas(WATER_FLARE)
	else
		flare:Hide()
	end

	-- A flash over the water on a skill-up.
	local surge = holder:CreateTexture(nil, "ARTWORK", nil, 2)
	surge:SetAllPoints(fill)
	surge:SetTexture("Interface\\Buttons\\WHITE8x8")
	surge:SetBlendMode("ADD")
	surge:SetVertexColor(0.55, 0.85, 1)
	surge:SetAlpha(0)

	-- The mask shows the water up to your skill; it has its own soft right edge.
	local mask = holder:CreateMaskTexture()
	mask:SetAtlas("Professions-skillbar-mask", true, nil, nil, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetPoint("LEFT", fill, "LEFT", 1, 0)
	fill:AddMaskTexture(mask)
	flare:AddMaskTexture(mask)
	surge:AddMaskTexture(mask)
	flare:SetPoint("RIGHT", mask, "RIGHT", 0, 0)

	local border = holder:CreateTexture(nil, "ARTWORK", nil, 3)
	border:SetAtlas("Professions-skillbar-frame")
	border:SetPoint("TOPLEFT")
	border:SetPoint("BOTTOMRIGHT")

	local textHolder = CreateFrame("Frame", nil, holder)
	textHolder:SetAllPoints(fill)
	textHolder:SetFrameLevel(holder:GetFrameLevel() + 5)
	-- OneCast's own small print, as everywhere else, with a shadow to stand out from the water.
	local text = textHolder:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	text:SetPoint("CENTER", 0, 0)
	text:SetShadowColor(0, 0, 0, 1)
	text:SetShadowOffset(1, -1)

	-- The water flows on a loop while the window is open (hidden frames don't animate).
	local flow = holder:CreateAnimationGroup()
	flow:SetLooping("REPEAT")
	local flipbook = flow:CreateAnimation("FlipBook")
	flipbook:SetTarget(fill)
	flipbook:SetDuration(2)
	flipbook:SetFlipBookColumns(2)
	flipbook:SetFlipBookFrameWidth(0)
	flipbook:SetFlipBookFrameHeight(0)

	-- The theme's water: Fishing's own, another profession's flipbook (Alchemy's bubbling green,
	-- Blacksmithing's molten metal), or Fishing's tinted. Each has 2 columns of 34-pixel frames.
	local function ApplyWater()
		local atlas, flareName, tint = WATER_FILL, WATER_FLARE, nil
		if ns.Theme and ns.Theme.Water then
			atlas, flareName, tint = ns.Theme.Water()
		end
		flow:Stop()
		fill:SetAtlas(atlas)
		local info = C_Texture.GetAtlasInfo(atlas)
		local rows = info and info.height and math.max(1, math.floor(info.height / WATER_FRAME_HEIGHT + 0.5)) or 30
		flipbook:SetFlipBookRows(rows)
		flipbook:SetFlipBookFrames(rows * 2)
		fill:SetDesaturated(tint ~= nil)
		fill:SetVertexColor(tint and tint[1] or 1, tint and tint[2] or 1, tint and tint[3] or 1)
		local flareAtlas = HasAtlas(flareName) and flareName or WATER_FLARE
		if HasAtlas(flareAtlas) then
			flare:SetAtlas(flareAtlas)
		end
		flare:SetVertexColor(tint and tint[1] or 1, tint and tint[2] or 1, tint and tint[3] or 1)
		surge:SetVertexColor(tint and tint[1] or 0.55, tint and tint[2] or 0.85, tint and tint[3] or 1)
		if not ns.ReduceMotion() then
			flow:Play()
		end
	end
	ApplyWater()
	if ns.Theme and ns.Theme.OnChange then
		ns.Theme.OnChange(ApplyWater)
	end

	local flash = surge:CreateAnimationGroup()
	local flashIn = flash:CreateAnimation("Alpha")
	flashIn:SetFromAlpha(0)
	flashIn:SetToAlpha(0.6)
	flashIn:SetDuration(0.15)
	flashIn:SetOrder(1)
	local flashOut = flash:CreateAnimation("Alpha")
	flashOut:SetFromAlpha(0.6)
	flashOut:SetToAlpha(0)
	flashOut:SetDuration(0.9)
	flashOut:SetSmoothing("OUT")
	flashOut:SetOrder(2)

	local current, target, from, started
	local function Place(fraction)
		-- As Blizzard's bar: the mask is the bar's width times your progress. Full, its soft right
		-- edge is pushed past the water's end, so the last of it isn't faded.
		mask:SetWidth(math.max(1, holder:GetWidth() * fraction + (fraction >= 1 and 40 or 0)))
		flare:SetShown(fraction > 0.01 and fraction < 1 and HasAtlas(WATER_FLARE))
	end
	local function Slide(self)
		local t = math.min(1, (GetTime() - started) / BAR_TIME.water)
		current = from + (target - from) * (1 - (1 - t) ^ 3)
		Place(current)
		if t >= 1 then
			started = nil
			self:SetScript("OnUpdate", nil)
		end
	end

	function holder:SetRank(fraction, valueText)
		text:SetText("|cffffd100" .. name .. "|r  " .. valueText) -- gold label, white value, as every stat
		if target == fraction then
			return
		end
		if target and fraction > target and not ns.ReduceMotion() then
			flash:Stop()
			flash:Play()
		end
		from = current or 0
		target = fraction
		if ns.ReduceMotion() then
			current = fraction -- straight there
			Place(fraction)
			return
		end
		started = GetTime()
		self:SetScript("OnUpdate", Slide)
	end

	holder:SetScript("OnSizeChanged", function()
		if current then
			Place(current)
		end
	end)
	holder:HookScript("OnShow", function()
		if ns.ReduceMotion() then
			flow:Stop()
		elseif not flow:IsPlaying() then
			flow:Play()
		end
	end)
	holder.water = true
	return holder
end

local function RankBar(parent, name)
	if HasAtlas(WATER_FILL) and HasAtlas("Professions-skillbar-frame") and HasAtlas("Professions-skillbar-mask") then
		return WaterBar(parent, name)
	end
	-- Without those atlases: a bar of our own in the same spirit.
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetPoint("TOPLEFT", EDGE, BAR_TOP)
	holder:SetPoint("TOPRIGHT", -EDGE, BAR_TOP)
	holder:SetHeight(BAR_HEIGHT)

	local frameBorder = CreateFrame("Frame", nil, holder, "BackdropTemplate")
	frameBorder:SetAllPoints()
	frameBorder:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8",
		edgeSize = 1 })
	frameBorder:SetBackdropColor(0.02, 0.02, 0.03, 0.9)
	frameBorder:SetBackdropBorderColor(0.55, 0.55, 0.58, 1)

	local bar = CreateFrame("StatusBar", nil, frameBorder)
	bar:SetPoint("TOPLEFT", 2, -2)
	bar:SetPoint("BOTTOMRIGHT", -2, 2)
	bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	bar:SetStatusBarColor(RANK_BLUE[1], RANK_BLUE[2], RANK_BLUE[3])
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	local fill = bar:GetStatusBarTexture()

	-- Sheen on the top half of the fill, so it reads as glass rather than flat.
	local sheen = bar:CreateTexture(nil, "ARTWORK", nil, 1)
	sheen:SetTexture("Interface\\Buttons\\WHITE8x8")
	sheen:SetPoint("TOPLEFT", fill, "TOPLEFT")
	sheen:SetPoint("BOTTOMRIGHT", fill, "RIGHT")
	if sheen.SetGradient and CreateColor then
		sheen:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.22))
	else
		sheen:SetVertexColor(1, 1, 1, 0.1)
	end

	-- Shine: a soft white band that sweeps along the fill, clipped to it.
	local clip = CreateFrame("Frame", nil, bar)
	clip:SetPoint("TOPLEFT", fill, "TOPLEFT")
	clip:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
	clip:SetClipsChildren(true)
	local shine = CreateFrame("Frame", nil, clip)
	shine:SetSize(40, 20)
	shine:SetPoint("RIGHT", clip, "LEFT")
	for i, alphas in ipairs({ { 0, 0.35 }, { 0.35, 0 } }) do
		local half = shine:CreateTexture(nil, "OVERLAY")
		half:SetTexture("Interface\\Buttons\\WHITE8x8")
		half:SetBlendMode("ADD")
		half:SetSize(20, 20)
		half:SetPoint("LEFT", (i - 1) * 20, 0)
		if half.SetGradient and CreateColor then
			half:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, alphas[1]), CreateColor(1, 1, 1, alphas[2]))
		else
			half:SetVertexColor(1, 1, 1, 0.15)
		end
	end
	local sweep = shine:CreateAnimationGroup()
	local move = sweep:CreateAnimation("Translation")
	move:SetDuration(1.1)
	move:SetSmoothing("IN_OUT")
	sweep:SetScript("OnFinished", function()
		C_Timer.After(BAR_TIME.shine, function()
			local width = fill:GetWidth()
			if holder:IsVisible() and width > 30 and ns.ReduceMotion() then
				sweep:GetScript("OnFinished")() -- not now: look again later
			elseif holder:IsVisible() and width > 30 then
				move:SetOffset(width + 40, 0)
				sweep:Play()
			elseif holder:IsVisible() then
				sweep:GetScript("OnFinished")()
			else
				holder.sweeping = false
			end
		end)
	end)

	-- Glint at the edge of the fill, gently pulsing.
	local spark = bar:CreateTexture(nil, "OVERLAY", nil, 2)
	spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
	spark:SetBlendMode("ADD")
	spark:SetSize(20, 34)
	spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)
	local pulse = spark:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local fade = pulse:CreateAnimation("Alpha")
	fade:SetFromAlpha(1)
	fade:SetToAlpha(0.45)
	fade:SetDuration(0.9)
	fade:SetSmoothing("IN_OUT")
	pulse:Play()

	-- Flash over the whole bar on a skill-up.
	local glow = bar:CreateTexture(nil, "OVERLAY", nil, 3)
	glow:SetAllPoints(fill)
	glow:SetTexture("Interface\\Buttons\\WHITE8x8")
	glow:SetBlendMode("ADD")
	glow:SetVertexColor(0.6, 0.8, 1, 1)
	glow:SetAlpha(0)
	local flash = glow:CreateAnimationGroup()
	local flashIn = flash:CreateAnimation("Alpha")
	flashIn:SetFromAlpha(0)
	flashIn:SetToAlpha(0.7)
	flashIn:SetDuration(0.15)
	flashIn:SetOrder(1)
	local flashOut = flash:CreateAnimation("Alpha")
	flashOut:SetFromAlpha(0.7)
	flashOut:SetToAlpha(0)
	flashOut:SetDuration(0.8)
	flashOut:SetOrder(2)

	local text = bar:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	text:SetPoint("CENTER", 0, 0)
	text:SetShadowOffset(1, -1)

	-- Slide towards the target rank rather than jumping.
	local current, target, from, started
	local function Slide(self)
		local t = math.min(1, (GetTime() - started) / BAR_TIME.grow)
		current = from + (target - from) * (1 - (1 - t) ^ 3)
		self:SetValue(current)
		spark:SetShown(current > 0.005 and current < 0.995)
		if t >= 1 then
			started = nil
			self:SetScript("OnUpdate", nil) -- idle until the next change
		end
	end

	function holder:SetRank(fraction, valueText)
		text:SetText("|cffffd100" .. name .. "|r  " .. valueText)
		if target == fraction then
			return
		end
		if target and fraction > target then
			flash:Stop()
			flash:Play()
		end
		from = current or 0
		target = fraction
		started = GetTime()
		bar:SetScript("OnUpdate", Slide)
		if not self.sweeping then
			self.sweeping = true
			sweep:GetScript("OnFinished")()
		end
	end

	holder:HookScript("OnShow", function(self)
		if not self.sweeping and target then
			self.sweeping = true
			sweep:GetScript("OnFinished")()
		end
	end)

	return holder
end

-- A slim scroll bar of the game's minimal kind, that the mouse can hold: drag the thumb, or
-- press the track to jump there and keep holding to drag. bar:Set(offset, max, visible, total)
-- after each draw; onScroll(offset) when the player moves it.
local function ScrollBar(parent, onScroll)
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetWidth(12) -- wider than it looks, to be easy to catch
	bar.track = bar:CreateTexture(nil, "ARTWORK")
	bar.track:SetColorTexture(0, 0, 0, 0.35)
	bar.track:SetPoint("TOP")
	bar.track:SetPoint("BOTTOM")
	bar.track:SetWidth(4)
	bar.thumb = bar:CreateTexture(nil, "OVERLAY")
	if HasAtlas("minimal-scrollbar-small-thumb-middle") then
		bar.thumb:SetAtlas("minimal-scrollbar-small-thumb-middle")
	else
		bar.thumb:SetColorTexture(1, 0.82, 0, 0.6)
	end
	bar.offset, bar.max = 0, 0
	function bar:Set(offset, max, visible, total)
		self.offset, self.max = offset, max
		self:SetShown(max > 0)
		if max <= 0 then
			return
		end
		local height = self:GetHeight() or 0
		self.thumbH = math.max(12, height * visible / math.max(total, 1))
		self.thumb:ClearAllPoints()
		self.thumb:SetPoint("TOP", self, "TOP", 0, -(height - self.thumbH) * offset / max)
		self.thumb:SetSize(6, self.thumbH)
	end
	local function CursorY()
		local _, y = GetCursorPosition()
		return y / bar:GetEffectiveScale()
	end
	-- The offset that puts the held point of the thumb under the mouse.
	local function OffsetAt(y)
		local top, height = bar:GetTop(), bar:GetHeight() or 0
		local span = height - (bar.thumbH or 12)
		if not top or span <= 0 then
			return 0
		end
		local share = (top - y - (bar.grab or 0)) / span
		return math.floor(math.max(0, math.min(1, share)) * bar.max + 0.5)
	end
	local function Move()
		local offset = OffsetAt(CursorY())
		if offset ~= bar.offset then
			bar.offset = offset
			onScroll(offset)
		end
	end
	local function Stop()
		bar:SetScript("OnUpdate", nil)
		bar.grab = nil
		bar.thumb:SetAlpha(bar:IsMouseOver() and 1 or 0.8)
	end
	bar:EnableMouse(true)
	bar:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" or self.max <= 0 then
			return
		end
		local y = CursorY()
		local thumbTop, thumbBottom = self.thumb:GetTop(), self.thumb:GetBottom()
		if thumbTop and thumbBottom and y <= thumbTop and y >= thumbBottom then
			self.grab = thumbTop - y -- held where it was pressed
		else
			self.grab = (self.thumbH or 12) / 2 -- the track: the thumb's middle jumps to the mouse
		end
		Move()
		self:SetScript("OnUpdate", Move)
	end)
	bar:SetScript("OnMouseUp", Stop)
	bar:SetScript("OnHide", Stop)
	bar:SetScript("OnEnter", function(self)
		self.thumb:SetAlpha(1)
	end)
	bar:SetScript("OnLeave", function(self)
		if not self.grab then
			self.thumb:SetAlpha(0.8)
		end
	end)
	bar.thumb:SetAlpha(0.8)
	return bar
end

-- A section's heading: the game's group finder category bar (common-button-list-collapseExpand),
-- its title in gold at the left, as Seeker LFG and the game's own lists have it.
local function SectionHeader(parent, y)
	local h = CreateFrame("Frame", nil, parent)
	h:SetPoint("TOPLEFT", EDGE, y)
	h:SetPoint("TOPRIGHT", -EDGE, y)
	h:SetHeight(HEADER_HEIGHT)
	local bg = h:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	if HasAtlas("common-button-list-collapseExpand") then
		bg:SetAtlas("common-button-list-collapseExpand")
	else
		bg:SetColorTexture(0.12, 0.1, 0.08, 0.9)
	end
	ns.Theme.Register(bg, "header")
	h.bg = bg
	h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	h.text:SetPoint("LEFT", 10, 0)
	h.text:SetJustifyH("LEFT")
	return h
end

-- Alternating row background, as on the character sheet's stat lines: Row shading (off, light
-- or strong) says how much. Every shaded row is kept, so a change of setting repaints them all.
-- A headline number's backing (`bg.tile`) is a little stronger again, and never goes plain.
local function ShadeRow(bg)
	local shading = ns.db and ns.db.rowShading or "strong"
	bg:SetShown((shading ~= "off" or bg.tile) and not bg.unshaded)
	local r, g, b = 1, 1, 1
	bg:SetVertexColor(1, 1, 1)
	bg:SetAlpha(1)
	if shading == "strong" then
		bg:SetColorTexture(r, g, b, bg.tile and 0.12 or 0.09)
	elseif HasAtlas("UI-Character-Info-Line-Bounce") then
		bg:SetAtlas("UI-Character-Info-Line-Bounce")
		bg:SetVertexColor(r, g, b)
		bg:SetAlpha(bg.tile and 0.5 or 0.3)
	else
		bg:SetColorTexture(r, g, b, bg.tile and 0.06 or 0.04)
	end
end

local function RowBackground(row, index)
	if index % 2 == 0 then
		return
	end
	local bg = row:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	Stats.shadedRows = Stats.shadedRows or {}
	table.insert(Stats.shadedRows, bg)
	ShadeRow(bg)
end

-- A headline number with a small caption under it, and a tooltip saying what it is.
local function StatTile(parent, index, top)
	local width = math.floor((INSET_WIDTH - 2 * EDGE - 2 * TILE_GAP) / 3)
	local t = CreateFrame("Frame", nil, parent)
	t:SetSize(width, TILE_HEIGHT)
	t:SetPoint("TOPLEFT", EDGE + (index - 1) * (width + TILE_GAP), top or TILES_TOP)
	t:EnableMouse(true)
	local bg = t:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg.tile = true
	Stats.shadedRows = Stats.shadedRows or {}
	table.insert(Stats.shadedRows, bg)
	ShadeRow(bg)
	t.value = t:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	t.value:SetPoint("TOP", 0, -6)
	t.value:SetWidth(width - 6)
	t.value:SetWordWrap(false)
	t.caption = t:CreateFontString(nil, "OVERLAY", "OneCastFontNormalSmall")
	t.caption:SetPoint("BOTTOM", 0, 6)
	t.caption:SetWidth(width - 6)
	t.caption:SetWordWrap(false)
	t:SetScript("OnEnter", function(self)
		if self.tooltip then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(self.caption:GetText())
			GameTooltip:AddLine(self.tooltip, 1, 1, 1, true)
			GameTooltip:Show()
		end
	end)
	t:SetScript("OnLeave", GameTooltip_Hide)
	return t
end

-- The zone strip under the skill bar: a status icon, the place and what it needs, and how you
-- stand on the right, on a band tinted to match. Hover for the whole story.
local MOODS = {
	good = { color = { 0.12, 1, 0 }, atlas = "UI-LFG-ReadyMark", file = "Interface\\RaidFrame\\ReadyCheck-Ready" },
	bad = { color = { 1, 0.25, 0.25 }, atlas = "UI-LFG-DeclineMark", file = "Interface\\RaidFrame\\ReadyCheck-NotReady" },
	warn = { color = { 1, 0.82, 0 }, atlas = "UI-LFG-PendingMark", file = "Interface\\RaidFrame\\ReadyCheck-Waiting" },
	unknown = { color = { 0.6, 0.6, 0.6 }, atlas = "UI-LFG-PendingMark", file = "Interface\\RaidFrame\\ReadyCheck-Waiting" },
}

local function ZoneStrip(parent)
	local strip = CreateFrame("Frame", nil, parent)
	strip:SetPoint("TOPLEFT", EDGE, STRIP_TOP)
	strip:SetPoint("TOPRIGHT", -EDGE, STRIP_TOP)
	strip:SetHeight(STRIP_HEIGHT)
	strip:EnableMouse(true)
	-- A card like the headline numbers' below it: their backing, a bar down the left in the
	-- mood's colour with its glow fading out from it, the place on top in full and how it's
	-- going under it, so nothing has to be cut short.
	strip.base = strip:CreateTexture(nil, "BACKGROUND", nil, 0)
	strip.base:SetAllPoints()
	strip.base.tile = true
	Stats.shadedRows = Stats.shadedRows or {}
	table.insert(Stats.shadedRows, strip.base)
	ShadeRow(strip.base)
	strip.band = strip:CreateTexture(nil, "BACKGROUND", nil, 1)
	strip.band:SetPoint("TOPLEFT")
	strip.band:SetPoint("BOTTOMLEFT")
	strip.band:SetPoint("RIGHT", strip, "CENTER", 0, 0)
	strip.band:SetTexture("Interface\\Buttons\\WHITE8x8")
	strip.band:SetBlendMode("ADD")
	strip.accent = strip:CreateTexture(nil, "BORDER")
	strip.accent:SetPoint("TOPLEFT")
	strip.accent:SetPoint("BOTTOMLEFT")
	strip.accent:SetWidth(3)
	strip.icon = strip:CreateTexture(nil, "ARTWORK")
	strip.icon:SetSize(18, 18)
	strip.icon:SetPoint("LEFT", PAD + 5, 0)
	strip.place = strip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	strip.place:SetPoint("TOPLEFT", strip.icon, "TOPRIGHT", 8, 7)
	strip.place:SetPoint("RIGHT", -PAD, 0)
	strip.place:SetJustifyH("LEFT")
	strip.status = strip:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	strip.status:SetPoint("TOPLEFT", strip.place, "BOTTOMLEFT", 0, -3)
	strip.status:SetPoint("RIGHT", -PAD, 0)
	strip.status:SetJustifyH("LEFT")

	function strip:Update(zone, spot)
		local badge = Stats.ZoneBadge(zone, spot)
		local mood = MOODS[badge.mood]
		local r, g, b = mood.color[1], mood.color[2], mood.color[3]
		if self.band.SetGradient and CreateColor then
			self.band:SetVertexColor(1, 1, 1, 1)
			self.band:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.16), CreateColor(r, g, b, 0))
		else
			self.band:SetVertexColor(r, g, b, 0.08)
		end
		self.accent:SetColorTexture(r, g, b, 0.9)
		if HasAtlas(mood.atlas) then
			self.icon:SetAtlas(mood.atlas)
		else
			self.icon:SetTexture(mood.file)
		end
		self.place:SetText(badge.place)
		-- "No fish get away  ·  needs 225": how it's going in the mood's colour, then the level.
		local status = string.format(L["|cff%02x%02x%02x%s|r"], r * 255, g * 255, b * 255, badge.status)
		self.status:SetText(badge.need and (status .. GREY .. "  ·  " .. badge.need .. "|r") or status)
		self.badge = badge
		self.tip = Stats.ZoneVerdict(zone, spot)
	end

	strip:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(self.badge and self.badge.place or "")
		local rank, _, modifier = FishingSkill()
		if self.badge and self.badge.needed then
			GameTooltip:AddDoubleLine(L["Fishing needed"], tostring(self.badge.needed), 1, 0.82, 0, 1, 1, 1)
		end
		if rank then
			GameTooltip:AddDoubleLine(L["Your skill"], modifier > 0 and string.format("%d + %d", rank, modifier) or tostring(rank),
				1, 0.82, 0, 1, 1, 1)
		end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(self.tip or "", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	strip:SetScript("OnLeave", GameTooltip_Hide)
	return strip
end

local function StatRowClick(self, button)
	local extra = self.extra
	if extra and extra.click and button == "LeftButton" then
		extra.click()
	end
end

local function StatRow(parent, index, y)
	local row = CreateFrame("Frame", nil, parent)
	row:SetPoint("TOPLEFT", 10, y)
	row:SetPoint("TOPRIGHT", -10, y)
	row:SetHeight(STAT_HEIGHT)
	RowBackground(row, index)
	row.label = row:CreateFontString(nil, "OVERLAY", "OneCastFontNormalSmall") -- gold, like "Health:"
	row.label:SetPoint("LEFT", PAD, 0)
	row.value = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.value:SetPoint("RIGHT", -PAD, 0)
	row.value:SetJustifyH("RIGHT")
	-- A row with more to say (`extra`: tip and click) takes the mouse; the others don't.
	row:SetScript("OnEnter", function(self)
		local extra = self.extra
		if extra and extra.tip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			extra.tip(GameTooltip)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	return row
end

-- Where a named area is on its zone map (ns.AREA_PLACES), by the name the game gives it in any
-- language: uiMapID, x, y, or nil. Some names are used in more than one zone, so the one on
-- `zoneMapID` wins when given. Names are matched to area IDs once, on first use.
local placesByName
function Stats.AreaPlace(name, zoneMapID)
	if not (name and ns.AREA_PLACES) then
		return nil
	end
	if not placesByName then
		placesByName = {}
		for areaID, place in pairs(ns.AREA_PLACES) do
			local areaName = C_Map.GetAreaInfo and C_Map.GetAreaInfo(areaID)
			if areaName and areaName ~= "" then
				placesByName[areaName] = placesByName[areaName] or {}
				table.insert(placesByName[areaName], place)
			end
		end
	end
	local list = placesByName[name]
	if not list then
		return nil
	end
	local place = list[1]
	for _, candidate in ipairs(list) do
		if candidate[1] == zoneMapID then
			place = candidate
		end
	end
	return place[1], place[2], place[3]
end

-- The world map at mapID, and with x and y (0 to 1 on that map) the game's own waypoint there,
-- tracked so its arrow shows. `label` names it in chat. False if it couldn't be opened.
local function ShowOnMap(mapID, x, y, label)
	if not mapID then
		return false
	end
	if InCombatLockdown() then
		ns.Print(L["the map can't be opened from here in combat."])
		return false
	end
	if x and y and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates
		and (not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(mapID)) then
		local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, x, y))
		if ok then
			if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
				pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
			end
			if label then
				ns.Print(string.format(L["waypoint set: %s (%.0f, %.0f)."], label, x * 100, y * 100))
			end
		end
	end
	if OpenWorldMap then
		OpenWorldMap(mapID)
	elseif WorldMapFrame then
		ShowUIPanel(WorldMapFrame)
		WorldMapFrame:SetMapID(mapID)
	end
	return true
end

-- Addons can't open a browser, so show the Wowhead address selected in a popup to copy.
local WOWHEAD_URL = "https://www.wowhead.com/forever/%s=%d" -- kind: "item", "spell", "npc" or "quest"

StaticPopupDialogs["ONECAST_WOWHEAD"] = ns.Retranslate({
	text = L["%s on Wowhead\nPress Ctrl+C to copy, then paste it into your browser."],
	button1 = CLOSE or "Close",
	hasEditBox = true,
	editBoxWidth = 280,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	OnShow = function(self, url)
		local box = self.EditBox or self.editBox
		box:SetText(url)
		box:HighlightText()
		box:SetFocus()
	end,
	-- Keep the address intact and selected if a key other than Ctrl+C is pressed.
	EditBoxOnTextChanged = function(box, url)
		if box:GetText() ~= url then
			box:SetText(url)
			box:HighlightText()
		end
	end,
	EditBoxOnEnterPressed = function(box)
		box:GetParent():Hide()
	end,
	EditBoxOnEscapePressed = function(box)
		box:GetParent():Hide()
	end,
})

-- Wowhead's WoW Forever page for an item, spell, NPC or quest, in a popup to copy.
local function ShowWowhead(kind, id, name)
	if not name then
		name = kind == "spell" and C_Spell.GetSpellName and C_Spell.GetSpellName(id) or C_Item.GetItemNameByID(id)
	end
	StaticPopup_Show("ONECAST_WOWHEAD", name or (kind .. " " .. id), nil, string.format(WOWHEAD_URL, kind, id))
end

-- Right-click on any catch, here or in the collection: everything you can do with it, in one
-- small menu like the minimap button's. A click anywhere else, or Escape, closes it.
local itemMenu
local MENU_WIDTH, MENU_ROW, MENU_PAD = 190, 20, 10

local function InCollection(itemID)
	return (ns.FISH_BY_ID and ns.FISH_BY_ID[itemID]) and true or false
end

local function ItemMenuFrame()
	if itemMenu then
		return itemMenu
	end
	local f = TryCreate("Frame", "OneCastItemMenu", UIParent, "TooltipBackdropTemplate")
		or CreateFrame("Frame", "OneCastItemMenu", UIParent, "BackdropTemplate")
	if not f.NineSlice and f.SetBackdrop then
		f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
		f:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
	end
	-- The tooltip backdrop is see-through, and the list under the menu showed through its text:
	-- a solid backing inside the border.
	local backing = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	backing:SetPoint("TOPLEFT", 3, -3)
	backing:SetPoint("BOTTOMRIGHT", -3, 3)
	backing:SetColorTexture(0.04, 0.04, 0.06, 1)
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetClampedToScreen(true)
	f:EnableMouse(true)
	f:Hide()
	ns.UI.EscapeCloses(f)
	f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.title:SetPoint("TOPLEFT", MENU_PAD + 2, -MENU_PAD)
	f.title:SetPoint("RIGHT", -MENU_PAD, 0)
	f.title:SetJustifyH("LEFT")
	f.title:SetWordWrap(false)
	f.buttons = {}
	f:SetScript("OnShow", function(self)
		self:RegisterEvent("GLOBAL_MOUSE_DOWN")
	end)
	f:SetScript("OnHide", function(self)
		self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
	end)
	f:SetScript("OnEvent", function(self)
		if not self:IsMouseOver() then
			self:Hide()
		end
	end)
	itemMenu = f
	return f
end

-- Show the menu at the mouse with these entries: { label, function }.
local function ShowMenu(title, entries)
	local f = ItemMenuFrame()
	f.title:SetText(title)
	local y = -MENU_PAD - 18
	for i, entry in ipairs(entries) do
		local b = f.buttons[i]
		if not b then
			b = CreateFrame("Button", nil, f)
			b:SetHeight(MENU_ROW)
			b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
			b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			b.text:SetPoint("LEFT", 4, 0)
			f.buttons[i] = b
		end
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", MENU_PAD - 2, y)
		b:SetPoint("TOPRIGHT", -MENU_PAD + 2, y)
		b.text:SetText(entry[1])
		b.label = entry[1]
		b:SetScript("OnClick", function()
			f:Hide()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			entry[2]()
		end)
		b:Show()
		y = y - MENU_ROW
	end
	for i = #entries + 1, #f.buttons do
		f.buttons[i]:Hide()
	end
	-- As wide as the longest line needs, so nothing is cut off.
	local width = MENU_WIDTH
	for i = 1, #entries do
		width = math.max(width, f.buttons[i].text:GetStringWidth() + 2 * MENU_PAD + 8)
	end
	f.title:SetWordWrap(false)
	width = math.max(width, f.title:GetStringWidth() + 2 * MENU_PAD + 4)
	f:SetSize(math.min(width, 320), -y + MENU_PAD)
	local scale = UIParent:GetEffectiveScale()
	local x, cy = GetCursorPosition()
	f:ClearAllPoints()
	-- With a controller there's no mouse to open at: by the selected button.
	local anchor = ns.Controller and ns.Controller.MenuAnchor()
	if anchor then
		f:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 24, 6)
	else
		f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (x or 0) / scale + 4, (cy or 0) / scale - 4)
	end
	if ns.Controller then
		ns.Controller.Navigate(f, true)
	end
	f:Show()
	return f
end

-- The menu for one item: open it in the collection, where it bites best, wanted, Wowhead, chat.
local function ShowItemMenu(itemID, name)
	name = name or ns.ItemName(itemID)
	local entries = {}
	if InCollection(itemID) then
		entries[#entries + 1] = { L["Open in the collection"], function()
			ns.Book.Show()
			ns.Book.ShowFish(itemID)
		end }
	end
	if charDB and charDB.lifetime.items[itemID] then
		entries[#entries + 1] = { L["Where it bites best"], function()
			Stats.Farm(itemID)
		end }
	end
	local wanted = Wanted(itemID)
	entries[#entries + 1] = { wanted and L["Take off your wanted list"] or L["Add to your wanted list"], function()
		Stats.ToggleWanted(itemID, name)
	end }
	entries[#entries + 1] = { wanted and wanted.target and string.format(L["Want a different number (%d/%d)..."], wanted.got, wanted.target)
		or L["Want a number of them..."], function()
		StaticPopup_Show("ONECAST_GOAL", name, nil, { itemID = itemID, name = name, default = wanted and wanted.target or 20 })
	end }
	entries[#entries + 1] = { L["Wowhead link"], function()
		ShowWowhead("item", itemID, name)
	end }
	entries[#entries + 1] = { L["Link in chat"], function()
		ns.InsertChatLink(ns.ItemLink(itemID))
	end }
	return ShowMenu(name, entries)
end
Stats.ShowItemMenu = ShowItemMenu
-- For mini mode: the wanted list.
function Stats.Wanted()
	return charDB and charDB.wanted or {}
end

-- A row inside a container's: its icon a step in, and a line from the container's icon down and
-- across to it (stopping at the last), as the game's own trees draw it.
local TREE_STEP = 16
function Stats.TreeRow(row, child, last)
	local size = ITEM_HEIGHT - 2
	local lineX = PAD + math.floor(size / 2)
	if not row.treeDown then
		row.treeDown = row:CreateTexture(nil, "ARTWORK")
		row.treeAcross = row:CreateTexture(nil, "ARTWORK")
		for _, t in ipairs({ row.treeDown, row.treeAcross }) do
			t:SetColorTexture(0.62, 0.48, 0.24, 0.8)
		end
	end
	row.icon:ClearAllPoints()
	if child then
		row.icon:SetSize(size - 4, size - 4)
		row.icon:SetPoint("LEFT", PAD + TREE_STEP, 0)
		row.treeDown:ClearAllPoints()
		row.treeDown:SetPoint("TOPLEFT", row, "TOPLEFT", lineX, 0)
		row.treeDown:SetWidth(1)
		row.treeDown:SetHeight(last and ITEM_HEIGHT / 2 or ITEM_HEIGHT)
		row.treeAcross:ClearAllPoints()
		row.treeAcross:SetPoint("LEFT", row, "LEFT", lineX, 0)
		row.treeAcross:SetSize(PAD + TREE_STEP - lineX - 2, 1)
		row.treeDown:Show()
		row.treeAcross:Show()
	else
		row.icon:SetSize(size, size)
		row.icon:SetPoint("LEFT", PAD, 0)
		row.treeDown:Hide()
		row.treeAcross:Hide()
	end
end

local function ItemRow(parent, index, y)
	local row = CreateFrame("Button", nil, parent)
	row:SetPoint("TOPLEFT", 10, y)
	row:SetPoint("TOPRIGHT", -10, y)
	row:SetHeight(ITEM_HEIGHT)
	row.padMore = true -- with a controller, X opens its menu
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	RowBackground(row, index)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ITEM_HEIGHT - 2, ITEM_HEIGHT - 2)
	row.icon:SetPoint("LEFT", PAD, 0)
	row.border = row:CreateTexture(nil, "OVERLAY")
	row.border:SetAllPoints(row.icon)
	row.border:SetTexture("Interface\\Common\\WhiteIconFrame")

	row.name = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.right = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.right:SetPoint("RIGHT", -6, 0)
	row.name:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)

	row:SetScript("OnClick", function(self, mouseButton)
		if self.spot then
			-- A spot: the world map there, with a waypoint where you fished from.
			local t = self.spot
			if t.x then
				ShowOnMap(t.mapID, t.x, t.y, self.itemName)
				return
			end
			local zoneMap = ns.Book and ns.Book.ZoneMapID and ns.Book.ZoneMapID(self.zone or CurrentZone())
			local placeMap, px, py = Stats.AreaPlace(self.itemName, zoneMap)
			if placeMap then
				ShowOnMap(placeMap, px, py, self.itemName)
				return
			end
			ShowOnMap(zoneMap, nil, nil, self.itemName)
			return
		end
		if not self.itemID then
			return
		end
		-- The same clicks as in the collection: right-click for everything you can do with it,
		-- Shift-click to link it, and a plain click opens its page.
		if mouseButton == "RightButton" then
			ShowItemMenu(self.itemID, self.itemName)
			return
		end
		local link = select(2, C_Item.GetItemInfo(self.itemID))
		if link and HandleModifiedItemClick and IsModifiedClick("CHATLINK") and HandleModifiedItemClick(link) then
			return
		end
		if self.pick or IsControlKeyDown() then
			Stats.Farm(self.itemID)
			return
		end
		if InCollection(self.itemID) then
			ns.Book.Show()
			ns.Book.ShowFish(self.itemID)
		else
			ShowWowhead("item", self.itemID, self.itemName)
		end
	end)
	row:SetScript("OnEnter", function(self)
		local t = self.spot
		local h = self.session
		if h then
			-- A past session: everything it was.
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText((h.start and ns.Clock(date("%A %d %B, %H:%M", h.start)) or L["Session"]) .. "  ·  " .. (h.zone or "?"))
			GameTooltip:AddDoubleLine(L["Caught"], string.format(L["%d of %d"], h.catches, h.casts or h.catches), 1, 0.82, 0, 1, 1, 1)
			GameTooltip:AddDoubleLine(L["Fishing time"], Stats.FormatDuration(h.time), 1, 0.82, 0, 1, 1, 1)
			local rate = h.time and h.time >= 60 and h.catches / h.time * 3600
			GameTooltip:AddDoubleLine(L["Fish per hour"], rate and string.format("%.0f", rate) or "-", 1, 0.82, 0, 1, 1, 1)
			if (h.vendor or 0) > 0 then
				GameTooltip:AddDoubleLine(L["Vendor value"], Coins(h.vendor), 1, 0.82, 0, 1, 1, 1)
			end
			if (h.auction or 0) > 0 then
				GameTooltip:AddDoubleLine(L["At auction that day"], Coins(h.auction), 1, 0.82, 0, 1, 1, 1)
			end
			if (h.skill or 0) > 0 then
				GameTooltip:AddDoubleLine(L["Skill gained"], "+" .. h.skill, 1, 0.82, 0, 0.12, 1, 0)
			end
			if h.best then
				local name = ns.ItemName(h.best)
				local color = Stats.QualityColor(C_Item.GetItemQualityByID(h.best))
				GameTooltip:AddDoubleLine(L["Best catch"], name, 1, 0.82, 0, color and color.r or 1, color and color.g or 1,
					color and color.b or 1)
			end
			if h.items and #h.items > 0 then
				GameTooltip:AddLine(" ")
				for _, it in ipairs(h.items) do
					local name = ns.ItemName(it.id)
					local color = Stats.QualityColor(C_Item.GetItemQualityByID(it.id))
					GameTooltip:AddDoubleLine(name, "x" .. it.count, color and color.r or 1, color and color.g or 1,
						color and color.b or 1, 1, 1, 1)
				end
			end
			GameTooltip:Show()
		elseif t then
			-- A spot on the Farm tab: its numbers and what bites there.
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.itemName)
			GameTooltip:AddDoubleLine(L["Caught"], string.format(L["%d of %d"], t.catches, t.casts), 1, 0.82, 0, 1, 1, 1)
			GameTooltip:AddDoubleLine(L["Fishing time"], Stats.FormatDuration(t.activeTime), 1, 0.82, 0, 1, 1, 1)
			local rate = PerHour(t)
			GameTooltip:AddDoubleLine(L["Fish per hour"], rate and string.format("%.0f", rate) or "-", 1, 0.82, 0, 1, 1, 1)
			GameTooltip:AddDoubleLine(L["Vendor value"], Coins(TotalValue(t.items, VendorPrice)), 1, 0.82, 0, 1, 1, 1)
			local list = {}
			for id, item in pairs(t.items) do
				list[#list + 1] = { id = id, count = item.count }
			end
			table.sort(list, function(a, b)
				return a.count > b.count
			end)
			if #list > 0 then
				GameTooltip:AddLine(" ")
			end
			for i = 1, math.min(#list, 6) do
				local name = ns.ItemName(list[i].id)
				local color = Stats.QualityColor(C_Item.GetItemQualityByID(list[i].id))
				GameTooltip:AddDoubleLine(name, "x" .. list[i].count, color and color.r or 1, color and color.g or 1,
					color and color.b or 1, 1, 1, 1)
			end
			GameTooltip:AddLine(" ")
			if t.x or Stats.AreaPlace(self.itemName) then
				GameTooltip:AddLine(L["Click: show on the map, with a waypoint"], 0.6, 0.8, 1)
			else
				GameTooltip:AddLine(L["Click: show the zone on the map"], 0.6, 0.8, 1)
				GameTooltip:AddLine(L["Fish here again to add a waypoint."], 0.6, 0.6, 0.6, true)
			end
			GameTooltip:Show()
		elseif self.missing then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.itemID)
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(L["Not in your collection yet, and found in this zone."], 1, 1, 1, true)
			GameTooltip:AddLine(L["Click: see it in the collection"], 0.6, 0.8, 1)
			GameTooltip:AddLine(L["Right-click: more"], 0.6, 0.8, 1)
			GameTooltip:Show()
		elseif self.itemID then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.itemID)
			if self.note then
				GameTooltip:AddLine(self.note, 1, 1, 1, true)
			end
			-- Catch to cook to sell: its best use cooked, against raw. The item tooltip's OneCast
			-- lines (Collection.lua) already say it unless those are turned off.
			local cooked, worth, better
			if ns.Cooking and not ns.db.catchTooltip then
				cooked, worth, better = ns.Cooking.TipLine(self.itemID)
			end
			if cooked then
				GameTooltip:AddDoubleLine(cooked, worth, better and 0.12 or 1, better and 1 or 0.82, 0, 1, 1, 1)
			end
			GameTooltip:AddLine(" ")
			if self.pick then
				GameTooltip:AddLine(L["Click: where it bites best"], 0.6, 0.8, 1)
			elseif InCollection(self.itemID) then
				GameTooltip:AddLine(L["Click: open it in the collection"], 0.6, 0.8, 1)
			else
				GameTooltip:AddLine(L["Click: Wowhead link"], 0.6, 0.8, 1)
			end
			GameTooltip:AddLine(L["Right-click: more (wanted, where it bites, Wowhead)"], 0.6, 0.8, 1)
			GameTooltip:AddLine(L["Shift-click: link in chat"], 0.6, 0.8, 1)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	return row
end

-- Square gold-framed icon button, the native UIPanelSquareButton (like the Character
-- frame's arrow button). `art` names a glyph in Media.
local ICON_BUTTON_SIZE = 24

-- OneCast's own glyphs (Media\*.tga): white with a dark outline, tinted Blizzard gold
-- like the Character frame's model-control glyphs, and brighter on hover.
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local GLYPH_GOLD = { 1, 0.82, 0 }
local GLYPH_HOVER = { 1, 0.95, 0.6 }

local function SetIconArt(tex, art)
	tex:SetTexture(MEDIA .. art)
	tex:SetTexCoord(0, 1, 0, 1)
	tex:SetVertexColor(GLYPH_GOLD[1], GLYPH_GOLD[2], GLYPH_GOLD[3])
end

-- The game's own icon for each button, where it has one: its refresh arrow, the quest log's cog
-- and lore book, crossed swords and the search glass. OneCast's glyph where it hasn't.
local NATIVE_ICONS = {
	Reset = { "UI-RefreshButton", 0.7 },
	Options = { "questlog-icon-setting", 0.62 },
	Book = { "campaign-questlog-lorebook", 0.72 },
	Weapons = { "pvptalents-warmode-swords", 0.72 },
	Scan = { "common-search-magnifyingglass", 0.66 },
}

local function IconButton(parent, art, tooltip, onClick)
	local b = TryCreate("Button", nil, parent, "UIPanelSquareButton")
	if b then
		b.icon = b.icon or b.Icon
	else
		b = CreateFrame("Button", nil, parent, "BackdropTemplate")
		b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			edgeSize = 8, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
		b:SetBackdropColor(0.1, 0.08, 0.05, 1)
		b:SetBackdropBorderColor(1, 0.82, 0)
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	end
	if not b.icon then
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetPoint("CENTER")
	end
	b:SetSize(ICON_BUTTON_SIZE, ICON_BUTTON_SIZE)
	ns.Theme.Register(b, "button", { [b.icon] = true })
	b.icon:ClearAllPoints()
	b.icon:SetPoint("CENTER")
	local native = NATIVE_ICONS[art]
	if native and HasAtlas(native[1]) then
		-- On a texture of its own: the template's icon is set up for its sheet of arrows and draws
		-- an atlas as nothing. It moves as the button's pressed, as the template's would.
		b.icon:Hide()
		local icon = b:CreateTexture(nil, "OVERLAY")
		icon:SetAtlas(native[1])
		local size = math.floor(ICON_BUTTON_SIZE * native[2] + 0.5)
		icon:SetSize(size, size)
		icon:SetPoint("CENTER")
		b.icon = icon
		b.native = true
	else
		b.icon:SetSize(ICON_BUTTON_SIZE - 6, ICON_BUTTON_SIZE - 6)
		SetIconArt(b.icon, art)
	end
	b:SetScript("OnClick", function(self, ...)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		onClick(self, ...)
	end)
	b:SetScript("OnEnter", function(self)
		if not self.native then
			self.icon:SetVertexColor(GLYPH_HOVER[1], GLYPH_HOVER[2], GLYPH_HOVER[3])
		end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(tooltip)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function(self)
		if not self.native then
			self.icon:SetVertexColor(GLYPH_GOLD[1], GLYPH_GOLD[2], GLYPH_GOLD[3])
		end
		GameTooltip:Hide()
	end)
	return b
end

-- Font object, at a given size. The font comes from the object, not the string: a reused string
-- can keep the font it was last given, which would put a heading's font on body text.
local function SizedFont(fs, fontObject, size)
	fs:SetFontObject(fontObject)
	local path, _, flags = fontObject:GetFont()
	if path then
		fs:SetFont(path, size, flags)
	end
end

-- The dropdown arrow at the right of button `b`, its own light under the mouse, pressed as the button is.
-- Returns the arrow and the light.
function Stats.DropArrow(b, size, x)
	local arrow = b:CreateTexture(nil, "ARTWORK")
	arrow:SetSize(size, size)
	arrow:SetPoint("RIGHT", x, 0)
	arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
	local lit = b:CreateTexture(nil, "HIGHLIGHT")
	lit:SetAllPoints(arrow)
	lit:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
	lit:SetBlendMode("ADD")
	b:HookScript("OnMouseDown", function()
		arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
	end)
	b:HookScript("OnMouseUp", function()
		arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
	end)
	return arrow, lit
end

-- A frame that opens where you last dragged it, for every character (OneCastDB.windowPoints): the mini bar,
-- the catch window and the pop-ups. The pages share one place, which the hub keeps. It's placed at `key`'s saved point, or left where the caller put it the first time.
local function RememberPosition(frame, key)
	local saved = ns.db and ns.db.windowPoints and ns.db.windowPoints[key]
	if saved then
		frame:ClearAllPoints()
		frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
	end
	frame:SetClampedToScreen(true)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relPoint, x, y = self:GetPoint()
		if ns.db and point then
			ns.db.windowPoints = ns.db.windowPoints or {}
			ns.db.windowPoints[key] = { point, relPoint, x, y }
		end
	end)
end

-- The window's building blocks, shared by every window so they always match.
ns.UI = {
	PAGE_HEIGHT = WINDOW_HEIGHT, -- every page of the window
	PAGE_WIDTH = 840, -- every page but the stats and the tackle box, so switching tabs doesn't resize it
	CloseOwn = CloseOwn,
	RememberPosition = RememberPosition,
	ShowOnMap = ShowOnMap,
	TryCreate = TryCreate,
	HasAtlas = HasAtlas,
	SizedFont = SizedFont,
	CreateShell = CreateShell,
	-- A window of OneCast's own, ready to fill: the shell above at a page's size (or `width` and `height`),
	-- in the middle of the screen and dragged by any part of it. Where a page sits after that is the hub's
	-- to remember (Hub.Attach).
	CreatePage = function(name, titleText, icon, width, height)
		local f, inset = CreateShell(name, titleText, icon)
		f:SetSize(width or ns.UI.PAGE_WIDTH, height or ns.UI.PAGE_HEIGHT)
		f:SetPoint("CENTER")
		f:SetFrameStrata("DIALOG")
		f:SetToplevel(true)
		f:SetClampedToScreen(true)
		f:SetMovable(true)
		f:EnableMouse(true)
		f:RegisterForDrag("LeftButton")
		f:SetScript("OnDragStart", f.StartMoving)
		f:SetScript("OnDragStop", f.StopMovingOrSizing)
		return f, inset
	end,
	RankBar = function(parent, name) return SkillHover(RankBar(parent, name)) end, -- Forever's Fishing bar: (parent, name), then :SetRank(fraction, "186/225")
	SectionHeader = SectionHeader,
	RowBackground = RowBackground,
	-- An entry drawn as the stats window's lists are: no box of its own, only the list's row shading
	-- when it's given a place in one (card:SetIndex(i): odd rows shaded, as everywhere else).
	-- Without an index it sits plain on the page. State is said in words, as in the stats window.
	Card = function(parent, kind)
		local card = CreateFrame(kind or "Frame", nil, parent)
		local stripe = card:CreateTexture(nil, "BACKGROUND", nil, 0)
		stripe:SetAllPoints()
		stripe.unshaded = true
		Stats.shadedRows = Stats.shadedRows or {}
		table.insert(Stats.shadedRows, stripe)
		ShadeRow(stripe)
		card.stripe = stripe
		function card:SetIndex(i)
			stripe.unshaded = not i or i % 2 == 0
			ShadeRow(stripe)
		end
		return card
	end,
	-- A control in a section header, as the game's own have: words with no box, a dropdown arrow
	-- when it opens a menu, a faint divider before it, and a soft gold glow under the mouse.
	-- b:SetLabel(label, value): "Sort:" in grey, then its value; it sizes itself to fit.
	HeaderButton = function(parent, menu)
		local b = CreateFrame("Button", nil, parent)
		b:SetHeight(HEADER_HEIGHT - 4)
		local glow = b:CreateTexture(nil, "HIGHLIGHT")
		glow:SetPoint("TOPLEFT", 0, -2)
		glow:SetPoint("BOTTOMRIGHT", 0, 2)
		glow:SetColorTexture(1, 0.82, 0, 0.12)
		local divider = b:CreateTexture(nil, "ARTWORK")
		divider:SetPoint("TOPLEFT", -1, -4)
		divider:SetPoint("BOTTOMLEFT", -1, 4)
		divider:SetWidth(1)
		divider:SetColorTexture(1, 0.82, 0, 0.3)
		local arrow
		if menu then
			arrow = Stats.DropArrow(b, 18, -2)
		end
		local text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		text:SetPoint("RIGHT", arrow or b, arrow and "LEFT" or "RIGHT", arrow and 0 or -6, 0)
		text:SetJustifyH("RIGHT")
		b.text = text
		function b:GetText()
			return self.value -- what it says, without its label
		end
		function b:SetLabel(label, value)
			self.value = value
			text:SetText(label and (GREY .. label .. "|r " .. value) or value)
			self:SetWidth(text:GetStringWidth() + (arrow and 26 or 12))
		end
		return b
	end,
	-- A field that opens a menu, drawn as the game's search box is (so the two sit side by side),
	-- with its words at the left and a dropdown arrow at the right. b:SetMenu(false) hides the
	-- arrow while it does something else (Back to collection).
	MenuField = function(parent, width, height)
		local b = CreateFrame("Button", nil, parent)
		b:SetSize(width or 150, height or 22)
		if HasAtlas("common-search-border-middle") then
			local left = b:CreateTexture(nil, "BACKGROUND")
			left:SetAtlas("common-search-border-left")
			left:SetSize(8, b:GetHeight())
			left:SetPoint("LEFT")
			local right = b:CreateTexture(nil, "BACKGROUND")
			right:SetAtlas("common-search-border-right")
			right:SetSize(8, b:GetHeight())
			right:SetPoint("RIGHT")
			local middle = b:CreateTexture(nil, "BACKGROUND")
			middle:SetAtlas("common-search-border-middle")
			middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
			middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
		else
			local fill = b:CreateTexture(nil, "BACKGROUND")
			fill:SetAllPoints()
			fill:SetColorTexture(0, 0, 0, 0.6)
		end
		local glow = b:CreateTexture(nil, "HIGHLIGHT")
		glow:SetPoint("TOPLEFT", 3, -3)
		glow:SetPoint("BOTTOMRIGHT", -3, 3)
		glow:SetColorTexture(1, 0.82, 0, 0.1)
		local arrow, lit = Stats.DropArrow(b, 20, -1)
		local text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
		b:SetFontString(text)
		local function Look(self)
			local on = self:IsEnabled()
			text:SetTextColor(on and 1 or 0.5, on and 1 or 0.5, on and 1 or 0.5)
			arrow:SetDesaturated(not on)
		end
		b:HookScript("OnEnable", Look)
		b:HookScript("OnDisable", Look)
		function b:SetMenu(menu)
			arrow:SetShown(menu)
			lit:SetShown(menu) -- the arrow's own light: without the arrow, a stray blue square
			text:ClearAllPoints()
			text:SetPoint("LEFT", 10, 0)
			text:SetPoint("RIGHT", menu and arrow or self, menu and "LEFT" or "RIGHT", menu and 0 or -10, 0)
			text:SetJustifyH(menu and "LEFT" or "CENTER")
		end
		b:SetMenu(true)
		return b
	end,
	-- The spellbook's page-turn arrow: (parent, "Prev" or "Next", size), greyed when there's no page.
	PageButton = function(parent, which, size)
		local b = CreateFrame("Button", nil, parent)
		b:SetSize(size or 28, size or 28)
		b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. which .. "Page-Up")
		b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. which .. "Page-Down")
		b:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. which .. "Page-Disabled")
		b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
		return b
	end,
	-- For a choice or a way to somewhere else: the menu field's look, words centred and no arrow. Red
	-- buttons (UIPanelButtonTemplate) are kept for the ones that do something.
	GoldButton = function(parent, width, height)
		local b = ns.UI.MenuField(parent, width or 100, height or 22)
		b:SetMenu(false)
		return b
	end,
	-- A line of text, from the left: (parent, font), OneCast's small print without one.
	Text = function(parent, font)
		local fs = parent:CreateFontString(nil, "OVERLAY", font or "OneCastFontHighlightSmall")
		fs:SetJustifyH("LEFT")
		return fs
	end,
	-- An item's icon, its bevelled border trimmed: (parent, size).
	Icon = function(parent, size)
		local icon = parent:CreateTexture(nil, "ARTWORK")
		icon:SetSize(size, size)
		icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		return icon
	end,
	-- Across a column at `y` down from its top, inside the page's edge: (region, parent, y, height).
	Place = function(region, parent, y, height)
		region:ClearAllPoints()
		region:SetPoint("TOPLEFT", parent, "TOPLEFT", EDGE, -y)
		region:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -EDGE, -y)
		if height then
			region:SetHeight(height)
		end
	end,
	-- A section header across its column at `y`. Returns where what's under it starts.
	PlaceHeader = function(header, y)
		ns.UI.Place(header, header:GetParent(), y)
		return y + HEADER_HEIGHT + 4
	end,
	-- `n` shaded lines, each an icon, a label and a value, and a click if `onClick`. SetLine fills one. Its
	-- tooltip is its item's, or its label, then its `tip`, its `warning` in red and its `hint` in blue.
	Lines = function(parent, n, onClick)
		local UI, list = ns.UI, {}
		for i = 1, n do
			local row = CreateFrame(onClick and "Button" or "Frame", nil, parent)
			row:SetHeight(UI.LINE_HEIGHT)
			UI.RowBackground(row, i)
			row.icon = UI.Icon(row, 16)
			row.icon:SetPoint("LEFT", 4, 0)
			row.value = UI.Text(row)
			row.value:SetPoint("RIGHT", -10, 0)
			row.value:SetJustifyH("RIGHT")
			row.label = UI.Text(row)
			row.label:SetWordWrap(false)
			if onClick then
				row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
				row:SetScript("OnClick", onClick)
			end
			row:EnableMouse(true)
			row:SetScript("OnEnter", function(self)
				if not (self.tip or self.item) then
					return
				end
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				if self.item then
					GameTooltip:SetItemByID(self.item)
					if self.tip then
						GameTooltip:AddLine(" ")
					end
				else
					GameTooltip:SetText(self.label:GetText() or "", 1, 0.82, 0)
				end
				if self.tip then
					GameTooltip:AddLine(self.tip, 1, 1, 1, true)
				end
				if self.warning then
					GameTooltip:AddLine(self.warning, 1, 0.3, 0.3, true)
				end
				if self.hint then
					GameTooltip:AddLine(self.hint, 0.6, 0.8, 1, true)
				end
				GameTooltip:Show()
			end)
			row:SetScript("OnLeave", GameTooltip_Hide)
			list[i] = row
		end
		return list
	end,
	LINE_HEIGHT = 20,
	SetLine = function(row, label, value, icon, tip, item)
		row.label:SetText(label)
		row.value:SetText(value or "")
		row.label:ClearAllPoints()
		row.icon:SetShown(icon ~= nil)
		if icon then
			row.icon:SetTexture(icon)
			row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
		else
			row.label:SetPoint("LEFT", 10, 0)
		end
		row.label:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
		row.tip, row.item = tip, item
	end,
	ApplyRowShading = function()
		for _, bg in ipairs(Stats.shadedRows or {}) do
			ShadeRow(bg)
		end
	end,

	StatRow = StatRow,
	IconButton = IconButton,
	ShowWowhead = ShowWowhead,
	ScrollBar = ScrollBar, -- (parent, onScroll(offset)), then bar:Set(offset, max, visible, total)
	ShowMenu = ShowMenu,
	StatTile = StatTile, -- a headline number: (parent, 1 to 3, top), with .value, .caption and .tooltip
	ShowItemMenu = ShowItemMenu,
	ItemRow = ItemRow, -- a catch's row: (parent, index, y), as the stats window's list
	ITEM_HEIGHT = ITEM_HEIGHT,
}

-- Top tabs like the Options window's Game / AddOns, else classic tabs under the frame.
local function CreateTabs(f, inset)
	f.Tabs = {}
	local top = true
	for i, v in ipairs(VIEWS) do
		local tab = TryCreate("Button", "OneCastStatsFrameTab" .. i, f, "PanelTopTabButtonTemplate")
		if not tab then
			top = false
			tab = CreateFrame("Button", "OneCastStatsFrameTab" .. i, f, "PanelTabButtonTemplate")
		end
		ns.Theme.Register(tab, "button")
		tab:SetID(i)
		tab:SetText(v.label)
		tab.view = v.key
		tab:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
			SelectView(v.key)
		end)
		tab:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(v.label)
			GameTooltip:AddLine(v.tip, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		tab:HookScript("OnLeave", GameTooltip_Hide)
		-- Top tabs get a fixed width (FitTabs) so all four fit beside the portrait.
		if not top and PanelTemplates_TabResize then
			pcall(PanelTemplates_TabResize, tab, 0)
		end
		if i == 1 then
			if top then
				tab:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", TABS_LEFT, 0)
			else
				tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, 2)
			end
		else
			tab:SetPoint("LEFT", f.Tabs[i - 1], "RIGHT", top and TAB_GAP or -14, 0)
		end
		f.Tabs[i] = tab
	end
	if PanelTemplates_SetNumTabs then
		PanelTemplates_SetNumTabs(f, #VIEWS)
	end
	f.topTabs = top
end

-- The tab templates resize each tab to its text whenever tabs are shown or selected, which
-- is too wide for four tabs beside the portrait; force the fixed width back afterwards.
local function FitTabs(f)
	if not f.topTabs then
		return
	end
	-- From the portrait to the window's edge, in equal parts.
	local width = math.floor((WINDOW_WIDTH - TABS_LEFT - EDGE - (#VIEWS - 1) * TAB_GAP) / #VIEWS)
	for _, tab in ipairs(f.Tabs) do
		tab:SetWidth(width)
		local text = tab.Text or tab:GetFontString()
		if text then
			text:SetWidth(width - 10)
		end
	end
end

local function CreateWindow()
	local f, inset = ns.UI.CreatePage("OneCastStatsFrame", "OneCast  " .. GREY .. "v" .. (ns.VERSION or "?") .. "|r",
		"Interface\\Icons\\INV_Misc_Fish_68", WINDOW_WIDTH)
	CreateTabs(f, inset)

	-- Fishing skill: the professions window's rank bar, then the verdict for this zone.
	f.skillBar = SkillHover(RankBar(inset, ns.GetFishingName and ns.GetFishingName() or "Fishing"))

	f.zoneStrip = ZoneStrip(inset)

	f.summaryHeader = SectionHeader(inset, SUMMARY_TOP)
	f.tiles = {}
	for i = 1, 3 do
		f.tiles[i] = StatTile(inset, i)
	end
	f.stats = {}
	for i = 1, STAT_ROWS do
		f.stats[i] = StatRow(inset, i, STATS_TOP - (i - 1) * STAT_HEIGHT)
	end

	-- Placed on each redraw, under however many detail rows the tab has.
	f.listHeader = SectionHeader(inset, STATS_TOP)
	-- With a controller, the right stick scrolls the list while the selection is in it.
	f.padScrollOwns = function(button)
		if button == f.latest or button == f.moreButton then
			return true
		end
		for _, row in ipairs(f.rows) do
			if row == button then
				return true
			end
		end
		return false
	end
	-- Farm tab: switch the list between this zone's spots and your fish, or leave a fish.
	f.listToggle = ns.UI.HeaderButton(f.listHeader)
	f.listToggle:SetPoint("RIGHT", -2, 0)
	f.listToggle:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if CurrentView() == "session" then
			Stats.ShowCookList(false)
			return
		elseif CurrentView() == "records" then
			charDB.recordsList = charDB.recordsList ~= "sessions" and "sessions" or nil
		elseif charDB.farmTarget then
			charDB.farmTarget, charDB.farmList = nil, "fish"
		else
			charDB.farmList = charDB.farmList ~= "fish" and "fish" or nil
		end
		Stats.Refresh()
	end)
	f.listToggle:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		if CurrentView() == "session" then
			GameTooltip:SetText(L["Back to this session's catch"])
		elseif CurrentView() == "records" then
			GameTooltip:SetText(charDB.recordsList == "sessions" and L["Show your notable catches"]
				or L["Show your recent sessions"])
		elseif charDB.farmTarget then
			GameTooltip:SetText(L["Back to all your fish"])
		elseif charDB.farmList == "fish" then
			GameTooltip:SetText(L["Show each spot in this zone, best fish per hour first"])
		else
			GameTooltip:SetText(L["Pick a fish, to see where it bites best"])
		end
		GameTooltip:Show()
	end)
	f.listToggle:SetScript("OnLeave", GameTooltip_Hide)
	-- "Cook your catch": one cook of the best skill-up next, with your Cooking window open.
	f.listCook = ns.UI.HeaderButton(f.listHeader)
	f.listCook:SetScript("OnClick", function()
		if ns.Cooking then
			ns.Cooking.CookNext()
		end
	end)
	f.listCook:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Cook next"])
		GameTooltip:AddLine(L["Each press cooks one of the top recipe in the list, the best for skill-ups. Open your Cooking window at a fire first. It can go on a key too: OneCast's key bindings, Cook next."],
			1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.listCook:SetScript("OnLeave", GameTooltip_Hide)
	-- Session tab: how the catch is sorted, picked from a menu.
	local SORTS = { { nil, L["Most caught"], L["Count"] }, { "value", L["Most valuable"], L["Value"] },
		{ "latest", L["Latest caught"], L["Latest"] }, { "name", L["Name"], L["Name"] } }
	f.listSort = ns.UI.HeaderButton(f.listHeader, true)
	f.listSort:SetPoint("RIGHT", -2, 0)
	f.listSort.Paint = function(self)
		for _, choice in ipairs(SORTS) do
			if choice[1] == charDB.catchSort then
				self:SetLabel(L["Sort:"], choice[3])
			end
		end
	end
	f.listSort:SetScript("OnClick", function()
		local entries = {}
		for _, choice in ipairs(SORTS) do
			local mark = choice[1] == charDB.catchSort and "|TInterface\\Buttons\\UI-CheckBox-Check:14:14|t " or "      "
			entries[#entries + 1] = { mark .. choice[2], function()
				charDB.catchSort = choice[1]
				Stats.Refresh()
				if ns.CatchWindow then
					ns.CatchWindow.Refresh()
				end
			end }
		end
		ShowMenu(L["Sort by"], entries)
	end)
	f.listSort:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Sort the catch"])
		for _, choice in ipairs(SORTS) do
			if choice[1] == charDB.catchSort then
				GameTooltip:AddLine(string.format(L["Sorted: %s. Click to change."], choice[2]), 1, 1, 1, true)
			end
		end
		GameTooltip:Show()
	end)
	f.listSort:SetScript("OnLeave", GameTooltip_Hide)
	-- The header folds the summary away, as the quest log's headers do: a plus to show more of
	-- the list, a minus to bring the summary back. Its title is the button.
	local expand = CreateFrame("Button", nil, f.listHeader)
	expand:SetPoint("TOPLEFT", 0, 0)
	expand:SetPoint("BOTTOMLEFT", 0, 0)
	expand:SetWidth(200)
	expand.icon = expand:CreateTexture(nil, "ARTWORK")
	expand.icon:SetSize(14, 14)
	expand.icon:SetPoint("LEFT", 8, 0)
	local lit = expand:CreateTexture(nil, "HIGHLIGHT")
	lit:SetAllPoints(expand.icon)
	lit:SetTexture("Interface\\Buttons\\UI-PlusButton-Hilight")
	lit:SetBlendMode("ADD")
	f.listHeader.text:ClearAllPoints()
	f.listHeader.text:SetPoint("LEFT", expand.icon, "RIGHT", 6, 0)
	function expand:Paint(open)
		self.open = open
		self.icon:SetTexture(open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
		self:SetWidth(math.max(60, (f.listHeader.text:GetStringWidth() or 120) + 34))
	end
	expand:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		charDB.listExpanded = not charDB.listExpanded or nil
		Stats.Refresh()
	end)
	expand:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(self.open and L["Show the summary again"] or L["Show more of the list"])
		GameTooltip:AddLine(self.open and L["Bring back the numbers above the list."]
			or L["Fold the numbers above away, so the list fills the window."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	expand:SetScript("OnLeave", GameTooltip_Hide)
	f.listExpand = expand
	-- Pop out: the catch in a small window of its own, to keep beside you while you fish.
	f.listPopout = ns.UI.HeaderButton(f.listHeader)
	f.listPopout:SetLabel(nil, L["Pop out"])
	f.listPopout:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if ns.CatchWindow then
			ns.CatchWindow.Toggle()
		end
	end)
	f.listPopout:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Pop out"])
		GameTooltip:AddLine(L["This session's catch in a small window of its own, to keep beside you while you fish. "]
			.. L["The Catch window setting keeps it open."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.listPopout:SetScript("OnLeave", GameTooltip_Hide)
	f.rows = {}
	f.latest = ItemRow(inset, 1, 0)
	f.latest:SetHeight(LATEST_HEIGHT)
	f.latest.icon:SetSize(LATEST_HEIGHT - 6, LATEST_HEIGHT - 6)
	f.latest.name:SetFontObject("GameFontHighlight")
	f.latest.name:ClearAllPoints()
	f.latest.name:SetPoint("TOPLEFT", f.latest.icon, "TOPRIGHT", 8, -3)
	f.latest.name:SetPoint("RIGHT", -8, 0)
	f.latest.sub = f.latest:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.latest.sub:SetTextColor(0.78, 0.78, 0.78)
	f.latest.sub:SetPoint("BOTTOMLEFT", f.latest.icon, "BOTTOMRIGHT", 8, 3)
	f.latest.sub:SetPoint("RIGHT", -8, 0)
	f.latest.sub:SetJustifyH("LEFT")
	f.latest:Hide()
	for i = 1, MAX_ROWS do
		f.rows[i] = ItemRow(inset, i, 0)
	end
	f.more = inset:CreateFontString(nil, "OVERLAY", "OneCastFontDisableSmall")
	f.more:SetWordWrap(true)
	f.moreButton = CreateFrame("Button", nil, inset)
	f.moreButton:SetScript("OnClick", function()
		local capacity = f.listCapacity or 1
		f.listOffset = (f.listOffset or 0) >= (f.listMax or 0) and 0 or (f.listOffset or 0) + capacity
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Stats.Refresh()
	end)
	f.moreButton:SetScript("OnEnter", function()
		f.more:SetTextColor(1, 0.82, 0)
	end)
	f.moreButton:SetScript("OnLeave", function()
		f.more:SetTextColor(0.5, 0.5, 0.5)
	end)
	f.moreButton:Hide()
	-- The list's scroll bar: dragged, or the track pressed to jump there.
	f.scrollBar = ScrollBar(inset, function(offset)
		f.listOffset = offset
		Stats.Refresh()
	end)

	-- Bottom bar: square icon buttons, like the Character frame's model controls.
	local options = IconButton(f, "Options", L["Options"], function()
		ns.Hub.ShowOptions()
	end)
	options:SetPoint("BOTTOMRIGHT", -22, 3)
	f.gear = IconButton(f, "Weapons", L["Done fishing: your weapons and gear back on. The session carries on until you reset it."], function()
		OneCast_DoneFishing()
	end)
	f.scan = IconButton(f, "Scan", L["Scan prices with Auctionator"], function()
		ns.Prices.Scan()
	end)
	f.reset = IconButton(f, "Reset", L["Reset session"], function()
		StaticPopup_Show("ONECAST_RESET_SESSION")
	end)
	local book = IconButton(f, "Book", L["Fishing collection"], function()
		ns.Book.Toggle()
	end)
	f.bottomButtons = { options, book, f.gear, f.scan, f.reset }

	-- The resize grip in the bottom-right corner is the hub's, on every page (Hub.Attach).

	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, delta)
		if IsControlKeyDown() then
			if not (ns.db and ns.db.lockWindow) then
				Stats.SetScale(f:GetScale() / ns.TextScale() * 100 + delta * SCALE.step)
			end
			return
		end
		-- The wheel scrolls the list, three rows at a time.
		local before = f.listOffset or 0
		f.listOffset = math.max(0, math.min(before - delta * 3, f.listMax or 0))
		if f.listOffset ~= before then
			Stats.Refresh()
		end
	end)

	-- Keep the session's elapsed time ticking. The other tabs change only on events.
	local elapsed = 0
	-- The session clock ticks every second. Only its title changes that often: the rest, which
	-- prices every item, redraws on events and now and then for the Extravaganza countdown.
	local sinceFull = 0
	-- Fading while fishing: towards see-through while the mouse is elsewhere and a cast was recent.
	local FADED, FADE_SPEED = 0.6, 2.5
	local alpha = 1
	local function Fade(dt)
		if alpha == 1 and not (ns.db and ns.db.fadeStats) then
			return -- off, and already solid: nothing to do each frame
		end
		local s = Session()
		local fishing = s.lastCast and GetServerTime() - s.lastCast <= ACTIVE_GAP
		local target = (ns.db and ns.db.fadeStats and fishing and not f:IsMouseOver() and not ns.Hub.IsMouseOverTabs())
			and FADED or 1
		if alpha ~= target then
			alpha = target < alpha and math.max(target, alpha - dt * FADE_SPEED) or math.min(target, alpha + dt * FADE_SPEED)
			f:SetAlpha(alpha)
			ns.Hub.SetTabsAlpha(f, alpha)
		end
	end
	f:HookScript("OnHide", function(self)
		alpha = 1
		self:SetAlpha(1)
		autoOpened = false
	end)
	f:SetScript("OnUpdate", function(_, dt)
		Fade(dt)
		elapsed = elapsed + dt
		if elapsed >= 1 then
			elapsed = 0
			if CurrentView() == "session" then
				sinceFull = sinceFull + 1
				if sinceFull >= FULL_REDRAW_SECONDS then
					sinceFull = 0
					Stats.Refresh()
				else
					f.summaryHeader.text:SetText(SessionTitle(Session()))
				end
			end
		end
	end)

	f.inset = inset
	f:Hide()
	ns.Hub.Attach("session", f)
	return f
end

-- Lay out the visible bottom buttons right to left from Options.
local function LayoutBottomButtons(view)
	frame.gear:SetShown(ns.Gear and ns.Gear.HasSaved() or false)
	frame.scan:SetShown(ns.Prices and ns.Prices.IsAuctionOpen() and ns.Prices.CanScan() or false)
	frame.reset:SetShown(view == "session")
	local previous = frame.bottomButtons[1]
	for i = 2, #frame.bottomButtons do
		local b = frame.bottomButtons[i]
		if b:IsShown() then
			b:ClearAllPoints()
			b:SetPoint("RIGHT", previous, "LEFT", -4, 0)
			previous = b
		end
	end
end

-- This session's catch as the list shows it, for the catch window (CatchWindow.lua).
function Stats.SessionRows()
	local s = Session()
	if not (s and s.catches > 0) then
		return {}
	end
	local rows = ShareRows(s.items, charDB.catchSort, s)
	if s.inside then
		rows = WithContents(rows, s)
	else
		Append(rows, ContentRows(s))
	end
	return rows
end

function Stats.Refresh()
	local view = CurrentView()
	local title, tiles, stats, rows, listTitle, emptyText = BuildView(view)

	for i, tab in ipairs(frame.Tabs) do
		if tab.view == view then
			if PanelTemplates_SetTab then
				PanelTemplates_SetTab(frame, i)
			else
				tab:LockHighlight()
			end
		elseif not PanelTemplates_SetTab then
			tab:UnlockHighlight()
		end
	end
	FitTabs(frame)

	local fraction, value = SkillStatus()
	frame.skillBar:SetRank(fraction, value)
	local zone = CurrentZone()
	frame.zoneStrip:Update(zone, CurrentSpot(zone))

	frame.summaryHeader.text:SetText(title)
	for i, tile in ipairs(frame.tiles) do
		local t = tiles[i]
		tile.value:SetText(t.value)
		tile.caption:SetText(t.caption)
		tile.tooltip = t.tooltip
	end
	local shownStats = 0
	local statHeight = STAT_HEIGHT
	for i, row in ipairs(frame.stats) do
		local pair = stats[i]
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 10, STATS_TOP - (i - 1) * statHeight)
		row:SetPoint("TOPRIGHT", -10, STATS_TOP - (i - 1) * statHeight)
		row:SetHeight(statHeight)
		if pair then
			row.label:SetText(pair[1] .. ":")
			row.value:SetText(pair[2])
			row.extra = pair[3]
			row:EnableMouse(pair[3] ~= nil)
			-- A controller stops on anything with a click handler: only on rows that do something.
			row:SetScript("OnMouseUp", pair[3] and pair[3].click and StatRowClick or nil)
			row:Show()
			shownStats = i
		else
			row:Hide()
		end
	end

	-- The list starts under the detail rows and fills the rest of the window; expanded, the
	-- summary folds away and the list starts where it did.
	local expanded = charDB.listExpanded and true or false
	frame.summaryHeader:SetShown(not expanded)
	for _, tile in ipairs(frame.tiles) do
		tile:SetShown(not expanded)
	end
	if expanded then
		for _, row in ipairs(frame.stats) do
			row:Hide()
		end
	end
	local listTop = expanded and SUMMARY_TOP or (STATS_TOP - shownStats * statHeight - GAP)
	local rowsTop = listTop - HEADER_HEIGHT - HEADER_GAP
	-- This session's latest catch, as a card above the list.
	local last = view == "session" and Session().catches > 0 and Stats.LatestCatch()
	local card = frame.latest
	if last then
		card:ClearAllPoints()
		card:SetPoint("TOPLEFT", EDGE, rowsTop)
		card:SetPoint("TOPRIGHT", -EDGE, rowsTop)
		card.itemID, card.itemName = last.id, last.name
		card.spot, card.zone, card.pick, card.missing, card.note, card.session = nil, nil, nil, nil, nil, nil
		card.icon:SetTexture(last.icon)
		local color = Stats.QualityColor(last.quality)
		card.name:SetText(last.name or (L["item "] .. last.id))
		card.name:SetTextColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
		card.border:SetVertexColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
		card.sub:SetText(L["Latest catch  ·  "] .. Stats.Since(last.time) .. ((last.quantity or 1) > 1 and ("  ·  x" .. last.quantity) or ""))
		card.right:SetText("")
		card:Show()
		rowsTop = rowsTop - LATEST_HEIGHT - 4
	else
		card.itemID = nil
		card:Hide()
	end
	frame.listHeader:ClearAllPoints()
	frame.listHeader:SetPoint("TOPLEFT", EDGE, listTop)
	frame.listHeader:SetPoint("TOPRIGHT", -EDGE, listTop)
	local capacity = math.min(MAX_ROWS, math.floor((INSET_HEIGHT + rowsTop - 18) / ITEM_HEIGHT))
	frame.listHeader.text:SetText(listTitle)
	-- Scrolled with the mouse wheel; back to the top when the list itself changes.
	local listKey = view .. ":" .. tostring(charDB.farmTarget) .. ":" .. tostring(charDB.farmList) .. ":" .. tostring(charDB.recordsList)
		.. ":" .. tostring(charDB.sessionList)
	if frame.listKey ~= listKey then
		frame.listKey, frame.listOffset = listKey, 0
	end
	local maxOffset = math.max(0, #rows - capacity)
	frame.listOffset = math.max(0, math.min(frame.listOffset or 0, maxOffset))
	frame.listCapacity, frame.listMax = capacity, maxOffset
	local offset = frame.listOffset
	local cooking = view == "session" and Stats.CookListShown()
	frame.listToggle:SetShown(view == "farm" or view == "records" or cooking)
	frame.listSort:SetShown(view == "session" and not cooking and #rows > 1)
	frame.listCook:SetShown(cooking and ns.Cooking.NextCook() ~= nil)
	frame.listExpand:Paint(expanded)
	frame.listPopout:SetShown(view == "session" and not cooking)
	frame.listPopout:ClearAllPoints()
	frame.listCook:ClearAllPoints()
	frame.listCook:SetPoint("RIGHT", frame.listToggle, "LEFT", -4, 0)
	local rightmost = frame.listSort:IsShown() and frame.listSort or frame.listToggle:IsShown() and frame.listToggle
	if rightmost then
		frame.listPopout:SetPoint("RIGHT", rightmost, "LEFT", -4, 0)
	else
		frame.listPopout:SetPoint("RIGHT", -2, 0)
	end
	if frame.listSort:IsShown() then
		frame.listSort:Paint()
	end
	if cooking then
		frame.listToggle:SetLabel(nil, L["Back"])
		frame.listCook:SetLabel(nil, L["Cook next"])
	elseif view == "records" then
		frame.listToggle:SetLabel(L["Show:"], charDB.recordsList == "sessions" and L["Notable"] or L["Sessions"])
	else
		frame.listToggle:SetLabel(not charDB.farmTarget and L["Show:"] or nil,
			charDB.farmTarget and L["Back"] or charDB.farmList == "fish" and L["Spots"] or L["Fish"])
	end
	for i, row in ipairs(frame.rows) do
		local r = i <= capacity and rows[offset + i]
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", EDGE, rowsTop - (i - 1) * ITEM_HEIGHT)
		row:SetPoint("TOPRIGHT", -EDGE, rowsTop - (i - 1) * ITEM_HEIGHT)
		if r then
			local color = Stats.QualityColor(r.quality)
			row.itemID = r.id
			row.itemName = r.name
			row.spot, row.zone, row.pick, row.missing, row.note, row.session = r.spot, r.zone, r.pick, r.missing, r.note, r.session
			row.icon:SetTexture(r.icon)
			row.icon:SetDesaturated(r.missing or false)
			Stats.TreeRow(row, r.child, r.last)
			row.name:SetText((r.label or r.name or (L["item "] .. r.id)) .. (r.id and not r.spot and WantedText(r.id) or ""))
			if r.missing then
				row.name:SetTextColor(0.6, 0.6, 0.6)
				row.border:SetVertexColor(0.5, 0.5, 0.5)
			elseif color then
				row.name:SetTextColor(color.r, color.g, color.b)
				row.border:SetVertexColor(color.r, color.g, color.b)
			else
				row.name:SetTextColor(1, 1, 1)
				row.border:SetVertexColor(1, 1, 1)
			end
			row.right:SetText(r.right)
			row:Show()
		else
			row.itemID, row.spot, row.zone, row.pick, row.missing, row.note, row.session = nil, nil, nil, nil, nil, nil, nil
			row:Hide()
		end
	end

	frame.more:ClearAllPoints()
	if #rows == 0 then
		-- An empty list: the message centred in the space, wrapped to fit.
		frame.more:SetPoint("TOPLEFT", EDGE + 2 * PAD, rowsTop - 2 * PAD)
		frame.more:SetPoint("RIGHT", frame.inset, "RIGHT", -(EDGE + 2 * PAD), 0)
		frame.more:SetJustifyH("CENTER")
		frame.more:SetText(emptyText)
	elseif #rows > capacity then
		frame.more:SetPoint("TOPLEFT", EDGE + PAD, rowsTop - capacity * ITEM_HEIGHT - HEADER_GAP)
		frame.more:SetPoint("RIGHT", frame.inset, "RIGHT", -(EDGE + PAD), 0)
		frame.more:SetJustifyH("LEFT")
		local below = #rows - capacity - offset
		frame.more:SetText(below > 0 and string.format(L["%d more below: scroll, or click here"], below)
			or L["Back to the top: click here"])
	else
		frame.more:SetText("")
	end
	-- Clicking the line under the list pages down, or back to the top at the end.
	frame.moreButton:SetShown(#rows > capacity)
	frame.moreButton:ClearAllPoints()
	frame.moreButton:SetPoint("TOPLEFT", frame.more, "TOPLEFT", -2, 2)
	frame.moreButton:SetPoint("BOTTOMRIGHT", frame.more, "BOTTOMRIGHT", 2, -2)
	-- A slim scroll bar beside the rows: how far down the list is, and a handle to move it.
	local bar = frame.scrollBar
	bar:ClearAllPoints()
	bar:SetPoint("TOPRIGHT", frame.inset, "TOPRIGHT", 1, rowsTop)
	bar:SetHeight(capacity * ITEM_HEIGHT)
	bar:Set(offset, #rows > capacity and maxOffset or 0, capacity, #rows)

	LayoutBottomButtons(view)
end

function Stats.Show(view)
	autoOpened = false
	frame = frame or CreateWindow()
	if view then
		charDB.view = view
	end
	Stats.Refresh()
	frame:Show()
	FitTabs(frame) -- the tabs' own OnShow just resized them
end

-- The Farm tab for one item: where it bites best.
function Stats.Farm(itemID)
	charDB.farmTarget = itemID
	Stats.Show("farm")
end

function Stats.Toggle(view)
	if frame and frame:IsShown() and not view then
		frame:Hide()
	else
		Stats.Show(view)
	end
end

-- Scale the whole window, every page, to `percent`, keeping its top-left corner where it is. While dragging
-- the grip (`live`), only the window changes; otherwise the setting is saved too, which
-- also keeps the options slider in step.
function Stats.SetScale(percent, live)
	percent = math.max(SCALE.min, math.min(SCALE.max, percent))
	if not live then
		percent = math.floor(percent / SCALE.step + 0.5) * SCALE.step
	end
	local scale = percent / 100 * ns.TextScale() -- "Larger text" on top of Window scale
	if frame then
		frame:SetScale(scale)
	end
	ns.Hub.SetScale(scale)
	if not live and ns.db and ns.db.statsScale ~= percent then
		if ns.scaleSetting then
			ns.scaleSetting:SetValue(percent) -- calls back into Stats.SetScale, now a no-op
		else
			ns.db.statsScale = percent
		end
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("LOOT_READY")
-- Using an item from the bags locks it for a moment, whatever opened it (the game's bags, a bag
-- addon's secure button, a macro): the one way to see which fished-up container was opened.
events:RegisterEvent("ITEM_LOCK_CHANGED")
events:RegisterEvent("UI_ERROR_MESSAGE")
events:RegisterEvent("UI_INFO_MESSAGE")
events:RegisterEvent("SYSMSG")
events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
events:RegisterEvent("SKILL_LINES_CHANGED")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("ZONE_CHANGED") -- a new sub-zone: a lake can have its own level
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_ENTERING_WORLD") -- what's equipped, for "Open stats when your pole goes on"
events:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		if ... == ADDON then
			OneCastCharDB = OneCastCharDB or {}
			charDB = OneCastCharDB
			ns.Collection.FinishStartOver() -- before its tables are made and kept here
			charDB.session = charDB.session or NewTotals()
			charDB.lifetime = charDB.lifetime or NewTotals()
			charDB.zoneStats = charDB.zoneStats or {}
			charDB.lureRates = charDB.lureRates or { with = { time = 0, catches = 0 }, without = { time = 0, catches = 0 } }
			charDB.log = charDB.log or {}
			charDB.skill = charDB.skill or {}
			charDB.bests = charDB.bests or {}
			MigrateWanted()
			Stats.ForgetNotContainers(charDB.session)
			Stats.ForgetNotContainers(charDB.lifetime)
			for id in pairs(Stats.NOT_CONTAINER) do
				if charDB.containerLoot then
					charDB.containerLoot[id] = nil
				end
			end
			-- Notable catches and when each item was last caught start from the catch log.
			if not charDB.notable then
				charDB.notable = {}
				for _, e in ipairs(charDB.log) do
					if #charDB.notable < NOTABLE_SIZE and (e.quality or 0) >= 2 then
						charDB.notable[#charDB.notable + 1] = { time = e.time, zone = e.zone, id = e.id, name = e.name,
							icon = e.icon, quality = e.quality, quantity = e.quantity, why = "rare" }
					end
				end
			end
			if not charDB.lastCaught then
				charDB.lastCaught = {}
				for i = #charDB.log, 1, -1 do
					local e = charDB.log[i]
					if e.id then
						charDB.lastCaught[e.id] = { time = e.time, zone = e.zone }
					end
				end
			end
			-- Before 0.7.0's release, every message was kept: keep only the fishing ones.
			if charDB.messagesWhileFishing then
				for i = #charDB.messagesWhileFishing, 1, -1 do
					local m = charDB.messagesWhileFishing[i]
					if not AboutFishing(m.id, m.text) then
						table.remove(charDB.messagesWhileFishing, i)
					end
				end
			end
			-- Stats filed under a zone's other name (a dungeon's, before 0.7.0; Dalaran) join the tables' one.
			local aliases = {}
			for old, new in pairs(ns.INSTANCE_ALIASES or {}) do
				aliases[old] = new
			end
			for old, new in pairs(ns.ZONE_ALIASES or {}) do
				aliases[old] = new
			end
			for old, new in pairs(aliases) do
				local stats = charDB.zoneStats
				if stats[old] and not stats[new] then
					stats[new], stats[old] = stats[old], nil
				end
				for _, totals in ipairs({ charDB.lifetime, charDB.session }) do
					if totals.zones[old] then
						totals.zones[new] = (totals.zones[new] or 0) + totals.zones[old]
						totals.zones[old] = nil
					end
				end
			end
			ns.Lure.OnChange(Stats.ScheduleRefresh) -- a lure changes the zone verdict
		end
	elseif event == "LOOT_READY" then
		-- A fished-up container opened from the bags, a moment ago: its contents.
		local autoLoot = ...
		local pending = Containers.pending
		local source = GetLootSourceInfo and GetLootSourceInfo(1)
		local fromItem = type(source) ~= "string" or ns.Secret(source) or source:find("^Item") ~= nil
		if pending and GetTime() - pending.at <= Containers.WINDOW and not (IsFishingLoot and IsFishingLoot()) and fromItem then
			Containers.pending = nil
			Containers.Loot(pending.id)
			Stats.FastLoot(autoLoot)
			return
		end
		local fishy = IsFishingLoot and IsFishingLoot()
		OnLootReady(...)
		if fishy then
			Stats.FastLoot(autoLoot)
		end
	elseif event == "UI_ERROR_MESSAGE" or event == "UI_INFO_MESSAGE" or event == "SYSMSG" then
		-- The game can show a message as a red error, a yellow notice or a system line, so all
		-- three are watched. SYSMSG carries the text alone.
		local messageType, message
		if event == "SYSMSG" then
			message = ...
		else
			messageType, message = ...
		end
		local kind = GameMessageKind(messageType, message)
		if kind == "escaped" then
			OnFishEscaped()
		elseif kind == "notFishable" then
			UndoCast()
		elseif kind == "notHooked" then
			if awaitingLoot and charDB then
				-- Reeled before a bite: an empty cast that says nothing about the zone's level.
				local z = ZoneTotals(CurrentZone())
				z.early = (z.early or 0) + 1
			end
		elseif awaitingLoot and charDB then
			NoteMessage(event, messageType, message)
		end
	elseif event == "ITEM_LOCK_CHANGED" then
		local bag, slot = ...
		if slot and Stats.NoteOpened then
			Stats.NoteOpened(bag, slot)
		end
	elseif event == "ITEM_DATA_LOAD_RESULT" then
		-- Every addon's items report here: only ours matter, and a failed one isn't retried.
		local itemID, success = ...
		if itemRequests[itemID] then
			if success then
				itemRequests[itemID] = nil
				Stats.ScheduleRefresh()
			else
				itemRequests[itemID] = false
			end
		end
	else
		-- The skill, zone or gear changed: redraw.
		if event == "SKILL_LINES_CHANGED" and charDB then
			CheckSkill()
		end
		-- A pole just put on: the stats open, with "Open stats when your pole goes on".
		if event == "PLAYER_EQUIPMENT_CHANGED" then
			Stats.CheckPoleOn()
		elseif event == "PLAYER_ENTERING_WORLD" then
			if hadPole == nil then
				Stats.NotePole()
			end
			-- "Start a new session" each login: a real one, not a /reload.
			local isLogin, isReload = ...
			if isLogin and not isReload then
				Stats.AutoNewSession("login")
			end
		end
		-- Weapons back on after fishing: a window that opened itself closes itself.
		if event == "PLAYER_EQUIPMENT_CHANGED" and autoOpened and ns.db and ns.db.closeOnDone then
			C_Timer.After(0.2, function()
				if autoOpened and frame and frame:IsShown() and ns.HasFishingPole and not ns.HasFishingPole() then
					frame:Hide()
				end
			end)
		end
		Stats.ScheduleRefresh()
	end
end)
