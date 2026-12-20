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
local INSET_TOP, INSET_BOTTOM = 60, 28 -- the frame around the inset (see CreateShell)
local COUNT_WIDTH, MINUTES_WIDTH, BONUS_WIDTH = 30, 26, 32

local button, window
local DockEat, UndockEat -- below: the Eat button in and out of the window around fights
local inCombat = false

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
	if self.lure then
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
	row:SetPoint("TOPLEFT", 10, y)
	row:SetPoint("TOPRIGHT", -10, y)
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

-- One line under the title: what's on the pole, or what would go on.
local function StatusText()
	local casting = Lure.IsCasting()
	if casting then
		return string.format(L["|cffffd100Applying %s...|r"], Lure.Name(casting))
	end
	local left = Lure.Left()
	if left > 0 then
		local shown = Lure.Shown()
		return string.format(L["|cff20ff20%s on your pole|r  |cffffffff%s left|r"], shown and Lure.Name(shown) or L["A lure"],
			Lure.Clock(left))
	end
	local lure, reason, about = Lure.Selected()
	if lure then
		return "|cffffd100" .. Lure.Name(lure) .. L[" ready to apply|r"]
	elseif reason == "none" then
		return L["|cff9d9d9dNo lure on your pole.|r"]
	end
	return "|cffff2020" .. Lure.ReasonText(reason, about) .. "|r"
end

-- The fishing food row: the buff on you, or the best food you have and a button to eat it.
function TackleBox.RefreshFood()
	local food = window and window.food
	local F = ns.Food
	if not (food and F and window:IsShown()) then
		return
	end
	local bonus, left = F.Active()
	local best = F.Best()
	if bonus then
		food.icon:SetTexture(C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(F.WELL_FED) or "Interface\\Icons\\INV_Misc_Fish_14")
		food.text:SetText(string.format(L["Well Fed: |cff20ff20+%d|r Fishing%s"], bonus,
			left and string.format(L["|cff9d9d9d  ·  %s left|r"], Lure.Clock(left)) or ""))
	elseif best then
		food.icon:SetTexture(C_Item.GetItemIconByID(best[1]))
		food.text:SetText(string.format(L["%s  |cff20ff20+%d|r|cff9d9d9d  x%d|r"], F.Name(best), best[2], F.Count(best)))
	else
		food.icon:SetTexture("Interface\\Icons\\INV_Misc_Fish_14")
		food.text:SetText(L["|cff9d9d9dNo fishing food in your bags.|r"])
	end
	food.icon:SetDesaturated(not (bonus or best))
	if not InCombatLockdown() then
		food.eat.itemID = best and best[1] or nil
		food.eat:SetAttribute("item", best and ("item:" .. best[1]) or nil)
		food.eat:SetEnabled(best ~= nil)
	end
end

local function RedrawWindow()
	if not window or not window:IsShown() then
		return
	end
	window.status:SetText(StatusText())
	local chance = Lure.Luremaster and Lure.Luremaster()
	if chance then
		local life = OneCastCharDB and OneCastCharDB.lifetime and OneCastCharDB.lifetime.luremaster
		window.luremaster:SetText(string.format(L["|cffffd100Luremaster|r  %d%% chance of an extra fish while a lure is on%s"],
			chance, life and string.format(L["|cff9d9d9d  ·  +%d so far|r"], life.extra) or ""))
	else
		window.luremaster:SetText(string.format(L["|cff9d9d9dLuremaster, in the Legacy tree, gives up to a %d%% chance "]
			.. L["of an extra fish while a lure is on.|r"], Lure.LUREMASTER_MAX))
	end
	local choice = Lure.Choice()
	for _, row in ipairs(window.rows) do
		local chosen = row.value == choice
		row.selected:SetShown(chosen)
		row.check:SetShown(chosen)
		if row.lure then
			local count = Lure.Count(row.lure)
			local usable = count > 0 and Lure.SkillOK(row.lure)
			row.icon:SetDesaturated(not usable)
			row.icon:SetAlpha(usable and 1 or 0.6)
			row.name:SetText(Lure.Name(row.lure))
			if usable then
				row.name:SetTextColor(1, 1, 1)
				row.count:SetTextColor(1, 1, 1)
			else
				row.name:SetTextColor(0.55, 0.55, 0.55)
				row.count:SetTextColor(0.55, 0.55, 0.55)
			end
			row.bonus:SetText("+" .. row.lure.bonus)
			row.minutes:SetText(row.lure.minutes .. "m")
			row.count:SetText("x" .. count)
		end
	end
	TackleBox.RefreshFood()
	window.autoLure:SetChecked(CharDB().autoLure)
	window.conjuredFirst:SetChecked(CharDB().conjuredFirst)
	window.hint:SetText(CharDB().conjuredFirst and L["Conjured lures go on first, then your choice."]
		or L["Your choice is never swapped for another lure."])
	window.tackleBox:SetChecked(ns.db.tackleBox)

	local rates = ns.Stats and ns.Stats.LureRates and ns.Stats.LureRates() or {}
	window.rateWith.value:SetText(rates.with and string.format("%.0f", rates.with) or "-")
	window.rateWithout.value:SetText(rates.without and string.format("%.0f", rates.without) or "-")
	if rates.with and rates.without and rates.without > 0 then
		local gain = (rates.with - rates.without) / rates.without * 100
		window.rateGain.value:SetText(string.format("%s%+.0f%%|r", gain >= 0 and "|cff20ff20" or "|cffff2020", gain))
	else
		window.rateGain.value:SetText("-")
	end
end

local function CreateWindow()
	local UI = ns.UI
	local f, inset = UI.CreateShell("OneCastTackleWindow", L["Tackle box"], TACKLE_ICON)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relPoint, x, y = self:GetPoint()
		CharDB().tackleWindowPoint = { point, relPoint, x, y }
	end)

	-- Where the stats window has its tabs: right of the portrait, above the inset.
	f.status = f:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.status:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 62, 6)
	f.status:SetPoint("RIGHT", inset, "RIGHT", -6, 0)
	f.status:SetJustifyH("LEFT")
	f.status:SetWordWrap(false)

	local y = -SECTION_GAP
	UI.SectionHeader(inset, y).text:SetText(L["Lure to use"])
	y = y - HEADER_HEIGHT

	local entries = {
		{ value = Lure.NONE, title = L["No lure"], icon = TACKLE_ICON,
			tip = L["Nothing is spent. Fish with your own skill."] },
		{ value = Lure.BEST, title = L["Best I can use"], icon = "Interface\\Icons\\INV_Misc_Fish_68",
			tip = L["The highest bonus your skill allows, from what's in your bags. This can spend your rarest lures."] },
	}
	for _, lure in ipairs(Lure.LIST) do
		entries[#entries + 1] = { value = lure.id, lure = lure }
	end
	f.rows = {}
	for i, entry in ipairs(entries) do
		local row = CreateRow(inset, i, y)
		row.value, row.lure, row.title, row.tip = entry.value, entry.lure, entry.title, entry.tip
		if entry.lure then
			row.icon:SetTexture(Lure.Icon(entry.lure))
		else
			row.icon:SetTexture(entry.icon)
			row.name:SetText(entry.title)
		end
		row:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			Lure.SetOption("lureChoice", self.value)
		end)
		f.rows[i] = row
		y = y - ROW_HEIGHT
	end

	y = y - SECTION_GAP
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
	y = y - ROW_HEIGHT

	y = y - SECTION_GAP
	UI.SectionHeader(inset, y).text:SetText(L["Fish per hour"])
	y = y - HEADER_HEIGHT
	-- Headline tiles, as on the stats window: with a lure, without, and what the lure adds.
	f.rateWith = UI.StatTile(inset, 1, y)
	f.rateWith.caption:SetText(L["with a lure"])
	f.rateWith.tooltip = L["Your fish per hour while a lure is on, on this character. Shows after 5 minutes of fishing with one."]
	f.rateWithout = UI.StatTile(inset, 2, y)
	f.rateWithout.caption:SetText(L["without a lure"])
	f.rateWithout.tooltip = L["Your fish per hour with no lure on, on this character. Shows after 5 minutes of fishing without one."]
	f.rateGain = UI.StatTile(inset, 3, y)
	f.rateGain.caption:SetText(L["a lure adds"])
	f.rateGain.tooltip = L["How many more fish per hour a lure brings you, as a share of your rate without one."]
	y = y - 44
	-- Luremaster: what it gives you, or where to get it.
	f.luremaster = inset:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.luremaster:SetPoint("TOPLEFT", 14, y - 6)
	f.luremaster:SetPoint("RIGHT", -14, 0)
	f.luremaster:SetJustifyH("LEFT")
	f.luremaster:SetWordWrap(true) -- two lines if it needs them, never cut short
	y = y - 36

	-- Fishing food: the Well Fed buff's bonus and time left, or the best fishing food in your bags,
	-- with a button that eats it (the game's secure item button: set out of combat only).
	y = y - SECTION_GAP
	UI.SectionHeader(inset, y).text:SetText(L["Fishing food"])
	y = y - HEADER_HEIGHT
	local food = CreateFrame("Frame", nil, inset)
	food:SetPoint("TOPLEFT", 10, y)
	food:SetPoint("TOPRIGHT", -10, y)
	food:SetHeight(32)
	food.icon = food:CreateTexture(nil, "ARTWORK")
	food.icon:SetSize(26, 26)
	food.icon:SetPoint("LEFT", 2, 0)
	food.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	-- The Eat button is secure, and a window holding a secure button is protected: in combat the
	-- game won't let it open, close or switch tabs (ADDON_ACTION_BLOCKED, 23 November 2026). So it
	-- sits in the window only out of combat (DockEat), and steps out of it as a fight starts.
	food.eat = CreateFrame("Button", "OneCastEatFoodButton", UIParent, "SecureActionButtonTemplate,UIPanelButtonTemplate")
	food.eat:Hide()
	food.eat:SetSize(64, 22)
	food.eat:SetText(L["Eat"])
	-- Its attributes wait for the end of a fight when the window is first opened in one (DockEat).
	if not InCombatLockdown() then
		food.eat:SetAttribute("type", "item")
	end
	-- As the lure buttons: the press and the release, since the game uses the item on whichever
	-- "Cast on key down" (ActionButtonUseKeyDown) says. Only the release, it does nothing with that on.
	food.eat:RegisterForClicks("AnyUp", "AnyDown")
	food.eat:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if self.itemID then
			GameTooltip:SetItemByID(self.itemID)
		else
			GameTooltip:SetText(L["Eat"])
			GameTooltip:AddLine(L["No fishing food in your bags."], 1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	food.eat:SetScript("OnLeave", GameTooltip_Hide)
	-- Two lines if it needs them, never cut short.
	food.text = food:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	food.text:SetPoint("LEFT", food.icon, "RIGHT", 8, 0)
	food.text:SetPoint("RIGHT", food, "RIGHT", -(2 + 64 + 8), 0) -- clear of the Eat button, docked or not
	food.text:SetJustifyH("LEFT")
	food.text:SetWordWrap(true)
	f.food = food
	y = y - 32

	-- The bottom bar's Options button, as on the stats window.
	local options = UI.IconButton(f, "Options", L["Options"], function()
		ns.Hub.ShowOptions()
	end)
	options:SetPoint("BOTTOMRIGHT", -22, 3)
	local hint = f:CreateFontString(nil, "OVERLAY", "OneCastFontDisableSmall")
	hint:SetPoint("LEFT", f, "BOTTOMLEFT", 12, 15)
	hint:SetPoint("RIGHT", options, "LEFT", -6, 0)
	hint:SetJustifyH("LEFT")
	hint:SetWordWrap(false)
	f.hint = hint

	f:SetSize(WINDOW_WIDTH, math.max(ns.UI.PAGE_HEIGHT, INSET_TOP - y + 8 + INSET_BOTTOM))
	local p = CharDB().tackleWindowPoint
	if p then
		f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	else
		f:SetPoint("CENTER", 0, 40)
	end
	f:SetScript("OnShow", function(self)
		RedrawWindow()
	end)
	local elapsed = 0
	f:SetScript("OnUpdate", function(self, delta)
		elapsed = elapsed + delta
		if elapsed >= TICK then
			elapsed = 0
			self.status:SetText(StatusText())
			TackleBox.RefreshFood()
		end
	end)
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
		TackleBox.RefreshFood() -- its item, if the window was made in a fight
		eat:SetParent(window.food)
		eat:ClearAllPoints()
		eat:SetPoint("RIGHT", -2, 0)
		eat:Show()
	end
end
TackleBox.DockEat = DockEat

UndockEat = function()
	local eat = window and window.food and window.food.eat
	if eat then
		eat:Hide()
		eat:ClearAllPoints()
		eat:SetParent(UIParent)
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
