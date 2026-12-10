-- Decides which minigame is played next.
--   playlist mode: the chosen games, once each, in the chosen order.
--   random mode:   cfg.rounds picks from the pool (chosen games, or all registered
--                  games if none chosen), never the same game twice in a row
--                  unless it is the only one available.
-- A round that gets skipped (wrong player count) still uses up its slot.

local Playlist = {}
Playlist.__index = Playlist

function Playlist.new(cfg, registry, rng)
	local self = setmetatable({}, Playlist)
	self.cfg = cfg
	self.rng = rng
	self.position = 0
	self.last = nil
	self.total = cfg.rounds
	if cfg.mode == "random" then
		local source = (#cfg.playlist > 0) and cfg.playlist or registry:list()
		self.pool = {}
		for i, name in ipairs(source) do
			self.pool[i] = name
		end
	end
	return self
end

function Playlist:remaining()
	return self.total - self.position
end

-- The game that next() will return, when that is already known: only in playlist mode.
-- Random mode picks when the round begins (using the shared rng), so it can't be peeked
-- without disturbing determinism; callers show "random game" instead.
function Playlist:peek()
	if self.position >= self.total or self.cfg.mode ~= "playlist" then
		return nil
	end
	return self.cfg.playlist[self.position + 1]
end

function Playlist:next()
	if self.position >= self.total then
		return nil
	end
	self.position = self.position + 1

	local name
	if self.cfg.mode == "playlist" then
		name = self.cfg.playlist[self.position]
	else
		local candidates = {}
		for _, n in ipairs(self.pool) do
			if n ~= self.last or #self.pool == 1 then
				candidates[#candidates + 1] = n
			end
		end
		name = candidates[self.rng(#candidates)]
	end
	self.last = name
	return name
end

return Playlist
