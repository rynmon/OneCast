-- The cast key: one press casts, the next reels in, and everything borrowed for it is given back.

local T = ...
local test, eq, ok, I = T.test, T.eq, T.ok, T.ITEMS

local CAST = "CLICK OneCastButton:LeftButton"

-- Every setting OneCast borrows, as it was before.
local function CVars(game)
	local copy = {}
	for name, value in pairs(game.cvars) do
		copy[name] = value
	end
	return copy
end

-- The game casts on the key going down or coming up, by a setting: both must work.
for _, setting in ipairs({ { "down", "1" }, { "up", "0" } }) do
	local how = " (keys act on the way " .. setting[1] .. ")"
	local function Player(options, login)
		local game = (login or T.Fisher)(options)
		game.cvars.ActionButtonUseKeyDown = setting[2]
		return game
	end

	test("the first press puts the pole on, and the next casts" .. how, function()
		local game = Player(nil, T.Login)
		eq(game:Press("F"), nil, "first press")
		eq(game.casts, 0, "casts with no pole on")
		game:Wait(1)
		eq(game.worn[16], I.POLE, "main hand")
		eq(game:Press("F"), "cast", "second press")
	end)

	test("one key casts, reels in and casts again" .. how, function()
		local game = Player()
		for i = 1, 3 do
			eq(game:Press("F"), "cast")
			eq(game.casts, i, "casts")
			game:Wait(10)
			game.hook = { { I.SNAPPER } }
			eq(game:Press("F"), "reel")
			eq(game.casts, i, "the press that reeled in must not cast as well")
			game:Wait(3)
		end
		eq(game:Count(I.SNAPPER), 3, "fish in the bags")
	end)

	test("letting go of the reel press late doesn't cast" .. how, function()
		local game = Player()
		game:Press("F")
		game:Wait(10)
		game:Key("F", true)
		eq(game.line, nil, "the line's in")
		game:Wait(0.3)
		game:Key("F", false)
		eq(game.casts, 1, "casts")
		game:Wait(2)
		eq(game:Press("F"), "cast", "the next press")
	end)

	test("holding the key while the pole arrives doesn't cast" .. how, function()
		local game = Player(nil, T.Login)
		game:Key("F", true)
		game:Wait(0.5)
		eq(game.worn[16], I.POLE, "main hand")
		game:Key("F", false)
		eq(game.casts, 0, "casts")
		eq(game:Press("F"), "cast", "the next press")
	end)
end

-- As OneCast.lua has it: the second click's way down only rebinds the button, and its way up casts.
-- Whether the game also sends the way down to the new binding isn't known here, so it isn't tested.
test("a double right-click casts, and gives the button back", function()
	local game = T.Fisher()
	game.cvars.ActionButtonUseKeyDown = "0"
	local world = game.env.WorldFrame
	local function RightClick()
		world.__scripts.OnMouseDown(world, "RightButton")
		game:Key("BUTTON2", false)
	end
	RightClick()
	eq(game.casts, 0, "casts after one click")
	game:Wait(1)
	RightClick()
	eq(game.casts, 0, "casts after two slow clicks")
	game:Wait(0.2)
	RightClick()
	eq(game.casts, 1, "casts after a double click")
	eq(game:Bound("BUTTON2"), nil, "the right button afterwards")
end)

test("the cast key is the reel key only while the line is out", function()
	local game = T.Fisher()
	eq(game:Bound("F"), CAST)
	game:Press("F")
	eq(game:Bound("F"), "INTERACTTARGET", "with the line out")
	game:Wait(31)
	eq(game.line, nil, "the cast ran out")
	eq(game:Bound("F"), CAST, "with the line in")
end)

test("every key bound to cast reels in too", function()
	local game = T.Fisher({ bindings = { G = CAST } })
	game:Press("G")
	eq(game:Bound("F"), "INTERACTTARGET")
	eq(game:Bound("G"), "INTERACTTARGET")
end)

test("the game's settings are borrowed for a cast and given back", function()
	local game = T.Fisher()
	local before = CVars(game)
	game:Press("F")
	eq(game.cvars.SoftTargetInteract, "3", "soft interact with the line out")
	eq(game.cvars.Sound_SFXVolume, "1", "the splash, turned up")
	game:Wait(31)
	T.same(game.cvars, before, "settings")
end)

test("a setting you change with the line out stays as you left it", function()
	local game = T.Fisher()
	game:Press("F")
	game.cvars.Sound_SFXVolume = "0.2"
	game:Wait(31)
	eq(game.cvars.Sound_SFXVolume, "0.2")
	eq(game.cvars.SoftTargetInteract, "1", "the others are still given back")
end)

test("logging out with the line out saves your own settings", function()
	local game = T.Fisher()
	game.env.OneCastDB.quietOthers = true
	game.env.OneCastDB.autoLootFishing = true
	game.cvars.autoLootDefault = "0"
	local before = CVars(game)
	game:Fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
	eq(game.cvars.Sound_MusicVolume, "0", "music while the pole is on")
	eq(game.cvars.autoLootDefault, "1", "auto loot while the pole is on")
	game:Press("F")
	game:Logout()
	T.same(game.cvars, before, "settings")
end)

test("music is turned down only while the pole is on", function()
	local game = T.Login({ bag = { [I.POLE] = 1 } })
	game.env.OneCastDB.quietOthers = true
	game.env.OneCastDB.quietLevel = 50
	eq(game.cvars.Sound_MusicVolume, "0.4")
	game:Press("F")
	game:Wait(1)
	eq(game.cvars.Sound_MusicVolume, "0.2", "with the pole on")
	game:Press("F")
	game:Wait(100)
	eq(game.worn[16], I.SWORD, "main hand")
	eq(game.cvars.Sound_MusicVolume, "0.4", "with the sword back on")
end)

-- Combat: the pretend game refuses any change to keys or secure buttons then, as the real one does.

test("combat gives the key and settings back before the game locks them", function()
	local game = T.Fisher()
	local before = CVars(game)
	game:Press("F")
	game:EnterCombat()
	eq(game:Bound("F"), CAST)
	T.same(game.cvars, before, "settings")
end)

test("presses, catches and gear in combat never touch what's locked", function()
	local game = T.Login({ bag = { [I.POLE] = 1, [I.BAUBLE] = 3 } })
	game.env.OneCastCharDB.autoLure, game.env.OneCastCharDB.lureChoice = true, I.BAUBLE
	game.env.OneCastDB.poleKey = "SPACE"
	game:EnterCombat()
	game:Press("F")
	game:Wait(90)
	game:Fire("PLAYER_EQUIPMENT_CHANGED", 16, false)
	game:Fire("PLAYER_ENTERING_WORLD", false, false)
	game:Fire("SPELLS_CHANGED")
	game.env.OneCast_RestoreWeapons()
	game.env.OneCastTackleButton:Click()
	game:LeaveCombat()
end)

test("a line still out after combat can be reeled in", function()
	local game = T.Fisher()
	game:Press("F")
	game:Wait(3)
	game:EnterCombat()
	game:Wait(3)
	game:LeaveCombat()
	eq(game:Bound("F"), "INTERACTTARGET")
	game.hook = { { I.SNAPPER } }
	eq(game:Press("F"), "reel")
	eq(game:Count(I.SNAPPER), 1, "fish in the bags")
end)

test("a line lost in combat leaves the key casting", function()
	local game = T.Fisher()
	game:Press("F")
	game:EnterCombat()
	game:Wait(31)
	game:LeaveCombat()
	eq(game:Bound("F"), CAST)
	eq(game:Press("F"), "cast")
end)

test("the key casts again if the game never says the line came in", function()
	local game = T.Fisher()
	game:Press("F")
	game.line = nil -- lost, and no event
	game:Wait(5)
	eq(game:Bound("F"), CAST)
	eq(game.cvars.SoftTargetInteract, "1", "soft interact")
end)

test("the key casts again after a loading screen", function()
	local game = T.Fisher()
	game:Press("F")
	game.line = nil
	game:Fire("PLAYER_ENTERING_WORLD", false, false)
	eq(game:Bound("F"), CAST)
end)

test("the pole key casts with the pole on, and jumps without it", function()
	local game = T.Login({ bindings = { SPACE = "JUMP" } })
	game.env.OneCastDB.poleKey = "SPACE"
	eq(game:Press("SPACE"), "JUMP")
	game:Press("F")
	game:Wait(1)
	eq(game:Press("SPACE"), "cast", "with the pole on")
	eq(game:Press("SPACE"), "reel", "with the line out")
	game:EnterCombat()
	eq(game:Press("SPACE"), "JUMP", "in combat")
	eq(game.bindings.SPACE, "JUMP", "the saved binding")
end)

test("a controller's button casts and reels with the pole on, and is the game's without it", function()
	local game = T.Fisher({ gamepad = true, bindings = { PAD1 = "JUMP" } })
	eq(game:Press("PAD1"), "cast")
	game:Wait(10)
	game.hook = { { I.SNAPPER } }
	eq(game:Press("PAD1"), "reel")
	game:Wait(2)
	eq(game:Press("PAD1"), "cast", "again")
	game:EnterCombat()
	eq(game:Press("PAD1"), "JUMP", "in combat")
	game:LeaveCombat()
	game:Wait(31)
	game:Wear(16, I.SWORD)
	game:Wait(1)
	eq(game:Press("PAD1"), "JUMP", "with a sword in hand")
end)

test("casts on a client in another language", function()
	local game = T.Login({ locale = "deDE", fishingName = "Angeln" })
	game:Press("F")
	game:Wait(1)
	eq(game:Press("F"), "cast")
	eq(game:Bound("F"), "INTERACTTARGET", "with the line out")
	game:Wait(10)
	game.hook = { { I.SNAPPER } }
	eq(game:Press("F"), "reel")
	eq(game.env.OneCastCharDB.session.catches, 1, "catches")
end)

test("a saved language loads only that language's phrases", function()
	local english = T.Login({ locale = "enUS" })
	eq(english.ns.locale, "enUS")
	eq(next(english.ns.LOCALES), nil, "no translation table loaded for default English")

	local german = T.Login({ locale = "enUS", saves = { OneCastDB = { language = "deDE" } } })
	eq(german.ns.locale, "deDE")
	eq(german.ns.L["Larger text"], "Größerer Text")
	eq(german.ns.LOCALES.frFR, nil, "unused languages aren't loaded")

	local unshowable = T.Login({ locale = "enUS", saves = { OneCastDB = { language = "ruRU" } } })
	eq(unshowable.ns.locale, "enUS", "a script this client can't draw falls back to the game's")
end)

test("a controller's triggers lend the fishing button without a pole, and idle frames stay hidden without a pad", function()
	local buttons = { false, false }
	local names = { "PADLTRIGGER", "PADRTRIGGER" }
	local game = T.Login({
		gamepad = false,
		bindings = { PAD1 = "JUMP" },
		prepare = function(G)
			G.C_GamePad.GetDeviceMappedState = function() return { buttonCount = 2, buttons = buttons } end
			G.C_GamePad.ButtonIndexToBinding = function(i) return names[i + 1] end
		end,
	})
	-- Without a controller, no OnUpdate frame is running.
	local activeUpdaters = 0
	for _, f in ipairs(game.frames) do
		if f.__scripts.OnUpdate and f:IsVisible() then
			activeUpdaters = activeUpdaters + 1
		end
	end
	eq(activeUpdaters, 0, "no idle OnUpdate without a controller")

	-- Connecting a controller wakes the watcher; holding both triggers lends PAD1 to put the pole on.
	game.gamepad = true
	game:Fire("GAME_PAD_CONNECTED")
	game:Wait(0.1)
	eq(game:Bound("PAD1"), "JUMP", "without triggers")
	buttons[1], buttons[2] = true, true
	game:Wait(0.1)
	eq(game:Bound("PAD1"), "CLICK OneCastButton:LeftButton", "with both triggers held")
	buttons[2] = false
	game:Wait(0.1)
	eq(game:Bound("PAD1"), "JUMP", "after releasing a trigger")

	-- Disconnecting hides the polling frame again.
	game.gamepad = false
	game:Fire("GAME_PAD_DISCONNECTED")
	game:Wait(0.1)
	activeUpdaters = 0
	for _, f in ipairs(game.frames) do
		if f.__scripts.OnUpdate and f:IsVisible() then
			activeUpdaters = activeUpdaters + 1
		end
	end
	eq(activeUpdaters, 0, "polling frame hides again after disconnect")
end)

-- The weapons -------------------------------------------------------------------------------

test("your weapons go back on after fishing", function()
	local game = T.Login()
	game.env.OneCastDB.restoreDelay = 60
	game:Press("F")
	game:Wait(1)
	eq(game.worn[17], nil, "the off hand, with a pole on")
	game:Fish({ { I.SNAPPER } }) -- two seconds past the line coming in
	game:Wait(50)
	eq(game.worn[16], I.POLE, "still time to cast again")
	game:Wait(15)
	eq(game.worn[16], I.SWORD, "main hand")
	eq(game.worn[17], I.SHIELD, "off hand")
	eq(game.env.OneCastCharDB.savedWeapons, nil, "nothing left to put back")
end)

test("your weapons wait while you keep fishing", function()
	local game = T.Login()
	game.env.OneCastDB.restoreDelay = 10 -- less than a cast takes
	game:Press("F")
	game:Wait(1)
	for _ = 1, 8 do
		game:Fish({ { I.SNAPPER } }, 25)
		eq(game.worn[16], I.POLE, "main hand")
	end
end)

test("combat puts your weapon in hand", function()
	local game = T.Login()
	game:Press("F")
	game:Wait(1)
	game:Press("F")
	game:EnterCombat()
	game:Wait(1)
	eq(game.worn[16], I.SWORD, "main hand, in combat")
	game:LeaveCombat()
	game:Wait(2)
	eq(game.worn[17], I.SHIELD, "off hand, after it")
end)

test("a weapon sold since doesn't stop the rest going back", function()
	local game = T.Login()
	game:Press("F")
	game:Wait(1)
	game:Take(I.SWORD)
	game:Press("F")
	game:Wait(100)
	eq(game.worn[17], I.SHIELD, "off hand")
	eq(game.worn[16], nil, "the pole comes off")
	eq(game:Count(I.POLE), 1, "and into the bags")
end)

test("weapons you change yourself are left alone", function()
	local game = T.Login()
	game:Press("F")
	game:Wait(5)
	game:Wear(16, I.RARE) -- the 17 Pound Catfish is a weapon too
	game:Wait(120)
	eq(game.worn[16], I.RARE, "main hand")
	eq(game.worn[17], nil, "off hand")
end)

test("weapons saved before a disconnect still go back", function()
	local game = T.Login()
	game:Press("F")
	game:Wait(1)
	local again = T.Login({ saves = game:Logout(), worn = game.worn, bag = { [I.SWORD] = 1, [I.SHIELD] = 1 } })
	again.env.OneCast_RestoreWeapons()
	again:Wait(3)
	eq(again.worn[16], I.SWORD, "main hand")
	eq(again.worn[17], I.SHIELD, "off hand")
end)

test("the best pole is used, and another if it won't go on", function()
	local game = T.Login({ bag = { [I.POLE] = 1, [I.BEST_POLE] = 1 } })
	game:Press("F")
	game:Wait(1)
	eq(game.worn[16], I.BEST_POLE)

	game = T.Login({ bag = { [I.POLE] = 1, [I.BEST_POLE] = 1 }, refuses = { [I.BEST_POLE] = true } })
	for _ = 1, 4 do
		game:Press("F")
		game:Wait(4)
	end
	eq(game.worn[16], I.POLE, "once the best has failed three times")
end)

test("fishing gear goes on with the pole and comes off with it", function()
	local game = T.Login({ worn = { [16] = I.SWORD, [17] = I.SHIELD, [1] = I.HOOD }, bag = { [I.POLE] = 1, [I.FISHING_HAT] = 1 } })
	game:Press("F")
	game:Wait(1)
	eq(game.worn[1], I.FISHING_HAT, "head, fishing")
	game.env.OneCast_RestoreWeapons()
	game:Wait(3)
	eq(game.worn[1], I.HOOD, "head, after")
	eq(game.worn[16], I.SWORD, "main hand")
	eq(game.worn[17], I.SHIELD, "off hand")
end)

test("full bags are mentioned once", function()
	local game = T.Fisher({ bagSize = 1, bag = { [I.HOOD] = 1 } })
	for _ = 1, 3 do
		game:Press("F")
		game:Wait(31)
	end
	local times = 0
	for _, line in ipairs(game.chat) do
		times = times + (line:find("your bags are full", 1, true) and 1 or 0)
	end
	eq(times, 1)
end)
