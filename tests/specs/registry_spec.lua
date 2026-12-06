local H = dofile(UNCHIE_ROOT .. "tests/support/harness.lua")
local F = dofile(UNCHIE_ROOT .. "tests/fixtures/games.lua")

describe("Registering minigames", function()
	it("accepts a complete minigame and lists it in registration order", function()
		local s = H.new_session({ games = { F.slow("fixture:a"), F.slow("fixture:b") } })
		expect_equal(s.registry:list(), { "fixture:a", "fixture:b" })
	end)

	it("requires a human author so every game has a responsible designer", function()
		local s = H.new_session()
		local def = F.slow("fixture:anon")
		def.author = nil
		expect_error(function() s.registry:register(def) end, "author")
	end)

	it("rejects names that are not 'modname:game'", function()
		local s = H.new_session()
		local def = F.slow("just_a_name")
		expect_error(function() s.registry:register(def) end, "modname:game_name")
	end)

	it("rejects two games with the same name", function()
		local s = H.new_session({ games = { F.slow("fixture:dup") } })
		expect_error(function() s.registry:register(F.slow("fixture:dup")) end, "already registered")
	end)

	it("rejects a player range that makes no sense", function()
		local s = H.new_session()
		local def = F.needs_players("fixture:bad", 5, 2)
		expect_error(function() s.registry:register(def) end, "max_players")
	end)

	it("requires a create function", function()
		local s = H.new_session()
		local def = F.slow("fixture:nocreate")
		def.create = nil
		expect_error(function() s.registry:register(def) end, "create")
	end)
end)
