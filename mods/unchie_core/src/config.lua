-- Validation/normalisation of a session setup (what a game_edit user chooses in the lobby).
-- Returns cfg on success, or nil + an error code string.
-- `Seed` (optional, the core's seed module) is needed only to accept the optional `seed` setting.

local Config = {}

Config.MAX_BOTS = 64
Config.MAX_ROUNDS = 50
Config.DEFAULTS = {
	mode = "random",   -- "random" | "playlist"
	rounds = 3,        -- random mode only; playlist mode plays the list once
	bot_count = 0,
	countdown_s = 5,
	intermission_s = 5,
}

local function integer_in(v, lo, hi)
	return type(v) == "number" and v == math.floor(v) and v >= lo and v <= hi
end

local function finite_non_negative(v)
	return type(v) == "number"
		and v == v                 -- reject NaN
		and v ~= math.huge
		and v ~= -math.huge
		and v >= 0
end

function Config.normalize(raw, registry, Seed)
	if raw == nil then
		raw = {}
	elseif type(raw) ~= "table" then
		return nil, "invalid_config"
	end

	local D = Config.DEFAULTS
	local cfg = {}

	cfg.mode = raw.mode or D.mode
	if cfg.mode ~= "random" and cfg.mode ~= "playlist" then
		return nil, "invalid_mode"
	end

	local playlist = raw.playlist or {}
	if type(playlist) ~= "table" then
		return nil, "invalid_playlist"
	end
	cfg.playlist = {}
	for i, name in ipairs(playlist) do
		if not registry:has(name) then
			return nil, "unknown_game: " .. tostring(name)
		end
		cfg.playlist[i] = name
	end

	if cfg.mode == "playlist" then
		if #cfg.playlist == 0 then
			return nil, "empty_playlist"
		end
		cfg.rounds = #cfg.playlist
	else
		if registry:count() == 0 then
			return nil, "no_games_registered"
		end
		local rounds = raw.rounds
		if rounds == nil then rounds = D.rounds end
		if not integer_in(rounds, 1, Config.MAX_ROUNDS) then
			return nil, "invalid_rounds"
		end
		cfg.rounds = rounds
	end

	local bots = raw.bot_count
	if bots == nil then bots = D.bot_count end
	if not integer_in(bots, 0, Config.MAX_BOTS) then
		return nil, "invalid_bot_count"
	end
	cfg.bot_count = bots

	-- Optional map seed for this match/tournament (number or text). Unset (or blank) = the match picks one.
	if Seed and raw.seed ~= nil and raw.seed ~= "" then
		local seed = Seed.normalize(raw.seed)
		if seed == nil then
			return nil, "invalid_seed"
		end
		cfg.seed = seed
	end

	for _, key in ipairs({ "countdown_s", "intermission_s" }) do
		local v = raw[key]
		if v == nil then v = D[key] end
		if not finite_non_negative(v) then
			return nil, "invalid_" .. key
		end
		cfg[key] = v
	end

	return cfg
end

return Config
