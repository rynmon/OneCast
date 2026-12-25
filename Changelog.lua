-- OneCast's changelog, shown in the What's new window (WhatsNew.lua), newest first.
-- Each release: { version, date, sections = { { heading, { { lead, text }, ... } }, ... } }.
-- A big release can lead with feature = { title, icon, open, text, points = { { lead, text } } }.
-- `title`, on a release, is what the window's list says it was about, when its main feature or first
-- change is too long or says too little: 24 letters at most.
-- `open`, on the feature or any change, is the page its link opens: a tab's key in Hub.lua
-- ("plan"), or a category of the options ("options:Fishing").
-- Add a new entry at the top for every release, with the same version as the TOC.

local _, ns = ...

ns.CHANGELOG = {
	{
		version = "1.4.2",
		date = "25 December 2026",
		title = "Better cast key setup",
		sections = {
			{ "Improved", {
				{ "Space without losing your jump.", "Choose a key you already use, like Space, and the setup has it fish only while your pole is on. With the pole off, it does its normal job." },
				{ "Clearer key setup.", "The setup now asks for one key, then when it should fish: all the time, or only while your pole is on. A line under it says what that key will do." },
				{ "Asked first in Options.", "Choose a cast key there that the game already uses, and OneCast asks before taking it.", open = "options:Fishing" },
			} },
			{ "Fixed", {
				{ "Clearing the cast key.", "Right-click it, in the setup or in Options, and it's cleared.", open = "options:Fishing" },
				{ "Keys get their old job back.", "Clear or change your cast key and the old one does what it did before. If Space lost its jump to an older version, clearing it brings the jump back." },
			} },
		},
	},
	{
		version = "1.4.1",
		date = "24 December 2026",
		title = "Easier data reports",
		sections = {
			{ "Improved", {
				{ "Shorter data reports.", "Your data report is now one short code to copy and paste. Pick Full report to read the same in words. It still holds no character name, realm or guild.", open = "feedback" },
				{ "Where your report helps most.", "The Feedback page lists zones you've fished that few players have reported on.", open = "feedback" },
				{ "Sharing again.", "The green dot now also comes back once you've 300 more catches to share, as each one makes the catch rates surer." },
				{ "A reminder you can put away.", "With plenty to share, the Session page says so in one line. Right-click it to put it away.", open = "session" },
				{ "Faster stats pages.", "Session, Spots and Records do much less work on each catch when you've a lot of fishing saved." },
				{ "Faster collection.", "The collection page redraws quicker, the more so the more fishing you've saved.", open = "collection" },
				{ "Lighter.", "OneCast takes less memory, keeping only the language you use, and does less as you log in." },
			} },
			{ "Fixed", {
				{ "\"Secret\" Bait.", "It could be recorded as a Shiny Bauble. It now goes by its own name." },
				{ "Finds left out of the report code.", "New lures, fishing foods and unrecognised messages are now in it, and so are the names of new zones in Russian, Chinese and Korean." },
			} },
		},
	},
	{
		version = "1.4.0",
		date = "22 December 2026",
		title = "New look, achievements",
		feature = {
			title = "Every page, redesigned",
			icon = "Interface\\Icons\\Trade_Fishing",
			open = "session",
			text = "The whole of OneCast has been gone over, page by page, down to the mini bar and the setup.",
			points = {
				{ "What matters comes first.", "The numbers you fish for are at the top of each page, and the details show when you point at something." },
				{ "See your gold.", "Your stats, the mini bar, the planner and the zones all show what an hour of fishing is worth." },
				{ "Honest numbers.", "A \"~\" marks an estimate, or a figure from too little fishing to go by." },
			},
		},
		sections = {
			{ "New", {
				{ "Fishing achievements.", "Goals from your first 100 catches to winning the Extravaganza. What you've already caught counts, on all your characters once each has logged in. A card tells you when you earn one.", open = "achievements" },
				{ "Fishing log.", "Your fishing, day by day: what you caught, where and for how long. It starts with this version. Find it on the tab beside achievements.", open = "log" },
				{ "What's biting now.", "Which of the fish that keep hours are in, like Nightfin Snapper and Stonescale Eel, for how long, and where. It also lists what bites where you are.", open = "biting" },
				{ "Biting alerts.", "Click a fish's bell on that page, and a card tells you when it starts biting and when it's at its best.", open = "biting" },
				{ "Winter Veil theme.", "A Christmas look for every window: red and evergreen, falling snow and twinkling lights. Pick it in Options > General.", open = "options:General" },
				{ "AM/PM times.", "Show every time as 6:00 PM rather than 18:00. Turn it on in Options > General.", open = "options:General" },
				{ "Start a character over.", "If you copied one character's saved settings to another, its catches came too and count twice. Type /onecast startover on the copy to clear them." },
			} },
			{ "Improved", {
				{ "Session, Spots and Records.", "Your lure and food count down as you fish, and the Fishing bar shows how far the next point is. Zones rank by gold an hour, and Records lists your past sessions and notable catches.", open = "session" },
				{ "Mini bar.", "Now with your session's gold and gold an hour, and timers for your lure, fishing food and camp buff. Point at it for the rest." },
				{ "Plan my session.", "Estimates follow the hour and the season. Each plan says where its numbers come from, how it compares with where you are, and what you've made there yourself.", open = "plan" },
				{ "Tackle box.", "See what a lure brings you, what one more should be worth where you are, and whether you need one there.", open = "tackle" },
				{ "Wardrobe and gear guide.", "Your next upgrade leads, then what you have and where to get the rest. What wouldn't help is folded away.", open = "wardrobe" },
				{ "Collection.", "Each fish has its own page, with your catches, its zones on a map, and its recipes. The Zones tab shows what's still to catch in each.", open = "collection" },
				{ "Fisherman's journey.", "Fishing and Cooking have a tab each: your next rank with what it needs ticked off, and where to go now.", open = "journey" },
				{ "Camp.", "See what a catch is worth with and without Uncommon or Rare Fishing, and what to do next for each craft.", open = "camp" },
				{ "Extravaganza.", "The page follows the contest: a checklist before, the race while it runs, your result after. It also shows where the schools appear.", open = "contest" },
				{ "Catch cards.", "They say what the catch is worth, and how often it's caught where you are." },
				{ "Tooltips.", "A pool leads with what a catch is worth beside open water, a fish says whether it's biting now, and the world map card lists what you've still to catch in the zone." },
				{ "Pool icon.", "Redrawn, with a plainer version for small sizes so it stays sharp." },
				{ "Options.", "Search every setting, see which ones you've changed, and put one back to its default. Lures are under Fishing now.", open = "options" },
				{ "Setup.", "Shorter steps, menus for the long lists, and a last page where you can click anything to change it. Run it again from Options > General.", open = "options:General" },
				{ "What's new and Feedback.", "Search every version's notes. Feedback goes in three steps: pick, check and copy.", open = "feedback" },
				{ "Tidier side tabs.", "Journey, achievements and the log share a tab, and so do What's new and Feedback: switch between them along the top. Most pages are the same width too, so the window jumps about less." },
			} },
			{ "Fixed", {
				{ "Nightfin Snapper and Sunscale Salmon's hours.", "OneCast said one bites only at night and the other only by day. Both bite in the morning and the evening too.", open = "biting" },
				{ "Your best pole.", "The cast key and the pole page could pick different poles. Both now take the one with the biggest Fishing bonus.", open = "wardrobe" },
				{ "Camp recipes you know.", "Fish Bowl and the others could say you hadn't learned them. Open your Cooking window once, and Camp knows.", open = "camp" },
				{ "Extravaganza checklist.", "With no lures left in your bags, the one already on your pole was marked as a problem. Now it isn't.", open = "contest" },
				{ "Lakes and towns in the mini bar.", "Where the water has a level of its own, the mini bar now goes by that, as the stats do." },
				{ "Clean view.", "It hid Plan my session along with the game's interface. The page now stays on screen.", open = "plan" },
				{ "Fishing enchant on gloves.", "The gear guide never noticed you had it, and called it PTR Only. It now shows as on your gloves. Thanks to user_oggcth84cca6yh1b for reporting it!", open = "wardrobe" },
				{ "Gear guide.", "An item your game doesn't know could make the page redraw itself all the time it was open.", open = "wardrobe" },
				{ "Links to the collection.", "With a search still typed there, clicking a zone or an achievement could show no fish. The link now clears it.", open = "collection" },
				{ "Theme emblems.", "Each theme's emblem was hidden behind the window's border. It shows in the title bar again." },
				{ "Pop-out catch window.", "Names and prices that load late now show there without waiting for your next catch." },
				{ "Skill-up card.", "Its bar stayed almost empty, however close you were to your cap. It now shows how far along you are." },
				{ "Data report.", "A Hearthstone or a potion could be listed as a new fishing food. Those are gone from it.", open = "feedback" },
				{ "Translations.", "Odds such as \"1 in 2,000\" and a few other words were still in English, and two pool names in French had a stray backslash." },
			} },
		},
	},
	{
		version = "1.3.0",
		date = "20 December 2026",
		feature = {
			title = "Plan my session",
			icon = "Interface\\Icons\\INV_Misc_Map_01",
			open = "plan",
			text = "Pick what you want, and OneCast lists where to fish for it, best zone first.",
			points = {
				{ "Choose a goal.", "Money, Cooking skill, Fishing skill, new catches or trunk pools. Each zone shows what an hour should bring, and the lure or food you'd need." },
				{ "Follow a pool route.", "A loop past every place a zone's pools can appear, on your world map, with a waypoint that moves on as you go. Pass only the pools you want, or take the short loop round Booty Bay." },
				{ "Pools or open water?", "For money, each zone shows which should pay more. Pools are an estimate from Classic's odds." },
			},
		},
		sections = {
			{ "New", {
				{ "Cook your catch.", "A new Cooking row in your stats says about how many skill-ups the fish in your bags would give. Click it for what to cook and which fish to catch next.", open = "session" },
				{ "Cook next key.", "With your Cooking window open, each press cooks the next fish on that list. Set the key in the game's key bindings." },
				{ "Cooking ranks.", "See where to learn each Cooking rank, what it needs and the fish recipes that get you there.", open = "journey" },
				{ "Pool catches counted apart.", "Your stats compare what you catch from pools with open water, and the gold an hour from each. Point at a pool before you cast, so OneCast knows it's one.", open = "session" },
				{ "What the water's worth.", "A pool's tooltip shows what a catch there is worth, and the world map shows a zone's gold an hour." },
				{ "Old price reminder.", "With Auctionator, OneCast shows when you last scanned, and reminds you at the auction house after three days. You can turn the reminder off.", open = "options:Loot and selling" },
				{ "Suggest a better translation.", "If OneCast isn't in English for you, the Feedback page has a form for wording that could be better.", open = "feedback" },
			} },
			{ "Changed", {
				{ "Records use auction prices.", "With a price addon, your best gold an hour now uses auction prices, and each finished session keeps what it was worth that day. Sessions from before this update show vendor prices only." },
				{ "Controller buttons as pictures.", "The options show your controller's own symbols instead of names like A / Cross.", open = "options:Controller" },
				{ "Fuller translations.", "Many buttons, tooltips and messages that were still in English are now in your language." },
				{ "An easier What's new page.", "It leads with the main feature, links changes to the page they're on, and marks the versions you haven't read." },
				{ "Licence.", "OneCast is now under the GNU General Public License, version 3, to match the Classic databases some of its figures come from." },
			} },
			{ "Fixed", {
				{ "Fishing Extravaganza.", "No more error when a character nearby yells." },
				{ "Item names.", "Items you hadn't come across yet could show as \"item 12345\". Their names now load by themselves." },
				{ "Buffs in a fight.", "Getting into combat could make OneCast say your fishing food or camp buff had run out when it hadn't." },
				{ "Two new fish at once.", "Both New catch cards showed the same collection count. Each now shows its own." },
				{ "Nat Pagle's quest.", "Fisherman's journey now says it needs level 35 as well as 225 Fishing.", open = "journey" },
			} },
		},
	},
	{
		version = "1.2.9",
		date = "9 December 2026",
		sections = {
			{ "Fixed", {
				{ "Casting on X.", "With X / Square as your controller's fishing button, it now opens mailboxes and chests and talks to NPCs in front of you instead of casting. Thanks to user_elgzep50myg5bssc for reporting it!" },
			} },
		},
	},
	{
		version = "1.2.8",
		date = "2 December 2026",
		sections = {
			{ "New", {
				{ "Five new bobber markers.", "Mark your bobber has new looks under Options > While fishing > Marker: a Halo turning round your bobber, Ripples spreading over the water, Orbiting lights, Sparkles, and a Beacon hovering above it. All in your Beam colour." },
			} },
			{ "Changed", {
				{ "New lures and foods in your data report.", "If you use a lure or eat a fishing food OneCast doesn't know yet, your data report (Feedback page) now lists it with its Fishing bonus, so it can be added for everyone." },
				{ "A livelier bobber beam.", "Mark your bobber's light now rises out of the water as your bobber lands, with a ring closing in on it, and two strands of light wind up the column. A dark veil under the light keeps it clear on bright water, snow or sand, and everything moves more smoothly." },
			} },
			{ "Fixed", {
				{ "Bobber beam with Reduce motion.", "With Reduce motion on, Mark your bobber's glow and light beam never appeared. They now show at once and hold still. Thanks to the player who reported it on CurseForge, with the cause!" },
			} },
		},
	},
	{
		version = "1.2.7",
		date = "29 November 2026",
		sections = {
			{ "New", {
				{ "A proper setup.", "The first time you install OneCast, a short setup walks you through it: what OneCast does, your cast key, a controller's buttons, the fishing settings most people change, and a theme. Run it again any time from Options > General, or with /onecast setup." },
				{ "Forever Profiteer prices.", "If you use Forever Profiteer, your stats can now show what your catch is worth at auction using its prices. Choose it in Options > Fishing > Auction prices from, or leave that on Automatic." },
				{ "New catch card.", "Catch something none of your characters has caught before and a card drops in at the top of the screen: what it is, how rare it is, and how far your collection has come. Click it to open its page, or Shift-click it to link the catch in chat. Under Options > Alerts > Show new catches as, choose the card, the raid warning or nothing." },
				{ "Alerts as cards.", "Rare and wanted catch alerts now show as a card, with the catch's icon, where you've placed your cards. Prefer the raid warning's big text? Choose Raid warning under Options > Alerts > Show catch alerts as." },
				{ "A better skill-up.", "Skill-ups now show as a card: your new rank on a bar, about how many catches the next point takes, and when a rank is full, that it's time to learn the next one. Click it for your ranks. Prefer the old rising \"+1 Fishing\"? Choose Classic under Options > Alerts > Skill-up pop-up style." },
				{ "Place your alerts.", "Options > Alerts > Move dims the screen under a grid and lets you drag the cards and the skill-up pop-up where you want them. They snap to the grid and the middle of the screen; hold Shift to place them freely." },
				{ "Reset a page.", "A Reset page button at the foot of the options puts every setting on the page you're looking at back to its default, after asking. Your cast key and the key while your pole is on stay as they are." },
			} },
			{ "Changed", {
				{ "Tidier options.", "Alerts are now in sections (rare and wanted catches, new for your collection, skill-ups, sound and placement), with buttons to preview each. The stats window's settings are split into opening, closing and the window, and selling has a section of its own." },
				{ "Which addon priced it.", "With more than one price addon installed, a fish's price each now says which one the auction price came from, instead of just AH." },
				{ "Pole key and cast key.", "Choosing your cast key as the key while your pole is on now tells you it's not needed, and making your pole key the cast key clears it, since the cast key does it all the time." },
			} },
		},
	},
	{
		version = "1.2.6",
		date = "27 November 2026",
		title = "Borrowed fishing key",
		sections = {
			{ "New", {
				{ "A fishing key that's only borrowed.", "An optional key that casts and reels only while your pole is on. Pick any key you already use: when you put your weapons back on or get into a fight, it goes back to its usual job. Choose Space, for example, and it fishes with your pole on and jumps the rest of the time. Find it in Options > Fishing, under your cast key. Thanks to Amenitra for the idea!" },
			} },
		},
	},
	{
		version = "1.2.5",
		date = "27 November 2026",
		title = "Luremaster in Journey",
		sections = {
			{ "New", {
				{ "Luremaster in your journey.", "The Fisherman's journey has a Luremaster card under the ranks: whether you've learned it in the Legacy system's Professions tree, your rank and chance, and how many extra fish it's given you." },
			} },
			{ "Changed", {
				{ "Clearer name.", "Open clams with the cast key is now Cast key opens containers, since it opens crates and bloated fish too. It's the same setting, and /onecast openclams still turns it on and off." },
				{ "Full bags, explained.", "With your bags full, Cast key opens containers can't open a clam or crate, so it casts instead. It now tells you so once in chat, until you make room. It follows Warn when your bags are full." },
				{ "Options pages scroll.", "A category with more settings than the window holds scrolls, with the mouse wheel or a bar at its side, and a setting chosen with a controller scrolls into view. Nothing needs it yet, so nothing looks different for now." },
			} },
		},
	},
	{
		version = "1.2.4",
		date = "26 November 2026",
		title = "Controller auto loot",
		sections = {
			{ "Fixed", {
				{ "Auto loot on a controller.", "In the gamepad interface, a catch opened a loot window even with auto loot on. OneCast now takes the catch for you whenever auto loot is on, whether the game's setting or Auto loot while fishing." },
			} },
		},
	},
	{
		version = "1.2.3",
		date = "26 November 2026",
		title = "Clams with the cast key",
		sections = {
			{ "Reported by user_8699sa1cm7z8eqgy", {
				{ "Open clams with the cast key.", "A new option (Options, Fishing, Loot and bags) opens a clam, bloated fish or unlocked crate you fished up with your next press of the cast key, before it casts again. It leaves them alone while your bags are full or a loot window is open, so it never stops you fishing." },
			} },
			{ "Improved", {
				{ "Tidier options.", "A few settings moved to where you'd look for them: Lock the window is with the other window settings in Stats and sessions, Fade stats while fishing is under While fishing, Ticks on what you've caught is under General's Look, and Alerts are split into alerts and reminders." },
			} },
			{ "Fixed", {
				{ "Pools in other languages.", "The Remember fishing pools setting no longer says it works with English pool names only: it works in every language except Portuguese and Italian." },
			} },
		},
	},
	{
		version = "1.2.2",
		date = "25 November 2026",
		title = "Stats when you cast",
		sections = {
			{ "Reported by Wiggles Lightblossom", {
				{ "Open stats when you cast.", "The stats window (or the mini bar) now opens on every cast. Closing it only hides it until your next cast, instead of keeping it shut until you took a 2-minute break from fishing." },
			} },
			{ "The fishing atlas", {
				{ "More from your reports.", "The Barrens joins the atlas, confirmed at 100, Mulgore has a second report, and the Bloated Glossy Mightfish shows Tanaris, where players' reports caught it. Thank you for sending them!" },
			} },
		},
	},
	{
		version = "1.2.1",
		date = "24 November 2026",
		sections = {
			{ "Fixed", {
				{ "Characters listed twice.", "Item tooltips no longer list a character twice or count its catches twice; characters are now told apart by the game's own ID." },
			} },
			{ "Improved", {
				{ "Full names.", "Characters now show with their surnames, like Platinum Andy, in tooltips and the collection, once each has logged in." },
				{ "Cook or sell everywhere.", "The cooked against raw line now shows in a fish's tooltip anywhere, from your bags to the auction house." },
			} },
		},
	},
	{
		version = "1.2.0",
		date = "23 November 2026",
		sections = {
			{ "New", {
				{ "The fishing atlas.", "Zone tooltips say what players' data reports found in Forever, and Forever's own levels replace Classic's where reports show they differ." },
				{ "Report code.", "Data reports end with a one-line code that survives a CurseForge comment, so that line alone is enough to share." },
				{ "Cook or sell.", "Each catch shows what it's worth cooked against raw, and your session's worth says what cooking would add." },
				{ "Translations.", "OneCast now speaks German, French, Spanish, Portuguese, Russian, Chinese and Korean, following your game's language or the one you pick in the options." },
			} },
			{ "Reported by duerrewildstar", {
				{ "Conjured lures first.", "A new tackle box option puts your Camper's Lure or \"Secret\" Bait on before your chosen lure, so the lures you bought last longer." },
			} },
			{ "Thank you", {
				{ "Your reports.", "The atlas starts from your reports, thank you: elxtrick, scootaroo, JHernPh, tamorok44, darkkostorm, user_vlqzwhsmfy7zfn3u and user_f9l821d0lwaxvvsd." },
			} },
		},
	},
	{
		version = "1.1.1",
		date = "23 November 2026",
		sections = {
			{ "Fixed", {
				{ "Tackle box in combat.", "Opening, closing or switching away from the tackle box during a fight no longer fails with an error." },
			} },
		},
	},
	{
		version = "1.1.0",
		date = "23 November 2026",
		sections = {
			{ "New", {
				{ "Hat lure.", "The Wide-Brimmed Fishing Hat's free +25 lure is in the tackle box, and Best I can use takes it while you wear the hat, which your fishing outfit now leaves on." },
				{ "Shiny Silver Coin.", "Its +30 Fishing shows in your skill breakdown, and no longer hides your gear's bonus." },
			} },
			{ "Reported by duerrewildstar", {
				{ "Camper's Lure.", "The Fishing Rack's lure is now in the tackle box: +60 Fishing for 5 minutes, from Fishing 50." },
			} },
		},
	},
	{
		version = "1.0.9",
		date = "23 November 2026",
		sections = {
			{ "Fixed", {
				{ "Feedback setup.", "The setup added to a bug report shows your real Fishing cap again, not \"/0\". Thanks to Testuserplsignore!" },
				{ "Zones page.", "Its note no longer runs into the page number, and says gear and food count towards your skill too." },
			} },
		},
	},
	{
		version = "1.0.8",
		date = "23 November 2026",
		sections = {
			{ "New", {
				{ "Skill breakdown.", "Hover the Fishing bar to see what makes up your skill: each piece of gear, your fishing line, lure and food, and the total." },
				{ "The Drowned City.", "Forever's new zone joins the book's Zones view, waiting for your catches to tell its fishing level." },
			} },
			{ "Changed", {
				{ "Camp buff rewards.", "Ore, herbs, hides and other extras from Rare Fishing no longer show as new finds in your data report." },
				{ "Bloated Oily Blackmouth.", "The collection now knows it's caught in Stranglethorn Vale, so its page shows where to find it." },
			} },
			{ "Fixed", {
				{ "Fishing gear.", "The game leaves equipped fishing gear out of your skill, so OneCast now adds it, without counting the fishing line twice. Thanks to elxtrick and Testuserplsignore!" },
				{ "Fishing line.", "Once it's on your pole, the Gear guide shows it as yours and the wardrobe counts it." },
				{ "Pole bonus.", "With a lure on, your pole no longer shows the lure's +25 as its own bonus, so the best pole is picked." },
				{ "Skill cap.", "When the game gives no cap, your skill shows against your rank's cap instead of \"198/0\"." },
				{ "Smaller fixes.", "The With gear row and data report now count food too, and the race's pace no longer breaks in its last second." },
			} },
			{ "Reported by scootaroo", {
				{ "Elwynn Forest.", "Your catches confirm its fishing level of 25 holds in Forever too." },
			} },
		},
	},
	{
		version = "1.0.7",
		date = "22 November 2026",
		sections = {
			{ "New", {
				{ "Extravaganza page.", "Countdown, race, checklist, prizes and your records in one place." },
				{ "The race.", "Your Tastyfish pace, and whether 40 comes in time." },
				{ "Get ready.", "An hour before, chat says what you're missing." },
				{ "Best spots.", "Where Tastyfish bite best for you." },
				{ "Results.", "A summary when it ends; best haul, fastest 40 and wins." },
				{ "Wins spotted.", "Handing in stops the alerts and is kept as a win." },
				{ "Catch window.", "Pop your session's catch out into a small window." },
				{ "Bigger list.", "Click the list's header to fold the summary away." },
			} },
			{ "Changed", {
				{ "Feedback tab.", "Report a bug, suggest an idea or share your data report." },
				{ "A cleaner look.", "Every page now matches the stats window." },
				{ "Themes are back.", "33 window themes, 19 of them new, in Options → Look." },
				{ "250 winners.", "The Extravaganza's prize count is now Forever's 250." },
			} },
			{ "Fixed", {
				{ "Blue squares.", "Gold buttons no longer show a stray blue square." },
				{ "Trunk names.", "The report names containers the game hasn't loaded. Thanks to darkkostorm!" },
			} },
			{ "Reported by elxtrick", {
				{ "Darkshore.", "Its level of 75 holds in Forever." },
			} },
			{ "Reported by user_vlqzwhsmfy7zfn3u", {
				{ "Bait and Tackle.", "Taught by Fishing trainers, from skill 6." },
			} },
			{ "Reported by user_f9l821d0lwaxvvsd", {
				{ "Zephras Isle.", "Its 25 confirmed; its trainers teach Journeyman." },
			} },
			{ "Reported by JHernPh", {
				{ "Dun Morogh.", "Its 25 confirmed, and Journeyman from its trainer." },
			} },
			{ "Reported by tamorok44", {
				{ "Zephras Isle.", "Confirmed again, from a German client." },
			} },
			{ "Reported by darkkostorm", {
				{ "Redridge Mountains.", "Its level of 150 holds in Forever." },
			} },
		},
	},
	{
		version = "1.0.6",
		date = "21 November 2026",
		sections = {
			{ "New", {
				{ "Luremaster.", "Counts the extra fish from the Legacy tree talent, and warns when your lure runs out." },
				{ "Sort your catch.", "By count, value, latest or name. Opened trunks are worth their contents." },
				{ "Row shading.", "Alternating row backgrounds, Strong by default (Options, Accessibility)." },
			} },
			{ "Changed", {
				{ "A new look.", "Every page redesigned to match, with no parchment outside the collection." },
				{ "Camp page.", "Camp is its own page now, not a tab of the collection." },
				{ "Larger text.", "Scales the whole window, so nothing gets squeezed." },
				{ "Taller window.", "Three more catches show before you scroll." },
				{ "Options.", "Stats and alerts is split into Stats and sessions, and Alerts." },
				{ "Scroll bars.", "Drag them, or click the track to jump." },
			} },
			{ "Fixed", {
				{ "Gear names.", "Gear you've never owned showed as ... in the Gear guide." },
				{ "Cut-off text.", "Long zone and item names are shown in full." },
			} },
			{ "Reported by elegant_curran1390022", {
				{ "Fishing food.", "Shows your Well Fed bonus, eats the best food you have, and reminds you when it wears off." },
			} },
			{ "Reported by festivejelly", {
				{ "Automatic sessions.", "Start a new session after a break, at login, each day, or on Done fishing." },
			} },
		},
	},
	{
		version = "1.0.5",
		date = "20 November 2026",
		title = "Hide the interface",
		sections = {
			{ "Reported by TionTales", {
				{ "Hide the interface while fishing.", "The game's interface fades while your line is out. Off by default." },
			} },
			{ "Reported by lunnati", {
				{ "Bobber marker options.", "Marker style, height and a custom beam colour are back. Set them again once." },
			} },
		},
	},
	{
		version = "1.0.4",
		date = "18 November 2026",
		sections = {
			{ "Fixed", {
				{ "World map card.", "No more repeated errors on continent and world maps." },
			} },
		},
	},
	{
		version = "1.0.3",
		date = "18 November 2026",
		sections = {
			{ "Fixed", {
				{ "Volume message.", "Said once a login instead of on every cast. Thanks to duerrewildstar!" },
			} },
		},
	},
	{
		version = "1.0.2",
		date = "17 November 2026",
		sections = {
			{ "Reported by brisi73", {
				{ "World map card.", "Drag it anywhere, Ctrl + wheel to size it, right-click to reset." },
			} },
		},
	},
	{
		version = "1.0.1",
		date = "17 November 2026",
		title = "Stats with your pole",
		sections = {
			{ "New", {
				{ "Open stats with your pole.", "Optional: the stats open whenever you equip a pole." },
				{ "Fishing 300.", "At the cap, the Session tab shows your total skill and what's left to catch." },
				{ "Auction price source.", "Pick Auctionator, TSM or Naowh Forever, or leave it on Automatic." },
			} },
			{ "Changed", {
				{ "Pool tooltips.", "Odds add up properly, and name the trunk and rum each pool gives." },
				{ "Auction worth.", "Items without an auction price count at the vendor's price." },
				{ "Extravaganza fish.", "Keefer's Angelfish, Dezian Queenfish and Speckled Tastyfish confirmed in Forever." },
			} },
			{ "Fixed", {
				{ "Rums.", "Loot after drinking a rum is no longer filed under it." },
				{ "Fishing 300.", "No more advice to train higher at the cap." },
				{ "Dalaran.", "Catches in Dalaran count as City of Dalaran." },
			} },
			{ "Reported by Cyndaria", {
				{ "City of Dalaran needs 225.", "" },
				{ "Missed casts.", "Casts that miss the water no longer count." },
			} },
			{ "Reported by OhhMyGeek", {
				{ "Deviate Scale.", "Added as a Wailing Caverns catch. Stranglethorn's 225 confirmed." },
			} },
			{ "Reported by mooshroomdragon", {
				{ "Deviate Scale in The Barrens.", "Stormwind City's 75 confirmed again." },
			} },
			{ "Reported by jfenn30000", {
				{ "Quest items.", "No longer show as new in the data report." },
			} },
			{ "Reported by more of you", {
				{ "Thank you.", "Tide, SivvyGG, BreadGar, clank0819, user_ylmtyqo58jc23fsc, user_3esotn7e32yjuggw67334 and user_grzw4jp0w7586q7x." },
			} },
		},
	},
	{
		version = "1.0.0",
		date = "16 November 2026",
		sections = {
			{ "New", {
				{ "Choose your cast key.", "A welcome window asks for it. /onecast setup brings it back." },
				{ "Controller support.", "Cast, reel and navigate OneCast with a gamepad, with button icons and rumble." },
				{ "Done fishing.", "Puts your gear back and sums up the session. Thanks to DashiDoshi!" },
				{ "Shirt slot.", "In the fishing wardrobe. Thanks to clank0819!" },
				{ "What was inside.", "Opened trunks and clams count towards your catch." },
				{ "Catch worth.", "Each catch's value, getaways and fish per hour against your best." },
				{ "Fast loot.", "Takes your catch the moment the loot window opens. Off by default." },
				{ "Search.", "Catches, zones, pools, recipes, gear, ranks and settings in one search." },
				{ "Gear guide.", "Every fishing pole and piece of gear, with waypoints to get them." },
				{ "Zones ladder.", "Every zone by Fishing level, with your skill marked on it." },
				{ "Recipe sellers.", "Who sells each fish recipe, with a waypoint to the nearest." },
				{ "Camp, rebuilt.", "Reagents against your bags, blueprint drops and your current buff." },
				{ "Extravaganza prizes.", "What each contest fish and coin trades for." },
				{ "Accessibility.", "Larger text, bigger controller buttons, ticks off, reduced motion." },
				{ "Window settings.", "Choose whether Done fishing and Escape close OneCast." },
			} },
			{ "Changed", {
				{ "Forever's look.", "Follows the game's own interface. Themes removed." },
				{ "Sessions.", "Last until you press Reset." },
				{ "Escape.", "Left to the game unless you turn it on." },
				{ "Wanted list.", "Wanted fish and catch goals are one list." },
				{ "Data report.", "Redesigned in two columns, with no chat messages." },
				{ "Pools on the map.", "Shown with the game's fishing-hole icon." },
				{ "Data checked.", "Against Forever's game data. Outland pools removed." },
				{ "Removed.", "The Catch next row, and uncaught fish in the session list." },
			} },
			{ "Fixed", {
				{ "Closing in combat.", "No more Interface action failed errors." },
				{ "Sound.", "Your volumes come back when your weapons go back on." },
				{ "Game options.", "No more blocked-action errors. Thanks to BreadGar!" },
				{ "Larger text.", "Pages fit." },
				{ "Journey zones.", "Long zone lists no longer run off the card." },
				{ "Mini bar.", "Comes back after a break, and closes with mini mode." },
				{ "Wardrobe total.", "No arrow when you're already wearing the outfit." },
			} },
			{ "Reported by Cyndaria", {
				{ "Desolace needs 225, Stonetalon Mountains 150.", "" },
			} },
		},
	},
	{
		version = "0.9.1a",
		date = "14 November 2026",
		sections = {
			{ "New", {
				{ "Auto loot while fishing.", "On with your pole, off without it. Thanks to JesterClown!" },
			} },
		},
	},
	{
		version = "0.9.0",
		date = "13 November 2026",
		sections = {
			{ "New", {
				{ "Bobber light beam.", "A glowing beam marks your bobber, in a colour you choose." },
				{ "Theme scenery.", "Each theme gets its own scenery, particles and water." },
				{ "Mini mode.", "A small bar in place of the stats while you fish." },
				{ "Skill-ups.", "+1 Fishing on screen, and a Catch next suggestion." },
				{ "Extravaganza help.", "Tastyfish count, time left, and a waypoint to Riggle at 40." },
				{ "Hide tabs.", "Right-click a side tab to hide it." },
				{ "Catch goals.", "Set a target for any catch and track it." },
				{ "Pool tooltips.", "What each pool gives, and what you haven't caught." },
				{ "Fisherman's journey.", "The four Fishing ranks: where to learn them and where to fish." },
				{ "Fishing wardrobe.", "Pick the gear you fish in. It goes on with your pole." },
				{ "Session history.", "Past sessions under All-time records." },
				{ "In reach and junk.", "A filter for reachable fish, a world map strip, and junk selling." },
				{ "New Options page.", "One category at a time, with details on hover." },
				{ "Naowh Forever prices.", "Supported alongside Auctionator and TSM. Thanks to Zycko!" },
				{ "More treasure.", "Three trunks and the Rockhide Strongfish." },
			} },
			{ "Changed", {
				{ "Turn things off.", "Every feature that shows or says something has a setting." },
				{ "Plainer words.", "Zone status says what it means." },
				{ "Data report.", "Flags new items, Blueprint drops and journey finds." },
				{ "Every language.", "Pools, gear bonuses and fishing messages work in all clients." },
				{ "What's new.", "Easier to read, with your version marked." },
			} },
			{ "Fixed", {
				{ "Remembering pools.", "Every pool you hover is marked." },
				{ "Item menu.", "Solid, and wide enough for its text." },
				{ "Speed.", "Faster tooltips and collection." },
			} },
			{ "Reported by DevanHyrax", {
				{ "Fishing Hut Blueprint.", "Reported from Jammal'an the Prophet." },
			} },
			{ "Reported by Roezz", {
				{ "Mithril Bound Trunk.", "Added, with three more missing catches." },
			} },
			{ "Reported by user_hzctcyub5il0ubj3", {
				{ "Zephras Isle needs 25.", "" },
			} },
			{ "Reported by user_wwbl1xmh9xl6rbb7", {
				{ "City of Dalaran.", "Added to the Zones tab." },
			} },
		},
	},
	{
		version = "0.8.2",
		date = "13 November 2026",
		sections = {
			{ "New", {
				{ "Treasure tab.", "Rings, rums, bottles, trunks and chests. Thanks to DevanHyrax!" },
				{ "Roomier fish pages.", "Every zone in two columns, and a bigger map." },
				{ "Catch menu.", "Right-click any catch for everything you can do with it." },
				{ "Wowhead links.", "Right-click anything in the collection for its Wowhead page." },
				{ "Rarity.", "Every catch's odds, from Common to Very rare." },
				{ "Item tooltips.", "Show rarity and which characters caught it." },
			} },
			{ "Fixed", {
				{ "Newer game APIs.", "Lures, recipes, alerts and links use current functions." },
				{ "Data report.", "Fewer false \"level may be lower\" findings." },
			} },
			{ "Reported by user_6zyawui5bf5c0btl", {
				{ "Stormwind City confirmed at 75.", "" },
			} },
		},
	},
	{
		version = "0.8.1",
		date = "12 November 2026",
		sections = {
			{ "New", {
				{ "More fish locations.", "36 fish gained zones from Wowhead's Forever data." },
			} },
			{ "Fixed", {
				{ "Data report.", "Older catches show, and fewer stray messages." },
				{ "Resizing.", "Closing mid-resize stops it." },
			} },
			{ "Reported by bertas88", {
				{ "The Barrens needs 100.", "" },
			} },
			{ "Reported by user_h2k2opfztmgqkcf2", {
				{ "The Barrens confirmed at 100.", "" },
			} },
		},
	},
	{
		version = "0.8.0",
		date = "11 November 2026",
		sections = {
			{ "New", {
				{ "One window.", "Every page in one window, with side tabs." },
				{ "New stats window.", "Session, Spots and All-time records tabs." },
				{ "Forever's Fishing bar.", "With a zone status strip under it." },
				{ "Clearer data report.", "Findings, three steps to share, and the text." },
				{ "Smarter window.", "Badges, auto-close, fading, locking and reopening." },
				{ "Five new themes.", "Booty Bay, Murloc, Winterspring, Deviate and Ember." },
				{ "Options in the window.", "Every setting, without leaving OneCast." },
			} },
		},
	},
	{
		version = "0.7.5",
		date = "11 November 2026",
		sections = {
			{ "Fixed", {
				{ "Pole not going back on.", "After casting from an action bar. Thanks to user_1u9o7vfe00qi4c4k47561!" },
			} },
			{ "Reported by user_ovzr5k4e4heovaq6", {
				{ "Raw Longjaw Mud Snapper in Dun Morogh.", "And Dun Morogh's 25 holds up." },
			} },
			{ "Reported by Falconetti", {
				{ "New locations.", "Mud Snapper in Hillsbrad Foothills, Catfish in Undercity." },
			} },
		},
	},
	{
		version = "0.7.4",
		date = "10 November 2026",
		title = "Raw Sagefish",
		sections = {
			{ "Reported by pysznyhanys", {
				{ "Raw Sagefish in Silverpine Forest.", "And Orgrimmar confirmed at 75." },
				{ "Thank you!", "OneCast's first data report." },
			} },
		},
	},
	{
		version = "0.7.3",
		date = "10 November 2026",
		sections = {
			{ "Fixed", {
				{ "Login error.", "Camp buff tracking starts again. Thanks to meleegod!" },
			} },
		},
	},
	{
		version = "0.7.2",
		date = "10 November 2026",
		sections = {
			{ "Fixed", {
				{ "Slow servers.", "Pole and weapon swaps finish. Thanks to xDevastation1988x!" },
				{ "Stuck reeling.", "The key casts again after a loading screen." },
				{ "Double lures.", "No second lure spent on a slow server." },
				{ "Item is locked.", "Weapons are asked for once." },
			} },
		},
	},
	{
		version = "0.7.1",
		date = "10 November 2026",
		sections = {
			{ "Fixed", {
				{ "CurseForge links.", "Point to the new address." },
			} },
		},
	},
	{
		version = "0.7.0",
		date = "10 November 2026",
		sections = {
			{ "New", {
				{ "Camp tab.", "Fish Bowl, Fishing Rack and Fishing Hut, with their reagents." },
				{ "Camp buffs.", "Time left, a reminder, and what you catch with them." },
				{ "Data report.", "/onecast report, to help find Forever's real zone levels." },
				{ "Data alerts.", "Says when you find something OneCast doesn't know." },
			} },
			{ "Quality of life", {
				{ "Minimap menu.", "Every OneCast window in one place." },
				{ "Spots on the map.", "Click a spot for a waypoint." },
				{ "Tooltips everywhere.", "Recipes, fish and camp items, Shift-click to link." },
				{ "Maps from the book.", "Right-click a zone for its map." },
				{ "Windows remember.", "Every window opens where you left it." },
				{ "Chat links.", "Lures, Tastyfish and buffs in chat are links." },
			} },
			{ "Fixed", {
				{ "Riverglades needs 225.", "Forever's first measured level." },
				{ "Getaways.", "Counted in Forever, in any language." },
				{ "Options.", "Opening and closing them leaves your windows alone." },
				{ "Dungeons.", "Recognised by map, whatever the name." },
				{ "Common fish.", "More locations from players' reports." },
			} },
		},
	},
	{
		version = "0.6.1",
		date = "10 November 2026",
		sections = {
			{ "Fixed", {
				{ "Zone levels.", "Corrected for high-level zones and capitals." },
				{ "Fish locations.", "Zulian Mudskunk and Deviate Fish only where they're caught." },
				{ "Zul'Gurub's pool.", "Remembered on the maps." },
				{ "Weapons.", "Says so when one won't go back on." },
				{ "Commands.", "No longer react to similar words." },
			} },
			{ "New", {
				{ "Dungeons and lakes.", "Fishing levels for dungeons and lakes with their own." },
				{ "Three more catches.", "Crushfish, Grouper and Oil Covered Fish." },
				{ "\"Secret\" Bait.", "Forever's new +25 lure." },
				{ "Zephras Isle.", "On the Zones tab." },
			} },
		},
	},
	{
		version = "0.6.0",
		date = "9 November 2026",
		sections = {
			{ "New", {
				{ "Themes.", "Pick a look for OneCast's windows." },
			} },
			{ "Changed", {
				{ "Options menu.", "Grouped into short pages." },
			} },
		},
	},
	{
		version = "0.5.2",
		date = "8 November 2026",
		sections = {
			{ "Fixed", {
				{ "Options search.", "No more errors. Thanks to onkl for the report and the fix!" },
			} },
		},
	},
	{
		version = "0.5.1",
		date = "8 November 2026",
		sections = {
			{ "New", {
				{ "Mark your bobber.", "The gear icon over your bobber. Thanks to insertnamehere255!" },
			} },
			{ "Fixed", {
				{ "Other languages.", "Zone data works on non-English clients." },
				{ "Lures.", "Reeling in no longer counts as a failed lure." },
				{ "Weapons.", "Go back on after a fight." },
				{ "Your pole.", "The one you used last stays picked." },
				{ "Extravaganza.", "Turning reminders off stops the warning too." },
				{ "Stats window.", "Lighter on your computer." },
				{ "Options.", "Closing them leaves your windows open." },
				{ "Combat.", "Reels in a line left out after a fight." },
				{ "Poles.", "Moves on from one the game won't equip." },
				{ "Fish page fonts.", "Headings stay headings." },
			} },
		},
	},
	{
		version = "0.5.0",
		date = "7 November 2026",
		sections = {
			{ "New", {
				{ "Tackle box.", "Your lure, its count and time left. Thanks to raffle0!" },
				{ "Choose your lure.", "Per character, never swapped for another." },
				{ "Apply with the cast key.", "Optional: the key applies your lure first." },
				{ "Remembered pools.", "Marked on the collection's maps." },
				{ "Bags full warning.", "When you cast with no space." },
				{ "Low on lures.", "A note at vendors selling yours." },
				{ "Lure stats.", "Fish per hour with and without one." },
				{ "Key bindings.", "Apply lure and Tackle box." },
			} },
			{ "Changed", {
				{ "Lure hints.", "Names a lure that would cover a zone." },
				{ "Getaways.", "Recorded with your skill." },
				{ "Options.", "Grouped into sections." },
			} },
		},
	},
	{
		version = "0.4.0",
		date = "7 November 2026",
		sections = {
			{ "New", {
				{ "Zones tab.", "Every zone's Fishing level. Thanks to Lintence!" },
				{ "Zone filter levels.", "Each zone's level in the menu." },
			} },
		},
	},
	{
		version = "0.3.1",
		date = "6 November 2026",
		sections = {
			{ "New", {
				{ "Quiet other sounds.", "Turns music and ambience down while fishing. Thanks to paxcow55!" },
			} },
		},
	},
	{
		version = "0.3.0",
		date = "5 November 2026",
		sections = {
			{ "New", {
				{ "Skill-ups.", "Skill gained, and catches to the next point." },
				{ "Session summary.", "In chat after a 2-minute break." },
				{ "Best spots.", "Compare spots by fish per hour." },
				{ "Time of day.", "When you caught each fish." },
				{ "Find any fish.", "Zone filter and search in the collection." },
				{ "Fishing Extravaganza.", "Countdown, Tastyfish counter and reminders." },
				{ "Auto loot.", "Offers to turn it on." },
			} },
			{ "Changed", {
				{ "Auction scan.", "Moved to the stats window and /onecast scan." },
				{ "Lifetime tab.", "Shows your collection progress." },
			} },
		},
	},
	{
		version = "0.2.1",
		date = "5 November 2026",
		sections = {
			{ "Updated for launch", {
				{ "88 catches.", "Checked against Forever's launch build." },
				{ "Data sources.", "Classic and reported zones are marked." },
				{ "Maps.", "Fully revealed on fish pages." },
				{ "Riverglades.", "Real getaways trusted over the bug report." },
			} },
			{ "Fixed", {
				{ "Weapons.", "No longer stuck after levelling up." },
				{ "Loading screens.", "Casts don't count under a blank zone." },
				{ "What's new.", "The version list scrolls." },
			} },
		},
	},
	{
		version = "0.2.0",
		date = "23 October 2026",
		sections = {
			{ "New", {
				{ "Fishing collection.", "A book of every fish in WoW Forever." },
				{ "Fish pages.", "Description, your catches and when you first caught it." },
				{ "Where to catch it.", "Zones, skill needed and a map." },
				{ "Recipes.", "What each fish is used in." },
				{ "Account-wide.", "Counts every character." },
				{ "New fish alerts.", "When you catch one for the first time." },
			} },
			{ "How to open it", {
				{ "Anywhere.", "Stats window, minimap, options, key binding or /onecast book." },
			} },
		},
	},
	{
		version = "0.1.0",
		date = "22 October 2026",
		sections = {
			{ "New", {
				{ "One-button fishing.", "One key casts and reels in." },
				{ "Pole equipped for you.", "Your weapons go back afterwards." },
				{ "Session stats.", "Catches, rate, fish per hour and more." },
				{ "Zone check.", "Your skill against the zone's level." },
				{ "Catch value.", "Vendor and auction prices." },
				{ "Rare catch alerts.", "For anything green or better, or wanted." },
				{ "Wowhead links.", "For any caught item." },
				{ "Hear the splash.", "Sound turned up while your line is out." },
				{ "Options.", "A minimap button and a movable window." },
			} },
		},
	},
}
