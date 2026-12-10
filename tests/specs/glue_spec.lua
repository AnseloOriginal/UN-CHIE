-- Boots the real Luanti mods against a FAKE engine to check the wiring and permissions:
-- who may run which command, and that engine callbacks reach the core.
-- This does not replace trying the game in Luanti; it catches broken wiring early.

local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local F = dofile(UNCHIE_ROOT .. "tests/fixtures/games.lua")

local function boot(settings)
	local R = { commands = {}, joins = {}, leaves = {}, steps = {}, chat = {}, privs = {}, forms = {}, fields = {} }
	local store = {}
	local fake = {}
	function fake.get_modpath(name) return H.root .. "mods/" .. name end
	function fake.register_privilege() end
	function fake.register_chatcommand(name, def) R.commands[name] = def end
	function fake.register_on_joinplayer(fn) R.joins[#R.joins + 1] = fn end
	function fake.register_on_leaveplayer(fn) R.leaves[#R.leaves + 1] = fn end
	function fake.register_globalstep(fn) R.steps[#R.steps + 1] = fn end
	function fake.register_node() end
	function fake.register_entity() end
	function fake.register_on_player_receive_fields(fn) R.fields[#R.fields + 1] = fn end
	function fake.chat_send_all(m) R.chat[#R.chat + 1] = m end
	function fake.chat_send_player(n, m) R.chat[#R.chat + 1] = n .. ": " .. m end
	function fake.colorize(_, t) return t end
	function fake.check_player_privs(name, privs)
		for p in pairs(privs) do if not (R.privs[name] and R.privs[name][p]) then return false end end
		return true
	end
	function fake.get_mod_storage()
		return { get_string = function(_, k) return store[k] or "" end, set_string = function(_, k, v) store[k] = v end }
	end
	function fake.string_to_pos() return { x = 0, y = 10, z = 0 } end
	function fake.pos_to_string() return "(0,10,0)" end
	function fake.emerge_area(_, _, cb) cb(nil, nil, 0) end
	function fake.bulk_set_node() end
	function fake.get_player_by_name() return nil end
	function fake.get_connected_players() return {} end
	function fake.show_formspec(name, form, spec) R.forms[#R.forms + 1] = { name = name, form = form, spec = spec } end
	function fake.add_entity() return nil end
	if settings then
		fake.settings = { get = function(_, key) return settings[key] end }
	end

	local saved = { core = _G.core, unchie = _G.unchie, vector = _G.vector }
	_G.core, _G.unchie, _G.vector = fake, nil, { round = function(p) return p end }
	for _, mod in ipairs({ "unchie_core", "unchie_platform", "unchie_lobby", "unchie_bots" }) do
		dofile(H.root .. "mods/" .. mod .. "/init.lua")
	end
	R.unchie = _G.unchie
	R.restore = function() _G.core, _G.unchie, _G.vector = saved.core, saved.unchie, saved.vector end

	function R.player(name) return { get_player_name = function() return name end } end
	function R.join(name) for _, fn in ipairs(R.joins) do fn(R.player(name)) end end
	function R.run(name, param) return R.commands.unchie.func(name, param) end
	return R
end

describe("Luanti glue (against a fake engine)", function()
	it("all mods load and publish the public API", function()
		local R = boot()
		local u = R.unchie
		R.restore()
		expect_true(u.registry and u.match and u.events and u.register_minigame and u.bots and u.lobby)
	end)

	it("a joining player becomes a participant in the lobby", function()
		local R = boot()
		R.join("alice")
		local n = #R.unchie.match:status().participants
		R.restore()
		expect_equal(n, 1)
	end)

	it("players without game_edit cannot start or reset a match", function()
		local R = boot()
		R.join("alice")
		local ok1 = R.run("alice", "start")
		local ok2 = R.run("alice", "reset")
		R.restore()
		expect_equal(ok1, false)
		expect_equal(ok2, false)
	end)

	it("players with game_edit can start a match once a game exists", function()
		local R = boot()
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		R.join("admin")
		local ok = R.run("admin", "start")
		local state = R.unchie.match:status().state
		R.restore()
		expect_true(ok)
		expect_equal(state, "countdown")
	end)

	it("the engine's game loop drives the match forward", function()
		local R = boot()
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		R.join("admin")
		R.unchie.match:configure({ countdown_s = 1, mode = "random", rounds = 1 })
		R.run("admin", "start")
		for _ = 1, 20 do for _, fn in ipairs(R.steps) do fn(0.1) end end
		local state = R.unchie.match:status().state
		R.restore()
		expect_equal(state, "playing")
	end)

	it("the setup form is only shown to game_edit players, and saves what they submit", function()
		local R = boot()
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		R.join("admin"); R.join("alice")
		local denied = R.run("alice", "setup")
		R.run("admin", "setup")
		-- a non-privileged player forging a form submission must not change the setup
		for _, fn in ipairs(R.fields) do fn(R.player("alice"), "unchie_lobby:setup", { save = "1", mode = "playlist", bot_count = "9", ["game:fixture:g"] = "true" }) end
		local untouched = R.unchie.match:get_config().mode
		for _, fn in ipairs(R.fields) do fn(R.player("admin"), "unchie_lobby:setup", { save = "1", mode = "playlist", bot_count = "9", ["game:fixture:g"] = "true" }) end
		local cfg = R.unchie.match:get_config()
		local forms = #R.forms
		R.restore()
		expect_equal(denied, false)
		expect_equal(forms, 1)
		expect_equal(untouched, "random")
		expect_equal(cfg.mode, "playlist")
		expect_equal(cfg.bot_count, 9)
	end)

	it("chunk mods can register chunks and minigames can generate maps through the public API", function()
		local R = boot()
		local C = dofile(H.root .. "tests/fixtures/chunks.lua")
		R.unchie.register_chunk(C.open("fixture:open", 1))
		R.unchie.register_chunk(C.free("fixture:free", 1))
		local layout = R.unchie.worldgen.generate({ cols = 3, rows = 3 }, "glue")
		local cells = layout and #layout.cells
		local has_chunks = R.unchie.chunks:count()
		R.restore()
		expect_equal(has_chunks, 2)
		expect_equal(cells, 9)
	end)

	it("the unchie_seed engine setting becomes the server seed, so matches are reproducible", function()
		local function first_match_seed(settings)
			local R = boot(settings)
			R.privs.admin = { game_edit = true }
			R.unchie.register_minigame(F.slow("fixture:g"))
			R.join("admin")
			R.run("admin", "start")
			local seed = R.unchie.match:status().seed
			R.restore()
			return seed
		end
		local a = first_match_seed({ unchie_seed = "my world" })
		local b = first_match_seed({ unchie_seed = "my world" })
		local c = first_match_seed({ unchie_seed = "other world" })
		expect_true(a ~= nil)
		expect_equal(a, b)
		expect_true(a ~= c)
	end)

	it("a blank unchie_seed setting is the same as not setting it", function()
		local R = boot({ unchie_seed = "" })
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		R.join("admin")
		local started = R.run("admin", "start")
		R.restore()
		expect_true(started)
	end)
end)
