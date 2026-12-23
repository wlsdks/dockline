# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Dockline contributors
"""Dockyard props. Generic industrial shapes, no real company marks."""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
from kit import *

B = 0.012


def _container(L, W, H=2.6):
    """Long axis = forward. Base centred on the origin."""
    m = "container"
    p = 0.11
    for sx in (-1, 1):
        for sy in (-1, 1):
            finish(box((sx * (W / 2 - p / 2), sy * (L / 2 - p / 2), H / 2), (p, p, H)), m, B)
            for z in (0.06, H - 0.06):
                finish(box((sx * (W / 2 - 0.085), sy * (L / 2 - 0.09), z), (0.17, 0.18, 0.12), ), "metal", 0.008,
                       cuts=[box((sx * W / 2, sy * (L / 2 - 0.09), z), (0.06, 0.09, 0.06))])
        for z, h in ((0.07, 0.14), (H - 0.05, 0.10)):
            finish(box((sx * (W / 2 - 0.045), 0, z), (0.09, L - 0.2, h)), m, B)
    for sy in (-1, 1):
        for z, h in ((0.07, 0.14), (H - 0.06, 0.12)):
            finish(box((0, sy * (L / 2 - 0.045), z), (W - 0.2, 0.09, h)), m, B)

    def corr(n0, n1, pitch=0.28):
        n = max(2, round((n1 - n0) / pitch)); q = (n1 - n0) / n
        o = []
        for i in range(n):
            a = n0 + i * q
            o += [(a, 0), (a + q * 0.28, 0), (a + q * 0.42, 1), (a + q * 0.86, 1)]
        return o + [(n1, 0)]

    d = 0.042
    y = corr(-L / 2 + p, L / 2 - p)
    for sx in (-1, 1):
        xo = W / 2 - 0.022
        pts = [(sx * (xo - e * d), t, 0.12) for t, e in y] + [(sx * (xo - 0.09), L / 2 - p, 0.12), (sx * (xo - 0.09), -L / 2 + p, 0.12)]
        finish(loops(extrude(pts, (0, 0, H - 0.2)), 2, 0.32, H - 0.32), m, 0.006, 1)
    # closed end
    x = corr(-W / 2 + p, W / 2 - p)
    pts = [(t, -(L / 2 - 0.022 - e * d), 0.12) for t, e in x] + [(W / 2 - p, -(L / 2 - 0.12), 0.12), (-W / 2 + p, -(L / 2 - 0.12), 0.12)]
    finish(loops(extrude(pts, (0, 0, H - 0.2)), 2, 0.32, H - 0.32), m, 0.006, 1)
    # roof
    pts = [(-W / 2 + 0.08, t, H - 0.035 - e * 0.02) for t, e in y] + [(-W / 2 + 0.08, L / 2 - p, H - 0.09), (-W / 2 + 0.08, -L / 2 + p, H - 0.09)]
    finish(loops(extrude(pts, (W - 0.16, 0, 0)), 0, -W / 2 + 0.3, W / 2 - 0.3), m, 0)
    # doors with lock rods
    for s in (-1, 1):
        w = W / 2 - p - 0.01
        cx = s * (w / 2 + 0.006)
        finish(box((cx, L / 2 - 0.065, H / 2 + 0.01), (w, 0.05, H - 0.30)), m, 0.010)
        for z in (0.55, 1.05, 1.55, 2.05):
            finish(box((cx, L / 2 - 0.037, z), (w - 0.16, 0.014, 0.24)), m, 0.010)
        for k in (-0.24, 0.22):
            rx = cx + k * w
            finish(cyl((rx, L / 2 - 0.012, 0.13), (rx, L / 2 - 0.012, H - 0.12), 0.015, 10), "steel", 0)
            for z in (0.32, 1.30, 2.28):
                finish(box((rx, L / 2 - 0.018, z), (0.085, 0.030, 0.05)), "metal", 0.005)
            finish(box((rx + s * 0.09, L / 2 - 0.006, 1.02), (0.22, 0.010, 0.032)), "steel", 0.004)
        for z in (0.4, 1.0, 1.6, 2.2):
            finish(box((s * (W / 2 - p - 0.01), L / 2 - 0.022, z), (0.06, 0.036, 0.09)), "metal", 0.006)


def container():
    _container(6.0, 2.4)


def container_s():
    _container(3.5, 2.6)


def crate():
    """Unit cube; scaled per instance."""
    t = 0.035
    finish(box((0, 0, 0.5), (0.93, 0.93, 0.93)), "wood", 0, grain=0)
    n = 6
    for f in range(4):
        rot = f * math.pi / 2
        R = Matrix.Rotation(rot, 4, "Z")
        def put(c, s, g):
            o = box(c, s)
            if s[0] > 0.7:
                loops(o, 0, -0.32, -0.1, 0.1, 0.32)
            o.data.transform(R)
            finish(o, "wood", 0.007, grain=(g if f % 2 == 0 or g == 2 else 1 - g))
        for i in range(n):
            put((0, 0.475, 0.105 + (i + 0.5) * 0.79 / n), (0.80, 0.022, 0.79 / n - 0.012), 0)
        for s in (-1, 1):
            put((s * 0.445, 0.4825, 0.5), (0.11, t, 1.0), 2)
        for z in (0.055, 0.945):
            put((0, 0.4825, z), (0.78, t, 0.11), 0)
        o = box((0, 0, 0), (1.08, 0.028, 0.10)); o.data.transform(R @ Matrix.Translation((0, 0.484, 0.5)) @ Matrix.Rotation(math.radians(45), 4, "Y"))
        finish(o, "wood", 0.007, grain=2)
        for sx in (-1, 1):
            for z in (0.055, 0.945):
                put((sx * 0.445, 0.500, z), (0.115, 0.006, 0.115), 2)
                parts[-1].data.materials[0] = mat("metal")
    for i in range(n):
        finish(box((0, -0.5 + (i + 0.5) / n, 0.985), (1.0, 1 / n - 0.012, 0.03)), "wood", 0.007, grain=0)


def barrel():
    prof = [(0, 0.270), (0.012, 0.290), (0.03, 0.290), (0.04, 0.280), (0.285, 0.280), (0.295, 0.290), (0.315, 0.290), (0.325, 0.280), (0.565, 0.280), (0.575, 0.290), (0.595, 0.290), (0.605, 0.280), (0.85, 0.280), (0.86, 0.290), (0.88, 0.290), (0.885, 0.270)]
    finish(lathe((0, 0, 0), (0, 0, 0.9), prof, 32), "container", 0.004, cuts=[cyl((0, 0, 0.87), (0, 0, 0.92), 0.268, 32)])
    finish(cyl((0.16, 0.05, 0.86), (0.16, 0.05, 0.888), 0.034, 16), "steel", 0.004)
    finish(cyl((-0.17, -0.04, 0.86), (-0.17, -0.04, 0.884), 0.018, 14), "steel", 0.003)


def pallets():
    """Stack of five, 1.2 x 1.2 x 0.75."""
    rng = np.random.default_rng(4)
    for k in range(5):
        z = k * 0.15
        a = float(rng.uniform(-0.035, 0.035)) if k else 0.0
        R = Matrix.Rotation(a, 4, "Z")
        for i in range(7):
            o = box((0, -0.55 + i * 0.1833, z + 0.137), (1.16, 0.125, 0.022)); o.data.transform(R); finish(o, "wood", 0.004, 1, grain=0)
        for x in (-0.53, 0, 0.53):
            o = box((x, 0, z + 0.115), (0.10, 1.16, 0.022)); o.data.transform(R); finish(o, "wood", 0.004, 1, grain=1)
            o = box((x, 0, z + 0.011), (0.10, 1.16, 0.022)); o.data.transform(R); finish(o, "wood", 0.004, 1, grain=1)
            for y in (-0.52, 0, 0.52):
                o = box((x, y, z + 0.063), (0.10, 0.12, 0.082)); o.data.transform(R); finish(o, "wood", 0.004, 1, grain=0)


def beam(a, b, w, m="crane", bev=0.03):
    up = (1, 0, 0) if abs((Vector(b) - Vector(a)).normalized().x) < 0.9 else (0, 0, 1)
    finish(sweep([a, b], w, w, up), m, bev, 1)


def crane():
    H = 24
    for sx in (-1, 1):
        for sy in (-1, 1):
            beam((sx * 6, sy * 5.5, 1.2), (sx * 5, sy * 5, H), 0.9)
            finish(box((sx * 6, sy * 5.5, 0.6), (1.4, 3.4, 1.2)), "metal", 0.06)
            for o in (-1.1, 0, 1.1):
                finish(cyl((sx * 6 - 0.3, sy * 5.5 + o, 0.35), (sx * 6 + 0.3, sy * 5.5 + o, 0.35), 0.42, 18), "steel_dark", 0.03)
        beam((sx * 5.8, -5.4, 9), (sx * 5.8, 5.4, 9), 0.75)
        beam((sx * 5.1, -5.1, H), (sx * 5.1, 5.1, H), 0.9)
        beam((sx * 5.75, -5.3, 9.3), (sx * 5.2, 5.0, H - 0.5), 0.4)
        # ladder cage
        for i in range(20):
            finish(box((sx * 6.3, -5.4, 2 + i * 1.05), (0.5, 0.06, 0.06)), "steel", 0)
    for sy in (-1, 1):
        beam((-5.8, sy * 5.4, 9), (5.8, sy * 5.4, 9), 0.7)
        beam((-5, sy * 5, H), (5, sy * 5, H), 0.8)
    # twin lattice boom reaching over the yard and the water
    y0, y1, z0, z1 = -17, 32, H + 0.6, H + 3.0
    for sx in (-1.6, 1.6):
        beam((sx, y0, z0), (sx, y1, z0), 0.45)
        beam((sx, y0, z1), (sx, y1, z1), 0.35)
        n = 16
        for i in range(n):
            a, b = y0 + (y1 - y0) * i / n, y0 + (y1 - y0) * (i + 1) / n
            beam((sx, a, z0), (sx, (a + b) / 2, z1), 0.18, bev=0)
            beam((sx, (a + b) / 2, z1), (sx, b, z0), 0.18, bev=0)
    for i in range(17):
        y = y0 + (y1 - y0) * i / 16
        beam((-1.6, y, z0), (1.6, y, z0), 0.2, bev=0)
    beam((0, 0, z1), (0, 0, z1 + 8), 0.8)
    for y in (y0 + 2, y1 - 3):
        for sx in (-1.6, 1.6):
            finish(sweep([(0, 0, z1 + 7.6), (sx, y, z1)], 0.14, 0.14), "steel", 0)
    finish(box((0, 8, z1 + 1.1), (3.4, 5.5, 2.4)), "white", 0.08)
    # operator cab and hoist
    finish(box((0, -9, z0 - 1.6), (2.2, 2.6, 2.2)), "white", 0.12)
    finish(box((0, -10.32, z0 - 1.5), (1.9, 0.06, 1.3)), "visor", 0.02)
    for s in (-1, 1):
        finish(box((s * 1.11, -9.3, z0 - 1.4), (0.05, 1.5, 1.0)), "visor", 0.02)
        for y in (-13, -14.6):
            finish(cyl((s * 0.9, y, z0), (s * 0.9, y, z0 - 9), 0.04, 6), "steel_dark", 0)
    finish(box((0, -13.8, z0 - 9.2), (2.5, 2.2, 0.5)), "paint", 0.06)


def ship():
    """Coastal freighter hull, long axis across X."""
    L, W, D = 62, 9, 9
    out = [(-L, -W), (L * 0.72, -W), (L * 0.88, -W * 0.72), (L, 0), (L * 0.88, W * 0.72), (L * 0.72, W), (-L, W), (-L - 2, W * 0.6), (-L - 2, -W * 0.6)]
    finish(top(out, 0.0, D), "hull", 0.25)
    finish(top([(x * 1.002, y * 1.01) for x, y in out], D - 1.0, D - 0.4), "white", 0.05)
    finish(top([(x * 1.003, y * 1.015) for x, y in out], D, D + 0.35), "steel_dark", 0.05)
    for i, (w, h) in enumerate(((15, 4), (13, 3.2), (12, 3.2), (12, 3.0))):
        z = D + sum(((4, 3.2, 3.2, 3.0))[:i])
        finish(box((-L + 11, 0, z + h / 2), (w, 15 - i, h)), "white", 0.12)
        for sy in (-1, 1):
            for k in range(6):
                finish(box((-L + 11 - w / 2 + (k + 0.8) * w / 6.6, sy * (7.5 - i / 2 + 0.01), z + h * 0.58), (1.1, 0.08, 0.95)), "visor", 0.02)
    z = D + 13.4
    finish(box((-L + 11, 0, z + 1.5), (9, 19, 3.0)), "white", 0.12)
    for sy in (-1, 1):
        finish(box((-L + 11, sy * 9.52, z + 1.8), (7.6, 0.08, 1.2)), "visor", 0.02)
    finish(lathe((-L + 6, 0, z + 3), (-L + 6, 0, z + 9), [(0, 2.0), (6, 1.7)], 24), "crane", 0.1)
    finish(cyl((-L + 14, 0, z + 3), (-L + 14, 0, z + 11), 0.18, 8), "white", 0)


def mast():
    """Floodlight mast, 12 m."""
    finish(lathe((0, 0, 0), (0, 0, 12), [(0, 0.24), (0.5, 0.24), (0.55, 0.15), (12, 0.085)], 16), "steel", 0)
    finish(box((0, 0, 11.8), (2.6, 0.14, 0.14)), "steel_dark", 0.02)
    for x in (-1.1, -0.37, 0.37, 1.1):
        finish(box((x, 0.10, 11.55), (0.52, 0.22, 0.40), (0.55, 0, 0)), "steel_dark", 0.03)
        finish(box((x, 0.205, 11.49), (0.44, 0.02, 0.32), (0.55, 0, 0)), "white", 0.01)


def vent():
    """Rooftop unit."""
    finish(box((0, 0, 0.45), (1.6, 1.1, 0.8)), "white", 0.03)
    finish(box((0, 0, 0.04), (1.7, 1.2, 0.08)), "metal", 0.01)
    for i in range(8):
        finish(box((0, 0.56, 0.18 + i * 0.075), (1.3, 0.03, 0.03), (0.5, 0, 0)), "metal", 0.004)
    finish(lathe((0, 0, 0.84), (0, 0, 0.93), [(0, 0.40), (0.07, 0.40), (0.09, 0.36)], 28), "metal", 0.006, cuts=[cyl((0, 0, 0.87), (0, 0, 1.0), 0.34, 28)])
    for a in range(4):
        finish(box((0, 0, 0.885), (0.66, 0.09, 0.012), (0.0, 0, a * math.pi / 4)), "steel_dark", 0.003)


def lamp():
    """Caged wall lamp; wall is behind (-Y)."""
    finish(box((0, 0.02, 0), (0.16, 0.04, 0.26)), "metal", 0.008)
    finish(sweep([(0, 0.03, 0.06), (0, 0.16, 0.09), (0, 0.20, 0.03)], 0.03, 0.03), "metal", 0.004)
    finish(lathe((0, 0.20, 0.04), (0, 0.20, -0.06), [(0, 0.05), (0.02, 0.07), (0.09, 0.15), (0.10, 0.15)], 24), "metal", 0.003)
    finish(hull([((0, 0.20, -0.055), 0.055)]), "white", 0)



def _wheels(L, W):
    """Two bogies, axles across, and the dark frame between them."""
    finish(box((0, 0, 0.62), (W - 0.5, L - 0.3, 0.9)), "dark", 0.03)
    for sy in (-1, 1):
        for k in (-0.85, 0.85):
            y = sy * (L / 2 - 1.75) + k
            for sx in (-1, 1):
                finish(lathe((sx * 0.72, y, 0.46), (sx * (W / 2 - 0.30), y, 0.46), [(0, 0.46), (0.05, 0.46), (0.06, 0.41), (0.12, 0.40), (0.13, 0.18)], 28), "steel_dark", 0.006)
                finish(box((sx * (W / 2 - 0.20), y, 0.50), (0.16, 0.34, 0.34)), "metal", 0.03)
        for sx in (-1, 1):
            finish(box((sx * (W / 2 - 0.13), sy * (L / 2 - 1.75), 0.66), (0.10, 2.5, 0.20)), "metal", 0.03)
        # coupler and buffers
        finish(box((0, sy * (L / 2 - 0.02), 0.92), (0.22, 0.34, 0.24)), "steel_dark", 0.03)
        for sx in (-0.85, 0.85):
            finish(cyl((sx, sy * (L / 2 - 0.25), 0.95), (sx, sy * (L / 2 + 0.02), 0.95), 0.09, 14), "steel_dark", 0.004)
            finish(cyl((sx, sy * (L / 2 + 0.0), 0.95), (sx, sy * (L / 2 + 0.05), 0.95), 0.19, 20), "steel", 0.01)


def boxcar():
    """8.0 x 2.8 x 3.8 planked goods wagon with a sliding door on both sides."""
    L, W = 7.9, 2.8
    _wheels(L, W)
    m = "container"
    finish(box((0, 0, 1.12), (W, L, 0.16)), "metal", 0.02)
    finish(box((0, 0, 2.28), (W - 0.24, L - 0.24, 2.2)), "dark", 0)
    n = 13
    for i in range(n):
        z = 1.22 + (i + 0.5) * 2.16 / n
        for sx in (-1, 1):
            o = box((sx * (W / 2 - 0.10), 0, z), (0.05, L - 0.24, 2.16 / n - 0.014))
            finish(loops(o, 1, -3, -2, -1, 0, 1, 2, 3), m, 0.006, 1)
        for sy in (-1, 1):
            finish(loops(box((0, sy * (L / 2 - 0.10), z), (W - 0.24, 0.05, 2.16 / n - 0.014)), 0, -0.7, 0, 0.7), m, 0.006, 1)
    for sx in (-1, 1):
        for y in (-L / 2 + 0.08, -2.55, -1.05, 1.05, 2.55, L / 2 - 0.08):
            finish(box((sx * (W / 2 - 0.045), y, 2.28), (0.09, 0.12, 2.2)), "metal", 0.01)
        # door on its rail, latch and grab irons
        finish(box((sx * (W / 2 - 0.03), 0, 2.26), (0.06, 1.92, 2.06)), m, 0.012)
        for z in (1.5, 2.26, 3.02):
            finish(box((sx * (W / 2 + 0.005), 0, z), (0.03, 1.86, 0.10)), "metal", 0.006)
        finish(box((sx * (W / 2 + 0.01), 0.5, 3.36), (0.07, 3.4, 0.07)), "steel", 0.006)
        finish(box((sx * (W / 2 + 0.03), -0.86, 2.2), (0.05, 0.08, 0.36)), "steel", 0.008)
        for k in range(5):
            finish(box((sx * (W / 2 + 0.03), L / 2 - 0.55, 1.35 + k * 0.4), (0.03, 0.42, 0.03)), "steel", 0.004)
    # arched roof
    arc = [(math.sin(a) * 1.46 / math.sin(0.62), 3.38 + (math.cos(a) - math.cos(0.62)) * 1.46 / math.sin(0.62) * 0.9) for a in [(-0.62 + 1.24 * i / 12) for i in range(13)]]
    pts = [(x, -L / 2 - 0.02, z) for x, z in arc] + [(1.40, -L / 2 - 0.02, 3.34), (-1.40, -L / 2 - 0.02, 3.34)]
    finish(loops(extrude(pts, (0, L + 0.04, 0)), 1, -3, -2, -1, 0, 1, 2, 3), "metal", 0)
    finish(box((0, 0, 3.80), (0.5, L - 0.6, 0.04)), "wood", 0.006, grain=1)


def flatcar():
    """9.0 x 2.8, deck at 1.15."""
    L, W = 8.9, 2.8
    _wheels(L, W)
    for sx in (-1, 1):
        finish(loops(box((sx * (W / 2 - 0.06), 0, 0.99), (0.12, L, 0.24)), 1, -3, -1.5, 0, 1.5, 3), "container", 0.012)
        for y in (-3.6, -2.2, -0.8, 0.8, 2.2, 3.6):
            finish(box((sx * (W / 2 + 0.0), y, 1.0), (0.10, 0.14, 0.18)), "metal", 0.012)
    n = 30
    for i in range(n):
        finish(box((0, -L / 2 + (i + 0.5) * L / n, 1.125), (W - 0.04, L / n - 0.014, 0.05)), "wood", 0.005, 1, grain=0)


def logs():
    """Stacked trunks, 2.0 x 3.5 x 1.5."""
    rng = np.random.default_rng(7)
    for r in range(3):
        for i in range(4):
            x = -0.75 + i * 0.5
            L = 3.5 + float(rng.uniform(-0.12, 0.0))
            rad = 0.25 + float(rng.uniform(-0.018, 0.004))
            z = 0.25 + r * 0.5
            o = lathe((x, -L / 2, z), (x, L / 2, z), [(0, rad), (0.01, rad), (L * 0.33, rad * 0.985), (L * 0.66, rad * 1.0), (L - 0.01, rad * 0.97), (L, rad * 0.97)], 18)
            finish(o, "wood", 0.006, 1, grain=1)
            for sy in (-1, 1):
                finish(cyl((x, sy * (L / 2 - 0.005), z), (x, sy * (L / 2 + 0.004), z), rad * 0.86, 18), "tan", 0)
    for sx in (-1, 1):
        for y in (-1.2, 1.2):
            finish(box((sx * 0.985, y, 0.80), (0.07, 0.09, 1.60)), "metal", 0.01)


def station_roof():
    """Gable over the station house (10.6 x 8.4 with eaves), ridge across X."""
    L, W, H = 11.0, 8.9, 1.9
    prof = [(-W / 2, 0.0), (0, H), (W / 2, 0.0), (W / 2, 0.14), (0, H + 0.16), (-W / 2, 0.14)]
    pts = [(-L / 2, y, z) for y, z in prof]
    o = loops(extrude(pts, (L, 0, 0)), 0, -4, -2, 0, 2, 4)
    finish(loops(o, 1, -3, -1.5, 1.5, 3), "hull", 0.01)
    for s in (-1, 1):
        finish(extrude([(s * (L / 2 - 0.35), -W / 2 + 0.3, 0.0), (s * (L / 2 - 0.35), 0, H - 0.08), (s * (L / 2 - 0.35), W / 2 - 0.3, 0.0)], (-s * 0.12, 0, 0)), "wood", 0, grain=2)
        for k in range(13):
            x = -L / 2 + 0.25 + k * (L - 0.5) / 12
            finish(sweep([(x, s * (W / 2 - 0.02), 0.17), (x, s * 0.05, H + 0.15)], 0.05, 0.05), "hull", 0)
        # icicles along the eaves
        rng = np.random.default_rng(3 + s)
        for k in range(40):
            x = -L / 2 + 0.2 + float(rng.uniform(0, L - 0.4))
            l = float(rng.uniform(0.08, 0.34))
            finish(lathe((x, s * (W / 2 - 0.03), 0.03), (x, s * (W / 2 - 0.03), -l), [(0, 0.020), (l * 0.5, 0.012), (l, 0.002)], 6), "white", 0)
    finish(box((2.6, 1.4, H - 0.1), (0.7, 0.7, 1.5)), "hull", 0.02)
    finish(box((2.6, 1.4, H + 0.68), (0.84, 0.84, 0.12)), "metal", 0.02)


def signal_cabin():
    """Glazed upper floor of the signal box, 3.2 x 3.2, 2.4 high."""
    w = 1.6
    finish(box((0, 0, 0.06), (3.36, 3.36, 0.12)), "metal", 0.02)
    finish(box((0, 0, 0.45), (3.1, 3.1, 0.7)), "wood", 0.0, grain=0)
    for f in range(4):
        R = Matrix.Rotation(f * math.pi / 2, 4, "Z")
        def put(c, s, m, b=0.008, g=0):
            o = box(c, s); o.data.transform(R); finish(o, m, b, 1, grain=(g if f % 2 == 0 or g == 2 else 1 - g))
        for i in range(5):
            put((0, 1.56, 0.19 + i * 0.135), (3.12, 0.05, 0.125), "wood")
        put((0, 1.52, 1.32), (2.9, 0.03, 0.96), "visor", 0)
        for x in (-1.5, -0.5, 0.5, 1.5):
            put((x, 1.56, 1.32), (0.09, 0.09, 1.06), "white", 0.008, 2)
        for z in (0.86, 1.80):
            put((0, 1.56, z), (3.12, 0.09, 0.09), "white")
    finish(box((0, 0, 1.92), (3.1, 3.1, 0.14)), "wood", 0.0)
    bm = [(-1.95, -1.95, 1.98), (1.95, -1.95, 1.98), (1.95, 1.95, 1.98), (-1.95, 1.95, 1.98)]
    finish(hull_points(bm + [(-0.5, 0, 2.75), (0.5, 0, 2.75)]), "hull", 0.02)


def hull_points(pts):
    import bmesh
    b = bmesh.new()
    for p in pts:
        b.verts.new(p)
    bmesh.ops.convex_hull(b, input=b.verts)
    return obj_from(b)


def track():
    """4 m of track laid along Y, almost buried."""
    for i in range(6):
        finish(box((0, -2 + (i + 0.5) * 4 / 6, 0.0), (2.3, 0.24, 0.05)), "wood", 0.006, 1, grain=0)
    for s in (-1, 1):
        finish(loops(box((s * 0.75, 0, 0.03), (0.07, 4.0, 0.07)), 1, -1, 0, 1), "steel", 0.006)


def bench():
    for y in (-0.14, 0.0, 0.14):
        finish(box((0, y, 0.45), (1.7, 0.12, 0.035)), "wood", 0.006, grain=0)
    for z in (0.66, 0.80):
        finish(box((0, 0.23, z), (1.7, 0.03, 0.11)), "wood", 0.006, grain=0)
    for x in (-0.68, 0.68):
        finish(box((x, 0.0, 0.22), (0.05, 0.40, 0.43)), "metal", 0.01)
        finish(box((x, 0.21, 0.64), (0.05, 0.04, 0.44)), "metal", 0.008)


def semaphore():
    """Railway arm signal, 6.5 m."""
    finish(lathe((0, 0, 0), (0, 0, 6.5), [(0, 0.16), (0.4, 0.16), (0.45, 0.09), (6.4, 0.07), (6.5, 0.10)], 14), "white", 0)
    finish(box((0.62, 0.10, 5.9), (1.15, 0.04, 0.24), (0, 0.0, 0)), "accent", 0.01)
    finish(box((0.98, 0.125, 5.9), (0.12, 0.01, 0.24)), "white", 0)
    finish(cyl((-0.10, 0.05, 5.9), (-0.10, 0.18, 5.9), 0.13, 18), "light", 0.004)
    finish(box((-0.10, -0.02, 5.9), (0.34, 0.16, 0.5)), "steel_dark", 0.02)
    for i in range(13):
        finish(box((0, -0.12, 0.7 + i * 0.4), (0.34, 0.03, 0.03)), "steel", 0)
    for s in (-1, 1):
        finish(box((s * 0.17, -0.12, 3.1), (0.03, 0.03, 5.2)), "steel", 0)


def pine():
    """Snow-laden conifer, 8.5 m, kept light: hundreds stand behind the walls."""
    import bmesh
    rng = np.random.default_rng(12)
    finish(cyl((0, 0, 0), (0, 0, 2.0), 0.17, 7), "wood", 0, grain=2)
    n = 8
    for k in range(n):
        u = k / n
        z0, R, h = 1.0 + u * 6.3, 2.05 * (1 - u) ** 0.85 + 0.22, 1.75 - u * 0.5
        b = bmesh.new()
        seg = 22
        tip = b.verts.new((0, 0, z0 + h))
        ph = float(rng.uniform(0, 6))
        mid, rim = [], []
        for i in range(seg):
            a = i * math.tau / seg + ph
            r = R * ((1.0 if i % 2 else 0.68) + float(rng.uniform(-0.10, 0.10)))
            rim.append(b.verts.new((math.cos(a) * r, math.sin(a) * r, z0 - (0.22 if i % 2 else 0.0) + float(rng.uniform(-0.08, 0.08)))))
            mid.append(b.verts.new((math.cos(a) * R * 0.48, math.sin(a) * R * 0.48, z0 + h * 0.46)))
        low = b.verts.new((0, 0, z0 + h * 0.25))
        for i in range(seg):
            j = (i + 1) % seg
            b.faces.new((tip, mid[i], mid[j])); b.faces.new((mid[i], rim[i], rim[j], mid[j])); b.faces.new((low, rim[j], rim[i]))
        finish(obj_from(b), "olive", 0, smooth_angle=20)


def barricade():
    """Waist-high: planks on two trestles, a steel sheet and a few sandbags' worth of weight at the foot."""
    for x in (-0.78, 0.78):
        for s in (-1, 1):
            beam((x, s * 0.17, 0.0), (x, s * 0.03, 0.74), 0.055, "wood", 0.006)
        finish(box((x, 0, 0.22), (0.05, 0.30, 0.05)), "wood", 0.005, grain=1)
        finish(box((x, 0.0, 0.725), (0.075, 0.13, 0.05)), "metal", 0.006)
    for i, (z, tilt, dx) in enumerate(((0.17, 0.6, 0.01), (0.39, -1.1, -0.02), (0.61, 0.8, 0.015))):
        o = box((0, 0, 0), (1.88, 0.032, 0.175))
        loops(o, 0, -0.6, -0.2, 0.2, 0.6)
        o.data.transform(Matrix.Translation((dx, 0.155 - 0.055 * i, z)) @ Matrix.Rotation(math.radians(tilt), 4, "Y"))
        finish(o, "wood", 0.006, grain=0)
        for x in (-0.78, 0.78):
            for d in (-0.045, 0.045):
                finish(cyl((x + d * 0.4, 0.165 - 0.055 * i, z + d), (x + d * 0.4, 0.178 - 0.055 * i, z + d), 0.011, 8), "metal", 0)
    # hazard board on the front
    finish(box((0, 0.186, 0.29), (0.74, 0.012, 0.20)), "metal", 0.004)
    for k in range(4):
        x = -0.27 + k * 0.18
        finish(extrude([(x - 0.07, 0.1925, 0.20), (x - 0.01, 0.1925, 0.20), (x + 0.05, 0.1925, 0.38), (x - 0.01, 0.1925, 0.38)], (0, 0.004, 0)), "paint", 0)
    # sandbags along the foot, behind
    for x, y, z, r in ((-0.52, -0.11, 0.075, 4), (0.02, -0.12, 0.075, -3), (0.55, -0.11, 0.075, 2), (-0.24, -0.09, 0.205, -5), (0.30, -0.09, 0.205, 4)):
        o = box((0, 0, 0), (0.50, 0.20, 0.135))
        loops(o, 0, -0.17, 0.17)
        o.data.transform(Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(r), 4, "Z"))
        finish(o, "cloth", 0.05, 4)


def turret():
    """Tripod and post. The gun is its own model, turning on top."""
    for k in range(3):
        a = math.radians(90 + 120 * k)
        c, s = math.cos(a), math.sin(a)
        beam((c * 0.05, s * 0.05, 0.52), (c * 0.30, s * 0.30, 0.03), 0.042, "metal", 0.006)
        beam((c * 0.04, s * 0.04, 0.26), (c * 0.20, s * 0.20, 0.215), 0.022, "steel", 0.003)
        finish(cyl((c * 0.30, s * 0.30, 0.0), (c * 0.30, s * 0.30, 0.03), 0.055, 20), "rubber", 0.006)
    finish(cyl((0, 0, 0.20), (0, 0, 0.86), 0.045, 24), "metal", 0.005)
    finish(cyl((0, 0, 0.50), (0, 0, 0.58), 0.075, 24), "steel_dark", 0.008)
    finish(cyl((0, 0, 0.80), (0, 0, 0.87), 0.085, 28), "steel_dark", 0.008)
    finish(box((0.0, -0.13, 0.42), (0.24, 0.15, 0.20)), "olive", 0.012, 3)
    finish(box((0.0, -0.13, 0.53), (0.25, 0.16, 0.025)), "steel_dark", 0.005)
    finish(box((0.0, -0.208, 0.43), (0.12, 0.006, 0.05)), "paint", 0.002)


def turret_head():
    """Origin on the axis, at the height of the barrels. Forward is where it shoots."""
    finish(cyl((0, 0, -0.11), (0, 0, -0.06), 0.075, 28), "steel", 0.005)
    finish(side([(-0.20, -0.07), (0.14, -0.07), (0.19, -0.03), (0.19, 0.05), (0.13, 0.10), (-0.17, 0.10), (-0.22, 0.06)], 0.20), "olive", 0.012, 3)
    for x in (-1, 1):
        finish(side([(-0.14, -0.05), (0.10, -0.05), (0.13, 0.0), (0.10, 0.07), (-0.14, 0.07)], 0.022, x * 0.112), "steel_dark", 0.006)
        finish(cyl((x * 0.045, 0.17, 0.0), (x * 0.045, 0.50, 0.0), 0.014, 20), "steel_dark", 0.002)
        finish(cyl((x * 0.045, 0.19, 0.0), (x * 0.045, 0.36, 0.0), 0.024, 20), "metal", 0.003)
        finish(cyl((x * 0.045, 0.47, 0.0), (x * 0.045, 0.54, 0.0), 0.020, 20), "steel", 0.003)
    finish(box((0, 0.03, 0.125), (0.07, 0.16, 0.05)), "steel_dark", 0.008)
    finish(cyl((0, 0.105, 0.128), (0, 0.122, 0.128), 0.019, 20), "light", 0.002)
    finish(box((0, -0.05, 0.103), (0.15, 0.05, 0.008)), "paint", 0.002)
    finish(sweep([(0.07, -0.12, -0.06), (0.10, -0.17, -0.18), (0.06, -0.18, -0.32), (0.03, -0.14, -0.40)], 0.05, 0.018), "metal", 0.003)


reset()
n = sys.argv[-1]
globals()[n]()
build(n, ao_dist={"crane": 2.0, "ship": 3.0, "container": 0.35, "container_s": 0.35, "mast": 0.4, "boxcar": 0.3, "flatcar": 0.3, "logs": 0.25, "station_roof": 0.4, "pine": 0.9, "semaphore": 0.2}.get(n, 0.15))
