-- What a player may customise, and how it is validated and stored. Pure logic.
-- The chosen skin itself is owned and persisted by SkinDB; this only holds what SkinDB doesn't.
local Appearance = {}

Appearance.DEFAULT_COLOR = "#FFFFFF"

--- Quick-pick name colours shown in the customization form.
Appearance.PALETTE = {
	{ "White", "#FFFFFF" }, { "Red", "#FF5555" }, { "Orange", "#FFA033" }, { "Yellow", "#FFE640" },
	{ "Lime", "#8CE64D" }, { "Green", "#33CC66" }, { "Cyan", "#40E0E0" }, { "Blue", "#5C8CFF" },
	{ "Purple", "#A96BFF" }, { "Pink", "#FF7FC8" }, { "Gold", "#E6B422" }, { "Grey", "#AAAAAA" },
}

--- "#abcdef", "abcdef" or "#ABCDEF" -> "#ABCDEF"; anything else -> nil.
function Appearance.normalize_color(s)
	if type(s) ~= "string" then return nil end
	local hex = s:match("^#?(%x%x%x%x%x%x)$")
	return hex and ("#" .. hex:upper()) or nil
end

function Appearance.default()
	return { name_color = Appearance.DEFAULT_COLOR }
end

function Appearance.serialize(a)
	return "v1;color=" .. (Appearance.normalize_color(a and a.name_color) or Appearance.DEFAULT_COLOR)
end

--- Never fails: unknown or corrupt input yields the default appearance.
function Appearance.parse(str)
	local a = Appearance.default()
	if type(str) ~= "string" or str:sub(1, 3) ~= "v1;" then return a end
	local color = Appearance.normalize_color(str:match(";color=([^;]*)"))
	if color then a.name_color = color end
	return a
end

--- Wraps text in Luanti's colour escape sequences (what core.colorize produces).
function Appearance.colorize(color, text)
	color = Appearance.normalize_color(color) or Appearance.DEFAULT_COLOR
	return "\27(c@" .. color .. ")" .. text .. "\27(c@#FFFFFF)"
end

return Appearance
