-- The cast key chosen in OneCast itself, not found in the game's Key Bindings: one button, click
-- it and press the key you want. It's in the setup (Setup.lua) and the "Cast and reel key" row at
-- the top of Options > Fishing.
--
-- The key is bound with the game's own SetBinding and saved to the binding set in use, the way
-- the Key Bindings page does it, so the two always agree. Out of combat only (the game doesn't
-- allow it in combat). The game's Settings panel is never touched.

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Onboarding = {}
ns.Onboarding = Onboarding

local RED, GREY, WHITE, ORANGE = "|cffff2020", "|cff9d9d9d", "|cffffffff", "|cffff8040"

-- Keys that are only part of a combination, never one on their own.
local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
	LMETA = true, RMETA = true }
-- Keys that can't be the cast key.
local REFUSED = { UNKNOWN = true, PRINTSCREEN = true }
-- Mouse buttons that can be: not the left and right, which every click uses.
local MOUSE = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function Command()
	return ns.BINDING_COMMAND or "CLICK OneCastButton:LeftButton"
end

local function KeyName(key)
	return GetBindingText and GetBindingText(key) or key
end

-- The keys that cast, as the game shows them ("Shift-F"), or nil. With `withPole`, the key
-- while your pole is on as well ("F, Space with your pole on").
function Onboarding.KeyText(withPole)
	local keys = { GetBindingKey(Command()) }
	for i, key in ipairs(keys) do
		keys[i] = KeyName(key)
	end
	local pole = withPole and ns.db and ns.db.poleKey
	if pole then
		keys[#keys + 1] = string.format(L["%s with your pole on"], KeyName(pole))
	end
	return #keys > 0 and table.concat(keys, ", ") or nil
end

-- Is there a key to fish with, for all time or while the pole is on?
function Onboarding.Bound()
	return GetBindingKey(Command()) ~= nil or (ns.db and ns.db.poleKey) and true or false
end

-- The key while your pole is on, as the game shows it, or nil.
function Onboarding.PoleKeyText()
	local pole = ns.db and ns.db.poleKey
	return pole and KeyName(pole) or nil
end

-- Make `key` the key while your pole is on (OneCast's own setting, not a game binding), or with
-- no key, none. Returns true, or false and why not.
function Onboarding.BindPole(key)
	if InCombatLockdown() then
		return false, L["not in combat"]
	end
	if ns.db then
		ns.db.poleKey = key or false
	end
	if ns.UpdatePoleKey then
		ns.UpdatePoleKey()
	end
	return true
end

-- `key` with whatever modifiers are held, as the game writes them: ALT-CTRL-SHIFT-F.
local function Chord(key)
	return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
		.. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

-- What a binding does, as the Key Bindings page names it.
local function ActionName(action)
	return _G["BINDING_NAME_" .. action] or action
end

-- What each cast key did before OneCast had it, { [key] = action, or "" for nothing }, to give back
-- once it isn't the cast key: saved with the game's binding set in use, the account's or this character's.
local CHARACTER_SET = 2
local function Before()
	local db = GetCurrentBindingSet() == CHARACTER_SET and OneCastCharDB or ns.db
	if not db then
		return {}
	end
	db.keyBefore = db.keyBefore or {}
	return db.keyBefore
end

-- Take the cast key's job off `key` and give back the one it had. Returns what to say of it, if anything.
local function GiveBack(key)
	local before = Before()
	local action = before[key]
	before[key] = nil
	local unknown = action == nil
	if unknown and key == "SPACE" then
		action = "JUMP" -- taken by OneCast 1.4.1 or older, which kept no note: the game's own default
	end
	if action and action ~= "" and SetBinding(key, action) then
		return string.format(L["%s is %s again."], WHITE .. KeyName(key) .. "|r", ActionName(action))
	end
	SetBinding(key)
	if unknown then
		return string.format(L["If %s did something else before, set that again in the game's Key Bindings."],
			WHITE .. KeyName(key) .. "|r")
	end
end

-- What `key` does in the game now, in words, or nil if that's nothing or casting.
function Onboarding.UsedFor(key)
	local action = GetBindingAction(key)
	if action and action ~= "" and action ~= Command() then
		return ActionName(action)
	end
end

-- The setup shows one key, and when it fishes: the cast key ("always"), or with none, the key while
-- your pole is on ("pole"). Nil with neither.
function Onboarding.MainKey()
	local key = GetBindingKey(Command())
	if key then
		return key, "always"
	end
	local pole = ns.db and ns.db.poleKey
	if pole then
		return pole, "pole"
	end
end

-- What the setup's key does as it's set now, in a line or two; nil with no key.
function Onboarding.MainKeyNote()
	local key, when = Onboarding.MainKey()
	if not key then
		return
	end
	local name = WHITE .. KeyName(key) .. "|r"
	if when == "pole" then
		local job = Onboarding.UsedFor(key)
		if job then
			return string.format(L["Pole on: %s fishes. Pole off: %s is %s, as usual."], name, name, WHITE .. job .. "|r")
		end
		return string.format(L["Pole on: %s fishes. Pole off: %s does nothing."], name, name)
	end
	local note = string.format(L["%s always fishes."], name)
	local before = Before()[key] or (key == "SPACE" and "JUMP") or ""
	if before ~= "" then
		note = note .. " " .. ORANGE .. string.format(L["It no longer works as %s."], ActionName(before)) .. "|r"
	end
	local pole = Onboarding.PoleKeyText()
	if pole then
		note = note .. " " .. string.format(L["%s fishes too while your pole is on (see Options > Fishing)."], WHITE .. pole .. "|r")
	end
	return note
end

-- Make `key` the cast key, in place of any it had, which get their old jobs back. Returns true, what
-- the key did before (if anything else) and what to say of the old keys; or false and why not.
function Onboarding.Bind(key)
	if InCombatLockdown() then
		return false, L["not in combat"]
	end
	local command = Command()
	local action, used = GetBindingAction(key) or "", Onboarding.UsedFor(key)
	-- The new key first: if the game refuses it, the old one still casts.
	if not SetBinding(key, command) then
		return false, L["the game wouldn't take that key"]
	end
	if action ~= command then
		Before()[key] = action
	end
	local said = {}
	for _, old in ipairs({ GetBindingKey(command) }) do
		if old ~= key then
			said[#said + 1] = GiveBack(old)
		end
	end
	SaveBindings(GetCurrentBindingSet())
	return true, used, table.concat(said, " ")
end

-- No cast key any more (or with `key`, only that one isn't): each gets its old job back. Returns
-- true and what to say of them, or false and why not.
function Onboarding.Unbind(key)
	if InCombatLockdown() then
		return false, L["not in combat"]
	end
	local said = {}
	for _, old in ipairs({ GetBindingKey(Command()) }) do
		if not key or old == key then
			said[#said + 1] = GiveBack(old)
		end
	end
	SaveBindings(GetCurrentBindingSet())
	return true, table.concat(said, " ")
end

-- What the two keys are for, on Options > Fishing and in the setup.
function Onboarding.KeyTip()
	return L["The key that does all of OneCast's fishing: press it to cast, and again when "]
		.. L["the bobber splashes to reel in.\n\nClick the button, then press the key you want. "]
		.. L["Shift, Ctrl and Alt combinations and side mouse buttons work too; Escape cancels. "]
		.. L["Right-click clears it, and the key does what it did before. "]
		.. L["It's the same key as Key Bindings > OneCast > Cast / reel."]
end

function Onboarding.PoleKeyTip()
	return L["A key that casts and reels only while your fishing pole is on. The rest of the time "]
		.. L["it does what it always does: choose Space, and Space jumps again once your weapons are back on. "]
		.. L["In a fight it's always back to normal. As it's only OneCast's with the pole on, it can't put your pole on: "]
		.. L["the cast and reel key does that, and can be another key or left unbound."]
		.. L["\n\nClick the button, then press the key. Right-click clears it."]
end

-- The capture button --------------------------------------------------------------------------
-- Click it, then press a key (or a combination, or a side mouse button); right-click clears it. Escape, a click
-- elsewhere on it, combat or the window closing call it off. `labels.unbound` is its text with
-- no key yet; `labels.bound(keyText)` with one. `onChange()` after a key's set or cleared.
local capturing -- the button waiting for a key, if one is

local function StopCapture(button)
	if capturing ~= button then
		return
	end
	capturing = nil
	button:EnableKeyboard(false)
	button:SetScript("OnKeyDown", nil)
	button:SetScript("OnMouseDown", button.pressArt)
	button:Refresh()
end

-- After a change: the button shows it, and whatever's around it.
local function Changed(button, sound)
	PlaySound(sound or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	button:Refresh()
	if button.onChange then
		button.onChange()
	end
end

-- Say it in chat, with what became of other keys after it.
local function Say(text, more)
	ns.Print(more and more ~= "" and text .. " " .. more or text)
end

-- `key` fishes only while the pole is on. If it was the cast key, it isn't any more; from the setup's
-- one key (`button.main`), no other key casts all the time either.
local function TakePoleKey(button, key)
	local ok, detail = true, nil
	if button.main then
		ok, detail = Onboarding.Unbind()
	elseif tContains({ GetBindingKey(Command()) }, key) then
		ok, detail = Onboarding.Unbind(key)
	end
	if ok then
		local bound, why = Onboarding.BindPole(key)
		if not bound then
			ok, detail = false, why
		end
	end
	if not ok then
		ns.Print(L["couldn't set the cast key: "] .. detail .. ".")
		return
	end
	Say(string.format(L["%s casts and reels while your pole is on, and does what it always does the rest of the time."],
		WHITE .. KeyName(key) .. "|r"), detail)
	Changed(button)
end

-- `key` fishes all the time.
local function TakeCastKey(button, key)
	local text = WHITE .. KeyName(key) .. "|r"
	local _, when = Onboarding.MainKey()
	local ok, detail, more = Onboarding.Bind(key)
	if not ok then
		ns.Print(L["couldn't set the cast key: "] .. detail .. ".")
		return
	end
	if detail then
		Say(string.format(L["your cast key is %s now (it was %s before)."], text, detail), more)
	else
		Say(string.format(L["your cast key is %s now."], text), more)
	end
	if button.main and when == "pole" then
		Onboarding.BindPole(nil) -- the setup's one key was that one: this takes its place
	end
	-- It was the key while your pole is on as well: that's the cast key's job now.
	if ns.db and ns.db.poleKey == key and Onboarding.BindPole(nil) then
		ns.Print(string.format(L["%s was your key while your pole is on too: that's cleared, as the cast key does it all the time."], text))
	end
	Changed(button)
end

-- A key that already does something in the game: asked first, as fishing all the time takes that away.
StaticPopupDialogs["ONECAST_KEY_IN_USE"] = ns.Retranslate({
	text = "%s", -- made in Finish
	button1 = L["Only with my pole on"],
	button2 = CANCEL or "Cancel",
	button3 = L["All the time"],
	OnAccept = function(_, data)
		TakePoleKey(data.button, data.key)
	end,
	OnAlt = function(_, data)
		TakeCastKey(data.button, data.key)
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
})

-- The setup's choice of when its key fishes. With no key yet, the one chosen next starts with it.
function Onboarding.SetWhen(button, when)
	local key, now = Onboarding.MainKey()
	button.when = when
	if not key or now == when then
		button:Refresh()
	elseif when == "pole" then
		TakePoleKey(button, key)
	else
		TakeCastKey(button, key)
	end
end

-- When the setup's key fishes, or would.
function Onboarding.When(button)
	local _, now = Onboarding.MainKey()
	return now or button.when or "always"
end

local function Finish(button, key)
	StopCapture(button)
	if button.main then
		-- No question: a key the game uses starts out keeping its job, and the choice under it shows so.
		if Onboarding.UsedFor(key) or Onboarding.When(button) == "pole" then
			TakePoleKey(button, key)
		else
			TakeCastKey(button, key)
		end
		return
	end
	if button.pole then
		TakePoleKey(button, key)
		return
	end
	local used = Onboarding.UsedFor(key)
	if used then
		StaticPopup_Show("ONECAST_KEY_IN_USE", string.format(L["%s is your key for %s."], WHITE .. KeyName(key) .. "|r", WHITE .. used .. "|r")
			.. "\n\n" .. L["Only with your pole on: with the pole off, the key does its normal job."]
			.. "\n\n" .. L["All the time: it puts your pole on and casts, but no longer does its normal job."],
			nil, { button = button, key = key })
	else
		TakeCastKey(button, key)
	end
end

-- Right-click: no key, and what it was gets its job back.
local function Clear(button)
	local _, when = Onboarding.MainKey()
	if button.pole or button.main and when == "pole" then
		if not Onboarding.PoleKeyText() then
			return
		end
		local ok, why = Onboarding.BindPole(nil)
		if not ok then
			ns.Print(L["couldn't clear the key: "] .. why .. ".")
			return
		end
		ns.Print(L["no key while your pole is on now."])
	else
		if not Onboarding.KeyText() then
			return
		end
		local ok, detail = Onboarding.Unbind()
		if not ok then
			ns.Print(L["couldn't clear the key: "] .. detail .. ".")
			return
		end
		Say(L["no cast key now."], detail)
	end
	Changed(button, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
end

local function StartCapture(button)
	if InCombatLockdown() then
		ns.Print(L["the cast key can't be changed in combat."])
		return
	end
	if capturing and capturing ~= button then
		StopCapture(capturing)
	end
	capturing = button
	button:SetText(L["|cffffd100Press a key...|r  "] .. GREY .. L["(Esc cancels)|r"])
	button:EnableKeyboard(true)
	button:SetPropagateKeyboardInput(false)
	button:SetScript("OnKeyDown", function(self, key)
		if MODIFIERS[key] then
			return -- waiting for the rest of the combination
		elseif key == "ESCAPE" then
			StopCapture(self)
		elseif key:match("^PAD") then
			-- A controller's button: those are chosen in Options > Controller.
			StopCapture(self)
			ns.Print(L["controller buttons are set in Options > Controller: the cast key is a keyboard key or mouse button."])
		elseif not REFUSED[key] then
			Finish(self, Chord(key))
		end
	end)
	button:SetScript("OnMouseDown", function(self, mouse)
		if MOUSE[mouse] then
			Finish(self, Chord(MOUSE[mouse]))
		end
	end)
end

-- `labels.pole`: the button sets the key while your pole is on instead. `labels.main`: it's the setup's
-- one key, whichever of the two that is (Onboarding.SetWhen).
function Onboarding.CaptureButton(parent, width, height, onChange, labels)
	labels = labels or {}
	-- `labels.gold`: bronze, as Options' other controls are.
	local b = labels.gold and ns.UI.GoldButton(parent, width, height) or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, height)
	b.pole, b.main = labels.pole, labels.main
	-- Not "AnyUp": a side or middle mouse button chosen as the key would end the capture on its
	-- press, then start another on its release.
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b.onChange = onChange
	b.pressArt = b:GetScript("OnMouseDown") -- the template's, put back after a key is taken
	function b:Refresh()
		if capturing == self then
			return
		end
		local text
		if self.pole then
			text = Onboarding.PoleKeyText()
		elseif self.main then
			text = Onboarding.KeyText() or Onboarding.PoleKeyText()
		else
			text = Onboarding.KeyText()
		end
		if text then
			self:SetText(labels.bound and labels.bound(text) or text)
		else
			-- Red only while there's no key to fish with at all.
			self:SetText(labels.unbound or ((Onboarding.Bound() and GREY or RED) .. L["Not bound|r"]))
		end
	end
	b:SetScript("OnClick", function(self, mouse)
		if capturing == self then
			StopCapture(self) -- a second click calls it off
		elseif mouse == "RightButton" then
			Clear(self)
		else
			PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
			StartCapture(self)
		end
	end)
	b:SetScript("OnHide", StopCapture)
	b:Refresh()
	return b
end

-- The setup (Setup.lua) took the welcome window's place: /onecast setup, and the cast key's
-- search result, open it at the cast key.
function Onboarding.Show()
	if ns.Setup then
		ns.Setup.Show(2)
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function()
	if capturing then
		StopCapture(capturing) -- no binding in combat
	end
end)
