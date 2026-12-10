#!/usr/bin/env python3
"""Generates the tileable cliff map for the floating island's underside.

Why procedural
--------------
The shell under the meadow is built in code (`_buildIslandShell`): a stack of
rings that narrows to a point. No artist ever unwrapped it, so there is no
atlas to sample — the only thing that can make it read as rock is a seamless
map. Everything here is produced on a torus (distances wrapped in both axes),
so the U seam where the ring closes is invisible.

What it paints
--------------
* Slabs: a warped Voronoi grid. Each cell is bevel-shaded from its own distance
  field, which is what makes the wall read as chunky rock instead of a flat
  mosaic; the cell borders get a thin dark crack.
* Strata: wavy horizontal bands, so a vertical wall does not read as one slab.
* Grain: two octaves of value noise to break the fill at close range.

The map is deliberately cool grey. Noon light is `0xFFE082` — red kept, blue
cut in half — so a neutral map already renders warm tan. Painting it warm here
would double the effect and turn the cliff into a yellow wall, which is exactly
the mistake the ground maps had to be re-graded for.

Run once after editing:
    python tool/assets/prep_cliff_texture.py
"""

from __future__ import annotations

import argparse
import os

import numpy as np
from PIL import Image

SIZE = 512
CELLS_X = 10
CELLS_Y = 7
WARP = 0.034  # broad, broken sediment plates rather than tiny regular scales
SLAB_SEAM = 0.042  # narrow fractures; keep most of each rock face readable
STRATA = 6.0  # fine sediment seams across the tile
GRAIN = 0.13

# Cool grey ramp. The blue channel is the highest on purpose; the noon sun
# removes half of it and leaves stone instead of sand.
DARK = np.array([84, 92, 112], dtype=np.float32)
LIGHT = np.array([198, 203, 216], dtype=np.float32)


def _value_noise(size: int, cells: int, rng: np.random.Generator) -> np.ndarray:
    """Smooth tileable noise: a coarse lattice, cosine-interpolated.

    The lattice index wraps with a modulo, so the right edge interpolates back
    into the left one and the map has no seam.
    """
    grid = rng.random((cells, cells)).astype(np.float32)

    def _axis() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
        steps = np.linspace(0, cells, size, endpoint=False)
        base = np.floor(steps).astype(int)
        frac = steps - base
        frac = 0.5 - 0.5 * np.cos(frac * np.pi)  # ease between lattice points
        base %= cells
        return base, (base + 1) % cells, frac.astype(np.float32)

    x0, x1, fx = _axis()
    y0, y1, fy = _axis()

    # Bilinear blend over the four lattice corners, shape (size, size).
    top = grid[np.ix_(y0, x0)] * (1 - fx)[None, :] + grid[np.ix_(y0, x1)] * fx[None, :]
    bottom = (
        grid[np.ix_(y1, x0)] * (1 - fx)[None, :] + grid[np.ix_(y1, x1)] * fx[None, :]
    )
    return (top * (1 - fy)[:, None] + bottom * fy[:, None]).astype(np.float32)


def _warped_axis(
    size: int, rng: np.random.Generator, amount: float, vertical: bool = False
) -> np.ndarray:
    """A coordinate ramp bent by low-frequency noise, wrapped into 0..1."""
    bend = _value_noise(size, 5, rng)
    bend = bend[:, 0][:, None] if vertical else bend[0][None, :]
    if vertical:
        ramp = np.arange(size, dtype=np.float32)[:, None] / size
    else:
        ramp = np.arange(size, dtype=np.float32)[None, :] / size
    return (ramp + (bend - 0.5) * 2.0 * amount) % 1.0


def _voronoi(size: int, nx: int, ny: int, rng: np.random.Generator):
    """Nearest and second-nearest seed distance on a warped torus.

    Returns `(d1, d2, id)` so the caller can draw a crack where `d2 - d1` is
    small, tint each slab through `id`, and derive a bevel from `d1`.
    """
    seeds = []
    for gy in range(ny):
        for gx in range(nx):
            jitter_x = (gx + 0.15 + 0.7 * rng.random()) / nx
            jitter_y = (gy + 0.15 + 0.7 * rng.random()) / ny
            seeds.append((jitter_x, jitter_y))
    seeds = np.array(seeds, dtype=np.float32)

    xs = _warped_axis(size, rng, WARP)
    ys = _warped_axis(size, rng, WARP, vertical=True)

    d1 = np.full((size, size), 4.0, dtype=np.float32)
    d2 = np.full((size, size), 4.0, dtype=np.float32)
    cell = np.zeros((size, size), dtype=np.int32)

    for index, (sx, sy) in enumerate(seeds):
        dx = np.abs(xs - sx)
        dx = np.minimum(dx, 1.0 - dx)  # torus
        dy = np.abs(ys - sy)
        dy = np.minimum(dy, 1.0 - dy)
        dist = np.sqrt(dx * dx + dy * dy)

        closer = dist < d1
        d2 = np.where(closer, d1, np.minimum(d2, dist))
        d1 = np.where(closer, dist, d1)
        cell = np.where(closer, np.int32(index), cell)

    return d1, d2, cell


def build(size: int) -> Image.Image:
    rng = np.random.default_rng(20261113)

    d1, d2, cell = _voronoi(size, CELLS_X, CELLS_Y, rng)

    # Crack: 0 on a cell border, 1 inside the slab. Only the thin border is
    # used — a full bevel per cell turned the wall into reptile scales.
    span = SLAB_SEAM * (1.0 / min(CELLS_X, CELLS_Y))
    crack = np.clip((d2 - d1) / span, 0.0, 1.0)
    crack = crack * crack * (3 - 2 * crack)  # smoothstep

    # Sedimentary bedding: broad, low-frequency undulation is warped by
    # tileable noise, then finer seams cut across the rock faces. Integer
    # frequencies keep both horizontal edges perfectly seamless.
    v = np.arange(size, dtype=np.float32) / size
    band_warp = (_value_noise(size, 7, rng)[0] - 0.5) * 0.026
    warped_v = (v + band_warp) % 1.0
    profile = np.zeros(size, dtype=np.float32)
    for wave, amp in ((1, 0.42), (2, 0.30), (3, 0.18), (5, 0.10)):
        profile += amp * np.sin(
            2.0 * np.pi * wave * warped_v + rng.uniform(0, 2 * np.pi)
        )
    profile = (profile - profile.min()) / max(1e-6, profile.max() - profile.min())
    bands = (0.76 + 0.48 * profile)[:, None]

    # Broken fine seams: modulate their strength per column so the cliff does
    # not look like a repeated stack of perfectly parallel stripes.
    phase = rng.uniform(0, 2 * np.pi)
    seam_wave = np.abs(
        np.sin(2.0 * np.pi * STRATA * warped_v + phase)
    ) ** 0.24
    seam_mask = 0.68 + 0.32 * _value_noise(size, 9, rng)[0]
    seams = seam_wave * seam_mask
    bands = bands * (1.0 - 0.36 * seams[:, None])

    # Each broad slab receives a distinct cool mineral value. Slightly larger
    # plates and a stronger per-cell range give the face readable structure.
    per_cell = rng.random(CELLS_X * CELLS_Y).astype(np.float32)
    slab_tone = 0.84 + 0.20 * per_cell[cell]

    # Two noise scales plus a fine grain keep close-up rock from looking airbrushed.
    grain = (
        _value_noise(size, 20, rng) * 0.38
        + _value_noise(size, 52, rng) * 0.37
        + _value_noise(size, 112, rng) * 0.25
    )
    grain = 1.0 + (grain - 0.5) * 2.0 * GRAIN

    # Vertical runoff stains: low-frequency columns with narrow mineral streaks.
    runoff = _value_noise(size, 34, rng)[0][None, :]
    fine_runoff = _value_noise(size, 76, rng)[0][None, :]
    streak = 1.0 + (runoff - 0.5) * 0.18 + (fine_runoff - 0.5) * 0.07

    # Sparse pale mineral flecks are restrained and tileable, not white noise.
    flecks = _value_noise(size, 96, rng)
    mineral = np.clip((flecks - 0.76) * 2.8, 0.0, 0.12)

    # Dark fractures, layered bedding, slab tone and weathering combine into
    # one cool-grey albedo. Preserve the cool ramp for the warm noon key light.
    shade = bands * slab_tone * grain * streak * (0.30 + 0.70 * crack)
    shade += mineral * crack * 0.20
    t = np.clip((shade - 0.43) / 0.92, 0.0, 1.0)[..., None]

    rgb = DARK + (LIGHT - DARK) * t
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "destination",
        nargs="?",
        default=os.path.join(
            os.path.dirname(__file__),
            "..",
            "..",
            "assets",
            "3d",
            "textures",
            "cliff_rock.png",
        ),
    )
    parser.add_argument("--size", type=int, default=SIZE)
    args = parser.parse_args()

    image = build(args.size)
    image.save(args.destination, optimize=True)
    pixels = np.asarray(image).reshape(-1, 3).mean(axis=0).round().astype(int)
    print(
        f"{args.destination}: {image.size[0]}px · mean "
        f"({pixels[0]}, {pixels[1]}, {pixels[2]}) · "
        f"{os.path.getsize(args.destination) / 1024:.0f} KB"
    )


if __name__ == "__main__":
    main()
