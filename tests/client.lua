-- A pretend World of Warcraft Forever client: enough of the game to load OneCast from its TOC and
-- fish with it. It keeps a clock, bags, what you wear, key bindings, CVars, combat and the line in
-- the water, and sends OneCast the events the game would, in the game's order.
--
--   local game = Client.new({ dir = "." })     a character with a sword, and a pole in the bags
--   game:Login()
--   game:Press("F")                            the key goes down and up
--   game:Wait(5)                               time passes: timers run, casts finish
--   local saves = game:Logout()                what the game would write to disk
--   Client.new({ dir = ".", saves = saves })   ...and read back at the next login
--
-- It stands in for the real client's rules OneCast depends on: secure buttons and bindings are locked
-- in combat, gear takes a moment to change, unknown events and widget methods are errors, and saved
-- variables hold plain data only. It can't show how anything looks.

local HERE = (...) or "tests/"
local Widgets = assert(loadfile(HERE .. "widgets.lua"))()
local ITEMS = assert(loadfile(HERE .. "items.lua"))()

local Client = {}
Client.__index = Client

local ADDON = "OneCast"
local FISHING = 7620
local MAIN, OFF = 16, 17
local GEAR_DELAY = 0.1  -- seconds before a swap lands
local LURE_CAST = 5     -- seconds a lure takes to go on
local START = 1798038000 -- 23 December 2026, 15:00 UTC

-- Every event OneCast listens for that Forever has. A misspelled one isn't here, and fails.
Client.EVENTS = {}
for event in ([[
	ADDON_LOADED PLAYER_LOGIN PLAYER_LOGOUT PLAYER_ENTERING_WORLD SPELLS_CHANGED SKILL_LINES_CHANGED PLAYER_LEVEL_UP PLAYER_MONEY
	PLAYER_REGEN_DISABLED PLAYER_REGEN_ENABLED PLAYER_EQUIPMENT_CHANGED PLAYER_STARTED_MOVING PLAYER_TARGET_CHANGED
	PLAYER_SOFT_INTERACT_CHANGED NAME_PLATE_UNIT_ADDED NAME_PLATE_UNIT_REMOVED
	UNIT_SPELLCAST_SENT UNIT_SPELLCAST_START UNIT_SPELLCAST_STOP UNIT_SPELLCAST_SUCCEEDED UNIT_SPELLCAST_FAILED
	UNIT_SPELLCAST_INTERRUPTED UNIT_SPELLCAST_CHANNEL_START UNIT_SPELLCAST_CHANNEL_STOP UNIT_INVENTORY_CHANGED UNIT_AURA
	BAG_UPDATE_DELAYED ITEM_LOCK_CHANGED ITEM_DATA_LOAD_RESULT GET_ITEM_INFO_RECEIVED LOOT_READY LOOT_OPENED LOOT_CLOSED
	MERCHANT_SHOW MERCHANT_CLOSED AUCTION_HOUSE_SHOW AUCTION_HOUSE_CLOSED TRAINER_SHOW TRAINER_UPDATE TRAINER_CLOSED
	TRADE_SKILL_SHOW TRADE_SKILL_CLOSE TRADE_SKILL_LIST_UPDATE LEARNED_SPELL_IN_SKILL_LINE QUEST_TURNED_IN CHAT_MSG_MONSTER_YELL
	UI_ERROR_MESSAGE UI_INFO_MESSAGE SYSMSG ZONE_CHANGED ZONE_CHANGED_INDOORS ZONE_CHANGED_NEW_AREA
	UPDATE_BINDINGS MODIFIER_STATE_CHANGED GLOBAL_MOUSE_DOWN GAME_PAD_CONNECTED GAME_PAD_DISCONNECTED GAME_PAD_ACTIVE_CHANGED
	GAME_PAD_CONFIGS_CHANGED CVAR_UPDATE CALENDAR_UPDATE_EVENT_LIST MINIMAP_UPDATE_TRACKING UI_SCALE_CHANGED DISPLAY_SIZE_CHANGED
	SUPER_TRACKING_CHANGED USER_WAYPOINT_UPDATED
]]):gmatch("%S+") do
	Client.EVENTS[event] = true
end

-- Saved variables ----------------------------------------------------------------------------

-- A value as the game writes it to disk. The game drops what it can't write without a word, so a
-- function or a frame in the saves is an error here.
function Client.Serialize(value, indent, where)
	indent, where = indent or "", where or "saved"
	local kind = type(value)
	if kind == "string" then
		return (string.format("%q", value):gsub("\\\n", "\\n"):gsub("\r", "\\r"))
	elseif kind == "number" then
		if value ~= value or value == math.huge or value == -math.huge then
			error(where .. " is " .. tostring(value) .. ", which doesn't survive being saved")
		end
		return (string.format("%.14g", value))
	elseif kind == "boolean" or kind == "nil" then
		return tostring(value)
	elseif kind ~= "table" then
		error(where .. " is a " .. kind .. ", which can't be saved")
	elseif #indent > 40 then
		error(where .. " goes round in a circle, which can't be saved")
	end
	local keys = {}
	for k in pairs(value) do
		if type(k) ~= "string" and type(k) ~= "number" then
			error(where .. " has a " .. type(k) .. " for a key, which can't be saved")
		end
		keys[#keys + 1] = k
	end
	table.sort(keys, function(a, b)
		if type(a) == type(b) then
			return a < b
		end
		return type(a) == "number"
	end)
	local out = { "{" }
	for _, k in ipairs(keys) do
		out[#out + 1] = indent .. "\t[" .. Client.Serialize(k) .. "] = "
			.. Client.Serialize(value[k], indent .. "\t", where .. "." .. tostring(k)) .. ","
	end
	out[#out + 1] = indent .. "}"
	return table.concat(out, "\n")
end

-- What's read back: a copy, through the text the game would write.
function Client.Reload(value)
	return assert(loadstring("return " .. Client.Serialize(value)))()
end

-- The files --------------------------------------------------------------------------------

local compiled = {} -- a file's code, kept: every test loads them all again
local function Source(dir, file)
	local path = dir .. "/" .. file
	if not compiled[path] then
		local handle = assert(io.open(path, "rb"), "the TOC lists " .. file .. ", which isn't there")
		local text = handle:read("*a")
		handle:close()
		compiled[path] = string.dump(assert(loadstring(text, "@" .. file)))
	end
	return loadstring(compiled[path], "@" .. file)
end

function Client.TOC(dir)
	local toc = { files = {}, fields = {} }
	for line in io.lines(dir .. "/OneCast.toc") do
		line = line:gsub("\r", ""):gsub("^\239\187\191", "")
		local field, value = line:match("^## ([%w%-]+):%s*(.-)%s*$")
		if field then
			toc.fields[field] = value
		elseif line:match("%.lua%s*$") and not line:match("^#") then
			toc.files[#toc.files + 1] = (line:gsub("\\", "/"):gsub("%s+$", ""))
		end
	end
	return toc
end

-- Time -------------------------------------------------------------------------------------

-- Seconds since 1970 for a date in UTC, so tests give the same answer wherever they run.
local function Epoch(t)
	local y, m = t.year, t.month
	if m <= 2 then
		y, m = y - 1, m + 12
	end
	local days = 365 * y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400)
		+ math.floor((153 * (m - 3) + 2) / 5) + t.day - 1 - 719468
	return days * 86400 + (t.hour or 12) * 3600 + (t.min or 0) * 60 + (t.sec or 0)
end

function Client:Now()
	return START + math.floor(self.elapsed)
end

function Client:After(seconds, fn)
	local timer = { at = self.elapsed + seconds, fn = fn, order = #self.timers + self.ran }
	self.timers[#self.timers + 1] = timer
	self.ran = self.ran + 1
	return timer
end

-- Let time pass: each timer runs at its moment, in order, then open windows get their OnUpdate.
function Client:Wait(seconds)
	local till = self.elapsed + seconds
	while true do
		local nextIndex
		for i, timer in ipairs(self.timers) do
			local first = nextIndex and self.timers[nextIndex]
			if timer.at <= till and (not first or timer.at < first.at or timer.at == first.at and timer.order < first.order) then
				nextIndex = i
			end
		end
		if not nextIndex then
			break
		end
		local timer = table.remove(self.timers, nextIndex)
		if not timer.cancelled then
			self.elapsed = math.max(self.elapsed, timer.at)
			timer.fn()
		end
	end
	self.elapsed = till
	for i = 1, #self.frames do
		local frame = self.frames[i]
		if frame.__scripts.OnUpdate and frame:IsVisible() then
			frame.__scripts.OnUpdate(frame, seconds)
		end
	end
end

-- Events -----------------------------------------------------------------------------------

function Client:Listen(frame, event)
	if frame.__events[event] then
		return
	end
	frame.__events[event] = true
	local list = self.listeners[event] or {}
	self.listeners[event] = list
	for _, other in ipairs(list) do
		if other == frame then
			return
		end
	end
	list[#list + 1] = frame
end

function Client:Fire(event, ...)
	assert(self.EVENTS[event], "no such event: " .. event)
	local list = self.listeners[event] or {}
	for i = 1, #list do
		local frame = list[i]
		local units = frame.__units[event]
		local wanted = frame.__events[event] and frame.__scripts.OnEvent
		if wanted and units then
			wanted = false
			for _, unit in ipairs(units) do
				wanted = wanted or unit == (...)
			end
		end
		if wanted then
			frame.__scripts.OnEvent(frame, event, ...)
		end
	end
end

-- Items and bags ---------------------------------------------------------------------------

function Client:Item(id)
	return self.items[id] or ITEMS[id]
		or { name = "Item " .. id, class = 7, subclass = 0, equip = "", quality = 1, price = 10 }
end

function Client:Link(id)
	return "|cffffffff|Hitem:" .. id .. "::::::::" .. self.level .. ":::::|h[" .. self:Item(id).name .. "]|h|r"
end

local function ID(item)
	return tonumber(item) or tonumber(tostring(item):match("item:(%d+)"))
end

function Client:Count(id)
	local n = 0
	for _, slot in pairs(self.bag) do
		n = n + (slot.id == id and slot.count or 0)
	end
	return n
end

-- Put items in the bags: one bag, self.bagSize slots. False if there's no room.
function Client:Give(id, count)
	count = count or 1
	local stacks = self:Item(id).equip == ""
	for i = 1, self.bagSize do
		if stacks and self.bag[i] and self.bag[i].id == id then
			self.bag[i].count = self.bag[i].count + count
			return true
		end
	end
	for i = 1, self.bagSize do
		if not self.bag[i] then
			self.bag[i] = { id = id, count = count }
			return true
		end
	end
	return false
end

function Client:Take(id, count)
	for i = 1, self.bagSize do
		local slot = self.bag[i]
		if slot and slot.id == id then
			slot.count = slot.count - (count or 1)
			if slot.count <= 0 then
				self.bag[i] = nil
			end
			return
		end
	end
	error("no " .. self:Item(id).name .. " in the bags")
end

function Client:FreeSlots()
	local free = 0
	for i = 1, self.bagSize do
		free = free + (self.bag[i] and 0 or 1)
	end
	return free
end

-- What's in a slot changes, at once, and the game says so. A lure goes with the pole.
function Client:Wear(slot, id)
	local before = self.worn[slot]
	self.worn[slot] = id
	if slot == MAIN and before ~= id then
		self.enchant = nil
	end
	self:Fire("PLAYER_EQUIPMENT_CHANGED", slot, id == nil)
	self:Fire("UNIT_INVENTORY_CHANGED", "player")
end

-- Equip from the bags, as the player or an addon asks: it lands a moment later.
function Client:Equip(id, slot)
	if self.refuses[id] then
		return -- the game says no without a word
	end
	self:After(GEAR_DELAY, function()
		if self.combat and slot ~= MAIN and slot ~= OFF or self:Count(id) == 0 then
			return
		end
		self:Take(id)
		if self.worn[slot] then
			self:Give(self.worn[slot])
		end
		local off = self.worn[OFF]
		if slot == MAIN and self:Item(id).twoHand and off then
			self:Give(off)
			self:Wear(OFF, nil)
		end
		self:Wear(slot, id)
		self:Fire("BAG_UPDATE_DELAYED")
	end)
end

function Client:HasPole()
	local id = self.worn[MAIN]
	local item = id and self:Item(id)
	return item and item.class == 2 and item.subclass == 20 or false
end

function Client:LureLeft()
	return self.enchant and self.enchant.ends > self.elapsed and self.enchant.ends - self.elapsed or 0
end

-- Keys -------------------------------------------------------------------------------------

-- What a key does now: a priority override, then any override, then the saved binding.
function Client:Bound(key)
	local plain
	for i = #self.overrides, 1, -1 do
		local o = self.overrides[i]
		if o.key == key then
			if o.priority then
				return o.command
			end
			plain = plain or o.command
		end
	end
	return plain or self.bindings[key]
end

local function Protected(self, what)
	if self.combat then
		error("blocked in combat: " .. what, 3)
	end
end

function Client:Override(owner, priority, key, command)
	Protected(self, "SetOverrideBinding")
	for i = #self.overrides, 1, -1 do
		if self.overrides[i].owner == owner and self.overrides[i].key == key then
			table.remove(self.overrides, i)
		end
	end
	if command then
		self.overrides[#self.overrides + 1] = { owner = owner, priority = priority, key = key, command = command }
	end
end

-- One half of a press. The two halves are looked up apart, as the binding can change between them.
function Client:Key(key, down)
	local command = self:Bound(key)
	self.did = nil
	if command == "INTERACTTARGET" then
		if down then
			self:Interact()
		end
	elseif command then
		local name, mouseButton = command:match("^CLICK ([^:]+):(.+)$")
		if name then
			self:ClickSecure(assert(self.env[name], "no button called " .. name), mouseButton, down)
		else
			self.did = command
		end
	end
end

function Client:Press(key)
	self:Key(key, true)
	local did = self.did
	self:Key(key, false)
	self.did = did or self.did
	return self.did
end

-- A secure button: its scripts run on both halves, and what it's set up to do on one of them, by
-- the game's "press and hold" setting (ActionButtonUseKeyDown).
function Client:ClickSecure(button, mouseButton, down)
	local scripts = button.__scripts
	if scripts.PreClick then
		scripts.PreClick(button, mouseButton, down)
	end
	if down == (self.cvars.ActionButtonUseKeyDown == "1") then
		local kind = button:GetAttribute("type")
		if kind == "spell" then
			self:Cast(button:GetAttribute("spell"))
		elseif kind == "macro" then
			self:Macro(button:GetAttribute("macrotext"))
		end
	end
	if scripts.PostClick then
		scripts.PostClick(button, mouseButton, down)
	end
end

-- Fishing ----------------------------------------------------------------------------------

function Client:Cast(spell)
	assert(spell == self.fishingName, "asked to cast " .. tostring(spell))
	self:StopLure()
	if not self:HasPole() then
		self.did = "needs a pole"
		return
	end
	if self.line then
		self:LineIn()
	end
	self.did = "cast"
	self.casts = self.casts + 1
	local line = {}
	self.line = line
	self:Fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-" .. self.casts, FISHING)
	self:After(30, function()
		if self.line == line then
			self:LineIn()
		end
	end)
end

function Client:LineIn()
	self.line = nil
	self:Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-" .. self.casts, FISHING)
end

-- The interact key, with the bobber as its target: reels in what's on self.hook, a list of
-- { itemID, count }, or "escaped", or nothing yet.
function Client:Interact()
	if not self.line or self.cvars.SoftTargetInteract ~= "3" then
		self.did = "interact"
		return
	end
	self.did = "reel"
	local hook = self.hook
	self.hook = nil
	self:LineIn()
	if not hook then
		self:Message("ERR_FISH_NOT_HOOKED")
	elseif hook == "escaped" then
		self:Message("ERR_FISH_ESCAPED")
	else
		self:Loot(hook, true)
	end
end

function Client:Message(id)
	self:Fire("UI_ERROR_MESSAGE", self.messageIDs[id], self.env[id])
end

-- A loot window, auto looted: what's in it goes to the bags.
function Client:Loot(list, fishing, source)
	self.loot = { items = list, fishing = fishing, source = source }
	self:Fire("LOOT_READY", self.cvars.autoLootDefault == "1")
	self:Fire("LOOT_OPENED", self.cvars.autoLootDefault == "1")
	for _, l in ipairs(list) do
		if not l.coins then
			self:Give(l[1], l[2] or 1)
		end
	end
	self.loot = nil
	self:Fire("LOOT_CLOSED")
	self:Fire("BAG_UPDATE_DELAYED")
end

-- Lures: "/use item:<id>" then "/use 16", 5 seconds of casting, and it's on the pole.
function Client:Macro(text)
	local id = tonumber(text:match("^/use item:(%d+)\n/use 16$"))
	if id then
		self:ApplyLure(id)
		return
	end
	local bag, slot = text:match("^/use (%d) (%d+)$")
	assert(bag == "0", "a macro the game wouldn't run: " .. text)
	self.did = "open"
	local item = assert(self.bag[tonumber(slot)], "nothing in that bag slot")
	local inside = assert(self.inside[item.id], "opened something that doesn't open")
	self:Take(item.id)
	self:Loot(inside, false, "Item-1")
end

function Client:ApplyLure(id)
	local lure = assert(self.items[id] or ITEMS[id], "used an item that isn't a lure: " .. id).lure
	assert(lure, "used an item that isn't a lure: " .. id)
	self.did = "lure"
	if self:Count(id) == 0 and self.worn[1] ~= id or self.lureFails or not self:HasPole() then
		self.did = "nothing"
		return
	end
	self:StopLure()
	self.did = "lure"
	local casting = { id = id, spell = lure.spell }
	self.casting = casting
	self:Fire("UNIT_SPELLCAST_SENT", "player", "", "Lure", lure.spell)
	self:Fire("UNIT_SPELLCAST_START", "player", "Lure", lure.spell)
	self:After(LURE_CAST, function()
		if self.casting ~= casting then
			return
		end
		self.casting = nil
		if self:Count(id) > 0 then
			self:Take(id)
		end
		self.lures = self.lures + 1
		if not self.hidesLures then
			self.enchant = { bonus = lure.bonus, ends = self.elapsed + lure.minutes * 60 }
		end
		self:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Lure", lure.spell)
		self:Fire("UNIT_INVENTORY_CHANGED", "player")
		self:Fire("BAG_UPDATE_DELAYED")
	end)
end

-- Moving, or casting something else, cuts a lure's cast short.
function Client:StopLure()
	local casting = self.casting
	if casting then
		self.casting = nil
		self:Fire("UNIT_SPELLCAST_INTERRUPTED", "player", "Lure", casting.spell)
	end
end

function Client:EnterCombat()
	self:StopLure()
	if self.line then
		self.lineInCombat = self.line
	end
	self:Fire("PLAYER_REGEN_DISABLED") -- the last moment before the lockdown
	self.combat = true
end

function Client:LeaveCombat()
	self.combat = false
	self:Fire("PLAYER_REGEN_ENABLED")
end

-- One whole catch with the cast key: out with the line, a bite, and in. `hook` as Interact's.
function Client:Fish(hook, seconds)
	assert(self:Press(self.key) == "cast", "the cast key didn't cast: " .. tostring(self.did))
	self:Wait(seconds or 15)
	self.hook = hook
	assert(self:Press(self.key) == "reel", "the cast key didn't reel in: " .. tostring(self.did))
	self:Wait(2)
end

-- Coming and going -------------------------------------------------------------------------

function Client:Login(reload)
	self:Fire("ADDON_LOADED", ADDON)
	self:Fire("SPELLS_CHANGED")
	self:Fire("PLAYER_LOGIN")
	self:Fire("PLAYER_ENTERING_WORLD", not reload, reload or false)
	self:Wait(1)
	return self
end

-- The saves, as the game would write them and read them back.
function Client:Logout()
	self:Fire("PLAYER_LOGOUT")
	local saves = {}
	for name in (self.toc.fields.SavedVariables .. "," .. (self.toc.fields.SavedVariablesPerCharacter or "")):gmatch("[%w_]+") do
		saves[name] = Client.Reload(self.env[name])
	end
	return saves
end

-- Whether chat has had a line with this in it (plain text), since the last game:Quiet().
function Client:Said(text)
	for _, line in ipairs(self.chat) do
		if line:find(text, 1, true) then
			return true
		end
	end
	return false
end

function Client:Quiet()
	self.chat = {}
end

-- The game's functions ----------------------------------------------------------------------

local function Game(self)
	local G = self.env
	local function Nothing() end

	-- Lua, less what the game takes out: no files, no os, no require.
	for name in ([[assert error getmetatable ipairs loadstring next pairs pcall rawequal rawget rawset select setmetatable
		tonumber tostring type unpack xpcall string table math coroutine bit]]):gmatch("%S+") do
		G[name] = _G[name]
	end
	G._G, G.print = G, Nothing
	G.tinsert, G.tremove, G.floor = table.insert, table.remove, math.floor
	G.strlower, G.strupper, G.strfind, G.strmatch, G.format = string.lower, string.upper, string.find, string.match, string.format
	G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	G.wipe = function(t)
		for k in pairs(t) do
			t[k] = nil
		end
		return t
	end
	G.tContains = function(t, value)
		for _, v in pairs(t) do
			if v == value then
				return true
			end
		end
		return false
	end
	G.hooksecurefunc = function(t, name, fn)
		if type(t) == "string" then
			t, name, fn = G, t, name
		end
		local before = assert(t[name], "nothing to hook: " .. tostring(name))
		t[name] = function(...)
			local results = { before(...) }
			fn(...)
			return unpack(results)
		end
	end

	-- The clock.
	G.GetTime = function() return 50000 + self.elapsed end
	G.GetServerTime = function() return self:Now() end
	G.time = function(t) return t and Epoch(t) or self:Now() end
	G.date = function(format, at) return os.date("!" .. (format or "%c"):gsub("^!", ""), at or self:Now()) end
	G.GetGameTime = function() return tonumber(os.date("!%H", self:Now())), tonumber(os.date("!%M", self:Now())) end
	G.C_DateAndTime = { GetCurrentCalendarTime = function()
		local t = os.date("!*t", self:Now())
		return { year = t.year, month = t.month, monthDay = t.day, weekday = t.wday, hour = t.hour, minute = t.min }
	end }
	G.C_Timer = {
		After = function(seconds, fn) self:After(seconds, fn) end,
		NewTimer = function(seconds, fn)
			local timer = self:After(seconds, fn)
			return { Cancel = function() timer.cancelled = true end, IsCancelled = function() return timer.cancelled or false end }
		end,
		NewTicker = function(seconds, fn, times)
			local ticker = {}
			local function Tick()
				if ticker.cancelled then
					return
				end
				fn(ticker)
				times = times and times - 1
				if times ~= 0 then
					self:After(seconds, Tick)
				end
			end
			self:After(seconds, Tick)
			function ticker.Cancel() ticker.cancelled = true end
			return ticker
		end,
	}

	-- You.
	G.UnitName = function() return self.name end
	G.UnitFullName = function() return self.name, "" end
	G.UnitGUID = function() return self.guid end
	G.UnitClass = function() return "Mage", "MAGE", 8 end
	G.UnitLevel = function() return self.level end
	G.UnitFactionGroup = function() return self.faction, self.faction end
	G.UnitIsUnit = function(a, b) return a == b end
	G.GetRealmName = function() return "Test Realm" end
	G.GetNormalizedRealmName = function() return "TestRealm" end
	G.GetLocale = function() return self.locale end
	G.GetBuildInfo = function() return "1.60.1", "71037", "Dec 1 2026", 16001 end
	G.InCombatLockdown = function() return self.combat end
	G.IsMounted = function() return self.mounted or false end
	G.GetMoney = function() return 100000 end
	G.IsControlKeyDown = function() return self.modifier == "CTRL" end
	G.IsShiftKeyDown = function() return self.modifier == "SHIFT" end
	G.IsAltKeyDown = function() return self.modifier == "ALT" end
	G.IsModifiedClick = function() return false end
	G.UnitChannelInfo = function()
		if self.line then
			return self.fishingName, "", 0, 0, 0, false, false, FISHING
		end
	end
	G.C_Spell = {
		GetSpellName = function(id) return id == FISHING and self.fishingName or nil end,
		GetSpellInfo = function(id) return id == FISHING and { name = self.fishingName, spellID = id } or nil end,
		GetSpellTexture = function() return 136245 end,
		GetSpellDescription = function() return "" end,
	}
	G.IsPlayerSpell = function(id) return id == FISHING end
	G.C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return self.auras[id] end }
	G.SpellIsTargeting = function() return false end
	G.SpellStopTargeting = Nothing
	-- The game's Fishing bonus: the lure's, food's and enchants', but not the gear's own.
	G.GetProfessions = function() return nil, nil, nil, 4 end
	G.GetProfessionInfo = function()
		local lure = self:LureLeft() > 0 and self.enchant.bonus or 0
		return self.fishingName, 136245, self.skill, self.maxSkill, 0, 0, 356, lure + self.bonus
	end

	-- Where you are.
	G.GetRealZoneText = function() return self.zone end
	G.GetSubZoneText = function() return self.subZone end
	G.GetInstanceInfo = function() return self.zone, "none", 0, "", 0, 0, false, 1 end
	G.C_Map = {
		GetAreaInfo = Nothing, GetMapArtLayers = Nothing, GetMapArtLayerTextures = Nothing, GetMapChildrenInfo = Nothing,
		GetMapWorldSize = Nothing, GetUserWaypoint = Nothing, ClearUserWaypoint = Nothing, SetUserWaypoint = Nothing,
		CanSetUserWaypointOnMap = function() return true end,
		GetBestMapForUnit = function() return self.map end,
		GetMapInfo = function(id) return { mapID = id, name = self.zone, mapType = 3, parentMapID = 0 } end,
		GetPlayerMapPosition = function() return { GetXY = function() return self.x, self.y end } end,
	}

	-- Items, bags, gear and loot.
	local function Equipped(id)
		for _, worn in pairs(self.worn) do
			if worn == id then
				return true
			end
		end
		return false
	end
	-- An item's tooltip. The pole's own says when a lure is on it.
	local function Tooltip(id, slot)
		if not id then
			return nil
		end
		local item, lines = self:Item(id), {}
		lines[1] = { leftText = item.name }
		if item.fishing then
			lines[#lines + 1] = { leftText = "Equip: Increased " .. self.fishingName .. " +" .. item.fishing .. "." }
		end
		if slot == MAIN and self.line5 then
			lines[#lines + 1] = { leftText = self.fishingName .. " +5" }
		end
		if slot == MAIN and self:LureLeft() > 0 then
			-- For a moment after it goes on, the game leaves the time off.
			local minutes = self.lureTimeMissing and "" or string.format(" (%d min)", math.ceil(self:LureLeft() / 60))
			lines[#lines + 1] = { leftText = "Fishing Lure (+" .. self.enchant.bonus .. " Fishing Skill)" .. minutes }
		end
		return { lines = lines }
	end
	G.C_Item = {
		GetItemInfo = function(item)
			local id = ID(item)
			local i = self:Item(id)
			return i.name, self:Link(id), i.quality, i.level or 1, 1, "", "", 20, i.equip, 134400, i.price, i.class, i.subclass, 0
		end,
		GetItemInfoInstant = function(item)
			local id = ID(item)
			if id then
				local i = self:Item(id)
				return id, "", "", i.equip, 134400, i.class, i.subclass
			end
		end,
		GetItemNameByID = function(id) return self:Item(id).name end,
		GetItemIconByID = function() return 134400 end,
		GetItemQualityByID = function(id) return self:Item(id).quality end,
		GetItemCount = function(item) return self:Count(ID(item)) + (Equipped(ID(item)) and 1 or 0) end,
		GetDetailedItemLevelInfo = function(item) return self:Item(ID(item)).level or 1 end,
		GetItemSpell = Nothing,
		IsEquippedItem = function(item) return Equipped(ID(item)) end,
		IsItemDataCachedByID = function() return true end,
		RequestLoadItemDataByID = Nothing,
		EquipItemByName = function(item, slot)
			if self.combat then
				error("blocked in combat: EquipItemByName", 2)
			end
			self:Equip(ID(item), slot)
		end,
	}
	G.GetItemCount = G.C_Item.GetItemCount
	G.GetInventoryItemID = function(_, slot) return self.worn[slot] end
	G.GetInventoryItemLink = function(_, slot) return self.worn[slot] and self:Link(self.worn[slot]) end
	G.C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot)
		return slot == MAIN and self:LureLeft() > 0 and { remainingTimeMs = self:LureLeft() * 1000 } or nil
	end }
	G.C_TooltipInfo = {
		GetInventoryItem = function(_, slot) return Tooltip(self.worn[slot], slot) end,
		GetBagItem = function(bag, slot) return bag == 0 and self.bag[slot] and Tooltip(self.bag[slot].id) or nil end,
		GetItemByID = function(id) return Tooltip(id) end,
	}
	G.C_Container = {
		GetContainerNumSlots = function(bag) return bag == 0 and self.bagSize or 0 end,
		GetContainerNumFreeSlots = function(bag) return bag == 0 and self:FreeSlots() or 0, 0 end,
		GetContainerItemID = function(bag, slot) return bag == 0 and self.bag[slot] and self.bag[slot].id or nil end,
		GetContainerItemLink = function(bag, slot) return bag == 0 and self.bag[slot] and self:Link(self.bag[slot].id) or nil end,
		GetContainerItemInfo = function(bag, slot)
			local here = bag == 0 and self.bag[slot]
			return here and { itemID = here.id, stackCount = here.count, quality = self:Item(here.id).quality, isLocked = false,
				hasLoot = self.inside[here.id] ~= nil, hasNoValue = false, hyperlink = self:Link(here.id) } or nil
		end,
		ContainerIDToInventoryID = function(bag) return 30 + bag end,
		UseContainerItem = function(_, slot)
			local here = self.bag[slot]
			if here and self.vendor then
				self.bag[slot] = nil
				self.sold[#self.sold + 1] = here.id
			end
		end,
	}
	local held
	G.PickupInventoryItem = function(slot) held = slot end
	G.PutItemInBackpack = function()
		local slot = held
		self:After(GEAR_DELAY, function()
			if slot and self.worn[slot] and self:Give(self.worn[slot]) then
				self:Wear(slot, nil)
			end
		end)
	end
	G.PutItemInBag = G.PutItemInBackpack
	G.IsFishingLoot = function() return self.loot and self.loot.fishing or false end
	G.GetNumLootItems = function() return self.loot and #self.loot.items or 0 end
	G.GetLootSlotType = function(slot) return self.loot.items[slot].coins and 2 or 1 end
	G.GetLootSlotInfo = function(slot)
		local l = self.loot.items[slot]
		if l.coins then
			return 133784, l.coins .. " Copper", 0, nil, 0
		end
		return 134400, self:Item(l[1]).name, l[2] or 1, nil, self:Item(l[1]).quality
	end
	G.GetLootSlotLink = function(slot) return not self.loot.items[slot].coins and self:Link(self.loot.items[slot][1]) or nil end
	G.GetLootSourceInfo = function() return self.loot and self.loot.source or "GameObject-1", 1 end
	G.LootSlot = Nothing
	G.GetMerchantNumItems = function() return self.vendor and #self.vendor or 0 end
	G.GetMerchantItemID = function(i) return self.vendor[i] end

	-- Keys and CVars.
	G.GetBindingKey = function(command)
		local keys = {}
		for key, bound in pairs(self.bindings) do
			if bound == command then
				keys[#keys + 1] = key
			end
		end
		table.sort(keys)
		return unpack(keys)
	end
	G.GetBindingAction = function(key, overrides) return (overrides and self:Bound(key) or self.bindings[key]) or "" end
	G.GetBindingText = function(key) return key end
	G.SetBinding = function(key, command)
		Protected(self, "SetBinding")
		self.bindings[key] = command
		return true
	end
	G.SaveBindings = Nothing
	G.GetCurrentBindingSet = function() return 1 end
	G.SetOverrideBinding = function(owner, priority, key, command) self:Override(owner, priority, key, command) end
	G.SetOverrideBindingClick = function(owner, priority, key, button, mouseButton)
		self:Override(owner, priority, key, "CLICK " .. button .. ":" .. (mouseButton or "LeftButton"))
	end
	G.ClearOverrideBindings = function(owner)
		Protected(self, "ClearOverrideBindings")
		for i = #self.overrides, 1, -1 do
			if self.overrides[i].owner == owner then
				table.remove(self.overrides, i)
			end
		end
	end
	G.C_CVar = {
		GetCVar = function(name) return self.cvars[name] end,
		GetCVarBool = function(name) return self.cvars[name] == "1" end,
		SetCVar = function(name, value)
			assert(self.cvars[name], "no such CVar: " .. tostring(name))
			self.cvars[name] = tostring(value)
			return true
		end,
	}
	G.GetCVar, G.SetCVar = G.C_CVar.GetCVar, G.C_CVar.SetCVar

	-- The interface.
	G.C_AddOns = {
		GetAddOnMetadata = function(_, field) return self.toc.fields[field] end,
		IsAddOnLoaded = function() return false end,
	}
	G.C_EventUtils = { IsEventValid = function(event) return self.EVENTS[event] or false end }
	G.C_Texture = { GetAtlasInfo = function() return { width = 32, height = 32 } end }
	G.PlaySound = Nothing
	G.SOUNDKIT = setmetatable({}, { __index = function() return 1 end })
	G.ReloadUI = function() self.reloads = self.reloads + 1 end
	G.StaticPopupDialogs, G.UISpecialFrames, G.SlashCmdList = {}, {}, {}
	G.StaticPopup_Show = function(name)
		assert(G.StaticPopupDialogs[name], "no popup called " .. name)
		self.popup = name
	end
	G.StaticPopup_Hide, G.SetItemRef = Nothing, Nothing
	G.GameTooltip_Hide = function() G.GameTooltip:Hide() end
	G.C_GamePad = {
		IsEnabled = function() return self.gamepad or false end, SetVibration = Nothing, StopVibration = Nothing,
		GetActiveDeviceID = function() return 1 end, GetDeviceMappedState = Nothing, ButtonIndexToBinding = Nothing,
	}
	G.issecretvalue = function() return false end
	G.GetCursorPosition = function() return 0, 0 end
	G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a, GetRGB = function() return r, g, b end } end
	G.CreateVector2D = function(x, y) return { x = x, y = y } end
	local function Color(r, g, b, hex) return { r = r, g = g, b = b, hex = hex } end
	G.NORMAL_FONT_COLOR, G.HIGHLIGHT_FONT_COLOR = Color(1, 0.82, 0), Color(1, 1, 1)
	G.ITEM_QUALITY_COLORS = { [0] = Color(0.6, 0.6, 0.6, "|cff9d9d9d"), Color(1, 1, 1, "|cffffffff"), Color(0.1, 1, 0, "|cff1eff00"),
		Color(0, 0.4, 0.9, "|cff0070dd"), Color(0.6, 0.2, 0.9, "|cffa335ee") }
	G.RAID_CLASS_COLORS = { MAGE = Color(0.2, 0.8, 0.9, "ff3fc7eb") }
	G.Enum = {
		ItemClass = { Weapon = 2, Tradegoods = 7 }, ItemWeaponSubclass = { Fishingpole = 20 }, LootSlotType = { Item = 1, Money = 2 },
		UIMapType = { Zone = 3 }, SpellBookSpellBank = { Player = 0 }, TooltipDataType = { Item = 0, Object = 4 },
	}
	G.GetGameMessageInfo = function(id)
		for name, number in pairs(self.messageIDs) do
			if number == id then
				return name
			end
		end
	end
	G.INVSLOT_MAINHAND, G.INVSLOT_OFFHAND, G.NUM_BAG_SLOTS, G.UNKNOWN = MAIN, OFF, 4, "Unknown"
	G.ERR_FISH_ESCAPED, G.ERR_FISH_NOT_HOOKED = "Your fish got away!", "No fish are hooked."
	G.SPELL_FAILED_NOT_FISHABLE = "Your cast didn't land in fishable water"

	for name in ([[UIParent WorldFrame Minimap LootFrame MerchantFrame GameMenuFrame SettingsPanel ItemRefTooltip GameTooltip]]):gmatch("%S+") do
		G.CreateFrame(name:find("Tooltip") and "GameTooltip" or "Frame", name)
	end
	for _, hidden in ipairs({ "LootFrame", "MerchantFrame", "GameMenuFrame", "SettingsPanel", "ItemRefTooltip", "GameTooltip" }) do
		G[hidden]:Hide()
	end
	G.UIParent:SetSize(1366, 768)
	for font in ([[GameFontNormal GameFontNormalSmall GameFontNormalLarge GameFontNormalHuge GameFontHighlight GameFontHighlightSmall
		GameFontHighlightLarge GameFontHighlightHuge GameFontDisable GameFontDisableSmall GameFontGreen GameFontGreenSmall
		GameFontHighlightOutline GameFontHighlightSmallOutline NumberFontNormal ChatFontNormal]]):gmatch("%S+") do
		G.CreateFont(font)
	end
	G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text)
		assert(type(text) == "string", "chat was given a " .. type(text))
		self.chat[#self.chat + 1] = text
	end }
	G.UIErrorsFrame = { AddMessage = Nothing }
end

-- A character about to log in, with every file in the TOC run and the saves read. Options: dir (the
-- addon's folder), saves, locale, skill, worn, bag ({ [itemID] = count }), name, guid, and any other
-- field below. `prepare` is given the game's globals before the files run, to change some.
function Client.new(options)
	local self = setmetatable({
		elapsed = 0, timers = {}, ran = 0, frames = {}, listeners = {}, chat = {}, sold = {}, items = {},
		bindings = {}, overrides = {}, auras = {}, inside = {}, refuses = {}, bag = {}, bagSize = 30,
		worn = { [MAIN] = ITEMS.SWORD, [OFF] = ITEMS.SHIELD }, skill = 150, maxSkill = 225, bonus = 0, level = 30,
		name = "Ryn", guid = "Player-1-00000001", faction = "Alliance", locale = "enUS", fishingName = "Fishing",
		zone = "Westfall", subZone = "Longshore", map = 1436, x = 0.4, y = 0.2, key = "F",
		casts = 0, lures = 0, reloads = 0, combat = false,
		messageIDs = { ERR_FISH_ESCAPED = 401, ERR_FISH_NOT_HOOKED = 402 },
		cvars = {
			ActionButtonUseKeyDown = "1", autoLootDefault = "1",
			SoftTargetInteract = "1", SoftTargetInteractArc = "0", SoftTargetInteractRange = "10",
			SoftTargetIconGameObject = "0", SoftTargetIconInteract = "1",
			Sound_EnableSFX = "1", Sound_SFXVolume = "0.5", Sound_MusicVolume = "0.4", Sound_AmbienceVolume = "0.6",
			Sound_DialogVolume = "1", Sound_EnableSoundWhenGameIsInBG = "0", nameplateShowAll = "0",
		},
	}, Client)
	self.env = {}
	local bag = options.bag or { [ITEMS.POLE] = 1 }
	for field, value in pairs(options) do
		if field ~= "bag" and field ~= "saves" and field ~= "elapsed" then
			self[field] = value
		end
	end
	self.elapsed = options.elapsed or 0
	for id, count in pairs(bag) do
		self:Give(id, count)
	end
	self.bindings[self.key] = "CLICK OneCastButton:LeftButton"
	self.toc = Client.TOC(self.dir)
	math.randomseed(1)

	Widgets(self)
	Game(self)
	if self.prepare then
		self.prepare(self.env)
	end
	local savesFirst = self.toc.fields.LoadSavedVariablesFirst == "1"
	if savesFirst then
		for name, value in pairs(options.saves or {}) do
			self.env[name] = Client.Reload(value)
		end
	end
	self.ns = {}
	for _, file in ipairs(self.toc.files) do
		local chunk = Source(self.dir, file)
		setfenv(chunk, self.env)(ADDON, self.ns)
	end
	-- A language where every phrase is changed, so text that isn't looked up, or code that compares
	-- text a player sees, shows itself.
	if self.pseudo and not options.locale and self.ns.LOCALES then
		self.locale = "pseudo"
		local source = self.ns.LOCALES.deDE
		if not source then
			local temp = { LOCALES = {}, WantLocale = function() return true end }
			local chunk = Source(self.dir, "Locales/deDE.lua")
			setfenv(chunk, self.env)(ADDON, temp)
			source = temp.LOCALES.deDE
		end
		local pseudo = {}
		for phrase in pairs(source) do
			pseudo[phrase] = "<" .. phrase .. ">"
		end
		self.ns.LOCALES.pseudo = pseudo
	end
	-- The saves arrive once every file has run, unless LoadSavedVariablesFirst loaded them above.
	if not savesFirst then
		for name, value in pairs(options.saves or {}) do
			self.env[name] = Client.Reload(value)
		end
	end
	return self
end

Client.ITEMS = ITEMS
return Client
