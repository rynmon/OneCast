-- OneCast camp: Forever's fishing crafts for its wilderness camps, and the buffs they give.
--
-- Forever lets players build a campfire and place camp features by it. Fishing has three:
-- the Fish Bowl, the Fishing Rack and the Fishing Hut. Sitting by the fire for a minute gives
-- each feature's benefit for an hour; the Rack and the Hut give "Uncommon Fishing" and "Rare
-- Fishing", extra rewards while fishing. What those rewards are is decided by the server and
-- not published anywhere, so catches made under each buff are recorded here, to be shown in
-- the window's Camp page and in /onecast report.
--
-- Everything below is from Forever's game data on wago.tools (build 1.60.1.70862): recipe and
-- item IDs, reagents, the Fishing each needs (the craft's skill-up level and the item's own
-- requirement), the 15-minute features, the hour-long buffs and the shared hour cooldown.
-- Where the Blueprints, the Fish Bowl recipe and Seasonal Fish Steaks come from isn't in it:
-- `blueprintFrom` is from player reports (10 November 2026). The Rack's Blueprint dropping from
-- Gelihast is reported by several guides, which disagree only on the drop rate. The Hut's
-- dropping from Jammal'an the Prophet is one player's report, via a Wowhead comment (13 November 2026).

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Camp = {}
ns.Camp = Camp

Camp.CRAFTS = ns.Retranslate({
	{ key = "bowl", name = "Fish Bowl", recipe = 1229745, item = 279967, skill = 20,
		reagents = { { 6291, 1, "Raw Brilliant Smallfish" }, { 3371, 1, "Empty Vial" } },
		effect = L["+8% to all stats for an hour"],
		does = L["Placed by a campfire, it gives you and everyone sitting nearby +8% to all stats for an hour. It doesn't stack with Blessing of Kings."] },
	{ key = "rack", name = "Fishing Rack", recipe = 1262990, item = 279965, skill = 140,
		blueprint = 273141, blueprintName = "Blueprint: Fishing Rack", buff = 1280341, buffName = "Uncommon Fishing",
		blueprintFrom = L["drops from Gelihast in Blackfathom Deeps, not on every kill. Other players can trade it to you."],
		blueprintKnown = { name = "Gelihast", npc = 6243 }, -- confirmed: a drop from it isn't news
		blueprintShort = L["Gelihast, Blackfathom Deeps"],
		blueprintWhere = { zone = "Ashenvale", x = 0.145, y = 0.142, label = L["Blackfathom Deeps, for Gelihast's Blueprint"] },
		effect = L["Extra rewards for an hour, +8% stats"],
		reagents = { { 4470, 2, "Simple Wood" }, { 8925, 1, "Crystal Vial" }, { 8365, 2, "Raw Mithril Head Trout" } },
		does = L["Placed by a campfire, it gives Uncommon Fishing for an hour: extra rewards while you fish. It also provides lures and the Fish Bowl's +8% stats, and can replace a Fish Bowl."] },
	{ key = "hut", name = "Fishing Hut", recipe = 1262998, item = 279966, skill = 300,
		blueprint = 273119, blueprintName = "Blueprint: Fishing Hut", buff = 1280342, buffName = "Rare Fishing",
		blueprintFrom = L["reported to drop from Jammal'an the Prophet in the Sunken Temple (one player's report, not yet confirmed). Other players can trade it to you."],
		blueprintShort = L["Jammal'an, Sunken Temple (unconfirmed)"],
		blueprintWhere = { zone = "Swamp of Sorrows", x = 0.695, y = 0.536, label = L["The Sunken Temple, for Jammal'an's Blueprint"] },
		effect = L["Better rewards for an hour, +8% stats"],
		reagents = { { 4470, 5, "Simple Wood" }, { 14048, 2, "Bolt of Runecloth" }, { 273295, 1, "Seasonal Fish Steaks" } },
		-- What Rare Fishing brought up in 84 catches in Stranglethorn Vale (23 November 2026): ore,
		-- bars, herbs, hides, vials and Dream Dust beside the fish, and a trunk about one catch in three.
		does = L["Placed by a campfire, it gives Rare Fishing for an hour: greater extra rewards while you fish, such as ore, metal bars, herbs, hides and Dream Dust, and more trunks. It also provides lures and the Fish Bowl's +8% stats, and can replace a Fish Bowl."] },
})

-- Cooking recipes: a campfire holds this many features. Basic comes with Cooking; the others are
-- learned from blueprints that drop (Forever's client data and Wowhead, 16 November 2026).
Camp.CAMPFIRES = ns.Retranslate({
	{ name = "Basic Campfire", recipe = 1229737, holds = 3, withCooking = true, short = L["Comes with Cooking"], from = L["Learned with Cooking."] },
	{ name = "Journeyman Campfire", recipe = 1283400, holds = 5, blueprint = 273087, short = L["Blueprint: Lord Serpentis, Wailing Caverns"],
		from = L["Learned from Blueprint: Journeyman Campfire (Cooking 90), dropped by Lord Serpentis in Wailing Caverns, about 1 kill in 17. Made with Star Wood."] },
	{ name = "Expert Campfire", recipe = 1291341, holds = 10, blueprint = 273101, short = L["Blueprint: Slavecrusher Grox"],
		from = L["Learned from Blueprint: Expert Campfire (Cooking 200), dropped by Slavecrusher Grox, about 1 kill in 23. Made with Thick Logs."] },
})
-- A buff's or campfire's name in the game's language, else the English one kept here.
local function SpellName(spellID, english)
	return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID) or english
end

Camp.FEATURE_MINUTES = 15  -- a placed feature stands this long
Camp.SIT_SECONDS = 60      -- time by the fire before its benefits arrive
Camp.COOLDOWN_MINUTES = 60 -- shared by every camp feature

Camp.Count = ns.ItemCount

-- Every camp recipe, for Cooking.lua to remember those your Fishing and Cooking windows show as learned.
Camp.RECIPES = {}
for _, list in ipairs({ Camp.CRAFTS, Camp.CAMPFIRES }) do
	for _, entry in ipairs(list) do
		Camp.RECIPES[entry.recipe] = true
	end
end

-- Whether a craft or a campfire is learned, as far as the game or those windows have said.
function Camp.Known(entry)
	return ns.Cooking.Known(entry.recipe) or entry.withCooking and (ns.Cooking.Skill() or 0) > 0 or false
end

-- The camp fishing buff on you now, if any: the craft that gives it and seconds left. The
-- Hut's is the stronger, so it wins if both are somehow on.
function Camp.ActiveBuff()
	local found, left
	for _, craft in ipairs(Camp.CRAFTS) do
		if craft.buff then
			local on, _, expires = ns.PlayerAura(craft.buff)
			if on then
				found, left = craft, expires and expires > 0 and math.max(0, expires - GetTime()) or nil
			end
		end
	end
	return found, left
end

-- Catches made under each buff: { [buff key] = { catches, items = { [id] = count }, zones } }.
local function Records()
	local charDB = OneCastCharDB
	if not charDB then
		return nil
	end
	charDB.camp = charDB.camp or {}
	return charDB.camp
end

function Camp.Record(key)
	local records = Records()
	return records and records[key]
end

-- From the stats window's catch handling, with the zone and what came out of the water.
function Camp.OnCatch(zone, loot)
	local craft = Camp.ActiveBuff()
	local records = craft and Records()
	if not records then
		return
	end
	local r = records[craft.key]
	if not r then
		r = { catches = 0, items = {}, zones = {} }
		records[craft.key] = r
	end
	r.catches = r.catches + 1
	r.zones[zone] = (r.zones[zone] or 0) + 1
	for _, l in ipairs(loot) do
		r.items[l.id] = (r.items[l.id] or 0) + l.quantity
	end
end

-- Where the camp items whose source is unconfirmed drop: any loot window holding a Blueprint or
-- Seasonal Fish Steaks is recorded, with the creature it came from, for the data report.
-- OneCastCharDB.campDrops[itemID][sourceKey] = { zone, name, npc, count }.
Camp.TRACKED_DROPS = { [273295] = "Seasonal Fish Steaks" }
for _, craft in ipairs(Camp.CRAFTS) do
	if craft.blueprint then
		Camp.TRACKED_DROPS[craft.blueprint] = craft.blueprintName
	end
end

local Secret = ns.Secret

-- Corpses counted already: a loot window can be opened again, and the game can say it's ready
-- more than once. { [creature's GUID .. item ID] = true }, for the session.
local counted = {}

function Camp.OnLootReady()
	if not OneCastCharDB or not GetNumLootItems then
		return
	end
	for slot = 1, GetNumLootItems() do
		local link = GetLootSlotLink(slot)
		local id = link and not Secret(link) and tonumber(link:match("item:(%d+)"))
		local guid
		if id and Camp.TRACKED_DROPS[id] then
			guid = GetLootSourceInfo and GetLootSourceInfo(slot)
			if Secret(guid) then
				guid = nil
			end
		end
		local seen = guid and (guid .. ":" .. id)
		if id and Camp.TRACKED_DROPS[id] and not (seen and counted[seen]) then
			if seen then
				counted[seen] = true
			end
			local kind, npc = nil, nil
			if guid then
				kind = guid:match("^(%a+)")
				-- Creature-0-[server]-[instance]-[zone]-[npc ID]-[spawn]
				npc = tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)") or "")
			end
			local name
			local targetGUID = UnitGUID("target")
			if guid and targetGUID and not Secret(targetGUID) and targetGUID == guid then
				name = UnitName("target")
			end
			local zone = GetRealZoneText() or "?"
			local key = (kind == "Creature" and npc) and ("npc" .. npc) or ((kind or "unknown") .. ":" .. zone)
			local drops = OneCastCharDB.campDrops or {}
			OneCastCharDB.campDrops = drops
			drops[id] = drops[id] or {}
			local d = drops[id][key] or { zone = zone, count = 0 }
			drops[id][key] = d
			d.count = d.count + 1
			d.name = d.name or (not Secret(name) and name) or nil
			d.npc = d.npc or (kind == "Creature" and npc) or nil
			d.object = kind == "GameObject" or nil
			if ns.Report and ns.Report.Check then
				ns.Report.Check()
			end
		end
	end
end

-- The buff's name and seconds left, for the mini bar. Nil with none on.
function Camp.BuffLeft()
	local craft, left = Camp.ActiveBuff()
	if craft then
		return SpellName(craft.buff, craft.buffName), left
	end
end

-- "Rare Fishing  ·  42m", for the stats window and minimap tooltip, or nil with no buff on.
function Camp.StatusText()
	local craft, left = Camp.ActiveBuff()
	if not craft then
		return nil
	end
	if left then
		return string.format(L["%s  ·  %dm"], SpellName(craft.buff, craft.buffName), math.ceil(left / 60))
	end
	return SpellName(craft.buff, craft.buffName)
end

local function RefreshViews()
	if ns.Stats and ns.Stats.RefreshIfShown then
		ns.Stats.RefreshIfShown()
	end
	Camp.PaintPage()
end

-- Auras change all the time, in combat above all: only a buff starting or ending matters.
-- When one runs out, say so once: the next hour needs another sit by the fire. Not looked at in
-- combat, when the game can hide auras (which isn't one running out), but once after.
local had -- the buff's craft key, false for none, nil before login
local function CheckBuff()
	local craft = Camp.ActiveBuff()
	local now = craft and craft.key or false
	if now == had then
		return
	end
	if had and not now and ns.db and ns.db.campReminder then
		for _, gone in ipairs(Camp.CRAFTS) do
			if gone.key == had then
				local buff = C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(gone.buff) or SpellName(gone.buff, gone.buffName)
				local item = ns.ItemLink(gone.item, gone.name)
				ns.Print(buff .. L[" has worn off. Sit by a campfire with a "] .. item .. L[" to get it again."])
			end
		end
	end
	had = now
	RefreshViews()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterUnitEvent("UNIT_AURA", "player")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("LOOT_READY")
-- A recipe learned: Forever calls it LEARNED_SPELL_IN_SKILL_LINE, older clients LEARNED_SPELL_IN_TAB.
ns.RegisterAnyEvent(events, { "LEARNED_SPELL_IN_SKILL_LINE", "LEARNED_SPELL_IN_TAB" })
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		local craft = Camp.ActiveBuff()
		had = craft and craft.key or false
	elseif event == "UNIT_AURA" or event == "PLAYER_REGEN_ENABLED" then
		if had ~= nil and not InCombatLockdown() then
			CheckBuff()
		end
	elseif event == "LOOT_READY" then
		Camp.OnLootReady()
	else
		-- Reagents or a recipe changed: only the Camp page shows those.
		Camp.PaintPage()
	end
end)

-- What the buffs are worth ----------------------------------------------------------------------

local ENOUGH = 50 -- catches on each side before the comparison is more than a rough guide

-- What one of an item is worth today: a trunk, what yours have held on average.
local function Worth(id)
	local life = OneCastCharDB.lifetime
	local item = life and life.items and life.items[id]
	local count = item and item.count or 0
	if count > 0 then
		return (ns.Stats.CatchWorth(life, id, count) or 0) / count
	end
	return ns.Stats.ItemPrice(id) or 0
end

local function WorthOf(items)
	local worth = 0
	for id, n in pairs(items) do
		worth = worth + Worth(id) * n
	end
	return worth
end

-- Everything caught with either buff on, as one record.
local function AllRecords()
	local all = { catches = 0, items = {}, zones = {} }
	for _, craft in ipairs(Camp.CRAFTS) do
		local r = craft.buff and Camp.Record(craft.key)
		if r then
			all.catches = all.catches + r.catches
			for id, n in pairs(r.items) do
				all.items[id] = (all.items[id] or 0) + n
			end
			for zone, n in pairs(r.zones) do
				all.zones[zone] = (all.zones[zone] or 0) + n
			end
		end
	end
	return all
end

-- The catches with a buff on against those without, in the same zones: { catches, each }, twice. The
-- second is nil with nothing to compare.
function Camp.Compare(all)
	all = all or AllRecords()
	if all.catches == 0 then
		return nil
	end
	local with = { catches = all.catches, each = WorthOf(all.items) / all.catches }
	local catches, items = 0, {}
	for zone in pairs(all.zones) do
		local z = OneCastCharDB.zoneStats and OneCastCharDB.zoneStats[zone]
		if z then
			catches = catches + (z.catches or 0)
			for id, item in pairs(z.items or {}) do
				items[id] = (items[id] or 0) + (item.count or 0)
			end
		end
	end
	catches = catches - all.catches
	if catches <= 0 then
		return with
	end
	for id, n in pairs(all.items) do
		items[id] = math.max(0, (items[id] or 0) - n)
	end
	return with, { catches = catches, each = WorthOf(items) / catches }
end

-- Whether a buff brought it in and nothing else has: not a fish or a trunk, and never caught without
-- one, in enough catches without to say so.
local function IsExtra(id, all)
	local life = OneCastCharDB.lifetime
	local item = life and life.items and life.items[id]
	return life ~= nil and (life.catches or 0) - all.catches >= ENOUGH and not ns.Collection.IsFish(id)
		and (item and item.count or 0) <= all.items[id]
end

-- What the materials cost at auction, the names of those with no price there, and whether one of
-- them isn't a vial, which vendors sell for next to nothing: then it costs more than that.
local VIALS = { [3371] = true, [8925] = true }
local function Cost(craft)
	local cost, unpriced, more = 0, {}, false
	for _, r in ipairs(craft.reagents) do
		local price, source = ns.Stats.PriceInfo(r[1])
		if source and price and price > 0 then
			cost = cost + price * r[2]
		else
			unpriced[#unpriced + 1] = ns.ItemName(r[1], r[3])
			more = more or not VIALS[r[1]]
		end
	end
	return cost > 0 and cost or nil, unpriced, more
end

-- The Camp page --------------------------------------------------------------------------------
-- The buff on you now and what to do next across the top; then on the left each fishing craft (what
-- it does, what it's made from against your bags, where its Blueprint comes from), and on the right
-- whether the buffs pay off, what they've brought in, and the campfires.

local PAGE_WIDTH, EDGE, GAP, PAD = ns.UI.PAGE_WIDTH, 10, 8, 10
local TILE, NEXT, FIRE = 44, 24, 32
local TOP = GAP + TILE + 6 + NEXT + GAP -- the columns, under the tiles and the next step
local GREY, SOFT, GOOD, BAD, GOLD = "|cff9d9d9d", "|cffb8a88c", "|cff20ff20", "|cffff4040", "|cffffd100"
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local page

local Text, Icon, Place, PlaceHeader = ns.UI.Text, ns.UI.Icon, ns.UI.Place, ns.UI.PlaceHeader

-- A link in chat on Shift-click, the item's own tooltip on hover with `extra` lines after it.
local function ItemHover(region, itemID, extra)
	region:EnableMouse(true)
	region:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetItemByID(itemID)
		if extra then
			extra(GameTooltip)
		end
		GameTooltip:Show()
	end)
	region:SetScript("OnLeave", GameTooltip_Hide)
	region:SetScript("OnMouseUp", function()
		if IsModifiedClick and IsModifiedClick("CHATLINK") then
			local link = select(2, C_Item.GetItemInfo(itemID))
			ns.InsertChatLink(link)
		end
	end)
end

-- The map at the entrance of the dungeon a craft's Blueprint drops in.
local function ShowBlueprint(craft)
	local where = craft.blueprintWhere
	if not where or IsModifiedClick and IsModifiedClick("CHATLINK") then
		return
	end
	local mapID = ns.Book and ns.Book.ZoneMapID and ns.Book.ZoneMapID(where.zone)
	if mapID then
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		ns.UI.ShowOnMap(mapID, where.x, where.y, where.label)
	else
		ns.Print(L["the game has no map for "] .. where.zone .. ".")
	end
end

local function BlueprintTooltip(tip, craft)
	tip:AddLine(" ")
	tip:AddLine(L["It "] .. craft.blueprintFrom, 1, 1, 1, true)
	if craft.blueprintWhere then
		tip:AddLine(L["Click: a waypoint at the dungeon's entrance in "] .. craft.blueprintWhere.zone, 0.6, 0.8, 1)
	end
end

-- What a craft still needs, as "2 Simple Wood, 1 Crystal Vial", or nil with all of it in your bags.
local function Short(craft)
	local short = {}
	for _, r in ipairs(craft.reagents) do
		local left = r[2] - Camp.Count(r[1])
		if left > 0 then
			short[#short + 1] = left .. " " .. ns.ItemName(r[1], r[3])
		end
	end
	return #short > 0 and table.concat(short, ", ") or nil
end

-- The next step towards a fishing buff, the nearest first and the Hut before the Rack: what to say,
-- its craft, and whether it's to go and get the Blueprint.
local function NextStep()
	local hut, rack
	for _, craft in ipairs(Camp.CRAFTS) do
		if craft.key == "hut" then
			hut = craft
		elseif craft.key == "rack" then
			rack = craft
		end
	end
	local rank = ns.Stats.FishingSkill() or 0
	local best = { hut, rack }
	local function Name(craft)
		return ns.ItemName(craft.item, craft.name)
	end
	for _, craft in ipairs(best) do
		if Camp.Count(craft.item) > 0 then
			local on = Camp.ActiveBuff()
			if on then
				return string.format(L["Your next %s is ready for when %s runs out."], Name(craft), SpellName(on.buff, on.buffName)), craft
			end
			return string.format(L["Place your %s by a campfire and sit there for a minute."], Name(craft)), craft
		end
	end
	for _, craft in ipairs(best) do
		if Camp.Known(craft) and not Short(craft) then
			return string.format(L["You have what it takes to make a %s."], Name(craft)), craft
		end
	end
	for _, craft in ipairs(best) do
		if not Camp.Known(craft) and Camp.Count(craft.blueprint) > 0 then
			if rank >= craft.skill then
				return string.format(L["Learn to make a %s: its Blueprint is in your bags."], Name(craft)), craft
			end
			return string.format(L["Reach %d Fishing to learn the Blueprint in your bags."], craft.skill), craft
		end
	end
	for _, craft in ipairs(best) do
		if Camp.Known(craft) then
			return string.format(L["For a %s you still need: %s."], Name(craft), Short(craft)), craft
		end
	end
	if rank < rack.skill then
		return string.format(L["Reach %d Fishing for the %s."], rack.skill, Name(rack)), rack
	end
	return string.format(L["Get the %s's Blueprint: %s."], Name(rack), rack.blueprintShort), rack, true
end

-- A craft's card: built once, filled and sized by PaintCraft.
local function CraftCard(parent, craft)
	local c = ns.UI.Card(parent)
	c.craft = craft
	c.icon = Icon(c, 34)
	c.icon:SetPoint("TOPLEFT", 12, -6)
	c.made = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightOutline")
	c.made:SetPoint("BOTTOMRIGHT", c.icon, "BOTTOMRIGHT", 1, 1)
	c.status = Text(c)
	c.status:SetPoint("TOPRIGHT", -PAD - 6, -8)
	c.status:SetJustifyH("RIGHT")
	c.name = Text(c, "GameFontNormal")
	c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 10, -1)
	c.name:SetPoint("RIGHT", c.status, "LEFT", -6, 0)
	c.name:SetWordWrap(false)
	c.cost = Text(c)
	c.cost:SetPoint("TOPRIGHT", -PAD - 6, -25)
	c.cost:SetJustifyH("RIGHT")
	c.effect = Text(c)
	c.effect:SetPoint("TOPLEFT", 56, -25)
	c.effect:SetPoint("RIGHT", c.cost, "LEFT", -6, 0)
	c.effect:SetWordWrap(false)
	ItemHover(c, craft.item, function(tip)
		tip:AddLine(" ")
		tip:AddLine(craft.does, 1, 1, 1, true)
		if Camp.Known(craft) then
			tip:AddLine(L["You've learned to make it."], 0.12, 1, 0)
		else
			tip:AddLine(L["You haven't learned to make it yet."], 1, 0.3, 0.3)
			tip:AddLine(L["If you have, open your Fishing recipes once: that's where OneCast sees it."], 0.6, 0.6, 0.6, true)
		end
		local cost, unpriced = Cost(craft)
		if cost then
			tip:AddLine(" ")
			tip:AddDoubleLine(L["Materials, at auction"], ns.Stats.ShortGold(cost), 1, 0.82, 0, 1, 1, 1)
			if #unpriced > 0 then
				tip:AddLine(string.format(L["Not priced there: %s."], table.concat(unpriced, ", ")), 0.6, 0.6, 0.6, true)
			end
		end
	end)
	-- What it's made from: a shaded row each, what you have against what it takes at the right.
	c.reagents = {}
	for j, r in ipairs(craft.reagents) do
		local row = CreateFrame("Frame", nil, c)
		ns.UI.RowBackground(row, j)
		row.icon = Icon(row, 16)
		row.icon:SetPoint("LEFT", 4, 0)
		row.need = Text(row)
		row.need:SetPoint("RIGHT", -6, 0)
		row.need:SetJustifyH("RIGHT")
		row.name = Text(row)
		row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
		row.name:SetPoint("RIGHT", row.need, "LEFT", -6, 0)
		row.name:SetWordWrap(false)
		row.reagent = r
		ItemHover(row, r[1], function(tip)
			tip:AddLine(string.format(L["You have %d, and it takes %d."], Camp.Count(r[1]), r[2]), 1, 1, 1)
			local price, source = ns.Stats.PriceInfo(r[1])
			if source and price and price > 0 then
				tip:AddLine(string.format(L["%s each at auction."], ns.Stats.ShortGold(price)), 1, 1, 1)
			end
		end)
		c.reagents[j] = row
	end
	-- Where the Blueprint comes from: its tooltip, and a click for the dungeon's entrance.
	if craft.blueprint then
		local bp = CreateFrame("Button", nil, c)
		bp.text = Text(bp)
		bp.text:SetPoint("LEFT", 4, 0)
		bp.text:SetPoint("RIGHT", -4, 0)
		bp.text:SetWordWrap(false)
		bp:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		ItemHover(bp, craft.blueprint, function(tip)
			BlueprintTooltip(tip, craft)
		end)
		bp:SetScript("OnClick", function()
			ShowBlueprint(craft)
		end)
		c.blueprint = bp
	end
	return c
end

-- Learned, or what stands in the way: of a craft, or a campfire (which has no `skill` of Fishing's).
local function Status(entry)
	local rank, skill = ns.Stats.FishingSkill(), entry.skill
	if Camp.Known(entry) then
		return GOOD .. L["Learned|r"]
	elseif entry.blueprint and Camp.Count(entry.blueprint) > 0 then
		return GOLD .. L["Blueprint in your bags|r"]
	elseif skill and rank and rank < skill then
		return BAD .. string.format(L["Needs %d Fishing|r"], skill)
	end
	return GREY .. L["Not learned yet|r"]
end

-- Fills a craft's card and returns its height.
local function PaintCraft(c)
	local craft = c.craft
	c.icon:SetTexture(C_Item.GetItemIconByID(craft.item) or UNKNOWN_ICON)
	local made = Camp.Count(craft.item)
	c.made:SetText(made > 0 and made or "")
	c.name:SetText(ns.ItemName(craft.item, craft.name))
	c.status:SetText(Status(craft))
	c.effect:SetText(SOFT .. craft.effect .. "|r")
	local cost, _, more = Cost(craft)
	c.cost:SetText(cost and SOFT .. L["to make"] .. "|r " .. GOLD .. "~" .. ns.Stats.ShortGold(cost) .. (more and "+" or "") .. "|r" or "")
	local y = 46
	for _, row in ipairs(c.reagents) do
		local r = row.reagent
		local have = Camp.Count(r[1])
		row.icon:SetTexture(C_Item.GetItemIconByID(r[1]) or UNKNOWN_ICON)
		row.name:SetText(ns.ItemName(r[1], r[3]))
		row.need:SetText((have < r[2] and BAD or "|cffffffff") .. have .. "|r" .. GREY .. " / " .. r[2] .. "|r")
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 52, -y)
		row:SetPoint("TOPRIGHT", -PAD, -y)
		row:SetHeight(20)
		y = y + 20
	end
	local bp = c.blueprint
	if bp then
		local show = not Camp.Known(craft) and Camp.Count(craft.blueprint) == 0
		bp:SetShown(show)
		if show then
			bp.text:SetText(GOLD .. L["Blueprint:|r "] .. craft.blueprintShort)
			bp:ClearAllPoints()
			bp:SetPoint("TOPLEFT", 52, -y)
			bp:SetPoint("TOPRIGHT", -PAD, -y)
			bp:SetHeight(20)
			y = y + 20
		end
	end
	return y + 6
end

-- The time the buff has left, on its own tile: the page counts it down between paints.
local function PaintTime()
	local left = page.ends and page.ends - GetTime()
	page.tiles[2].value:SetText(left and left > 0 and ns.Stats.FormatDuration(left) or GREY .. "-|r")
end

local function PaintTiles(all)
	local tiles = page.tiles
	local craft, left = Camp.ActiveBuff()
	page.ends = left and GetTime() + left
	tiles[1].value:SetText(craft and SpellName(craft.buff, craft.buffName) or GREY .. L["None"] .. "|r")
	tiles[1].buff = craft and craft.buff
	PaintTime()
	local learned = 0
	for _, c in ipairs(Camp.CRAFTS) do
		learned = learned + (Camp.Known(c) and 1 or 0)
	end
	tiles[3].value:SetText(string.format(L["%d of %d"], learned, #Camp.CRAFTS))
	tiles[4].value:SetText(all.catches)
end

-- A row of the comparison: which catches, how many, and what one is worth.
local function PaintSide(row, label, side)
	row.label:SetText(label)
	row.catches:SetText(side and SOFT .. string.format(side.catches == 1 and L["%d catch"] or L["%d catches"], side.catches) .. "|r" or "")
	local worth = side and ns.Stats.ShortGold(side.each)
	row.value:SetText(not side and GREY .. "-|r" or side.catches < ENOUGH and GREY .. "~" .. worth .. "|r" or GOLD .. worth .. "|r")
end

local function PaintCompare(all)
	local with, without = Camp.Compare(all)
	PaintSide(page.sides[1], L["With a camp buff"], with)
	PaintSide(page.sides[2], L["Without, same zones"], without)
	local text = ""
	if with and without and without.each > 0 then
		local gain = math.floor((with.each / without.each - 1) * 100 + 0.5)
		text = string.format("%+d%%", gain)
		if with.catches < ENOUGH or without.catches < ENOUGH then
			text = GREY .. "~" .. text .. "|r"
		elseif gain ~= 0 then
			text = (gain > 0 and GOOD or BAD) .. text .. "|r"
		end
	end
	page.gain:SetText(text)
end

-- What each buff has brought in, the Hut's first, with each item's share of it.
local function CatchEntries(all)
	local entries = {}
	for i = #Camp.CRAFTS, 1, -1 do
		local craft = Camp.CRAFTS[i]
		local r = craft.buff and Camp.Record(craft.key)
		if r and r.catches > 0 then
			entries[#entries + 1] = { header = SpellName(craft.buff, craft.buffName),
				sub = SOFT .. string.format(r.catches == 1 and L["%d catch"] or L["%d catches"], r.catches) .. "|r" }
			local items, total = {}, 0
			for id, n in pairs(r.items) do
				items[#items + 1] = { key = id, count = n, extra = IsExtra(id, all) }
				total = total + n
			end
			table.sort(items, function(a, b)
				if a.count ~= b.count then
					return a.count > b.count
				end
				return a.key < b.key
			end)
			for _, item in ipairs(items) do
				item.share = item.count / total
				entries[#entries + 1] = item
			end
		end
	end
	return entries
end

local function CreateCatchRow(list, i, y)
	local row = ns.Log.CreateCatchRow(list, i, y)
	row:HookScript("OnEnter", function(self)
		if self.extra then
			GameTooltip:AddLine(L["An extra: you've only ever caught it with a camp buff on."], 1, 0.82, 0, true)
			GameTooltip:Show()
		end
	end)
	return row
end

local function PaintCatchRow(row, entry)
	ns.Log.PaintCatchRow(row, entry)
	row.extra = entry.extra
	if entry.extra then
		row.name:SetText(row.itemName .. "  " .. GOLD .. L["extra"] .. "|r")
	end
end

function Camp.PaintPage()
	local f = page
	if not (f and f:IsShown()) then
		return
	end
	local all = AllRecords()
	PaintTiles(all)

	local text, craft, blueprint = NextStep()
	f.next.text:SetText(GOLD .. L["Next:"] .. "|r " .. text)
	f.next.icon:SetTexture(C_Item.GetItemIconByID(craft.item) or UNKNOWN_ICON)
	f.next.craft, f.next.blueprint = craft, blueprint

	local y = PlaceHeader(f.craftsHeader, TOP)
	for _, c in ipairs(f.crafts) do
		local h = PaintCraft(c)
		Place(c, f.left, y, h)
		y = y + h + 6
	end

	PaintCompare(all)
	f.catch:SetEntries(CatchEntries(all))
	f.nothing:SetShown(all.catches == 0)

	for _, row in ipairs(f.fires) do
		local fire = row.fire
		row.icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(fire.recipe))
			or "Interface\\Icons\\Spell_Fire_Fire")
		row.name:SetText(SpellName(fire.recipe, fire.name))
		row.status:SetText(Status(fire))
	end
end

local function CreatePage()
	local UI = ns.UI
	local f, inset = UI.CreatePage("OneCastCampFrame", L["Camp"],
		C_Item.GetItemIconByID(279966) or "Interface\\Icons\\INV_Misc_Bag_EnchantedRunecloth")
	page = f

	f.tiles = {}
	local width = math.floor((PAGE_WIDTH - 10 - 2 * EDGE - 15) / 4)
	for i, caption in ipairs({ L["buff on you"], L["time left"], L["features learned"], L["catches with a buff"] }) do
		local tile = UI.StatTile(inset, i, -GAP)
		tile:SetWidth(width)
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", EDGE + (i - 1) * (width + 5), -GAP)
		tile.value:SetWidth(width - 10)
		tile.caption:SetWidth(width - 10)
		tile.caption:SetText(caption)
		f.tiles[i] = tile
	end
	f.tiles[1]:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		if self.buff then
			GameTooltip:SetSpellByID(self.buff)
		else
			GameTooltip:SetText(L["No camp buff on"])
			GameTooltip:AddLine(L["Sit by a campfire with a Fishing Rack or Fishing Hut to get one."], 1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	f.tiles[2].tooltip = string.format(L["Sit nearby for %d seconds: each feature's buff lasts an hour."], Camp.SIT_SECONDS)
	f.tiles[3].tooltip = L["The Fish Bowl, the Fishing Rack and the Fishing Hut."]
	f.tiles[4].tooltip = L["This character's, with Uncommon or Rare Fishing on."]

	local step = CreateFrame("Button", nil, inset)
	UI.RowBackground(step, 1)
	Place(step, inset, GAP + TILE + 6, NEXT)
	step:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	step.icon = Icon(step, 18)
	step.icon:SetPoint("LEFT", 6, 0)
	step.text = Text(step)
	step.text:SetPoint("LEFT", step.icon, "RIGHT", 8, 0)
	step.text:SetPoint("RIGHT", -PAD, 0)
	step.text:SetWordWrap(false)
	step:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetItemByID(self.blueprint and self.craft.blueprint or self.craft.item)
		if self.blueprint then
			BlueprintTooltip(GameTooltip, self.craft)
		else
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(self.craft.does, 1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	step:SetScript("OnLeave", GameTooltip_Hide)
	step:SetScript("OnClick", function(self)
		if self.blueprint then
			ShowBlueprint(self.craft)
		end
	end)
	f.next = step

	-- Two columns, each with its own headers.
	f.left = CreateFrame("Frame", nil, inset)
	f.left:SetPoint("TOPLEFT")
	f.left:SetPoint("BOTTOMRIGHT", inset, "BOTTOM", 0, 0)
	f.right = CreateFrame("Frame", nil, inset)
	f.right:SetPoint("TOPLEFT", inset, "TOP", 0, 0)
	f.right:SetPoint("BOTTOMRIGHT")

	f.craftsHeader = UI.SectionHeader(f.left, -TOP)
	f.craftsHeader.text:SetText(L["Camp features"])
	local how = UI.HeaderButton(f.craftsHeader)
	how:SetPoint("RIGHT", -4, 0)
	how:SetLabel(nil, L["How camps work"])
	how:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L["How camps work"])
		GameTooltip:AddLine(L["Build a campfire with Cooking, then place features beside it."], 1, 1, 1, true)
		GameTooltip:AddLine(string.format(L["Sit nearby for %d seconds: each feature's buff lasts an hour."], Camp.SIT_SECONDS), 1, 1, 1, true)
		GameTooltip:AddLine(string.format(L["Features stand %d minutes and share a %d-minute cooldown."],
			Camp.FEATURE_MINUTES, Camp.COOLDOWN_MINUTES), 1, 1, 1, true)
		GameTooltip:Show()
	end)
	how:SetScript("OnLeave", GameTooltip_Hide)
	f.how = how
	f.crafts = {}
	for i, craft in ipairs(Camp.CRAFTS) do
		f.crafts[i] = CraftCard(f.left, craft)
	end

	-- Whether the buffs pay off.
	local header = UI.SectionHeader(f.right, -TOP)
	header.text:SetText(L["Worth of a catch"])
	f.gain = header:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmall")
	f.gain:SetPoint("RIGHT", -10, 0)
	local y = PlaceHeader(header, TOP)
	f.sides = {}
	for i = 1, 2 do
		local row = CreateFrame("Frame", nil, f.right)
		UI.RowBackground(row, i)
		Place(row, f.right, y, 22)
		row.value = Text(row)
		row.value:SetPoint("RIGHT", -PAD, 0)
		row.value:SetJustifyH("RIGHT")
		row.catches = Text(row)
		row.catches:SetPoint("RIGHT", -80, 0)
		row.catches:SetJustifyH("RIGHT")
		row.label = Text(row)
		row.label:SetPoint("LEFT", PAD, 0)
		row.label:SetPoint("RIGHT", row.catches, "LEFT", -6, 0)
		row.label:SetWordWrap(false)
		row:EnableMouse(true)
		row:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L["Worth of a catch"])
			GameTooltip:AddLine(L["Your catches with Uncommon or Rare Fishing on, against those without in the same zones. At today's prices, with a trunk worth what yours have held."], 1, 1, 1, true)
			GameTooltip:AddLine(string.format(L["A rough guide until there are %d catches of each."], ENOUGH), 0.6, 0.6, 0.6, true)
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", GameTooltip_Hide)
		f.sides[i] = row
		y = y + 22
	end

	-- What they've brought in, down to the campfires at the foot.
	local fires = UI.PAGE_HEIGHT - 88 - GAP - #Camp.CAMPFIRES * FIRE - 28
	header = UI.SectionHeader(f.right, 0)
	header.text:SetText(L["Caught with the buffs"])
	y = PlaceHeader(header, y + GAP)
	f.catch = UI.ScrollList(f.right, y, fires - GAP - y, UI.ITEM_HEIGHT, CreateCatchRow, PaintCatchRow)
	f.nothing = Text(f.right)
	f.nothing:SetTextColor(0.66, 0.66, 0.66)
	f.nothing:SetWordWrap(true)
	f.nothing:SetPoint("TOPLEFT", EDGE + 4, -y - 6)
	f.nothing:SetPoint("RIGHT", -EDGE - 4, 0)
	f.nothing:SetText(L["Nothing yet. What you catch with Uncommon or Rare Fishing on shows here, to see what "]
		.. L["their extra rewards really are."])

	header = UI.SectionHeader(f.right, 0)
	header.text:SetText(L["Campfires"])
	y = PlaceHeader(header, fires)
	f.fires = {}
	for i, fire in ipairs(Camp.CAMPFIRES) do
		local row = CreateFrame("Frame", nil, f.right)
		UI.RowBackground(row, i)
		Place(row, f.right, y + (i - 1) * FIRE, FIRE)
		row.fire = fire
		row.icon = Icon(row, 22)
		row.icon:SetPoint("LEFT", 5, 0)
		row.status = Text(row)
		row.status:SetPoint("TOPRIGHT", -PAD, -4)
		row.status:SetJustifyH("RIGHT")
		row.name = Text(row)
		row.name:SetPoint("TOPLEFT", 36, -4)
		row.name:SetPoint("RIGHT", row.status, "LEFT", -6, 0)
		row.name:SetWordWrap(false)
		row.holds = Text(row)
		row.holds:SetPoint("BOTTOMRIGHT", -PAD, 4)
		row.holds:SetJustifyH("RIGHT")
		row.holds:SetText(SOFT .. L["holds|r "] .. fire.holds)
		row.from = Text(row)
		row.from:SetPoint("BOTTOMLEFT", 36, 4)
		row.from:SetPoint("RIGHT", row.holds, "LEFT", -6, 0)
		row.from:SetWordWrap(false)
		row.from:SetText(SOFT .. fire.short .. "|r")
		row:EnableMouse(true)
		row:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetSpellByID(fire.recipe)
			GameTooltip:AddLine(string.format(L["A Cooking recipe. Holds up to %d camp features."], fire.holds), 1, 1, 1, true)
			GameTooltip:AddLine(fire.from, 1, 0.82, 0, true)
			if not Camp.Known(fire) then
				GameTooltip:AddLine(L["If you have it, open your Cooking window once: that's where OneCast sees it."], 0.6, 0.6, 0.6, true)
			end
			GameTooltip:Show()
		end)
		row:SetScript("OnLeave", GameTooltip_Hide)
		f.fires[i] = row
	end

	-- The buff's time runs down while you look.
	local since = 0
	f:SetScript("OnUpdate", function(_, elapsed)
		since = since + elapsed
		if since < 1 or not f.ends then
			return
		end
		since = 0
		if f.ends <= GetTime() then
			Camp.PaintPage()
		else
			PaintTime()
		end
	end)
	f:SetScript("OnShow", Camp.PaintPage)
	f:Hide()
	ns.Hub.Attach("camp", f)
	return f
end

-- The Camp page, from the window's Camp tab or /onecast camp.
function Camp.ShowPage()
	page = page or CreatePage()
	if page:IsShown() then
		Camp.PaintPage()
	else
		page:Show() -- and paints
	end
end
