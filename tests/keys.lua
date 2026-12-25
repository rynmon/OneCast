-- Choosing the cast key and the one for while the pole is on, in Options and in the setup: what each press does to the
-- game's own bindings, and that a key OneCast lets go of does what it did before.

local T = ...
local test, eq, ok = T.test, T.eq, T.ok
local CAST = "CLICK OneCastButton:LeftButton"

local function Find(game, fits)
	for i = 1, #game.frames do
		local frame = game.frames[i]
		if frame:IsVisible() and rawget(frame, "onChange") and fits(frame) then
			return frame
		end
	end
	error("no such key button")
end

-- Options > Fishing's two key buttons: the cast key's, and the pole's.
local function Buttons(game)
	game.env.SlashCmdList.ONECAST("")
	game.ns.Hub.ShowOptions("Fishing")
	return Find(game, function(b) return not b.pole and not b.main end), Find(game, function(b) return b.pole end)
end

-- The setup's one key button.
local function Main(game)
	game.env.SlashCmdList.ONECAST("key")
	return Find(game, function(b) return b.main end)
end

local function Choose(button, key)
	button.__scripts.OnClick(button, "LeftButton")
	button.__scripts.OnKeyDown(button, key)
end

local function Clear(button)
	button.__scripts.OnClick(button, "RightButton")
end

-- Answer the question about a key in use: "OnAccept" (only with the pole on) or "OnAlt" (all the time).
local function Answer(game, how)
	eq(game.popup, "ONECAST_KEY_IN_USE", "the question")
	game.env.StaticPopupDialogs.ONECAST_KEY_IN_USE[how](nil, game.popupData)
	game.popup = nil
end

local function Start()
	local game = T.Login({ bindings = { SPACE = "JUMP", G = "TOGGLEGUILD" } })
	return game, Buttons(game)
end

test("a free key is taken without a question, and right-click clears it", function()
	local game, cast = Start()
	Choose(cast, "H")
	eq(game.popup, nil, "popup")
	eq(game.bindings.H, CAST)
	eq(game.bindings.F, nil, "the old key")
	Clear(cast)
	eq(game.bindings.H, nil)
	eq(game.env.GetBindingKey(CAST), nil)
	Clear(cast) -- nothing to clear
end)

test("a key in use is left alone until the question's answered", function()
	local game, cast = Start()
	Choose(cast, "SPACE")
	eq(game.popup, "ONECAST_KEY_IN_USE")
	eq(game.bindings.SPACE, "JUMP")
	eq(game.bindings.F, CAST)
end)

test("Space only with the pole on keeps its jump, and the cast key", function()
	local game, cast = Start()
	Choose(cast, "SPACE")
	Answer(game, "OnAccept")
	eq(game.bindings.SPACE, "JUMP")
	eq(game.env.OneCastDB.poleKey, "SPACE")
	eq(game.bindings.F, CAST)
end)

test("Space all the time gives the jump back when it's cleared, even after a logout", function()
	local game, cast = Start()
	Choose(cast, "SPACE")
	Answer(game, "OnAlt")
	eq(game.bindings.SPACE, CAST)
	local bindings = game.bindings
	game = T.Login({ saves = game:Logout(), bindings = bindings })
	game.bindings.F = nil -- Login's own
	Clear((Buttons(game)))
	eq(game.bindings.SPACE, "JUMP")
	eq(next(game.env.OneCastDB.keyBefore), nil, "kept notes")
end)

test("another cast key gives the last one its job back", function()
	local game, cast = Start()
	Choose(cast, "G")
	Answer(game, "OnAlt")
	Choose(cast, "H")
	eq(game.bindings.G, "TOGGLEGUILD")
	eq(game.bindings.H, CAST)
end)

test("the same cast key again doesn't forget its old job", function()
	local game, cast = Start()
	Choose(cast, "G")
	Answer(game, "OnAlt")
	Choose(cast, "G")
	eq(game.popup, nil, "popup")
	Clear(cast)
	eq(game.bindings.G, "TOGGLEGUILD")
end)

test("a jump lost to an older version comes back", function()
	local game = T.Login()
	game.bindings.SPACE, game.bindings.F = CAST, nil
	Clear((Buttons(game)))
	eq(game.bindings.SPACE, "JUMP")
end)

test("the cast key set as the pole's key moves over", function()
	local game, cast, pole = Start()
	Choose(cast, "SPACE")
	Answer(game, "OnAlt")
	Choose(pole, "SPACE")
	eq(game.bindings.SPACE, "JUMP")
	eq(game.env.OneCastDB.poleKey, "SPACE")
	ok(game.ns.Onboarding.Bound(), "a key to fish with")
	Clear(pole)
	eq(game.env.OneCastDB.poleKey, false)
end)

test("the pole's key made the cast key fishes all the time instead", function()
	local game, cast, pole = Start()
	Choose(pole, "SPACE")
	Choose(cast, "SPACE")
	Answer(game, "OnAlt")
	eq(game.bindings.SPACE, CAST)
	eq(game.env.OneCastDB.poleKey, false)
end)

test("character bindings keep their notes with the character", function()
	local game, cast = Start()
	game.env.GetCurrentBindingSet = function() return 2 end
	Choose(cast, "G")
	Answer(game, "OnAlt")
	eq(game.env.OneCastCharDB.keyBefore.G, "TOGGLEGUILD")
	eq(game.env.OneCastDB.keyBefore, nil)
end)

test("Escape and combat change nothing", function()
	local game, cast = Start()
	Choose(cast, "ESCAPE")
	eq(game.bindings.F, CAST)
	Choose(cast, "SPACE")
	game:EnterCombat()
	Answer(game, "OnAlt")
	Clear(cast)
	eq(game.bindings.SPACE, "JUMP")
	eq(game.bindings.F, CAST)
end)

test("the setup: Space fishes only with the pole on, and still jumps", function()
	local game = Start()
	local main = Main(game)
	Choose(main, "SPACE")
	eq(game.popup, nil, "popup")
	eq(game.bindings.SPACE, "JUMP")
	eq(game.bindings.F, nil, "the old key")
	eq(game.env.OneCastDB.poleKey, "SPACE")
	eq(game.ns.Onboarding.When(main), "pole")
	ok(game.ns.Onboarding.MainKeyNote():find("JUMP", 1, true), "the note names its job")
end)

test("the setup: one key, switched between all the time and only with the pole on", function()
	local game = Start()
	local main = Main(game)
	Choose(main, "SPACE")
	game.ns.Onboarding.SetWhen(main, "always")
	eq(game.bindings.SPACE, CAST)
	eq(game.env.OneCastDB.poleKey, false)
	game.ns.Onboarding.SetWhen(main, "pole")
	eq(game.bindings.SPACE, "JUMP")
	eq(game.env.OneCastDB.poleKey, "SPACE")
	Clear(main)
	eq(game.env.OneCastDB.poleKey, false)
	eq(game.ns.Onboarding.MainKey(), nil)
	eq(game.ns.Onboarding.MainKeyNote(), nil)
end)

test("the setup: a free key fishes all the time, unless told otherwise first", function()
	local game = Start()
	local main = Main(game)
	Choose(main, "H")
	eq(game.bindings.H, CAST)
	Clear(main)
	game.ns.Onboarding.SetWhen(main, "pole")
	Choose(main, "H")
	eq(game.bindings.H, nil)
	eq(game.env.OneCastDB.poleKey, "H")
end)

test("the setup leaves a second key set in Options alone", function()
	local game = Start()
	game.env.OneCastDB.poleKey = "SPACE"
	Choose(Main(game), "H")
	eq(game.bindings.H, CAST)
	eq(game.env.OneCastDB.poleKey, "SPACE")
end)
