-- The match state machine: LOBBY -> COUNTDOWN -> PLAYING -> INTERMISSION -> ... -> FINISHED.
-- Pure logic. Time only moves when tick(dt) is called; randomness only comes from the injected rng.
-- Talks to the outside world exclusively through the events bus and status().
--
-- Events emitted (payload fields in braces):
--   participants_changed {id, change="joined"|"left"}
--   config_changed       {config}
--   match_started        {participants, config, seed}
--   state_changed        {from, to}
--   round_started        {round, game, title, participants, kinds, seed, seeds}
--   round_skipped        {game, reason, players}
--   player_eliminated    {id, kind, reason, round}
--   round_ended          {round, game, eliminated, survivors, ranking}
--   match_finished       {winners, human_winners, rounds}
--   match_reset          {}

local Match = {}
Match.__index = Match

Match.STATE = {
	LOBBY = "lobby",
	COUNTDOWN = "countdown",
	PLAYING = "playing",
	INTERMISSION = "intermission",
	FINISHED = "finished",
}
local S = Match.STATE

local function copy_list(t)
	local out = {}
	for i, v in ipairs(t) do out[i] = v end
	return out
end

-- Round results contain two nested arrays. Return a detached snapshot to callers.
local function copy_results(results)
	local out = {}
	for i, result in ipairs(results) do
		out[i] = {
			round = result.round,
			game = result.game,
			eliminated = copy_list(result.eliminated or {}),
			survivors = copy_list(result.survivors or {}),
			ranking = copy_list(result.ranking or {}),
		}
	end
	return out
end

local function copy_config(raw)
	local out = {}
	for key, value in pairs(raw) do
		out[key] = value
	end
	if type(raw.playlist) == "table" then
		out.playlist = copy_list(raw.playlist)
	end
	return out
end

-- opts: registry, events, rng(n)->1..n, deps = {Roster=, Playlist=, Config=, Seed=},
--       server_seed (optional normalised seed), worldgen (optional; handed to minigames as ctx.worldgen)
function Match.new(opts)
	local self = setmetatable({}, Match)
	self.registry = assert(opts.registry)
	self.events = assert(opts.events)
	self.rng = assert(opts.rng)
	self.Roster = assert(opts.deps.Roster)
	self.Playlist = assert(opts.deps.Playlist)
	self.Config = assert(opts.deps.Config)
	self.Seed = assert(opts.deps.Seed)
	self.server_seed = opts.server_seed
	self.worldgen = opts.worldgen
	self.matches_started = 0

	self.state = S.LOBBY
	self.roster = self.Roster.new()
	self.raw_config = {}
	self.spectators = {}
	self.departed = {}
	self.round_no = 0
	self.results = {}
	return self
end

-- ---------------------------------------------------------------- setup

function Match:configure(raw)
	if self.state ~= S.LOBBY then
		return nil, "not_in_lobby"
	end
	local cfg, err = self.Config.normalize(raw, self.registry, self.Seed)
	if not cfg then
		return nil, err
	end
	self.raw_config = copy_config(raw or {})
	self.events:emit("config_changed", { config = cfg })
	return true
end

-- The normalised config that start() would use right now, or nil + error.
function Match:get_config()
	return self.Config.normalize(self.raw_config, self.registry, self.Seed)
end

-- ---------------------------------------------------------------- players

-- Returns "participant" or "spectator".
function Match:join(id)
	self.departed[id] = nil
	if self.state == S.LOBBY then
		if self.roster:add_human(id) then
			self.events:emit("participants_changed", { id = id, change = "joined" })
		end
		return "participant"
	end
	if self.roster:is_alive(id) and self.state ~= S.FINISHED then
		return "participant"
	end
	self.spectators[id] = true
	return "spectator"
end

function Match:leave(id)
	if self.state == S.LOBBY then
		if self.roster:remove(id) then
			self.events:emit("participants_changed", { id = id, change = "left" })
		end
		return
	end

	self.spectators[id] = nil
	self.departed[id] = true
	if self.state == S.FINISHED then
		return
	end
	if self.roster:is_alive(id) then
		self:_eliminate({ id }, "left")
		if self.instance and self.instance.on_player_left then
			self.instance:on_player_left(id)
		end
		local waiting = (self.state == S.COUNTDOWN or self.state == S.INTERMISSION)
		if waiting and self.roster:humans_alive_count() == 0 then
			self:_finish()
		end
	end
end

-- A human's in-game action. Returns true if the running minigame received it.
function Match:player_action(id, action, data)
	if self.state ~= S.PLAYING or not self.roster:is_alive(id) then
		return false
	end
	if not self.instance.on_action then
		return false
	end
	self.instance:on_action(id, action, data)
	return true
end

-- ---------------------------------------------------------------- flow control

function Match:start()
	if self.state ~= S.LOBBY then
		return nil, "not_in_lobby"
	end
	local cfg, err = self:get_config()
	if not cfg then
		return nil, err
	end
	if self.roster:humans_alive_count() < 1 then
		return nil, "no_humans"
	end

	self.cfg = cfg
	self.match_seed = self:_pick_match_seed(cfg)
	self.playlist = self.Playlist.new(cfg, self.registry, self.rng)
	self.roster:add_bots(cfg.bot_count)
	self.solo = (#self.roster:alive_ids() == 1)
	self.round_no = 0
	self.results = {}
	self.winners = nil
	self.timer = cfg.countdown_s

	self.events:emit("match_started", {
		participants = self.roster:alive_ids(), config = cfg, seed = self.match_seed,
	})
	self:_set_state(S.COUNTDOWN)
	return true
end

function Match:tick(dt)
	local s = self.state
	if s == S.COUNTDOWN or s == S.INTERMISSION then
		self.timer = self.timer - dt
		if self.timer <= 0 then
			self:_begin_round()
		end
	elseif s == S.PLAYING then
		self:_tick_playing(dt)
	end
end

-- Back to the lobby from any state. Humans still connected become participants again.
function Match:reset()
	local humans = {}
	for _, id in ipairs(self.roster:all_ids()) do
		if self.roster:kind_of(id) == "human" and not self.departed[id] then
			humans[#humans + 1] = id
		end
	end
	for id in pairs(self.spectators) do
		humans[#humans + 1] = id
	end

	self.roster = self.Roster.new()
	for _, id in ipairs(humans) do
		self.roster:add_human(id)
	end
	self.spectators = {}
	self.departed = {}
	self.instance = nil
	self.current_game = nil
	self.playlist = nil
	self.cfg = nil
	self.match_seed = nil
	self.round_no = 0
	self.results = {}
	self.winners = nil
	self:_set_state(S.LOBBY)
	self.events:emit("match_reset", {})
end

-- ---------------------------------------------------------------- read-only view

function Match:status()
	local waiting = (self.state == S.COUNTDOWN or self.state == S.INTERMISSION)
	local human_winners
	if self.winners then
		human_winners = {}
		for _, id in ipairs(self.winners) do
			if self.roster:kind_of(id) == "human" then
				human_winners[#human_winners + 1] = id
			end
		end
	end
	-- What the lobby shows as "next": known up front only in playlist mode.
	local cfg = self.cfg or (self:get_config())
	local next_game
	if self.playlist then
		next_game = self.playlist:peek()
	elseif self.state == S.LOBBY and cfg and cfg.mode == "playlist" then
		next_game = cfg.playlist[1]
	end
	return {
		state = self.state,
		mode = cfg and cfg.mode or nil,
		next_game = next_game,
		seed = self.match_seed,
		round = self.round_no,
		game = self.current_game,
		participants = self.roster:snapshot(),
		alive = self.roster:alive_ids(),
		humans_alive = self.roster:humans_alive_count(),
		time_left = waiting and math.max(0, self.timer) or nil,
		winners = self.winners and copy_list(self.winners) or nil,
		human_winners = human_winners,
		results = copy_results(self.results),
	}
end

-- ---------------------------------------------------------------- internals

-- Seed for this whole match/tournament. Precedence: the seed the game_edit user configured; else
-- derived from the server seed and how many matches this session has started; else drawn from rng.
-- It is announced in `match_started` and status() so a match can be replayed.
function Match:_pick_match_seed(cfg)
	self.matches_started = self.matches_started + 1
	if cfg.seed ~= nil then
		return cfg.seed
	end
	if self.server_seed ~= nil then
		return self.Seed.derive(self.server_seed, "match", self.matches_started)
	end
	return self.rng(2147483647) - 1
end

function Match:_set_state(new)
	local old = self.state
	self.state = new
	self.events:emit("state_changed", { from = old, to = new })
end

function Match:_eliminate(ids, reason)
	local done = {}
	for _, id in ipairs(ids) do
		local kind = self.roster:kind_of(id)
		if self.roster:eliminate(id) then
			done[#done + 1] = id
			self.events:emit("player_eliminated",
				{ id = id, kind = kind, reason = reason, round = self.round_no })
		end
	end
	return done
end

function Match:_begin_round()
	while true do
		local name = self.playlist:next()
		if not name then
			self:_finish()
			return
		end
		local def = self.registry:get(name)
		local alive = self.roster:alive_ids()

		local reason
		if #alive < def.min_players then
			reason = "too_few_players"
		elseif #alive > def.max_players then
			reason = "too_many_players"
		end

		if reason then
			self.events:emit("round_skipped", { game = name, reason = reason, players = #alive })
		else
			self.round_no = self.round_no + 1
			local kinds = {}
			for _, id in ipairs(alive) do
				kinds[id] = self.roster:kind_of(id)
			end
			-- Seeds a minigame can use for deterministic maps. `game` is the same every time this game is
			-- played in this match; `round` differs per round. (docs/WORLDGEN.md)
			local seeds = {
				server = self.server_seed,
				match = self.match_seed,
				game = self.Seed.derive(self.match_seed, "game", name),
				round = self.Seed.derive(self.match_seed, "round", self.round_no, name),
			}
			self.instance = def.create({
				participants = copy_list(alive),
				kinds = kinds,
				rng = self.rng,
				seed = seeds.round,
				seeds = seeds,
				worldgen = self.worldgen,
			})
			self.current_game = name
			self:_set_state(S.PLAYING)
			self.events:emit("round_started", {
				round = self.round_no, game = name, title = def.title,
				participants = alive, kinds = kinds, seed = seeds.round, seeds = seeds,
			})
			return
		end
	end
end

function Match:_tick_playing(dt)
	local inst = self.instance
	if inst.bot_intent and inst.on_action then
		for _, id in ipairs(self.roster:alive_ids()) do
			if self.roster:kind_of(id) == "bot" then
				local intent = inst:bot_intent(id, dt)
				if intent then
					inst:on_action(id, intent.action, intent.data)
				end
			end
		end
	end
	inst:on_tick(dt)
	if inst:is_finished() then
		self:_end_round()
	end
end

function Match:_end_round()
	local result = self.instance:get_result() or {}
	local eliminated = self:_eliminate(result.eliminated or {}, "round_result")
	local game, round = self.current_game, self.round_no
	-- Only players this round actually eliminated can be ranked, each once.
	local rankable, ranking = {}, {}
	for _, id in ipairs(eliminated) do rankable[id] = true end
	for _, id in ipairs(result.ranking or {}) do
		if rankable[id] then
			ranking[#ranking + 1] = id
			rankable[id] = nil
		end
	end
	self.instance = nil
	self.current_game = nil

	local survivors = self.roster:alive_ids()
	self.results[#self.results + 1] = {
		round = round, game = game,
		eliminated = copy_list(eliminated), survivors = copy_list(survivors),
		ranking = ranking,
	}
	self.events:emit("round_ended", {
		round = round, game = game,
		eliminated = copy_list(eliminated), survivors = copy_list(survivors),
		ranking = copy_list(ranking),
	})

	local nobody_human = self.roster:humans_alive_count() == 0
	local last_standing = (not self.solo) and #survivors <= 1
	if nobody_human or last_standing or self.playlist:remaining() == 0 then
		self:_finish()
	else
		self.timer = self.cfg.intermission_s
		self:_set_state(S.INTERMISSION)
	end
end

function Match:_finish()
	self.instance = nil
	self.current_game = nil
	self.winners = self.roster:alive_ids()
	local human_winners = {}
	for _, id in ipairs(self.winners) do
		if self.roster:kind_of(id) == "human" then
			human_winners[#human_winners + 1] = id
		end
	end
	self:_set_state(S.FINISHED)
	self.events:emit("match_finished", {
		winners = copy_list(self.winners),
		human_winners = human_winners,
		rounds = self.results,
	})
end

return Match
