# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Dockline contributors
"""Effect sprites synthesised from random numbers: smoke, bullet holes, scorch, muzzle flash.
One 4 x 3 atlas of 256 px cells. RGB = brightness, A = coverage. No photographs."""
import bpy, numpy as np

C = 256
yy, xx = np.mgrid[0:C, 0:C]
X, Y = (xx - C / 2 + 0.5) / (C / 2), (C / 2 - yy - 0.5) / (C / 2)
R, A = np.hypot(X, Y), np.arctan2(Y, X)


def fbm(beta, seed, lo=1, hi=128):
    f = np.fft.fft2(np.random.default_rng(seed).normal(size=(C, C)))
    k = np.hypot(np.fft.fftfreq(C)[:, None], np.fft.fftfreq(C)[None]) * C
    x = np.fft.ifft2(f * np.where((k >= lo) & (k <= hi), np.maximum(k, 1) ** (-beta / 2), 0)).real
    return (x - x.mean()) / x.std()


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def around(seed, terms):
    """Random smooth function of the angle."""
    g = np.random.default_rng(seed)
    return sum(g.normal() * np.sin(A * k + g.uniform(0, 6.28)) / np.sqrt(len(terms)) for k in terms)


def cell(v, a):
    v, a = np.broadcast_to(v, (C, C)), np.broadcast_to(a, (C, C)) * (1 - step(0.90, 0.99, R))
    return np.stack([v, v, v, a], -1).clip(0, 1)


def puff(s):
    # billows: overlapping round lobes, each lit from the upper left
    g = np.random.default_rng(s)
    h = np.zeros((C, C))
    wx, wy = X + fbm(3.2, s + 1, 2, 24) * 0.035, Y + fbm(3.2, s + 2, 2, 24) * 0.035
    for i in range(46):
        q, a = 0.62 * g.uniform(0, 1) ** 0.6, g.uniform(0, 6.283)
        rr = g.uniform(0.14, 0.34) * (1.15 - q)
        d2 = ((wx - q * np.cos(a)) ** 2 + (wy - q * np.sin(a)) ** 2) / rr ** 2
        h = np.maximum(h, np.sqrt(np.clip(1 - d2, 0, 1)) * rr * 2.2 + (d2 < 1) * (0.62 - q) * 0.9)
    f = np.fft.fft2(h) * np.exp(-(np.fft.fftfreq(C)[:, None] ** 2 + np.fft.fftfreq(C)[None] ** 2) * 2 * (np.pi * 3.0) ** 2)
    h = np.fft.ifft2(f).real
    light = (np.roll(h, -3, 0) - np.roll(h, 3, 0)) * 1.5 + (np.roll(h, -3, 1) - np.roll(h, 3, 1)) * 0.8
    return cell(0.60 + light + h * 0.12, step(0.02, 0.62, h + fbm(2.6, s + 3, 4, 60) * 0.03) * (1 - step(0.55, 0.95, R)))


def flash(s, spikes):
    reach = 0.34 + 0.30 * np.abs(around(s, range(2, spikes))) + 0.05 * np.abs(around(s + 1, range(9, 17)))
    v = np.clip(1 - R / np.clip(reach, 0.1, 0.95), 0, 1)
    core = np.exp(-R * R * 26)
    return cell(0.55 + 0.45 * np.clip(core * 1.6 + v, 0, 1), np.clip(v ** 1.5 + core, 0, 1))


wob = around(5, range(2, 9)) * 0.05 + fbm(1.6, 6, 6) * 0.018
r = R + wob
crack = step(0.55, 1.0, np.abs(np.sin(A * 3.5 + around(8, range(2, 5)) * 0.8))) ** 14 * (1 - step(0.30, 0.85, R))
hole = 1 - step(0.13, 0.19, r)
chip = 1 - step(0.36, 0.44, r)
concrete = cell(np.where(hole > 0.5, 0.05, 0.80 - 0.45 * (1 - step(0.18, 0.34, r)) + fbm(1.2, 11, 8) * 0.06) * (1 - crack * 0.8 * (1 - chip)), np.maximum(chip * 0.96, crack * 0.6))
r = R + wob * 0.35
metal = cell(np.where(r < 0.17, 0.02, np.where(r < 0.27, 0.95 - 0.35 * np.sin(A + 0.8), 0.10)), np.maximum(1 - step(0.26, 0.30, r), 0.55 * (1 - step(0.28, 0.62, R + fbm(2, 12, 3) * 0.05))))
fib = np.abs(X) * 2.1 + np.abs(Y) * (0.62 + 0.5 * np.abs(np.interp(X, np.linspace(-1, 1, 60), np.random.default_rng(3).uniform(-1, 1, 60))))
wood = cell(np.where(R + wob * 0.6 < 0.17, 0.04, 0.78 + fbm(1.0, 14, 10) * 0.08), 1 - step(0.38, 0.46, fib))
rays = 0.5 + 0.5 * around(21, range(5, 40, 3))
scorch = cell(0.05 + 0.10 * R, np.clip(1.15 - R * 1.25 + rays * 0.30 * R + fbm(2, 22, 3) * 0.10, 0, 1) ** 1.3 * 0.88)
dot = cell(1.0, np.exp(-R * R * 7))
rows = [[puff(31), puff(32), puff(33), puff(34)], [concrete, metal, wood, scorch], [flash(41, 6), flash(47, 7), flash(53, 5), dot]]
px = np.concatenate([np.concatenate(q, 1) for q in rows], 0)[::-1].astype("f")
im = bpy.data.images.new("effects", C * 4, C * 3, alpha=True)
im.pixels.foreach_set(px.ravel())
im.filepath_raw, im.file_format = "assets/textures/effects.png", "PNG"
im.save()
print("BUILT texture effects")
