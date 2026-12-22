-- OneCast mini mode: a slim bar in place of the stats window while you fish. Your skill and
-- how the zone suits it, the session's fish and gold, your lure and buffs, and your wanted list.
-- Opens when you cast if "Mini bar instead of the stats window" is on, and closes when your
-- weapons go back on, as the window does. Click it for the full stats; right-click or its X closes it until the pole comes off.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Mini = {}
ns.Mini = Mini

local WIDTH = 300
local LATEST_HEIGHT = 28 -- the latest catch's card
local PAD = 8
local LINE, LINE_GAP = 12, 4 -- a line's height, and what's between two
local NEARLY_OUT = 60        -- seconds: a lure or a buff this close to its end turns red
local GOLD, RED, SOFT, GREY = "|cffffd100", "|cffff2020", "|cffb8a88c", "|cff9d9d9d"
local SEP = "  ·  "

local frame
local autoOpened = false

local function Line(parent, font)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "OneCastFontHighlightSmall")
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	return fs
end

-- The frame of the game's own popups, and a dark panel: the bar's, the catch cards' and the Move
-- screen's. Plain textures where the template is missing. Returns the border.
local function Dress(f)
	local UI = ns.UI
	local border = UI and UI.TryCreate and UI.TryCreate("Frame", nil, f, "DialogBorderTemplate")
	if border then
		border:SetAllPoints()
		border:SetFrameLevel(f:GetFrameLevel() + 3)
		-- Only the edge: what's on the panel is the body.
		if border.Bg then
			border.Bg:Hide()
		end
	elseif f.SetBackdrop then
		f:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 16,
			insets = { left = 9, right = 9, top = 9, bottom = 9 } })
	end
	-- A dark backing for the whole frame, under the border.
	local backing = f:CreateTexture(nil, "BACKGROUND", nil, -8)
	backing:SetPoint("TOPLEFT", 4, -4)
	backing:SetPoint("BOTTOMRIGHT", -4, 4)
	backing:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background-Dark", "REPEAT", "REPEAT")
	backing:SetHorizTile(true)
	backing:SetVertTile(true)
	return border
end

-- A compact frame of its own: the game's window art is built for full-size windows, and its
-- heavy top and bottom swamp a bar this short. The dialog border, the windows' gilded section
-- band as its title, holding your skill, and a dark panel.
local BORDER = 9         -- inside the dialog border
local BAND_HEIGHT = 22   -- the title band
local TITLE_HEIGHT = BORDER + BAND_HEIGHT + 1 -- from the top to the panel
local BOTTOM = BORDER

local function Create()
	local UI = ns.UI
	local f = CreateFrame("Frame", "OneCastMiniFrame", UIParent, "BackdropTemplate")
	local border = Dress(f)
	f.border = border
	-- The close button inside the top right; the band runs up to it, so both its ends show.
	local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
	close:SetSize(22, 22)
	close:SetPoint("TOPRIGHT", -BORDER + 1, -BORDER + 1)
	close:SetFrameLevel(f:GetFrameLevel() + 5)
	f.CloseButton = close
	if UI and UI.CloseOwn then
		UI.CloseOwn(f) -- its X works in combat too
	end
	-- Done fishing: weapons and gear back on.
	local done = UI and UI.IconButton and UI.IconButton(f, "Weapons", L["Done fishing: your weapons and gear back on. The session carries on until you reset it."], function()
		OneCast_DoneFishing()
	end)
	if done then
		done:SetSize(20, 20)
		done.icon:SetSize(14, 14)
		done:SetPoint("RIGHT", close, "LEFT", -1, 0)
		done:SetFrameLevel(f:GetFrameLevel() + 5)
		f.done = done
	end
	local band = f:CreateTexture(nil, "ARTWORK")
	band:SetPoint("TOPLEFT", BORDER, -BORDER)
	band:SetPoint("RIGHT", done or close, "LEFT", 0, 0)
	band:SetHeight(BAND_HEIGHT)
	if UI and UI.HasAtlas and UI.HasAtlas("common-button-list-collapseExpand") then
		band:SetAtlas("common-button-list-collapseExpand") -- the group finder's category bar, as the windows' headings
	else
		band:SetColorTexture(0.25, 0.18, 0.10, 0.95)
	end
	f.band = band
	f.titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.titleText:SetPoint("LEFT", band, "LEFT", 10, 0) -- at the left, as the windows' headings

	local inset = CreateFrame("Frame", nil, f)
	inset:SetPoint("TOPLEFT", BORDER, -TITLE_HEIGHT)
	inset:SetPoint("BOTTOMRIGHT", -BORDER, BOTTOM)
	local bg = inset:CreateTexture(nil, "BACKGROUND", nil, -8)
	bg:SetAllPoints()
	bg:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background-Dark", "REPEAT", "REPEAT")
	bg:SetHorizTile(true)
	bg:SetVertTile(true)
	f.inset = inset
	ns.Theme.Frame(f, inset, true)
	ns.Theme.Register(band, "header") -- after the frame, so the band takes the header's tint
	if border then
		ns.Theme.Register(border, "frame")
	end
	f:SetSize(WIDTH, 80)
	f:SetPoint("TOP", UIParent, "TOP", 0, -140)
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	if UI and UI.RememberPosition then
		UI.RememberPosition(f, "mini")
	end
	-- Closed with its X: it no longer counts as opened by itself (so it isn't closed for you later).
	if f.CloseButton then
		f.CloseButton:HookScript("OnClick", function()
			autoOpened = false
		end)
	end

	-- Clicks anywhere on the bar, its title too: the full stats, or close. It drags the window as well.
	-- Over the border, which is drawn over the panel, so nothing takes the mouse from it, and under the
	-- two buttons.
	local body = CreateFrame("Button", nil, inset)
	body:SetPoint("TOPLEFT", f, "TOPLEFT")
	body:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT")
	body:SetFrameLevel(f:GetFrameLevel() + 4)
	body:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	body:RegisterForDrag("LeftButton")
	body:SetScript("OnDragStart", function() f:StartMoving() end)
	-- Through the window's own handler, which saves where it was left.
	body:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
	body:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			Mini.Hide()
		elseif ns.Stats and ns.Stats.Show then
			ns.Stats.Show()
		end
	end)
	body:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L["OneCast mini bar"])
		Mini.Explain(GameTooltip)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L["Click for the full stats. Right-click to close. Drag to move."], 0.6, 0.8, 1, true)
		GameTooltip:AddLine(L["Turn it off under Stats and sessions in OneCast's options."], 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
	end)
	body:SetScript("OnLeave", GameTooltip_Hide)

	f.lines = {} -- made as they're needed (AddLine)
	-- The latest catch, as a small card under the session.
	f.latest = CreateFrame("Frame", nil, inset)
	f.latest:SetHeight(LATEST_HEIGHT)
	f.latest.icon = f.latest:CreateTexture(nil, "ARTWORK")
	f.latest.icon:SetSize(LATEST_HEIGHT - 2, LATEST_HEIGHT - 2)
	f.latest.icon:SetPoint("LEFT", 0, 0)
	f.latest.border = f.latest:CreateTexture(nil, "OVERLAY")
	f.latest.border:SetAllPoints(f.latest.icon)
	f.latest.border:SetTexture("Interface\\Common\\WhiteIconFrame")
	f.latest.name = Line(f.latest, "GameFontHighlight")
	f.latest.name:SetPoint("TOPLEFT", f.latest.icon, "TOPRIGHT", 6, -1)
	f.latest.name:SetPoint("RIGHT", 0, 0)
	f.latest.sub = Line(f.latest, "OneCastFontHighlightSmall")
	f.latest.sub:SetTextColor(0.72, 0.66, 0.55)
	f.latest.sub:SetPoint("BOTTOMLEFT", f.latest.icon, "BOTTOMRIGHT", 6, 1)
	f.latest.sub:SetPoint("RIGHT", 0, 0)
	f.latest:Hide()

	-- Lure time and rates tick over: redraw once a second while shown.
	local since = 0
	f:SetScript("OnUpdate", function(_, elapsed)
		since = since + elapsed
		if since >= 1 then
			since = 0
			Mini.Refresh()
		end
	end)
	f:Hide()
	return f
end

-- The zone in a few words, coloured only where fish are lost, and at the right how many you've lost this
-- session: "Riverglades  ·  no fish get away", "Riverglades  ·  44 short" and "3 got away". The skill it
-- needs is in the tooltip.
local function ZoneLine(zone, spot, escapes)
	local status = ns.Stats.ZoneStatus(zone, spot)
	local said, color, losing = L["level unknown"], SOFT, false
	if status.kind == "ok" then
		said = L["no fish get away"]
	elseif status.kind == "short" then
		said, color, losing = string.format(L["%d short"], status.short), RED, true
	elseif status.kind == "getaways" then
		said, losing = nil, true
	elseif status.kind == "clear" then
		said = L["none got away yet"]
	elseif status.kind == "note" then
		said = L["no minimum skill"]
	elseif status.kind == "outgrown" then
		said = L["past the last getaway"]
	end
	local lost = escapes > 0 and string.format(L["%d got away"], escapes) or losing and L["fish get away"]
	return (status.place or zone) .. (said and SEP .. color .. said .. "|r" or ""), lost and RED .. lost .. "|r"
end

-- What the bar leaves out, for its tooltip: the skill the zone needs, yours and what adds to it, and
-- the session in full.
function Mini.Explain(tooltip)
	local Stats = ns.Stats
	local zone = Stats and Stats.CurrentZone()
	if zone then
		local status = Stats.ZoneStatus(zone, GetSubZoneText and GetSubZoneText() or nil)
		tooltip:AddDoubleLine(status.place or zone, status.needed and string.format(L["needs %d"], status.needed) or L["level unknown"],
			1, 0.82, 0, 1, 1, 1)
	end
	if Stats then
		Stats.SkillLines(tooltip)
	end
	local s = Stats and Stats.MiniSession()
	if s then
		tooltip:AddLine(" ")
		tooltip:AddDoubleLine(L["Caught"], s.caught, 1, 0.82, 0, 1, 1, 1)
		if s.goldRate then
			tooltip:AddDoubleLine(L["Worth"], s.gold .. SEP .. string.format(L["%s an hour"], s.goldRate), 1, 0.82, 0, 1, 1, 1)
		end
	end
end

-- A time left, red when it's nearly up.
local function TimeLeft(seconds)
	return seconds and (seconds < NEARLY_OUT and RED or "") .. ns.Lure.Clock(seconds) .. (seconds < NEARLY_OUT and "|r" or "") or ""
end

function Mini.Refresh()
	if not (frame and frame:IsShown()) or not ns.Stats then
		return
	end
	local Stats = ns.Stats
	local rank, maxRank, modifier = Stats.FishingSkill()
	frame.titleText:SetText(rank and string.format("%s %d/%d%s", ns.GetFishingName and ns.GetFishingName() or L["Fishing"],
		rank, maxRank, (modifier or 0) > 0 and string.format(L[" |cff20ff20+%d|r"], modifier) or "") or L["Fishing"])

	-- Down the bar a line at a time: what it is at the left, its number or time at the right.
	local used, y = 0, PAD - 2
	local function AddLine(left, right)
		used = used + 1
		local line = frame.lines[used]
		if not line then
			line = { left = Line(frame.inset), right = Line(frame.inset) }
			line.right:SetJustifyH("RIGHT")
			line.left:SetPoint("TOPRIGHT", line.right, "TOPLEFT", -8, 0)
			frame.lines[used] = line
		end
		line.left:SetPoint("TOPLEFT", PAD, -y)
		line.right:SetPoint("TOPRIGHT", -PAD, -y)
		line.left:SetText(left)
		line.right:SetText(right or "")
		line.left:Show()
		line.right:Show()
		y = y + LINE + LINE_GAP
	end
	local function Label(label, text)
		return GOLD .. label .. "|r  " .. text
	end

	local zone = Stats.CurrentZone()
	local spot = GetSubZoneText and GetSubZoneText() or nil -- a lake or town with a level of its own
	local s = Stats.MiniSession()
	if zone then
		AddLine(ZoneLine(zone, spot, s and s.escapes or 0))
	end
	if s then
		AddLine(s.fish .. (s.rate and SEP .. s.rate or ""), s.gold .. (s.goldRate and SEP .. string.format(L["%s/hr"], s.goldRate) or ""))
	else
		AddLine(GREY .. L["No casts yet this session."] .. "|r")
	end

	-- The latest catch: its icon, its name, and when.
	local last = Stats.LatestCatch and Stats.LatestCatch()
	local card = frame.latest
	card:SetShown(last and true or false)
	if last then
		card:SetPoint("TOPLEFT", PAD, -y)
		card:SetPoint("TOPRIGHT", -PAD, -y)
		y = y + LATEST_HEIGHT + LINE_GAP + 1
		card.icon:SetTexture(last.icon)
		local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[last.quality or 1]
		card.name:SetText(last.name or "?")
		card.name:SetTextColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
		card.border:SetVertexColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
		card.sub:SetText(L["Latest catch  ·  "] .. Stats.Since(last.time) .. ((last.quantity or 1) > 1 and ("  ·  x" .. last.quantity) or ""))
	end

	-- What's on you and running down: the lure, then fishing food and the camp's buff while they're on.
	local Lure = ns.Lure
	if Lure then
		local left = Lure.Left()
		if left > 0 then
			local shown = Lure.Shown()
			AddLine(Label(L["Lure"], shown and Lure.Name(shown) or L["On"]), TimeLeft(left))
		else
			local text, problem = Lure.StatusLine()
			if text then
				AddLine(Label(L["Lure"], (problem and RED or SOFT) .. text .. "|r"))
			end
		end
	end
	if ns.Food then
		local bonus, left = ns.Food.Active()
		if bonus then
			AddLine(Label(L["Fishing food"], "+" .. bonus), TimeLeft(left))
		end
	end
	if ns.Camp and ns.Camp.BuffLeft then
		local name, left = ns.Camp.BuffLeft()
		if name then
			AddLine(Label(L["Camp"], name), TimeLeft(left))
		end
	end

	-- The Extravaganza, when there's something to say about it, and while it runs, whether 40 comes in time.
	local contest = ns.Extravaganza and ns.Extravaganza.StatusLine and ns.Extravaganza.StatusLine(zone)
	if contest then
		AddLine(Label(L["Extravaganza"], contest))
		local pace = ns.Extravaganza.PaceLine and ns.Extravaganza.PaceLine()
		if pace then
			AddLine(Label(L["Race"], pace))
		end
	end

	-- The wanted list: what's still wanted first.
	local list = {}
	for id, w in pairs(Stats.Wanted and Stats.Wanted() or {}) do
		list[#list + 1] = { id = id, g = w }
	end
	table.sort(list, function(a, b)
		local da, db = a.g.target and a.g.got >= a.g.target or false, b.g.target and b.g.got >= b.g.target or false
		if da ~= db then
			return not da
		end
		return (a.g.name or "") < (b.g.name or "")
	end)
	for _, entry in ipairs(list) do
		local g = entry.g
		local icon = C_Item.GetItemIconByID(entry.id)
		local done = g.target and g.got >= g.target
		local count = g.target and string.format("%s%d/%d|r", done and "|cff20ff20" or "|cffffffff", math.min(g.got, g.target), g.target)
			or ((g.got or 0) > 0 and string.format(L["|cffffd100x%d|r"], g.got) or L["|cffffd100wanted|r"])
		AddLine((icon and ("|T" .. icon .. ":12:12:0:0:64:64:5:59:5:59|t ") or "") .. (g.name or ns.ItemName(entry.id)), count)
	end
	for i = used + 1, #frame.lines do
		frame.lines[i].left:Hide()
		frame.lines[i].right:Hide()
	end
	-- With a controller: what the buttons do, in a legend under the bar, as under the windows.
	if ns.Controller and ns.Controller.UpdateMiniLegend then
		ns.Controller.UpdateMiniLegend(frame)
	end
	frame:SetHeight(TITLE_HEIGHT + BOTTOM + y - LINE_GAP + PAD - 1)
end

-- "Larger text": the bar bigger with it, as the windows are.
function Mini.ApplyScale()
	if frame then
		frame:SetScale(ns.TextScale and ns.TextScale() or 1)
	end
end

function Mini.Show(auto)
	frame = frame or Create()
	Mini.ApplyScale()
	if ns.CleanView then
		ns.CleanView.KeepNew()
	end
	autoOpened = auto and true or false
	frame:Show()
	Mini.Refresh()
end

-- Done fishing, kept open: no longer closing itself when the weapons go back on.
function Mini.KeepOpen()
	autoOpened = false
end

function Mini.Hide()
	autoOpened = false
	if frame then
		frame:Hide()
	end
end

function Mini.IsShown()
	return frame and frame:IsShown() or false
end

-- From the stats' cast handling: open in place of the window when mini mode is on.
function Mini.OnCast()
	if not Mini.IsShown() then
		Mini.Show(true)
	else
		Mini.Refresh()
	end
end

-- Weapons back on after fishing: a bar that opened itself closes itself.
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:SetScript("OnEvent", function()
	C_Timer.After(0.2, function()
		if not (ns.HasFishingPole and not ns.HasFishingPole()) then
			return
		end
		if autoOpened and Mini.IsShown() and ns.db and ns.db.closeOnDone then
			Mini.Hide()
		end
	end)
end)

-- Skill-ups ----------------------------------------------------------------------------------
-- "+1 Fishing" rising and fading on screen when your skill goes up: over the mini bar when it's
-- open, else high in the middle of the screen. Off with "Skill-up pop-up" (skillToast).
local toast

local function CreateToast()
	local t = CreateFrame("Frame", "OneCastSkillToast", UIParent)
	t:SetSize(260, 44)
	t:SetFrameStrata("HIGH")
	t:EnableMouse(false)
	t.icon = t:CreateTexture(nil, "ARTWORK")
	t.icon:SetSize(30, 30)
	t.icon:SetPoint("LEFT", 0, 0)
	t.icon:SetTexture("Interface\\Icons\\Trade_Fishing")
	t.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	t.title = t:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	t.title:SetPoint("TOPLEFT", t.icon, "TOPRIGHT", 8, 2)
	t.sub = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	t.sub:SetPoint("TOPLEFT", t.title, "BOTTOMLEFT", 0, -1)
	t:SetAlpha(0)
	t:Hide()
	local anim = t:CreateAnimationGroup()
	local fadeIn = anim:CreateAnimation("Alpha")
	fadeIn:SetFromAlpha(0)
	fadeIn:SetToAlpha(1)
	fadeIn:SetDuration(0.25)
	fadeIn:SetOrder(1)
	local rise = anim:CreateAnimation("Translation")
	rise:SetOffset(0, 26)
	rise:SetDuration(2.4)
	rise:SetSmoothing("OUT")
	rise:SetOrder(1)
	local fadeOut = anim:CreateAnimation("Alpha")
	fadeOut:SetFromAlpha(1)
	fadeOut:SetToAlpha(0)
	fadeOut:SetStartDelay(1.8)
	fadeOut:SetDuration(0.6)
	fadeOut:SetOrder(1)
	anim:SetScript("OnPlay", function()
		t:SetAlpha(1)
	end)
	anim:SetScript("OnFinished", function()
		t:SetAlpha(0)
		t:Hide()
	end)
	t.anim = anim
	return t
end

-- Where it goes once you've placed it (Options > Alerts > Move): an invisible frame of its size,
-- kept with the windows' places (windowPoints.skillToast). Until then, over the mini bar or high
-- in the middle.
local TOAST_WIDTH, TOAST_HEIGHT, TOAST_Y = 260, 44, 210
local toastAnchor

local function ToastAnchor()
	if not toastAnchor then
		toastAnchor = CreateFrame("Frame", "OneCastSkillToastAnchor", UIParent)
		toastAnchor:SetSize(TOAST_WIDTH, TOAST_HEIGHT)
		toastAnchor:SetPoint("CENTER", UIParent, "CENTER", 0, TOAST_Y)
		toastAnchor:SetMovable(true)
		if ns.UI and ns.UI.RememberPosition then
			ns.UI.RememberPosition(toastAnchor, "skillToast")
		end
	end
	return toastAnchor
end

local function ToastPlaced()
	return ns.db and ns.db.windowPoints and ns.db.windowPoints.skillToast ~= nil
end

local function FillToast(gained, rank, maxRank)
	toast = toast or CreateToast()
	local name = ns.GetFishingName and ns.GetFishingName() or "Fishing"
	toast.title:SetText(string.format("+%d %s", gained, name))
	toast.sub:SetText(maxRank and string.format("%d / %d", rank, maxRank) or tostring(rank))
	toast:ClearAllPoints()
	return toast
end

function Mini.SkillToast(gained, rank, maxRank)
	if ns.db and ns.db.skillToast == false then
		return
	end
	if not (ns.db and ns.db.skillToastStyle == "classic") then
		return Mini.SkillCard(gained, rank, maxRank) -- the card (below)
	end
	local t = FillToast(gained, rank, maxRank)
	if ToastPlaced() then
		t:SetPoint("CENTER", ToastAnchor(), "CENTER")
	elseif Mini.IsShown() then
		t:SetPoint("BOTTOM", frame, "TOP", 0, 6)
	else
		t:SetPoint("CENTER", UIParent, "CENTER", 0, TOAST_Y)
	end
	t:SetFrameStrata("HIGH")
	t.anim:Stop()
	t:SetAlpha(1)
	t:Show()
	t.anim:Play()
end

-- For the Move screen: the pop-up held still where it'll show (on), or put away.
local function ToastSample(on)
	if not (ns.db and ns.db.skillToastStyle == "classic") then
		return Mini.SkillCardSample(on) -- the card (below)
	end
	if not on then
		if toast then
			toast.anim:Stop()
			toast:SetFrameStrata("HIGH")
			toast:SetAlpha(0)
			toast:Hide()
		end
		return nil
	end
	local maxRank = 0
	local rank
	if ns.Stats and ns.Stats.FishingSkill then
		rank, maxRank = ns.Stats.FishingSkill()
	end
	local t = FillToast(1, rank or 150, maxRank and maxRank > 0 and maxRank or 225)
	t:SetPoint("CENTER", ToastAnchor(), "CENTER")
	t.anim:Stop()
	t:SetFrameStrata("FULLSCREEN_DIALOG")
	t:SetAlpha(1)
	t:Show()
	return t
end

-- New for the collection ----------------------------------------------------------------------
-- A card at the top of the screen when you catch something none of your characters has caught
-- before: its icon and name, how rare it is, and how far the collection has come. It stays a
-- few seconds (longer while the mouse is on it), and a click opens its page in the collection.
-- Several at once stack. "Show new catches as" (newCatchStyle) on Card.
local CARD_WIDTH, CARD_HEIGHT, CARD_GAP = 340, 72, 4
local CARD_STAY = 7 -- seconds on screen before it fades
local cards = {}

local function CreateCard(name)
	local c = CreateFrame("Button", name, UIParent, "BackdropTemplate")
	c:SetSize(CARD_WIDTH, CARD_HEIGHT)
	c:SetFrameStrata("HIGH")
	c.border = Dress(c)
	if c.border then
		ns.Theme.Register(c.border, "frame")
	end
	c.glow = c:CreateTexture(nil, "BORDER")
	c.glow:SetPoint("TOPLEFT", 8, -8)
	c.glow:SetPoint("BOTTOMRIGHT", -8, 8)
	c.glow:SetColorTexture(1, 1, 1, 1)
	c.glow:SetGradient("HORIZONTAL", CreateColor(1, 0.82, 0, 0.12), CreateColor(1, 0.82, 0, 0))
	c.iconBorder = c:CreateTexture(nil, "ARTWORK", nil, 1)
	c.iconBorder:SetSize(46, 46)
	c.iconBorder:SetPoint("LEFT", 14, 0)
	c.icon = c:CreateTexture(nil, "ARTWORK", nil, 2)
	c.icon:SetSize(42, 42)
	c.icon:SetPoint("CENTER", c.iconBorder)
	c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	c.header = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	c.header:SetPoint("TOPLEFT", c.iconBorder, "TOPRIGHT", 10, 0)
	c.progress = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	c.progress:SetPoint("TOPRIGHT", -16, -14)
	c.progress:SetTextColor(0.72, 0.66, 0.55)
	c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	c.name:SetPoint("TOPLEFT", c.header, "BOTTOMLEFT", 0, -3)
	c.name:SetPoint("RIGHT", -16, 0)
	c.name:SetJustifyH("LEFT")
	c.name:SetWordWrap(false)
	-- What it's worth, across from the last line.
	c.worth = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	c.worth:SetPoint("TOPRIGHT", c.name, "BOTTOMRIGHT", 0, -3)
	c.worth:SetJustifyH("RIGHT")
	c.sub = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	c.sub:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3)
	c.sub:SetPoint("TOPRIGHT", c.worth, "TOPLEFT", -6, 0)
	c.sub:SetJustifyH("LEFT")
	c.sub:SetWordWrap(false)

	local anim = c:CreateAnimationGroup()
	local fadeIn = anim:CreateAnimation("Alpha")
	fadeIn:SetFromAlpha(0)
	fadeIn:SetToAlpha(1)
	fadeIn:SetDuration(0.3)
	local drop = anim:CreateAnimation("Translation")
	drop:SetOffset(0, -12)
	drop:SetDuration(0.3)
	drop:SetSmoothing("OUT")
	anim:SetScript("OnFinished", function()
		c:SetAlpha(1)
	end)
	c.showAnim = anim
	local out = c:CreateAnimationGroup()
	local fadeOut = out:CreateAnimation("Alpha")
	fadeOut:SetFromAlpha(1)
	fadeOut:SetToAlpha(0)
	fadeOut:SetDuration(0.8)
	out:SetScript("OnFinished", function()
		c:Hide()
	end)
	c.hideAnim = out

	-- Its time runs down only while the mouse is off it.
	c:SetScript("OnUpdate", function(self, elapsed)
		if self.hideAnim:IsPlaying() then
			if self:IsMouseOver() then
				self.hideAnim:Stop()
				self:SetAlpha(1)
			end
			return
		end
		if not self:IsMouseOver() then
			self.left = self.left - elapsed
			if self.left <= 0 then
				self.hideAnim:Play()
			end
		end
	end)
	c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	c:SetScript("OnClick", function(self, mouse)
		-- Shift-click: its link in chat, as any item's; the card stays.
		if mouse == "LeftButton" and self.link and IsModifiedClick("CHATLINK") and ns.InsertChatLink then
			ns.InsertChatLink(self.link)
			return
		end
		self:Hide()
		if mouse == "LeftButton" and self.notice then
			self.notice.open()
		elseif mouse == "LeftButton" and self.itemID and ns.Book and ns.Collection and ns.Collection.IsFish(self.itemID) then
			ns.Book.Show()
			ns.Book.ShowFish(self.itemID)
		end
	end)
	c:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		if self.notice then
			GameTooltip:SetText(self.notice.title, 1, 0.82, 0)
			GameTooltip:AddLine(self.notice.text, 1, 1, 1, true)
			GameTooltip:AddLine(self.notice.hint, 0.6, 0.8, 1, true)
			GameTooltip:Show()
			return
		end
		if self.link then
			GameTooltip:SetHyperlink(self.link)
		elseif self.itemID then
			GameTooltip:SetItemByID(self.itemID)
		end
		GameTooltip:AddLine(" ")
		if ns.Collection and ns.Collection.IsFish(self.itemID) then
			GameTooltip:AddLine(L["Click: open its page in the collection. Shift-click: link it in chat. Right-click: dismiss."], 0.6, 0.8, 1, true)
		else
			GameTooltip:AddLine(L["Shift-click: link it in chat. Click: dismiss."], 0.6, 0.8, 1, true)
		end
		GameTooltip:Show()
	end)
	c:SetScript("OnLeave", GameTooltip_Hide)
	c:SetScript("OnHide", function(self)
		self.showAnim:Stop()
		self.hideAnim:Stop()
		self:SetAlpha(1)
	end)
	c:Hide()
	return c
end

-- Where the cards go: an invisible frame the first card hangs from (and the rest under it),
-- placed by the player (Mini.MoveNewCatchCard) or near the top of the screen.
local CARD_TOP = -118
local anchorFrame

local function CardAnchor()
	if not anchorFrame then
		anchorFrame = CreateFrame("Frame", "OneCastNewCatchAnchor", UIParent)
		anchorFrame:SetSize(CARD_WIDTH, CARD_HEIGHT)
		anchorFrame:SetPoint("TOP", UIParent, "TOP", 0, CARD_TOP)
		anchorFrame:SetMovable(true)
		if ns.UI and ns.UI.RememberPosition then
			ns.UI.RememberPosition(anchorFrame, "newCatchCard")
		end
	end
	return anchorFrame
end

-- The first card not on screen, or the one that's been up longest.
local function FreeCard()
	local oldest
	for i = 1, 3 do
		if not cards[i] then
			cards[i] = CreateCard("OneCastNewCatch" .. i)
			if ns.CleanView and ns.CleanView.KeepNew then
				ns.CleanView.KeepNew() -- built while the interface is faded: it stays on screen
			end
		end
		local c = cards[i]
		if not c:IsShown() then
			return c, i
		end
		if not oldest or c.left < cards[oldest].left then
			oldest = i
		end
	end
	return cards[oldest], oldest
end

-- Skill-ups as a card ------------------------------------------------------------------------
-- "Skill-up pop-up style" on Card: the catch cards' look, where the pop-up goes. Your new rank
-- against the rank's cap, on a bar, and what's next: about how many catches the next point
-- takes, or with the rank full, that it's time to learn the next one. A click opens the
-- journey's ranks. Classic is the rising "+1 Fishing" above.
local BAR_LEFT, BAR_RIGHT = 70, 16 -- its bar, in from the card's sides
local skillCard

local function SkillCard()
	if not skillCard then
		local c = CreateCard("OneCastSkillCard")
		c.icon:SetTexture("Interface\\Icons\\Trade_Fishing")
		c.iconBorder:SetColorTexture(1, 0.82, 0, 0.9)
		-- The rank as a bar along the foot of the card, as the Fishing bar is.
		c.barBg = c:CreateTexture(nil, "ARTWORK")
		c.barBg:SetPoint("BOTTOMLEFT", BAR_LEFT, 12)
		c.barBg:SetPoint("BOTTOMRIGHT", -BAR_RIGHT, 12)
		c.barBg:SetHeight(4)
		c.barBg:SetColorTexture(1, 1, 1, 0.12)
		c.bar = c:CreateTexture(nil, "ARTWORK", nil, 1)
		c.bar:SetPoint("TOPLEFT", c.barBg, "TOPLEFT")
		c.bar:SetPoint("BOTTOMLEFT", c.barBg, "BOTTOMLEFT")
		c.bar:SetColorTexture(0.16, 0.36, 0.86, 1)
		c.sub:ClearAllPoints()
		c.sub:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -2)
		c.sub:SetPoint("RIGHT", -16, 0)
		c:SetScript("OnClick", function(self, mouse)
			self:Hide()
			if mouse == "LeftButton" and ns.Journey and ns.Journey.ShowView then
				ns.Journey.ShowView("ranks")
			end
		end)
		c:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetText(self.header:GetText() or "")
			GameTooltip:AddLine(L["Click: your ranks in the Fisherman's journey. Right-click: dismiss."], 0.6, 0.8, 1, true)
			GameTooltip:Show()
		end)
		skillCard = c
		if ns.CleanView and ns.CleanView.KeepNew then
			ns.CleanView.KeepNew() -- built while the interface is faded: it stays on screen
		end
	end
	return skillCard
end

local function FillSkillCard(gained, rank, maxRank)
	local c = SkillCard()
	local name = ns.GetFishingName and ns.GetFishingName() or L["Fishing"]
	c.header:SetText(L["Skill up!"])
	c.name:SetText(string.format("|cffffffff+%d %s|r", gained, name))
	c.progress:SetText(maxRank and string.format("%d / %d", rank, maxRank) or tostring(rank))
	-- Not the bar's own width: the game has it wrong until the card's been placed and drawn.
	c.bar:SetWidth(math.max(1, (CARD_WIDTH - BAR_LEFT - BAR_RIGHT) * math.min(1, rank / math.max(1, maxRank or rank))))
	if maxRank and rank >= maxRank then
		c.sub:SetText(maxRank >= 300 and L["As far as Fishing goes. Well done!"]
			or L["This rank is full: learn the next one to keep going."])
	else
		local per = ns.Stats and ns.Stats.CatchesPerPoint and ns.Stats.CatchesPerPoint(rank)
		c.sub:SetText(per and string.format(per == 1 and L["About %d catch to the next point."] or L["About %d catches to the next point."], per) or "")
	end
	c:ClearAllPoints()
	return c
end

function Mini.SkillCard(gained, rank, maxRank)
	local c = FillSkillCard(gained, rank, maxRank)
	if ToastPlaced() then
		c:SetPoint("CENTER", ToastAnchor(), "CENTER")
	elseif Mini.IsShown() then
		c:SetPoint("BOTTOM", frame, "TOP", 0, 6)
	else
		c:SetPoint("CENTER", UIParent, "CENTER", 0, TOAST_Y)
	end
	c:SetFrameStrata("HIGH")
	c.left = CARD_STAY
	c.hideAnim:Stop()
	c:SetAlpha(0)
	c:Show()
	c.showAnim:Stop()
	c.showAnim:Play()
	return c
end

-- For the Move screen and the options' preview: held still where it'll show (on), or put away.
function Mini.SkillCardSample(on, preview)
	if not on then
		if skillCard then
			skillCard:EnableMouse(true)
			skillCard:Hide()
		end
		return nil
	end
	local rank, maxRank
	if ns.Stats and ns.Stats.FishingSkill then
		rank, maxRank = ns.Stats.FishingSkill()
	end
	maxRank = maxRank and maxRank > 0 and maxRank or 225
	rank = math.min(rank or 150, maxRank - 1)
	local c = FillSkillCard(1, rank, maxRank)
	if preview then
		c.header:SetText(L["Skill up! (preview)"])
	end
	c:SetPoint("CENTER", ToastAnchor(), "CENTER")
	c.left = preview and CARD_STAY or math.huge
	c.hideAnim:Stop()
	c:SetFrameStrata(preview and "FULLSCREEN" or "FULLSCREEN_DIALOG")
	c:EnableMouse(preview and true or false)
	c:SetAlpha(1)
	c:Show()
	return c
end

-- The skill-up pop-up in the style chosen, to see it (choosing a style, or the setup's preview).
function Mini.PreviewSkillUp()
	if ns.db and ns.db.skillToastStyle == "classic" then
		local rank, maxRank
		if ns.Stats and ns.Stats.FishingSkill then
			rank, maxRank = ns.Stats.FishingSkill()
		end
		local t = FillToast(1, rank or 150, maxRank and maxRank > 0 and maxRank or 225)
		t:SetPoint("CENTER", ToastAnchor(), "CENTER")
		t:SetFrameStrata("FULLSCREEN")
		t.anim:Stop()
		t:SetAlpha(1)
		t:Show()
		t.anim:Play()
	else
		Mini.SkillCardSample(true, true)
	end
end

-- A filled-in card, put in its place in the stack and shown. opts as for ShowCard.
local function PutUp(c, i, opts)
	c:ClearAllPoints()
	c:SetPoint("TOP", CardAnchor(), "TOP", 0, -(i - 1) * (CARD_HEIGHT + CARD_GAP))
	c.left = CARD_STAY
	-- A preview over the window it was asked from (the setup, the options); a real one under them.
	c:SetFrameStrata(opts.preview and "FULLSCREEN" or "HIGH")
	c.hideAnim:Stop()
	c:SetAlpha(0)
	c:Show()
	c.showAnim:Stop()
	c.showAnim:Play()
	if not opts.quiet and not (ns.db and ns.db.alertSound == false) then
		PlaySound(SOUNDKIT.UI_EPICLOOT_TOAST or SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01 or SOUNDKIT.IG_QUEST_LIST_COMPLETE)
	end
	return c
end

-- "1 in 250 catches", or for what's most of them, "85% of catches".
local function Often(pct)
	return pct > 66 and string.format(L["%d%% of catches"], pct) or string.format(L["%s catches"], ns.OneIn(pct))
end

-- How often it's caught: here, where the odds know these waters, else where it's likeliest.
local function OddsText(id, rarity)
	local pct, where = rarity.pct, rarity.where
	local here = not rarity.pool and ns.Stats and ns.Stats.CurrentZone()
	local odds = here and ns.ODDS[id] and ns.ODDS[id].water
	if odds and odds[here] then
		pct, where = odds[here], here
	end
	return Often(pct) .. SEP .. where
end

-- What the catch is worth, all of it: "4.2g", "~" where it's what a trunk usually holds. Nil if nothing.
local function CatchWorth(l)
	local Stats, count = ns.Stats, l.quantity or 1
	local each = ns.Plan and ns.Plan.Price(l.id) or 0
	if each <= 0 then
		return nil
	end
	local known = Stats.ItemPrice(l.id) or 0
	return (math.abs(each - known) > 0.5 and SOFT .. "~|r" or "") .. Stats.ShortGold(each * count)
end

-- One card: `l` the catch, { id, name, link, icon, quality }; `header` the gold line over its name.
-- opts.preview: over the windows (asked for from the setup or the options); opts.quiet: no
-- sound; opts.progress: the collection's progress in the corner, or { caught, total } for it, and
-- its worth goes to the last line; opts.rare: the header says it's rare already.
local function ShowCard(l, header, opts)
	local c, i = FreeCard()
	c.itemID, c.link, c.notice = l.id, l.link, nil
	local icon = l.icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(l.id))
	c.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
	local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[l.quality or 1]
	-- The frame round the icon in the collection's rarity colour (Common to Very rare), so a rare
	-- one stands out; the item's own quality colour where the collection has no odds for it.
	local r, g, b = color and color.r or 1, color and color.g or 1, color and color.b or 1
	local rarity = ns.Rarity and ns.Rarity(l.id)
	local hex = rarity and ns.RARITY_COLOR and ns.RARITY_COLOR[rarity.key]
	if hex then
		r, g, b = tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255, tonumber(hex:sub(9, 10), 16) / 255
	end
	c.iconBorder:SetColorTexture(r, g, b, 0.9)
	c.header:SetText(header)
	local name = l.name or (C_Item.GetItemNameByID and C_Item.GetItemNameByID(l.id)) or "?"
	c.name:SetText((color and color.hex or "|cffffffff") .. name .. "|r")
	-- The rarity in its colour, unless the header has said it, then the odds.
	if rarity then
		local label = not opts.rare and ns.RARITY_COLOR[rarity.key] .. L[rarity.label] .. "|r" .. SEP or ""
		-- With the worth beside them there's no room for the place too.
		c.sub:SetText(label .. (opts.progress and Often(rarity.pct) or OddsText(l.id, rarity)))
	else
		c.sub:SetText("")
	end
	local worth = CatchWorth(l)
	c.worth:SetText(opts.progress and worth or "")
	local caught, total = 0, 0
	if type(opts.progress) == "table" then
		caught, total = opts.progress[1], opts.progress[2]
	elseif opts.progress and ns.Collection and ns.Collection.Progress then
		caught, total = ns.Collection.Progress()
	end
	c.progress:SetText(total > 0 and string.format(L["%d of %d"], caught, total) or not opts.progress and worth or "")
	return PutUp(c, i, opts)
end

-- News that isn't a catch: { header, title, text, icon, corner, hint (its tooltip's last line), open
-- (what a click does) }.
function Mini.NoticeCard(n)
	local c, i = FreeCard()
	c.itemID, c.link, c.notice = nil, nil, n
	c.icon:SetTexture(n.icon)
	c.iconBorder:SetColorTexture(1, 0.82, 0, 0.9)
	c.header:SetText(n.header)
	c.name:SetText("|cffffffff" .. n.title .. "|r")
	c.sub:SetText(n.text)
	c.progress:SetText(n.corner or "")
	c.worth:SetText("")
	return PutUp(c, i, {})
end

-- A fishing achievement earned: { title, text (what was done), icon, step, steps }. A click opens
-- the achievements page.
function Mini.AchievementCard(a)
	return Mini.NoticeCard({ header = L["Achievement earned!"], title = a.title, text = a.text, icon = a.icon,
		corner = a.steps > 1 and string.format(L["%d of %d"], a.step, a.steps) or nil,
		hint = L["Click: see your achievements. Right-click: dismiss."], open = function() ns.Achievements.ShowPage() end })
end

-- New for the collection (New catch card): `preview` and `test` say so in its heading. `progress`:
-- { caught, total } for its corner, when the collection has moved on since (two new at once).
function Mini.NewCatchCard(l, preview, test, quiet, progress)
	if not l or (ns.db and ns.db.newCatchStyle and ns.db.newCatchStyle ~= "card" and not preview and not test) then
		return
	end
	return ShowCard(l, (preview or test) and L["New for your collection (preview)"] or L["New for your collection!"],
		{ preview = preview, quiet = quiet, progress = progress or true })
end

-- A rare or wanted catch, with "Show catch alerts as" on Card: the card in place of the raid
-- warning, `header` saying which. A controller rumbles, as for the raid warning.
function Mini.AlertCard(l, header, preview)
	if not l then
		return
	end
	if ns.Controller and not preview then
		ns.Controller.Rumble()
	end
	return ShowCard(l, header, { preview = preview, rare = header == L["Rare catch!"] })
end

-- A catch to show off in a preview: one you haven't got yet (or any, if you have them all).
local function PreviewCatch()
	local pick
	for _, fish in ipairs(ns.FISH or {}) do
		if ns.Collection and not ns.Collection.HasCaught(fish.id) then
			pick = fish
			break
		end
	end
	pick = pick or (ns.FISH and ns.FISH[1])
	if pick then
		local _, link, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(pick.id)
		return { id = pick.id, name = pick.name, link = link, quality = quality, icon = icon }
	end
end

-- What the new catch card looks like.
function Mini.PreviewNewCatchCard(quiet)
	local l = PreviewCatch()
	return l and Mini.NewCatchCard(l, true, nil, quiet)
end

-- A catch in the raid warning's big text, after `lead`, with its sound.
local function CatchWarning(lead, l)
	if not l then
		return
	end
	local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[l.quality or 1]
	ns.RaidWarning(lead .. (color and color.hex or "|cffffffff") .. (l.name or "?") .. "|r!")
	if not (ns.db and ns.db.alertSound == false) then
		PlaySound(SOUNDKIT.RAID_WARNING)
	end
end

-- A catch new to the collection, as "Show new catches as" says: the card, the raid warning, or
-- nothing. `test` (/onecast newcard test) shows it even with Off, as the card. `progress`: as for
-- NewCatchCard.
function Mini.NewCatchAlert(l, test, progress)
	local style = ns.db and ns.db.newCatchStyle or "card"
	if style == "warning" then
		CatchWarning(L["New for your collection: "], l)
	elseif style ~= "off" or test then
		Mini.NewCatchCard(l, false, test, nil, progress)
	end
end

-- A new catch as it'll show (the preview buttons, and choosing a style).
function Mini.PreviewNewCatch()
	if ns.db and ns.db.newCatchStyle == "warning" then
		CatchWarning(L["New for your collection: "], PreviewCatch())
		return
	end
	return Mini.PreviewNewCatchCard()
end

-- What a rare catch alert looks like as a card.
function Mini.PreviewAlertCard()
	local l = PreviewCatch()
	return l and Mini.AlertCard(l, L["Rare catch!"], true)
end

-- A rare catch alert as it'll show: the card, or the raid warning, by "Show catch alerts as".
function Mini.PreviewCatchAlert()
	if ns.db and ns.db.alertStyle == "card" then
		return Mini.PreviewAlertCard()
	end
	CatchWarning(L["Caught "], PreviewCatch())
end

-- Placing the cards and the skill-up pop-up (Options > Alerts > Move): the screen dims under an
-- alignment grid, with the middle lines in gold, and a sample of each shows where it will
-- appear. Dragging one snaps its centre and top edge to the grid, and its centre to the middle
-- of the screen when it's close; Shift held, it goes exactly where it's put. Right-click puts
-- it back; Done or Escape finishes. Their places are kept with the windows' (windowPoints).
local GRID = 32        -- the grid's spacing, in the interface's units
local SNAP_MIDDLE = 12 -- how close to the middle of the screen a centre snaps to it
local mover

local function Snap(v)
	return math.floor(v / GRID + 0.5) * GRID
end

-- The grid: lines every GRID out from the middle of the screen, the two middle ones gold.
local function DrawGrid(m)
	local w, h = UIParent:GetWidth(), UIParent:GetHeight()
	if m.gridW == w and m.gridH == h then
		return
	end
	m.gridW, m.gridH = w, h
	for _, line in ipairs(m.lines or {}) do
		line:Hide()
	end
	m.lines = m.lines or {}
	local used = 0
	local function Line(vertical, at, middle)
		used = used + 1
		local t = m.lines[used] or m.grid:CreateTexture(nil, "BORDER")
		m.lines[used] = t
		t:ClearAllPoints()
		if vertical then
			t:SetPoint("TOPLEFT", m.grid, "TOPLEFT", at, 0)
			t:SetPoint("BOTTOMLEFT", m.grid, "BOTTOMLEFT", at, 0)
			t:SetWidth(middle and 2 or 1)
		else
			t:SetPoint("BOTTOMLEFT", m.grid, "BOTTOMLEFT", 0, at)
			t:SetPoint("BOTTOMRIGHT", m.grid, "BOTTOMRIGHT", 0, at)
			t:SetHeight(middle and 2 or 1)
		end
		if middle then
			t:SetColorTexture(1, 0.82, 0, 0.55)
		else
			t:SetColorTexture(1, 1, 1, 0.08)
		end
		t:Show()
		return t
	end
	local cx, cy = w / 2, h / 2
	for x = cx % GRID, w, GRID do
		Line(true, x, false)
	end
	for y = cy % GRID, h, GRID do
		Line(false, y, false)
	end
	m.middleX = Line(true, cx, true)
	Line(false, cy, true)
end

local function Cursor()
	local x, y = GetCursorPosition()
	local scale = UIParent:GetEffectiveScale()
	return x / scale, y / scale
end

-- A draggable outline over one sample. `spec`: anchor() its invisible frame, key (its place in
-- windowPoints), width and height, reset(anchor) to put it back, and title for the tooltip.
local function MoverHandle(m, spec)
	local handle = CreateFrame("Frame", nil, m, "BackdropTemplate")
	handle:SetFrameStrata("FULLSCREEN_DIALOG")
	handle:SetSize(spec.width + 8, spec.height + 8)
	handle:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
	handle:SetBackdropBorderColor(0.3, 1, 0.3, 0.9)
	handle:EnableMouse(true)

	local function Top()
		local anchor = spec.anchor()
		local left, top, width = anchor:GetLeft(), anchor:GetTop(), anchor:GetWidth()
		return left + width / 2, top
	end
	local function Place(x, top, save)
		local anchor = spec.anchor()
		anchor:ClearAllPoints()
		anchor:SetPoint("TOP", UIParent, "BOTTOMLEFT", x, top)
		if save and ns.db then
			ns.db.windowPoints = ns.db.windowPoints or {}
			ns.db.windowPoints[spec.key] = { "TOP", "BOTTOMLEFT", x, top }
		end
	end
	-- Where it goes for the cursor now: snapped unless Shift is held, and on the screen.
	local function Follow(save)
		local cx, cy = Cursor()
		local x, top = cx - handle.grabX, cy - handle.grabY
		local w, h = UIParent:GetWidth(), UIParent:GetHeight()
		local onMiddle = false
		if not IsShiftKeyDown() then
			if math.abs(x - w / 2) <= SNAP_MIDDLE then
				x, onMiddle = w / 2, true
			else
				x = w / 2 + Snap(x - w / 2)
			end
			top = h / 2 + Snap(top - h / 2)
		end
		local sw, sh = handle:GetWidth() - 8, handle:GetHeight() - 8
		x = math.max(sw / 2, math.min(w - sw / 2, x))
		top = math.max(sh, math.min(h, top))
		Place(x, top, save)
		-- The middle line lights up while it's on it.
		if m.middleX then
			m.middleX:SetColorTexture(onMiddle and 0.3 or 1, onMiddle and 1 or 0.82, onMiddle and 0.3 or 0, onMiddle and 0.9 or 0.55)
		end
	end
	handle:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then
			return
		end
		local cx, cy = Cursor()
		local x, top = Top()
		self.grabX, self.grabY = cx - x, cy - top
		self:SetScript("OnUpdate", function()
			Follow(false)
		end)
	end)
	handle:SetScript("OnMouseUp", function(self, button)
		if button == "LeftButton" and self:GetScript("OnUpdate") then
			self:SetScript("OnUpdate", nil)
			Follow(true)
		elseif button == "RightButton" then
			if ns.db and ns.db.windowPoints then
				ns.db.windowPoints[spec.key] = nil
			end
			local anchor = spec.anchor()
			anchor:ClearAllPoints()
			spec.reset(anchor)
		end
	end)
	handle:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(spec.title)
		GameTooltip:AddLine(spec.hint, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	handle:SetScript("OnLeave", GameTooltip_Hide)
	-- Let go mid-drag (Escape): kept where it was.
	function handle.Release()
		if handle:GetScript("OnUpdate") then
			handle:SetScript("OnUpdate", nil)
			Follow(true)
		end
	end
	-- Over its sample, above it.
	function handle.Over(sample)
		handle:SetSize(sample:GetWidth() + 8, sample:GetHeight() + 8) -- the card or the classic pop-up
		handle:SetFrameLevel(sample:GetFrameLevel() + 10)
		handle:ClearAllPoints()
		handle:SetPoint("CENTER", sample, "CENTER")
		handle:Show()
	end
	handle:Hide()
	return handle
end

local function CreateMover()
	local m = CreateFrame("Frame", "OneCastNewCatchMover", UIParent)
	m:SetAllPoints()
	m:SetFrameStrata("FULLSCREEN") -- over the setup and options windows
	m:EnableMouse(true) -- the world isn't clicked through it
	local dim = m:CreateTexture(nil, "BACKGROUND")
	dim:SetAllPoints()
	dim:SetColorTexture(0, 0, 0, 0.45)
	m.grid = CreateFrame("Frame", nil, m)
	m.grid:SetAllPoints()

	-- The words and Done, on a panel of their own so the grid doesn't run through them.
	local panel = CreateFrame("Frame", nil, m, "BackdropTemplate")
	panel:SetSize(560, 122)
	panel:SetPoint("CENTER", 0, -60)
	local border = Dress(panel)
	if border then
		ns.Theme.Register(border, "frame")
	end
	local help = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	help:SetPoint("TOP", 0, -18)
	help:SetWidth(520)
	help:SetSpacing(4)
	help:SetText(L["Drag the card and the skill-up pop-up to where they should appear. Right-click one to put it back."]
		.. "\n|cff9d9d9d" .. L["It snaps to the grid and the middle of the screen; hold Shift to place it freely."] .. "|r")
	local done = ns.UI.GoldButton(panel, 140, 24)
	done:SetPoint("BOTTOM", 0, 16)
	done:SetText(L["Done"])
	done:SetScript("OnClick", function()
		m:Hide()
	end)

	m.cardHandle = MoverHandle(m, { anchor = CardAnchor, key = "newCatchCard", width = CARD_WIDTH, height = CARD_HEIGHT,
		title = L["New catch card"], hint = L["Drag to move. Right-click: back to the top."],
		reset = function(anchor)
			anchor:SetPoint("TOP", UIParent, "TOP", 0, CARD_TOP)
		end })
	m.toastHandle = MoverHandle(m, { anchor = ToastAnchor, key = "skillToast", width = TOAST_WIDTH, height = TOAST_HEIGHT,
		title = L["Skill-up pop-up"], hint = L["Drag to move. Right-click: back over the mini bar, or the middle of the screen."],
		reset = function(anchor)
			anchor:SetPoint("CENTER", UIParent, "CENTER", 0, TOAST_Y)
		end })

	m:SetScript("OnShow", function(self)
		DrawGrid(self)
		local card = Mini.PreviewNewCatchCard(true)
		self.card = card
		if card then
			card.left = math.huge -- stays while it's placed
			card:EnableMouse(false)
			card:SetFrameStrata("FULLSCREEN_DIALOG") -- above the dimming
			self.cardHandle.Over(card)
		end
		local sample = ToastSample(true)
		if sample then
			self.toastHandle.Over(sample)
		end
	end)
	m:SetScript("OnHide", function(self)
		GameTooltip_Hide()
		self.cardHandle.Release()
		self.toastHandle.Release()
		self.cardHandle:Hide()
		self.toastHandle:Hide()
		ToastSample(false)
		if self.card then
			self.card:EnableMouse(true)
			self.card:SetFrameStrata("HIGH")
			self.card:Hide()
			self.card = nil
		end
	end)
	m:Hide()
	if ns.UI and ns.UI.EscapeCloses then
		ns.UI.EscapeCloses(m)
	end
	return m
end

function Mini.MoveNewCatchCard()
	-- Every card away first, so the sample's the one at the top.
	for _, c in ipairs(cards) do
		c:Hide()
	end
	if not mover then
		mover = CreateMover()
		if ns.CleanView and ns.CleanView.KeepNew then
			ns.CleanView.KeepNew() -- built while the interface is faded: it stays on screen
		end
	end
	mover:Show()
end
