-- ADAPTER: block definitions for the lobby. Behaviour of the interactive blocks is deliberately
-- tiny: the customization block opens unchie_player's form, the league block shows the leaderboards.

local function structural(name, desc, def)
	def.description = desc
	def.diggable = false
	def.is_ground_content = false
	def.groups = { not_in_creative_inventory = 1 }
	core.register_node("unchie_lobby:" .. name, def)
end

structural("wall", "Cubicle wall", { tiles = { "unchie_lobby_wall.png" } })

-- Roofs let daylight in: the whole lobby sits inside a closed shell, so it would be pitch dark.
structural("roof", "Cubicle roof", {
	drawtype = "glasslike", tiles = { "unchie_lobby_roof.png" }, use_texture_alpha = "blend",
	paramtype = "light", sunlight_propagates = true,
})
structural("shell", "Lobby shell", { tiles = { "unchie_lobby_shell.png" }, light_source = 4 })
structural("shell_roof", "Lobby shell roof", {
	drawtype = "glasslike", tiles = { "unchie_lobby_shell_roof.png" }, use_texture_alpha = "blend",
	paramtype = "light", sunlight_propagates = true,
})

-- Cosmetic lava: a plain non-walkable block (no liquid flow or updates, so it costs nothing).
-- Touching it is handled by the lobby rules (back to your cubicle), so it never hurts.
structural("lava", "Lobby lava", {
	tiles = { "unchie_lobby_lava.png" }, walkable = false, pointable = false, buildable_to = false,
	light_source = 10, damage_per_second = 0, post_effect_color = { a = 150, r = 255, g = 90, b = 0 },
	move_resistance = 2,
})

-- The floor of the main area, walkways and cubicles. (Registered here since the world builder needs it.)
structural("floor", "Lobby floor", { tiles = { "unchie_lobby_floor.png" }, light_source = 5 })

local function set_infotext(pos, text)
	core.get_meta(pos):set_string("infotext", text)
end

structural("customize", "Customization block", {
	tiles = { "unchie_lobby_customize.png" }, light_source = 8,
	on_construct = function(pos) set_infotext(pos, "Customization: skin and name colour (right-click)") end,
	on_rightclick = function(_, _, clicker)
		if clicker and clicker:is_player() and unchie.player then
			unchie.player.open_customizer(clicker:get_player_name())
		end
	end,
})

structural("league", "League block", {
	tiles = { "unchie_lobby_league.png" }, light_source = 8,
	on_construct = function(pos) set_infotext(pos, "League: leaderboards (right-click)") end,
	on_rightclick = function(_, _, clicker)
		if clicker and clicker:is_player() then
			core.chat_send_player(clicker:get_player_name(), unchie.leaderboard:text())
		end
	end,
})

structural("bed", "Bed (cosmetic)", {
	drawtype = "nodebox", paramtype = "light", paramtype2 = "facedir",
	tiles = { "unchie_lobby_bed.png" },
	node_box = { type = "fixed", fixed = { { -0.5, -0.5, -0.5, 0.5, -0.1, 0.5 } } },
	selection_box = { type = "fixed", fixed = { { -0.5, -0.5, -0.5, 0.5, -0.1, 0.5 } } },
})

structural("sign", "Sign: go to the main area", {
	drawtype = "nodebox", paramtype = "light", paramtype2 = "facedir",
	tiles = { "unchie_lobby_wall.png", "unchie_lobby_wall.png", "unchie_lobby_wall.png",
		"unchie_lobby_wall.png", "unchie_lobby_wall.png", "unchie_lobby_sign.png" },
	-- a board against the +Z side of the cell; facedir turns it to face into the room
	node_box = { type = "fixed", fixed = { { -0.5, -0.3, 0.4, 0.5, 0.4, 0.5 } } },
	selection_box = { type = "fixed", fixed = { { -0.5, -0.3, 0.4, 0.5, 0.4, 0.5 } } },
	on_construct = function(pos) set_infotext(pos, "Go to the main area") end,
})
