-- FAKE map chunks used only by tests, to exercise layout generation.
-- These are NOT part of the game and must never be shipped or copied into mods/.
-- (Real chunks are designed by humans; see AGENTS.md rule 1.)

local C = {}

local function def(name, extra)
	local d = { name = name, author = "tests", data = { label = name } }
	for k, v in pairs(extra or {}) do d[k] = v end
	return d
end

local function all_sides(kind)
	return { n = kind, e = kind, s = kind, w = kind }
end

-- Open on every side.
function C.open(name, weight)
	return def(name or "fixture:open", { sockets = all_sides("open"), weight = weight })
end

-- Closed on every side.
function C.wall(name, weight)
	return def(name or "fixture:wall", { sockets = all_sides("wall"), weight = weight })
end

-- Open north/south, walled east/west; may be turned to run east/west.
function C.corridor(name)
	return def(name or "fixture:corridor", {
		sockets = { n = "open", s = "open", e = "wall", w = "wall" },
		rotations = { 0, 1 },
	})
end

-- Open only to the north (a dead end), any rotation.
function C.dead_end(name)
	return def(name or "fixture:dead_end", {
		sockets = { n = "open", e = "wall", s = "wall", w = "wall" },
		rotations = { 0, 1, 2, 3 },
	})
end

-- No sockets at all: fits next to anything.
function C.free(name, weight)
	return def(name or "fixture:free", { weight = weight })
end

-- A varied set that can always tile a grid (open/free chunks fit each other).
function C.register_basic(chunks)
	chunks:register(C.open("fixture:open_a", 2))
	chunks:register(C.open("fixture:open_b", 1))
	chunks:register(C.free("fixture:free_a", 1))
	chunks:register(C.free("fixture:free_b", 1))
	chunks:register(C.corridor("fixture:corridor"))
end

return C
