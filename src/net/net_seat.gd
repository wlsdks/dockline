class_name NetSeat
extends RefCounted
## Host side of one guest: turns their packets into one UserCmd per tick. Ticks are
## played exactly as sent, only later, so the guest's own prediction stays right.
## A guest can never act faster than real time beyond a third of a second of catch-up.

const WAIT_MAX := 15  ## ticks without news before the soldier just stands there

var c: Combatant
var next_primary := "rifle"
var done := 0  ## last tick played, reported back to the guest
var seen := 0.0  ## the moment of the match the guest was looking at
var behind: Array = []  ## tests: how old the picture was at each shot, in ticks
var _queue: Array = []
var _last := 0
var _credit := 20.0
var _starved := 0


func push(list: Array) -> void:
	for e in list:
		if e[0].seq <= _last or e[0].seq > _last + 600:
			continue
		_last = e[0].seq
		if c and e[1] == c.life:
			_queue.append(e)
	while _queue.size() > 30:
		_queue.pop_front()


func on_spawn(_c: Combatant) -> void:
	_queue.clear()


func make_cmd(_dt: float) -> UserCmd:
	_credit = minf(20.0, _credit + 1.0)
	if not c.alive:
		c.primary = next_primary
		return UserCmd.new()
	if _queue.is_empty():
		_starved += 1
		if _starved < WAIT_MAX:
			return null
		var idle := UserCmd.new()  # connection trouble: fall and stand, do nothing
		idle.yaw = c.yaw
		idle.pitch = c.pitch
		return idle
	_starved = 0
	return _next()


## More ticks to play right now, when they have piled up.
func more() -> UserCmd:
	return _next() if _queue.size() > 2 and _credit >= 1.0 and c.alive else null


func _next() -> UserCmd:
	if _credit < 1.0:
		return null
	_credit -= 1.0
	var e: Array = _queue.pop_front()
	done = e[0].seq
	seen = e[2]
	return e[0]
