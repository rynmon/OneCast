-- OneCast collection book: every fish (FishData.lua) on two parchment pages, caught ones in
-- colour with a tick and your count, missing ones greyed out. Click a fish for its own
-- spread: the game's flavour text, a summary, your catches by character and time of day,
-- where to catch it with a map of the zone, and the recipes it's used in. The grid filters
-- by category, caught or missing, zone and a name search. The Zones tab lists every zone's
-- fishing level against your skill, and clicking one filters the grid to it. Catch data comes
-- from Collection.lua and is shared by all your characters.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Book = {}
ns.Book = Book

local WIDTH, HEIGHT = ns.UI.PAGE_WIDTH, ns.UI.PAGE_HEIGHT -- as tall as every page
local COLS, ROWS = 4, 3
local PER_PAGE = COLS * ROWS
local CELL_W, CELL_H = 86, 108
local MAX_RECIPES, MAX_CHARS = 4, 4
local MAP_W, MAP_H = 300, 200 -- the fish page's map before it's sized to the page
-- Zones view, in pixels: the height a page has for rows, and what each kind of line takes.
local ZONES_TOP = 50
local RUNG_ROW = 30

local CATEGORIES = ns.Retranslate({
	{ key = "all", label = L["All"] },
	{ key = "fish", label = L["Fish"] },
	{ key = "special", label = L["Special"] },
	{ key = "trophy", label = L["Trophies"] },
	{ key = "bloated", label = L["Bloated"] },
	{ key = "treasure", label = L["Treasure"] },
	{ key = "zones", label = L["Zones"] },
})
local CAT_ORDER = { fish = 1, special = 2, trophy = 3, bloated = 4, treasure = 5 }
local CAT_NAME = ns.Retranslate({ fish = "Fish", special = L["Special catch"], trophy = L["Trophy fish"], bloated = L["Bloated fish"],
	treasure = "Treasure" })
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

-- Parchment ink, as in the What's new window.
local INK = { 0.18, 0.10, 0.02 }
local INK_SOFT = { 0.36, 0.25, 0.14 }
local LEAD = "|cff7a2a00"
local SOFT = "|cff6b5233"
local GOOD = "|cff1f6b1f"
local BAD = "|cffa01c1c"

-- Text inked once is kept, so a new theme's ink reaches it too.
local inkedStrings = {}
local function Ink(fontString, color)
	fontString:SetTextColor(color[1], color[2], color[3])
	inkedStrings[#inkedStrings + 1] = { fontString, color }
end

local function ApplyPalette(theme)
	INK[1], INK[2], INK[3] = theme.ink[1], theme.ink[2], theme.ink[3]
	INK_SOFT[1], INK_SOFT[2], INK_SOFT[3] = theme.inkSoft[1], theme.inkSoft[2], theme.inkSoft[3]
	LEAD, SOFT, GOOD, BAD = theme.lead, theme.soft, theme.good, theme.bad
	for _, entry in ipairs(inkedStrings) do
		local color = entry[2]
		entry[1]:SetTextColor(color[1], color[2], color[3])
	end
end

local frame
-- cat, show, where (zone filter) and search pick the fish; spread is the grid's page pair;
-- fishID and zone are the open fish page and its selected zone.
local state = { cat = "all", show = "all", spread = 1 }

local TryCreate, HasAtlas, SizedFont = ns.UI.TryCreate, ns.UI.HasAtlas, ns.UI.SizedFont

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
local function FoundIn(fish, info, zone)
	if info.zones[zone] then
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

-- The fish on show: chosen category, caught/missing, zone and search, easiest waters first.
local function Filtered()
	local out = {}
	local effective = state.show == "reach" and EffectiveSkill() -- once, not for every fish
	for _, fish in ipairs(AllFish()) do
		if (state.cat == "all" or fish.cat == state.cat)
			and (not state.search or (ns.Search and ns.Search.MatchesFish(fish, state.search))
				or FishName(fish):lower():find(state.search, 1, true)) then
			local info = ns.Collection.Get(fish.id)
			local caught = info.total > 0
			local shown = state.show == "all" or (state.show == "rare" and IsRare(fish))
				or (state.show == "reach" and not caught and InReach(fish, effective))
				or ((state.show == "caught" or state.show == "missing") and (state.show == "caught") == caught)
			if shown
				and (not state.where or FoundIn(fish, info, state.where)) then
				out[#out + 1] = { fish = fish, info = info, skill = EasiestSkill(fish) }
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
	return out
end

-- The game's own flavour text for the item, if it has any.
local function FlavorText(itemID)
	if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then
		return nil
	end
	local data = C_TooltipInfo.GetItemByID(itemID)
	for _, line in ipairs(data and data.lines or {}) do
		local text = line.leftText
		if text and text:match('^".+"$') then
			return text
		end
	end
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

local function Summary(fish)
	local zones, seen = 0, {}
	for _, zone in ipairs(fish.zones or {}) do
		if not seen[zone] then
			seen[zone], zones = true, zones + 1
		end
	end
	for _, extra in ipairs(fish.more or {}) do
		if not seen[extra[1]] then
			seen[extra[1]], zones = true, zones + 1
		end
	end
	local first = (fish.zones and fish.zones[1]) or (fish.more and fish.more[1] and fish.more[1][1])
	local text = CAT_LEAD[fish.cat] or L["A catch"]
	if zones == 1 then
		text = text .. L[" found in "] .. first
	elseif zones > 1 then
		text = text .. string.format(L[" found in %d zones, most often in %s"], zones, first)
	end
	text = text .. "."
	local rarity = ns.Rarity and ns.Rarity(fish.id)
	if rarity then
		text = text .. string.format(L[" %s: about %s catches at best, %s (Classic's odds)."], L[rarity.label],
			ns.OneIn(rarity.pct), ns.RarityWhere(rarity))
	end
	local skill = EasiestSkill(fish)
	if skill then
		text = text .. string.format(L[" Its easiest waters need %d Fishing so none get away."], skill)
	end
	if fish.recipes and #fish.recipes > 0 then
		local byProf, order = {}, {}
		for _, recipe in ipairs(fish.recipes) do
			if not byProf[recipe[3]] then
				order[#order + 1] = recipe[3]
			end
			byProf[recipe[3]] = (byProf[recipe[3]] or 0) + 1
		end
		local parts = {}
		for _, prof in ipairs(order) do
			parts[#parts + 1] = string.format(byProf[prof] == 1 and L["%d %s recipe"] or L["%d %s recipes"], byProf[prof], prof)
		end
		text = text .. string.format(L[" Used in %s."], table.concat(parts, L[" and "]))
	end
	local hours = ns.Biting and ns.Biting.Describe(fish.id)
	if hours then
		text = text .. " " .. hours
	end
	if fish.event == "extravaganza" and ns.Extravaganza then
		text = text .. " " .. ns.Extravaganza.Describe(fish.id)
	end
	if fish.discovered then
		text = text .. L[" Not in OneCast's records yet: you found this one yourself."]
	end
	return text
end

-- When your own catches were made, by realm hour (logged from 0.3.0 on).
local function TimeOfDay(info)
	local day, night = 0, 0
	for h, n in pairs(info.hours or {}) do
		if h - 1 >= 6 and h - 1 < 18 then
			day = day + n
		else
			night = night + n
		end
	end
	local total = day + night
	if total == 0 then
		return nil
	end
	if night == 0 then
		return total == 1 and L["Your one logged catch was by day (06:00-18:00 realm time)."]
			or string.format(L["All %d logged catches were by day (06:00-18:00 realm time)."], total)
	elseif day == 0 then
		return total == 1 and L["Your one logged catch was at night (18:00-06:00 realm time)."]
			or string.format(L["All %d logged catches were at night (18:00-06:00 realm time)."], total)
	end
	return string.format(day == 1 and L["Caught %d time by day and %d at night (realm time)."]
		or L["Caught %d times by day and %d at night (realm time)."], day, night)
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
				.. date("%d %B", pool.seen)) or "") .. ".", 1, 1, 1, true)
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
					k.seen > 0 and date("%d %b", k.seen) or "", 1, 1, 1, 0.6, 0.6, 0.6)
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

local function OpenZoneMap(mapID, x, y, label)
	return ns.UI.ShowOnMap(mapID, x, y, label)
end

local function OpenZoneByName(zone)
	local mapID = zone and ZoneMapID(zone)
	if not mapID then
		ns.Print(L["the game has no map for "] .. (zone or L["that zone"]) .. ".")
		return false
	end
	return OpenZoneMap(mapID)
end

-- Page text pool -------------------------------------------------------------------------
-- Each detail page reuses its strings, textures and zone buttons between fish.

local function NewPool(page)
	return { page = page, strings = {}, textures = {}, buttons = {}, s = 0, t = 0, b = 0 }
end

local function ResetPool(pool)
	for _, list in ipairs({ pool.strings, pool.textures, pool.buttons }) do
		for _, region in ipairs(list) do
			region:Hide()
		end
	end
	pool.s, pool.t, pool.b = 0, 0, 0
end

local function PoolString(pool, fontObject, size, color)
	pool.s = pool.s + 1
	local fs = pool.strings[pool.s]
	if not fs then
		fs = pool.page:CreateFontString(nil, "OVERLAY")
		pool.strings[pool.s] = fs
	end
	SizedFont(fs, fontObject, size - (pool.shrink or 0)) -- smaller where a page must fit (Fit)
	fs:SetTextColor(color[1], color[2], color[3])
	fs:SetShadowOffset(0, 0)
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(true)
	fs:SetWidth(0)
	fs:ClearAllPoints()
	fs:Show()
	return fs
end

-- Fitting a page -------------------------------------------------------------------------------
-- A page's text is sized for its usual content. Where it runs past the page's foot (bigger
-- text, a long list), the page is drawn again a point smaller, then another, until it fits:
-- with "Larger text" on, a page with room keeps it, and a full one steps back as far as it
-- must, down to a point under the usual size at most.
local PAGE_FOOT = 34 -- room kept clear for the page number

local function Overflows(pool)
	local floor = pool.page.GetBottom and pool.page:GetBottom()
	if not floor then
		return false
	end
	local limit = floor + PAGE_FOOT
	for _, part in ipairs({ { pool.strings, pool.s }, { pool.textures, pool.t }, { pool.buttons, pool.b } }) do
		for i = 1, part[2] do
			local bottom = part[1][i]:GetBottom()
			if bottom and bottom < limit then
				return true
			end
		end
	end
	return false
end

-- `render` draws on `pools`; drawn again smaller until nothing runs off a page. Its result.
local function Fit(pools, render)
	local most = 2
	local result
	for shrink = 0, most do
		for _, pool in ipairs(pools) do
			pool.shrink = shrink
		end
		result = render()
		local over = false
		for _, pool in ipairs(pools) do
			over = over or Overflows(pool)
		end
		if not over then
			break
		end
	end
	return result
end

local function PoolTexture(pool)
	pool.t = pool.t + 1
	local tex = pool.textures[pool.t]
	if not tex then
		tex = pool.page:CreateTexture(nil, "ARTWORK")
		pool.textures[pool.t] = tex
	end
	tex:ClearAllPoints()
	tex:SetTexCoord(0, 1, 0, 1)
	tex:SetVertexColor(1, 1, 1, 1)
	tex:SetDesaturated(false)
	tex:Show()
	return tex
end

local function PoolButton(pool)
	pool.b = pool.b + 1
	local b = pool.buttons[pool.b]
	if not b then
		b = CreateFrame("Button", nil, pool.page)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:SetHeight(18)
		b.padMore = true -- with a controller, X does what a right-click does
		b.bg = b:CreateTexture(nil, "BACKGROUND")
		b.bg:SetAllPoints()
		b.bg:SetColorTexture(0.55, 0.40, 0.15, 0.25)
		b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		b.left = b:CreateFontString(nil, "OVERLAY")
		b.left:SetPoint("LEFT", 6, 0)
		b.right = b:CreateFontString(nil, "OVERLAY")
		b.right:SetPoint("RIGHT", -6, 0)
		b.left:SetPoint("RIGHT", b.right, "LEFT", -8, 0)
		b.left:SetJustifyH("LEFT")
		b.left:SetWordWrap(false)
		for _, fs in ipairs({ b.left, b.right }) do
			SizedFont(fs, QuestFont, 13)
			fs:SetShadowOffset(0, 0)
		end
		pool.buttons[pool.b] = b
	end
	b:ClearAllPoints()
	b:SetHeight(18)
	b.bg:Show()
	local glow = b:GetHighlightTexture()
	if glow then
		glow:SetAlpha(1)
	end
	b.right:ClearAllPoints()
	b.right:SetPoint("RIGHT", -6, 0)
	b.right:SetWidth(0)
	b.right:SetJustifyH("RIGHT")
	b.right:SetWordWrap(false)
	b.left:ClearAllPoints()
	b.left:SetPoint("LEFT", 6, 0)
	b.left:SetPoint("RIGHT", b.right, "LEFT", -8, 0)
	for _, script in ipairs({ "OnClick", "OnEnter", "OnLeave" }) do
		b:SetScript(script, nil)
	end
	b:Show()
	return b
end

-- An invisible button over part of a page: hovering shows a tooltip `fill` writes, and a
-- Shift-click links what `link` returns in chat. Text underneath shows through.
-- `wowhead` is { "item" or "spell", id }: right-click shows its Wowhead page to copy.
local function Hover(pool, x, y, width, height, fill, link, wowhead, click)
	local b = PoolButton(pool)
	b:SetPoint("TOPLEFT", pool.page, "TOPLEFT", x - 3, -y + 2)
	b:SetSize(width + 6, height)
	b.bg:Hide()
	local glow = b:GetHighlightTexture()
	if glow then
		glow:SetAlpha(0.35) -- over text on parchment, a soft glow
	end
	b.left:SetText("")
	b.right:SetText("")
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		fill(GameTooltip)
		if link then
			GameTooltip:AddLine(L["Shift-click to link it in chat"], 0.6, 0.8, 1)
		end
		if wowhead then
			GameTooltip:AddLine(L["Right-click: Wowhead link"], 0.6, 0.8, 1)
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	b:SetScript("OnClick", function(_, mouseButton)
		if mouseButton == "RightButton" and wowhead then
			ns.UI.ShowWowhead(wowhead[1], wowhead[2])
			return
		end
		local text = link and IsModifiedClick("CHATLINK") and link()
		if text then
			ns.InsertChatLink(text)
		elseif click and mouseButton ~= "RightButton" then
			click()
		end
	end)
	return b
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
Book.RecipeSellers = RecipeSellers

local function ItemLink(itemID)
	return function()
		return ns.ItemLink(itemID)
	end
end

local function SpellLink(spellID)
	return function()
		return C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(spellID)
	end
end

-- Heading with a rule running to the page edge; returns its height.
local function Heading(pool, text, x, y, right)
	local heading = PoolString(pool, QuestFont, 17, INK)
	heading:SetText(text)
	heading:SetPoint("TOPLEFT", pool.page, "TOPLEFT", x, -y)
	local rule = PoolTexture(pool)
	rule:SetColorTexture(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3], 0.45)
	rule:SetHeight(1)
	rule:SetPoint("LEFT", heading, "RIGHT", 10, 0)
	rule:SetPoint("RIGHT", pool.page, "RIGHT", -right, 0)
	return heading:GetStringHeight() + 8
end

-- Grid -----------------------------------------------------------------------------------

local function QualityColor(quality)
	return ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
end

local function CreateCell(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(CELL_W, CELL_H)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(46, 46)
	b.icon:SetPoint("TOP", 0, -4)
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.border = b:CreateTexture(nil, "OVERLAY")
	b.border:SetTexture("Interface\\Common\\WhiteIconFrame")
	b.border:SetAllPoints(b.icon)
	b.check = b:CreateTexture(nil, "OVERLAY", nil, 2)
	b.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
	b.check:SetSize(18, 18)
	b.check:SetPoint("CENTER", b.icon, "TOPRIGHT", -2, -2)
	-- The rarity gem sits on the parchment beside the icon, never over it.
	b.gem = b:CreateTexture(nil, "OVERLAY", nil, 3)
	b.gem:SetPoint("RIGHT", b.icon, "LEFT", -3, 0)
	b.gem:Hide()
	b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightOutline")
	b.count:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", -2, 2)
	b.name = b:CreateFontString(nil, "OVERLAY")
	SizedFont(b.name, QuestFont, 12)
	b.name:SetShadowOffset(0, 0)
	b.name:SetWidth(CELL_W - 2)
	b.name:SetPoint("TOP", b.icon, "BOTTOM", 0, -5)
	b.name:SetJustifyH("CENTER")
	b.name:SetWordWrap(true)
	if b.name.SetMaxLines then
		b.name:SetMaxLines(3)
	end
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints(b.icon)
	hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	hl:SetBlendMode("ADD")
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnClick", function(self, mouseButton)
		if mouseButton == "RightButton" then
			ns.UI.ShowItemMenu(self.fishID)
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
			GameTooltip:AddLine(string.format(L["%s%s|r  ·  %s catches at best"], ns.RARITY_COLOR[rarity.key], L[rarity.label],
				ns.OneIn(rarity.pct)), 0.8, 0.8, 0.8)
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
		local k = caught and 1 or 0.75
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
	local ink = caught and INK or INK_SOFT
	cell.name:SetTextColor(ink[1], ink[2], ink[3], caught and 1 or 0.75)
	cell:Show()
end

local function RenderGrid()
	local list = Filtered()
	state.list = list
	local spreads = math.max(1, math.ceil(#list / (PER_PAGE * 2)))
	state.spread = math.min(state.spread, spreads)
	local start = (state.spread - 1) * PER_PAGE * 2
	for p, page in ipairs(frame.pages) do
		for i, cell in ipairs(page.cells) do
			local entry = list[start + (p - 1) * PER_PAGE + i]
			if entry then
				FillCell(cell, entry)
			else
				cell:Hide()
			end
		end
		page.number:SetText((state.spread - 1) * 2 + p)
	end
	local label = state.where and L["Fish"] or L["Fish of Azeroth"]
	for _, cat in ipairs(CATEGORIES) do
		if cat.key == state.cat and cat.key ~= "all" then
			label = cat.label
		end
	end
	if state.where then
		label = string.format(L["%s of %s"], label, state.where)
	end
	frame.pages[1].title:SetText(label)
	frame.pages[2].title:SetText(#list == 0 and "" or string.format(L["%d shown"], #list))
	frame.empty:SetShown(#list == 0)
	if state.show == "missing" and not state.search then
		frame.empty:SetText(L["Nothing missing here: all caught!"])
	elseif state.show == "rare" and not state.search then
		frame.empty:SetText(L["No rare catches here."])
	elseif state.show == "reach" and not state.search then
		frame.empty:SetText(L["Nothing left in reach: everything your skill covers here is caught."])
	elseif state.search then
		frame.empty:SetText(L["No catches match. The list under the search box looks through everything else."])
	elseif state.where or state.show ~= "all" then
		frame.empty:SetText(L["No fish match."])
	else
		frame.empty:SetText(L["Nothing here yet."])
	end
	frame.pageLabel:SetText(string.format(L["Pages %d-%d of %d"], state.spread * 2 - 1, state.spread * 2, spreads * 2))
	frame.prev:SetEnabled(state.spread > 1)
	frame.next:SetEnabled(state.spread < spreads)
end

-- Fish page ------------------------------------------------------------------------------

local function ZoneRows(fish, info)
	local rows, seen = {}, {}
	for _, zone in ipairs(fish.zones or {}) do
		rows[#rows + 1] = { zone = zone }
		seen[zone] = true
	end
	for _, extra in ipairs(fish.more or {}) do
		if not seen[extra[1]] then
			rows[#rows + 1] = { zone = extra[1], tag = extra[2] }
			seen[extra[1]] = true
		end
	end
	for zone in pairs(info.zones) do
		if not seen[zone] then
			rows[#rows + 1] = { zone = zone, tag = "found by you" } -- a key of TAG_TEXT, which has its words
			seen[zone] = true
		end
	end
	return rows
end

-- "Used in": the recipes it goes into, each with its own tooltip. Returns the y below.
local function RenderRecipes(pool, fish, x, y, width)
	local page = pool.page
	y = y + Heading(pool, L["Used in"], x, y, 32)
	local recipes = fish.recipes or {}
	-- Catch to cook to sell: each Cooking recipe's worth a fish, against selling it raw.
	local uses, raw = {}, nil
	if ns.Cooking then
		uses, raw = ns.Cooking.Uses(fish.id)
	end
	local useOf = {}
	for _, use in ipairs(uses) do
		useOf[use.spell] = use
	end
	for i, recipe in ipairs(recipes) do
		if i > MAX_RECIPES then
			local more = PoolString(pool, QuestFont, 13, INK_SOFT)
			more:SetText(string.format(L["and %d more"], #recipes - MAX_RECIPES))
			more:SetPoint("TOPLEFT", page, "TOPLEFT", x + 18, -y)
			return y + 17
		end
		local dot = PoolTexture(pool)
		dot:SetTexture("Interface\\QuestFrame\\UI-Quest-BulletPoint")
		dot:SetSize(12, 12)
		dot:SetPoint("TOPLEFT", page, "TOPLEFT", x, -y - 1)
		local line = PoolString(pool, QuestFont, 14, INK)
		local skill = recipe[4] and (" " .. recipe[4]) or ""
		local sellers = RecipeSellers(recipe[1])
		local yours = 0
		for _, s in ipairs(sellers or {}) do
			yours = yours + (s.mine and 1 or 0)
		end
		local sold = yours > 0 and string.format(yours == 1 and L["  %s· %d seller|r"] or L["  %s· %d sellers|r"], SOFT, yours) or ""
		line:SetText(string.format("%s  %s%s%s|r%s", recipe[2], SOFT, recipe[3], skill, sold))
		line:SetPoint("TOPLEFT", page, "TOPLEFT", x + 18, -y)
		Hover(pool, x + 18, y, line:GetStringWidth() or width, 17, function(tip)
			tip:SetSpellByID(recipe[1])
			if recipe[4] then
				tip:AddLine(string.format(L["Needs %d %s."], recipe[4], recipe[3]), 1, 0.82, 0)
			end
			local use = useOf[recipe[1]]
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
					tip:AddLine(string.format(L["Also takes %d %s."], extra[2], ns.ItemName(extra[1])),
						0.8, 0.8, 0.8)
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
				local shown = 0
				for _, s in ipairs(sellers) do
					if shown == 8 then
						tip:AddLine(string.format(L["and %d more"], #sellers - shown), 0.6, 0.6, 0.6)
						break
					end
					shown = shown + 1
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
		end, SpellLink(recipe[1]), { "spell", recipe[1] }, yours > 0 and function()
			local best = sellers[1]
			if best and best.mine and ns.UI and ns.UI.ShowOnMap then
				ns.UI.ShowOnMap(best.mapID, best.x, best.y, string.format(L["%s in %s"], best.name, best.zone))
			end
		end or nil)
		y = y + 17
	end
	if #recipes == 0 then
		local none = PoolString(pool, QuestFont, 14, INK_SOFT)
		none:SetText(L["Not used in any recipe."])
		none:SetPoint("TOPLEFT", page, "TOPLEFT", x, -y)
		y = y + 17
	end
	local worth = ns.Cooking and ns.Cooking.PageLine(fish.id)
	if worth then
		local line = PoolString(pool, QuestFont, 13, INK_SOFT)
		line:SetWidth(width)
		line:SetJustifyH("LEFT")
		line:SetWordWrap(true)
		line:SetText(worth)
		line:SetPoint("TOPLEFT", page, "TOPLEFT", x, -(y + 4))
		y = y + 4 + math.ceil(line:GetStringHeight() or 15) + 2
	end
	return y
end

local function RenderLeft(fish, info)
	local pool = frame.leftPool
	local page = pool.page
	ResetPool(pool)
	local x, width = 32, math.max(page:GetWidth(), 400) - 64

	local icon = PoolTexture(pool)
	icon:SetTexture(FishIcon(fish))
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	icon:SetSize(56, 56)
	icon:SetPoint("TOPLEFT", page, "TOPLEFT", x, -30)
	icon:SetDesaturated(info.total == 0)
	local border = PoolTexture(pool)
	border:SetTexture("Interface\\Common\\WhiteIconFrame")
	border:SetAllPoints(icon)
	local color = QualityColor(FishQuality(fish))
	if color then
		border:SetVertexColor(color.r, color.g, color.b)
	end

	local name = PoolString(pool, QuestFont, 18, INK) -- the longest name on one line
	name:SetWidth(width - 70)
	name:SetText(FishName(fish))
	name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, -2)
	local kind = PoolString(pool, QuestFont, 13, INK_SOFT)
	local skill = EasiestSkill(fish)
	local rarity = ns.Rarity and ns.Rarity(fish.id)
	kind:SetText((CAT_NAME[fish.cat] or L["Catch"]) .. (skill and ("  ·  " .. string.format(L["%d Fishing"], skill)) or "")
		.. (rarity and ("  ·  " .. ns.RARITY_INK[rarity.key] .. L[rarity.label] .. "|r") or ""))
	kind:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
	Hover(pool, x, 30, width, 56, function(tip)
		tip:SetItemByID(fish.id)
	end, ItemLink(fish.id), { "item", fish.id })

	local y = 30 + 56 + 18
	local function Paragraph(text, color, gap)
		local fs = PoolString(pool, QuestFont, 14, color)
		fs:SetWidth(width)
		fs:SetText(text)
		fs:SetPoint("TOPLEFT", page, "TOPLEFT", x, -y)
		y = y + fs:GetStringHeight() + (gap or 10)
	end

	local flavor = FlavorText(fish.id)
	if flavor then
		Paragraph(flavor, INK_SOFT)
	end
	-- One that keeps hours: whether it's biting now, hovered for its day, clicked for the page.
	state.biting = ns.Biting.NowText(fish.id)
	Paragraph(Summary(fish), INK, state.biting and 10 or 18)
	if state.biting then
		local top = y
		Paragraph(LEAD .. L["Right now"] .. "|r  " .. state.biting, INK, 18)
		Hover(pool, x, top, width, y - top - 14, function(tip)
			ns.Biting.FillTooltip(fish.id)
			tip:AddLine(L["Click: see what's biting now."], 0.6, 0.8, 1, true)
		end, nil, nil, function()
			ns.Biting.ShowPage()
		end)
	end

	y = y + Heading(pool, L["Your catches"], x, y, 32)
	if info.total > 0 then
		Paragraph(string.format(info.total == 1 and L["Caught %s%d|r time"] or L["Caught %s%d|r times"], LEAD, info.total)
			.. string.format(#info.chars == 1 and L[" on %d character."] or L[" on %d characters."], #info.chars), INK, 6)
		if #info.chars <= MAX_CHARS then
			for _, who in ipairs(info.chars) do
				Paragraph(string.format("%s  %s%d|r", who.name, LEAD, who.count), INK, 4)
			end
		else
			-- Two columns, so a long list of characters still fits the page.
			local colW = (width - 12) / 2
			for i, who in ipairs(info.chars) do
				local fs = PoolString(pool, QuestFont, 14, INK)
				fs:SetWidth(colW)
				fs:SetWordWrap(false)
				fs:SetText(string.format("%s  %s%d|r", who.name, LEAD, who.count))
				fs:SetPoint("TOPLEFT", page, "TOPLEFT", x + ((i - 1) % 2) * (colW + 12), -(y + math.floor((i - 1) / 2) * 18))
			end
			y = y + math.ceil(#info.chars / 2) * 18 + 4
		end
		-- This character's own rate: how many of its catches were this one.
		local mine = OneCastCharDB and OneCastCharDB.lifetime
		local count = mine and mine.items and mine.items[fish.id] and mine.items[fish.id].count or 0
		if count > 0 and (mine.catches or 0) >= count then
			Paragraph(string.format(L["%sOn this character, %s of your catches.|r"], SOFT,
				ns.OneIn(count / mine.catches * 100)), INK, 4)
		end
		y = y + 6
		if info.first then
			Paragraph(string.format(L["%sFirst caught on %s by %s%s.|r"], SOFT, date("%d %B %Y", info.first.time),
				info.first.char or "?", info.first.zone and string.format(L[" in %s"], info.first.zone) or ""), INK, 4)
		end
		local when = TimeOfDay(info)
		if when then
			Paragraph(SOFT .. ns.Clock(when) .. "|r", INK)
		end
	else
		local tip = (fish.zones and fish.zones[1]) or (fish.more and fish.more[1] and fish.more[1][1])
		Paragraph(L["Not caught yet."] .. (tip and string.format(L[" Try %s."], tip) or ""), INK)
	end

	y = y + 8
	RenderRecipes(pool, fish, x, y, width)
end

-- The right page: every zone it's found in, in two columns, then a map of the chosen one as big
-- as the page allows. A fish found almost everywhere shows a "+N more" that opens the full list
-- in the map's place; picking a zone brings the map back.
local ZONE_ROW, ZONE_GAP = 19, 12
local ZONE_GRID_MAX = 16 -- zones shown with the map, before "+N more"
local MAP_ASPECT = 2 / 3 -- zone maps are 3:2
local MAP_MIN_H = 120

local TAG_TEXT = ns.Retranslate({
	classic = L["From Classic's data: not seen in Forever yet."],
	reported = L["Reported by players in Forever."],
	["found by you"] = L["Where you've caught it yourself."],
})

local function ZoneCell(pool, fish, row, info, x, y, width)
	local b = PoolButton(pool)
	b:SetPoint("TOPLEFT", pool.page, "TOPLEFT", x, -y)
	b:SetWidth(width)
	b.bg:SetShown(row.zone == state.zone)
	b.left:SetText(row.zone .. (row.tag and (SOFT .. " *|r") or ""))
	b.left:SetTextColor(INK[1], INK[2], INK[3])
	local needs = ns.ZONE_FISHING_SKILL and ns.ZONE_FISHING_SKILL[row.zone]
	local mine = info.zones[row.zone]
	b.right:SetText((mine and (LEAD .. "x" .. mine .. "|r  ") or "") .. ((needs and needs > 1) and tostring(needs) or ""))
	b.right:SetTextColor(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3])
	SizedFont(b.left, QuestFont, 13)
	local room = width - 12 - 8 - (b.right:GetStringWidth() or 0)
	if (b.left:GetStringWidth() or 0) > room then
		SizedFont(b.left, QuestFont, 12)
	end
	b:SetScript("OnClick", function(_, mouseButton)
		if mouseButton == "RightButton" then
			OpenZoneByName(row.zone)
			return
		end
		state.zone, state.zonesExpanded = row.zone, false
		Book.Refresh()
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(row.zone)
		if needs and needs > 1 then
			GameTooltip:AddDoubleLine(L["Fishing needed"], tostring(needs), 1, 0.82, 0, 1, 1, 1)
		end
		if mine then
			GameTooltip:AddDoubleLine(L["You've caught"], tostring(mine), 1, 0.82, 0, 1, 1, 1)
		end
		local here = ns.ODDS and ns.ODDS[fish.id] and ns.ODDS[fish.id].water and ns.ODDS[fish.id].water[row.zone]
		if here then
			GameTooltip:AddDoubleLine(L["Odds here"], ns.OneIn(here) .. L[" catches"], 1, 0.82, 0, 1, 1, 1)
		end
		-- Forever's own rate, from players' reports, once they've counted enough catches.
		local share, total, reports
		if ns.Atlas then
			share, total, reports = ns.Atlas.ItemShare(fish.id, row.zone)
		end
		if share then
			GameTooltip:AddDoubleLine(L["In Forever"], string.format(reports == 1 and L["%s catches (%d counted, %d report)"]
				or L["%s catches (%d counted, %d reports)"], ns.OneIn(share * 100), total, reports), 1, 0.82, 0, 1, 1, 1)
		end
		if row.tag then
			GameTooltip:AddLine(TAG_TEXT[row.tag] or row.tag, 0.8, 0.8, 0.8, true)
		end
		GameTooltip:AddLine(ns.Stats.ZoneVerdict(row.zone), 1, 1, 1, true)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L["Click: show it on the map"], 0.6, 0.8, 1)
		GameTooltip:AddLine(L["Right-click: open the world map"], 0.6, 0.8, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
end

-- "+N more" or "Show fewer": a cell that opens or closes the full list.
local function MoreCell(pool, text, x, y, width)
	local b = PoolButton(pool)
	b:SetPoint("TOPLEFT", pool.page, "TOPLEFT", x, -y)
	b:SetWidth(width)
	b.bg:Hide()
	b.left:SetText(LEAD .. text .. "|r")
	b.right:SetText("")
	b:SetScript("OnClick", function()
		state.zonesExpanded = not state.zonesExpanded
		Book.Refresh()
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(state.zonesExpanded and L["Back to the map"] or L["Every zone it's found in"])
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
end

local function RenderRight(fish, info)
	local pool = frame.rightPool
	local page = pool.page
	ResetPool(pool)
	local x, width = 32, math.max(page:GetWidth(), 400) - 64
	local y = 30

	y = y + Heading(pool, L["Where to catch"], x, y, 32)
	local rows = ZoneRows(fish, info)
	if not state.zone then
		state.zone = rows[1] and rows[1].zone
	end
	local colW = (width - ZONE_GAP) / 2
	local function Cell(i)
		local col, line = (i - 1) % 2, math.floor((i - 1) / 2)
		return x + col * (colW + ZONE_GAP), y + line * ZONE_ROW
	end
	local expanded = state.zonesExpanded and #rows > ZONE_GRID_MAX
	local shown = #rows
	if not expanded and #rows > ZONE_GRID_MAX then
		shown = ZONE_GRID_MAX - 1 -- the last cell is "+N more"
	end
	for i = 1, shown do
		local cx, cy = Cell(i)
		ZoneCell(pool, fish, rows[i], info, cx, cy, colW)
	end
	local cells = shown
	if #rows > ZONE_GRID_MAX then
		cells = cells + 1
		local cx, cy = Cell(cells)
		MoreCell(pool, expanded and L["Show fewer"] or string.format(L["+%d more"], #rows - shown), cx, cy, colW)
	end
	y = y + math.ceil(cells / 2) * ZONE_ROW
	if #rows == 0 then
		local none = PoolString(pool, QuestFont, 14, INK_SOFT)
		none:SetText(L["No known waters yet. Catch one and OneCast will remember where."])
		none:SetWidth(width)
		none:SetPoint("TOPLEFT", page, "TOPLEFT", x, -y)
		y = y + none:GetStringHeight() + 6
	end
	local tagged = false
	for _, row in ipairs(rows) do
		tagged = tagged or row.tag ~= nil
	end
	if tagged then
		local key = PoolString(pool, QuestFont, 11, INK_SOFT)
		key:SetText(L["* not from Wowhead's Forever data: hover for where it's from"])
		key:SetPoint("TOPLEFT", page, "TOPLEFT", x, -(y + 2))
		y = y + 16
	end

	-- The map: as big as the rest of the page allows, in its own 3:2 shape. Hidden while the full
	-- list is open.
	local map = frame.map
	if expanded then
		map:Hide()
		frame.mapCaption:SetText("")
		frame.openMap:Hide()
		return
	end
	y = y + 10
	local room = page:GetHeight() - y - 44 -- the caption and Open map button go under it
	local h = math.max(MAP_MIN_H, math.min(math.floor(width * MAP_ASPECT), room))
	local w = math.floor(h / MAP_ASPECT)
	map:SetSize(w, h)
	map.w, map.h = w, h
	map:ClearAllPoints()
	map:SetPoint("TOP", page, "TOP", 0, -y)
	map:Show()
	frame.openMap:Show()
	frame.mapID = DrawMap(map, state.zone)
	local pools = frame.mapID and #ns.Pools.ForMap(frame.mapID) or 0
	frame.mapCaption:SetText((state.zone or "") .. (pools > 0
		and string.format(pools == 1 and L["  ·  %d pool found"] or L["  ·  %d pools found"], pools) or ""))
	frame.openMap:SetEnabled(frame.mapID ~= nil)
end

local function RenderFish()
	local entry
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
		entry, state.index = { fish = fish }, nil
	end
	local info = ns.Collection.Get(entry.fish.id)
	RenderLeft(entry.fish, info)
	RenderRight(entry.fish, info)
	local count = state.list and #state.list or 0
	frame.pageLabel:SetText(state.index and string.format(L["%d of %d"], state.index, count) or "")
	frame.prev:SetEnabled(state.index and state.index > 1 or false)
	frame.next:SetEnabled(state.index and state.index < count or false)
	return true
end

-- Zones view -----------------------------------------------------------------------------

-- Every zone worth listing: those with a level, Forever's new ones, and any with known fish.
local function ZoneGroups()
	local set = {}
	for zone in pairs(ns.ZONE_FISHING_SKILL or {}) do
		set[zone] = true
	end
	for _, zone in ipairs(ns.ZONE_FISHING_UNKNOWN or {}) do
		set[zone] = true
	end
	for _, zone in ipairs(ZoneChoices()) do
		set[zone] = true
	end
	local byLevel, levels = {}, {}
	for zone in pairs(set) do
		local level = ns.ZONE_FISHING_SKILL and ns.ZONE_FISHING_SKILL[zone] or math.huge
		if not byLevel[level] then
			byLevel[level] = {}
			levels[#levels + 1] = level
		end
		table.insert(byLevel[level], zone)
	end
	table.sort(levels)
	local groups = {}
	for _, level in ipairs(levels) do
		table.sort(byLevel[level])
		groups[#groups + 1] = { level = level ~= math.huge and level or nil, zones = byLevel[level] }
	end
	return groups
end

-- How many known fish each listed zone has, and how many of those you've caught.
local function ZoneCounts(groups)
	local counts = {}
	local fishes = {}
	for _, fish in ipairs(AllFish()) do
		fishes[#fishes + 1] = { fish = fish, info = ns.Collection.Get(fish.id) }
	end
	for _, group in ipairs(groups) do
		for _, zone in ipairs(group.zones) do
			local count = { caught = 0, total = 0 }
			for _, entry in ipairs(fishes) do
				if FoundIn(entry.fish, entry.info, zone) then
					count.total = count.total + 1
					count.caught = count.caught + (entry.info.total > 0 and 1 or 0)
				end
			end
			counts[zone] = count
		end
	end
	return counts
end

-- One zone's fish: how many are known there and how many you've caught, for the world map.
function Book.ZoneFishCount(zone)
	local count = { caught = 0, total = 0 }
	for _, fish in ipairs(AllFish()) do
		local info = ns.Collection.Get(fish.id)
		if FoundIn(fish, info, zone) then
			count.total = count.total + 1
			count.caught = count.caught + (info.total > 0 and 1 or 0)
		end
	end
	return count
end

-- A row's status, in ink dark enough for parchment.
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
end

-- Zones: a ladder of Fishing levels -------------------------------------------------------
-- The left page is a ladder: each Fishing level a rung (how many zones, how many of their fish
-- you've caught, and whether your skill clears it), with your own Fishing marked between the
-- rungs where it falls. The right page is the chosen rung: what your skill means there, then
-- its zones, each with a bar of the fish you've caught there and anything that's happened there
-- that the level doesn't explain. Previous and Next step from rung to rung.

local BAR_WIDTH = 60

local function FishBar(pool, anchor, caught, total)
	local back = PoolTexture(pool)
	back:SetColorTexture(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3], 0.25)
	back:SetSize(BAR_WIDTH, 6)
	back:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
	if total > 0 and caught > 0 then
		local fill = PoolTexture(pool)
		fill:SetColorTexture(0.15, 0.45, 0.1, 0.9)
		fill:SetSize(math.max(1, BAR_WIDTH * caught / total), 6)
		fill:SetPoint("LEFT", back, "LEFT")
	end
end

-- What a rung means for you: cleared, or how far short.
local function RungStatus(level, effective)
	if not level then
		return SOFT .. L["level not known|r"], "unknown"
	elseif not effective then
		return "", "level"
	elseif effective >= level then
		return GOOD .. L["no getaways|r"], "ok"
	end
	return BAD .. string.format(L["%d short|r"], level - effective), "short"
end

-- A zone row's columns from the right: the count, as wide as the page's widest so the bars line up
-- (RenderZones sets it, whatever the text size), then the bar; the name (and anything the level
-- doesn't explain) has the rest, cut short with "..." if it's long, never under the bar.

local function RenderZoneRow(pool, zone, count, here, x, y, width, tierKind)
	local b = PoolButton(pool)
	b:SetPoint("TOPLEFT", pool.page, "TOPLEFT", x, -y)
	b:SetWidth(width)
	b:SetHeight(ZONE_ROW - 2)
	b.bg:SetShown(zone == here)
	-- Only what the level doesn't already say: getaways seen here, a reported quirk.
	local status = ns.Stats.ZoneStatus(zone)
	local extra
	if status.kind == "getaways" or status.kind == "outgrown" or status.kind == "note"
		or (tierKind == "unknown" and status.kind == "clear") then
		extra = ZoneStatusText(status)
	end
	b.left:SetText(zone .. (zone == here and (" " .. SOFT .. L["(you're here)|r"]) or "")
		.. (extra and ("  " .. extra) or ""))
	b.left:SetTextColor(INK[1], INK[2], INK[3])
	b.right:SetText(count.total > 0 and (count.caught .. "/" .. count.total) or (SOFT .. "-|r"))
	b.right:SetTextColor(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3])
	b.left:SetPoint("RIGHT", b.right, "LEFT", -(8 + BAR_WIDTH + 10), 0)
	if count.total > 0 then
		FishBar(pool, b.right, count.caught, count.total)
	end
	b:SetScript("OnClick", function(_, mouseButton)
		if mouseButton == "RightButton" then
			OpenZoneByName(zone)
			return
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		Book.ShowZoneFish(zone)
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(zone)
		GameTooltip:AddLine(ns.Stats.ZoneVerdict(zone), 1, 1, 1, true)
		if count.total > 0 then
			GameTooltip:AddLine(string.format(L["You've caught %d of the %d fish known here."], count.caught, count.total),
				1, 1, 1, true)
		else
			GameTooltip:AddLine(L["No fish known here yet."], 0.7, 0.7, 0.7, true)
		end
		GameTooltip:AddLine(L["Click: see its fish"], 0.6, 0.8, 1)
		GameTooltip:AddLine(L["Right-click: open the world map"], 0.6, 0.8, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

-- Where your Fishing falls on the ladder: a gold rule either side of it, written between.
local function SkillMarker(pool, x, y, width, text)
	local label = PoolString(pool, QuestFont, 14, INK)
	label:SetText(text)
	label:SetPoint("CENTER", pool.page, "TOPLEFT", x + width / 2, -(y + 10))
	for _, side in ipairs({ "left", "right" }) do
		local rule = PoolTexture(pool)
		rule:SetColorTexture(0.62, 0.42, 0.1, 0.8)
		rule:SetHeight(2)
		if side == "left" then
			rule:SetPoint("LEFT", pool.page, "TOPLEFT", x, -(y + 10))
			rule:SetPoint("RIGHT", label, "LEFT", -8, 0)
		else
			rule:SetPoint("LEFT", label, "RIGHT", 8, 0)
			rule:SetPoint("RIGHT", pool.page, "TOPLEFT", x + width, -(y + 10))
		end
	end
	return 24
end

local function RenderZones()
	local groups = ZoneGroups()
	local counts = ZoneCounts(groups)
	local rank, _, modifier = ns.Stats.FishingSkill()
	local effective = rank and rank + (modifier or 0)
	local here = ns.Stats.CurrentZone()

	-- The rung first shown: the one with the zone you're in, else the highest you clear.
	if not state.zonesPicked then
		local pick = 1
		for i, group in ipairs(groups) do
			if group.level and effective and effective >= group.level then
				pick = i
			end
		end
		for i, group in ipairs(groups) do
			for _, zone in ipairs(group.zones) do
				if zone == here then
					pick = i
				end
			end
		end
		state.spread, state.zonesPicked = pick, true
	end
	state.spread = math.max(1, math.min(state.spread, #groups))
	local chosen = groups[state.spread]

	local left, right = frame.zonePools[1], frame.zonePools[2]
	ResetPool(left)
	ResetPool(right)
	local x = 32
	local width = math.max(left.page:GetWidth(), 400) - 64

	-- The ladder.
	local y = ZONES_TOP
	local intro = PoolString(left, QuestFont, 13, INK_SOFT)
	intro:SetWidth(width)
	intro:SetText(L["Each zone needs a Fishing skill for every fish to bite without getting away. Pick a level."])
	intro:SetPoint("TOPLEFT", left.page, "TOPLEFT", x, -y)
	y = y + intro:GetStringHeight() + 12
	local marked = not effective
	local function Mark()
		if not marked then
			marked = true
			y = y + SkillMarker(left, x, y, width, string.format(L["Your Fishing: %d%s"], rank,
				(modifier or 0) > 0 and (" +" .. modifier) or ""))
		end
	end
	-- Rungs as tall as the page allows (the marker, the two-line note under them and the page
	-- number have their room).
	local room = (HEIGHT - 102) - y - 24 - 76
	local rungRow = math.max(RUNG_ROW, math.min(46, math.floor(room / math.max(#groups, 1))))
	for i, group in ipairs(groups) do
		if group.level and effective and effective < group.level then
			Mark()
		elseif not group.level then
			Mark()
		end
		local caught, total = 0, 0
		for _, zone in ipairs(group.zones) do
			caught, total = caught + counts[zone].caught, total + counts[zone].total
		end
		local b = PoolButton(left)
		b:SetPoint("TOPLEFT", left.page, "TOPLEFT", x, -y)
		b:SetWidth(width)
		b:SetHeight(rungRow - 4)
		b.bg:SetShown(i == state.spread)
		b.left:SetText((group.level and string.format(L["%d Fishing"], group.level) or L["Level unknown"]) .. "  " .. SOFT
			.. string.format(#group.zones == 1 and L["%d zone|r"] or L["%d zones|r"], #group.zones))
		b.left:SetTextColor(INK[1], INK[2], INK[3])
		b.right:SetText((RungStatus(group.level, effective)))
		-- With the room: the name on top, and under it the fish you've caught at this level.
		if rungRow >= 40 and total > 0 then
			b.left:ClearAllPoints()
			b.left:SetPoint("TOPLEFT", 6, -5)
			b.left:SetPoint("RIGHT", b.right, "LEFT", -8, 0)
			local sub = PoolString(left, QuestFont, 12, INK_SOFT)
			sub:SetText(string.format(L["%d of %d fish caught"], caught, total))
			sub:SetPoint("TOPLEFT", b.left, "BOTTOMLEFT", 0, -2)
		end
		b:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			state.spread = i
			Book.Refresh()
		end)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(group.level and string.format(L["%d Fishing"], group.level) or L["Level unknown"])
			GameTooltip:AddLine(table.concat(group.zones, ", "), 1, 1, 1, true)
			if total > 0 then
				GameTooltip:AddLine(string.format(L["You've caught %d of the %d fish known in these zones."], caught, total),
					0.8, 0.8, 0.8, true)
			end
			GameTooltip:AddLine(L["Click: see these zones"], 0.6, 0.8, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", GameTooltip_Hide)
		y = y + rungRow
	end
	Mark()
	local foot = PoolString(left, QuestFont, 12, INK_SOFT)
	foot:SetWidth(width)
	-- Two lines at most (540 px of Friz at 12 in a 336 px column), clear of the page number below.
	foot:SetText(L["Gear, lures and food count towards your skill. Levels not yet confirmed in Forever are Classic's."])
	foot:SetPoint("TOPLEFT", left.page, "TOPLEFT", x, -(y + 10))

	-- The chosen rung.
	y = ZONES_TOP
	local _, kind = RungStatus(chosen.level, effective)
	local say
	if kind == "unknown" then
		say = L["New in Forever, or not measured yet. OneCast judges these from what happens to you: "]
			.. L["your catches and getaways show beside each zone."]
	elseif kind == "level" then
		say = L["Learn Fishing to see how you measure up."]
	elseif kind == "ok" then
		say = string.format(L["Your Fishing (%d) clears it: nothing that bites here should get away."], effective)
	else
		say = string.format(L["You're %d short: fish will get away here now and then, more the further "]
			.. L["short you are. Each catch still counts towards your skill."], chosen.level - effective)
	end
	local sayString = PoolString(right, QuestFont, 13, INK)
	sayString:SetWidth(width)
	sayString:SetText(say)
	sayString:SetPoint("TOPLEFT", right.page, "TOPLEFT", x, -y)
	y = y + sayString:GetStringHeight() + 10
	y = y + Heading(right, L["Zones"], x, y, 32)
	local rows, countWidth = {}, 0
	for _, zone in ipairs(chosen.zones) do
		local row = RenderZoneRow(right, zone, counts[zone], here, x, y, width, kind)
		rows[#rows + 1] = row
		countWidth = math.max(countWidth, row.right:GetStringWidth() or 0)
		y = y + ZONE_ROW
	end
	for _, row in ipairs(rows) do
		row.right:SetWidth(math.ceil(countWidth) + 2) -- every count the same width: the bars line up
	end

	-- What's left to catch in these waters: each fish's icon, its page a click away.
	local missing = {}
	for _, fish in ipairs(AllFish()) do
		local info = ns.Collection.Get(fish.id)
		if info.total == 0 then
			local where = {}
			for _, zone in ipairs(chosen.zones) do
				if FoundIn(fish, info, zone) then
					where[#where + 1] = zone
				end
			end
			if #where > 0 then
				missing[#missing + 1] = { fish = fish, where = where }
			end
		end
	end
	y = y + 8
	y = y + Heading(right, L["Still to catch here"], x, y, 32)
	if #missing == 0 then
		local done = PoolString(right, QuestFont, 13, INK_SOFT)
		done:SetWidth(width)
		done:SetText(counts and #chosen.zones > 0 and L["You've caught every fish known in these waters."] or "")
		done:SetPoint("TOPLEFT", right.page, "TOPLEFT", x, -y)
	else
		local ICON, STEP = 30, 36
		local perRow = math.max(1, math.floor((width + STEP - ICON) / STEP))
		local rows = math.max(1, math.floor((HEIGHT - 102 - 44 - y) / STEP))
		local room = perRow * rows
		local shown = #missing > room and room - 1 or #missing
		for i = 1, shown do
			local m = missing[i]
			local col, row = (i - 1) % perRow, math.floor((i - 1) / perRow)
			local b = PoolButton(right)
			b:SetSize(ICON, ICON)
			b:SetPoint("TOPLEFT", right.page, "TOPLEFT", x + col * STEP, -(y + row * STEP))
			b.bg:Hide()
			b.left:SetText("")
			b.right:SetText("")
			local icon = PoolTexture(right)
			icon:SetTexture(C_Item.GetItemIconByID(m.fish.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
			icon:SetAllPoints(b)
			icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			icon:SetDrawLayer("ARTWORK", 1)
			b:SetScript("OnClick", function()
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
				Book.ShowFish(m.fish.id)
			end)
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetItemByID(m.fish.id)
				GameTooltip:AddLine(" ")
				GameTooltip:AddLine(L["Found in "] .. table.concat(m.where, ", ") .. ".", 1, 1, 1, true)
				GameTooltip:AddLine(L["Click: see its page"], 0.6, 0.8, 1)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", GameTooltip_Hide)
		end
		if shown < #missing then
			local more = PoolString(right, QuestFont, 13, INK_SOFT)
			more:SetText("+" .. (#missing - shown))
			local col, row = shown % perRow, math.floor(shown / perRow)
			more:SetPoint("CENTER", right.page, "TOPLEFT", x + col * STEP + ICON / 2, -(y + row * STEP + ICON / 2))
		end
	end

	frame.pages[1].title:SetText(L["Where to fish"])
	frame.pages[2].title:SetText(chosen.level and string.format(L["%d Fishing"], chosen.level) or L["Level unknown"])
	frame.pages[1].number:SetText(1)
	frame.pages[2].number:SetText(2)
	frame.pageLabel:SetText(string.format(L["Level %d of %d"], state.spread, #groups))
	frame.prev:SetEnabled(state.spread > 1)
	frame.next:SetEnabled(state.spread < #groups)
end

-- Window ---------------------------------------------------------------------------------

local function CreatePage(parent)
	local page = CreateFrame("Frame", nil, parent)
	local parchment = page:CreateTexture(nil, "BACKGROUND")
	parchment:SetAllPoints()
	ns.Theme.Register(parchment, "parchment")
	if HasAtlas("QuestBG-Parchment") then
		parchment:SetAtlas("QuestBG-Parchment")
	else
		parchment:SetTexture("Interface\\QuestFrame\\QuestBG")
		parchment:SetTexCoord(0, 0.586, 0, 0.65)
	end
	page.title = page:CreateFontString(nil, "OVERLAY")
	SizedFont(page.title, QuestFont, 18) -- OneCast's one typeface, in the page's ink
	Ink(page.title, INK)
	page.title:SetShadowOffset(0, 0)
	page.title:SetPoint("TOP", 0, -20)
	page.number = page:CreateFontString(nil, "OVERLAY")
	SizedFont(page.number, QuestFont, 12)
	Ink(page.number, INK_SOFT)
	page.number:SetShadowOffset(0, 0)
	page.number:SetPoint("BOTTOM", 0, 14)
	page.grid = CreateFrame("Frame", nil, page)
	page.grid:SetAllPoints()
	page.cells = {}
	local gridW = COLS * CELL_W
	for i = 1, PER_PAGE do
		local cell = CreateCell(page.grid)
		local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
		cell:SetPoint("TOPLEFT", page.grid, "TOP", -gridW / 2 + col * CELL_W, -52 - row * CELL_H)
		page.cells[i] = cell
	end
	page.detail = CreateFrame("Frame", nil, page)
	page.detail:SetAllPoints()
	page.zones = CreateFrame("Frame", nil, page)
	page.zones:SetAllPoints()
	return page
end

local function CreateWindow()
	local f = TryCreate("Frame", "OneCastBookFrame", UIParent, "ButtonFrameTemplate")
	if not f then
		f = CreateFrame("Frame", "OneCastBookFrame", UIParent, "BackdropTemplate")
		f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 24,
			insets = { left = 6, right = 6, top = 6, bottom = 6 } })
		local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", -2, -2)
	end
	if f.SetTitle then
		f:SetTitle(L["Fishing Collection"])
	end
	if ns.SetPortrait then
		ns.SetPortrait(f, "Interface\\Icons\\INV_Misc_Book_09")
	end
	f:SetSize(WIDTH, HEIGHT)
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	ns.UI.RememberPosition(f, "book")

	local inset = f.Inset or CreateFrame("Frame", nil, f)
	inset:ClearAllPoints()
	inset:SetPoint("TOPLEFT", 4, -60)
	inset:SetPoint("BOTTOMRIGHT", -6, 30)
	ns.Theme.Frame(f, inset)

	-- Category tabs, like the stats window's.
	f.Tabs = {}
	for i, cat in ipairs(CATEGORIES) do
		local tab = TryCreate("Button", "OneCastBookFrameTab" .. i, f, "PanelTopTabButtonTemplate")
			or CreateFrame("Button", "OneCastBookFrameTab" .. i, f, "UIPanelButtonTemplate")
		ns.Theme.Register(tab, "button")
		tab:SetID(i)
		tab:SetText(cat.label)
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
			state.cat, state.spread, state.fishID = cat.key, 1, nil
			state.zonesPicked = nil
			Book.Refresh()
		end)
		tab.cat = cat.key
		f.Tabs[i] = tab
	end
	if PanelTemplates_SetNumTabs then
		PanelTemplates_SetNumTabs(f, #CATEGORIES)
	end

	-- Progress, top right.
	f.progressText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.progressText:SetPoint("TOPRIGHT", -24, -32)
	f.progress = CreateFrame("StatusBar", nil, f)
	f.progress:SetSize(140, 8) -- narrow enough to clear the eight category tabs
	f.progress:SetPoint("TOPRIGHT", f.progressText, "BOTTOMRIGHT", 0, -4)
	f.progress:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	f.progress:SetStatusBarColor(0.16, 0.36, 0.86)
	f.progress:SetMinMaxValues(0, 1)
	local progressBg = f.progress:CreateTexture(nil, "BACKGROUND")
	progressBg:SetAllPoints()
	progressBg:SetColorTexture(0, 0, 0, 0.6)

	-- Two parchment pages.
	f.pages = {}
	for p = 1, 2 do
		local page = CreatePage(inset)
		page:SetPoint("TOP", inset, "TOP", 0, -6)
		page:SetPoint("BOTTOM", inset, "BOTTOM", 0, 6)
		if p == 1 then
			page:SetPoint("LEFT", inset, "LEFT", 6, 0)
			page:SetPoint("RIGHT", inset, "CENTER", -3, 0)
		else
			page:SetPoint("LEFT", inset, "CENTER", 3, 0)
			page:SetPoint("RIGHT", inset, "RIGHT", -6, 0)
		end
		f.pages[p] = page
	end
	f.leftPool = NewPool(f.pages[1].detail)
	f.rightPool = NewPool(f.pages[2].detail)
	f.zonePools = { NewPool(f.pages[1].zones), NewPool(f.pages[2].zones) }

	f.empty = f.pages[1].grid:CreateFontString(nil, "OVERLAY")
	SizedFont(f.empty, QuestFont, 15)
	Ink(f.empty, INK_SOFT)
	f.empty:SetShadowOffset(0, 0)
	f.empty:SetPoint("TOP", 0, -80)
	f.empty:SetText(L["Nothing here yet."])

	-- Map box on the fish page, with its caption and an Open map button.
	f.map = CreateFrame("Frame", nil, f.pages[2].detail, "BackdropTemplate")
	f.map:SetSize(MAP_W, MAP_H)
	f.map:SetClipsChildren(true)
	f.map:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
	f.map:SetBackdropColor(0.10, 0.08, 0.05, 0.25)
	f.map:SetBackdropBorderColor(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3], 0.8)
	f.map.tiles, f.map.overlays, f.map.poolDots = {}, {}, {}
	f.map.empty = f.map:CreateFontString(nil, "OVERLAY")
	SizedFont(f.map.empty, QuestFont, 13)
	Ink(f.map.empty, INK_SOFT)
	f.map.empty:SetShadowOffset(0, 0)
	f.map.empty:SetPoint("CENTER")
	f.map.empty:SetText(L["No map for this zone."])
	-- The little map opens the world map; its pool dots have their own tooltips over it.
	f.map:EnableMouse(true)
	f.map:SetScript("OnMouseUp", function(_, mouseButton)
		if mouseButton == "LeftButton" then
			OpenZoneMap(frame.mapID)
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
	f.mapCaption = f.pages[2].detail:CreateFontString(nil, "OVERLAY")
	SizedFont(f.mapCaption, QuestFont, 13)
	Ink(f.mapCaption, INK_SOFT)
	f.mapCaption:SetShadowOffset(0, 0)
	f.mapCaption:SetPoint("TOPLEFT", f.map, "BOTTOMLEFT", 0, -8)
	f.openMap = ns.UI.GoldButton(f.pages[2].detail, 96, 20)
	f.openMap:SetPoint("TOPRIGHT", f.map, "BOTTOMRIGHT", 0, -4)
	f.mapCaption:SetPoint("RIGHT", f.openMap, "LEFT", -8, 0)
	f.mapCaption:SetJustifyH("LEFT")
	f.mapCaption:SetWordWrap(false)
	f.openMap:SetText(L["Open map"])
	f.openMap:SetScript("OnClick", function()
		OpenZoneMap(frame.mapID)
	end)

	-- Bottom bar.
	f.back = ns.UI.MenuField(f, 150, 22)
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
	f.wowhead = ns.UI.GoldButton(f, 110, 22)
	f.wowhead:SetPoint("LEFT", f.back, "RIGHT", 6, 0)
	f.wowhead:SetText(L["Wowhead"])
	f.wowhead:SetScript("OnClick", function()
		if state.fishID then
			ns.UI.ShowWowhead("item", state.fishID)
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
	f.back:SetScript("OnClick", function()
		if state.fishID then
			state.fishID, state.zone = nil, nil
			Book.Refresh()
			return
		end
		local entries = {}
		for _, show in ipairs(SHOW) do
			local mark = show == state.show and "|TInterface\\Buttons\\UI-CheckBox-Check:14:14|t " or "      "
			-- Without its "Showing: ", in any language (Chinese has a wide colon of its own).
			local label = SHOW_LABEL[show]:gsub("^.-:%s*", ""):gsub("^.-\239\188\154", "")
			entries[#entries + 1] = { mark .. label:sub(1, 1):upper() .. label:sub(2), function()
				Book.SetShow(show)
			end }
		end
		ns.UI.ShowMenu(L["Show"], entries)
	end)
	-- Zone filter: a menu of every zone, with this one first ("what's left here?").
	f.where = ns.UI.MenuField(f, 170, 22)
	f.where:SetPoint("LEFT", f.back, "RIGHT", 8, 0)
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
	f.search:SetSize(150, 20)
	f.search:SetFontObject("OneCastFontHighlightSmall") -- not the chat font text boxes come with
	f.search:SetAutoFocus(false)
	f.search:SetPoint("LEFT", f.where, "RIGHT", 12, 0)
	local typed = 0
	f.search:HookScript("OnTextChanged", function(self, userInput)
		local text = strtrim(self:GetText() or ""):lower()
		text = text ~= "" and text or nil
		if text ~= state.search then
			state.search, state.spread, state.fishID = text, 1, nil
			Book.Refresh()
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

	f.pageLabel = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	-- The spellbook's page-turn arrows either side of "Pages 1-2 of 10".
	local function PageTip(self, catch, pages)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(state.fishID and catch or pages)
		GameTooltip:Show()
	end
	f.next = ns.UI.PageButton(f, "Next")
	f.next:SetPoint("BOTTOMRIGHT", -22, 1) -- clear of the resize grip
	f.next:SetScript("OnEnter", function(self) PageTip(self, L["Next catch"], L["Next pages"]) end)
	f.next:SetScript("OnLeave", GameTooltip_Hide)
	f.next:SetScript("OnClick", function()
		if state.fishID and state.index then
			state.fishID, state.zone = state.list[state.index + 1].fish.id, nil
			state.zonesExpanded = false
		else
			state.spread = state.spread + 1
		end
		Book.Refresh()
	end)
	f.prev = ns.UI.PageButton(f, "Prev")
	f.pageLabel:SetPoint("RIGHT", f.next, "LEFT", -6, 0)
	f.prev:SetPoint("RIGHT", f.pageLabel, "LEFT", -6, 0)
	f.prev:SetScript("OnEnter", function(self) PageTip(self, L["Previous catch"], L["Previous pages"]) end)
	f.prev:SetScript("OnLeave", GameTooltip_Hide)
	f.padScrollLabel = L["Turn pages"] -- with a controller, what the right stick does here
	-- ...while the selection is on a catch in the grid.
	f.padScrollOwns = function(button)
		for _, page in ipairs(f.pages or {}) do
			for _, cell in ipairs(page.cells or {}) do
				if cell == button then
					return cell:IsVisible()
				end
			end
		end
		return false
	end
	f.prev:SetScript("OnClick", function()
		if state.fishID and state.index then
			state.fishID, state.zone = state.list[state.index - 1].fish.id, nil
			state.zonesExpanded = false
		else
			state.spread = state.spread - 1
		end
		Book.Refresh()
	end)

	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, delta)
		if delta < 0 and f.next:IsEnabled() then
			f.next:Click()
		elseif delta > 0 and f.prev:IsEnabled() then
			f.prev:Click()
		end
	end)

	f:Hide()
	ns.Hub.Attach("collection", f)
	return f
end

function Book.Refresh()
	if not frame then
		return
	end
	ns.Hub.UpdateTabs()
	for i, tab in ipairs(frame.Tabs) do
		if tab.cat == state.cat then
			if PanelTemplates_SetTab then
				PanelTemplates_SetTab(frame, i)
			else
				tab:LockHighlight()
			end
		elseif not PanelTemplates_SetTab then
			tab:UnlockHighlight()
		end
	end

	local caught, total = ns.Collection.Progress()
	frame.progressText:SetText(string.format(L["Collected |cffffffff%d|r of %d"], caught, total))
	frame.progress:SetValue(total > 0 and caught / total or 0)

	if state.fishID then
		state.list = state.list or Filtered() -- the fish page's Previous and Next walk it
	end
	local showFish = state.fishID ~= nil and Fit({ frame.leftPool, frame.rightPool }, RenderFish)
	local showZones = not showFish and state.cat == "zones"
	local showGrid = not showFish and not showZones
	if showZones then
		RenderZones()
	elseif showGrid then
		RenderGrid()
	end
	for _, page in ipairs(frame.pages) do
		page.grid:SetShown(showGrid)
		page.detail:SetShown(showFish)
		page.zones:SetShown(showZones)
		page.title:SetShown(not showFish)
		page.number:SetShown(not showFish)
	end
	frame.back:SetShown(not showZones)
	frame.back:SetText(showFish and L["Back to collection"] or SHOW_LABEL[state.show])
	frame.back:SetMenu(not showFish)
	frame.wowhead:SetShown(showFish and true or false)
	frame.where:SetShown(showGrid)
	frame.where:SetText(state.where or L["All zones"])
	frame.search:SetShown(showGrid)
end

local function SetWhere(zone)
	state.where, state.spread, state.fishID = zone, 1, nil
	Book.Refresh()
end

-- Every fish of that zone, whatever the category was (from the Zones view), or with `show`
-- ("missing") only those. The book opens first if it isn't already.
function Book.ShowZoneFish(zone, show)
	state.cat = "all"
	if show then
		state.show = show
	end
	if not (frame and frame:IsShown()) then
		state.where, state.spread, state.fishID = zone, 1, nil
		Book.Show()
	else
		SetWhere(zone)
	end
end

-- Which catches the grid shows: one of SHOW, from the Showing menu.
function Book.SetShow(show)
	state.show, state.spread = show, 1
	Book.Refresh()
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

function Book.ShowCollection()
	Book.Show()
end

Book.ZoneMapID = ZoneMapID

function Book.RefreshIfShown()
	if frame and frame:IsShown() then
		state.list = nil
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
	Book.ShowCollection()
	if frame and frame.search then
		frame.search:SetText(text or "")
	end
end

function Book.ShowFish(itemID)
	state.zonesExpanded = false
	state.fishID, state.zone = itemID, nil
	Book.Refresh()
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
events:SetScript("OnEvent", function()
	if frame and frame:IsShown() and not pending then
		pending = true
		C_Timer.After(0.2, function()
			pending = false
			Book.RefreshIfShown()
		end)
	end
end)


-- A new theme: the palette, then whatever's drawn with it.
ns.Theme.OnChange(function(theme)
	ApplyPalette(theme)
	if frame and frame.map then
		frame.map:SetBackdropBorderColor(INK_SOFT[1], INK_SOFT[2], INK_SOFT[3], 0.8)
	end
	Book.RefreshIfShown()
end)
