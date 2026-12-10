local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local api = dofile(UNCHIE_ROOT .. "mods/unchie_lobby/src/api.lua")(function(name)
	return dofile(UNCHIE_ROOT .. "mods/unchie_lobby/src/" .. name .. ".lua")
end)
local Plan = api.Plan

local function rng_from(seed)
	local s = seed
	return function(n) s = (s * 1103515245 + 12345) % 2147483648; return (s % n) + 1 end
end
local function new_lobby(seed) return api.Lobby.new({ rng = rng_from(seed or 5) }) end
local function at(x, y, z) return { x = x, y = y, z = z } end

describe("Lobby rules: no hitting", function()
	it("nobody can hit anyone while they are in the lobby", function()
		local l = new_lobby()
		expect_true(not l:can_hit(at(0, 0, 0), at(3, 0, 3)))
	end)

	it("a hit is blocked if only the victim is in the lobby", function()
		local l = new_lobby()
		expect_true(not l:can_hit(at(900, 0, 900), at(0, 0, 0)))
	end)

	it("a hit is blocked if only the attacker is in the lobby", function()
		local l = new_lobby()
		expect_true(not l:can_hit(at(0, 0, 0), at(900, 0, 900)))
	end)

	it("a hit from something we cannot locate onto a lobby player is blocked", function()
		expect_true(not new_lobby():can_hit(nil, at(0, 0, 0)))
	end)

	it("outside the lobby (in a minigame arena) hitting is left to the minigame", function()
		expect_true(new_lobby():can_hit(at(900, 0, 900), at(901, 0, 900)))
	end)
end)

describe("Lobby rules: lava sends you home", function()
	it("touching the lava is detected, standing on the floor is not", function()
		local l = new_lobby()
		expect_true(l:touched_lava(at(5, -8, 5)))
		expect_true(not l:touched_lava(at(5, Plan.STAND_Y, 5)))
	end)

	it("you reappear in your own cubicle, facing the door", function()
		local l = new_lobby()
		local r = l:enter("alice")
		local p = l:respawn_point("alice")
		expect_equal(p.x, r.center.x); expect_equal(p.z, r.center.z); expect_equal(p.y, Plan.STAND_Y)
		expect_equal(p.yaw, r.yaw)
	end)

	it("two players fall into the lava and each lands in their own cubicle", function()
		local l = new_lobby()
		l:enter("a"); l:enter("b")
		local pa, pb = l:respawn_point("a"), l:respawn_point("b")
		expect_true(pa.x ~= pb.x or pa.z ~= pb.z)
	end)

	it("without a cubicle (lobby full) you land in the main area instead", function()
		local l = new_lobby()
		for i = 1, 72 do l:enter("p" .. i) end
		l:enter("late")
		local p = l:respawn_point("late")
		expect_equal(p.x, 0); expect_equal(p.z, 0)
	end)

	it("you cannot respawn into a cubicle that went away with its owner", function()
		local l = new_lobby()
		l:enter("gone"); l:leave("gone")
		local p = l:respawn_point("gone")
		expect_equal(p.x, 0); expect_equal(p.z, 0)
	end)
end)

-- Moves a point toward a target like the adapter does (constant speed).
local function advance(pos, t, speed, dt)
	local dx, dz = t.x - pos.x, t.z - pos.z
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 0.001 then return end
	local step = math.min(len, speed * dt)
	pos.x, pos.z = pos.x + dx / len * step, pos.z + dz / len * step
end

describe("Lobby rules: bots leave their cubicle and roam the main area", function()
	it("a bot walks out of its cubicle and into the main area, then keeps wandering inside it", function()
		for seed = 1, 5 do
			local l = new_lobby(seed)
			for i = 1, 20 do l:enter("bot:" .. i) end
			for i = 1, 20 do
				local id = "bot:" .. i
				local r = l:resident(id)
				local pos = at(r.center.x, Plan.STAND_Y, r.center.z)
				local hub = l.plan:hub_box()
				local reached, steps = false, 0
				while steps < 6000 do
					steps = steps + 1
					local t = l:bot_target(id, pos, 0.2)
					if t then advance(pos, t, 3, 0.2) end
					if pos.x >= hub.x1 and pos.x <= hub.x2 and pos.z >= hub.z1 and pos.z <= hub.z2 then reached = true; break end
				end
				expect_true(reached, id .. " never reached the main area")
			end
		end
	end)

	it("once in the main area a bot only moves randomly inside it", function()
		local l = new_lobby(2)
		local r = l:enter("bot:1")
		local pos = at(r.center.x, Plan.STAND_Y, r.center.z)
		local hub = l.plan:hub_box()
		local entered, distinct, last = false, {}, nil
		for _ = 1, 8000 do
			local t = l:bot_target("bot:1", pos, 0.2)
			if t then advance(pos, t, 3, 0.2) end
			local inside = pos.x >= hub.x1 and pos.x <= hub.x2 and pos.z >= hub.z1 and pos.z <= hub.z2
			if inside then entered = true end
			if entered then
				expect_true(inside, "left the main area again at " .. pos.x .. "," .. pos.z)
				local key = math.floor(pos.x / 4) .. "," .. math.floor(pos.z / 4)
				distinct[key] = true
			end
		end
		local n = 0
		for _ in pairs(distinct) do n = n + 1 end
		expect_true(n >= 8, "bot barely moved around the main area (" .. n .. " areas visited)")
	end)

	it("a bot that fell in the lava starts its walk over from the cubicle", function()
		local l = new_lobby()
		local r = l:enter("bot:1")
		local pos = at(r.center.x, Plan.STAND_Y, r.center.z)
		for _ = 1, 500 do local t = l:bot_target("bot:1", pos, 0.2); if t then advance(pos, t, 3, 0.2) end end
		expect_equal(l.walkers["bot:1"]:stage(), "wandering")
		l:respawn_point("bot:1")
		expect_equal(l.walkers["bot:1"]:stage(), "leaving")
	end)

	it("a bot with no cubicle has nowhere to walk from and stands still", function()
		expect_equal(new_lobby():bot_target("bot:ghost", at(0, 0, 0), 0.2), nil)
	end)
end)

describe("Lobby rules: cubicles come and go with the roster", function()
	it("a cubicle is created for each joiner and removed when they leave", function()
		local l = new_lobby()
		l:enter("alice"); l:enter("bob")
		expect_equal(l.plan:count(), 2)
		local released = l:leave("alice")
		expect_true(released and #released.clear > 0)
		expect_equal(l:resident("alice"), nil)
		expect_true(l:resident("bob") ~= nil)
	end)
end)
