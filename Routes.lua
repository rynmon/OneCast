-- Pool routes: one loop past every place a zone's fishing pools can appear, drawn on the world map,
-- with the game's waypoint on the next one, moving on as you reach each.
--
-- The places are Classic's (PoolSpots.lua) and the ones you've fished a pool at (Pools.lua), which
-- are all there is in Forever's new zones. They're where pools can appear, not where one is now: no
-- addon can see that from afar. Chosen on the Plan page, or /onecast route.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Routes = {}
ns.Routes = Routes

local SAME_SPOT = 0.012     -- a pool you found this close to a listed place (a share of the map) is that place
local MAP_RATIO = 1.5       -- a zone map is half as wide again as it's tall
local REACHED = 35          -- yards: near enough to see whether a pool is up
local REACHED_SHARE = 0.008 -- the same, as a share of the map, where the game gives no map size
local TASTYFISH = "School of Tastyfish" -- there only during the Extravaganza

local function Same(a, b)
	return (a and true or false) == (b and true or false)
end

local WRECKAGE, DEBRIS = "Floating Wreckage", "Floating Debris"
-- Catches in a pool before it's gone, on average: wreckage and elemental water two to four, schools two to six.
local CATCHES = { ["Floating Wreckage"] = 3, ["Patch of Elemental Water"] = 3 }
local CATCHES_A_SCHOOL = 4
-- For an hour on a route: how fast you get about (some of it swimming, some on foot or riding), and how
-- long a pool takes to come back. The rest soon appear elsewhere, but elemental water comes back where it
-- was, in one to three hours by players' reports (VMaNGOS's half an hour is much kinder).
local PACE = 7 -- yards a second
local RESPAWN, SLOW_RESPAWN = 180, { ["Patch of Elemental Water"] = 7200 }
function Routes.Slow(name)
	return SLOW_RESPAWN[name] ~= nil
end
local USUAL_YARDS = 4000 -- a zone map's height, where the game won't say
local UP_SHARE = 0.4     -- of the places you've found in a zone with no data, how many are up at a time
local ENOUGH_PLACES = 8  -- found there, before an hour of them is worth guessing at
local OWN_TRUNKS = 10     -- opened, before what trunks hold is taken from yours alone

local active -- the route being followed: { mapID, spots (in order), at (the next), seen = { [i] = true }, count }

-- The places ----------------------------------------------------------------------------------------

local function ContestOn()
	return ns.Extravaganza and ns.Extravaganza.Status and ns.Extravaganza.Status() == true
end

-- A part of a zone worth a short loop of its own, where the whole zone's is too long to swim:
-- { areaID (for its name in the game's language), English name, left, top, right, bottom }.
local AREAS = {
	[1434] = { 35, "Booty Bay", 0.25, 0.69, 0.32, 0.86 }, -- Stranglethorn Vale: the bay and the islands south of it
}

local function InArea(area, x, y)
	return x >= area[3] and x <= area[5] and y >= area[4] and y <= area[6]
end

-- The zone's smaller loop: its name, and whether it's the one chosen. Nil for a zone without one.
function Routes.Area(mapID)
	local area = AREAS[mapID]
	if not area then
		return nil, false
	end
	local name = C_Map.GetAreaInfo and C_Map.GetAreaInfo(area[1])
	return name or area[2], ns.db and ns.db.routeArea and ns.db.routeArea[mapID] or false
end

-- Wreckage is several kinds of pool by one name, each with its own trunk, so here a kind of pool is its
-- English name, and for wreckage the trunk after it: "Floating Wreckage/21228".
local function Split(kind)
	local name, trunk = kind:match("^(.-)/(%d+)$")
	if name then
		return name, tonumber(trunk)
	end
	return kind, kind == DEBRIS and ns.POOL_TRUNKS.D or nil
end
Routes.Split = Split

-- The kind a letter in the data stands for.
local function KindOf(letter)
	local name = ns.POOL_LETTERS[letter]
	return name == WRECKAGE and name .. "/" .. ns.POOL_TRUNKS[letter] or name
end

-- The trunk in wreckage you've found where none is listed: the zone's only kind, else the one you've
-- had from it there. Nil if there's no telling.
local function WreckTrunk(mapID)
	local only
	local listed = {}
	for letter in pairs(ns.POOLS_UP[mapID] or {}) do
		if ns.POOL_TRUNKS[letter] then
			listed[ns.POOL_TRUNKS[letter]] = true
		end
	end
	local seen = ns.db and ns.db.poolSeen and ns.db.poolSeen[mapID] and ns.db.poolSeen[mapID][WRECKAGE]
	for _, known in ipairs({ listed, seen or {} }) do
		for id in pairs(known) do
			if id ~= ns.POOL_TRUNKS.D and ns.TRUNK_LOOT[id] then
				if only and only ~= id then
					return nil
				end
				only = id
			end
		end
	end
	return only
end
Routes.WreckTrunk = WreckTrunk

-- Every place on a zone's map, or on the part of it you've chosen: { { x, y, pools = { [name] = true } }, ... }.
local function Places(mapID)
	local list = {}
	local contest = ContestOn()
	for _, spot in ipairs(ns.POOL_SPOTS and ns.POOL_SPOTS[mapID] or {}) do
		local pools = {}
		for letter in spot[3]:gmatch(".") do
			local name = ns.POOL_LETTERS[letter]
			if name == WRECKAGE then
				pools[KindOf(letter)] = true
			elseif name ~= TASTYFISH or contest then
				pools[name] = true
			end
		end
		if next(pools) then
			list[#list + 1] = { x = spot[1], y = spot[2], pools = pools }
		end
	end
	for _, pool in ipairs(ns.Pools.ForMap(mapID)) do
		local name = ns.Pools.English(pool.name)
		if name ~= TASTYFISH or contest then
			local near
			for _, spot in ipairs(list) do
				if math.abs(spot.x - pool.x) < SAME_SPOT and math.abs(spot.y - pool.y) < SAME_SPOT * MAP_RATIO then
					near = spot
					break
				end
			end
			local kind, listed = name, false
			if name == WRECKAGE then
				local trunk = WreckTrunk(mapID)
				kind = trunk and name .. "/" .. trunk or name
				for known in pairs(near and near.pools or {}) do
					listed = listed or Split(known) == name
				end
			end
			if near and not listed then
				near.pools[kind] = true
			elseif not near then
				list[#list + 1] = { x = pool.x, y = pool.y, pools = { [kind] = true } }
			end
		end
	end
	if select(2, Routes.Area(mapID)) then
		local within = {}
		for _, spot in ipairs(list) do
			if InArea(AREAS[mapID], spot.x, spot.y) then
				within[#within + 1] = spot
			end
		end
		return within
	end
	return list
end

-- The pools you've left out of routes, on every character: ns.db.routeSkip[kind] = true.
function Routes.Wanted(name)
	return not (ns.db and ns.db.routeSkip and ns.db.routeSkip[name])
end

local preview -- a loop shown without following it (the Plan page's Show on map), until the map shuts

local Changed -- below: redraws the map, and has the Plan page work its figures out again

local function SameSpots(a, b)
	for i = 1, math.max(#a, #b) do
		if not (a[i] and b[i]) or a[i].x ~= b[i].x or a[i].y ~= b[i].y then
			return false
		end
	end
	return true
end

-- The route on the map, made again for a new choice. One the choice doesn't touch (another zone's, say)
-- is left alone, with how far you've got.
local function Remake()
	if active and not SameSpots(active.spots, (Routes.For(active.mapID, active.trunks))) then
		Routes.Follow(active.mapID, false, active.trunks) -- the same zone, for the new choice
	end
	if preview then
		Routes.Preview(preview.mapID, preview.trunks)
	end
	Changed()
end

function Routes.SetWanted(name, on)
	ns.db.routeSkip = ns.db.routeSkip or {}
	ns.db.routeSkip[name] = not on or nil
	Remake()
end

-- The zone's smaller loop, or the whole of it.
function Routes.SetArea(mapID, on)
	ns.db.routeArea = ns.db.routeArea or {}
	ns.db.routeArea[mapID] = on and true or nil
	Remake()
end

-- The kinds of pool on a zone's map, the most places first: { { name (its kind), count }, ... }.
function Routes.Kinds(mapID)
	local counts, list = {}, {}
	for _, spot in ipairs(mapID and Places(mapID) or {}) do
		for name in pairs(spot.pools) do
			counts[name] = (counts[name] or 0) + 1
		end
	end
	for name, count in pairs(counts) do
		list[#list + 1] = { name = name, count = count }
	end
	table.sort(list, function(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		return a.name < b.name
	end)
	return list
end

-- The zone's pools with the best trunk, as Kinds lists them, and that trunk. Nil with none. The trunks'
-- item numbers go up with what's in them.
function Routes.TrunkKind(mapID)
	local best, trunk
	for _, kind in ipairs(Routes.Kinds(mapID)) do
		local _, id = Split(kind.name)
		if id and (not trunk or id > trunk) then
			best, trunk = kind, id
		end
	end
	return best, trunk
end

-- The order ------------------------------------------------------------------------------------------

local function Distance(a, b)
	local dx, dy = (a.x - b.x) * MAP_RATIO, a.y - b.y
	return math.sqrt(dx * dx + dy * dy)
end

-- The places as a short loop: from the first, always on to the nearest one left, then any two legs
-- that cross uncrossed, until no swap makes it shorter.
local function Order(places)
	local left, route = {}, {}
	for i, place in ipairs(places) do
		left[i] = place
	end
	local at = table.remove(left, 1)
	while at do
		route[#route + 1] = at
		local nearest, best
		for i, place in ipairs(left) do
			local d = Distance(at, place)
			if not best or d < best then
				nearest, best = i, d
			end
		end
		at = nearest and table.remove(left, nearest)
	end
	local n = #route
	local better = n > 3
	local passes = 0
	while better and passes < 30 do
		better, passes = false, passes + 1
		for i = 1, n - 2 do
			-- The last leg goes back to the start, and shares an end with the first.
			for j = i + 2, i == 1 and n - 1 or n do
				local a, b, c, d = route[i], route[i + 1], route[j], route[j % n + 1]
				if Distance(a, c) + Distance(b, d) < Distance(a, b) + Distance(c, d) - 1e-9 then
					local from, to = i + 1, j
					while from < to do
						route[from], route[to] = route[to], route[from]
						from, to = from + 1, to - 1
					end
					better = true
				end
			end
		end
	end
	return route
end
Routes.Order = Order -- for the tests

-- A zone map's height in yards, or nil if the game won't say.
local function MapYards(mapID)
	local _, height = nil, nil
	if C_Map.GetMapWorldSize then
		_, height = C_Map.GetMapWorldSize(mapID)
	end
	return type(height) == "number" and height > 0 and height or nil
end

-- The route for a zone: its places in order, its length in yards (nil if the game won't say how big the
-- map is) and as a share of the map's height. Past the pools you want, or with `trunks` only those with
-- the zone's best trunk. Each is kept until something it's made from changes.
local built, builtCount = {}, 0
function Routes.For(mapID, trunks)
	if not mapID then
		return {}
	end
	local best = trunks and (Routes.TrunkKind(mapID) or {}).name
	local key = { tostring(mapID), tostring(#ns.Pools.ForMap(mapID)), tostring(ContestOn()),
		tostring(select(2, Routes.Area(mapID))), tostring(trunks and best or ""), tostring(WreckTrunk(mapID)) }
	if not trunks then
		local skipped = {}
		for name in pairs(ns.db and ns.db.routeSkip or {}) do
			skipped[#skipped + 1] = name
		end
		table.sort(skipped)
		key[#key + 1] = table.concat(skipped, ",")
	end
	key = table.concat(key, ":")
	local route = built[key]
	if not route then
		local places = {}
		for _, place in ipairs(Places(mapID)) do
			for name in pairs(place.pools) do
				if trunks and name == best or not trunks and Routes.Wanted(name) then
					places[#places + 1] = place
					break
				end
			end
		end
		local spots, length = Order(places), 0
		for i, spot in ipairs(spots) do
			length = length + Distance(spot, spots[i % #spots + 1])
		end
		route = { spots = spots, length = length }
		if builtCount >= 60 then
			built, builtCount = {}, 0
		end
		built[key], builtCount = route, builtCount + 1
	end
	local yards = MapYards(mapID)
	return route.spots, yards and route.length * yards or nil, route.length
end

function Routes.TrunkName(id)
	local fish = ns.FISH_BY_ID[id]
	return ns.ItemName(id, fish and fish.name)
end

-- A place's pools on the route, by name: { { name, kind }, ... }.
local function PoolsAt(spot, trunks)
	local list = {}
	for kind in pairs(spot.pools) do
		local name, trunk = Split(kind)
		if trunks and trunk or not trunks and Routes.Wanted(kind) then
			list[#list + 1] = { ns.PoolName(name) .. (trunk and " (" .. Routes.TrunkName(trunk) .. ")" or ""), kind }
		end
	end
	table.sort(list, function(a, b)
		return a[1] < b[1]
	end)
	return list
end

-- The map ---------------------------------------------------------------------------------------------
-- The loop and its places on the world map, while its zone is on show.

local DOT, LINE = 9, 2.5 -- on screen, whatever the map's zoom
local overlay, watch

local function DotEnter(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(L["A pool can appear here"], 1, 0.82, 0)
	for _, pool in ipairs(PoolsAt(self.spot, self.trunks)) do
		local worth = ns.Plan and Routes.PoolWorth(pool[2], ns.Plan.Price, self.mapID)
		GameTooltip:AddDoubleLine(pool[1], worth and worth >= 1 and string.format(L["%s a catch"], ns.Stats.ShortGold(math.floor(worth + 0.5))) or " ",
			1, 1, 1, 1, 1, 1)
	end
	GameTooltip:Show()
end

local function NewDot()
	local dot = CreateFrame("Frame", nil, overlay)
	dot.edge = dot:CreateTexture(nil, "ARTWORK", nil, 1)
	dot.edge:SetAllPoints()
	dot.edge:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
	dot.edge:SetVertexColor(0, 0, 0, 0.9)
	dot.fill = dot:CreateTexture(nil, "ARTWORK", nil, 2)
	dot.fill:SetPoint("CENTER")
	dot.fill:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
	-- The mouse's movement only: a click still goes to the map under it.
	if dot.SetMouseMotionEnabled then
		dot:SetMouseMotionEnabled(true)
		dot:SetScript("OnEnter", DotEnter)
		dot:SetScript("OnLeave", GameTooltip_Hide)
	end
	return dot
end

-- OpenMap joins every zone into one map: the map underneath changes as its view moves, so places
-- are put on whichever map that is now.
local function Stitched()
	local api = OpenMapAPI
	return api and api.IsStitched and api.WorldFromMap and api.MapFromWorld and api.IsStitched() and api or nil
end

-- Above the map's own art (its explored areas are drawn well up the canvas) and OpenMap's.
local function OverlayLevel()
	local base = WorldMapFrame:GetCanvas():GetFrameLevel()
	local level = base + 2100
	local levels = WorldMapFrame.GetPinFrameLevelsManager and WorldMapFrame:GetPinFrameLevelsManager()
	if levels and levels.GetValidFrameLevel then
		local ok, valid = pcall(levels.GetValidFrameLevel, levels, "PIN_FRAME_LEVEL_AREA_POI")
		level = ok and type(valid) == "number" and valid or level
	end
	local api = Stitched()
	local art = api and api.ArtTopLevel and api.ArtTopLevel()
	if type(art) == "number" then
		level = math.max(level, art + 2)
	end
	return math.min(level, 9990)
end

-- Where each place is on the map on show, as shares of it; nil if the route isn't on that map.
local function Placed(route, shownMap)
	if not (route and shownMap) then
		return
	end
	if route.mapID == shownMap then
		return route.spots
	end
	local api = Stitched()
	if not api then
		return
	end
	local out = {}
	for i, spot in ipairs(route.spots) do
		local u, v = api.WorldFromMap(route.mapID, spot.x, spot.y)
		local x, y
		if u and v then
			x, y = api.MapFromWorld(shownMap, u, v)
		end
		if not (x and y) then
			return
		end
		out[i] = { x = x, y = y }
	end
	return out
end

local function Draw()
	if watch then
		watch:SetShown(active ~= nil or preview ~= nil)
	end
	if not overlay then
		return
	end
	local canvas = WorldMapFrame:GetCanvas()
	local mapID = WorldMapFrame:IsShown() and WorldMapFrame:GetMapID()
	-- The loop you asked to see comes before the one you're following.
	local route = preview
	local at = Placed(route, mapID)
	if not at then
		route = active
		at = Placed(route, mapID)
	end
	overlay:SetShown(at ~= nil)
	if not at then
		return
	end
	local level = OverlayLevel()
	if overlay:GetFrameLevel() ~= level and not InCombatLockdown() then
		overlay:SetFrameLevel(level)
	end
	local width, height = canvas:GetWidth(), canvas:GetHeight()
	local zoom = WorldMapFrame.GetCanvasScale and WorldMapFrame:GetCanvasScale() or 1
	zoom = type(zoom) == "number" and zoom > 0 and zoom or 1
	local spots = route.spots
	local n = #spots
	for i = 1, math.max(n, #overlay.dots) do
		local spot = spots[i]
		local dot, line = overlay.dots[i], overlay.lines[i]
		if spot and not dot then
			dot = NewDot()
			line = overlay:CreateLine(nil, "ARTWORK", nil, 0)
			overlay.dots[i], overlay.lines[i] = dot, line
		end
		dot:SetShown(spot ~= nil)
		line:SetShown(spot ~= nil and n > 1)
		if spot then
			local nextUp = i == route.at
			local size = (nextUp and DOT * 1.6 or DOT) / zoom
			dot.spot, dot.trunks, dot.mapID = spot, route.trunks, route.mapID
			dot:SetSize(size, size)
			dot.fill:SetSize(size * 0.7, size * 0.7)
			dot:ClearAllPoints()
			dot:SetPoint("CENTER", overlay, "TOPLEFT", at[i].x * width, -at[i].y * height)
			if nextUp then
				dot.fill:SetVertexColor(0.2, 1, 0.2)
			elseif route.seen[i] then
				dot.fill:SetVertexColor(0.5, 0.5, 0.5)
			else
				dot.fill:SetVertexColor(1, 0.82, 0)
			end
			local to = at[i % n + 1]
			line:SetThickness(LINE / zoom)
			line:SetColorTexture(0.35, 0.8, 1, route.seen[i] and 0.35 or 0.8)
			line:SetStartPoint("TOPLEFT", overlay, at[i].x * width, -at[i].y * height)
			line:SetEndPoint("TOPLEFT", overlay, to.x * width, -to.y * height)
		end
	end
end
Routes.Draw = Draw

local function MakeOverlay()
	if overlay or not (WorldMapFrame and WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas()) then
		return
	end
	local canvas = WorldMapFrame:GetCanvas()
	overlay = CreateFrame("Frame", nil, canvas)
	overlay:SetAllPoints()
	overlay:SetFrameLevel(OverlayLevel())
	overlay.dots, overlay.lines = {}, {}
	overlay:Hide()
	if WorldMapFrame.OnMapChanged then
		hooksecurefunc(WorldMapFrame, "OnMapChanged", Draw)
	end
	WorldMapFrame:HookScript("OnShow", Draw)
	-- Shut for good, not just for a moment as it changes size.
	WorldMapFrame:HookScript("OnHide", function()
		C_Timer.After(0, function()
			if not WorldMapFrame:IsShown() then
				preview = nil
				if watch and not active then
					watch:Hide()
				end
			end
		end)
	end)
	-- Zoomed, resized, or the art under it changed: the dots and lines keep their size on screen and
	-- stay on top. A frame of its own, so it also notices while the overlay is hidden, but kept
	-- hidden itself when no route is active or previewed.
	watch = CreateFrame("Frame", nil, canvas)
	watch:Hide()
	local sinceLevel = 0
	watch:SetScript("OnUpdate", function(self, elapsed)
		if not (active or preview) then
			self:Hide()
			return
		end
		local zoom = WorldMapFrame.GetCanvasScale and WorldMapFrame:GetCanvasScale()
		local width, mapID = canvas:GetWidth(), WorldMapFrame:GetMapID()
		local changed = zoom ~= self.zoom or width ~= self.width or mapID ~= self.mapID
		sinceLevel = sinceLevel + elapsed
		if changed or sinceLevel >= 0.2 then
			sinceLevel = 0
			local level = OverlayLevel()
			if changed or level ~= self.level or (overlay:GetFrameLevel() ~= level and not InCombatLockdown()) then
				self.zoom, self.width, self.level, self.mapID = zoom, width, level, mapID
				Draw()
			end
		end
	end)
end

-- A zone's loop on the map, without following it.
function Routes.Preview(mapID, trunks)
	-- The one you're following is drawn already, with how far you've got.
	preview = not (active and active.mapID == mapID and Same(active.trunks, trunks))
		and { mapID = mapID, trunks = trunks, spots = Routes.For(mapID, trunks), seen = {} } or nil
	MakeOverlay()
	Draw()
end

-- Following it -----------------------------------------------------------------------------------------

local mark -- the waypoint OneCast last set: { mapID, x, y }

-- The game's waypoint on the next place, quietly: the arrow is the message.
local function PointTo(mapID, spot)
	if not (C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates)
		or (C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(mapID)) then
		return false
	end
	if not pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, spot.x, spot.y)) then
		return false
	end
	mark = { mapID = mapID, x = spot.x, y = spot.y }
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
		pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
	end
	return true
end

-- The route's own waypoint off, but never one you've set yourself since.
local function ClearMark()
	local point = mark and C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
	if point and point.uiMapID == mark.mapID and point.position and C_Map.ClearUserWaypoint
		and math.abs(point.position.x - mark.x) < 0.001 and math.abs(point.position.y - mark.y) < 0.001 then
		pcall(C_Map.ClearUserWaypoint)
	end
	mark = nil
end

Changed = function()
	Draw()
	if ns.Plan and ns.Plan.Refresh then
		ns.Plan.Refresh()
	end
end

-- On to the next place not yet passed; once round, it starts again, as pools come back.
local function Advance()
	local n = #active.spots
	active.seen[active.at] = true
	for step = 1, n do
		local i = (active.at + step - 1) % n + 1
		if not active.seen[i] then
			active.at = i
			PointTo(active.mapID, active.spots[i])
			Changed()
			return
		end
	end
	active.seen = {}
	active.at = active.at % n + 1
	ns.Print(L["that's the whole pool route. Round again: pools come back."])
	PointTo(active.mapID, active.spots[active.at])
	Changed()
end

-- Where you are against the route: every place you come near counts as passed, in any order.
local ticker
local function Tick()
	if not active then
		return
	end
	local mapID, x, y = ns.Pools.ZonePosition()
	if mapID ~= active.mapID then
		return
	end
	local yards = MapYards(mapID)
	local near = yards and REACHED / yards or REACHED_SHARE
	local me, passed, others = { x = x, y = y }, false, false
	for i, spot in ipairs(active.spots) do
		if not active.seen[i] and Distance(me, spot) <= near then
			if i == active.at then
				passed = true
			else
				active.seen[i], others = true, true
			end
		end
	end
	if passed then
		Advance()
	elseif others then
		Draw() -- greyed as you pass
	end
end
Routes.Tick = Tick -- for the tests

-- The zone being followed, how many of its places are passed, and how many there are; or nil.
function Routes.Active()
	if not active then
		return nil
	end
	local passed = 0
	for _ in pairs(active.seen) do
		passed = passed + 1
	end
	return active.mapID, passed, #active.spots, active.trunks or false
end

function Routes.Stop(quiet)
	if not active then
		return
	end
	active = nil
	if ticker then
		ticker:Cancel()
		ticker = nil
	end
	ClearMark()
	if not quiet then
		ns.Print(L["pool route off."])
	end
	Changed()
end

-- Follow a zone's route, from its place nearest you. `open`: with the world map open on it.
function Routes.Follow(mapID, open, trunks)
	local spots, yards = Routes.For(mapID, trunks)
	if #spots == 0 then
		Routes.Stop(true)
		if trunks then
			ns.Print(L["no trunk pools are known here. Mithril Bound Trunks come from wreckage in Tanaris, Feralas, Azshara and Stranglethorn Vale."])
			return false
		end
		ns.Print(L["no pools to route here yet. Fish some, and OneCast remembers where they were."])
		return false
	end
	local fresh = not (active and active.mapID == mapID and Same(active.trunks, trunks))
	active = { mapID = mapID, trunks = trunks, spots = spots, at = 1, seen = {} }
	preview = nil
	local here, x, y = ns.Pools.ZonePosition()
	if here == mapID then
		local me, best = { x = x, y = y }, nil
		for i, spot in ipairs(spots) do
			local d = Distance(me, spot)
			if not best or d < best then
				active.at, best = i, d
			end
		end
	end
	MakeOverlay()
	PointTo(mapID, spots[active.at])
	ticker = ticker or C_Timer.NewTicker(1, Tick)
	if fresh then
		ns.Print(string.format(L["pool route on: %d places%s. They're where pools can appear, so some will be empty."], #spots,
			yards and string.format(L[", about %d yards round"], math.floor(yards / 100 + 0.5) * 100) or ""))
		ns.Print(L["/onecast route next skips a place, /onecast route stops."])
	end
	Changed()
	if open then
		ns.UI.ShowOnMap(mapID)
	end
	return true
end

-- /onecast route: the zone you're in, on or off; "next" skips a place, "trunks" passes only the pools with
-- the zone's best trunk.
function Routes.Command(word)
	if word == "next" then
		if active then
			Advance()
		else
			ns.Print(L["no pool route is on. /onecast route starts one here."])
		end
	elseif active and (active.trunks or word ~= "trunks") then
		Routes.Stop()
	else
		-- In the part with a loop of its own, that one; anywhere else, the whole zone's.
		local mapID, x, y = ns.Pools.ZonePosition()
		if AREAS[mapID] and x and y then
			Routes.SetArea(mapID, InArea(AREAS[mapID], x, y))
		end
		Routes.Follow(mapID, false, word == "trunks")
	end
end

-- What a pool is worth ------------------------------------------------------------------------------------

-- How many of a trunk this character has opened, and what was in them ({ [itemID] = { count, name } })
-- once that's enough to go by on its own.
function Routes.OwnTrunks(itemID)
	local record = OneCastCharDB and OneCastCharDB.containerLoot and OneCastCharDB.containerLoot[itemID]
	local opened = record and record.opened or 0
	return opened, opened >= OWN_TRUNKS and record.items or nil
end

-- What a trunk or crate holds on average: copper, or nil if there's no knowing. From the ones this
-- character has opened; for pools' trunks, Classic's odds make up the numbers until there are enough.
-- `price`: a function giving one item's price.
function Routes.ContainerWorth(itemID, price)
	local record = OneCastCharDB and OneCastCharDB.containerLoot and OneCastCharDB.containerLoot[itemID]
	local opened, total = record and record.opened or 0, 0
	if opened > 0 then
		for id, entry in pairs(record.items or {}) do
			total = total + (price(id) or 0) * (entry.count or 0)
		end
	end
	local odds = ns.TRUNK_LOOT[itemID]
	if odds and opened < OWN_TRUNKS then
		local usual = 0
		for _, entry in ipairs(odds) do
			usual = usual + (price(entry[1]) or 0) * entry[2]
		end
		return (total + usual * (OWN_TRUNKS - opened)) / OWN_TRUNKS
	end
	return opened > 0 and total / opened or nil
end

-- What a catch from a kind of pool is, as shares of it: { [itemID] = share }, with Luremaster's extra fish
-- on top. A trunk or rum that depends on the waters is the one it is there, or an even split of those it
-- could be. Nil if it isn't known.
local function Loot(kind, mapID)
	local name, trunk = Split(kind)
	local loot = ns.POOL_LOOT and ns.POOL_LOOT[name]
	if not loot then
		return nil
	end
	trunk = trunk or mapID and WreckTrunk(mapID)
	local shares, fish = {}, 1 + ns.Lure.ExtraFish()
	for _, entry in ipairs(loot) do
		local ids = entry.what == "trunk" and trunk and { trunk } or entry.ids or { entry[1] }
		for _, id in ipairs(ids) do
			shares[id] = (shares[id] or 0) + (entry.pct or entry[2]) / 100 / #ids * fish
		end
	end
	return shares
end

-- An average catch from a kind of pool, in copper. Nil for a pool whose loot isn't known. `price` gives a
-- trunk's worth as what's in it.
function Routes.PoolWorth(kind, price, mapID)
	local loot = Loot(kind, mapID)
	if not loot then
		return nil
	end
	local worth = 0
	for id, share in pairs(loot) do
		worth = worth + share * (price(id) or 0)
	end
	return worth
end

-- How many of a kind are up at a time among the `places` for it on the route, on average. `kinds`: how many
-- kinds share those places, for a zone with no data.
local function UpAt(mapID, kind, places, kinds)
	local up, all = nil, 0
	for letter, count in pairs(ns.POOLS_UP[mapID] or {}) do
		if KindOf(letter) == kind then
			up = (up or 0) + count
		end
	end
	if not up then
		return places * UP_SHARE / math.max(1, kinds)
	end
	for _, spot in ipairs(ns.POOL_SPOTS[mapID] or {}) do
		for letter in spot[3]:gmatch(".") do
			all = all + (KindOf(letter) == kind and 1 or 0)
		end
	end
	return up * (all > 0 and math.min(1, places / all) or 1) -- in part of a zone, its share of them
end

-- An hour round a zone's route with the pools you want, at `rate` catches an hour: { items = { [itemID] =
-- how many }, catches, pools (fished out) }. Nil with no route, or too few places found to say.
function Routes.Hour(mapID, rate)
	local spots, yards, length = Routes.For(mapID)
	if #spots == 0 or rate <= 0 or not ns.POOL_SPOTS[mapID] and #spots < ENOUGH_PLACES then
		return nil
	end
	local kinds, n = {}, 0
	for _, spot in ipairs(spots) do
		for kind in pairs(spot.pools) do
			if Routes.Wanted(kind) then
				n = n + (kinds[kind] and 0 or 1)
				kinds[kind] = (kinds[kind] or 0) + 1
			end
		end
	end
	local up = {}
	for kind, places in pairs(kinds) do
		if Loot(kind, mapID) then
			up[kind] = UpAt(mapID, kind, places, n)
		end
	end
	local travel = (yards or length * USUAL_YARDS) / PACE
	-- A lap takes as long as the way round and the pools that are up, and how many are up again depends on
	-- how long the lap took: a few goes settle it.
	local lap, found = RESPAWN, {}
	for _ = 1, 20 do
		local casting = 0
		for kind, count in pairs(up) do
			local name = Split(kind)
			found[kind] = count * math.min(1, lap / (SLOW_RESPAWN[name] or RESPAWN))
			casting = casting + found[kind] * (CATCHES[name] or CATCHES_A_SCHOOL) * 3600 / rate
		end
		lap = math.max(RESPAWN, (lap + travel + casting) / 2)
	end
	local hour = { items = {}, catches = 0, pools = 0 }
	for kind, count in pairs(found) do
		local pools = count * 3600 / lap
		local catches = pools * (CATCHES[Split(kind)] or CATCHES_A_SCHOOL)
		hour.pools, hour.catches = hour.pools + pools, hour.catches + catches
		for id, share in pairs(Loot(kind, mapID)) do
			hour.items[id] = (hour.items[id] or 0) + share * catches
		end
	end
	return hour
end

-- A zone's trunk pools, for the Plan page: { kind, trunk, places, up (how many at a time, on average),
-- wreck (what one is worth, fished out, in copper), yards, length }. Nil with none.
function Routes.Trunks(mapID, price)
	local kind, trunk = Routes.TrunkKind(mapID)
	if not kind then
		return nil
	end
	local spots, yards, length = Routes.For(mapID, true)
	return { kind = kind.name, trunk = trunk, places = #spots, up = UpAt(mapID, kind.name, #spots, 4), yards = yards, length = length,
		wreck = (CATCHES[Split(kind.name)] or CATCHES_A_SCHOOL) * (Routes.PoolWorth(kind.name, price) or 0) }
end
