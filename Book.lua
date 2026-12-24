-- OneCast collection: every fish (FishData.lua) in one scrolling grid, a section for each kind, caught ones
-- in colour with a tick and your count, missing ones greyed out, under how far you've got. Click a fish for
-- its own page: what it is and what it's worth, your catches, its recipes, and its zones by where it bites
-- best, with a map. The grid filters by kind, caught or missing, zone and a search. The Zones tab lists
-- every zone with the Fishing it needs and how many of its fish you've caught, and what's left to catch in
-- the one picked. Catch data comes from Collection.lua and is shared by all your characters.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Book = {}
ns.Book = Book

local UI = ns.UI
local WIDTH = UI.PAGE_WIDTH - 10             -- inside the page
local HEIGHT = UI.PAGE_HEIGHT - 60 - 28
local EDGE, GAP, HEADER = 10, 8, 28          -- HEADER: a section header and the room under it
local TILE = 44
local COLS, CELL_H = 8, 76
local CELL_W = math.floor((WIDTH - 2 * EDGE - 6) / COLS)
local LINE = 20                              -- a line on a fish's page
local LEFT = 330                             -- the narrow column, as wide as a stats page
local ZONE_ROW = 22
local FISH_ZONES = 9                         -- how many of a fish's zones show over its map
local MAX_CHARS = 4
local MAP_W, MAP_H = 420, 280                -- the fish page's map, 3:2 like the zone maps

local CATEGORIES = ns.Retranslate({
	{ key = "all", label = L["All"] },
	{ key = "fish", label = L["Fish"] },
	{ key = "special", label = L["Special"] },
	{ key = "trophy", label = L["Trophies"] },
	{ key = "bloated", label = L["Bloated"] },
	{ key = "treasure", label = L["Treasure"] },
})
local CAT_ORDER = { fish = 1, special = 2, trophy = 3, bloated = 4, treasure = 5 }
local CAT_NAME = ns.Retranslate({ fish = L["Fish"], special = L["Special catch"], trophy = L["Trophy fish"], bloated = L["Bloated fish"],
	treasure = L["Treasure"] })
local CAT_LEAD = ns.Retranslate({
	fish = L["A fish"],
	special = L["An unusual catch"],
	trophy = L["A trophy fish, kept for its size rather than eaten"],
	bloated = L["A bloated fish that can hold a pearl or other treasure when opened"],
	treasure = L["Treasure fished up from the water"],
})
local SHOW = { "all", "caught", "missing", "reach", "rare" }
local SHOW_LABEL = ns.Retranslate({ all = L["Showing: all"], caught = L["Showing: caught"], missing = L["Showing: missing"],
	reach = L["Showing: in reach"], rare = L["Showing: rare"] })

-- Rare and Very rare, by Classic's odds.
local function IsRare(fish)
	local rarity = ns.Rarity and ns.Rarity(fish.id)
	return rarity and (rarity.key == "rare" or rarity.key == "veryrare") or false
end

local TAN = { 0.72, 0.66, 0.55 }
local SOFT, GOOD, BAD, GREY = "|cffb8a88c", "|cff20ff20", "|cffff5048", "|cff9d9d9d"
local SEP = "  \194\183  "

local frame
-- view is "fish" or "zones"; cat, show, where (zone filter) and search pick the fish; fishID and zone are
-- the open fish page and its selected zone, list what its Previous and Next walk; pickedZone is the one
-- open on the Zones tab.
local state = { view = "fish", cat = "all", show = "all" }

local TryCreate, HasAtlas = UI.TryCreate, UI.HasAtlas

-- Fish data ------------------------------------------------------------------------------

local function FishName(fish)
	return ns.ItemName(fish.id, fish.name)
end

local function FishIcon(fish)
	return C_Item.GetItemIconByID(fish.id) or fish.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function FishQuality(fish)
	return C_Item.GetItemQualityByID(fish.id) or fish.quality or 1
end

-- Lowest zone fishing level among the fish's zones, listed or from elsewhere: its easiest waters.
local function EasiestSkill(fish)
	local best
	local function Consider(zone)
		local skill = ns.ZONE_FISHING_SKILL and ns.ZONE_FISHING_SKILL[zone]
		if skill and skill > 1 and (not best or skill < best) then
			best = skill
		end
	end
	for _, zone in ipairs(fish.zones or {}) do
		Consider(zone)
	end
	for _, extra in ipairs(fish.more or {}) do
		Consider(extra[1])
	end
	return best
end

-- Your Fishing with gear, lure and food, or nil before you've learned it.
local function EffectiveSkill()
	local rank, _, modifier = ns.Stats.FishingSkill()
	return rank and rank + (modifier or 0)
end

-- In reach: a fish with a known zone your Fishing (`effective`) already covers, and not one that
-- only bites during an event.
local function InReach(fish, effective)
	local needed = not fish.event and effective and EasiestSkill(fish)
	return needed and effective >= needed or false
end

local function AllFish()
	local list = {}
	for _, fish in ipairs(ns.FISH) do
		list[#list + 1] = fish
	end
	for _, found in ipairs(ns.Collection.Discovered()) do
		found.cat, found.zones = "fish", {}
		list[#list + 1] = found
	end
	return list
end

-- Whether the fish is known to bite in `zone`, or has been caught there.
local function FoundIn(fish, zone)
	if ns.Collection.CaughtIn(fish.id, zone) then
		return true
	end
	for _, z in ipairs(fish.zones or {}) do
		if z == zone then
			return true
		end
	end
	for _, extra in ipairs(fish.more or {}) do
		if extra[1] == zone then
			return true
		end
	end
	return false
end

-- Every zone a fish is known from or has been caught in, for the zone filter.
local function ZoneChoices()
	local set = ns.Collection.CaughtZones()
	for _, fish in ipairs(ns.FISH) do
		for _, z in ipairs(fish.zones or {}) do
			set[z] = true
		end
		for _, extra in ipairs(fish.more or {}) do
			set[extra[1]] = true
		end
	end
	local list = {}
	for z in pairs(set) do
		list[#list + 1] = z
	end
	table.sort(list)
	return list
end

-- The fish on show: chosen category, caught/missing, zone and search, by kind and then easiest waters first.
-- And how each kind stands, whatever's being shown of it: { [cat] = { caught, total } }.
local function Filtered()
	local out, kinds = {}, {}
	local effective = state.show == "reach" and EffectiveSkill() -- once, not for every fish
	for _, fish in ipairs(AllFish()) do
		if (state.cat == "all" or fish.cat == state.cat)
			and (not state.search or (ns.Search and ns.Search.MatchesFish(fish, state.search))
				or FishName(fish):lower():find(state.search, 1, true)) then
			if not state.where or FoundIn(fish, state.where) then
				local info = { total = ns.Collection.Total(fish.id) }
				local caught = info.total > 0
				local kind = kinds[fish.cat] or { caught = 0, total = 0 }
				kinds[fish.cat] = kind
				kind.caught, kind.total = kind.caught + (caught and 1 or 0), kind.total + 1
				if state.show == "all" or (state.show == "rare" and IsRare(fish))
					or (state.show == "reach" and not caught and InReach(fish, effective))
					or ((state.show == "caught" or state.show == "missing") and (state.show == "caught") == caught) then
					out[#out + 1] = { fish = fish, info = info, skill = EasiestSkill(fish) }
				end
			end
		end
	end
	table.sort(out, function(a, b)
		local ca, cb = CAT_ORDER[a.fish.cat] or 9, CAT_ORDER[b.fish.cat] or 9
		if ca ~= cb then
			return ca < cb
		end
		local sa, sb = a.skill or 999, b.skill or 999
		if sa ~= sb then
			return sa < sb
		end
		return FishName(a.fish) < FishName(b.fish)
	end)
	return out, kinds
end

-- Its chance a catch in `zone`, as a percent: Classic's, or where Classic has none, what players' reports
-- from Forever say. Nil if nobody knows.
local function OddsIn(fish, zone)
	local odds = ns.ODDS and ns.ODDS[fish.id]
	local pct = odds and odds.water and odds.water[zone]
	if not pct and ns.Atlas then
		local share = ns.Atlas.ItemShare(fish.id, zone)
		pct = share and share * 100
	end
	return pct and pct > 0 and pct or nil
end

-- Odds as they're written in a column: "36%", or below one in a hundred, "1 in 1,000".
local function OddsText(pct)
	if pct < 1 then
		return ns.OneIn(pct)
	end
	local text = string.format(pct < 9.95 and "%.1f%%" or "%.0f%%", pct):gsub("%.0%%", "%%")
	return text
end

local function ZoneSkill(zone)
	return ns.ZONE_FISHING_SKILL and ns.ZONE_FISHING_SKILL[zone]
end

-- Where a fish's best odds are: "in Stormwind City and 8 more zones", "from an Oily Blackmouth School".
function ns.RarityWhere(r)
	if r.pool then
		return string.format(r.where:match("^[AEIOU]") and L["from an %s"] or L["from a %s"], r.where)
	elseif r.others == 0 then
		return string.format(L["in %s"], r.where)
	end
	return string.format(r.others == 1 and L["in %s and 1 more zone"] or L["in %s and %d more zones"], r.where, r.others)
end

-- Zone maps ------------------------------------------------------------------------------

-- Zone name to uiMapID: every zone under Azeroth (947) in one call. A zone not found there
-- (one of Forever's own, say) falls back to a one-time scan of every map ID.
local zoneMaps, scanned
local ZONE_TYPE = Enum.UIMapType and Enum.UIMapType.Zone or 3

local function ScanMaps()
	scanned = true
	for mapID = 1, 3000 do
		local info = C_Map.GetMapInfo(mapID)
		if info and info.name and info.mapType == ZONE_TYPE then
			zoneMaps[info.name] = zoneMaps[info.name] or mapID
		end
	end
end

local function ZoneMapID(zone)
	if not zoneMaps then
		zoneMaps = {}
		for _, info in ipairs(C_Map.GetMapChildrenInfo and C_Map.GetMapChildrenInfo(947, ZONE_TYPE, true) or {}) do
			zoneMaps[info.name] = zoneMaps[info.name] or info.mapID
		end
	end
	if zone and not zoneMaps[zone] and not scanned then
		ScanMaps()
	end
	return zoneMaps[zone]
end

-- Explored-area overlays on top of the base art, all of them (MapOverlays.lua), so the map
-- shows fully revealed whatever this character has explored. Laid out as the world map
-- does: 256-pixel tiles, the last row and column cropped from a power-of-two file.
local OVERLAY_TILE = 256

local function FileSize(pixels)
	local size = 16
	while size < pixels do
		size = size * 2
	end
	return size
end

local function DrawOverlays(box, mapID, scale, offX, offY)
	local n = 0
	for _, o in ipairs(ns.MAP_OVERLAYS and ns.MAP_OVERLAYS[mapID] or {}) do
		local width, height, ox, oy = o[1], o[2], o[3], o[4]
		local cols, rows = math.ceil(width / OVERLAY_TILE), math.ceil(height / OVERLAY_TILE)
		for row = 1, rows do
			local h = row < rows and OVERLAY_TILE or height - OVERLAY_TILE * (rows - 1)
			local fileH = row < rows and OVERLAY_TILE or FileSize(h)
			for col = 1, cols do
				local w = col < cols and OVERLAY_TILE or width - OVERLAY_TILE * (cols - 1)
				local fileW = col < cols and OVERLAY_TILE or FileSize(w)
				n = n + 1
				local tex = box.overlays[n]
				if not tex then
					tex = box:CreateTexture(nil, "ARTWORK", nil, 1)
					box.overlays[n] = tex
				end
				tex:SetTexture(o[4 + (row - 1) * cols + col], nil, nil, "TRILINEAR")
				tex:SetTexCoord(0, w / fileW, 0, h / fileH)
				tex:SetSize(w * scale, h * scale)
				tex:ClearAllPoints()
				tex:SetPoint("TOPLEFT", box, "TOPLEFT", offX + (ox + OVERLAY_TILE * (col - 1)) * scale,
					-(offY + (oy + OVERLAY_TILE * (row - 1)) * scale))
				tex:Show()
			end
		end
	end
end

-- Pools you've found (Pools.lua), on the map as the game's own fishing-pool icon. Pools found
-- close together share one icon, with how many on it, so a stretch of coast doesn't fill with
-- overlapping marks; its tooltip lists them all.
local POOL_ICON = 16       -- the icon's size on the little map
local POOL_NEAR = 12       -- pools closer than this (in map pixels) share an icon

local function PoolIcon(box, n)
	box.poolCounts = box.poolCounts or {}
	local tex = box.poolDots[n]
	if not tex then
		tex = box:CreateTexture(nil, "OVERLAY", nil, 2)
		if not (ns.UI.HasAtlas("fishing-hole") and tex:SetAtlas("fishing-hole") ~= false) then
			-- Without the atlas: a round blue mark with a dark rim.
			tex:SetTexture("Interface\\Common\\Indicator-Gray")
			tex:SetVertexColor(0.35, 0.75, 1)
		end
		box.poolDots[n] = tex
		local count = box:CreateFontString(nil, "OVERLAY", "OneCastFontHighlightSmallOutline")
		count:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT", 4, -3)
		box.poolCounts[n] = count
	end
	tex:SetSize(POOL_ICON, POOL_ICON)
	tex:Show()
	return tex, box.poolCounts[n]
end

-- An invisible button over a pool icon: the pools there, when you were last at each, and a click
-- for the world map with a waypoint on it.
local function PoolHotspot(box, n, mapID, group)
	box.poolButtons = box.poolButtons or {}
	local b = box.poolButtons[n]
	if not b then
		b = CreateFrame("Button", nil, box)
		b:SetFrameLevel((box:GetFrameLevel() or 0) + 2)
		box.poolButtons[n] = b
	end
	b:SetSize(POOL_ICON + 4, POOL_ICON + 4)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if #group.pools == 1 then
			local pool = group.pools[1]
			GameTooltip:SetText(pool.name)
			GameTooltip:AddLine(L["A fishing pool you found here"] .. (pool.seen and (L[", last on "]
				.. ns.Date("%d %B", pool.seen)) or "") .. ".", 1, 1, 1, true)
		else
			GameTooltip:SetText(string.format(L["%d fishing pools found here"], #group.pools))
			-- Each kind once, with how many and when you last saw one.
			local kinds, order = {}, {}
			for _, pool in ipairs(group.pools) do
				local k = kinds[pool.name]
				if not k then
					k = { n = 0, seen = 0 }
					kinds[pool.name] = k
					order[#order + 1] = pool.name
				end
				k.n = k.n + 1
				k.seen = math.max(k.seen, pool.seen or 0)
			end
			table.sort(order)
			for _, name in ipairs(order) do
				local k = kinds[name]
				GameTooltip:AddDoubleLine(name .. (k.n > 1 and (" x" .. k.n) or ""),
					k.seen > 0 and ns.Date("%d %b", k.seen) or "", 1, 1, 1, 0.6, 0.6, 0.6)
			end
		end
		GameTooltip:AddLine(L["Pools move, so they may not be there now."], 0.6, 0.6, 0.6, true)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L["Click: show on the map, with a waypoint"], 0.6, 0.8, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	b:SetScript("OnClick", function()
		ns.UI.ShowOnMap(mapID, group.x, group.y, #group.pools == 1 and group.pools[1].name or L["Fishing pools"])
	end)
	b:Show()
	return b
end

-- The pools, grouped where they're close on this map: { x, y (map fractions), pools }.
local function PoolGroups(mapID, width, height)
	local groups = {}
	for _, pool in ipairs(ns.Pools.ForMap(mapID)) do
		local px, py = pool.x * width, pool.y * height
		local near
		for _, g in ipairs(groups) do
			if math.abs(g.px - px) < POOL_NEAR and math.abs(g.py - py) < POOL_NEAR then
				near = g
				break
			end
		end
		if near then
			near.pools[#near.pools + 1] = pool
			-- The icon goes to the middle of its pools.
			local n = #near.pools
			near.px, near.py = near.px + (px - near.px) / n, near.py + (py - near.py) / n
		else
			groups[#groups + 1] = { px = px, py = py, pools = { pool } }
		end
	end
	for _, g in ipairs(groups) do
		g.x, g.y = g.px / width, g.py / height
	end
	return groups
end

local function DrawPools(box, mapID, width, height, offX, offY)
	for i, group in ipairs(PoolGroups(mapID, width, height)) do
		local x, y = offX + group.px, -(offY + group.py)
		local hot = PoolHotspot(box, i, mapID, group)
		hot:ClearAllPoints()
		hot:SetPoint("CENTER", box, "TOPLEFT", x, y)
		local icon, count = PoolIcon(box, i)
		icon:ClearAllPoints()
		icon:SetPoint("CENTER", box, "TOPLEFT", x, y)
		count:SetText(#group.pools > 1 and tostring(#group.pools) or "")
		count:Show()
	end
end

-- Draw a zone's map art, scaled to fit the box. Returns the map ID, or nil if none.
local function DrawMap(box, zone)
	for _, list in ipairs({ box.tiles, box.overlays, box.poolDots, box.poolButtons or {}, box.poolCounts or {} }) do
		for _, tex in ipairs(list) do
			tex:Hide()
		end
	end
	local mapID = zone and ZoneMapID(zone)
	local layers = mapID and C_Map.GetMapArtLayers(mapID)
	local layer = layers and layers[1]
	local files = layer and C_Map.GetMapArtLayerTextures(mapID, 1)
	if not (files and #files > 0) then
		box.empty:Show()
		return nil
	end
	box.empty:Hide()
	local cols = math.ceil(layer.layerWidth / layer.tileWidth)
	local boxW, boxH = box.w or MAP_W, box.h or MAP_H
	local scale = math.min(boxW / layer.layerWidth, boxH / layer.layerHeight)
	local offX = (boxW - layer.layerWidth * scale) / 2
	local offY = (boxH - layer.layerHeight * scale) / 2
	for i, file in ipairs(files) do
		local tile = box.tiles[i]
		if not tile then
			tile = box:CreateTexture(nil, "ARTWORK", nil, 0)
			box.tiles[i] = tile
		end
		local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
		tile:SetTexture(file)
		tile:SetSize(layer.tileWidth * scale, layer.tileHeight * scale)
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", box, "TOPLEFT", offX + col * layer.tileWidth * scale,
			-(offY + row * layer.tileHeight * scale))
		tile:Show()
	end
	DrawOverlays(box, mapID, scale, offX, offY)
	DrawPools(box, mapID, layer.layerWidth * scale, layer.layerHeight * scale, offX, offY)
	return mapID
end

local function OpenZoneByName(zone)
	local mapID = zone and ZoneMapID(zone)
	if not mapID then
		ns.Print(L["the game has no map for "] .. (zone or L["that zone"]) .. ".")
		return false
	end
	return ns.UI.ShowOnMap(mapID)
end

-- Who sells a recipe (ns.RECIPE_SELLERS) to you: { npc, name, side, mapID, x, y, zone, mine },
-- your faction's first, nearest first: in your zone, then on your continent.
local function RecipeSellers(spellID)
	local entry = ns.RECIPE_SELLERS and ns.RECIPE_SELLERS[spellID]
	if not entry then
		return nil
	end
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	local mySide = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil
	local here = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	local pos = here and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(here, "player")
	local px, py
	if pos and pos.GetXY then
		px, py = pos:GetXY()
	end
	local function Continent(mapID)
		local info = mapID and C_Map.GetMapInfo(mapID)
		return info and info.parentMapID
	end
	local hereContinent = Continent(here)
	local list = {}
	for _, s in ipairs(entry) do
		local info = C_Map.GetMapInfo(s[4])
		local mine = s[3] == "B" or s[3] == mySide or mySide == nil
		local rank
		if s[4] == here and px then
			rank = (s[5] - px) ^ 2 + (s[6] - py) ^ 2
		elseif hereContinent and Continent(s[4]) == hereContinent then
			rank = 10
		else
			rank = 20
		end
		list[#list + 1] = { npc = s[1], name = s[2], side = s[3], mapID = s[4], x = s[5], y = s[6],
			zone = info and info.name or "?", mine = mine, rank = rank }
	end
	table.sort(list, function(a, b)
		if a.mine ~= b.mine then
			return a.mine
		end
		if a.rank ~= b.rank then
			return a.rank < b.rank
		end
		return a.name < b.name
	end)
	return list
end

local function SpellLink(spellID)
	return function()
		return C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(spellID)
	end
end

-- Building blocks ------------------------------------------------------------------------

local function QualityColor(quality)
	return ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
end

local function Header(parent, y, text)
	local header = UI.SectionHeader(parent, y)
	header.text:SetText(text or "")
	header.sub = UI.Text(header)
	header.sub:SetPoint("RIGHT", -10, 0)
	header.sub:SetTextColor(TAN[1], TAN[2], TAN[3])
	return header
end

-- The green dot for the zone you're in, as on the other pages.
local function HereDot(row)
	local dot = row:CreateTexture(nil, "OVERLAY")
	dot:SetTexture("Interface\\COMMON\\Indicator-Green")
	dot:SetSize(14, 14)
	return dot
end

-- A shaded line of a page that's laid out afresh for each fish: an icon if it has one, a gold label and a
-- value at the right. `tip(tooltip)` fills its tooltip, `click` and `right` are its clicks, and `link` gives
-- what a Shift-click puts in chat.
local function Line(parent)
	local row = UI.Card(parent, "Button")
	row:SetHeight(LINE)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.icon = UI.Icon(row, 16)
	row.icon:SetPoint("LEFT", 6, 0)
	row.value = UI.Text(row)
	row.value:SetPoint("RIGHT", -10, 0)
	row.value:SetJustifyH("RIGHT")
	row.value:SetWordWrap(false)
	row.label = UI.Text(row)
	row.label:SetWordWrap(false)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnEnter", function(self)
		if self.tip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			self.tip(GameTooltip)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	row:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			if self.right then
				self.right()
			end
			return
		end
		local link = self.link and IsModifiedClick("CHATLINK") and self.link()
		if link then
			ns.InsertChatLink(link)
		elseif self.click then
			self.click()
		end
	end)
	return row
end

local function SetLine(row, index, y, label, value, icon)
	row:SetIndex(index)
	row:ClearAllPoints()
	row:SetPoint("TOPLEFT", EDGE, -y)
	row:SetPoint("TOPRIGHT", -EDGE, -y)
	row.label:ClearAllPoints()
	row.icon:SetShown(icon ~= nil)
	if icon then
		row.icon:SetTexture(icon)
	end
	row.label:SetPoint("LEFT", icon and 28 or 10, 0)
	row.label:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
	row.label:SetText(label)
	row.label:SetTextColor(1, 0.82, 0)
	row.value:SetText(value or "")
	row.tip, row.click, row.right, row.link = nil, nil, nil, nil
	row:Show()
	return row
end

-- The grid -------------------------------------------------------------------------------

local function CreateCell(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(CELL_W, CELL_H)
	b.icon = UI.Icon(b, 44)
	b.icon:SetPoint("TOP", 0, -2)
	b.border = b:CreateTexture(nil, "OVERLAY")
	b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
	b.border:SetAllPoints(b.icon)
	b.check = b:CreateTexture(nil, "OVERLAY", nil, 2)
	b.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
	b.check:SetSize(18, 18)
	b.check:SetPoint("CENTER", b.icon, "TOPRIGHT", -2, -2)
	-- The rarity gem sits beside the icon, never over it.
	b.gem = b:CreateTexture(nil, "OVERLAY", nil, 3)
	b.gem:SetPoint("RIGHT", b.icon, "LEFT", -3, 0)
	b.gem:Hide()
	b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightOutline")
	b.count:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", -2, 2)
	b.name = UI.Text(b)
	b.name:SetWidth(CELL_W - 4)
	b.name:SetPoint("TOP", b.icon, "BOTTOM", 0, -3)
	b.name:SetJustifyH("CENTER")
	b.name:SetWordWrap(true)
	if b.name.SetMaxLines then
		b.name:SetMaxLines(2)
	end
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints(b.icon)
	hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	hl:SetBlendMode("ADD")
	b.padMore = true -- with a controller, X does what a right-click does
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnClick", function(self, mouseButton)
		if mouseButton == "RightButton" then
			UI.ShowItemMenu(self.fishID)
			return
		end
		local link = IsModifiedClick("CHATLINK") and ns.ItemLink(self.fishID)
		if link then
			ns.InsertChatLink(link)
			return
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Book.ShowFish(self.fishID)
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetItemByID(self.fishID)
		local info = ns.Collection.Get(self.fishID)
		GameTooltip:AddLine(" ")
		if info.total > 0 then
			GameTooltip:AddLine(string.format(info.total == 1 and L["Caught %d time"] or L["Caught %d times"], info.total)
				.. string.format(#info.chars == 1 and L[" on %d character"] or L[" on %d characters"], #info.chars), 0.6, 0.8, 1)
		else
			GameTooltip:AddLine(L["Not caught yet"], 0.7, 0.7, 0.7)
		end
		local rarity = ns.Rarity and ns.Rarity(self.fishID)
		if rarity then
			GameTooltip:AddLine(string.format(L["%s%s|r  ·  %s at best"], ns.RARITY_COLOR[rarity.key], L[rarity.label],
				OddsText(rarity.pct)), 0.8, 0.8, 0.8)
		end
		GameTooltip:AddLine(L["Click to open its page"], 0.6, 0.8, 1)
		GameTooltip:AddLine(L["Right-click: more (wanted, where it bites, Wowhead)"], 0.6, 0.8, 1)
		GameTooltip:AddLine(L["Shift-click: link in chat"], 0.6, 0.8, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

-- Cut gems from the game's own art (its followers' rarity gems), at their own shape.
local GEMS = {
	rare = { atlas = "adventurers-followers-rare-gem", w = 14, h = 15, icon = "Interface\\Icons\\INV_Misc_Gem_Sapphire_02" },
	veryrare = { atlas = "adventurers-followers-epic-gem", w = 14, h = 20, icon = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02" },
}

local function FillCell(cell, entry)
	local fish, info = entry.fish, entry.info
	local caught = info.total > 0
	cell.fishID = fish.id
	cell.icon:SetTexture(FishIcon(fish))
	cell.icon:SetDesaturated(not caught)
	cell.icon:SetVertexColor(caught and 1 or 0.55, caught and 1 or 0.55, caught and 1 or 0.55)
	-- Its colours show either way, so you can see what's rare before you've caught it: the icon
	-- alone is greyed until then. An uncaught border is a little dimmer.
	local color = QualityColor(FishQuality(fish))
	if color then
		local k = caught and 1 or 0.6
		cell.border:SetVertexColor(color.r * k, color.g * k, color.b * k)
	else
		cell.border:SetVertexColor(0.4, 0.35, 0.3)
	end
	cell.check:SetShown(caught and ns.db.collectionTicks ~= false)
	-- The game's own rarity gems (the mission table's), blue for Rare and purple for Very rare:
	-- coloured already, so they show bright on any icon, caught or not.
	local rarity = ns.Rarity and ns.Rarity(fish.id)
	local gem = rarity and GEMS[rarity.key]
	cell.gem:SetShown(gem and true or false)
	if gem then
		if HasAtlas(gem.atlas) then
			cell.gem:SetTexCoord(0, 1, 0, 1)
			cell.gem:SetAtlas(gem.atlas)
		else
			-- Without that art: the game's gem item icon, its square edge trimmed.
			cell.gem:SetTexture(gem.icon)
			cell.gem:SetTexCoord(0.15, 0.85, 0.15, 0.85)
		end
		cell.gem:SetSize(gem.w, gem.h)
	end
	cell.count:SetText(caught and info.total > 1 and info.total or "")
	cell.name:SetText(FishName(fish))
	cell.name:SetTextColor(caught and 1 or 0.55, caught and 1 or 0.55, caught and 1 or 0.55)
	cell:Show()
end

-- The grid scrolls by the line: a section's header, or a row of its fish. As many as fit are drawn.
local function CreateGrid(parent, top)
	local grid = CreateFrame("Frame", nil, parent)
	grid:SetPoint("TOPLEFT", 0, -top)
	grid:SetPoint("BOTTOMRIGHT", 0, GAP)
	grid.room = HEIGHT - top - GAP
	grid.lines, grid.offset, grid.headers, grid.cells = {}, 0, {}, {}
	local function Height(line)
		return line.kind and HEADER or CELL_H
	end
	local bar
	function grid:ScrollTo(offset)
		-- The furthest it goes: the last lines filling it.
		local most, used = #self.lines, 0
		while most > 0 and used + Height(self.lines[most]) <= self.room do
			used = used + Height(self.lines[most])
			most = most - 1
		end
		self.offset = math.max(0, math.min(most, offset))
		local y, h, c, seen = 0, 0, 0, 0
		for i = self.offset + 1, #self.lines do
			local line = self.lines[i]
			-- A header needs a row under it.
			if y + Height(line) + (line.kind and CELL_H or 0) > self.room then
				break
			end
			seen = seen + 1
			if line.kind then
				h = h + 1
				local header = self.headers[h]
				if not header then
					header = Header(self, 0)
					self.headers[h] = header
				end
				header:ClearAllPoints()
				header:SetPoint("TOPLEFT", EDGE, -y)
				header:SetPoint("TOPRIGHT", -EDGE - 6, -y)
				header.text:SetText(line.title)
				header.sub:SetText(line.sub)
				header:Show()
			else
				for column, entry in ipairs(line) do
					c = c + 1
					local cell = self.cells[c]
					if not cell then
						cell = CreateCell(self)
						self.cells[c] = cell
					end
					cell:ClearAllPoints()
					cell:SetPoint("TOPLEFT", EDGE + (column - 1) * CELL_W, -y)
					FillCell(cell, entry)
				end
			end
			y = y + Height(line)
		end
		for i = h + 1, #self.headers do
			self.headers[i]:Hide()
		end
		for i = c + 1, #self.cells do
			self.cells[i]:Hide()
		end
		bar:Set(self.offset, most, seen, #self.lines)
	end
	function grid:SetLines(lines, fromTop)
		self.lines = lines
		self:ScrollTo(fromTop and 0 or self.offset)
	end
	bar = UI.ScrollBar(grid, function(offset)
		grid:ScrollTo(offset)
	end)
	bar:SetPoint("TOPRIGHT")
	bar:SetPoint("BOTTOMRIGHT")
	grid:EnableMouseWheel(true)
	grid:SetScript("OnMouseWheel", function(self, delta)
		self:ScrollTo(self.offset - delta)
	end)
	return grid
end

-- How far you've got: all of it, what your Fishing covers that you've yet to catch, and the zone with the
-- most of those (the one you're in, if it's as good as any).
local function PaintProgress()
	local caught, total = ns.Collection.Progress()
	local effective, here = EffectiveSkill(), ns.Stats.CurrentZone()
	local reach, zones = 0, {}
	for _, fish in ipairs(AllFish()) do
		if not ns.Collection.HasCaught(fish.id) and InReach(fish, effective) then
			reach = reach + 1
			local seen = {}
			local function Count(zone)
				local needed = ZoneSkill(zone)
				if needed and needed <= effective and not seen[zone] then
					seen[zone] = true
					zones[zone] = (zones[zone] or 0) + 1
				end
			end
			for _, zone in ipairs(fish.zones or {}) do
				Count(zone)
			end
			for _, extra in ipairs(fish.more or {}) do
				Count(extra[1])
			end
		end
	end
	local best
	for zone, n in pairs(zones) do
		if not best or n > zones[best] or (n == zones[best] and best ~= here and (zone == here or zone < best)) then
			best = zone
		end
	end
	local tiles = frame.tiles
	tiles[1].value:SetText(string.format(L["%d of %d"], caught, total))
	tiles[2].value:SetText(effective and reach or "-")
	tiles[3].value:SetText(best or "-")
	tiles[3].caption:SetText(best and string.format(L["has %d of those"], zones[best]) or L["best zone for those"])
	tiles[3].zone = best
end

local function RenderGrid(fromTop)
	PaintProgress()
	local list, kinds = Filtered()
	state.list = list
	local lines, kind, row = {}, nil, nil
	for _, entry in ipairs(list) do
		local cat = entry.fish.cat
		if cat ~= kind then
			kind, row = cat, nil
			local k = kinds[cat]
			lines[#lines + 1] = { kind = cat, title = CAT_NAME[cat] or L["Catch"],
				sub = string.format(L["%d of %d caught"], k.caught, k.total) }
		end
		if not row or #row == COLS then
			row = {}
			lines[#lines + 1] = row
		end
		row[#row + 1] = entry
	end
	frame.grid:SetLines(lines, fromTop)
	frame.empty:SetShown(#list == 0)
	if state.show == "missing" and not state.search then
		frame.empty:SetText(L["Nothing missing here: all caught!"])
	elseif state.show == "rare" and not state.search then
		frame.empty:SetText(L["No rare catches here."])
	elseif state.show == "reach" and not state.search then
		frame.empty:SetText(L["Nothing left in reach: everything your skill covers here is caught."])
	elseif state.search then
		frame.empty:SetText(L["No catches match. The list under the search box looks through everything else."])
	elseif state.where or state.cat ~= "all" or state.show ~= "all" then
		frame.empty:SetText(L["No fish match."])
	else
		frame.empty:SetText(L["Nothing here yet."])
	end
	frame.pageLabel:SetText(#list > 0 and string.format(L["%d shown"], #list) or "")
end

-- A fish's page --------------------------------------------------------------------------

local TAG_TEXT = ns.Retranslate({
	classic = L["From Classic's data: not seen in Forever yet."],
	reported = L["Reported by players in Forever."],
	["found by you"] = L["Where you've caught it yourself."],
})

-- Every zone it's found in, and the pool it's likeliest from, by where it bites best; then those nobody has
-- odds for, as the data has them. { zone or pool, tag, pct }.
local function ZoneRows(fish, info)
	local rows, seen = {}, {}
	local function Add(zone, tag)
		if not seen[zone] then
			seen[zone] = true
			rows[#rows + 1] = { zone = zone, tag = tag, pct = OddsIn(fish, zone), order = #rows }
		end
	end
	for _, zone in ipairs(fish.zones or {}) do
		Add(zone)
	end
	for _, extra in ipairs(fish.more or {}) do
		Add(extra[1], extra[2])
	end
	for zone in pairs(info.zones) do
		Add(zone, "found by you") -- a key of TAG_TEXT, which has its words
	end
	local odds = ns.ODDS and ns.ODDS[fish.id]
	if odds and odds.pool then
		rows[#rows + 1] = { pool = odds.pool[1], pct = odds.pool[2], order = -1 }
	end
	table.sort(rows, function(a, b)
		local pa, pb = a.pct or 0, b.pct or 0
		if pa ~= pb then
			return pa > pb
		end
		return a.order < b.order
	end)
	return rows
end

local function RecipeTooltip(tip, recipe, use, raw, sellers, yours)
	tip:SetSpellByID(recipe[1])
	if recipe[4] then
		tip:AddLine(string.format(L["Needs %d %s."], recipe[4], recipe[3]), 1, 0.82, 0)
	end
	if use then
		local M = ns.Cooking.Money
		tip:AddLine(" ")
		tip:AddDoubleLine(L["Worth a fish cooked"], M(use.each) .. (use.unpriced and L[" or less"] or ""), 1, 0.82, 0, 1, 1, 1)
		if raw then
			tip:AddDoubleLine(L["Raw"], M(raw), 1, 0.82, 0, 1, 1, 1)
		end
		if use.need > 1 or use.makes > 1 then
			tip:AddLine(string.format(L["%d of these make %d."], use.need, use.makes), 0.8, 0.8, 0.8)
		end
		for _, extra in ipairs(use.extras) do
			tip:AddLine(string.format(L["Also takes %d %s."], extra[2], ns.ItemName(extra[1])), 0.8, 0.8, 0.8)
		end
		if use.food then
			tip:AddLine(string.format(L["Fishing food: +%d Fishing while Well Fed."], use.food), 0.12, 1, 0)
		end
		if not use.known then
			tip:AddLine(L["You don't know this recipe yet."], 0.8, 0.8, 0.8)
		end
	end
	if sellers then
		tip:AddLine(" ")
		tip:AddLine(L["The recipe is sold by:"], 1, 0.82, 0)
		for i, s in ipairs(sellers) do
			if i > 8 then
				tip:AddLine(string.format(L["and %d more"], #sellers - 8), 0.6, 0.6, 0.6)
				break
			end
			local where = string.format("%s (%.0f, %.0f)", s.zone, s.x * 100, s.y * 100)
			if s.mine then
				tip:AddDoubleLine(s.name, where, 1, 1, 1, 0.8, 0.8, 0.8)
			else
				tip:AddDoubleLine(s.name .. " (" .. (s.side == "A" and L["Alliance"] or L["Horde"]) .. ")", where, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5)
			end
		end
		if yours > 0 then
			tip:AddLine(L["Click: a waypoint to the nearest"], 0.6, 0.8, 1)
		end
		tip:AddLine(L["From Classic's data: Forever may differ."], 0.6, 0.6, 0.6, true)
	end
	tip:AddLine(L["Shift-click to link it in chat"], 0.6, 0.8, 1)
	tip:AddLine(L["Right-click: Wowhead link"], 0.6, 0.8, 1)
end

-- What it is, down the narrow column: its tiles, the facts, your catches and its recipes.
local function RenderFacts(fish, info, rows)
	local f = frame.facts
	f.used, f.headers = 0, f.headers or {}
	local y = GAP

	-- Its name and kind.
	local color = QualityColor(FishQuality(fish))
	local rarity = ns.Rarity and ns.Rarity(fish.id)
	f.title.icon:SetTexture(FishIcon(fish))
	f.title.icon:SetDesaturated(info.total == 0)
	if color then
		f.title.border:SetVertexColor(color.r, color.g, color.b)
	end
	f.title.name:SetText((color and color.hex or "|cffffffff") .. FishName(fish) .. "|r")
	f.title.kind:SetText((CAT_NAME[fish.cat] or L["Catch"])
		.. (rarity and SEP .. ns.RARITY_COLOR[rarity.key] .. L[rarity.label] .. "|r" or ""))
	f.title.fish = fish
	y = y + 48 + 4

	-- The headline numbers.
	local mine = OneCastCharDB and OneCastCharDB.lifetime
	local count = mine and mine.items and mine.items[fish.id] and mine.items[fish.id].count or 0
	local own = count > 0 and (mine.catches or 0) >= count and OddsText(count / mine.catches * 100) or nil
	local price = ns.Stats.ItemPrice and ns.Stats.ItemPrice(fish.id)
	f.tiles[1].value:SetText(info.total)
	f.tiles[1].tooltip = L["By all your characters."]
	f.tiles[2].value:SetText(own or "-")
	f.tiles[2].tooltip = own and string.format(L["%d of the %d catches this character has made, wherever they were."], count, mine.catches)
		or L["This character hasn't caught one yet."]
	f.tiles[3].value:SetText(price and price > 0 and ns.Stats.ShortGold(price) or "-")
	f.tiles[3].tooltip = ns.Cooking and ns.Cooking.PageLine(fish.id)
		or L["What one sells for: at auction if you have a price addon, else to a vendor."]
	y = y + TILE + GAP

	local lines, section, shade = f.lines, 0, 0
	local function Section(text)
		section, shade = section + 1, 0
		local header = f.headers[section]
		if not header then
			header = Header(f, 0)
			f.headers[section] = header
		end
		header:ClearAllPoints()
		header:SetPoint("TOPLEFT", EDGE, -y)
		header:SetPoint("TOPRIGHT", -EDGE, -y)
		header.text:SetText(text)
		header:Show()
		y = y + HEADER
	end
	local function Add(label, value, tip, icon)
		f.used, shade = f.used + 1, shade + 1
		local row = lines[f.used]
		if not row then
			row = Line(f)
			lines[f.used] = row
		end
		SetLine(row, shade, y, label, value, icon)
		row.tip = tip
		y = y + LINE
		return row
	end
	local function Words(title, text)
		return function(tooltip)
			tooltip:SetText(title, 1, 0.82, 0)
			tooltip:AddLine(text, 1, 1, 1, true)
		end
	end

	-- The facts, a line each; the whole story of each on hover.
	Section(L["About it"])
	local skill, effective = EasiestSkill(fish), EffectiveSkill()
	Add(L["Fishing needed"], skill and ((effective and effective < skill and BAD or "|cffffffff") .. skill .. "|r") or GREY .. L["not known yet"] .. "|r",
		Words(L["Fishing needed"], (CAT_LEAD[fish.cat] or L["A catch"]) .. "."
			.. (skill and string.format(L[" Its easiest waters need %d Fishing so none get away."], skill) or "")
			.. (fish.discovered and L[" Not in OneCast's records yet: you found this one yourself."] or "")))
	if rarity then
		Add(L["Best odds"], OddsText(rarity.pct), Words(L["Best odds"],
			string.format(L["%s of catches %s, by Classic's odds."], OddsText(rarity.pct), ns.RarityWhere(rarity))))
	end
	state.biting = ns.Biting.NowText(fish.id)
	if state.biting then
		local row = Add(L["Right now"], state.biting, function(tooltip)
			ns.Biting.FillTooltip(fish.id)
			local hours = ns.Biting.Describe(fish.id)
			if hours then
				tooltip:AddLine(hours, 1, 1, 1, true)
			end
			tooltip:AddLine(L["Click: see what's biting now."], 0.6, 0.8, 1, true)
		end)
		row.click = function()
			ns.Biting.ShowPage()
		end
	end
	if fish.event == "extravaganza" and ns.Extravaganza then
		Add(L["Bites only in"], L["the Extravaganza"], Words(L["Fishing Extravaganza"], ns.Extravaganza.Describe(fish.id)))
	end
	y = y + GAP

	Section(L["Your catches"])
	if info.total > 0 then
		local many = #info.chars > MAX_CHARS
		for i = 1, many and MAX_CHARS - 1 or #info.chars do
			Add(info.chars[i].name, info.chars[i].count).label:SetTextColor(1, 1, 1)
		end
		if many then
			Add(string.format(L["and %d more"], #info.chars - MAX_CHARS + 1), "", function(tooltip)
				tooltip:SetText(L["Your catches"], 1, 0.82, 0)
				for _, who in ipairs(info.chars) do
					tooltip:AddDoubleLine(who.name, who.count, 1, 1, 1, 1, 1, 1)
				end
			end).label:SetTextColor(TAN[1], TAN[2], TAN[3])
		end
		local day, night = 0, 0
		for h, n in pairs(info.hours) do
			if h - 1 >= 6 and h - 1 < 18 then
				day = day + n
			else
				night = night + n
			end
		end
		if day + night > 0 then
			Add(L["Day and night"], string.format(L["%d by day, %d at night"], day, night), Words(L["Day and night"],
				ns.Clock(L["Day is 06:00-18:00 realm time. Counted from your logged catches."])))
		end
		if info.first then
			Add(L["First caught"], ns.Date("%d %b %Y", info.first.time), Words(L["First caught"],
				string.format(L["On %s by %s%s."], ns.Date("%d %B %Y", info.first.time), info.first.char or "?",
					info.first.zone and string.format(L[" in %s"], info.first.zone) or "")))
		end
	else
		-- Where to try: the best odds your Fishing covers, else the best there are.
		local try
		for _, r in ipairs(rows) do
			local needed = r.zone and ZoneSkill(r.zone)
			if r.zone and needed and effective and needed <= effective then
				try = r.zone
				break
			end
		end
		for _, r in ipairs(rows) do
			try = try or r.zone
		end
		Add(L["Not caught yet"], try and string.format(L["try %s"], try) or "")
	end
	y = y + GAP

	-- Its recipes, as many as there's room for: what each needs, with what it's worth and who sells it on hover.
	local recipes = fish.recipes or {}
	if #recipes > 0 then
		Section(L["Used in"])
		local uses, raw = {}, nil
		if ns.Cooking then
			uses, raw = ns.Cooking.Uses(fish.id)
		end
		local useOf = {}
		for _, use in ipairs(uses) do
			useOf[use.spell] = use
		end
		local fit = math.max(1, math.floor((HEIGHT - y - 4) / LINE))
		local shown = #recipes > fit and fit - 1 or #recipes
		for i = 1, shown do
			local recipe = recipes[i]
			local sellers = RecipeSellers(recipe[1])
			local yours = 0
			for _, s in ipairs(sellers or {}) do
				yours = yours + (s.mine and 1 or 0)
			end
			local row = Add(recipe[2], SOFT .. recipe[3] .. (recipe[4] and " " .. recipe[4] or "") .. "|r", function(tooltip)
				RecipeTooltip(tooltip, recipe, useOf[recipe[1]], raw, sellers, yours)
			end)
			row.label:SetTextColor(1, 1, 1)
			row.link = SpellLink(recipe[1])
			row.right = function()
				UI.ShowWowhead("spell", recipe[1])
			end
			local nearest = yours > 0 and sellers[1]
			if nearest and nearest.mine then
				row.click = function()
					UI.ShowOnMap(nearest.mapID, nearest.x, nearest.y, string.format(L["%s in %s"], nearest.name, nearest.zone))
				end
			end
		end
		if shown < #recipes then
			Add(string.format(L["and %d more"], #recipes - shown), "", function(tooltip)
				tooltip:SetText(L["Used in"], 1, 0.82, 0)
				for i = shown + 1, #recipes do
					tooltip:AddDoubleLine(recipes[i][2], recipes[i][3] .. (recipes[i][4] and " " .. recipes[i][4] or ""), 1, 1, 1, 0.8, 0.8, 0.8)
				end
			end).label:SetTextColor(TAN[1], TAN[2], TAN[3])
		end
	end
	for i = f.used + 1, #lines do
		lines[i]:Hide()
	end
	for i = section + 1, #f.headers do
		f.headers[i]:Hide()
	end
end

-- The columns of a fish's zones, from the right: its odds, the Fishing the zone needs, and how many you've
-- caught there. Their captions are in the header.
local ODDS_W, NEEDS_W, MINE_W = 74, 62, 62

local function Columns(row, font)
	row.odds = UI.Text(row, font)
	row.odds:SetPoint("RIGHT", -8, 0)
	row.odds:SetWidth(ODDS_W)
	row.needs = UI.Text(row, font)
	row.needs:SetPoint("RIGHT", row.odds, "LEFT", -4, 0)
	row.needs:SetWidth(NEEDS_W)
	row.mine = UI.Text(row, font)
	row.mine:SetPoint("RIGHT", row.needs, "LEFT", -4, 0)
	row.mine:SetWidth(MINE_W)
	for _, fs in ipairs({ row.odds, row.needs, row.mine }) do
		fs:SetJustifyH("RIGHT")
		fs:SetWordWrap(false)
	end
end

local function ListRow(list, i, y, height)
	local row = CreateFrame("Button", nil, list)
	row:SetHeight(height)
	row:SetPoint("TOPLEFT", EDGE, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y) -- clear of the scroll bar
	UI.RowBackground(row, i)
	row.selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
	row.selected:SetAllPoints()
	row.selected:SetColorTexture(1, 0.82, 0, 0.16)
	row.selected:Hide()
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnLeave", GameTooltip_Hide)
	row.name = UI.Text(row)
	row.name:SetWordWrap(false)
	return row
end

local function NeedsText(zone, effective)
	local needs = ZoneSkill(zone)
	if not needs then
		return GREY .. "-|r"
	end
	return (effective and effective < needs and BAD or "|cffffffff") .. needs .. "|r"
end

local function FishZoneRow(list, i, y)
	local row = ListRow(list, i, y, LINE)
	row.padMore = true
	row.dot = HereDot(row)
	row.dot:SetPoint("LEFT", 4, 0)
	Columns(row)
	row.name:SetPoint("LEFT", 22, 0)
	row.name:SetPoint("RIGHT", row.mine, "LEFT", -4, 0)
	row:SetScript("OnClick", function(self, button)
		local zone = self.entry.zone
		if not zone then
			return
		elseif button == "RightButton" then
			OpenZoneByName(zone)
			return
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		state.zone = zone
		Book.Refresh()
	end)
	row:SetScript("OnEnter", function(self)
		local e, fish = self.entry, state.fish
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(e.zone or e.pool, 1, 0.82, 0)
		if e.pool then
			GameTooltip:AddDoubleLine(L["Odds from this pool"], OddsText(e.pct), 1, 0.82, 0, 1, 1, 1)
			GameTooltip:AddLine(L["Classic's odds, for a catch from the pool itself."], 0.8, 0.8, 0.8, true)
			GameTooltip:Show()
			return
		end
		local here = ns.ODDS and ns.ODDS[fish.id] and ns.ODDS[fish.id].water and ns.ODDS[fish.id].water[e.zone]
		if here then
			GameTooltip:AddDoubleLine(L["Odds here (Classic)"], OddsText(here), 1, 0.82, 0, 1, 1, 1)
		end
		-- Forever's own rate, from players' reports, once they've counted enough catches.
		local share, total, reports
		if ns.Atlas then
			share, total, reports = ns.Atlas.ItemShare(fish.id, e.zone)
		end
		if share and share > 0 then
			GameTooltip:AddDoubleLine(L["In Forever"], string.format(reports == 1 and L["%s (%d catches counted, %d report)"]
				or L["%s (%d catches counted, %d reports)"], OddsText(share * 100), total, reports), 1, 0.82, 0, 1, 1, 1)
		end
		if e.tag then
			GameTooltip:AddLine(TAG_TEXT[e.tag] or e.tag, 0.8, 0.8, 0.8, true)
		end
		GameTooltip:AddLine(ns.Stats.ZoneVerdict(e.zone), 1, 1, 1, true)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L["Click: show it on the map"], 0.6, 0.8, 1)
		GameTooltip:AddLine(L["Right-click: open the world map"], 0.6, 0.8, 1)
		GameTooltip:Show()
	end)
	return row
end

local function PaintFishZone(row, e)
	row.entry = e
	row.selected:SetShown(e.zone ~= nil and e.zone == state.zone)
	row.dot:SetShown(e.zone ~= nil and e.zone == ns.Stats.CurrentZone())
	row.name:SetText(e.zone or e.pool .. "  " .. SOFT .. L["pool"] .. "|r")
	row.odds:SetText(e.pct and OddsText(e.pct) or GREY .. "-|r")
	row.needs:SetText(e.zone and NeedsText(e.zone, state.effective) or "")
	row.mine:SetText(e.zone and state.fishInfo.zones[e.zone] or "")
end

local function RenderFish(newFish)
	local entry
	state.index = nil
	for i, e in ipairs(state.list or {}) do
		if e.fish.id == state.fishID then
			entry, state.index = e, i
		end
	end
	if not entry then
		local fish = ns.FISH_BY_ID[state.fishID]
		if not fish then
			for _, found in ipairs(ns.Collection.Discovered()) do
				if found.id == state.fishID then
					fish = found
					found.cat, found.zones = "fish", {}
				end
			end
		end
		if not fish then
			state.fishID = nil
			return false
		end
		entry = { fish = fish }
	end
	local fish, info = entry.fish, ns.Collection.Get(entry.fish.id)
	state.fish, state.fishInfo, state.effective = fish, info, EffectiveSkill()
	local rows = ZoneRows(fish, info)
	if not state.zone then
		for _, r in ipairs(rows) do
			state.zone = state.zone or r.zone
		end
	end
	RenderFacts(fish, info, rows)
	frame.fishZones:SetEntries(rows, newFish)
	frame.noZones:SetShown(#rows == 0)
	frame.mapID = DrawMap(frame.map, state.zone)
	local pools = frame.mapID and #ns.Pools.ForMap(frame.mapID) or 0
	frame.mapHeader.text:SetText(state.zone or L["Map"])
	frame.mapHeader.sub:SetText(pools > 0 and string.format(pools == 1 and L["%d pool found"] or L["%d pools found"], pools) or "")
	frame.openMap:SetEnabled(frame.mapID ~= nil)

	local count = state.list and #state.list or 0
	frame.pageLabel:SetText(state.index and string.format(L["%d of %d"], state.index, count) or "")
	frame.prev:SetEnabled(state.index and state.index > 1 or false)
	frame.next:SetEnabled(state.index and state.index < count or false)
	return true
end

-- Zones ----------------------------------------------------------------------------------

-- One zone's fish: how many are known there and how many you've caught, for the world map, and for the
-- stats window at every cast and catch: so nothing's added up here that isn't needed.
function Book.ZoneFishCount(zone)
	local count = { caught = 0, total = 0, missing = {} }
	for _, fish in ipairs(AllFish()) do
		if FoundIn(fish, zone) then
			count.total = count.total + 1
			if ns.Collection.HasCaught(fish.id) then
				count.caught = count.caught + 1
			else
				count.missing[#count.missing + 1] = fish
			end
		end
	end
	return count
end

-- Every zone with a level or a fish, the easiest first and those with no known level last:
-- { zone, needs, caught, total, missing = { fish, ... } }.
function Book.ZoneList()
	local byZone, list = {}, {}
	local function Zone(zone)
		local z = byZone[zone]
		if not z then
			z = { zone = zone, needs = ZoneSkill(zone), caught = 0, total = 0, missing = {} }
			byZone[zone] = z
			list[#list + 1] = z
		end
		return z
	end
	for zone in pairs(ns.ZONE_FISHING_SKILL or {}) do
		Zone(zone)
	end
	for _, zone in ipairs(ns.ZONE_FISHING_UNKNOWN or {}) do
		Zone(zone)
	end
	for _, fish in ipairs(AllFish()) do
		local info, seen = ns.Collection.Get(fish.id), {}
		local function Count(zone)
			if seen[zone] then
				return
			end
			seen[zone] = true
			local z = Zone(zone)
			z.total = z.total + 1
			if info.total > 0 then
				z.caught = z.caught + 1
			else
				z.missing[#z.missing + 1] = fish
			end
		end
		for _, zone in ipairs(fish.zones or {}) do
			Count(zone)
		end
		for _, extra in ipairs(fish.more or {}) do
			Count(extra[1])
		end
		for zone in pairs(info.zones) do
			Count(zone)
		end
	end
	table.sort(list, function(a, b)
		local na, nb = a.needs or math.huge, b.needs or math.huge
		if na ~= nb then
			return na < nb
		end
		return a.zone < b.zone
	end)
	return list
end

-- How a zone stands with you, in a few words.
local function ZoneStatusText(status)
	if status.kind == "ok" then
		return GOOD .. L["no fish get away|r"]
	elseif status.kind == "short" then
		return BAD .. string.format(L["%d short|r"], status.short)
	elseif status.kind == "getaways" then
		return BAD .. L["fish get away|r"]
	elseif status.kind == "outgrown" then
		return SOFT .. L["got away at "] .. status.escapeSkill .. "|r"
	elseif status.kind == "clear" then
		return GOOD .. L["no getaways|r"]
	elseif status.kind == "note" then
		return GOOD .. L["no minimum|r"]
	end
	return GREY .. L["not known yet"] .. "|r"
end

local function CreateZoneRow(list, i, y)
	local row = ListRow(list, i, y, ZONE_ROW)
	row.padMore = true
	row.dot = HereDot(row)
	row.dot:SetPoint("LEFT", 4, 0)
	Columns(row)
	row.odds:SetWidth(54) -- caught here, not odds
	row.mine:SetWidth(110)
	row.name:SetPoint("LEFT", 22, 0)
	row.name:SetPoint("RIGHT", row.mine, "LEFT", -4, 0)
	row:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			OpenZoneByName(self.entry.zone)
			return
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		state.pickedZone, state.trophiesOpen = self.entry.zone, false
		Book.Refresh()
	end)
	row:SetScript("OnEnter", function(self)
		local z = self.entry
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(z.zone, 1, 0.82, 0)
		GameTooltip:AddLine(ns.Stats.ZoneVerdict(z.zone), 1, 1, 1, true)
		if z.total > 0 then
			GameTooltip:AddLine(string.format(L["You've caught %d of the %d fish known here."], z.caught, z.total), 1, 1, 1, true)
		else
			GameTooltip:AddLine(L["No fish known here yet."], 0.7, 0.7, 0.7, true)
		end
		GameTooltip:AddLine(L["Click: what's left to catch"], 0.6, 0.8, 1)
		GameTooltip:AddLine(L["Right-click: open the world map"], 0.6, 0.8, 1)
		GameTooltip:Show()
	end)
	return row
end

local function PaintZoneRow(row, z)
	row.entry = z
	row.selected:SetShown(z.zone == state.pickedZone)
	row.dot:SetShown(z.zone == ns.Stats.CurrentZone())
	row.name:SetText(z.zone)
	-- Only what the level doesn't already say: getaways seen here, a reported quirk.
	local status = ns.Stats.ZoneStatus(z.zone)
	row.mine:SetText((status.kind == "getaways" or status.kind == "outgrown" or status.kind == "note") and ZoneStatusText(status) or "")
	row.needs:SetText(NeedsText(z.zone, state.effective))
	row.odds:SetText(z.total == 0 and GREY .. "-|r"
		or (z.caught == z.total and GOOD or "|cffffffff") .. z.caught .. "/" .. z.total .. "|r")
end

local function CreateMissingRow(list, i, y)
	local row = ListRow(list, i, y, ZONE_ROW)
	row.icon = UI.Icon(row, 18)
	row.icon:SetPoint("LEFT", 6, 0)
	row.odds = UI.Text(row)
	row.odds:SetPoint("RIGHT", -8, 0)
	row.odds:SetWidth(ODDS_W)
	row.odds:SetJustifyH("RIGHT")
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
	row.name:SetPoint("RIGHT", row.odds, "LEFT", -4, 0)
	row:SetScript("OnClick", function(self, button)
		local fish = self.entry.fish
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		if not fish then
			state.trophiesOpen = not state.trophiesOpen
			GameTooltip:Hide()
			Book.Refresh()
		elseif button == "RightButton" then
			UI.ShowItemMenu(fish.id)
		else
			-- Previous and Next go through what's left here.
			state.list = {}
			for _, e in ipairs(list.entries) do
				if e.fish then
					state.list[#state.list + 1] = { fish = e.fish }
				end
			end
			local zone = state.pickedZone
			Book.ShowFish(fish.id)
			state.zone = zone
			Book.Refresh()
		end
	end)
	row:SetScript("OnEnter", function(self)
		local e = self.entry
		if not e.fish then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetItemByID(e.fish.id)
		GameTooltip:AddLine(" ")
		if e.pct then
			GameTooltip:AddDoubleLine(L["Odds here"], OddsText(e.pct), 1, 0.82, 0, 1, 1, 1)
		end
		if e.fish.event == "extravaganza" and ns.Extravaganza then
			GameTooltip:AddLine(ns.Extravaganza.Describe(e.fish.id), 1, 1, 1, true)
		end
		GameTooltip:AddLine(L["Click: see its page"], 0.6, 0.8, 1)
		GameTooltip:Show()
	end)
	return row
end

local function PaintMissingRow(row, e)
	row.entry = e
	if e.fish then
		row.icon:SetTexture(FishIcon(e.fish))
		local color = QualityColor(FishQuality(e.fish))
		row.name:SetText((color and color.hex or "|cffffffff") .. FishName(e.fish) .. "|r")
		row.odds:SetText(e.pct and OddsText(e.pct) or GREY .. "-|r")
	else
		row.icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
		row.name:SetText(SOFT .. string.format(L["%d trophy fish"], e.trophies) .. "|r")
		row.odds:SetText(GREY .. (state.trophiesOpen and L["hide"] or L["show"]) .. "|r")
	end
end

-- What's left in a zone: likeliest first, then those nobody has odds for, with the trophy fish folded.
function Book.MissingIn(z)
	local list, trophies = {}, {}
	for _, fish in ipairs(z.missing) do
		local into = fish.cat == "trophy" and trophies or list
		into[#into + 1] = { fish = fish, pct = OddsIn(fish, z.zone) }
	end
	local function Order(a, b)
		local pa, pb = a.pct or 0, b.pct or 0
		if pa ~= pb then
			return pa > pb
		end
		return FishName(a.fish) < FishName(b.fish)
	end
	table.sort(list, Order)
	table.sort(trophies, Order)
	if #trophies > 0 then
		list[#list + 1] = { trophies = #trophies }
		for _, e in ipairs(state.trophiesOpen and trophies or {}) do
			list[#list + 1] = e
		end
	end
	return list
end

local function RenderZones(fromTop)
	local list = Book.ZoneList()
	local here = ns.Stats.CurrentZone()
	state.effective = EffectiveSkill()
	-- First shown: the zone you're in, else the hardest you clear.
	local picked, at
	local function Find(zone)
		for i, z in ipairs(list) do
			if z.zone == zone then
				picked, at = z, i
			end
		end
	end
	if state.pickedZone then
		Find(state.pickedZone)
	end
	if not picked and here then
		Find(here)
	end
	if not picked then
		for i, z in ipairs(list) do
			if not picked or (z.needs and state.effective and z.needs <= state.effective) then
				picked, at = z, i
			end
		end
	end
	if not picked then
		return
	end
	local changed = frame.shownZone ~= picked.zone
	state.pickedZone, frame.shownZone = picked.zone, picked.zone
	frame.zoneList:SetEntries(list)
	if fromTop then
		frame.zoneList:ScrollTo(at - 8) -- the picked one in sight
	end
	frame.zonesHeader.text:SetText(string.format(L["Zones  %s(your Fishing: %s)|r"], GREY, state.effective or "-"))

	frame.zoneHeader.text:SetText(picked.zone)
	frame.zoneHeader.sub:SetText(picked.total > 0 and string.format(L["%d of %d caught"], picked.caught, picked.total) or "")
	local status = ns.Stats.ZoneStatus(picked.zone)
	frame.zoneNeeds.value:SetText((picked.needs and picked.needs .. SEP or "") .. ZoneStatusText(status))
	frame.zoneNeeds.extra = { tip = function(tooltip)
		tooltip:SetText(picked.zone, 1, 0.82, 0)
		tooltip:AddLine(ns.Stats.ZoneVerdict(picked.zone), 1, 1, 1, true)
		tooltip:AddLine(L["Gear, lures and food count towards your skill. Levels not yet confirmed in Forever are Classic's."], 0.6, 0.6, 0.6, true)
	end }
	local missing = Book.MissingIn(picked)
	frame.missing:SetEntries(missing, changed or fromTop)
	frame.missingHeader.sub:SetText(#missing > 0 and L["odds"] or "")
	frame.allCaught:SetShown(#missing == 0)
	frame.allCaught:SetText(picked.total > 0 and L["You've caught every fish known in these waters."] or L["No fish known here yet."])
	frame.zoneFish:SetEnabled(picked.total > 0)
end

-- Window ---------------------------------------------------------------------------------

local function View(inset)
	local view = CreateFrame("Frame", nil, inset)
	view:SetAllPoints()
	view:Hide()
	return view
end

-- Two columns of a view: the first `width` wide, the second the rest.
local function Split(view, width)
	local left, right = CreateFrame("Frame", nil, view), CreateFrame("Frame", nil, view)
	left:SetPoint("TOPLEFT")
	left:SetPoint("BOTTOMLEFT")
	left:SetWidth(width)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT")
	right:SetPoint("BOTTOMRIGHT")
	return left, right
end

local function CreateGridView(f, inset)
	local view = View(inset)
	f.gridView = view
	f.tiles = {}
	local width = math.floor((WIDTH - 2 * EDGE - 10) / 3)
	for i, caption in ipairs({ L["caught"], L["to catch within your skill"], L["best zone for those"] }) do
		local tile = UI.StatTile(view, i, -GAP)
		tile:SetWidth(width)
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", EDGE + (i - 1) * (width + 5), -GAP)
		tile.value:SetWidth(width - 10)
		tile.caption:SetWidth(width - 10)
		tile.caption:SetText(caption)
		f.tiles[i] = tile
	end
	f.tiles[1].tooltip = L["Every fish and treasure OneCast knows of, caught by any of your characters."]
	f.tiles[2].tooltip = L["Not caught yet, and in a zone where your Fishing keeps them from getting away. Click to see them."]
	-- Just the ones counted: whatever kind, zone or search was on goes.
	local function ShowAll(zone)
		f.search:SetText("")
		Book.ShowZoneFish(zone, "reach")
	end
	f.tiles[2]:SetScript("OnMouseUp", function()
		ShowAll(nil)
	end)
	f.tiles[3].tip = function(tooltip)
		tooltip:SetText(f.tiles[3].zone or L["best zone for those"], 1, 0.82, 0)
		tooltip:AddLine(L["The zone with the most fish you have yet to catch and have the skill for. Click to see them."], 1, 1, 1, true)
	end
	f.tiles[3]:SetScript("OnMouseUp", function(self)
		if self.zone then
			ShowAll(self.zone)
		end
	end)
	f.grid = CreateGrid(view, GAP + TILE + GAP)
	f.empty = UI.Text(view, "GameFontHighlight")
	f.empty:SetPoint("TOP", 0, -140)
	f.empty:SetWidth(WIDTH - 120)
	f.empty:SetJustifyH("CENTER")
	f.empty:SetTextColor(TAN[1], TAN[2], TAN[3])
end

local function CreateFishView(f, inset)
	local view = View(inset)
	f.fishView = view
	local left, right = Split(view, LEFT)
	f.facts = left
	left.lines, left.tiles = {}, {}

	local title = UI.Card(left, "Button")
	left.title = title
	title:SetIndex(1)
	title:SetPoint("TOPLEFT", EDGE, -GAP)
	title:SetPoint("TOPRIGHT", -EDGE, -GAP)
	title:SetHeight(48)
	title.icon = UI.Icon(title, 38)
	title.icon:SetPoint("LEFT", 6, 0)
	title.border = title:CreateTexture(nil, "OVERLAY")
	title.border:SetTexture("Interface\\Common\\WhiteIconFrame")
	title.border:SetAllPoints(title.icon)
	title.name = UI.Text(title, "GameFontHighlight")
	title.name:SetPoint("BOTTOMLEFT", title.icon, "RIGHT", 10, 1)
	title.name:SetPoint("RIGHT", -8, 0)
	title.name:SetWordWrap(false)
	title.kind = UI.Text(title)
	title.kind:SetPoint("TOPLEFT", title.icon, "RIGHT", 10, -3)
	title.kind:SetTextColor(TAN[1], TAN[2], TAN[3])
	title.padMore = true
	title:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	title:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetItemByID(self.fish.id)
		GameTooltip:AddLine(L["Shift-click to link it in chat"], 0.6, 0.8, 1)
		GameTooltip:AddLine(L["Right-click: more (wanted, where it bites, Wowhead)"], 0.6, 0.8, 1)
		GameTooltip:Show()
	end)
	title:SetScript("OnLeave", GameTooltip_Hide)
	title:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			UI.ShowItemMenu(self.fish.id)
			return
		end
		local link = IsModifiedClick("CHATLINK") and ns.ItemLink(self.fish.id)
		if link then
			ns.InsertChatLink(link)
		end
	end)
	for i, caption in ipairs({ L["caught"], L["of your catches"], L["worth each"] }) do
		left.tiles[i] = UI.StatTile(left, i, -GAP - 52)
		left.tiles[i].caption:SetText(caption)
	end

	-- Its zones, best first, over a map of the one picked.
	local header = Header(right, -GAP, L["Where it bites best"])
	Columns(header)
	header.odds:SetText(L["odds"])
	header.needs:SetText(L["Fishing"])
	header.mine:SetText(L["caught"])
	for _, fs in ipairs({ header.odds, header.needs, header.mine }) do
		fs:SetTextColor(TAN[1], TAN[2], TAN[3])
	end
	header.odds:SetPoint("RIGHT", -12, 0) -- over the rows' own, which stop short of the scroll bar
	local y = GAP + HEADER
	f.fishZones = UI.ScrollList(right, y, FISH_ZONES * LINE, LINE, FishZoneRow, PaintFishZone)
	f.noZones = UI.Text(right)
	f.noZones:SetPoint("TOPLEFT", EDGE + 4, -y - 4)
	f.noZones:SetWidth(WIDTH - LEFT - 40)
	f.noZones:SetWordWrap(true)
	f.noZones:SetTextColor(TAN[1], TAN[2], TAN[3])
	f.noZones:SetText(L["No known waters yet. Catch one and OneCast will remember where."])
	y = y + FISH_ZONES * LINE + GAP
	f.mapHeader = Header(right, -y)
	y = y + HEADER

	f.map = CreateFrame("Frame", nil, right, "BackdropTemplate")
	f.map:SetSize(MAP_W, MAP_H)
	f.map.w, f.map.h = MAP_W, MAP_H
	f.map:SetPoint("TOP", 0, -y)
	f.map:SetClipsChildren(true)
	f.map:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
	f.map:SetBackdropColor(0, 0, 0, 0.4)
	f.map:SetBackdropBorderColor(0.45, 0.36, 0.22, 0.9)
	f.map.tiles, f.map.overlays, f.map.poolDots = {}, {}, {}
	f.map.empty = UI.Text(f.map)
	f.map.empty:SetPoint("CENTER")
	f.map.empty:SetTextColor(TAN[1], TAN[2], TAN[3])
	f.map.empty:SetText(L["No map for this zone."])
	-- The little map opens the world map; its pool dots have their own tooltips over it.
	f.map:EnableMouse(true)
	f.map:SetScript("OnMouseUp", function(_, mouseButton)
		if mouseButton == "LeftButton" and frame.mapID then
			UI.ShowOnMap(frame.mapID)
		end
	end)
	f.map:SetScript("OnEnter", function(self)
		if not frame.mapID then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(state.zone or "")
		GameTooltip:AddLine(L["Click: open the world map"], 0.6, 0.8, 1)
		if #ns.Pools.ForMap(frame.mapID) > 0 then
			GameTooltip:AddLine(L["The fishing-pool icons are pools you've found: hover or click one."], 1, 1, 1, true)
		end
		GameTooltip:Show()
	end)
	f.map:SetScript("OnLeave", GameTooltip_Hide)
end

local function CreateZonesView(f, inset)
	local view = View(inset)
	f.zonesView = view
	local left, right = Split(view, WIDTH - LEFT)
	local header = Header(left, -GAP)
	f.zonesHeader = header
	Columns(header)
	header.odds:SetWidth(54)
	header.odds:SetPoint("RIGHT", -12, 0)
	header.odds:SetText(L["caught"])
	header.needs:SetText(L["Fishing"])
	for _, fs in ipairs({ header.odds, header.needs }) do
		fs:SetTextColor(TAN[1], TAN[2], TAN[3])
	end
	local y = GAP + HEADER
	f.zoneList = UI.ScrollList(left, y, HEIGHT - y - GAP, ZONE_ROW, CreateZoneRow, PaintZoneRow)

	f.zoneHeader = Header(right, -GAP)
	f.zoneNeeds = UI.StatRow(right, 1, -y)
	f.zoneNeeds:SetHeight(ZONE_ROW)
	f.zoneNeeds.label:SetText(L["Fishing needed"])
	y = y + ZONE_ROW + GAP
	f.missingHeader = Header(right, -y, L["Still to catch here"])
	y = y + HEADER
	f.missing = UI.ScrollList(right, y, HEIGHT - y - 22 - 2 * GAP, ZONE_ROW, CreateMissingRow, PaintMissingRow)
	f.allCaught = UI.Text(right)
	f.allCaught:SetPoint("TOPLEFT", EDGE + 4, -y - 4)
	f.allCaught:SetWidth(LEFT - 2 * EDGE - 8)
	f.allCaught:SetWordWrap(true)
	f.allCaught:SetTextColor(TAN[1], TAN[2], TAN[3])
	local half = (LEFT - 2 * EDGE - 6) / 2
	f.zoneFish = UI.GoldButton(right, half, 22)
	f.zoneFish:SetPoint("BOTTOMLEFT", EDGE, GAP)
	f.zoneFish:SetText(L["See all its fish"])
	f.zoneFish:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Book.ShowZoneFish(state.pickedZone, "all")
	end)
	f.zoneMap = UI.GoldButton(right, half, 22)
	f.zoneMap:SetPoint("BOTTOMRIGHT", -EDGE, GAP)
	f.zoneMap:SetText(L["Open map"])
	f.zoneMap:SetScript("OnClick", function()
		OpenZoneByName(state.pickedZone)
	end)
end

-- How many of a kind you've caught, and how many there are, whatever's being shown.
local function KindProgress(cat)
	local caught, total = 0, 0
	for _, fish in ipairs(AllFish()) do
		if cat == "all" or fish.cat == cat then
			total = total + 1
			caught = caught + (ns.Collection.HasCaught(fish.id) and 1 or 0)
		end
	end
	return caught, total
end

-- A menu of choices with the one that's on ticked: { { label, on, pick }, ... }.
local function ChoiceMenu(title, choices)
	local entries = {}
	for _, c in ipairs(choices) do
		entries[#entries + 1] = { (c[2] and "|TInterface\\Buttons\\UI-CheckBox-Check:14:14|t " or "      ") .. c[1], c[3] }
	end
	UI.ShowMenu(title, entries)
end

local function CreateWindow()
	local f, inset = UI.CreatePage("OneCastBookFrame", L["Fishing Collection"], "Interface\\Icons\\INV_Misc_Book_09")

	-- A tab for each kind of catch, and one for every zone.
	f.Tabs = {}
	for i = 1, #CATEGORIES + 1 do
		local cat = CATEGORIES[i] -- nil for the last, Zones
		local tab = TryCreate("Button", "OneCastBookFrameTab" .. i, f, "PanelTopTabButtonTemplate")
			or CreateFrame("Button", "OneCastBookFrameTab" .. i, f, "UIPanelButtonTemplate")
		ns.Theme.Register(tab, "button")
		tab:SetID(i)
		tab:SetText(cat and cat.label or L["Zones"])
		if not tab.Text and tab:GetWidth() < 10 then
			tab:SetSize(80, 22)
		end
		if i == 1 then
			tab:SetPoint("BOTTOMLEFT", inset, "TOPLEFT", 62, 0)
		else
			tab:SetPoint("LEFT", f.Tabs[i - 1], "RIGHT", 2, 0)
		end
		tab:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
			state.view, state.fishID, state.zone = cat and "fish" or "zones", nil, nil
			state.cat = cat and cat.key or state.cat
			Book.Refresh(true)
		end)
		if cat then
			tab:HookScript("OnEnter", function(self)
				local caught, total = KindProgress(cat.key)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(CAT_NAME[cat.key] or L["Fishing Collection"], 1, 0.82, 0)
				GameTooltip:AddLine(string.format(L["%d of %d caught"], caught, total), 1, 1, 1)
				GameTooltip:Show()
			end)
			tab:HookScript("OnLeave", GameTooltip_Hide)
		end
		tab.cat = cat and cat.key or "zones"
		f.Tabs[i] = tab
	end
	if PanelTemplates_SetNumTabs then
		PanelTemplates_SetNumTabs(f, #f.Tabs)
	end

	CreateGridView(f, inset)
	CreateFishView(f, inset)
	CreateZonesView(f, inset)

	-- Bottom bar: which catches (or, on a fish's page, the way back), which zone, and a search.
	f.back = UI.MenuField(f, 150, 22)
	f.back:SetPoint("BOTTOMLEFT", 12, 4)
	f.back:SetScript("OnEnter", function(self)
		if state.fishID then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Which catches to show"])
		GameTooltip:AddLine(L["All, caught, missing, in reach (missing ones in a zone your Fishing already covers, "]
			.. L["lure included) or rare."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.back:SetScript("OnLeave", GameTooltip_Hide)
	f.back:SetScript("OnClick", function()
		if state.fishID then
			state.fishID, state.zone, state.list = nil, nil, nil
			Book.Refresh()
			return
		end
		local choices = {}
		for _, show in ipairs(SHOW) do
			-- Without its "Showing: ", in any language (Chinese has a wide colon of its own).
			local label = SHOW_LABEL[show]:gsub("^.-:%s*", ""):gsub("^.-\239\188\154", "")
			choices[#choices + 1] = { label:sub(1, 1):upper() .. label:sub(2), show == state.show, function()
				Book.SetShow(show)
			end }
		end
		ChoiceMenu(L["Show"], choices)
	end)
	f.wowhead = UI.GoldButton(f, 110, 22)
	f.wowhead:SetPoint("LEFT", f.back, "RIGHT", 6, 0)
	f.wowhead:SetText(L["Wowhead"])
	f.wowhead:SetScript("OnClick", function()
		if state.fishID then
			UI.ShowWowhead("item", state.fishID)
		end
	end)
	f.wowhead:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Wowhead"])
		GameTooltip:AddLine(L["Its WoW Forever page on Wowhead, ready to copy into your browser."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.wowhead:SetScript("OnLeave", GameTooltip_Hide)
	f.wowhead:Hide()
	f.openMap = UI.GoldButton(f, 110, 22)
	f.openMap:SetPoint("LEFT", f.wowhead, "RIGHT", 6, 0)
	f.openMap:SetText(L["Open map"])
	f.openMap:SetScript("OnClick", function()
		UI.ShowOnMap(frame.mapID)
	end)
	f.openMap:Hide()
	-- Zone filter: a menu of every zone, with this one first ("what's left here?").
	f.where = UI.MenuField(f, 190, 22)
	f.where:SetPoint("LEFT", f.back, "RIGHT", 6, 0)
	f.where:SetScript("OnClick", function(self)
		Book.OpenZoneMenu(self)
	end)
	f.where:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Zone"])
		GameTooltip:AddLine(L["Show only the fish of one zone. Pick yours, then Showing: missing, to see what's left to catch here."],
			1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.where:SetScript("OnLeave", GameTooltip_Hide)

	-- Search by name.
	f.search = TryCreate("EditBox", "OneCastBookSearchBox", f, "SearchBoxTemplate")
		or CreateFrame("EditBox", "OneCastBookSearchBox", f, "InputBoxTemplate")
	f.search:SetSize(190, 20)
	f.search:SetFontObject("OneCastFontHighlightSmall") -- not the chat font text boxes come with
	f.search:SetAutoFocus(false)
	f.search:SetPoint("LEFT", f.where, "RIGHT", 12, 0)
	local typed = 0
	f.search:HookScript("OnTextChanged", function(self)
		local text = strtrim(self:GetText() or ""):lower()
		text = text ~= "" and text or nil
		if text ~= state.search then
			if text and not state.search then
				state.cat = "all" -- a new search looks through every kind
			end
			state.search, state.fishID = text, nil
			Book.Refresh(true)
		end
		-- Everything else that matches, under the box, once typing pauses.
		typed = typed + 1
		local this = typed
		C_Timer.After(0.4, function()
			if this == typed and ns.Search and self:IsVisible() then
				ns.Search.ShowResults(text or "", self)
			end
		end)
	end)
	f.search:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L["Search"])
		GameTooltip:AddLine(L["Catches by name, zone, pool or recipe. Everything else that matches (zones, gear, ranks, settings) is listed under the box: pick one to go there."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.search:HookScript("OnLeave", GameTooltip_Hide)
	-- The results list goes when the book does (closed with B, or by opening another page).
	f.search:HookScript("OnHide", function()
		typed = typed + 1 -- a pending list shouldn't open after
		local menu = _G.OneCastItemMenu
		if menu and menu.searchResults then
			menu:Hide()
		end
	end)
	f.search:HookScript("OnEnterPressed", f.search.ClearFocus)

	-- On the right: how many are shown, or on a fish's page, the spellbook's page-turn arrows either side of
	-- its place among them.
	f.pageLabel = UI.Text(f)
	f.next = UI.PageButton(f, "Next")
	f.next:SetPoint("BOTTOMRIGHT", -22, 1) -- clear of the resize grip
	f.pageLabel:SetPoint("RIGHT", f.next, "LEFT", -6, 0)
	f.prev = UI.PageButton(f, "Prev")
	f.prev:SetPoint("RIGHT", f.pageLabel, "LEFT", -6, 0)
	for button, step in pairs({ [f.next] = 1, [f.prev] = -1 }) do
		button:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(step > 0 and L["Next catch"] or L["Previous catch"])
			GameTooltip:Show()
		end)
		button:SetScript("OnLeave", GameTooltip_Hide)
		button:SetScript("OnClick", function()
			local entry = state.fishID and state.index and state.list[state.index + step]
			if entry then
				state.fishID, state.zone = entry.fish.id, nil
				Book.Refresh(true)
			end
		end)
	end

	f:Hide()
	ns.Hub.Attach("collection", f)
	return f
end

-- `fromTop`: the lists start from their tops, for something new on show; else they stay where they are.
function Book.Refresh(fromTop)
	if not frame then
		return
	end
	ns.Hub.UpdateTabs()
	for i, tab in ipairs(frame.Tabs) do
		if tab.cat == (state.view == "zones" and "zones" or state.cat) then
			if PanelTemplates_SetTab then
				PanelTemplates_SetTab(frame, i)
			else
				tab:LockHighlight()
			end
		elseif not PanelTemplates_SetTab then
			tab:UnlockHighlight()
		end
	end

	if state.fishID then
		state.list = state.list or Filtered() -- the fish page's Previous and Next walk it
	end
	local showFish = state.fishID ~= nil and RenderFish(fromTop)
	local showZones = not showFish and state.view == "zones"
	local showGrid = not showFish and not showZones
	if showZones then
		RenderZones(fromTop)
	elseif showGrid then
		RenderGrid(fromTop)
	end
	frame.gridView:SetShown(showGrid)
	frame.fishView:SetShown(showFish and true or false)
	frame.zonesView:SetShown(showZones)
	frame.back:SetShown(not showZones)
	frame.back:SetText(showFish and (state.view == "zones" and L["Back to zones"] or L["Back to collection"]) or SHOW_LABEL[state.show])
	frame.back:SetMenu(not showFish)
	for _, region in ipairs({ frame.wowhead, frame.openMap, frame.prev, frame.next }) do
		region:SetShown(showFish and true or false)
	end
	for _, region in ipairs({ frame.where, frame.search }) do
		region:SetShown(showGrid)
	end
	frame.pageLabel:SetShown(not showZones)
	frame.where:SetText(state.where or L["All zones"])
end

local function SetWhere(zone)
	state.view, state.where, state.fishID = "fish", zone, nil
	Book.Refresh(true)
end

-- Every fish of that zone, whatever the category was (from the Zones view), or with `show`
-- ("missing") only those. The book opens first if it isn't already.
function Book.ShowZoneFish(zone, show)
	state.cat = "all"
	if show then
		state.show = show
	end
	-- A search left in the box would hide some of them.
	state.search = nil
	if frame then
		frame.search:SetText("")
	end
	if not (frame and frame:IsShown()) then
		state.view, state.where, state.fishID = "fish", zone, nil
		Book.Show()
	else
		SetWhere(zone)
	end
end

-- One kind's tab (a key of CATEGORIES), with every zone's: all of it, or as SetShow has it.
function Book.ShowKind(cat, show)
	Book.ShowZoneFish(nil, show)
	state.cat = cat
	Book.Refresh(true)
end

-- The Zones tab with `zone` picked, and what's still to catch there.
function Book.ShowZone(zone)
	state.view, state.pickedZone, state.trophiesOpen, state.fishID = "zones", zone, false, nil
	Book.Show()
	Book.Refresh(true)
end

-- Which catches the grid shows: one of SHOW, from the Showing menu.
function Book.SetShow(show)
	state.show = show
	Book.Refresh(true)
end

function Book.OpenZoneMenu(owner)
	local here = ns.Stats.CurrentZone()
	here = here ~= "" and here or nil
	if not (MenuUtil and MenuUtil.CreateContextMenu) then
		-- No menu API: switch between every zone and this one.
		SetWhere(not state.where and here or nil)
		return
	end
	MenuUtil.CreateContextMenu(owner, function(_, root)
		local function Radio(text, zone)
			root:CreateRadio(text, function()
				return state.where == zone
			end, function()
				SetWhere(zone)
			end)
		end
		Radio(L["All zones"], nil)
		if here then
			Radio(string.format(L["Here: %s"], here), here)
		end
		root:CreateDivider()
		for _, zone in ipairs(ZoneChoices()) do
			local level = ns.ZONE_FISHING_SKILL and ns.ZONE_FISHING_SKILL[zone]
			Radio(level and string.format("%s (%d)", zone, level) or zone, zone)
		end
		if root.SetScrollMode then
			root:SetScrollMode(400)
		end
	end)
end

Book.ZoneMapID = ZoneMapID
Book.RecipeSellers = RecipeSellers

function Book.RefreshIfShown()
	if frame and frame:IsShown() then
		if not state.fishID then
			state.list = nil
		end
		Book.Refresh()
	end
end

-- The time goes on: the open fish's "Right now" line, when its words have changed. Not under the
-- mouse, where drawing the page again would take a tooltip away.
function Book.RefreshBiting()
	if frame and frame:IsShown() and state.fishID and state.biting and not frame:IsMouseOver()
		and ns.Biting.NowText(state.fishID) ~= state.biting then
		Book.Refresh()
	end
end

-- Search from outside the book (/onecast search): the collection, with the words in its box.
function Book.Search(text)
	state.view, state.fishID, state.zone = "fish", nil, nil
	Book.Show()
	if frame and frame.search then
		frame.search:SetText(text or "")
	end
end

function Book.ShowFish(itemID)
	local fish = ns.FISH_BY_ID[itemID]
	if state.view == "fish" and state.cat ~= "all" and (fish and fish.cat or "fish") ~= state.cat then
		state.cat, state.list = "all", nil -- opened from elsewhere, and not on this tab
	end
	state.fishID, state.zone = itemID, nil
	Book.Refresh(true)
end

function Book.Show()
	frame = frame or CreateWindow()
	ns.Collection.SyncCharacter()
	state.list = nil
	frame:Show()
	Book.Refresh()
end

function Book.Toggle()
	if frame and frame:IsShown() then
		frame:Hide()
	else
		Book.Show()
	end
end

-- Global for the "Fishing collection" key binding.
function OneCast_ToggleBook()
	Book.Toggle()
end

-- Item names and icons arrive from the server over time; redraw when they do.
local pending = false
local events = CreateFrame("Frame")
events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
events:SetScript("OnEvent", function(_, _, _, success)
	if success and frame and frame:IsShown() and not pending then
		pending = true
		C_Timer.After(0.2, function()
			pending = false
			Book.RefreshIfShown()
		end)
	end
end)
