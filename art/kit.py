# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Dockline contributors
"""Modelling helpers. Every shape is built from numbers in this folder: no imported
meshes, textures, add-ons or Blender sample assets.
Axes while modelling: +X right, +Y forward (barrel / facing), +Z up, metres."""
import bpy, bmesh, math, sys
import numpy as np
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree

parts = []
# Index is baked into vertex colour so one draw call covers every surface type.
MATS = ["steel_dark", "steel", "poly", "tan", "rubber", "paint", "olive", "blade", "light", "cloth", "gear", "strap", "dark", "glove", "boot", "accent", "visor", "metal", "wood", "white", "crane", "hull", "container"]


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts.clear()


def mat(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


def obj_from(bm, name="part"):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def baked(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    ob.modifiers.clear()
    ob.data = me
    return ob


def finish(ob, material, bevel=0.0015, seg=2, cuts=(), bone=None, smooth_angle=38, grain=0, lit=0.0, group=0):
    """Boolean cuts, bevel (bevel faces remembered as worn edges), shading."""
    for c in cuts:
        m = ob.modifiers.new("cut", "BOOLEAN")
        m.operation, m.solver, m.object = "DIFFERENCE", "EXACT", c
    if cuts:
        baked(ob)
        for c in cuts:
            bpy.data.objects.remove(c)
    ob.data.materials.clear()
    ob.data.materials.append(mat(material))
    ob.data.materials.append(mat("_edge"))
    for p in ob.data.polygons:
        p.material_index = 0
    if bevel > 0:
        m = ob.modifiers.new("bevel", "BEVEL")
        m.width, m.segments, m.limit_method = bevel, seg, "ANGLE"
        m.angle_limit = math.radians(32)
        m.material = 1
        m.harden_normals = True
        for p in ob.data.polygons:
            p.use_smooth = True
        baked(ob)
    else:
        for p in ob.data.polygons:
            p.use_smooth = True
        ob.data.set_sharp_from_angle(angle=math.radians(smooth_angle))
    me = ob.data
    wear = np.array([1.0 if p.material_index == 1 else 0.0 for p in me.polygons])
    a = me.attributes.new("wear", "FLOAT", "FACE")
    a.data.foreach_set("value", wear)
    g = me.attributes.new("grain", "FLOAT", "FACE")
    g.data.foreach_set("value", np.full(len(me.polygons), grain, "f"))
    g = me.attributes.new("group", "FLOAT", "FACE")
    g.data.foreach_set("value", np.full(len(me.polygons), group, "f"))
    g = me.attributes.new("lit", "FLOAT", "FACE")
    g.data.foreach_set("value", np.full(len(me.polygons), lit, "f"))
    for p in me.polygons:
        p.material_index = 0
    me.materials.pop(index=1)
    if bone:
        g = ob.vertex_groups.new(name=bone)
        g.add(range(len(me.vertices)), 1.0, "REPLACE")
    parts.append(ob)
    return ob


def extrude(poly3, vec):
    bm = bmesh.new()
    a = [bm.verts.new(p) for p in poly3]
    b = [bm.verts.new(Vector(p) + Vector(vec)) for p in poly3]
    n = len(a)
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(n):
        bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]))
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bmesh.ops.join_triangles(bm, faces=bm.faces, angle_face_threshold=0.01, angle_shape_threshold=3.1)
    return obj_from(bm)


def loops(ob, axis, *at):
    """Extra edge loops. Occlusion is stored per vertex, so long panels whose ends
    are tucked under a frame need vertices out in the open too."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    n = Vector([float(i == axis) for i in range(3)])
    for d in at:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=n * d, plane_no=n)
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def side(pts, w, x=0.0):
    """Side profile (forward, up) extruded across X."""
    return extrude([(x - w / 2, y, z) for y, z in pts], (w, 0, 0))


def front(pts, y0, y1):
    """Front profile (right, up) extruded forward."""
    return extrude([(x, y0, z) for x, z in pts], (0, y1 - y0, 0))


def top(pts, z0, z1):
    return extrude([(x, y, z0) for x, y in pts], (0, 0, z1 - z0))


def box(c, s, rot=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    m = Matrix.Translation(c) @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X") @ Matrix.Diagonal((*s, 1))
    bm.transform(m)
    return obj_from(bm)


def frame(a, b):
    d = (Vector(b) - Vector(a)).normalized()
    u = d.orthogonal().normalized() if abs(d.y) < 0.99 else Vector((1, 0, 0))
    return d, u, d.cross(u)


def lathe(a, b, prof, seg=28):
    """Revolve (distance from a, radius) pairs around the axis a to b."""
    d, u, v = frame(a, b)
    bm = bmesh.new()
    rings = []
    for t, r in prof:
        o = Vector(a) + d * t
        rings.append([bm.verts.new(o + (u * math.cos(k * math.tau / seg) + v * math.sin(k * math.tau / seg)) * max(r, 1e-5)) for k in range(seg)])
    for p, q in zip(rings, rings[1:]):
        for k in range(seg):
            bm.faces.new((p[k], p[(k + 1) % seg], q[(k + 1) % seg], q[k]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    return obj_from(bm)


def cyl(a, b, r, seg=24):
    return lathe(a, b, [(0, r), ((Vector(b) - Vector(a)).length, r)], seg)


def sweep(path, w, h, up=(1, 0, 0)):
    """Rectangular bar along a polyline; `up` is the fixed width direction."""
    bm = bmesh.new()
    path = [Vector(p) for p in path]
    x = Vector(up).normalized()
    rings = []
    for i, p in enumerate(path):
        t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        n = t.cross(x).normalized()
        rings.append([bm.verts.new(p + x * sx * w / 2 + n * sy * h / 2) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    for p, q in zip(rings, rings[1:]):
        for k in range(4):
            bm.faces.new((p[k], p[(k + 1) % 4], q[(k + 1) % 4], q[k]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    return obj_from(bm)


def band(c, rx, ry, z0, z1, thick, a0=0.0, a1=360.0, seg=40, grow=0.0):
    """Elliptical band around Z. Angle 0 = forward."""
    bm = bmesh.new()
    closed = a1 - a0 >= 360
    n = seg if closed else seg + 1
    cols = []
    for i in range(n):
        a = math.radians(a0 + (a1 - a0) * i / seg)
        s, k = math.sin(a), math.cos(a)
        col = []
        for e, z in ((0, z0), (thick, z0), (thick + grow, z1), (grow, z1)):
            col.append(bm.verts.new((c[0] + s * (rx + e), c[1] + k * (ry + e), z)))
        cols.append(col)
    for i in range(seg):
        p, q = cols[i], cols[(i + 1) % n]
        for k in range(4):
            bm.faces.new((p[k], q[k], q[(k + 1) % 4], p[(k + 1) % 4]))
    if not closed:
        bm.faces.new(cols[0])
        bm.faces.new(cols[-1][::-1])
    return obj_from(bm)


def hull(spheres, seg=18):
    """Convex skin over spheres [(centre, radius)]: capsules, limbs, pads."""
    bm = bmesh.new()
    for c, r in spheres:
        s = r if isinstance(r, tuple) else (r, r, r)
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2, radius=1.0, matrix=Matrix.Translation(c) @ Matrix.Diagonal((*s, 1)))
    res = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=list({g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)}), context="VERTS")
    return obj_from(bm)


def limb(points):
    """Chain of tapered capsules through [(centre, radius)]."""
    return [hull([a, b]) for a, b in zip(points, points[1:])]


def organic(obs, voxel, faces, smooth=6, displace=None):
    """Fuse shapes into one continuous skin."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    m = ob.modifiers.new("r", "REMESH")
    m.mode, m.voxel_size = "VOXEL", voxel
    s = ob.modifiers.new("s", "SMOOTH")
    s.iterations, s.factor = smooth, 0.6
    baked(ob)
    if displace:
        me = ob.data
        nr = [v.normal.copy() for v in me.vertices]
        for v, n in zip(me.vertices, nr):
            v.co += n * displace(v.co)
    if len(ob.data.polygons) * 2 > faces:
        d = ob.modifiers.new("d", "DECIMATE")
        d.ratio = faces / (len(ob.data.polygons) * 2)
        baked(ob)
    return ob


def build(name, ao_dist=0.09, anchors=None, armature=None, out="assets/models"):
    """Join parts, compute occlusion, pack rest position into UVs, export."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    me = ob.data
    nv, nl = len(me.vertices), len(me.loops)
    co = np.empty(nv * 3, "f"); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
    li = np.empty(nl, "i"); me.loops.foreach_get("vertex_index", li)
    tree = BVHTree.FromObject(ob, bpy.context.evaluated_depsgraph_get())
    # gear that may be absent must not leave its shadow on what is always there
    extra = np.empty(len(me.polygons), "f"); me.attributes["group"].data.foreach_get("value", extra)
    fixed, worn_on = tree, np.zeros(nv, bool)
    if extra.any():
        fixed = BVHTree.FromPolygons([v.co[:] for v in me.vertices], [p.vertices[:] for p in me.polygons if extra[p.index] == 0])
        for p in me.polygons:
            if extra[p.index]:
                worn_on[list(p.vertices)] = True
    rng = np.random.default_rng(1)
    dirs = rng.normal(size=(36, 3)); dirs /= np.linalg.norm(dirs, axis=1)[:, None]
    dirs = [Vector(d) for d in dirs]
    ao = np.empty(nv, "f")
    for i, v in enumerate(me.vertices):
        n = v.normal
        o = v.co + n * (ao_dist * 0.02)
        hit = tot = 0.0
        for d in dirs:
            c = d.dot(n)
            if c < 0:
                d, c = -d, -c
            tot += c
            h = (tree if worn_on[i] else fixed).ray_cast(o, d, ao_dist)
            if h[0] is not None:
                hit += c * (1 - h[3] / ao_dist)
        ao[i] = 1 - hit / tot
    wear_f = np.empty(len(me.polygons), "f"); me.attributes["wear"].data.foreach_get("value", wear_f)
    pol = np.repeat(np.arange(len(me.polygons)), [p.loop_total for p in me.polygons])
    grain_f = np.empty(len(me.polygons), "f"); me.attributes["grain"].data.foreach_get("value", grain_f)
    col = np.ones((nl, 4), "f")
    lit_f = np.empty(len(me.polygons), "f"); me.attributes["lit"].data.foreach_get("value", lit_f)
    col[:, 0] = np.maximum(np.clip(ao[li], 0, 1), lit_f[pol])
    col[:, 1] = wear_f[pol]
    group_f = np.empty(len(me.polygons), "f"); me.attributes["group"].data.foreach_get("value", group_f)
    col[:, 3] = 1 - group_f[pol] / 16  # optional gear, switched per soldier in the shader
    names = [m.name for m in me.materials]
    mid = np.array([p.material_index for p in me.polygons])
    ids = np.array([MATS.index(n) if n in MATS else 0 for n in names])
    col[:, 2] = (ids[mid[pol]] + 0.5) / 32
    glass = np.array([names[i] == "lens" for i in mid])
    me.materials.clear()
    me.materials.append(mat("surface"))
    if glass.any():
        me.materials.append(mat("glass"))
    me.polygons.foreach_set("material_index", glass.astype("i"))
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    ca.data.foreach_set("color", col.ravel())
    me.color_attributes.active_color = ca
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    for nm, uv in (("rest_xy", co[li][:, :2]), ("rest_z", np.stack([co[li][:, 2], 1 - grain_f[pol]], 1))):
        me.uv_layers.new(name=nm).data.foreach_set("uv", uv.astype("f").ravel())
    me.attributes.remove(me.attributes["wear"])
    me.attributes.remove(me.attributes["grain"])
    me.attributes.remove(me.attributes["lit"])
    me.attributes.remove(me.attributes["group"])
    for k, p in (anchors or {}).items():
        e = bpy.data.objects.new(k, None)
        e.location = p
        bpy.context.collection.objects.link(e)
    if armature:
        ob.parent = armature
        ob.modifiers.new("arm", "ARMATURE").object = armature
    tris = sum(p.loop_total - 2 for p in me.polygons)
    bpy.ops.export_scene.gltf(filepath=f"{out}/{name}.glb", export_format="GLB", export_yup=True, export_apply=False,
        export_vertex_color="ACTIVE", export_animations=False, export_materials="EXPORT", export_skins=bool(armature))
    print(f"BUILT {name} tris {tris}")
    return ob


def icon(obs, name, turn=0.0, w=512, h=192):
    """White side silhouette for the HUD, rasterised from the same mesh."""
    pts, tris = [], []
    for ob in obs:
        ob.data.calc_loop_triangles()
        n = len(pts)
        pts += [v.co[:] for v in ob.data.vertices]
        tris += [[n + i for i in t.vertices] for t in ob.data.loop_triangles]
    p = np.array(pts)[:, 1:]
    c, s = math.cos(turn), math.sin(turn)
    p = p @ np.array([[c, s], [-s, c]])
    lo, hi = p.min(0), p.max(0)
    k = min((w * 2 - 8) / (hi[0] - lo[0]), (h * 2 - 8) / (hi[1] - lo[1]))
    q = (p - (lo + hi) / 2) * k + np.array([w, h])
    img = np.zeros((h * 2, w * 2), "f")
    for t in tris:
        a, b, d = (q[i] for i in t)
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), d)).astype(int).clip(0)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), d)).astype(int) + 1
        yy, xx = np.mgrid[y0:min(y1, h * 2), x0:min(x1, w * 2)] + 0.5
        e = lambda m, n: (n[0] - m[0]) * (yy - m[1]) - (n[1] - m[1]) * (xx - m[0])
        e0, e1, e2 = e(a, b), e(b, d), e(d, a)
        img[y0:y1, x0:x1][((e0 >= 0) & (e1 >= 0) & (e2 >= 0)) | ((e0 <= 0) & (e1 <= 0) & (e2 <= 0))] = 1
    small = img.reshape(h, 2, w, 2).mean((1, 3))
    rgba = np.ones((h, w, 4), "f"); rgba[..., 3] = small
    im = bpy.data.images.new(name, w, h, alpha=True)
    im.pixels.foreach_set(rgba.ravel())
    im.filepath_raw, im.file_format = f"assets/icons/{name}.png", "PNG"
    im.save()
