class_name Ballistics
extends RefCounted
## Bullet path through cover. Each weapon has a "pierce" budget; every surface spends
## part of it, and damage falls in proportion to what has been spent.

## surface: [fixed cost, cost per metre]
const SURFACES := {
	"wood": [0.15, 0.15],
	"drum": [0.35, 0.20],
	"steel": [0.50, 0.10],
	"concrete": [0.60, 1.00],
}
const BODY_COST := 0.45
const MAX_LAYERS := 8


## Returns {end, normal, surface, spent, holes: [{pos, normal, surface}], hits: [{who, zone, pos, spent, wall}]}.
## surface is "" when the bullet flew its full reach.
static func trace(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, reach: float, power: float, exclude: Array[RID], mask: int) -> Dictionary:
	var out := {end = from + dir * reach, normal = Vector3.ZERO, surface = "", spent = 0.0, holes = [], hits = []}
	var skip := exclude.duplicate()
	var start := from
	var wall := false
	for i in MAX_LAYERS:
		var q := PhysicsRayQueryParameters3D.create(start, from + dir * reach, mask)
		q.collide_with_areas = true
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return out
		var col: Object = hit.collider
		var surface := "flesh"
		var cost := BODY_COST
		var thick := 0.0
		if col.has_meta("who"):
			var who: Combatant = col.get_meta("who")
			out.hits.append({who = who, zone = col.get_meta("zone"), pos = hit.position, spent = out.spent, wall = wall})
			skip.append_array(who._hit_rids)
		else:
			surface = col.get_meta("surface", "solid")
			thick = _thickness(col, hit.position, dir) if SURFACES.has(surface) else INF
			cost = SURFACES[surface][0] + SURFACES[surface][1] * thick if thick < INF else INF
			wall = true
			skip.append(hit.rid)
		if out.spent + cost >= power or i == MAX_LAYERS - 1:
			out.end = hit.position
			out.normal = hit.normal
			out.surface = surface
			return out
		out.spent += cost
		out.holes.append({pos = hit.position, normal = hit.normal, surface = surface})
		if surface != "flesh":
			out.holes.append({pos = hit.position + dir * thick, normal = dir, surface = surface})
		# continue from just inside the exit face, so a touching neighbour is not skipped
		start = hit.position + dir * maxf(0.0, thick - 0.01)
	return out


static func damage_left(spent: float, power: float) -> float:
	return 1.0 if spent <= 0.0 else clampf(1.0 - spent / power, 0.0, 1.0)


## Distance from the entry point to the far side of a box collider; INF for other shapes.
static func _thickness(body: Object, entry: Vector3, dir: Vector3) -> float:
	var cs := (body as Node).get_child(0) as CollisionShape3D
	if cs == null or not cs.shape is BoxShape3D:
		return INF
	var inv := cs.global_transform.affine_inverse()
	var p := inv * entry
	var d := inv.basis * dir
	var half: Vector3 = cs.shape.size / 2.0
	var t := INF
	for a in 3:
		if absf(d[a]) > 0.00001:
			t = minf(t, (half[a] * signf(d[a]) - p[a]) / d[a])
	return maxf(0.0, t)
