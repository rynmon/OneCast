-- OneCast's translations. Every player-facing string is looked up as L["English text"]; a phrase
-- with no translation in the language in use is its English self, so nothing can go missing.
-- With LoadSavedVariablesFirst in the TOC, OneCastDB is already loaded before the locale files
-- run, so only the language this session will use populates ns.LOCALES (none on English clients
-- using the default). While the files run, L gives English; UseLanguage switches to the target
-- language at ADDON_LOADED and retranslates load-time tables.

local _, ns = ...

-- Clients that read another language's phrases.
local SHARED = { esMX = "esES", enGB = "enUS" }

-- The languages this client can show: its letters come from the game's fonts, so a Latin-script
-- client can't draw Russian, Chinese or Korean (they'd come out blank), while those clients' fonts
-- also hold Latin letters.
local LATIN = { "enUS", "deDE", "frFR", "esES", "ptBR" }
local OWN_SCRIPT = { ruRU = true, zhCN = true, zhTW = "zhCN", koKR = true }
function ns.Languages()
	local list = {}
	for _, code in ipairs(LATIN) do
		list[#list + 1] = code
	end
	local client = GetLocale()
	local own = OWN_SCRIPT[client]
	if own then
		list[#list + 1] = own == true and client or own
	end
	return list
end

local function ResolveLocale(choice)
	-- Settings are shared by the account: Russian picked on a Russian client mustn't come out blank
	-- on an English one, so only a language this client can show is used.
	if choice and choice ~= "" then
		for _, code in ipairs(ns.Languages()) do
			if code == choice then
				return choice
			end
		end
	end
	return SHARED[GetLocale()] or GetLocale()
end

-- The language this session will load (nil-safe on a first install, before OneCastDB exists).
local wanted = ResolveLocale(type(OneCastDB) == "table" and OneCastDB.language or nil)
function ns.WantLocale(code)
	return code == wanted
end

ns.LOCALES = {}
ns.locale = "enUS" -- until ADDON_LOADED (UseLanguage)

ns.L = setmetatable({}, {
	__index = function(_, phrase)
		local phrases = ns.LOCALES[ns.locale]
		return phrases and phrases[phrase] or phrase
	end,
})

-- Tables of text built while the files run (tab names, option labels): their strings are English
-- then, and UseLanguage swaps each for the language in use. Only display tables go here, never
-- ones whose strings are keys: a string that's a phrase gets translated, wherever it sits.
local retranslate = {}
function ns.Retranslate(t)
	retranslate[#retranslate + 1] = t
	return t
end

-- Fields that are keys or names the code matches, never shown as they are: a theme called
-- "Ashenvale" mustn't turn a map's zone = "Ashenvale" into German.
local KEYS = { zone = true, faction = true, key = true, id = true, kind = true, cmd = true, name = true,
	buffName = true, blueprintName = true }

local function Swap(t, seen)
	if seen[t] then
		return
	end
	seen[t] = true
	for k, v in pairs(t) do
		if not KEYS[k] then
			if type(v) == "string" then
				local text = ns.L[v]
				if text ~= v then
					t[k] = text
				end
			elseif type(v) == "table" then
				Swap(v, seen)
			end
		end
	end
end

-- The language OneCast speaks: the setting's choice, or "" for the game's own. Once, at
-- ADDON_LOADED, before anything shows.
function ns.UseLanguage(choice)
	local resolved = ResolveLocale(choice)
	if resolved == "enUS" or ns.LOCALES[resolved] then
		ns.locale = resolved
	else
		ns.locale = SHARED[GetLocale()] or GetLocale()
	end
	if ns.locale ~= "enUS" then
		local seen = {}
		for _, t in ipairs(retranslate) do
			Swap(t, seen)
		end
	end
	retranslate = {}
	-- The other languages are done with (a new choice needs a reload): their memory goes back.
	for code in pairs(ns.LOCALES) do
		if code ~= ns.locale then
			ns.LOCALES[code] = nil
		end
	end
end

-- Each language's name, in that language.
ns.LANGUAGE_NAMES = {
	enUS = "English", deDE = "Deutsch", frFR = "Français", esES = "Español", ptBR = "Português",
	ruRU = "Русский", zhCN = "简体中文", koKR = "한국어",
}
