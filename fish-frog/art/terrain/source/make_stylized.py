"""Generate the stylized Terrain3D texture set (everything except sand).

Run from anywhere:  python3 make_stylized.py [<output dir> [<name> ...]]
(the output dir defaults to the art/terrain folder this script lives under;
name a few textures, e.g. stone_grey, to write only those).

Every texture is 1024x1024 RGBA, tileable, packed the way Terrain3D wants:
  <name>_albedo.png  RGB = colour,                A = height (used for blending)
  <name>_normal.png  RGB = OpenGL normal (+Y),    A = roughness

Grass, dirt and snow follow the sand: a flat colour with only a whisper of
large-scale tone variation, plus a blobby height channel so the edges between
textures break up nicely. The stones are painted granite in the style of
rounded, rain-streaked island boulders: soft tonal blotches, vertical
weathering streaks and a few cracks, posterised into a handful of bands.
Terrain3D projects steep slopes so the image's vertical axis maps to world
up, so the streaks run down cliff faces.
"""
import os
import sys

import numpy as np
from PIL import Image

N = 1024
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

_freq_y = np.fft.fftfreq(N)[:, None]
_freq_x = np.fft.fftfreq(N)[None, :]


def noise(seed, scale, aspect=1.0, power=2.0):
    """Tileable fractal noise in 0..1 via spectral filtering of white noise.

    scale:  feature size in pixels (larger = blobbier)
    aspect: >1 stretches features vertically (streaks)
    """
    rng = np.random.default_rng(seed)
    white = rng.standard_normal((N, N))
    fx = _freq_x * scale
    fy = _freq_y * scale * aspect
    r = np.sqrt(fx * fx + fy * fy)
    filt = 1.0 / (1.0 + r ** power)
    out = np.real(np.fft.ifft2(np.fft.fft2(white) * filt))
    out -= out.min()
    return out / out.max()


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def srgb(c):
    return np.array(c, dtype=np.float32) / 255.0


def blob_height(seed, lo=0.0, hi=1.0):
    """Sand-style blobby height: full-range clumps for Terrain3D height blending."""
    h = noise(seed, 80) * 0.75 + noise(seed + 1, 20) * 0.25
    h = smooth(0.35, 0.65, h)
    return lo + (hi - lo) * h


def normal_from(h, strength):
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength
    n = np.stack([-dx, dy, np.ones_like(h)], axis=-1)  # OpenGL: green = up
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def save(name, rgb, height, normal, roughness):
    alb = np.dstack([np.clip(rgb, 0, 1), np.clip(height, 0, 1)])
    nrm = np.dstack([normal, np.full((N, N), roughness, dtype=np.float32)])
    Image.fromarray((alb * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/{name}_albedo.png", optimize=True)
    Image.fromarray((nrm * 255 + 0.5).astype(np.uint8)).save(f"{OUT}/{name}_normal.png", optimize=True)
    print("wrote", name)


def flat(name, colour, seed, variation=0.025, roughness=0.9, height=(0.0, 1.0)):
    """Flat colour like the sand, with a barely-there low-frequency tint drift."""
    base = srgb(colour)
    drift = (noise(seed + 7, 160) - 0.5) * 2.0 * variation
    rgb = base[None, None, :] * (1.0 + drift[..., None])
    h = blob_height(seed, *height)
    flat_normal = np.broadcast_to(np.array([0.5, 0.5, 1.0], dtype=np.float32), (N, N, 3))
    save(name, rgb, h, flat_normal, roughness)


def granite(name, light, mid, dark, seed, streakiness=1.0, roughness=0.85):
    """Stylized boulder granite: big soft planes, long vertical rain streaks, few cracks."""
    light, mid, dark = srgb(light), srgb(mid), srgb(dark)

    # Big smooth tonal masses (the rounded lit/unlit planes of a boulder).
    mass = noise(seed, 480, power=3.0)
    mass = (mass - mass.mean()) / (mass.std() * 4.0) + 0.5

    # Long vertical weathering streaks, dark and light, fading in and out.
    dark_s = noise(seed + 2, 22, aspect=22.0, power=3.0)
    light_s = noise(seed + 3, 30, aspect=18.0, power=3.0)
    fade = smooth(0.35, 0.7, noise(seed + 4, 200, aspect=3.0, power=3.0))
    streak_dark = smooth(0.56, 0.68, dark_s) * fade * streakiness
    streak_light = smooth(0.60, 0.72, light_s) * (1.0 - fade) * streakiness

    # A few long cracks: thin valleys of smooth ridged noise, mostly vertical.
    ridge = 1.0 - np.abs(noise(seed + 5, 260, aspect=3.0, power=3.0) - 0.5) * 2.0
    crack = smooth(0.985, 0.996, ridge) * smooth(0.45, 0.65, noise(seed + 6, 220, power=3.0))

    # Tone: soft-edged bands between three values, like a painted boulder.
    deep = dark * 0.3 + mid * 0.7
    lo = smooth(0.30, 0.42, mass)
    hi = smooth(0.52, 0.64, mass)
    rgb = deep[None, None] + (mid - deep)[None, None] * lo[..., None]
    rgb = rgb + (light - mid)[None, None] * (0.8 * hi)[..., None]

    rgb = rgb + (dark[None, None] - rgb) * (streak_dark * 0.5)[..., None]
    rgb = rgb + (light[None, None] * 1.06 - rgb) * (streak_light * 0.35)[..., None]
    rgb = rgb + (dark[None, None] * 0.75 - rgb) * (crack * 0.7)[..., None]

    # Very fine grain so it does not look like vector art up close.
    grain = (noise(seed + 8, 1.5) - 0.5) * 0.03
    rgb = rgb * (1.0 + grain[..., None])

    # Height: stone sits high so it pokes through neighbours with a rocky edge;
    # streaks and cracks are recessed.
    h = 0.55 + 0.3 * np.clip(mass, 0, 1) - 0.12 * streak_dark - 0.3 * crack
    save(name, rgb, np.clip(h, 0.0, 1.0), normal_from(h, 5.0), roughness)


# Reference: island.jpeg. Colours are albedo. main.tscn is lit mostly by a
# cool blue ambient (0.61, 0.76, 0.95) that lifts blue roughly 2.7x and red
# only ~1.3x, so these are back-calculated to look right in that light:
# they read orange/saturated here but render as light brown granite and
# lime-green grass in game.
TEXTURES = {
    "grass": lambda: flat("grass", (122, 142, 22), seed=11),
    "dirt": lambda: flat("dirt", (84, 54, 32), seed=21),
    "snow": lambda: flat("snow", (238, 238, 236), seed=31, variation=0.015, height=(0.15, 0.85)),
    "stone": lambda: granite("stone", light=(184, 132, 84), mid=(162, 110, 69), dark=(114, 74, 48), seed=41),
    "stone_rose": lambda: granite("stone_rose", light=(186, 124, 92), mid=(172, 112, 81), dark=(112, 68, 50), seed=51),
    "stone_dark": lambda: granite("stone_dark", light=(145, 97, 65), mid=(123, 80, 54), dark=(87, 56, 36), seed=61, streakiness=0.8),
    # The stone's own pattern (same seed) in grey, for the twin peaks mountain
    # (maps/twin_peaks_mountain_stone.tres). Warm here so it renders neutral grey.
    "stone_grey": lambda: granite("stone_grey", light=(88, 74, 61), mid=(71, 59, 49), dark=(46, 39, 32), seed=41),
}

if __name__ == "__main__":
    for name in sys.argv[2:] or TEXTURES:
        TEXTURES[name]()
