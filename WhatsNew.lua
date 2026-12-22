-- OneCast "What's new" window: versions listed on the left by month, the selected version's notes
-- on the right, and a search across every version's notes over the list. Also the login chat line
-- announcing the version, with a clickable [What's new] link.
--
-- Laid out to be taken in at a glance. A release's main feature leads, on a card with a button
-- that opens it. The rest is in sections, told apart by the thin bar beside each change (New,
-- Changed, Fixed, Reported by). A change is its name and what it means, run together, and, where
-- it has one, a link to its page. Notes too long for the page get a button for each section.

local ADDON, ns = ...
local L = ns.L -- translations (Locale.lua)

local WhatsNew = {}
ns.WhatsNew = WhatsNew

local PROJECT_URL = "https://www.curseforge.com/wow/addons/onecast"
local LINK = "addon:" .. ADDON .. ":whatsnew"
local WIDTH, HEIGHT = ns.UI.PAGE_WIDTH, ns.UI.PAGE_HEIGHT
local LIST_WIDTH = 262
local ROW_HEIGHT = 24
local EDGE, GAP, HEADER = 10, 8, 24
local LIST_TOP = -GAP - HEADER - 4  -- the first row, under the list's header
local SEARCH = 28                   -- the search box, over the versions
local JUMPS = 26                    -- the sections' buttons, over the notes
local NOTES_HEIGHT = HEIGHT - 88 + LIST_TOP - EDGE -- the notes' part of the page, without those
local MIN_LETTERS, MOST_FOUND = 2, 60 -- to search for, and changes shown at most

-- Each section's colour, on the bars beside its changes and nowhere else.
local SECTION_COLOR = {
	New = { 0.12, 1, 0 },
	Changed = { 0.4, 0.7, 1 },
	Improved = { 0.4, 0.7, 1 },
	Fixed = { 1, 0.6, 0.2 },
}
local REPORTED_COLOR = { 0.8, 0.55, 1 }
local GREY, GOLD = "|cff9d9d9d", "|cffffd100"

local function SectionColor(name)
	return name:find("^Reported by") and REPORTED_COLOR or SECTION_COLOR[name] or { 1, 0.82, 0 }
end

local frame
local selected = 1
local query -- what's searched for, in lower case, or nil

local function CountChanges(release)
	local n = release.feature and #release.feature.points or 0
	for _, section in ipairs(release.sections) do
		n = n + #section[2]
	end
	return n
end

-- A change's name without its full stop, which it has for the release page's one-line bullets.
local function Name(lead)
	return (lead:gsub("%.$", ""))
end

-- What a version was about, for the list: its short title, its main feature, or its first change.
local function Headline(release)
	return release.title or release.feature and release.feature.title or Name(release.sections[1][2][1][1])
end

local function ChangesText(n)
	return n == 1 and L["1 change"] or string.format(L["%d changes"], n)
end

-- A release's changes with the searched words in them, its main feature's points too:
-- { change, section name } each.
local function Matches(release)
	local out = {}
	local function try(change, section)
		if (change[1] .. " " .. change[2]):lower():find(query, 1, true) then
			out[#out + 1] = { change, section }
		end
	end
	local feature = release.feature
	if feature then
		try({ feature.title, feature.text, open = feature.open }, "New")
		for _, point in ipairs(feature.points) do
			try(point, "New")
		end
	end
	for _, section in ipairs(release.sections) do
		for _, change in ipairs(section[2]) do
			try(change, section[1])
		end
	end
	return out
end

-- How many versions came out since you last opened this page, kept until you log out or reload
-- so their dots stay while you read. 0 the first time: to a new player everything is new.
local unread = 0
local function NoteUnread()
	local seen = ns.db and ns.db.seenVersion
	if not seen or seen == ns.VERSION then
		return
	end
	for i, release in ipairs(ns.CHANGELOG) do
		if release.version == seen then
			unread = i - 1
			return
		end
	end
end

-- A note's `open`: a tab's key ("plan"), or a category of the options ("options:Fishing").
local function OpenPage(open)
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	local category = open:match("^options:(.+)$")
	if category then
		ns.Hub.ShowOptions(category)
	else
		ns.Hub.Open(open)
	end
end

local function TotalChanges()
	local n = 0
	for _, release in ipairs(ns.CHANGELOG) do
		n = n + CountChanges(release)
	end
	return n
end

-- Page --------------------------------------------------------------------------------
-- Pooled: each version's notes reuse the last one's parts.

local pools = {}

local function ResetPools()
	for _, pool in pairs(pools) do
		for _, part in ipairs(pool) do
			part:Hide()
		end
		pool.used = 0
	end
end

-- The next free part of a kind, made by `create` the first time.
local function Take(kind, create)
	local pool = pools[kind]
	if not pool then
		pool = { used = 0 }
		pools[kind] = pool
	end
	pool.used = pool.used + 1
	local part = pool[pool.used]
	if not part then
		part = create()
		pool[pool.used] = part
	end
	part:ClearAllPoints()
	part:Show()
	return part
end

local function Text(parent, font)
	local fs = parent:CreateFontString(nil, "OVERLAY", font)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(true)
	return fs
end

-- `text` set and placed `y` down its parent, and how tall it came out.
local function Put(fs, x, y, width, text)
	fs:SetPoint("TOPLEFT", x, -y)
	fs:SetWidth(width)
	fs:SetText(text)
	return math.ceil(fs:GetStringHeight() or 12)
end

local PAD = 10     -- inside the main feature's card, and beside a change's bar
local LINE = 2     -- the main feature's name to what it does
local SPACE = 7    -- one change to the next

-- The release's main feature: a gold card with its page's icon, a button that opens it, what it
-- does, and its points.
local function Feature(content, feature, width, y)
	local card = Take("feature", function()
		local c = CreateFrame("Frame", nil, content)
		local wash = c:CreateTexture(nil, "BACKGROUND")
		wash:SetAllPoints()
		wash:SetColorTexture(1, 0.82, 0, 0.08)
		local edge = c:CreateTexture(nil, "BORDER")
		edge:SetPoint("TOPLEFT")
		edge:SetPoint("BOTTOMLEFT")
		edge:SetWidth(3)
		edge:SetColorTexture(1, 0.82, 0, 0.95)
		c.icon = c:CreateTexture(nil, "ARTWORK")
		c.icon:SetSize(32, 32)
		c.icon:SetPoint("TOPLEFT", PAD + 2, -PAD)
		c.title = Text(c, "GameFontNormalLarge")
		c.text = Text(c, "OneCastFontHighlightSmall")
		c.button = CreateFrame("Button", nil, c, "UIPanelButtonTemplate")
		c.button:SetPoint("TOPRIGHT", -PAD, -PAD - 4)
		c.button:SetText(L["Open"])
		c.button:SetSize(math.max(80, (c.button:GetTextWidth() or 0) + 28), 24)
		c.button:SetScript("OnClick", function(self) OpenPage(self.open) end)
		return c
	end)
	card:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
	card:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
	card.icon:SetTexture(feature.icon)
	card.button.open = feature.open

	-- Beside the icon, clear of the button.
	local x = PAD + 2 + 32 + 10
	local beside = width - x - PAD - card.button:GetWidth() - 10
	local h = PAD + Put(card.title, x, PAD, beside, feature.title) + LINE
	h = h + Put(card.text, x, h, beside, feature.text)
	h = math.max(h, PAD + 32) + 6
	for _, point in ipairs(feature.points) do
		local p = Take("point", function()
			local f = CreateFrame("Frame", nil, card)
			f.dot = f:CreateTexture(nil, "ARTWORK")
			f.dot:SetSize(4, 4)
			f.dot:SetPoint("TOPLEFT", 0, -5)
			f.dot:SetColorTexture(1, 0.82, 0, 0.9)
			f.text = Text(f, "OneCastFontHighlightSmall")
			return f
		end)
		p:SetPoint("TOPLEFT", card, "TOPLEFT", x, -h)
		p:SetPoint("TOPRIGHT", card, "TOPRIGHT", -PAD, -h)
		local ph = Put(p.text, 11, 0, width - x - PAD - 11, GOLD .. Name(point[1]) .. "|r  " .. point[2])
		p:SetHeight(ph)
		h = h + ph + 4
	end
	h = h + PAD - 4
	card:SetHeight(h)
	return y + h + 8
end

-- A header over some changes, as every page's: a section's, or a version's in a search, with a
-- button to read that version whole.
local function Heading(content, text, count, y, version)
	local h = Take("heading", function()
		local h = ns.UI.SectionHeader(content, 0)
		h.read = ns.UI.HeaderButton(h)
		h.read:SetPoint("RIGHT", -4, 0)
		h.read:SetLabel(nil, L["Read it all"])
		h.read:SetScript("OnClick", function(self)
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			WhatsNew.Read(self.version)
		end)
		return h
	end)
	h.text:SetText(text .. "  " .. GREY .. "(" .. count .. ")|r")
	h.read.version = version
	h.read:SetShown(version ~= nil)
	h:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
	h:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
	return y + HEADER + 5
end

-- A change: a thin bar in its section's colour, its name in gold and what it means after it, and
-- its page's link at the far end.
local function Change(content, change, color, width, y)
	local r = Take("change", function()
		local f = CreateFrame("Frame", nil, content)
		f.bar = f:CreateTexture(nil, "ARTWORK")
		f.bar:SetPoint("TOPLEFT", 2, 0)
		f.bar:SetPoint("BOTTOMLEFT", 2, 0)
		f.bar:SetWidth(2)
		f.note = Text(f, "OneCastFontHighlightSmall")
		f.link = CreateFrame("Button", nil, f)
		f.link:SetPoint("TOPRIGHT", -2, 2)
		f.link.text = f.link:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
		f.link.text:SetPoint("RIGHT")
		f.link.text:SetTextColor(0.72, 0.66, 0.55)
		f.link:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
		f.link:SetScript("OnLeave", function(self) self.text:SetTextColor(0.72, 0.66, 0.55) end)
		f.link:SetScript("OnClick", function(self) OpenPage(self.open) end)
		return f
	end)
	r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
	r:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
	r.bar:SetColorTexture(color[1], color[2], color[3], 0.6)
	local linkWidth = 0
	r.link:SetShown(change.open ~= nil)
	if change.open then
		r.link.open = change.open
		r.link.text:SetText(ns.Hub.Label(change.open:match("^[^:]+")) .. " >")
		linkWidth = math.ceil(r.link.text:GetStringWidth() or 0) + 4
		r.link:SetSize(linkWidth, 16)
		linkWidth = linkWidth + 12
	end
	local h = Put(r.note, PAD, 0, width - PAD - math.max(4, linkWidth), GOLD .. Name(change[1]) .. "|r  " .. change[2])
	r:SetHeight(h)
	return y + h + SPACE
end

-- The sections' buttons over the notes: each goes to its section. The players' reports share
-- one, or a release with many wouldn't fit. Returns whether there's more than one to show.
local function Jumps(release)
	local jumps = {}
	local reports
	for i, section in ipairs(release.sections) do
		local name, count = section[1], #section[2]
		if name:find("^Reported by") then
			if reports then
				reports.count = reports.count + count
			else
				reports = { name = "Player reports", count = count, section = i }
				table.insert(jumps, reports)
			end
		else
			table.insert(jumps, { name = name, count = count, section = i })
		end
	end
	if #jumps < 2 then
		return false
	end
	local x = 0
	for _, jump in ipairs(jumps) do
		local b = Take("jump", function()
			local f = CreateFrame("Button", nil, frame.jumps)
			f:SetHeight(JUMPS - 6)
			local bg = f:CreateTexture(nil, "BACKGROUND")
			bg:SetAllPoints()
			bg:SetColorTexture(1, 1, 1, 0.06)
			local glow = f:CreateTexture(nil, "HIGHLIGHT")
			glow:SetAllPoints()
			glow:SetColorTexture(1, 0.82, 0, 0.15)
			f.mark = f:CreateTexture(nil, "ARTWORK")
			f.mark:SetPoint("TOPLEFT")
			f.mark:SetPoint("BOTTOMLEFT")
			f.mark:SetWidth(2)
			f.text = f:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
			f.text:SetPoint("LEFT", 10, 0)
			f:SetScript("OnClick", function(self)
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				frame.ScrollTo(frame.sectionTops[self.section] or 0)
			end)
			return f
		end)
		local color = SectionColor(release.sections[jump.section][1])
		b.section = jump.section
		b.mark:SetColorTexture(color[1], color[2], color[3], 0.9)
		b.text:SetText(jump.name .. "  " .. GREY .. jump.count .. "|r")
		b:SetWidth(math.ceil(b.text:GetStringWidth() or 60) + 20)
		b:SetPoint("LEFT", frame.jumps, "LEFT", x, 0)
		x = x + b:GetWidth() + 6
	end
	return true
end

local function RenderRelease(release, width)
	local content = frame.content
	frame.pageHeader.text:SetText(L["Version "] .. release.version)
	frame.meta:SetText(release.date .. (release.version == ns.VERSION and L["  ·  |cff20ff20installed|r"] or ""))
	local y = 0
	if release.feature then
		y = Feature(content, release.feature, width, y)
	end
	for i, section in ipairs(release.sections) do
		frame.sectionTops[i] = y
		y = Heading(content, section[1], #section[2], y)
		for _, change in ipairs(section[2]) do
			y = Change(content, change, SectionColor(section[1]), width, y)
		end
		y = y + 3
	end
	-- Only notes that need scrolling need a way to jump about in them.
	frame.PlaceNotes(y > NOTES_HEIGHT and Jumps(release) and JUMPS or 0)
	return y
end

-- Every change with the searched words in it, newest version first, under a header for each.
local function RenderFound(width)
	local content = frame.content
	local y, shown, total = 0, 0, 0
	for i, release in ipairs(ns.CHANGELOG) do
		local found = Matches(release)
		total = total + #found
		if #found > 0 and shown < MOST_FOUND then
			frame.sectionTops[i] = y
			y = Heading(content, release.version .. "  " .. GREY .. release.date .. "|r", #found, y, i)
			for _, match in ipairs(found) do
				if shown < MOST_FOUND then
					shown = shown + 1
					y = Change(content, match[1], SectionColor(match[2]), width, y)
				end
			end
			y = y + 3
		end
	end
	frame.pageHeader.text:SetText(L["Search: "] .. "|cffffffff" .. query .. "|r")
	frame.meta:SetText(shown < total and string.format(L["the newest %d of %d changes"], shown, total) or ChangesText(total))
	frame.nothing:SetShown(total == 0)
	frame.PlaceNotes(0)
	return y
end

local function RenderPage()
	local content = frame.content
	ResetPools()
	frame.sectionTops = {}
	frame.nothing:Hide()
	local width = content:GetWidth()
	local y = query and RenderFound(width) or RenderRelease(ns.CHANGELOG[selected], width)
	content:SetHeight(math.max(y, 1))
	frame.ScrollTo(0)
end

-- List ----------------------------------------------------------------------------------

-- The versions, newest first, a line for each month over its own. In a search, only those with
-- something in them.
local function Entries()
	local entries, month = {}, nil
	for i, release in ipairs(ns.CHANGELOG) do
		local found = query and #Matches(release)
		if found ~= 0 then
			local its = release.date:match("%a+ %d+$") or release.date
			if its ~= month then
				month = its
				entries[#entries + 1] = { month = month }
			end
			entries[#entries + 1] = { index = i, release = release, found = found }
		end
	end
	return entries
end

local function Refresh(fromTop)
	frame.list:SetEntries(Entries(), fromTop)
	RenderPage()
end

-- A version picked: its notes, or in a search, its part of what was found.
local function Pick(index)
	if query then
		frame.ScrollTo(frame.sectionTops[index] or frame.content:GetHeight())
		return
	end
	selected = index
	Refresh()
end

-- A version whole, from its header in a search.
function WhatsNew.Read(index)
	selected, query = index, nil
	frame.search:SetText("")
	Refresh()
	-- In view in the list, too.
	for at, entry in ipairs(frame.list.entries) do
		if entry.index == index and (at <= frame.list.offset or at > frame.list.offset + #frame.list.rows) then
			frame.list:ScrollTo(at - 3)
		end
	end
end

local function CreateRow(list, i, y)
	local row = ns.UI.Card(list, "Button")
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", EDGE, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y) -- clear of the scroll bar
	-- Chosen: a gold wash with the window's bar down its left.
	row.selectedBg = row:CreateTexture(nil, "BACKGROUND", nil, 2)
	row.selectedBg:SetAllPoints()
	row.selectedBg:SetColorTexture(1, 0.82, 0, 0.12)
	row.selectedEdge = row:CreateTexture(nil, "BORDER")
	row.selectedEdge:SetPoint("TOPLEFT")
	row.selectedEdge:SetPoint("BOTTOMLEFT")
	row.selectedEdge:SetWidth(3)
	row.selectedEdge:SetColorTexture(1, 0.82, 0, 0.95)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.month = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.month:SetPoint("BOTTOMLEFT", 10, 5)
	row.month:SetTextColor(0.72, 0.66, 0.55)
	row.label = row:CreateFontString(nil, "OVERLAY", "OneCastFontNormalSmall")
	row.label:SetPoint("LEFT", 10, 0)
	-- What it was about, and a dot if it's new since you last looked.
	row.about = row:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	row.about:SetPoint("LEFT", 54, 0)
	row.about:SetPoint("RIGHT", -16, 0)
	row.about:SetJustifyH("LEFT")
	row.about:SetWordWrap(false)
	row.dot = row:CreateTexture(nil, "OVERLAY")
	row.dot:SetSize(6, 6)
	row.dot:SetPoint("RIGHT", -5, 0)
	row.dot:SetColorTexture(0.12, 1, 0, 0.9)
	row:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Pick(self.entry.index)
	end)
	return row
end

local function PaintRow(row, entry)
	row.entry = entry
	local release = entry.release
	row:SetIndex(entry.index)
	row:EnableMouse(release ~= nil)
	row:SetEnabled(release ~= nil)
	row.month:SetText(entry.month or "")
	row.label:SetText(release and release.version or "")
	row.about:SetText(release and (entry.found and GREY .. ChangesText(entry.found) .. "|r" or Headline(release)) or "")
	row.dot:SetShown(release ~= nil and unread > 1 and entry.index <= unread)
	local chosen = release ~= nil and not query and entry.index == selected
	row.selectedBg:SetShown(chosen)
	row.selectedEdge:SetShown(chosen)
	local c = chosen and HIGHLIGHT_FONT_COLOR or NORMAL_FONT_COLOR
	row.label:SetTextColor(c.r, c.g, c.b)
end

-- Window --------------------------------------------------------------------------------

local function CreateWindow()
	local UI = ns.UI
	local f, inset = UI.CreatePage("OneCastWhatsNewFrame", L["What's new in OneCast  "] .. GREY .. "v" .. (ns.VERSION or "?") .. "|r",
		"Interface\\Icons\\INV_Scroll_03")

	-- Right of the portrait, above the inset: how much there is.
	local summary = f:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	summary:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 62, 6)
	f.summary = summary -- after the tabs it shares with Feedback (Hub.lua)
	summary:SetText(unread > 1
		and string.format(L["%d new versions since you last looked, marked with a dot."], unread)
		or string.format(L["%d versions and %d changes, newest first. Pick one to read it."], #ns.CHANGELOG, TotalChanges()))

	-- Left: the search, and the versions under it.
	local list = CreateFrame("Frame", nil, inset)
	list:SetPoint("TOPLEFT")
	list:SetPoint("BOTTOMLEFT")
	list:SetWidth(LIST_WIDTH)
	local listHeader = UI.SectionHeader(list, -GAP)
	listHeader.text:SetText(L["Versions"])
	f.search = UI.TryCreate("EditBox", "OneCastWhatsNewSearchBox", list, "SearchBoxTemplate")
		or CreateFrame("EditBox", "OneCastWhatsNewSearchBox", list, "InputBoxTemplate")
	f.search:SetHeight(20)
	f.search:SetFontObject("OneCastFontHighlightSmall") -- not the chat font text boxes come with
	f.search:SetAutoFocus(false)
	f.search:SetPoint("TOPLEFT", EDGE + 6, LIST_TOP - 1)
	f.search:SetPoint("TOPRIGHT", -EDGE, LIST_TOP - 1)
	f.search:HookScript("OnTextChanged", function(self)
		local text = strtrim(self:GetText() or ""):lower()
		text = #text >= MIN_LETTERS and text or nil
		if text ~= query then
			query = text
			Refresh(true)
		end
	end)
	f.search:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L["Search"])
		GameTooltip:AddLine(L["Finds every change with your words in it, in any version. The notes are in English."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.search:HookScript("OnLeave", GameTooltip_Hide)
	f.list = UI.ScrollList(list, -LIST_TOP + SEARCH, HEIGHT - 88 + LIST_TOP - SEARCH - EDGE, ROW_HEIGHT, CreateRow, PaintRow)

	-- Right: the version's header, and its notes scrolling under it.
	local page = CreateFrame("Frame", nil, inset)
	page:SetPoint("TOPLEFT", list, "TOPRIGHT", 0, 0)
	page:SetPoint("BOTTOMRIGHT")
	f.pageHeader = UI.SectionHeader(page, -GAP)
	f.meta = f.pageHeader:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.meta:SetPoint("RIGHT", -10, 0)
	f.meta:SetJustifyH("RIGHT")

	-- The sections' buttons, between the header and the notes.
	f.jumps = CreateFrame("Frame", nil, page)
	f.jumps:SetPoint("TOPLEFT", EDGE, LIST_TOP + 2)
	f.jumps:SetPoint("TOPRIGHT", -EDGE, LIST_TOP + 2)
	f.jumps:SetHeight(JUMPS - 6)

	-- The notes scroll with the window's own bar, as the version list does.
	local scroll = CreateFrame("ScrollFrame", "OneCastWhatsNewScroll", page)
	scroll:EnableMouseWheel(true)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(WIDTH - 10 - LIST_WIDTH - 2 * EDGE - 14, 1)
	scroll:SetScrollChild(content)
	local bar
	local function MaxScroll()
		return math.max(0, math.floor((content:GetHeight() or 0) - (scroll:GetHeight() or 0)))
	end
	local function ScrollTo(pixels)
		scroll:SetVerticalScroll(math.max(0, math.min(MaxScroll(), pixels)))
		bar:Set(math.floor(scroll:GetVerticalScroll() or 0), MaxScroll(), scroll:GetHeight() or 0, content:GetHeight() or 0)
	end
	bar = UI.ScrollBar(page, ScrollTo)
	-- The notes start `lower` down: under the sections' buttons, or in their place.
	function f.PlaceNotes(lower)
		scroll:ClearAllPoints()
		scroll:SetPoint("TOPLEFT", EDGE, LIST_TOP - lower)
		scroll:SetPoint("BOTTOMRIGHT", -EDGE - 14, EDGE)
		bar:ClearAllPoints()
		bar:SetPoint("TOPRIGHT", page, "TOPRIGHT", -EDGE + 2, LIST_TOP - lower)
		bar:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -EDGE + 2, EDGE)
	end
	f.PlaceNotes(0)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		ScrollTo((self:GetVerticalScroll() or 0) - delta * 40)
	end)
	f.nothing = Text(page, "OneCastFontHighlightSmall")
	f.nothing:SetPoint("TOPLEFT", EDGE + 4, LIST_TOP - 6)
	f.nothing:SetTextColor(0.66, 0.66, 0.66)
	f.nothing:SetText(L["No version mentions that. Try another word."])
	f.nothing:Hide()
	f.scroll, f.content, f.notesBar, f.ScrollTo = scroll, content, bar, ScrollTo

	-- With a controller: the notes as one stop (the game's navigation can't reach a scroll bar
	-- beside its text). There, the right stick and the D-pad's up and down scroll them.
	local function ScrollBy(pixels)
		ScrollTo((scroll:GetVerticalScroll() or 0) + pixels)
	end
	local notes = CreateFrame("Button", nil, page)
	notes:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
	notes:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 0, 0)
	notes:SetFrameLevel(scroll:GetFrameLevel() + 2)
	notes:EnableMouse(false) -- the mouse reads and wheels the page as ever
	notes.padScrollStop = true
	f.notes = notes
	f.padScrollOwns = function(button)
		return button == notes
	end
	if ns.Controller then
		ns.Controller.AdjustVertical(notes, function() ScrollBy(-60) end, function() ScrollBy(60) end)
	end

	-- Along the bottom: where to send requests, and the project page, selectable to copy.
	local footer = f:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	footer:SetPoint("BOTTOMLEFT", 14, 9)
	footer:SetText(L["OneCast on CurseForge"])
	local url = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
	url:SetSize(320, 18) -- the whole address (300 wide), never cut short
	url:SetFontObject("OneCastFontHighlightSmall") -- not the chat font text boxes come with
	url:SetPoint("LEFT", footer, "RIGHT", 14, 0)
	url:SetAutoFocus(false)
	url:SetText(PROJECT_URL)
	url:SetCursorPosition(0)
	url:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
	url:SetScript("OnTextChanged", function(self)
		if self:GetText() ~= PROJECT_URL then
			self:SetText(PROJECT_URL)
			self:HighlightText()
		end
	end)
	url:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	local hint = f:CreateFontString(nil, "OVERLAY", "OneCastFontDisableSmall")
	hint:SetPoint("LEFT", url, "RIGHT", 8, 0)
	hint:SetText(L["click, then Ctrl+C"])

	f:Hide()
	ns.Hub.Attach("news", f)
	return f
end

function WhatsNew.Show()
	NoteUnread() -- before this version counts as read, below
	frame = frame or CreateWindow()
	frame:Show()
	selected, query = 1, nil
	frame.search:SetText("")
	Refresh(true)
	if ns.db then
		ns.db.seenVersion = ns.VERSION
	end
	if ns.Hub and ns.Hub.UpdateBadges then
		ns.Hub.UpdateBadges()
	end
end

function WhatsNew.Toggle()
	if frame and frame:IsShown() then
		frame:Hide()
	else
		WhatsNew.Show()
	end
end

-- Login announcement --------------------------------------------------------------------

local function ChatLink()
	return "|cff71d5ff|H" .. LINK .. L["|h[What's new]|h|r"]
end

-- Clicking [What's new] in chat.
hooksecurefunc("SetItemRef", function(link)
	if link == LINK then
		WhatsNew.Show()
	end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
	-- After the login chat spam, so the line isn't buried.
	C_Timer.After(4, function()
		local db = ns.db
		if not db or db.loginMessage == false then
			return
		end
		-- Until the window has been opened for this version, point at it.
		if not db.seenVersion then
			ns.Print(string.format(L["|cffffffffv%s|r installed. See what it does: %s or /onecast new"],
				ns.VERSION, ChatLink()))
		elseif db.seenVersion ~= ns.VERSION then
			ns.Print(string.format(L["updated to |cffffffffv%s|r. See what changed: %s or /onecast new"],
				ns.VERSION, ChatLink()))
		else
			ns.Print(string.format(L["|cffffffffv%s|r loaded. %s  /onecast for options"], ns.VERSION, ChatLink()))
		end
	end)
end)

