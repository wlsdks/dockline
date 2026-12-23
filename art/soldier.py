# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Dockline contributors
"""Original soldier, gloved hands and sleeve. The face is fully covered on purpose,
so the character resembles no real person."""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from kit import *

J = {}
J["hips"] = (0, 0, 0.95); J["spine"] = (0, 0, 1.08); J["chest"] = (0, 0, 1.24)
J["neck"] = (0, -0.01, 1.48); J["head"] = (0, 0, 1.57); J["top"] = (0, 0, 1.80)
for s, k in ((1, "r"), (-1, "l")):
    J["uparm_" + k] = (s * 0.185, 0, 1.43); J["loarm_" + k] = (s * 0.353, 0, 1.206); J["wrist_" + k] = (s * 0.509, 0.013, 0.998)
    J["thigh_" + k] = (s * 0.09, 0, 0.92); J["shin_" + k] = (s * 0.10, 0.012, 0.50); J["foot_" + k] = (s * 0.105, -0.02, 0.09); J["toe_" + k] = (s * 0.11, 0.082, 0.032); J["tip_" + k] = (s * 0.11, 0.17, 0.030)
BONES = [("hips", "spine", None), ("spine", "chest", "hips"), ("chest", "neck", "spine"), ("neck", "head", "chest"), ("head", "top", "neck")]
for k in "rl":
    BONES += [("uparm_" + k, "loarm_" + k, "chest"), ("loarm_" + k, "wrist_" + k, "uparm_" + k),
              ("thigh_" + k, "shin_" + k, "hips"), ("shin_" + k, "foot_" + k, "thigh_" + k), ("foot_" + k, "toe_" + k, "shin_" + k), ("toe_" + k, "tip_" + k, "foot_" + k)]


def rig():
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for b, t, p in BONES:
        e = arm.data.edit_bones.new(b)
        e.head, e.tail = J[b], J[t]
        if p:
            e.parent = arm.data.edit_bones[p]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def seg_dist(p, a, b):
    a, b = Vector(a), Vector(b)
    t = max(0, min(1, (p - a).dot(b - a) / (b - a).length_squared))
    return (p - a - (b - a) * t).length


def skin(ob, bones, power=7):
    groups = {b: ob.vertex_groups.new(name=b) for b in bones}
    tail = {b: t for b, t, _ in BONES}
    for v in ob.data.vertices:
        w = {}
        for b in bones:
            if b[-2:] in ("_r", "_l") and ((v.co.x > 0) != (b[-1] == "r")) and abs(v.co.x) > 0.004:
                continue
            w[b] = 1 / (seg_dist(v.co, J[b], J[tail[b]]) + 0.012) ** power
        best = sorted(w.items(), key=lambda e: -e[1])[:4]
        tot = sum(e[1] for e in best)
        for b, x in best:
            if x / tot > 0.01:
                groups[b].add([v.index], x / tot, "REPLACE")


def folds(p):
    """Cloth creases: strongest near joints, running across the limb."""
    near = 0.0
    for k in "rl":
        for j, r in (("loarm_", 0.13), ("shin_", 0.16), ("uparm_", 0.10), ("thigh_", 0.12), ("foot_", 0.15), ("wrist_", 0.10)):
            near = max(near, 1 - (p - Vector(J[j + k])).length / r)
    q = Vector((p.x * 9, p.y * 9, p.z * 26 + abs(p.x) * 14))
    ridge = 1 - abs(noise.noise(q)) * 2.4
    return ridge * (0.0028 + 0.0095 * max(0, near)) + noise.noise(p * 13) * 0.004


def soldier():
    arm = rig()
    cloth = []
    cloth += [hull([((-0.065, 0, 0.955), 0.108), ((0.065, 0, 0.955), 0.108)]), hull([((-0.055, 0, 0.99), 0.112), ((0.055, 0, 0.99), 0.112), ((-0.06, 0.0, 1.16), 0.108), ((0.06, 0, 1.16), 0.108)])]
    cloth += [hull([((-0.06, 0, 1.14), 0.108), ((0.06, 0, 1.14), 0.108), ((-0.085, 0, 1.34), 0.112), ((0.085, 0, 1.34), 0.112)]), hull([((-0.165, -0.004, 1.42), 0.066), ((0.165, -0.004, 1.42), 0.066), ((0, -0.01, 1.455), 0.075), ((-0.08, 0, 1.33), 0.10), ((0.08, 0, 1.33), 0.10)])]
    for s in (1, -1):
        k = "r" if s > 0 else "l"
        cloth += limb([(J["uparm_" + k], 0.069), ((s * 0.27, 0, 1.317), 0.060), (J["loarm_" + k], 0.052), ((s * 0.44, 0.007, 1.09), 0.050), (J["wrist_" + k], 0.037)])
        cloth += limb([((s * 0.083, 0, 0.90), 0.098), ((s * 0.095, 0.004, 0.70), 0.080), (J["shin_" + k], 0.064), ((s * 0.103, -0.012, 0.32), 0.066), ((s * 0.105, -0.014, 0.205), 0.062), ((s * 0.105, -0.014, 0.17), 0.050)])
    c = organic(cloth, 0.0095, 9000, 8, folds)
    skin(c, ["hips", "spine", "chest", "uparm_r", "uparm_l", "loarm_r", "loarm_l", "thigh_r", "thigh_l", "shin_r", "shin_l"])
    finish(c, "cloth", 0, smooth_angle=180)
    # rounds inside the joints: a sharply bent limb keeps its volume instead of folding flat
    for k in "rl":
        for j, r in (("uparm_", 0.062), ("loarm_", 0.048), ("thigh_", 0.088), ("shin_", 0.060)):
            finish(hull([(J[j + k], r)], 20), "cloth", 0, bone=j + k, smooth_angle=180, lit=0.8)

    # head: balaclava, goggles, helmet, headset
    h = organic([hull([((0, -0.012, 1.665), 0.088), ((0, 0.022, 1.635), 0.078), ((0, 0.044, 1.575), 0.044)]), hull([((0, 0.092, 1.622), 0.011), ((0, 0.100, 1.602), 0.013)])] + limb([((0, -0.012, 1.45), 0.062), ((0, -0.006, 1.585), 0.054)]), 0.007, 1500, 5, lambda p: (1 - abs(noise.noise(p * 40)) * 2) * 0.0012)
    skin(h, ["neck", "head", "chest"], 9)
    finish(h, "dark", 0, smooth_angle=180)
    B = "head"
    finish(band((0, 0.004), 0.082, 0.098, 1.622, 1.688, 0.016, -68, 68, 24), "strap", 0.005, 3, bone=B)
    finish(band((0, 0.006), 0.084, 0.100, 1.630, 1.680, 0.018, -58, 58, 24), "visor", 0.004, 3, bone=B)
    finish(band((0, -0.008), 0.091, 0.103, 1.640, 1.668, 0.006, 60, 300, 24), "strap", 0.0015, bone=B)
    bm = bmesh.new()
    n, m, rows = 44, 12, []
    for i in range(n):
        a = i * math.tau / n
        f = math.cos(a)
        rim = 1.694 + 0.0 * f if f > 0.55 else (1.664 if abs(f) < 0.35 else (1.694 + (0.664 + 0.0 - 0.694) * (0.55 - f) / 0.2 if f > 0.35 else 1.664 - 0.052 * min(1, (-0.35 - f) / 0.4)))
        col = []
        for j in range(m + 1):
            t = j / m
            low = math.acos(max(-1, min(1, (rim - 1.676) / 0.126)))
            ph = 0.0001 + (low - 0.0001) * t
            col.append(bm.verts.new((math.sin(a) * math.sin(ph) * 0.120, f * math.sin(ph) * 0.140 - 0.008, 1.676 + math.cos(ph) * 0.126)))
        rows.append(col)
    for i in range(n):
        a, b = rows[i], rows[(i + 1) % n]
        for j in range(m):
            bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    he = obj_from(bm)
    so = he.modifiers.new("s", "SOLIDIFY"); so.thickness, so.offset = 0.011, -1
    baked(he)
    finish(he, "gear", 0.003, bone=B)
    finish(band((0, -0.008), 0.1185, 0.1385, 1.716, 1.732, 0.0045, 0, 360, 44, -0.004), "accent", 0.001, bone=B)
    finish(box((0, 0.136, 1.742), (0.040, 0.018, 0.044), (0.35, 0, 0)), "strap", 0.004, bone=B)
    finish(box((0, 0.148, 1.742), (0.020, 0.012, 0.024), (0.35, 0, 0)), "metal", 0.003, bone=B)
    finish(sweep([(0, 0.112, 1.765), (0, 0.06, 1.795), (0, -0.01, 1.806), (0, -0.08, 1.786), (0, -0.125, 1.738)], 0.026, 0.007), "strap", 0.002, bone=B)
    for s in (1, -1):
        finish(box((s * 0.119, -0.008, 1.702), (0.012, 0.100, 0.017), (0, s * -0.12, 0)), "metal", 0.003, bone=B)
        finish(lathe((s * 0.082, -0.006, 1.618), (s * 0.128, -0.006, 1.618), [(0, 0.040), (0.018, 0.042), (0.026, 0.036), (0.042, 0.032), (0.046, 0.026)], 24), "dark", 0.0015, bone=B)
        finish(sweep([(s * 0.100, 0.028, 1.660), (s * 0.082, 0.058, 1.590), (s * 0.030, 0.082, 1.546), (0, 0.086, 1.541)], 0.004, 0.013, (0, 1, 0.3)), "strap", 0.001, bone=B)
    finish(sweep([(-0.112, 0.020, 1.600), (-0.098, 0.070, 1.572), (-0.050, 0.112, 1.566)], 0.006, 0.006, (0, 0, 1)), "metal", 0.0015, bone=B)
    finish(hull([((-0.050, 0.114, 1.566), 0.010), ((-0.030, 0.120, 1.567), 0.009)]), "dark", 0, bone=B)

    # plate carrier
    B = "chest"
    plate = [(-0.128, 1.105), (0.128, 1.105), (0.146, 1.135), (0.146, 1.315), (0.092, 1.432), (-0.092, 1.432), (-0.146, 1.315), (-0.146, 1.135)]
    finish(front(plate, 0.088, 0.134), "gear", 0.013, 3, bone=B)
    finish(front(plate, -0.136, -0.088), "gear", 0.013, 3, bone=B)
    finish(band((0, 0), 0.165, 0.112, 1.120, 1.255, 0.014, seg=44), "gear", 0.004, bone=B)
    for z in (1.150, 1.185, 1.220):
        finish(band((0, 0), 0.179, 0.126, z, z + 0.014, 0.0035, seg=44), "strap", 0.0008, 1, bone=B)
    for z in (1.265, 1.295, 1.325):
        finish(box((0, 0.1355, z), (0.250 if z < 1.32 else 0.22, 0.005, 0.013)), "strap", 0.001, 1, bone=B)
    for z in (1.15, 1.18):
        finish(box((0, -0.1375, z), (0.250, 0.005, 0.013)), "strap", 0.001, 1, bone=B)
    for s in (1, -1):
        finish(sweep([(s * 0.082, 0.112, 1.405), (s * 0.096, 0.085, 1.478), (s * 0.102, 0.03, 1.512), (s * 0.102, -0.04, 1.512), (s * 0.096, -0.09, 1.478), (s * 0.082, -0.112, 1.405)], 0.056, 0.018), "gear", 0.004, bone=B)
        finish(box((s * 0.084, 0.138, 1.392), (0.040, 0.012, 0.022)), "dark", 0.003, bone=B)
    for x in (-0.086, 0.0, 0.086):
        finish(box((x, 0.158, 1.172), (0.076, 0.042, 0.108)), "gear", 0.008, 3, bone=B)
        finish(box((x, 0.160, 1.232), (0.058, 0.028, 0.044), (-0.06, 0, 0)), "dark", 0.004, bone=B)
        finish(box((x, 0.1815, 1.196), (0.026, 0.006, 0.076)), "strap", 0.002, bone=B)
    finish(box((0.066, 0.146, 1.352), (0.092, 0.024, 0.058)), "gear", 0.006, bone=B)
    finish(box((-0.066, 0.139, 1.352), (0.068, 0.006, 0.040)), "accent", 0.002, bone=B)
    finish(box((-0.150, 0.066, 1.350), (0.040, 0.034, 0.110), (0, 0.1, 0)), "dark", 0.006, bone=B)
    finish(cyl((-0.160, 0.060, 1.40), (-0.172, 0.030, 1.60), 0.0035, 10), "dark", 0, bone=B)
    # liner closes the space between cloth and carrier when the back bends
    finish(hull([((sx * 0.085, 0, z), (0.082, 0.112, 0.03)) for sx in (-1, 1) for z in (1.135, 1.275)]), "dark", 0, bone=B, lit=0.45)
    # collar, side pouches, radio cable, drinking tube, shears
    finish(band((0, -0.010), 0.070, 0.066, 1.462, 1.506, 0.011, 24, 336, 34, 0.006), "cloth", 0.004, 3, bone=B)
    for s in (1, -1):
        finish(box((s * 0.186, 0.018, 1.178), (0.034, 0.086, 0.104)), "gear", 0.008, 3, bone=B)
        finish(box((s * 0.189, 0.018, 1.222), (0.036, 0.090, 0.026)), "gear", 0.005, 3, bone=B)
        finish(box((s * 0.206, 0.018, 1.196), (0.005, 0.022, 0.050)), "strap", 0.0015, bone=B)
    finish(sweep([(-0.150, 0.082, 1.395), (-0.135, 0.120, 1.405), (-0.105, 0.143, 1.375), (-0.070, 0.150, 1.322)], 0.006, 0.006, (0, 0, 1)), "dark", 0.0015, bone=B)
    finish(box((-0.066, 0.152, 1.310), (0.026, 0.016, 0.034)), "dark", 0.004, bone=B)
    finish(sweep([(0.070, -0.170, 1.43), (0.092, -0.110, 1.505), (0.098, -0.02, 1.531), (0.096, 0.05, 1.520), (0.094, 0.100, 1.455), (0.108, 0.140, 1.38), (0.112, 0.150, 1.30)], 0.011, 0.011), "olive", 0.003, bone=B)
    finish(hull([((0.112, 0.152, 1.300), 0.009), ((0.113, 0.155, 1.276), 0.007)], 12), "dark", 0, bone=B)
    for o in (-1, 1):
        finish(sweep([(0.028 + o * 0.006, 0.166, 1.350), (0.028 + o * 0.012, 0.170, 1.378), (0.028 + o * 0.004, 0.170, 1.394)], 0.005, 0.005), "accent", 0.0015, bone=B)
    # --- optional gear, mixed per soldier: 1 night goggles 2 pack 3 radio 4 shoulder plates
    # 5 scarf 6 helmet lamp 7 leg pouch 8 bed roll
    for s in (1, -1):
        finish(lathe((s * 0.022, 0.146, 1.792), (s * 0.022, 0.190, 1.822), [(0, 0.0135), (0.006, 0.0165), (0.030, 0.0165), (0.032, 0.0190), (0.052, 0.0190), (0.054, 0.016)], 20), "dark", 0.001, bone="head", group=1)
        finish(cyl((s * 0.022, 0.1890, 1.8213), (s * 0.022, 0.1915, 1.8230), 0.0145, 18), "visor", 0.0005, bone="head", group=1)
    finish(box((0, 0.150, 1.790), (0.056, 0.026, 0.018), (0.6, 0, 0)), "metal", 0.004, bone="head", group=1)
    finish(box((0, 0.150, 1.770), (0.022, 0.016, 0.036), (0.2, 0, 0)), "metal", 0.003, bone="head", group=1)
    finish(box((0, -0.150, 1.700), (0.062, 0.022, 0.040), (-0.15, 0, 0)), "dark", 0.005, bone="head", group=1)
    finish(box((0, -0.196, 1.290), (0.150, 0.082, 0.235)), "olive", 0.010, 3, bone=B, group=3)
    finish(box((0, -0.196, 1.415), (0.140, 0.074, 0.022)), "dark", 0.004, bone=B, group=3)
    for x in (-0.042, -0.012):
        finish(cyl((x, -0.196, 1.424), (x, -0.196, 1.440), 0.009, 16), "metal", 0.002, bone=B, group=3)
    finish(cyl((0.050, -0.205, 1.42), (0.066, -0.235, 1.86), 0.0035, 8), "dark", 0, bone=B, group=3)
    finish(cyl((0.050, -0.205, 1.42), (0.052, -0.209, 1.49), 0.0085, 14), "rubber", 0.001, bone=B, group=3)
    finish(sweep([(-0.042, -0.196, 1.44), (-0.060, -0.170, 1.49), (-0.078, -0.10, 1.525), (-0.080, -0.02, 1.52), (-0.105, 0.02, 1.565)], 0.006, 0.006), "dark", 0.0015, bone=B, group=3)
    for z in (1.215, 1.355):
        finish(box((0, -0.2385, z), (0.156, 0.006, 0.020)), "strap", 0.0015, bone=B, group=3)
    for s in (1, -1):
        k = "r" if s > 0 else "l"
        a = Vector(J["uparm_" + k])
        for i in range(3):
            c0 = a + Vector((s * (0.030 + i * 0.019), 0, 0.028 - i * 0.034))
            finish(hull([(c0 + Vector((s * 0.022, y, 0)), (0.030, 0.026, 0.026)) for y in (-0.044, 0.044)] + [(c0 + Vector((s * 0.034, 0, -0.006)), (0.026, 0.030, 0.026))]), "gear", 0, bone="uparm_" + k, group=4)
        finish(sweep([a + Vector((s * 0.050, 0.072, -0.052)), a + Vector((s * 0.086, 0.040, -0.052)), a + Vector((s * 0.094, 0, -0.054)), a + Vector((s * 0.086, -0.040, -0.052)), a + Vector((s * 0.050, -0.072, -0.052))], 0.016, 0.005, (0, 0, 1)), "strap", 0.001, bone="uparm_" + k, group=4)
    wrapd = [hull([((math.sin(t) * 0.076, math.cos(t) * 0.074 - 0.006, 1.486 + 0.012 * math.sin(t * 2 + j * 2)), 0.024 - 0.004 * j), ((math.sin(t + 0.45) * 0.076, math.cos(t + 0.45) * 0.074 - 0.006, 1.486 + 0.012 * math.sin((t + 0.45) * 2 + j * 2)), 0.024 - 0.004 * j)]) for j in (0, 1) for t in [i * math.tau / 14 for i in range(14)]]
    wrapd += [hull([((0.030, 0.070, 1.478), 0.026), ((-0.022, 0.084, 1.452), 0.030)]), hull([((-0.022, 0.084, 1.452), 0.028), ((0.004, 0.112, 1.418), (0.036, 0.010, 0.014))])]
    sc = organic(wrapd, 0.0060, 2600, 4, lambda p: (1 - abs(noise.noise(Vector((p.x * 22, p.y * 22, p.z * 60)))) * 2.2) * 0.0035)
    finish(sc, "strap", 0, bone=B, smooth_angle=180, group=5)
    finish(box((0.1285, 0.030, 1.722), (0.016, 0.022, 0.020)), "metal", 0.003, bone="head", group=6)
    finish(lathe((0.137, 0.012, 1.722), (0.137, 0.086, 1.722), [(0, 0.0095), (0.004, 0.0115), (0.050, 0.0115), (0.056, 0.0145), (0.074, 0.0145)], 18), "dark", 0.001, bone="head", group=6)
    finish(cyl((0.137, 0.083, 1.722), (0.137, 0.0875, 1.722), 0.0122, 16), "metal", 0.0005, bone="head", group=6)
    for z in (1.752, 1.775):
        rz = math.sqrt(max(0, 1 - ((z - 1.676) / 0.126) ** 2))
        finish(band((0, -0.008), 0.120 * rz + 0.0005, 0.140 * rz + 0.0005, z, z + 0.010, 0.003, 60, 300, 34, -0.006), "strap", 0.0008, 1, bone="head", group=6)
    finish(box((-0.196, 0.004, 0.720), (0.052, 0.104, 0.150), (0, -0.06, 0)), "gear", 0.012, 3, bone="thigh_l", group=7)
    finish(box((-0.199, 0.004, 0.782), (0.056, 0.110, 0.036), (0, -0.06, 0)), "gear", 0.007, 3, bone="thigh_l", group=7)
    finish(box((-0.228, 0.004, 0.752), (0.005, 0.024, 0.060), (0, -0.06, 0)), "strap", 0.0015, bone="thigh_l", group=7)
    for z in (0.672, 0.752):
        finish(band((-0.095, 0.004), 0.088, 0.090, z, z + 0.018, 0.005, seg=28), "strap", 0.001, bone="thigh_l", group=7)
    finish(lathe((-0.165, -0.196, 1.128), (0.165, -0.196, 1.128), [(0, 0.010), (0.002, 0.044), (0.010, 0.049), (0.320, 0.049), (0.328, 0.044), (0.330, 0.010)], 26), "cloth", 0, bone=B, group=8)
    for x in (-0.095, 0.095):
        finish(lathe((x - 0.010, -0.196, 1.128), (x + 0.010, -0.196, 1.128), [(0, 0.0490), (0.002, 0.0515), (0.018, 0.0515), (0.020, 0.0490)], 26), "strap", 0, bone=B, group=8)
    # back pack
    finish(hull([((sx * 0.092, -0.168, z), (0.030, 0.032, 0.03)) for sx in (-1, 1) for z in (1.165, 1.405)] + [((sx * 0.06, -0.200, z), 0.022) for sx in (-1, 1) for z in (1.18, 1.36)]), "gear", 0, bone=B, group=2)
    finish(hull([((sx * 0.062, -0.222, z), 0.020) for sx in (-1, 1) for z in (1.185, 1.265)]), "gear", 0, bone=B, group=2)
    for x in (-0.055, 0.055):
        finish(sweep([(x, -0.150, 1.435), (x, -0.206, 1.400), (x, -0.226, 1.33), (x, -0.246, 1.22), (x, -0.215, 1.150)], 0.018, 0.005), "strap", 0.001, bone=B, group=2)

    B = "hips"
    finish(band((0, 0), 0.170, 0.108, 0.985, 1.032, 0.012, seg=44), "strap", 0.002, bone=B)
    finish(box((0, 0.122, 1.008), (0.050, 0.014, 0.040)), "metal", 0.003, bone=B)
    for x, y, r in ((-0.170, 0.030, 0.0), (0.150, -0.066, 0.5), (-0.140, -0.075, -0.6), (0.0, -0.128, 0.0)):
        finish(box((x, y, 0.985), (0.050 if x else 0.13, 0.072 if x else 0.048, 0.098), (0, 0, r)), "gear", 0.010, 3, bone=B)
    # thigh holster
    finish(box((0.186, 0.006, 0.800), (0.030, 0.082, 0.145), (0, 0.06, 0)), "dark", 0.008, 3, bone="thigh_r")
    finish(box((0.192, -0.016, 0.892), (0.024, 0.042, 0.065), (0.3, 0.06, 0)), "dark", 0.007, 3, bone="thigh_r")
    for z in (0.775, 0.835):
        finish(band((0.095, 0.004), 0.086, 0.088, z, z + 0.020, 0.005, seg=28), "strap", 0.001, bone="thigh_r")

    for s in (1, -1):
        k = "r" if s > 0 else "l"
        a, b = Vector(J["uparm_" + k]), Vector(J["loarm_" + k])
        d = (b - a).normalized()
        finish(lathe(a + d * 0.085, a + d * 0.150, [(0, 0.0675), (0.003, 0.0705), (0.062, 0.0675), (0.065, 0.064)], 28), "accent", 0, bone="uparm_" + k)
        e = Vector(J["loarm_" + k])
        finish(hull([(e + Vector((s * 0.006, -0.030, 0.026)), 0.027), (e + Vector((s * 0.020, -0.030, -0.012)), 0.027)]), "dark", 0, bone="loarm_" + k)
        kn = Vector(J["shin_" + k])
        finish(hull([(kn + Vector((x, 0.046, z)), 0.026) for x in (-0.022, 0.022) for z in (0.045, -0.045)] + [(kn + Vector((0, 0.060, 0)), 0.024)]), "dark", 0, bone="shin_" + k)
        for z in (-0.060, -0.092):
            finish(band((kn.x, kn.y - 0.002), 0.066, 0.066, kn.z + z - 0.008, kn.z + z + 0.008, 0.005, seg=24), "strap", 0.001, bone="shin_" + k)
        x = s * 0.106
        boot(s, k, x)
        # toe cap, heel counter, trousers bloused over the boot
        finish(hull([((s * 0.111, 0.142, 0.043), (0.0385, 0.0320, 0.0265)), ((s * 0.110, 0.118, 0.046), (0.0435, 0.020, 0.0310))]), "rubber", 0, bone="toe_" + k)
        finish(hull([((x, -0.050, 0.050), (0.0460, 0.036, 0.030)), ((x, -0.042, 0.085), (0.046, 0.034, 0.014))]), "rubber", 0, bone="foot_" + k)
        finish(lathe((x, -0.014, 0.182), (x, -0.013, 0.245), [(0, 0.050), (0.006, 0.0635), (0.018, 0.0690), (0.030, 0.0675), (0.040, 0.0700), (0.052, 0.0665), (0.063, 0.054)], 26), "cloth", 0, bone="shin_" + k, smooth_angle=180)
        # cargo pocket with a buttoned flap, sleeve cuff
        px = s * 0.172
        if s < 0:
            finish(box((px, 0.004, 0.715), (0.030, 0.112, 0.135), (0, s * 0.06, 0)), "cloth", 0.010, 3, bone="thigh_" + k)
            finish(box((px * 1.02, 0.004, 0.775), (0.036, 0.120, 0.040), (0, s * 0.06, 0)), "cloth", 0.007, 3, bone="thigh_" + k)
            for y in (-0.034, 0.042):
                finish(cyl((px * 1.10, y, 0.766), (px * 1.135, y, 0.766), 0.0065, 14), "dark", 0.001, bone="thigh_" + k)
        w, dn = Vector(J["wrist_" + k]), (Vector(J["wrist_" + k]) - Vector(J["loarm_" + k])).normalized()
        finish(lathe(w - dn * 0.055, w - dn * 0.008, [(0, 0.041), (0.004, 0.0445), (0.024, 0.0440), (0.042, 0.0430), (0.047, 0.038)], 26), "cloth", 0, bone="loarm_" + k, smooth_angle=60)
        finish(box(tuple(w - dn * 0.030 + Vector((s * 0.030, 0.026, 0.018))), (0.020, 0.012, 0.026), (0.3, s * 0.6, 0)), "strap", 0.003, bone="loarm_" + k)
        for i in range(5):
            finish(box((x, 0.062 - i * 0.017, 0.098 + i * 0.021), (0.052, 0.008, 0.007), (0.7, 0, 0)), "strap", 0.002, bone="foot_" + k if i < 3 else "shin_" + k)
    build("soldier", ao_dist=0.16, armature=arm)


def crusher():
    """The big boss, worn over an infected body. Swollen back and arms, a caged iron mask, a dock
    tyre for a shoulder guard, a steel drum for a fist, and tanks that glow on its back."""
    veins = lambda p: (1 - abs(noise.noise(Vector((p.x * 24, p.y * 24, p.z * 12)))) * 2) * 0.0045
    m = [hull([((s * 0.120, -0.070, 1.440), 0.105), ((s * 0.050, -0.110, 1.360), 0.110), ((0, -0.060, 1.500), 0.080)]) for s in (1, -1)]
    m += [hull([((s * 0.100, 0.052, 1.355), (0.105, 0.075, 0.085)), ((s * 0.175, 0.010, 1.420), 0.085)]) for s in (1, -1)]
    m += [hull([((-0.07, 0.035, 1.12), 0.105), ((0.07, 0.035, 1.12), 0.105), ((0, 0.03, 1.27), 0.115)])]
    b = organic(m, 0.0095, 2600, 5, veins)
    skin(b, ["spine", "chest"])
    finish(b, "glove", 0, smooth_angle=180)
    for s in (1, -1):
        k = "r" if s > 0 else "l"
        u, e, w = Vector(J["uparm_" + k]), Vector(J["loarm_" + k]), Vector(J["wrist_" + k])
        big = 1.0 if s > 0 else 0.88
        a = organic(limb([(tuple(u), 0.105 * big), (tuple(u.lerp(e, 0.45)), 0.100 * big), (tuple(e), 0.074 * big), (tuple(e.lerp(w, 0.35)), 0.092 * big), (tuple(e.lerp(w, 0.95)), 0.058 * big)]), 0.0085, 1900, 4, veins)
        skin(a, ["uparm_" + k, "loarm_" + k])
        finish(a, "glove", 0, smooth_angle=180)
        t = organic(limb([((s * 0.088, 0, 0.90), 0.120), ((s * 0.098, 0.004, 0.70), 0.104), (J["shin_" + k], 0.078), ((s * 0.103, -0.016, 0.33), 0.084), ((s * 0.105, -0.014, 0.17), 0.070)]), 0.0095, 1500, 5, folds)
        skin(t, ["hips", "thigh_" + k, "shin_" + k])
        finish(t, "cloth", 0, smooth_angle=180)
        finish(hull([(tuple(Vector(J["shin_" + k]) + Vector((0, 0.080, 0.02))), (0.052, 0.024, 0.066))]), "metal", 0, bone="shin_" + k, smooth_angle=60)
    # right fist: a drum with its ends cut open, hoops and a hazard ring
    e, w = Vector(J["loarm_r"]), Vector(J["wrist_r"])
    d = (w - e).normalized()
    a, z = e.lerp(w, 0.24), e.lerp(w, 1.02)
    n = (z - a).length
    finish(lathe(tuple(a), tuple(z), [(0, 0.092), (0, 0.112), (n * 0.30, 0.112), (n * 0.33, 0.121), (n * 0.37, 0.112), (n * 0.63, 0.112), (n * 0.67, 0.121), (n * 0.70, 0.112), (n, 0.116), (n, 0.092)], 30), "metal", 0.002, bone="loarm_r")
    finish(lathe(tuple(a + d * n * 0.42), tuple(z), [(0, 0.1135), (n * 0.16, 0.1135)], 30), "accent", 0.001, bone="loarm_r")
    u = d.orthogonal().normalized()
    for i in range(8):
        q = Matrix.Rotation(i * math.tau / 8, 3, d) @ u
        p = z + q * 0.108
        finish(lathe(tuple(p - d * 0.02), tuple(p + d * 0.055), [(0, 0.017), (0.02, 0.017), (0.075, 0.002)], 8), "steel_dark", 0.001, bone="loarm_r")
    # left shoulder: tyre hung over it, tread cut across
    o = Vector(J["uparm_l"]) + Vector((-0.050, 0, 0.030))
    ax = Vector((-0.80, 0, 0.60)).normalized()
    f = o - ax * 0.055
    finish(lathe(tuple(f), tuple(f + ax), [(0.040, 0.02), (0.040, 0.100), (0.0, 0.106), (0.004, 0.150), (0.022, 0.172), (0.088, 0.172), (0.106, 0.150), (0.110, 0.106), (0.066, 0.100), (0.066, 0.02)], 36), "rubber", 0.003, bone="uparm_l")
    finish(lathe(tuple(f + ax * 0.055), tuple(f + ax), [(0, 0.100), (0.020, 0.094), (0.026, 0.050), (0.046, 0.042), (0.050, 0.012)], 24), "crane", 0.002, bone="uparm_l")
    for i in range(5):
        q = Matrix.Rotation(i * math.tau / 5, 3, ax) @ ax.orthogonal().normalized()
        finish(hull([(tuple(f + ax * 0.082 + q * 0.070), 0.010)], 8), "steel", 0, bone="uparm_l")
    v = ax.orthogonal().normalized()
    for i in range(18):
        q = Matrix.Rotation(i * math.tau / 18, 3, ax) @ v
        p = f + ax * 0.055 + q * 0.173
        finish(hull([(tuple(p + ax * h), 0.009) for h in (-0.036, 0.036)], 8), "rubber", 0, bone="uparm_l")
    # chain from the tyre across the chest to the hip
    path = [Vector((-0.175, 0.080, 1.485)), Vector((-0.095, 0.150, 1.400)), Vector((0.0, 0.162, 1.290)), Vector((0.090, 0.150, 1.180)), Vector((0.150, 0.095, 1.075))]
    pts = []
    for p, q in zip(path, path[1:]):
        k = 3
        pts += [p.lerp(q, i / k) for i in range(k)]
    pts.append(path[-1])
    for i, (p, q) in enumerate(zip(pts, pts[1:])):
        t = (q - p).normalized()
        out = Vector((p.x * 0.6, 1, 0)).normalized()
        x = t.cross(out).normalized() if i % 2 else out
        c = (p + q) / 2 + out * 0.008
        L = (q - p).length * 0.66
        ring = [c + t * (math.cos(g) * L) + x * (math.sin(g) * 0.019) for g in [j * math.tau / 10 for j in range(11)]]
        finish(sweep([tuple(r) for r in ring], 0.010, 0.010, tuple(t.cross(x))), "metal", 0.001, bone="chest" if c.z > 1.16 else "spine")
    # welded plates over belly, chest side and thighs, heavy shoulder plate, iron-capped boots
    finish(band((0, 0.030), 0.176, 0.148, 1.020, 1.175, 0.014, -74, 74, 26, 0.012), "metal", 0.004, bone="spine")
    finish(band((0, 0.030), 0.184, 0.158, 1.105, 1.135, 0.010, -76, 76, 26), "accent", 0.002, bone="spine")
    for s in (1, -1):
        for g in (20, 58):
            r = math.radians(g * s)
            for h in (1.045, 1.158):
                finish(hull([((math.sin(r) * 0.196, 0.030 + math.cos(r) * 0.168, h), 0.0095)], 8), "steel", 0, bone="spine")
        k = "r" if s > 0 else "l"
        finish(band((s * 0.095, 0.0), 0.112, 0.112, 0.640, 0.860, 0.012, -62 + s * 22, 62 + s * 22, 16, 0.010), "metal", 0.004, bone="thigh_" + k)
        finish(band((s * 0.095, 0.0), 0.118, 0.118, 0.790, 0.815, 0.010, -64 + s * 22, 64 + s * 22, 16), "accent", 0.002, bone="thigh_" + k)
        finish(band((s * 0.103, -0.012), 0.080, 0.084, 0.150, 0.400, 0.012, -70, 70, 16, 0.006), "metal", 0.004, bone="shin_" + k)
        x = s * 0.108
        finish(organic([hull([((x, -0.055, 0.060), (0.062, 0.050, 0.052)), ((x, 0.060, 0.050), (0.068, 0.060, 0.044)), ((x, -0.020, 0.140), (0.066, 0.064, 0.030))])], 0.008, 500, 3), "boot", 0, bone="foot_" + k, smooth_angle=180)
        finish(hull([((x, 0.105, 0.046), (0.068, 0.062, 0.043)), ((x, 0.140, 0.040), (0.056, 0.050, 0.034))]), "steel_dark", 0, bone="toe_" + k, smooth_angle=180)
    o = Vector(J["uparm_r"])
    for i, (dx, dz, r) in enumerate(((0.000, 0.060, 0.128), (0.045, 0.012, 0.122), (0.080, -0.045, 0.112))):
        q = o + Vector((dx, 0, dz))
        finish(sweep([tuple(q + Vector((r * 0.45 * math.cos(g), r * 1.05 * math.sin(g), r * 0.55 * math.cos(g)))) for g in [math.radians(a) for a in range(-80, 81, 20)]], 0.082, 0.013, (0.75, 0, -0.66)), "metal", 0.004, bone="uparm_r")
        finish(sweep([tuple(q + Vector((r * 0.45 * math.cos(g) + 0.006, r * 1.05 * math.sin(g), r * 0.55 * math.cos(g) + 0.007))) for g in [math.radians(a) for a in range(-70, 71, 20)]], 0.016, 0.010, (0.75, 0, -0.66)), "accent", 0.001, bone="uparm_r")
    # tanks on the back, glowing through a cage
    B = "chest"
    for s in (1, -1):
        x = s * 0.072
        finish(cyl((x, -0.235, 1.215), (x, -0.235, 1.455), 0.046, 20), "light", 0.002, bone=B)
        for z0, z1 in ((1.180, 1.232), (1.440, 1.500)):
            finish(lathe((x, -0.235, z0), (x, -0.235, z1), [(0, 0.036), (0.010, 0.058), (z1 - z0 - 0.010, 0.058), (z1 - z0, 0.036)], 20), "metal", 0.002, bone=B)
        for i in range(5):
            g = math.radians(90 + i * 45)
            px, py = x + math.cos(g) * 0.056, -0.235 - abs(math.sin(g)) * 0.056 * (1 if i else 0)
            finish(cyl((px, py, 1.225), (px, py, 1.446), 0.0055, 8), "metal", 0, bone=B)
        finish(sweep([(x, -0.235, 1.495), (x + s * 0.05, -0.20, 1.555), (s * 0.120, -0.10, 1.560), (s * 0.120, -0.03, 1.500)], 0.016, 0.016), "rubber", 0.003, bone=B)
    finish(box((0, -0.182, 1.340), (0.230, 0.026, 0.200)), "strap", 0.006, bone=B)
    # iron mask: brow plate, bars down to a jaw guard, the eyes left free
    B = "head"
    finish(band((0, -0.006), 0.100, 0.112, 1.692, 1.775, 0.013, -96, 96, 30, -0.014), "metal", 0.003, bone=B)
    finish(band((0, 0.000), 0.084, 0.108, 1.522, 1.580, 0.013, -88, 88, 28, 0.004), "metal", 0.003, bone=B)
    for i in range(-3, 4):
        g = math.radians(i * 21)
        if abs(i) == 1 or abs(i) == 2:  # shorter bars under the eyes
            top = 1.640
        else:
            top = 1.700
        finish(cyl((math.sin(g) * 0.094, math.cos(g) * 0.116, 1.570), (math.sin(g) * 0.104, math.cos(g) * 0.121, top), 0.0065, 8), "metal", 0, bone=B)
    for s in (1, -1):
        for g in (18, 50, 80):
            r = math.radians(g * s)
            finish(hull([((math.sin(r) * 0.110, math.cos(r) * 0.122 - 0.006, 1.735), 0.010)], 10), "steel", 0, bone=B)
        finish(sweep([(s * 0.098, 0.010, 1.560), (s * 0.112, 0.000, 1.640), (s * 0.108, -0.008, 1.735)], 0.030, 0.008, (0, 1, 0)), "strap", 0.002, bone=B)


def zombie(boss=False):
    """Infected dock hand on the soldier's skeleton. A mask-like, clearly unreal face and no
    wounds: grey-green skin, sunken sockets, glowing eyes, torn work clothes."""
    arm = rig()
    cloth = [hull([((-0.060, 0, 0.955), 0.098), ((0.060, 0, 0.955), 0.098)]), hull([((-0.05, 0, 0.99), 0.098), ((0.05, 0, 0.99), 0.098), ((-0.05, -0.006, 1.16), 0.090), ((0.05, -0.006, 1.16), 0.090)])]
    cloth += [hull([((-0.05, -0.006, 1.14), 0.092), ((0.05, -0.006, 1.14), 0.092), ((-0.082, -0.004, 1.34), 0.102), ((0.082, -0.004, 1.34), 0.102)]), hull([((-0.162, -0.010, 1.42), 0.058), ((0.162, -0.010, 1.42), 0.058), ((0, -0.026, 1.455), 0.072), ((-0.08, -0.006, 1.33), 0.092), ((0.08, -0.006, 1.33), 0.092)])]
    flesh = []
    for s in (1, -1):
        k = "r" if s > 0 else "l"
        e = Vector(J["loarm_" + k])
        w = Vector(J["wrist_" + k])
        cloth += limb([(J["uparm_" + k], 0.063), ((s * 0.27, 0, 1.317), 0.055), (tuple(e), 0.050), (tuple(e.lerp(w, 0.30 if s > 0 else 0.10)), 0.055)])
        cloth += limb([((s * 0.083, 0, 0.90), 0.090), ((s * 0.095, 0.004, 0.70), 0.074), (J["shin_" + k], 0.060), ((s * 0.103, -0.012, 0.32), 0.066), ((s * 0.105, -0.014, 0.19 if s > 0 else 0.25), 0.070)])
        flesh.append((k, limb([(tuple(e), 0.040), (tuple(e.lerp(w, 0.35)), 0.041), (tuple(e.lerp(w, 0.8)), 0.029), (tuple(w), 0.031)])))

    def ragged(p):
        hem = 0.0
        for k, z in (("r", 0.19), ("l", 0.25)):
            if (p.x > 0) == (k == "r") and p.z < z + 0.05:
                hem = 0.016 * noise.noise(Vector((p.x * 60, p.y * 60, 1.0)))
        return folds(p) * 1.35 + hem
    c = organic(cloth, 0.0095, 8000, 7, ragged)
    skin(c, ["hips", "spine", "chest", "uparm_r", "uparm_l", "loarm_r", "loarm_l", "thigh_r", "thigh_l", "shin_r", "shin_l"])
    finish(c, "cloth", 0, smooth_angle=180)
    for k, o in flesh:
        f = organic(o, 0.006, 700, 4, lambda p: (1 - abs(noise.noise(Vector((p.x * 30, p.y * 30, p.z * 12)))) * 2) * 0.0022)
        finish(f, "glove", 0, bone="loarm_" + k, smooth_angle=180)
    for k in "rl":
        for j, r in (("uparm_", 0.056), ("loarm_", 0.046), ("thigh_", 0.080), ("shin_", 0.056)):
            finish(hull([(J[j + k], r)], 20), "cloth", 0, bone=j + k, smooth_angle=180, lit=0.8)

    # head: long skull, heavy brow, hollow cheeks, jaw hanging open
    def face(p):
        d = noise.noise(p * 34) * 0.0016
        for s in (1, -1):
            d -= 0.017 * math.exp(-((p - Vector((s * 0.036, 0.094, 1.668))).length / 0.023) ** 2)
            d -= 0.012 * math.exp(-((p - Vector((s * 0.062, 0.062, 1.612))).length / 0.026) ** 2)
        return d
    B = "head"
    o = [hull([((0, -0.018, 1.690), 0.096), ((0, 0.018, 1.672), 0.084)]), hull([((0, 0.020, 1.665), 0.078), ((0.026, 0.050, 1.606), 0.034), ((-0.026, 0.050, 1.606), 0.034)])]
    o += [hull([((s * 0.040, 0.078, 1.698), (0.024, 0.018, 0.013)), ((s * 0.012, 0.092, 1.692), (0.014, 0.014, 0.012))]) for s in (1, -1)]
    o += [hull([((0, 0.096, 1.672), 0.010), ((0, 0.106, 1.640), (0.014, 0.012, 0.010))])]
    h = organic(o, 0.0055, 3400, 4, face)
    finish(h, "glove", 0, bone=B, smooth_angle=180)
    n = organic(limb([((0, -0.022, 1.43), 0.078), ((0, -0.014, 1.50), 0.064), ((0, -0.012, 1.60), 0.058)]), 0.007, 700, 5, lambda p: 0.004 * math.cos(math.atan2(p.x, p.y + 0.01) * 6))
    skin(n, ["neck", "head", "chest"], 9)
    finish(n, "glove", 0, smooth_angle=180)
    finish(hull([((0.024, 0.056, 1.590), (0.016, 0.030, 0.022)), ((-0.024, 0.056, 1.590), (0.016, 0.030, 0.022))]), "rubber", 0, bone=B)
    jaw = organic([hull([((s * 0.050, 0.010, 1.590), 0.015), ((s * 0.030, 0.062, 1.553), 0.016)]) for s in (1, -1)] + [hull([((0.028, 0.066, 1.552), 0.016), ((-0.028, 0.066, 1.552), 0.016), ((0, 0.076, 1.548), 0.016)])], 0.0045, 900, 3)
    finish(jaw, "glove", 0, bone=B, smooth_angle=180)
    for i in range(5):
        a = (i - 2) * 0.011
        finish(box((a, 0.083 - abs(i - 2) * 0.003, 1.594), (0.0085, 0.006, 0.012)), "white", 0.002, bone=B)
        if i != 3:
            finish(box((a, 0.082 - abs(i - 2) * 0.003, 1.567), (0.0080, 0.006, 0.010)), "white", 0.002, bone=B)
    for s in (1, -1):
        finish(hull([((s * 0.036, 0.074, 1.668), (0.023, 0.013, 0.0145))]), "rubber", 0, bone=B)
        finish(hull([((s * 0.036, 0.0850, 1.667), (0.0125, 0.0060, 0.0062))]), "light", 0, bone=B)
        finish(hull([((s * 0.092, -0.010, 1.655), (0.010, 0.020, 0.028))]), "glove", 0, bone=B)

    # torn collar standing up round the neck
    finish(band((0, -0.020), 0.086, 0.080, 1.468, 1.518, 0.010, 30, 330, 36, 0.016), "cloth", 0.003, 3, bone="chest")

    if boss:
        crusher()
    # 1 hard hat, 2 work vest, 3 knit cap, 4 collar and shoulder plates of the big one
    finish(organic([hull([((0, -0.016, 1.720), (0.118, 0.134, 0.086))])], 0.007, 1400, 3), "accent", 0, bone=B, smooth_angle=60, group=1, cuts=[box((0, 0, 1.63), (0.4, 0.4, 0.17))])
    finish(band((0, -0.008), 0.117, 0.140, 1.714, 1.724, 0.012, seg=40), "accent", 0.002, bone=B, group=1)
    finish(sweep([(0, 0.125, 1.735), (0, 0.070, 1.795), (0, -0.016, 1.812), (0, -0.100, 1.790), (0, -0.142, 1.735)], 0.030, 0.008), "accent", 0.002, bone=B, group=1)
    B = "chest"
    finish(band((0, -0.004), 0.186, 0.110, 1.150, 1.385, 0.010, 18, 342, 44), "accent", 0.003, bone=B, group=2)
    for z in (1.195, 1.300):
        finish(band((0, -0.004), 0.193, 0.117, z, z + 0.030, 0.006, 18, 342, 44), "white", 0.001, bone=B, group=2)
    for s in (1, -1):
        finish(sweep([(s * 0.092, 0.100, 1.37), (s * 0.108, 0.070, 1.462), (s * 0.110, -0.010, 1.496), (s * 0.106, -0.080, 1.462), (s * 0.092, -0.112, 1.37)], 0.062, 0.012), "accent", 0.003, bone=B, group=2)
    cap = organic([hull([((0, -0.022, 1.722), (0.106, 0.118, 0.078)), ((0, -0.050, 1.760), 0.060)])], 0.0065, 1300, 4, lambda p: 0.0018 * math.cos(math.atan2(p.x, p.y) * 34))
    finish(cap, "gear", 0, bone="head", smooth_angle=180, group=3, cuts=[box((0, 0, 1.635), (0.4, 0.4, 0.17))])
    finish(band((0, -0.014), 0.103, 0.118, 1.708, 1.742, 0.013, seg=40), "gear", 0.004, bone="head", group=3)
    for s in (1, -1):
        k = "r" if s > 0 else "l"
        a = Vector(J["uparm_" + k])
        finish(hull([(a + Vector((s * 0.02, y, 0.045)), 0.055) for y in (-0.05, 0.05)] + [(a + Vector((s * 0.075, 0, -0.01)), 0.052)]), "metal", 0, bone="uparm_" + k, smooth_angle=180, group=4)
        finish(sweep([a + Vector((s * 0.03, 0.118, -0.03)), a + Vector((s * 0.105, 0.07, 0.01)), a + Vector((s * 0.128, 0, 0.012)), a + Vector((s * 0.105, -0.07, 0.01)), a + Vector((s * 0.03, -0.118, -0.03))], 0.030, 0.010, (0, 0, 1)), "accent", 0.002, bone="uparm_" + k, group=4)
    finish(hull([((sx * 0.07, 0.088, z), (0.050, 0.040, 0.03)) for sx in (-1, 1) for z in (1.16, 1.33)]), "metal", 0, bone="chest", smooth_angle=180, group=4)
    finish(hull([((sx * 0.07, -0.100, z), (0.050, 0.040, 0.03)) for sx in (-1, 1) for z in (1.16, 1.37)]), "metal", 0, bone="chest", smooth_angle=180, group=4)

    finish(band((0, 0), 0.158, 0.100, 0.985, 1.022, 0.010, seg=44), "strap", 0.002, bone="hips")
    finish(box((0, 0.110, 1.004), (0.046, 0.012, 0.036)), "metal", 0.003, bone="hips")
    finish(box((-0.150, 0.030, 0.965), (0.044, 0.064, 0.090)), "strap", 0.008, 3, bone="hips")
    for s in (1, -1):
        boot(s, "r" if s > 0 else "l", s * 0.106)
    build("boss" if boss else "zombie", ao_dist=0.16, armature=arm)


def boss():
    zombie(True)


def boot(s, k, x):
    bt = organic([hull([((x, -0.014, 0.215), 0.054), ((x, -0.018, 0.10), 0.050)]), hull([((x, -0.040, 0.058), 0.044), ((x, 0.02, 0.085), 0.046), ((s * 0.110, 0.100, 0.052), (0.046, 0.044, 0.036)), ((s * 0.111, 0.142, 0.042), (0.036, 0.030, 0.026))])], 0.007, 1100, 4, lambda p: (1 - abs(noise.noise(Vector((p.x * 12, p.y * 20, p.z * 45)))) * 2) * 0.0016)
    skin(bt, ["shin_" + k, "foot_" + k, "toe_" + k], 5)
    finish(bt, "boot", 0, smooth_angle=180)
    heel = [(-0.036, -0.088), (0.036, -0.088), (0.044, -0.060), (0.042, 0.0), (0.050, 0.084), (-0.044, 0.084), (-0.038, 0.0), (-0.044, -0.060)]
    ball = [(0.050, 0.076), (0.046, 0.135), (0.026, 0.172), (-0.018, 0.174), (-0.040, 0.140), (-0.044, 0.076)]
    finish(top([(x + s * px, py) for px, py in heel], 0.0, 0.028), "rubber", 0.006, cuts=[box((x, py, 0), (0.14, 0.008, 0.016)) for py in (-0.055, -0.025, 0.045)], bone="foot_" + k)
    finish(top([(x + s * px, py) for px, py in ball], 0.0, 0.028), "rubber", 0.006, cuts=[box((x, py, 0), (0.14, 0.008, 0.016)) for py in (0.105, 0.135)], bone="toe_" + k)


def hand_rig(joints):
    """joints: name -> (head, tail, parent). Fingers curl together, index and thumb alone."""
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for n, (h, t, p) in joints.items():
        e = arm.data.edit_bones.new(n)
        e.head, e.tail = h, t
        if p:
            e.parent = arm.data.edit_bones[p]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def glove(extra, chains, inner):
    """chains: [(points with radii, bone of each segment)]. A vertex follows the finger it
    is nearest to, blending across each joint; everything else is palm. inner = the way
    the palm faces: that side and the fingertips are leather."""
    info = []
    for pts, bones in chains:
        starts, run = [], 0.0
        for (p, _), (q, _) in zip(pts, pts[1:]):
            starts.append(run)
            run += (Vector(q) - Vector(p)).length
        info.append((pts, bones, starts, run))

    def nearest(co):
        best = None
        for pts, bones, starts, total in info:
            for i, ((p, r), (q, r2)) in enumerate(zip(pts, pts[1:])):
                p, q = Vector(p), Vector(q)
                L = (q - p).length
                raw = (co - p).dot(q - p) / (L * L)
                t = max(0.0, min(1.0, raw))
                d = (co - p.lerp(q, t)).length - r - (r2 - r) * t
                if best is None or d < best[0]:
                    best = (d, starts[i] + (raw if i == 0 and raw < 0 else t) * L, bones, starts, total)
        return best

    def cloth(co):
        d, s, bones, starts, total = nearest(co)
        out = noise.noise(co * 160) * 0.0004
        if d < 0.004:
            for k in starts[1:]:  # creases at the joints, fuller between them
                out += 0.0005 - 0.0014 * math.exp(-((s - k) / 0.0034) ** 2)
        return out

    ob = organic(extra, 0.0024, 6400, 3, cloth)
    names = {"palm"} | {b for c in chains for b in c[1]}
    groups = {n: ob.vertex_groups.new(name=n) for n in names}
    tip = [False] * len(ob.data.vertices)
    for v in ob.data.vertices:
        d, s, bones, starts, total = nearest(v.co)
        tip[v.index] = d < 0.003 and s > total - 0.013
        w = {"palm": 1.0}
        for b, k in zip(bones, starts):
            u = max(0.0, min(1.0, (s - k) / 0.011 + 0.5))
            u = u * u * (3 - 2 * u)
            w = {n: x * (1 - u) for n, x in w.items()}
            w[b] = u
        for n, x in w.items():
            if x > 0.01:
                groups[n].add([v.index], x, "REPLACE")
    finish(ob, "glove", 0, smooth_angle=180)
    ob.data.materials.append(mat("dark"))
    for p in ob.data.polygons:
        if all(tip[i] for i in p.vertices) or p.normal.dot(Vector(inner)) > 0.62:
            p.material_index = 1


def finger_bones(chains):
    out = {}
    for pts, bones in chains:
        up = "palm"
        for b, (p, _), (q, _) in zip(bones, pts, pts[1:]):
            out[b] = (p, q, up)
            up = b
    return out


def hand_r():
    """Right hand closed around a grip centred on the origin, index on the trigger."""
    chains = []
    o = [hull([((0.020, -0.080, -0.006), (0.021, 0.02, 0.027)), ((0.029, -0.022, 0.022), (0.0145, 0.018, 0.018)), ((0.029, -0.022, -0.026), (0.0135, 0.016, 0.014)), ((0.033, 0.008, 0.026), (0.012, 0.012, 0.013)), ((0.033, 0.008, -0.026), (0.0115, 0.012, 0.012))])]
    o += [hull([((0.020, -0.050, 0.018), 0.019), ((0.004, -0.044, 0.030), 0.0125)])]
    for f, z, r, e in (("m", 0.016, 0.0104, 0), ("r", -0.006, 0.0101, 0.001), ("p", -0.027, 0.0090, -0.002)):
        pts = [((0.034, 0.008, z), r + 0.001), ((0.026, 0.034 + e, z), r), ((0.000, 0.040 + e, z), r * 0.95), ((-0.024, 0.028 + e, z), r * 0.90), ((-0.028, 0.008, z), r * 0.80)]
        chains.append((pts, [f + str(i) for i in (1, 2, 3, 4)]))
        o += limb(pts)
    index = [((0.034, 0.010, 0.036), 0.0108), ((0.027, 0.040, 0.042), 0.0098), ((0.012, 0.062, 0.040), 0.0089), ((-0.004, 0.066, 0.036), 0.0076)]
    chains.append((index, ["i1", "i2", "i3"]))
    o += limb(index)
    thumb = [((0.012, -0.046, 0.026), 0.0135), ((-0.013, -0.036, 0.038), 0.0112), ((-0.026, -0.012, 0.046), 0.0100), ((-0.025, 0.006, 0.047), 0.0080)]
    chains.append((thumb, ["t1", "t2", "t3"]))
    o += limb(thumb)
    glove(o, chains, (-1, 0, 0))
    for z in (0.030, 0.010, -0.010, -0.028):
        finish(hull([((0.0455, 0.004, z), (0.004, 0.0085, 0.0075)), ((0.0425, 0.016, z), (0.004, 0.0065, 0.0070))], 14), "dark", 0, bone="palm")
    finish(hull([((0.041, -0.040, 0.012), (0.004, 0.016, 0.012)), ((0.041, -0.040, -0.014), (0.004, 0.016, 0.010))], 14), "dark", 0, bone="palm")
    finish(lathe((0.0225, -0.070, -0.004), (0.016, -0.104, -0.012), [(0, 0.0285), (0.003, 0.0315), (0.028, 0.0325), (0.034, 0.0305)], 26), "strap", 0, bone="palm")
    rig = hand_rig(dict(palm=((0.02, -0.08, 0), (0.03, 0, 0), None), **finger_bones(chains)))
    build("hand_r", armature=rig, ao_dist=0.03, anchors=dict(Wrist=(0.016, -0.100, -0.012), Tip=index[-1][0]))


def hand_l():
    """Left hand cupping a fore-end whose underside is at the origin."""
    chains = []
    o = [hull([((-0.024, -0.082, -0.032), (0.026, 0.02, 0.020)), ((-0.018, -0.030, -0.018), (0.018, 0.016, 0.0125)), ((0.012, -0.030, -0.016), (0.014, 0.014, 0.0115)), ((-0.016, 0.034, -0.015), (0.014, 0.013, 0.0115)), ((0.012, 0.034, -0.014), (0.013, 0.012, 0.011))])]
    for f, y, r, t in (("i", 0.036, 0.0098, 0.0), ("m", 0.014, 0.0103, 0.004), ("r", -0.008, 0.0100, 0.002), ("p", -0.029, 0.0089, -0.006)):
        pts = [((0.010, y, -0.014), r + 0.001), ((0.031, y + 0.002, -0.006), r), ((0.0375, y + 0.004, 0.016), r * 0.93), ((0.033, y + 0.005, 0.036 + t), r * 0.80)]
        chains.append((pts, [f + str(i) for i in (1, 2, 3)]))
        o += limb(pts)
    thumb = [((-0.026, -0.044, -0.018), 0.0138), ((-0.037, -0.018, -0.002), 0.0112), ((-0.0375, 0.006, 0.014), 0.0100), ((-0.034, 0.023, 0.021), 0.0081)]
    chains.append((thumb, ["t1", "t2", "t3"]))
    o += limb(thumb)
    glove(o, chains, (0, 0, 1))
    for y in (0.036, 0.014, -0.008, -0.029):
        finish(hull([((0.018, y, -0.0255), (0.008, 0.0070, 0.004)), ((0.032, y, -0.0170), (0.0060, 0.0064, 0.004))], 14), "dark", 0, bone="palm")
    finish(hull([((-0.012, -0.004, -0.0285), (0.012, 0.018, 0.004)), ((-0.014, -0.036, -0.0320), (0.012, 0.012, 0.004))], 14), "dark", 0, bone="palm")
    finish(lathe((-0.0235, -0.072, -0.030), (-0.030, -0.106, -0.041), [(0, 0.0285), (0.003, 0.0315), (0.028, 0.0325), (0.034, 0.0305)], 26), "strap", 0, bone="palm")
    rig = hand_rig(dict(palm=((-0.02, -0.08, -0.03), (0, 0, -0.016), None), **finger_bones(chains)))
    build("hand_l", armature=rig, ao_dist=0.03, anchors=dict(Wrist=(-0.030, -0.102, -0.040), Tip=chains[0][0][-1][0]))


def sleeve():
    """First-person forearm: wrist at the origin, elbow 0.28 m along +Y."""
    def f(p):
        near = max(0.0, 1 - abs(p.y - 0.27) / 0.10) + 0.6 * max(0.0, 1 - abs(p.y - 0.03) / 0.05)
        q = Vector((p.x * 14, p.y * 38 + p.x * 12, p.z * 14))
        return (1 - abs(noise.noise(q)) * 2.4) * (0.0022 + 0.0042 * near) + noise.noise(p * 18) * 0.003
    # muscle sits towards the elbow and to the outside; the wrist is flatter than round
    o = organic([hull([((0, -0.004, 0), (0.033, 0.02, 0.029)), ((0, 0.05, 0), (0.037, 0.02, 0.033))]),
                 hull([((0, 0.05, 0), (0.037, 0.02, 0.033)), ((0.003, 0.17, -0.002), 0.0475)]),
                 hull([((0.003, 0.17, -0.002), 0.0475), ((0, 0.275, 0), 0.046)])], 0.0050, 4600, 4, f)
    finish(o, "cloth", 0, smooth_angle=180)
    finish(lathe((0, -0.012, 0), (0, 0.030, 0), [(0, 0.0325), (0.003, 0.0365), (0.036, 0.0385), (0.042, 0.036)], 28), "cloth", 0, smooth_angle=60)
    finish(box((0.020, 0.010, 0.033), (0.030, 0.018, 0.007), (0, 0.45, 0)), "strap", 0.003)
    build("sleeve", ao_dist=0.05)


def upper_arm():
    """First-person upper arm: elbow at the origin, shoulder along +Y. Mostly out of view."""
    def f(p):
        return (1 - abs(noise.noise(Vector((p.x * 14, p.y * 30, p.z * 14)))) * 2.4) * 0.004
    o = organic(limb([((0, 0, 0), 0.046), ((0, 0.12, 0), 0.054), ((0, 0.30, 0), 0.064)]), 0.0075, 1800, 5, f)
    finish(o, "cloth", 0, smooth_angle=180)
    build("upper_arm", ao_dist=0.05)


reset()
globals()[sys.argv[-1]]()
