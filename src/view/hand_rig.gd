class_name HandRig
extends RefCounted
## Finger joints of one glove. All zero is the closed grip it was modelled in.

# joint -> [opening to a flat hand, closing to a fist, seconds-ish lag]; radians
const RIGHT := {
	"m1": [0.28, -0.10], "m2": [0.92, -0.10], "m3": [0.60, -0.15], "m4": [0.72, -0.20],
	"r1": [0.24, -0.12], "r2": [0.86, -0.12], "r3": [0.56, -0.15], "r4": [0.66, -0.20],
	"p1": [0.16, -0.16], "p2": [0.78, -0.14], "p3": [0.50, -0.15], "p4": [0.60, -0.20],
}
const LEFT := {
	"i1": [0.24, -0.25], "i2": [0.80, -0.55], "i3": [0.34, -0.55],
	"m1": [0.20, -0.25], "m2": [0.74, -0.60], "m3": [0.32, -0.60],
	"r1": [0.14, -0.25], "r2": [0.66, -0.65], "r3": [0.30, -0.60],
	"p1": [0.06, -0.25], "p2": [0.56, -0.70], "p3": [0.26, -0.60],
}
# the right index has its own jobs: [straight, trigger squeezed, wrapped with the others]
const INDEX := {"i1": [0.16, -0.05, -0.08], "i2": [0.34, -0.20, -0.72], "i3": [0.60, -0.34, -0.55]}
const LAG := {"i": 30.0, "m": 27.0, "r": 23.0, "p": 20.0, "t": 24.0}  ## little finger trails

var node: Node3D
var _sk: Skeleton3D
var _axis: Vector3  ## opening direction of the fingers; the thumb opens the other way
var _left: bool
var _now := {}
var _rest := {}
var _id := {}
var _tip: Vector3
var _tip_now: Vector3


func _init(hand: Node3D, left: bool) -> void:
	node = hand
	_left = left
	_axis = Vector3.FORWARD if left else Vector3.DOWN
	_sk = hand.find_children("*", "Skeleton3D", true, false)[0]
	_tip = hand.get_node("Tip").position
	_tip_now = _tip
	for i in _sk.get_bone_count():
		var n := _sk.get_bone_name(i)
		_id[n] = i
		_rest[n] = _sk.get_bone_global_rest(i)
		_now[n] = 0.0


## Tip of the index finger in hand space, as last posed.
func tip() -> Vector3:
	return _tip_now


## open: 0 closed grip, 1 flat hand, down to -1 a tight fist.
## index: 0 rests on the trigger, 1 squeezes it, -1 points. wrap: 1 closes it with the rest.
func pose(dt: float, open: float, index := 0.0, thumb := 0.0, wrap := 0.0) -> void:
	var want := {"t1": -0.10 * open - 0.25 * thumb, "t2": -0.16 * open - 0.30 * thumb, "t3": -0.14 * open - 0.35 * thumb}
	var table := LEFT if _left else RIGHT
	for n: String in table:
		want[n] = table[n][0] * open if open >= 0.0 else -table[n][1] * open
	if not _left:
		for n: String in INDEX:
			var e: Array = INDEX[n]
			want[n] = e[0] * maxf(open * 0.9, -index) + e[1] * maxf(index, 0.0) + e[2] * wrap * (1.0 - clampf(open, 0.0, 1.0))
	var g := {"palm": _rest["palm"]}
	for f: String in ["i", "m", "r", "p", "t"]:
		var k: float = 1.0 - exp(-LAG[f] * dt)
		var up := "palm"
		for j in range(1, 5):
			var n := f + str(j)
			if not want.has(n):
				break
			_now[n] = lerpf(_now[n], want[n], k)
			var at: Transform3D = g[up] * ((_rest[up] as Transform3D).affine_inverse() * _rest[n])
			# turn about the joint, along the hand's own curl axis carried by the parent
			var axis: Vector3 = (g[up].basis * _rest[up].basis.inverse() * _axis).normalized()
			g[n] = Transform3D(Basis(axis, _now[n]) * at.basis, at.origin)
			_sk.set_bone_pose_rotation(_id[n], (g[up].basis.inverse() * g[n].basis).get_rotation_quaternion())
			up = n
	_tip_now = g["i3"] * ((_rest["i3"] as Transform3D).affine_inverse() * _tip)
