-- The data report: its code holds every find, and it asks again once there's more to share.

local T = ...
local test, eq, ok, I = T.test, T.eq, T.ok, T.ITEMS

local function Fished(options)
	local game = T.Fisher(options)
	game:Fish({ { I.SNAPPER, 1 } })
	game:Wait(1)
	return game, game.ns.Report, game.env.OneCastCharDB
end

local function Record(code, kind)
	return code:match("!(" .. kind .. ",[^!]*)")
end

-- The session page's reminder, if it's up.
local function Reminder(game)
	return game.ns.Stats.ReportRow()
end

test("the code holds new lures, foods and messages", function()
	local _, report, char = Fished()
	char.newFinds = { lures = { [999] = { item = 36, spell = 37, bonus = 60, name = "Odd, Lure!", zone = "Westfall" } },
		foods = { [72] = { spell = 1, bonus = 10, zone = "Nowhere" } } }
	char.messagesWhileFishing = { { text = "Fish: 2!", count = 3, event = "UI_INFO_MESSAGE", id = "ERR_X" } }
	local code = report.Code()
	eq(Record(code, "L"), "L,10,rr,11,1o,14,Odd:2c+Lure:21")
	eq(Record(code, "F"), "F,20,1,a,@Nowhere,")
	eq(Record(code, "M"), "M,3,ERR:5fX,Fish:3a+2:21")
	ok(not code:find("[^%w.,!@+:'%-]"), "only what survives a comment")
end)

test("a message with your name in it stays out of the report", function()
	local game, report, char = Fished()
	char.messagesWhileFishing = { { text = game.name .. " is fishing", count = 1, event = "UI_INFO_MESSAGE" } }
	eq(Record(report.Code(), "M"), nil)
	ok(not report.Text():find(game.name, 1, true), "nor in words")
end)

test("a zone OneCast doesn't know keeps its name in any language", function()
	local _, report, char = Fished()
	char.zoneStats["Я"] = { casts = 1, catches = 1 }
	ok(report.Code():find("!Z,@:d0:af,1,1,0", 1, true), report.Code())
end)

test("the page copies the code alone, or the full report", function()
	local game, report = Fished()
	game.env.SlashCmdList.ONECAST("report")
	eq(game.ns.Feedback.Text(), report.Code())
	game.env.OneCastDB.feedback.full = true
	eq(game.ns.Feedback.Text(), report.Text())
end)

test("sharing puts the dot out until there's plenty more", function()
	local _, report, char = Fished()
	local zone = char.zoneStats.Westfall
	report.MarkShared()
	eq(report.Waiting(), false, "just shared")
	zone.catches = zone.catches + 299
	eq(report.Waiting(), false, "299 more")
	zone.catches = zone.catches + 1
	eq(report.Waiting(), true, "300 more")
	eq(report.MoreCatches(), 300)
	report.MarkShared()
	eq(report.Waiting(), false, "shared again")
end)

test("the session page's reminder stays away once put away, until the next report", function()
	local game, report, char = Fished()
	eq(Reminder(game), nil, "after a catch or two")
	report.MarkShared()
	char.zoneStats.Westfall.catches = 400
	local row = Reminder(game)
	ok(row, "with plenty to share")
	row[3].dismiss()
	eq(Reminder(game), nil, "put away")
	report.MarkShared()
	char.zoneStats.Westfall.catches = 800
	ok(Reminder(game), "shared, then plenty more")
end)

test("zones few have reported on are listed, until you've shared them", function()
	local game, report, char = Fished()
	local atlas = game.ns.Atlas.Zone
	game.ns.Atlas.Zone = function(zone)
		return zone == "Tanaris" and { reports = 1 } or zone == "Durotar" and { reports = 3 } or nil
	end
	char.zoneStats = { Tanaris = { catches = 90 }, Westfall = { catches = 10 }, Durotar = { catches = 90 }, Feralas = { catches = 9 } }
	local list = report.WantedZones()
	game.ns.Atlas.Zone = atlas
	eq(#list, 2)
	eq(list[1].zone, "Westfall", "no reports first")
	eq(list[2].zone, "Tanaris")
	report.MarkShared()
	eq(#report.WantedZones(), 0, "shared")
end)
