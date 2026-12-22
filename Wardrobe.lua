-- OneCast's fishing wardrobe: choose what you wear to fish. On the left, what the outfit does for your
-- Fishing where you are, and the four slots that have fishing gear: the pole, head, hands and feet. On the
-- right your character wearing it, over the slots that only change how you look. Each slot is automatic
-- (the bag's biggest Fishing bonus, if it beats what you wear), an item you pick, or left as you wear it;
-- the pole is Gear.BestPole's. The outfit goes on with the pole (Wear fishing gear with the pole) and
-- comes off with your weapons.
--
-- Slots that will change glow. Click a slot to choose, right-click for Automatic again,
-- Shift-click to link it. Drag the model to turn it, the wheel zooms, a double-click resets it,
-- and the button over it compares the outfit with what you wear now.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Wardrobe = {}
ns.Wardrobe = Wardrobe

local WIDTH = ns.UI.PAGE_WIDTH
local EDGE, GAP = 10, 8
local HEIGHT = ns.UI.PAGE_HEIGHT - 60 - 28 -- inside the page
local LEFT = 330                           -- the left column, as wide as a stats page
local HEADER = 28                          -- a section header and the room under it
local ROW, ICON = 60, 42                   -- a fishing slot's row and its icon
local STRIP = 40                           -- the other slots' icons
local BOTTOM = HEIGHT - 10 - STRIP - HEADER -- where the options and the other slots start
local ZOOM_MIN, ZOOM_MAX, ZOOM_STEP = 0.55, 1.5, 0.08
local GOOD, GREY, GOLD, RED = "|cff20ff20", "|cff9d9d9d", "|cffffd100", "|cffff2020"
local SEP = "  \194\183  "
-- The slots with fishing gear of their own, under the pole; the rest only change how you look.
local FISHING_SLOTS = { [1] = true, [10] = true, [8] = true }

local frame

local function ItemName(link)
	return link and (C_Item.GetItemInfo(link) or link:match("%[(.-)%]")) or nil
end

local function Icon(id, size)
	local icon = id and C_Item.GetItemIconByID(id)
	return icon and string.format("|T%s:%d:%d:0:0:64:64:5:59:5:59|t ", icon, size or 14, size or 14) or ""
end

-- What a slot will have on while you fish, and why: { link, id, bonus, how, worn, changes }.
-- how: "auto", "chosen", "kept", "missing" (chosen but not in your bags) or "none".
local function Plan(invSlot)
	local G = ns.Gear
	local choice = G.Choice(invSlot)
	local candidates = G.Candidates(invSlot)
	local worn
	for _, c in ipairs(candidates) do
		if c.worn then
			worn = c
		end
	end
	local plan
	if choice == "keep" then
		plan = { link = worn and worn.link, bonus = worn and worn.bonus or 0, how = "kept" }
	elseif type(choice) == "number" then
		for _, c in ipairs(candidates) do
			if c.id == choice then
				plan = { link = c.link, bonus = c.bonus, how = "chosen" }
			end
		end
		if not plan then
			local _, link = C_Item.GetItemInfo(choice)
			plan = { link = link, id = choice, bonus = 0, how = "missing" }
		end
	elseif worn and ns.Lure and ns.Lure.KeepsWorn and ns.Lure.KeepsWorn(worn.id) then
		plan = { link = worn.link, bonus = worn.bonus, how = "auto" } -- it's the lure you fish with
	else
		local best = candidates[1]
		if best and best.bonus > 0 and (not worn or best.bonus > worn.bonus) then
			plan = { link = best.link, bonus = best.bonus, how = "auto" }
		else
			plan = { link = worn and worn.link, bonus = worn and worn.bonus or 0, how = worn and "auto" or "none" }
		end
	end
	plan.worn = worn
	plan.options = #candidates
	local planID = plan.id or (plan.link and C_Item.GetItemInfoInstant(plan.link))
	plan.changes = plan.how ~= "missing" and planID ~= nil and planID ~= (worn and worn.id)
	return plan
end

local function PolePlan()
	local G = ns.Gear
	local chosen = OneCastCharDB and OneCastCharDB.outfitPole
	local poles = G.Poles()
	local held
	for _, p in ipairs(poles) do
		if p.worn then
			held = p
		end
	end
	local plan
	if chosen then
		for _, p in ipairs(poles) do
			if p.id == chosen then
				plan = { link = p.link, bonus = p.bonus or 0, how = "chosen" }
			end
		end
	end
	if not plan then
		local best = G.BestPole() -- also when your pick isn't in your bags: `lost`
		plan = { link = best and best.link, bonus = best and best.bonus or 0, how = best and "auto" or "none", lost = chosen }
	end
	plan.worn = held
	plan.options = #poles
	local planID = plan.id or (plan.link and C_Item.GetItemInfoInstant(plan.link))
	plan.changes = plan.how ~= "missing" and planID ~= nil and planID ~= (held and held.id)
	return plan
end

-- What's worth saying of a slot, in a few words: nothing for one that's simply automatic.
local function StateText(plan)
	if plan.how == "missing" then
		return RED .. L["not in your bags"] .. "|r"
	end
	if plan.lost then
		return RED .. L["your pick isn't in your bags"] .. "|r"
	end
	local pick = plan.how == "chosen" and L["your pick"] or plan.how == "kept" and L["kept as it is"] or nil
	if plan.changes then
		return (pick and "|cffffffff" .. pick .. "|r" .. SEP or "") .. GOOD .. L["goes on"] .. "|r"
	end
	return pick and "|cffffffff" .. pick .. "|r"
end

local function Mark(on, text)
	return (on and (GOLD .. "> |r") or "   ") .. text
end

-- The menu for a slot: automatic, as worn, or any item that fits it.
local function SlotMenu(info)
	local G = ns.Gear
	local entries = {}
	local choice = G.Choice(info.slot)
	entries[#entries + 1] = { Mark(choice == nil, L["Automatic: the best Fishing bonus"]), function()
		G.SetChoice(info.slot, nil)
		Wardrobe.Refresh()
	end }
	entries[#entries + 1] = { Mark(choice == "keep", L["Keep what you're wearing"]), function()
		G.SetChoice(info.slot, "keep")
		Wardrobe.Refresh()
	end }
	for i, c in ipairs(G.Candidates(info.slot)) do
		if i > 12 then
			break
		end
		local text = Icon(c.id) .. (ItemName(c.link) or "?")
			.. (c.bonus > 0 and (GOOD .. "  +" .. c.bonus .. "|r") or "") .. (c.worn and (GREY .. L["  (worn)|r"]) or "")
		entries[#entries + 1] = { Mark(choice == c.id, text), function()
			G.SetChoice(info.slot, c.id)
			Wardrobe.Refresh()
		end }
	end
	ns.UI.ShowMenu(ns.Gear.SlotName(info.name), entries)
end

local function PoleMenu()
	local G = ns.Gear
	local chosen = OneCastCharDB and OneCastCharDB.outfitPole
	local entries = {}
	entries[#entries + 1] = { Mark(not chosen, L["Automatic: the best in your bags"]), function()
		OneCastCharDB.outfitPole = nil
		Wardrobe.Refresh()
	end }
	for _, p in ipairs(G.Poles()) do
		local text = Icon(p.id) .. (ItemName(p.link) or "?")
			.. ((p.bonus or 0) > 0 and (GOOD .. "  +" .. p.bonus .. "|r") or "")
			.. (p.worn and (GREY .. L["  (in your hand)|r"]) or "")
		entries[#entries + 1] = { Mark(chosen == p.id, text), function()
			OneCastCharDB.outfitPole = p.id
			Wardrobe.Refresh()
		end }
	end
	ns.UI.ShowMenu(L["Fishing pole"], entries)
end

local function ResetSlot(info)
	if info.pole then
		OneCastCharDB.outfitPole = nil
	else
		ns.Gear.SetChoice(info.slot, nil)
	end
	Wardrobe.Refresh()
end

-- What every slot does, a row or an icon alone: click, right-click, Shift-click and its tooltip.
local function AddSlotScripts(b, anchor)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnClick", function(self, button)
		if IsModifiedClick and IsModifiedClick("CHATLINK") and self.link then
			if ns.InsertChatLink then
				ns.InsertChatLink(self.link)
			end
			return
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if button == "RightButton" then
			ResetSlot(self.info)
		elseif self.info.pole then
			PoleMenu()
		else
			SlotMenu(self.info)
		end
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, anchor)
		if self.link then
			GameTooltip:SetHyperlink(self.link)
		else
			GameTooltip:SetText(ns.Gear.SlotName(self.info.name))
		end
		local plan = self.plan
		if plan then
			GameTooltip:AddLine(" ")
			GameTooltip:AddDoubleLine(L["While you fish"], (ItemName(plan.link) or L["nothing"])
				.. ((plan.bonus or 0) > 0 and (GOOD .. " +" .. plan.bonus .. "|r") or ""), 1, 0.82, 0, 1, 1, 1)
			local worn = plan.worn
			if plan.changes then
				GameTooltip:AddDoubleLine(L["You wear now"], (worn and ItemName(worn.link) or L["nothing"])
					.. (worn and (worn.bonus or 0) > 0 and (GOOD .. " +" .. worn.bonus .. "|r") or ""), 1, 0.82, 0, 1, 1, 1)
			end
			if plan.how == "missing" then
				GameTooltip:AddLine(L["Your pick isn't in your bags, so this slot stays as it is."], 1, 0.4, 0.4, true)
			elseif plan.lost then
				GameTooltip:AddLine(L["The pole you picked isn't in your bags, so the best one you have goes on."], 1, 0.4, 0.4, true)
			end
		end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(string.format(L["Click: choose (%d to pick from)"], plan and plan.options or 0), 0.6, 0.8, 1)
		if plan and (plan.how == "chosen" or plan.how == "kept" or plan.how == "missing" or plan.lost) then
			GameTooltip:AddLine(L["Right-click: back to Automatic"], 0.6, 0.8, 1)
		end
		if self.link then
			GameTooltip:AddLine(L["Shift-click: link it in chat"], 0.6, 0.8, 1)
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
end

-- A slot's icon: its item's quality round it, and a soft glow when it will change with the outfit.
local function AddSlotIcon(b, size)
	b.well = b:CreateTexture(nil, "BACKGROUND", nil, 1)
	b.well:SetSize(size, size)
	b.well:SetColorTexture(0, 0, 0, 0.5)
	b.icon = ns.UI.Icon(b, size - 4)
	b.icon:SetPoint("CENTER", b.well)
	b.border = b:CreateTexture(nil, "OVERLAY")
	b.border:SetAllPoints(b.well)
	b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
	b.glow = b:CreateTexture(nil, "OVERLAY", nil, 1)
	b.glow:SetPoint("CENTER", b.well)
	b.glow:SetSize(size * 1.8, size * 1.8)
	b.glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	b.glow:SetBlendMode("ADD")
	b.glow:SetVertexColor(0.3, 1, 0.4, 0.8)
	b.glow:Hide()
end

-- A fishing slot, across the left column: its icon, the item over the slot's name, and its Fishing.
local function SlotRow(parent, info, index, y)
	local b = CreateFrame("Button", nil, parent)
	b.info = info
	b:SetPoint("TOPLEFT", EDGE, y)
	b:SetPoint("TOPRIGHT", -EDGE, y)
	b:SetHeight(ROW)
	ns.UI.RowBackground(b, index)
	b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	AddSlotIcon(b, ICON)
	b.well:SetPoint("LEFT", 8, 0)
	b.bonus = ns.UI.Text(b, "GameFontNormalLarge")
	b.bonus:SetPoint("RIGHT", -10, 0)
	b.bonus:SetWidth(44)
	b.bonus:SetJustifyH("RIGHT")
	b.item = ns.UI.Text(b, "GameFontHighlight")
	b.item:SetPoint("BOTTOMLEFT", b.well, "RIGHT", 10, 1)
	b.item:SetPoint("RIGHT", b.bonus, "LEFT", -4, 0)
	b.item:SetWordWrap(false)
	b.name = ns.UI.Text(b)
	b.name:SetPoint("TOPLEFT", b.well, "RIGHT", 10, -3)
	b.name:SetPoint("RIGHT", b.bonus, "LEFT", -4, 0)
	b.name:SetWordWrap(false)
	b.name:SetTextColor(0.72, 0.66, 0.55)
	AddSlotScripts(b, "ANCHOR_RIGHT")
	return b
end

-- Any other slot, under your character: its icon alone, the rest in its tooltip.
local function SlotIcon(parent, info, x, y)
	local b = CreateFrame("Button", nil, parent)
	b.info = info
	b:SetSize(STRIP, STRIP)
	b:SetPoint("TOPLEFT", x, y)
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	AddSlotIcon(b, STRIP)
	b.well:SetPoint("CENTER")
	b.bonus = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightOutline")
	b.bonus:SetPoint("BOTTOMRIGHT", -2, 2)
	AddSlotScripts(b, "ANCHOR_TOP")
	return b
end

local function Paint(b, plan)
	b.plan = plan
	b.link = plan.link
	local id = plan.id or (plan.link and C_Item.GetItemInfoInstant(plan.link))
	local icon = id and C_Item.GetItemIconByID(id)
	b.icon:SetTexture(icon or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
	b.icon:SetDesaturated(plan.how == "missing")
	b.icon:SetAlpha(icon and 1 or 0.5)
	local quality = id and C_Item.GetItemQualityByID(id)
	local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	if plan.how == "missing" then
		b.border:SetVertexColor(1, 0.2, 0.2)
	elseif color then
		b.border:SetVertexColor(color.r, color.g, color.b)
	end
	b.border:SetShown(plan.how == "missing" or color ~= nil)
	b.glow:SetShown(plan.changes and true or false)
	b.bonus:SetText((plan.bonus or 0) > 0 and (GOOD .. "+" .. plan.bonus .. "|r") or "")
	if b.item then
		local name = ItemName(plan.link)
		b.item:SetText(name and ((color and color.hex or "|cffffffff") .. name .. "|r") or (GREY .. L["Nothing yet"] .. "|r"))
		local state = StateText(plan)
		b.name:SetText(ns.Gear.SlotName(b.info.name) .. (state and SEP .. state or ""))
	end
end

-- The model's view: kept across refreshes, so a bag change doesn't spin it back.
local function ApplyView(model)
	if model.SetFacing then
		model:SetFacing(model.facingNow or 0)
	end
	if model.SetCamDistanceScale then
		model:SetCamDistanceScale(model.zoom or 1)
	end
end

-- Whether the outfit matters where you are: in a few words, and in full for the tooltip. Lures are left
-- out of it, as they run out and the outfit doesn't.
local function ZoneText(zone, without, with)
	local needed = ns.Plan.Needed(zone)
	if not (needed and with) then
		return GREY .. L["not known yet"] .. "|r", L["OneCast doesn't know how much Fishing this zone needs yet."]
	end
	local tip = string.format(L["It needs %d Fishing. Without a lure you have %d in your own gear and %d in this outfit."],
		needed, without, with)
	if without >= needed then
		return GOOD .. L["enough Fishing without it"] .. "|r", tip
	elseif with >= needed then
		return "|cffffffff" .. string.format(L["%d short, the outfit covers it"], needed - without) .. "|r", tip
	end
	return RED .. string.format(L["%d short, even with it"], needed - with) .. "|r", tip
end

local function RefreshSummary(outfit, worn, changes, chosenMissing)
	local f = frame
	local rank, modifier, _
	if ns.Stats and ns.Stats.FishingSkill then
		rank, _, modifier = ns.Stats.FishingSkill()
	end
	local now = rank and rank + (modifier or 0)
	local with = now and now + outfit - worn
	f.tiles[1].value:SetText(now or "-")
	f.tiles[2].value:SetText(with and (with > now and GOOD .. with .. "|r" or with) or "+" .. outfit)
	f.tiles[3].value:SetText(changes)
	local zone = ns.Stats.CurrentZone()
	local lure = now and ns.Lure.IsActive() and ns.Lure.Shown()
	local own = lure and lure.bonus or 0
	local text, tip = ZoneText(zone, now and now - worn - own, with and with - own)
	f.zone.label:SetText(zone or L["Here"])
	f.zone.value:SetText(text)
	f.zone.extra = { tip = function(tooltip)
		tooltip:SetText(zone or L["Here"], 1, 0.82, 0)
		tooltip:AddLine(tip, 1, 1, 1, true)
	end }

	local locked, saved = ns.Gear.Locked(), ns.Gear.HasSaved() and true or false
	local both = saved and changes > 0
	f.wear:SetShown(changes > 0 or not saved)
	f.wear:SetEnabled(not locked and changes > 0)
	f.off:SetShown(saved and not both)
	f.off:SetEnabled(not locked)
	f.offToo:SetShown(both)
	f.offToo:SetEnabled(not locked)
	local width = LEFT - 2 * EDGE
	for _, b in ipairs({ f.wear, f.off }) do
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", EDGE, f.buttonTop)
		b:SetSize(both and width - 106 or width, 24)
	end
	f.offToo:ClearAllPoints()
	f.offToo:SetPoint("TOPRIGHT", -EDGE, f.buttonTop)

	local note
	if locked then
		note = L["Not in combat: gear can't change until it ends."]
	elseif chosenMissing then
		note = RED .. L["A piece you picked isn't in your bags: that slot stays as it is.|r"]
	elseif outfit == 0 then
		note = L["No gear with a Fishing bonus yet. The Gear guide says what to get first."]
	elseif changes == 0 then
		note = L["You're wearing all of it already."]
	elseif not ns.HasFishingPole() and ns.db.autoEquip and ns.db.fishingOutfit then
		note = L["Or press your cast key: it goes on with the pole."]
	elseif not ns.HasFishingPole() and ns.db.autoEquip then
		note = L["The cast key only puts the pole on, unless you tick the option below."]
	end
	f.note:SetText(note or "")
end

local function CreateWindow()
	local UI = ns.UI
	local f, inset = UI.CreatePage("OneCastWardrobeFrame", L["Fishing wardrobe"],
		C_Item.GetItemIconByID(19972) or "Interface\\Icons\\INV_Helmet_31")

	-- Two tabs: the outfit you fish in, and every piece of fishing gear there is.
	local outfit = CreateFrame("Frame", nil, inset)
	outfit:SetAllPoints()
	f.outfit = outfit
	f.catalog = ns.Journey.GearView(inset)
	f.catalog:Hide()
	f.Tabs, f.tab = {}, "outfit"
	for i, tab in ipairs({ { "outfit", L["Outfit"] }, { "gear", L["Gear guide"] } }) do
		local b = UI.TryCreate("Button", "OneCastWardrobeFrameTab" .. i, f, "PanelTopTabButtonTemplate")
			or CreateFrame("Button", "OneCastWardrobeFrameTab" .. i, f, "UIPanelButtonTemplate")
		ns.Theme.Register(b, "button")
		b:SetID(i)
		b:SetText(tab[2])
		b:SetWidth(i == 1 and 90 or 110)
		if i == 1 then
			b:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 62, 0)
		else
			b:SetPoint("LEFT", f.Tabs[i - 1], "RIGHT", 2, 0)
		end
		b:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
			f.tab = tab[1]
			Wardrobe.Refresh()
		end)
		f.Tabs[i] = b
	end
	if PanelTemplates_SetNumTabs then
		PanelTemplates_SetNumTabs(f, #f.Tabs)
	end

	-- What the outfit does for you: your Fishing now and with it, and whether that matters where you are.
	local left = CreateFrame("Frame", nil, outfit)
	left:SetPoint("TOPLEFT")
	left:SetPoint("BOTTOMLEFT")
	left:SetWidth(LEFT)
	local y = -GAP
	UI.SectionHeader(left, y).text:SetText(L["What it brings you"])
	y = y - HEADER
	f.tiles = {}
	for i, caption in ipairs({ L["Fishing now"], L["with the outfit"], L["to put on"] }) do
		f.tiles[i] = UI.StatTile(left, i, y)
		f.tiles[i].caption:SetText(caption)
	end
	f.tiles[1].tooltip = L["Your Fishing right now, with everything that adds to it."]
	f.tiles[2].tooltip = L["Your Fishing with this pole and outfit on, and the lure and food you have on now."]
	f.tiles[3].tooltip = L["How many pieces change when the outfit goes on. They glow below."]
	y = y - 44 - 4
	f.zone = UI.StatRow(left, 1, y)
	f.zone:SetHeight(22)
	y = y - 22 - GAP

	-- The one button: the outfit on, or your own gear back. With some of it on and more to come, both.
	local function GearButton(b, title, text)
		b:SetText(title)
		b:SetMotionScriptsWhileDisabled(true)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(title)
			GameTooltip:AddLine(text, 1, 1, 1, true)
			if ns.Gear.Locked() then
				GameTooltip:AddLine(L["Not in combat: gear can't change until it ends."], 1, 0.4, 0.4, true)
			end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", GameTooltip_Hide)
		return b
	end
	f.buttonTop = y
	local onTip = L["Put your pole and this outfit on, without casting. Your weapons and what you wore come back with Take it off, or after fishing."]
	local offTip = L["Put your weapons and what you wore back on."]
	f.wear = GearButton(CreateFrame("Button", nil, left, "UIPanelButtonTemplate"), L["Wear it now"], onTip)
	f.off = GearButton(CreateFrame("Button", nil, left, "UIPanelButtonTemplate"), L["Take it off"], offTip)
	f.offToo = GearButton(UI.GoldButton(left, 100, 24), L["Take it off"], offTip)
	f.wear:SetScript("OnClick", function()
		ns.Gear.WearNow()
	end)
	local function TakeOff()
		if not ns.Gear.Restore() then
			ns.Print(L["nothing to take off: your weapons are already on."])
		end
	end
	f.off:SetScript("OnClick", TakeOff)
	f.offToo:SetScript("OnClick", TakeOff)
	y = y - 24 - 6
	f.note = UI.Text(left)
	f.note:SetPoint("TOPLEFT", EDGE + 4, y)
	f.note:SetPoint("RIGHT", -EDGE - 4, 0)
	f.note:SetTextColor(0.72, 0.66, 0.55)
	f.note:SetWordWrap(true)
	y = y - 30 - 6

	-- The slots with fishing gear, large; starting over at the header's right.
	local header = UI.SectionHeader(left, y)
	header.text:SetText(L["Fishing gear"])
	f.reset = UI.HeaderButton(header)
	f.reset:SetPoint("RIGHT", -4, 0)
	f.reset:SetLabel(nil, L["Reset choices"])
	f.reset:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if OneCastCharDB then
			OneCastCharDB.outfit, OneCastCharDB.outfitPole = nil, nil
		end
		ns.Print(L["wardrobe reset: every slot and the pole are automatic again."])
		Wardrobe.Refresh()
	end)
	f.reset:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Reset choices"])
		GameTooltip:AddLine(L["Every slot and the pole back to Automatic: the best Fishing bonus in your bags."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.reset:SetScript("OnLeave", GameTooltip_Hide)
	y = y - HEADER
	f.pole = SlotRow(left, { name = L["Fishing pole"], pole = true }, 1, y)
	f.slots = {}
	local others = {}
	for _, info in ipairs(ns.Gear.WARDROBE_SLOTS) do
		if FISHING_SLOTS[info.slot] then
			y = y - ROW
			f.slots[#f.slots + 1] = SlotRow(left, info, #f.slots + 2, y)
		else
			others[#others + 1] = info
		end
	end

	-- The option, set once and left, at the bottom.
	UI.SectionHeader(left, -BOTTOM).text:SetText(L["Options"])
	local line = CreateFrame("Frame", nil, left)
	line:SetPoint("TOPLEFT", EDGE, -BOTTOM - HEADER)
	line:SetPoint("TOPRIGHT", -EDGE, -BOTTOM - HEADER)
	line:SetHeight(22)
	UI.RowBackground(line, 1)
	f.auto = CreateFrame("CheckButton", nil, line, "UICheckButtonTemplate")
	f.auto:SetSize(22, 22)
	f.auto:SetPoint("LEFT", 2, 0)
	f.auto.label = UI.Text(line, "OneCastFontNormalSmall")
	f.auto.label:SetPoint("LEFT", f.auto, "RIGHT", 4, 0)
	f.auto.label:SetText(L["Wear it with the cast key"])
	f.auto:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		local setting = ns.optionSettings and ns.optionSettings.fishingOutfit
		if setting then
			setting:SetValue(self:GetChecked() and true or false)
		else
			ns.db.fishingOutfit = self:GetChecked() and true or false
		end
		Wardrobe.Refresh()
	end)
	f.auto:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L["Wear it with the cast key"])
		GameTooltip:AddLine(L["When the cast key puts your fishing pole on, the outfit goes on with it. Both come off together. With this off, only the pole does."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.auto:SetScript("OnLeave", GameTooltip_Hide)

	-- The other slots, under your character.
	local right = CreateFrame("Frame", nil, outfit)
	right:SetPoint("TOPLEFT", LEFT, 0)
	right:SetPoint("BOTTOMRIGHT")
	local rightWidth = WIDTH - 10 - LEFT
	UI.SectionHeader(right, -BOTTOM).text:SetText(L["Everything else you wear"])
	local step = math.floor((rightWidth - 2 * EDGE - STRIP) / math.max(1, #others - 1))
	for i, info in ipairs(others) do
		f.slots[#f.slots + 1] = SlotIcon(right, info, EDGE + (i - 1) * step, -BOTTOM - HEADER)
	end
	local modelWidth, modelHeight = rightWidth - 2 * EDGE, BOTTOM - 2 * GAP

	-- You, wearing it. Drag to turn, the wheel zooms, double-click resets: said in its tooltip.
	local model = CreateFrame("DressUpModel", nil, right)
	model:SetPoint("TOPLEFT", EDGE, -GAP)
	model:SetSize(modelWidth, modelHeight)
	model:EnableMouse(true)
	model:EnableMouseWheel(true)
	model.zoom, model.facingNow = 1, 0
	local floor = model:CreateTexture(nil, "BACKGROUND")
	floor:SetPoint("BOTTOM", 0, -6)
	floor:SetSize(modelWidth * 0.7, 40)
	floor:SetTexture("Interface\\Buttons\\WHITE8x8")
	if floor.SetGradient and CreateColor then
		floor:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.45), CreateColor(0, 0, 0, 0))
	else
		floor:SetVertexColor(0, 0, 0, 0.3)
	end
	-- Turned and zoomed with the mouse: nothing for a controller to stop on.
	if ns.Controller then
		ns.Controller.NoStop(model)
	end
	model:SetScript("OnMouseDown", function(self, button)
		if button == "LeftButton" then
			GameTooltip:Hide()
			self.turning = GetCursorPosition()
			self.facing = self:GetFacing() or 0
		end
	end)
	-- A model has no OnDoubleClick (only buttons do): two clicks close together reset the view.
	model:SetScript("OnMouseUp", function(self, button)
		self.turning = nil
		if button ~= "LeftButton" then
			return
		end
		local now = GetTime()
		if self.lastClick and now - self.lastClick < 0.35 then
			self.lastClick = nil
			self.zoom, self.facingNow = 1, 0
			ApplyView(self)
		else
			self.lastClick = now
		end
	end)
	model:SetScript("OnUpdate", function(self)
		if self.turning then
			local x = GetCursorPosition()
			self.facingNow = self.facing + (x - self.turning) / 80
			self:SetFacing(self.facingNow)
		end
	end)
	model:SetScript("OnMouseWheel", function(self, delta)
		self.zoom = math.max(ZOOM_MIN, math.min(ZOOM_MAX, (self.zoom or 1) - delta * ZOOM_STEP))
		ApplyView(self)
	end)
	f.model = model
	model:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT", -200, 60)
		GameTooltip:SetText(L["Your character"], 1, 0.82, 0)
		GameTooltip:AddLine(L["Drag to turn  ·  wheel to zoom\ndouble-click to reset"], 0.6, 0.8, 1)
		GameTooltip:Show()
	end)
	model:SetScript("OnLeave", GameTooltip_Hide)

	-- At the model's head: the outfit, or what you wear now.
	f.compare = UI.GoldButton(right, 170, 22)
	f.compare:SetPoint("TOP", model, "TOP", 0, 0)
	f.compare:SetFrameLevel(model:GetFrameLevel() + 2)
	f.compare:SetScript("OnClick", function()
		f.showWorn = not f.showWorn
		Wardrobe.Refresh()
	end)
	f.compare:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(f.showWorn and L["Showing what you wear now"] or L["Showing your fishing outfit"])
		GameTooltip:AddLine(L["Click to switch, to compare the two."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.compare:SetScript("OnLeave", GameTooltip_Hide)

	-- The bottom bar's Options button, as on the stats window.
	local options = UI.IconButton(f, "Options", L["Options"], function()
		ns.Hub.ShowOptions()
	end)
	options:SetPoint("BOTTOMRIGHT", -22, 3)

	f:SetScript("OnShow", function()
		f.showWorn = false
		Wardrobe.Refresh()
	end)
	-- Another zone, or fishing food: the numbers only, since dressing the model again would make it blink.
	local numbers = CreateFrame("Frame", nil, f)
	numbers:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	numbers:RegisterUnitEvent("UNIT_AURA", "player")
	numbers:SetScript("OnEvent", function()
		if f:IsShown() and f.tab == "outfit" and f.sums then
			RefreshSummary(unpack(f.sums))
		end
	end)
	local events = CreateFrame("Frame", nil, f)
	events:RegisterEvent("BAG_UPDATE_DELAYED")
	events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
	events:RegisterEvent("PLAYER_REGEN_DISABLED")
	events:RegisterEvent("PLAYER_REGEN_ENABLED")
	-- A swap or a loot fires these in bursts: one refresh for the lot, a moment later.
	local pending = false
	events:SetScript("OnEvent", function()
		if f:IsShown() and not pending then
			pending = true
			C_Timer.After(0.1, function()
				pending = false
				Wardrobe.Refresh()
			end)
		end
	end)
	f:Hide()
	ns.Hub.Attach("wardrobe", f)
	return f
end

function Wardrobe.Refresh()
	if not (frame and frame:IsShown()) then
		return
	end
	-- The tab: the outfit, or every piece of fishing gear.
	local gear = frame.tab == "gear"
	frame.outfit:SetShown(not gear)
	frame.catalog:SetShown(gear)
	if PanelTemplates_SetTab then
		PanelTemplates_SetTab(frame, gear and 2 or 1)
	end
	if gear then
		frame.catalog:Paint()
		return
	end
	local model = frame.model
	if model.SetUnit then
		model:SetUnit("player")
	end
	ApplyView(model)
	local outfit, worn, changes, chosenMissing = 0, 0, 0, false
	local function Add(b, plan)
		Paint(b, plan)
		-- A pick that isn't in your bags leaves the slot as it is.
		outfit = outfit + (plan.how == "missing" and plan.worn and plan.worn.bonus or plan.bonus or 0)
		worn = worn + (plan.worn and plan.worn.bonus or 0)
		changes = changes + (plan.changes and 1 or 0)
		chosenMissing = chosenMissing or plan.how == "missing"
		if not frame.showWorn and plan.link and plan.how ~= "missing" and model.TryOn then
			model:TryOn(plan.link)
		end
	end
	for _, b in ipairs(frame.slots) do
		Add(b, Plan(b.info.slot))
	end
	Add(frame.pole, PolePlan())
	frame.compare:SetText(frame.showWorn and L["What you wear now"] or L["Your fishing outfit"])
	frame.sums = { outfit, worn, changes, chosenMissing }
	RefreshSummary(outfit, worn, changes, chosenMissing)
	local any = OneCastCharDB and (OneCastCharDB.outfitPole or (OneCastCharDB.outfit and next(OneCastCharDB.outfit)))
	frame.reset:SetShown(any and true or false)
	frame.auto:SetChecked(ns.db and ns.db.fishingOutfit and true or false)
end

-- Open on every piece of fishing gear.
function Wardrobe.ShowGear()
	frame = frame or CreateWindow()
	frame.tab = "gear"
	frame:Show()
	Wardrobe.Refresh()
end

function Wardrobe.Show()
	frame = frame or CreateWindow()
	frame:Show()
end

-- Global for the "Fishing wardrobe" key binding.
function OneCast_ToggleWardrobe()
	if frame and frame:IsShown() then
		frame:Hide()
	else
		Wardrobe.Show()
	end
end
