-- OneCast feedback: a bug report, an idea or the data report, built in the window and copied
-- out. WoW can't open a web page or send anything itself, so the page builds the text (with the
-- version and setup if you like) and holds the links to paste it at: CurseForge's comments or a
-- GitHub issue. The data report (Report.lua) is this character's fishing numbers, with what
-- they've found that OneCast doesn't know. No character name, realm or guild in any of it.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Feedback = {}
ns.Feedback = Feedback

Feedback.LINKS = {
	{ label = L["CurseForge"], url = "https://www.curseforge.com/wow/addons/onecast/comments" },
	{ label = L["GitHub"], bug = "https://github.com/rynmon/OneCast/issues/new?template=bug-report.yml",
		idea = "https://github.com/rynmon/OneCast/issues/new?template=feature-request.yml",
		data = "https://github.com/rynmon/OneCast/issues/new?template=data-report.yml",
		translation = "https://github.com/rynmon/OneCast/issues/new?template=translation.yml" },
}
local MAX_LETTERS = 2000
local LINK_ROW, LINK_LABEL = 26, 90 -- a link's row, and its name before the address

local EDGE, GAP, PAD = 10, 8, 10
local HEADER = 24
local PICK = GAP + HEADER + 6 + 24 -- step 1, across the top
local FOUND_TOP = GAP + HEADER + 48 -- the finds, under what they're for
local GREY, GOOD, GOLD = "|cff9d9d9d", "|cff20ff20", "|cffffd100"
local page

local KINDS = ns.Retranslate({
	bug = { label = L["Bug"], title = L["Bug report"], ask = L["What went wrong?"],
		hint = L["What you did, what you expected, and what happened instead."] },
	idea = { label = L["Idea"], title = L["Feature request"], ask = L["What would you like?"],
		hint = L["What it would do for you, and where in OneCast it would go."] },
	data = { label = L["Data report"], ask = L["Check what you've found"],
		hint = L["Nobody knows Forever's real fishing levels and loot, but your catches can tell. Point at a find for why it helps. No names are sent."] },
	translation = { label = L["Translation"], title = L["Better translation"], ask = L["What should it say?"],
		hint = L["The words as you see them now, and how you'd put them. One phrase or as many as you like."] },
})
local KIND_ORDER = { "bug", "idea", "data", "translation" }

-- Why each kind of find is worth sending, in a few words, by the start of its key; the whole of it is
-- in its tooltip.
local WHY = ns.Retranslate({
	level = L["Level unknown"], above = L["Needs more skill?"], below = L["Needs less skill?"],
	fish = L["New fish"], item = L["New catch"], confirm = L["Now seen in Forever"], place = L["Where it bites"],
	lure = L["New lure"], food = L["New fishing food"], drop = L["Where it drops"], camp = L["What it brings"],
	["journey:rank"] = L["Where it's taught"], ["journey:spell"] = L["Where it's taught"], ["journey:gear"] = L["New gear"],
})

-- OneCast is showing a translation, so there's one to improve.
function Feedback.Translated()
	return ns.LOCALES ~= nil and ns.LOCALES[ns.locale] ~= nil
end

local function Draft()
	local db = ns.db
	if not db then
		return { kind = "bug", text = "", setup = true }
	end
	db.feedback = db.feedback or { kind = "bug", text = "", setup = true }
	-- Left on Translation, then OneCast put in English: there's nothing to translate.
	if db.feedback.kind == "translation" and not Feedback.Translated() then
		db.feedback.kind = "bug"
	end
	return db.feedback
end

-- What's written for the kind picked. A translation is kept apart from the bug or idea, and
-- starts as a form to fill in.
local function DraftText(draft)
	if draft.kind ~= "translation" then
		return draft.text or ""
	end
	return draft.translation or (L["Now: "] .. "\n" .. L["Better: "] .. "\n" .. L["Where you saw it: "])
end

local function SetDraftText(draft, text)
	draft[draft.kind == "translation" and "translation" or "text"] = text
end

-- A phrase without its colours and the space at its ends, as it reads on screen.
local function Plain(text)
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- The English of any OneCast phrase written in `text`, on a line of its own or after "Now:", so
-- whoever corrects it can find it: "Köder = Lure" each.
local english -- plain translation -> its English phrases
local function EnglishLines(text)
	if not english then
		english = {}
		for phrase, translation in pairs(ns.LOCALES[ns.locale] or {}) do
			local key = Plain(translation)
			if key ~= "" then
				english[key] = english[key] or {}
				table.insert(english[key], (Plain(phrase):gsub("\n", " ")))
			end
		end
		for _, list in pairs(english) do
			table.sort(list)
		end
	end
	local out = {}
	local now = Plain(L["Now: "])
	local form = { [now] = true, [Plain(L["Better: "])] = true, [Plain(L["Where you saw it: "])] = true }
	for line in text:gmatch("[^\n]+") do
		line = Plain(line)
		if line:sub(1, #now) == now then
			line = Plain(line:sub(#now + 1))
		end
		if english[line] and not form[line] then -- the form's own labels are phrases too
			out[#out + 1] = line .. " = " .. table.concat(english[line], " / ")
		end
	end
	return out
end

-- Settings changed from their defaults, as "key=value", sorted.
local function ChangedSettings()
	local out = {}
	for key, default in pairs(ns.DEFAULTS or {}) do
		local value = ns.db and ns.db[key]
		if value ~= nil and value ~= default and type(value) ~= "table" then
			out[#out + 1] = key .. "=" .. tostring(value)
		end
	end
	table.sort(out)
	return out
end

-- Other addons turned on, by folder name.
local function OtherAddons()
	local out = {}
	local addons = C_AddOns
	local count = addons and addons.GetNumAddOns and addons.GetNumAddOns() or 0
	for i = 1, count do
		local name = addons.GetAddOnInfo(i)
		if type(name) == "string" and name ~= "OneCast" and addons.IsAddOnLoaded and addons.IsAddOnLoaded(i) then
			out[#out + 1] = name
		end
	end
	table.sort(out)
	return out
end

-- The version and setup, a fact a line.
function Feedback.SetupLines()
	local lines = {}
	local version, build = GetBuildInfo()
	lines[#lines + 1] = string.format(L["OneCast %s  ·  game %s (%s)  ·  %s"], ns.VERSION or "?", tostring(version or "?"),
		tostring(build or "?"), GetLocale and GetLocale() or "?")
	-- Called on its own: "a and f()" would keep only f's first value, and the cap showed as 0.
	local rank, maxRank, modifier
	if ns.Stats then
		rank, maxRank, modifier = ns.Stats.FishingSkill()
	end
	if rank then
		lines[#lines + 1] = string.format(L["Fishing %d/%d%s"], rank, maxRank or 0, (modifier or 0) > 0 and (" +" .. modifier) or "")
	end
	lines[#lines + 1] = L["Controller: "] .. ((ns.Controller and ns.Controller.Active and ns.Controller.Active()) and L["yes"] or L["no"])
	local changed = ChangedSettings()
	lines[#lines + 1] = L["Settings changed: "] .. (#changed > 0 and table.concat(changed, ", ") or L["none"])
	local addons = OtherAddons()
	lines[#lines + 1] = L["Other addons: "] .. (#addons > 0 and table.concat(addons, ", ") or L["none"])
	return lines
end

-- The whole text to paste.
function Feedback.Text()
	local draft = Draft()
	if draft.kind == "data" then
		-- The code is all the atlas reads; the full report says the same in words, for you to look over.
		return ns.Report and (draft.full and ns.Report.Text() or ns.Report.Code()) or ""
	end
	local kind = KINDS[draft.kind] or KINDS.bug
	local body = DraftText(draft):gsub("^%s+", ""):gsub("%s+$", "")
	local out = { kind.title, "", body ~= "" and body or L["(nothing written yet)"] }
	if draft.kind == "translation" then
		-- Said in English whatever the language: it's for whoever corrects the file.
		table.insert(out, 2, string.format("Language: %s (%s)", ns.locale, ns.LANGUAGE_NAMES[ns.locale] or ns.locale))
		local found = EnglishLines(body)
		if #found > 0 then
			out[#out + 1] = ""
			out[#out + 1] = "English:"
			for _, line in ipairs(found) do
				out[#out + 1] = line
			end
		end
	end
	if draft.setup then
		out[#out + 1] = ""
		out[#out + 1] = "---"
		for _, line in ipairs(Feedback.SetupLines()) do
			out[#out + 1] = line
		end
	end
	return table.concat(out, "\n")
end

-- How many letters are written, as the box's own limit counts them: an accented, Russian, Chinese or
-- Korean letter is one, though it's kept as two or three bytes.
local function LettersText(text)
	local _, letters = text:gsub("[^\128-\191]", "")
	return string.format(L["%s%d of %d|r"], GREY, letters, MAX_LETTERS)
end

local function LinkFor(link)
	return link.url or link[Draft().kind] or link.bug
end

---------------------------------------------------------------------------------------------
-- The page, in three steps: pick what to send along the top, write or check it on the left, and copy
-- it on the right, with where to paste it. The addresses come first there: what you copy last is what
-- gets pasted.

local Text = ns.UI.Text

-- A dark box with a thin border, for writing in and for copying from.
local function Box(parent)
	local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	if box.SetBackdrop then
		box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
		box:SetBackdropColor(0, 0, 0, 0.45)
		box:SetBackdropBorderColor(0.4, 0.4, 0.42, 1)
	end
	local scroll = CreateFrame("ScrollFrame", nil, box)
	scroll:SetPoint("TOPLEFT", 8, -6)
	scroll:SetPoint("BOTTOMRIGHT", -8, 6)
	local edit = CreateFrame("EditBox", nil, scroll)
	edit:SetMultiLine(true)
	edit:SetAutoFocus(false)
	edit:SetFontObject("OneCastFontHighlightSmall")
	edit:SetTextInsets(0, 0, 0, 0)
	edit:SetScript("OnEscapePressed", edit.ClearFocus)
	scroll:SetScrollChild(edit)
	scroll:SetScript("OnSizeChanged", function(self, width)
		edit:SetWidth(width)
	end)
	-- Keep the cursor in view as you type, and scroll with the wheel.
	edit:SetScript("OnCursorChanged", function(_, _, y, _, height)
		local top = scroll:GetVerticalScroll()
		local view = scroll:GetHeight()
		y = -y
		if y < top then
			scroll:SetVerticalScroll(y)
		elseif y + height > top + view then
			scroll:SetVerticalScroll(math.max(0, y + height - view))
		end
	end)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local most = math.max(0, edit:GetHeight() - self:GetHeight())
		self:SetVerticalScroll(math.min(most, math.max(0, self:GetVerticalScroll() - delta * 24)))
	end)
	box:EnableMouse(true)
	box:SetScript("OnMouseDown", function()
		edit:SetFocus()
	end)
	box.edit, box.scroll = edit, scroll
	return box
end

-- Runs `copied` when Ctrl+C (Cmd+C on a Mac) is pressed in a box: the game copies by itself, and says
-- nothing of it.
local function OnCopy(edit, copied)
	edit:SetScript("OnKeyDown", function(_, key)
		if (key == "C" or key == "X") and (IsControlKeyDown() or (IsMetaKeyDown and IsMetaKeyDown())) then
			copied()
		end
	end)
end

-- A web address to copy: read-only, all of it selected when clicked.
local function LinkBox(parent)
	local box = ns.UI.TryCreate("EditBox", nil, parent, "InputBoxTemplate") or CreateFrame("EditBox", nil, parent)
	box:SetAutoFocus(false)
	box:SetFontObject("OneCastFontHighlightSmall")
	box:SetHeight(20)
	box:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			self:SetText(self.url or "")
			self:HighlightText()
		end
	end)
	box:SetScript("OnEditFocusGained", function(self)
		self:HighlightText()
		page.Say(page.openIt, GOLD, L["Press Ctrl+C to copy the address."])
	end)
	box:SetScript("OnEditFocusLost", function(self)
		self:HighlightText(0, 0)
		self:SetCursorPosition(0)
	end)
	OnCopy(box, function()
		page.Reset() -- it takes the place of a message copied before
		page.Say(page.openIt, GOOD, L["Copied. Paste it in your browser, then do the rest."])
	end)
	box:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(self.url or "", 1, 1, 1) -- whole: the box may cut it short
		GameTooltip:Show()
	end)
	box:SetScript("OnLeave", GameTooltip_Hide)
	box:SetScript("OnEscapePressed", box.ClearFocus)
	box:SetScript("OnEnterPressed", box.ClearFocus)
	return box
end

-- A finding's row: what was found, why it's worth sending, and whether it's still to share. The rest of
-- it is in its tooltip.
local function CreateFound(list, i, y)
	local row = ns.UI.Lines(list, 1, nil, i)[1]
	row:SetHeight(ns.UI.ITEM_HEIGHT)
	row:SetPoint("TOPLEFT", EDGE, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y) -- clear of the scroll bar
	return row
end

local function PaintFound(row, entry)
	row.hint = nil
	local wanted = entry.wanted
	if wanted then
		ns.UI.SetLine(row, wanted.zone, "|cffb8a88c" .. (wanted.reports == 0 and L["No reports yet"]
			or wanted.reports == 1 and L["1 report so far"] or string.format(L["%d reports so far"], wanted.reports)) .. "|r", nil,
			string.format(L["You have %d catches here to share. Few players have reported on this zone, so yours would show what it really holds."],
				wanted.catches))
		return
	end
	local finding = entry.finding
	local why = WHY[finding.key:match("^journey:%a+") or finding.key:match("^%a+")] or L["New to OneCast"]
	local detail = finding.detail or finding.text
	ns.UI.SetLine(row, finding.title or finding.text, "|cffb8a88c" .. why .. "|r"
		.. (entry.new and "   " .. GOOD .. L["New|r"] or ""), nil, detail)
	row.hint = not entry.new and L["Already shared. It stays in the report."] or nil
end

local function PaintFinds(f)
	local unshared = {}
	for _, u in ipairs(ns.Report and ns.Report.Unshared() or {}) do
		unshared[u.key] = true
	end
	-- What's new first, then what's been shared, each in the report's order.
	local entries, old = {}, {}
	for _, finding in ipairs(ns.Report and ns.Report.Findings() or {}) do
		table.insert(unshared[finding.key] and entries or old, { finding = finding, new = unshared[finding.key] })
	end
	local new, all = #entries, #entries + #old
	-- Then the zones few have reported on.
	for _, wanted in ipairs(ns.Report and ns.Report.WantedZones() or {}) do
		entries[#entries + 1] = { wanted = wanted }
	end
	for _, entry in ipairs(old) do
		entries[#entries + 1] = entry
	end
	f.found:SetEntries(entries)
	f.foundEmpty:SetShown(#entries == 0)
	f.count:SetText(all == 0 and "" or new > 0 and string.format(L["%d new of %d"], new, all)
		or string.format(L["%s%d, all shared|r"], GREY, all))
end

-- What the report holds, in a line: "1 new find · 4 zones · 36 containers opened".
local function SummaryText()
	local new, zones, opened = ns.Report.Summary()
	local parts = { new == 0 and L["No new finds"] or new == 1 and L["1 new find"] or string.format(L["%d new finds"], new) }
	local more = ns.Report.MoreCatches()
	if more > 0 then
		parts[#parts + 1] = string.format(L["%d catches to share"], more)
	end
	if zones > 0 then
		parts[#parts + 1] = zones == 1 and L["1 zone"] or string.format(L["%d zones"], zones)
	end
	if opened > 0 then
		parts[#parts + 1] = opened == 1 and L["1 container opened"] or string.format(L["%d containers opened"], opened)
	end
	return table.concat(parts, "  " .. GREY .. "·|r  ")
end

local function Paint()
	local f = page
	if not (f and f:IsShown()) then
		return
	end
	local draft = Draft()
	local kind = KINDS[draft.kind] or KINDS.bug
	local data = draft.kind == "data"
	for key, b in pairs(f.kinds) do
		local on = key == draft.kind
		local label = b:GetFontString()
		if label then
			label:SetTextColor(on and 1 or 0.75, on and 0.82 or 0.75, on and 0 or 0.75)
		end
		if on then
			b:LockHighlight()
		else
			b:UnlockHighlight()
		end
	end
	f.ask.text:SetText("2.  " .. kind.ask)
	f.hint:SetText(kind.hint)
	-- Writing, for a bug or an idea; the findings, for the data report.
	for _, part in ipairs(f.writing) do
		part:SetShown(not data)
	end
	f.found:SetShown(data)
	f.foundEmpty:SetShown(false)
	f.comesTo:SetText(data and ns.Report and SummaryText() or "")
	f.copy:SetPoint("TOPLEFT", EDGE, -f.copyTop - (data and 20 or 0))
	if data then
		f.inReport = ns.Report and ns.Report.Findings()
		PaintFinds(f)
	else
		local text = DraftText(draft)
		if f.write.edit:GetText() ~= text then
			f.write.edit:SetText(text)
		end
		f.setup:SetChecked(draft.setup and true or false)
		f.count:SetText(LettersText(text))
	end
	f.full:SetShown(data)
	f.full:SetLabel(L["Show:"], draft.full and L["Full report"] or L["Code only"])
	f.copy.edit:SetText(Feedback.Text())
	f.copy.edit:SetCursorPosition(0)
	for _, row in ipairs(f.links) do
		row.box.url = LinkFor(row.link)
		row.box:SetText(row.box.url)
		row.box:SetCursorPosition(0)
	end
end

local function CreatePage()
	local UI = ns.UI
	local f, inset = UI.CreatePage("OneCastFeedbackFrame", L["Feedback"], "Interface\\Icons\\INV_Letter_15")
	page = f

	-- Step 1 across the top, over two columns: 2 on the left, 3 on the right.
	local T = CreateFrame("Frame", nil, inset)
	T:SetPoint("TOPLEFT")
	T:SetPoint("TOPRIGHT")
	T:SetHeight(PICK)
	local Left = CreateFrame("Frame", nil, inset)
	Left:SetPoint("TOPLEFT", 0, -PICK)
	Left:SetPoint("BOTTOMRIGHT", inset, "BOTTOM")
	local R = CreateFrame("Frame", nil, inset)
	R:SetPoint("TOPLEFT", inset, "TOP", 0, -PICK)
	R:SetPoint("BOTTOMRIGHT")

	local header = UI.SectionHeader(T, -GAP)
	header.text:SetText("1.  " .. L["Pick what to send"])
	f.kinds = {}
	local shown = #KIND_ORDER - (Feedback.Translated() and 0 or 1) -- Translation is last
	local width = math.floor((UI.PAGE_WIDTH - 10 - 2 * EDGE - (shown - 1) * GAP) / shown)
	for i, key in ipairs(KIND_ORDER) do
		local b = UI.GoldButton(T, width, 22)
		b:SetPoint("TOPLEFT", EDGE + (i - 1) * (width + GAP), -GAP - HEADER - 6)
		b:SetShown(i <= shown)
		b:SetText(KINDS[key].label)
		b:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			Draft().kind = key
			f.Reset()
			Paint()
		end)
		f.kinds[key] = b
	end

	-- Left: write it, or check what was found.
	f.ask = UI.SectionHeader(Left, -GAP)
	f.count = Text(f.ask)
	f.count:SetPoint("RIGHT", -10, 0)
	f.count:SetJustifyH("RIGHT")
	f.hint = Text(Left)
	f.hint:SetPoint("TOPLEFT", EDGE + 4, -GAP - HEADER - 8)
	f.hint:SetPoint("RIGHT", -EDGE, 0)
	f.hint:SetWordWrap(true)
	f.hint:SetTextColor(0.72, 0.66, 0.55)

	local write = Box(Left)
	write:SetPoint("TOPLEFT", f.hint, "BOTTOMLEFT", -4, -8)
	write:SetPoint("BOTTOMRIGHT", -EDGE, 64)
	write.edit:SetMaxLetters(MAX_LETTERS)
	write.edit:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			SetDraftText(Draft(), self:GetText())
			f.count:SetText(LettersText(self:GetText()))
			f.copy.edit:SetText(Feedback.Text())
			f.copy.edit:SetCursorPosition(0)
			f.Reset() -- what was copied isn't what it says now
		end
	end)
	f.write = write

	-- The data report's findings, in place of the writing.
	f.found = UI.ScrollList(Left, FOUND_TOP, UI.PAGE_HEIGHT - 88 - PICK - FOUND_TOP - GAP, UI.ITEM_HEIGHT, CreateFound, PaintFound)
	f.found:Hide()
	f.foundEmpty = Text(Left)
	f.foundEmpty:SetPoint("TOPLEFT", EDGE + 4, -FOUND_TOP - 6)
	f.foundEmpty:SetPoint("RIGHT", -EDGE, 0)
	f.foundEmpty:SetWordWrap(true)
	f.foundEmpty:SetTextColor(0.66, 0.66, 0.66)
	f.foundEmpty:SetText(L["Nothing new yet. Keep fishing: a zone's real level, a fish or treasure OneCast doesn't know, "]
		.. L["or what a camp buff brings in shows up here, ready to share. The report on the right still holds your numbers."])
	f.foundEmpty:Hide()

	local setup = CreateFrame("CheckButton", nil, Left, "UICheckButtonTemplate")
	setup:SetSize(24, 24)
	setup:SetPoint("BOTTOMLEFT", EDGE - 2, 34)
	setup:SetScript("OnClick", function(self)
		Draft().setup = self:GetChecked() and true or false
		f.Reset()
		Paint()
	end)
	f.setup = setup
	local setupLabel = Text(Left)
	f.writing = { write, setup, setupLabel }
	setupLabel:SetPoint("LEFT", setup, "RIGHT", 4, 1)
	setupLabel:SetText(L["Add your setup"])
	local setupNote = Text(Left)
	setupNote:SetPoint("TOPLEFT", setup, "BOTTOMLEFT", 4, -2)
	setupNote:SetPoint("RIGHT", -EDGE, 0)
	setupNote:SetWordWrap(true)
	setupNote:SetTextColor(0.72, 0.66, 0.55)
	setupNote:SetText(L["Versions, language, Fishing, controller, changed settings and other addons. No names."])
	table.insert(f.writing, setupNote)

	-- Right: where to send it, then the text to copy.
	header = UI.SectionHeader(R, -GAP)
	header.text:SetText("3.  " .. L["Copy it"])
	-- A line of what to do, which says what happened once you've done it.
	local function Step(y)
		local line = Text(R)
		line:SetPoint("TOPLEFT", EDGE + 4, -y)
		line:SetPoint("RIGHT", -EDGE, 0)
		line:SetWordWrap(false)
		return line
	end
	function f.Say(line, color, text)
		line:SetText(color .. text .. "|r")
	end
	local y = GAP + HEADER + 8
	f.openIt = Step(y)
	y = y + 18
	f.links = {}
	for i, link in ipairs(Feedback.LINKS) do
		local row = CreateFrame("Frame", nil, R)
		row:SetPoint("TOPLEFT", EDGE, -y)
		row:SetPoint("TOPRIGHT", -EDGE, -y)
		row:SetHeight(LINK_ROW)
		UI.RowBackground(row, i)
		row.label = Text(row, "OneCastFontNormalSmall")
		row.label:SetPoint("LEFT", PAD, 0)
		row.label:SetText(link.label)
		row.box = LinkBox(row)
		row.box:SetPoint("LEFT", LINK_LABEL, 0)
		row.box:SetPoint("RIGHT", -PAD, 0)
		row.link = link
		f.links[i] = row
		y = y + LINK_ROW
	end
	y = y + 10
	f.copyIt = Step(y)
	y = y + 20
	f.comesTo = Text(R)
	f.comesTo:SetPoint("TOPLEFT", EDGE + 4, -y)
	f.copyTop = y

	local selectAll = UI.HeaderButton(header)
	selectAll:SetPoint("RIGHT", -4, 0)
	selectAll:SetLabel(nil, L["Select all"])
	f.full = UI.HeaderButton(header)
	f.full:SetPoint("RIGHT", selectAll, "LEFT", -4, 0)
	f.full:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Draft().full = not Draft().full or nil
		f.Reset()
		Paint()
	end)
	f.full:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(Draft().full and L["Show only the code"] or L["Show the full report"])
		GameTooltip:AddLine(L["The code is one line with everything OneCast needs. The full report says the same in words, so you can read what you're sending."],
			1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.full:SetScript("OnLeave", GameTooltip_Hide)
	local copy = Box(R)
	copy:SetPoint("BOTTOMRIGHT", -EDGE, EDGE) -- its top is Paint's: under the summary, when there's one
	copy.edit:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			self:SetText(Feedback.Text())
			self:HighlightText()
		end
	end)
	copy.edit:SetScript("OnEditFocusGained", function(self)
		self:HighlightText()
		f.Say(f.copyIt, GOLD, L["Press Ctrl+C to copy it."])
	end)
	copy.edit:SetScript("OnEditFocusLost", function(self)
		self:HighlightText(0, 0)
	end)
	OnCopy(copy.edit, function()
		f.Say(f.copyIt, GOOD, L["Copied. Paste it on the page you opened."])
		-- Copying the report shares its findings: the tab's badge goes.
		if Draft().kind == "data" and ns.Report then
			ns.Report.MarkShared(f.inReport)
			f.comesTo:SetText(SummaryText())
			PaintFinds(f)
		end
	end)
	selectAll:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		copy.edit:SetFocus()
		copy.edit:HighlightText()
	end)
	f.copy = copy
	function f.Reset()
		f.Say(f.openIt, "|cffb8a88c", L["Copy an address and open it in your browser:"])
		f.Say(f.copyIt, "|cffb8a88c", L["Then copy this, and paste it on that page:"])
	end

	f:SetScript("OnShow", function()
		f.Reset()
		Paint()
	end)
	f:Hide()
	ns.Hub.Attach("feedback", f)
	return f
end

-- The Feedback page, from the window's tab or /onecast feedback.
function Feedback.Show()
	page = page or CreatePage()
	if page:IsShown() then
		Paint()
	else
		page:Show() -- and paints
	end
end

-- The data report: the Feedback page with Data report picked.
function Feedback.ShowReport()
	Draft().kind = "data"
	Feedback.Show()
end

function Feedback.ToggleReport()
	if page and page:IsShown() and Draft().kind == "data" then
		page:Hide()
	else
		Feedback.ShowReport()
	end
end

-- A catch or getaway while the data report is open: its findings and text again.
function Feedback.RefreshReport()
	if page and page:IsShown() and Draft().kind == "data" and not page.copy.edit:HasFocus() then
		Paint()
	end
end

function Feedback.Toggle()
	if page and page:IsShown() then
		page:Hide()
	else
		Feedback.Show()
	end
end
