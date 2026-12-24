-- The items the tests use: IDs, names and bonuses as in Forever. Any other ID is a plain trade good.
-- class and subclass are the game's: weapon 2 (fishing pole 20), armour 4, trade goods 7 (fish 8).

local function Weapon(name, level) return { name = name, class = 2, subclass = 7, equip = "INVTYPE_WEAPON", quality = 1, price = 100, level = level } end
local function Pole(name, level, fishing)
	return { name = name, class = 2, subclass = 20, equip = "INVTYPE_2HWEAPON", quality = 1, price = 100, level = level,
		fishing = fishing, twoHand = true }
end
local function Fish(name, price, quality) return { name = name, class = 7, subclass = 8, equip = "", quality = quality or 1, price = price } end
local function Lure(name, spell, bonus, minutes)
	return { name = name, class = 0, subclass = 8, equip = "", quality = 1, price = 5, lure = { spell = spell, bonus = bonus, minutes = minutes } }
end

local ITEMS = {
	[25] = Weapon("Worn Shortsword", 2),
	[2129] = { name = "Large Round Shield", class = 4, subclass = 6, equip = "INVTYPE_SHIELD", quality = 1, price = 50, level = 5 },
	[6256] = Pole("Fishing Pole", 1),
	[6365] = Pole("Strong Fishing Pole", 10, 5),
	[19022] = Pole("Nat Pagle's Extreme Angler FC-5000", 50, 20),
	[7048] = { name = "Azure Silk Hood", class = 4, subclass = 1, equip = "INVTYPE_HEAD", quality = 2, price = 90, level = 29 },
	[19972] = { name = "Lucky Fishing Hat", class = 4, subclass = 1, equip = "INVTYPE_HEAD", quality = 3, price = 90, level = 35, fishing = 5 },
	[259846] = { name = "Wide-Brimmed Fishing Hat", class = 4, subclass = 1, equip = "INVTYPE_HEAD", quality = 2, price = 90, level = 20,
		lure = { spell = 1265220, bonus = 25, minutes = 10 } },

	[6529] = Lure("Shiny Bauble", 8087, 25, 10),
	[268880] = Lure("\"Secret\" Bait", 8087, 25, 10),
	[6530] = Lure("Nightcrawlers", 8088, 50, 10),
	[291005] = Lure("Camper's Lure", 1331725, 60, 5),
	[6532] = Lure("Bright Baubles", 8090, 75, 10),
	[6533] = Lure("Aquadynamic Fish Attractor", 8089, 100, 5),

	[6289] = Fish("Raw Longjaw Mud Snapper", 1),
	[6303] = Fish("Raw Slitherskin Mackerel", 1),
	[6358] = Fish("Oily Blackmouth", 4),
	[6359] = Fish("Firefin Snapper", 5),
	[13422] = Fish("Stonescale Eel", 30),
	[6643] = Fish("Bloated Smallfish", 5),
	[6456] = { name = "Acidic Slime", class = 15, subclass = 0, equip = "", quality = 0, price = 12 },
	[6307] = { name = "Message in a Bottle", class = 15, subclass = 0, equip = "", quality = 1, price = 0 },
	[6309] = { name = "17 Pound Catfish", class = 2, subclass = 14, equip = "INVTYPE_WEAPON", quality = 2, price = 500 },
}

-- By what they're for.
ITEMS.SWORD, ITEMS.SHIELD = 25, 2129
ITEMS.POLE, ITEMS.STRONG_POLE, ITEMS.BEST_POLE = 6256, 6365, 19022
ITEMS.HOOD, ITEMS.FISHING_HAT, ITEMS.LURE_HAT = 7048, 19972, 259846
ITEMS.BAUBLE, ITEMS.SECRET_BAIT, ITEMS.CRAWLERS, ITEMS.CAMP_LURE, ITEMS.BRIGHT, ITEMS.ATTRACTOR = 6529, 268880, 6530, 291005, 6532, 6533
ITEMS.SNAPPER, ITEMS.MACKEREL, ITEMS.BLACKMOUTH, ITEMS.FIREFIN, ITEMS.EEL = 6289, 6303, 6358, 6359, 13422
ITEMS.BLOATED, ITEMS.JUNK, ITEMS.RARE = 6643, 6456, 6309

return ITEMS
