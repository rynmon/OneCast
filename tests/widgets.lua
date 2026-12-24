-- The game's frames, textures and text, as far as OneCast uses them. Nothing is drawn: they keep
-- what they're given (text, size, whether they're shown) and run their scripts. What they keep
-- is under names starting __, as OneCast puts plenty of its own (row.text, row.name) on frames.
--
-- A method that isn't listed here doesn't exist, so a misspelled one fails the test as it would
-- fail in the game. When OneCast starts using another real one, add it to QUIET (nothing to
-- remember) or give it a body.

return function(client)
	local G = client.env
	local M = {} -- the methods

	-- Real methods whose effect no test looks at.
	local QUIET = [[
		SetColorTexture SetAtlas SetVertexColor SetTexCoord SetBlendMode SetDesaturated SetGradient SetRotation
		SetHorizTile SetVertTile SetTexelSnappingBias SetSnapToPixelGrid AddMaskTexture RemoveMaskTexture SetDrawLayer
		SetTextColor SetJustifyH SetJustifyV SetWordWrap SetMaxLines SetSpacing SetShadowOffset SetShadowColor
		SetFontObject SetFont CopyFontObject SetNonSpaceWrap SetIndentedWordWrap SetTextInsets
		EnableMouse EnableMouseWheel EnableKeyboard SetMouseMotionEnabled SetMouseClickEnabled SetPropagateKeyboardInput
		SetMotionScriptsWhileDisabled RegisterForDrag SetMovable SetResizable SetResizeBounds SetClampedToScreen
		SetClampRectInsets SetClipsChildren SetToplevel SetUserPlaced StartMoving StartSizing StopMovingOrSizing
		SetIgnoreParentAlpha SetIgnoreParentScale SetFlattensRenderLayers Raise Lower
		SetBackdrop SetBackdropColor SetBackdropBorderColor SetHitRectInsets
		SetNormalTexture SetPushedTexture SetHighlightTexture SetDisabledTexture SetCheckedTexture SetNormalAtlas
		SetNormalFontObject SetHighlightFontObject SetDisabledFontObject LockHighlight UnlockHighlight
		SetPortraitToAsset SetTitle SetFlipBookRows SetFlipBookColumns SetFlipBookFrames SetFlipBookFrameWidth
		SetFlipBookFrameHeight SetDuration SetOrder SetSmoothing SetFromAlpha SetToAlpha SetStartDelay SetEndDelay
		SetOffset SetTarget SetLooping SetToFinalAlpha SetScaleFrom SetScaleTo SetOrigin SetDegrees SetChildKey
		SetThickness SetStartPoint SetEndPoint SetValueStep SetObeyStepOnDrag SetOrientation SetStatusBarTexture
		SetStatusBarColor SetAutoFocus SetNumeric SetMultiLine SetMaxLetters HighlightText SetCursorPosition
		SetUnit SetFacing SetCamDistanceScale TryOn Undress SetPosition RefreshUnit SetKeepModelOnHide
		SetHyperlink SetItemByID SetSpellByID SetBagItem SetInventoryItem AddTexture SetMinimumWidth SetPadding
		AddMessage SetIcon SetTooltip SetFixedFrameStrata SetFixedFrameLevel
	]]
	for name in QUIET:gmatch("%S+") do
		M[name] = function() end
	end

	local meta = { __index = M }
	local New

	local function Resolve(region)
		return type(region) == "string" and G[region] or region
	end

	-- Shown, and so is everything it's in.
	local function Visible(region)
		while region do
			if not region.__shown then
				return false
			end
			region = region.__parent
		end
		return true
	end

	local function Tell(region, script)
		if region.__scripts[script] then
			region.__scripts[script](region)
		end
		for _, kid in ipairs(region.__kids) do
			if kid.__shown then
				Tell(kid, script)
			end
		end
	end

	-- A protected frame (a secure button) can't be changed in combat.
	local function Unprotected(region, what)
		if region.__secure and client.combat then
			error("blocked in combat: " .. what .. " on " .. (region.__name or "a secure button"), 3)
		end
	end

	function M:GetName() return self.__name end
	function M:GetObjectType() return self.__kind end
	function M:IsObjectType(kind) return self.__kind == kind end
	function M:IsForbidden() return false end
	function M:IsProtected() return self.__secure or false end
	function M:GetParent() return self.__parent end
	function M:SetParent(parent)
		self.__parent = Resolve(parent)
	end
	function M:GetChildren()
		local list = {}
		for _, kid in ipairs(self.__kids) do
			if kid.__isFrame then
				list[#list + 1] = kid
			end
		end
		return unpack(list)
	end
	function M:GetRegions()
		local list = {}
		for _, kid in ipairs(self.__kids) do
			if not kid.__isFrame then
				list[#list + 1] = kid
			end
		end
		return unpack(list)
	end
	function M:GetNumRegions() return select("#", self:GetRegions()) end
	function M:SetID(id) self.__id = id end
	function M:GetID() return self.__id or 0 end

	function M:Show()
		Unprotected(self, "Show")
		if not self.__shown then
			self.__shown = true
			if Visible(self) then
				Tell(self, "OnShow")
			end
		end
	end
	function M:Hide()
		Unprotected(self, "Hide")
		if self.__shown then
			local was = Visible(self)
			self.__shown = false
			if was then
				Tell(self, "OnHide")
			end
		end
	end
	function M:SetShown(shown)
		if shown then
			self:Show()
		else
			self:Hide()
		end
	end
	function M:IsShown() return self.__shown end
	function M:IsVisible() return Visible(self) end

	function M:SetScript(script, fn)
		self.__scripts[script] = fn
	end
	function M:GetScript(script) return self.__scripts[script] end
	function M:HasScript() return true end
	function M:HookScript(script, fn)
		local before = self.__scripts[script]
		self.__scripts[script] = before and function(...)
			before(...)
			fn(...)
		end or fn
	end

	-- Events: one the game doesn't have is an error, as in the game.
	function M:RegisterEvent(event)
		if not client.EVENTS[event] then
			error("Attempt to register unknown event \"" .. tostring(event) .. "\"", 2)
		end
		client:Listen(self, event)
		return true
	end
	function M:RegisterUnitEvent(event, ...)
		M.RegisterEvent(self, event)
		self.__units[event] = { ... }
		return true
	end
	function M:UnregisterEvent(event)
		self.__events[event], self.__units[event] = nil, nil
	end
	function M:UnregisterAllEvents()
		self.__events, self.__units = {}, {}
	end
	function M:IsEventRegistered(event) return self.__events[event] or false end

	-- Buttons.
	function M:RegisterForClicks(...) self.__clicks = { ... } end
	function M:SetAttribute(name, value)
		Unprotected(self, "SetAttribute")
		self.__attributes[name] = value
	end
	function M:GetAttribute(name) return self.__attributes[name] end
	function M:SetEnabled(on) self.__enabled = on and true or false end
	function M:Enable() self.__enabled = true end
	function M:Disable() self.__enabled = false end
	function M:IsEnabled() return self.__enabled end
	function M:Click(mouseButton)
		if self.__enabled and self.__scripts.OnClick then
			self.__scripts.OnClick(self, mouseButton or "LeftButton", false)
		end
	end
	function M:SetChecked(on) self.__checked = on and true or false end
	function M:GetChecked() return self.__checked or false end
	function M:SetFontString(fs) self.__fontString = fs end
	function M:GetFontString()
		self.__fontString = self.__fontString or New("FontString", nil, self)
		return self.__fontString
	end
	for _, art in ipairs({ "NormalTexture", "PushedTexture", "HighlightTexture", "DisabledTexture", "CheckedTexture", "StatusBarTexture" }) do
		M["Get" .. art] = function(self)
			self["__" .. art] = self["__" .. art] or New("Texture", nil, self)
			return self["__" .. art]
		end
	end

	-- Text.
	function M:SetText(text)
		if text ~= nil and type(text) ~= "string" and type(text) ~= "number" then
			error("SetText was given a " .. type(text), 2)
		end
		self.__text = tostring(text or "")
		if self.__lines then
			self.__lines = { self.__text }
		end
	end
	function M:GetText() return self.__text end
	function M:SetFormattedText(...) self:SetText(string.format(...)) end
	function M:GetStringWidth() return #self.__text * 6 end
	function M:GetUnboundedStringWidth() return #self.__text * 6 end
	function M:GetTextWidth() return #self.__text * 6 end
	function M:GetStringHeight() return 12 end
	function M:GetNumLines() return 1 end
	function M:IsTruncated() return false end
	function M:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
	function M:SetFocus() self.__focused = true end
	function M:ClearFocus() self.__focused = false end
	function M:HasFocus() return self.__focused or false end

	-- Size and place.
	function M:SetSize(w, h) self.__w, self.__h = w, h end
	function M:SetWidth(w) self.__w = w end
	function M:SetHeight(h) self.__h = h end
	function M:GetWidth() return self.__w end
	function M:GetHeight() return self.__h end
	function M:GetSize() return self.__w, self.__h end
	function M:SetScale(scale)
		if not (scale > 0) then
			error("SetScale needs a number above 0", 2)
		end
		self.__scale = scale
	end
	function M:GetScale() return self.__scale end
	function M:GetEffectiveScale()
		return self.__scale * (self.__parent and self.__parent:GetEffectiveScale() or 1)
	end
	function M:SetAlpha(alpha) self.__alpha = alpha end
	function M:GetAlpha() return self.__alpha end
	function M:SetFrameLevel(level) self.__level = level end
	function M:GetFrameLevel() return self.__level end
	function M:SetFrameStrata(strata) self.__strata = strata end
	function M:GetFrameStrata() return self.__strata end
	function M:GetLeft() return 100 end
	function M:GetRight() return 100 + self.__w end
	function M:GetTop() return 700 end
	function M:GetBottom() return 700 - self.__h end
	function M:GetCenter() return 100 + self.__w / 2, 700 - self.__h / 2 end
	function M:IsMouseOver() return false end
	-- As the game: a region can't be anchored to one that's anchored, however far down, to it.
	local function DependsOn(a, b, seen)
		if a == b then
			return true
		elseif seen[a] then
			return false
		end
		seen[a] = true
		for _, anchor in pairs(a.__anchors) do
			if anchor.to and DependsOn(anchor.to, b, seen) then
				return true
			end
		end
		return false
	end
	function M:SetPoint(point, a, b, c, d)
		local to, toPoint, x, y = self.__parent, point, 0, 0
		if type(a) == "number" then
			x, y = a, b
		else
			to = Resolve(a) or to
			if type(b) == "number" then
				x, y = b, c
			else
				toPoint, x, y = b or point, c or 0, d or 0
			end
		end
		if to and DependsOn(to, self, {}) then
			error("Cannot anchor to a region dependent on it", 2)
		end
		self.__anchors[point] = { to = to, point = toPoint, x = x, y = y }
	end
	function M:ClearAllPoints() self.__anchors = {} end
	function M:SetAllPoints(to)
		self.__anchors = {}
		self:SetPoint("TOPLEFT", type(to) == "table" and to or self.__parent)
	end
	function M:GetNumPoints() return next(self.__anchors) and 1 or 0 end
	function M:GetPoint()
		local point, anchor = next(self.__anchors)
		if point then
			return point, anchor.to, anchor.point, anchor.x, anchor.y
		end
	end

	-- Textures, sliders, scrolling, animations.
	function M:SetTexture(texture) self.__texture = texture end
	function M:GetTexture() return self.__texture end
	function M:GetAtlas() end
	function M:GetDrawLayer() return "ARTWORK", 0 end
	function M:GetVertexColor() return 1, 1, 1, 1 end
	function M:IsDesaturated() return false end
	function M:SetMinMaxValues(low, high) self.__low, self.__high = low, high end
	function M:GetMinMaxValues() return self.__low or 0, self.__high or 0 end
	function M:SetValue(value)
		self.__value = value
		if self.__scripts.OnValueChanged then
			self.__scripts.OnValueChanged(self, value, false)
		end
	end
	function M:GetValue() return self.__value or 0 end
	function M:SetScrollChild(child) self.__scrollChild = child end
	function M:GetScrollChild() return self.__scrollChild end
	function M:SetVerticalScroll(offset) self.__scroll = offset end
	function M:GetVerticalScroll() return self.__scroll or 0 end
	function M:GetVerticalScrollRange() return 0 end
	function M:Play() self.__playing = true end
	function M:Stop() self.__playing = false end
	function M:IsPlaying() return self.__playing or false end
	function M:GetFacing() return 0 end

	-- Tooltips keep their lines.
	function M:SetOwner(owner) self.__owner, self.__lines = owner, {} end
	function M:GetOwner() return self.__owner end
	function M:IsOwned(owner) return self.__owner == owner end
	function M:ClearLines() self.__lines = {} end
	function M:AddLine(text)
		self.__lines = self.__lines or {}
		self.__lines[#self.__lines + 1] = tostring(text)
	end
	function M:AddDoubleLine(left, right)
		self:AddLine(tostring(left) .. "  " .. tostring(right))
	end
	function M:NumLines() return #(self.__lines or {}) end
	function M:GetItem() end
	function M:GetSpell() end
	function M:GetUnit() end

	-- Making more of them.
	function M:CreateTexture(name) return New("Texture", name, self) end
	function M:CreateMaskTexture(name) return New("MaskTexture", name, self) end
	function M:CreateLine(name) return New("Line", name, self) end
	function M:CreateFontString(name) return New("FontString", name, self) end
	function M:CreateAnimationGroup(name) return New("AnimationGroup", name, self) end
	function M:CreateAnimation(kind, name) return New(kind or "Animation", name, self) end

	-- What the game's templates put on a frame, where OneCast reaches for it.
	local TEMPLATES = {
		ButtonFrameTemplate = function(f)
			f.Inset, f.CloseButton = New("Frame", nil, f), New("Button", nil, f)
			f.TitleContainer = New("Frame", nil, f)
			f.TitleContainer.TitleText = New("FontString", nil, f.TitleContainer)
			f.PortraitContainer = New("Frame", nil, f)
			f.PortraitContainer.portrait = New("Texture", nil, f.PortraitContainer)
		end,
		UICheckButtonTemplate = function(f)
			f.Text = New("FontString", nil, f)
		end,
		SearchBoxTemplate = function(f)
			f.Instructions, f.clearButton = New("FontString", nil, f), New("Button", nil, f)
			f.searchIcon = New("Texture", nil, f)
		end,
		PanelTopTabButtonTemplate = function(f) f.Text = New("FontString", nil, f) end,
		PanelTabButtonTemplate = function(f) f.Text = New("FontString", nil, f) end,
		SecureActionButtonTemplate = function(f) f.__secure = true end,
	}
	local FRAMES = { Frame = true, Button = true, CheckButton = true, EditBox = true, ScrollFrame = true, Slider = true,
		StatusBar = true, GameTooltip = true, DressUpModel = true, PlayerModel = true, Cooldown = true, MessageFrame = true }

	function New(kind, name, parent)
		local region = setmetatable({ __kind = kind, __name = name, __parent = Resolve(parent), __kids = {}, __scripts = {}, __events = {},
			__units = {}, __attributes = {}, __anchors = {}, __shown = true, __enabled = true, __text = "", __w = 0, __h = 0, __scale = 1,
			__alpha = 1, __level = 1, __strata = "MEDIUM", __isFrame = FRAMES[kind] or false }, meta)
		if region.__parent then
			local kids = region.__parent.__kids
			kids[#kids + 1] = region
		end
		if name then
			G[name] = region
		end
		return region
	end
	client.New = New

	G.CreateFrame = function(kind, name, parent, template)
		if not FRAMES[kind] then
			error("CreateFrame: Unknown frame type '" .. tostring(kind) .. "'", 2)
		end
		local frame = New(kind, name, parent)
		for one in (template or ""):gmatch("[^,%s]+") do
			if TEMPLATES[one] then
				TEMPLATES[one](frame)
			end
		end
		client.frames[#client.frames + 1] = frame
		return frame
	end
	G.CreateFont = function(name) return New("Font", name) end
end
