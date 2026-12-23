class_name Motion
extends RefCounted
## Animation written as numbers: keyframes for actions and a gait whose planted foot
## moves back exactly as fast as the body moves forward, so feet do not skate.

# [seconds, offset in metres, rotation in degrees]
const FP_SLASH := [
	[[0.0, Vector3.ZERO, Vector3.ZERO], [0.05, Vector3(0.08, 0.09, 0.05), Vector3(28, -30, -25)], [0.14, Vector3(-0.24, 0.02, -0.17), Vector3(-12, 48, 38)], [0.24, Vector3(-0.25, -0.07, -0.10), Vector3(-14, 56, 50)], [0.52, Vector3.ZERO, Vector3.ZERO]],
	[[0.0, Vector3.ZERO, Vector3.ZERO], [0.05, Vector3(-0.24, 0.05, 0.0), Vector3(5, 52, 30)], [0.14, Vector3(0.02, 0.03, -0.20), Vector3(4, -14, -24)], [0.24, Vector3(0.10, -0.03, -0.14), Vector3(8, -30, -40)], [0.52, Vector3.ZERO, Vector3.ZERO]],
]
const FP_COCK := [[0.0, Vector3.ZERO, Vector3.ZERO], [0.12, Vector3(-0.12, 0.05, -0.02), Vector3(8, 18, 6)], [0.21, Vector3(-0.11, 0.05, -0.01), Vector3(12, 14, 2)], [0.34, Vector3(0.08, 0.13, 0.12), Vector3(48, -8, -14)]]
const FP_THROW := [[0.0, Vector3(0.08, 0.13, 0.12), Vector3(48, -8, -14)], [0.09, Vector3(-0.05, 0.12, -0.24), Vector3(-6, 8, 4)], [0.20, Vector3(-0.14, -0.08, -0.22), Vector3(-26, 16, 14)], [0.42, Vector3(-0.05, -0.36, -0.02), Vector3(-10, 6, 6)]]
const FP_PIN := [[0.0, Vector3(-0.22, -0.34, 0.08), Vector3(0, 0, 0)], [0.11, Vector3.ZERO, Vector3(0, -12, 0)], [0.16, Vector3.ZERO, Vector3(0, -12, 0)], [0.24, Vector3(-0.17, 0.0, 0.05), Vector3(12, 20, 10)], [0.38, Vector3(-0.28, -0.40, 0.10), Vector3(0, 20, 0)]]

const SLASH := [
	[[0.0, Vector3.ZERO, Vector3.ZERO], [0.06, Vector3(0.20, 0.16, 0.20), Vector3(30, -55, -20)], [0.15, Vector3(-0.22, 0.05, -0.20), Vector3(-10, 45, 30)], [0.27, Vector3(-0.38, -0.12, 0.02), Vector3(-20, 85, 40)], [0.56, Vector3.ZERO, Vector3.ZERO]],
	[[0.0, Vector3.ZERO, Vector3.ZERO], [0.06, Vector3(-0.34, 0.08, 0.06), Vector3(0, 80, 20)], [0.15, Vector3(0.06, 0.10, -0.20), Vector3(-5, -15, -20)], [0.27, Vector3(0.26, 0.02, 0.06), Vector3(0, -65, -30)], [0.56, Vector3.ZERO, Vector3.ZERO]],
]
const COCK := [[0.0, Vector3.ZERO, Vector3.ZERO], [0.12, Vector3(-0.17, -0.10, 0.06), Vector3(0, 25, 0)], [0.20, Vector3(-0.17, -0.10, 0.06), Vector3(0, 25, 0)], [0.34, Vector3(0.16, 0.20, 0.44), Vector3(65, -15, 0)]]
const THROW := [[0.0, Vector3(0.16, 0.20, 0.44), Vector3(65, -15, 0)], [0.09, Vector3(0.0, 0.30, -0.14), Vector3(-10, 0, 0)], [0.20, Vector3(-0.16, -0.10, -0.18), Vector3(-70, 15, 0)], [0.34, Vector3(-0.24, -0.34, 0.02), Vector3(-90, 25, 0)], [0.62, Vector3.ZERO, Vector3.ZERO]]


static func length(keys: Array) -> float:
	return keys[-1][0]


static func at(keys: Array, t: float) -> Transform3D:
	var i := 0
	while i < keys.size() - 2 and t > keys[i + 1][0]:
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var k := smoothstep(0.0, 1.0, (t - a[0]) / (b[0] - a[0]))
	var qa := Quaternion.from_euler(a[2] * (PI / 180.0))
	var qb := Quaternion.from_euler(b[2] * (PI / 180.0))
	return Transform3D(Basis(qa.slerp(qb, k)), (a[1] as Vector3).lerp(b[1], k))


## Shape of one stride. length = metres per full cycle, duty = share of it a foot is planted.
static func stride(speed: float, crouch: float) -> Dictionary:
	var run := clampf((speed - 2.7) / 2.6, 0.0, 1.0)
	var len := lerpf(1.42, 2.45, run) * lerpf(1.0, 0.74, crouch) * clampf(speed / 1.8, 0.4, 1.0)
	return {run = run, length = len, duty = lerpf(0.62, 0.36, run)}


## Foot along the direction of travel, ankle lift, and pitch (negative = toes down).
static func foot(phase: float, s: Dictionary) -> Vector3:
	var reach: float = s.length * s.duty
	var run: float = s.run
	if phase < s.duty:
		var u: float = phase / s.duty
		var off := smoothstep(0.55, 1.0, u)
		return Vector3((0.5 - u) * reach, 0.105 * off, 0.32 * (1.0 - run * 0.7) * (1.0 - smoothstep(0.0, 0.22, u)) - 0.80 * off)
	var u: float = (phase - s.duty) / (1.0 - s.duty)
	var k := u * u * (3.0 - 2.0 * u)
	var lift := lerpf(0.07, 0.27, run) * sin(PI * pow(u, 0.8)) + 0.105 * (1.0 - u) * (1.0 - u)
	var pitch := lerpf(-0.80, 0.32 * (1.0 - run * 0.7), smoothstep(0.1, 0.95, u)) - 0.75 * run * sin(PI * minf(1.0, u * 1.5)) * (1.0 - u)
	return Vector3(lerpf(-0.5, 0.5, k) * reach, lift, pitch)


## Weapon handling, in the weapon's own space. at = underside of the magazine, pull = way out,
## bolt = where the left hand works the action.
const RELOAD := {
	"rifle": {at = Vector3(0, -0.224, -0.124), pull = Vector3(0, -0.97, -0.24), bolt = Vector3(-0.045, 0.0365, -0.264)},
	"smg": {at = Vector3(0, -0.224, -0.067), pull = Vector3(0, -1, 0), bolt = Vector3(-0.041, 0.0365, -0.134)},
	"sniper": {at = Vector3(0, -0.104, -0.103), pull = Vector3(0, -1, 0)},
	"shotgun": {at = Vector3(0, -0.044, -0.030)},
	"pistol": {at = Vector3(0, -0.119, 0.053), pull = Vector3(0, -0.98, 0.17)},
}
const MAG_OUT := 0.10  ## share of the reload when the empty magazine drops
const POUCH := 0.27  ## the hand has the new one
const MAG_IN := 0.56
const BOLT := 0.77  ## the action slams shut
# [share of the reload, metres, radians]: the whole weapon works with the hands
const RELOAD_GUN := [
	[0.0, Vector3.ZERO, Vector3.ZERO], [0.08, Vector3(-0.035, 0.030, 0.015), Vector3(0.20, 0.10, -0.34)], [0.13, Vector3(-0.030, 0.042, 0.020), Vector3(0.27, 0.12, -0.24)],
	[0.24, Vector3(-0.045, 0.026, 0.020), Vector3(0.24, 0.10, -0.44)], [0.44, Vector3(-0.050, 0.030, 0.025), Vector3(0.26, 0.12, -0.42)], [0.52, Vector3(-0.050, 0.022, 0.025), Vector3(0.23, 0.12, -0.40)],
	[0.56, Vector3(-0.046, 0.054, 0.020), Vector3(0.31, 0.11, -0.36)], [0.62, Vector3(-0.045, 0.030, 0.015), Vector3(0.20, 0.08, -0.44)], [0.70, Vector3(-0.040, 0.026, 0.010), Vector3(0.14, 0.02, -0.52)],
	[0.755, Vector3(-0.036, 0.022, 0.040), Vector3(0.18, 0.00, -0.50)], [0.785, Vector3(-0.034, 0.024, -0.012), Vector3(0.11, 0.02, -0.46)], [0.86, Vector3(-0.014, 0.008, 0.0), Vector3(0.03, 0.02, -0.12)], [0.94, Vector3(0.002, -0.006, 0.0), Vector3(-0.02, 0.0, 0.03)], [1.0, Vector3.ZERO, Vector3.ZERO],
]
const RELOAD_GUN_PLAIN := [  # no action to work afterwards
	[0.0, Vector3.ZERO, Vector3.ZERO], [0.08, Vector3(-0.035, 0.030, 0.015), Vector3(0.20, 0.10, -0.34)], [0.13, Vector3(-0.030, 0.042, 0.020), Vector3(0.27, 0.12, -0.24)],
	[0.24, Vector3(-0.045, 0.026, 0.020), Vector3(0.24, 0.10, -0.44)], [0.44, Vector3(-0.050, 0.030, 0.025), Vector3(0.26, 0.12, -0.42)], [0.52, Vector3(-0.050, 0.022, 0.025), Vector3(0.23, 0.12, -0.40)],
	[0.56, Vector3(-0.046, 0.054, 0.020), Vector3(0.31, 0.11, -0.36)], [0.64, Vector3(-0.045, 0.028, 0.015), Vector3(0.20, 0.08, -0.36)], [0.69, Vector3(-0.044, 0.044, 0.012), Vector3(0.24, 0.07, -0.32)], [0.82, Vector3(-0.012, 0.006, 0.0), Vector3(0.03, 0.02, -0.08)], [0.92, Vector3(0.0, -0.005, 0.0), Vector3(-0.02, 0.0, 0.02)], [1.0, Vector3.ZERO, Vector3.ZERO],
]
const CYCLE := 0.95  ## seconds to work the sniper bolt


## Smooth curve through every key without stopping at any of them.
static func _curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ts: Array, u: float) -> Vector3:
	var h: float = ts[2] - ts[1]
	var m1 := (c - a) / maxf(ts[2] - ts[0], 0.001) * h
	var m2 := (d - b) / maxf(ts[3] - ts[1], 0.001) * h
	var k := clampf((u - ts[1]) / h, 0.0, 1.0)
	var k2 := k * k
	var k3 := k2 * k
	return b * (2 * k3 - 3 * k2 + 1) + m1 * (k3 - 2 * k2 + k) + c * (3 * k2 - 2 * k3) + m2 * (k3 - k2)


static func _around(keys: Array, u: float) -> Array:
	var i := 0
	while i < keys.size() - 2 and u > keys[i + 1][0]:
		i += 1
	return [keys[maxi(i - 1, 0)], keys[i], keys[i + 1], keys[mini(i + 2, keys.size() - 1)]]


static func _pick(u: float, keys: Array) -> Transform3D:
	var q := _around(keys, u)
	var ts := [q[0][0], q[1][0], q[2][0], q[3][0]]
	var k := smoothstep(0.0, 1.0, (u - ts[1]) / (ts[2] - ts[1]))
	var b: Basis = (q[1][1] as Transform3D).basis.orthonormalized().slerp((q[2][1] as Transform3D).basis.orthonormalized(), k)
	return Transform3D(b, _curve(q[0][1].origin, q[1][1].origin, q[2][1].origin, q[3][1].origin, ts, u))


## Offset (metres) and rotation (radians) of the weapon while reloading.
static func reload_gun(id: String, u: float) -> Array:
	var q := _around(RELOAD_GUN if RELOAD[id].has("bolt") else RELOAD_GUN_PLAIN, u)
	var ts := [q[0][0], q[1][0], q[2][0], q[3][0]]
	return [_curve(q[0][1], q[1][1], q[2][1], q[3][1], ts, u), _curve(q[0][2], q[1][2], q[2][2], q[3][2], ts, u)]


const PULL := 0.050  ## travel of the charging handle


## Left hand with the palm to the right, thumb on top and the forearm coming from below.
static func side_on(pitch: float, roll: float) -> Basis:
	return Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)


## Charging handle during a reload: hauled back by the hand, home by its spring.
static func charge(id: String, u: float) -> Transform3D:
	if not RELOAD[id].has("bolt"):
		return Transform3D.IDENTITY
	return Transform3D(Basis.IDENTITY, Vector3(0, 0, PULL * smoothstep(0.69, 0.755, u) * (1.0 - smoothstep(0.768, 0.780, u))))


## Left hand during a reload. u = 0..1, fore = its normal hold, away = the pouch.
static func reload_hand(id: String, u: float, fore: Transform3D, away: Transform3D) -> Transform3D:
	var r: Dictionary = RELOAD[id]
	var on := Transform3D(Basis.IDENTITY, r.at)
	var off := Transform3D(Basis(Vector3.RIGHT, 0.30) * Basis(Vector3.BACK, 0.18), r.at + r.pull * 0.13 + Vector3(-0.03, 0, 0.03))
	var line_up := on.translated(r.pull * 0.055)
	var slap := on.translated(r.pull * 0.045)
	var keys := [[0.0, fore], [0.09, fore.translated(Vector3(-0.05, -0.07, 0.04))], [0.23, away], [POUCH, away], [0.40, off], [0.49, line_up], [MAG_IN, on], [0.585, on]]
	if r.has("bolt"):
		# hook the fingers over the handle, haul it back, let it fly
		var turn := side_on(0.95, -1.25)
		var b := Transform3D(turn, r.bolt - turn * Vector3(0.020, 0.012, -0.014))
		keys += [[0.635, b.translated(Vector3(-0.055, -0.045, 0.02))], [0.69, b], [0.755, b.translated(Vector3(0, 0, PULL))], [0.785, b.translated(Vector3(-0.045, -0.012, PULL + 0.022))], [0.88, fore.translated(Vector3(-0.03, -0.035, 0.02))], [0.94, fore]]
	else:
		keys += [[0.64, slap], [0.685, on], [0.71, on], [0.80, fore.translated(Vector3(-0.03, -0.03, 0.02))], [0.88, fore]]
	return _pick(u, keys + [[1.0, fore]])


## The old magazine falls free, the new one rides in the hand until it seats.
## down = gravity direction in weapon space, secs = length of the reload.
static func mag(id: String, u: float, hand: Transform3D, down: Vector3, secs: float) -> Transform3D:
	if u <= MAG_OUT or u >= MAG_IN:
		return Transform3D.IDENTITY
	var at: Vector3 = RELOAD[id].at
	if u < POUCH - 0.01:
		var t := (u - MAG_OUT) * secs
		var slide: Vector3 = RELOAD[id].pull * minf(t * 1.4, 0.10)
		return Transform3D(Basis.IDENTITY, at + slide + down * 4.9 * t * t) * Transform3D(Basis(Vector3.RIGHT, maxf(0.0, t - 0.07) * 5.0), Vector3.ZERO).translated_local(-at)
	return hand.translated_local(-at)


## How far the weapon is brought in and tilted to work on it, 0..1.
static func handling(u: float) -> float:
	return smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.82, 0.95, u))


## Short knock when the magazine seats and when the action closes.
static func knock(u: float) -> float:
	return maxf(0.0, 1.0 - absf(u - MAG_IN - 0.01) / 0.03) + 0.7 * maxf(0.0, 1.0 - absf(u - BOLT - 0.01) / 0.025)


## Sniper bolt t seconds after the shot: up, back, forward, down.
static func cycle(t: float) -> Transform3D:
	var u := (t - 0.22) / (CYCLE - 0.22)
	var up := smoothstep(0.18, 0.32, u) * (1.0 - smoothstep(0.70, 0.84, u))
	var back := smoothstep(0.32, 0.48, u) * (1.0 - smoothstep(0.54, 0.70, u))
	var axis := Vector3(0, 0.034, 0)
	return Transform3D(Basis(Vector3.BACK, 0.95 * up), axis + Vector3(0, 0, 0.075 * back)).translated_local(-axis)


## Right hand while cycling: leaves the grip, carries the bolt knob, returns.
static func cycle_hand(t: float, grip: Transform3D) -> Transform3D:
	var u := (t - 0.22) / (CYCLE - 0.22)
	# the knob is pinched between thumb and forefinger; the hand only half follows its turn
	var knob := cycle(t) * Vector3(0.056, 0.013, 0.083)
	var lift := smoothstep(0.013, 0.055, knob.y)
	var turn := Basis(Vector3.UP, 0.30) * Basis(Vector3.RIGHT, 0.45) * Basis(Vector3.BACK, lerpf(-0.65, -0.15, lift))
	var hold := Transform3D(turn, knob - turn * Vector3(-0.006, 0.040, -0.030))
	return grip.interpolate_with(hold, smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.86, 1.0, u)))


const PUMP := 0.095  ## travel of the fore-end, metres


## Fore-end of the shotgun t seconds after the shot: hauled back, slammed home.
static func pump(t: float) -> Vector3:
	return Vector3(0, 0, PUMP * smoothstep(0.20, 0.31, t) * (1.0 - smoothstep(0.40, 0.50, t)))


## Weapon rolled over to feed shells. o = how far it has been brought in, u = this shell.
static func shell_gun(o: float, u: float) -> Array:
	var push := bump(u, 0.58, 0.74, 0.92) * o
	return [Vector3(-0.045, 0.040, 0.015) * o + Vector3(0.0, 0.008, -0.006) * push, Vector3(0.30, 0.10, -0.62) * o + Vector3(0.03, 0.0, 0.03) * push]


## Left hand fetching one shell and thumbing it into the port. The loop closes on itself.
static func shell_hand(o: float, u: float, fore: Transform3D, away: Transform3D) -> Transform3D:
	var at: Vector3 = RELOAD.shotgun.at
	var on := Transform3D(Basis(Vector3.RIGHT, 0.35), at)
	var off := on.translated(Vector3(-0.02, -0.055, 0.05))
	var pouch := off.interpolate_with(away, 0.55)
	var loop := _pick(u, [[0.0, off], [0.22, pouch], [0.34, pouch], [0.58, on.translated(Vector3(-0.006, -0.026, 0.040))], [0.76, on], [0.84, on], [1.0, off]])
	return fore.interpolate_with(loop, smoothstep(0.0, 1.0, o))


## From the wrist back along the forearm when the hand is straight, in glove space.
const WRIST_AXIS := Vector3(-0.18, -0.24, 0.95)
const WRIST_MAX := 0.85  ## radians a free wrist may bend before the whole hand gives


## Turn a hand about its wrist until it bends no more than WRIST_MAX from the forearm.
## back = direction from wrist to elbow, same space as hold.
static func ease_wrist(hold: Transform3D, wrist: Vector3, back: Vector3) -> Transform3D:
	var axis := (hold.basis * WRIST_AXIS).normalized()
	var over := axis.angle_to(back) - WRIST_MAX
	if over <= 0.0:
		return hold
	var pin := hold * wrist
	var b := Basis(axis.cross(back).normalized(), over) * hold.basis
	return Transform3D(b, pin - b * wrist)


## Left hand opening while it travels during a reload, 0 closed .. 1 flat.
static func reload_open(id: String, u: float) -> float:
	if u <= 0.0:
		return 0.0
	var o := 0.6 * bump(u, 0.0, 0.06, 0.24)
	if RELOAD[id].has("bolt"):
		return o + 0.7 * bump(u, 0.585, 0.635, 0.69) + 0.6 * bump(u, 0.755, 0.80, 0.94)
	return o + 0.7 * bump(u, 0.585, 0.65, 0.88)


static func bump(u: float, a: float, top: float, b: float) -> float:
	return smoothstep(a, top, u) * (1.0 - smoothstep(top, b, u))


## Right hand while cycling: opens off the grip, closes on the knob, opens to return.
static func cycle_open(t: float) -> float:
	var u := (t - 0.22) / (CYCLE - 0.22)
	return bump(u, 0.0, 0.08, 0.17) + bump(u, 0.84, 0.92, 1.0)


const CODE := [0, 5, 2, 7, 3, 1, 6]


## Centre of a key on the bomb case, in the case's own space.
static func key_at(i: int) -> Vector3:
	return Vector3(-0.045 + (i % 4) * 0.03, 0.123, -0.018 + (i / 4) * 0.022)


## Right hand typing the code. p = progress of planting, tip = index fingertip in hand space.
## Returns [hand on the case, how far it is into typing, how hard it presses].
static func typing(p: float, tip: Vector3) -> Array:
	var on := smoothstep(0.03, 0.12, p) * (1.0 - smoothstep(0.72, 0.80, p))
	var beat := clampf((p - 0.12) / 0.60, 0.0, 0.999) * CODE.size()
	var n := int(beat)
	var f := beat - n
	var key := key_at(CODE[maxi(n - 1, 0)]).lerp(key_at(CODE[n]), smoothstep(0.0, 0.45, f))
	var press := sin(PI * clampf((f - 0.45) / 0.5, 0.0, 1.0)) * float(p > 0.12 and p < 0.72)
	# the finger does the pressing, the wrist only follows
	var turn := Basis(Vector3.UP, 0.42) * Basis(Vector3.RIGHT, -0.62 - press * 0.10) * Basis(Vector3.BACK, 0.75)
	var at := key + Vector3.UP * (0.007 + 0.016 * (1.0 - press) + 0.010 * sin(PI * minf(f / 0.45, 1.0)))
	var carry := Transform3D(Basis(Vector3.BACK, 0.10), Vector3(0.196, 0.062, 0.02))
	return [carry.interpolate_with(Transform3D(turn, at - turn * tip), on), on, press]
