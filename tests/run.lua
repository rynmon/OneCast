-- OneCast's tests: they load the addon into a pretend game (client.lua) and fish with it.
--
--   lua5.1 tests/run.lua                     all of them, from the repository's root
--   lua5.1 tests/run.lua lure                only those with "lure" in their file or name
--   ONECAST_PSEUDO=1 lua5.1 tests/run.lua    with every phrase changed, to show code that leans on English

local FILES = { "casting", "keys", "lures", "stats", "upgrades", "reports", "pages", "files" }

assert(_VERSION == "Lua 5.1", "the game runs Lua 5.1, so the tests do too")
local Client = assert(loadfile("tests/client.lua"), "run the tests from the repository's root: lua5.1 tests/run.lua")("tests/")
Client.dir = "."
Client.pseudo = os.getenv("ONECAST_PSEUDO") == "1"

local tests = {}
local T = { Client = Client, ITEMS = Client.ITEMS }

local function Show(value)
	return type(value) == "string" and string.format("%q", value) or tostring(value)
end

function T.eq(got, want, what)
	if got ~= want then
		error((what and what .. ": " or "") .. "got " .. Show(got) .. ", wanted " .. Show(want), 2)
	end
end

function T.ok(value, what)
	if not value then
		error(what or "should be true", 2)
	end
end

-- Two tables with the same in them, however deep. Says where they part.
function T.same(got, want, where)
	where = where or "saved"
	if type(got) ~= "table" or type(want) ~= "table" then
		if got ~= want then
			error(where .. ": got " .. Show(got) .. ", wanted " .. Show(want), 0)
		end
		return
	end
	for k, v in pairs(want) do
		T.same(got[k], v, where .. "." .. tostring(k))
	end
	for k, v in pairs(got) do
		if want[k] == nil then
			error(where .. "." .. tostring(k) .. ": got " .. Show(v) .. ", wanted nothing", 0)
		end
	end
end

-- A character in the game, with OneCast loaded: Client.new's options.
function T.Login(options)
	return Client.new(options or {}):Login()
end

-- The same, with a pole already in hand.
function T.Fisher(options)
	options = options or {}
	options.worn = options.worn or { [16] = Client.ITEMS.POLE }
	options.bag = options.bag or {}
	return T.Login(options)
end

local file
function T.test(name, fn)
	tests[#tests + 1] = { name = file .. ": " .. name, fn = fn }
end

-- A bug that's known and not fixed yet: it's listed at the end but doesn't fail the run. Once it's
-- fixed this does fail, so that it's made an ordinary test.
function T.known(name, fn)
	T.test(name, fn)
	tests[#tests].known = true
end

for _, name in ipairs(FILES) do
	file = name
	assert(loadfile("tests/" .. name .. ".lua"))(T)
end

local wanted = arg[1] and arg[1]:lower()
local ran, failed = 0, {}
for _, test in ipairs(tests) do
	if not wanted or test.name:lower():find(wanted, 1, true) then
		ran = ran + 1
		local ok, why = xpcall(test.fn, function(message)
			-- The addon's and the test's own lines, less the runner's.
			local trace = {}
			for line in debug.traceback("", 2):gmatch("[^\n]+") do
				if line:find("%.lua:") and not line:find("tests/run.lua", 1, true) and #trace < 12 then
					trace[#trace + 1] = line:gsub("^%s*", "    ")
				end
			end
			return tostring(message) .. "\n" .. table.concat(trace, "\n")
		end)
		if test.known then
			if ok then
				ok, why = false, "this known bug is fixed: change T.known to T.test"
			else
				ok = true
				print("KNOWN   " .. test.name)
			end
		end
		if not ok then
			failed[#failed + 1] = test.name
			print("FAILED  " .. test.name .. "\n        " .. why:gsub("\n", "\n        ") .. "\n")
		end
	end
end
if ran == 0 then
	print("No tests match \"" .. tostring(arg[1]) .. "\".")
	os.exit(1)
end
print(string.format("%d tests, %d failed%s.", ran, #failed, Client.pseudo and " (in the pseudo-language)" or ""))
os.exit(#failed == 0 and 0 or 1)
