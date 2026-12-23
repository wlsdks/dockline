class_name Settings
extends RefCounted

const PATH := "user://settings.cfg"

static var sensitivity := 1.0
static var volume := 0.8
static var fov := 80.0
static var difficulty := 1
static var mode := "tdm"
static var map := "dock"
static var team_size := 5
static var primary := "rifle"
static var fullscreen := false
static var nick := "신병"
static var cross_color := "6dffa0"
static var persist := true  ## tests turn this off to leave the player's files alone


static func load_file() -> void:
	var f := ConfigFile.new()
	if f.load(PATH) != OK:
		return
	sensitivity = clampf(float(f.get_value("s", "sensitivity", 1.0)), 0.1, 4.0)
	volume = clampf(float(f.get_value("s", "volume", 0.8)), 0.0, 1.0)
	fov = clampf(float(f.get_value("s", "fov", 80.0)), 60.0, 100.0)
	difficulty = clampi(int(f.get_value("s", "difficulty", 1)), 0, 2)
	var md := str(f.get_value("s", "mode", "tdm"))
	mode = md if MatchState.MODES.has(md) else "tdm"
	var m := str(f.get_value("s", "map", "dock"))
	map = m if Arena.MAPS.has(m) else "dock"
	team_size = clampi(int(f.get_value("s", "team_size", 5)), 1, 8)
	var p := str(f.get_value("s", "primary", "rifle"))
	primary = p if p in WeaponDefs.PRIMARIES else "rifle"
	fullscreen = bool(f.get_value("s", "fullscreen", false))
	nick = clean_name(str(f.get_value("s", "nick", nick)))
	var col := str(f.get_value("s", "cross_color", cross_color))
	cross_color = col if col.is_valid_html_color() else cross_color


static func save_file() -> void:
	if not persist:
		return
	var f := ConfigFile.new()
	for k in ["sensitivity", "volume", "fov", "difficulty", "mode", "map", "team_size", "primary", "fullscreen", "nick", "cross_color"]:
		f.set_value("s", k, {
			sensitivity = sensitivity, volume = volume, fov = fov, difficulty = difficulty,
			mode = mode, map = map, team_size = team_size, primary = primary, fullscreen = fullscreen, nick = nick, cross_color = cross_color,
		}[k])
	f.save(PATH)


## Names typed by people: short, visible characters only (no control or direction marks).
static func clean_name(s: String) -> String:
	var out := ""
	for ch in s.left(64):
		var u := ch.unicode_at(0)
		if u < 32 or (u >= 0x7f and u < 0xa0) or (u >= 0x200b and u <= 0x200f) or (u >= 0x2028 and u <= 0x202e) or (u >= 0x2060 and u <= 0x206f) or u == 0xfeff or u > 0xffff:
			continue
		out += ch
	out = out.strip_edges().left(10)
	return out if out != "" else "신병"
