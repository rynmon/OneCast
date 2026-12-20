-- OneCast's bobber beam: your bobber glowing, with a column of light rising from it while the
-- line is out, so it stands out on busy water, in the colour you choose (Beam colour). Or the
-- glow alone, the game's gear icon, or both (Marker), raised or lowered to sit right (Marker height).
--
-- Addons can't draw in the world or ask where an object is on screen. But with the game's
-- interact icons on (Mark your bobber), the soft-interact target, your bobber, gets a
-- nameplate: a real frame that follows it. The beam is drawn on that plate, and the game's own
-- gear icon on it is faded out when you'd rather have the beam alone.

local _, ns = ...

local Bobber = {}
ns.Bobber = Bobber

local BOBBER_ID = 35591    -- the fishing bobber's object ID, the sixth part of its GUID
ns.BOBBER_ID = BOBBER_ID   -- for Controller.lua
local GLOW = "BonusChest-CircleGlow"
local RING = "PowerSwirlAnimation-YellowRing"
local SPARK = "Interface\\Cooldown\\star4"
local SIZE = 90            -- the beam's base size before the camera zoom scales it
-- The plate floats above the object it follows: the glow's middle comes down this far (in
-- sizes) to sit on the bobber, plus "Marker height" (bobberHeight, -100 to 100, in hundredths).
local DROP = 0.55
local ZOOM_NEAR, ZOOM_FAR = 15, 10 -- the camera zoom the size is right at, and the bobber's distance
local SCALE_MIN, SCALE_MAX = 0.45, 2.2
local MOTES = 5
local HELIX = 8            -- glints on the two strands winding up the column
local RINGS = 3            -- Ripples' rings, and Halo's ring
local ORBS = 10            -- Beacon's orb, and Orbiting lights' three lights with their trails
local GLINTS = 8           -- Sparkles' stars, and Halo's two chasing points
local ARRIVE_TIME = 0.45   -- seconds for the marker to rise out of the water as the bobber lands

local beams = {}  -- namePlate -> beam frame
Bobber._beams = beams -- for the tests
local spare = {}  -- beam frames not in use
local faded = {}  -- unit frames whose gear icon we faded

local function Secret(v)
	return issecretvalue and issecretvalue(v)
end

-- With "Mark your bobber" on, how it's marked: "beam", "glow", "icon" (the game's gear icon
-- alone) or "both" (the beam and the icon).
local function Style()
	return ns.db and ns.db.bobberMarker and (ns.db.bobberStyle or "beam") or nil
end

-- Every style but the game's gear icon alone draws OneCast's light.
local function WantBeam()
	local style = Style()
	return style ~= nil and style ~= "icon"
end

-- With a controller, the game puts its own Interact button over the bobber (X on many pads),
-- though OneCast's fishing button is what reels in. Over the bobber goes that button instead.
local function PromptKey()
	local C = ns.Controller
	if not (C and ns.db and ns.db.padHints ~= false and C.Native()) then
		return nil
	end
	return C.FishingKey()
end

-- Your bobber: by its object ID where the GUID can be read, else the object you're
-- soft-targeting while you fish.
local function IsBobber(unit)
	if not (UnitIsGameObject and UnitIsGameObject(unit)) then
		return false
	end
	local guid = UnitGUID(unit)
	if type(guid) == "string" and not Secret(guid) then
		local id = tonumber(guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)") or "")
		if id then
			return id == BOBBER_ID
		end
	end
	local picked = UnitIsUnit(unit, "softinteract")
	return not Secret(picked) and picked == true and ns.IsFishing and ns.IsFishing() or false
end

-- The beam's colour: your choice under Beam colour, arcane blue-violet by default, or your own
-- from the colour picker (Custom).
Bobber.COLORS = {
	arcane = { 0.42, 0.38, 1 }, gold = { 1, 0.82, 0.35 }, white = { 0.95, 0.97, 1 }, blue = { 0.45, 0.75, 1 }, teal = { 0.35, 1, 0.9 },
	green = { 0.45, 1, 0.3 }, red = { 1, 0.35, 0.25 }, purple = { 0.75, 0.45, 1 }, pink = { 1, 0.5, 0.8 },
}
local GOLD = Bobber.COLORS.gold

local function ClassColor()
	local _, classFile = UnitClass("player")
	local color = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
	return color and { color.r, color.g, color.b } or GOLD
end

local function Colors()
	local choice = ns.db and ns.db.beamColor or "arcane"
	local c
	if choice == "class" then
		c = ClassColor()
	elseif choice == "custom" then
		local saved = ns.db.beamCustom
		c = type(saved) == "table" and { saved[1], saved[2], saved[3] } or Bobber.COLORS.arcane
	else
		c = Bobber.COLORS[choice] or Bobber.COLORS.arcane
	end
	return c, { 1, 1, 1 }
end

Bobber.Colors = Colors

local function RefreshOptions()
	if OneCastOptionsWindow and OneCastOptionsWindow:IsShown() and OneCastOptionsWindow.Refresh then
		OneCastOptionsWindow:Refresh()
	end
end

-- Your own colour, from the game's colour picker: the beam follows it as you drag, and
-- Cancel puts back what it was.
function Bobber.PickColor()
	if not (ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) or not ns.db then
		return
	end
	local before = type(ns.db.beamCustom) == "table" and { unpack(ns.db.beamCustom) } or nil
	local beforeChoice = ns.db.beamColor
	local start = before or Colors()
	ColorPickerFrame:SetupColorPickerAndShow({
		r = start[1], g = start[2], b = start[3], hasOpacity = false,
		swatchFunc = function()
			local r, g, b = ColorPickerFrame:GetColorRGB()
			ns.db.beamCustom = { r, g, b }
			ns.db.beamColor = "custom"
			Bobber.Retint()
			RefreshOptions()
		end,
		cancelFunc = function()
			ns.db.beamCustom = before
			ns.db.beamColor = beforeChoice
			Bobber.Retint()
			RefreshOptions()
		end,
	})
end


-- Recolour every beam on show: the colour setting changed.
function Bobber.Retint()
	for _, f in pairs(Bobber._beams) do
		Bobber.Tint(f)
	end
end

local function ZoomScale()
	local zoom = GetCameraZoom and GetCameraZoom()
	if type(zoom) ~= "number" or Secret(zoom) then
		return 1
	end
	return math.min(SCALE_MAX, math.max(SCALE_MIN, (ZOOM_NEAR + ZOOM_FAR) / (math.max(0, zoom) + ZOOM_FAR)))
end

local function Glow(frame, sublevel, half)
	local t = frame:CreateTexture(nil, "OVERLAY", nil, sublevel)
	t:SetBlendMode("ADD")
	local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(GLOW)
	if info and info.file then
		t:SetTexture(info.file)
		if half then
			-- The glow's lower half, flipped: bright and wide at the foot, fading to a point.
			t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.bottomTexCoord,
				(info.topTexCoord + info.bottomTexCoord) / 2)
		else
			t:SetTexCoord(info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord)
		end
	else
		t:SetTexture("Interface\\Buttons\\WHITE8x8")
	end
	return t
end

local function Place(frame, t, x, y, w, h, alpha)
	if alpha <= 0.003 then
		t:Hide()
		return
	end
	t:ClearAllPoints()
	t:SetPoint("CENTER", frame, "CENTER", x, y)
	t:SetSize(w, h)
	t:SetAlpha(math.min(1, alpha))
	t:Show()
end

local function NewBeam()
	local f = CreateFrame("Frame")
	f:SetSize(SIZE, SIZE)
	f.outer = Glow(f, 2, true)
	f.inner = Glow(f, 3, true)
	f.pool = Glow(f, 2)
	f.core = Glow(f, 4)
	f.halo = Glow(f, 4)
	f.heart = Glow(f, 6)
	f.ring = f:CreateTexture(nil, "OVERLAY", nil, 2)
	f.ring:SetBlendMode("ADD")
	if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(RING) then
		f.ring:SetAtlas(RING)
		f.ring:SetDesaturated(true)
	else
		f.ring:Hide()
		f.noRing = true
	end
	f.motes = {}
	for i = 1, MOTES do
		local m = f:CreateTexture(nil, "OVERLAY", nil, 5)
		m:SetTexture(SPARK)
		m:SetBlendMode("ADD")
		f.motes[i] = { tex = m, age = math.random() * 2, life = 1.5 + math.random() }
	end
	-- A dark veil under the light, on the water and behind the column: additive light alone washes
	-- out over bright water, snow or sand.
	f.shade = Glow(f, 0)
	f.shade:SetBlendMode("BLEND")
	f.shade:SetVertexColor(0, 0, 0)
	f.shadeColumn = Glow(f, 0, true)
	f.shadeColumn:SetBlendMode("BLEND")
	f.shadeColumn:SetVertexColor(0, 0, 0)
	-- Two strands of light winding up the column, brighter in front of it than behind.
	f.helix = {}
	for i = 1, HELIX do
		local t = f:CreateTexture(nil, "OVERLAY", nil, 5)
		t:SetTexture(SPARK)
		t:SetBlendMode("ADD")
		f.helix[i] = t
	end
	-- What the other styles are drawn with (Marker): rings on the water or round the bobber, soft
	-- orbs, and star glints. Each style places the ones it uses; the rest stay hidden.
	f.rings = {}
	for i = 1, RINGS do
		local t = f:CreateTexture(nil, "OVERLAY", nil, 2)
		t:SetBlendMode("ADD")
		if not f.noRing then
			t:SetAtlas(RING)
			t:SetDesaturated(true)
		end
		f.rings[i] = t
	end
	f.orbs = {}
	for i = 1, ORBS do
		f.orbs[i] = Glow(f, 4)
	end
	f.glints = {}
	for i = 1, GLINTS do
		local t = f:CreateTexture(nil, "OVERLAY", nil, 5)
		t:SetTexture(SPARK)
		t:SetBlendMode("ADD")
		f.glints[i] = { tex = t, age = math.random() * 1.5, life = 0.9 + math.random() * 0.8 }
	end
	-- A ring closing in on the bobber as the marker lands.
	f.land = f:CreateTexture(nil, "OVERLAY", nil, 2)
	f.land:SetBlendMode("ADD")
	if not f.noRing then
		f.land:SetAtlas(RING)
		f.land:SetDesaturated(true)
	end
	f.land:Hide()
	f.prompt = f:CreateTexture(nil, "OVERLAY", nil, 7)
	f.prompt:SetSize(26, 26)
	f.prompt:Hide()
	-- Drawn between pixels: the light moves smoothly, without stepping from pixel to pixel.
	for _, region in ipairs({ f:GetRegions() }) do
		if region.SetSnapToPixelGrid then
			region:SetSnapToPixelGrid(false)
			region:SetTexelSnappingBias(0)
		end
	end
	f.clock = 0
	f:SetScript("OnUpdate", function(self, elapsed)
		Bobber.Draw(self, math.min(elapsed, 0.1))
	end)
	return f
end

local function Tint(f)
	local base, top = Colors()
	local r, g, b = base[1], base[2], base[3]
	for _, t in ipairs({ f.outer, f.pool, f.ring }) do
		t:SetVertexColor(r, g, b)
	end
	local lr, lg, lb = r * 0.6 + 0.4, g * 0.6 + 0.4, b * 0.6 + 0.4 -- the core, lighter but still coloured
	f.inner:SetVertexColor(lr, lg, lb)
	f.core:SetVertexColor(lr, lg, lb)
	f.halo:SetVertexColor(r, g, b)
	f.heart:SetVertexColor((lr + 1) / 2, (lg + 1) / 2, (lb + 1) / 2) -- near white
	if f.inner.SetGradient and CreateColor then
		-- The inner column from the base colour at its foot to near white at its top.
		f.inner:SetGradient("VERTICAL", CreateColor(lr, lg, lb, 1), CreateColor(top[1], top[2], top[3], 1))
	end
	for _, m in ipairs(f.motes) do
		m.tex:SetVertexColor(lr, lg, lb)
	end
	for _, t in ipairs(f.helix) do
		t:SetVertexColor((lr + 1) / 2, (lg + 1) / 2, (lb + 1) / 2) -- near white, as the heart
	end
	f.land:SetVertexColor(lr, lg, lb)
	for _, t in ipairs(f.rings) do
		t:SetVertexColor(lr, lg, lb)
	end
	for i, t in ipairs(f.orbs) do
		-- The first is the beacon's orb, lighter; the rest are the orbiting lights.
		if i == 1 then
			t:SetVertexColor(lr, lg, lb)
		else
			t:SetVertexColor((lr + 1) / 2, (lg + 1) / 2, (lb + 1) / 2)
		end
	end
	for _, g in ipairs(f.glints) do
		g.tex:SetVertexColor((lr + 1) / 2, (lg + 1) / 2, (lb + 1) / 2)
	end
end
Bobber.Tint = Tint

-- Everything only some styles draw, put away (a new style, or no light at all).
function Bobber.HideExtras(f)
	for _, t in ipairs({ f.outer, f.inner, f.shadeColumn }) do
		t:Hide()
	end
	for _, list in ipairs({ f.helix, f.rings, f.orbs }) do
		for _, t in ipairs(list) do
			t:Hide()
		end
	end
	for _, m in ipairs(f.motes) do
		m.tex:Hide()
	end
	for _, g in ipairs(f.glints) do
		g.tex:Hide()
	end
end

local sin, cos, pi = math.sin, math.cos, math.pi

-- The beam (Light beam, Beam and icon): a thin, intense column fading to nothing high above, a
-- faint dark veil behind it so it reads against a bright sky, two strands of glints winding up
-- it, and sparks drifting up.
local function DrawBeam(f, S, c, a, breath, tall, elapsed)
	Place(f, f.shadeColumn, 0, tall / 2, 0.5 * S, tall * 1.04, 0.16 * a)
	Place(f, f.outer, 0, tall / 2, 0.26 * S, tall, 0.6 * breath * a)
	Place(f, f.inner, 0, tall * 0.45, 0.06 * S, tall * 0.9, breath * a)
	-- Half a turn apart: larger and brighter while in front of the column, smaller and dimmer
	-- behind, thinning as they climb.
	local half = HELIX / 2
	for i, t in ipairs(f.helix) do
		local climb = (c * 0.16 + math.floor((i + 1) / 2) / half) % 1
		local angle = climb * 4 * pi + (i % 2) * pi + c * 1.1
		local front = sin(angle)
		local r = 0.13 * S * (1 - 0.35 * climb)
		local size = S * (0.09 + 0.03 * front) * (1 - 0.4 * climb)
		Place(f, t, cos(angle) * r, climb * tall * 0.82, size, size, sin(pi * climb) * (0.55 + 0.45 * front) * 0.85 * a)
	end
	for _, m in ipairs(f.motes) do
		m.age = m.age + elapsed
		if m.age >= m.life then
			m.age, m.life = 0, 1.5 + math.random()
			m.x = (math.random() - 0.5) * 0.08 * S
			m.s = S * (0.06 + 0.06 * math.random())
		end
		local u = m.age / m.life
		Place(f, m.tex, m.x or 0, u * tall * 0.8, m.s or 10, m.s or 10, sin(pi * u) * 0.9 * a)
	end
end

-- Ripples: rings born at the bobber spread over the water, slowing as they go, one after another.
local function DrawRipples(f, S, c, a)
	for i, t in ipairs(f.rings) do
		local spread = (c * 0.42 + i / RINGS) % 1
		local e = 1 - (1 - spread) ^ 2
		local width = S * (0.35 + 1.9 * e)
		Place(f, t, 0, 0, width, width * 0.3, math.min(spread * 6, 1) * (1 - spread) ^ 1.3 * 0.8 * a)
	end
end

-- Halo: a ring of light standing round the bobber, breathing, with two bright points chasing each
-- other round it. (The ring itself isn't turned: it's cut from a sheet of the game's art, and a
-- turned cut-out can show slivers of its neighbours at the corners.)
local function DrawHalo(f, S, c, a, breath)
	local size = S * (0.95 + 0.05 * breath)
	local ring = f.rings[1]
	Place(f, ring, 0, 0.3 * S, size, size, 0.75 * a)
	-- A soft band of light filling the ring.
	Place(f, f.orbs[1], 0, 0.3 * S, size * 1.15, size * 1.15, 0.35 * breath * a)
	for i = 1, 2 do
		local angle = c * 1.4 + (i - 1) * pi
		local x, y = cos(angle) * size * 0.4, sin(angle) * size * 0.4
		local g = f.glints[i].tex
		local s = S * 0.26
		Place(f, g, x, 0.3 * S + y, s, s, 0.95 * a)
		if g.SetRotation then
			g:SetRotation(c * 2)
		end
		-- A fainter point just behind each, as a short tail.
		local tail = f.glints[i + 2].tex
		local back = angle - 0.35
		Place(f, tail, cos(back) * size * 0.4, 0.3 * S + sin(back) * size * 0.4, s * 0.6, s * 0.6, 0.45 * a)
	end
end

-- Orbiting lights: three lights circling the bobber over the water, each trailing two smaller
-- ones; bigger and brighter as they pass in front of it, dimmer behind.
local function DrawOrbit(f, S, c, a)
	local n = 0
	for i = 1, 3 do
		for k = 0, 2 do
			n = n + 1
			local t = f.orbs[n + 1]
			local angle = c * 1.3 + (i - 1) * 2 * pi / 3 - k * 0.22
			local front = -sin(angle) -- nearer the camera below the bobber
			local x, y = cos(angle) * S * 0.62, sin(angle) * S * 0.2
			local size = S * (0.2 + 0.07 * front) * (1 - 0.3 * k)
			Place(f, t, x, 0.05 * S + y, size, size, (0.65 + 0.35 * front) * (1 - 0.35 * k) * a)
		end
	end
end

-- Sparkles: stars born at random round the bobber, flaring and fading, each in its own time.
local function DrawSparkle(f, S, c, a, elapsed, still)
	for _, g in ipairs(f.glints) do
		g.age = g.age + elapsed
		if g.age >= g.life or not g.x then
			g.age, g.life = 0, 0.9 + math.random() * 0.8
			local angle, r = math.random() * 2 * pi, S * (0.15 + 0.5 * math.random())
			g.x, g.y = cos(angle) * r, 0.1 * S + sin(angle) * r * 0.6 + math.random() * 0.35 * S
			g.s = S * (0.12 + 0.12 * math.random())
		end
		local u = still and 0.5 or g.age / g.life -- held at their brightest with Reduce motion
		local s = g.s * (0.4 + 0.6 * sin(pi * u))
		Place(f, g.tex, g.x, g.y, s, s, sin(pi * u) * 0.95 * a)
		if g.tex.SetRotation then
			g.tex:SetRotation(c * 0.8 + g.s)
		end
	end
end

-- Beacon: a glowing orb hovering above the bobber, bobbing gently, joined to it by a thread of
-- light, with a glint at its heart.
local function DrawBeacon(f, S, c, a, breath, arrive)
	local height = S * (1.5 + 0.12 * sin(c * 1.6)) * (0.4 + 0.6 * arrive)
	Place(f, f.inner, 0, height / 2, 0.04 * S, height, 0.55 * a)
	Place(f, f.orbs[1], 0, height, S * 0.62 * breath, S * 0.62 * breath, 0.85 * a)
	local g = f.glints[1].tex
	local s = S * (0.3 + 0.05 * breath)
	Place(f, g, 0, height, s, s, a)
	if g.SetRotation then
		g:SetRotation(c * 0.5)
	end
end

function Bobber.Draw(f, elapsed)
	local still = ns.ReduceMotion and ns.ReduceMotion()
	if still then
		elapsed = 0 -- "Reduce motion": the light holds still
	end
	f.clock = f.clock + elapsed
	f:SetScale(ZoomScale())
	if f.noBeam then
		-- Only the controller's button over the bobber: no glow, column or ripples. Put away
		-- once, not every frame.
		if not f.blank then
			f.blank = true
			for _, t in ipairs({ f.pool, f.core, f.halo, f.heart, f.ring, f.shade, f.land }) do
				t:Hide()
			end
			Bobber.HideExtras(f)
		end
		return
	end
	f.blank = false
	local S, c = SIZE, f.clock
	local breath = 0.85 + 0.15 * sin(c * 2.2)
	-- Arriving as the bobber lands: the light comes up quickly and settles (decelerating), the
	-- column rises out of the water and the pool of light draws in round the bobber. With Reduce
	-- motion it's simply there: the clock's held, so an arrival would never get anywhere.
	if still then
		f.appear = 1
	else
		f.appear = math.min(1, (f.appear or 0) + elapsed / ARRIVE_TIME)
	end
	local arrive = 1 - (1 - f.appear) ^ 3
	local a = arrive
	local tall = 4.6 * S * (0.25 + 0.75 * arrive)
	local gather = 1 + 0.35 * (1 - arrive) -- the pool starts wider and draws in
	-- Every style: under the light, a dark veil on the water, so it shows over bright water, snow
	-- or sand; on it, a wide pool of light, a brighter one inside, and on the bobber a tight glow
	-- with a small white-hot heart, so the float itself looks lit.
	Place(f, f.shade, 0, 0, 2.0 * S * gather, 0.6 * S * gather, 0.3 * a)
	local swell = (0.94 + 0.06 * sin(c * 2.2)) * gather
	Place(f, f.pool, 0, 0, 1.7 * S * swell, 0.48 * S * swell, 0.85 * a)
	Place(f, f.core, 0, 0, 0.7 * S, 0.2 * S, 0.9 * a)
	Place(f, f.halo, 0, 0.04 * S, 0.42 * S * swell, 0.42 * S * swell, 0.7 * a)
	Place(f, f.heart, 0, 0.04 * S, 0.16 * S, 0.16 * S, breath * a)
	-- Landing: a ring closes in on the bobber, brightening then gone, as the marker arrives.
	if not f.noRing and f.appear < 1 then
		local u = f.appear
		local e = 1 - (1 - u) * (1 - u)
		local width = S * (2.1 - 1.6 * e)
		Place(f, f.land, 0, 0, width, width * 0.28, sin(pi * u ^ 1.5) * 0.8)
	else
		f.land:Hide()
	end
	-- A ripple spreads over the water every 2.2 seconds (Ripples has its own, more of them).
	if not f.noRing and f.mode ~= "ripples" then
		local u = (c % 2.2) / 1.2
		if u < 1 then
			local e = 1 - (1 - u) * (1 - u)
			Place(f, f.ring, 0, 0, S * (0.4 + 1.5 * e), S * (0.11 + 0.42 * e), (1 - u) * 0.45 * a)
		else
			f.ring:Hide()
		end
	else
		f.ring:Hide()
	end
	local mode = f.mode
	if mode == "beam" or mode == "both" then
		DrawBeam(f, S, c, a, breath, tall, elapsed)
	elseif mode == "ripples" and not f.noRing then
		DrawRipples(f, S, c, a)
	elseif mode == "halo" and not f.noRing then
		DrawHalo(f, S, c, a, breath)
	elseif mode == "orbit" then
		DrawOrbit(f, S, c, a)
	elseif mode == "sparkle" then
		DrawSparkle(f, S, c, a, elapsed, still)
	elseif mode == "beacon" then
		DrawBeacon(f, S, c, a, breath, arrive)
	end
end

local function FadeIcon(unitFrame, fade)
	local icon = unitFrame and unitFrame.SoftTargetFrame
	if not icon then
		return
	end
	if fade then
		icon:SetAlpha(0)
		faded[unitFrame] = true
	elseif faded[unitFrame] then
		icon:SetAlpha(1)
		faded[unitFrame] = nil
	end
end

-- Where the glow's middle goes: down from the plate onto the bobber. In the frame's own units,
-- so it scales with the zoom like everything else in it.
function Bobber.Place(f, namePlate)
	local height = (ns.db and tonumber(ns.db.bobberHeight)) or 0
	f:ClearAllPoints()
	f:SetPoint("CENTER", namePlate, "BOTTOM", 0, (height / 100 - DROP) * SIZE)
end

-- The height setting changed: move every glow on show.
function Bobber.Replace()
	for namePlate, f in pairs(Bobber._beams) do
		Bobber.Place(f, namePlate)
	end
end


local function Detach(namePlate)
	local f = beams[namePlate]
	if f then
		f:Hide()
		f:ClearAllPoints()
		f:SetParent(nil)
		beams[namePlate] = nil
		spare[#spare + 1] = f
	end
	FadeIcon(namePlate and namePlate.UnitFrame, false)
end

local function Attach(namePlate)
	local f = beams[namePlate]
	if not f then
		f = table.remove(spare) or NewBeam()
		f:SetParent(namePlate)
		f:SetFrameLevel(namePlate:GetFrameLevel() + 1)
		f.appear = 0 -- it rises out of the water again
		beams[namePlate] = f
	end
	f:ClearAllPoints()
	Bobber.Place(f, namePlate)
	Tint(f)
	f:Show()
	f.noBeam = not WantBeam()
	local mode = Style() or "beam"
	if f.mode ~= mode then
		-- Another style: what the last one drew is put away; the new one places its own.
		Bobber.HideExtras(f)
		f.mode = mode
	end
	-- With a controller, its fishing button where the game's Interact button was.
	local key = PromptKey()
	local atlas = key and ns.Controller.Atlas(key)
	if atlas then
		f.prompt:SetAtlas(atlas)
		local size = ns.Controller.GlyphPixels(30)
		f.prompt:SetSize(size, size)
		f.prompt:ClearAllPoints()
		f.prompt:SetPoint("BOTTOM", f, "CENTER", 0, 0.55 * SIZE)
		f.prompt:Show()
	else
		f.prompt:Hide()
	end
	-- The game's gear icon stays for "Gear icon" and "Beam and icon"; else it's faded out.
	FadeIcon(namePlate.UnitFrame, atlas ~= nil or (Style() ~= "icon" and Style() ~= "both"))
end

-- Every plate: the bobber's gets the beam while you fish, any other loses it.
function Bobber.Update()
	if not (C_NamePlate and C_NamePlate.GetNamePlates) then
		return
	end
	local want = (WantBeam() or PromptKey()) and ns.IsFishing and ns.IsFishing()
	if not want and not next(beams) and not next(faded) then
		return -- runs on every soft-target change: idle while there's nothing to show or undo
	end
	for _, namePlate in ipairs(C_NamePlate.GetNamePlates()) do
		local unit = namePlate.UnitFrame and namePlate.UnitFrame.unit
		if want and unit and not Secret(unit) and IsBobber(unit) then
			Attach(namePlate)
		elseif beams[namePlate] or (namePlate.UnitFrame and faded[namePlate.UnitFrame]) then
			Detach(namePlate)
		end
	end
	-- Plates gone since: their beams go too.
	for namePlate in pairs(beams) do
		if not namePlate:IsShown() then
			Detach(namePlate)
		end
	end
end

-- The line went out or came in.
function Bobber.OnFishingChanged()
	Bobber.Update()
	if ns.IsFishing and ns.IsFishing() then
		-- The plate can arrive a moment after the cast.
		C_Timer.After(0.3, Bobber.Update)
		C_Timer.After(1, Bobber.Update)
	end
end

if NamePlateDriverFrame then
	if NamePlateDriverFrame.OnNamePlateAdded then
		hooksecurefunc(NamePlateDriverFrame, "OnNamePlateAdded", function()
			Bobber.Update()
		end)
	end
	if NamePlateDriverFrame.OnSoftTargetUpdate then
		hooksecurefunc(NamePlateDriverFrame, "OnSoftTargetUpdate", function()
			Bobber.Update()
		end)
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:RegisterUnitEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
events:SetScript("OnEvent", function(_, event)
	if event == "NAME_PLATE_UNIT_REMOVED" then
		Bobber.Update()
	else
		-- After OneCast's own handler has set whether you're fishing.
		C_Timer.After(0, Bobber.OnFishingChanged)
	end
end)
