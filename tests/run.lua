-- Dependency-free test runner.   Usage (from the repo root):   lua tests/run.lua [filter]
-- Works with Lua 5.1 / LuaJIT (same dialect as Luanti) and newer.

local script = arg and arg[0] or "tests/run.lua"
local root = script:gsub("tests[/\\]run%.lua$", "")
if root == "" then root = "./" end
UNCHIE_ROOT = root

local filter = arg and arg[1]
local is_windows = package.config:sub(1, 1) == "\\"

local function list_specs()
	local cmd
	if is_windows then
		cmd = 'dir /b /s "' .. root:gsub("/", "\\") .. 'tests\\specs\\*_spec.lua"'
	else
		cmd = 'find "' .. root .. 'tests/specs" -name "*_spec.lua" | sort'
	end
	local p = assert(io.popen(cmd))
	local files = {}
	for line in p:lines() do
		files[#files + 1] = line
	end
	p:close()
	table.sort(files)
	return files
end

-- ---- tiny spec DSL ----
local suites, current = {}, nil

function describe(name, fn)
	current = { name = name, tests = {} }
	suites[#suites + 1] = current
	fn()
	current = nil
end

function it(name, fn)
	assert(current, "it() must be called inside describe()")
	current.tests[#current.tests + 1] = { name = name, fn = fn }
end

local function show(v)
	if type(v) ~= "table" then return tostring(v) end
	local parts = {}
	for i, x in ipairs(v) do parts[i] = show(x) end
	return "{" .. table.concat(parts, ", ") .. "}"
end

local function deep_equal(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) ~= "table" then return a == b end
	for k, v in pairs(a) do
		if not deep_equal(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

function expect_equal(actual, expected, msg)
	if not deep_equal(actual, expected) then
		error(("%sexpected %s but got %s"):format(msg and (msg .. ": ") or "", show(expected), show(actual)), 2)
	end
end

function expect_true(v, msg)
	if not v then error(msg or "expected a truthy value", 2) end
end

function expect_error(fn, fragment)
	local ok, err = pcall(fn)
	if ok then error("expected an error but none was raised", 2) end
	if fragment and not tostring(err):find(fragment, 1, true) then
		error(("expected error containing '%s' but got '%s'"):format(fragment, tostring(err)), 2)
	end
end

-- ---- load & run ----
local files = list_specs()
if #files == 0 then
	print("No spec files found under tests/specs")
	os.exit(1)
end

for _, f in ipairs(files) do
	if not filter or f:find(filter, 1, true) then
		dofile(f)
	end
end

local passed, failed = 0, 0
for _, suite in ipairs(suites) do
	print(suite.name)
	for _, t in ipairs(suite.tests) do
		local ok, err = pcall(t.fn)
		if ok then
			passed = passed + 1
			print("  ok    " .. t.name)
		else
			failed = failed + 1
			print("  FAIL  " .. t.name)
			print("        " .. tostring(err))
		end
	end
end

print(("\n%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
