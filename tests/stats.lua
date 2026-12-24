-- What's kept: every catch counted once in each place, and all of it there after a logout.

local T = ...
local test, eq, ok, same, I = T.test, T.eq, T.ok, T.same, T.ITEMS

-- Logged out and in again, the same character with the same things.
local function Relog(game, options)
	options = options or {}
	options.saves = options.saves or game:Logout()
	options.elapsed = options.elapsed or game.elapsed + 60
	for _, field in ipairs({ "worn", "zone", "subZone", "map", "skill", "guid", "name" }) do
		if options[field] == nil then
			options[field] = game[field]
		end
	end
	options.bag = options.bag or {}
	return T.Login(options)
end

local function Travel(game, zone, subZone, map)
	game.zone, game.subZone, game.map = zone, subZone or "", map
	game:Fire("ZONE_CHANGED_NEW_AREA")
end

test("a catch counts once everywhere it's kept", function()
	local game = T.Fisher()
	game:Fish({ { I.SNAPPER, 2 } })
	game:Fish({ { I.SNAPPER, 1 }, { I.BLACKMOUTH, 1 } })
	local char, account = game.env.OneCastCharDB, game.env.OneCastDB
	local zone = char.zoneStats.Westfall
	for name, totals in pairs({ session = char.session, lifetime = char.lifetime, zone = zone, spot = zone.spots.Longshore,
		today = account.diary[game.guid].today }) do
		eq(totals.casts, 2, name .. " casts")
		eq(totals.catches, 2, name .. " catches")
		eq(totals.items[I.SNAPPER].count, 3, name .. " snappers")
		eq(totals.items[I.BLACKMOUTH].count, 1, name .. " blackmouths")
		eq(totals.activeTime, 17, name .. " time fishing")
	end
	local collected = game.ns.Collection.Get(I.SNAPPER)
	eq(collected.total, 3, "in the collection")
	eq(collected.zones.Westfall, 3, "in the collection, from Westfall")
	eq(#char.log, 3, "lines in the catch log")
	eq(char.lifetime.items[I.SNAPPER].hours[16], 2, "catches at 15:00")
	eq(char.lifetime.ways.open.catches, 2, "from open water")
end)

test("logging out and in changes nothing", function()
	local game = T.Fisher()
	game:Fish({ { I.SNAPPER, 2 } })
	game:Fish("escaped")
	Travel(game, "Stranglethorn Vale", "Booty Bay", 1434)
	game:Fish({ { I.EEL, 1 }, { I.RARE, 1 } })
	local first = game:Logout()
	local second = Relog(game, { saves = first })
	local third = second:Logout()
	same(third.OneCastCharDB, first.OneCastCharDB, "OneCastCharDB")
	for _, part in ipairs({ "diary", "collection", "achievements" }) do
		same(third.OneCastDB[part], first.OneCastDB[part], "OneCastDB." .. part)
	end
	second:Fish({ { I.EEL, 1 } })
	eq(second.env.OneCastCharDB.lifetime.items[I.EEL].count, 2, "eels, after one more")
	eq(second.env.OneCastCharDB.session.catches, 3, "the session carries on")
end)

test("the totals always agree, over a long and messy day", function()
	local game = T.Fisher({ bagSize = 200 })
	local fish = { I.SNAPPER, I.MACKEREL, I.BLACKMOUTH, I.FIREFIN, I.EEL, I.JUNK, I.RARE }
	local places = { { "Westfall", "Longshore", 1436 }, { "Westfall", "", 1436 }, { "Stranglethorn Vale", "Booty Bay", 1434 } }
	local casts, catches, escapes, count = 0, 0, 0, {}
	for i = 1, 150 do
		local roll = math.random(20)
		casts = casts + 1
		if roll == 1 then
			game:Fish("escaped")
			escapes = escapes + 1
		elseif roll == 2 then
			game:Fish(nil) -- reeled in too soon
		else
			local id, n = fish[math.random(#fish)], math.random(3)
			game:Fish({ { id, n } }, math.random(5, 25))
			catches, count[id] = catches + 1, (count[id] or 0) + n
		end
		if roll == 3 then
			Travel(game, unpack(places[math.random(#places)]))
		elseif roll == 4 then
			game:Wait(math.random(1000)) -- a break
		elseif roll == 5 then
			game.env.SlashCmdList.ONECAST("reset")
		elseif roll == 6 then
			game = Relog(game, { bagSize = 200 })
		end
	end
	local char = game.env.OneCastCharDB
	eq(char.lifetime.casts, casts, "casts")
	eq(char.lifetime.catches, catches, "catches")
	eq(char.lifetime.escapes, escapes, "getaways")
	local zones = { casts = 0, catches = 0, activeTime = 0, items = {} }
	local spots = { casts = 0, catches = 0, activeTime = 0 }
	for name, zone in pairs(char.zoneStats) do
		eq(char.lifetime.zones[name], zone.catches, name .. "'s catches")
		for key in pairs(spots) do
			zones[key] = zones[key] + zone[key]
			for _, spot in pairs(zone.spots) do
				spots[key] = spots[key] + spot[key]
			end
		end
		for id, item in pairs(zone.items) do
			zones.items[id] = (zones.items[id] or 0) + item.count
		end
	end
	for key, total in pairs(spots) do
		eq(zones[key], char.lifetime[key], key .. " by zone")
		eq(total, char.lifetime[key], key .. " by spot")
	end
	for id, n in pairs(count) do
		eq(char.lifetime.items[id].count, n, "item " .. id)
		eq(zones.items[id], n, "item " .. id .. " by zone")
	end
	eq(char.lureRates.with.catches + char.lureRates.without.catches, catches, "catches with and without a lure")
end)

test("a getaway isn't a catch, and an early reel is neither", function()
	local game = T.Fisher()
	game:Fish("escaped")
	game:Fish(nil)
	local s = game.env.OneCastCharDB.session
	eq(s.casts, 2, "casts")
	eq(s.catches, 0, "catches")
	eq(s.escapes, 1, "getaways")
	eq(game.env.OneCastCharDB.zoneStats.Westfall.escapeSkill, 150, "the skill it got away at")
	eq(game.env.OneCastCharDB.zoneStats.Westfall.early, 1, "early reels")
end)

test("a cast that misses the water isn't counted", function()
	local game = T.Fisher()
	game:Press("F")
	game:Fire("UI_ERROR_MESSAGE", 50, game.env.SPELL_FAILED_NOT_FISHABLE)
	game:LineIn()
	local char = game.env.OneCastCharDB
	eq(char.session.casts, 0, "session")
	eq(char.lifetime.casts, 0, "lifetime")
	eq(char.zoneStats.Westfall.casts, 0, "zone")
end)

test("loot that isn't from fishing isn't counted", function()
	local game = T.Fisher()
	game:Press("F")
	game:Wait(31)
	game:Loot({ { I.SNAPPER, 5 } }, false, "Creature-1")
	game:Loot({ { I.EEL, 1 } }, true) -- a second loot for one cast
	game:Loot({ { I.EEL, 1 } }, true)
	eq(game.env.OneCastCharDB.lifetime.catches, 1)
	eq(game.env.OneCastCharDB.lifetime.items[I.SNAPPER], nil)
end)

test("breaks aren't time fishing", function()
	local game = T.Fisher()
	game:Fish({ { I.SNAPPER } }) -- 17 seconds each
	game:Fish({ { I.SNAPPER } })
	game:Wait(600)
	game:Fish({ { I.SNAPPER } })
	game:Fish({ { I.SNAPPER } })
	eq(game.env.OneCastCharDB.session.activeTime, 34)
end)

test("a zone that's still loading isn't kept under no name", function()
	local game = T.Fisher({ zone = "", subZone = "" })
	game:Fish({ { I.SNAPPER } })
	eq(game.env.OneCastCharDB.zoneStats[""], nil)
	eq(game.env.OneCastCharDB.zoneStats.Unknown.catches, 1)
end)

test("a reset clears the session and nothing else", function()
	local game = T.Fisher()
	game:Fish({ { I.SNAPPER } })
	game:Fish({ { I.SNAPPER } })
	game.env.SlashCmdList.ONECAST("reset")
	local char = game.env.OneCastCharDB
	eq(char.session.catches, 0, "session")
	eq(char.lifetime.catches, 2, "lifetime")
	eq(#char.history, 1, "past sessions")
	eq(char.history[1].catches, 2, "the past session's catches")
	game:Fish({ { I.SNAPPER } })
	eq(char.session.catches, 1, "the new session")
	eq(char.lifetime.catches, 3, "lifetime")
end)

test("a new session starts by the rule you chose", function()
	local function After(rule, seconds)
		local game = T.Fisher()
		game.env.OneCastDB.sessionStart = rule
		game:Fish({ { I.SNAPPER } })
		game:Wait(seconds)
		game:Press("F")
		return game.env.OneCastCharDB.session.casts
	end
	eq(After("manual", 40000), 2, "by hand only")
	eq(After("break", 20 * 60), 2, "after a 20 minute break")
	eq(After("break", 40 * 60), 1, "after a 40 minute break")
	eq(After("day", 3600), 2, "the same day")
	eq(After("day", 10 * 3600), 1, "the next day")
end)

test("the lists that would grow for ever don't", function()
	local game = T.Fisher({ bagSize = 200 })
	for _ = 1, 45 do
		game:Fish({ { I.SNAPPER }, { I.EEL }, { I.RARE } })
		game.env.SlashCmdList.ONECAST("reset")
	end
	local char = game.env.OneCastCharDB
	eq(#char.log, 100, "catch log")
	eq(#char.history, 40, "past sessions")
	ok(#char.notable <= 100, "notable catches")
	eq(char.lifetime.items[I.SNAPPER].count, 45, "lifetime")
end)

test("the fishing log puts each day away with its totals", function()
	local game = T.Fisher()
	game:Fish({ { I.SNAPPER, 2 } })
	game:Fish({ { I.EEL } })
	game:Wait(24 * 3600)
	game:Fish({ { I.SNAPPER } })
	local diary = game.env.OneCastDB.diary[game.guid]
	eq(#diary.days, 1, "days put away")
	eq(diary.days[1].day, 20261223, "the first day")
	eq(diary.days[1].catches, 2, "its catches")
	eq(diary.days[1].items[I.SNAPPER], 2, "its snappers")
	eq(diary.today.day, 20261224, "today")
	eq(diary.today.catches, 1, "today's catches")
	game:Wait(24 * 3600)
	game:Fish({ { I.SNAPPER } })
	eq(#diary.days, 2, "days put away, a day later")
end)

test("a player's characters are kept apart, and added up once", function()
	local first = T.Fisher()
	first:Fish({ { I.SNAPPER, 2 } })
	local saves = first:Logout()
	local mine = saves.OneCastCharDB
	saves.OneCastCharDB = nil -- another character: the account's saves, none of its own
	local second = T.Fisher({ saves = saves, name = "Bea", guid = "Player-1-00000002" })
	second:Fish({ { I.SNAPPER, 3 } })
	eq(second.env.OneCastCharDB.lifetime.items[I.SNAPPER].count, 3, "the second's own")
	eq(second.ns.Collection.Get(I.SNAPPER).total, 5, "both in the collection")
	saves = second:Logout()
	saves.OneCastCharDB = mine
	first = T.Fisher({ saves = saves })
	eq(first.env.OneCastCharDB.lifetime.items[I.SNAPPER].count, 2, "the first's own")
	eq(first.ns.Collection.Get(I.SNAPPER).total, 5, "both, after logging back in")
end)

test("starting over clears one character's fishing and keeps the rest", function()
	local game = T.Fisher()
	game:Fish({ { I.SNAPPER, 2 } })
	game.env.OneCastCharDB.lureChoice = I.BAUBLE
	local saves = game:Logout()
	saves.OneCastCharDB = nil
	game = T.Fisher({ saves = saves, name = "Bea", guid = "Player-1-00000002" })
	game:Fish({ { I.SNAPPER, 3 } })
	game.env.OneCastCharDB.lureChoice = I.CRAWLERS
	game.env.StaticPopupDialogs.ONECAST_START_OVER.OnAccept()
	eq(game.reloads, 1, "reloads")
	game = Relog(game)
	eq(game.env.OneCastCharDB.lifetime.catches, 0, "this character's catches")
	eq(game.env.OneCastCharDB.lureChoice, I.CRAWLERS, "this character's settings")
	eq(game.ns.Collection.Get(I.SNAPPER).total, 2, "the other's, in the collection")
	eq(game.env.OneCastDB.diary["Player-1-00000002"], nil, "this character's days")
	ok(game.env.OneCastDB.diary["Player-1-00000001"], "the other's days")
end)

test("a wanted fish is counted down to its number", function()
	local game = T.Fisher()
	game.env.StaticPopupDialogs.ONECAST_GOAL.OnAccept({ editBox = { GetText = function() return "4" end } },
		{ itemID = I.EEL, name = "Stonescale Eel" })
	game:Fish({ { I.EEL, 3 } })
	game:Fish({ { I.SNAPPER, 3 } })
	game:Fish({ { I.EEL, 3 } })
	local wanted = game.env.OneCastCharDB.wanted[I.EEL]
	eq(wanted.target, 4, "wanted")
	eq(wanted.got, 6, "caught")
end)

test("the cast key opens a bloated fish, and what's inside is counted for it", function()
	local game = T.Fisher({ inside = { [I.BLOATED] = { { I.JUNK, 1 } } } })
	game.env.OneCastDB.openWithCast = true
	game:Fish({ { I.BLOATED } })
	eq(game:Press("F"), "open")
	game:Wait(1)
	local char = game.env.OneCastCharDB
	eq(char.session.opened[I.BLOATED], 1, "opened")
	eq(char.session.contents[I.JUNK].count, 1, "what was inside")
	eq(char.session.catches, 1, "it isn't a second catch")
	eq(game:Press("F"), "cast", "with nothing left to open")
end)

test("only grey junk you fished up is sold", function()
	local game = T.Fisher({ bag = { [2] = 1 }, items = { [2] = { name = "Grey Thing", class = 15, subclass = 0, equip = "", quality = 0, price = 5 } } })
	game.env.OneCastDB.junkMode = "auto"
	game:Fish({ { I.JUNK, 2 } })
	game:Fish({ { I.SNAPPER } })
	game.vendor = {}
	game.env.MerchantFrame:Show()
	game:Fire("MERCHANT_SHOW")
	game:Wait(3)
	eq(#game.sold, 1, "stacks sold")
	eq(game.sold[1], I.JUNK)
	eq(game:Count(2), 1, "the grey item that wasn't fished up")
	eq(game:Count(I.SNAPPER), 1, "the fish")
end)

test("skill-ups are counted from the session's first cast", function()
	local game = T.Fisher({ skill = 150 })
	game:Fish({ { I.SNAPPER } })
	game.skill = 151
	game:Fire("SKILL_LINES_CHANGED")
	game:Fish({ { I.SNAPPER } })
	local char = game.env.OneCastCharDB
	eq(char.session.skillStart, 150, "where the session began")
	eq(char.skill.rank, 151, "the skill now")
	eq(char.skill.catches, 1, "catches since the skill-up")
	eq(char.bests.skill.value, 1, "the best session's gain")
end)

test("the zones are priced the same together as one by one, and their fish counted as the book has them", function()
	local game = T.Fisher({ saves = assert(loadfile("tests/saves/1.4.0.lua"))(), elapsed = 90000 })
	local Stats, Book, Collection = game.ns.Stats, game.ns.Book, game.ns.Collection
	local list = Stats.ZoneList(true)
	eq(#list, 2, "zones fished")
	local prices = {}
	for _, z in ipairs(list) do
		ok(Stats.WorthNow(z.totals) > 0, z.name .. " is worth something")
		eq(Stats.WorthNow(z.totals, prices), Stats.WorthNow(z.totals), z.name)
		local count = Book.ZoneFishCount(z.name)
		eq(count.caught + #count.missing, count.total, "fish in " .. z.name)
		for _, fish in ipairs(count.missing) do
			eq(Collection.Get(fish.id).total, 0, fish.name .. " caught")
		end
	end
	eq(Collection.CaughtIn(I.EEL, "Stranglethorn Vale"), true)
	eq(Collection.CaughtIn(I.EEL, "Westfall"), false)
end)
