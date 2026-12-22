-- OneCast gear: equip a fishing pole from your bags on the cast key, and put your
-- weapons back afterwards.
--
-- Equipping is plain item use (EquipItemByName), allowed out of combat, so it runs from
-- the cast button's PreClick: a press with no pole equipped equips the best pole in your
-- bags instead of casting, and the next press casts. The weapons that were in the main and
-- off hand are saved per character and put back after a stretch without casting, when
-- combat starts, or on demand (key binding, stats window button, /onecast gear).

local _, ns = ...
local L = ns.L -- translations (Locale.lua)

local Gear = {}
ns.Gear = Gear

local MAIN = INVSLOT_MAINHAND or 16
local OFF = INVSLOT_OFFHAND or 17
local EQUIP_PENDING = 3   -- seconds a press waits for the pole to arrive before casting
local RETRY_LOOT = 5      -- idle restore postponed while the loot window is open

local Equip = (C_Item and C_Item.EquipItemByName) or EquipItemByName

local charDB
local pendingUntil = 0
local pendingPole            -- item ID of the pole last asked for
-- Presses in a row where a pole didn't arrive. A slow server can miss once or twice, so only after
-- MAX_MISSES does that pole step aside, and only for another pole: with one, it keeps trying.
local poleMisses = {}
local MAX_MISSES = 3
local restoring = false
local restoreTimer
local restoreAttempt -- the latest swap asked for; gives up if the game never makes it
local SWAP_TIMEOUT = 10 -- seconds a swap back may take on a slow server

function Gear.IsPole(item)
	if not item then
		return false
	end
	local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(item)
	return classID == Enum.ItemClass.Weapon and subclassID == Enum.ItemWeaponSubclass.Fishingpole
end

local function MainHandIsPole()
	return Gear.IsPole(GetInventoryItemID("player", MAIN))
end

local function ItemLevel(link)
	local level = C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link)
	return level or 0
end

-- The bag's own link for the item a saved link names, matched by item ID: a saved link goes
-- stale (it carries the character's level), and the game may not find an item by a stale one.
local function BagLink(link)
	local id = link and C_Item.GetItemInfoInstant(link)
	if not id then
		return link
	end
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local here = C_Container.GetContainerItemLink(bag, slot)
			if here and C_Item.GetItemInfoInstant(here) == id then
				return here
			end
		end
	end
	return link
end

local function UnequipToBags(slot)
	for bag = 0, NUM_BAG_SLOTS or 4 do
		-- Only ordinary bags (family 0): a herb or soul bag can't hold the pole, and trying
		-- would leave it stuck on the cursor.
		local free, family = C_Container.GetContainerNumFreeSlots(bag)
		if free > 0 and (family or 0) == 0 then
			PickupInventoryItem(slot)
			if bag == 0 then
				PutItemInBackpack()
			else
				PutItemInBag(C_Container.ContainerIDToInventoryID(bag))
			end
			return true
		end
	end
	return false
end

-- The fishing outfit: armour with a Fishing bonus (a fishing hat, Nat Pagle's boots, gloves
-- with the Fishing enchant) goes on with the pole and comes off with it. One piece per slot,
-- the biggest bonus, only where it beats what's worn, or the piece you picked in the wardrobe
-- (a shirt, say: no shirt has a bonus, so it only changes when you pick one). Rings and
-- trinkets are left alone: they have two slots each. The bonus is read from the item's tooltip,
-- in the client's own language.
local OUTFIT_SLOTS = {
	INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_BODY = 4, INVTYPE_CHEST = 5,
	INVTYPE_ROBE = 5, INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9,
	INVTYPE_HAND = 10, INVTYPE_CLOAK = 15,
}

-- What a lasting Fishing enchant gives, by its ID in the item's link: Enchant Gloves - Fishing.
local FISHING_ENCHANTS = { [846] = 2 }

function Gear.KnownEnchant(link)
	return FISHING_ENCHANTS[tonumber(link and link:match("item:%d+:(%d+)"))] or 0
end

-- Every Fishing line on an item added up: its own bonus and a lasting enchant on it (the fishing
-- line's +5). Such a line names Fishing in the client's own language ("Angeln", "Pêche"...) with a
-- "+N" on it: "Equip: Increased Fishing +5", "Fishing +2", "+5 Angeln"; the "+" keeps out "Requires
-- Fishing (225)". A timed one is a lure, "Fishing Lure (+25 Fishing Skill) (10 min)": that's the
-- lure's, not the item's, so it's left out. With the item's `link`, an enchant OneCast knows by its ID
-- counts even where the tooltip words it another way.
local function FishingBonus(data, link)
	local fishing = (ns.GetFishingName and ns.GetFishingName() or "Fishing"):lower()
	local total = 0
	for _, line in ipairs(data and data.lines or {}) do
		local text = line.leftText
		if type(text) == "string" and not ns.Secret(text) then
			local lower = text:lower()
			if (lower:find(fishing, 1, true) or lower:find("fishing", 1, true)) and not text:match("%(%d+[^%d%)]+%)%s*$") then
				local n = text:match("%+%s*(%d+)")
				if n then
					total = total + tonumber(n)
				end
			end
		end
	end
	local known = Gear.KnownEnchant(link)
	if known > 0 then
		total = math.max(total, known + (Gear.ItemBonus(C_Item.GetItemInfoInstant(link)) or 0))
	end
	return total
end

-- The Fishing your equipped gear gives, and from what. Each item's own bonus (its tooltip by item
-- ID) is kept apart from a lasting enchant on it (the rest of what its worn tooltip says, such as
-- the fishing line's +5), because Forever's skill counts the enchants but not the items' own:
-- items, enchants, { { link, slot, bonus, enchant }, ... } in slot order. Kept until the gear
-- changes, since it's asked a lot.
local EQUIP_SLOTS = { 1, 2, 3, 15, 5, 4, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17 }
local equipped
function Gear.EquippedBonus()
	if equipped then
		return equipped.items, equipped.enchants, equipped.parts
	end
	local items, enchants, parts = 0, 0, {}
	local tips = C_TooltipInfo
	for _, slot in ipairs(EQUIP_SLOTS) do
		local link = GetInventoryItemLink("player", slot)
		if link and tips and tips.GetInventoryItem then
			local worn = FishingBonus(tips.GetInventoryItem("player", slot), link)
			if worn > 0 then
				local id = C_Item.GetItemInfoInstant(link)
				-- Not loaded yet (what's worn nearly always is): all of it counts as the item's.
				local own = math.min(worn, id and Gear.ItemBonus(id) or worn)
				items, enchants = items + own, enchants + (worn - own)
				parts[#parts + 1] = { link = link, slot = slot, bonus = own, enchant = worn - own }
			end
		end
	end
	equipped = { items = items, enchants = enchants, parts = parts }
	return items, enchants, parts
end

-- The wardrobe's slots, in the character sheet's order: left column, then right.
Gear.WARDROBE_SLOTS = {
	{ slot = 1, name = "Head" }, { slot = 2, name = "Neck" }, { slot = 3, name = "Shoulder" },
	{ slot = 15, name = "Back" }, { slot = 5, name = "Chest" }, { slot = 9, name = "Wrist" },
	{ slot = 10, name = "Hands" }, { slot = 6, name = "Waist" }, { slot = 7, name = "Legs" },
	{ slot = 8, name = "Feet" }, { slot = 4, name = "Shirt" },
}

-- A slot's name as shown: the character sheet's own word for it, in the game's language. The
-- English name is the key the wardrobe and the Gear tab go by.
local SLOT_GLOBAL = { Head = "HEADSLOT", Neck = "NECKSLOT", Shoulder = "SHOULDERSLOT", Back = "BACKSLOT",
	Chest = "CHESTSLOT", Wrist = "WRISTSLOT", Hands = "HANDSSLOT", Waist = "WAISTSLOT", Legs = "LEGSSLOT",
	Feet = "FEETSLOT", Shirt = "SHIRTSLOT" }
function Gear.SlotName(name)
	if name == "Pole" then
		return L["Pole"]
	elseif name == "Line" then
		return L["Line"]
	end
	return SLOT_GLOBAL[name] and _G[SLOT_GLOBAL[name]] or L[name]
end

-- Your choice for a slot, per character: an item ID, "keep" (what you're wearing stays) or
-- nil (automatic: the bag's biggest Fishing bonus, if it beats what you wear).
function Gear.Choice(invSlot)
	return charDB and charDB.outfit and charDB.outfit[invSlot]
end

function Gear.SetChoice(invSlot, choice)
	if not charDB then
		return
	end
	charDB.outfit = charDB.outfit or {}
	charDB.outfit[invSlot] = choice
end

-- Every item that could go in a slot: what you wear there and what's in your bags, with its
-- Fishing bonus. { link, id, bonus, worn }, the biggest bonus first.
function Gear.Candidates(invSlot)
	local list, seen = {}, {}
	local wornLink = GetInventoryItemLink("player", invSlot)
	if wornLink then
		local id = C_Item.GetItemInfoInstant(wornLink)
		local data = C_TooltipInfo and C_TooltipInfo.GetInventoryItem and C_TooltipInfo.GetInventoryItem("player", invSlot)
		list[#list + 1] = { link = wornLink, id = id, bonus = FishingBonus(data, wornLink), worn = true }
		seen[id] = true
	end
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local link = C_Container.GetContainerItemLink(bag, slot)
			local id, equipLoc, _
			if link then
				id, _, _, equipLoc = C_Item.GetItemInfoInstant(link)
			end
			if id and not seen[id] and OUTFIT_SLOTS[equipLoc] == invSlot then
				seen[id] = true
				local data = C_TooltipInfo and C_TooltipInfo.GetBagItem and C_TooltipInfo.GetBagItem(bag, slot)
				list[#list + 1] = { link = link, id = id, bonus = FishingBonus(data, link) }
			end
		end
	end
	table.sort(list, function(a, b)
		if a.bonus ~= b.bonus then
			return a.bonus > b.bonus
		end
		return (a.worn and 1 or 0) > (b.worn and 1 or 0)
	end)
	return list
end

-- Every fishing pole you could use: in your hand and in your bags, with its Fishing bonus.
function Gear.Poles()
	local list, seen = {}, {}
	local tips = C_TooltipInfo or {}
	local held = GetInventoryItemLink("player", MAIN)
	if held and Gear.IsPole(held) then
		local id = C_Item.GetItemInfoInstant(held)
		local data = tips.GetInventoryItem and tips.GetInventoryItem("player", MAIN)
		list[#list + 1] = { link = held, id = id, worn = true, bonus = FishingBonus(data) }
		seen[id] = true
	end
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local link = C_Container.GetContainerItemLink(bag, slot)
			local id = link and Gear.IsPole(link) and C_Item.GetItemInfoInstant(link)
			if id and not seen[id] then
				seen[id] = true
				local data = tips.GetBagItem and tips.GetBagItem(bag, slot)
				list[#list + 1] = { link = link, id = id, bonus = FishingBonus(data) }
			end
		end
	end
	return list
end

-- The pole to fish with, as Gear.Poles lists it, or nil: the one picked in the wardrobe, else the biggest
-- Fishing bonus, and between equals the one in your hand, the one used last, then the highest item
-- level. A pole that keeps not arriving gives way to another, but is still tried if it's the only one.
-- The cast key, the wardrobe's page and its button all go by this, so they never disagree.
function Gear.BestPole()
	local lastID = charDB and charDB.lastPole and C_Item.GetItemInfoInstant(charDB.lastPole)
	local best, bestScore
	for _, pole in ipairs(Gear.Poles()) do
		local score = (pole.bonus or 0) * 100000 + ItemLevel(pole.link)
			+ (pole.worn and 20000 or 0) + (lastID and pole.id == lastID and 10000 or 0)
		if charDB and pole.id == charDB.outfitPole then
			score = score + 1e9
		end
		if not pole.worn and (poleMisses[pole.id] or 0) >= MAX_MISSES then
			score = score - 1e12
		end
		if not best or score > bestScore then
			best, bestScore = pole, score
		end
	end
	return best
end

-- Whether combat stops gear changing now.
function Gear.Locked()
	return InCombatLockdown() and true or false
end

-- Any item's Fishing bonus, from the game's own tooltip for it: 0 if it has none, nil while
-- the game is still loading the item.
function Gear.ItemBonus(itemID)
	if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then
		return nil
	end
	if C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(itemID) then
		if C_Item.RequestLoadItemDataByID then
			C_Item.RequestLoadItemDataByID(itemID)
		end
		return nil
	end
	return FishingBonus(C_TooltipInfo.GetItemByID(itemID))
end

function Gear.FindOutfit()
	local picks = {} -- slot -> { link, bonus, gain (over what you wear there) }
	if not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then
		return picks
	end
	for _, info in ipairs(Gear.WARDROBE_SLOTS) do
		local invSlot = info.slot
		local choice = Gear.Choice(invSlot)
		if choice ~= "keep" then
			local candidates = Gear.Candidates(invSlot)
			local wornID = GetInventoryItemID("player", invSlot)
			local wornBonus = 0
			for _, c in ipairs(candidates) do
				if c.worn then
					wornBonus = c.bonus
				end
			end
			if type(choice) == "number" then
				-- Your pick, if it's in your bags and not already on.
				if wornID ~= choice then
					for _, c in ipairs(candidates) do
						if c.id == choice and not c.worn then
							picks[invSlot] = { link = c.link, bonus = c.bonus, gain = c.bonus - wornBonus }
						end
					end
				end
			elseif not (ns.Lure and ns.Lure.KeepsWorn and ns.Lure.KeepsWorn(wornID)) then
				-- Automatic: the biggest Fishing bonus, unless what you wear is the lure you fish with.
				local best = candidates[1]
				if best and not best.worn and best.bonus > 0 and best.bonus > wornBonus then
					picks[invSlot] = { link = best.link, bonus = best.bonus, gain = best.bonus - wornBonus }
				end
			end
		end
	end
	return picks
end

-- Put the outfit on, remembering what each slot had (false for nothing) to put back later.
local function WearOutfit(saved)
	if not ns.db.fishingOutfit then
		return
	end
	local picks = Gear.FindOutfit()
	local names = {}
	for invSlot, pick in pairs(picks) do
		saved.outfit = saved.outfit or {}
		if saved.outfit[invSlot] == nil then
			saved.outfit[invSlot] = GetInventoryItemLink("player", invSlot) or false
		end
		Equip(pick.link, invSlot)
		names[#names + 1] = pick.link
	end
	if #names > 0 then
		ns.Print(L["putting on your fishing gear: "] .. table.concat(names, ", ") .. ".")
	end
end

local function CancelRestoreTimer()
	if restoreTimer then
		restoreTimer:Cancel()
		restoreTimer = nil
	end
end

-- What's in your hands, kept to put back later, unless something already is.
local function SaveWeapons()
	if not charDB.savedWeapons then
		charDB.savedWeapons = {
			main = GetInventoryItemLink("player", MAIN),
			off = GetInventoryItemLink("player", OFF),
		}
	end
end

-- Called from the cast button's PreClick, out of combat. Returns true when this press
-- should not cast: a pole is being equipped instead.
function Gear.PreClick()
	if not ns.db.autoEquip or not charDB then
		return false
	end
	if GetTime() < pendingUntil then
		return not ns.HasFishingPole()
	end
	if pendingPole and not ns.HasFishingPole() then
		poleMisses[pendingPole] = (poleMisses[pendingPole] or 0) + 1
		if poleMisses[pendingPole] == MAX_MISSES then
			ns.Print(L["the game didn't put your fishing pole on after "] .. MAX_MISSES .. L[" tries. If you have another, OneCast will use that."])
		end
	end
	pendingPole = nil
	if ns.HasFishingPole() then
		return false
	end
	local best = Gear.BestPole()
	local pole = best and best.link
	if not pole then
		return false -- let the cast fail with the game's own "requires a fishing pole"
	end

	restoring = false
	CancelRestoreTimer()
	SaveWeapons()
	charDB.lastPole = pole
	Equip(pole, MAIN)
	WearOutfit(charDB.savedWeapons)
	pendingUntil = GetTime() + EQUIP_PENDING
	pendingPole = C_Item.GetItemInfoInstant(pole)
	ns.Print(L["equipping "] .. pole .. L[". Press again to cast."])
	return true
end

-- The wardrobe's "Wear it now": the pole (yours, or the best in your bags) and the outfit, out
-- of combat, without casting. Your weapons are saved and come back as after fishing.
function Gear.WearNow()
	if not charDB or InCombatLockdown() then
		ns.Print(L["you can't change gear in combat."])
		return false
	end
	restoring = false
	CancelRestoreTimer()
	SaveWeapons()
	local pole = Gear.BestPole()
	if pole and not pole.worn then
		charDB.lastPole = pole.link
		Equip(pole.link, MAIN)
	end
	local forced = ns.db.fishingOutfit
	ns.db.fishingOutfit = true -- the button wears the outfit even with the option off
	WearOutfit(charDB.savedWeapons)
	ns.db.fishingOutfit = forced
	return true
end

-- Whether `slot` holds the saved item. Compared by item ID: a saved link goes stale (it
-- carries the character's level), so comparing links could re-equip the same weapon forever.
local function Wearing(slot, link)
	return GetInventoryItemID("player", slot) == C_Item.GetItemInfoInstant(link)
end

-- Still in the bags? A weapon sold, banked or destroyed since can't be put back.
local function Owned(link)
	local count = C_Item.GetItemCount and C_Item.GetItemCount(link) or GetItemCount(link)
	return (count or 0) > 0
end

local RestoreStep

-- Each equipment change asks for the next step, and a swap changes up to two slots: one step
-- queued at a time, so the same weapon is never asked for twice at once ("Item is locked").
local stepQueued = false
local function QueueStep()
	if stepQueued then
		return
	end
	stepQueued = true
	C_Timer.After(0.2, function()
		stepQueued = false
		RestoreStep()
	end)
end

-- Ask for one swap. The game can refuse without a word (a weapon you can no longer use, say):
-- then no change ever lands, so after a few seconds stop, rather than staying mid-restore and
-- undoing the next weapon you equip yourself. The saved weapons are kept to try again.
local function Swap(link, slot)
	local attempt = {}
	restoreAttempt = attempt
	Equip(BagLink(link), slot)
	C_Timer.After(SWAP_TIMEOUT, function()
		if restoring and restoreAttempt == attempt and not InCombatLockdown() and not Wearing(slot, link) then
			restoring = false
			ns.Print(L["couldn't put "] .. link .. L[" back on. Equip it yourself, or try /onecast gear again."])
		end
	end)
end

-- One step of putting the saved weapons back; repeated as each swap lands.
RestoreStep = function()
	local saved = charDB.savedWeapons
	if not saved then
		restoring = false
		return
	end
	if InCombatLockdown() then
		return -- carried on from PLAYER_REGEN_ENABLED
	end
	for _, key in ipairs({ "main", "off" }) do
		if saved[key] and not Wearing(key == "main" and MAIN or OFF, saved[key]) and not Owned(saved[key]) then
			ns.Print(saved[key] .. L[" is no longer in your bags, so it can't be re-equipped."])
			saved[key] = nil
		end
	end
	if saved.main and not Wearing(MAIN, saved.main) then
		Swap(saved.main, MAIN)
		return
	end
	if not saved.main and MainHandIsPole() then
		if not UnequipToBags(MAIN) then
			ns.Print(L["no bag space to take off the fishing pole."])
			restoring = false
		end
		return
	end
	if saved.off and not Wearing(OFF, saved.off) then
		Swap(saved.off, OFF)
		return
	end
	-- Then the fishing outfit, a slot at a time: what was worn goes back on, or the slot is
	-- emptied if it was empty.
	for invSlot, link in pairs(saved.outfit or {}) do
		if link and not Wearing(invSlot, link) and Owned(link) then
			Swap(link, invSlot)
			return
		elseif link == false and GetInventoryItemID("player", invSlot) then
			saved.outfit[invSlot] = nil
			if UnequipToBags(invSlot) then
				return
			end
			-- It stays on, and no swap will land to carry on from here: on to the next slot now.
			ns.Print(L["no bag space to take off your fishing gear."])
		end
		saved.outfit[invSlot] = nil
	end
	charDB.savedWeapons = nil
	restoring = false
	ns.Print(L["weapons re-equipped."])
end

function Gear.Restore()
	CancelRestoreTimer()
	if not charDB or not charDB.savedWeapons then
		return false
	end
	restoring = true
	RestoreStep()
	return true
end

function Gear.HasSaved()
	return charDB and charDB.savedWeapons ~= nil
end

function Gear.OnCast()
	-- A cast means a pole is on, even one cast from the action bar rather than OneCast's key.
	pendingPole = nil
	CancelRestoreTimer()
end

-- After the line comes in, put weapons back if nothing is cast for a while.
function Gear.OnFishingStopped()
	CancelRestoreTimer()
	local delay = ns.db.restoreDelay or 0
	if delay <= 0 or not Gear.HasSaved() then
		return
	end
	local function Fire()
		restoreTimer = nil
		if LootFrame and LootFrame:IsShown() then
			restoreTimer = C_Timer.NewTimer(RETRY_LOOT, Fire)
			return
		end
		Gear.Restore()
	end
	restoreTimer = C_Timer.NewTimer(delay, Fire)
end

function Gear.OnCombatStart()
	if not ns.db.restoreOnCombat then
		-- Nothing else will put them back, and a line that was out never reports coming in.
		-- A timer that fires during the fight waits for it to end.
		if not restoreTimer then
			Gear.OnFishingStopped()
		end
		return
	end
	CancelRestoreTimer()
	if Gear.HasSaved() then
		-- Last moment before lockdown; anything left is finished when combat ends.
		restoring = true
		local saved = charDB.savedWeapons
		if saved.main and not Wearing(MAIN, saved.main) then
			Equip(BagLink(saved.main), MAIN)
		end
	end
end

-- Done fishing: weapons and your own gear back on, and the session so far summed up. The stats
-- window and mini bar stay open unless "Done fishing closes the stats window" is on. The session
-- itself carries on until it's reset. The stats' sword button, the mini bar's, a key binding, and
-- /onecast done.
function OneCast_DoneFishing()
	if Gear.HasSaved() then
		OneCast_RestoreWeapons()
	end
	local close = ns.db and ns.db.doneCloses or false
	if ns.Stats and ns.Stats.EndSession then
		ns.Stats.EndSession(close)
	end
	if ns.Mini then
		if close then
			ns.Mini.Hide()
		else
			ns.Mini.KeepOpen()
		end
	end
end

-- Global for the "Re-equip weapons" key binding.
function OneCast_RestoreWeapons()
	if InCombatLockdown() and Gear.HasSaved() then
		ns.Print(L["your weapons will go back on when combat ends."])
	end
	if not Gear.Restore() then
		ns.Print(L["no saved weapons to re-equip."])
	end
end

-- The gear's Fishing is worked out again when it changes: an item put on or taken off, an
-- enchant (the fishing line) going on. What you wear always has its data loaded.
local bonusWatch = CreateFrame("Frame")
bonusWatch:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
bonusWatch:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
bonusWatch:SetScript("OnEvent", function()
	equipped = nil
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, slot)
	if event == "PLAYER_LOGIN" then
		charDB = OneCastCharDB
	elseif event == "PLAYER_EQUIPMENT_CHANGED" then
		if MainHandIsPole() then
			-- It arrived: nothing is pending any more, whichever way the next cast is made.
			poleMisses[GetInventoryItemID("player", MAIN)] = nil
			pendingPole = nil
		end
		if not charDB or not charDB.savedWeapons then
			return
		end
		local saved = charDB.savedWeapons
		if restoring then
			QueueStep()
		elseif slot == MAIN and saved.main and Wearing(MAIN, saved.main) then
			-- A swap back that landed after OneCast stopped waiting for it: carry on with the rest.
			restoring = true
			QueueStep()
		elseif slot == MAIN and not MainHandIsPole() and GetTime() >= pendingUntil then
			-- The player changed weapons by hand; forget the saved ones.
			charDB.savedWeapons = nil
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if restoring then
			RestoreStep()
		end
	end
end)
