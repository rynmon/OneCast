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

-- Options > Fishing's key button, and the extra key's.
local function Buttons(game)
	game.ns.Hub.ShowOptions("Fishing")
	return Find(game, function(b) return not b.extra end), Find(game, function(b) return b.extra end)
end

-- The setup's key button.
local function Main(game)
	game.ns.Setup.Show(2)
	return Find(game, function(b) return not b.extra and b:GetWidth() > 300 end)
end

local function Choose(button, key)
	button.__scripts.OnClick(button, "LeftButton")
	button.__scripts.OnKeyDown(button, key)
end

local function Clear(button)
	button.__scripts.OnClick(button, "RightButton")
end

-- Space jumps and G opens the guild page; F is the cast key.
local function Start()
	return T.Login({ bindings = { SPACE = "JUMP", G = "TOGGLEGUILD" } })
end

-- The same rules wherever the key's set.
for where, Button in pairs({ ["the setup"] = Main, Options = function(game) return (Buttons(game)) end }) do
	test(where .. ": a free key fishes all the time, and right-click clears it", function()
		local game = Start()
		local key = Button(game)
		Choose(key, "H")
		eq(game.bindings.H, CAST)
		eq(game.bindings.F, nil, "the old key")
		Clear(key)
		eq(game.bindings.H, nil)
		eq(game.ns.Onboarding.MainKey(), nil)
		eq(game.ns.Onboarding.MainKeyNote(), nil)
		Clear(key) -- nothing to clear
	end)

	test(where .. ": Space fishes only with the pole on, and still jumps", function()
		local game = Start()
		local key = Button(game)
		Choose(key, "SPACE")
		eq(game.bindings.SPACE, "JUMP")
		eq(game.bindings.F, nil, "the old key")
		eq(game.env.OneCastDB.poleKey, "SPACE")
		eq(game.ns.Onboarding.When(key), "pole")
		ok(game.ns.Onboarding.MainKeyNote():find("JUMP", 1, true), "the note names its job")
	end)

	test(where .. ": switched between all the time and only with the pole on", function()
		local game = Start()
		local key = Button(game)
		Choose(key, "SPACE")
		game.ns.Onboarding.SetWhen(key, "always")
		eq(game.bindings.SPACE, CAST)
		eq(game.env.OneCastDB.poleKey, false)
		game.ns.Onboarding.SetWhen(key, "pole")
		eq(game.bindings.SPACE, "JUMP")
		eq(game.env.OneCastDB.poleKey, "SPACE")
		Clear(key)
		eq(game.env.OneCastDB.poleKey, false)
	end)

	test(where .. ": the choice made before the key is kept", function()
		local game = Start()
		local key = Button(game)
		Clear(key)
		game.ns.Onboarding.SetWhen(key, "pole")
		Choose(key, "H")
		eq(game.bindings.H, nil)
		eq(game.env.OneCastDB.poleKey, "H")
	end)

	test(where .. ": an extra key is left alone", function()
		local game = Start()
		game.env.OneCastDB.poleKey = "SPACE"
		local key = Button(game)
		Choose(key, "G")
		eq(game.bindings.G, CAST)
		eq(game.env.OneCastDB.poleKey, "SPACE")
	end)

	test(where .. ": Escape and combat change nothing", function()
		local game = Start()
		local key = Button(game)
		Choose(key, "ESCAPE")
		eq(game.bindings.F, CAST)
		game:EnterCombat()
		key.__scripts.OnClick(key, "LeftButton")
		Clear(key)
		game.ns.Onboarding.SetWhen(key, "pole")
		eq(game.bindings.F, CAST)
		eq(game.env.OneCastDB.poleKey, false)
	end)
end

test("Space all the time gives the jump back when it's cleared, even after a logout", function()
	local game = Start()
	local key = Buttons(game)
	Choose(key, "SPACE")
	game.ns.Onboarding.SetWhen(key, "always")
	local bindings = game.bindings
	game = T.Login({ saves = game:Logout(), bindings = bindings })
	game.bindings.F = nil -- Login's own
	Clear((Buttons(game)))
	eq(game.bindings.SPACE, "JUMP")
	eq(next(game.env.OneCastDB.keyBefore), nil, "kept notes")
end)

test("another cast key gives the last one its job back, chosen twice or not", function()
	local game = Start()
	local key = Buttons(game)
	Choose(key, "G")
	game.ns.Onboarding.SetWhen(key, "always")
	Choose(key, "G")
	eq(game.bindings.G, CAST)
	Choose(key, "H")
	eq(game.bindings.G, "TOGGLEGUILD")
	eq(game.bindings.H, CAST)
end)

test("a jump lost to an older version comes back", function()
	local game = T.Login()
	game.bindings.SPACE, game.bindings.F = CAST, nil
	Clear((Buttons(game)))
	eq(game.bindings.SPACE, "JUMP")
end)

test("the extra key is added beside the cast key, and cleared", function()
	local game = Start()
	local _, extra = Buttons(game)
	Choose(extra, "SPACE")
	eq(game.bindings.F, CAST)
	eq(game.bindings.SPACE, "JUMP")
	eq(game.env.OneCastDB.poleKey, "SPACE")
	Clear(extra)
	eq(game.env.OneCastDB.poleKey, false)
	eq(game.bindings.F, CAST)
end)

test("the cast key set as the extra one fishes only with the pole on", function()
	local game = Start()
	local _, extra = Buttons(game)
	Choose(extra, "F")
	eq(game.bindings.F, nil)
	eq(game.env.OneCastDB.poleKey, "F")
end)

test("character bindings keep their notes with the character", function()
	local game = Start()
	game.env.GetCurrentBindingSet = function() return 2 end
	local key = Buttons(game)
	Choose(key, "G")
	game.ns.Onboarding.SetWhen(key, "always")
	eq(game.env.OneCastCharDB.keyBefore.G, "TOGGLEGUILD")
	eq(game.env.OneCastDB.keyBefore, nil)
end)

test("Options' round buttons switch when the key fishes", function()
	local game = Start()
	Choose((Buttons(game)), "SPACE")
	for i = 1, #game.frames do
		local frame = game.frames[i]
		if rawget(frame, "key") == "castWhen:always" then
			frame.__scripts.OnMouseUp(frame, "LeftButton")
		end
	end
	eq(game.bindings.SPACE, CAST)
end)
