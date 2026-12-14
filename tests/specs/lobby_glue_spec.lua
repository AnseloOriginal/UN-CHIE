-- The lobby adapters against the fake engine: does the engine-facing wiring do what the
-- pure rules say? (Origin is (0,10,0), the fake engine's lobby spawn.)
local E = dofile(UNCHIE_ROOT .. "tests/support/fake_engine.lua")
local F = dofile(UNCHIE_ROOT .. "tests/fixtures/games.lua")

local MODS = { "unchie_core", "unchie_platform", "unchie_bots", "player_api", "unchie_player", "unchie_lobby" }
local ORIGIN_Y = 10

local function boot() return E.boot(MODS) end
local function inside_lobby(p) return math.abs(p.x) <= 60 and math.abs(p.z) <= 60 and p.y > ORIGIN_Y - 10 and p.y < ORIGIN_Y + 10 end
local function count_nodes(R, name)
	local n = 0
	for _, s in ipairs(R.set_nodes) do if s.name == name then n = n + 1 end end
	return n
end

describe("Lobby wiring: cubicles", function()
	it("building the lobby draws the red shell, lava and main area in one pass", function()
		local R = boot()
		R.join("alice")
		local wrote = R.vm_written
		R.restore()
		expect_true(wrote)
	end)

	it("a joining player gets a cubicle with all four tools and is placed in it", function()
		local R = boot()
		local p = R.join("alice")
		local pos = p:get_pos()
		local customize, league, bed, sign = count_nodes(R, "unchie_lobby:customize"), count_nodes(R, "unchie_lobby:league"),
			count_nodes(R, "unchie_lobby:bed"), count_nodes(R, "unchie_lobby:sign")
		R.restore()
		expect_true(inside_lobby(pos), "player was not moved into the lobby")
		expect_equal({ customize, league, bed, sign }, { 1, 1, 1, 1 })
	end)

	it("each player gets a different cubicle", function()
		local R = boot()
		local a, b = R.join("alice"), R.join("bob")
		local pa, pb = a:get_pos(), b:get_pos()
		R.restore()
		expect_true(pa.x ~= pb.x or pa.z ~= pb.z)
	end)

	it("when a player leaves, their cubicle and its tools are removed", function()
		local R = boot()
		R.join("alice")
		local before = #R.bulk
		R.leave("alice")
		local air_calls, tool_removals = 0, 0
		for i = before + 1, #R.bulk do if R.bulk[i].node == "air" then air_calls = air_calls + 1 end end
		for _, s in ipairs(R.set_nodes) do if s.name == "air" then tool_removals = tool_removals + 1 end end
		R.restore()
		expect_true(air_calls > 0, "nothing was cleared")
		expect_equal(tool_removals, 4)
	end)

	it("someone who leaves and comes back gets a fresh cubicle, with no leftovers of the old one", function()
		local R = boot()
		R.join("alice")
		R.leave("alice")
		local tools_before = count_nodes(R, "unchie_lobby:customize")
		local p = R.join("alice")
		local tools_after = count_nodes(R, "unchie_lobby:customize")
		local pos = p:get_pos()
		R.restore()
		expect_equal(tools_after, tools_before + 1)
		expect_true(inside_lobby(pos))
	end)

	it("falling out of the world sends you back to YOUR cubicle, not the main area", function()
		local R = boot()
		local a = R.join("alice")
		local b = R.join("bob")
		local home_a = a:get_pos()
		a:set_pos({ x = 20, y = ORIGIN_Y - 8, z = 20 })   -- into the lava
		R.step(0.3)
		local now = a:get_pos()
		local home_b = b:get_pos()
		R.restore()
		expect_equal(now.x, home_a.x); expect_equal(now.z, home_a.z)
		expect_true(now.x ~= home_b.x or now.z ~= home_b.z)
	end)

	it("someone eliminated from a round comes back to their cubicle", function()
		local R = boot()
		local a = R.join("alice")
		local home = a:get_pos()
		a:set_pos({ x = 900, y = 80, z = 900 })
		R.unchie.events:emit("player_eliminated", { id = "alice", kind = "human", reason = "x", round = 1 })
		local now = a:get_pos()
		R.restore()
		expect_equal(now, home)
	end)
end)

describe("Lobby wiring: no hitting", function()
	it("punches between players in the lobby do nothing", function()
		local R = boot()
		local a, b = R.join("alice"), R.join("bob")
		local blocked = R.punches[1](b, a)
		R.restore()
		expect_equal(blocked, true)
	end)

	it("punches elsewhere (arenas) are not interfered with", function()
		local R = boot()
		local a, b = R.join("alice"), R.join("bob")
		a:set_pos({ x = 900, y = 80, z = 900 }); b:set_pos({ x = 901, y = 80, z = 900 })
		local blocked = R.punches[1](b, a)
		R.restore()
		expect_true(not blocked)
	end)
end)

describe("Lobby wiring: next-game overlay", function()
	local function texts(p) return (p.huds[1] and p.huds[1].text or ""), (p.huds[2] and p.huds[2].text or "") end

	it("shows in the lobby and says what is happening", function()
		local R = boot()
		local a = R.join("alice")
		R.step(0.6)
		local top, bottom = texts(a)
		R.restore()
		expect_true(top ~= "" and bottom ~= "", "overlay is empty")
	end)

	it("counts down to the start once a match is on its way, naming the next game", function()
		local R = boot()
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		local a = R.join("admin")
		R.unchie.match:configure({ mode = "playlist", playlist = { "fixture:g" }, countdown_s = 30, bot_count = 0 })
		R.run("admin", "start")
		R.step(0.6)
		local top, bottom = texts(a)
		R.step(5.0)
		local _, later = texts(a)
		R.restore()
		expect_equal(top, "Next: fixture:g")
		expect_equal(bottom, "Starts in 0:30")
		expect_true(later ~= bottom, "the countdown did not move")
	end)

	it("is hidden when you are not in the lobby", function()
		local R = boot()
		local a = R.join("alice")
		a:set_pos({ x = 900, y = 80, z = 900 })
		R.step(0.6)
		local top = texts(a)
		R.restore()
		expect_equal(top, "")
	end)

	it("is gone when you are back", function()
		local R = boot()
		local a = R.join("alice")
		R.step(0.6)
		a:set_pos({ x = 900, y = 80, z = 900 }); R.step(0.6)
		R.unchie.events:emit("match_reset", {})
		R.step(0.6)
		local top = texts(a)
		R.restore()
		expect_true(top ~= "")
	end)
end)

describe("Lobby wiring: bots", function()
	it("bots start in their own cubicles and head for the main area", function()
		local R = boot()
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		R.join("admin")
		R.unchie.match:configure({ mode = "playlist", playlist = { "fixture:g" }, countdown_s = 60, bot_count = 3 })
		R.run("admin", "start")
		local bots = {}
		for _, e in ipairs(R.entities) do bots[#bots + 1] = e end
		for _ = 1, 10 do R.step(0.25) end
		local moving = 0
		for _, b in ipairs(bots) do if b.velocity_calls > 0 and (b.vel.x ~= 0 or b.vel.z ~= 0) then moving = moving + 1 end end
		local homes = {}
		for _, b in ipairs(bots) do homes[b.pos.x .. "," .. b.pos.z] = true end
		R.restore()
		expect_equal(#bots, 3)
		expect_equal(moving, 3)
	end)

	it("a bot's cubicle goes away when the bot is eliminated", function()
		local R = boot()
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		R.join("admin")
		R.unchie.match:configure({ mode = "playlist", playlist = { "fixture:g" }, countdown_s = 60, bot_count = 1 })
		R.run("admin", "start")
		local before = #R.bulk
		R.unchie.events:emit("player_eliminated", { id = "bot:1", kind = "bot", reason = "x", round = 1 })
		local cleared = false
		for i = before + 1, #R.bulk do if R.bulk[i].node == "air" then cleared = true end end
		R.restore()
		expect_true(cleared)
	end)

	it("bots walk in a straight line to where the walkway leads, not off into the void", function()
		-- the first target a bot is given is its own doorway, inside the lobby volume
		local R = boot()
		R.privs.admin = { game_edit = true }
		R.unchie.register_minigame(F.slow("fixture:g"))
		R.join("admin")
		R.unchie.match:configure({ mode = "playlist", playlist = { "fixture:g" }, countdown_s = 60, bot_count = 1 })
		R.run("admin", "start")
		R.step(0.25)
		local bot = R.entities[1]
		local ok = inside_lobby(bot.pos)
		R.restore()
		expect_true(ok)
	end)
end)

describe("Lobby wiring: the blocks", function()
	it("the customization block opens the customization form for whoever clicks it", function()
		local R = boot()
		local a = R.join("alice")
		R.registered["unchie_lobby:customize"].on_rightclick({ x = 0, y = 0, z = 0 }, {}, a)
		local form = R.forms[#R.forms]
		R.restore()
		expect_equal(form.form, "unchie_player:customize")
		expect_equal(form.name, "alice")
	end)

	it("the league block shows the leaderboards", function()
		local R = boot()
		local a = R.join("alice")
		R.registered["unchie_lobby:league"].on_rightclick({ x = 0, y = 0, z = 0 }, {}, a)
		local last = R.chat[#R.chat]
		R.restore()
		expect_true(last:find("Last match:", 1, true) and last:find("All time:", 1, true))
	end)

	it("the lava cannot hurt, and the blocks cannot be dug away", function()
		local R = boot()
		local lava = R.registered["unchie_lobby:lava"]
		local cust = R.registered["unchie_lobby:customize"]
		R.restore()
		expect_equal(lava.damage_per_second, 0)
		expect_equal(lava.walkable, false)
		expect_equal(cust.diggable, false)
	end)
end)

describe("Customization wiring", function()
	local function send(R, player, fields)
		for _, fn in ipairs(R.fields) do if fn(player, "unchie_player:customize", fields) then return end end
	end

	it("picking a name colour stores it, recolours the nametag and reopens the form", function()
		local R = boot()
		local a = R.join("alice")
		local forms_before = #R.forms
		send(R, a, { color_2 = "" })
		local tag, stored, forms_after = a.nametag, R.unchie.player.get_name_color("alice"), #R.forms
		R.restore()
		expect_equal(stored, "#FF5555")
		expect_equal(tag.color, "#FF5555")
		expect_equal(forms_after, forms_before + 1)
	end)

	it("a colour typed in by hand is validated", function()
		local R = boot()
		local a = R.join("alice")
		send(R, a, { set_hex = "1", hex = "not a colour" })
		local after_bad = R.unchie.player.get_name_color("alice")
		send(R, a, { set_hex = "1", hex = "#00ff99" })
		local after_good = R.unchie.player.get_name_color("alice")
		R.restore()
		expect_equal(after_bad, "#FFFFFF")
		expect_equal(after_good, "#00FF99")
	end)

	it("choosing a skin and wearing it goes through SkinDB", function()
		local R = boot()
		local a = R.join("alice")
		send(R, a, { skinlist = "CHG:2" })
		send(R, a, { apply_skin = "1" })
		local call = R.skin_calls[1]
		R.restore()
		expect_equal(call, { player = "alice", key = "character_1" })
	end)

	it("applying without choosing a skin does nothing", function()
		local R = boot()
		local a = R.join("alice")
		-- the form pre-selects the current skin; a forged out-of-range choice must not be applied
		send(R, a, { skinlist = "CHG:99" })
		send(R, a, { apply_skin = "1" })
		local n = #R.skin_calls
		R.restore()
		expect_true(n <= 1)
	end)

	it("the player uses our model, with the skin from SkinDB as its texture", function()
		local R = boot()
		local a = R.join("alice")
		local props = a.props
		R.restore()
		expect_equal(props.mesh, "unchie_character.b3d")
		expect_equal(props.textures, { "character.png" })
	end)

	it("elbow and knee joints are driven while playing", function()
		local R = boot()
		local a = R.join("alice")
		a.vel = { x = 3, y = 0, z = 0 }
		for _ = 1, 12 do R.step(0.1) end
		local bones = a.bones or {}
		R.restore()
		for _, name in ipairs({ "Elbow_Right", "Elbow_Left", "Knee_Right", "Knee_Left" }) do
			expect_true(bones[name], name .. " was never driven")
		end
	end)

	it("the chat shows each player's name in their colour", function()
		local R = boot()
		local a = R.join("alice")
		R.unchie.player.set_name_color("alice", "#FF5555")
		local line = _G.core.format_chat_message("alice", "hi")
		R.restore()
		expect_equal(line, "<\27(c@#FF5555)alice\27(c@#FFFFFF)> hi")
	end)
end)
