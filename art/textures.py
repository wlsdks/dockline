# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (c) 2026 Dockline contributors
"""Tileable surface maps synthesised from filtered random numbers.
RGBA = normal x, normal y, brightness, roughness. No photographs or scans."""
import bpy, numpy as np

N = 1024


def fbm(beta, seed, lo=1, hi=512):
    rng = np.random.default_rng(seed)
    f = np.fft.fft2(rng.normal(size=(N, N)))
    k = np.hypot(np.fft.fftfreq(N)[:, None], np.fft.fftfreq(N)[None]) * N
    amp = np.where((k >= lo) & (k <= hi), np.maximum(k, 1) ** (-beta / 2), 0)
    x = np.fft.ifft2(f * amp).real
    return (x - x.mean()) / x.std()


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def save(name, height, value, rough, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    l = np.sqrt(dx * dx + dy * dy + 1)
    px = np.stack([0.5 - dx / l / 2, 0.5 - dy / l / 2, np.clip(value, 0, 1), np.clip(rough, 0.05, 1)], -1).astype("f")
    im = bpy.data.images.new(name, N, N, alpha=True)
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(px.ravel())
    im.filepath_raw, im.file_format = f"assets/textures/{name}.png", "PNG"
    im.save()
    print("BUILT texture", name)


def cracks(seed, width, amount):
    line = np.abs(fbm(2.6, seed, 2, 200))
    return (1 - step(width * 0.3, width, line)) * step(amount, amount + 0.5, fbm(3, seed + 1, 1, 6))


yy, xx = np.mgrid[0:N, 0:N]
# concrete: 4 m square, cast panels of 2 m with tie holes
soft, mid, fine = fbm(2.8, 1), fbm(1.6, 2, 8), fbm(0.6, 3, 60)
pits = step(2.0, 2.7, fbm(1.0, 4, 40, 220))
cr = cracks(5, 0.035, 0.6)
seam = np.minimum(np.abs((xx + 256) % 512 - 256), np.abs((yy + 256) % 512 - 256)).astype(float)
groove = 1 - step(2, 6, seam)
hx, hy = (xx + 0) % 256 - 128, (yy + 0) % 256 - 128
r = np.hypot(hx, hy)
hole = 1 - step(7, 10, r)
ring = np.exp(-((r - 11) / 3) ** 2)
h = mid * 0.05 + fine * 0.05 - pits * 0.7 - cr * 1.2 - groove * 1.6 - hole * 1.8 + soft * 0.1
drip = fbm(2.4, 8, 3, 80)
v = 0.62 + soft * 0.055 + mid * 0.03 + fine * 0.018 - pits * 0.16 - cr * 0.32 - groove * 0.25 - hole * 0.3 - ring * 0.05
panel = np.random.default_rng(9).normal(size=(2, 2))[(yy // 512) % 2, (xx // 512) % 2]
save("concrete", h, v + panel * 0.02, 0.82 + mid * 0.05 + pits * 0.1, 0.9)
# asphalt: aggregate, cracks, worn smooth tracks
agg = fbm(0.2, 11, 90, 330)
soft, mid = fbm(2.8, 12), fbm(1.8, 13, 6)
stone = step(0.9, 1.8, agg)
cr = cracks(14, 0.03, 0.1)
h = agg * 0.22 + stone * 0.25 - cr * 2.2 + mid * 0.1
v = 0.46 + soft * 0.045 + mid * 0.035 + stone * 0.13 - cr * 0.26 + fbm(0.4, 15, 60) * 0.025
save("asphalt", h, v, 0.84 - soft * 0.05 + cr * 0.1, 0.8)
# grime: soft stains in every channel, used as a mask map (brightness and roughness only)
save("grime", fbm(2.2, 21, 3, 120) * 0.4, 0.5 + fbm(2.6, 22, 1, 60) * 0.17, 0.5 + fbm(2.0, 23, 2, 200) * 0.17, 1.0)
