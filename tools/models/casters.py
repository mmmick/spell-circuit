"""The six player classes. Hats, horns and shoulders carry the silhouette seen from above."""
from kit import R, T
from rig import ELBOW, FIST, SHOULDER, WRIST, side


def arms(k, color, cuff, hand, width=(0.1, 0.09, 0.14)):
    """Sleeves that widen to the wrist, and oversized hands."""
    for s, end in ((1, "_l"), (-1, "_r")):
        bones = ["arm" + end, "fore" + end, "fore" + end, "fore" + end]
        cuff_at = tuple(e + (w - e) * 0.72 for e, w in zip(ELBOW, WRIST))
        k.tube([side(p, s) for p in (SHOULDER, ELBOW, cuff_at, WRIST)],
               [width[0], width[1], (width[1] + width[2] * 2) / 3, width[2]],
               [color, color, cuff], n=6, bones=bones, caps=(None, color.rstrip("-") + "--"))
        with k.at(bone="hand" + end):
            k.ball(side(FIST, s), 0.095, hand, n=5, cuts=2)


def legs(k, color, boot, width=0.09):
    for s, end in ((1, "_l"), (-1, "_r")):
        with k.at(T(0.13 * s), bone="leg" + end):
            k.loft([(0.18, width), (0.52, width * 1.1)], color, n=5)
            k.loft([(0, 0.1, 0.16, 0, -0.05), (0.1, 0.1, 0.14, 0, -0.03), (0.28, 0.12)], boot, n=6)


def torso(k, color, wide=0.25, deep=0.17, waist=0.18):
    with k.at(bone="chest"):
        k.loft([(0.6, waist, waist * 0.85), (0.86, wide * 0.92, deep), (1.02, wide, deep), (1.1, 0.1, 0.1)], color, n=8)


def belt(k, color, r, z=0.62, tall=0.07):
    with k.at(bone="hips"):
        k.loft([(z, r, r * 0.88), (z + tall, r * 0.96, r * 0.84)], color, n=8)


def head(k, color, r=0.215, eyes=None, z=1.24):
    with k.at(bone="head"):
        k.ball((0, 0, z), r, color, n=8)
        if eyes:
            for s in (1, -1):
                k.box((0.085 * s, -r * 0.93, z + 0.01), (0.075, 0.06, 0.075), eyes)


def cape(k, color, top, bottom, low=0.12, jag=0.1, lining=None):
    """Slab hanging from the shoulders. Sways with the "back" bone."""
    with k.at(T(0, 0.17, 1.04) @ R(x=9), bone="back"):
        h = low - 1.04
        k.plate([(-top, 0), (-bottom, h), (-bottom * 0.6, h + jag), (-bottom * 0.3, h), (0, h + jag), (bottom * 0.3, h),
                 (bottom * 0.6, h + jag), (bottom, h), (top, 0)], 0.06, color, lining)


def sorceress(k):
    front = lambda main, panel: lambda seg, i: ("silver" if seg == 0 else panel if i in (0, 1, 9) else main)
    with k.at(bone="hips"):
        k.loft([(0.0, 0.46, 0.42), (0.09, 0.42, 0.38), (0.34, 0.29, 0.26), (0.64, 0.17, 0.15)], front("blue", "blue-"), n=10)
    belt(k, "gold+", 0.19)
    torso(k, "blue", 0.23, 0.16, 0.16)
    arms(k, "blue", "silver", "skin+", (0.09, 0.09, 0.17))
    with k.at(bone="chest"):
        k.loft([(0.94, 0.33, 0.24), (1.02, 0.29, 0.21), (1.12, 0.11)], ["silver-", "blue"], n=10)
        k.gem((0, -0.21, 0.98), 0.07, 0.09, "ICE+")
    head(k, "skin+", 0.2, "ink")
    with k.at(bone="head"):
        k.loft([(0.68, 0.0, 0, 0, 0.27), (0.85, 0.2, 0.08, 0, 0.23), (1.15, 0.25, 0.14, 0, 0.12), (1.4, 0.22, 0.2, 0, 0.03)], "plum+", n=8)
        for s in (1, -1):
            k.tube([(0.19 * s, -0.08, 1.38), (0.25 * s, -0.1, 1.14), (0.25 * s, -0.17, 0.84)], [0.075, 0.07, 0], "plum+", n=4)
    # Tilted back so that the face shows under the brim.
    with k.at(T(0, 0.03, 1.36) @ R(x=-17), bone="hat"):
        k.loft([(-0.02, 0.5, 0.5), (0.03, 0.54, 0.54), (0.07, 0.24, 0.24)], ["blue+", "blue-"], n=12)
        k.loft([(0.05, 0.27), (0.15, 0.24)], "gold", n=8)
        k.loft([(0.14, 0.235), (0.36, 0.15, None, 0, 0.02), (0.53, 0.1, None, 0.03, 0.1), (0.6, 0.06, None, 0.09, 0.22),
                (0.55, 0, 0, 0.15, 0.36)], ["blue", "blue", "blue+", "blue+"], n=8)
        k.gem((0, -0.27, 0.12), 0.09, 0.12, "ICE+")


def warlock(k):
    with k.at(bone="hips"):
        k.loft([(0.0, 0.42, 0.38), (0.32, 0.33, 0.29), (0.66, 0.21, 0.18)],
               lambda seg, i: "AMBER" if i == 0 and seg == 1 else "ink+" if i in (1, 0, 9) else "plum-", n=10, jag=0.13)
    belt(k, "bone-", 0.23)
    torso(k, "plum", 0.28, 0.19, 0.2)
    cape(k, "ink", 0.3, 0.46, 0.05, 0.16, "plum")
    arms(k, "plum", "ink+", "bone", (0.1, 0.1, 0.15))
    with k.at(bone="chest"):
        k.gem((0, -0.22, 0.88), 0.1, 0.14, "AMBER")
        for s in (1, -1):
            with k.at(T(0.31 * s, 0, 1.0) @ R(y=22 * s)):
                k.loft([(-0.06, 0.22, 0.24), (0.06, 0.2, 0.21), (0.15, 0.08, 0.08)], ["bone-", "plum-"], n=7)
                k.gem((0.12 * s, 0, 0.08), 0.06, 0.24, "bone+", low=0.02)
    with k.at(bone="head"):
        k.ball((0, -0.03, 1.24), 0.18, "ink--", n=6)
        k.loft([(1.02, 0.24, 0.22, 0, 0.03), (1.26, 0.27, 0.23, 0, 0.04), (1.46, 0.2, 0.18, 0, 0.05), (1.56, 0.0, 0, 0, 0.16)],
               lambda seg, i: "ink--" if i in (0, 1, 7) and seg == 0 else "plum", n=8)
        for s in (1, -1):
            k.box((0.09 * s, -0.215, 1.27), (0.1, 0.08, 0.08), "AMBER+")
            k.tube([(0.16 * s, 0.03, 1.4), (0.36 * s, 0.05, 1.46), (0.5 * s, -0.04, 1.6), (0.48 * s, -0.17, 1.8), (0.36 * s, -0.28, 1.9)],
                   [0.095, 0.085, 0.07, 0.045, 0], ["bone-", "bone", "bone", "bone+"], n=5)


def druid(k):
    legs(k, "leather", "leather-", 0.1)
    with k.at(bone="hips"):
        k.loft([(0.1, 0.44, 0.4), (0.42, 0.33, 0.29), (0.68, 0.24, 0.2)], "green-", n=12, jag=0.14)
        k.loft([(0.3, 0.42, 0.37), (0.66, 0.25, 0.21)], "green", n=10, jag=0.12)
    belt(k, "leather+", 0.27)
    torso(k, "leather", 0.27, 0.2, 0.23)
    cape(k, "green", 0.3, 0.42, 0.18, 0.13, "green+")
    arms(k, "green", "leather+", "skin", (0.1, 0.1, 0.12))
    with k.at(bone="chest"):
        k.loft([(0.8, 0.45, 0.36, 0, 0.02), (0.97, 0.42, 0.32, 0, 0.03), (1.14, 0.2, 0.18, 0, 0.03)], ["leather", "leather+"], n=14, jag=0.1)
    head(k, "skin", 0.2, "ink")
    with k.at(bone="head"):
        k.loft([(0.8, 0, 0, 0, -0.42), (0.98, 0.15, 0.09, 0, -0.32), (1.18, 0.19, 0.12, 0, -0.13)], "bone+", n=6)
        k.loft([(1.04, 0.23, 0.18, 0, 0.09), (1.3, 0.27, 0.21, 0, 0.06), (1.47, 0.18, 0.17, 0, 0.03), (1.54, 0, 0, 0, 0.1)], "green", n=8)
        k.gem((0, -0.2, 1.4), 0.07, 0.09, "LIME+")
        for s in (1, -1):
            k.tube([(0.12 * s, 0.02, 1.42), (0.3 * s, 0.06, 1.55), (0.44 * s, 0.04, 1.76), (0.42 * s, 0.0, 1.98)], [0.06, 0.055, 0.045, 0], "tan+", n=4)
            k.tube([(0.3 * s, 0.06, 1.55), (0.48 * s, -0.02, 1.58), (0.62 * s, -0.08, 1.7)], [0.05, 0.045, 0], "tan+", n=4)
            k.tube([(0.42 * s, 0.05, 1.72), (0.58 * s, 0.08, 1.84), (0.66 * s, 0.08, 1.97)], [0.045, 0.04, 0], "tan+", n=4)
            k.tube([(0.2 * s, 0.04, 1.48), (0.2 * s, -0.06, 1.66), (0.16 * s, -0.1, 1.78)], [0.045, 0.035, 0], "tan+", n=4)


def archer(k):
    legs(k, "ink+", "leather+", 0.095)
    with k.at(bone="hips"):
        k.loft([(0.3, 0.29, 0.24), (0.64, 0.18, 0.15)], lambda seg, i: "leather" if i in (0, 4) else "tan-", n=8)
    belt(k, "leather+", 0.2)
    torso(k, "tan", 0.24, 0.16, 0.17)
    arms(k, "tan-", "leather+", "leather", (0.085, 0.075, 0.095))
    with k.at(bone="chest"):
        # Shoulder cape on one side only, quiver on the other.
        with k.at(T(0.17, 0.02, 0.98) @ R(y=14)):
            k.loft([(-0.24, 0.3, 0.29), (0.02, 0.22, 0.22), (0.12, 0.07, 0.08)], ["plum", "plum+"], n=8, jag=0.07)
        k.loft([(1.02, 0.18, 0.16), (1.14, 0.14, 0.14)], "plum+", n=8)
        with k.at(T(-0.1, 0.25, 0.86) @ R(x=-8, y=-24)):
            k.loft([(-0.3, 0.09), (0.26, 0.13)], ["leather"], n=6, caps=(None, "ink--"))
            k.loft([(0.2, 0.145), (0.28, 0.15)], "gold", n=6, caps=(None, "ink--"))
            for x, y in ((-0.06, 0.03), (0.06, 0.05), (0.0, -0.06)):
                k.box((x, y, 0.36), (0.035, 0.035, 0.26), "bone")
                k.gem((x, y, 0.5), 0.075, 0.14, "PINK+", low=0.1)
    with k.at(bone="back"):
        k.tube([(0.03, 0.17, 1.08), (0.1, 0.32, 0.96), (0.16, 0.42, 0.76), (0.14, 0.5, 0.56)], [0.08, 0.1, 0.1, 0.11], "plum+", n=4, flat=0.4)
    head(k, "skin+", 0.2, "ink")
    with k.at(bone="head"):
        k.loft([(1.06, 0.19, 0.12, 0, 0.09), (1.4, 0.22, 0.17, 0, 0.05)], "orange-", n=7)
    # Long pointed cap: narrow and arrow-shaped from above.
    with k.at(T(0, 0.0, 1.36) @ R(x=-10), bone="hat"):
        k.solid([(0, -0.52, 0.0), (0.27, -0.02, 0.1), (0.17, 0.32, 0.13), (-0.17, 0.32, 0.13), (-0.27, -0.02, 0.1),
                 (0, -0.42, -0.03), (0.2, -0.02, -0.03), (0.13, 0.26, 0.0), (-0.13, 0.26, 0.0), (-0.2, -0.02, -0.03)],
                [[0, 1, 2, 3, 4], [9, 8, 7, 6, 5]] + [[b, a, a + 5, b + 5] for a, b in ((0, 1), (1, 2), (2, 3), (3, 4), (4, 0))],
                ["tan+", "leather", *["gold+"] * 5])
        k.loft([(0.05, 0.2, 0.24), (0.13, 0.19, 0.23)], "leather", n=8)
        k.loft([(0.12, 0.19, 0.23), (0.27, 0.12, 0.18, 0, 0.03), (0.33, 0.0, 0, 0, 0.14)], "tan-", n=8)
        with k.at(T(0.16, 0.05, 0.12) @ R(z=-42) @ R(x=-62)):
            k.plate([(0, 0), (-0.12, 0.16), (-0.14, 0.42), (0.04, 0.72), (0.12, 0.42), (0.09, 0.14)], 0.06, "silver")


def alchemist(k):
    legs(k, "ink+", "leather", 0.11)
    with k.at(bone="hips"):
        k.loft([(0.18, 0.41, 0.37), (0.45, 0.33, 0.3), (0.68, 0.27, 0.23)],
               lambda seg, i: "leather+" if i in (0, 1, 9) else "orange", n=10)
        for x, glow in ((0.2, "ICE+"), (-0.2, "VIOLET+")):
            k.gem((x, -0.3, 0.55), 0.085, 0.1, glow, n=5)
    belt(k, "ink+", 0.29)
    torso(k, lambda seg, i: "leather+" if i in (0, 1, 7) and seg < 1 else "orange", 0.3, 0.21, 0.26)
    arms(k, "orange", "leather", "leather+", (0.12, 0.11, 0.14))
    with k.at(bone="chest"):
        k.loft([(1.0, 0.33, 0.25), (1.12, 0.17, 0.17)], "orange-", n=8)
        # Glass tank of brew on the back.
        with k.at(T(0, 0.36, 0.95) @ R(x=-6)):
            k.loft([(-0.32, 0.17), (-0.2, 0.21)], "steel-", n=8)
            k.loft([(-0.2, 0.19), (0.2, 0.19)], "LIME", n=8)
            k.loft([(0.2, 0.22), (0.29, 0.2), (0.36, 0.08)], ["steel", "steel+"], n=8)
            for s in (1, -1):
                k.box((0.2 * s, 0, 0), (0.06, 0.09, 0.42), "steel")
        k.tube([(0.14, 0.36, 1.24), (0.3, 0.3, 1.36), (0.34, 0.1, 1.2), (0.3, 0.0, 1.02)], [0.05, 0.05, 0.05, 0.05], "gold", n=4)
    head(k, "leather", 0.21)
    with k.at(bone="head"):
        k.tube([(0, -0.12, 1.24), (0, -0.4, 1.22), (0, -0.7, 1.0)], [0.15, 0.1, 0], "bone+", n=6)
        for s in (1, -1):
            with k.at(T(0.12 * s, -0.17, 1.33) @ R(x=50, z=14 * s)):
                k.loft([(0, 0.105), (0.08, 0.1)], "gold-", n=6, caps=(None, "AMBER+"))
    with k.at(T(0, 0.1, 1.42) @ R(x=-20), bone="hat"):
        k.loft([(-0.02, 0.33, 0.31), (0.04, 0.34, 0.32)], "ink+", n=10)
        k.loft([(0.04, 0.2), (0.12, 0.2), (0.34, 0.25)], ["orange+", "ink+"], n=8)


def chronomancer(k):
    with k.at(bone="hips"):
        k.loft([(0.0, 0.36, 0.33), (0.08, 0.34, 0.31), (0.36, 0.26, 0.23), (0.68, 0.18, 0.15)],
               lambda seg, i: "gold" if seg == 0 else "bone+" if i == 0 else "teal", n=9)
    belt(k, "gold", 0.2)
    torso(k, lambda seg, i: "bone+" if i in (0, 7) and seg < 2 else "teal", 0.25, 0.17, 0.17)
    arms(k, "teal", "gold", "bone+", (0.09, 0.09, 0.16))
    with k.at(bone="chest"):
        for s in (1, -1):
            with k.at(T(0.3 * s, 0, 1.02) @ R(y=-14 * s)):
                k.loft([(-0.05, 0.17, 0.2), (0.05, 0.19, 0.22), (0.09, 0.06, 0.08)], ["gold", "teal"], n=6)
        # Hourglass on the chest.
        k.loft([(0.76, 0.08, 0.07, 0, -0.2), (0.86, 0.02, 0.02, 0, -0.21), (0.96, 0.08, 0.07, 0, -0.2)], "ICE+", n=5, caps=("gold", "gold"))
    with k.at(bone="head"):
        k.ball((0, 0, 1.24), 0.22, lambda seg, i: "gold+" if i in (0, 7) and seg in (1, 2) else "teal", n=8)
        k.loft([(1.4, 0.13), (1.52, 0.09), (1.62, 0)], "teal", n=6)
        for s in (1, -1):
            k.box((0.08 * s, -0.2, 1.26), (0.075, 0.07, 0.075), "ICE+")
    # Clock halo leaning back to face the camera.
    with k.at(T(0, 0.24, 1.42) @ R(x=-38), bone="hat"):
        k.hoop(0.4, 0.5, 0.07, "gold", n=16)
        for i in range(8):
            with k.at(R(y=45 * i)):
                k.box((0, 0, 0.53), (0.09, 0.09, 0.14), "ICE" if i % 2 == 0 else "gold")
        for turn, long in ((40, 0.36), (-65, 0.27)):
            with k.at(R(y=turn)):
                k.plate([(-0.05, 0.0), (-0.035, long * 0.8), (0, long), (0.035, long * 0.8), (0.05, 0.0)], 0.05, "ICE+")


MODELS = {f.__name__: f for f in (sorceress, warlock, druid, archer, alchemist, chronomancer)}
