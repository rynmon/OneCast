-- What players download: every file it needs, and none of these.

local T = ...
local test, eq, ok = T.test, T.eq, T.ok

local function Lines(command)
	local lines, pipe = {}, assert(io.popen(command))
	for line in pipe:lines() do
		lines[#lines + 1] = line
	end
	pipe:close()
	return lines
end

test("the TOC lists every Lua file, once", function()
	local listed = {}
	for _, file in ipairs(T.Client.TOC(".").files) do
		eq(listed[file], nil, file .. " is listed twice")
		listed[file] = true
	end
	local files = Lines("git ls-files \"*.lua\"")
	ok(#files > 0, "git lists no files: run the tests in the repository")
	for _, file in ipairs(files) do
		if not file:find("^tests/") and not file:find("^%.github/") and not file:find("^tools/") then
			ok(listed[file], file .. " isn't in the TOC, so the game won't load it")
		end
	end
end)

test("the tests stay out of the download", function()
	local line = Lines("git check-attr export-ignore tests")[1] or ""
	ok(line:find("export-ignore: set", 1, true), "tests/ needs export-ignore in .gitattributes")
end)
