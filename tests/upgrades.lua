-- A new version finds an old one's saves: nothing fished is lost, no setting you chose is changed.
-- saves/ holds what each of these versions really wrote, made by fishing with it (old-save.lua).

local T = ...
local test, eq, ok, same, I = T.test, T.eq, T.ok, T.same, T.ITEMS

local VERSIONS = { "0.1.0", "0.6.1", "0.9.1", "1.0.0", "1.2.0", "1.3.0", "1.4.0" }
local HOUR = 3600

-- What old-save.lua fished up, whichever version it was.
local CAUGHT = { [I.SNAPPER] = 12, [I.RARE] = 1, [I.EEL] = 4, [I.BLACKMOUTH] = 4, [I.JUNK] = 1 }
local CASTS, CATCHES, GETAWAYS = 13, 12, 1

local function Saves(version)
	return assert(loadfile("tests/saves/" .. version .. ".lua"))()
end

local function Upgraded(saves, options)
	options = options or {}
	options.saves, options.elapsed = saves, options.elapsed or 5 * HOUR
	return T.Fisher(options)
end

for _, version in ipairs(VERSIONS) do
	test("from " .. version .. ", every catch is still there", function()
		local old = Saves(version)
		local game = Upgraded(old)
		local char = game.env.OneCastCharDB
		eq(char.lifetime.casts, CASTS, "casts")
		eq(char.lifetime.catches, CATCHES, "catches")
		eq(char.lifetime.escapes, GETAWAYS, "getaways")
		eq(char.lifetime.activeTime, old.OneCastCharDB.lifetime.activeTime, "time fishing")
		eq(char.zoneStats.Westfall.catches, 7, "catches in Westfall")
		eq(char.zoneStats["Stranglethorn Vale"].catches, 5, "catches in Stranglethorn")
		eq(char.session.catches, 1, "the session going on")
		eq(#char.log, #old.OneCastCharDB.log, "the catch log")
		same(char.history, old.OneCastCharDB.history, "history")
		for id, n in pairs(CAUGHT) do
			eq(char.lifetime.items[id].count, n, "item " .. id)
		end
		for _, id in ipairs({ I.SNAPPER, I.EEL, I.BLACKMOUTH }) do
			eq(game.ns.Collection.Get(id).total, CAUGHT[id], "item " .. id .. " in the collection")
		end
	end)

	test("from " .. version .. ", the settings you changed stay changed", function()
		local old = Saves(version)
		local db = Upgraded(old).env.OneCastDB
		eq(db.statsScale, 120, "window scale")
		eq(db.restoreDelay, 30, "seconds before weapons go back")
		eq(db.soundBoost, false, "a setting turned off")
		eq(db.softInteract, true, "one left alone")
		for key, value in pairs(old.OneCastCharDB) do
			if key == "lureChoice" or key == "autoLure" then
				eq(Upgraded(old).env.OneCastCharDB[key], value, key)
			end
		end
	end)

	test("from " .. version .. ", fishing carries on from the old totals", function()
		local game = Upgraded(Saves(version))
		game:Fish({ { I.SNAPPER, 1 } })
		game:Fish("escaped")
		local char = game.env.OneCastCharDB
		eq(char.lifetime.casts, CASTS + 2, "casts")
		eq(char.lifetime.catches, CATCHES + 1, "catches")
		eq(char.lifetime.escapes, GETAWAYS + 1, "getaways")
		eq(game.ns.Collection.Get(I.SNAPPER).total, CAUGHT[I.SNAPPER] + 1, "snappers in the collection")
		-- And the upgrade is over and done with: a second login changes nothing.
		local first = game:Logout()
		local second = Upgraded(first, { elapsed = 6 * HOUR }):Logout()
		same(second.OneCastCharDB, first.OneCastCharDB, "OneCastCharDB")
	end)
end

test("a new install starts clean, with the setup", function()
	local game = T.Login()
	local char = game.env.OneCastCharDB
	eq(game.ns.newInstall, true)
	eq(char.lifetime.casts, 0)
	eq(char.autoLure, false, "the cast key and lures")
	for key, value in pairs(game.ns.DEFAULTS) do
		eq(game.env.OneCastDB[key], value, key)
	end
	eq(Upgraded(game:Logout()).ns.newInstall, false, "at the second login")
end)

test("a setting that's off stays off, and one that's new gets its default", function()
	local saves = Saves("1.4.0")
	saves.OneCastDB.minimapButton, saves.OneCastDB.doubleClick = false, nil
	local db = Upgraded(saves).env.OneCastDB
	eq(db.minimapButton, false)
	eq(db.doubleClick, true)
end)

-- Old kinds of data these versions had, that old-save.lua's fishing doesn't make.

test("catch goals and the account's wanted marks become wanted fish", function()
	local saves = Saves("0.6.1")
	saves.OneCastCharDB.goals = { [I.EEL] = { name = "Stonescale Eel", got = 3, target = 10 } }
	saves.OneCastDB.wanted = { [I.EEL] = true, [I.FIREFIN] = true }
	saves.OneCastCharDB.wanted, saves.OneCastCharDB.wantedFromAccount = nil, nil
	local game = Upgraded(saves)
	local wanted = game.env.OneCastCharDB.wanted
	eq(wanted[I.EEL].got, 3, "eels so far")
	eq(wanted[I.EEL].target, 10, "eels wanted")
	ok(wanted[I.FIREFIN], "the account's mark")
	eq(game.env.OneCastCharDB.goals, nil, "the old list")
	-- Taken off the list, it doesn't come back at the next login.
	wanted[I.FIREFIN] = nil
	eq(Upgraded(game:Logout()).env.OneCastCharDB.wanted[I.FIREFIN], nil, "one taken off since")
end)

test("a zone kept under its other name joins the right one", function()
	local saves = Saves("0.6.1")
	local char = saves.OneCastCharDB
	char.zoneStats["The Wailing Caverns"] = { casts = 9, catches = 8, escapes = 0, activeTime = 100, items = {}, zones = {} }
	char.lifetime.zones["The Wailing Caverns"] = 8
	char = Upgraded(saves).env.OneCastCharDB
	eq(char.zoneStats["Wailing Caverns"].catches, 8)
	eq(char.zoneStats["The Wailing Caverns"], nil)
	eq(char.lifetime.zones["Wailing Caverns"], 8)
end)

test("what a rum was wrongly said to hold comes out again", function()
	local saves = Saves("1.0.0")
	local life = saves.OneCastCharDB.lifetime
	life.opened = { [20709] = 2, [I.BLOATED] = 1 }
	life.contents = { [I.EEL] = { count = 5, name = "Stonescale Eel" } }
	life.inside = { [20709] = { [I.EEL] = { count = 3 } }, [I.BLOATED] = { [I.EEL] = { count = 2 } } }
	life = Upgraded(saves).env.OneCastCharDB.lifetime
	eq(life.contents[I.EEL].count, 2, "eels from inside things")
	eq(life.opened[20709], nil, "rums opened")
	eq(life.opened[I.BLOATED], 1, "bloated fish opened")
end)

test("settings that changed shape keep what they meant", function()
	local saves = Saves("1.2.0")
	saves.OneCastDB.newCatchCard, saves.OneCastDB.newCatchStyle = false, nil
	saves.OneCastDB.beamColor = "theme"
	saves.OneCastDB.pageTheme, saves.OneCastDB.sellJunk = "x", true
	local db = Upgraded(saves).env.OneCastDB
	eq(db.newCatchStyle, "off", "the new catch card, turned off")
	eq(db.newCatchCard, nil)
	eq(db.beamColor, "arcane", "the beam's colour")
	eq(db.pageTheme, nil, "a setting that's gone")
	eq(db.sellJunk, nil, "a setting that's gone")
end)

test("a character saved before IDs isn't counted twice in the collection", function()
	local saves = Saves("0.9.1")
	local store = saves.OneCastDB.collection
	store.chars["Ryn-Othername"] = { class = "MAGE", name = "Ryn" }
	store.items[I.SNAPPER].byChar["Ryn-Othername"] = { count = 12, zones = { Westfall = 12 } }
	eq(Upgraded(saves).ns.Collection.Get(I.SNAPPER).total, 12)
end)
