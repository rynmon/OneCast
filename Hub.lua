-- OneCast hub: every OneCast window as one, with side tabs to move between them.
--
-- The stats window, tackle box, collection book, feedback and What's new stay their own
-- frames, so everything inside them works as before. The hub makes them act as one window:
-- only one is open at a time, each opens where the last one was (dragging any of them moves
-- "the window"), and a rail of side tabs on the open one's right edge switches between them.
-- Every page is the same height, and all but two the same width. The Options tab has every setting.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Hub = {}
ns.Hub = Hub

-- Escape ----------------------------------------------------------------------------------------
-- OneCast's windows stay open through Escape unless "Escape closes OneCast windows" is on: it's
-- for the game (closing its own windows, then its menu), and OneCast is open while you fish. Its
-- short-lived frames (right-click menus, the welcome), and with that setting its windows too,
-- close with Escape, one at a time, newest first, but only when none of the game's windows is open:
-- the game closes every window on its list (UISpecialFrames) at once, so those frames aren't on
-- it, and a keyboard watcher of OneCast's sees Escape (or whatever's bound to the game menu) first
-- while one is open. The watcher can't hold a key back in combat, so in combat they go on the
-- game's list after all, and come off again after.
local escapable = {} -- frame -> when it was last shown
local mainWindow = {} -- frame -> true: a OneCast window, escapable only with the setting on

local function Escapable(frame)
	return not mainWindow[frame] or (ns.db and ns.db.escapeCloses) or false
end
local watcher = CreateFrame("Frame", "OneCastEscapeWatcher", UIParent)
watcher:Hide()
watcher:SetFrameStrata("BACKGROUND") -- after anything typing or capturing a key
watcher:EnableKeyboard(true)
if not InCombatLockdown() then
	watcher:SetPropagateKeyboardInput(true)
end

local function Shown(frame)
	return frame and frame.IsShown and frame:IsShown() or false
end

-- One of the game's own windows is open: Escape is for that.
local function GameWindowOpen()
	for _, name in ipairs(UISpecialFrames or {}) do
		local frame = _G[name]
		if Shown(frame) and not (escapable[frame] and Escapable(frame)) then
			return true
		end
	end
	if GetUIPanel then
		for _, side in ipairs({ "left", "center", "right", "doublewide", "fullscreen" }) do
			local ok, panel = pcall(GetUIPanel, side)
			if ok and panel then
				return true
			end
		end
	end
	for _, name in ipairs({ "WorldMapFrame", "GameMenuFrame", "SettingsPanel", "ContainerFrameCombinedBags", "StaticPopup1" }) do
		if Shown(_G[name]) then
			return true
		end
	end
	for i = 1, 13 do
		if Shown(_G["ContainerFrame" .. i]) then
			return true
		end
	end
	return false
end

-- The OneCast window shown last, if any is.
local function Latest()
	local latest, at
	for frame, shownAt in pairs(escapable) do
		if Shown(frame) and Escapable(frame) and (not at or shownAt > at) then
			latest, at = frame, shownAt
		end
	end
	return latest
end

local function UpdateWatcher()
	if InCombatLockdown() then
		return
	end
	watcher:SetShown(Latest() ~= nil)
end

local function IsEscape(key)
	return key == "ESCAPE" or GetBindingAction(key) == "TOGGLEGAMEMENU"
end

watcher:SetScript("OnKeyDown", function(self, key)
	if InCombatLockdown() or not IsEscape(key) then
		return -- through to the game, as every other key goes
	end
	local frame = not GameWindowOpen() and Latest()
	if not frame then
		return
	end
	-- This one's OneCast's: held back from the game, and the window closed.
	self:SetPropagateKeyboardInput(false)
	frame:Hide()
	C_Timer.After(0, function()
		if not InCombatLockdown() then
			self:SetPropagateKeyboardInput(true)
		end
		UpdateWatcher()
	end)
end)

-- Combat: OneCast's windows on the game's list, which closes them with the rest; after, off again.
local combatEvents = CreateFrame("Frame")
combatEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
combatEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
combatEvents:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then
		watcher:Hide()
		for frame in pairs(escapable) do
			if frame:GetName() and Escapable(frame) then
				tinsert(UISpecialFrames, frame:GetName())
			end
		end
	else
		for i = #UISpecialFrames, 1, -1 do
			local frame = _G[UISpecialFrames[i]]
			if frame and escapable[frame] then
				table.remove(UISpecialFrames, i)
			end
		end
		watcher:SetPropagateKeyboardInput(true)
		UpdateWatcher()
	end
end)

-- `frame` closes with Escape, as the game's own windows do, but on its own. `main`: one of
-- OneCast's windows, which closes so only with "Escape closes OneCast windows" on.
function ns.UI.EscapeCloses(frame, main)
	mainWindow[frame] = main or nil
	if escapable[frame] then
		UpdateWatcher()
		return
	end
	escapable[frame] = 0
	frame:HookScript("OnShow", function(self)
		escapable[self] = GetTime()
		UpdateWatcher()
	end)
	frame:HookScript("OnHide", function()
		UpdateWatcher()
	end)
	if frame:IsShown() then
		escapable[frame] = GetTime()
		UpdateWatcher()
	end
end

-- The setting changed: the watcher on or off to match.
ns.UI.UpdateEscape = UpdateWatcher

local TAB_SIZE, TAB_GAP = 32, 14
local GROUP_GAP = 14 -- more, between one group of tabs and the next
local RAIL_TOP = 48 -- below the window's title bar
local RAIL_TOP_LEFT = 72 -- below the portrait, on the left

-- The pages. `open` shows that panel; the panel registers itself with Attach.
local PAGES = ns.Retranslate({
	{ key = "session", hint = "/onecast stats", label = L["Session stats"], icon = "Interface\\Icons\\INV_Misc_Fish_68",
		open = function() ns.Stats.Show() end },
	{ key = "plan", hint = "/onecast plan", label = L["Plan my session"], icon = "Interface\\Icons\\INV_Misc_Map_01",
		open = function() ns.Plan.ShowPage() end },
	{ key = "biting", hint = "/onecast biting", label = L["What's biting now"], icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
		open = function() ns.Biting.ShowPage() end },
	{ key = "tackle", hint = "/onecast tackle", label = L["Tackle box"], icon = 466035,
		open = function() ns.TackleBox.ShowWindow() end },
	{ key = "wardrobe", hint = "/onecast wardrobe", label = L["Fishing wardrobe"], item = 19972, icon = "Interface\\Icons\\INV_Helmet_31",
		open = function() ns.Wardrobe.Show() end },
	{ key = "collection", hint = "/onecast book", label = L["Fishing collection"], icon = "Interface\\Icons\\INV_Misc_Book_09",
		open = function() ns.Book.Show() end },
	{ key = "journey", hint = "/onecast journey", label = L["Fisherman's journey"], item = 16083, icon = "Interface\\Icons\\Trade_Fishing",
		open = function() ns.Journey.Show() end },
	{ key = "achievements", hint = "/onecast achievements", label = L["Fishing achievements"], icon = "Interface\\Icons\\INV_Crown_01",
		open = function() ns.Achievements.ShowPage() end },
	{ key = "log", hint = "/onecast log", label = L["Fishing log"], icon = "Interface\\Icons\\INV_Misc_Book_11",
		open = function() ns.Log.ShowPage() end },
	{ key = "camp", hint = "/onecast camp", label = L["Camp"], item = 279966, icon = "Interface\\Icons\\INV_Misc_Bag_EnchantedRunecloth",
		open = function() ns.Camp.ShowPage() end },
	{ key = "contest", hint = "/onecast contest", label = L["Fishing Extravaganza"], item = 19807, icon = "Interface\\Icons\\INV_Misc_Fish_18",
		open = function() ns.Extravaganza.ShowPage() end },
	{ key = "feedback", hint = "/onecast feedback", label = L["Feedback and data report"], icon = "Interface\\Icons\\INV_Letter_15",
		open = function() ns.Feedback.Show() end },
	{ key = "news", hint = "/onecast new", label = L["What's new"], icon = "Interface\\Icons\\INV_Misc_Note_01",
		open = function() ns.WhatsNew.Show() end },
	{ key = "options", hint = "/onecast", label = L["Options"], icon = "Interface\\Icons\\INV_Misc_Gear_01",
		open = function() Hub.ShowOptions() end },
})

local pagesByKey = {} -- key -> PAGES entry
for _, def in ipairs(PAGES) do
	pagesByKey[def.key] = def
end

-- The side tabs, top to bottom: the pages each holds, and whether a new group starts with it. Pages
-- that share a tab (its label and icon its own) have tabs of their own along their tops.
local TABS = ns.Retranslate({
	{ key = "session", pages = { "session" } },
	{ key = "plan", pages = { "plan" } },
	{ key = "biting", pages = { "biting" } },
	{ key = "tackle", pages = { "tackle" }, group = true },
	{ key = "wardrobe", pages = { "wardrobe" } },
	{ key = "collection", pages = { "collection" }, group = true },
	{ key = "progress", pages = { "journey", "achievements", "log" }, label = L["Journey, achievements and log"] },
	{ key = "camp", pages = { "camp" }, group = true },
	{ key = "contest", pages = { "contest" } },
	{ key = "about", pages = { "news", "feedback" }, label = L["What's new and feedback"], group = true },
	{ key = "options", pages = { "options" } },
})
local tabByPage = {} -- a page's key -> its TABS entry
for _, tab in ipairs(TABS) do
	for _, key in ipairs(tab.pages) do
		tabByPage[key] = tab
	end
end
-- What each shared page's own tab says, where its name is too long or its version's in it.
local SHORT = ns.Retranslate({ achievements = L["Achievements"], feedback = L["Feedback"] })

local panels = {}    -- frame -> its page's key
local active         -- the panel open now
local rail

-- Where the window's top-left corner is, in UIParent's units, shared by every panel.
local function SavedPoint()
	return ns.db and ns.db.windowPoints and ns.db.windowPoints.hub
end

local function SavePoint(frame)
	local left, top, scale = frame:GetLeft(), frame:GetTop(), frame:GetScale()
	if not (left and top and scale and ns.db) then
		return
	end
	ns.db.windowPoints = ns.db.windowPoints or {}
	ns.db.windowPoints.hub = { left * scale, top * scale }
end

local function PlaceAtPoint(frame)
	local point = SavedPoint()
	local scale = frame:GetScale() or 1
	if not point then
		SavePoint(frame) -- the first panel opened sets where the window is
		return
	end
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", point[1] / scale, point[2] / scale)
end

-- The rail ----------------------------------------------------------------------------------

-- The page open now, by its key.
local function CurrentKey()
	return active and panels[active]
end

-- A green dot on a tab with something waiting: findings to share, a version not yet read.
local BADGES = {
	feedback = function()
		return ns.Report and ns.Report.Waiting()
	end,
	news = function()
		return ns.db and ns.db.seenVersion ~= ns.VERSION
	end,
}

local function Waiting(page)
	local badge = BADGES[page]
	return badge and not (ns.db and ns.db.tabBadges == false) and badge() and true or false
end

-- A side tab has a dot for any of its pages; the pages' own tabs say which.
function Hub.UpdateBadges()
	if not (rail and rail:IsShown()) then
		return
	end
	for _, tab in ipairs(rail.tabs) do
		local any = false
		for _, page in ipairs(tab.pages) do
			any = any or Waiting(page)
		end
		tab.badge:SetShown(any)
	end
	for _, b in ipairs(active and active.sharedTabs or {}) do
		b.badge:SetShown(Waiting(b.page))
	end
end

-- Open a side tab: its one page; or of several, the one last open. A version you haven't read comes
-- first, as its dot goes once you've seen it (Feedback's stays until you share your report).
local function OpenTab(tab)
	local page = ns.db and ns.db.tabPage and ns.db.tabPage[tab.key]
	if tabByPage[page] ~= tab then
		page = tab.pages[1]
	end
	if tabByPage.news == tab and Waiting("news") then
		page = "news"
	end
	pagesByKey[page].open()
end

-- The tabs along the top of a page that shares its side tab, as the wardrobe's: one for each page.
local function AddSharedTabs(frame, page)
	local shared = tabByPage[page] and tabByPage[page].pages or {}
	if #shared < 2 then
		return
	end
	frame.Tabs = {}
	for i, key in ipairs(shared) do
		local name = frame:GetName() and frame:GetName() .. "Tab" .. i
		local b = ns.UI.TryCreate("Button", name, frame, "PanelTopTabButtonTemplate")
			or CreateFrame("Button", name, frame, "UIPanelButtonTemplate")
		ns.Theme.Register(b, "button")
		b:SetID(i)
		b:SetText(SHORT[key] or pagesByKey[key].label)
		b:SetWidth(math.max(90, (b:GetTextWidth() or 0) + 34))
		if i == 1 then
			b:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 66, -60) -- on the inset's edge, clear of the portrait
		else
			b:SetPoint("LEFT", frame.Tabs[i - 1], "RIGHT", 2, 0)
		end
		b.badge = b:CreateTexture(nil, "OVERLAY", nil, 7)
		b.badge:SetSize(10, 10)
		b.badge:SetPoint("CENTER", b, "TOPRIGHT", -10, -8)
		b.badge:SetTexture("Interface\\COMMON\\Indicator-Green")
		b.badge:Hide()
		b.page = key
		b:SetScript("OnClick", function()
			if key ~= page then
				PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
				pagesByKey[key].open()
			end
		end)
		frame.Tabs[i] = b
	end
	frame.sharedTabs = frame.Tabs
	for i, key in ipairs(shared) do
		if key == page then
			if PanelTemplates_SetNumTabs and PanelTemplates_SetTab and frame:GetName() then
				PanelTemplates_SetNumTabs(frame, #shared)
				PanelTemplates_SetTab(frame, i)
			else
				frame.selectedTab = i
			end
		end
	end
	-- The page's line about itself goes after them.
	if frame.summary then
		frame.summary:ClearAllPoints()
		frame.summary:SetPoint("LEFT", frame.Tabs[#shared], "RIGHT", 12, 0)
		frame.summary:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
		frame.summary:SetJustifyH("LEFT")
		frame.summary:SetWordWrap(false)
	end
end

local function UpdateTabs()
	if not (rail and active) then
		return
	end
	local current = CurrentKey()
	Hub.LayoutTabs()
	for _, tab in ipairs(rail.tabs) do
		tab:SetChecked(tabByPage[current] == tab.def)
	end
	if current and ns.db then
		if tabByPage[current] and #tabByPage[current].pages > 1 then
			ns.db.tabPage = ns.db.tabPage or {}
			ns.db.tabPage[tabByPage[current].key] = current
		end
		ns.db.lastPage = current -- for the key binding that reopens the window
	end
	Hub.UpdateBadges()
end
Hub.UpdateTabs = UpdateTabs

-- Side tabs you've hidden (right-click one): ns.db.hiddenTabs[key] = true. Options can't be
-- hidden, so every tab's menu can always bring the rest back.
local function TabHidden(key)
	return key ~= "options" and ns.db and ns.db.hiddenTabs and ns.db.hiddenTabs[key] or false
end

-- The tabs down the rail, closing up around the hidden ones. Hiding goes at once, even the open
-- page's tab: the page itself stays open, and its command and key binding still open it.
function Hub.LayoutTabs()
	if not rail then
		return
	end
	local y, newGroup = 0, false
	for _, tab in ipairs(rail.tabs) do
		local shown = not TabHidden(tab.key)
		tab:SetShown(shown)
		newGroup = newGroup or tab.def.group -- a hidden tab's gap goes to the next on show
		if shown then
			y = y + (newGroup and y > 0 and GROUP_GAP or 0)
			newGroup = false
			tab:ClearAllPoints()
			tab:SetPoint("TOPLEFT", 0, -y)
			y = y + TAB_SIZE + TAB_GAP
		end
	end
	rail:SetHeight(math.max(TAB_SIZE, y))
end

-- The side tabs on show, top to bottom, and the open page's place among them: for paging with
-- a controller's triggers.
function Hub.SideTabs()
	local list, current = {}, nil
	if not rail then
		return list, nil
	end
	local key = CurrentKey()
	for _, tab in ipairs(rail.tabs) do
		if tab:IsShown() then
			list[#list + 1] = tab
			if tabByPage[key] == tab.def then
				current = #list
			end
		end
	end
	return list, current
end

function Hub.Rail()
	return rail
end

local function HiddenCount()
	local n = 0
	for _, tab in ipairs(TABS) do
		n = n + (TabHidden(tab.key) and 1 or 0)
	end
	return n
end

local function TabMenu(tab)
	local entries = {}
	if tab.key ~= "options" then
		entries[#entries + 1] = { L["Hide this tab"], function()
			ns.db.hiddenTabs = ns.db.hiddenTabs or {}
			ns.db.hiddenTabs[tab.key] = true
			ns.Print(tab.label .. L[" tab hidden. Bring it back in Options > Side tabs."])
			Hub.LayoutTabs()
			Hub.RefreshOptions()
		end }
	end
	local hidden = HiddenCount()
	if hidden > 0 then
		entries[#entries + 1] = { string.format(L["Show hidden tabs (%d)"], hidden), function()
			ns.db.hiddenTabs = nil
			Hub.LayoutTabs()
			Hub.RefreshOptions()
		end }
	end
	if #entries > 0 and ns.UI and ns.UI.ShowMenu then
		ns.UI.ShowMenu(tab.label, entries)
	end
end

local function CreateRail()
	local r = CreateFrame("Frame", "OneCastHubTabs", UIParent)
	r:SetSize(TAB_SIZE, #TABS * (TAB_SIZE + TAB_GAP))
	r:Hide()
	r.tabs = {}
	for i, def in ipairs(TABS) do
		local first = pagesByKey[def.pages[1]] -- its icon, and its label if it's the only page
		-- After the spellbook's side tabs: an icon on a tab-shaped backing, lit when chosen.
		local tab = CreateFrame("CheckButton", nil, r)
		tab:SetSize(TAB_SIZE, TAB_SIZE)
		tab.padMore = L["Hide tab"] -- with a controller, X opens its menu
		tab:SetPoint("TOPLEFT", 0, -(i - 1) * (TAB_SIZE + TAB_GAP))
		local back = tab:CreateTexture(nil, "BACKGROUND")
		back:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
		back:SetSize(64, 64)
		back:SetPoint("TOPLEFT", -3, 11)
		tab.back = back
		local icon = tab:CreateTexture(nil, "ARTWORK")
		icon:SetAllPoints()
		icon:SetTexture((first.item and C_Item.GetItemIconByID(first.item)) or first.icon)
		icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		tab.icon = icon
		-- Built as textures with their blend mode set on them: the client ignores the blend mode
		-- argument to SetCheckedTexture, and the glow's black centre then hides the icon.
		local hover = tab:CreateTexture(nil, "HIGHLIGHT")
		hover:SetAllPoints()
		hover:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
		hover:SetBlendMode("ADD")
		local chosen = tab:CreateTexture(nil, "OVERLAY")
		chosen:SetAllPoints()
		chosen:SetTexture("Interface\\Buttons\\CheckButtonHilight")
		chosen:SetBlendMode("ADD")
		tab:SetCheckedTexture(chosen)
		local checked = tab.GetCheckedTexture and tab:GetCheckedTexture()
		if checked then
			checked:SetBlendMode("ADD")
		end
		tab.badge = tab:CreateTexture(nil, "OVERLAY", nil, 7)
		tab.badge:SetSize(10, 10)
		tab.badge:SetPoint("CENTER", tab, "TOPRIGHT", -3, -3)
		tab.badge:SetTexture("Interface\\COMMON\\Indicator-Green")
		tab.badge:Hide()
		tab.def, tab.key, tab.pages, tab.label = def, def.key, def.pages, def.label or first.label
		tab:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		tab:SetScript("OnClick", function(self, button)
			if button == "RightButton" then
				self:SetChecked(not self:GetChecked()) -- a right-click doesn't choose the tab
				TabMenu(self)
				UpdateTabs()
				return
			end
			PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
			Hub.TourSeen()
			OpenTab(def)
			UpdateTabs()
		end)
		tab:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.label)
			for _, page in ipairs(def.pages) do
				GameTooltip:AddLine(L["Also "] .. pagesByKey[page].hint, 0.6, 0.8, 1)
			end
			local key = GetBindingKey and GetBindingKey("ONECAST_WINDOW")
			if key then
				GameTooltip:AddLine(key .. L[" opens the page you last used"], 0.6, 0.8, 1)
			end
			GameTooltip:AddLine(def.key == "options" and L["Right-click: show hidden tabs"]
				or L["Right-click: hide this tab"], 0.6, 0.6, 0.6)
			GameTooltip:Show()
		end)
		tab:SetScript("OnLeave", GameTooltip_Hide)
		r.tabs[i] = tab
	end
	return r
end

-- Panels ------------------------------------------------------------------------------------

-- A resize grip in a page's bottom-right corner: dragging it scales the whole window.
local function AddGrip(frame)
	local grip = CreateFrame("Button", nil, frame)
	grip:SetSize(14, 14)
	grip:SetPoint("BOTTOMRIGHT", -4, 6)
	grip:SetFrameLevel((frame:GetFrameLevel() or 0) + 10)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip.gamepadSkip = true
	if ns.Controller then
		ns.Controller.NoStop(grip)
	end
	grip:SetScript("OnMouseDown", function()
		if ns.db and ns.db.lockWindow then
			return
		end
		local startX = GetCursorPosition() / UIParent:GetEffectiveScale()
		local startWidth = frame:GetWidth() * frame:GetScale()
		grip:SetScript("OnUpdate", function()
			local x = GetCursorPosition() / UIParent:GetEffectiveScale()
			ns.Stats.SetScale((startWidth + x - startX) / frame:GetWidth() / ns.TextScale() * 100, true)
		end)
	end)
	grip:SetScript("OnMouseUp", function()
		if not grip:GetScript("OnUpdate") then
			return
		end
		grip:SetScript("OnUpdate", nil)
		ns.Stats.SetScale(frame:GetScale() / ns.TextScale() * 100)
	end)
	grip:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L["Drag to resize"])
		GameTooltip:AddLine(L["Resizes every page of the window. Also Ctrl + mouse wheel over the stats page."], 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	grip:SetScript("OnLeave", GameTooltip_Hide)
	-- Closed mid-drag (Escape, a tab): the drag ends at the size reached, rather than running on.
	frame:HookScript("OnHide", function()
		if grip:GetScript("OnUpdate") then
			grip:SetScript("OnUpdate", nil)
			ns.Stats.SetScale(frame:GetScale() / ns.TextScale() * 100)
		end
	end)
	frame.grip = grip
end

-- A panel becomes part of the window, as the page `key`.
function Hub.Attach(key, frame)
	panels[frame] = key
	AddSharedTabs(frame, key)
	ns.UI.CloseOwn(frame) -- its X works in combat too
	ns.UI.EscapeCloses(frame, true)
	if ns.CleanView then
		ns.CleanView.KeepNew() -- built while the interface is faded: it stays on screen
	end
	frame:SetClampedToScreen(true)
	AddGrip(frame)
	-- A locked window doesn't move.
	local startDrag = frame:GetScript("OnDragStart")
	frame:SetScript("OnDragStart", function(self, ...)
		if ns.db and ns.db.lockWindow then
			return
		end
		if startDrag then
			startDrag(self, ...)
		end
	end)
	frame:HookScript("OnShow", function(self)
		Hub.Activate(self)
	end)
	frame:HookScript("OnHide", function(self)
		if active == self then
			active = nil
			if rail then
				rail:Hide()
			end
		end
	end)
	-- Dragging any panel moves the whole window.
	frame:HookScript("OnDragStop", function(self)
		SavePoint(self)
	end)
	if ns.Controller then
		ns.Controller.Navigate(frame)
	end
	if frame:IsShown() then
		Hub.Activate(frame)
	end
end

-- A panel opened: it takes the window's place, and the one it replaces closes.
function Hub.Activate(frame)
	local previous = active
	active = frame
	frame:SetScale(Hub.Scale())
	PlaceAtPoint(frame)
	if previous and previous ~= frame and previous:IsShown() then
		previous:Hide()
	end
	rail = rail or CreateRail()
	local inPage = ns.Controller and ns.Controller.Native() and not InCombatLockdown()
	rail:SetParent(inPage and frame or UIParent)
	rail.inPage = inPage and frame or nil
	Hub.UpdateSide()
	rail:SetScale(inPage and 1 or (frame:GetScale() or 1))
	rail:SetFrameStrata(frame:GetFrameStrata() or "DIALOG")
	rail:SetFrameLevel((frame:GetFrameLevel() or 0) + 20)
	rail:SetAlpha(1)
	rail:Show()
	Hub.UpdateLock()
	UpdateTabs()
	if ns.db and not ns.db.hubTourSeen then
		Hub.ShowTour()
	end
end

-- The lock: no grip on a locked window.
function Hub.UpdateLock()
	local locked = ns.db and ns.db.lockWindow
	for frame in pairs(panels) do
		if frame.grip then
			frame.grip:SetShown(not locked)
		end
	end
end

-- For the stats page fading while fishing: the tabs fade with it, and hovering them counts.
function Hub.SetTabsAlpha(frame, alpha)
	if rail and active == frame then
		rail:SetAlpha(alpha)
	end
end

function Hub.IsMouseOverTabs()
	return rail and rail:IsShown() and rail:IsMouseOver() or false
end

-- A page's name, by its tab's key.
function Hub.Label(key)
	return pagesByKey[key] and pagesByKey[key].label or ""
end

-- Open a page by its key.
function Hub.Open(key)
	local def = pagesByKey[key] or pagesByKey.session
	def.open()
end

-- The key binding: close the window, or open it on the page last used.
function Hub.Toggle()
	if Hub.IsOpen() then
		active:Hide()
	else
		Hub.Open(ns.db and ns.db.lastPage or "session")
	end
end

function OneCast_ToggleWindow()
	Hub.Toggle()
end

-- The first time the window opens: a note by the tabs saying what they are.
local tour
function Hub.ShowTour()
	if not rail then
		return
	end
	if not tour then
		tour = CreateFrame("Frame", "OneCastHubTour", rail, "BackdropTemplate")
		tour:SetSize(220, 96)
		tour:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 } })
		tour:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
		tour:SetBackdropBorderColor(1, 0.82, 0)
		tour.title = tour:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		tour.title:SetPoint("TOPLEFT", 12, -10)
		tour.title:SetText(L["One window for OneCast"])
		tour.text = tour:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
		tour.text:SetPoint("TOPLEFT", tour.title, "BOTTOMLEFT", 0, -4)
		tour.text:SetWidth(196)
		tour.text:SetJustifyH("LEFT")
		tour.text:SetText(L["These tabs switch pages: stats, tackle box, collection, Camp, the Extravaganza, feedback, What's new and options. Hover one to see which."])
		local ok = CreateFrame("Button", nil, tour, "UIPanelButtonTemplate")
		ok:SetSize(70, 20)
		ok:SetPoint("BOTTOMRIGHT", -8, 8)
		ok:SetText(L["Got it"])
		ok:SetScript("OnClick", function()
			Hub.TourSeen()
		end)
		tour.ok = ok
	end
	tour:ClearAllPoints()
	if Hub.Side() == "left" then
		tour:SetPoint("TOPRIGHT", rail, "TOPLEFT", -8, 0)
	else
		tour:SetPoint("TOPLEFT", rail, "TOPRIGHT", 8, 0)
	end
	tour:Show()
end

function Hub.TourSeen()
	if ns.db then
		ns.db.hubTourSeen = true
	end
	if tour then
		tour:Hide()
	end
end

-- Through a /reload, the page that was open opens again.
local hubEvents = CreateFrame("Frame")
hubEvents:RegisterEvent("PLAYER_LOGOUT")
hubEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
hubEvents:SetScript("OnEvent", function(_, event, isLogin, isReload)
	if not ns.db then
		return
	end
	if event == "PLAYER_LOGOUT" then
		ns.db.reopenPage = Hub.IsOpen() and CurrentKey() or nil
	elseif event == "PLAYER_ENTERING_WORLD" then
		local page = ns.db.reopenPage
		ns.db.reopenPage = nil
		if isReload and page then
			C_Timer.After(0.5, function()
				Hub.Open(page)
			end)
		end
	end
end)

-- The window's scale, for every page: the "Window scale" setting (statsScale, from when only the
-- stats window had one).
function Hub.Scale()
	return (ns.db and ns.db.statsScale or 100) / 100 * ns.TextScale() -- with "Larger text" on top
end

-- The scale changed: the open page and its tabs follow, its top-left corner staying put.
function Hub.SetScale(scale)
	if not active then
		return
	end
	active:SetScale(scale)
	PlaceAtPoint(active)
	if rail then
		rail:SetScale(rail.inPage and 1 or scale) -- inside the page, it scales with it
	end
end

-- "left" or "right": the side of the window the tabs are on.
function Hub.Side()
	return ns.db and ns.db.tabSide == "left" and "left" or "right"
end

-- Put the tabs on the chosen side of the open panel, the tab art facing the window.
function Hub.UpdateSide()
	if not (rail and active) then
		return
	end
	local left = Hub.Side() == "left"
	-- The window stops at the screen's edge with its tabs still on screen.
	active:SetClampRectInsets(left and -TAB_SIZE or 0, left and 0 or TAB_SIZE, 0, 0)
	rail:ClearAllPoints()
	if left then
		-- Lower on the left, clear of the window's round portrait.
		rail:SetPoint("TOPRIGHT", active, "TOPLEFT", 0, -RAIL_TOP_LEFT)
	else
		rail:SetPoint("TOPLEFT", active, "TOPRIGHT", 0, -RAIL_TOP)
	end
	for _, tab in ipairs(rail.tabs) do
		tab.back:ClearAllPoints()
		if left then
			tab.back:SetPoint("TOPRIGHT", 3, 11)
			tab.back:SetTexCoord(1, 0, 0, 1)
		else
			tab.back:SetPoint("TOPLEFT", -3, 11)
			tab.back:SetTexCoord(0, 1, 0, 1)
		end
	end
end

-- True while any panel of the window is open.
function Hub.IsOpen()
	return active ~= nil and active:IsShown()
end

-- Options ---------------------------------------------------------------------------------
-- Every OneCast setting, in the window, a category at a time: built from its description in
-- OneCast.lua (ns.OPTIONS, OPTION_CHOICES, OPTION_MAIN, OPTION_PAGES), each row one of the settings
-- made there, as the chat commands use. The cast key is set here too, with the game's own binding (Onboarding.lua).

local OPTIONS_WIDTH, ROW, HEADER, GAP = ns.UI.PAGE_WIDTH, 24, 26, 8
local EDGE = 10
local INDENT = 16 -- settings that belong to the one above
-- Every label starts where a checkbox's does, and every value sits in the same place with its
-- arrows, so the rows line up down the page.
local LABEL_LEFT = 2 + ROW + 4 -- after a checkbox: its inset, its size, a gap
local VALUE_WIDTH = 140 -- the least a choice's value gets: a longer choice widens it (FitValue)
-- The arrows' whole width, so a slider starts where a row's first arrow does.
local CONTROL_WIDTH = 2 + 22 + 2 + VALUE_WIDTH + 2 + 22
local MENU_FROM = 6 -- choices: a list this long is picked from a menu, a shorter one stepped through
local MIN_LETTERS = 2 -- to search for
local REST = 0.1 -- seconds the mouse rests on a row before Details follows it, so it can cross others
local CHANGED_ROWS = 6 -- of a page's changed settings, at the foot of Details, before they scroll
-- Settings that change the window itself apply when the slider is let go, not while dragging:
-- the window scale would otherwise resize the page under the mouse.
local APPLY_ON_RELEASE = { statsScale = true }

local optionsFrame

local function Setting(key)
	return ns.optionSettings and ns.optionSettings[key]
end

-- The side tabs as settings: "tab:" and the tab's key, ticked while it shows.
local function TabOf(key)
	return key:match("^tab:(.+)$")
end

local function OptionValue(key, char)
	if TabOf(key) then
		return not TabHidden(TabOf(key))
	end
	local setting = Setting(key)
	if setting then
		return setting:GetValue()
	end
	local store = char and OneCastCharDB or ns.db
	return store and store[key]
end

local function SetOption(key, value)
	if TabOf(key) then
		ns.db.hiddenTabs = ns.db.hiddenTabs or {}
		ns.db.hiddenTabs[TabOf(key)] = not value or nil
		Hub.LayoutTabs()
		return
	end
	local setting = Setting(key)
	if setting then
		setting:SetValue(value)
	elseif ns.db then
		ns.db[key] = value
	end
end

-- A setting's default (`spec`: its entry in OPTIONS or OPTION_CHOICES), and whether it's been changed.
local function DefaultOf(key, spec)
	if TabOf(key) then
		return true
	end
	return (spec.char and ns.CHAR_DEFAULTS or ns.DEFAULTS or {})[key]
end

local function IsChanged(key, spec)
	local default = DefaultOf(key, spec)
	return default ~= nil and OptionValue(key, spec.char) ~= default
end

-- The page in three parts: categories down the left, the chosen one's settings in the middle
-- (one compact row each, white labels, gold section headers), and on the right, whatever setting
-- the mouse is over: its full description, its value, its default and its chat command, over the
-- page's changed settings. A search over the categories gathers matching rows from every page.
local NAV_WIDTH, DETAIL_WIDTH, PANE_GAP = 168, 226, 12
local LIST_WIDTH = OPTIONS_WIDTH - 10 - 2 * EDGE - NAV_WIDTH - DETAIL_WIDTH - 2 * PANE_GAP
local NAV_ROW = 34
local CATEGORY = {
	General = { icon = "Interface\\Icons\\INV_Misc_Gear_01", blurb = L["How OneCast looks, and what it shows where."] },
	Fishing = { icon = "Interface\\Icons\\Trade_Fishing", blurb = L["How you cast and reel, your pole and fishing gear, and your lures."] },
["Loot and selling"] = { icon = "Interface\\Icons\\INV_Misc_Bag_10", blurb = L["What happens to your catch: looting it, room for it, and what it's worth or sells for."] },
	["While fishing"] = { icon = "Interface\\Icons\\INV_Misc_Horn_01", blurb = L["What you see and hear with your line out: your bobber marked, the splash over everything else, and less in the way of the water."] },
	Controller = { icon = "Interface\\Icons\\INV_Misc_EngGizmos_17", blurb = L["Fish with a controller: the button that casts and reels, the one that opens OneCast, prompts and rumble."] },
	Accessibility = { icon = "Interface\\Icons\\INV_Misc_Spyglass_03", blurb = L["Bigger text and controller buttons, shaded rows, and calmer windows with less moving."] },
	["Side tabs"] = { icon = "Interface\\Icons\\INV_Misc_Note_02", blurb = L["Which of the window's tabs show, and on which side of it."] },
	["Stats and sessions"] = { icon = "Interface\\Icons\\INV_Misc_Book_09", blurb = L["When the stats window, mini bar and catch window open and close, the window lock, and when a fishing session starts and ends."] },
	["Alerts"] = { icon = "Interface\\Icons\\INV_Misc_Bell_01", blurb = L["How OneCast tells you about rare and wanted catches, new ones for your collection and skill-ups (cards or raid warnings, where you place them), and its reminders."] },
}

-- A row's name as a button: a stop for a controller in line with the checkboxes (the D-pad only
-- moves to controls in the direction pressed, and a row's arrows are far over on the right). A
-- (or a click) moves to the next choice or step, X (or a right-click) to the one before.
local function NameButton(line, controls, step, enter, leave, rowClick)
	local b = CreateFrame("Button", nil, line)
	b:SetSize(ROW, ROW)
	b:SetPoint("LEFT", 2, 0)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnClick", function(_, button)
		step(button == "RightButton" and -1 or 1)
	end)
	b:SetScript("OnEnter", enter)
	b:SetScript("OnLeave", leave)
	b.padAdjust = true -- with a controller: left and right change it
	-- The mouse: on a row of choices, a click anywhere on the name does the same.
	if rowClick then
		line:SetScript("OnMouseUp", function(_, button)
			if b:IsEnabled() and (button == "LeftButton" or button == "RightButton") then
				step(button == "RightButton" and -1 or 1)
			end
		end)
	end
	local C = ns.Controller
	if C then
		-- With a controller: up and down move between rows, left and right change this one.
		C.Adjust(b, function() step(-1) end, function() step(1) end)
		-- Only the small stop is one: not the row, its arrows or its slider.
		C.NoStop(line)
		for _, control in ipairs(controls) do
			C.NoStop(control)
		end
	end
	return b
end

-- With a controller, how to change a row from its name.
local function PadHint(tooltip)
	local C = ns.Controller
	if not (C and C.Native and C.Native()) then
		return tooltip
	end
	return (tooltip or "") .. "\n\n" .. C.Glyph("PADDLEFT") .. " " .. C.Glyph("PADDRIGHT") .. L["  change it"]
end

local function CreateOptions()
	local UI = ns.UI
	local f, inset = UI.CreatePage("OneCastOptionsWindow", L["Options"], "Interface\\Icons\\INV_Misc_Gear_01")

	-- Right of the portrait, above the inset.
	f.status = f:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.status:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 62, 6)
	f.status:SetPoint("RIGHT", inset, "RIGHT", -6, 0)
	f.status:SetJustifyH("LEFT")
	local content = inset
	f.content = content

	local byKey = {}
	for _, opt in ipairs(ns.OPTIONS or {}) do
		byKey[opt.key] = opt
	end
	-- And one for each side tab that can be hidden.
	local tabKeys = {}
	for _, tab in ipairs(TABS) do
		if tab.key ~= "options" then
			local key = "tab:" .. tab.key
			tabKeys[#tabKeys + 1] = key
			byKey[key] = { key = key, label = tab.label or pagesByKey[tab.pages[1]].label,
				tooltip = L["Shows this tab beside the window. Hidden, its pages still open by their commands, key bindings and the minimap menu."] }
		end
	end
	local choices = ns.OPTION_CHOICES or {}
	local parents = ns.OPTION_PARENT or {}

	-- The details on the right, as the window's other pages: a header, a card with the setting's
	-- name and what it does, and under it a row each for its value now and its chat command.
	local detail = CreateFrame("Frame", nil, content)
	detail:SetPoint("TOPRIGHT", -EDGE, -GAP)
	detail:SetPoint("BOTTOMRIGHT", -EDGE, EDGE)
	detail:SetWidth(DETAIL_WIDTH)
	local detailHeader = UI.SectionHeader(detail, 0)
	detailHeader:ClearAllPoints()
	detailHeader:SetPoint("TOPLEFT")
	detailHeader:SetPoint("TOPRIGHT")
	detailHeader.text:SetText(L["Details"])
	detail.reset = UI.HeaderButton(detailHeader)
	detail.reset:SetPoint("RIGHT", -4, 0)
	detail.reset:SetLabel(nil, L["Reset this one"])
	detail.reset:Hide()
	local card = UI.Card(detail)
	card:SetPoint("TOPLEFT", 0, -HEADER - 2)
	card:SetPoint("TOPRIGHT", 0, -HEADER - 2)
	detail.card = card
	local inner = DETAIL_WIDTH - 28
	detail.title = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	detail.title:SetPoint("TOPLEFT", 14, -10)
	detail.title:SetWidth(inner)
	detail.title:SetJustifyH("LEFT")
	detail.title:SetWordWrap(true)
	detail.text = card:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	detail.text:SetPoint("TOPLEFT", detail.title, "BOTTOMLEFT", 0, -6)
	detail.text:SetWidth(inner)
	detail.text:SetJustifyH("LEFT")
	detail.text:SetWordWrap(true)
	detail.text:SetSpacing(3)
	detail.text:SetTextColor(0.85, 0.85, 0.85)
	local function DetailRow(index)
		local row = CreateFrame("Frame", nil, detail)
		UI.RowBackground(row, index)
		row.text = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
		row.text:SetPoint("TOPLEFT", 10, -5)
		row.text:SetWidth(DETAIL_WIDTH - 20)
		row.text:SetJustifyH("LEFT")
		row.text:SetWordWrap(true)
		return row
	end
	detail.nowRow, detail.defaultRow, detail.cmdRow = DetailRow(1), DetailRow(2), DetailRow(3)
	detail.now, detail.default, detail.cmd = detail.nowRow.text, detail.defaultRow.text, detail.cmdRow.text
	f.detail = detail

	-- At its foot: the page's changed settings. Click one to go to it.
	local CHANGED_TOP = UI.PAGE_HEIGHT - 88 - GAP - EDGE - CHANGED_ROWS * UI.LINE_HEIGHT
	local changedHeader = UI.SectionHeader(detail, 0)
	changedHeader:ClearAllPoints()
	changedHeader:SetPoint("TOPLEFT", 0, -CHANGED_TOP + HEADER + 2)
	changedHeader:SetPoint("TOPRIGHT", 0, -CHANGED_TOP + HEADER + 2)
	changedHeader.text:SetText(L["Changed on this page"])
	detail.changed = UI.ScrollList(detail, CHANGED_TOP, CHANGED_ROWS * UI.LINE_HEIGHT, UI.LINE_HEIGHT, function(list, i, y)
		local row = UI.Lines(list, 1, function(self)
			f.GoTo(self.line)
		end, i)[1]
		row:SetPoint("TOPLEFT", 0, -y)
		row:SetPoint("TOPRIGHT", -12, -y) -- clear of the scroll bar
		return row
	end, function(row, line)
		row.line = line
		UI.SetLine(row, line.spec.label, "|cffffd100" .. line.Text(OptionValue(line.key, line.spec.char)) .. "|r", nil,
			L["Default: "] .. line.Text(DefaultOf(line.key, line.spec)))
		row.hint = L["Click to go to it"]
	end)
	detail.unchanged = UI.Text(detail)
	detail.unchanged:SetPoint("TOPLEFT", 10, -CHANGED_TOP - 4)
	detail.unchanged:SetTextColor(0.66, 0.66, 0.66)
	detail.unchanged:SetText(L["Nothing. It's all at its default."])

	-- What the details show: a setting (title, text, its value now, its command, and its row), or a
	-- category. Each part as tall as its words, one under the other.
	local function ShowDetail(title, text, now, cmd, line)
		detail.line = line
		local changed = line ~= nil and line.spec ~= nil and IsChanged(line.key, line.spec)
		detail.reset:SetShown(changed)
		detail.default:SetText(changed and ("|cffffd100" .. L["Default: "] .. "|r" .. line.Text(DefaultOf(line.key, line.spec))) or "")
		detail.title:SetText(title or "")
		detail.text:SetText(text or "")
		detail.now:SetText(now and (L["|cffffd100Now:|r "] .. now) or "")
		detail.cmd:SetText(cmd and (L["|cffffd100Chat command:|r /onecast "] .. cmd) or "")
		local h = 10 + (detail.title:GetStringHeight() or 14) + 6 + (detail.text:GetStringHeight() or 12) + 12
		card:SetHeight(h)
		local y = HEADER + 2 + h + 4
		for _, row in ipairs({ detail.nowRow, detail.defaultRow, detail.cmdRow }) do
			local shown = (row.text:GetText() or "") ~= ""
			row:SetShown(shown)
			if shown then
				local rh = (row.text:GetStringHeight() or 12) + 10
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", 0, -y)
				row:SetPoint("TOPRIGHT", 0, -y)
				row:SetHeight(rh)
				y = y + rh
			end
		end
		-- A long explanation takes the changed settings' place.
		detail.crowded = y > CHANGED_TOP - HEADER - 6
		f.PaintChanged()
	end
	f.ShowDetail = ShowDetail

	-- The changed settings: this page's in Details, how many beside each category, and all of them on
	-- the line over the page.
	function f.PaintChanged()
		local current = ns.db and ns.db.optionsPage or "General"
		local here, counts, total = {}, {}, 0
		for _, line in ipairs(f.rows) do
			local changed = line.spec ~= nil and IsChanged(line.key, line.spec)
			line.changedMark:SetShown(changed)
			if line.value then
				line.value:SetTextColor(1, changed and 0.82 or 1, changed and 0 or 1)
			end
			if changed then
				counts[line.category] = (counts[line.category] or 0) + 1
				total = total + 1
				if line.category == current then
					here[#here + 1] = line
				end
			end
		end
		for name, b in pairs(f.navButtons) do
			b.count:SetText(counts[name] or "")
			b.label:SetPoint("RIGHT", counts[name] and -18 or -4, 0) -- the whole width with nothing to count
		end
		local shown = not detail.crowded and not f.query
		changedHeader:SetShown(shown)
		detail.changed:SetShown(shown)
		detail.unchanged:SetShown(shown and #here == 0)
		detail.changed:SetEntries(here)
		f.status:SetText(total == 0 and L["Every setting is at its default."]
			or total == 1 and L["1 setting changed from its default, marked in gold."]
			or string.format(L["%d settings changed from their defaults, marked in gold."], total))
	end

	detail.reset:SetScript("OnClick", function()
		local line = detail.line
		if line and line.spec then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			SetOption(line.key, DefaultOf(line.key, line.spec))
			f:Refresh()
			line.Explain()
		end
	end)

	-- The categories down the left, under a search across all of them.
	local nav = CreateFrame("Frame", nil, content)
	nav:SetPoint("TOPLEFT", EDGE, -GAP)
	nav:SetPoint("BOTTOMLEFT", EDGE, EDGE)
	nav:SetWidth(NAV_WIDTH)
	local navBg = nav:CreateTexture(nil, "BACKGROUND")
	navBg:SetPoint("TOPLEFT", 0, -HEADER - 28)
	navBg:SetPoint("BOTTOMRIGHT")
	navBg:SetColorTexture(0, 0, 0, 0.25)
	local navHeader = UI.SectionHeader(nav, 0)
	navHeader:ClearAllPoints()
	navHeader:SetPoint("TOPLEFT")
	navHeader:SetPoint("TOPRIGHT")
	navHeader.text:SetText(L["Categories"])
	f.search = UI.TryCreate("EditBox", "OneCastOptionsSearchBox", nav, "SearchBoxTemplate")
		or CreateFrame("EditBox", "OneCastOptionsSearchBox", nav, "InputBoxTemplate")
	f.search:SetHeight(20)
	f.search:SetFontObject("OneCastFontHighlightSmall") -- not the chat font text boxes come with
	f.search:SetAutoFocus(false)
	f.search:SetPoint("TOPLEFT", 6, -HEADER - 3)
	f.search:SetPoint("TOPRIGHT", 0, -HEADER - 3)
	f.search:HookScript("OnTextChanged", function(self)
		local text = strtrim(self:GetText() or ""):lower()
		text = #text >= MIN_LETTERS and text or nil
		if text ~= f.query then
			f.Search(text)
		end
	end)
	f.search:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L["Search"])
		GameTooltip:AddLine(L["Finds settings on every page, by name or by what they do. Change them right in the results."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.search:HookScript("OnLeave", GameTooltip_Hide)
	local divider = content:CreateTexture(nil, "BORDER")
	divider:SetColorTexture(0.62, 0.48, 0.24, 0.5)
	divider:SetPoint("TOPLEFT", nav, "TOPRIGHT", PANE_GAP / 2, 0)
	divider:SetPoint("BOTTOMLEFT", nav, "BOTTOMRIGHT", PANE_GAP / 2, 0)
	divider:SetWidth(1)

	local pages = {}
	f.rows, f.checks, f.choiceRows, f.pages, f.navButtons, f.pageHeights = {}, {}, {}, {}, {}, {}
	local page, y, index -- the page being built, where its next row goes, and the row's index
	local category, sectionName -- and what they're called

	local function Line(key)
		index = index + 1
		local indent = parents[key] and INDENT or 0
		local line = CreateFrame("Frame", nil, page)
		line.indent = indent
		line:SetHeight(ROW)
		line:SetPoint("TOPLEFT", indent, y)
		line:SetWidth(LIST_WIDTH - indent)
		UI.RowBackground(line, index)
		local hover = line:CreateTexture(nil, "BACKGROUND", nil, 2)
		hover:SetAllPoints()
		if UI.HasAtlas("options_list_hover") then
			hover:SetAtlas("options_list_hover")
		else
			hover:SetColorTexture(1, 0.82, 0.3, 0.08)
		end
		hover:Hide()
		line.hover = hover
		-- Changed from its default: a gold bar at its left edge.
		line.changedMark = line:CreateTexture(nil, "BORDER")
		line.changedMark:SetPoint("TOPLEFT")
		line.changedMark:SetPoint("BOTTOMLEFT")
		line.changedMark:SetWidth(2)
		line.changedMark:SetColorTexture(1, 0.82, 0, 0.95)
		line.changedMark:Hide()
		line.key, line.parent = key, parents[key]
		line.category, line.section, line.home, line.top = category, sectionName, page, y
		f.rows[#f.rows + 1] = line
		y = y - ROW
		return line
	end

	local waiting -- the row the mouse is on, until it's rested there
	local function Hover(line, title, text, now, cmd)
		line.hover:Show()
		-- Chosen without the mouse (a controller): scrolled into view. Not under the mouse, or a
		-- half-hidden row would scroll the next one under it, and that the next, to the end.
		local holder = line:GetParent() and line:GetParent().holder
		if holder and holder.Reveal and not line:IsMouseOver() then
			holder.Reveal(line)
		end
		-- The mouse on its way to Details crosses other rows: it has to rest on one to change them.
		if detail.line and detail.line ~= line and line:IsMouseOver() then
			waiting = line
			C_Timer.After(REST, function()
				if waiting == line and line:IsVisible() and line:IsMouseOver() then
					ShowDetail(title, text, now, cmd, line)
				end
			end)
			return
		end
		waiting = nil
		ShowDetail(title, text, now, cmd, line)
	end
	local function Unhover(line)
		waiting = nil
		if line and line.hover then
			line.hover:Hide()
		end
	end

	local function CheckRow(opt)
		local line = Line(opt.key)
		line:EnableMouse(true)
		local check = CreateFrame("CheckButton", nil, line, "UICheckButtonTemplate")
		check:SetSize(ROW, ROW)
		check:SetPoint("LEFT", 2, 0)
		check.label = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		check.label:SetPoint("LEFT", LABEL_LEFT, 0)
		check.label:SetPoint("RIGHT", -6, 0)
		check.label:SetJustifyH("LEFT")
		check.label:SetWordWrap(false)
		check.label:SetText(opt.label)
		check.opt = opt
		line.spec = opt
		line.Text = function(v)
			return v and L["on"] or L["off"]
		end
		-- The AM/PM option's own words name both ways, so they stay as written.
		local function Tooltip()
			return opt.key == "clock12" and opt.tooltip or ns.Clock(opt.tooltip)
		end
		local function Now()
			return line.Text(OptionValue(opt.key, opt.char))
		end
		check:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			SetOption(opt.key, self:GetChecked() and true or false)
			f:Refresh() -- settings that belong to this one follow it
			ShowDetail(opt.label, Tooltip(), Now(), opt.cmd, line)
		end)
		local function Enter()
			Hover(line, opt.label, Tooltip(), Now(), opt.cmd)
		end
		line.Explain = function()
			ShowDetail(opt.label, Tooltip(), Now(), opt.cmd, line)
		end
		check:SetScript("OnEnter", Enter)
		check:SetScript("OnLeave", function() Unhover(line) end)
		line:SetScript("OnEnter", Enter)
		line:SetScript("OnLeave", Unhover)
		-- The label ticks the box too. With a controller, the box alone is the stop.
		if ns.Controller then
			ns.Controller.NoStop(line)
		end
		line:SetScript("OnMouseUp", function(_, button)
			if button == "LeftButton" and check:IsEnabled() then
				check:SetChecked(not check:GetChecked())
				check:GetScript("OnClick")(check)
			end
		end)
		line.Update = function()
			check:SetChecked(OptionValue(opt.key, opt.char) and true or false)
		end
		line.SetActive = function(_, on)
			check:SetEnabled(on)
			check.label:SetAlpha(on and 1 or 0.45)
		end
		f.checks[#f.checks + 1] = check
		return line
	end

	-- The cast key, set right here: click its button, then press the key. It's the game's own
	-- binding, the one under Key Bindings > OneCast.
	local KEY_TIP = ns.Onboarding.KeyTip()
	-- A row that sets a key: its name on the left, and on the right a button that takes the next key pressed.
	-- `keyText`: the key now, in words, or nil; `cmd`: its chat command, if it has one.
	local function CaptureRow(key, label, tip, keyText, unbound, cmd, captureOptions)
		local line = Line(key)
		line:EnableMouse(true)
		local text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("LEFT", LABEL_LEFT, 0)
		text:SetPoint("RIGHT", -(CONTROL_WIDTH + 8), 0)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
		text:SetText(label)
		captureOptions = captureOptions or {}
		captureOptions.gold = true
		line.words = label .. " " .. tip
		local button = ns.Onboarding.CaptureButton(line, CONTROL_WIDTH, ROW - 2, function()
			f:Refresh()
		end, captureOptions)
		button:SetPoint("RIGHT", -2, 0)
		local function Enter()
			Hover(line, label, tip, keyText() or unbound, cmd)
		end
		line:SetScript("OnEnter", Enter)
		line:SetScript("OnLeave", Unhover)
		button:HookScript("OnEnter", Enter)
		button:HookScript("OnLeave", function() Unhover(line) end)
		button:HookScript("OnClick", Enter)
		line.button, line.text = button, text
		if ns.Controller then
			ns.Controller.NoStop(line) -- the button's the stop
		end
		line.Update = function()
			button:Refresh()
		end
		line.SetActive = function() end
		return line
	end
	local keyButton
	local function KeyRow()
		local line = CaptureRow("castKey", L["Cast and reel key"], KEY_TIP, ns.Onboarding.MainKeyNote, L["not bound"], "key")
		keyButton = line.button
		return line
	end

	-- When that key fishes, under it: one choice or the other, as in the setup.
	local function WhenRow(which)
		local when, label, tip = unpack(ns.Onboarding.Whens()[which])
		local line = Line("castWhen:" .. when)
		line:EnableMouse(true)
		local stop = CreateFrame("Button", nil, line)
		stop:SetSize(ROW, ROW)
		stop:SetPoint("LEFT", 2, 0)
		local ring, dot = ns.Onboarding.Radio(stop, 16)
		ring:SetPoint("CENTER")
		local text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("LEFT", LABEL_LEFT, 0)
		text:SetPoint("RIGHT", -6, 0)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
		text:SetText(label)
		line.words = label .. " " .. tip
		local function Enter()
			Hover(line, label, tip, ns.Onboarding.MainKeyNote() or L["not bound"])
		end
		local function Pick()
			if ns.Onboarding.When(keyButton) ~= when then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				ns.Onboarding.SetWhen(keyButton, when)
				f:Refresh()
				Enter()
			end
		end
		stop:SetScript("OnClick", Pick)
		stop:SetScript("OnEnter", Enter)
		stop:SetScript("OnLeave", function() Unhover(line) end)
		line:SetScript("OnEnter", Enter)
		line:SetScript("OnLeave", Unhover)
		line:SetScript("OnMouseUp", function(_, button)
			if button == "LeftButton" then
				Pick()
			end
		end)
		if ns.Controller then
			ns.Controller.NoStop(line) -- the round button's the stop
		end
		line.Update = function()
			dot:SetShown(ns.Onboarding.When(keyButton) == when)
		end
		line.SetActive = function() end
		return line
	end

	-- For the few who want two: another key, beside a cast key that fishes all the time.
	local function ExtraKeyRow()
		local function Now()
			return ns.Onboarding.KeyText() and ns.Onboarding.PoleKeyText()
		end
		local line = CaptureRow("poleKey", L["Extra key while my pole is on"], ns.Onboarding.ExtraKeyTip(), Now, L["none"], nil,
			{ extra = true, unbound = "|cff9d9d9d" .. L["Optional|r"] })
		local Update = line.Update
		line.Update = function()
			Update()
			local on = ns.Onboarding.KeyText() ~= nil
			line.button:SetEnabled(on)
			line.button:SetAlpha(on and 1 or 0.45)
			line.text:SetAlpha(on and 1 or 0.45)
		end
		return line
	end

	-- A row that's a button: its name on the left, the button on the right.
	local function ButtonRow(key, label, buttonText, tip, cmd, onClick)
		local line = Line(key)
		line:EnableMouse(true)
		local text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("LEFT", LABEL_LEFT, 0)
		text:SetPoint("RIGHT", -(CONTROL_WIDTH + 8), 0)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
		text:SetText(label)
		line.words = label .. " " .. tip
		local button = UI.GoldButton(line, CONTROL_WIDTH, ROW - 2)
		button:SetPoint("RIGHT", -2, 0)
		button:SetText(buttonText)
		button:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			onClick()
		end)
		local function Enter()
			Hover(line, label, tip, nil, cmd)
		end
		line:SetScript("OnEnter", Enter)
		line:SetScript("OnLeave", Unhover)
		button:SetScript("OnEnter", Enter)
		button:SetScript("OnLeave", function() Unhover(line) end)
		if ns.Controller then
			ns.Controller.NoStop(line) -- the button's the stop
		end
		line.Update = function() end
		line.SetActive = function(_, on)
			button:SetEnabled(on)
			text:SetAlpha(on and 1 or 0.45)
		end
		return line
	end

	-- The setup (Setup.lua) again: a button that opens it from the start.
	local SETUP_TIP = L["The steps OneCast showed when it was installed: your cast key, a controller's buttons, "]
		.. L["the fishing settings most people change, and the look. Everything in it is here too."]
	local function SetupRow()
		return ButtonRow("setup", L["OneCast setup"], L["Run setup"], SETUP_TIP, "setup", function()
			if ns.Setup then
				ns.Setup.Show(1)
			end
		end)
	end

	-- Where the new catch card appears: a sample to drag (Mini.lua).
	local function CardPlaceRow()
		return ButtonRow("newCatchCardMove", L["Card and pop-up positions"], L["Move"],
			L["Dims the screen and shows a sample card and skill-up pop-up: drag each to where it should appear. Right-click one to put it back."],
			nil, function()
				if ns.Mini and ns.Mini.MoveNewCatchCard then
					ns.Mini.MoveNewCatchCard()
				end
			end)
	end

	-- Every notification, to see each as it'll show with the settings as they are: a button each.
	local PREVIEW_TIP = L["See each notification as it'll show with your settings: a catch new to your collection, a rare catch alert (the card or the raid warning, by Show catch alerts as) and a skill-up (by Skill-up pop-up style)."]
	local function PreviewRow()
		local line = Line("alertPreview")
		line:EnableMouse(true)
		line.words = L["Preview"] .. " " .. PREVIEW_TIP
		local buttons = {
			{ L["New catch"], function() ns.Mini.PreviewNewCatch() end },
			{ L["Catch alert"], function() ns.Mini.PreviewCatchAlert() end },
			{ L["Skill-up"], function() ns.Mini.PreviewSkillUp() end },
		}
		local function Enter()
			Hover(line, L["Preview"], PREVIEW_TIP)
		end
		-- Its name where every row's is, the buttons sharing the rest of the row, right-aligned with
		-- the other rows' buttons.
		local text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("LEFT", LABEL_LEFT, 0)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
		text:SetText(L["Preview"])
		local GAP_BETWEEN = 4
		local room = LIST_WIDTH - LABEL_LEFT - math.ceil(text:GetStringWidth() or 60) - 12 - 2
		local width = math.floor(math.min(120, (room - 2 * GAP_BETWEEN) / #buttons))
		local right = -2
		for i = #buttons, 1, -1 do
			local spec = buttons[i]
			local b = UI.GoldButton(line, width, ROW - 2)
			b:SetPoint("RIGHT", right, 0)
			b:SetText(spec[1])
			b:SetScript("OnClick", function()
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				if ns.Mini then
					spec[2]()
				end
			end)
			b:SetScript("OnEnter", Enter)
			b:SetScript("OnLeave", function() Unhover(line) end)
			right = right - width - GAP_BETWEEN
		end
		line:SetScript("OnEnter", Enter)
		line:SetScript("OnLeave", Unhover)
		if ns.Controller then
			ns.Controller.NoStop(line) -- the buttons are the stops
		end
		line.Update = function() end
		line.SetActive = function() end
		return line
	end

	-- A setting picked from a long list: its value on a field that opens a menu of them.
	local function MenuRow(key, spec)
		local line = Line(key)
		line:EnableMouse(true)
		line.spec = spec
		local text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("LEFT", LABEL_LEFT, 0)
		text:SetPoint("RIGHT", -(CONTROL_WIDTH + 8), 0)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
		text:SetText(spec.label)
		local field = UI.MenuField(line, CONTROL_WIDTH, ROW - 2)
		field:SetPoint("RIGHT", -2, 0)
		line.field = field
		line.Text = function(v)
			for _, choice in ipairs(spec.list()) do
				if choice[1] == v then
					return choice[2]
				end
			end
			return tostring(v)
		end
		line.Explain = function()
			ShowDetail(spec.label, spec.tooltip, line.Text(OptionValue(key, spec.char)), nil, line)
		end
		local function Enter()
			Hover(line, spec.label, spec.tooltip, line.Text(OptionValue(key, spec.char)))
		end
		local function Open()
			if not field:IsEnabled() then
				return
			end
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			local entries, now = {}, OptionValue(key, spec.char)
			for _, choice in ipairs(spec.list()) do
				local tick = choice[1] == now and "  |TInterface\\Buttons\\UI-CheckBox-Check:16:16|t" or ""
				entries[#entries + 1] = { choice[2] .. tick, function()
					if choice[1] ~= OptionValue(key, spec.char) then
						SetOption(key, choice[1])
					end
					f:Refresh()
					line.Explain()
				end }
			end
			UI.ShowMenu(spec.label, entries)
		end
		line.Open = Open
		field:SetScript("OnClick", Open)
		field:SetScript("OnEnter", Enter)
		field:SetScript("OnLeave", function() Unhover(line) end)
		line:SetScript("OnEnter", Enter)
		line:SetScript("OnLeave", Unhover)
		line:SetScript("OnMouseUp", function(_, button)
			if button == "LeftButton" then
				Open()
			end
		end)
		if ns.Controller then
			ns.Controller.NoStop(line) -- the field's the stop
		end
		line.Update = function()
			field:SetText(line.Text(OptionValue(key, spec.char)))
		end
		line.SetActive = function(_, on)
			field:SetEnabled(on)
			text:SetAlpha(on and 1 or 0.45)
		end
		return line
	end

	-- A setting with a value: the game's page arrows either side of it.
	local function ChoiceRow(key, spec)
		local line = Line(key)
		line:EnableMouse(true)
		local text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("LEFT", LABEL_LEFT, 0)
		text:SetText(spec.label)
		local nextButton = ns.UI.PageButton(line, "Next", 22)
		nextButton:SetPoint("RIGHT", -2, 0)
		local value = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		value:SetPoint("RIGHT", nextButton, "LEFT", -2, 0)
		value:SetJustifyH("CENTER")
		value:SetWordWrap(false)
		value:SetWidth(VALUE_WIDTH)
		local prevButton = ns.UI.PageButton(line, "Prev", 22)
		prevButton:SetPoint("RIGHT", value, "LEFT", -2, 0)
		text:SetPoint("RIGHT", prevButton, "LEFT", -6, 0)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
		line.value = value

		local function Current()
			return OptionValue(key, spec.char)
		end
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
		line.spec, line.Text = spec, Show
		line.Explain = function()
			ShowDetail(spec.label, PadHint(spec.tooltip), Show(Current()), nil, line)
		end
		local function Enter()
			Hover(line, spec.label, PadHint(spec.tooltip), Show(Current()))
		end
		local function Step(delta)
			local v = Current()
			if spec.list then
				local list = spec.list()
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
			SetOption(key, v)
			f:Refresh() -- settings that belong to one of its choices follow it (Break length)
			line.Explain()
		end
		prevButton:SetScript("OnClick", function()
			Step(-1)
		end)
		nextButton:SetScript("OnClick", function()
			Step(1)
		end)
		local name = NameButton(line, { prevButton, nextButton }, Step, Enter, function() Unhover(line) end, true)
		line.name = name
		line.Step = Step -- as the arrows do (for the tests)
		for _, b in ipairs({ prevButton, nextButton }) do
			b:SetScript("OnEnter", Enter)
			b:SetScript("OnLeave", function() Unhover(line) end)
		end
		line:SetScript("OnEnter", Enter)
		line:SetScript("OnLeave", Unhover)
		-- As wide as its longest choice, out of the room its label leaves, so no choice is ever
		-- cut short (the arrows stay put as you step through them). Lists can change (the lures
		-- you have), so it's worked out each time the row's drawn.
		local function FitValue()
			local widest = VALUE_WIDTH
			if spec.list then
				value:SetWidth(0)
				for _, choice in ipairs(spec.list()) do
					value:SetText(choice[2])
					widest = math.max(widest, math.ceil(value:GetStringWidth() or 0) + 6)
				end
			end
			local indent = line.indent or 0
			local room = LIST_WIDTH - indent - LABEL_LEFT - math.ceil(text:GetStringWidth() or 0) - 6 - (2 + 22 + 2) - (2 + 22 + 2)
			value:SetWidth(math.max(VALUE_WIDTH, math.min(widest, room)))
		end
		line.Update = function()
			FitValue()
			value:SetText(Show(Current()))
		end
		line.SetActive = function(_, on)
			prevButton:SetEnabled(on)
			nextButton:SetEnabled(on)
			name:SetEnabled(on)
			text:SetAlpha(on and 1 or 0.45)
			value:SetAlpha(on and 1 or 0.45)
		end
		f.choiceRows[#f.choiceRows + 1] = line
		return line
	end

	-- A setting with a range, as a slider like the game's options use, between the same arrows as a
	-- choice's, its value after it.
	local function SliderRow(key, spec)
		local line = Line(key)
		line:EnableMouse(true)
		local text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		text:SetPoint("LEFT", LABEL_LEFT, 0)
		text:SetText(spec.label)
		local value = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		value:SetJustifyH("RIGHT")
		value:SetWordWrap(false)
		local slider = UI.TryCreate("Slider", nil, line, "MinimalSliderTemplate")
			or UI.TryCreate("Slider", nil, line, "UISliderTemplate")
			or CreateFrame("Slider", nil, line)
		slider:SetOrientation("HORIZONTAL")
		local down = ns.UI.PageButton(line, "Prev", 22)
		down:SetPoint("LEFT", line, "RIGHT", -CONTROL_WIDTH, 0)
		local up = ns.UI.PageButton(line, "Next", 22)
		up:SetPoint("RIGHT", -2, 0)
		value:SetPoint("RIGHT", up, "LEFT", -4, 0)
		slider:SetPoint("LEFT", down, "RIGHT", 4, 0)
		slider:SetPoint("RIGHT", value, "LEFT", -4, 0)
		line.down, line.up = down, up
		slider:SetHeight(18)
		slider:SetMinMaxValues(spec.min, spec.max)
		slider:SetValueStep(spec.step)
		slider:SetObeyStepOnDrag(true)
		text:SetPoint("RIGHT", slider, "LEFT", -6, 0)
		text:SetJustifyH("LEFT")
		text:SetWordWrap(false)
		line.value, line.slider = value, slider

		local function Show(v)
			return spec.format and spec.format(v) or tostring(v)
		end
		-- Room for the longest it can say, and the slider has the rest.
		local widest = 0
		for v = spec.min, spec.max, spec.step do
			value:SetText(Show(v))
			widest = math.max(widest, math.ceil(value:GetStringWidth() or 0))
		end
		value:SetWidth(widest + 4)
		line.spec, line.Text = spec, function(v)
			return Show(tonumber(v) or spec.min)
		end
		line.Explain = function()
			ShowDetail(spec.label, PadHint(spec.tooltip), Show(tonumber(OptionValue(key, spec.char)) or spec.min), nil, line)
		end
		local function Snap(v)
			return math.floor((v - spec.min) / spec.step + 0.5) * spec.step + spec.min
		end
		local function Enter()
			Hover(line, spec.label, PadHint(spec.tooltip), Show(tonumber(OptionValue(key, spec.char)) or spec.min))
		end
		local updating = false
		slider:SetScript("OnValueChanged", function(_, v, userInput)
			if updating then
				return
			end
			v = Snap(v)
			value:SetText(Show(v))
			if userInput ~= false and not APPLY_ON_RELEASE[key] then
				SetOption(key, v)
				f.PaintChanged()
			end
		end)
		slider:HookScript("OnMouseUp", function(self)
			if APPLY_ON_RELEASE[key] then
				SetOption(key, Snap(self:GetValue()))
			end
			f.PaintChanged()
			line.Explain()
		end)
		local function Step(by)
			local v = Snap((tonumber(OptionValue(key, spec.char)) or spec.min) + by * spec.step)
			v = math.max(spec.min, math.min(spec.max, v))
			PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			SetOption(key, v)
			line.Update()
			line.Explain()
		end
		down:SetScript("OnClick", function()
			Step(-1)
		end)
		up:SetScript("OnClick", function()
			Step(1)
		end)
		for _, b in ipairs({ down, up }) do
			b:SetScript("OnEnter", Enter)
			b:SetScript("OnLeave", function() Unhover(line) end)
		end
		local name = NameButton(line, { down, up, slider }, Step, Enter, function() Unhover(line) end)
		line.name = name
		line:SetScript("OnEnter", Enter)
		line:SetScript("OnLeave", Unhover)
		line.Update = function()
			local v = tonumber(OptionValue(key, spec.char)) or spec.min
			updating = true
			slider:SetValue(v)
			updating = false
			value:SetText(Show(v))
		end
		line.SetActive = function(_, on)
			slider:SetEnabled(on)
			down:SetEnabled(on)
			up:SetEnabled(on)
			name:SetEnabled(on)
			slider:SetAlpha(on and 1 or 0.45)
			text:SetAlpha(on and 1 or 0.45)
			value:SetAlpha(on and 1 or 0.45)
		end
		f.choiceRows[#f.choiceRows + 1] = line
		return line
	end

	-- The rows that aren't a setting of OneCast's: keys and buttons.
	local ownRows = { castKey = KeyRow, ["castWhen:always"] = function() WhenRow(1) end,
		["castWhen:pole"] = function() WhenRow(2) end, poleKey = ExtraKeyRow, setup = SetupRow, newCatchCardMove = CardPlaceRow,
		alertPreview = PreviewRow }

	local function Section(section)
		local header = UI.SectionHeader(page, y)
		header:ClearAllPoints()
		header:SetPoint("TOPLEFT", 0, y)
		header:SetWidth(LIST_WIDTH)
		sectionName = L[section[1]]
		header.text:SetText(sectionName) -- the names are English keys (OPTION_PAGES), shown translated
		y = y - HEADER - 2
		index = 0
		for i = 2, #section do
			local key = section[i]
			if ownRows[key] then
				ownRows[key]()
			elseif choices[key] then
				local list = choices[key].list
				local Row = not list and SliderRow or #list() >= MENU_FROM and MenuRow or ChoiceRow
				Row(key, choices[key])
			elseif byKey[key] then
				CheckRow(byKey[key])
			end
		end
		y = y - GAP - 4
	end

	-- The categories: General (OPTION_MAIN's sections), then each of OPTION_PAGES.
-- l10n: keys
	local categories = { { name = "General", sections = ns.OPTION_MAIN or {} } }
-- l10n: end
	for _, p in ipairs(ns.OPTION_PAGES or {}) do
		local sections = {}
		for _, section in ipairs(p) do
			sections[#sections + 1] = section[2] == "tabs" and { section[1], unpack(tabKeys) } or section
		end
		categories[#categories + 1] = { name = p.name, sections = sections }
	end

	local results -- the page a search's rows are gathered on
	local function Select(name)
		if f.query then
			f.Search(nil)
		end
		for _, cat in ipairs(categories) do
			local on = cat.name == name
			pages[cat.name]:SetShown(on)
			f.navButtons[cat.name].selected:SetShown(on)
			f.navButtons[cat.name].selectedEdge:SetShown(on)
			f.navButtons[cat.name].label:SetFontObject(on and "GameFontHighlight" or "GameFontNormal")
		end
		if ns.db then
			ns.db.optionsPage = name
		end
		local info = CATEGORY[name] or {}
		ShowDetail(L[name], info.blurb and L[info.blurb] or "", nil, nil)
	end
	f.Select = Select

	-- To a setting's row, on its own page, and what it does.
	function f.GoTo(line)
		if f.query or (ns.db and ns.db.optionsPage) ~= line.category then
			Select(line.category)
		end
		line.home.holder.Reveal(line)
		line.Explain()
	end

	-- Each category's page scrolls, when its settings are more than the window holds: the wheel,
	-- a slim bar in the gap before the details, and a row chosen with a controller brought into
	-- view.
	local function ScrollingPage()
		local holder = CreateFrame("Frame", nil, content)
		holder:SetPoint("TOPLEFT", nav, "TOPRIGHT", PANE_GAP, 0)
		holder:SetPoint("BOTTOMLEFT", nav, "BOTTOMRIGHT", PANE_GAP, 0)
		holder:SetWidth(LIST_WIDTH)
		holder:Hide()
		local scroll = CreateFrame("ScrollFrame", nil, holder)
		scroll:SetAllPoints()
		local child = CreateFrame("Frame", nil, scroll)
		child:SetSize(LIST_WIDTH, 1)
		scroll:SetScrollChild(child)
		local bar
		local function MaxScroll()
			return math.max(0, math.floor((child:GetHeight() or 0) - (scroll:GetHeight() or 0)))
		end
		local function ScrollTo(pixels)
			scroll:SetVerticalScroll(math.max(0, math.min(MaxScroll(), pixels)))
			bar:Set(math.floor(scroll:GetVerticalScroll() or 0), MaxScroll(), scroll:GetHeight() or 0, child:GetHeight() or 0)
		end
		bar = UI.ScrollBar(holder, ScrollTo)
		bar:SetPoint("TOPLEFT", holder, "TOPRIGHT", 0, 0)
		bar:SetPoint("BOTTOMLEFT", holder, "BOTTOMRIGHT", 0, 0)
		bar:Hide()
		scroll:EnableMouseWheel(true)
		scroll:SetScript("OnMouseWheel", function(self, delta)
			ScrollTo((self:GetVerticalScroll() or 0) - delta * ROW * 2)
		end)
		local function Fit()
			ScrollTo(scroll:GetVerticalScroll() or 0)
		end
		holder:SetScript("OnShow", Fit)
		scroll:SetScript("OnSizeChanged", Fit)
		-- A row out of sight (or partly), scrolled just far enough to show it whole.
		function holder.Reveal(line)
			local top = -(select(5, line:GetPoint(1)) or 0)
			local view, now = scroll:GetHeight() or 0, scroll:GetVerticalScroll() or 0
			if view <= 0 then
				return
			end
			if top < now then
				ScrollTo(top)
			elseif top + ROW > now + view then
				ScrollTo(top + ROW - view)
			end
		end
		holder.child, holder.ScrollTo = child, ScrollTo
		return holder
	end

	-- A search: every row with the words in its name (or its section's or page's) under its page's
	-- name, then those that only mention them in what they do. They're the pages' own rows, borrowed:
	-- they go back when it ends. nil ends it.
	local headers = {}
	function f.Search(query)
		for _, line in ipairs(f.rows) do
			if line:GetParent() ~= line.home then
				line:SetParent(line.home)
				line:ClearAllPoints()
				line:SetPoint("TOPLEFT", line.indent, line.top)
			end
		end
		f.query = query
		f.resetButton:SetEnabled(query == nil)
		if not query then
			results:Hide()
			if (f.search:GetText() or "") ~= "" then
				f.search:SetText("")
				f.search:ClearFocus()
			end
			Select(ns.db and ns.db.optionsPage or "General")
			return
		end
		-- Not in OneCast's own name, which most explanations have: "cast" would find nearly all.
		local function Has(text)
			return text ~= nil and text:lower():gsub("onecast", ""):find(query, 1, true) ~= nil
		end
		local named, mentioned = {}, {}
		for _, line in ipairs(f.rows) do
			local spec = line.spec
			if spec and (Has(spec.label) or Has(spec.cmd)) or Has(line.words) or Has(line.section) or Has(L[line.category]) then
				named[#named + 1] = line
			elseif spec and Has(spec.tooltip) then
				mentioned[#mentioned + 1] = line
			end
		end
		for _, header in ipairs(headers) do
			header:Hide()
		end
		local down, used = 0, 0
		local function Header(text)
			used = used + 1
			local header = headers[used]
			if not header then
				header = UI.SectionHeader(results.child, 0)
				header:SetWidth(LIST_WIDTH)
				headers[used] = header
			end
			header:ClearAllPoints()
			header:SetPoint("TOPLEFT", 0, -down)
			header:SetWidth(LIST_WIDTH)
			header.text:SetText(text)
			header:Show()
			down = down + HEADER + 2
		end
		local function List(lines)
			for _, line in ipairs(lines) do
				line:SetParent(results.child)
				line:ClearAllPoints()
				line:SetPoint("TOPLEFT", line.indent, -down)
				down = down + ROW
			end
			down = down + GAP + 4
		end
		local group = {}
		for i, line in ipairs(named) do
			group[#group + 1] = line
			if not named[i + 1] or named[i + 1].category ~= line.category then
				Header(L[line.category])
				List(group)
				group = {}
			end
		end
		if #mentioned > 0 then
			Header(L["Mentioned in what they do"])
			List(mentioned)
		end
		results.child:SetHeight(math.max(1, down))
		for _, holder in ipairs(f.pages) do
			holder:Hide()
		end
		for _, b in ipairs(f.navList) do
			b.selected:Hide()
			b.selectedEdge:Hide()
			b.label:SetFontObject("GameFontNormal")
		end
		results:Show()
		results.ScrollTo(0)
		local found = #named + #mentioned
		ShowDetail(L["Search"], found == 0 and L["No setting has that in it. Try another word."]
			or found == 1 and L["1 setting found. Point at it to see what it does."]
			or string.format(L["%d settings found. Point at one to see what it does."], found))
	end

	for i, cat in ipairs(categories) do
		category = cat.name
		local holder = ScrollingPage()
		page = holder.child
		page.holder = holder
		pages[cat.name] = holder
		f.pages[#f.pages + 1] = holder
		y = 0
		for _, section in ipairs(cat.sections) do
			Section(section)
		end
		page:SetHeight(math.max(1, -y))
		f.pageHeights[cat.name] = -y

		local info = CATEGORY[cat.name] or {}
		local b = CreateFrame("Button", nil, nav)
		b:SetHeight(NAV_ROW)
		b:SetPoint("TOPLEFT", 4, -HEADER - 32 - (i - 1) * (NAV_ROW + 2))
		b:SetPoint("TOPRIGHT", -4, -HEADER - 32 - (i - 1) * (NAV_ROW + 2))
		b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		-- Chosen: a gold wash with the window's bar down its left, as What's new's versions.
		b.selected = b:CreateTexture(nil, "BACKGROUND")
		b.selected:SetAllPoints()
		b.selected:SetColorTexture(1, 0.82, 0, 0.12)
		b.selectedEdge = b:CreateTexture(nil, "BORDER")
		b.selectedEdge:SetPoint("TOPLEFT")
		b.selectedEdge:SetPoint("BOTTOMLEFT")
		b.selectedEdge:SetWidth(3)
		b.selectedEdge:SetColorTexture(1, 0.82, 0, 0.95)
		b.selected:Hide()
		b.selectedEdge:Hide()
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetSize(24, 24)
		b.icon:SetPoint("LEFT", 5, 0)
		b.icon:SetTexture(info.item and C_Item.GetItemIconByID(info.item) or info.icon)
		b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		b.label:SetPoint("LEFT", b.icon, "RIGHT", 7, 0)
		b.label:SetPoint("RIGHT", -18, 0)
		b.label:SetJustifyH("LEFT")
		b.label:SetText(L[cat.name])
		b.label:SetWordWrap(false)
		b.count = b:CreateFontString(nil, "OVERLAY", "OneCastFontNormalSmall") -- of its settings, changed
		b.count:SetPoint("RIGHT", -6, 0)
		b:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			Select(cat.name)
		end)
		f.navButtons[cat.name] = b
		f.navList = f.navList or {}
		f.navList[i] = b
		b.category = cat.name
	end
	results = ScrollingPage()
	results.child.holder = results
	f.results = results
	-- For a controller's bumpers: the categories, and the one on show.
	f.gamepadTabs = function()
		local current = ns.db and ns.db.optionsPage or "General"
		for i, b in ipairs(f.navList) do
			if b.category == current then
				return f.navList, i
			end
		end
		return f.navList, 1
	end
	f.gamepadTabsLabel = L["Category"]

	-- The other keys are the game's to set.
	local keys = ns.UI.GoldButton(f, 140, 22)
	keys:SetPoint("BOTTOMLEFT", 10, 4)
	keys:SetText(L["Key bindings"])
	keys:SetScript("OnClick", function()
		if ns.OpenSettings then
			ns.OpenSettings()
		end
	end)
	keys:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Key bindings"])
		GameTooltip:AddLine(L["The game's key bindings, at OneCast's own section: Apply lure, Tackle box, the OneCast window and the rest. Your cast key is set at the top of Fishing too."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	keys:SetScript("OnLeave", GameTooltip_Hide)
	f.all = keys

	-- Every setting on the page on show back to its default, after asking. Not your
	-- cast key, when it fishes or the extra key: they're keys you chose, not settings.
	function f.ResetPage(name)
		local count = 0
		for _, cat in ipairs(categories) do
			if cat.name == name then
				for _, section in ipairs(cat.sections) do
					for i = 2, #section do
						local key = section[i]
						local spec = choices[key] or byKey[key]
						if spec and not ownRows[key] and IsChanged(key, spec) then
							SetOption(key, DefaultOf(key, spec))
							count = count + 1
						end
					end
				end
			end
		end
		f:Refresh()
		ns.Print(count > 0 and string.format(L["%s: %d settings back to their defaults."], L[name], count)
			or string.format(L["%s: every setting is at its default already."], L[name]))
	end
	local reset = ns.UI.GoldButton(f, 140, 22)
	reset:SetPoint("LEFT", keys, "RIGHT", 8, 0)
	reset:SetText(L["Reset page"])
	f.resetButton = reset
	reset:SetScript("OnClick", function()
		local name = ns.db and ns.db.optionsPage or "General"
		StaticPopup_Show("ONECAST_RESET_PAGE", L[name], nil, name)
	end)
	reset:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Reset page"])
		GameTooltip:AddLine(L["Puts every setting on this page back to its default, after asking. The keys you chose stay as they are."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	reset:SetScript("OnLeave", GameTooltip_Hide)

	-- Every row shows its setting's value, and those that belong to another follow it.
	function f:Refresh()
		if ns.Setup and ns.Setup.Refresh then
			ns.Setup.Refresh() -- the same settings, if the setup's open too
		end
		for _, line in ipairs(self.rows) do
			line.Update()
			if type(line.parent) == "table" then
				-- A setting for one of a choice's values: active when that's the one chosen.
				line:SetActive(OptionValue(line.parent[1]) == line.parent[2])
			elseif line.parent then
				line:SetActive(OptionValue(line.parent) and true or false)
			end
		end
		self.PaintChanged()
	end
	f:SetScript("OnShow", function(self)
		self:Refresh()
	end)
	f:HookScript("OnHide", function()
		local menu = _G.OneCastItemMenu
		if menu then
			menu:Hide() -- a list of choices left open
		end
		if f.query then
			f.Search(nil)
		end
	end)
	local first = ns.db and ns.db.optionsPage
	Select(pages[first or ""] and first or categories[1].name)
	f:Hide()
	Hub.Attach("options", f)
	return f
end

StaticPopupDialogs["ONECAST_RESET_PAGE"] = ns.Retranslate({
	text = L["Put every setting on the %s page back to its default?"],
	button1 = RESET or "Reset",
	button2 = CANCEL or "Cancel",
	OnAccept = function(_, name)
		if optionsFrame and optionsFrame.ResetPage and name then
			optionsFrame.ResetPage(name)
		end
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
})

-- A setting changed outside the page: its row follows, if it's on show.
function Hub.RefreshOptions()
	if optionsFrame and optionsFrame:IsShown() then
		optionsFrame:Refresh()
	end
end

-- `category`, if given, is the one to show ("Fishing", "Controller").
function Hub.ShowOptions(category)
	optionsFrame = optionsFrame or CreateOptions()
	optionsFrame:Show()
	if category and optionsFrame.Select then
		optionsFrame.Select(category)
	end
end
