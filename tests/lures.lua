-- Lures: put on by the cast key when wanted, never wasted, and never in the way of a cast.

local T = ...
local test, eq, ok, I = T.test, T.eq, T.ok, T.ITEMS

local NONE, BEST = 0, -1

-- Someone with a pole on, `lures` in the bags, and the cast key putting on `choice`.
local function Lurer(choice, lures, options)
	options = options or {}
	options.bag = lures
	local game = T.Fisher(options)
	local char = game.env.OneCastCharDB
	char.autoLure, char.lureChoice = true, choice
	game:Quiet()
	return game, char
end

for _, keys in ipairs({ { "down", "1" }, { "up", "0" } }) do
	test("the cast key puts the lure on, waits for it, then casts (keys act on the way " .. keys[1] .. ")", function()
		local game = Lurer(I.BAUBLE, { [I.BAUBLE] = 3 })
		game.cvars.ActionButtonUseKeyDown = keys[2]
		eq(game:Press("F"), "lure", "first press")
		game:Wait(2)
		eq(game:Press("F"), nil, "a press while it goes on")
		ok(game.casting, "the lure must not be interrupted")
		game:Wait(4)
		eq(game.lures, 1, "lures put on")
		eq(game:Press("F"), "cast", "once it's on")
		eq(game:Count(I.BAUBLE), 2, "lures left")
	end)
end

test("one lure lasts until it runs out, and then another goes on", function()
	local game = Lurer(I.BAUBLE, { [I.BAUBLE] = 3 })
	game:Press("F")
	game:Wait(6)
	for _ = 1, 20 do -- 17 seconds each: under six minutes
		game:Fish({ { I.SNAPPER } })
	end
	eq(game.lures, 1, "lures after six minutes")
	game:Wait(300)
	eq(game:LureLeft(), 0, "time left on the first")
	eq(game:Press("F"), "lure")
	game:Wait(6)
	eq(game.lures, 2, "lures after eleven")
end)

test("no lure goes on unless it's asked for", function()
	local game, char = Lurer(I.BAUBLE, { [I.BAUBLE] = 3 })
	char.autoLure = false
	eq(game:Press("F"), "cast", "with the cast key's lures off")
	game = Lurer(NONE, { [I.BAUBLE] = 3 })
	eq(game:Press("F"), "cast", "with no lure chosen")
	eq(game:Count(I.BAUBLE), 3, "lures left")
end)

test("a new character's cast key leaves lures alone", function()
	local game = T.Fisher({ bag = { [I.BAUBLE] = 3 } })
	eq(game:Press("F"), "cast")
end)

test("the lure you chose is never swapped for another", function()
	local game = Lurer(I.BAUBLE, { [I.CRAWLERS] = 3 })
	eq(game:Press("F"), "cast", "with none left")
	ok(game:Said("Casting without a lure."), "chat should say why")
	game:Wait(31)
	game:Quiet()
	eq(game:Press("F"), "cast")
	ok(not game:Said("Casting without a lure."), "but only once")
	eq(game:Count(I.CRAWLERS), 3, "the other lure")
end)

test("\"best\" picks the biggest bonus your skill can use", function()
	local bag = { [I.BAUBLE] = 1, [I.CRAWLERS] = 1, [I.BRIGHT] = 1, [I.ATTRACTOR] = 1 }
	for _, case in ipairs({ { 1, I.BAUBLE }, { 60, I.CRAWLERS }, { 100, I.ATTRACTOR } }) do
		local game = Lurer(BEST, bag, { skill = case[1] })
		eq(game:Press("F"), "lure")
		eq(game.casting.id, case[2], "at " .. case[1] .. " Fishing")
	end
end)

test("a lure needing more skill isn't tried", function()
	local game = Lurer(I.BRIGHT, { [I.BRIGHT] = 1 }, { skill = 60 })
	eq(game:Press("F"), "cast")
	eq(game:Count(I.BRIGHT), 1)
end)

test("conjured lures go first when asked to", function()
	local game, char = Lurer(I.BRIGHT, { [I.BRIGHT] = 1, [I.CAMP_LURE] = 1, [I.SECRET_BAIT] = 1 })
	char.conjuredFirst = true
	game:Press("F")
	eq(game.casting.id, I.CAMP_LURE)
end)

local function OneSpellTwoLures(useKeyDown)
	local game, char = Lurer(I.SECRET_BAIT, { [I.SECRET_BAIT] = 1, [I.BAUBLE] = 1 })
	game.cvars.ActionButtonUseKeyDown = useKeyDown
	game:Press("F")
	game:Wait(6)
	eq(game:Count(I.SECRET_BAIT), 0, "\"Secret\" Bait left")
	eq(char.activeLure, I.SECRET_BAIT, "the lure OneCast shows")
end
test("two lures with one spell are told apart (keys act on the way up)", function()
	OneSpellTwoLures("0")
end)
-- Lure.CastPress only notes which lure it armed on the way up, after the cast has begun: "Secret"
-- Bait is then shown as a Shiny Bauble (the same +25 and 10 minutes).
T.known("two lures with one spell are told apart (keys act on the way down)", function()
	OneSpellTwoLures("1")
end)

test("a lure that won't go on never stops you fishing", function()
	local game = Lurer(I.BAUBLE, { [I.BAUBLE] = 3 })
	game.lureFails = true
	game:Press("F")
	game:Wait(3)
	game:Press("F")
	game:Wait(3)
	eq(game:Press("F"), "cast", "after two tries")
	game:Wait(31)
	eq(game:Press("F"), "cast", "and for a minute")
	game.lureFails = false
	game:Wait(40)
	eq(game:Press("F"), "lure", "then it's tried again")
end)

test("an interrupted lure is tried again at the next press", function()
	local game = Lurer(I.BAUBLE, { [I.BAUBLE] = 3 })
	for _ = 1, 3 do
		eq(game:Press("F"), "lure")
		game:Wait(1)
		game:StopLure()
		game:Wait(1)
	end
	eq(game:Count(I.BAUBLE), 3, "lures left")
end)

test("a lure the game doesn't report isn't used up twice", function()
	local game = Lurer(I.BAUBLE, { [I.BAUBLE] = 3 }, { hidesLures = true })
	game:Press("F")
	game:Wait(6)
	eq(game:Press("F"), "cast")
	game:Wait(400)
	eq(game:Press("F"), "cast", "seven minutes on")
	eq(game.lures, 1)
	game:Wait(240)
	eq(game:Press("F"), "lure", "after its ten minutes")
end)

test("no lure goes on in combat, on a mount or without a pole", function()
	local game = Lurer(I.BAUBLE, { [I.BAUBLE] = 3 }, { mounted = true })
	eq(game:Press("F"), "cast", "mounted")
	game = Lurer(I.BAUBLE, { [I.BAUBLE] = 3 }, { worn = { [16] = I.SWORD } })
	eq(game:Press("F"), "needs a pole")
	eq(game.lures, 0)
end)

test("weapons don't go back on halfway through a lure", function()
	local game = T.Login({ bag = { [I.POLE] = 1, [I.BAUBLE] = 2 } })
	game.env.OneCastDB.restoreDelay = 10
	game:Press("F")
	game:Wait(1)
	game:Press("F")
	game:Wait(31 + 7)
	eq(game.worn[16], I.POLE, "7 seconds after the line came in")
	game.env.OneCastCharDB.autoLure, game.env.OneCastCharDB.lureChoice = true, I.BAUBLE
	eq(game:Press("F"), "lure")
	game:Wait(6)
	eq(game.worn[16], I.POLE)
	eq(game.lures, 1)
end)

-- The tackle box button and the Apply lure key -----------------------------------------------

local function ClickTackleBox(game)
	game.did = nil
	for _, down in ipairs({ true, false }) do
		game:ClickSecure(game.env.OneCastTackleButton, "LeftButton", down)
	end
end

test("the tackle box puts a lure on, and replaces one only with Ctrl", function()
	local game = Lurer(I.BAUBLE, { [I.BAUBLE] = 5 })
	ClickTackleBox(game)
	game:Wait(6)
	eq(game.lures, 1)
	ClickTackleBox(game)
	game:Wait(6)
	eq(game.lures, 1, "with one already on")
	game.modifier = "CTRL"
	ClickTackleBox(game)
	game:Wait(6)
	eq(game.lures, 2, "with Ctrl held")
end)

test("the Apply lure key never replaces a lure, Ctrl or not", function()
	local game = Lurer(I.BAUBLE, { [I.BAUBLE] = 5 }, { bindings = { ["CTRL-L"] = "CLICK OneCastApplyLureButton:LeftButton" } })
	game.modifier = "CTRL"
	for _ = 1, 3 do
		game:Press("CTRL-L")
		game:Wait(6)
	end
	eq(game.lures, 1)
end)

-- The Fishing number ----------------------------------------------------------------------

local function Bonus(game)
	local _, _, bonus = game.ns.Stats.FishingSkill()
	return bonus
end

test("the pole, line, lure and food each count once towards your Fishing", function()
	local game = T.Fisher({ worn = { [16] = I.BEST_POLE }, bag = { [I.BAUBLE] = 1 } })
	eq(Bonus(game), 20, "the pole")
	game.line5, game.bonus = true, 5 -- a fishing line, which the game counts
	game:Fire("UNIT_INVENTORY_CHANGED", "player")
	eq(Bonus(game), 25, "and the line")
	game.env.OneCastCharDB.autoLure, game.env.OneCastCharDB.lureChoice = true, I.BAUBLE
	game:Press("F")
	game:Wait(6)
	eq(Bonus(game), 50, "and the lure")
	game.auras[1249521] = { points = { 18 }, expirationTime = game.env.GetTime() + 900 }
	game.bonus = 5 + 18
	eq(Bonus(game), 68, "and food")
end)

test("a lure just put on isn't counted twice", function()
	-- For a moment its tooltip has no time on it, and reads like an enchant: +65 for a +20 pole and +25 lure.
	-- The game's own number has been seen with the pole in it (bonus), and without.
	for _, counted in ipairs({ 20, 0 }) do
		local game = Lurer(I.BAUBLE, { [I.BAUBLE] = 1 }, { worn = { [16] = I.BEST_POLE }, lureTimeMissing = true, bonus = counted })
		game:Press("F")
		game:Wait(6)
		eq(Bonus(game), 45, "with the game counting " .. counted .. " for the pole")
	end
end)

test("a hat with a lure of its own stays on when that's the lure you use", function()
	local game = Lurer(I.LURE_HAT, { [I.POLE] = 1, [I.FISHING_HAT] = 1 }, { worn = { [1] = I.LURE_HAT, [16] = I.SWORD } })
	game:Press("F")
	game:Wait(1)
	eq(game.worn[1], I.LURE_HAT, "head")
	eq(game:Press("F"), "lure")
	game:Wait(6)
	eq(game:Press("F"), "cast")
end)

test("every lure's bonus and spell match the item's", function()
	local game = T.Fisher()
	local byID = {}
	for _, lure in ipairs(game.ns.Lure.LIST) do
		byID[lure.id] = lure
	end
	for id, item in pairs(I) do
		if type(item) == "table" and item.lure then
			ok(byID[id], item.name .. " is missing")
			eq(byID[id].spell, item.lure.spell, item.name .. "'s spell")
			eq(byID[id].bonus, item.lure.bonus, item.name .. "'s bonus")
			eq(byID[id].minutes, item.lure.minutes, item.name .. "'s minutes")
		end
	end
end)
