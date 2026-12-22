-- OneCast's Fisherman's Journey. Ranks: the four Fishing ranks, where you stand,
-- and what's next: each rank's cap, whether you have it, how and where to learn it (with a
-- waypoint), what it needs, and where to fish while you're at it. The same for Cooking, on its own tab,
-- with the fish recipes that still give points. Gear: every fishing pole and
-- piece of fishing gear, its bonus and where it comes from.
--
-- From Forever's game data (wago.tools, 13 November 2026): the ranks are Classic's
-- (Apprentice 75, Journeyman 150, Expert 225, Artisan 300); Expert is learned from "Expert
-- Fishing - The Bass and You" (level 20, Fishing 125, 1 gold), sold in Stranglethorn Vale by Old
-- Man Heming <Fisherman> (Wowhead's Forever data); Artisan is Nat Pagle's quest "Nat Pagle,
-- Angler Extreme" in Dustwallow Marsh, for one each of four special fish. What Forever's data
-- doesn't hold (trainers and quests are the server's) is Classic's, from CMaNGOS's world
-- database: trainers teach Apprentice at level 5 for 1 silver and Journeyman at Fishing 50 for
-- 5 silver, with no level; Nat's quest needs level 35 and Fishing 225. The waypoints are
-- Classic's spots for Heming and Nat.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Journey = {}
ns.Journey = Journey

local EDGE, GAP, HEADER = 10, 8, 28 -- HEADER: a section header and the room under it
local LINE = 22                     -- a row
local TILE = 44
local RIGHT = 330                   -- the narrow column, as wide as a stats page
local TAN = { 0.72, 0.66, 0.55 }
local GOOD, BAD, GREY, GOLD, SOFT = "|cff20ff20", "|cffff5048", "|cff9d9d9d", "|cffffd100", "|cffb8a88c"

-- Nat Pagle's four fish, for Artisan.
local NAT_FISH = { 16970, 16968, 16967, 16969 }

Journey.RANKS = ns.Retranslate({
	{ key = "apprentice", name = L["Apprentice"], cap = 75, from = 1, icon = "Interface\\Icons\\Trade_Fishing",
		how = L["Any Fishing trainer teaches it, for 1 silver: in every capital city and many towns. They teach Bait and Tackle too."],
		needs = { level = 5, cost = 100 }, who = L["any Fishing trainer"], fishFrom = 1, fishTo = 74 },
	{ key = "journeyman", name = L["Journeyman"], cap = 150, from = 75, icon = "Interface\\Icons\\Trade_Fishing",
		how = L["Any Fishing trainer teaches it, for 5 silver, once you've reached Fishing 50."],
		needs = { skill = 50, cost = 500 }, who = L["any Fishing trainer"], fishFrom = 75, fishTo = 149 },
	{ key = "expert", name = L["Expert"], cap = 225, from = 150, item = 16083, icon = "Interface\\Icons\\INV_Misc_Book_09",
		how = L["Read Expert Fishing - The Bass and You: 1 gold from Old Man Heming <Fisherman> in Booty Bay, Stranglethorn Vale."],
		needs = { level = 20, skill = 125, cost = 10000 }, fishFrom = 150, fishTo = 224,
		where = { zone = "Stranglethorn Vale", x = 0.276, y = 0.774, label = L["Old Man Heming, Booty Bay"] } },
	{ key = "artisan", name = L["Artisan"], cap = 300, from = 225, icon = "Interface\\Icons\\INV_Misc_Fish_14",
		how = L["Nat Pagle's quest, Nat Pagle, Angler Extreme, on his island off Dustwallow Marsh. He only gives it from level 35, with Fishing 225: bring him one of each fish below."],
		needs = { level = 35, skill = 225 }, quest = L["Nat Pagle, Angler Extreme"], fishFrom = 225, fishTo = 425, natFish = true,
		where = { zone = "Dustwallow Marsh", x = 0.586, y = 0.602, label = L["Nat Pagle, Dustwallow Marsh"] } },
})

-- Cooking's ranks, for the Ranks view's Cooking side: fishing and cooking are levelled together.
-- What Forever's data holds (the Expert Cookbook: Cooking 125, no level, 1 gold) and what
-- Wowhead's Classic pages say (sold in Ashenvale and Desolace; Artisan is Dirge Quikcleave's
-- quest Clamlette Surprise in Tanaris, for 12 Giant Eggs, 10 Zesty Clam Meat and 20 Alterac
-- Swiss). Nothing else is claimed: no trainer's price, no level, no map spot, as neither says.
Journey.COOKING_RANKS = ns.Retranslate({
	{ key = "apprentice", name = L["Apprentice"], cap = 75, icon = "Interface\\Icons\\INV_Misc_Food_15", cooking = true,
		how = L["Any Cooking trainer teaches it: in every capital city and many towns."],
		needs = {}, who = L["any Cooking trainer"], cookFrom = 1, cookTo = 74 },
	{ key = "journeyman", name = L["Journeyman"], cap = 150, icon = "Interface\\Icons\\INV_Misc_Food_15", cooking = true,
		how = L["Any Cooking trainer teaches it, once you've reached Cooking 50."],
		needs = { skill = 50 }, who = L["any Cooking trainer"], cookFrom = 75, cookTo = 149 },
	{ key = "expert", name = L["Expert"], cap = 225, item = 16072, icon = "Interface\\Icons\\INV_Misc_Book_11", cooking = true,
		how = L["Read the Expert Cookbook: 1 gold from a vendor in Ashenvale or Desolace."],
		needs = { skill = 125, cost = 10000 }, who = L["a vendor in Ashenvale or Desolace"], cookFrom = 150, cookTo = 224 },
	{ key = "artisan", name = L["Artisan"], cap = 300, icon = "Interface\\Icons\\INV_Misc_Food_64", cooking = true,
		how = L["Dirge Quikcleave's quest, Clamlette Surprise, in Tanaris: bring him what's below."],
		needs = { skill = 225 }, who = L["Dirge Quikcleave, Tanaris"], quest = L["Clamlette Surprise"], cookFrom = 225, cookTo = 425, bring = { { 12207, 12, "Giant Egg" }, { 7974, 10, "Zesty Clam Meat" }, { 8932, 20, "Alterac Swiss" } } },
})

-- A zone's name in the client's language.
local function LocalZone(english)
	local id = ns.ZONE_AREA_IDS and ns.ZONE_AREA_IDS[english]
	local name = id and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
	return (name and name ~= "") and name or english
end

-- Your rank: the index into RANKS for your cap, 0 before you've learned Fishing.
function Journey.Current()
	if not ns.Stats then
		return 0, nil, nil
	end
	local rank, maxRank = ns.Stats.FishingSkill()
	if not (rank and maxRank) then
		return 0, rank, maxRank
	end
	local index = 0
	for i, r in ipairs(Journey.RANKS) do
		if maxRank >= r.cap then
			index = i
		end
	end
	return index, rank, maxRank
end

-- Where to fish at a rank: zones whose level falls in its range, easiest first.
local function ZonesFor(r)
	local list = {}
	for zone, needed in pairs(ns.ZONE_FISHING_SKILL or {}) do
		if needed >= r.fishFrom and needed <= r.fishTo then
			list[#list + 1] = { zone = zone, needed = needed }
		end
	end
	table.sort(list, function(a, b)
		if a.needed ~= b.needed then
			return a.needed < b.needed
		end
		return a.zone < b.zone
	end)
	return list
end

-- Fishing gear: poles first, then what you wear. `from` is where it comes from: Forever's own
-- where Wowhead's Forever data has it (marked forever), else Classic's from CMaNGOS's world
-- database (vendors, quest rewards and loot). The bonus is read from the game's own tooltip, so
-- it's Forever's.
Journey.GEAR = ns.Retranslate({
	{ id = 6256, name = "Fishing Pole", short = L["Fishing vendors everywhere"], kind = "Pole", from = L["Sold by fishing vendors all over Azeroth."], forever = true },
	{ id = 6365, name = "Strong Fishing Pole", short = L["Fishing vendors, Booty Bay"], kind = "Pole", from = L["Sold by some fishing vendors, among them Old Man Heming in Booty Bay."], forever = true },
	{ id = 12225, name = "Blump Family Fishing Pole", short = L["Alliance quest, Darkshore"], faction = "Alliance", kind = "Pole", from = L["Reward from The Family and the Fishing Pole, an Alliance quest in Darkshore (level 10)."],
		where = { map = 1439, x = 0.360, y = 0.448, label = L["Gubber Blump, Auberdine"] }, source = { "quest", 1141, L["The Family and the Fishing Pole"] } },
	{ id = 6367, name = "Big Iron Fishing Pole", short = L["Shellfish Traps"], kind = "Pole", from = L["Found in Shellfish Traps under the water, now and then."] },
	{ id = 19022, name = "Nat Pagle's Extreme Angler FC-5000", short = L["Horde quest, The Hinterlands"], faction = "Horde", kind = "Pole", from = L["Reward from Snapjaws, Mon!, a Horde quest in The Hinterlands (level 44)."],
		where = { map = 1425, x = 0.802, y = 0.814, label = L["Katoom the Angler, Revantusk Village"] }, source = { "quest", 7815, "Snapjaws, Mon!" } },
	{ id = 19970, name = "Arcanite Fishing Pole", short = L["Extravaganza: first 250 winners"], kind = "Pole", from = L["The Fishing Extravaganza's prize: the first 250 on your ruleset to bring Riggle Bassbait 40 Speckled Tastyfish each get it, with an Extravagant Extravaganza Coin and the Master Angler! title for a week."],
		where = { map = 1434, x = 0.274, y = 0.768, label = L["Riggle Bassbait, Booty Bay"] }, source = { "quest", 8193, "Master Angler" } },
	{ id = 285094, name = "Ravaged Fishing Pole", short = L["Lord Angler, Dustwallow Marsh"], kind = "Pole", from = L["New in Forever: dropped by Lord Angler, a rare level 44 by the shipwreck in Dustwallow Marsh's bay (about 1 kill in 4)."], forever = true,
		where = { map = 1445, x = 0.560, y = 0.618, label = L["Lord Angler (rare), Dustwallow Marsh"] }, source = { "npc", 14236, "Lord Angler" } },
	{ id = 276203, name = "Primitive Fishing Pole", short = L["Vendor, Riverglades"], kind = "Pole", from = L["New in Forever: sold in Riverglades."], forever = true, ifBonus = true },
	{ id = 276272, name = "Master Angler's Fishing Hat", short = L["Extravaganza coin, from Jang"], kind = "Head", from = L["New in Forever: Jang in Booty Bay trades it for an Extravagant Extravaganza Coin, the Fishing Extravaganza winners' prize."], forever = true,
		where = { map = 1434, x = 0.274, y = 0.768, label = L["Jang, Booty Bay"] }, source = { "npc", 15078, "Jang" } },
	-- No Fishing of its own, but its Use puts a +25 lure on your pole as often as you like (Lure.lua).
	{ id = 259846, name = "Wide-Brimmed Fishing Hat", short = L["Source not known yet"], kind = "Head", lure = 25, from = L["New in Forever: while you wear it, its Use puts a +25 lure on your pole as often as you like, and the tackle box can apply it. Where it comes from isn't known yet."], forever = true },
	{ id = 244229, name = "Angler's Mantle", short = L["Source not known yet"], kind = "Shoulder", from = L["New in Forever: where it comes from isn't known yet."], forever = true, ifBonus = true },
	{ id = 19972, name = "Lucky Fishing Hat", short = L["Extravaganza: Keefer's Angelfish"], kind = "Head", from = L["Fishing Extravaganza: hand a Keefer's Angelfish to Fishbot 5000 in Booty Bay."],
		where = { map = 1434, x = 0.274, y = 0.768, label = L["Fishbot 5000, Booty Bay"] }, source = { "quest", 8221, "Rare Fish - Keefer's Angelfish" } },
	{ id = 19969, name = "Nat Pagle's Extreme Anglin' Boots", short = L["Extravaganza: Brownell's Racer"], kind = "Feet", from = L["Fishing Extravaganza: hand a Brownell's Blue Striped Racer to Fishbot 5000 in Booty Bay."],
		where = { map = 1434, x = 0.274, y = 0.768, label = L["Fishbot 5000, Booty Bay"] }, source = { "quest", 8225, "Rare Fish - Brownell's Blue Striped Racer" } },
	{ id = 19971, name = "High Test Eternium Fishing Line", short = L["Extravaganza: Dezian Queenfish"], kind = "Line", bonus = 5, from = L["Fishing Extravaganza: hand a Dezian Queenfish to Fishbot 5000 in Booty Bay. Used on your pole, it gives the pole +5 Fishing for good."],
		where = { map = 1434, x = 0.274, y = 0.768, label = L["Fishbot 5000, Booty Bay"] }, source = { "quest", 8224, "Rare Fish - Dezian Queenfish" } },
	{ id = 273495, name = "Enchant Gloves - Fishing", short = L["Enchanters (Enchanting 145)"], kind = "Hands", bonus = 2, enchant = true, from = L["The +2 Fishing enchant for your gloves: an enchanter with Formula: Enchant Gloves - Fishing (Enchanting 145) can put it on."], forever = true,
		-- Wowhead's page for the enchant itself: the item of the same name is only on the test realm.
		page = { "spell", 13620 }, source = { "item", 11152, "Formula: Enchant Gloves - Fishing" } },
})
-- where: { map = uiMapID, x, y, label }, the spot to go to for it; source: { "quest", "npc" or
-- "item", ID, name }, the Wowhead page for where it comes from; page: its own, where that isn't the item's.
-- ifBonus: Forever's new items whose Fishing bonus its data doesn't say. They show once the
-- game's tooltip for them has one, so a cosmetic hat or mantle never joins the list.
-- bonus: the Fishing bonus where the tooltip doesn't give it as "+N" (the fishing line's).
-- enchant: it goes on what you wear, so it adds to it rather than taking its place. lure: the lure its Use puts on.
-- name: until the game has the item (one you've never had isn't loaded until it's asked for).

-- Who sells the vendor poles: CMaNGOS's Classic vendors, at their spots in Wowhead's Forever data
-- (16 November 2026). [item] = { { npc, name, side (A, H or B), uiMapID, x, y }, ... }.
Journey.VENDORS = {
	[6256] = {
		{ 66, "Tharynn Bouden", "A", 1429, 0.418, 0.670 },
		{ 777, "Amy Davenport", "A", 1433, 0.238, 0.476 },
		{ 843, "Gina MacGregor", "A", 1436, 0.574, 0.540 },
		{ 989, "Banalash", "H", 1435, 0.444, 0.570 },
		{ 1148, "Nerrist", "H", 1434, 0.326, 0.292 },
		{ 1286, "Edna Mullby", "A", 1453, 0.580, 0.606 },
		{ 1465, "Drac Roughcut", "A", 1432, 0.354, 0.488 },
		{ 1678, "Vernon Hale", "A", 1433, 0.222, 0.476 },
		{ 1684, "Khara Deepwater", "A", 1432, 0.394, 0.392 },
		{ 2383, "Lindea Rabonne", "A", 1424, 0.500, 0.624 },
		{ 2626, "Old Man Heming", "B", 1434, 0.274, 0.770 },
		{ 2810, "Hammon Karwn", "A", 1417, 0.464, 0.474 },
		{ 2821, "Keena", "H", 1417, 0.740, 0.324 },
		{ 3029, "Sewa Mistrunner", "H", 1456, 0.552, 0.480 },
		{ 3178, "Stuart Fleming", "A", 1437, 0.080, 0.582 },
		{ 3333, "Shankys", "H", 1454, 0.694, 0.290 },
		{ 3367, "Felika", "H", 1454, 0.526, 0.576 },
		{ 3482, "Tari'qa", "H", 1413, 0.516, 0.300 },
		{ 3497, "Kilxx", "B", 1413, 0.628, 0.382 },
		{ 3499, "Ranik", "B", 1413, 0.618, 0.386 },
		{ 3550, "Martine Tramblay", "H", 1420, 0.658, 0.594 },
		{ 3556, "Andrew Hilbert", "H", 1421, 0.430, 0.404 },
		{ 3572, "Zizzek", "B", 1413, 0.620, 0.390 },
		{ 3779, "Syurana", "A", 1452, 0.514, 0.298 },
		{ 3954, "Dalria", "A", 1440, 0.350, 0.520 },
		{ 3955, "Shandrina", "A", 1440, 0.494, 0.670 },
		{ 4222, "Voloren", "A", 1457, 0.464, 0.560 },
		{ 4229, "Mythrin'dir", "A", 1457, 0.610, 0.174 },
		{ 4561, "Daniel Bartlett", "H", 1458, 0.640, 0.388 },
		{ 4574, "Lizbeth Cromwell", "H", 1458, 0.810, 0.292 },
		{ 4775, "Felicia Doan", "H", 1458, 0.638, 0.492 },
		{ 4897, "Helenia Olden", "A", 1445, 0.664, 0.514 },
		{ 5162, "Tansy Puddlefizz", "A", 1455, 0.478, 0.064 },
		{ 5163, "Burbik Gearspanner", "A", 1455, 0.464, 0.272 },
		{ 5494, "Catherine Leland", "A", 1453, 0.454, 0.576 },
		{ 5817, "Shimra", "H", 1454, 0.478, 0.806 },
		{ 5940, "Harn Longcast", "H", 1412, 0.466, 0.592 },
		{ 5942, "Zansoa", "H", 1411, 0.560, 0.734 },
		{ 6301, "Gorbold Steelhand", "A", 1439, 0.380, 0.412 },
		{ 7945, "Savanne", "A", 1444, 0.310, 0.460 },
		{ 7947, "Vivianna", "A", 1444, 0.312, 0.434 },
		{ 8145, "Sheendra Tallgrass", "H", 1444, 0.744, 0.428 },
		{ 8363, "Shadi Mistrunner", "H", 1456, 0.404, 0.634 },
		{ 8508, "Gretta Ganter", "A", 1426, 0.314, 0.446 },
		{ 8934, "Christopher Hewen", "A", 1436, 0.522, 0.528 },
		{ 10118, "Nessa Shadowsong", "A", 1438, 0.562, 0.924 },
		{ 10216, "Gubber Blump", "A", 1439, 0.360, 0.448 },
		{ 11189, "Qia", "B", 1452, 0.612, 0.372 },
		{ 12022, "Lorelae Wintersong", "B", 1450, 0.484, 0.402 },
		{ 12028, "Lah'Mawhani", "H", 1443, 0.230, 0.716 },
		{ 12031, "Mai'Lahii", "H", 1443, 0.226, 0.720 },
		{ 12043, "Kulwia", "H", 1442, 0.454, 0.594 },
		{ 12245, "Vendor-Tron 1000", "B", 1443, 0.602, 0.382 },
		{ 12941, "Jase Farlane", "B", 1423, 0.804, 0.576 },
		{ 12957, "Blimo Gadgetspring", "B", 1447, 0.452, 0.908 },
		{ 12958, "Gigget Zipcoil", "B", 1425, 0.344, 0.384 },
		{ 12962, "Wik'Tar", "H", 1440, 0.118, 0.340 },
		{ 14740, "Katoom the Angler", "H", 1425, 0.802, 0.814 },
		{ 15179, "Mishta", "B", 1451, 0.498, 0.364 },
	},
	[6365] = {
		{ 1678, "Vernon Hale", "A", 1433, 0.222, 0.476 },
		{ 1684, "Khara Deepwater", "A", 1432, 0.394, 0.392 },
		{ 2383, "Lindea Rabonne", "A", 1424, 0.500, 0.624 },
		{ 2626, "Old Man Heming", "B", 1434, 0.274, 0.770 },
		{ 3029, "Sewa Mistrunner", "H", 1456, 0.552, 0.480 },
		{ 3178, "Stuart Fleming", "A", 1437, 0.080, 0.582 },
		{ 3333, "Shankys", "H", 1454, 0.694, 0.290 },
		{ 3497, "Kilxx", "B", 1413, 0.628, 0.382 },
		{ 3550, "Martine Tramblay", "H", 1420, 0.658, 0.594 },
		{ 3572, "Zizzek", "B", 1413, 0.620, 0.390 },
		{ 4222, "Voloren", "A", 1457, 0.464, 0.560 },
		{ 4574, "Lizbeth Cromwell", "H", 1458, 0.810, 0.292 },
		{ 5162, "Tansy Puddlefizz", "A", 1455, 0.478, 0.064 },
		{ 5494, "Catherine Leland", "A", 1453, 0.454, 0.576 },
		{ 5940, "Harn Longcast", "H", 1412, 0.466, 0.592 },
		{ 5942, "Zansoa", "H", 1411, 0.560, 0.734 },
		{ 7945, "Savanne", "A", 1444, 0.310, 0.460 },
		{ 8508, "Gretta Ganter", "A", 1426, 0.314, 0.446 },
		{ 10118, "Nessa Shadowsong", "A", 1438, 0.562, 0.924 },
		{ 12031, "Mai'Lahii", "H", 1443, 0.226, 0.720 },
		{ 12962, "Wik'Tar", "H", 1440, 0.118, 0.340 },
		{ 14740, "Katoom the Angler", "H", 1425, 0.802, 0.814 },
	},
}

-- Your position on its continent, for the nearest vendor. Nil where the game won't say.
local function PlayerWorld()
	local here = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
	local pos = here and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(here, "player")
	if not (pos and C_Map.GetWorldPosFromMapPos) then
		return nil
	end
	local ok, continent, world = pcall(C_Map.GetWorldPosFromMapPos, here, pos)
	if ok and continent and world then
		return continent, world
	end
end

local function Distance(continent, world, mapID, x, y)
	if not (continent and CreateVector2D) then
		return math.huge
	end
	local ok, c, w = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
	if not (ok and c == continent and w) then
		return math.huge
	end
	local dx, dy = w.x - world.x, w.y - world.y
	return dx * dx + dy * dy
end

-- Where to go for a piece of gear: its one spot, or for the vendor poles the nearest vendor
-- on your side (the first listed when the game can't say where you are). Nil if neither.
function Journey.GearSpot(g)
	if g.where then
		return g.where
	end
	local list = Journey.VENDORS[g.id]
	if not list then
		return nil
	end
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	local mine = faction == "Horde" and "H" or faction == "Alliance" and "A" or nil
	local continent, world = PlayerWorld()
	local best, bestDistance
	for _, v in ipairs(list) do
		if not mine or v[3] == "B" or v[3] == mine then
			local d = Distance(continent, world, v[4], v[5], v[6])
			if not best or d < bestDistance then
				best, bestDistance = v, d
			end
		end
	end
	if best then
		local info = C_Map.GetMapInfo and C_Map.GetMapInfo(best[4])
		return { map = best[4], x = best[5], y = best[6], nearest = true,
			label = best[2] .. (info and info.name and (", " .. info.name) or "") }
	end
end

local function ShowGearSpot(spot)
	if spot and ns.UI and ns.UI.ShowOnMap then
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		ns.UI.ShowOnMap(spot.map, spot.x, spot.y, spot.label)
	end
end

-- A piece of gear's tooltip and chat link are its item's. The enchant has neither: the item of the same name
-- is the test realm's, and says "PTR Only".
local function GearTip(tooltip, g)
	if g.enchant then
		tooltip:SetText(ns.ItemName(g.id, g.name))
	else
		tooltip:SetItemByID(g.id)
	end
end

local function GearLink(g)
	return not g.enchant and select(2, C_Item.GetItemInfo(g.id)) or nil
end

-- A gear card's menu: the map, its Wowhead page and its source's, and a chat link.
local function GearMenu(g)
	local name = ns.ItemName(g.id, g.name)
	local entries = {}
	local spot = Journey.GearSpot(g)
	if spot then
		entries[#entries + 1] = { L["Show on map: "] .. spot.label, function() ShowGearSpot(spot) end }
	end
	entries[#entries + 1] = { "Wowhead: " .. name, function()
		ns.UI.ShowWowhead(g.page and g.page[1] or "item", g.page and g.page[2] or g.id, name)
	end }
	if g.source then
		entries[#entries + 1] = { "Wowhead: " .. g.source[3], function()
			ns.UI.ShowWowhead(g.source[1], g.source[2], g.source[3])
		end }
	end
	local link = GearLink(g)
	if link and ns.InsertChatLink then
		entries[#entries + 1] = { L["Link in chat"], function() ns.InsertChatLink(link) end }
	end
	ns.UI.ShowMenu(name, entries)
end

local frame

-- The page's rows ------------------------------------------------------------------------------

local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t"

local function Header(parent, y, text)
	local header = ns.UI.SectionHeader(parent, y)
	header.text:SetText(text or "")
	header.sub = ns.UI.Text(header)
	header.sub:SetPoint("RIGHT", -10, 0)
	header.sub:SetTextColor(TAN[1], TAN[2], TAN[3])
	return header
end

-- What a row does under the mouse: `tip(tooltip)` fills its tooltip, `click` and `right` are its clicks.
local function Mouse(row)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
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
		local action = button == "RightButton" and self.right or button ~= "RightButton" and self.click
		if action then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			action()
		end
	end)
end

-- A row of the wide column: an icon if it has one, a label, and its answer at the right.
local function Row(parent)
	local UI = ns.UI
	local row = UI.Card(parent, "Button")
	row:SetHeight(LINE)
	row.icon = UI.Icon(row, 18)
	row.icon:SetPoint("LEFT", 6, 0)
	row.value = UI.Text(row)
	row.value:SetPoint("RIGHT", -10, 0)
	row.value:SetJustifyH("RIGHT")
	row.value:SetWordWrap(false)
	row.label = UI.Text(row)
	row.label:SetWordWrap(false)
	row.padMore = true
	Mouse(row)
	return row
end

-- Lays out the wide column: sections and rows, one under the other, reusing what's there.
local function Layout(f)
	local column = f.left
	local lay = { y = GAP + HEADER + TILE + GAP, rows = 0, headers = 0, shade = 0 }
	function lay.Section(text, sub)
		lay.headers, lay.shade = lay.headers + 1, 0
		if lay.headers > 1 then
			lay.y = lay.y + GAP
		end
		local header = f.headers[lay.headers]
		if not header then
			header = Header(column, 0)
			f.headers[lay.headers] = header
		end
		header:ClearAllPoints()
		header:SetPoint("TOPLEFT", EDGE, -lay.y)
		header:SetPoint("TOPRIGHT", -EDGE, -lay.y)
		header.text:SetText(text)
		header.sub:SetText(sub or "")
		header:Show()
		lay.y = lay.y + HEADER
	end
	function lay.Row(label, value, tip, icon)
		lay.rows, lay.shade = lay.rows + 1, lay.shade + 1
		local row = f.rows[lay.rows]
		if not row then
			row = Row(column)
			f.rows[lay.rows] = row
		end
		row:SetIndex(lay.shade)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", EDGE, -lay.y)
		row:SetPoint("TOPRIGHT", -EDGE, -lay.y)
		row.icon:SetShown(icon ~= nil)
		if icon then
			row.icon:SetTexture(icon)
			row.icon:SetDesaturated(false)
		end
		row.label:ClearAllPoints()
		row.label:SetPoint("LEFT", icon and 30 or 10, 0)
		row.label:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
		row.label:SetText(label)
		row.label:SetTextColor(1, 0.82, 0)
		row.value:SetText(value or "")
		row.tip, row.click, row.right = tip, nil, nil
		row:Show()
		lay.y = lay.y + LINE
		return row
	end
	function lay.Done()
		for i = lay.rows + 1, #f.rows do
			f.rows[i]:Hide()
		end
		for i = lay.headers + 1, #f.headers do
			f.headers[i]:Hide()
		end
	end
	return lay
end

local function Words(title, text)
	return function(tooltip)
		tooltip:SetText(title, 1, 0.82, 0)
		tooltip:AddLine(text, 1, 1, 1, true)
	end
end

-- What a rank asks for ----------------------------------------------------------------------------

local function RankName(r)
	return L[r.name] .. (r.cooking and L[" Cooking"] or L[" Fishing"])
end

-- One thing a rank asks for: what it is with a tick when you have it, or in red with what you have.
local function Need(value, met, short)
	return met and value .. " " .. TICK or BAD .. value .. "|r" .. SOFT .. "  " .. short .. "|r"
end

-- What a rank takes: { label, needed, have, met, text }, and whether you have all of it.
local function Needs(r, rank)
	local list, ready = {}, true
	local function Add(label, needed, have, text, haveText)
		local met = have >= needed
		ready = ready and met
		list[#list + 1] = { label = label, text = Need(text or needed, met, string.format(L["you have %s"], haveText or have)) }
	end
	local needs = r.needs
	if needs.level then
		Add(L["Level"], needs.level, UnitLevel("player") or 0)
	end
	if needs.skill then
		Add(r.cooking and L["Cooking"] or L["Fishing"], needs.skill, rank or 0)
	end
	local book = r.item and ns.ItemCount(r.item) > 0
	if needs.cost and not book then
		local money = GetMoney and GetMoney() or needs.cost
		Add(L["Cost"], needs.cost, money, ns.Cooking.Money(needs.cost), ns.Cooking.Money(money))
	end
	return list, ready, book
end

local function ShowSpot(where)
	local mapID = ns.Book and ns.Book.ZoneMapID and ns.Book.ZoneMapID(LocalZone(where.zone))
	ns.UI.ShowOnMap(mapID, where.x, where.y, where.label)
end

-- The items a rank's quest takes: { id, count, name, zone (where Nat's fish bite) }.
local function QuestItems(r)
	local list = {}
	for _, id in ipairs(r.natFish and NAT_FISH or {}) do
		local fish = ns.FISH_BY_ID and ns.FISH_BY_ID[id]
		list[#list + 1] = { id = id, count = 1, name = fish and fish.name, zone = fish and fish.zones and fish.zones[1], fish = true }
	end
	for _, b in ipairs(r.bring or {}) do
		list[#list + 1] = { id = b[1], count = b[2], name = b[3] }
	end
	return list
end

-- The next rank: what it asks for, a row each and ticked when you have it, and where to go.
local function PaintNext(lay, r, rank)
	local needs, ready, book = Needs(r, rank)
	local items = QuestItems(r)
	for _, item in ipairs(items) do
		ready = ready and ns.ItemCount(item.id) >= item.count
	end
	lay.Section(string.format(L["Next: %s"], RankName(r)), string.format(L["up to %d"], r.cap)
		.. "  \194\183  " .. (ready and GOOD .. L["ready to learn"] .. "|r" or L["not ready yet"]))
	for _, need in ipairs(needs) do
		lay.Row(need.label, need.text)
	end
	local story = Words(RankName(r), r.how)
	if r.item then
		local row = lay.Row(L["Read"], ns.ItemName(r.item, r.key == "expert" and (r.cooking and "Expert Cookbook"
			or "Expert Fishing - The Bass and You") or nil) .. (book and " " .. TICK .. SOFT .. "  " .. L["in your bags"] .. "|r" or ""),
			function(tooltip)
				tooltip:SetItemByID(r.item)
				tooltip:AddLine(L["Right-click: Wowhead link"], 0.6, 0.8, 1)
			end)
		row.right = function()
			ns.UI.ShowWowhead("item", r.item)
		end
	elseif r.quest then
		lay.Row(L["Quest"], r.quest, story)
	end
	local where = r.where
	local from = lay.Row(r.item and L["Sold by"] or L["Learn from"], where and where.label or r.who or "", function(tooltip)
		story(tooltip)
		if where then
			tooltip:AddLine(L["Opens the map there with a waypoint. Classic's spot: Forever may differ a little."], 0.6, 0.8, 1, true)
		end
	end)
	from.click = where and function()
		ShowSpot(where)
	end or nil
	for _, item in ipairs(items) do
		local have = ns.ItemCount(item.id)
		local enough = have >= item.count
		local caught = item.fish and ns.Collection and ns.Collection.HasCaught(item.id)
		local value
		if item.fish then
			value = (enough and GOOD .. L["in your bags"] .. "|r" or SOFT .. (item.zone or "") .. "|r") .. ((enough or caught) and " " .. TICK or "")
		else
			value = (enough and "" or BAD) .. string.format(L["%d of %d"], math.min(have, item.count), item.count) .. (enough and " " .. TICK or "|r")
		end
		local row = lay.Row(ns.ItemName(item.id, item.name), value, function(tooltip)
			tooltip:SetItemByID(item.id)
			if item.fish then
				tooltip:AddLine(" ")
				tooltip:AddLine(enough and L["You have one for Nat."] or caught and L["Caught before, but Nat wants one in your bags."]
					or L["Not caught yet"], 1, 1, 1, true)
				tooltip:AddLine(L["Click: see its page"], 0.6, 0.8, 1)
			end
			tooltip:AddLine(L["Right-click: Wowhead link"], 0.6, 0.8, 1)
		end, C_Item.GetItemIconByID(item.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
		row.icon:SetDesaturated(not (enough or caught))
		row.label:SetTextColor(1, 1, 1)
		row.click = item.fish and function()
			ns.Book.Show()
			ns.Book.ShowFish(item.id)
		end or nil
		row.right = function()
			ns.UI.ShowWowhead("item", item.id)
		end
	end
	if where then
		local map = frame.map
		map:ClearAllPoints()
		map:SetPoint("TOPRIGHT", -EDGE, -lay.y - 5)
		map.where = where
		map:Show()
		lay.y = lay.y + 28
	end
end

-- The ranks, a row each: how each is learned is on hover.
local function PaintRanks(lay, ranks, current)
	lay.Section(L["Ranks"], string.format(L["%d of %d learned"], current, #ranks))
	for i, r in ipairs(ranks) do
		local state = i <= current and L["learned"] .. " " .. TICK or i == current + 1 and GOLD .. L["next"] .. "|r" or GREY .. L["later"] .. "|r"
		local row = lay.Row(L[r.name] .. SOFT .. "  " .. string.format(L["up to %d"], r.cap) .. "|r", state, function(tooltip)
			tooltip:SetText(RankName(r), 1, 0.82, 0)
			tooltip:AddLine(r.how, 1, 1, 1, true)
			for _, item in ipairs(QuestItems(r)) do
				tooltip:AddDoubleLine(ns.ItemName(item.id, item.name), item.zone or tostring(item.count), 1, 1, 1, TAN[1], TAN[2], TAN[3])
			end
			if r.where then
				tooltip:AddLine(L["Click: show on the map, with a waypoint"], 0.6, 0.8, 1, true)
			end
		end)
		row.click = r.where and function()
			ShowSpot(r.where)
		end or nil
	end
end

-- Luremaster, the Legacy system's fishing perk. Tier 3 of the Professions tree, 2 ranks: 25% then 50%
-- chance of an extra fish while a lure is on (Lure.Luremaster).
local function PaintPerks(lay)
	if not (ns.Lure and ns.Lure.Luremaster) then
		return
	end
	local chance = ns.Lure.Luremaster()
	local most = ns.Lure.LUREMASTER_MAX
	local life = OneCastCharDB and OneCastCharDB.lifetime and OneCastCharDB.lifetime.luremaster
	local extra = life and life.extra or 0
	lay.Section(L["Perks"], L["Legacy, Professions tree"])
	local row = lay.Row(L["Luremaster"] .. SOFT .. "  " .. string.format(L["%d%% chance of an extra fish while lured"], chance or most) .. "|r",
		not chance and GREY .. L["not learned"] .. "|r" or string.format(L["%d of %d"], chance >= most and 2 or 1, 2) .. (chance >= most and " " .. TICK or ""),
		function(tooltip)
			tooltip:SetSpellByID(select(2, ns.Lure.Luremaster()) or ns.Lure.LUREMASTER)
			tooltip:AddLine(" ")
			if not chance then
				tooltip:AddLine(string.format(L["Learn it in the Legacy system's Professions tree (tier 3): while a lure is on, a %d%% chance of an extra fish at rank 1, %d%% at rank 2."],
					most / 2, most), 1, 1, 1, true)
			elseif chance < most then
				tooltip:AddLine(string.format(L["Rank 2 makes it %d%%."], most), 1, 1, 1, true)
			end
			if extra > 0 then
				tooltip:AddLine(string.format(L["It's given you %d extra fish so far."], extra), 1, 1, 1, true)
			end
		end, C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(ns.Lure.LUREMASTER) or "Interface\\Icons\\INV_Misc_Orb_03")
	row.icon:SetDesaturated(not chance)
end

-- The narrow column ------------------------------------------------------------------------------

local function ListRow(list, i, y)
	local UI = ns.UI
	local row = CreateFrame("Button", nil, list)
	row:SetHeight(LINE)
	row:SetPoint("TOPLEFT", EDGE, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y) -- clear of the scroll bar
	UI.RowBackground(row, i)
	row.padMore = true
	Mouse(row)
	row.value = UI.Text(row)
	row.value:SetPoint("RIGHT", -8, 0)
	row.value:SetJustifyH("RIGHT")
	row.name = UI.Text(row)
	row.name:SetPoint("LEFT", 22, 0)
	row.name:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
	row.name:SetWordWrap(false)
	row.dot = row:CreateTexture(nil, "OVERLAY")
	row.dot:SetTexture("Interface\\COMMON\\Indicator-Green")
	row.dot:SetSize(14, 14)
	row.dot:SetPoint("LEFT", 4, 0)
	row.icon = UI.Icon(row, 16)
	row.icon:SetPoint("LEFT", 3, 0)
	return row
end

local COOK_COLORS = { orange = "|cffff8040", yellow = "|cffffff00", green = "|cff40bf40", grey = "|cff808080" }

-- A zone to fish, a recipe to cook, or one to learn.
local function PaintListRow(row, e)
	row.dot:SetShown(e.zone ~= nil and e.zone == ns.Stats.CurrentZone())
	row.icon:SetShown(e.spell ~= nil)
	row.right = nil
	if e.zone then
		row.name:SetText(e.zone)
		row.value:SetText((frame.skill and frame.skill < e.needed and BAD or "|cffffffff") .. e.needed .. "|r")
		row.tip = function(tooltip)
			tooltip:SetText(e.zone, 1, 0.82, 0)
			tooltip:AddLine(ns.Stats.ZoneVerdict(e.zone), 1, 1, 1, true)
			tooltip:AddLine(L["Click: what's left to catch"], 0.6, 0.8, 1)
		end
		row.click = function()
			ns.Book.ShowZone(e.zone)
		end
		return
	end
	local fish = ns.FISH_BY_ID and ns.FISH_BY_ID[e.fish]
	row.icon:SetTexture(C_Item.GetItemIconByID(e.product) or "Interface\\Icons\\INV_Misc_Food_15")
	row.icon:SetDesaturated(not e.known)
	if not e.chance then
		-- One you've yet to learn: the Cooking it needs, and who sells it.
		local sellers = ns.Book.RecipeSellers(e.spell)
		local nearest = sellers and sellers[1] and sellers[1].mine and sellers[1]
		row.icon:SetDesaturated(false)
		row.name:SetText(ns.Cooking.ItemName(e.product))
		row.value:SetText(e.needs > 0 and e.needs or GREY .. "-|r")
		row.tip = function(tooltip)
			tooltip:SetSpellByID(e.spell)
			tooltip:AddLine(" ")
			if nearest then
				tooltip:AddLine(L["The recipe is sold by:"], 1, 0.82, 0)
				for i, s in ipairs(sellers) do
					if s.mine and i <= 8 then
						tooltip:AddDoubleLine(s.name, s.zone, 1, 1, 1, 0.8, 0.8, 0.8)
					end
				end
				tooltip:AddLine(L["Click: a waypoint to the nearest"], 0.6, 0.8, 1)
			else
				tooltip:AddLine(L["No seller known for your side: it may come from a trainer, a quest or a drop."], 1, 1, 1, true)
			end
			tooltip:AddLine(L["Right-click: Wowhead link"], 0.6, 0.8, 1)
		end
		row.click = nearest and function()
			ns.UI.ShowOnMap(nearest.mapID, nearest.x, nearest.y, string.format(L["%s in %s"], nearest.name, nearest.zone))
		end or nil
		row.right = function()
			ns.UI.ShowWowhead("spell", e.spell)
		end
		return
	end
	row.name:SetText(COOK_COLORS[e.color] .. ns.Cooking.ItemName(e.product) .. "|r"
		.. (not e.known and SOFT .. "  " .. L["not learned"] .. "|r" or ""))
	row.value:SetText(string.format("%.0f%%", e.chance * 100))
	row.tip = function(tooltip)
		local levels = ns.Cooking.SKILLUP[e.spell]
		tooltip:SetSpellByID(e.spell)
		tooltip:AddLine(" ")
		tooltip:AddDoubleLine(L["Chance of a point"], string.format("%.0f%%", e.chance * 100), 1, 0.82, 0, 1, 1, 1)
		tooltip:AddDoubleLine(L["Colour"], string.format(L["yellow %d, grey %d"], levels[1], levels[2]), 1, 0.82, 0, 1, 1, 1)
		if fish then
			tooltip:AddLine(L["Click: its fish, and who sells the recipe"], 0.6, 0.8, 1)
		end
	end
	row.click = fish and function()
		ns.Book.Show()
		ns.Book.ShowFish(e.fish)
	end or nil
end

local function SetList(title, column, entries, empty, fromTop)
	frame.listHeader.text:SetText(title)
	frame.listHeader.sub:SetText(#entries > 0 and column or "")
	frame.list:SetEntries(entries, fromTop)
	frame.listEmpty:SetShown(#entries == 0)
	frame.listEmpty:SetText(empty or "")
end

-- Where fish still get away at your Fishing with gear, the nearest to it first.
local function ShortZones(skill)
	local list = {}
	for zone in pairs(ns.ZONE_FISHING_SKILL or {}) do
		local needed = ns.Plan.Needed(zone)
		if needed and needed > skill then
			list[#list + 1] = { zone = zone, needed = needed }
		end
	end
	table.sort(list, function(a, b)
		if a.needed ~= b.needed then
			return a.needed < b.needed
		end
		return a.zone < b.zone
	end)
	return list
end

local function SetTile(i, value, caption, tooltip)
	local tile = frame.tiles[i]
	tile.value:SetText(value)
	tile.caption:SetText(caption)
	tile.tooltip = tooltip
end

-- The two sides ----------------------------------------------------------------------------------

-- With every Fishing rank learned: what still adds to your Fishing.
local function PaintLeft(lay, rank, short)
	lay.Section(L["What's left"])
	local bonus = frame.skill - rank
	lay.Row(L["Your Fishing"], bonus > 0 and string.format("%d + %d", rank, bonus) or tostring(rank),
		Words(L["Your Fishing"], L["Your skill, and what your gear, lure and food add to it now."]))
	local hardest = short[#short]
	lay.Row(L["To fish anywhere"], hardest and hardest.needed .. SOFT .. "  " .. string.format(L["%d more"], hardest.needed - frame.skill) .. "|r" or TICK,
		Words(L["To fish anywhere"], hardest and string.format(L["%s needs the most Fishing of the zones where fish still get away. Gear, a lure and food all count towards it."], hardest.zone)
			or L["No fish get away from you in any zone OneCast has a level for."]))
	local gear = Journey.GearState().wanted[1]
	if gear and not (gear.gain > 0 or gear.first) then
		gear = nil
	end
	local row = lay.Row(L["Next piece of gear"], gear and ns.ItemName(gear.gear.id, gear.gear.name) .. (gear.gain > 0 and GOOD .. "  +" .. gear.gain .. "|r" or "")
		or L["you have the best"] .. " " .. TICK, function(tooltip)
			if gear then
				GearTip(tooltip, gear.gear)
				if gear.gear.from then
					tooltip:AddLine(gear.gear.from, 1, 1, 1, true)
				end
			else
				tooltip:SetText(L["You have the best fishing gear OneCast knows of."], 1, 1, 1, 1, true)
			end
			tooltip:AddLine(L["Click: the gear guide"], 0.6, 0.8, 1)
		end)
	row.click = function()
		Journey.ShowView("gear")
	end
end

-- The first tile: how far to the cap, or that you're at it.
local function PointsTile(rank, cap, i)
	SetTile(i, cap - rank, cap > rank and L["points to your cap"] or L["at your cap"],
		string.format(L["Your rank takes you up to %d. Learn the next one to go past it."], cap))
end

local function PaintFishing(lay, fromTop)
	local current, rank, cap = Journey.Current()
	local ranks = Journey.RANKS
	local _, _, modifier = ns.Stats.FishingSkill()
	frame.skill = rank and rank + (modifier or 0)
	frame.progress:Show()
	frame.cookBar:Hide()
	frame.progress:SetRank(rank and cap and cap > 0 and rank / cap or 0, rank and cap and string.format("%d/%d", rank, cap) or "0/0")
	local done = rank and cap and current == #ranks and rank >= cap
	local short = done and ShortZones(frame.skill) or {}
	if done then
		SetTile(1, frame.skill, L["Fishing with your gear"], L["Your skill, and what your gear, lure and food add to it now."])
		SetTile(2, #short, #short == 1 and L["zone where fish get away"] or L["zones where fish get away"], L["The zones that need more Fishing than you have now. They're listed below."])
	elseif rank and cap then
		PointsTile(rank, cap, 1)
		if cap > rank then
			SetTile(2, "~" .. ns.Stats.CatchesToGo(rank, cap - rank), L["catches to get there"],
				L["About how many catches your points to the cap take: one each up to 75, then more the higher you go."])
		else
			SetTile(2, frame.skill, L["Fishing with your gear"], L["Your skill, and what your gear, lure and food add to it now."])
		end
	else
		SetTile(1, "-", L["points to your cap"])
		SetTile(2, "-", L["catches to get there"])
	end
	SetTile(3, string.format(L["%d of %d"], current, #ranks), L["ranks learned"])

	if ranks[current + 1] then
		PaintNext(lay, ranks[current + 1], rank)
	else
		PaintLeft(lay, rank, done and short or ShortZones(frame.skill))
	end
	PaintRanks(lay, ranks, current)
	PaintPerks(lay)

	if done then
		SetList(L["Fish still get away in"], L["Fishing"], short, L["Nowhere: your Fishing covers every zone OneCast has a level for."], fromTop)
	else
		SetList(L["Where to fish now"], L["Fishing"], ZonesFor(ranks[math.max(1, current)]), nil, fromTop)
	end
end

-- The fishing food there is and whether you can cook it: { food, known }, the best first, as Food.LIST.
local function FoodRecipes()
	local list = {}
	for _, food in ipairs(ns.Food and ns.Food.LIST or {}) do
		for spell, recipe in pairs(ns.Cooking.RECIPES) do
			if recipe[1] == food[1] then
				list[#list + 1] = { food = food, known = ns.Cooking.Known(spell) }
			end
		end
	end
	return list
end

-- The bonus of the best fishing food you can cook, or nil.
local function BestFood()
	for _, f in ipairs(FoodRecipes()) do
		if f.known then
			return f.food[2]
		end
	end
end

local function PaintFood(lay)
	local list = FoodRecipes()
	if #list == 0 then
		return
	end
	lay.Section(L["Fishing food"], L["Fishing while Well Fed"])
	for _, f in ipairs(list) do
		local id = f.food[1]
		local row = lay.Row(ns.Food.Name(f.food) .. (f.known and "" or SOFT .. "  " .. L["not learned"] .. "|r"), "+" .. f.food[2], function(tooltip)
			tooltip:SetItemByID(id)
			tooltip:AddLine(L["Right-click: Wowhead link"], 0.6, 0.8, 1)
		end, C_Item.GetItemIconByID(id) or "Interface\\Icons\\INV_Misc_Food_15")
		row.icon:SetDesaturated(not f.known)
		row.label:SetTextColor(1, 1, 1)
		row.right = function()
			ns.UI.ShowWowhead("item", id)
		end
	end
end

local function PaintCooking(lay, fromTop)
	local current, rank, cap = Journey.CookingCurrent()
	local ranks = Journey.COOKING_RANKS
	frame.progress:Hide()
	frame.cookBar:Show()
	frame.cookBar:SetRank(rank and cap > 0 and rank / cap or 0, rank and string.format("%d/%d", rank, cap) or "0/0")
	local top = ranks[#ranks].cap
	local recipes = rank and rank < top and ns.Cooking.PointRecipes(rank) or {}
	if not rank then
		SetTile(1, "-", L["points to your cap"])
	elseif rank >= top then
		local best = BestFood()
		SetTile(1, best and "+" .. best or "-", L["best fishing food you cook"], L["The most Fishing any food you know how to cook gives."])
	else
		PointsTile(rank, cap, 1)
	end
	if rank and rank >= top then
		local known, total = 0, 0
		for spell in pairs(ns.Cooking.RECIPES) do
			total = total + 1
			known = known + (ns.Cooking.Known(spell) and 1 or 0)
		end
		SetTile(2, string.format(L["%d of %d"], known, total), L["fish recipes known"], L["Counted from your Cooking window: open it once if this looks low."])
	else
		SetTile(2, #recipes, L["recipes that give points"], L["The fish recipes that can still raise your Cooking, those you could learn now included."])
	end
	SetTile(3, string.format(L["%d of %d"], current, #ranks), L["ranks learned"])
	if ranks[current + 1] then
		PaintNext(lay, ranks[current + 1], rank)
	end
	PaintRanks(lay, ranks, current)
	PaintFood(lay)
	if rank and rank >= top then
		SetList(L["Fish recipes to learn"], L["Cooking"], ns.Cooking.Unlearned(), L["You know every fish recipe OneCast lists."], fromTop)
		return
	end
	SetList(rank and rank >= cap and L["Fish recipes for the next rank"] or L["Fish recipes that give points"], L["chance"], recipes, not rank and L["You haven't learned Cooking yet"]
		or L["No fish recipe gives points at your Cooking."], fromTop)
end

-- Window -----------------------------------------------------------------------------------------

-- Fishing and Cooking, at the right of the page tabs.
local function CreateSides(f, inset)
	f.sides = {}
	for i, side in ipairs({ { true, L["Cooking"] }, { false, L["Fishing"] } }) do -- from the right
		local tab = ns.UI.TryCreate("Button", "OneCastJourneySideTab" .. i, f, "PanelTopTabButtonTemplate")
			or CreateFrame("Button", "OneCastJourneySideTab" .. i, f, "UIPanelButtonTemplate")
		ns.Theme.Register(tab, "button")
		tab:SetText(side[2])
		tab:SetWidth(math.max(90, (tab:GetTextWidth() or 0) + 34))
		if i == 1 then
			tab:SetPoint("BOTTOMRIGHT", inset, "TOPRIGHT", -14, 0)
		else
			tab:SetPoint("RIGHT", f.sides[i - 1], "LEFT", -2, 0)
		end
		tab.cooking = side[1]
		tab:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
			if ns.db then
				ns.db.journeyCooking = side[1] or nil
			end
			Journey.Refresh(true)
		end)
		f.sides[i] = tab
	end
end

local function PaintSides()
	for _, tab in ipairs(frame.sides) do
		local on = tab.cooking == Journey.CookingShown()
		if PanelTemplates_SelectTab and PanelTemplates_DeselectTab then
			(on and PanelTemplates_SelectTab or PanelTemplates_DeselectTab)(tab)
		elseif on then
			tab:LockHighlight()
		else
			tab:UnlockHighlight()
		end
	end
end

local function CreateWindow()
	local UI = ns.UI
	local f, inset = UI.CreatePage("OneCastJourneyFrame", L["Fisherman's journey"],
		C_Item.GetItemIconByID(16083) or "Interface\\Icons\\INV_Misc_Book_09")
	CreateSides(f, inset)

	-- Your skill's bar and what it comes to, over the ranks at the left and where to go at the right.
	f.progress = UI.RankBar(inset, ns.GetFishingName and ns.GetFishingName() or "Fishing")
	f.cookBar = UI.RankBar(inset, L["Cooking"])
	f.cookBar:SetScript("OnEnter", nil) -- the Fishing bar's tooltip isn't Cooking's
	f.cookBar:Hide()
	f.tiles = {}
	local width = math.floor((UI.PAGE_WIDTH - 10 - 2 * EDGE - 10) / 3)
	for i = 1, 3 do
		local tile = UI.StatTile(inset, i, -GAP - HEADER)
		tile:SetWidth(width)
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", EDGE + (i - 1) * (width + 5), -GAP - HEADER)
		tile.value:SetWidth(width - 10)
		tile.caption:SetWidth(width - 10)
		f.tiles[i] = tile
	end

	f.left, f.right = CreateFrame("Frame", nil, inset), CreateFrame("Frame", nil, inset)
	f.right:SetPoint("TOPRIGHT")
	f.right:SetPoint("BOTTOMRIGHT")
	f.right:SetWidth(RIGHT)
	f.left:SetPoint("TOPLEFT")
	f.left:SetPoint("BOTTOMRIGHT", f.right, "BOTTOMLEFT")
	f.headers, f.rows = {}, {}

	f.map = UI.GoldButton(f.left, 130, 22)
	f.map:SetText(L["Show on map"])
	f.map:SetScript("OnClick", function(self)
		ShowSpot(self.where)
	end)
	f.map:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(self.where.label)
		GameTooltip:AddLine(L["Opens the map there with a waypoint. Classic's spot: Forever may differ a little."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.map:SetScript("OnLeave", GameTooltip_Hide)

	local y = GAP + HEADER + TILE + GAP
	f.listHeader = Header(f.right, -y)
	y = y + HEADER
	f.list = UI.ScrollList(f.right, y, UI.PAGE_HEIGHT - 88 - y - GAP, LINE, ListRow, PaintListRow)
	f.listEmpty = UI.Text(f.right)
	f.listEmpty:SetPoint("TOPLEFT", EDGE + 4, -y - 4)
	f.listEmpty:SetWidth(RIGHT - 2 * EDGE - 8)
	f.listEmpty:SetWordWrap(true)
	f.listEmpty:SetTextColor(TAN[1], TAN[2], TAN[3])

	f:SetScript("OnShow", function()
		Journey.Refresh(true)
	end)
	local events = CreateFrame("Frame", nil, f)
	for _, event in ipairs({ "SKILL_LINES_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED",
		"ZONE_CHANGED_NEW_AREA", "GET_ITEM_INFO_RECEIVED",
		"ITEM_DATA_LOAD_RESULT", -- a name ns.ItemName asked for
		"SPELLS_CHANGED" }) do -- a Legacy perk learned: Luremaster's row
		events:RegisterEvent(event)
	end
	-- A swap or a loot fires these in bursts: one refresh for the lot, a moment later.
	local pending = false
	events:SetScript("OnEvent", function(_, event, _, success)
		local missing = (event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED") and not success
		if f:IsShown() and not pending and not missing then
			pending = true
			C_Timer.After(0.1, function()
				pending = false
				Journey.Refresh()
			end)
		end
	end)
	f:Hide()
	ns.Hub.Attach("journey", f)
	return f
end

-- The page is on its Cooking side.
function Journey.CookingShown()
	return ns.db and ns.db.journeyCooking and ns.Cooking ~= nil or false
end

-- Your Cooking rank: the index into COOKING_RANKS for your cap, your Cooking and its cap.
function Journey.CookingCurrent()
	local rank, cap = ns.Cooking.Skill()
	if not rank then
		return 0, nil, nil
	end
	cap = cap or rank
	local index = 0
	for i, r in ipairs(Journey.COOKING_RANKS) do
		if cap >= r.cap then
			index = i
		end
	end
	return index, rank, cap
end

-- `fromTop`: the list starts from its top, for another side or a window just opened.
function Journey.Refresh(fromTop)
	if not (frame and frame:IsShown()) then
		return
	end
	PaintSides()
	frame.map:Hide()
	local lay = Layout(frame)
	if Journey.CookingShown() then
		PaintCooking(lay, fromTop)
	else
		PaintFishing(lay, fromTop)
	end
	lay.Done()
	frame.bottom = lay.y
end

-- The gear guide ------------------------------------------------------------------------------
-- What to get next, what you have, and what else would add to it, each with its Fishing in one column at
-- the right; what wouldn't add anything is folded into a row. Held by the wardrobe's Gear guide tab.
local GEAR_ROW, UPGRADE_HEIGHT = 26, 52
local GEAR_FROM, GEAR_VALUE = 330, 90 -- where a row's source starts, and how wide its Fishing is
local openUseless = false             -- the folded ones are listed

-- Gear any character can get, or one of your faction's.
function Journey.ForYourFaction(g)
	if not g.faction then
		return true
	end
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	return not faction or faction == g.faction
end

-- What you have for each kind of gear and what the rest would add: { have, wanted, useless, total }, each a
-- list of { gear, owned, on, bank, bonus, gain, used }, the most useful first. `gain` is over the best you
-- have of its kind, wherever it is, so a +5 pole adds nothing to a +35 one.
function Journey.GearState()
	local G = ns.Gear
	local best = {}      -- kind -> { id, bonus with its enchant, enchant }
	local function Consider(kind, id, bonus, enchant)
		if bonus > 0 or kind == "Pole" then
			if not best[kind] or bonus > best[kind].bonus then
				best[kind] = { id = id, bonus = bonus, enchant = enchant }
			end
		end
	end
	local function Add(kind, c)
		local own = math.min(c.bonus or 0, G.ItemBonus(c.id) or c.bonus or 0)
		Consider(kind, c.id, c.bonus or 0, math.max((c.bonus or 0) - own, G.KnownEnchant(c.link)))
	end
	for _, pole in ipairs(G.Poles()) do
		Add("Pole", pole)
	end
	for _, info in ipairs(G.WARDROBE_SLOTS) do
		for _, c in ipairs(G.Candidates(info.slot)) do
			Add(info.name, c)
		end
	end
	-- The listed ones, those in the bank too.
	local entries, listed = {}, {}
	for _, g in ipairs(Journey.GEAR) do
		local e = { gear = g, bonus = G.ItemBonus(g.id) or 0 }
		if g.bonus and e.bonus == 0 then
			e.bonus = g.bonus
		end
		local everywhere = C_Item.GetItemCount and C_Item.GetItemCount(g.id, true) or 0
		e.on = C_Item.IsEquippedItem and C_Item.IsEquippedItem(g.id) or false
		e.owned = e.on or everywhere > 0
		e.bank = e.owned and not e.on and (C_Item.GetItemCount(g.id) or 0) == 0
		if e.owned and not g.enchant and g.kind ~= "Line" then
			Consider(g.kind, g.id, e.bonus, 0)
		end
		listed[g.id] = true
		-- New gear only once its bonus is known; the other faction's quest rewards only if you have one.
		if (not g.ifBonus or e.bonus > 0) and (e.owned or Journey.ForYourFaction(g)) then
			entries[#entries + 1] = e
		end
	end
	local total = 0
	for kind, b in pairs(best) do
		total = total + b.bonus
		-- The best you have isn't one OneCast lists: shown all the same, so the total adds up.
		if not listed[b.id] and (kind == "Pole" or b.bonus > b.enchant) then
			entries[#entries + 1] = { gear = { id = b.id, kind = kind }, bonus = b.bonus - b.enchant, owned = true,
				on = C_Item.IsEquippedItem and C_Item.IsEquippedItem(b.id) or false }
		end
	end
	local state = { have = {}, wanted = {}, useless = {}, total = total }
	for _, e in ipairs(entries) do
		local g = e.gear
		local mine = best[g.kind == "Line" and "Pole" or g.kind]
		if g.enchant or g.kind == "Line" then
			-- On your gear for good: it's yours when what you have carries it.
			e.fitted = mine ~= nil and mine.enchant >= e.bonus
			e.owned = e.owned or e.fitted
			e.used = e.fitted
			e.bank = e.bank and not e.fitted
			e.gain = e.owned and 0 or e.bonus
		else
			e.used = mine ~= nil and mine.id == g.id and (e.bonus > 0 or g.kind == "Pole")
			e.gain = e.owned and 0 or math.max(0, e.bonus - (mine and mine.bonus or 0))
		end
		-- With no pole at all, any one comes first: you can't fish without it.
		e.first = g.kind == "Pole" and not best.Pole
		local list = e.owned and state.have or (e.gain > 0 or e.first or g.lure) and state.wanted or state.useless
		list[#list + 1] = e
	end
	local function Order(a, b)
		if (a.used or false) ~= (b.used or false) then
			return a.used
		elseif (a.gain or 0) ~= (b.gain or 0) then
			return a.gain > b.gain
		elseif a.bonus ~= b.bonus then
			return a.bonus > b.bonus
		end
		return a.gear.id < b.gear.id
	end
	for _, list in ipairs({ state.have, state.wanted, state.useless }) do
		table.sort(list, Order)
	end
	-- With no pole, the one any fishing vendor sells is the next thing to get.
	if not best.Pole then
		for i, e in ipairs(state.wanted) do
			if e.gear.id == 6256 then
				table.insert(state.wanted, 1, table.remove(state.wanted, i))
				break
			end
		end
	end
	return state
end

local function GearTooltip(self)
	local g = self.entry and self.entry.gear
	if not g then
		return
	end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GearTip(GameTooltip, g)
	if g.from then
		if not g.enchant then
			GameTooltip:AddLine(" ")
		end
		GameTooltip:AddLine(g.from, 1, 1, 1, true)
		GameTooltip:AddLine(g.forever and L["From Forever's own data."] or L["Classic's source: Forever may differ."],
			0.6, 0.6, 0.6, true)
	end
	local spot = Journey.GearSpot(g)
	if spot then
		GameTooltip:AddLine(L["Click: waypoint at "] .. spot.label .. (spot.nearest and L[" (the nearest for you)"] or ""), 0.6, 0.8, 1, true)
	end
	GameTooltip:AddLine(L["Right-click: Wowhead and more"], 0.6, 0.8, 1)
	GameTooltip:Show()
end

local function GearClick(self, button)
	local g = self.entry and self.entry.gear
	if not g then
		return
	end
	local link = GearLink(g)
	if link and IsModifiedClick and IsModifiedClick("CHATLINK") and ns.InsertChatLink then
		ns.InsertChatLink(link)
		return
	end
	local spot = button ~= "RightButton" and Journey.GearSpot(g)
	if spot then
		ShowGearSpot(spot)
	else
		GearMenu(g)
	end
end

-- Its icon and name in its quality's colour, dimmer until you have it.
local function PaintGearItem(row, e)
	local g = e.gear
	row.entry = e
	row.icon:SetTexture(C_Item.GetItemIconByID(g.id) or g.enchant and "Interface\\Icons\\Trade_Engraving")
	row.icon:SetDesaturated(false)
	local _, _, quality = C_Item.GetItemInfo(g.id)
	local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
	row.name:SetText((color and color.hex or "|cffffffff") .. ns.ItemName(g.id, g.name) .. "|r") -- repainted when the game has it
end

local function GearRow(parent, index)
	local UI = ns.UI
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(GEAR_ROW)
	UI.RowBackground(row, index)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.icon = UI.Icon(row, 20)
	row.icon:SetPoint("LEFT", 8, 0)
	row.value = UI.Text(row)
	row.value:SetPoint("RIGHT", -10, 0)
	row.value:SetWidth(GEAR_VALUE)
	row.value:SetJustifyH("RIGHT")
	row.value:SetWordWrap(false)
	row.name = UI.Text(row)
	row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
	row.name:SetWidth(GEAR_FROM - 46)
	row.name:SetWordWrap(false)
	row.from = UI.Text(row)
	row.from:SetPoint("LEFT", GEAR_FROM, 0)
	row.from:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
	row.from:SetTextColor(0.72, 0.66, 0.55)
	row.from:SetWordWrap(false)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnEnter", GearTooltip)
	row:SetScript("OnLeave", GameTooltip_Hide)
	row:SetScript("OnClick", function(self, button)
		if self.entry then
			GearClick(self, button)
		else
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			openUseless = not openUseless
			parent:Paint()
		end
	end)
	return row
end

-- Where one you have is.
local function GearPlace(e)
	if e.fitted then
		return e.gear.kind == "Line" and L["On your pole"] or L["On your gloves"]
	elseif e.on then
		return L["On now"]
	elseif e.bank then
		return L["In your bank"]
	elseif e.gear.kind == "Line" then
		return L["In your bags: use it on your pole"]
	end
	return L["In your bags"]
end

local function PaintGearRow(row, e)
	local g = e.gear
	PaintGearItem(row, e)
	local useful = e.owned or e.gain > 0 or e.first or g.lure
	row.name:SetAlpha(useful and 1 or 0.6)
	row.icon:SetAlpha(useful and 1 or 0.6)
	row.from:SetText((g.kind == "Line" and e.owned and "" or ns.Gear.SlotName(g.kind) .. "  \194\183  ")
		.. (e.owned and GearPlace(e) or g.short or "")
		.. (not e.owned and not useful and e.bonus > 0 and "  \194\183  +" .. e.bonus or ""))
	local value
	if g.lure then
		value = string.format(L["+%d lure"], g.lure)
	elseif e.owned then
		value = e.bonus > 0 and "+" .. e.bonus
	else
		value = e.gain > 0 and "+" .. e.gain
	end
	local good = g.lure or e.used or e.gain > 0
	row.value:SetText(value and (good and GOOD or GREY) .. value .. "|r" or GREY .. "-|r")
end

local function PaintGearView(v)
	local state = Journey.GearState()
	-- What to get next. It isn't listed again below.
	local nextOne = state.wanted[1]
	if nextOne and not (nextOne.gain > 0 or nextOne.first) then
		nextOne = nil
	end
	local card = v.upgrade
	card.entry = nil
	card.icon:SetShown(nextOne ~= nil)
	card.name:ClearAllPoints()
	if nextOne then
		PaintGearItem(card, nextOne)
		card.name:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -2)
		card.from:SetText(ns.Gear.SlotName(nextOne.gear.kind) .. "  \194\183  " .. (nextOne.gear.short or ""))
		card.value:SetText(nextOne.gain > 0 and GOOD .. "+" .. nextOne.gain .. "|r" or "")
		card.caption:SetText(nextOne.first and L["you need a pole to fish"] or L["more Fishing"])
	else
		card.name:SetPoint("LEFT", 12, 0)
		card.name:SetText(L["You have the best fishing gear OneCast knows of."])
		card.from:SetText("")
		card.value:SetText("")
		card.caption:SetText("")
	end

	local wanted = {}
	for _, e in ipairs(state.wanted) do
		if e ~= nextOne then
			wanted[#wanted + 1] = e
		end
	end
	local folded = #state.useless > 0
	local shown = #state.have + #wanted + (folded and 1 or 0) + (openUseless and #state.useless or 0)
	local noTalent = ns.Lure and ns.Lure.Luremaster and not ns.Lure.Luremaster()
	local headers = (#state.have > 0 and 1 or 0) + ((#wanted > 0 or folded) and 1 or 0)
	local top = GAP + 28 + UPGRADE_HEIGHT + GAP
	-- A row's height, or less if everything there is has to fit.
	local room = ns.UI.PAGE_HEIGHT - 88 - top - headers * (28 + GAP) - (noTalent and 24 or 0)
	local height = math.min(GEAR_ROW, math.floor(room / math.max(1, shown)))

	local y, used = -top, 0
	local function Row()
		used = used + 1
		local row = v.rows[used]
		if not row then
			row = GearRow(v, used)
			v.rows[used] = row
		end
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", EDGE, y)
		row:SetPoint("TOPRIGHT", -EDGE, y)
		row:SetHeight(height)
		row:Show()
		y = y - height
		return row
	end
	local function Header(header, on)
		header:SetShown(on)
		if on then
			header:ClearAllPoints()
			header:SetPoint("TOPLEFT", EDGE, y)
			header:SetPoint("TOPRIGHT", -EDGE, y)
			y = y - 28
		end
	end
	Header(v.haveHeader, #state.have > 0)
	v.haveHeader.sub:SetText(state.total > 0 and string.format(L["%s+%d Fishing|r"], GOOD, state.total) or "")
	for _, e in ipairs(state.have) do
		PaintGearRow(Row(), e)
	end
	if #state.have > 0 then
		y = y - GAP
	end
	Header(v.wantedHeader, #wanted > 0 or folded)
	v.wantedHeader.sub:SetText(#wanted > 0 and L["adds to yours"] or "")
	for _, e in ipairs(wanted) do
		PaintGearRow(Row(), e)
	end
	if folded then
		local row = Row()
		row.entry = nil
		row.icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")
		row.icon:SetAlpha(1)
		row.name:SetAlpha(1)
		row.name:SetText("|cffb8a88c" .. string.format(L["%d that wouldn't add anything"], #state.useless) .. "|r")
		row.from:SetText("")
		row.value:SetText(GREY .. (openUseless and L["hide"] or L["show"]) .. "|r")
		for _, e in ipairs(openUseless and state.useless or {}) do
			PaintGearRow(Row(), e)
		end
	end
	for i = used + 1, #v.rows do
		v.rows[i]:Hide()
	end
	-- And the Legacy tree's fishing talent, for anyone without it.
	v.note:SetText(noTalent and string.format(
		L["Not gear, but worth it: Luremaster in the Legacy tree, up to a %d%% chance of an extra fish while lured."],
		ns.Lure.LUREMASTER_MAX) or "")
end

-- A guide on `parent` (filling it). v:Paint() redraws it.
function Journey.GearView(parent)
	local UI = ns.UI
	local v = CreateFrame("Frame", nil, parent)
	v:SetAllPoints()
	local function Header(text)
		local header = UI.SectionHeader(v, -GAP)
		header.text:SetText(text)
		header.sub = UI.Text(header, "OneCastFontDisableSmall")
		header.sub:SetPoint("RIGHT", -10, 0)
		return header
	end
	Header(L["Your next upgrade"])
	v.haveHeader, v.wantedHeader = Header(L["What you have"]), Header(L["What else there is"])
	local card = UI.Card(v, "Button")
	card:SetIndex(1)
	card:SetPoint("TOPLEFT", EDGE, -GAP - 28)
	card:SetPoint("TOPRIGHT", -EDGE, -GAP - 28)
	card:SetHeight(UPGRADE_HEIGHT)
	card:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	card.icon = UI.Icon(card, 36)
	card.icon:SetPoint("LEFT", 8, 0)
	card.name = UI.Text(card, "GameFontHighlight")
	card.from = UI.Text(card)
	card.from:SetPoint("BOTTOMLEFT", card.icon, "BOTTOMRIGHT", 10, 2)
	card.from:SetTextColor(0.72, 0.66, 0.55)
	card.value = UI.Text(card, "GameFontNormalLarge")
	card.value:SetPoint("TOPRIGHT", -10, -8)
	card.caption = UI.Text(card)
	card.caption:SetPoint("BOTTOMRIGHT", -10, 9)
	card.caption:SetTextColor(0.72, 0.66, 0.55)
	card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	card:SetScript("OnEnter", GearTooltip)
	card:SetScript("OnLeave", GameTooltip_Hide)
	card:SetScript("OnClick", GearClick)
	v.upgrade = card
	v.rows = {}
	v.note = UI.Text(v)
	v.note:SetPoint("BOTTOMLEFT", EDGE + 4, 8)
	v.note:SetPoint("RIGHT", -EDGE, 0)
	v.note:SetTextColor(0.72, 0.66, 0.55)
	v.Paint = PaintGearView
	-- The game loads an item it's asked for a moment later: then its name, quality and bonus show. What
	-- you put on, or a line used on your pole, moves it to what you have. One the game doesn't have
	-- isn't painted for: that would only ask for it again, for as long as this is open.
	local pending = false
	v:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	v:RegisterEvent("ITEM_DATA_LOAD_RESULT")
	v:SetScript("OnEvent", function(self, _, _, success)
		if success and self:IsVisible() and not pending then
			pending = true
			C_Timer.After(0.1, function()
				pending = false
				if self:IsVisible() then
					self:Paint()
				end
			end)
		end
	end)
	return v
end

function Journey.Show()
	frame = frame or CreateWindow()
	frame:Show()
end

-- Open on a view: the Fishing ranks ("ranks") or Cooking's here, or all the fishing gear in the wardrobe.
function Journey.ShowView(view)
	if view == "gear" and ns.Wardrobe and ns.Wardrobe.ShowGear then
		ns.Wardrobe.ShowGear()
		return
	end
	if ns.db then
		ns.db.journeyCooking = view == "cooking" or nil
	end
	Journey.Show()
	Journey.Refresh()
end

-- Finds for the data report -----------------------------------------------------------------
-- What Forever's data can't tell, found as you play: where a Fishing rank is learned (the
-- trainer, or the quest), fishing gear the Gear view doesn't list, and how Find Fish and Bait
-- and Tackle are learned. Each with where it came from: the trainer or vendor you had open, the
-- quest you'd just handed in, or loot.
-- OneCastCharDB.journeyFinds = { ranks = { [cap] = find }, gear = { [itemID] = find },
--   spells = { [spellID] = find } }; find = { zone, how, name, npc, quest, bonus }

local TRACKED_SPELLS = { [43308] = L["Find Fish"], [1278067] = L["Bait and Tackle"] }
local RECENT = 10        -- seconds a quest hand-in or loot still explains what turns up
local TRAINER_RECENT = 120
local context = {}       -- what you were last doing: trainer, vendor, quest, loot
local checked = {}       -- items already looked at this session, for new gear
local lastCap

local Secret = ns.Secret

local function NpcHere()
	local guid = UnitGUID and UnitGUID("npc")
	local name = UnitName and UnitName("npc")
	if Secret(guid) or Secret(name) then
		return nil
	end
	local id = type(guid) == "string" and tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)") or "")
	return { name = name, npc = id, at = GetTime() }
end

local function Finds()
	if not OneCastCharDB then
		return nil
	end
	OneCastCharDB.journeyFinds = OneCastCharDB.journeyFinds or { ranks = {}, gear = {}, spells = {} }
	return OneCastCharDB.journeyFinds
end

-- Where something you just got came from: whichever of the trainer you had open, a vendor, a
-- quest you handed in or loot happened last, within its window.
local function Source(trainerToo)
	local now = GetTime()
	local find = { zone = GetRealZoneText() or "?", how = "unknown" }
	local c = context
	local best
	local function Consider(how, entry, window)
		if entry and now - entry.at <= window and (not best or entry.at >= best.entry.at) then
			best = { how = how, entry = entry }
		end
	end
	if trainerToo then
		Consider("trainer", c.trainer, TRAINER_RECENT)
	end
	Consider("quest", c.quest, RECENT)
	if c.vendor then
		Consider("vendor", c.vendor, c.vendorOpen and math.huge or RECENT)
	end
	Consider("loot", c.loot, RECENT)
	if best then
		local e = best.entry
		find.how, find.name, find.npc, find.quest = best.how, e.name or e.title, e.npc, e.id
	end
	return find
end

local function Changed()
	if ns.Report and ns.Report.Check then
		ns.Report.Check()
	end
end

-- A rank learned: your cap went up. Expert's book is confirmed from Forever's data; the others
-- aren't, so where they're learned is worth knowing.
local function CheckRank()
	local stats = ns.Stats
	if not (stats and stats.FishingSkill) then
		return
	end
	local _, cap = stats.FishingSkill()
	if not cap then
		return
	end
	if lastCap and cap > lastCap and cap ~= 225 then
		local finds = Finds()
		if finds and not finds.ranks[cap] then
			finds.ranks[cap] = Source(true)
			Changed()
		end
	end
	lastCap = cap
end

-- Fishing gear the Gear view doesn't list: a pole, or anything with a Fishing bonus.
local LISTED
local function Listed(id)
	if not LISTED then
		LISTED = {}
		for _, g in ipairs(Journey.GEAR) do
			LISTED[g.id] = true
		end
	end
	return LISTED[id]
end

local function CheckItem(id, link)
	if checked[id] or Listed(id) then
		return
	end
	local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
	if classID ~= 2 and classID ~= 4 then
		checked[id] = true
		return
	end
	local bonus = ns.Gear and ns.Gear.ItemBonus and ns.Gear.ItemBonus(id)
	if bonus == nil then
		return -- still loading: looked at again on the next bag change
	end
	checked[id] = true
	local pole = classID == 2 and subclassID == 20
	if bonus > 0 or pole then
		local finds = Finds()
		if finds and not finds.gear[id] then
			local find = Source(false)
			find.bonus, find.item = bonus, C_Item.GetItemNameByID(id) or (link and link:match("%[(.-)%]"))
			finds.gear[id] = find
			Changed()
		end
	end
end

local function ScanGear()
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			-- Every bag change runs this: the ID alone (no table made) settles items seen before.
			local id = C_Container.GetContainerItemID(bag, slot)
			if id and not checked[id] then
				CheckItem(id, C_Container.GetContainerItemLink and C_Container.GetContainerItemLink(bag, slot))
			end
		end
	end
	for _, slot in ipairs({ 1, 2, 3, 5, 6, 7, 8, 9, 10, 15, 16 }) do
		local id = GetInventoryItemID("player", slot)
		if id then
			CheckItem(id)
		end
	end
end

local tracker = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "SKILL_LINES_CHANGED", "TRAINER_SHOW", "MERCHANT_SHOW", "MERCHANT_CLOSED",
	"QUEST_TURNED_IN", "LOOT_READY", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED" }) do
	tracker:RegisterEvent(event)
end
if ns.RegisterAnyEvent then
	ns.RegisterAnyEvent(tracker, { "LEARNED_SPELL_IN_SKILL_LINE", "LEARNED_SPELL_IN_TAB" })
end
tracker:SetScript("OnEvent", function(_, event, ...)
	if event == "PLAYER_LOGIN" then
		local stats = ns.Stats
		if stats and stats.FishingSkill then
			local _, cap = stats.FishingSkill()
			lastCap = cap
		end
		C_Timer.After(5, ScanGear)
	elseif event == "SKILL_LINES_CHANGED" then
		CheckRank()
	elseif event == "TRAINER_SHOW" then
		context.trainer = NpcHere()
	elseif event == "MERCHANT_SHOW" then
		context.vendor, context.vendorOpen = NpcHere(), true
	elseif event == "MERCHANT_CLOSED" then
		context.vendorOpen = false
		if context.vendor then
			context.vendor.at = GetTime()
		end
	elseif event == "QUEST_TURNED_IN" then
		local questID = ...
		if type(questID) == "number" and not Secret(questID) then
			local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID)
			context.quest = { id = questID, title = not Secret(title) and title or nil, at = GetTime() }
		end
	elseif event == "LOOT_READY" then
		local guid = GetLootSourceInfo and GetLootSourceInfo(1)
		local npc = not Secret(guid) and type(guid) == "string" and guid:match("^Creature") and
			tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)") or "")
		context.loot = { npc = npc or nil, at = GetTime() }
	elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_EQUIPMENT_CHANGED" then
		ScanGear()
	else
		-- A spell learned: Find Fish or Bait and Tackle.
		local spellID = ...
		if type(spellID) == "number" and not Secret(spellID) and TRACKED_SPELLS[spellID] then
			local finds = Finds()
			if finds and not finds.spells[spellID] then
				finds.spells[spellID] = Source(true)
				Changed()
			end
		end
	end
end)

-- Report lines for what's been found: { key, text } each.
local function FromText(f)
	local who = f.name and (f.npc and string.format("%s [%d]", f.name, f.npc) or f.name) or (f.npc and (L["creature "] .. f.npc))
	if f.how == "trainer" then
		return L["from the trainer "] .. (who or "?")
	elseif f.how == "vendor" then
		return L["bought from "] .. (who or L["a vendor"])
	elseif f.how == "quest" then
		return string.format(L["from the quest %s[%s]"], f.name and (f.name .. " ") or "", tostring(f.quest))
	elseif f.how == "loot" then
		return who and (L["looted from "] .. who) or L["from loot"]
	end
	return L["source not seen"]
end

-- The same, for the player: no ids in brackets.
local function PlainFrom(f)
	local text = FromText(f):gsub("%s*%[[^%]]*%]", "")
	return text == L["source not seen"] and L["somewhere"] or text
end

-- What players' reports have settled (22 November 2026): Fishing trainers teach Apprentice,
-- Journeyman and Bait and Tackle (Fenn Fairweather and Baelann Swiftcurrent on Zephras Isle,
-- Uthan Stillwater in Mulgore, Grimnur Stonebrand in Ironforge, Paxton Ganter in Dun Morogh,
-- Harold Riggs in the Wetlands, Lee Brown in Elwynn Forest),
-- Bait and Tackle from Fishing 6. Learned from a trainer, they're no longer news.
local TRAINER_RANKS = { [75] = true, [150] = true }
local TRAINER_SPELLS = { [1278067] = true }

function Journey.Findings()
	local out = {}
	local finds = OneCastCharDB and OneCastCharDB.journeyFinds
	if not finds then
		return out
	end
	local caps = {}
	for cap in pairs(finds.ranks or {}) do
		caps[#caps + 1] = cap
	end
	table.sort(caps)
	for _, cap in ipairs(caps) do
		local f = finds.ranks[cap]
		if TRAINER_RANKS[cap] and f.how == "trainer" then
			f = nil
		end
		local rankName = L["Fishing"]
		for _, r in ipairs(Journey.RANKS) do
			if r.cap == cap then
				rankName = L[r.name] .. L[" Fishing"]
			end
		end
		out[#out + 1] = f and { key = "journey:rank:" .. cap, text = string.format(L["Learned %s (up to %d) %s in %s"],
			rankName, cap, FromText(f), f.zone or "?"), title = rankName,
			detail = string.format(L["You learned it %s in %s. Where it's taught in Forever isn't known yet."], PlainFrom(f), f.zone or "?") } or nil
	end
	local ids = {}
	for id in pairs(finds.gear or {}) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local f = finds.gear[id]
		out[#out + 1] = { key = "journey:gear:" .. id, id = id, text = string.format(L["Fishing gear OneCast doesn't list: %s (%d)%s, %s in %s"],
			f.item or (L["item "] .. id), id, (f.bonus or 0) > 0 and string.format(L[", +%d Fishing"], f.bonus) or "",
			FromText(f), f.zone or "?"), title = f.item or (L["item "] .. id),
			detail = string.format(L["%sFishing gear the Gear tab doesn't list: you got it %s in %s."],
				(f.bonus or 0) > 0 and string.format(L["+%d Fishing. "], f.bonus) or "", PlainFrom(f), f.zone or "?") }
	end
	for spellID, f in pairs(finds.spells or {}) do
		out[#out + 1] = not (TRAINER_SPELLS[spellID] and f.how == "trainer") and { key = "journey:spell:" .. spellID, text = string.format(L["Learned %s (%d) %s in %s"],
			L[TRACKED_SPELLS[spellID] or L["a fishing spell"]], spellID, FromText(f), f.zone or "?"),
			title = L[TRACKED_SPELLS[spellID] or L["A fishing spell"]],
			detail = string.format(L["You learned it %s in %s. Where it's taught isn't known yet."], PlainFrom(f), f.zone or "?") } or nil
	end
	return out
end

-- Global for the "Fisherman's journey" key binding.
function OneCast_ToggleJourney()
	if frame and frame:IsShown() then
		frame:Hide()
	else
		Journey.Show()
	end
end
