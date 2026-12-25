# OneCast

**One key to cast, the same key to reel.** OneCast turns fishing in WoW Forever into a single button, on keyboard, mouse or controller, and adds everything around it: a beam of light on your bobber, lures on your terms, a fishing outfit that goes on with your pole, a collection of every fish and treasure, every rank from Apprentice to Artisan, fishing levels for every zone, Forever's camp crafts, 33 window themes, and stats that show what your time on the water is worth.

Every cast, reel and lure is still your own press. OneCast never fishes for you.

## Getting started
1. Log in. The first time, a short setup walks you through OneCast: your cast key (click the button and press the key you want), a controller's buttons, the main fishing settings and a theme. Run it again from **Options → General** or with `/onecast setup`; the cast key is also at the top of **Options → Fishing**.
2. Stand by the water and press it to cast. With no pole on, the first press puts one on for you and the next one casts.
3. Press it again when the bobber splashes to reel in.

**Prefer the mouse?** Double right-click the water with a pole equipped to cast, and right-click the bobber to reel.

**Playing on a controller?** With your pole on, **A / Cross** casts and reels. Hold both triggers and press it to put the pole on first. **Y / Triangle** opens the OneCast window. Both buttons can be changed in **Options → Controller**.

## Features

### 🎣 One-button fishing
- One key casts, then the same key reels in your bobber using the game's soft-interact.
- With no pole on, the key equips the best one in your bags.
- **You choose when the key fishes**, in the setup or in **Options → Fishing**:
  - **All the time:** it puts your pole on for you, then casts. Best for a key you don't use for anything else.
  - **Only while my pole is on:** with your pole off, or in a fight, the key does its normal job. Best for a key you already use, like Space, which still jumps.
- **Your keys stay yours:** a key you already use starts out keeping its normal job. Clear or change your cast key (right-click clears it), and the old one does what it did before.
- **Extra key (optional):** with a cast key that fishes all the time, you can add another that fishes only while your pole is on.
- Your weapons are remembered and put back after a break (you choose how long), when combat starts, or with **Done fishing**.
- Your keys go straight back to normal when the line comes in or combat starts.
- **Auto loot while fishing:** auto loot comes on with your pole and goes back to how you had it after.
- **Fast loot:** takes the whole catch the moment the loot window opens, quicker than the game's own auto loot. Only fishing loot and what's inside the trunks and crates you fish up.
- **Cast key opens containers:** turn it on and each press opens a clam, bloated fish or unlocked crate you fished up before it casts again, so you don't have to dig through your bags. With your bags full it casts instead, and says why once.
- Warns you when you cast with full bags.

### 🎮 Controller support
- A **fishing button** that casts and reels while your pole is on, and goes back to normal the moment the pole comes off or combat starts. If it's also your Interact button, it still interacts with an NPC, chest or mailbox in front of you.
- **Window navigation:** in Forever's gamepad interface, OneCast's windows join the game's own. The D-pad moves, A presses and B closes, side tabs included.
- Your controller's own **button icons**, at a size you choose, and **rumble** with rare-catch alerts.
- Works in Forever's gamepad interface and with a gamepad on in the standard one (ConsolePort and the like).

### 🧺 Plan my session
Say what you're after, and OneCast says where to fish. Open it from its tab, or type `/onecast plan`.

![Plan my session's Money page: the zones by what an hour should bring, Azshara's plan with open water beside its pools and what to bring, and what an hour round the pools should catch](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/plan-money.png?v=1.4.0)

- **Pick a goal:** money, Cooking skill, Fishing skill, new catches or trunk pools. The zones in your reach are listed best first, with what an hour in each should bring, and any lure or food you'd need.
- **Pools or open water?** For money, each zone shows which of the two should pay more. It uses your own catches once you have enough in a zone, and Classic's odds for pools, so take those as an estimate.
- **Pool routes:** a loop past every place a zone's pools can appear, drawn on the world map, with a waypoint that moves on as you reach each one. Choose which pools to pass, only the best trunks, or a short loop round Booty Bay. They're where pools can appear, so some will be empty.

![A pool route on Azshara's map: a blue loop through every stop, a waypoint on the next one, and the zone's gold an hour in OneCast's card](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/pool-route.png?v=1.4.0)

### 🕰️ What's biting now
Some fish keep hours. This page shows which are in, for how long, and when each is at its best. Open it from its tab, or type `/onecast biting`.

![What's biting now: each fish that keeps hours with its day drawn out and whether it's in, everything that bites in your zone, and the best zones right now](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/biting.png?v=1.4.0)

- **Nightfin Snapper, Sunscale Salmon, Stonescale Eel, Winter Squid and Summer Bass:** each with its day drawn out, its season if it has one, and where you can catch it with your Fishing.
- **Where you are:** everything that bites in your zone at this hour, commonest first, with what an hour of it is worth.
- **Where to go:** the best zones for those fish right now. Click one to plan for it.
- **In the collection too:** each of these fish says on its own page whether it's biting right now. Click that for this page.
- **Tell me:** click a fish's bell, and a card says when it starts biting and when it's at its best. Turn the cards off in **Options > Alerts**.

The hours are Classic's, in realm time. Catch a fish at an hour when it shouldn't bite, and the page learns it.

### 📊 Session stats
![The stats window's Session tab: your Fishing, whether fish get away in the zone, fish and gold an hour and what the session is worth, your lure and pool catches, and each catch with its share and value](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/stats.png?v=1.4.0)

A stats window that opens as you cast, with three tabs:
- **Session:** fish per hour against your best, gold per hour and what the session's worth so far, how many got away, your lure and food counting down and what's **new for your collection**. The Fishing bar on top has your skill gained and the catches to the next point; the zone strip under it says whether fish will get away, and how many of the zone's fish you've caught (click for the rest). Each catch shows its count, share and worth, and a trunk the best of what was inside it (click for the rest).
- **Spots:** is this zone worth it? Its fish and gold per hour, your best spot here, where the zone ranks among yours by gold, and every lake, coast and river you've fished here, best first. A ~ marks numbers from under 15 minutes of fishing. Click a spot for a waypoint. Or pick a fish, sorted by the gold an hour it brings in (or Ctrl-click one anywhere), to see where it bites best and when you last caught it.
- **Records:** personal bests with where and when you set them, your best catch and lifetime totals. The list under them shows every past session, your notable catches (firsts, rares and wanted fish, each once), or your zones, best gold first.

And around it:
- **What was inside:** open a trunk, crate or clam you fished up and its contents are counted, valued and drawn under it as a tree.
- **Skill-ups:** a card pops up as your skill rises, with your rank on a bar, about how many catches the next point takes, and a nudge when it's time to learn the next rank. Click it for your ranks. The classic rising "+1 Fishing" is still a choice (**Options → Alerts → Skill-up pop-up style**).
- **Your wanted list:** right-click a catch to add it, for an alert when you catch it. Or want a number of them, like 20 Stonescale Eels, with progress on its row.
- The session carries on through breaks, `/reload` and weapon swaps until you press **Reset**, or starts a new one by itself if you'd rather: after a break of the length you choose, each time you log in, each new day, or when you press Done fishing. The one before goes into your session history.
- Click any catch to open it in the collection. **Right-click** for your wanted list, where it bites best, its **Wowhead** page or a chat link.
- **More of the list:** click the **+** on the "Caught this session" header to fold the summary away, so the list fills the window.
- **Catch window:** **Pop out** puts this session's catch in a small window of its own to keep beside you while you fish. Drag it anywhere and pull its corner for more rows.
- **Your skill, piece by piece:** hover the Fishing bar to see each piece of gear, your fishing line, lure and food, and the total.

**Mini mode:** a slim bar in place of the stats while you fish, with your skill, the zone, your catch rate, lure and wanted list.

![Mini mode: your Fishing with what your gear adds, whether fish get away in this zone, fish and gold an hour, your latest catch, and your lure and food counting down](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/mini.png?v=1.4.0)

### 🧰 The tackle box
![The tackle box: your lure and food now, what lures bring you, and the lures to choose from](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/tackle-box.png?v=1.4.0)

- A small button appears while your pole is on, showing your lure, how many you have and the time left. It pulses when the lure is about to run out.
- **You choose the lure** for each character, so a rare one is only spent if you pick it. Or pick **Best I can use** if you don't mind spending them.
- Left-click to apply, use the Apply lure key, or turn on **Apply with the cast key** so your key applies the lure, then casts on the next press.
- See **what a lure brings you**: your extra fish so far, about what one more lure should be worth where you are, and what it costs at auction. It also says whether you need a lure to land the fish there.
- A nudge at a vendor selling your lure when you have fewer than 5.
- **Luremaster:** WoW Forever's Legacy tree talent gives up to a 50% chance of an extra fish while a lure is on. OneCast counts the extra fish it gives you, shows its chance in the tackle box, and tells you once when your lure runs out.
- **Fishing food:** some of Forever's cooked fish (Rockscale Cod, Filet of Redgill and more) make you Well Fed with up to +18 Fishing for 15 minutes. The tackle box shows the buff's time left and has a button to eat the best you have, chat reminds you when it wears off, and a zone you're just short for names the food that would cover it.

### 🌟 Your bobber, marked
![Your bobber marked with a column of light and a glowing ring on the water, in Stormwind's canals at night](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/bobber-beam.png?v=0.9.0)

- Turn on **Mark your bobber** and a **column of light** rises from it, with a glowing ring on the water, so you can tell your splash from everyone else's.
- Or pick another look: a **halo** turning round your bobber, **ripples** spreading over the water, **orbiting lights**, **sparkles**, a **beacon** hovering above it, the glow alone or the game's gear icon.
- Pick its colour (arcane, gold, ice blue, your class colour and more, or any colour you like), and raise or lower it to sit right on your bobber.

### 📖 The fishing collection
![The collection: every fish, with the ones you've caught in colour, tabs for each kind of catch, and how many are in reach of your skill](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/collection.png?v=1.4.0)

![A fish's page: how rare it is, your catches and what it's worth, every zone it's caught in with your chances and the skill each needs, a map, and its recipes](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/fish-page.png?v=1.4.0)

- **Every fish in WoW Forever** and the **treasure** you can fish up: 114 catches across fish, special catches, trophy fish, bloated fish and treasure like **The 1 Ring** and the **Rumsey Rums**. Shared across all your characters, including what you caught before installing.
- **How rare is it?** Every catch has a rarity, from Common to Very rare, with its odds (The 1 Ring is about 1 in 2,000 catches), zone by zone.
- **New catch card:** catch something none of your characters has caught before and a card drops in at the top of the screen, with how rare it is, what it's worth and your collection's progress. Click it to open its page, or Shift-click to link it in chat. Rare and wanted catch alerts use the same card (or the raid warning, if you prefer), and **Options → Alerts → Move** places the cards and the skill-up pop-up on a snapping grid.
- **Who caught it:** a catch's tooltip says how rare it is and which of your characters caught it, in your bags, chat links or the auction house.
- **Its own page:** your catches on every character, when and where you first caught it, every zone it's caught in, the best odds first, with a **map**, and the **recipes** it's used in, with who sells each recipe and a waypoint to the nearest seller.
- **Search everything:** catches, zones, pools, recipes, gear, ranks and settings, from the collection's search box or `/onecast search`.
- **How close are you?** How many you've caught, how many more your Fishing already covers, and the zone with the most of those.
- **Filter by zone:** show what's missing, what's **in reach** of your skill, or just the rare catches.
- Catch something none of your characters has and chat tells you it's **new for your collection**.
- **What's in a pool:** hover a fishing pool and its tooltip lists what it gives, what you haven't caught yet, and what a catch there is worth next to open water.
- **Remembered pools:** cast at a pool and the spot is marked on the book's zone maps.

### 🗺️ Where to fish next
![The Zones tab: every zone with the Fishing it needs and how many of its fish you've caught, and what's still to catch in the one picked](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/zones.png?v=1.4.0)

- **Zones tab:** every zone, easiest first, with the Fishing it needs and how many of its fish you've caught. Click one to see what's still to catch there, likeliest first.
- **Is this zone right for you?** A skill bar shows your Fishing, with your gear, lure and food included, and whether fish will get away here. Short of a zone's level? OneCast names a lure in your bags that would cover it.
- Zones without a known level are judged from your own catches and getaways.
- **On the world map:** a zone's fishing level, how your skill stands and your fish caught there, and what an hour there is worth, on a card you can drag anywhere and size with Ctrl + mouse wheel.

### 💰 What your catch is worth
- Vendor value of everything caught, and per hour of fishing, counting what was inside the trunks and crates you opened.
- **Cook or sell?** Hover a catch to see what it's worth cooked against raw, with the other ingredients' cost taken off. A fish's page names its best use, and the session's worth says how much more your catch makes cooked with the recipes you know.
- **Pools or open water?** The session and each zone count them apart: catches and gold an hour from each.
- **How old are the prices?** With Auctionator, OneCast says when you last scanned, and reminds you at the auction house after three days.
- **Sell your fishing junk** at a vendor in one click, or automatically: only the grey items you fished up.
- Auction value with **Auctionator**, **TradeSkillMaster**, **Naowh Forever** or **Forever Profiteer**, and with more than one installed, choose whose prices to use (a fish's price says which one it came from). Open the auction house and scan your whole catch with Auctionator in one click.

### ✨ Rare catch alerts
- A raid-warning flash and sound for anything green or better (you choose the quality).
- Fish on your wanted list get their own alert.

### 👒 The fishing wardrobe
![The fishing wardrobe: your Fishing in the outfit, your next upgrade, each piece of fishing gear, and your character wearing it all](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/wardrobe.png?v=1.4.0)

- Choose what you fish in: the pole, head, hands and feet have fishing gear, and every other slot is there for looks, with your character wearing it all.
- Each slot takes the best Fishing bonus in your bags, an item you pick, or what you're wearing. The pole does too.
- See your Fishing now and with the outfit, and whether you need it where you are.
- It goes on with the pole and comes off with your weapons.

![The Gear guide: your next upgrade first, the fishing gear you have and what it adds up to, and what else would add to it with where it comes from](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/gear-guide.png?v=1.4.0)

- **Gear guide:** your next upgrade, the fishing gear you have and what it adds up to, and what else would add to it, with where it comes from. What wouldn't help is folded away. Click one for a **waypoint** to where you get it: the quest giver, the rare that drops it, Booty Bay's prize vendors, or the nearest fishing vendor on your side. Right-click for its Wowhead page and its source's. Gear only the other faction can get is left out.

### 🧭 Fisherman's journey
![Fisherman's journey: your Fishing and cap, your next rank with what it needs ticked off, and the zones to fish now](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/journey.png?v=1.4.0)

- **Where you stand:** points and catches to your cap, and your next Fishing rank with everything it asks for ticked off as you get it: level, skill, gold and where to go.
- **Where to fish now:** the zones for your rank and the Fishing each needs. Click one to see what's still to catch there. With every rank learned, it's the zones where fish still get away, and your next piece of gear.
- **Cooking** has its own tab: its ranks, the fish recipes that still give you points, surest first (or once you're at 300, those left to learn and who sells them), and your fishing food.
- **Show on map** sets a waypoint to Expert's book in Booty Bay and to Nat Pagle for the Artisan quest. Nat's four fish are listed with where each bites, ticked as you catch them.
- **Luremaster:** the Legacy system's fishing perk: your rank in it (25% or 50% chance of an extra fish while a lure is on), and how many extra fish it's given you.

### 🏅 Fishing achievements
![Fishing achievements: how many you've earned, the closest one and the last one, and the ones you've nearly earned with a bar for each](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/achievements.png?v=1.4.0)

Goals to keep fishing for: from your first 100 catches to 10,000, plus trophies, zones, pools, treasure and the Extravaganza. The page leads with how many you've earned, the closest one and the last one, and says what's left of each. Click one to go to the page that helps with it. Open them from their tab, or type `/onecast achievements`.

- The page opens on the ones **you've nearly earned**, with a bar for each. Hover one to see its steps, or what's left to catch.
- **What you've already done counts**, and all your characters count together, each from the next time it logs in.
- Earn one and a card says so. Turn that off in **Options > Alerts**, and they still count.

### 📅 Fishing log
![The fishing log: your days on the left, and the one picked on the right with its catches, time, gold, zones and everything caught](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/log.png?v=1.4.0)

Your fishing, day by day. Pick a day, or a whole month, to see what you caught, where, for how long and what it was worth. It starts counting with 1.4.0. Open it beside achievements, or type `/onecast log`.

### 🏕️ Fishing at camp
![The Camp page: the Fish Bowl, Fishing Rack and Fishing Hut with their reagents and blueprints, whether the camp buffs pay off, and the campfires](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/camp.png?v=1.4.0)

- A **Camp page** for Forever's fishing crafts: the **Fish Bowl**, **Fishing Rack** and **Fishing Hut**, with what each does, whether you've learned it, your reagents against what it takes, and what they cost at auction. A line at the top says what to do next.
- **Do the buffs pay off?** What a catch is worth with Uncommon or Rare Fishing on, against without in the same zones, and everything you've caught with each, with the extras marked.
- **Where the blueprints drop**, with a click for a waypoint to the dungeon's entrance.
- The Fishing Rack's **Camper's Lure** (+60 Fishing for 5 minutes) is one of the tackle box's lures, so the cast key can put it on. Turn on **Use conjured lures first** and your conjured lures (Camper's Lure, "Secret" Bait) go on before your chosen lure while you have them, so the lures you bought last longer.
- The **campfires**, how many features each holds, which you know, and where the Journeyman and Expert blueprints come from.
- The **Uncommon or Rare Fishing** buff from a Rack or Hut shows with its time left, and chat tells you when it wears off. What you catch while it's on is kept, to show what its extra rewards really are: Rare Fishing brings up ore, metal bars, herbs, hides and Dream Dust beside the fish, and more trunks.

### 🏆 Fishing Extravaganza
![The Fishing Extravaganza page: when the next contest starts, a checklist to get ready, where the schools appear, the prizes and your results](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/extravaganza.png?v=1.4.0)

- Its own page, which follows the contest: a countdown (with your own time beside the realm's) and a checklist before it, the race while it runs, and your result after.
- **The race:** your Tastyfish, your pace, and whether 40 will come before the end, in the mini bar and stats window too. An alert and a waypoint to Riggle Bassbait the moment you hold 40.
- **Get ready:** an hour before, chat says what's missing: Fishing for Stranglethorn, a pole, lures, food, bag space.
- **Where the schools appear:** your best Stranglethorn spots for Tastyfish, then the places Classic's data has for them. Click one to see it on the map.
- **Prizes:** the first 250 winners get the Arcanite Fishing Pole and a coin for one of Jang's prizes. The page shows which of Jang's and Fishbot 5000's prizes you have, and how many coins the rest take.
- **Your results:** your last 12 contests, a summary when it ends, your best haul, fastest 40 and wins. Your win is spotted when you hand in.

### 🎨 Themes
![One stats window cut diagonally into four themes, each band in its own colours](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/themes.png?v=1.4.0)

- **34 themes** recolour every OneCast window. Pick one in **Options → Look**, or step through them with `/onecast theme` (or name one: `/onecast theme voldun`).
- Each is a place, not just a palette: its own **scenery** along the foot of each window, **particles** drifting over it (bubbles, snow, rain, embers, fireflies, falling leaves; **Winter Veil** adds twinkling Christmas lights), an **emblem** in the title bar, and its own **water** in the Fishing bar.
- **Forever**, the default, is the game's own look. **Theme effects** keeps everything (Full), stills the particles (Still), or leaves only the colours. **Reduce motion** stills them too.

| | Themes |
|---|---|
| **The game's own** | Forever, Dark, Class Colours |
| **On the water** | Tidal, Abyss, Murloc, Darkshore, Stormsong |
| **Around Azeroth** | Ashenvale, Azshara, Durotar, Silverpine, Hillsbrad, Marsh, Winterspring, Winter Veil, Booty Bay, Golden Hour, Moonlit, Fisherman's Lodge, Deviate, Ember |
| **Further afield** | Zuldazar, Vol'dun, Drustvar, Suramar, Shadowmoon, Fel, Mechagon, Bastion, Revendreth, Ardenweald |
| **Your side** | Alliance, Horde |

### 🌅 Just you and the water
- Turn on **Hide the game's interface while fishing** and, while your line is out, the interface fades away, leaving the water, your bobber and OneCast's own windows (Done fishing included).
- It comes back the moment the pole comes off, combat starts, you move or a window opens. Keys and bindings work as ever.

### 🔊 Hear the splash
- Sound effects turn up while your line is out.
- Optionally, music, ambience and dialog go quiet while your pole is on, and come back when your weapons do.

### ♿ Accessibility
- **Larger text** across every window.
- **Row shading:** every other row of a list shaded, light or strong, to follow a row across.
- **Controller button size:** normal, large or largest.
- Turn off the **ticks** on what you've caught, or **reduce motion** to stop OneCast's animations.

### ⚙️ Fits right in
![The Options tab: a search over every setting, categories on the left, their settings in the middle, and the one you hover explained on the right](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/options.png?v=1.4.0)

- Built from WoW Forever's own art and UI style, so it looks like part of the game.
- **One window for everything:** stats, Plan my session, What's biting now, tackle box, wardrobe, collection, Camp, Fisherman's journey, achievements, fishing log, the Extravaganza, feedback, What's new and options, with side tabs to move between them. Journey, achievements and the fishing log share a tab, as do What's new and feedback. It opens wherever you last dragged it, on the page you had open.
- **Every setting in the window,** a category at a time, with each one explained beside it as you hover.
- **Stays open while you need it:** Escape is left to the game's menu and windows, and Done fishing leaves the stats up. Either can close OneCast instead, if you'd rather (**Options → Stats and sessions**).
- Scale the whole window (drag a corner, Ctrl + mouse wheel, or `/onecast scale`), or lock it in place.
- Minimap button and addon compartment entry.
- A **What's new** page shows every update, by month, with a search across all of them.

![What's new: every version by month with a search on the left; on the right, 1.4.0's redesign with a button that opens it, then its changes with links to their pages](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/whats-new.png?v=1.4.0)

## Opening things
- **The OneCast window:** left-click the minimap button for a menu of every page, use the side tabs, or the OneCast window key binding.
- **Stats window:** opens when you cast, or right-click the minimap button.
- **Tackle box:** right-click its button, or `/onecast tackle`. Shift-drag the button to move it.
- **Catch window:** Pop out on the stats window's list, the **Catch window** setting (Options → Stats and sessions), or `/onecast catches`.
- **Fishing collection:** its side tab, the book button on the stats page, Shift-click the minimap button, or `/onecast book`.
- **Options:** search every setting, see what you've changed and put one back to its default. The Options tab in the window, or `/onecast`.
- **Key bindings:** cast and reel, Apply lure, Tackle box, Fishing collection, Fishing wardrobe, Fisherman's journey, Re-equip weapons, Done fishing and the OneCast window, under Options → Keybindings → OneCast.

## Commands
| Command | What it does |
|---|---|
| `/onecast` | Open options |
| `/onecast setup` | The setup: cast key, controller, fishing settings and theme |
| `/onecast stats` | Show or hide the stats window (`/onecast session`, `spots` or `alltime` for a tab) |
| `/onecast search <words>` | Search catches, zones, recipes, gear, ranks and settings |
| `/onecast book` | Fishing collection (`/onecast camp` for the Camp page) |
| `/onecast tackle` | Tackle box |
| `/onecast wardrobe` | Choose what you wear to fish |
| `/onecast journey` | The Fishing ranks, and where to learn the next |
| `/onecast done` | Done fishing: weapons and gear back on |
| `/onecast reset` | Start a new session |
| `/onecast startover` | Clear this character's fishing history, such as one copied from another character |
| `/onecast plan` | Where to fish for gold, Cooking, Fishing or new catches |
| `/onecast biting` | Which fish are biting at this hour, and for how long |
| `/onecast route` | A route round this zone's fishing pools, on or off (`/onecast route next` skips a place). In Booty Bay, a short one of its own |
| `/onecast route trunks` | Only the pools with this zone's best trunk: Mithril Bound ones in Tanaris, Feralas, Azshara and Stranglethorn Vale |
| `/onecast contest` | The Fishing Extravaganza page |
| `/onecast riggle` | A waypoint to Riggle Bassbait, for the Fishing Extravaganza |
| `/onecast catches` | Show or hide the catch window |
| `/onecast theme [name]` | Change the window theme (no name: the next one) |
| `/onecast scan` | Price your catch with Auctionator (auction house open) |
| `/onecast feedback` | Report a bug or suggest an idea |
| `/onecast report` | Your data report: fishing numbers to share, to help fill in Forever's |
| `/onecast pad` | What OneCast sees of your controller, if it isn't behaving |
| `/onecast achievements` | Fishing achievements |
| `/onecast log` | Fishing log: what each day's fishing came to |
| `/onecast new` | What's new |
| `/onecast help` | Every command, and a toggle for every setting |

## Good to know
- **Made for WoW Forever.** Classic Era and Retail aren't supported.
- The collection's fish, recipes, gear, lures and camp crafts are checked against WoW Forever's own game data and Wowhead's Forever database. Where each fish is caught comes from Wowhead's Forever data, Classic data and player reports, marked as such.
- **Zone fishing levels start from Classic data**, and players' data reports are confirming or correcting them for Forever zone by zone. Forever's new zones without a level yet are judged from your own catches and getaways.
- Forever leaves equipped fishing gear out of the Fishing number it reports (lures, food and enchants like the fishing line are in it), so OneCast adds your gear's own bonus, never twice.
- Lures work with a pole in your main hand, and take 5 seconds to apply. WoW only lets addons use items on your own press, so a lure can't go on by itself.
- **OneCast is in German, French, Spanish, Brazilian Portuguese, Russian, Simplified Chinese and Korean**, following your game's language, or the one you pick under **Language** in the options. The translations are machine-made, so a phrase may read oddly: corrections are welcome in a CurseForge comment or a GitHub issue. Taiwanese Chinese and Italian clients see English.
- Pools move, so a mark shows where one has been, not where one is now.
- Auction values need Auctionator, TradeSkillMaster, Naowh Forever or Forever Profiteer installed.

## Feedback
![The Feedback page in three steps: pick Bug, Idea or Data report, write it, then copy the message and paste it on CurseForge or GitHub](https://raw.githubusercontent.com/rynmon/OneCast/main/assets/screenshots/feedback.png?v=1.4.0)

Found a bug, or have an idea? Open the **Feedback** tab (or type `/onecast feedback`), pick Bug or Idea, write it, and copy it. OneCast can add your version and setup (no names), then you copy the text and paste it in a comment here or in a [GitHub issue](https://github.com/rynmon/OneCast/issues/new/choose). The Zones tab, the tackle box and much of 1.0 started as comments, so thank you to everyone who suggests something!

### Data report
Nobody has published Forever's real zone fishing levels or all of its loot, so OneCast learns them from players. Pick **Data report** on the Feedback tab (or type `/onecast report`) to see what you've found that OneCast doesn't know yet: a zone's real level, a fish or treasure that's new, what a camp buff brings in. A green dot on the tab says when there's something new, or 300 more catches to share. The page also names zones you've fished that few players have reported on. Copy the report code and paste it in a comment or the [data report form](https://github.com/rynmon/OneCast/issues/new?template=data-report.yml). Pick **Full report** to read the same in words first. It holds fishing numbers only: no character name, realm or guild.

### The fishing atlas
Every report pasted in the comments goes into OneCast's **fishing atlas**, released with each update. A zone's tooltip says what players have seen there in Forever, like "Confirmed in Forever by 3 players' reports", and where Forever's own level turns out to differ from Classic's, OneCast uses Forever's. As reports with the code come in, a fish's page also shows how often it's really caught in each zone.

---

Working on OneCast itself? See [DEVELOPMENT.md](DEVELOPMENT.md) for how it works and how releases are built.

## Licence and credits
OneCast is Copyright (C) 2026 rynmon, and free software under the [GNU General Public License, version 3](LICENSE), from version 1.3.0 on. You can use, change and share it under those terms. It comes with no warranty.

Some of its Classic figures are worked out from GPL-licensed world databases: [CMaNGOS Classic-DB](https://github.com/cmangos/classic-db) (odds, zone levels, vendors and recipe sellers) and [VMaNGOS](https://github.com/vmangos/core) (where pools appear and what trunks hold). Thank you to both!
