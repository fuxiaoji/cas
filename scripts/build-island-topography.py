"""Create three original, local-coordinate relief studies for the art gallery.

Run with --check to validate the checked-in grids without writing any files.
No scenario, map index, or original geography is read or replaced.
"""

import argparse
import json
import math
import random
from collections import Counter
from pathlib import Path


OUT = Path(__file__).resolve().parents[1] / "godot/data/island-studies"
SIZE = 181
CELL = 5
HALF = (SIZE - 1) // 2
DRY = -100.0
COS, SIN = math.cos(.49), math.sin(.49)


def smooth(t):
    t = min(1, max(0, t))
    return t * t * (3 - 2 * t)


class Field:
    """Smooth seeded lattice, with independent layers for coast, relief and moisture."""

    def __init__(self, seed):
        rng = random.Random(seed)
        self.grid = [[rng.uniform(-1, 1) for _ in range(128)] for _ in range(128)]

    def __call__(self, x, y):
        i, j = math.floor(x), math.floor(y)
        u, v = smooth(x - i), smooth(y - j)
        a, b = self.grid[j % 128], self.grid[(j + 1) % 128]
        i, k = i % 128, (i + 1) % 128
        return (1 - v) * (a[i] * (1 - u) + a[k] * u) + v * (b[i] * (1 - u) + b[k] * u)

    def detail(self, x, y):
        return (self(4*x, 4*y) + .5*self(9*x, 9*y) + .25*self(18*x, 18*y)
                + .125*self(36*x, 36*y)) / 1.875


def sea(distance, grade):
    return max(-27.0, distance * grade), DRY


def caldera(x, y, relief, moisture):
    # Collapsed southern rim, steep inner wall, long apron on the seaward side.
    angle = math.atan2(y, x)
    rim = .834 + .05*math.sin(5*angle) + .034*math.cos(9*angle)
    outer = rim - math.hypot(x, 1.08*y)
    inner = math.hypot(x-.052, 1.13*(y-.075)) - .426 - .033*math.sin(4*angle)
    breach = max(.20-y, abs(x-.078*math.sin(6*y)) - .055 - .245*y)
    shore = min(outer, inner, breach)
    # Fallen blocks left at the ends of the breach and on the western shelf.
    blocks = max(.091-math.hypot(x+.19, 1.35*(y-.758)),
                 .053-math.hypot(x-.153, .82*(y-.594)),
                 .069-math.hypot(x+.862, 1.32*(y+.182)))
    if max(shore, blocks) <= 0:
        return sea(max(shore, blocks), 107 if inner < 0 else 144)
    summit = 1 - .54*y + .235*math.sin(3*angle+.53) + .18*math.sin(8*angle) + .39*relief
    slope = min(outer * 257, inner * 495, breach * 290)
    return max(blocks*183, slope*summit*.66), DRY


def tidal_forks(x, y, relief, moisture):
    # A fan of sandbars fed by a sinuous main channel. Distances are signed,
    # so a branch starts in its parent channel and widens towards its mouth.
    x, y = x/.87, y/.87
    trunk = .105*math.sin(7*y-.6) + .075*math.cos(3*y)
    left = trunk - max(0, y+.48)*(.52 + .094*math.sin(7*y))
    right = trunk + max(0, y+.26)*(.56 + .114*math.sin(6*y+.5))
    split = left + max(0, y-.02)*(.48 + .113*math.sin(11*y))
    width = .061 + .019*y + .012*math.sin(13*y)
    inlet = min(abs(x-trunk)-width, abs(x-left)-.041-.018*y,
                abs(x-right)-.039-.019*y, abs(x-split)-.02-.01*y)
    bank = max(.72-math.hypot(x*1.21, y+.135),
               .69-math.hypot(x*.795, (y-.245)*1.18),
               .298-math.hypot((x+.565)*1.08, (y-.545)*.85))
    bank += .046*math.cos(x*19+4*y) + .027*math.sin(13*y+9*x)
    shore = min(bank, inlet)
    if shore <= 0:
        return sea(shore, 134 if inlet < 0 else 81)
    crest = 1 - .68*y + .55*relief + .15*math.sin(31*x+7*y)
    z = min(shore*93, 11+6*relief)*crest
    # Reed beds collect in damp hollows behind the downstream sand lip.
    if y > -.22:
        pool = smooth((moisture-.05)*3.7)*smooth((shore-.023)*24)*smooth((y+.22)*5)
        z = z*(1-pool) + (1.06+.34*relief)*pool
    return z, DRY


def blue_fjord(x, y, relief, moisture):
    # The glacial trough turns twice and splits partway up the valley.
    x, y = x/.925, y/.925
    axis = .152*math.sin(6*y+.54) - .116*y + .032*math.sin(14*y)
    width = .087 + .034*math.cos(8*y) + .074*max(0, y)
    trough = math.hypot(x-axis, max(0, -.506-y)) - width
    spur = math.hypot(y+.39*x+.047*math.sin(10*x)-.234,
                      max(0, x-.486, .113-x)) - .056
    margin = max(.83-math.hypot(x*.98, (y+.066)*1.035),
                 .432-math.hypot((x+.42)*1.21, (y-.263)*.78),
                 .43-math.hypot((x-.467)*1.27, (y-.187)*.755))
    margin += .039*math.sin(20*x+3*y) + .024*math.cos(16*x-7*y)
    shore = min(margin, trough, spur)
    if shore <= 0:
        return sea(shore, 295)
    ridge = 1 - abs(math.sin(8*x + 3*y + .76*math.sin(7*y) + 1.1*relief))
    peak = (56 + 27*relief + 44*ridge)*(1-.31*y)
    z = min(peak, shore*(450+156*relief))
    # A hanging basin on the western massif. The lake floor remains above sea level.
    basin = math.hypot((x+.447+.17*y+.021*math.sin(17*y))*1.63, y+.09) - .151
    if basin < .121:
        shelf = 37.0 + max(-9, basin*212)
        if basin < 0:
            return shelf, 37.0
        z = shelf + smooth(basin/.121)*(z-shelf)
    return z, DRY


STUDIES = {
    "caldera": (caldera, 33017),
    "tidal_forks": (tidal_forks, 34183),
    "blue_fjord": (blue_fjord, 35759),
}


def biome(key, z, water, moisture, slope):
    if z <= 0:
        return "sea"
    if water > z:
        return "river"
    if key == "tidal_forks":
        if moisture > .35 and z < 2.55 and z > .7:
            return "swamp"
        if z < 2.55 + .88*moisture:
            return "sand"
        if moisture > .10 and z < 5.2:
            return "swamp"
    else:
        if z < 17 and slope > .66:
            return "sea_cliff"
        if z < 4.7:
            return "sand"
        if z > (59 if key == "blue_fjord" else 42) + moisture*12 or slope > 1.10:
            return "mountain"
    return "forest" if moisture > -.08 + .25*slope else "grassland"


def build(key):
    shape, seed = STUDIES[key]
    east, south, rock, rain = [Field(seed+k) for k in range(4)]
    heights, levels, wetness = [], [], []
    # The openings face the three-quarter view used for the relief portraits.
    for row in range(-HALF, HALF+1):
        for col in range(-HALF, HALF+1):
            x, y = (COS*col-SIN*row)/HALF, (SIN*col+COS*row)/HALF
            u, v = x+.091*east.detail(x, y), y+.091*south.detail(x, y)
            moisture = rain.detail(x*1.84, y*1.84)
            z, water = shape(u, v, rock.detail(x*1.33, y*1.33), moisture)
            heights.append(round(z, 2) or 0.0)
            levels.append(water)
            wetness.append(moisture)

    kinds = []
    for j, z in enumerate(heights):
        gradient = 0
        if z > 0 and j % SIZE not in (0, SIZE-1) and j // SIZE not in (0, SIZE-1):
            gradient = math.hypot(heights[j+1]-heights[j-1],
                                  heights[j+SIZE]-heights[j-SIZE]) / (2*CELL)
        kinds.append(biome(key, z, levels[j], wetness[j], gradient))
    # Extend the water plane beneath the dry bank for consistent quad corners.
    for j, water in enumerate(levels):
        if water > heights[j]:
            for off in (-SIZE-1, -SIZE, -SIZE+1, -1, 1, SIZE-1, SIZE, SIZE+1):
                if heights[j+off] >= water:
                    levels[j+off] = water
    return {
        "biomes": kinds,
        "heightfield": {"cell_size_m": CELL, "columns": SIZE, "heights": heights,
                        "origin": {"x": -HALF*CELL, "y": -HALF*CELL}, "rows": SIZE},
        "id": "study-" + key.replace("_", "-") + "-v1",
        "seed": seed,
        "version": "cas-coastal-geography-v1",
        "water_levels": levels,
    }


def component_sizes(indices):
    """Count four-connected regions, without wrapping at the row ends."""
    remaining = set(indices)
    sizes = []
    while remaining:
        cells = [remaining.pop()]
        for j in cells:
            for q in (j-1, j+1, j-SIZE, j+SIZE):
                if q in remaining and abs(j % SIZE - q % SIZE) <= 1:
                    remaining.remove(q)
                    cells.append(q)
        sizes.append(len(cells))
    return sorted(sizes, reverse=True)


def inspect(key, record):
    heights = record["heightfield"]["heights"]
    levels = record["water_levels"]
    kinds = record["biomes"]
    counts = Counter(kinds)
    if not len(heights) == len(levels) == len(kinds) == SIZE**2:
        raise ValueError(f"{key}: inconsistent grids")
    if any(z >= 0 for j, z in enumerate(heights) if
           j % SIZE in (0, SIZE-1) or j // SIZE in (0, SIZE-1)):
        raise ValueError(f"{key}: coast cropped at edge")
    lake = [i for i, z in enumerate(heights) if levels[i] > z]
    if any(levels[j+d] != levels[j] for j in lake for d in (1, SIZE, SIZE+1)):
        raise ValueError(f"{key}: incomplete water face")
    ocean = component_sizes(i for i, z in enumerate(heights) if z <= 0)
    if ocean != [counts["sea"]]:
        raise ValueError(f"{key}: isolated seawater or missing sea tag")
    land = component_sizes(i for i, z in enumerate(heights) if z > 0)
    large = sum(n >= SIZE**2 * .01 for n in land)

    def relief_at(x, y):
        col = HALF + round(HALF * (COS*x + SIN*y))
        row = HALF + round(HALF * (-SIN*x + COS*y))
        return heights[row*SIZE+col]

    if key == "caldera":
        rim = [relief_at(x, y) for x, y in [(-.6, 0), (.6, 0), (0, -.57)]]
        if min(rim) < 10 or relief_at(0, 0) > -10 or large != 1:
            raise ValueError("Broken caldera rim or blocked lagoon")
    elif key == "tidal_forks":
        if large < 5 or min(counts["sand"], counts["swamp"]) < SIZE**2 * .02:
            raise ValueError("Missing tidal branches or intertidal banks")
    elif key == "blue_fjord":
        if large != 1 or max(relief_at(0, -.48), relief_at(.41, .099)) >= 0:
            raise ValueError("Fjord no longer reaches both arms")
        if len(lake) < 150 or component_sizes(lake) != [len(lake)] or min(
                heights[i+d] for i in lake for d in (1, -1, SIZE, -SIZE)) <= 0:
            raise ValueError("Hanging lake missing, split or open to the sea")
    print(key, f"elevation {min(heights)}..{max(heights)} m, {large} major islands", dict(counts))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="verify without writing")
    args = parser.parse_args()
    records = {key: build(key) for key in STUDIES}
    for key, record in records.items():
        inspect(key, record)
    for key, record in records.items():
        path = OUT / f"{key}.json"
        data = (json.dumps(record, separators=(",", ":"), allow_nan=False) + "\n").encode()
        if args.check:
            if not path.exists() or path.read_bytes() != data:
                raise SystemExit(f"Out of date: {path}")
        else:
            OUT.mkdir(exist_ok=True, parents=True)
            path.write_bytes(data)


if __name__ == "__main__":
    main()
