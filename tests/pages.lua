-- Every page opens, repaints and answers the mouse without an error, new or full of fish, in every
-- language. What's on them isn't checked: that still needs a look in the game.

local T = ...
local test, ok, I = T.test, T.ok, T.ITEMS

local COMMANDS = { "", "setup", "stats", "session", "spots", "records", "plan", "biting", "tackle", "wardrobe", "book", "journey",
	"achievements", "log", "camp", "contest", "feedback", "report", "new", "search eel", "route", "help", "theme", "scale 90" }

-- Point at everything on show, as a mouse would.
local function Hover(game)
	for i = 1, #game.frames do
		local frame = game.frames[i]
		if frame.__scripts.OnEnter and frame:IsVisible() then
			frame.__scripts.OnEnter(frame)
			if frame.__scripts.OnLeave then
				frame.__scripts.OnLeave(frame)
			end
		end
	end
end

local function OpenAll(game, commands)
	for _, command in ipairs(commands or COMMANDS) do
		local fine, why = xpcall(function()
			game.env.SlashCmdList.ONECAST(command)
			game:Wait(1)
			Hover(game)
		end, debug.traceback)
		ok(fine, "/onecast " .. command .. ": " .. tostring(why))
	end
end

local function Saves()
	return assert(loadfile("tests/saves/1.4.0.lua"))()
end

test("every page opens for a new player", function()
	OpenAll(T.Login())
end)

test("every page opens for someone who has fished", function()
	local game = T.Fisher({ saves = Saves(), elapsed = 90000 })
	game:Fish({ { I.SNAPPER, 2 }, { I.RARE, 1 } })
	OpenAll(game)
	game:Fish({ { I.EEL, 1 } }) -- with a page open
end)

test("every page opens for the Horde", function()
	OpenAll(T.Login({ faction = "Horde", saves = Saves(), elapsed = 90000 }))
end)

for _, language in ipairs({ "deDE", "esES", "frFR", "koKR", "ptBR", "ruRU", "zhCN" }) do
	test("every page opens in " .. language, function()
		OpenAll(T.Fisher({ locale = language, saves = Saves(), elapsed = 90000 }))
	end)
end

test("every theme can be put on", function()
	local game = T.Fisher({ saves = Saves(), elapsed = 90000 })
	game.env.SlashCmdList.ONECAST("stats")
	for _, theme in ipairs(game.ns.Theme.ORDER) do
		OpenAll(game, { "theme " .. theme })
		T.eq(game.env.OneCastDB.theme, theme)
	end
end)
