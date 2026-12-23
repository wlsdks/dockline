class_name MeshMerge
extends RefCounted
## Collapses many small primitives into one mesh to keep draw calls low.

static func _append(dst: Dictionary, mesh: Mesh, xf: Transform3D, tint: Color) -> void:
	var a := mesh.surface_get_arrays(0)
	var base: int = dst.v.size()
	var nb := xf.basis.inverse().transposed()
	for p in a[Mesh.ARRAY_VERTEX]:
		dst.v.append(xf * p)
		dst.c.append(tint)
	for n in a[Mesh.ARRAY_NORMAL]:
		dst.n.append((nb * n).normalized())
	for i in a[Mesh.ARRAY_INDEX]:
		dst.i.append(base + i)


static func _new() -> Dictionary:
	return {v = PackedVector3Array(), n = PackedVector3Array(), c = PackedColorArray(), i = PackedInt32Array()}


static func _surface(out: ArrayMesh, d: Dictionary, m: Material) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = d.v
	a[Mesh.ARRAY_NORMAL] = d.n
	a[Mesh.ARRAY_COLOR] = d.c
	a[Mesh.ARRAY_INDEX] = d.i
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	out.surface_set_material(out.get_surface_count() - 1, m)


## Merges every static mesh below root by material. Colliders are left alone.
static func bake_static(root: Node3D) -> void:
	var groups := {}
	var parts := root.find_children("*", "MeshInstance3D", true, false)
	for p in parts:
		var m: Material = p.material_override
		if p.mesh is PlaneMesh or p.has_meta("keep") or (m is StandardMaterial3D and m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED):
			continue
		var key := [m, p.cast_shadow]
		if not groups.has(key):
			groups[key] = _new()
		_append(groups[key], p.mesh, root.global_transform.affine_inverse() * p.global_transform, Color.WHITE)
		p.get_parent().remove_child(p)
		p.free()
	for key in groups:
		var out := ArrayMesh.new()
		_surface(out, groups[key], key[0])
		var mi := MeshInstance3D.new()
		mi.mesh = out
		mi.cast_shadow = key[1]
		root.add_child(mi)
