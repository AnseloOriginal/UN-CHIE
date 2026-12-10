-- Procedural elbow and knee bend, layered on top of the model's baked walk animation. Pure logic.
--
-- Rotations are Euler degrees about the bone's X axis, as passed to Luanti bone overrides.
-- Sign convention (derived from the engine's left-handed rotation matrices, see
-- docs/PLAYER_MODEL.md): a positive X rotation swings a hanging limb BACKWARD. So an elbow bends
-- forward with a NEGATIVE angle and a knee bends backward with a POSITIVE one. If a client ever
-- shows joints bending the wrong way, flip these two constants and nothing else.
local Pose = {}

Pose.ELBOW_SIGN = -1
Pose.KNEE_SIGN = 1
Pose.ELBOW_REST = 8        -- relaxed arms are never perfectly straight
Pose.ELBOW_MAX = 45
Pose.KNEE_MAX = 55
Pose.WALK_SPEED = 4.0      -- nodes/second that counts as a full walk
Pose.CYCLE_S = 20 / 30     -- the baked walk cycle: 20 frames at 30 fps

local function clamp(v, lo, hi) return v < lo and lo or (v > hi and hi or v) end
local function pos(v) return v > 0 and v or 0 end

--- @param t number      seconds (any monotonic clock)
--- @param speed number  horizontal speed in nodes/second
--- @return table  { elbow_right, elbow_left, knee_right, knee_left } in degrees about X
function Pose.joints(t, speed)
	local k = clamp((speed or 0) / Pose.WALK_SPEED, 0, 1)
	local phase = (t or 0) / Pose.CYCLE_S * 2 * math.pi
	-- Matches the baked cycle: the right arm swings forward and the right leg back when sin > 0.
	local sr, sl = math.sin(phase), math.sin(phase + math.pi)
	local cr, cl = math.cos(phase), math.cos(phase + math.pi)
	local function elbow(s)  -- bends most while the arm swings forward
		return Pose.ELBOW_SIGN * clamp(Pose.ELBOW_REST + k * (12 + 25 * pos(s)), 0, Pose.ELBOW_MAX)
	end
	local function knee(c)   -- bends while the leg swings forward (lifting the foot)
		return Pose.KNEE_SIGN * clamp(k * Pose.KNEE_MAX * pos(-c), 0, Pose.KNEE_MAX)
	end
	return { elbow_right = elbow(sr), elbow_left = elbow(sl), knee_right = knee(cr), knee_left = knee(cl) }
end

--- Bone name -> Euler rotation, ready for the adapter to apply.
function Pose.bone_rotations(t, speed)
	local j = Pose.joints(t, speed)
	return {
		Elbow_Right = { x = j.elbow_right, y = 0, z = 0 }, Elbow_Left = { x = j.elbow_left, y = 0, z = 0 },
		Knee_Right = { x = j.knee_right, y = 0, z = 0 }, Knee_Left = { x = j.knee_left, y = 0, z = 0 },
	}
end

return Pose
