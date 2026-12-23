class_name Grenade
extends Node3D

signal exploded(g: Grenade)
signal bounced(g: Grenade)

const THROW_SPEED := 16.0
const GRAVITY := 14.0
const FUSE := 2.2

var velocity := Vector3.ZERO
var fuse := FUSE
var thrower: Combatant


func step(dt: float) -> void:
	fuse -= dt
	if fuse <= 0.0:
		exploded.emit(self)
		return
	velocity.y -= GRAVITY * dt
	var from := global_position
	var motion := velocity * dt
	var q := PhysicsRayQueryParameters3D.create(from, from + motion + motion.normalized() * 0.08, Combatant.LAYER_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		global_position = hit.position + hit.normal * 0.081
		if velocity.length() > 2.0:
			bounced.emit(self)
		velocity = velocity.bounce(hit.normal) * 0.45
	else:
		global_position = from + motion
