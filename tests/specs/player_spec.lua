local P = UNCHIE_ROOT .. "mods/unchie_player/"
local Appearance = dofile(P .. "src/appearance.lua")
local Pose = dofile(P .. "src/pose.lua")
local Form = dofile(P .. "src/form.lua")(Appearance)

describe("Player customization: name colour", function()
	it("accepts #RRGGBB in any case, with or without the #", function()
		expect_equal(Appearance.normalize_color("#ff8800"), "#FF8800")
		expect_equal(Appearance.normalize_color("33cc66"), "#33CC66")
	end)

	it("rejects anything else", function()
		for _, bad in ipairs({ "", "red", "#12345", "#1234567", "#GGGGGG", "#12 456", "\27(c@#ff0000)", 12 }) do
			expect_equal(Appearance.normalize_color(bad), nil, "accepted: " .. tostring(bad))
		end
		expect_equal(Appearance.normalize_color(nil), nil)
	end)

	it("survives being saved and loaded", function()
		local a = { name_color = "#A96BFF" }
		expect_equal(Appearance.parse(Appearance.serialize(a)), a)
	end)

	it("a new player, or corrupt saved data, gets the default instead of an error", function()
		for _, junk in ipairs({ "", "garbage", "v1;color=nope", "v2;color=#FF0000", "v1;" }) do
			expect_equal(Appearance.parse(junk).name_color, Appearance.DEFAULT_COLOR)
		end
		expect_equal(Appearance.parse(nil).name_color, Appearance.DEFAULT_COLOR)
	end)

	it("saving never writes an invalid colour", function()
		expect_equal(Appearance.serialize({ name_color = "javascript:alert(1)" }), "v1;color=#FFFFFF")
	end)

	it("every palette colour is valid and they are all different", function()
		local seen = {}
		for _, c in ipairs(Appearance.PALETTE) do
			expect_equal(Appearance.normalize_color(c[2]), c[2])
			expect_true(not seen[c[2]], "duplicate " .. c[2])
			seen[c[2]] = true
		end
	end)

	it("colorize wraps text in the engine's colour escapes and resets after", function()
		expect_equal(Appearance.colorize("#ff0000", "Bob"), "\27(c@#FF0000)Bob\27(c@#FFFFFF)")
	end)
end)

describe("Player customization: form", function()
	local skins = {
		{ key = "character", name = "Sam" },
		{ key = "character_1", name = "Crimson", preview = "character_1.png" },
	}
	local function state(extra)
		local st = { name = "alice", color = "#FFFFFF", skins = skins, selected = 2, current = "character" }
		for k, v in pairs(extra or {}) do st[k] = v end
		return st
	end

	it("shows every skin by name and marks the one being worn", function()
		local f = Form.build(state())
		expect_true(f:find("Sam  (current)", 1, true))
		expect_true(f:find("Crimson", 1, true))
	end)

	it("shows a preview of the highlighted skin", function()
		expect_true(Form.build(state()):find("image[", 1, true))
		expect_true(not Form.build(state({ selected = 1 })):find("image[", 1, true), "Sam has no preview texture here")
	end)

	it("does not break out of the form when a name or skin contains formspec syntax", function()
		local f = Form.build(state({ skins = { { key = "x", name = "A];button[0,0;1,1;evil;hax" } } }))
		expect_true(f:find("A\\];button\\[0\\,0", 1, true) or f:find("A\\]\\;button\\[", 1, true), "skin name not escaped")
	end)

	it("clicking a palette colour picks that colour", function()
		local a = Form.parse({ color_2 = "" }, 2)
		expect_equal(a, { type = "color", value = Appearance.PALETTE[2][2] })
	end)

	it("typing a valid hex colour sets it; an invalid one is reported, not applied", function()
		expect_equal(Form.parse({ set_hex = "1", hex = "#00ff99" }, 2), { type = "color", value = "#00FF99" })
		expect_equal(Form.parse({ set_hex = "1", hex = "bananas" }, 2), { type = "bad_color" })
	end)

	it("selecting a skin and applying it", function()
		expect_equal(Form.parse({ skinlist = "CHG:2" }, 2), { type = "select", index = 2 })
		expect_equal(Form.parse({ apply_skin = "1" }, 2), { type = "apply" })
	end)

	it("a forged skin selection outside the list is ignored", function()
		for _, bad in ipairs({ "CHG:0", "CHG:3", "CHG:-1", "CHG:99999", "CHG:abc", "x" }) do
			expect_equal(Form.parse({ skinlist = bad }, 2), nil, bad)
		end
	end)

	it("closing the form does nothing", function()
		expect_equal(Form.parse({ quit = "true" }, 2), nil)
		expect_equal(Form.parse({}, 2), nil)
	end)
end)

describe("Player model: elbow and knee joints", function()
	it("standing still: arms relaxed with a slight elbow bend, knees straight", function()
		local j = Pose.joints(0, 0)
		expect_equal(j.knee_right, 0); expect_equal(j.knee_left, 0)
		expect_true(j.elbow_right ~= 0 and j.elbow_left ~= 0)
	end)

	it("elbows only ever bend forward and knees only ever bend backward, never hyper-extend", function()
		for step = 0, 200 do
			for _, speed in ipairs({ 0, 1, 2.5, 4, 9 }) do
				local j = Pose.joints(step * 0.037, speed)
				expect_true(j.elbow_right * Pose.ELBOW_SIGN >= 0 and j.elbow_left * Pose.ELBOW_SIGN >= 0, "elbow bent the wrong way")
				expect_true(j.knee_right * Pose.KNEE_SIGN >= 0 and j.knee_left * Pose.KNEE_SIGN >= 0, "knee bent the wrong way")
				expect_true(math.abs(j.elbow_right) <= Pose.ELBOW_MAX and math.abs(j.elbow_left) <= Pose.ELBOW_MAX)
				expect_true(math.abs(j.knee_right) <= Pose.KNEE_MAX and math.abs(j.knee_left) <= Pose.KNEE_MAX)
			end
		end
	end)

	it("walking bends the knees, and the legs alternate", function()
		local right_max, left_max, both_bent = 0, 0, false
		for step = 0, 100 do
			local j = Pose.joints(step * Pose.CYCLE_S / 100, 4)
			right_max = math.max(right_max, math.abs(j.knee_right))
			left_max = math.max(left_max, math.abs(j.knee_left))
			if math.abs(j.knee_right) > 30 and math.abs(j.knee_left) > 30 then both_bent = true end
		end
		expect_true(right_max > 30 and left_max > 30, "knees barely bend while walking")
		expect_true(not both_bent, "both knees fully bent at once")
	end)

	it("bone names match the model", function()
		local r = Pose.bone_rotations(0.3, 3)
		for _, bone in ipairs({ "Elbow_Right", "Elbow_Left", "Knee_Right", "Knee_Left" }) do
			expect_true(r[bone], bone .. " has no rotation")
		end
	end)
end)

describe("Player model file", function()
	local f = assert(io.open(P .. "models/unchie_character.b3d", "rb"))
	local data = f:read("*a"); f:close()

	it("is a Blitz3D model", function()
		expect_equal(data:sub(1, 4), "BB3D")
	end)

	for _, bone in ipairs({ "Body", "Head", "Arm_Right", "Arm_Left", "Elbow_Right", "Elbow_Left",
		"Leg_Right", "Leg_Left", "Knee_Right", "Knee_Left" }) do
		it("has a " .. bone .. " bone", function()
			expect_true(data:find(bone .. "\0", 1, true), bone .. " missing")
		end)
	end

	it("ships the default skin and the starter skins with their metadata", function()
		for _, file in ipairs({ "textures/character.png", "textures/character_1.png", "textures/character_6.png", "meta/character_1.txt" }) do
			local h = io.open(P .. file, "rb")
			expect_true(h, file .. " missing")
			h:close()
		end
	end)
end)
