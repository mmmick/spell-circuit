"""Room furniture. Never uses RED."""
import math

from kit import R, T

SIDES = (1, -1)


def pillar(k):
    k.box((0, 0, 0.14), (1.2, 1.2, 0.28), "stone-")
    k.box((0, 0, 0.38), (1.02, 1.02, 0.2), "stone", 0.86)
    k.loft([(0.46, 0.32), (2.7, 0.3)], "stone-", n=8)
    for x in SIDES:
        for y in SIDES:
            k.loft([(0.46, 0.14, 0.14, 0.27 * x, 0.27 * y), (2.7, 0.13, 0.13, 0.27 * x, 0.27 * y)], "stone", n=6)
    k.loft([(1.5, 0.47), (1.62, 0.47)], "bronze", n=8)
    k.box((0, 0, 2.78), (1.0, 1.0, 0.2), "stone", 1.12)
    k.box((0, 0, 2.98), (1.24, 1.24, 0.2), "stone", 0.92)


def brazier(k):
    for i in range(3):
        with k.at(R(z=60 + 120 * i)):
            k.tube([(0, -0.42, 0), (0, -0.2, 0.42), (0, -0.36, 0.86)], [0.06, 0.055, 0.05], "steel-", n=4)
    k.loft([(0.36, 0.16), (0.42, 0.16)], "steel-", n=6)
    k.loft([(0.55, 0.12), (0.68, 0.34), (0.86, 0.44), (0.93, 0.44)], ["steel-", "steel", "bronze+"], n=10, caps=(None, "AMBER--"))
    for i in range(5):
        with k.at(R(z=72 * i)):
            k.gem((0, -0.43, 0.92), 0.06, 0.22, "steel", low=0.05)
    k.gem((0, 0.05, 0.98), 0.24, 0.95, "AMBER+", n=6, low=0.1)
    k.gem((0.17, -0.1, 0.98), 0.15, 0.5, "AMBER", n=5, low=0.1)
    k.gem((-0.16, 0.06, 0.98), 0.16, 0.62, "AMBER", n=5, low=0.1)
    k.gem((-0.04, -0.2, 0.96), 0.13, 0.34, "AMBER", n=5, low=0.1)


def bell(k):
    for s in SIDES:
        k.box((0.82 * s, 0, 0.07), (0.24, 0.9, 0.14), "leather-")
        for y in SIDES:
            k.tube([(0.82 * s, 0.36 * y, 0.1), (0.78 * s, 0, 1.85)], [0.085, 0.085], "leather", n=4)
    k.box((0, 0, 1.92), (2.0, 0.26, 0.24), "leather+")
    for s in SIDES:
        k.box((0.8 * s, 0, 1.92), (0.12, 0.33, 0.31), "steel-")
    k.box((0, 0, 1.72), (0.13, 0.13, 0.26), "steel")
    k.loft([(0.62, 0.55), (0.72, 0.56), (0.82, 0.49), (1.1, 0.38), (1.42, 0.33), (1.56, 0.24), (1.62, 0.1)],
           ["gold", "gold-", "bronze+", "bronze+", "gold-", "bronze+"], n=12, caps=("ink--", None))
    k.ball((0, 0, 0.58), 0.12, "steel", n=6)


def rubble(k):
    stones = [((0, 0.1, 0.24), (0.6, 0.5, 0.42), (5, 7, 20)), ((0.42, -0.12, 0.13), (0.4, 0.44, 0.28), (-3, 4, 50)),
              ((-0.42, -0.08, 0.14), (0.42, 0.36, 0.3), (3, -4, -24)), ((0.06, -0.42, 0.1), (0.34, 0.26, 0.2), (0, 6, 12)),
              ((0.1, 0.12, 0.55), (0.38, 0.36, 0.24), (14, -12, 48)), ((-0.3, 0.42, 0.1), (0.32, 0.3, 0.22), (0, 4, 30)),
              ((0.62, 0.32, 0.07), (0.2, 0.2, 0.15), (0, 0, 15)), ((-0.68, -0.36, 0.06), (0.18, 0.18, 0.13), (0, 0, 40))]
    for i, (at, size, turn) in enumerate(stones):
        with k.at(T(*at) @ R(*turn)):
            k.box((0, 0, 0), size, ("stone", "stone+", "stone-")[i % 3], 0.78)
    with k.at(T(-0.08, -0.2, 0.42) @ R(x=70, z=30)):
        k.loft([(-0.3, 0.13), (0.3, 0.13)], "stone+", n=7)


def coffin(k):
    shape = [(-0.26, -1.0), (0.26, -1.0), (0.46, 0.45), (0.28, 1.0), (-0.28, 1.0), (-0.46, 0.45)]
    grow = lambda f: [(x * f, z * (1 + (f - 1) * 0.5)) for x, z in shape]
    # Lying down: the plate's Z runs along the coffin, its head at the back.
    lay = R(x=-90)
    with k.at(T(0, 0, 0.06) @ lay):
        k.plate(grow(1.16), 0.12, "stone+")
    with k.at(T(0, 0, 0.27) @ lay):
        k.plate(shape, 0.36, "leather-")
    with k.at(T(0.08, 0, 0.51) @ R(z=6)):
        with k.at(lay):
            k.plate(grow(1.12), 0.14, "leather+", "bronze+")
        k.box((0, 0.25, 0.1), (0.11, 1.0, 0.08), "gold+")
        k.box((0, 0.42, 0.1), (0.5, 0.12, 0.08), "gold+")


def banner(k):
    k.loft([(0, 0.32), (0.1, 0.28), (0.16, 0.1)], "steel-", n=8)
    k.loft([(0.12, 0.05), (2.55, 0.05)], "steel", n=5)
    k.gem((0, 0, 2.68), 0.12, 0.24, "gold+")
    k.tube([(-0.62, -0.06, 2.4), (0.62, -0.06, 2.4)], [0.055, 0.055], "gold", n=5)
    for s in SIDES:
        k.gem((0.64 * s, -0.06, 2.4), 0.1, 0.12, "gold+")
    with k.at(T(0, -0.1, 2.38) @ R(x=-7)):
        k.plate([(-0.54, 0), (-0.5, -1.75), (-0.25, -1.45), (0, -1.85), (0.25, -1.45), (0.5, -1.75), (0.54, 0)], 0.06, "plum", "gold")
        k.plate([(-0.36, -0.12), (-0.33, -1.25), (0, -1.5), (0.33, -1.25), (0.36, -0.12)], 0.1, "plum-")
        with k.at(T(0, -0.05, -0.66)):
            k.hoop(0.16, 0.25, 0.08, "gold+", n=8)
            k.gem((0, 0, 0), 0.09, 0.36, "gold+", low=0.5)


def prism(k):
    k.loft([(0, 0.46), (0.1, 0.4), (0.14, 0.2)], ["stone", "gold"], n=6)
    facets = ("PINK", "PINK+", "PINK--")
    k.loft([(0.16, 0), (0.55, 0.3), (1.15, 0.34), (1.75, 0)], lambda seg, i: facets[(i + seg) % 3], n=6)
    for i, z in enumerate((0.55, 0.75, 0.62)):
        with k.at(R(z=120 * i + 40) @ T(0, -0.56, z) @ R(x=-10)):
            k.gem((0, 0, 0), 0.11, 0.28, "PINK+", n=4)


def chest(k):
    k.box((0, 0, 0.05), (1.06, 0.7, 0.1), "leather-")
    k.box((0, 0, 0.27), (1.0, 0.64, 0.38), "leather")
    side = lambda r, h: [(-r, 0), (r, 0), (r, h * 0.45), (r * 0.62, h * 0.88), (0, h), (-r * 0.62, h * 0.88), (-r, h * 0.45)]
    with k.at(T(0, 0, 0.46) @ R(z=90)):
        k.plate(side(0.33, 0.34), 1.02, "leather-", "leather+")
    # Bands over lid and body.
    for x in (-0.47, 0, 0.47):
        w = 0.14 if x else 0.12
        with k.at(T(x, 0, 0.46) @ R(z=90)):
            k.plate(side(0.37, 0.38), w, "gold-", "gold")
        k.box((x, 0, 0.23), (w, 0.72, 0.46), "gold")
    k.box((0, 0, 0.47), (1.1, 0.74, 0.08), "gold")
    k.box((0, -0.38, 0.45), (0.26, 0.1, 0.26), "gold++")
    k.box((0, -0.43, 0.42), (0.08, 0.04, 0.12), "ink--")


def fountain(k):
    k.loft([(0, 0.86), (0.1, 0.86)], "bone-", n=8)
    with k.at(T(0, 0, 0.29) @ R(z=22.5) @ R(x=90)):
        k.hoop(0.6, 0.82, 0.42, lambda i: "bone" if i % 2 else "bone+", n=8)
    k.loft([(0.1, 0.66), (0.36, 0.66)], "teal", n=8)
    # Rings on the water.
    with k.at(T(0, 0, 0.36) @ R(x=90)):
        k.hoop(0.38, 0.46, 0.04, "green+", n=8)
    k.loft([(0.3, 0.2), (0.44, 0.12), (0.8, 0.11), (0.92, 0.36), (1.0, 0.38)], ["bone-", "bone", "bone-", "bone"], n=8)
    k.loft([(0.98, 0.29), (1.03, 0.29)], "teal", n=8)
    k.gem((0, 0, 1.06), 0.12, 0.36, "green+", n=6, low=0.05)
    for i in range(4):
        with k.at(R(z=45 + 90 * i)):
            k.tube([(0, -0.34, 1.02), (0, -0.44, 0.86), (0, -0.48, 0.36)], [0.05, 0.06, 0.07], "teal+", n=4)


def stairs(k):
    """The floor cannot be cut, so a kerb hides steps that sink and darken towards a black shaft."""
    n, inner, outer = 12, 0.2, 1.0
    k.loft([(0, 1.0), (0.02, 1.0)], "ink--", n=n)
    tones = ("stone", "stone", "stone-", "stone-", "ink", "ink", "ink-", "ink-", "ink--", "ink--")
    for i, tone in enumerate(tones):
        a, b = (math.radians(d) for d in (30 * i, 30 * i + 30))
        z = 0.4 - i * 0.04
        ring = [(r * math.sin(t), -r * math.cos(t)) for r, t in ((inner, a), (outer, a), (outer, b), (inner, b))]
        k.solid([(x, y, 0) for x, y in ring] + [(x, y, z) for x, y in ring],
                [[3, 2, 1, 0], [4, 5, 6, 7]] + [[q, (q + 1) % 4, (q + 1) % 4 + 4, q + 4] for q in range(4)], [tone] * 6)
        # Worn, lighter edge where the step drops to the next one.
        c = b - 0.09
        edge = [(r * math.sin(t), -r * math.cos(t), z + 0.008) for r, t in ((inner, b), (outer, c), (outer, b))]
        k.solid(edge, [[0, 1, 2]], [("stone++", "stone+", "stone", "stone-")[i // 3]])
    with k.at(T(0, 0, 0.25) @ R(x=90)):
        k.hoop(0.98, 1.2, 0.5, lambda i: "stone+" if i % 2 else "stone++", n=n)
    for i in range(4):
        with k.at(R(z=45 + 90 * i)):
            k.box((0, -1.08, 0.29), (0.26, 0.22, 0.58), "stone", 0.9)
            k.gem((0, -1.08, 0.58), 0.09, 0.12, "ICE", low=0.02)


def pointed_arch(half, spring, top, steps=5):
    """Points of a pointed arch in X/Z, from the right springing over the apex to the left one."""
    rise = top - spring
    c = (rise * rise - half * half) / (2 * half)
    end = math.atan2(rise, c)
    right = [(-c + (half + c) * math.cos(end * i / steps), spring + (half + c) * math.sin(end * i / steps)) for i in range(steps + 1)]
    return right + [(-x, z) for x, z in right[-2::-1]]


def gate(k):
    """Opening 2.6 wide and 2.4 high."""
    inner, outer = pointed_arch(1.3, 0.45, 2.4), pointed_arch(1.74, 0.45, 2.95)
    for i in range(len(inner) - 1):
        quad = [inner[i], outer[i], outer[i + 1], inner[i + 1]]
        k.plate(quad, 0.44 if i % 2 else 0.38, "stone+" if i % 2 else "stone")
    for s in SIDES:
        k.box((1.51 * s, 0, 0.3), (0.42, 0.42, 0.4), "stone")
        k.box((1.56 * s, 0, 0.1), (0.52, 0.5, 0.2), "stone-", 0.92)
        k.box((1.55 * s, 0, 0.47), (0.5, 0.5, 0.12), "stone+")
        # Buttress with a pinnacle.
        k.box((1.86 * s, 0, 0.85), (0.3, 0.46, 1.7), "stone-")
        k.box((1.86 * s, 0, 1.74), (0.38, 0.5, 0.12), "stone+")
        k.gem((1.86 * s, 0, 1.8), 0.17, 0.62, "stone+", low=0.02)
    k.plate([(0, 2.42), (0.2, 2.31), (0.36, 2.66), (0, 3.08), (-0.36, 2.66), (-0.2, 2.31)], 0.5, "bronze+")
    k.gem((0, 0, 3.02), 0.13, 0.4, "gold", low=0.02)


def portcullis(k):
    """Sits in the gate's opening, just clear of the stone."""
    arch = pointed_arch(1.28, 0.45, 2.38)

    def height(x):
        for (x0, z0), (x1, z1) in zip(arch, arch[1:]):
            if x1 <= x <= x0:
                return z0 + (z1 - z0) * (x0 - x) / (x0 - x1)

    bars = [-1.14, -0.76, -0.38, 0, 0.38, 0.76, 1.14]
    for x in bars:
        top = min(height(x - 0.05), height(x + 0.05))
        k.box((x, 0, (top + 0.2) / 2), (0.1, 0.1, top - 0.2), "steel")
        k.gem((x, 0, 0.22), 0.1, 0.05, "steel+", low=0.22)
    for z in (0.5, 1.0, 1.5, 2.0):
        half = 1.26 if z <= 0.45 else next(x0 + (x1 - x0) * (z - z0) / (z1 - z0) for (x0, z0), (x1, z1) in zip(arch, arch[1:]) if z0 <= z <= z1) - 0.03
        k.box((0, 0, z), (2 * half, 0.15, 0.1), "steel-")
        for x in bars:
            if z < 1.8 and abs(x) < half - 0.08:
                k.gem((x, -0.07, z), 0.07, 0.07, "steel+")


def anvil(k):
    k.loft([(0, 0.32), (0.3, 0.28)], ["leather"], n=8, caps=(None, "tan-"))
    k.loft([(0.12, 0.33), (0.18, 0.325)], "bronze+", n=8)
    k.box((0, 0, 0.36), (0.42, 0.34, 0.12), "steel-", 0.75)
    k.box((0, 0, 0.47), (0.22, 0.2, 0.14), "steel-")
    k.box((0.06, 0, 0.6), (0.56, 0.28, 0.16), "steel")
    k.tube([(-0.2, 0, 0.61), (-0.34, 0, 0.62), (-0.5, 0, 0.66)], [0.12, 0.09, 0], "steel", n=6)
    # Hammer resting on the face.
    with k.at(T(0.12, -0.02, 0.73) @ R(z=28)):
        k.box((0, 0, 0), (0.12, 0.24, 0.12), "bronze++")
        k.tube([(0.04, 0, 0), (0.35, 0, 0)], [0.035, 0.035], "leather++", n=4)


def bookpile(k):
    def book(at, turn, w, d, h, cover):
        with k.at(T(*at) @ R(z=turn)):
            for z in (0.02, h - 0.02):
                k.box((0, 0, z), (w, d, 0.04), cover)
            k.box((0.02, 0, h / 2), (w - 0.08, d - 0.06, h - 0.08), "bone+")
            k.box((-w / 2 + 0.02, 0, h / 2), (0.05, d, h), cover)

    book((-0.12, 0.06, 0), 8, 0.6, 0.46, 0.17, "plum")
    book((-0.1, 0.05, 0.17), -14, 0.54, 0.42, 0.14, "teal-")
    book((-0.13, 0.07, 0.31), 16, 0.46, 0.36, 0.13, "leather+")
    book((0.24, -0.2, 0), -36, 0.42, 0.32, 0.12, "blue")
    # Open book on top.
    with k.at(T(-0.12, 0.05, 0.47) @ R(z=-8)):
        for s in SIDES:
            with k.at(R(y=-16 * s)):
                k.box((0.16 * s, 0, 0.02), (0.32, 0.4, 0.04), "gold-")
                k.box((0.15 * s, 0, 0.06), (0.27, 0.34, 0.05), "bone+")
    k.loft([(0.12, 0.06, 0.06, 0.3, -0.2), (0.3, 0.05, 0.05, 0.3, -0.2)], "bone+", n=5)
    k.gem((0.3, -0.2, 0.34), 0.05, 0.14, "AMBER+")


MODELS = {f.__name__: f for f in (pillar, brazier, bell, rubble, coffin, banner, prism,
                                chest, fountain, stairs, gate, portcullis, anvil, bookpile)}
