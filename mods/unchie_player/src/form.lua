-- The customization form: building the formspec and reading what the player did. Pure logic.
-- Usage:  local Form = dofile(path_to_form_lua)(Appearance)
-- (a factory, so logic files never have to locate each other on disk)
return function(Appearance)
local Form = {}

Form.NAME = "unchie_player:customize"

local function esc(s)
	return (tostring(s):gsub("([%[%]\\;,$])", "\\%1"))
end
Form.escape = esc

--- @param st table  { name, color, skins = { {key, name, preview} ... }, selected = index|nil, current = key|nil }
function Form.build(st)
	local f = { "formspec_version[4]", "size[13,10]", "no_prepend[]", "bgcolor[#1B1B22EE;true]" }
	f[#f + 1] = "label[0.5,0.6;Customize your look]"
	f[#f + 1] = ("label[0.5,1.3;Name: %s]"):format(esc(Appearance.colorize(st.color, st.name)))

	-- name colour
	f[#f + 1] = "label[0.5,2.2;Name colour]"
	for i, c in ipairs(Appearance.PALETTE) do
		local x = 0.5 + ((i - 1) % 6) * 1.05
		local y = 2.5 + math.floor((i - 1) / 6) * 0.85
		f[#f + 1] = ("style[color_%d;bgcolor=%s]"):format(i, c[2])
		f[#f + 1] = ("button[%0.2f,%0.2f;1,0.7;color_%d;%s]"):format(x, y, i, st.color == c[2] and "x" or "")
	end
	f[#f + 1] = ("field[0.5,4.7;3,0.8;hex;Custom hex (#RRGGBB);%s]"):format(esc(st.color))
	f[#f + 1] = "button[3.7,4.7;1.8,0.8;set_hex;Set]"

	-- skins
	f[#f + 1] = "label[7,0.6;Skin]"
	local items = {}
	for i, s in ipairs(st.skins) do
		items[i] = esc(s.name) .. (s.key == st.current and "  (current)" or "")
	end
	f[#f + 1] = ("textlist[7,0.9;5.5,6.2;skinlist;%s;%d;false]"):format(table.concat(items, ","), st.selected or 0)
	local sel = st.skins[st.selected or 0]
	if sel and sel.preview then
		f[#f + 1] = ("image[0.5,6;2,3.2;%s]"):format(esc(sel.preview))
	end
	f[#f + 1] = "button[7,7.4;5.5,0.9;apply_skin;Wear this skin]"
	f[#f + 1] = "button_exit[0.5,8.9;3,0.8;close;Done]"
	return table.concat(f)
end

--- Turns submitted fields into one action, or nil when nothing actionable was sent.
--- @param fields table   as received from the engine
--- @param skin_count number  how many skins were listed (to range-check a selection)
function Form.parse(fields, skin_count)
	if fields.quit or fields.close then return nil end
	for i, c in ipairs(Appearance.PALETTE) do
		if fields["color_" .. i] then return { type = "color", value = c[2] } end
	end
	if fields.set_hex then
		local c = Appearance.normalize_color(fields.hex)
		if c then return { type = "color", value = c } end
		return { type = "bad_color" }
	end
	if fields.skinlist then
		local n = tonumber(fields.skinlist:match("^%a+:(%d+)$"))
		if n and n >= 1 and n <= (skin_count or 0) then return { type = "select", index = n } end
		return nil
	end
	if fields.apply_skin then return { type = "apply" } end
	return nil
end

return Form
end
