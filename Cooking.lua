-- Catch to cook to sell: is a fish worth more cooked than raw? Each Cooking recipe in the
-- collection, what it makes and what it takes, from Forever's game data (each recipe spell's
-- create-item effect and its SpellReagents, build 1.60.1.71037): [spell] = { product, makes,
-- { { reagent, count }, ... } }. Prices are the ones the stats window uses (Stats.ItemPrice: the
-- auction's, else a vendor's).

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Cooking = {}
ns.Cooking = Cooking

Cooking.RECIPES = {
	[6500] = { 5527, 1, { { 5504, 1 }, { 2692, 1 } } }, -- Goblin Deviled Clams: 1 Goblin Deviled Clams from 1 Tangy Clam Meat, 1 Hot Spices
	[7751] = { 6290, 1, { { 6291, 1 } } }, -- Brilliant Smallfish: 1 Brilliant Smallfish from 1 Raw Brilliant Smallfish
	[7752] = { 787, 1, { { 6303, 1 } } }, -- Slitherskin Mackerel: 1 Slitherskin Mackerel from 1 Raw Slitherskin Mackerel
	[7753] = { 4592, 1, { { 6289, 1 } } }, -- Longjaw Mud Snapper: 1 Longjaw Mud Snapper from 1 Raw Longjaw Mud Snapper
	[7754] = { 6316, 1, { { 6317, 1 }, { 2678, 1 } } }, -- Loch Frenzy Delight: 1 Loch Frenzy Delight from 1 Raw Loch Frenzy, 1 Mild Spices
	[7755] = { 4593, 1, { { 6308, 1 } } }, -- Bristle Whisker Catfish: 1 Bristle Whisker Catfish from 1 Raw Bristle Whisker Catfish
	[7827] = { 5095, 1, { { 6361, 1 } } }, -- Rainbow Fin Albacore: 1 Rainbow Fin Albacore from 1 Raw Rainbow Fin Albacore
	[7828] = { 4594, 1, { { 6362, 1 } } }, -- Rockscale Cod: 1 Rockscale Cod from 1 Raw Rockscale Cod
	[8238] = { 6657, 1, { { 6522, 1 }, { 2678, 1 } } }, -- Savory Deviate Delight: 1 Savory Deviate Delight from 1 Deviate Fish, 1 Mild Spices
	[18238] = { 6887, 1, { { 4603, 1 } } }, -- Spotted Yellowtail: 1 Spotted Yellowtail from 1 Raw Spotted Yellowtail
	[18239] = { 13927, 1, { { 13754, 1 }, { 3713, 1 } } }, -- Cooked Glossy Mightfish: 1 Cooked Glossy Mightfish from 1 Raw Glossy Mightfish, 1 Soothing Spices
	[18240] = { 13928, 1, { { 13755, 1 }, { 3713, 1 } } }, -- Grilled Squid: 1 Grilled Squid from 1 Raw Winter Squid, 1 Soothing Spices
	[18241] = { 13930, 1, { { 13758, 1 } } }, -- Filet of Redgill: 1 Filet of Redgill from 1 Raw Redgill
	[18242] = { 13929, 1, { { 13756, 1 }, { 2692, 2 } } }, -- Hot Smoked Bass: 1 Hot Smoked Bass from 1 Raw Summer Bass, 2 Hot Spices
	[18243] = { 13931, 1, { { 13759, 1 }, { 159, 1 } } }, -- Nightfin Soup: 1 Nightfin Soup from 1 Raw Nightfin Snapper, 1 Refreshing Spring Water
	[18244] = { 13932, 1, { { 13760, 1 } } }, -- Poached Sunscale Salmon: 1 Poached Sunscale Salmon from 1 Raw Sunscale Salmon
	[18245] = { 13933, 1, { { 13888, 1 }, { 159, 1 } } }, -- Lobster Stew: 1 Lobster Stew from 1 Darkclaw Lobster, 1 Refreshing Spring Water
	[18246] = { 13934, 1, { { 13893, 1 }, { 2692, 1 }, { 3713, 1 } } }, -- Mightfish Steak: 1 Mightfish Steak from 1 Large Raw Mightfish, 1 Hot Spices, 1 Soothing Spices
	[18247] = { 13935, 1, { { 13889, 1 }, { 3713, 1 } } }, -- Baked Salmon: 1 Baked Salmon from 1 Raw Whitescale Salmon, 1 Soothing Spices
	[20626] = { 16766, 2, { { 7974, 2 }, { 2692, 1 }, { 1179, 1 } } }, -- Undermine Clam Chowder: 2 Undermine Clam Chowder from 2 Zesty Clam Meat, 1 Hot Spices, 1 Ice Cold Milk
	[20916] = { 8364, 1, { { 8365, 1 } } }, -- Mithril Headed Trout: 1 Mithril Head Trout from 1 Raw Mithril Head Trout
	[25704] = { 21072, 1, { { 21071, 1 }, { 2678, 1 } } }, -- Smoked Sagefish: 1 Smoked Sagefish from 1 Raw Sagefish, 1 Mild Spices
	[25954] = { 21217, 1, { { 21153, 1 }, { 2692, 1 } } }, -- Sagefish Delight: 1 Sagefish Delight from 1 Raw Greater Sagefish, 1 Hot Spices
	[470359] = { 232436, 1, { { 13888, 1 }, { 227813, 1 } } }, -- Darkclaw Bisque: 1 Darkclaw Bisque from 1 Darkclaw Lobster, 1 227813
	[470370] = { 232438, 1, { { 13758, 1 } } }, -- Smoked Redgill: 1 Smoked Redgill from 1 Raw Redgill
	[1225762] = { 238641, 1, { { 4603, 12 }, { 12184, 4 }, { 6362, 3 }, { 239017, 1 } } }, -- Specklefin Feast: 1 Specklefin Feast from 12 Raw Spotted Yellowtail, 4 Raptor Flesh, 3 Raw Rockscale Cod, 1 Exquisite Spices
	[1225763] = { 238642, 1, { { 13888, 12 }, { 3712, 4 }, { 3404, 3 }, { 239017, 1 } } }, -- Grand Lobster Banquet: 1 Grand Lobster Banquet from 12 Darkclaw Lobster, 4 Turtle Meat, 3 Buzzard Wing, 1 Exquisite Spices
	[1250158] = { 250081, 1, { { 7974, 3 }, { 3713, 4 } } }, -- Clam Linguine: 1 Clam Linguine from 3 Zesty Clam Meat, 4 Soothing Spices
	[1252566] = { 251525, 1, { { 251524, 1 }, { 2678, 1 } } }, -- Savory Whimsyfin Delight: 1 Savory Whimsyfin Delight from 1 Whimsyfin, 1 Mild Spices
	[1319313] = { 286152, 1, { { 13890, 1 }, { 3713, 1 } } }, -- Plated Armorfish: 1 Plated Armorfish from 1 Raw Plated Armorfish, 1 Soothing Spices
}

-- Each recipe's skill-ups, from the same game data (SkillLineAbility, build 1.60.1.71309):
-- [spell] = { yellow, grey }. Orange below yellow, green from halfway between, grey at grey.
Cooking.SKILLUP = {
	[6500] = { 165, 205 }, -- Goblin Deviled Clams
	[7751] = { 45, 85 }, -- Brilliant Smallfish
	[7752] = { 45, 85 }, -- Slitherskin Mackerel
	[7753] = { 90, 130 }, -- Longjaw Mud Snapper
	[7754] = { 90, 130 }, -- Loch Frenzy Delight
	[7755] = { 140, 180 }, -- Bristle Whisker Catfish
	[7827] = { 90, 130 }, -- Rainbow Fin Albacore
	[7828] = { 190, 230 }, -- Rockscale Cod
	[8238] = { 125, 165 }, -- Savory Deviate Delight
	[18238] = { 265, 305 }, -- Spotted Yellowtail
	[18239] = { 265, 305 }, -- Cooked Glossy Mightfish
	[18240] = { 280, 320 }, -- Grilled Squid
	[18241] = { 265, 305 }, -- Filet of Redgill
	[18242] = { 280, 320 }, -- Hot Smoked Bass
	[18243] = { 290, 330 }, -- Nightfin Soup
	[18244] = { 290, 330 }, -- Poached Sunscale Salmon
	[18245] = { 315, 355 }, -- Lobster Stew
	[18246] = { 315, 355 }, -- Mightfish Steak
	[18247] = { 315, 355 }, -- Baked Salmon
	[20626] = { 265, 305 }, -- Undermine Clam Chowder
	[20916] = { 215, 255 }, -- Mithril Headed Trout
	[25704] = { 120, 160 }, -- Smoked Sagefish
	[25954] = { 215, 255 }, -- Sagefish Delight
	[470359] = { 325, 365 }, -- Darkclaw Bisque
	[470370] = { 325, 365 }, -- Smoked Redgill
	[1225762] = { 290, 310 }, -- Specklefin Feast
	[1225763] = { 290, 310 }, -- Grand Lobster Banquet
	[1250158] = { 280, 310 }, -- Clam Linguine
	[1252566] = { 125, 165 }, -- Savory Whimsyfin Delight
	[1319313] = { 245, 255 }, -- Plated Armorfish
}

-- You know a Cooking recipe. Recipes aren't in the spellbook, so the spellbook's answer
-- (ns.KnowsSpell) alone says no to every one: the recipes your Cooking window showed as learned
-- (remembered for each character), else the game's own check for a spell you have.
function Cooking.Known(spell)
	local seen = OneCastCharDB and OneCastCharDB.cookRecipes
	if seen and seen[spell] then
		return true
	end
	if IsPlayerSpell and IsPlayerSpell(spell) then
		return true
	end
	return ns.KnowsSpell and ns.KnowsSpell(spell) or false
end

-- Fishing food: the cooked fish that raise Fishing (Food.lua), by item.
local function FoodBonus(itemID)
	for _, food in ipairs(ns.Food and ns.Food.LIST or {}) do
		if food[1] == itemID then
			return food[2]
		end
	end
end

-- Every Cooking use of a raw fish, most worth first: { spell, name, product, makes, need (raw fish
-- a cook takes), each (copper a raw fish turns into, after the other reagents' prices), extras
-- ({ itemID, count } the cook also takes), unpriced (an extra had no price, so `each` is too
-- high), known, food (its Fishing bonus, for fishing food) }; and the raw fish's own price.
function Cooking.Uses(fishID)
	local Price = ns.Stats and ns.Stats.ItemPrice
	local raw = Price and Price(fishID)
	local fish = ns.FISH_BY_ID and ns.FISH_BY_ID[fishID]
	local uses = {}
	for _, recipe in ipairs(fish and fish.recipes or {}) do
		local r = recipe[3] == "Cooking" and Cooking.RECIPES[recipe[1]]
		if r and Price then
			local product, makes, reagents = r[1], r[2], r[3]
			local need, cost, unpriced, extras = 0, 0, false, {}
			for _, reagent in ipairs(reagents) do
				if reagent[1] == fishID then
					need = reagent[2]
				else
					extras[#extras + 1] = reagent
					local p = Price(reagent[1])
					if p then
						cost = cost + p * reagent[2]
					else
						unpriced = true
					end
				end
			end
			local worth = Price(product)
			if need > 0 and worth then
				uses[#uses + 1] = { spell = recipe[1], name = recipe[2], product = product, makes = makes, need = need,
					each = math.max(0, (worth * makes - cost) / need), extras = extras, unpriced = unpriced,
					known = Cooking.Known(recipe[1]), food = FoodBonus(product) }
			end
		end
	end
	table.sort(uses, function(a, b)
		return a.each > b.each
	end)
	return uses, raw
end

-- The best use you can cook now, if it beats selling raw: the use and the gain a fish (copper).
function Cooking.BestKnown(fishID)
	local uses, raw = Cooking.Uses(fishID)
	for _, use in ipairs(uses) do
		if use.known and use.each > (raw or 0) then
			return use, use.each - (raw or 0), raw
		end
	end
	return nil, 0, raw
end

-- How much more `items` ({ [itemID] = { count } }, a session's catch) are worth with each fish
-- cooked where a recipe you know pays more than selling it raw: copper, and how many fish.
function Cooking.Gain(items)
	local gain, fish = 0, 0
	for id, item in pairs(items or {}) do
		local count = type(item) == "table" and item.count or item
		local use, each = Cooking.BestKnown(id)
		if use and (count or 0) > 0 then
			gain = gain + each * count
			fish = fish + count
		end
	end
	return gain, fish
end

-- Money as plain words ("1g 20s", "45s", "8c"), where coloured coin
-- text is hard to read.
function Cooking.Money(copper)
	copper = math.floor((copper or 0) + 0.5)
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	if g > 0 then
		return s > 0 and string.format(L["%dg %ds"], g, s) or string.format(L["%dg"], g)
	elseif s > 0 then
		return string.format(L["%ds"], s)
	end
	return string.format(L["%dc"], c)
end

-- The fish page's line under its recipes: its best use against raw, or nil without prices.
function Cooking.PageLine(fishID)
	local uses, raw = Cooking.Uses(fishID)
	local best = uses[1]
	if not (best and raw) then
		return nil
	end
	local M = Cooking.Money
	if best.each > raw then
		return string.format(L["Worth most cooked into %s: %s a fish, against %s raw%s."], best.name, M(best.each), M(raw),
			best.known and "" or L[" (you don't know the recipe yet)"])
	end
	return string.format(L["Worth more raw: %s a fish, against %s cooked into %s."], M(raw), M(best.each), best.name)
end

-- A catch's tooltip row: its best use cooked against raw, as a label and a value ("Cooked",
-- "9c · raw 10c"), and whether cooking pays more; nil without a priced use.
function Cooking.TipLine(fishID)
	local uses, raw = Cooking.Uses(fishID)
	local best = uses[1]
	if not best then
		return nil
	end
	local Short = ns.Stats.ShortGold
	local label = best.known and L["Cooked"] or L["Cooked (not learned)"]
	local value = Short(best.each) .. (raw and (L["|cff9d9d9d  ·  "] .. string.format(L["raw %s"], Short(raw)) .. "|r") or "")
	return label, value, not raw or best.each > raw
end

-- Cook your catch ---------------------------------------------------------------------------------
-- What the fish in your bags would do for your Cooking: each recipe you know, in its skill-up
-- colour, cooked best first, with the game's chances (orange always gives a point; yellow and
-- green less often, down to none at grey). For the stats window's Cooking row and the session
-- summary. Worked out again only when the bags, your skills or your recipes change.

local COLORS = { orange = "|cffff8040", yellow = "|cffffff00", green = "|cff40bf40", grey = "|cff808080" }
local COOKING_SPELL = 2550 -- Cooking, the profession
-- A recipe can be learned this many points before it turns yellow, as in Classic (Smoked Sagefish
-- at 80, yellow at 120; Spotted Yellowtail at 225, yellow at 265). The game data has no level to
-- learn at, so only recipes you could learn now are suggested.
local LEARN_BEFORE = 40
-- The highest Cooking there is in Forever: Artisan's 300. Nothing trains past it.
local TOP_COOKING = 300

-- Your Cooking and its cap, or nil without Cooking.
function Cooking.Skill()
	if GetProfessions and GetProfessionInfo then
		local _, _, _, _, cooking = GetProfessions()
		if cooking then
			local _, _, rank, maxRank = GetProfessionInfo(cooking)
			if rank then
				return rank, (maxRank or 0) > 0 and maxRank or nil
			end
		end
	end
	local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(COOKING_SPELL)
	if name and GetNumSkillLines and GetSkillLineInfo then
		for i = 1, GetNumSkillLines() do
			local skill, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
			if not isHeader and skill == name and rank then
				return rank, (maxRank or 0) > 0 and maxRank or nil
			end
		end
	end
end

-- A recipe's colour at `rank`, and the chance a cook gives a point (0 to 1).
function Cooking.Difficulty(spell, rank)
	local t = Cooking.SKILLUP[spell]
	if not t then
		return nil, 0
	end
	local yellow, grey = t[1], t[2]
	if rank < yellow then
		return "orange", 1
	elseif rank >= grey then
		return "grey", 0
	end
	return rank < (yellow + grey) / 2 and "yellow" or "green", (grey - rank) / (grey - yellow)
end

-- The fish a recipe cooks: its first reagent in the collection, else its first.
local function FishOf(reagents)
	for _, reagent in ipairs(reagents) do
		if ns.FISH_BY_ID and ns.FISH_BY_ID[reagent[1]] then
			return reagent
		end
	end
	return reagents[1]
end

-- An item's name. Until the game has loaded a cooked fish, its recipe's name: nearly always the
-- same, and in the client's own files, so it's there at once and in its language.
local recipeFor -- cooked item -> the spell that makes it
local function ItemName(itemID)
	local fish = ns.FISH_BY_ID and ns.FISH_BY_ID[itemID]
	if not recipeFor then
		recipeFor = {}
		for spell, recipe in pairs(Cooking.RECIPES) do
			recipeFor[recipe[1]] = spell
		end
	end
	local spell = recipeFor[itemID]
	local recipe = spell and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell)
	return ns.ItemName(itemID, fish and fish.name or recipe)
end
Cooking.ItemName = ItemName

local plan       -- the last plan worked out, until something changes
local stale = true

-- The plan: { rank, cap, gain (expected points), cooks = { { spell, count, gain }, ... } in the
-- order cooked, short = { { itemID, count, fish, fishCount }, ... } (more of a reagent that would
-- cook more fish for points), learn = { { spell, fish, count }, ... } (a recipe you don't know for
-- fish you have that would give points) }; nil without Cooking.
function Cooking.Plan()
	if not stale and plan then
		return plan
	end
	local rank, cap = Cooking.Skill()
	if not rank then
		stale, plan = false, nil
		return nil
	end
	local start = rank
	local have, known = {}, {}
	local function Have(itemID)
		if have[itemID] == nil then
			have[itemID] = ns.ItemCount(itemID)
		end
		return have[itemID]
	end
	local learn = {}
	for spell, r in pairs(Cooking.RECIPES) do
		if Cooking.SKILLUP[spell] then
			local fish = FishOf(r[3])
			if Have(fish[1]) >= fish[2] then
				local _, chance = Cooking.Difficulty(spell, rank)
				if Cooking.Known(spell) then
					known[#known + 1] = spell
				elseif chance > 0 and rank >= Cooking.SKILLUP[spell][1] - LEARN_BEFORE then
					learn[#learn + 1] = { spell = spell, fish = fish[1], count = Have(fish[1]) }
				end
			end
		end
	end
	-- Cook one at a time, the recipe with the best chance first, until nothing gives a point.
	local pool, cooks, byRecipe, gain = {}, {}, {}, 0
	local function Left(itemID)
		if pool[itemID] == nil then
			pool[itemID] = Have(itemID)
		end
		return pool[itemID]
	end
	local function CanCook(spell)
		for _, reagent in ipairs(Cooking.RECIPES[spell][3]) do
			if Left(reagent[1]) < reagent[2] then
				return false
			end
		end
		return true
	end
	for _ = 1, 2000 do
		if cap and rank >= cap then
			break
		end
		local best, bestChance = nil, 0
		for _, spell in ipairs(known) do
			local _, chance = Cooking.Difficulty(spell, math.floor(rank))
			if chance > bestChance and CanCook(spell) then
				best, bestChance = spell, chance
			end
		end
		if not best then
			break
		end
		for _, reagent in ipairs(Cooking.RECIPES[best][3]) do
			pool[reagent[1]] = Left(reagent[1]) - reagent[2]
		end
		rank, gain = rank + bestChance, gain + bestChance
		local entry = byRecipe[best]
		if not entry then
			entry = { spell = best, count = 0, gain = 0 }
			byRecipe[best] = entry
			cooks[#cooks + 1] = entry
		end
		entry.count, entry.gain = entry.count + 1, entry.gain + bestChance
	end
	-- Fish left over for a recipe that still gives points, short of something else it takes.
	local short = {}
	for _, spell in ipairs(known) do
		local _, chance = Cooking.Difficulty(spell, math.floor(rank))
		local reagents = Cooking.RECIPES[spell][3]
		local fish = FishOf(reagents)
		local fishCooks = math.floor(Left(fish[1]) / fish[2])
		if chance > 0 and fishCooks > 0 then
			for _, reagent in ipairs(reagents) do
				local missing = reagent[1] ~= fish[1] and reagent[2] * fishCooks - Left(reagent[1]) or 0
				if missing > 0 then
					short[#short + 1] = { itemID = reagent[1], count = missing, fish = fish[1], fishCount = fishCooks * fish[2] }
				end
			end
		end
	end
	-- At 300 there are no points left: what's in the bags is worth more cooked or raw. Each fish
	-- to its best-paying recipe you know, as many cooks as it and the other reagents allow.
	local profit, profitTotal = {}, 0
	if start >= TOP_COOKING then
		for fishID in pairs(ns.FISH_BY_ID or {}) do
			local count = Have(fishID)
			local use, each = nil, 0
			if count > 0 then
				use, each = Cooking.BestKnown(fishID)
			end
			if use then
				local n = math.floor(count / use.need)
				for _, extra in ipairs(use.extras) do
					n = math.min(n, math.floor(Left(extra[1]) / extra[2]))
				end
				if n > 0 then
					for _, extra in ipairs(use.extras) do
						pool[extra[1]] = Left(extra[1]) - extra[2] * n
					end
					local more = each * use.need * n
					profit[#profit + 1] = { spell = use.spell, fish = fishID, count = n, fishCount = n * use.need, more = more }
					profitTotal = profitTotal + more
				end
			end
		end
		table.sort(profit, function(a, b)
			return a.more > b.more
		end)
	end
	plan = { rank = start, cap = cap, gain = gain, cooks = cooks, short = short, learn = learn, profit = profit,
		profitTotal = profitTotal }
	stale = false
	return plan
end

-- Fish for your Cooking -----------------------------------------------------------------------------
-- What to catch next to level Cooking, once what's in the bags is cooked: fish whose recipe still
-- gives points there, in waters your Fishing is enough for.

-- Found inside clams, not caught: no zone to send you to for them.
local FROM_CLAMS = { [5504] = true, [7974] = true }
local GUESS_SHARE = 0.1 -- a zone the fish is listed in, with no odds known
local FEW_CATCHES = 30  -- of your own, before a zone's share is taken from them
local SUGGESTIONS = 3

-- A fish's share of the catches in a zone (0 to 1): your own, else Forever's players', else
-- Classic's odds, else a guess.
local function ZoneShare(fishID, zone)
	local mine = OneCastCharDB and OneCastCharDB.zoneStats and OneCastCharDB.zoneStats[zone]
	if mine and (mine.catches or 0) >= FEW_CATCHES then
		local item = mine.items and mine.items[fishID]
		return math.min(1, (item and item.count or 0) / mine.catches)
	end
	local share = ns.Atlas and ns.Atlas.ItemShare(fishID, zone)
	if share then
		return share
	end
	local odds = ns.ODDS and ns.ODDS[fishID]
	local pct = odds and odds.water and odds.water[zone]
	return pct and pct / 100 or GUESS_SHARE
end

-- The best zone to catch a fish in with your Fishing now, and its share there; nil if none is in
-- reach. The zone you're in if it's at least half as good as the best; else, of those nearly as
-- good as the best, the one that asks least Fishing, as it's the safest too.
local function ZoneFor(fish)
	local dungeons = {}
	for _, zone in pairs(ns.INSTANCE_ZONES or {}) do
		dungeons[zone] = true
	end
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	local theirs = faction == "Alliance" and "H" or faction == "Horde" and "A" or nil
	local list, best, seen = {}, 0, {}
	local function Consider(zone)
		if seen[zone] or dungeons[zone] then
			return
		end
		seen[zone] = true
		local side = ns.ZONE_SIDE and ns.ZONE_SIDE[zone]
		if side and side == theirs then
			return
		end
		local status = ns.Stats.ZoneStatus(zone)
		if status.kind ~= "ok" then
			return
		end
		local share = ZoneShare(fish.id, zone)
		if side and theirs and side == theirs:lower() then
			share = share / 2
		end
		if share > 0 then
			list[#list + 1] = { zone = zone, share = share, needed = status.needed }
			best = math.max(best, share)
		end
	end
	for _, zone in ipairs(fish.zones or {}) do
		Consider(zone)
	end
	for _, extra in ipairs(fish.more or {}) do
		Consider(extra[1])
	end
	local here = ns.Stats.CurrentZone and ns.Stats.CurrentZone()
	local pick
	for _, z in ipairs(list) do
		if z.zone == here and z.share >= best * 0.5 then
			return z.zone, z.share
		end
		if z.share >= best * 0.75 and (not pick or z.needed < pick.needed
			or (z.needed == pick.needed and z.share > pick.share)) then
			pick = z
		end
	end
	if pick then
		return pick.zone, pick.share
	end
end

-- Up to three fish to catch next, best first: { spell, fish, zone, chance (of a point a cook, at
-- the Cooking you'll have once the bags are cooked), known }. Empty with nothing to suggest: no
-- Cooking or Fishing, at a cap, or no fish that helps in reach.
function Cooking.FishNext()
	local out = {}
	local p = Cooking.Plan()
	local fishing = ns.Stats and ns.Stats.FishingSkill and ns.Stats.FishingSkill()
	if not (p and fishing) then
		return out
	end
	local rank = math.floor(p.rank + p.gain)
	if rank >= TOP_COOKING or (p.cap and rank >= p.cap) then
		return out
	end
	local taken = {}
	for _, l in ipairs(p.learn) do
		taken[l.fish] = true -- in the bags already, and listed as a recipe to learn
	end
	local byFish = {}
	for spell, r in pairs(Cooking.RECIPES) do
		local reagent = FishOf(r[3])
		local fish = ns.FISH_BY_ID and ns.FISH_BY_ID[reagent[1]]
		-- One fish a cook: the feasts take a dozen, with more besides.
		if fish and reagent[2] == 1 and not fish.event and not FROM_CLAMS[fish.id] and not taken[fish.id] then
			local _, chance = Cooking.Difficulty(spell, rank)
			local known = Cooking.Known(spell)
			if chance > 0 and (known or rank >= Cooking.SKILLUP[spell][1] - LEARN_BEFORE) then
				local worth = known and chance or chance / 2
				local old = byFish[fish.id]
				if not old or worth > old.worth or (worth == old.worth and spell < old.spell) then
					byFish[fish.id] = { spell = spell, fish = fish.id, chance = chance, known = known, worth = worth, data = fish }
				end
			end
		end
	end
	for _, s in pairs(byFish) do
		local zone, share = ZoneFor(s.data)
		if zone then
			s.zone, s.score = zone, s.worth * share
			out[#out + 1] = s
		end
	end
	table.sort(out, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.fish < b.fish
	end)
	for i = #out, SUGGESTIONS + 1, -1 do
		out[i] = nil
	end
	return out
end

-- For the Plan page (Plan.lua): the recipes that give points at the Cooking you'll have once the
-- bags are cooked, { rank, cap, { spell, fish, product, known }, ... }. Only those you know, or if
-- none of them help, those you could learn now. Nil and why not, in words, with nothing to level.
function Cooking.Levelling()
	local p = Cooking.Plan()
	if not p then
		return nil, L["You haven't learned Cooking."]
	end
	local rank = math.floor(p.rank + p.gain)
	if rank >= TOP_COOKING then
		return nil, L["Your Cooking is as high as it goes. Pick another goal."]
	elseif p.cap and rank >= p.cap then
		return nil, L["Your Cooking is at its cap. Learn the next rank first: Fisherman's journey says where."]
	end
	local known, learn = {}, {}
	for spell, r in pairs(Cooking.RECIPES) do
		local reagent, levels = FishOf(r[3]), Cooking.SKILLUP[spell]
		if ns.FISH_BY_ID[reagent[1]] and reagent[2] == 1 and levels and rank < levels[2] then
			local entry = { spell = spell, fish = reagent[1], product = r[1], known = Cooking.Known(spell) }
			if entry.known then
				known[#known + 1] = entry
			elseif rank >= levels[1] - LEARN_BEFORE then
				learn[#learn + 1] = entry
			end
		end
	end
	local list = #known > 0 and known or learn
	table.sort(list, function(a, b)
		return a.spell < b.spell
	end)
	list.rank, list.cap = rank, math.min(p.cap or TOP_COOKING, TOP_COOKING)
	return list
end

-- The fish recipes you've yet to learn, the lowest Cooking first: { spell, fish, product, needs }.
function Cooking.Unlearned()
	local list = {}
	for spell, r in pairs(Cooking.RECIPES) do
		if not Cooking.Known(spell) then
			local id, needs = FishOf(r[3])[1], nil
			for _, recipe in ipairs(ns.FISH_BY_ID and ns.FISH_BY_ID[id] and ns.FISH_BY_ID[id].recipes or {}) do
				needs = recipe[1] == spell and recipe[4] or needs
			end
			list[#list + 1] = { spell = spell, fish = id, product = r[1], needs = needs or 0 }
		end
	end
	table.sort(list, function(a, b)
		if (a.needs == 0) ~= (b.needs == 0) then
			return b.needs == 0 -- not known: last
		elseif a.needs ~= b.needs then
			return a.needs < b.needs
		end
		return a.spell < b.spell
	end)
	return list
end

-- For Fisherman's journey: the fish recipes that still give points at your Cooking, those you know first
-- and the surest first: { spell, fish, product, known, chance, color }. Then the ones you could learn now.
function Cooking.PointRecipes(rank)
	local list = {}
	for spell, r in pairs(Cooking.RECIPES) do
		local levels = Cooking.SKILLUP[spell]
		local color, chance = Cooking.Difficulty(spell, rank)
		local known = Cooking.Known(spell)
		if levels and chance > 0 and (known or rank >= levels[1] - LEARN_BEFORE) then
			list[#list + 1] = { spell = spell, fish = FishOf(r[3])[1], product = r[1], known = known, chance = chance, color = color }
		end
	end
	table.sort(list, function(a, b)
		if a.known ~= b.known then
			return a.known
		elseif a.chance ~= b.chance then
			return a.chance > b.chance
		end
		return a.spell < b.spell
	end)
	return list
end

-- The points from cooking `counts` ({ [fishID] = how many }) with `recipes` (Cooking.Levelling), a
-- cook at a time, the surest point first and of those the recipe that goes grey soonest. Returns
-- them and what was cooked: { { fish, product, known, points }, ... }.
function Cooking.PointsFrom(counts, recipes)
	local left, points, by, cooks = {}, 0, {}, {}
	for _, r in ipairs(recipes) do
		left[r.fish] = counts[r.fish]
	end
	while recipes.rank + points < recipes.cap do
		local rank, best, bestChance = math.floor(recipes.rank + points), nil, 0
		for _, r in ipairs(recipes) do
			if (left[r.fish] or 0) >= 1 then
				local _, chance = Cooking.Difficulty(r.spell, rank)
				if chance > bestChance or (best and chance == bestChance
					and Cooking.SKILLUP[r.spell][2] < Cooking.SKILLUP[best.spell][2]) then
					best, bestChance = r, chance
				end
			end
		end
		if not best then
			break
		end
		left[best.fish], points = left[best.fish] - 1, points + bestChance
		local entry = by[best.spell]
		if not entry then
			entry = { fish = best.fish, product = best.product, known = best.known, points = 0 }
			by[best.spell] = entry
			cooks[#cooks + 1] = entry
		end
		entry.points = entry.points + bestChance
	end
	return math.min(points, recipes.cap - recipes.rank), cooks
end

-- A suggestion in words, for its row's tooltip.
local function FishNextNote(s)
	local text = string.format(L["Catch %s in %s for your Cooking: your Fishing is enough there."], ItemName(s.fish), s.zone)
		.. " " .. (s.chance >= 1 and L["Each one you cook gives a point."]
			or string.format(L["About %d%% of cooks give a point."], math.max(1, math.floor(s.chance * 100 + 0.5))))
	for _, reagent in ipairs(Cooking.RECIPES[s.spell][3]) do
		if reagent[1] ~= s.fish then
			text = text .. "\n" .. string.format(L["Also takes %d %s."], reagent[2], ItemName(reagent[1]))
		end
	end
	if not s.known then
		text = text .. "\n" .. L["You don't know this recipe yet."]
	end
	local hours = ns.Biting and ns.Biting.Describe(s.fish)
	if hours then
		text = text .. "\n" .. hours
	end
	return text
end

local function Wanted()
	return not (ns.db and ns.db.cookHints == false)
end

-- "about 12 Cooking skill-ups in your bags", for the session summary; nil when there are none.
function Cooking.SummaryText()
	local p = Wanted() and Cooking.Plan()
	local points = p and math.floor(p.gain + 0.5) or 0
	if points < 1 then
		return nil
	end
	return string.format(points == 1 and L["about %d Cooking skill-up in your bags"] or L["about %d Cooking skill-ups in your bags"], points)
end

-- The stats window's Cooking row, with the plan on hover; nil when there's nothing to say.
function Cooking.SessionRow()
	local p = Wanted() and Cooking.Plan()
	if not p then
		return nil
	end
	-- At 300 Cooking is done for good: the row is the money in cooking what's in the bags, or
	-- nothing, so as not to take a line from the session.
	if p.rank >= TOP_COOKING then
		if p.profitTotal < 1 then
			return nil
		end
		local Short = ns.Stats.ShortGold
		return { L["Cooking"], COLORS.green .. string.format(L["cook for +%s"], Short(p.profitTotal)) .. "|r", {
			click = function()
				ns.Stats.ShowCookList(true)
			end,
			tip = function(tooltip)
				tooltip:SetText(L["Cook your catch"])
				tooltip:AddLine(string.format(L["Your Cooking is at %d, the highest there is: these fish in your bags sell for more cooked."],
					p.rank), 1, 1, 1, true)
				tooltip:AddLine(" ")
				for i, c in ipairs(p.profit) do
					if i > 8 then
						break
					end
					local product = Cooking.RECIPES[c.spell][1]
					local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(product)
					tooltip:AddDoubleLine((icon and ("|T" .. icon .. ":14:14|t ") or "") .. c.count .. " x " .. ItemName(product),
						"+" .. Short(c.more), 1, 1, 1, 0.12, 1, 0)
				end
				tooltip:AddLine(" ")
				tooltip:AddLine(L["Click: the list, with Cook next"], 0.6, 0.8, 1)
			end,
		} }
	end
	-- Below that, at your rank's cap nothing gives a point until you train the next rank.
	if p.cap and p.rank >= p.cap then
		return { L["Cooking"], COLORS.grey .. string.format(L["at %d"], p.cap) .. L[": train to go higher|r"] }
	end
	local points = math.floor(p.gain + 0.5)
	local nextFish = Cooking.FishNext()
	if points < 1 and #p.learn == 0 and #nextFish == 0 then
		return nil
	end
	local value = points >= 1 and (COLORS.green .. string.format(points == 1 and L["about %d skill-up in your bags"]
		or L["about %d skill-ups in your bags"], points) .. "|r") or (COLORS.grey .. (#p.learn > 0 and L["recipes to learn|r"] or L["fish to catch for it|r"]))
	return { L["Cooking"], value, {
		click = function()
			if ns.Stats and ns.Stats.ShowCookList then
				ns.Stats.ShowCookList(true)
			end
		end,
		tip = function(tooltip)
			tooltip:SetText(L["Cook your catch"])
			tooltip:AddDoubleLine(L["Your Cooking"], p.cap and string.format("%d / %d", p.rank, p.cap) or tostring(p.rank),
				1, 0.82, 0, 1, 1, 1)
			if #p.cooks > 0 then
				tooltip:AddLine(" ")
				local rank = p.rank
				for _, c in ipairs(p.cooks) do
					local color = Cooking.Difficulty(c.spell, rank)
					local product = Cooking.RECIPES[c.spell][1]
					local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(product)
					tooltip:AddDoubleLine((icon and ("|T" .. icon .. ":14:14|t ") or "") .. (COLORS[color] or "")
						.. c.count .. " x " .. ItemName(product) .. "|r", string.format(c.gain >= 0.95 and "+%.0f" or "+%.1f", c.gain), 1, 1, 1, 0.12, 1, 0)
					rank = rank + c.gain
				end
			end
			for i, s in ipairs(p.short) do
				if i == 1 then
					tooltip:AddLine(" ")
				end
				if i > 3 then
					break
				end
				tooltip:AddLine(string.format(L["%d more %s would cook your other %d %s."], s.count, ItemName(s.itemID),
					s.fishCount, ItemName(s.fish)), 1, 0.5, 0.25, true)
			end
			for i, l in ipairs(p.learn) do
				if i == 1 then
					tooltip:AddLine(" ")
				end
				if i > 3 then
					break
				end
				tooltip:AddLine(string.format(L["Learn %s to cook your %d %s for skill-ups."], ItemName(Cooking.RECIPES[l.spell][1]),
					l.count, ItemName(l.fish)), 0.6, 0.8, 1, true)
			end
			for i, s in ipairs(nextFish) do
				if i == 1 then
					tooltip:AddLine(" ")
					tooltip:AddLine(L["Fish for next"], 1, 0.82, 0)
				end
				tooltip:AddDoubleLine(ItemName(s.fish), s.zone, 1, 1, 1, 0.7, 0.7, 0.7)
			end
			tooltip:AddLine(" ")
			tooltip:AddLine(L["Orange always gives a point; yellow and green give one less often, and grey none. Cook at a fire."],
				0.8, 0.8, 0.8, true)
			tooltip:AddLine(" ")
			tooltip:AddLine(L["Click: the list, with Cook next"], 0.6, 0.8, 1)
		end,
	} }
end

-- Where the other things a recipe takes are sold: the game's own vendors, the same everywhere.
local SOLD = {
	[2678] = "spice", [2692] = "spice", [3713] = "spice", -- Mild, Hot and Soothing Spices
	[159] = "drink", [1179] = "drink",                     -- Refreshing Spring Water, Ice Cold Milk
}
local SOLD_TEXT = {
	spice = L["Sold by cooking and trade supplies vendors."],
	drink = L["Sold by innkeepers and food and drink vendors."],
}

-- What a cook of `spell` is worth: its product's price, and the price of what it takes.
local function CookWorth(spell, count)
	local Price = ns.Stats and ns.Stats.ItemPrice
	local r = Cooking.RECIPES[spell]
	local each = Price and Price(r[1])
	return each and each * r[2] * count or nil
end

-- "Cook your catch" as the session list: each recipe in the plan in its skill-up colour, what's
-- short, recipes worth learning and fish to catch next, as { id, name, label, icon, right, note } rows; the list's
-- title, and what it says when it's empty.
function Cooking.ListRows()
	local p = Cooking.Plan()
	if not p then
		return {}, L["Cook your catch"], L["You haven't learned Cooking."]
	end
	local title = L["Cook your catch"] .. "  |cff9d9d9d" .. (p.cap and string.format("%d / %d", p.rank, p.cap) or p.rank) .. "|r"
	if p.rank >= TOP_COOKING then
		local rows, Short = {}, ns.Stats and ns.Stats.ShortGold
		for _, c in ipairs(p.profit) do
			local product = Cooking.RECIPES[c.spell][1]
			rows[#rows + 1] = { id = product, name = ItemName(product), label = ItemName(product),
				icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(product),
				right = string.format("x%d", c.count) .. (Short and (COLORS.green .. "  +" .. Short(c.more) .. "|r") or ""),
				note = string.format(L["Cook %d from your %d %s: worth %s more than selling them raw."], c.count, c.fishCount,
					ItemName(c.fish), Short and Short(c.more) or "?") }
		end
		return rows, title, string.format(L["Your Cooking is at %d, the highest there is, and no fish in your bags sells for more cooked."], p.rank)
	end
	if p.cap and p.rank >= p.cap then
		return {}, title, string.format(L["Your Cooking is at %d, its cap: train the next rank to go higher."], p.cap)
	end
	local rows = {}
	local rank = p.rank
	local Short = ns.Stats and ns.Stats.ShortGold
	for _, c in ipairs(p.cooks) do
		local r = Cooking.RECIPES[c.spell]
		local color = Cooking.Difficulty(c.spell, math.floor(rank))
		local fish = FishOf(r[3])
		local worth = CookWorth(c.spell, c.count)
		rows[#rows + 1] = { id = r[1], name = ItemName(r[1]), label = (COLORS[color] or "") .. ItemName(r[1]) .. "|r",
			icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(r[1]),
			right = string.format("x%d", c.count) .. COLORS.green .. string.format(c.gain >= 0.95 and "  +%.0f" or "  +%.1f", c.gain)
				.. "|r" .. (worth and Short and ("  " .. Short(worth)) or ""),
			note = string.format(L["Cook %d from your %d %s: about +%s Cooking."], c.count, c.count * fish[2], ItemName(fish[1]),
				string.format(c.gain >= 0.95 and "%.0f" or "%.1f", c.gain)) }
		rank = rank + c.gain
	end
	for _, sh in ipairs(p.short) do
		local kind = SOLD[sh.itemID]
		rows[#rows + 1] = { id = sh.itemID, name = ItemName(sh.itemID), label = COLORS.orange .. ItemName(sh.itemID) .. "|r",
			icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(sh.itemID),
			right = string.format(L["need %d"], sh.count),
			note = string.format(L["%d more %s would cook your other %d %s."], sh.count, ItemName(sh.itemID), sh.fishCount,
				ItemName(sh.fish)) .. (kind and ("\n" .. L[SOLD_TEXT[kind]]) or "") }
	end
	for _, l in ipairs(p.learn) do
		local product = Cooking.RECIPES[l.spell][1]
		rows[#rows + 1] = { id = product, name = ItemName(product), label = "|cff99ccff" .. ItemName(product) .. "|r",
			icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(product), right = "|cff99ccff" .. L["learn|r"],
			note = string.format(L["Learn %s to cook your %d %s for skill-ups."], ItemName(product), l.count, ItemName(l.fish)) }
	end
	for _, s in ipairs(Cooking.FishNext()) do
		rows[#rows + 1] = { id = s.fish, name = ItemName(s.fish),
			icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(s.fish),
			right = COLORS.grey .. string.format(L["catch in %s|r"], s.zone), note = FishNextNote(s) }
	end
	return rows, title, L["Nothing in your bags gives Cooking skill-ups with the recipes you know."]
end

-- Cook next: one cook of the plan's first recipe, through your Cooking window. One press, one
-- cook, like the cast key; never on its own. The window has to be open (at a fire): OneCast
-- never opens it itself, as a game window opened from an addon's code can leave the game's
-- controller bindings blocked. The game's own crafting call, nothing of its interface's.
local COOKING_LINE = 185

local function CookingWindowOpen()
	local ui = C_TradeSkillUI
	if not (ui and ui.GetBaseProfessionInfo) then
		return false
	end
	local ok, info = pcall(ui.GetBaseProfessionInfo)
	return ok and type(info) == "table" and (info.professionID == COOKING_LINE or info.parentProfessionID == COOKING_LINE)
		and (not ui.IsTradeSkillReady or ui.IsTradeSkillReady()) or false
end

-- The recipe Cook next would cook now, or nil.
function Cooking.NextCook()
	local p = Cooking.Plan()
	local first = p and (p.rank >= TOP_COOKING and p.profit[1] or p.cooks[1])
	return first and first.spell or nil
end

function Cooking.CookNext()
	if InCombatLockdown() then
		return
	end
	local spell = Cooking.NextCook()
	if not spell then
		local p = Cooking.Plan()
		ns.Print(p and p.rank >= TOP_COOKING and L["nothing worth cooking: no fish in your bags sells for more cooked with the recipes you know."]
			or L["nothing to cook for skill-ups: no fish in your bags gives points with the recipes you know."])
		return
	end
	local ui = C_TradeSkillUI
	if not (ui and ui.CraftRecipe) then
		ns.Print(L["Cook next can't cook on this version of the game: cook from your Cooking window."])
		return
	end
	if not CookingWindowOpen() then
		ns.Print(L["open your Cooking window at a fire first, then Cook next cooks one at a time."])
		return
	end
	local ok = pcall(ui.CraftRecipe, spell, 1)
	if not ok then
		ns.Print(L["Cook next couldn't cook: cook from your Cooking window."])
	end
end

function OneCast_CookNext()
	Cooking.CookNext()
end

-- The recipes your Cooking or Fishing window lists as learned, remembered for this character: only the
-- fish and camp recipes OneCast knows, and only read, never changed. The game's current trade skill
-- window, or Classic's.
local function ReadCookingWindow()
	local camp = ns.Camp and ns.Camp.RECIPES or {}
	if not OneCastCharDB then
		return
	end
	local seen = OneCastCharDB.cookRecipes or {}
	local found = false
	local ui = C_TradeSkillUI
	if ui and ui.GetAllRecipeIDs and ui.GetRecipeInfo then
		local ok, ids = pcall(ui.GetAllRecipeIDs)
		for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
			if Cooking.RECIPES[id] or camp[id] then
				local okInfo, info = pcall(ui.GetRecipeInfo, id)
				if okInfo and type(info) == "table" and info.learned then
					seen[id], found = true, true
				end
			end
		end
	end
	if GetNumTradeSkills and GetTradeSkillRecipeLink then
		for i = 1, GetNumTradeSkills() or 0 do
			local link = GetTradeSkillRecipeLink(i)
			local id = type(link) == "string" and tonumber(link:match("enchant:(%d+)"))
			if id and (Cooking.RECIPES[id] or camp[id]) then
				seen[id], found = true, true
			end
		end
	end
	if found then
		OneCastCharDB.cookRecipes = seen
		stale = true
		if ns.Camp then
			ns.Camp.PaintPage()
		end
	end
end

-- What cooking a fish is worth is in the plan too, so new prices make it again.
function Cooking.PricesChanged()
	stale = true
end

-- Worked out again when the bags, skills or recipes change.
local watch = CreateFrame("Frame")
ns.RegisterAnyEvent(watch, { "BAG_UPDATE_DELAYED" })
ns.RegisterAnyEvent(watch, { "SKILL_LINES_CHANGED" })
ns.RegisterAnyEvent(watch, { "LEARNED_SPELL_IN_SKILL_LINE", "LEARNED_SPELL_IN_TAB" })
ns.RegisterAnyEvent(watch, { "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_UPDATE" })
ns.RegisterAnyEvent(watch, { "TRADE_SKILL_SHOW" })
watch:SetScript("OnEvent", function(_, event)
	stale = true
	if type(event) == "string" and event:find("^TRADE_SKILL") then
		ReadCookingWindow()
	end
end)
