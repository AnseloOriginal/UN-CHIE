local Sim = dofile(UNCHIE_ROOT .. "tests/support/lobby_sim.lua")
local Plan = dofile(UNCHIE_ROOT .. "mods/unchie_lobby/src/plan.lua")

-- a small seedable rng with the injected-rng contract: n -> integer in 1..n
local function rng_from(seed)
	local s = seed
	return function(n)
		s = (s * 1103515245 + 12345) % 2147483648
		return (s % n) + 1
	end
end

local function new_plan(seed) return Plan.new({ rng = rng_from(seed or 1) }) end

local function build_world(plan)
	local w = Sim.new()
	Sim.fill(w, "floor", plan:hub_box())
	return w
end

describe("Lobby plan: cubicles", function()
	it("has room for 72 cubicles around the main area", function()
		expect_equal(new_plan():capacity(), 72)
	end)

	it("gives every resident its own cubicle, and refuses politely when full", function()
		local p = new_plan()
		local seen = {}
		for i = 1, 72 do
			local r = assert(p:assign("p" .. i))
			local key = r.slot.i .. "," .. r.slot.j
			expect_true(not seen[key], "slot reused: " .. key)
			seen[key] = true
		end
		local r, err = p:assign("one-too-many")
		expect_equal(r, nil)
		expect_equal(err, "full")
	end)

	it("assigning twice returns the same cubicle", function()
		local p = new_plan()
		local a, b = p:assign("alice"), p:assign("alice")
		expect_true(a == b)
		expect_equal(p:count(), 1)
	end)

	it("fills the cubicles nearest the main area first", function()
		local p = new_plan()
		local r = p:assign("first")
		expect_equal(math.max(math.abs(r.slot.i), math.abs(r.slot.j)), 4)
	end)

	it("a cubicle has a customization block, a league block, a bed and a sign inside its walls", function()
		local r = new_plan():assign("a")
		for _, name in ipairs({ "customize", "league", "bed", "sign" }) do
			local t = r.tools[name]
			expect_true(t, name .. " missing")
			expect_true(math.abs(t.x - r.center.x) <= 2 and math.abs(t.z - r.center.z) <= 2, name .. " is outside the cubicle interior")
		end
	end)
end)

describe("Lobby plan: every cubicle leads to the main area", function()
	for seed = 1, 6 do
		it("with seed " .. seed .. ", all 72 residents can walk from their bed to the hub, through their door", function()
			local p = new_plan(seed)
			local w = build_world(p)
			for i = 1, 72 do Sim.apply_resident(w, p:assign("p" .. i)) end
			for _, r in pairs(p.residents) do
				expect_true(Sim.walkable(w, r.center.x, r.center.z, 0, 0), "cannot reach the hub from slot " .. r.slot.i .. "," .. r.slot.j)
			end
		end)
	end

	it("the doorway is open and the rest of the cubicle wall is solid", function()
		local p = new_plan()
		local r = p:assign("a")
		local w = build_world(p)
		Sim.apply_resident(w, r)
		local cx, cz = r.center.x, r.center.z
		-- the three nodes of the door, at head and foot height
		local f = r.dir
		local right = { x = f.z, z = -f.x }
		for u = -1, 1 do
			local x, z = cx + right.x * u + f.x * 3, cz + right.z * u + f.z * 3
			expect_true(not Sim.get(w, x, 0, z) and not Sim.get(w, x, 1, z), "door blocked at u=" .. u)
		end
		-- the wall beside the door, and the wall opposite, are solid
		expect_equal(Sim.get(w, cx + right.x * 2 + f.x * 3, 0, cz + right.z * 2 + f.z * 3), "wall")
		expect_equal(Sim.get(w, cx - f.x * 3, 1, cz - f.z * 3), "wall")
	end)

	it("the bot route stays on floor and never passes through a wall", function()
		local p = new_plan(3)
		local w = build_world(p)
		for i = 1, 72 do Sim.apply_resident(w, p:assign("p" .. i)) end
		for _, r in pairs(p.residents) do
			local px, pz = r.center.x, r.center.z
			for _, wp in ipairs(r.waypoints) do
				local steps = math.max(math.abs(wp.x - px), math.abs(wp.z - pz))
				for s = 0, steps do
					local x = px + (wp.x - px) * s / steps
					local z = pz + (wp.z - pz) * s / steps
					x, z = math.floor(x + 0.5), math.floor(z + 0.5)
					expect_equal(Sim.get(w, x, -1, z), "floor", "off the floor at " .. x .. "," .. z)
					expect_true(not Sim.get(w, x, 0, z), "wall in the route at " .. x .. "," .. z)
				end
				px, pz = wp.x, wp.z
			end
		end
	end)

	it("the walkway from a far cubicle is random: different seeds give different routes", function()
		local routes = {}
		for seed = 1, 25 do
			local p = new_plan(seed)
			for i = 1, 71 do p:assign("p" .. i) end
			local r = p:assign("last")
			local parts = {}
			for _, c in ipairs(r.path) do parts[#parts + 1] = c[1] .. "," .. c[2] end
			routes[table.concat(parts, ">")] = true
		end
		local n = 0
		for _ in pairs(routes) do n = n + 1 end
		expect_true(n >= 2, "all 25 seeds produced the same walkway")
	end)
end)

describe("Lobby plan: a leaving player's cubicle disappears", function()
	it("release clears the whole cubicle and frees the slot for the next player", function()
		local p = new_plan()
		local w = build_world(p)
		local r = p:assign("alice")
		Sim.apply_resident(w, r)
		expect_equal(Sim.get(w, r.center.x, Plan.ROOF_Y, r.center.z), "roof")   -- it was really built
		Sim.apply_release(w, p:release("alice"))
		-- nothing of the cubicle is left
		local b = r.cubicle_box
		for x = b.x1, b.x2 do for y = b.y1, b.y2 do for z = b.z1, b.z2 do
			expect_equal(Sim.get(w, x, y, z), nil, "left over at " .. x .. "," .. y .. "," .. z)
		end end end
		expect_equal(p:get("alice"), nil)
		expect_equal(p:count(), 0)
	end)

	it("a freed cubicle can be given to someone else, even when the lobby was full", function()
		local p = new_plan()
		for i = 1, 72 do p:assign("p" .. i) end
		expect_equal(select(2, p:assign("extra")), "full")
		local freed = p:get("p10").slot
		p:release("p10")
		local again = assert(p:assign("extra"))
		expect_equal(again.slot, freed, "the only free slot is the one that was released")
	end)

	it("leaving does not cut anyone else off, even where walkways are shared", function()
		for seed = 1, 6 do
			local p = new_plan(seed)
			local w = build_world(p)
			for i = 1, 72 do Sim.apply_resident(w, p:assign("p" .. i)) end
			-- half of the residents leave, one by one
			for i = 1, 72, 2 do Sim.apply_release(w, p:release("p" .. i)) end
			for _, r in pairs(p.residents) do
				expect_true(Sim.walkable(w, r.center.x, r.center.z, 0, 0), "seed " .. seed .. ": slot " .. r.slot.i .. "," .. r.slot.j .. " was cut off")
			end
		end
	end)

	it("after everyone has left, only the main area is left standing", function()
		local p = new_plan()
		local w = build_world(p)
		for i = 1, 20 do Sim.apply_resident(w, p:assign("p" .. i)) end
		for i = 1, 20 do Sim.apply_release(w, p:release("p" .. i)) end
		local expected = build_world(p)
		local a, b = 0, 0
		for key in pairs(w.nodes) do a = a + 1; expect_equal(w.nodes[key], expected.nodes[key], "stray block at " .. key) end
		for _ in pairs(expected.nodes) do b = b + 1 end
		expect_equal(a, b)
	end)

	it("releasing someone who has no cubicle is harmless", function()
		expect_equal(new_plan():release("nobody"), nil)
	end)
end)

describe("Lobby plan: volume, lava and the main area", function()
	it("the lobby volume ends at the shell walls", function()
		local p = new_plan()
		expect_true(p:contains(0, 0, 0))
		expect_true(not p:contains(200, 0, 0))
		expect_true(not p:contains(0, 50, 0))
	end)

	it("lava is the bottom of the volume: standing on the floor is safe, sinking in is not", function()
		local p = new_plan()
		expect_true(not p:in_lava(0, Plan.STAND_Y, 0))
		expect_true(not p:in_lava(0, -5, 0))
		expect_true(p:in_lava(0, -8, 0))
		expect_true(not p:in_lava(500, -8, 0), "outside the lobby is not lava")
	end)

	it("the lava pool sits between the red floor and the open air, under every walkway", function()
		local ops = new_plan():shell()
		local lava
		for _, op in ipairs(ops) do if op.node == "lava" then lava = op.box end end
		expect_true(lava)
		expect_true(lava.y2 < Plan.FLOOR_Y - 3, "lava must be well below the floating floors")
		local e = new_plan().half_extent
		expect_true(lava.x1 <= -e and lava.x2 >= e and lava.z1 <= -e and lava.z2 >= e)
	end)

	it("the shell is a red box around everything", function()
		local p = new_plan()
		local walls = 0
		for _, op in ipairs(p:shell()) do if op.node == "shell" or op.node == "shell_roof" then walls = walls + 1 end end
		expect_equal(walls, 6)
	end)

	it("the main-area wander rectangle is inside the hub", function()
		local p = new_plan()
		local r, hub = p:wander_rect(), p:hub_box()
		expect_true(r.x1 > hub.x1 and r.x2 < hub.x2 and r.z1 > hub.z1 and r.z2 < hub.z2)
	end)
end)
