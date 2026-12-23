class_name MatchState
extends RefCounted
## Rules only: score, clock, rounds and bomb. No nodes, so it is unit-testable and
## can later run unchanged on a dedicated server.

signal event(kind: String, data: Dictionary)

enum Phase { FREEZE, LIVE, ROUND_END, OVER }

const MODES := {
	"tdm": {title = "팀 데스매치", line = "부활하며 킬을 겨룹니다", tag = "대전", rule = "먼저 목표 킬을 채우는 팀이 이깁니다. 쓰러지면 3초 뒤 다시 나옵니다."},
	"bomb": {title = "폭파 미션", line = "설치와 해체, 라운드제", tag = "대전", rule = "공격팀은 폭탄을 설치하고 수비팀은 막습니다. 5라운드를 먼저 이기면 승리합니다."},
	"zombie": {title = "좀비 모드", line = "동료와 10웨이브 생존 · 보스전", tag = "협동", rule = "모두 한 팀이 되어 밀려오는 감염자를 막습니다. 쓰러진 동료는 옆에서 일으켜 주세요."},
}
const WAVES := 10
const WAVE_TIME := 150.0  ## after this the next wave comes on top of what is left
const REST_TIME := 12.0
const HORDE := 13  ## most infected on their feet at once; the last seat is the crusher's
const BOSS_WAVES := [5, 10]
const TEAM_NAMES := ["주황팀", "청색팀"]
const PLANT_TIME := 3.5
const DEFUSE_TIME := 5.0
const FUSE_TIME := 35.0
const ROUND_TIME := 100.0
const FREEZE_TIME := 3.0
const END_TIME := 4.5

var mode := "tdm"
var scores := [0, 0]
var phase := Phase.FREEZE
var clock := FREEZE_TIME
var kill_target := 40
var tdm_time := 480.0
var rounds_to_win := 5
var round_no := 1
var attackers := 0
var winner := -1  ## of the match; -1 = draw or undecided
var round_winner := -1
var bomb_planted := false
var bomb_pos := Vector3.ZERO
var bomb_site := ""
var fuse := 0.0
var bosses := 0  ## zombie mode: crushers brought down
var squad := 5  ## zombie mode: survivors, whether standing or not


func _init(p_mode := "tdm") -> void:
	mode = p_mode


func is_live() -> bool:
	return phase == Phase.LIVE


func side_of(team: int) -> int:
	## 0 = west (attacking side), 1 = east (defending side)
	return team if attackers == 0 else 1 - team


func tick(dt: float, alive: Array) -> void:
	if phase == Phase.OVER:
		return
	clock = maxf(0.0, clock - dt)
	match phase:
		Phase.FREEZE:
			if clock <= 0.0:
				phase = Phase.LIVE
				clock = tdm_time if mode == "tdm" else ROUND_TIME
				event.emit("live", {})
				if mode == "zombie":
					_start_wave()
		Phase.LIVE:
			if mode == "tdm":
				if clock <= 0.0:
					_finish()
			elif mode == "zombie":
				_tick_wave(alive)
			else:
				_tick_bomb(dt, alive)
		Phase.ROUND_END:
			if clock <= 0.0:
				if mode == "zombie":
					round_no += 1
					phase = Phase.LIVE
					_start_wave()
				else:
					_next_round()


# ---- zombie mode. scores[0] = waves survived, scores[1] = infected left in this wave.
# The rest between waves is ROUND_END: everyone can move, nothing attacks.

static func fighters(p_mode: String, team_size: int) -> int:
	## Seats people and bots can take, both teams together.
	return team_size if p_mode == "zombie" else team_size * 2


static func wave_size(wave: int, survivors: int) -> int:
	return roundi((6 + wave * 3) * (0.5 + 0.25 * survivors))


func _start_wave() -> void:
	clock = WAVE_TIME
	scores[1] = mini(250, scores[1] + wave_size(round_no, squad))
	event.emit("wave", {n = round_no, count = scores[1]})


func _tick_wave(alive: Array) -> void:
	if alive[0] == 0:
		_end_horde(1)
	elif clock <= 0.0:
		if round_no < WAVES:
			round_no += 1
			_start_wave()
		else:
			clock = WAVE_TIME


func _end_horde(p_winner: int) -> void:
	phase = Phase.OVER
	winner = p_winner
	event.emit("match_over", {team = winner})


func _tick_bomb(dt: float, alive: Array) -> void:
	var defenders := 1 - attackers
	if bomb_planted:
		fuse -= dt
		if fuse <= 0.0:
			event.emit("bomb_exploded", {pos = bomb_pos})
			_end_round(attackers, "폭탄 폭발")
			return
		if alive[defenders] == 0:
			_end_round(attackers, "수비팀 전멸")
		return
	if alive[attackers] == 0:
		_end_round(defenders, "공격팀 전멸")
	elif alive[defenders] == 0:
		_end_round(attackers, "수비팀 전멸")
	elif clock <= 0.0:
		_end_round(defenders, "시간 종료")


func on_kill(killer_team: int, victim_team: int) -> void:
	if mode == "zombie":
		if victim_team == 1 and phase == Phase.LIVE:
			scores[1] = maxi(0, scores[1] - 1)
			if scores[1] == 0:
				scores[0] = round_no
				if round_no >= WAVES:
					_end_horde(0)
				else:
					phase = Phase.ROUND_END
					clock = REST_TIME
					event.emit("wave_clear", {n = round_no})
		return
	if mode != "tdm" or phase != Phase.LIVE:
		return
	var t := killer_team if killer_team != victim_team else 1 - victim_team
	scores[t] += 1
	if scores[t] >= kill_target:
		_finish()


func plant(team: int, pos: Vector3, site: String) -> bool:
	if mode != "bomb" or phase != Phase.LIVE or bomb_planted or team != attackers:
		return false
	bomb_planted = true
	bomb_pos = pos
	bomb_site = site
	fuse = FUSE_TIME
	event.emit("bomb_planted", {pos = pos, site = site})
	return true


func defuse(team: int) -> bool:
	if phase != Phase.LIVE or not bomb_planted or team == attackers:
		return false
	bomb_planted = false
	event.emit("bomb_defused", {pos = bomb_pos})
	_end_round(team, "폭탄 해체")
	return true


func _end_round(team: int, reason: String) -> void:
	scores[team] += 1
	round_winner = team
	phase = Phase.ROUND_END
	clock = END_TIME
	event.emit("round_end", {team = team, reason = reason})


func _next_round() -> void:
	if maxi(scores[0], scores[1]) >= rounds_to_win:
		_finish()
		return
	round_no += 1
	if round_no == rounds_to_win:
		attackers = 1 - attackers
		event.emit("swap", {})
	bomb_planted = false
	round_winner = -1
	phase = Phase.FREEZE
	clock = FREEZE_TIME
	event.emit("round_start", {})


func _finish() -> void:
	phase = Phase.OVER
	winner = -1
	if scores[0] != scores[1]:
		winner = 0 if scores[0] > scores[1] else 1
	event.emit("match_over", {team = winner})
