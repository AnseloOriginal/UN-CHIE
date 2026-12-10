-- Which animation a player should play, from their controls. Pure.
local Anim = {}

--- @param ctl table  { up, down, left, right, LMB, sneak } as from player:get_player_control()
--- @return string  "stand" | "walk" | "mine" | "walk_mine"
function Anim.pick(ctl)
	ctl = ctl or {}
	local walking = ctl.up or ctl.down or ctl.left or ctl.right
	if walking and ctl.LMB then return "walk_mine" end
	if walking then return "walk" end
	if ctl.LMB then return "mine" end
	return "stand"
end

--- Animation speed multiplier (sneaking slows the walk cycle down).
function Anim.speed(base, ctl)
	if ctl and ctl.sneak then return base / 2 end
	return base
end

return Anim
