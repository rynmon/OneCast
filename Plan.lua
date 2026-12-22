-- Plan my session: say what you're after (gold, Cooking, Fishing or new catches) and the page names
-- a zone for it, what an hour there should bring, what to take and where your best spot is.
--
-- Everything is worked out from what OneCast knows already. What bites in a zone: your own catches
-- once there are enough, else Forever's players' reports (the atlas), else Classic's odds. How fast:
-- your pace there, else your usual one, else a typical one. The page says which it used. It's worked
-- out when the page opens and when something it uses changes, never while the page is shut.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Plan = {}
ns.Plan = Plan

local TYPICAL_RATE = 120   -- catches an hour, until you've fished enough to have a pace
local ENOUGH_TIME = 600    -- seconds of fishing before a pace is yours
local OWN_TIME = 900       -- seconds in a zone before what you've made there an hour is worth saying
local ENOUGH_CATCHES = 30  -- of your own in a zone, before its shares are taken from them
local SPOT_TIME = 300      -- seconds at a spot before its pace counts
local GUESS_SHARE = 0.001  -- a catch listed in a zone with no odds known
local STAY = 0.8           -- the zone you're in wins if it's this nearly as good as the best
local LEVEL_MARGIN = 5     -- a zone that starts further above your level than this is left out
local TOP_FISHING = 300    -- nothing trains past Artisan
local FIRST_WATERS = 25    -- what the starting zones need: where you begin, though some get away

-- What you can be after. `key` is saved per character (OneCastCharDB.planGoal).
Plan.GOALS = ns.Retranslate({
	{ key = "gold", label = L["Money"], icon = "Interface\\Icons\\INV_Misc_Coin_01",
		tip = L["The zone whose catch is worth most, sold at auction if you have a price addon, else to a vendor."] },
	{ key = "cooking", label = L["Cooking skill"], icon = "Interface\\Icons\\INV_Misc_Food_15",
		tip = L["The zone whose fish give you the most Cooking points, with the recipes you know."] },
	{ key = "skill", label = L["Fishing skill"], icon = "Interface\\Icons\\Trade_Fishing",
		tip = L["Fishing rises as fast in any water where no fish get away. So this stays where you are if it can, else picks the zone whose catch is worth most."] },
	{ key = "new", label = L["New catches"], icon = "Interface\\Icons\\INV_Misc_Book_09",
		tip = L["The zone with the best chance of something none of your characters has caught."] },
	{ key = "trunks", label = L["Trunk pools"], icon = "Interface\\Icons\\INV_Box_01",
		tip = L["The zones whose wreckage holds the best trunks, Mithril Bound ones above all. The route passes only the places that wreckage can appear."] },
})

local function CharDB()
	return OneCastCharDB or {}
end

-- The goal chosen, or the likeliest one: Fishing while it can still rise, then gold.
function Plan.Goal()
	local chosen = CharDB().planGoal
	for _, goal in ipairs(Plan.GOALS) do
		if goal.key == chosen then
			return chosen
		end
	end
	local rank, maxRank = ns.Stats.FishingSkill()
	return rank and rank < (maxRank or TOP_FISHING) and "skill" or "gold"
end

-- What you'd fish with ----------------------------------------------------------------------------

-- Your Fishing with the pole and outfit OneCast would put on, and the lures and food in your bags
-- that could be added (none of a kind that's on already, as it's counted).
local function Tackle()
	local rank, maxRank, modifier = ns.Stats.FishingSkill()
	if not rank then
		return nil
	end
	local t = { rank = rank, maxRank = maxRank or TOP_FISHING, skill = rank + (modifier or 0), lures = {}, foods = {} }
	if ns.db and ns.db.fishingOutfit then
		for _, pick in pairs(ns.Gear.FindOutfit()) do
			t.skill = t.skill + math.max(0, pick.gain or 0)
		end
	end
	if not ns.Lure.MainHandPole() then
		local pole = ns.Gear.BestPole()
		t.skill = t.skill + (pole and pole.bonus or 0)
	end
	if not ns.Lure.IsActive() then
		for _, lure in ipairs(ns.Lure.LIST) do
			local count = ns.Lure.Count(lure)
			if count > 0 and ns.Lure.SkillOK(lure) then
				t.lures[#t.lures + 1] = { id = lure.id, name = ns.Lure.Name(lure), bonus = lure.bonus, count = count,
					needed = lure.worn and 1 or math.ceil(60 / lure.minutes) }
			end
		end
	end
	if not ns.Food.Active() then
		for _, food in ipairs(ns.Food.LIST) do
			local count = ns.Food.Count(food)
			if count > 0 then
				t.foods[#t.foods + 1] = { id = food[1], name = ns.Food.Name(food), bonus = food[2], count = count,
					needed = math.ceil(60 / ns.Food.MINUTES) }
			end
		end
	end
	local function Smallest(a, b)
		if a.bonus ~= b.bonus then
			return a.bonus < b.bonus
		end
		return a.count > b.count
	end
	table.sort(t.lures, Smallest)
	table.sort(t.foods, Smallest)
	return t
end

-- The Fishing a zone needs for no fish to get away: its listed level, or more if fish got away from you at
-- that. Nil if it isn't known.
function Plan.Needed(zone)
	local status = zone and ns.Stats.ZoneStatus(zone)
	local needed = status and status.needed
	if status and status.escapeSkill then
		needed = math.max(needed or 0, status.escapeSkill + 1)
	end
	return needed
end

-- Your Fishing as it would be with no lure on, for the tackle box; nil before you've learned it.
function Plan.SkillWithoutLure()
	local t = Tackle()
	local lure = t and ns.Lure.IsActive() and ns.Lure.Shown()
	return t and t.skill - (lure and lure.bonus or 0)
end

-- The least that closes a gap of `short`: a food, a lure, or both. Nil if nothing in the bags does.
local function Cover(t, short)
	for _, list in ipairs({ t.foods, t.lures }) do
		for _, item in ipairs(list) do
			if item.bonus >= short then
				return { item }
			end
		end
	end
	for _, lure in ipairs(t.lures) do
		for _, food in ipairs(t.foods) do
			if lure.bonus + food.bonus >= short then
				return { lure, food }
			end
		end
	end
end

-- Whether no fish would get away in a zone: the Fishing it needs (nil if only your own catches say
-- so) and what to put on for it. Nil if it's out of reach, or not known well enough to send you.
-- The starting zones are always in reach: a new fisher has nowhere easier (`short`).
local function Reach(zone, t)
	local status = ns.Stats.ZoneStatus(zone)
	local needed = status.needed
	if not needed and status.kind ~= "clear" and status.kind ~= "outgrown" then
		return nil
	end
	-- Fish got away at this skill, whatever the listed level says.
	if status.escapeSkill then
		needed = math.max(needed or 0, status.escapeSkill + 1)
	end
	local short = (needed or 0) - t.skill
	if short <= 0 then
		return { needed = needed, bring = {} }
	end
	local bring = Cover(t, short)
	if not bring and needed > FIRST_WATERS then
		return nil
	end
	return { needed = needed, bring = bring or {}, short = not bring }
end

-- What bites ----------------------------------------------------------------------------------------

-- Not a contest's fish, nor one whose hours or season say it won't (Biting.lua).
local function BitesNow(fish)
	return not fish.event and ns.Biting.Weight(fish.id) > 0
end

-- Each zone's catch by Classic's odds, as shares of a catch: zone -> { [itemID] = share }. A zone
-- with coast and inland water has both lists in the odds, each adding up to 100, so it's brought
-- back to one: as if you fished them by halves. Built once.
local oddsByZone
local function Odds(zone)
	if not oddsByZone then
		oddsByZone = {}
		local total = {}
		for id, odds in pairs(ns.ODDS or {}) do
			for name, pct in pairs(odds.water or {}) do
				oddsByZone[name] = oddsByZone[name] or {}
				oddsByZone[name][id] = pct / 100
				total[name] = (total[name] or 0) + pct / 100
			end
		end
		for name, shares in pairs(oddsByZone) do
			if total[name] > 1 then
				for id, share in pairs(shares) do
					shares[id] = share / total[name]
				end
			end
		end
	end
	return oddsByZone[zone]
end

-- What a catch in a zone brings, { [itemID] = how many a catch }, and whose numbers they are: "you",
-- "players" or "classic". Nil with nothing known. `ignoreMine`: not yours, for what you haven't
-- caught, which your own catches can only say never bites.
local function Mix(zone, ignoreMine)
	local mix, source = {}, nil
	local mine = CharDB().zoneStats and CharDB().zoneStats[zone]
	local z = ns.Atlas and ns.Atlas.Zone(zone)
	-- This is open water, so what you caught from pools comes out of yours.
	local pools = mine and mine.ways and mine.ways.pools
	local catches = mine and (mine.catches or 0) - (pools and pools.catches or 0) or 0
	if not ignoreMine and catches >= ENOUGH_CATCHES then
		source = "you"
		-- What came out of the trunks you opened, in their place; or with pools' taken out, the trunks
		-- themselves, as there's no telling which of them were opened.
		for id, item in pairs(pools and mine.items or ns.Stats.Worth(mine)) do
			local count = item.count - (pools and pools.items[id] and pools.items[id].count or 0)
			if count > 0 then
				mix[id] = count / catches
			end
		end
	elseif z and z.items and (z.catches or 0) >= ENOUGH_CATCHES then
		source = "players"
		for id, count in pairs(z.items) do
			mix[id] = count / z.catches
		end
	elseif Odds(zone) then
		source = "classic"
		local fish = 1 + ns.Lure.ExtraFish() -- your own catches have Luremaster's extra fish in them already
		for id, share in pairs(Odds(zone)) do
			mix[id] = share * fish
		end
	end
	if not source then
		return nil
	end
	local before, after = 0, 0
	for id, share in pairs(mix) do
		local fish = ns.FISH_BY_ID[id]
		before = before + share
		if fish then
			-- More or fewer at this hour. Players' reports are recent, so the season's in them already;
			-- yours were made at the hours you fish, so only one that isn't biting at all goes.
			local weight = fish.event and 0 or ns.Biting.Weight(id, source == "players")
			if weight == 0 then
				share = nil
			elseif source ~= "you" then
				share = share * weight
			end
		end
		mix[id] = share
		after = after + (share or 0)
	end
	-- A cast still catches something: what isn't biting leaves room for the rest.
	if source ~= "you" and after > 0 then
		for id, share in pairs(mix) do
			mix[id] = share * before / after
		end
	end
	return mix, source
end
Plan.Mix = Mix

-- Catches an hour, from a zone's totals or your all-time ones; nil without enough to go by. In open water
-- alone once there's enough of that, if you've fished pools: the way between those isn't casting.
local function PaceOf(totals)
	local ways = totals and totals.ways
	local open = ways and ways.pools and ways.open
	if open and open.time >= ENOUGH_TIME and open.catches > 0 then
		return open.catches / open.time * 3600
	elseif totals and (totals.activeTime or 0) >= ENOUGH_TIME and (totals.catches or 0) > 0 then
		return totals.catches / totals.activeTime * 3600
	end
end

-- Catches an hour in a zone, and whose pace it is: "here", "usual" or "typical".
local function Pace(zone)
	local db = CharDB()
	local here = PaceOf(db.zoneStats and db.zoneStats[zone])
	if here then
		return here, "here"
	end
	local usual = PaceOf(db.lifetime)
	if usual then
		return usual, "usual"
	end
	return TYPICAL_RATE, "typical"
end
Plan.Pace = Pace

-- Your best spot in a zone by pace that the map can show, or nil.
local function BestSpot(zone)
	local here = CharDB().zoneStats and CharDB().zoneStats[zone]
	local best
	for name, spot in pairs(here and here.spots or {}) do
		if (spot.activeTime or 0) >= SPOT_TIME and spot.mapID and spot.x and spot.y then
			local rate = (spot.catches or 0) / spot.activeTime * 3600
			if not best or rate > best.rate then
				best = { name = name, rate = rate, mapID = spot.mapID, x = spot.x, y = spot.y }
			end
		end
	end
	return best
end

-- The goals -----------------------------------------------------------------------------------------
-- Each takes a zone's plan so far (zone, rate) and fills in `value` (what an hour brings, in the
-- goal's own measure), `mix` (whose numbers) and `rows` (what you'd catch, best first: { id, count,
-- right, note, sort }). One that returns false leaves the zone out.

local function Money(copper)
	return ns.Stats.ShortGold(math.floor(copper + 0.5))
end

local function BestFirst(a, b)
	if a.sort ~= b.sort then
		return a.sort > b.sort
	end
	return a.id < b.id
end

-- What one of an item is worth: a trunk or crate you've opened, what yours held on average; anything
-- else, what it sells for. Each is priced once a plan, as price addons can be slow.
local function Pricer(work)
	local prices = {}
	local function Price(id)
		if not prices[id] then
			prices[id] = 0 -- while it's worked out: a container can't hold itself
			local inside = ns.Routes.ContainerWorth(id, Price)
			if inside then
				prices[id] = inside
			else
				local v = ns.Stats.Value({ [id] = { count = 1 } })
				prices[id] = v.auction
				work.loading = work.loading or v.loading
				work.priced = work.priced or v.priced
			end
		end
		return prices[id]
	end
	return Price
end

-- Adds an hour's items ({ [itemID] = how many }) to a plan's rows, and returns what they're worth.
local function AddWorth(p, items, work)
	local gold = 0
	p.rows = {}
	for id, count in pairs(items) do
		local price = work.Price(id)
		gold = gold + price * count
		p.rows[#p.rows + 1] = { id = id, count = count, sort = price * count, worth = price * count, right = price > 0 and Money(price * count) or "" }
	end
	table.sort(p.rows, BestFirst)
	return gold
end

-- An hour's catch in open water and its worth.
local function FillOpen(p, work)
	local mix, source = Mix(p.zone)
	if not mix then
		return false
	end
	local items = {}
	for id, share in pairs(mix) do
		items[id] = share * p.rate
	end
	p.mix, p.gold = source, AddWorth(p, items, work)
	p.value = p.gold
	return true
end

-- For money: open water, or the round of the pools if that's worth more.
local function FillGold(p, work)
	local open = FillOpen(p, work)
	local mapID = ns.Book.ZoneMapID(p.zone)
	local hour = mapID and ns.Routes.Hour(mapID, p.rate)
	if hour then
		local rows = p.rows
		p.poolGold = AddWorth(p, hour.items, work)
		if open and p.gold >= p.poolGold then
			p.rows = rows
		else
			p.byPools, p.value = hour, p.poolGold
		end
	end
	return open or p.byPools ~= nil
end

-- The same in any zone at a pace: your catches against what each point takes.
local function FillSkill(p, work)
	if not FillOpen(p, work) then
		p.rows, p.gold = {}, 0
	end
	local rank, left, points = work.tackle.rank, p.rate, 0
	while rank < work.tackle.maxRank do
		local cost = ns.Stats.CatchesPerPoint(rank)
		if left < cost then
			break
		end
		left, rank, points = left - cost, rank + 1, points + 1
	end
	p.value = points
	return true
end

local function FillCooking(p, work)
	local mix, source = Mix(p.zone)
	if not mix then
		return false
	end
	local counts = {}
	for id, share in pairs(mix) do
		counts[id] = share * p.rate
	end
	local points, cooks = ns.Cooking.PointsFrom(counts, work.recipes)
	p.mix, p.rows, p.value = source, {}, points
	for _, c in ipairs(cooks) do
		p.rows[#p.rows + 1] = { id = c.fish, count = counts[c.fish], sort = c.points, right = string.format("+%.1f", c.points),
			note = string.format(c.known and L["Cook it into %s."] or L["Learn %s to cook it."], ns.Cooking.ItemName(c.product)) }
	end
	table.sort(p.rows, BestFirst)
	return points >= 1
end

local function FillNew(p, work)
	local mix, source = Mix(p.zone, true)
	local none = 1
	p.mix, p.rows, p.value = source, {}, 0
	for _, fish in ipairs(work.missing[p.zone] or {}) do
		local known = mix and mix[fish.id]
		local share = known or (BitesNow(fish) and GUESS_SHARE) or 0
		if share > 0 then
			-- The chance of at least one in an hour's catches.
			local chance = 1 - (1 - math.min(1, share)) ^ p.rate
			none = none * (1 - chance)
			p.value = p.value + chance
			p.rows[#p.rows + 1] = { id = fish.id, sort = chance,
				right = chance >= 0.99 and "99%" or chance >= 0.01 and string.format("%.0f%%", chance * 100) or "<1%",
				note = known and L["The chance of at least one in an hour."]
					or L["It's been caught here, but nobody knows how often, so this chance is a guess."] }
		end
	end
	p.any = 1 - none
	table.sort(p.rows, BestFirst)
	return #p.rows > 0
end

-- The zones with the best trunks: what the wrecks up at a time are worth, for how far round they are.
local FLOOR_YARDS = 2000  -- added to every loop: fishing them takes time too, however short it is
local USUAL_YARDS = 4000  -- a zone map's height, where the game won't say
local function FillTrunks(p, work)
	local t = ns.Routes.Trunks(ns.Book.ZoneMapID(p.zone), work.Price)
	if not t then
		return false
	end
	p.trunks, p.rows = t, {}
	-- What your own held, once you've opened enough, as that's what they're valued by; else Classic's odds.
	local opened, mine = ns.Routes.OwnTrunks(t.trunk)
	t.opened, t.mine = opened, mine ~= nil
	for id, entry in pairs(mine or {}) do
		local price = work.Price(id)
		p.rows[#p.rows + 1] = { id = id, name = entry.name, found = entry.count, sort = price * entry.count, worth = price * entry.count,
			right = price > 0 and Money(price) or "",
			note = string.format(L["%d from your %d trunks."], entry.count, opened) }
	end
	for _, entry in ipairs(mine and {} or ns.TRUNK_LOOT[t.trunk]) do
		local id, count, chance = entry[1], entry[2], entry[4]
		local price = work.Price(id)
		-- What one sells for, and how likely it is: not the two multiplied, which reads as a wrong price.
		p.rows[#p.rows + 1] = { id = id, name = entry[3], chance = chance, sort = chance, worth = price * count,
			right = price > 0 and Money(price) or "",
			note = string.format(L["In %d%% of trunks: %.2f a trunk, on average."], chance, count) }
	end
	table.sort(p.rows, BestFirst)
	p.value = math.max(1, t.wreck) * t.up / ((t.yards or t.length * USUAL_YARDS) + FLOOR_YARDS)
	return true
end

local FILL = { trunks = FillTrunks, gold = FillGold, skill = FillSkill, cooking = FillCooking, new = FillNew }

-- What none of your characters has caught, by zone.
local function Missing()
	local byZone = {}
	for _, fish in ipairs(ns.FISH) do
		if not fish.event and not ns.Collection.HasCaught(fish.id) then
			local seen = {}
			local function Add(zone)
				if not seen[zone] then
					seen[zone] = true
					byZone[zone] = byZone[zone] or {}
					table.insert(byZone[zone], fish)
				end
			end
			for _, zone in ipairs(fish.zones or {}) do
				Add(zone)
			end
			for _, extra in ipairs(fish.more or {}) do
				Add(extra[1])
			end
		end
	end
	return byZone
end

-- Every zone worth considering: not a dungeon, not the other faction's home, and not far above your
-- level (the zone you're in always is). `unfriendly`: the other side's levelling zones, which you
-- can reach but would rather not.
local function Zones(here)
	local skip = {}
	for _, zone in pairs(ns.INSTANCE_ZONES or {}) do
		skip[zone] = true
	end
	local faction = UnitFactionGroup and UnitFactionGroup("player")
	local theirs = faction == "Alliance" and "H" or faction == "Horde" and "A" or nil
	local level = UnitLevel and UnitLevel("player")
	local list, seen = {}, {}
	local function Add(zone)
		if not zone or seen[zone] or skip[zone] then
			return
		end
		seen[zone] = true
		local side = ns.ZONE_SIDE[zone]
		local from = ns.ZONE_MIN_LEVEL[zone]
		local home = theirs and side == theirs
		local tooHigh = from and type(level) == "number" and level + LEVEL_MARGIN < from
		if zone == here or not (home or tooHigh) then
			list[#list + 1] = { zone = zone, unfriendly = theirs and side == theirs:lower() or false }
		end
	end
	Add(here)
	for zone in pairs(ns.ZONE_FISHING_SKILL) do
		Add(zone)
	end
	for zone in pairs(CharDB().zoneStats or {}) do
		Add(zone)
	end
	return list
end

-- The zones worth considering that your Fishing can manage: { [zone] = true }.
function Plan.InReach()
	local reach, tackle = {}, Tackle()
	for _, z in ipairs(tackle and Zones() or {}) do
		reach[z.zone] = Reach(z.zone, tackle) and true or nil
	end
	return reach
end

-- The plans for a goal, best first: { goal, plans, why (in words, with no plans), loading (prices
-- still on their way), priced (an auction price was used), tackle, Price (one item's worth) }. A plan: { zone, rate, pace,
-- needed, bring, short (some will get away), mix, rows, value, gold, spot, here, unfriendly, group }.
local READY, LACKING, ENEMY = 1, 2, 3
function Plan.Build(goal)
	goal = goal or Plan.Goal()
	local out = { goal = goal, plans = {} }
	local work = { tackle = Tackle() }
	work.Price = Pricer(work)
	out.tackle, out.Price = work.tackle, work.Price
	if not work.tackle then
		out.why = L["You haven't learned Fishing yet. A fishing trainer in any city teaches it."]
		return out
	end
	if goal == "skill" and work.tackle.rank >= work.tackle.maxRank then
		out.why = work.tackle.maxRank >= TOP_FISHING and L["Your Fishing is as high as it goes. Pick another goal."]
			or L["Your Fishing is at its cap. Learn the next rank first: Fisherman's journey says where."]
		return out
	elseif goal == "cooking" then
		work.recipes, out.why = ns.Cooking.Levelling()
		if not work.recipes then
			return out
		end
	elseif goal == "new" then
		work.missing = Missing()
	end
	local here = ns.Stats.CurrentZone()
	for _, z in ipairs(Zones(here)) do
		local reach = Reach(z.zone, work.tackle)
		if reach then
			local rate, pace = Pace(z.zone)
			local p = { zone = z.zone, unfriendly = z.unfriendly, here = z.zone == here, rate = rate, pace = pace,
				needed = reach.needed, bring = reach.bring, short = reach.short }
			if FILL[goal](p, work) and p.value > 0 then
				-- The list is in groups, each best first: the zones ready to fish, then those that need a
				-- lure or food you haven't an hour's worth of, then the other side's levelling zones.
				p.group = p.unfriendly and ENEMY or READY
				for _, item in ipairs(p.bring) do
					if item.count < item.needed and p.group == READY then
						p.group = LACKING
					end
				end
				p.spot = BestSpot(z.zone)
				out.plans[#out.plans + 1] = p
			end
		end
	end
	table.sort(out.plans, function(a, b)
		if a.group ~= b.group then
			return a.group < b.group
		end
		-- The better trunk first, however few places: the trunks' item numbers go up with what's in them.
		if a.trunks and b.trunks and a.trunks.trunk ~= b.trunks.trunk then
			return a.trunks.trunk > b.trunks.trunk
		elseif a.value ~= b.value then
			return a.value > b.value
		elseif (a.gold or 0) ~= (b.gold or 0) then
			return (a.gold or 0) > (b.gold or 0)
		end
		return a.zone < b.zone
	end)
	-- No travelling for a little more: where you are goes first if it's nearly as good.
	for i = 2, #out.plans do
		local p = out.plans[i]
		if p.here and p.group == out.plans[1].group and p.value >= out.plans[1].value * STAY
			and (not p.trunks or p.trunks.trunk == out.plans[1].trunks.trunk) then
			table.insert(out.plans, 1, table.remove(out.plans, i))
			break
		end
	end
	out.loading, out.priced = work.loading, work.priced
	if #out.plans == 0 then
		out.why = goal == "new" and L["Nothing new is in reach of your Fishing right now."]
			or goal == "trunks" and L["No zone with trunk pools is in reach of your Fishing and level yet."]
			or goal == "cooking" and L["No fish in reach of your Fishing gives Cooking points with the recipes you know."]
			or L["No zone is in reach yet. Fish your starting zone for a few points first."]
	end
	return out
end

-- Whether a zone's gold is what you've really made there, not worked out from others' numbers: enough
-- of your own catches and your own pace, over the quarter of an hour the stats ask for too.
local function OwnTotals(zone)
	local mine = CharDB().zoneStats and CharDB().zoneStats[zone]
	return mine and (mine.activeTime or 0) >= OWN_TIME and mine or nil
end

local function OpenSure(p)
	return p.mix == "you" and p.pace == "here" and OwnTotals(p.zone) ~= nil
end

-- An amount, with a "~" before it if it's an estimate.
local function About(copper, sure)
	return (sure and "" or "|cff9d9d9d~|r") .. Money(copper)
end

-- What an hour of open water in a zone is worth, as text, for the Biting page: `mix` as Plan.Mix names it.
function Plan.OpenText(copper, zone, mix)
	return About(copper, OpenSure({ zone = zone, mix = mix, pace = select(2, Pace(zone)) }))
end

-- What an hour brings, in words; `short` for a list's right side. For money, only the amount.
function Plan.ValueText(goal, p, short)
	if goal == "gold" then
		return About(p.value, not p.byPools and OpenSure(p))
	elseif goal == "cooking" then
		return string.format(short and "+%.0f" or L["About +%.0f Cooking from an hour's catch"], p.value)
	elseif goal == "skill" then
		return string.format(short and "+%.0f" or L["About +%.0f Fishing an hour"], p.value)
	elseif goal == "trunks" then
		return short and About(p.trunks.wreck) or string.format(L["About %s a wreck"], Money(p.trunks.wreck))
	elseif p.value >= 1 then
		return string.format(short and "%.1f" or L["About %.1f new catches an hour"], p.value)
	end
	local chance = math.max(1, p.any * 100)
	return string.format(short and "%.0f%%" or L["About a %.0f%% chance of something new in an hour"], chance)
end

-- The page -------------------------------------------------------------------------------------------
-- The goals across the top, then three columns: the zones for the goal, best first; the one chosen, with
-- its headline numbers, buttons, facts and pools; and what you'd catch there.

local PAGE_WIDTH, EDGE, GAP = ns.UI.PAGE_WIDTH, 10, 8
local HEADER, ROW = 24, ns.UI.LINE_HEIGHT
local GOAL_HEIGHT = 36
local ZONES_WIDTH, PLAN_WIDTH = 236, 302 -- the first two columns: the third takes the rest
local TOP = GAP + GOAL_HEIGHT            -- where the columns start
local COLUMN = ns.UI.PAGE_HEIGHT - 92 - TOP -- how tall they are, inside the window's frame
local LIST_TOP = GAP + HEADER + 4        -- what's under a column's header
local NOTES = 64                         -- kept under the catch for its notes
local TILE_GAP, TILE_HEIGHT = 6, 44
local RARELY = 0.67 -- fewer an hour than this is one every two hours or more
local LITTLE = 0.02 -- a catch bringing less of the hour's worth than this goes in with the others like it
local LUCK_SHARE, LUCK_COUNT = 0.5, 10 -- one item this much of the worth, and fewer than this an hour, is luck
local FACT_ROWS, POOL_ROWS = 8, 10
-- What a zone's money comes from: its pools, or open water. PoolSmall is Pool drawn plainer, for
-- a line of text's height, where the big one's detail would only blur.
local POOLS_ICON, OPEN_ICON = "Interface\\AddOns\\OneCast\\Media\\PoolSmall", "Interface\\Icons\\Trade_Fishing"
local GREY, GOOD, GOLD, RED = "|cff9d9d9d", "|cff20ff20", "|cffffd100", "|cffff4040"
local page
local built      -- the plans on show
local picked     -- the zone clicked in the list, if not the best
local openLittle -- the catches worth little are listed one by one

local Text = ns.UI.Text

local PlaceHeader = ns.UI.PlaceHeader

-- Sets `rows` to `lines` ({ label, value, icon, tip, item, warning, hint }) from `y` down, hiding the rest.
local function PaintRows(rows, lines, parent, y)
	for i, row in ipairs(rows) do
		local line = lines[i]
		row:SetShown(line ~= nil)
		if line then
			ns.UI.SetLine(row, line.label, line.value, line.icon, line.tip, line.item)
			row.warning, row.hint = line.warning, line.hint -- the tooltip's red and blue lines, under the rest
			ns.UI.Place(row, parent, y, ROW)
			y = y + ROW
		end
	end
	return y
end

-- Sets a note's words at `y`, or hides it without any.
local function Note(fs, text, parent, y, width)
	fs:SetShown(text ~= nil)
	if not text then
		return y
	end
	fs:SetText(text)
	fs:SetWidth(width - 8)
	fs:ClearAllPoints()
	fs:SetPoint("TOPLEFT", parent, "TOPLEFT", EDGE + 4, -y - 2)
	return y + (fs:GetStringHeight() or 12) + 6
end

local PACE_TEXT = ns.Retranslate({
	here = L["Your own pace in this zone."],
	usual = L["Your usual pace: you haven't fished here long enough to have one."],
	typical = L["A typical pace, until you've fished for ten minutes."],
})
local MIX_TEXT = ns.Retranslate({
	you = L["From your own catches here."],
	players = L["From Forever players' reports."],
	classic = L["From Classic's odds: Forever's may differ."],
})

-- The plan on show: the one you clicked, else the best.
local function Shown()
	for _, p in ipairs(built and built.plans or {}) do
		if p.zone == picked then
			return p
		end
	end
	return built and built.plans[1]
end

-- Whose land the last group of zones is, and what that means.
local function Theirs()
	return UnitFactionGroup("player") == "Alliance" and (FACTION_HORDE or "Horde") or FACTION_ALLIANCE or "Alliance"
end

local function TheirLand()
	return string.format(L["%s territory: their guards will attack you, so it's lower in the list."], Theirs())
end

local function UpText(t)
	return string.format(L["about %.0f, in %d places"], math.max(1, t.up), t.places)
end

-- Your Fishing in a zone, with what the plan says to bring.
local function SkillThere(p)
	local skill = built.tackle.skill
	for _, item in ipairs(p.bring) do
		skill = skill + item.bonus
	end
	return skill
end

-- The three headline numbers: { value, caption, tooltip } each.
local function Tiles(goal, p)
	local t = p.trunks
	local first, second
	if t then
		first = { About(t.wreck), L["worth a wreck"], L["Six in ten catches from this wreckage, and a wreck is two to four catches. That's Classic's odds."] }
		second = { string.format("%.0f", math.max(1, t.up)), L["up at a time"], string.format(L["In %d places."], t.places) .. " "
			.. L["By Classic's data. Once one is fished out, another soon appears somewhere else in the zone."] }
	else
		if goal == "gold" then
			first = { Plan.ValueText(goal, p), L["worth an hour"], (p.byPools and L["The ticked pools below, following the route, by Classic's data. Other anglers on it mean fewer for you."]
				or L["Staying in one place and casting anywhere."]) }
		elseif goal == "cooking" then
			first = { Plan.ValueText(goal, p, true), L["Cooking an hour"], Plan.ValueText(goal, p) }
		elseif goal == "skill" then
			first = { Plan.ValueText(goal, p, true), L["Fishing an hour"], Plan.ValueText(goal, p) }
		else
			first = { Plan.ValueText(goal, p, true), p.value >= 1 and L["new an hour"] or L["chance of new"], Plan.ValueText(goal, p) }
		end
		if p.byPools then
			second = { string.format("%.0f", p.byPools.pools), L["pools an hour"],
				string.format(L["About %.0f catches, with the way between them."], p.byPools.catches) }
		else
			second = { string.format("%.0f", p.rate), L["fish/hr"], PACE_TEXT[p.pace] }
		end
	end
	return first, second, { (p.short and RED or GOOD) .. SkillThere(p) .. "|r" .. (p.needed and GREY .. " / " .. p.needed .. "|r" or ""),
		p.needed and L["Fishing / need"] or L["your Fishing"],
		p.short and L["Some fish will get away at first. Your Fishing rises quickly here, so it won't last."]
			or L["With the pole and fishing gear OneCast puts on for you, and what's listed to bring. No fish should get away."] }
end

-- Whose numbers those are, and a word of warning when most of the money is luck.
local function Source(goal, p)
	if p.trunks then
		return not p.trunks.mine and L["What's inside is by Classic's odds, and your own trunks as you open them."] or nil
	end
	local text = p.byPools and L["An estimate, from Classic's odds for these pools."] or MIX_TEXT[p.mix]
	local top = goal == "gold" and p.rows[1]
	if top and p.rows[2] and p.value > 0 and top.count < LUCK_COUNT and top.worth / p.value >= LUCK_SHARE then
		local name = ns.ItemName(top.id, ns.FISH_BY_ID[top.id] and ns.FISH_BY_ID[top.id].name)
		text = (text and text .. "\n" or "") .. "|cffffffff" .. string.format(L["%s is %d%% of it, at about %.0f an hour. Without any: %s"],
			name, math.floor(top.worth / p.value * 100 + 0.5), math.max(1, top.count), "|r" .. About(p.value - top.worth))
	end
	return text
end

-- What an hour there brings against one where you are now, or nil where there's nothing to compare.
local function AgainstHere(goal, p)
	local here
	for _, other in ipairs(built.plans) do
		here = other.here and other or here
	end
	if p.here or not here or goal ~= "gold" and goal ~= "cooking" then
		return nil
	end
	local more = p.value - here.value
	local text
	if math.abs(more) < here.value * 0.05 then
		text = L["about the same"]
	else
		text = (more > 0 and GOOD .. "+|r" or GREY .. "-|r")
			.. (goal == "gold" and Money(math.abs(more)) or string.format("%.0f", math.abs(more)))
	end
	return string.format(L["Against %s"], here.zone), text
end

-- The plan's facts, as lines: only what the tiles don't say already.
local function Facts(goal, p)
	local lines = {}
	local function Add(label, value, tip, icon, item)
		lines[#lines + 1] = { label = label, value = value, tip = tip, icon = icon, item = item }
	end
	local against, difference = AgainstHere(goal, p)
	if against then
		Add(against, difference, L["What an hour there brings, against an hour where you are now."])
	end
	if p.trunks then
		local t = p.trunks
		if t.yards then
			Add(L["Once round"], string.format(L["%d yards"], math.floor(t.yards / 100 + 0.5) * 100))
		end
	elseif p.poolGold and p.gold then
		if p.byPools then
			Add(L["Open water instead"], About(p.gold, OpenSure(p)), L["Staying in one place and casting anywhere."], OPEN_ICON)
		else
			Add(L["Pools instead"], About(p.poolGold), L["The ticked pools below, following the route, by Classic's data. Other anglers on it mean fewer for you."], POOLS_ICON)
		end
	end
	local own = OwnTotals(p.zone)
	if goal == "gold" and own and (p.byPools or not OpenSure(p)) then
		Add(L["What you've made there"], Money(ns.Stats.WorthNow(own) / own.activeTime * 3600),
			string.format(L["An hour, over %s of fishing there, pools and open water together, at today's prices."], ns.Stats.FormatDuration(own.activeTime)))
	end
	if p.spot and not p.trunks then
		Add(L["Best spot"], p.spot.name, string.format(L["Your best there: %.0f an hour."], p.spot.rate))
	end
	for _, item in ipairs(p.bring) do
		Add(string.format(L["Bring %s"], item.name),
			(item.count >= item.needed and GOOD or RED) .. string.format(L["%d of %d"], math.min(item.count, item.needed), item.needed) .. "|r",
			string.format(L["It adds +%d Fishing, which you need here. An hour takes %d."], item.bonus, item.needed),
			C_Item.GetItemIconByID(item.id), item.id)
	end
	-- Not needed to land the fish, but Luremaster makes one pay: the best you have, by name.
	local chance = #p.bring == 0 and not p.short and not ns.Lure.IsActive() and ns.Lure.Luremaster()
	if chance then
		local lure = built.tackle.lures[#built.tackle.lures]
		local tip = string.format(L["You don't need one to land the fish, but Luremaster gives a %d%% chance of an extra fish while one is on."], chance)
		if lure then
			Add(string.format(L["Bring %s"], lure.name), "x" .. lure.count, tip, C_Item.GetItemIconByID(lure.id), lure.id)
		else
			Add(L["Lure"], GREY .. L["none in your bags"] .. "|r", tip)
		end
	end
	return lines
end

-- What one of an item sells for, in words, with whose price it is and how old.
local function PriceText(id)
	local price, source, age = ns.Stats.PriceInfo(id)
	if not price or price <= 0 then
		return nil
	elseif not source then
		return string.format(L["%s each, at a vendor."], Money(price))
	elseif age and age > 1 then
		return string.format(L["%s each at auction (%s, %d days old)."], Money(price), source, age)
	end
	return string.format(L["%s each at auction (%s)."], Money(price), source)
end

-- How old the prices that matter are: the oldest of those making up a twentieth or more of the worth.
-- Nil if they're fresh, or the price addon doesn't say.
local STALE = 3 -- days
local function StaleDays(p)
	local all, oldest = 0, 0
	for _, r in ipairs(p.rows) do
		all = all + (r.worth or 0)
	end
	for _, r in ipairs(p.rows) do
		if all > 0 and (r.worth or 0) >= all / 20 then
			local _, _, age = ns.Stats.PriceInfo(r.id)
			oldest = math.max(oldest, age or 0)
		end
	end
	return oldest >= STALE and oldest or nil
end

-- What else to know about the catch and its prices, in words.
local function Basis(goal, p, pools)
	local parts = {}
	if (goal == "gold" or goal == "trunks") and built.loading then
		parts[#parts + 1] = L["Some prices are still loading."]
	end
	if (goal == "gold" or goal == "trunks") and not built.priced then
		parts[#parts + 1] = L["Vendor prices: with an auction price addon, this uses what your catch really sells for."]
	elseif goal == "cooking" then
		parts[#parts + 1] = L["Counted from the Cooking you'll have once the fish in your bags are cooked."]
	end
	local days = (goal == "gold" or goal == "trunks") and StaleDays(p)
	if days then
		parts[#parts + 1] = "|cffff8040" .. string.format(L["Some prices are %d days old: a full scan in Auctionator, at the auction house, updates them."], days) .. "|r"
	end
	if p.mix and pools > 0 and not p.poolGold then
		parts[#parts + 1] = L["Open water only: pools come on top."]
	end
	return #parts > 0 and table.concat(parts, "\n") or nil
end

local GOAL_ICON = {}
for _, goal in ipairs(Plan.GOALS) do
	GOAL_ICON[goal.key] = goal.icon
end

local function Trunks()
	return Plan.Goal() == "trunks"
end

-- Whether the route for the zone on show is the one being followed.
local function Following(mapID)
	local at, _, _, trunks = ns.Routes.Active()
	return mapID ~= nil and at == mapID and trunks == Trunks()
end

-- The pools in the chosen zone, from `y` down: each with how many places, and what a catch from it is
-- worth. Ticked ones are in the route; for trunks, it's only the wreckage that has them.
local function PaintPools(f, p, mapID, y, width)
	local trunks = Trunks()
	local kinds = trunks and { (ns.Routes.TrunkKind(mapID)) } or ns.Routes.Kinds(mapID)
	y = PlaceHeader(f.poolHeader, y)
	-- A zone with a smaller loop of its own (Booty Bay, in Stranglethorn): which of the two.
	local area, chosen = ns.Routes.Area(mapID)
	f.loop[1].mapID = mapID
	y = PaintRows(f.loop, area and { {
		label = string.format(L["Route: %s"], chosen and area or L["the whole zone"]),
		value = string.format(L["%d places"], #ns.Routes.For(mapID, trunks)),
		icon = "Interface\\Icons\\INV_Misc_Map_01",
		hint = chosen and L["Click: a route round the whole zone."] or string.format(L["Click: a short route, just %s and around it."], area),
	} } or {}, f.middle, y)
	-- The best paying first; and as many as there's room for.
	local worths = {}
	for i, kind in ipairs(kinds) do
		worths[i] = { kind = kind, worth = ns.Routes.PoolWorth(kind.name, built.Price, mapID) }
		worths[i].cells = { "", "", (worths[i].worth or 0) > 0 and worths[i].worth or "" }
	end
	table.sort(worths, function(a, b)
		if (a.worth or 0) ~= (b.worth or 0) then
			return (a.worth or 0) > (b.worth or 0)
		end
		return a.kind.name < b.kind.name
	end)
	ns.Stats.EvenWorth(worths)
	f.poolHeader.sub:SetText(worths[1] and worths[1].worth and L["worth a catch"] or "")
	local lines = {}
	local room = math.max(1, math.min(POOL_ROWS, math.floor((COLUMN - y - 4) / ROW)))
	for i = 1, math.min(room, #kinds) do
		local kind, worth = worths[i].kind, worths[i].worth
		local pool, trunk = ns.Routes.Split(kind.name)
		local on = trunks or ns.Routes.Wanted(kind.name)
		local tip = string.format(L["Can appear in %d places here."], kind.count)
		if trunk then
			tip = ns.PoolName(pool) .. ". " .. tip
		end
		if ns.Routes.Slow(pool) then
			tip = tip .. " " .. L["Slow to come back: one to three hours, players say."]
		end
		if worth then
			tip = tip .. " " .. string.format(L["A catch from it is worth about %s, by Classic's odds."], Money(worth))
			if p.gold and p.rate > 0 then
				tip = tip .. " " .. string.format(L["Any other catch here: about %s."], Money(p.gold / p.rate))
			end
		end
		f.pools[i].pool = not trunks and kind.name or nil
		local name = trunk and ns.Routes.TrunkName(trunk) or ns.PoolName(kind.name)
		lines[i] = { label = on and name or GREY .. name .. "|r", value = worths[i].cells[3],
			icon = on and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\RaidFrame\\ReadyCheck-NotReady",
			tip = tip, hint = not trunks and (on and L["Click: leave it out of routes."] or L["Click: put it in routes."]) or nil }
	end
	if #kinds > room then
		f.pools[room].pool = nil
		lines[room] = { label = GREY .. string.format(L["+%d more"], #kinds - room + 1) .. "|r" }
	end
	y = PaintRows(f.pools, lines, f.middle, y)
	Note(f.poolNote, #kinds == 0 and L["None known here. Fish a pool and OneCast remembers where it was."] or nil, f.middle, y, width)
end

-- What an hour brings each way in a zone, the better first, for its tooltip.
local function Ways(z)
	local open = z.gold and L["Open water"] .. ": " .. string.format(L["%s an hour"], Money(z.gold))
	local pools = z.poolGold and L["Round the pools"] .. ": " .. string.format(L["%s an hour"], Money(z.poolGold))
	if not (open and pools) then
		return pools or open
	end
	return z.byPools and pools .. "\n" .. open or open .. "\n" .. pools
end

-- Prices and zones' gold for the rest of OneCast (the world map card, pool tooltips, the session), kept
-- for a minute, as price addons can be slow: or a moment while the game's still loading prices.
local shared
local function Shared()
	local now = GetTime()
	if not shared or now - shared.at > (shared.loading and 2 or 60) then
		shared = { at = now, zones = {} }
		shared.Price = Pricer(shared)
	end
	return shared
end

-- What one of an item is worth, a trunk or crate at what it usually holds.
function Plan.Price(id)
	return Shared().Price(id)
end

-- An hour's gold in a zone, as the Money goal has it: { gold (open water), poolGold, byPools, value, rate }.
-- Nil where fish would get away, or with nothing known.
function Plan.ZoneGold(zone)
	local work = Shared()
	if work.zones[zone] == nil then
		work.zones[zone] = false
		work.tackle = work.tackle or Tackle()
		if work.tackle and Reach(zone, work.tackle) then
			local p = { zone = zone, rate = Pace(zone) }
			if FillGold(p, work) and p.value > 0 then
				work.zones[zone] = p
			end
		end
	end
	return work.zones[zone] or nil
end

-- That as short text with the icon of the better way.
function Plan.GoldText(zone)
	local p = Plan.ZoneGold(zone)
	return p and "|T" .. (p.byPools and POOLS_ICON or OPEN_ICON) .. ":14:14:0:0:64:64:5:59:5:59|t " .. string.format(L["%s an hour"], Money(p.value))
end

-- And each way as a label and its value, the better one first.
function Plan.GoldWays(zone)
	local p, ways = Plan.ZoneGold(zone), {}
	if p and p.gold then
		ways[1] = { L["Open water"], string.format(L["%s an hour"], Money(p.gold)) }
	end
	if p and p.poolGold then
		table.insert(ways, p.byPools and 1 or #ways + 1, { L["Round the pools"], string.format(L["%s an hour"], Money(p.poolGold)) })
	end
	return ways
end

-- A zone in the list, or the name of a group of them.
local function PaintZone(row, entry)
	local z, goal, p = entry.plan, built.goal, Shown()
	row:SetEnabled(z ~= nil)
	row.zone = z and z.zone
	row.chosen:SetShown(z ~= nil and z == p)
	row.edge:SetShown(z ~= nil and z == p)
	row.warning, row.hint = nil, nil
	if not z then
		ns.UI.SetLine(row, "|cffb8a88c" .. entry.group .. "|r")
		return
	end
	local tip = goal == "gold" and Ways(z) or Plan.ValueText(goal, z)
	local icon
	if goal == "gold" then
		icon = z.byPools and POOLS_ICON or OPEN_ICON
	elseif z.trunks then
		icon = C_Item.GetItemIconByID(z.trunks.trunk)
		tip = ns.Routes.TrunkName(z.trunks.trunk) .. "\n" .. tip .. "\n" .. L["Up at a time"] .. ": " .. UpText(z.trunks)
	end
	-- What it needs from your bags to fish it: its icon after the name, and in words if you've too few.
	local needs = ""
	for _, item in ipairs(z.bring) do
		needs = needs .. " |T" .. (C_Item.GetItemIconByID(item.id) or 134400) .. ":14:14|t"
		tip = tip .. "\n" .. string.format(item.count < item.needed and L["Needs %s: you haven't an hour's worth, so it's lower in the list."]
			or L["Needs %s, which you have."], item.name)
	end
	if z.here then
		needs = needs .. " |TInterface\\COMMON\\Indicator-Green:14:14|t"
		tip = GOOD .. L["you're here|r"] .. "\n" .. tip
	end
	ns.UI.SetLine(row, (z == p and GOLD .. z.zone .. "|r" or z.zone) .. needs, Plan.ValueText(goal, z, true), icon, tip)
	row.warning = z.unfriendly and TheirLand() or nil
	row.hint = L["Click: plan for this zone."]
end

local function PaintZones(f, fresh)
	local entries, group = {}, READY
	for _, z in ipairs(built.plans) do
		if z.group ~= group then
			group = z.group
			entries[#entries + 1] = { group = group == ENEMY and string.format(L["%s territory"], Theirs()) or L["Need more lures or food"] }
		end
		entries[#entries + 1] = { plan = z }
	end
	f.zoneHeader.text:SetText(L["Zones, best first"] .. "  " .. GREY .. #built.plans .. "|r")
	f.zones:SetEntries(entries, fresh)
end

local function PaintPlan(f, goal, p)
	local M = f.middle
	local mapID = ns.Book.ZoneMapID(p.zone)
	f.planHeader.text:SetText(p.zone)
	f.planHeader.sub:SetText(p.unfriendly and RED .. string.format(L["%s territory"], Theirs()) .. "|r" or p.here and GOOD .. L["you're here|r"] or "")
	for i, tile in ipairs({ Tiles(goal, p) }) do
		f.tiles[i].value:SetText(tile[1])
		f.tiles[i].caption:SetText(tile[2])
		f.tiles[i].tooltip = tile[3]
	end
	local y = LIST_TOP + TILE_HEIGHT + 4
	y = Note(f.source, Source(goal, p), M, y, PLAN_WIDTH - 2 * EDGE) + 2
	-- The route is what the page is for; the map is only a look.
	local width = PLAN_WIDTH - 2 * EDGE - 6
	local wide = math.floor(width * 0.6)
	f.route:ClearAllPoints()
	f.route:SetPoint("TOPLEFT", M, "TOPLEFT", EDGE, -y)
	f.route:SetSize(wide, 24)
	f.map:ClearAllPoints()
	f.map:SetPoint("TOPLEFT", M, "TOPLEFT", EDGE + wide + 6, -y - 1)
	f.map:SetSize(width - wide, 22)
	f.map:SetEnabled(mapID ~= nil)
	local following = Following(mapID)
	f.route:SetText(following and L["Stop route"] or L["Follow a route"])
	f.route:SetEnabled(following or #ns.Routes.For(mapID, Trunks()) > 0)
	y = y + 30
	y = PaintRows(f.facts, Facts(goal, p), M, y)
	PaintPools(f, p, mapID, y + GAP, PLAN_WIDTH - 2 * EDGE)
end

local function ShareText(share)
	return share < 0.01 and "<1%" or string.format("%.0f%%", share * 100)
end

local function CountText(count)
	return count >= RARELY and string.format("x%.0f", count) or "<1"
end

-- The catch as a list's entries: { id, name, note, cells = { count, a trunk's chance, worth }, group, child }. What
-- brings next to nothing goes in one row that opens.
local function CatchEntries(p)
	local entries, little = {}, {}
	local count, worth = 0, 0
	for _, r in ipairs(p.rows) do
		count, worth = count + (r.count or 0), worth + (r.worth or 0)
	end
	for _, r in ipairs(p.rows) do
		local fish = ns.FISH_BY_ID[r.id]
		local entry = { id = r.id, name = ns.ItemName(r.id, r.name or fish and fish.name), note = r.note, worth = r.worth, count = r.count }
		if p.trunks then
			local price = built.Price(r.id)
			entry.cells = { r.found and "x" .. r.found or "", r.chance and GREY .. r.chance .. "%|r" or "", price > 0 and price or "" }
		elseif r.worth then
			entry.cells = { CountText(r.count), "", r.worth > 0 and r.worth or "" } -- its share is in the tooltip: names need the room
		else
			entry.cells = { r.count and CountText(r.count) or "", "", r.right }
		end
		if r.worth then
			local each = PriceText(r.id)
			entry.note = entry.note and each and entry.note .. "\n" .. each or entry.note or each
		end
		if r.worth and not p.trunks and count > 0 then
			local share = string.format(L["%s of the catch."], ShareText(r.count / count))
			entry.note = entry.note and share .. "\n" .. entry.note or share
		end
		if r.count and r.count > 0 and r.count < RARELY then
			local every = string.format(L["About one every %d hours."], math.floor(1 / r.count + 0.5))
			entry.note = entry.note and entry.note .. " " .. every or every
		end
		local small = not p.trunks and r.worth and worth > 0 and r.worth < worth * LITTLE
		table.insert(small and little or entries, entry)
	end
	if #little < 3 then
		for _, entry in ipairs(little) do
			entries[#entries + 1] = entry
		end
	else
		local total = { group = true, name = string.format(L["%d more, worth little"], #little), count = 0, worth = 0 }
		for _, entry in ipairs(little) do
			total.count, total.worth = total.count + entry.count, total.worth + entry.worth
		end
		total.cells = { CountText(total.count), "", total.worth > 0 and total.worth or "" }
		entries[#entries + 1] = total
		for _, entry in ipairs(openLittle and little or {}) do
			entry.child = true
			entries[#entries + 1] = entry
		end
	end
	if p.trunks then
		local trunk = p.trunks.trunk
		entries[#entries + 1] = { id = trunk, name = L["An average trunk"], cells = { "", "", built.Price(trunk) },
			note = p.trunks.mine and L["What yours held, shared out between them."]
				or L["Everything above by how likely it is, and your own trunks as you open them."] }
	end
	ns.Stats.EvenWorth(entries)
	return entries
end

local function PaintCatchRow(row, entry)
	ns.Stats.SetRight(row, entry)
	row.group, row.itemID, row.itemName, row.note = entry.group, entry.id, entry.name, entry.note
	local color = entry.id and ns.Stats.QualityColor(C_Item.GetItemQualityByID(entry.id))
	local r, g, b = color and color.r or 1, color and color.g or 1, color and color.b or 1
	if entry.group then
		r, g, b = 0.72, 0.66, 0.55
		row.border:SetAlpha(0)
	end
	row.icon:SetTexture(entry.id and C_Item.GetItemIconByID(entry.id) or "Interface\\Icons\\INV_Misc_Bag_08")
	row.border:SetVertexColor(r, g, b)
	row.name:SetText(entry.name)
	row.name:SetTextColor(r, g, b)
end

local function PaintCatch(f, goal, p, fresh)
	local R = f.right
	local width = PAGE_WIDTH - 20 - ZONES_WIDTH - PLAN_WIDTH - 2 * EDGE
	f.catchHeader.text:SetText(goal == "trunks" and (p.trunks.mine and string.format(L["In the %d you've opened"], p.trunks.opened) or L["What a trunk can hold"]) or goal == "new" and L["What you could find"]
		or goal == "cooking" and L["Fish to cook"] or p.byPools and L["An hour round the pools"] or L["An hour's catch"])
	local entries = CatchEntries(p)
	f.catches:SetEntries(entries, fresh)
	local y = LIST_TOP + math.min(#entries, #f.catches.rows) * ns.UI.ITEM_HEIGHT + 4
	y = Note(f.catchNote, #entries == 0 and L["Nothing to list yet."] or nil, R, y, width)
	Note(f.note, Basis(goal, p, #ns.Routes.Kinds(ns.Book.ZoneMapID(p.zone))), R, y, width)
end

-- When the auction prices were last scanned, top right: orange once they're old.
local function PaintScan(f)
	local age = ns.Prices.AgeText()
	f.scan:SetShown(age ~= nil)
	if not age then
		return
	end
	f.scan.text:SetText(age)
	f.scan:SetWidth(f.scan.text:GetStringWidth() + 8)
end

local function Paint()
	local f = page
	if not (f and f:IsShown()) then
		return
	end
	local goal = Plan.Goal()
	built = Plan.Build(goal)
	for _, b in ipairs(f.goals) do
		b:SetChosen(b.goal == goal)
	end
	PaintScan(f)
	local p = Shown()
	-- Nothing to plan (a skill as high as it goes, say): why, in the middle, not three empty columns.
	for _, column in ipairs({ f.left, f.middle, f.right }) do
		column:SetShown(p ~= nil)
	end
	f.empty:SetShown(p == nil)
	if not p then
		f.empty.icon:SetTexture(GOAL_ICON[goal])
		f.empty.text:SetText(built.why or L["No zones to compare."])
		return
	end
	-- Another goal's zones, or another zone's catch, start from the top of the list.
	local newGoal = f.paintedGoal ~= goal
	local newZone = newGoal or f.paintedZone ~= p.zone
	f.paintedGoal, f.paintedZone = goal, p.zone
	if newZone then
		openLittle = nil
	end
	PaintZones(f, newGoal)
	PaintPlan(f, goal, p)
	PaintCatch(f, goal, p, newZone)
end

-- Bags, skills, zones and item names change in bursts: one repaint for the lot.
local pending = false
local function Repaint()
	if pending or not (page and page:IsShown()) then
		return
	end
	pending = true
	C_Timer.After(0.5, function()
		pending = false
		Paint()
	end)
end

-- The prices or the pool routes changed: what's kept from them goes too.
function Plan.Refresh()
	shared = nil
	Repaint()
end

local function ToggleRoute()
	local p = Shown()
	local mapID = p and ns.Book.ZoneMapID(p.zone)
	if not mapID then
		return
	end
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	if Following(mapID) then
		ns.Routes.Stop()
	else
		ns.Routes.Follow(mapID, true, Trunks())
	end
	Paint()
end

local function ShowMap()
	local p = Shown()
	local mapID = p and ns.Book.ZoneMapID(p.zone)
	if not mapID then
		return
	end
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	if p.spot and not Trunks() then
		ns.UI.ShowOnMap(p.spot.mapID, p.spot.x, p.spot.y, p.spot.name)
	else
		ns.UI.ShowOnMap(mapID)
	end
	-- Once the map is open, so nothing opening it does can clear it.
	if WorldMapFrame and WorldMapFrame:IsShown() then
		ns.Routes.Preview(mapID, Trunks())
	end
end

-- A goal: its icon and name in a box, lit gold when it's the one chosen.
local function GoalButton(parent, goal, width)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, GOAL_HEIGHT)
	b.goal = goal.key
	local back = b:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	local line = b:CreateTexture(nil, "ARTWORK")
	line:SetPoint("BOTTOMLEFT")
	line:SetPoint("BOTTOMRIGHT")
	line:SetHeight(2)
	line:SetColorTexture(1, 0.82, 0, 0.9)
	local glow = b:CreateTexture(nil, "HIGHLIGHT")
	glow:SetAllPoints()
	glow:SetColorTexture(1, 0.82, 0, 0.12)
	b.icon = ns.UI.Icon(b, 24)
	b.icon:SetPoint("LEFT", 6, 0)
	b.icon:SetTexture(goal.icon)
	local text = Text(b, "GameFontHighlight")
	text:SetPoint("LEFT", b.icon, "RIGHT", 7, 0)
	text:SetPoint("RIGHT", -4, 0)
	text:SetMaxLines(2)
	text:SetText(goal.label)
	function b.SetChosen(_, on)
		back:SetColorTexture(1, on and 0.82 or 1, on and 0 or 1, on and 0.16 or 0.06)
		line:SetShown(on)
		text:SetTextColor(1, on and 0.82 or 1, on and 0 or 1)
	end
	b:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		CharDB().planGoal = goal.key
		picked = nil
		Paint()
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(goal.label, 1, 0.82, 0)
		GameTooltip:AddLine(goal.tip, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

-- Red for what the page is for, plain for the rest.
local function ActionButton(parent, text, onClick, onEnter, plain)
	local b = plain and ns.UI.GoldButton(parent) or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetText(text)
	b:SetScript("OnClick", onClick)
	b:SetScript("OnEnter", onEnter)
	b:SetScript("OnLeave", GameTooltip_Hide)
	return b
end

local function CreateZoneRow(list, i, y)
	local row = ns.UI.Lines(list, 1, function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		picked = self.zone
		Paint()
	end, i)[1]
	row:SetPoint("TOPLEFT", EDGE, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y)
	row.value:SetPoint("RIGHT", -6, 0) -- room for the longest zone names
	row.chosen = row:CreateTexture(nil, "BORDER")
	row.chosen:SetAllPoints()
	row.chosen:SetColorTexture(1, 0.82, 0, 0.12)
	row.edge = row:CreateTexture(nil, "BORDER", nil, 1)
	row.edge:SetPoint("TOPLEFT")
	row.edge:SetPoint("BOTTOMLEFT")
	row.edge:SetWidth(3)
	row.edge:SetColorTexture(1, 0.82, 0, 0.95)
	return row
end

-- The stats window's own row, with its clicks and tooltip; the one for what's worth little opens.
local function CreateCatchRow(list, i, y)
	local row = ns.UI.ItemRow(list, i, -y)
	row:SetPoint("TOPRIGHT", -EDGE - 4, -y)
	local click = row:GetScript("OnClick")
	row:SetScript("OnClick", function(self, button)
		if self.group then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			openLittle = not openLittle
			GameTooltip:Hide()
			Paint()
		else
			click(self, button)
		end
	end)
	row:HookScript("OnEnter", function(self)
		if self.group then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(self.itemName, 1, 0.82, 0)
			GameTooltip:AddLine(L["Each brings less than a fiftieth of the hour's worth."], 1, 1, 1, true)
			GameTooltip:AddLine(openLittle and L["Click: hide them"] or L["Click: list them"], 0.6, 0.8, 1, true)
			GameTooltip:Show()
		end
	end)
	return row
end

local function CreatePage()
	local UI = ns.UI
	local f, inset = UI.CreatePage("OneCastPlanFrame", L["Plan my session"], "Interface\\Icons\\INV_Misc_Map_01")
	page = f

	f.scan = CreateFrame("Frame", nil, f)
	f.scan:SetHeight(20)
	f.scan:SetPoint("BOTTOMRIGHT", inset, "TOPRIGHT", -EDGE, 5)
	f.scan.text = Text(f.scan)
	f.scan.text:SetPoint("RIGHT")
	f.scan:EnableMouse(true)
	f.scan:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
		GameTooltip:SetText(L["Auction prices"], 1, 0.82, 0)
		GameTooltip:AddLine(L["From Auctionator's last full scan. To update them, open the auction house and press Full Scan on Auctionator's own tab."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.scan:SetScript("OnLeave", GameTooltip_Hide)

	-- What you're after, across the top.
	f.goals = {}
	local goalWidth = (PAGE_WIDTH - 10 - 2 * EDGE - 4 * (#Plan.GOALS - 1)) / #Plan.GOALS
	for i, goal in ipairs(Plan.GOALS) do
		local b = GoalButton(inset, goal, goalWidth)
		b:SetPoint("TOPLEFT", EDGE + (i - 1) * (goalWidth + 4), -GAP)
		f.goals[i] = b
	end

	f.left = CreateFrame("Frame", nil, inset)
	f.left:SetPoint("TOPLEFT", 0, -TOP)
	f.left:SetPoint("BOTTOMLEFT")
	f.left:SetWidth(ZONES_WIDTH)
	f.middle = CreateFrame("Frame", nil, inset)
	f.middle:SetPoint("TOPLEFT", f.left, "TOPRIGHT")
	f.middle:SetPoint("BOTTOMLEFT", f.left, "BOTTOMRIGHT")
	f.middle:SetWidth(PLAN_WIDTH)
	f.right = CreateFrame("Frame", nil, inset)
	f.right:SetPoint("TOPLEFT", f.middle, "TOPRIGHT")
	f.right:SetPoint("BOTTOMRIGHT")
	local Left, M, R = f.left, f.middle, f.right
	f.empty = CreateFrame("Frame", nil, inset)
	f.empty:SetPoint("TOPLEFT", 0, -TOP)
	f.empty:SetPoint("BOTTOMRIGHT")
	f.empty.icon = UI.Icon(f.empty, 48)
	f.empty.icon:SetPoint("CENTER", 0, 50)
	f.empty.text = Text(f.empty, "GameFontHighlight")
	f.empty.text:SetPoint("TOP", f.empty.icon, "BOTTOM", 0, -14)
	f.empty.text:SetWidth(420)
	f.empty.text:SetJustifyH("CENTER")
	f.empty.text:SetWordWrap(true)

	f.zoneHeader = UI.SectionHeader(Left, -GAP)
	f.zoneHeader.text:SetText(L["Zones, best first"])
	f.zones = UI.ScrollList(Left, LIST_TOP, COLUMN - LIST_TOP - EDGE, ROW, CreateZoneRow, PaintZone)

	-- A small caption at the right of a header.
	local function Sub(header)
		header.sub = Text(header, "OneCastFontDisableSmall")
		header.sub:SetPoint("RIGHT", -10, 0)
		return header
	end
	f.planHeader = Sub(UI.SectionHeader(M, -GAP))
	f.tiles = {}
	local tileWidth = math.floor((PLAN_WIDTH - 2 * EDGE - 2 * TILE_GAP) / 3)
	for i = 1, 3 do
		local tile = UI.StatTile(M, i, -LIST_TOP)
		tile:ClearAllPoints()
		tile:SetPoint("TOPLEFT", EDGE + (i - 1) * (tileWidth + TILE_GAP), -LIST_TOP)
		tile:SetWidth(tileWidth)
		tile.value:SetWidth(tileWidth - 2)
		tile.caption:SetWidth(tileWidth - 2)
		f.tiles[i] = tile
	end
	f.source = Text(M)
	f.source:SetTextColor(0.72, 0.66, 0.55)
	f.source:SetWordWrap(true)
	f.map = ActionButton(M, L["Show on map"], ShowMap, function(self)
		local p = Shown()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L["Show on map"], 1, 0.82, 0)
		GameTooltip:AddLine(p and p.spot and not Trunks() and L["Opens the map with a waypoint to your best spot."]
			or L["Opens the zone's map."], 1, 1, 1, true)
		GameTooltip:AddLine(L["The places the ticked pools can appear are marked on it."], 1, 1, 1, true)
		GameTooltip:Show()
	end, true)
	f.route = ActionButton(M, L["Follow a route"], ToggleRoute, function(self)
		local p = Shown()
		local mapID = p and ns.Book.ZoneMapID(p.zone)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L["Pool route"], 1, 0.82, 0)
		GameTooltip:AddLine(L["A loop past every place the ticked pools can appear, drawn on the world map. The waypoint moves on as you reach each one."], 1, 1, 1, true)
		local spots, yards = ns.Routes.For(mapID, Trunks())
		GameTooltip:AddLine(string.format(L["%d places%s."], #spots,
			yards and string.format(L[", about %d yards round"], math.floor(yards / 100 + 0.5) * 100) or ""), 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	f.facts = UI.Lines(M, FACT_ROWS)
	f.poolHeader = Sub(UI.SectionHeader(M, -GAP))
	f.poolHeader.text:SetText(L["Pools here"])
	f.loop = UI.Lines(M, 1, function(self)
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		ns.Routes.SetArea(self.mapID, not select(2, ns.Routes.Area(self.mapID)))
		Paint()
	end)
	f.pools = UI.Lines(M, POOL_ROWS, function(self)
		if self.pool then
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			ns.Routes.SetWanted(self.pool, not ns.Routes.Wanted(self.pool))
			Paint()
		end
	end)
	f.poolNote = Text(M)
	f.poolNote:SetTextColor(0.66, 0.66, 0.66)
	f.poolNote:SetWordWrap(true)

	f.catchHeader = UI.SectionHeader(R, -GAP)
	f.catches = UI.ScrollList(R, LIST_TOP, COLUMN - LIST_TOP - NOTES, UI.ITEM_HEIGHT, CreateCatchRow, PaintCatchRow)
	f.catches.painted = ns.Stats.AlignRows
	f.catchNote = Text(R)
	f.catchNote:SetTextColor(0.66, 0.66, 0.66)
	f.note = Text(R)
	f.note:SetTextColor(0.66, 0.66, 0.66)
	f.note:SetWordWrap(true)

	f:SetScript("OnShow", Paint)
	local events = CreateFrame("Frame", nil, f)
	for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "SKILL_LINES_CHANGED", "ZONE_CHANGED_NEW_AREA",
		"ITEM_DATA_LOAD_RESULT" }) do
		events:RegisterEvent(event)
	end
	events:SetScript("OnEvent", function(_, event, _, success)
		-- Every addon's items report here, and one the game has no data for would only be asked for again.
		if event ~= "ITEM_DATA_LOAD_RESULT" or success then
			Repaint()
		end
	end)
	f:Hide()
	ns.Hub.Attach("plan", f)
	return f
end

-- The page on a goal: one of Plan.GOALS, by key.
function Plan.ShowGoal(goal)
	CharDB().planGoal, picked = goal, nil
	Plan.ShowPage()
	Paint()
end

-- The page, from the window's tab, the minimap button's menu or /onecast plan; or at a zone, from the
-- Biting page. For money if the goal it was left on doesn't have that zone.
function Plan.ShowPage(zone)
	page = page or CreatePage()
	page:Show()
	if not zone then
		return
	end
	picked = zone
	Paint()
	if (Shown() or {}).zone ~= zone and Plan.Goal() ~= "gold" then
		CharDB().planGoal = "gold"
		Paint()
	end
	for i, entry in ipairs(page.zones.entries) do
		if entry.plan and entry.plan.zone == zone then
			page.zones:ScrollTo(math.max(page.zones.offset, i - #page.zones.rows))
			if i <= page.zones.offset then
				page.zones:ScrollTo(i - 1)
			end
		end
	end
end
