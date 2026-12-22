-- OneCast tackle box: one small button, shown while a pole is in the main hand, with the lure's
-- icon, count and time left. Left-click applies the chosen lure, right-click opens a separate
-- settings window, Shift-drag moves it.
--
-- Only the button is secure, and it can't be shown, hidden or moved in combat, so it goes away
-- just before combat starts and comes back after. The window only picks settings, so it's an
-- ordinary frame.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local TackleBox = {}
ns.TackleBox = TackleBox

local Lure = ns.Lure

local TACKLE_ICON = 466035 -- file ID of the tackle box icon
local SIZE = 40
local DEFAULT_POINT = { "CENTER", "CENTER", 0, -220 }
local TICK = 0.5           -- seconds between redraws while shown
local WARN_LEFT = 30       -- seconds left when the button starts to pulse
-- Window layout, matching the stats window's.
local WINDOW_WIDTH, ROW_HEIGHT = 340, 22
local HEADER_HEIGHT, SECTION_GAP = 28, 8 -- a 24 header and 4 under it; 8 between sections
local HEIGHT = ns.UI.PAGE_HEIGHT - 92 -- inside the frame
local EAT_WIDTH = 56
local GREY, GREEN, RED, SEP = "|cff9d9d9d", "|cff20ff20", "|cffff4040", "|cff9d9d9d  ·  |r"
local COUNT_WIDTH, MINUTES_WIDTH, BONUS_WIDTH = 30, 26, 32

local button, window
local DockEat, UndockEat -- below: the Eat button in and out of the window around fights
local inCombat = false
local openMissing -- the lures you don't have are listed one by one

local function CharDB()
	return OneCastCharDB
end

-- The button --------------------------------------------------------------------------------

local function PlaceButton()
	local p = CharDB().tacklePoint or DEFAULT_POINT
	button:ClearAllPoints()
	button:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

local function ShowTooltip(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(L["Tackle box"])
	local left = Lure.Left()
	local casting = Lure.IsCasting()
	if casting then
		GameTooltip:AddLine(L["Applying "] .. Lure.Name(casting) .. "...", 1, 1, 1)
	elseif left > 0 then
		local shown = Lure.Shown()
		GameTooltip:AddLine(string.format(L["%s on your pole, %s left."], shown and Lure.Name(shown) or L["A lure"],
			Lure.Clock(left)), 1, 1, 1)
	else
		local lure, reason, about = Lure.Selected()
		if lure then
			GameTooltip:AddLine(string.format(L["%s ready: +%d Fishing for %d minutes."], Lure.Name(lure), lure.bonus,
				lure.minutes), 1, 1, 1)
		else
			GameTooltip:AddLine(Lure.ReasonText(reason, about), 1, 0.3, 0.3)
		end
	end
	GameTooltip:AddLine(" ")
	if Lure.Choice() == Lure.NONE then
		GameTooltip:AddLine(L["Left-click: choose a lure"], 0.6, 0.8, 1)
	elseif left > 0 then
		GameTooltip:AddLine(L["Ctrl-click: replace it"], 0.6, 0.8, 1)
	else
		GameTooltip:AddLine(L["Left-click: apply it"], 0.6, 0.8, 1)
	end
	GameTooltip:AddLine(L["Right-click: tackle box settings"], 0.6, 0.8, 1)
	GameTooltip:AddLine(L["Shift-drag: move"], 0.6, 0.8, 1)
	GameTooltip:Show()
end

local function Redraw()
	if not button or not button:IsShown() then
		return
	end
	local left = Lure.Left()
	local shown = Lure.Shown()
	local ready = Lure.Selected() ~= nil
	button.icon:SetTexture(shown and Lure.Icon(shown) or TACKLE_ICON)
	button.icon:SetDesaturated(left <= 0 and not ready)
	button.count:SetText(shown and Lure.Count(shown) or "")
	if Lure.IsCasting() then
		button.time:SetText("...")
	else
		button.time:SetText(left > 0 and Lure.Clock(left) or "")
	end
	button.glow:SetShown(left <= 0 and ready)
	-- Running out: pulse, once a tick, so it catches the eye without a sound.
	local pulse = left > 0 and left <= WARN_LEFT and math.floor(GetTime() / TICK) % 2 == 0
	button.icon:SetAlpha(pulse and 0.45 or 1)
end

local function CreateButton()
	local b = CreateFrame("Button", "OneCastTackleButton", UIParent, "SecureActionButtonTemplate")
	b:SetSize(SIZE, SIZE)
	b:SetFrameStrata("MEDIUM")
	b:SetClampedToScreen(true)
	b:SetMovable(true)

	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.border = b:CreateTexture(nil, "OVERLAY")
	b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
	b.border:SetAllPoints()
	b.border:SetVertexColor(0.65, 0.55, 0.35)
	b.glow = b:CreateTexture(nil, "OVERLAY", nil, 1)
	b.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	b.glow:SetBlendMode("ADD")
	b.glow:SetAllPoints()
	b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightOutline")
	b.count:SetPoint("BOTTOMRIGHT", -2, 2)
	b.time = b:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmallOutline")
	b.time:SetPoint("TOP", b, "BOTTOM", 0, -2)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	hl:SetBlendMode("ADD")

	-- A Shift-press is the start of a move, not a use of the lure.
	Lure.WireButton(b, function()
		return not IsShiftKeyDown() and Lure.Choice() ~= Lure.NONE
	end, true)
	b:HookScript("PostClick", function(_, mouseButton, down)
		if down then
			return
		end
		if mouseButton == "RightButton"
			or (mouseButton == "LeftButton" and Lure.Choice() == Lure.NONE and not IsShiftKeyDown()) then
			TackleBox.ToggleWindow()
		end
	end)

	b:RegisterForDrag("LeftButton")
	b:SetScript("OnDragStart", function(self)
		if IsShiftKeyDown() and not InCombatLockdown() then
			self:StartMoving()
			self.moving = true
		end
	end)
	b:SetScript("OnDragStop", function(self)
		if self.moving then
			self:StopMovingOrSizing()
			self.moving = false
			local point, _, relPoint, x, y = self:GetPoint()
			CharDB().tacklePoint = { point, relPoint, x, y }
		end
	end)
	b:SetScript("OnEnter", ShowTooltip)
	b:SetScript("OnLeave", GameTooltip_Hide)
	local elapsed = 0
	b:SetScript("OnUpdate", function(_, delta)
		elapsed = elapsed + delta
		if elapsed >= TICK then
			elapsed = 0
			Redraw()
		end
	end)
	b:Hide()
	return b
end

-- Show it if it should be, unless combat has the button locked.
local function UpdateVisibility()
	if not button or InCombatLockdown() then
		return
	end
	button:SetShown(ns.db.tackleBox and Lure.MainHandPole() and not inCombat)
	Redraw()
end

-- The window --------------------------------------------------------------------------------
-- Built from the stats window's own parts (ns.UI): the same bronze portrait frame, inset,
-- section headers, alternating rows and gold stat lines.

local function RowTooltip(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if self.missing then
		GameTooltip:SetText(self.name:GetText(), 1, 0.82, 0)
		GameTooltip:AddLine(openMissing and L["Click: hide them"] or L["Click: list them"], 0.6, 0.8, 1, true)
	elseif self.lure then
		GameTooltip:SetItemByID(self.lure.id)
		if not Lure.SkillOK(self.lure) then
			GameTooltip:AddLine(string.format(L["Needs %d Fishing."], self.lure.req), 1, 0.3, 0.3)
		end
	else
		GameTooltip:SetText(self.title)
		GameTooltip:AddLine(self.tip, 1, 1, 1, true)
	end
	GameTooltip:Show()
end

local function CreateRow(parent, index, y)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", 10, -y)
	row:SetPoint("TOPRIGHT", -14, -y) -- clear of the scroll bar
	ns.UI.RowBackground(row, index)
	row.selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.selected:SetAllPoints()
	if ns.UI.HasAtlas("options_list_active") then
		row.selected:SetAtlas("options_list_active")
	else
		row.selected:SetColorTexture(1, 0.82, 0, 0.16)
	end
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ROW_HEIGHT - 2, ROW_HEIGHT - 2)
	row.icon:SetPoint("LEFT", 4, 0)
	row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	row.border = row:CreateTexture(nil, "OVERLAY")
	row.border:SetAllPoints(row.icon)
	row.border:SetTexture("Interface\\Common\\WhiteIconFrame")
	row.border:SetVertexColor(0.65, 0.55, 0.35)
	-- The same tick the collection book puts on what you've caught.
	row.check = row:CreateTexture(nil, "OVERLAY", nil, 2)
	row.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
	row.check:SetSize(14, 14)
	row.check:SetPoint("CENTER", row.icon, "TOPRIGHT", -2, -2)

	row.count = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.count:SetPoint("RIGHT", -6, 0)
	row.count:SetWidth(COUNT_WIDTH)
	row.count:SetJustifyH("RIGHT")
	row.minutes = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.minutes:SetTextColor(0.78, 0.78, 0.78)
	row.minutes:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
	row.minutes:SetWidth(MINUTES_WIDTH)
	row.minutes:SetJustifyH("RIGHT")
	row.bonus = row:CreateFontString(nil, "OVERLAY", "OneCastFontGreenSmall")
	row.bonus:SetPoint("RIGHT", row.minutes, "LEFT", -4, 0)
	row.bonus:SetWidth(BONUS_WIDTH)
	row.bonus:SetJustifyH("RIGHT")
	row.name = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.name:SetPoint("RIGHT", row.bonus, "LEFT", -4, 0)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)

	row:SetScript("OnEnter", RowTooltip)
	row:SetScript("OnLeave", GameTooltip_Hide)
	row:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if self.missing then
			openMissing = not openMissing
			GameTooltip:Hide()
			TackleBox.RedrawWindow()
		else
			Lure.SetOption("lureChoice", self.value)
		end
	end)
	return row
end

local function CreateCheck(parent, index, y, label, tooltip, key)
	local line = CreateFrame("Frame", nil, parent)
	line:SetHeight(ROW_HEIGHT)
	line:SetPoint("TOPLEFT", 10, y)
	line:SetPoint("TOPRIGHT", -10, y)
	ns.UI.RowBackground(line, index)
	local check = CreateFrame("CheckButton", nil, line, "UICheckButtonTemplate")
	check:SetSize(ROW_HEIGHT, ROW_HEIGHT)
	check:SetPoint("LEFT", 2, 0)
	check.label = line:CreateFontString(nil, "OVERLAY", "OneCastFontNormalSmall") -- gold, like the stat lines
	check.label:SetPoint("LEFT", check, "RIGHT", 4, 0)
	check.label:SetText(label)
	check:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Lure.SetOption(key, self:GetChecked() and true or false)
	end)
	check:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(label)
		GameTooltip:AddLine(tooltip, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	check:SetScript("OnLeave", GameTooltip_Hide)
	return check
end

-- A row of the list: a choice ({ value, lure, title, icon, tip }), or the ones you don't have in one.
local function PaintRow(row, entry)
	row.value, row.lure, row.title, row.tip, row.missing = entry.value, entry.lure, entry.title, entry.tip, entry.missing
	local chosen = entry.value ~= nil and entry.value == Lure.Choice()
	row.selected:SetShown(chosen)
	row.check:SetShown(chosen)
	-- "Best" names the one it would pick, across the whole row: its numbers are on that lure's own row.
	local lure = entry.lure
	local usable = not entry.missing and (not entry.lure or Lure.Count(entry.lure) > 0 and Lure.SkillOK(entry.lure))
	row.icon:SetTexture(entry.lure and Lure.Icon(entry.lure) or entry.icon)
	row.icon:SetDesaturated(not usable and not entry.missing)
	row.icon:SetAlpha((usable or entry.missing) and 1 or 0.6)
	row.name:SetPoint("RIGHT", lure and row.bonus or row, lure and "LEFT" or "RIGHT", lure and -4 or -6, 0)
	row.border:SetAlpha(entry.missing and 0 or 1)
	row.name:SetText(entry.lure and Lure.Name(entry.lure) or entry.title)
	if entry.missing then
		row.name:SetTextColor(0.72, 0.66, 0.55)
	else
		row.name:SetTextColor(usable and 1 or 0.55, usable and 1 or 0.55, usable and 1 or 0.55)
	end
	row.count:SetTextColor(usable and 1 or 0.55, usable and 1 or 0.55, usable and 1 or 0.55)
	row.bonus:SetText(lure and "+" .. lure.bonus or "")
	row.bonus:SetAlpha(usable and 1 or 0.6)
	row.minutes:SetText(lure and lure.minutes .. "m" or "")
	row.count:SetText(lure and "x" .. Lure.Count(lure) or "")
end

-- The choices: none, the best, the lures in your bags (and your choice, even when you're out of it),
-- and the rest folded into one row.
local function LureEntries()
	local best
	for _, lure in ipairs(Lure.LIST) do
		if Lure.Count(lure) > 0 and Lure.SkillOK(lure) and (not best or lure.bonus > best.bonus) then
			best = lure
		end
	end
	local list = {
		{ value = Lure.NONE, title = L["No lure"], icon = TACKLE_ICON, tip = L["Nothing is spent. Fish with your own skill."] },
		{ value = Lure.BEST, title = best and string.format(L["Best: %s"], Lure.Name(best)) or L["Best I can use"],
			icon = "Interface\\Icons\\INV_Misc_Fish_68",
			tip = L["The highest bonus your skill allows, from what's in your bags. This can spend your rarest lures."] },
	}
	local missing = {}
	for _, lure in ipairs(Lure.LIST) do
		local have = Lure.Count(lure) > 0 or lure.id == Lure.Choice()
		table.insert(have and list or missing, { value = lure.id, lure = lure })
	end
	if #missing > 0 then
		list[#list + 1] = { missing = true, title = string.format(L["%d you don't have"], #missing), icon = "Interface\\Icons\\INV_Misc_Bag_08" }
		for _, entry in ipairs(openMissing and missing or {}) do
			list[#list + 1] = entry
		end
	end
	return list
end

-- What's on the pole and for how long, or what would go on.
local function PoleText()
	local casting = Lure.IsCasting()
	if casting then
		return string.format(L["|cffffd100Applying %s...|r"], Lure.Name(casting))
	end
	local left = Lure.Left()
	if left > 0 then
		local shown = Lure.Shown()
		return (shown and Lure.Name(shown) or L["A lure"]) .. SEP
			.. (left < 60 and RED or GREEN) .. string.format(L["%s left"], Lure.Clock(left)) .. "|r"
	end
	local lure, reason, about = Lure.Selected()
	if lure then
		return string.format(L["%s ready"], Lure.Name(lure))
	elseif reason == "none" then
		return GREY .. L["no lure"] .. "|r"
	end
	return RED .. Lure.ReasonText(reason, about) .. "|r"
end

-- Whether you need a lure to land the fish where you are: in a few words, and in full for the tooltip.
local function ZoneText(zone)
	local skill = ns.Plan.SkillWithoutLure()
	local needed = ns.Plan.Needed(zone)
	if not (needed and skill) then
		return GREY .. L["not known yet"] .. "|r", L["OneCast doesn't know how much Fishing this zone needs yet."]
	end
	local tip = string.format(L["It needs %d Fishing, and you have %d without a lure, with the pole and fishing gear OneCast puts on for you."],
		needed, skill)
	local short = needed - skill
	if short <= 0 then
		return GREEN .. L["enough Fishing without one"] .. "|r",
			tip .. "\n\n" .. (Lure.Luremaster() and L["No fish should get away, so here a lure is only for the extra fish."]
				or L["No fish should get away, so you don't need a lure here."])
	end
	local cover
	for _, lure in ipairs(Lure.LIST) do
		if lure.bonus >= short and Lure.Count(lure) > 0 and Lure.SkillOK(lure) and (not cover or lure.bonus < cover.bonus) then
			cover = lure
		end
	end
	return RED .. string.format(L["%d short"], short) .. "|r" .. (cover and SEP .. string.format(L["use a +%d lure"], cover.bonus) or ""),
		tip .. "\n\n" .. (cover and string.format(L["%s would cover it."], Lure.Name(cover)) or L["No lure in your bags covers it."])
end

-- The fishing food row: the buff on you and its time left, or the best food you have, with a button to
-- eat it; or with none, one worth getting.
function TackleBox.RefreshFood()
	local food = window and window.food
	local F = ns.Food
	if not (food and F and window:IsShown()) then
		return
	end
	local bonus, left = F.Active()
	local best = F.Best()
	if bonus then
		food.value:SetText(GREEN .. "+" .. bonus .. "|r" .. (left and SEP
			.. (left < 60 and RED or GREEN) .. string.format(L["%s left"], Lure.Clock(left)) .. "|r" or ""))
	elseif best then
		food.value:SetText(string.format("%s  %s+%d|r  x%d", F.Name(best), GREEN, best[2], F.Count(best)))
	else
		food.value:SetText(GREY .. string.format(L["none. %s gives +%d"], F.Name(F.LIST[1]), F.LIST[1][2]) .. "|r")
	end
	if not InCombatLockdown() then
		food.eat.itemID = best and best[1] or nil
		food.eat:SetAttribute("item", best and ("item:" .. best[1]) or nil)
		food.eat:SetShown(best ~= nil and food.eat.docked == true)
	end
	food.value:SetPoint("RIGHT", food, "RIGHT", best and -(EAT_WIDTH + 10) or -6, 0)
end

-- What Luremaster's extra fish have come to, and what one more lure should bring where you are.
local function PaintGains(zone)
	local f = window
	local chance = Lure.Luremaster()
	f.gainsHeader.sub:SetText(chance and string.format(L["Luremaster, %d%% chance"], chance) or "")
	for _, tile in ipairs(f.gains) do
		tile:SetShown(chance ~= nil)
	end
	f.gainNote:SetPoint("TOPLEFT", f.gainsHeader, "BOTTOMLEFT", 4, chance and -(4 + 44 + 6) or -8)
	if not chance then
		f.gainNote:SetText(string.format(L["|cff9d9d9dLuremaster, in the Legacy tree, gives up to a %d%% chance "]
			.. L["of an extra fish while a lure is on.|r"], Lure.LUREMASTER_MAX))
		return
	end
	local life = CharDB().lifetime and CharDB().lifetime.luremaster
	local lured, extra = life and life.lured or 0, life and life.extra or 0
	f.gains[1].value:SetText(extra)
	f.gains[1].tooltip = L["The extra fish Luremaster has given this character, all time."]
	f.gains[2].value:SetText(lured > 0 and string.format("+%.0f%%", extra / lured * 100) or "-")
	f.gains[2].tooltip = string.format(L["%d extra fish from your %d catches with a lure on."], extra, lured)
	local lure = Lure.Shown() or Lure.Selected()
	local fish, worth
	if lure and zone then
		fish, worth = Lure.ExtraFrom(lure, zone)
	end
	f.gains[3].value:SetText(worth and worth > 0 and GREY .. "~|r" .. ns.Stats.ShortGold(math.floor(worth + 0.5)) or "-")
	f.gains[3].tooltip = L["About what the extra fish from one lure are worth where you are, at your pace."]
	if not fish then
		f.gainNote:SetText(L["Choose a lure to see what one would bring you."])
		return
	end
	local note = string.format(L["One %s: about %.0f extra fish here."], Lure.Name(lure), fish)
	local price, source = ns.Stats.PriceInfo(lure.id)
	if lure.worn or lure.conjured then
		note = note .. " " .. L["It costs you nothing."]
	elseif source and price and price > 0 then
		note = note .. " " .. string.format(L["It costs %s at auction."], ns.Stats.ShortGold(price))
	end
	f.gainNote:SetText(note)
end

-- The rows that count down, twice a second.
local function RedrawLive()
	window.pole.value:SetText(PoleText())
	TackleBox.RefreshFood()
end

local function RedrawWindow()
	if not window or not window:IsShown() then
		return
	end
	local zone = ns.Stats.CurrentZone()
	RedrawLive()
	local text, tip = ZoneText(zone)
	window.zone.label:SetText(zone or L["Here"])
	window.zone.value:SetText(text)
	window.zone.extra = { tip = function(tooltip)
		tooltip:SetText(zone or L["Here"], 1, 0.82, 0)
		tooltip:AddLine(tip, 1, 1, 1, true)
	end }
	PaintGains(zone)
	window.lures:SetEntries(LureEntries())
	window.autoLure:SetChecked(CharDB().autoLure)
	window.conjuredFirst:SetChecked(CharDB().conjuredFirst)
	window.tackleBox:SetChecked(ns.db.tackleBox)
end
TackleBox.RedrawWindow = RedrawWindow

local function CreateWindow()
	local UI = ns.UI
	local f, inset = UI.CreatePage("OneCastTackleWindow", L["Tackle box"], TACKLE_ICON, WINDOW_WIDTH)

	-- What's on now, first: the lure and the food with their time left, and whether you need a lure here.
	local y = -SECTION_GAP
	UI.SectionHeader(inset, y).text:SetText(L["On now"])
	y = y - HEADER_HEIGHT
	f.pole = UI.StatRow(inset, 1, y)
	f.pole:SetHeight(ROW_HEIGHT)
	f.pole.label:SetText(L["On your pole"])
	y = y - ROW_HEIGHT
	-- Fishing food: the Well Fed buff's bonus and time left, or the best fishing food in your bags,
	-- with a button that eats it (the game's secure item button: set out of combat only).
	local food = UI.StatRow(inset, 2, y)
	food:SetHeight(ROW_HEIGHT)
	food.label:SetText(L["Fishing food"])
	-- The Eat button is secure, and a window holding a secure button is protected: in combat the
	-- game won't let it open, close or switch tabs (ADDON_ACTION_BLOCKED, 23 November 2026). So it
	-- sits in the window only out of combat (DockEat), and steps out of it as a fight starts.
	food.eat = CreateFrame("Button", "OneCastEatFoodButton", UIParent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
	food.eat:Hide()
	food.eat:SetSize(EAT_WIDTH, ROW_HEIGHT - 2)
	food.eat:SetText(L["Eat"])
	-- Its attributes wait for the end of a fight when the window is first opened in one (DockEat).
	if not InCombatLockdown() then
		food.eat:SetAttribute("type", "item")
	end
	-- As the lure buttons: the press and the release, since the game uses the item on whichever
	-- "Cast on key down" (ActionButtonUseKeyDown) says. Only the release, it does nothing with that on.
	food.eat:RegisterForClicks("AnyUp", "AnyDown")
	food.eat:SetScript("OnEnter", function(self)
		if self.itemID then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.itemID)
			GameTooltip:Show()
		end
	end)
	food.eat:SetScript("OnLeave", GameTooltip_Hide)
	f.food = food
	y = y - ROW_HEIGHT
	f.zone = UI.StatRow(inset, 3, y)
	f.zone:SetHeight(ROW_HEIGHT)
	y = y - ROW_HEIGHT - SECTION_GAP

	f.gainsHeader = UI.SectionHeader(inset, y)
	f.gainsHeader.text:SetText(L["What lures bring you"])
	f.gainsHeader.sub = UI.Text(f.gainsHeader, "OneCastFontDisableSmall")
	f.gainsHeader.sub:SetPoint("RIGHT", -10, 0)
	y = y - HEADER_HEIGHT
	f.gains = {}
	for i, caption in ipairs({ L["extra so far"], L["more per catch"], L["worth per lure"] }) do
		f.gains[i] = UI.StatTile(inset, i, y)
		f.gains[i].caption:SetText(caption)
	end
	f.gainNote = UI.Text(inset)
	f.gainNote:SetTextColor(0.72, 0.66, 0.55)
	f.gainNote:SetWidth(WINDOW_WIDTH - 20 - 28)
	f.gainNote:SetWordWrap(true) -- two lines if it needs them, never cut short
	y = y - 44 - 34 - SECTION_GAP

	-- The options, set once and left: at the bottom, with the lures between.
	local bottom = -(HEIGHT - 10 - 3 * ROW_HEIGHT - HEADER_HEIGHT)
	UI.SectionHeader(inset, y).text:SetText(L["Lure to use"])
	y = y - HEADER_HEIGHT
	f.lures = UI.ScrollList(inset, -y, y - bottom - SECTION_GAP, ROW_HEIGHT, CreateRow, PaintRow)

	y = bottom
	UI.SectionHeader(inset, y).text:SetText(L["Options"])
	y = y - HEADER_HEIGHT
	f.conjuredFirst = CreateCheck(inset, 1, y, L["Use conjured lures first"],
		L["While you have a conjured lure (Camper's Lure, \"Secret\" Bait), the best of them goes on before your chosen lure, so the lures you bought last longer. When they run out, your choice takes over. Never with No lure."],
		"conjuredFirst")
	y = y - ROW_HEIGHT
	f.autoLure = CreateCheck(inset, 2, y, L["Apply with the cast key"],
		L["With no lure on your pole, the cast key applies your chosen lure first, then casts on the next press. It uses up the lure, so it's off until you turn it on."],
		"autoLure")
	y = y - ROW_HEIGHT
	f.tackleBox = CreateCheck(inset, 3, y, L["Show the tackle box button"],
		L["Show the button while a fishing pole is in your main hand. With it hidden, /onecast tackle opens this window."],
		"tackleBox")

	-- The bottom bar's Options button, as on the stats window.
	local options = UI.IconButton(f, "Options", L["Options"], function()
		ns.Hub.ShowOptions()
	end)
	options:SetPoint("BOTTOMRIGHT", -22, 3)

	f:SetScript("OnShow", RedrawWindow)
	local elapsed = 0
	f:SetScript("OnUpdate", function(_, delta)
		elapsed = elapsed + delta
		if elapsed >= TICK then
			elapsed = 0
			RedrawLive()
		end
	end)
	-- Another zone, and prices and names that arrive late: one redraw for however many come together.
	local waiting = false
	f:SetScript("OnEvent", function(self, _, _, success)
		if waiting or success == false or not self:IsShown() then
			return
		end
		waiting = true
		C_Timer.After(0.3, function()
			waiting = false
			RedrawWindow()
		end)
	end)
	f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	f:RegisterEvent("ITEM_DATA_LOAD_RESULT")
	f:Hide()
	ns.Hub.Attach("tackle", f)
	return f
end

local function Window()
	if not window then
		window = CreateWindow()
		DockEat() -- made in a fight, it waits for the fight to end
	end
	return window
end

function TackleBox.ShowWindow()
	Window():Show()
end

function TackleBox.ToggleWindow()
	local w = Window()
	w:SetShown(not w:IsShown())
end

-- False if it can't be done now: the button can't move during a fight.
function TackleBox.ResetPosition()
	if InCombatLockdown() then
		return false
	end
	CharDB().tacklePoint = nil
	if button then
		PlaceButton()
	end
	return true
end

-- Global for the "Tackle box" key binding.
function OneCast_ToggleTackle()
	TackleBox.ToggleWindow()
end

Lure.OnChange(function()
	UpdateVisibility()
	RedrawWindow()
end)

-- The Eat button in the window's food row, out of combat only; and out of the window again, hidden,
-- as a fight starts (the last moment it can be moved), so the window is never protected.
DockEat = function()
	local eat = window and window.food and window.food.eat
	if eat and not InCombatLockdown() then
		eat:SetAttribute("type", "item")
		eat:SetParent(window.food)
		eat:ClearAllPoints()
		eat:SetPoint("RIGHT", -2, 0)
		eat.docked = true
		TackleBox.RefreshFood() -- its item, and whether there's any to eat
	end
end

UndockEat = function()
	local eat = window and window.food and window.food.eat
	if eat then
		eat:Hide()
		eat:ClearAllPoints()
		eat:SetParent(UIParent)
		eat.docked = nil
	end
end

-- Made once, out of combat: a reload during a fight waits for it to end.
local function BuildButton()
	if not button and not InCombatLockdown() then
		button = CreateButton()
		PlaceButton()
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		inCombat = InCombatLockdown()
		BuildButton()
		UpdateVisibility()
	elseif event == "PLAYER_REGEN_DISABLED" then
		-- The last moment before lockdown.
		inCombat = true
		if button then
			button:Hide()
		end
		UndockEat()
	else
		inCombat = false
		BuildButton()
		UpdateVisibility()
		DockEat()
	end
end)
