-- Pure logic for the "game setup" form shown to players with the game_edit privilege:
-- build() renders a formspec string; parse() turns submitted fields into a raw config
-- (validated afterwards by the core's Config.normalize). No Luanti API in here.

local Form = {}

Form.NAME = "unchie_lobby:setup"
Form.CHECKBOX_PREFIX = "game:"

-- Same escaping as core.formspec_escape, kept local so this file stays engine-free.
function Form.escape(s)
	return (tostring(s):gsub("([%[%]\\;,$])", "\\%1"))
end

function Form.build(registry, raw)
	raw = raw or {}
	local names = registry:list()
	local chosen = {}
	for _, n in ipairs(raw.playlist or {}) do chosen[n] = true end

	local mode_index = (raw.mode == "playlist") and 2 or 1
	local rows = math.max(#names, 1)
	local height = 6.4 + rows * 0.6

	local f = {
		"formspec_version[4]",
		("size[10,%s]"):format(height),
		"label[0.5,0.6;Game setup]",
		("dropdown[0.5,1.2;4,0.8;mode;random,playlist;%d]"):format(mode_index),
		("field[5,1.2;2,0.8;bot_count;Bots;%s]"):format(Form.escape(raw.bot_count or 0)),
		("field[7.5,1.2;2,0.8;rounds;Rounds (random mode);%s]"):format(Form.escape(raw.rounds or 3)),
		("field[0.5,2.9;4,0.8;seed;Map seed (blank = random);%s]"):format(Form.escape(raw.seed or "")),
		"label[0.5,4.0;Games (playlist order = registration order)]",
	}

	if #names == 0 then
		f[#f + 1] = "label[0.5,4.6;No minigames registered yet.]"
	end
	for i, name in ipairs(names) do
		local def = registry:get(name)
		f[#f + 1] = ("checkbox[0.5,%s;%s;%s;%s]"):format(
			4.6 + (i - 1) * 0.6,
			Form.escape(Form.CHECKBOX_PREFIX .. name),
			Form.escape(def.title),
			chosen[name] and "true" or "false")
	end

	f[#f + 1] = ("button[0.5,%s;3,0.8;save;Save]"):format(height - 1.1)
	f[#f + 1] = ("button[3.8,%s;3,0.8;start;Save & start]"):format(height - 1.1)
	return table.concat(f)
end

local function parse_integer(text)
	if text == nil or text == "" then return nil, true end
	local n = tonumber(text)
	if not n or n ~= math.floor(n) then return nil, false end
	return n, true
end

-- Returns raw config, or nil + an error code.
function Form.parse(fields, registry)
	local raw = {
		mode = (fields.mode == "playlist") and "playlist" or "random",
		playlist = {},
	}

	local bots, ok = parse_integer(fields.bot_count)
	if not ok then return nil, "bot_count_not_a_number" end
	raw.bot_count = bots

	local rounds
	rounds, ok = parse_integer(fields.rounds)
	if not ok then return nil, "rounds_not_a_number" end
	raw.rounds = rounds

	-- Seed text is passed through as typed; the core decides what counts as valid (Seed.normalize).
	local seed_text = type(fields.seed) == "string" and fields.seed:match("^%s*(.-)%s*$") or ""
	if seed_text ~= "" then
		raw.seed = seed_text
	end

	for _, name in ipairs(registry:list()) do
		if fields[Form.CHECKBOX_PREFIX .. name] == "true" then
			raw.playlist[#raw.playlist + 1] = name
		end
	end
	return raw
end

return Form
