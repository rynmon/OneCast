-- OneCast's setup: a few short steps the first time OneCast is installed, and any time again from
-- Options > General or /onecast setup. What OneCast does, then the settings that matter most
-- first: the cast key, a controller's buttons, a few about fishing, and the look.
--
-- Its rows are built from the same settings as the Options page (ns.OPTIONS, OPTION_CHOICES and
-- the setting objects), so a change here is the same change there, with the same words.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Setup = {}
ns.Setup = Setup

local MAX_SHOWN = 3 -- times it comes up by itself at login, unfinished, before it leaves you be
local WIDTH, HEIGHT = 600, 610
local EDGE = 22 -- the inset's margin
local ROW = 26
local INNER = WIDTH - 10 - 2 * EDGE -- a row's width
local GREY, WHITE = "|cff9d9d9d", "|cffffffff"

local frame -- the window, made the first time it's shown
local step = 1

-- Settings --------------------------------------------------------------------------------------
local function Setting(key)
	return ns.optionSettings and ns.optionSettings[key]
end

local function Value(key)
	local setting = Setting(key)
	if setting then
		return setting:GetValue()
	end
	return ns.db and ns.db[key]
end

-- The setup's rows, and the Options page's if it's open too, after a change in either.
local function RefreshAll()
	local options = _G.OneCastOptionsWindow
	if options and options:IsShown() and options.Refresh then
		options:Refresh() -- refreshes the setup too (Setup.Refresh)
	elseif frame and frame:IsShown() then
		frame:Refresh()
	end
end

local function SetValue(key, value)
	local setting = Setting(key)
	if setting then
		setting:SetValue(value)
	elseif ns.db then
		ns.db[key] = value
	end
	RefreshAll()
end

local function Tip(owner, title, text)
	owner:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(title, 1, 0.82, 0)
		if text and text ~= "" then
			GameTooltip:AddLine(text, 1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	owner:SetScript("OnLeave", GameTooltip_Hide)
end

local function ArrowButton(parent, which)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(22, 22)
	local base = "Interface\\Buttons\\UI-SpellbookIcon-" .. which .. "Page-"
	b:SetNormalTexture(base .. "Up")
	b:SetPushedTexture(base .. "Down")
	b:SetDisabledTexture(base .. "Disabled")
	b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	return b
end

-- Rows ------------------------------------------------------------------------------------------
-- Each row has Update (show the value now) and SetActive (greyed out while the setting it
-- belongs to is off), as on the Options page.
local function RowFrame(parent, index)
	local line = CreateFrame("Frame", nil, parent)
	line:SetSize(INNER, ROW)
	ns.UI.RowBackground(line, index)
	return line
end

-- A checkbox, its label ticking it too.
local function CheckRow(parent, index, opt)
	local line = RowFrame(parent, index)
	line.key = opt.key
	line:EnableMouse(true)
	local check = CreateFrame("CheckButton", nil, line, "UICheckButtonTemplate")
	check:SetSize(ROW, ROW)
	check:SetPoint("LEFT", 2, 0)
	local label = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	label:SetPoint("LEFT", ROW + 8, 0)
	label:SetPoint("RIGHT", -6, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	label:SetText(opt.label)
	check:SetScript("OnClick", function(self)
		PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		SetValue(opt.key, self:GetChecked() and true or false)
	end)
	Tip(check, opt.label, opt.tooltip)
	Tip(line, opt.label, opt.tooltip)
	line:SetScript("OnMouseUp", function(_, button)
		if button == "LeftButton" and check:IsEnabled() then
			check:SetChecked(not check:GetChecked())
			check:GetScript("OnClick")(check)
		end
	end)
	if ns.Controller then
		ns.Controller.NoStop(line) -- the box is the stop
	end
	function line.Update()
		check:SetChecked(Value(opt.key) and true or false)
	end
	function line.SetActive(_, on)
		check:SetEnabled(on)
		label:SetAlpha(on and 1 or 0.45)
	end
	return line
end

-- A setting with a value, or a range: the page arrows either side of it. The name steps it on
-- too (right-click back), and with a controller, left and right on the name change it.
local function ChoiceRow(parent, index, key, spec)
	local line = RowFrame(parent, index)
	line.key = key
	local nextButton = ArrowButton(line, "Next")
	nextButton:SetPoint("RIGHT", -2, 0)
	local value = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	value:SetPoint("RIGHT", nextButton, "LEFT", -2, 0)
	value:SetWidth(170)
	value:SetJustifyH("CENTER")
	value:SetWordWrap(false)
	local prevButton = ArrowButton(line, "Prev")
	prevButton:SetPoint("RIGHT", value, "LEFT", -2, 0)
	-- With a controller, the stop is a small square at the left, in line with the checkboxes:
	-- the game's cursor only goes up and down to what's above or below it.
	local name = CreateFrame("Button", nil, line)
	name:SetSize(ROW, ROW)
	name:SetPoint("LEFT", 2, 0)
	name:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	line:EnableMouse(true)
	local label = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	label:SetPoint("LEFT", ROW + 6, 0)
	label:SetPoint("RIGHT", prevButton, "LEFT", -6, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	label:SetText(spec.label)

	local function Show(v)
		if spec.list then
			for _, choice in ipairs(spec.list()) do
				if choice[1] == v then
					return choice[2]
				end
			end
			return tostring(v)
		end
		return spec.format and spec.format(v) or tostring(v)
	end
	local function Step(delta)
		local v = Value(key)
		if spec.list then
			local list = spec.list()
			if #list == 0 then
				return
			end
			local at = 1
			for i, choice in ipairs(list) do
				if choice[1] == v then
					at = i
				end
			end
			v = list[(at - 1 + delta) % #list + 1][1]
		else
			v = math.max(spec.min, math.min(spec.max, (tonumber(v) or spec.min) + delta * spec.step))
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		SetValue(key, v)
	end
	prevButton:SetScript("OnClick", function() Step(-1) end)
	nextButton:SetScript("OnClick", function() Step(1) end)
	name:SetScript("OnClick", function(_, button) Step(button == "RightButton" and -1 or 1) end)
	line:SetScript("OnMouseUp", function(_, button)
		if name:IsEnabled() and (button == "LeftButton" or button == "RightButton") then
			Step(button == "RightButton" and -1 or 1)
		end
	end)
	for _, b in ipairs({ line, name, prevButton, nextButton }) do
		Tip(b, spec.label, spec.tooltip)
	end
	local C = ns.Controller
	if C then
		name.padAdjust = true
		C.Adjust(name, function() Step(-1) end, function() Step(1) end)
		C.NoStop(line)
		C.NoStop(prevButton)
		C.NoStop(nextButton)
	end
	function line.Update()
		value:SetText(Show(Value(key)))
	end
	function line.SetActive(_, on)
		for _, b in ipairs({ name, prevButton, nextButton }) do
			b:SetEnabled(on)
		end
		label:SetAlpha(on and 1 or 0.45)
		value:SetAlpha(on and 1 or 0.45)
	end
	return line
end

-- A key chosen by pressing it (Onboarding's button): the cast key, or the one while the pole is on.
local function KeyRow(parent, index, title, tooltip, labels)
	local line = RowFrame(parent, index)
	line:EnableMouse(true)
	local label = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	label:SetPoint("LEFT", ROW + 8, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	label:SetText(title)
	local button = ns.Onboarding.CaptureButton(line, 220, ROW - 2, RefreshAll, labels)
	button:SetPoint("RIGHT", -2, 0)
	label:SetPoint("RIGHT", button, "LEFT", -6, 0)
	-- With a controller, the stop is a key at the left, in line with the other rows': A presses
	-- the button, X right-clicks it (clears the key while your pole is on).
	local stop = CreateFrame("Button", nil, line)
	stop:SetSize(ROW, ROW)
	stop:SetPoint("LEFT", 2, 0)
	stop:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local icon = stop:CreateTexture(nil, "ARTWORK")
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER")
	icon:SetTexture("Interface\\Icons\\INV_Misc_Key_03")
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	stop:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	stop:SetScript("OnClick", function(_, mouse)
		button:GetScript("OnClick")(button, mouse)
	end)
	Tip(line, title, tooltip)
	Tip(stop, title, tooltip)
	button:HookScript("OnEnter", line:GetScript("OnEnter"))
	button:HookScript("OnLeave", GameTooltip_Hide)
	if ns.Controller then
		ns.Controller.NoStop(line)
		ns.Controller.NoStop(button)
	end
	line.button = button
	function line.Update()
		button:Refresh()
	end
	function line.SetActive() end
	return line
end

local function OptionByKey(key)
	for _, opt in ipairs(ns.OPTIONS or {}) do
		if opt.key == key then
			return opt
		end
	end
end

-- Drawing ---------------------------------------------------------------------------------------
-- A round texture: masked to a circle, as the portraits are.
local function Round(parent, size, layer)
	local t = parent:CreateTexture(nil, layer or "ARTWORK")
	t:SetSize(size, size)
	local mask = parent:CreateMaskTexture()
	mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(t)
	t:AddMaskTexture(mask)
	return t
end

-- An icon in a gold ring.
local function RoundIcon(parent, size, icon)
	local ring = Round(parent, size + 4, "BORDER")
	ring:SetColorTexture(1, 0.82, 0, 0.85)
	local shade = Round(parent, size, "BORDER")
	shade:SetPoint("CENTER", ring)
	shade:SetColorTexture(0, 0, 0, 1)
	local picture = Round(parent, size, "ARTWORK")
	picture:SetPoint("CENTER", ring)
	picture:SetTexture(icon)
	return ring, picture
end

-- A gold line that fades out to the right.
local function Rule(parent, y)
	local rule = parent:CreateTexture(nil, "ARTWORK")
	rule:SetPoint("TOPLEFT", 0, y)
	rule:SetSize(INNER, 1)
	rule:SetColorTexture(1, 1, 1, 1)
	rule:SetGradient("HORIZONTAL", CreateColor(1, 0.82, 0, 0.7), CreateColor(1, 0.82, 0, 0))
	return rule
end

local function Text(parent, y, text, font, x, width)
	local s = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	s:SetPoint("TOPLEFT", x or 0, y)
	s:SetWidth(width or INNER)
	s:SetJustifyH("LEFT")
	s:SetSpacing(3)
	s:SetText(text)
	return s, y - (s:GetStringHeight() or 14)
end

-- A dark panel with a gold edge down its left.
local function Panel(parent)
	local p = CreateFrame("Frame", nil, parent)
	local bg = p:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0, 0, 0, 0.35)
	local edge = p:CreateTexture(nil, "BORDER")
	edge:SetPoint("TOPLEFT")
	edge:SetPoint("BOTTOMLEFT")
	edge:SetWidth(2)
	edge:SetColorTexture(1, 0.82, 0, 0.6)
	return p
end

-- A step's top: its icon in a ring, its heading, and a line or two on what it's for, over a rule.
local function Header(page, icon, heading, subtitle)
	local ring = RoundIcon(page, 44, icon)
	ring:SetPoint("TOPLEFT", 0, 0)
	local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	title:SetPoint("TOPLEFT", 62, -2)
	title:SetText(heading)
	local height = (title:GetStringHeight() or 24) + 2
	if subtitle then
		local s = Text(page, -height - 6, subtitle, "GameFontHighlight", 62, INNER - 62)
		s:SetTextColor(0.85, 0.85, 0.85)
		height = height + 6 + (s:GetStringHeight() or 14)
	end
	local y = -math.max(48, height) - 12
	Rule(page, y)
	return y - 14
end

-- A section's gold header, as on the Options page.
local function Section(page, y, name)
	local h = ns.UI.SectionHeader(page, y)
	h:ClearAllPoints()
	h:SetPoint("TOPLEFT", 0, y)
	h:SetWidth(INNER)
	h.text:SetText(L[name])
	return y - 24 - 2
end

-- What OneCast does: two cards a row, each an icon, a name and a line.
local function Features(page, y, list)
	local gap = 10
	local width = math.floor((INNER - gap) / 2)
	local cards = {}
	for i, f in ipairs(list) do
		local card = Panel(page)
		card:SetWidth(width)
		local ring = RoundIcon(card, 30, f[1])
		ring:SetPoint("TOPLEFT", 10, -10)
		local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		title:SetPoint("TOPLEFT", 54, -10)
		title:SetWidth(width - 62)
		title:SetJustifyH("LEFT")
		title:SetText(f[2])
		local text = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
		text:SetWidth(width - 62)
		text:SetJustifyH("LEFT")
		text:SetSpacing(2)
		text:SetTextColor(0.85, 0.85, 0.85)
		text:SetText(f[3])
		card.need = math.max(52, 10 + (title:GetStringHeight() or 14) + 4 + (text:GetStringHeight() or 24) + 10)
		cards[i] = card
	end
	for i = 1, #cards, 2 do
		local a, b = cards[i], cards[i + 1]
		local h = math.max(a.need, b and b.need or 0)
		a:SetPoint("TOPLEFT", 0, y)
		a:SetHeight(h)
		if b then
			b:SetPoint("TOPLEFT", width + gap, y)
			b:SetHeight(h)
		end
		y = y - h - gap
	end
	return y
end

local function LureIcon()
	return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(6533) or "Interface\\Icons\\INV_Misc_Orb_03"
end

-- A controller's button, as it'll fish: drawn, and what it does.
local function PadText()
	local C = ns.Controller
	if not (C and C.Glyph) then
		return ""
	end
	if not Value("padFishing") then
		return GREY .. L["No controller button fishes. Tick the box above to choose one."] .. "|r"
	end
	local button = Value("padButton") or "PAD1"
	local lines = { L["With your fishing pole on, "] .. C.Glyph(button, 24) .. L[" casts and reels. No key needed."] }
	local start = C.StartLabel and C.StartLabel(Value("padStart"))
	if start and start ~= L["Off"] then
		lines[#lines + 1] = L["No pole on? "] .. start .. L[" puts it on."]
	end
	return table.concat(lines, "\n")
end

local function PadName(button)
	for _, b in ipairs(ns.Controller and ns.Controller.BUTTONS or {}) do
		if b[1] == button then
			return b[2]
		end
	end
	return button
end

-- What's set, for the last step: { icon, name, value } a line, and whether there's a way to cast.
local function Summary()
	local lines = {}
	local key = ns.Onboarding.KeyText()
	lines[#lines + 1] = { "Interface\\Icons\\INV_Misc_Key_03", L["Cast and reel key"],
		key and (WHITE .. key .. "|r") or (GREY .. L["not bound"] .. "|r") }
	local pole = ns.Onboarding.PoleKeyText()
	if pole then
		lines[#lines + 1] = { "Interface\\Icons\\INV_Fishingpole_02", L["Key while your pole is on"], WHITE .. pole .. "|r" }
	end
	if Value("doubleClick") then
		lines[#lines + 1] = { "Interface\\Icons\\INV_Misc_Gear_01", L["Mouse"], L["Double right-click to cast"] }
	end
	local C = ns.Controller
	if C and C.Glyph and Value("padFishing") then
		local button = Value("padButton") or "PAD1"
		lines[#lines + 1] = { "Interface\\Icons\\INV_Misc_EngGizmos_17", L["Controller"],
			C.Glyph(button, 18) .. " " .. PadName(button) .. GREY .. L[" casts and reels with your pole on"] .. "|r" }
	end
	local theme = ns.Theme and ns.Theme.LIST and ns.Theme.LIST[Value("theme") or ""]
	if theme then
		lines[#lines + 1] = { "Interface\\Icons\\INV_Misc_Gem_Variety_01", L["Theme"], theme.label }
	end
	local canCast = key or pole or Value("doubleClick") or (C and Value("padFishing") and C.Active and C.Active())
	return lines, canCast
end

-- The steps -------------------------------------------------------------------------------------
-- Each: its icon, heading and subtitle, then `build(page, y)` for anything of its own, then its
-- rows: setting keys, and "#Name" for a section header over the ones after it.
-- l10n: keys (translated as they're shown)
local HEADINGS = { "Welcome to OneCast", "Your cast key", "Controller", "Fishing", "Make it yours", "You're all set" }
local NAMES = { "Welcome", "Cast key", "Controller", "Fishing", "Look", "Done" }
-- SECTIONS: the steps' section headers below, here so they go to translators.
local SECTIONS = { "Other ways to fish", "Fishing button", "Pole and gear", "Your lure", "While fishing", "Loot and bags",
	"Look", "General", "Alerts" }
-- l10n: end

local READY = "Interface\\RaidFrame\\ReadyCheck-Ready"

local STEPS = {
	{ icon = "Interface\\Icons\\Trade_Fishing",
		subtitle = function()
			return L["OneCast turns fishing into one key: press it to cast, and again when the bobber splashes to reel in. Along the way it:"]
		end,
		build = function(page, y)
			y = Features(page, y, {
				{ "Interface\\Icons\\INV_Fishingpole_02", L["Handles your pole"],
					L["Puts your fishing pole on when you cast, and your weapons back when you're done or a fight starts."] },
				{ LureIcon(), L["Keeps your lure on"], L["Applies the lure you choose with the cast key, from the tackle box."] },
				{ "Interface\\Icons\\INV_Misc_Spyglass_03", L["Helps you spot the bite"],
					L["Can mark your bobber and make its splash louder than everything else."] },
				{ "Interface\\Icons\\INV_Misc_Book_09", L["Remembers what you catch"],
					L["Stats for each session, a collection of every catch and a fisherman's journey."] },
			})
			local _
			_, y = Text(page, y - 2, GREY .. L["This takes a minute, and everything here can be changed later in Options."] .. "|r",
				"GameFontHighlightSmall")
			return y - 12
		end,
		rows = { "language" } },
	{ icon = "Interface\\Icons\\INV_Misc_Key_03",
		subtitle = function()
			return L["Press it to cast. When the bobber splashes, press it again to reel in. "]
		end,
		build = function(page, y)
			local holder = Panel(page)
			holder:SetPoint("TOPLEFT", 0, y)
			holder:SetSize(INNER, 96)
			local big = ns.Onboarding.CaptureButton(holder, 340, 44, RefreshAll, {
				unbound = L["Click, then press a key"],
				bound = function(text) return L["Your key: "] .. WHITE .. text .. "|r  " .. GREY .. L["(change)|r"] end,
			})
			big:SetPoint("TOP", 0, -14)
			big:SetNormalFontObject("GameFontNormalLarge")
			big:SetHighlightFontObject("GameFontHighlightLarge")
			page.capture = big
			local hint = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			hint:SetPoint("TOP", big, "BOTTOM", 0, -10)
			hint:SetTextColor(0.62, 0.62, 0.62)
			hint:SetText(L["A Shift, Ctrl or Alt combination or a side mouse button works too."])
			return y - 96 - 16
		end,
		rows = { "#Other ways to fish", "poleKey", "doubleClick" } },
	{ icon = "Interface\\Icons\\INV_Misc_EngGizmos_17",
		subtitle = function()
			local text = L["Playing with a controller? Choose the button that fishes while your pole is on: "]
				.. L["it's Jump again once your weapons are back. No controller? Skip this step."]
			local C = ns.Controller
			if C and C.Active and C.Active() then
				text = text .. "\n|T" .. READY .. ":14|t |cff20ff20" .. L["Controller found."] .. "|r"
			end
			return text
		end,
		rows = { "#Fishing button", "padFishing", "padButton", "padStart", "padWindow" },
		after = function(page, y)
			local panel = Panel(page)
			panel:SetPoint("TOPLEFT", 0, y - 14)
			panel:SetSize(INNER, 60)
			local s = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			s:SetPoint("LEFT", 14, 0)
			s:SetPoint("RIGHT", -14, 0)
			s:SetJustifyH("LEFT")
			s:SetSpacing(6)
			page.padText = s
		end },
	{ icon = "Interface\\Icons\\INV_Fishingpole_02",
		subtitle = function()
			return L["The settings most people change. Hover any of them for what it does."]
		end,
		rows = { "#Pole and gear", "autoEquip", "restoreDelay", "restoreOnCombat",
			"#Your lure", "lureChoice", "autoLure",
			"#While fishing", "bobberMarker", "bobberStyle", "beamColor", "soundBoost",
			"#Loot and bags", "junkMode" } },
	{ icon = "Interface\\Icons\\INV_Misc_Gem_Variety_01",
		subtitle = function()
			return L["Pick a theme for OneCast's windows (this window changes as you go), and how OneCast tells you about a good catch."]
		end,
		rows = { "#Look", "theme", "themeEffects", "#General", "statsScale", "minimapButton",
			"#Alerts", "alert", "alertStyle", "newCatchStyle", "newCatchCardTry", "skillToast", "skillToastStyle" } },
	{ icon = READY,
		subtitle = function()
			return L["Here's how you'll fish:"]
		end,
		build = function(page, y)
			local panel = Panel(page)
			panel:SetPoint("TOPLEFT", 0, y)
			panel:SetWidth(INNER)
			page.summary = panel
			panel.lines = {}
			for i = 1, 5 do
				local line = CreateFrame("Frame", nil, panel)
				line:SetHeight(30)
				line:SetPoint("TOPLEFT", 2, -6 - (i - 1) * 30)
				line:SetPoint("RIGHT", -2, 0)
				ns.UI.RowBackground(line, i)
				line.icon = line:CreateTexture(nil, "ARTWORK")
				line.icon:SetSize(22, 22)
				line.icon:SetPoint("LEFT", 12, 0)
				line.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				line.name = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
				line.name:SetPoint("LEFT", 44, 0)
				line.name:SetWidth(170)
				line.name:SetJustifyH("LEFT")
				line.name:SetWordWrap(false)
				line.value = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
				line.value:SetPoint("LEFT", line.name, "RIGHT", 8, 0)
				line.value:SetPoint("RIGHT", -10, 0)
				line.value:SetJustifyH("LEFT")
				line.value:SetWordWrap(false)
				panel.lines[i] = line
			end
			local warning = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			warning:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -12)
			warning:SetWidth(INNER)
			warning:SetJustifyH("LEFT")
			warning:SetTextColor(1, 0.5, 0.25)
			warning:SetText(L["You have no way to cast yet: go Back to choose a key."])
			page.warning = warning
			local note = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			note:SetWidth(INNER)
			note:SetJustifyH("LEFT")
			note:SetTextColor(0.62, 0.62, 0.62)
			note:SetText(L["Run this setup again any time from Options > General, or with /onecast setup."])
			page.note = note
			local open = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
			open:SetSize(200, 26)
			open:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -12)
			open:SetText(L["Open OneCast's options"])
			open:SetScript("OnClick", function()
				Setup.Finish()
				ns.Hub.ShowOptions()
			end)
			return y
		end },
}

-- A row of buttons, { text, onClick } each, and its name.
local function ButtonsRow(parent, index, title, tooltip, buttons)
	local line = RowFrame(parent, index)
	line:EnableMouse(true)
	-- The buttons from the left, in line with the checkboxes: a controller's cursor only goes up
	-- and down to what's above or below it. The name after them, in grey.
	local made, left = {}, 2
	for i, spec in ipairs(buttons) do
		local b = CreateFrame("Button", nil, line, "UIPanelButtonTemplate")
		b:SetSize(100, ROW - 2)
		b:SetPoint("LEFT", left, 0)
		b:SetText(spec[1])
		b:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			spec[2]()
		end)
		Tip(b, title, tooltip)
		made[i] = b
		left = left + 100 + 6
	end
	local label = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	label:SetPoint("LEFT", made[#made], "RIGHT", 8, 0)
	label:SetPoint("RIGHT", -6, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	label:SetTextColor(0.75, 0.75, 0.75)
	label:SetText(title)
	Tip(line, title, tooltip)
	if ns.Controller then
		ns.Controller.NoStop(line)
	end
	function line.Update() end
	function line.SetActive(_, on)
		for _, b in ipairs(made) do
			b:SetEnabled(on)
		end
		label:SetAlpha(on and 1 or 0.45)
	end
	return line
end

-- Setup rows that aren't settings, and the setting each belongs to.
local ROW_PARENT = {}

local KEY_ROWS = {
	newCatchCardTry = function(page, index)
		return ButtonsRow(page, index, L["Try the card"],
			L["Preview shows a card the way a new catch will. Move lets you drag the cards and the skill-up pop-up to where they should appear."],
			{ { L["Preview"], function()
				if ns.Mini and ns.Mini.PreviewNewCatchCard then
					ns.Mini.PreviewNewCatchCard()
				end
			end }, { L["Move"], function()
				if ns.Mini and ns.Mini.MoveNewCatchCard then
					ns.Mini.MoveNewCatchCard()
				end
			end } })
	end,
	poleKey = function(page, index)
		return KeyRow(page, index, L["Key while your pole is on"],
			L["Optional: a second key that casts and reels only while your fishing pole is on. The rest of the time "]
				.. L["it does what it always does: choose Space, and Space jumps again once your weapons are back on. "]
				.. L["\n\nClick the button, then press the key. Right-click clears it."],
			{ pole = true, unbound = GREY .. L["Optional|r"] })
	end,
}

local function BuildStep(f, i, def)
	local page = CreateFrame("Frame", nil, f.inset)
	page:SetPoint("TOPLEFT", EDGE, -EDGE)
	page:SetPoint("BOTTOMRIGHT", -EDGE, 16)
	page:Hide()
	page.rows = {}
	local y = Header(page, def.icon, L[HEADINGS[i]], def.subtitle and def.subtitle())
	if def.build then
		y = def.build(page, y)
	end
	local choices = ns.OPTION_CHOICES or {}
	local index = 0
	for n, key in ipairs(def.rows or {}) do
		local name = key:match("^#(.+)")
		if name then
			y = Section(page, n == 1 and y or y - 8, name)
			index = 0
		else
			index = index + 1
			local row
			if KEY_ROWS[key] then
				row = KEY_ROWS[key](page, index)
			elseif choices[key] then
				row = ChoiceRow(page, index, key, choices[key])
			else
				local opt = OptionByKey(key)
				row = opt and CheckRow(page, index, opt)
			end
			if row then
				local parent = ROW_PARENT[key] or (ns.OPTION_PARENT and ns.OPTION_PARENT[key])
				local indent = parent and 16 or 0
				row:SetWidth(INNER - indent)
				row:SetPoint("TOPLEFT", indent, y)
				row.parent = parent
				y = y - ROW
				page.rows[#page.rows + 1] = row
			end
		end
	end
	if def.after then
		def.after(page, y)
	end
	return page
end

-- The steps along the top, under the title: a number and name each over a bar, gold up to the
-- one on show. Click one to go to it.
local function Tracker(f)
	local left, right = 66, WIDTH - 14
	local slot = (right - left) / #STEPS
	f.nodes = {}
	for i = 1, #STEPS do
		local node = CreateFrame("Button", nil, f)
		node:SetSize(slot - 6, 30)
		node:SetPoint("TOPLEFT", left + (i - 1) * slot, -27)
		node.circle = Round(node, 16, "ARTWORK")
		node.circle:SetPoint("LEFT", 0, 2)
		node.number = node:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		node.number:SetPoint("CENTER", node.circle, "CENTER", 0, 0)
		node.number:SetText(i)
		node.label = node:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		node.label:SetPoint("LEFT", node.circle, "RIGHT", 5, 0)
		node.label:SetPoint("RIGHT", 0, 2)
		node.label:SetJustifyH("LEFT")
		node.label:SetWordWrap(false)
		node.label:SetText(L[NAMES[i]])
		node.bar = node:CreateTexture(nil, "ARTWORK")
		node.bar:SetPoint("BOTTOMLEFT")
		node.bar:SetPoint("BOTTOMRIGHT")
		node.bar:SetHeight(3)
		node:SetScript("OnClick", function()
			if i ~= step then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				Setup.Show(i)
			end
		end)
		node:SetScript("OnEnter", function(self)
			self.label:SetTextColor(1, 1, 1)
		end)
		node:SetScript("OnLeave", function()
			f:PaintTracker()
		end)
		-- With a controller, the bumpers step through these, as through a window's tabs; the
		-- D-pad stays on the page.
		node.gamepadTab = true
		if ns.Controller then
			ns.Controller.NoStop(node)
		end
		f.nodes[i] = node
	end
	f.gamepadTabs = function()
		return f.nodes, step
	end
	f.gamepadTabsLabel = L["Steps"]
	function f:PaintTracker()
		for i, node in ipairs(self.nodes) do
			if i == step then
				node.circle:SetColorTexture(1, 0.82, 0, 1)
				node.number:SetTextColor(0, 0, 0)
				node.label:SetTextColor(1, 1, 1)
				node.bar:SetColorTexture(1, 0.82, 0, 1)
			elseif i < step then
				node.circle:SetColorTexture(1, 0.82, 0, 0.45)
				node.number:SetTextColor(1, 1, 1)
				node.label:SetTextColor(1, 0.82, 0)
				node.bar:SetColorTexture(1, 0.82, 0, 0.45)
			else
				node.circle:SetColorTexture(1, 1, 1, 0.18)
				node.number:SetTextColor(0.7, 0.7, 0.7)
				node.label:SetTextColor(0.55, 0.55, 0.55)
				node.bar:SetColorTexture(1, 1, 1, 0.12)
			end
		end
	end
end

-- The window ------------------------------------------------------------------------------------
local function CreateWindow()
	local UI = ns.UI
	local f, inset = UI.CreateShell("OneCastSetup", L["OneCast setup"], "Interface\\Icons\\Trade_Fishing")
	f.inset = inset
	f:SetSize(WIDTH, HEIGHT)
	f:SetPoint("CENTER", 0, 30)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	UI.EscapeCloses(f)

	-- A faint gold glow down from the top of the page. On a frame of its own: the theme repaints
	-- the inset's own textures, and would turn it a solid white band.
	local glowFrame = CreateFrame("Frame", nil, inset)
	glowFrame:SetAllPoints()
	glowFrame:SetFrameLevel(inset:GetFrameLevel()) -- under the pages
	local glow = glowFrame:CreateTexture(nil, "BACKGROUND")
	glow:SetPoint("TOPLEFT", 3, -3)
	glow:SetPoint("TOPRIGHT", -3, -3)
	glow:SetHeight(140)
	glow:SetColorTexture(1, 1, 1, 1)
	glow:SetGradient("VERTICAL", CreateColor(1, 0.82, 0, 0), CreateColor(1, 0.82, 0, 0.08))

	f.pages = {}
	for i, def in ipairs(STEPS) do
		f.pages[i] = BuildStep(f, i, def)
	end
	Tracker(f)

	f.back = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	f.back:SetSize(120, 24)
	f.back:SetPoint("BOTTOMLEFT", 8, 3)
	f.back:SetText(L["Back"])
	f.back:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Setup.Show(step - 1)
	end)

	f.later = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	f.later:SetSize(120, 24)
	f.later:SetPoint("BOTTOM", 0, 3)
	f.later:SetText(L["Later"])
	f.later:SetScript("OnClick", function()
		f:Hide()
	end)
	Tip(f.later, L["Later"], L["Close the setup for now. /onecast setup brings it back."])

	f.next = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	f.next:SetSize(120, 24)
	f.next:SetPoint("BOTTOMRIGHT", -8, 3)
	f.next:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if step >= #STEPS then
			Setup.Finish()
		else
			Setup.Show(step + 1)
		end
	end)

	-- Every row of the step on show: its value, and greyed out while what it belongs to is off.
	function f:Refresh()
		local page = self.pages[step]
		if not page then
			return
		end
		for _, line in ipairs(page.rows) do
			line.Update()
			if type(line.parent) == "table" then
				line:SetActive(Value(line.parent[1]) == line.parent[2])
			elseif line.parent then
				line:SetActive(Value(line.parent) and true or false)
			end
		end
		if page.capture then
			page.capture:Refresh()
		end
		if page.padText then
			page.padText:SetText(PadText())
		end
		if page.summary then
			local lines, canCast = Summary()
			for i, line in ipairs(page.summary.lines) do
				local entry = lines[i]
				line:SetShown(entry ~= nil)
				if entry then
					line.icon:SetTexture(entry[1])
					line.name:SetText(entry[2])
					line.value:SetText(entry[3])
				end
			end
			page.summary:SetHeight(12 + #lines * 30)
			page.warning:SetShown(not canCast)
			page.note:ClearAllPoints()
			page.note:SetPoint("TOPLEFT", canCast and page.summary or page.warning, "BOTTOMLEFT", 0, -16)
		end
		self:PaintTracker()
		self.back:SetEnabled(step > 1)
		self.next:SetText(step >= #STEPS and L["Finish"] or L["Next"])
		self.later:SetShown(step < #STEPS)
	end

	f:SetScript("OnShow", function(self)
		self:Refresh()
	end)
	f:SetScript("OnHide", function()
		GameTooltip_Hide()
	end)
	f:Hide()
	if ns.Controller then
		ns.Controller.Navigate(f, true)
	end
	return f
end

-- `at`: the step to show (1 the welcome, 2 the cast key), or the one it was on.
function Setup.Show(at)
	if InCombatLockdown() then
		ns.Print(L["the setup opens out of combat: /onecast setup."])
		return
	end
	if not frame then
		frame = CreateWindow()
		if ns.CleanView and ns.CleanView.KeepNew then
			ns.CleanView.KeepNew() -- built while the interface is faded: it stays on screen
		end
	end
	step = math.max(1, math.min(#STEPS, tonumber(at) or step))
	for i, page in ipairs(frame.pages) do
		page:SetShown(i == step)
	end
	if frame:IsShown() then
		frame:Refresh()
		if ns.Controller and ns.Controller.SelectFirst then
			ns.Controller.SelectFirst(frame, true)
		end
	else
		frame:Show()
	end
end

-- After a change made somewhere else (the Options page): the rows show it.
function Setup.Refresh()
	if frame and frame:IsShown() then
		frame:Refresh()
	end
end

function Setup.IsShown()
	return frame and frame:IsShown() or false
end

function Setup.Finish()
	if ns.db then
		ns.db.welcomeDone = true
	end
	if frame then
		frame:Hide()
	end
end

-- At login ---------------------------------------------------------------------------------------
-- The setup the first time OneCast is installed, and for a player with no way to cast yet, up
-- to MAX_SHOWN times until they finish it. Back where it was after a reload (a new language).
local function ControllerReady()
	local C = ns.Controller
	return C and C.Active and C.Active() and Value("padFishing")
end

local waiting -- logged in in a fight: the check waits for it to end

local function LoginCheck()
	local db = ns.db
	if not db or Setup.IsShown() then
		return
	end
	if InCombatLockdown() then
		waiting = true
		return
	end
	local reopen = db.setupReopen
	db.setupReopen = nil
	if reopen then
		Setup.Show(reopen)
		return
	end
	local bound = ns.Onboarding.Bound()
	-- Players from before the setup: told about it once, if it isn't about to open for them.
	if not db.setupNoticeSeen then
		db.setupNoticeSeen = true
		if not ns.newInstall and (bound or ControllerReady() or db.welcomeDone) then
			ns.Print(L["new: a quick setup for your cast key, controller, fishing settings, look and alerts. Type /onecast setup, or find it in Options > General."])
		end
	end
	if db.welcomeDone then
		if not bound and not ControllerReady() then
			ns.Print(L["no cast key yet: /onecast setup to choose one, or double right-click with a pole."])
		end
		return
	end
	local shown = db.welcomeShown or 0
	if (ns.newInstall or not (bound or ControllerReady())) and shown < MAX_SHOWN then
		db.welcomeShown = shown + 1
		Setup.Show(1)
	elseif not bound and not ControllerReady() then
		ns.Print(L["no cast key yet: /onecast setup to choose one, or double right-click with a pole."])
	end
end

function Setup.OnLogin()
	C_Timer.After(2, LoginCheck)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_ENABLED" then
		if waiting then
			waiting = nil
			C_Timer.After(1, LoginCheck)
		end
	elseif ns.db then
		ns.db.setupReopen = Setup.IsShown() and step or nil
	end
end)
