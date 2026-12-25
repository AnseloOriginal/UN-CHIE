-- Guards the layering rules in docs/ARCHITECTURE.md: logic layers must stay free of the
-- Luanti API and of hidden nondeterminism. (This is the one spec that reads source text,
-- because the rule itself is about what the logic layer is allowed to touch.)

local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")

local FORBIDDEN = {
	{ "%f[%w_]minetest%f[^%w_]", "minetest" },
	{ "%f[%w_]core%.", "core.*" },
	{ "%f[%w_]vector%.", "vector.*" },
	{ "%f[%w_]os%.", "os.*" },
	{ "%f[%w_]io%.", "io.*" },
	{ "math%.random", "math.random (use the injected rng)" },
}

local function strip_comments(src)
	return (src:gsub("%-%-[^\n]*", ""))
end

local function logic_files()
	local files = {}
	for _, f in ipairs(H.list_dir(H.root .. "mods/unchie_core/src")) do
		if f:match("%.lua$") then files[#files + 1] = "mods/unchie_core/src/" .. f end
	end
	for _, mod in ipairs({ "unchie_lobby", "unchie_player" }) do
		for _, f in ipairs(H.list_dir(H.root .. "mods/" .. mod .. "/src")) do
			if f:match("%.lua$") then files[#files + 1] = "mods/" .. mod .. "/src/" .. f end
		end
	end
	for _, dir in ipairs(H.list_dir(H.root .. "mods")) do
		if dir:match("^unchie_game_") and H.file_exists(H.root .. "mods/" .. dir .. "/logic.lua") then
			files[#files + 1] = "mods/" .. dir .. "/logic.lua"
			for _, f in ipairs(H.list_dir(H.root .. "mods/" .. dir .. "/src")) do
				if f:match("%.lua$") then files[#files + 1] = "mods/" .. dir .. "/src/" .. f end
			end
		end
	end
	return files
end

describe("Architecture: logic layers are free of the Luanti API", function()
	it("there are logic files to check", function()
		expect_true(#logic_files() > 0)
	end)

	for _, path in ipairs(logic_files()) do
		it(path .. " uses no engine API and no hidden randomness/time/IO", function()
			local src = strip_comments(H.read_file(H.root .. path))
			for _, rule in ipairs(FORBIDDEN) do
				-- core/src/api.lua owns the default rng for the real server.
				local exempt = path:match("unchie_core/src/api%.lua$") and rule[2]:find("math.random", 1, true)
				if not exempt then
					expect_true(not src:find(rule[1]), path .. " must not use " .. rule[2])
				end
			end
		end)
	end
end)
