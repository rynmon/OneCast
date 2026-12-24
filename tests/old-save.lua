-- Makes a saved game for the upgrade tests, by running an old version of OneCast and fishing with
-- it. After a release, add its save, so later versions are tested against it:
--
--   git worktree add ../OneCast-old v1.4.0
--   lua5.1 tests/old-save.lua ../OneCast-old > tests/saves/1.4.0.lua
--   git worktree remove ../OneCast-old
--
-- Then add the version to VERSIONS in upgrades.lua. What's fished here is what CAUGHT there expects.

local Client = assert(loadfile("tests/client.lua"))("tests/")
local I = Client.ITEMS

-- Before 1.0, options were on the game's own settings page, and an event went by its older name.
local function OldGame(env)
	local quiet = setmetatable({}, { __index = function() return function() return {} end end })
	env.C_EventUtils = nil
	env.GetWeaponEnchantInfo = function() return false end
	env.GetNumBindings = function() return 0 end
	for _, name in ipairs({ "CreateSettingsListSectionHeaderInitializer", "CreateSettingsButtonInitializer",
		"CreateKeybindingEntryInitializer" }) do
		env[name] = function() return quiet end
	end
	Client.EVENTS.LEARNED_SPELL_IN_TAB = true
	env.Settings = setmetatable({
		RegisterVerticalLayoutCategory = function() return quiet, quiet end,
		RegisterVerticalLayoutSubcategory = function() return quiet, quiet end,
		CreateCheckbox = function() return quiet end,
		CreateSlider = function() return quiet end,
		CreateDropdown = function() return quiet end,
		CreateSliderOptions = function() return quiet end,
		CreateControlTextContainer = function() return quiet end,
		RegisterAddOnCategory = function() end,
		RegisterAddOnSetting = function(_, _, key, store)
			local changed = {}
			return {
				GetValue = function() return store[key] end,
				SetValue = function(self, value)
					store[key] = value
					for _, fn in ipairs(changed) do
						fn(self, value)
					end
				end,
				SetValueChangedCallback = function(_, fn) changed[#changed + 1] = fn end,
			}
		end,
	}, { __index = function(_, name) error("Settings." .. name .. " isn't in the pretend game") end })
end

local dir = assert(arg[1], "which folder is the old version in?")
local beforeOne = Client.TOC(dir).fields.Version:match("^0")
local game = Client.new({ dir = dir, prepare = beforeOne and OldGame or nil,
	bag = { [I.POLE] = 1, [I.BAUBLE] = 5 } })
game:Login()
-- Settings changed from their defaults, as a player would have.
game.env.OneCastDB.statsScale = 120
game.env.OneCastDB.restoreDelay = 30
game.env.OneCastDB.soundBoost = false
if game.env.OneCastCharDB.autoLure ~= nil then
	game.env.OneCastCharDB.lureChoice = I.BAUBLE
end

game:Press("F") -- the pole goes on
game:Wait(1)
for _ = 1, 6 do
	game:Fish({ { I.SNAPPER, 2 } })
end
game:Fish({ { I.RARE, 1 } })
game:Fish("escaped")
game:Wait(3600) -- a break, with the weapons back on
game.zone, game.subZone, game.map = "Stranglethorn Vale", "Booty Bay", 1434
game:Fire("ZONE_CHANGED_NEW_AREA")
game:Press("F")
game:Wait(1)
for _ = 1, 4 do
	game:Fish({ { I.EEL, 1 }, { I.BLACKMOUTH, 1 } })
end
game.env.SlashCmdList.ONECAST("reset")
game:Fish({ { I.JUNK, 1 } })
game:Wait(300)

print("-- Saved by OneCast " .. game.toc.fields.Version .. ", made with tests/old-save.lua.")
print("return " .. Client.Serialize(game:Logout()))
