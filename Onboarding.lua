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

local RED, GREY, WHITE = "|cffff2020", "|cff9d9d9d", "|cffffffff"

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

-- Make `key` the cast key, in place of any it had. Returns true and what the key did before (if
-- anything else), or false and why not.
function Onboarding.Bind(key)
	if InCombatLockdown() then
		return false, L["not in combat"]
	end
	local command = Command()
	local before = GetBindingAction(key)
	-- The new key first: if the game refuses it, the old one still casts.
	if not SetBinding(key, command) then
		return false, L["the game wouldn't take that key"]
	end
	for _, old in ipairs({ GetBindingKey(command) }) do
		if old ~= key then
			SetBinding(old)
		end
	end
	SaveBindings(GetCurrentBindingSet())
	if before and before ~= "" and before ~= command then
		return true, ActionName(before)
	end
	return true
end

-- The capture button --------------------------------------------------------------------------
-- Click it, then press a key (or a combination, or a side mouse button). Escape, a click
-- elsewhere on it, combat or the window closing call it off. `labels.unbound` is its text with
-- no key yet; `labels.bound(keyText)` with one. `onChange(keyText, replaced)` after a key's set.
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

local function Finish(button, key)
	StopCapture(button)
	local text = KeyName(key)
	if button.pole then
		-- The cast key already casts and reels, pole on or off: as this one too it would do nothing.
		if tContains({ GetBindingKey(Command()) }, key) then
			ns.Print(string.format(L["%s is your cast key already: it casts and reels all the time, so it isn't needed for while your pole is on too."],
				WHITE .. text .. "|r"))
			button:Refresh()
			return
		end
		local ok, why = Onboarding.BindPole(key)
		if not ok then
			ns.Print(L["couldn't set the cast key: "] .. why .. ".")
			return
		end
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		ns.Print(string.format(L["%s casts and reels while your pole is on, and does what it always does the rest of the time."],
			WHITE .. text .. "|r"))
		button:Refresh()
		if button.onChange then
			button.onChange(text)
		end
		return
	end
	local ok, detail = Onboarding.Bind(key)
	if not ok then
		ns.Print(L["couldn't set the cast key: "] .. detail .. ".")
		return
	end
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	if detail then
		ns.Print(string.format(L["your cast key is %s now (it was %s before)."], WHITE .. text .. "|r", detail))
	else
		ns.Print(string.format(L["your cast key is %s now."], WHITE .. text .. "|r"))
	end
	-- It was the key while your pole is on as well: that's the cast key's job now.
	if ns.db and ns.db.poleKey == key and Onboarding.BindPole(nil) then
		ns.Print(string.format(L["%s was your key while your pole is on too: that's cleared, as the cast key does it all the time."],
			WHITE .. text .. "|r"))
	end
	button:Refresh()
	if button.onChange then
		button.onChange(text, detail)
	end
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

-- `labels.pole`: the button sets the key while your pole is on instead, and a right-click clears it.
function Onboarding.CaptureButton(parent, width, height, onChange, labels)
	labels = labels or {}
	-- `labels.gold`: bronze, as Options' other controls are.
	local b = labels.gold and ns.UI.GoldButton(parent, width, height) or CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, height)
	b.pole = labels.pole
	-- Not "AnyUp": a side or middle mouse button chosen as the key would end the capture on its
	-- press, then start another on its release.
	if b.pole then
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	else
		b:RegisterForClicks("LeftButtonUp")
	end
	b.onChange = onChange
	b.pressArt = b:GetScript("OnMouseDown") -- the template's, put back after a key is taken
	function b:Refresh()
		if capturing == self then
			return
		end
		local text
		if self.pole then
			text = Onboarding.PoleKeyText()
		else
			text = Onboarding.KeyText()
		end
		if text then
			self:SetText(labels.bound and labels.bound(text) or text)
		else
			self:SetText(labels.unbound or (RED .. L["Not bound|r"]))
		end
	end
	b:SetScript("OnClick", function(self, mouse)
		if capturing == self then
			StopCapture(self) -- a second click calls it off
		elseif self.pole and mouse == "RightButton" then
			-- Right-click: no key while the pole is on.
			if Onboarding.PoleKeyText() and Onboarding.BindPole(nil) then
				PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
				ns.Print(L["no key while your pole is on now."])
				self:Refresh()
				if self.onChange then
					self.onChange(nil)
				end
			end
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
