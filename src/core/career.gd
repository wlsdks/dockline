class_name Career
extends RefCounted
## Lifetime record and points, kept locally in user://.

const PATH := "user://career.cfg"
const KEYS := ["kills", "deaths", "assists", "headshots", "matches", "wins", "best_streak", "zombies", "best_wave"]

static var data := {}


static func load_file() -> void:
	var f := ConfigFile.new()
	var good := Settings.persist and f.load(PATH) == OK
	for k in KEYS:
		data[k] = maxi(0, int(f.get_value("career", k, 0))) if good else 0
	Shop.read(f if good else null)


## Points for one match as [[reason, points], ...].
static func reward(c: Combatant, winner: int, waves := -1, bosses := 0) -> Array:
	if waves >= 0:
		return _horde_reward(c, winner, waves, bosses)
	var out := [["경기 완료", 30]]
	if winner == c.team:
		out.append(["승리", 50])
	elif winner < 0:
		out.append(["무승부", 25])
	for e in [["킬", c.kills, 5], ["헤드샷", c.headshots, 3], ["도움", c.assists, 3], ["폭탄 설치·해체", c.plants + c.defuses, 20]]:
		if e[1] > 0:
			out.append(["%s %d" % [e[0], e[1]], e[1] * e[2]])
	return out


## Zombie mode: getting far counts, not the size of the pile.
static func _horde_reward(c: Combatant, winner: int, waves: int, bosses: int) -> Array:
	var out := [["경기 완료", 30]]
	if waves > 0:
		out.append(["버틴 웨이브 %d" % waves, waves * 12])
	if winner == c.team:
		out.append(["끝까지 생존", 80])
	if bosses > 0:
		out.append(["파쇄자 처치 %d" % bosses, bosses * 40])
	if c.defuses > 0:
		out.append(["일으킨 동료 %d" % c.defuses, c.defuses * 15])
	if c.kills >= 2:
		out.append(["처치 %d" % c.kills, c.kills / 2])
	return out


## waves: how many were survived in zombie mode, -1 in the other modes. Kills of the
## infected are kept apart so that K/D keeps its meaning.
static func add_match(c: Combatant, winner: int, waves := -1, bosses := 0) -> Array:
	if waves >= 0:
		data.zombies = int(data.get("zombies", 0)) + c.kills
		data.best_wave = maxi(int(data.get("best_wave", 0)), waves)
	else:
		for k in ["kills", "deaths", "assists", "headshots"]:
			data[k] = int(data.get(k, 0)) + int(c.get(k))
		data.best_streak = maxi(int(data.get("best_streak", 0)), c.best_streak)
	data.matches = int(data.get("matches", 0)) + 1
	data.wins = int(data.get("wins", 0)) + (1 if winner == c.team else 0)
	var got := reward(c, winner, waves, bosses)
	for r in got:
		Shop.coins += r[1]
	save_file()
	return got


static func save_file() -> void:
	if not Settings.persist:
		return
	var f := ConfigFile.new()
	for k in KEYS:
		f.set_value("career", k, data.get(k, 0))
	Shop.write(f)
	f.save(PATH)


static func ratio(k: int, d: int) -> float:
	return float(k) / maxi(1, d)
