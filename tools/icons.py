"""python tools/icons.py   Writes every icon in game/assets/icons as a 64x64 SVG.

Shapes are fans of flat glass panes, lit from the top left, inside dark leading.
Only polygons, circles, ellipses and lines are used, which ThorVG draws exactly."""
import math
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game/assets/icons"
DATA = (ROOT / "game/data.gd").read_text(encoding="utf-8")
LEAD = "#140d1f"
BONE, GOLD = (.96, .9, .74), (.95, .72, .28)
WHITE = (1, 1, 1)


def block(name):
    return re.search(rf"const {name}\b.*?\n\]", DATA, re.S)[0]


def ids(name):
    return re.findall(r'\{"id": "(\w+)"', block(name))


def colors(text):
    return [tuple(float(v) for v in m) for m in re.findall(r"Color\(([\d.]+), ([\d.]+), ([\d.]+)\)", text)]


EL = colors(block("COLORS"))
EL_IDS = re.search(r"enum El \{ (.*?) \}", DATA)[1].split(", ")
SKILL_EL = {i: EL_IDS.index(e) for i, e in re.findall(r'"id": "(\w+)".*?"el": El\.(\w+)', block("SKILLS"))}
CLASS_COLOR = dict(zip(ids("CLASSES"), colors(block("CLASSES"))))


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def css(c):
    if isinstance(c, str):
        return c
    r, g, b = c
    if r > .75 and g < .4 and b < .4:
        sys.exit(f"{c} is too close to the enemy red")
    return "#%02x%02x%02x" % tuple(round(max(0, min(1, v)) * 255) for v in c)


def light(c):
    return mix(c, WHITE, .62)


def dark(c):
    return mix(c, (.1, .04, .2), .55)


def polar(cx, cy, r, deg):
    return cx + r * math.cos(math.radians(deg)), cy + r * math.sin(math.radians(deg))


def ring(cx, cy, r, n, start=-90, ry=None):
    return [(cx + r * math.cos(a), cy + (ry or r) * math.sin(a)) for a in (math.radians(start + 360 * i / n) for i in range(n))]


def star(cx, cy, r, inner, n, start=-90):
    return [polar(cx, cy, (r, inner)[i % 2], start + 180 * i / n) for i in range(2 * n)]


def move(pts, cx=0, cy=0, s=1.0, deg=0.0, sx=1):
    c, d = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return [(cx + s * (sx * x * c - y * d), cy + s * (sx * x * d + y * c)) for x, y in pts]


class Icon:
    def __init__(self):
        self.out = []

    def poly(self, pts, fill, edge=3.0, stroke=LEAD, close=True):
        d = "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in pts) + ("Z" if close else "")
        pen = f' stroke="{css(stroke)}" stroke-width="{edge}" stroke-linejoin="round" stroke-linecap="round"' if edge else ""
        self.out.append(f'<path d="{d}" fill="{css(fill) if fill else "none"}"{pen}/>')

    def glass(self, pts, color, center=None, edge=3.0, shine=1.0):
        """Outlined shape cut into panes that meet at `center`."""
        cx, cy = center or (sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts))
        self.poly(pts, color, edge * 2)
        n = len(pts)
        for i in range(n):
            (x0, y0), (x1, y1) = pts[i], pts[(i + 1) % n]
            mx, my = (x0 + x1) / 2 - cx, (y0 + y1) / 2 - cy
            k = -(mx * .55 + my * .85) / (math.hypot(mx, my) + 1e-6) * shine
            pane = mix(color, WHITE, .7 * k) if k > 0 else mix(color, (.1, .04, .2), -.6 * k)
            self.poly([(cx, cy), (x0, y0), (x1, y1)], pane, .5, pane)

    def line(self, pts, color, w=4.0, edge=2.5):
        self.poly(pts, None, w + 2 * edge, LEAD, False)
        self.poly(pts, None, w, color, False)

    def dot(self, x, y, r, color, edge=2.5):
        pen = f' stroke="{LEAD}" stroke-width="{edge}"' if edge else ""
        self.out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.1f}" fill="{css(color)}"{pen}/>')

    def oval(self, x, y, rx, ry, color, w, edge=2.0, fill=None):
        for c, pw in ((LEAD, w + 2 * edge), (color, w)):
            f = css(fill) if fill and c == LEAD else "none"
            self.out.append(f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{f}" stroke="{css(c)}" stroke-width="{pw}"/>')

    def save(self, name):
        (OUT / f"{name}.svg").write_text('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">'
                                         + "".join(self.out) + "</svg>\n", encoding="utf-8", newline="\n")


# Backings: one outline per kind of icon, so that kinds are told apart at a glance.

def window(pts, color, inner=.84, night=.74):
    ic = Icon()
    back = mix(color, (.2, .25, .75), .75) if color == EL[5] else color  # dark yellow looks like mud
    ic.poly(pts, LEAD, 0)
    ic.poly(move([(x - 32, y - 32) for x, y in pts], 32, 32, .95), mix(color, (.1, .04, .2), .35), 0)
    pane = move([(x - 32, y - 32) for x, y in pts], 32, 32, inner)
    n = len(pane)
    for i in range(n):
        t = night - (.1 if i % 2 else 0)
        ic.poly([(32, 32), pane[i], pane[(i + 1) % n]], mix(back, (.07, .04, .13), t), 1.2)
    return ic


def tile(color):
    return window([(9, 1), (32, 1), (55, 1), (63, 9), (63, 32), (63, 55), (55, 63), (32, 63), (9, 63), (1, 55), (1, 32), (1, 9)], color)


def stone(_=None):
    return window(ring(32, 32, 31.5, 6), (.45, .5, .68), .82, .66)


def medal(_=None):
    return window(ring(32, 32, 31.5, 12, -75), (.86, .62, .3), .84, .74)


def arch(color):
    return window([(32, 0), (46, 9), (55, 21), (58, 36), (58, 63), (32, 63), (6, 63), (6, 36), (9, 21), (18, 9)], color, .86, .62)


# Shapes used more than once, around the origin.
FLAME = [(1, -20), (7, -9), (11, -12), (14, 2), (11, 12), (4, 17), (-5, 17), (-12, 11), (-14, 1), (-9, -8), (-6, -3)]
SHARD = [(0, -13), (5, -3), (0, 11), (-5, -3)]
BOLT = [(5, -20), (-11, 3), (-2, 3), (-7, 20), (11, -5), (2, -5), (9, -20)]
LEAF = [(0, -21), (10, -11), (13, 2), (8, 12), (0, 17), (-8, 12), (-13, 2), (-10, -11)]
DROP = [(0, -17), (8, -4), (11, 5), (8, 13), (0, 17), (-8, 13), (-11, 5), (-8, -4)]
FLASK = [(-5, -20), (5, -20), (5, -7), (14, 5), (14, 13), (8, 19), (-8, 19), (-14, 13), (-14, 5), (-5, -7)]
SKULL = [(-7, -14), (7, -14), (13, -7), (13, 2), (8, 6), (8, 13), (-8, 13), (-8, 6), (-13, 2), (-13, -7)]
HEART = [(0, -8), (7, -15), (15, -13), (18, -5), (14, 4), (0, 18), (-14, 4), (-18, -5), (-15, -13), (-7, -15)]


def flame(ic, x, y, s, c, edge=3.0, deg=0):
    ic.glass(move(FLAME, x, y, s, deg), c, edge=edge)
    ic.poly(move([(0, -4), (6, 5), (4, 12), (-4, 12), (-7, 5)], x, y, s, deg), light(c), 0)


def skull(ic, x, y, s, c):
    ic.glass(move(SKULL, x, y, s), c)
    for side in (-1, 1):
        ic.poly(move([(3, -4), (9, -5), (9, 1), (4, 2)], x, y, s, 0, side), LEAD, 0)
    for k in (-3, 3):
        ic.poly(move([(k, 8), (k, 13)], x, y, s), None, 2, close=False)


def arrow(ic, a, b, c, w=5, head=8):
    deg = math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
    tip = move([(0, -head), (head * 1.25, 0), (0, head)], *b, 1, deg)
    ic.poly(tip, c, 5)
    ic.line([a, b], c, w)
    ic.poly(tip, c, 0)


def snow(ic, x, y, r, c, w=4):
    for color, pw in ((LEAD, w + 5), (c, w)):
        for i in range(6):
            d = -90 + 60 * i
            ic.poly([(x, y), polar(x, y, r, d)], None, pw, color, False)
            jx, jy = polar(x, y, r * .55, d)
            ic.poly([polar(jx, jy, r * .38, d - 50), (jx, jy), polar(jx, jy, r * .38, d + 50)], None, pw * .85, color, False)


def drawn(table):
    def add(fn):
        table[fn.__name__.strip("_")] = fn
        return fn
    return add


SKILL, RUNE, PASSIVE, CLASS = {}, {}, {}, {}


@drawn(SKILL)
def frost_fan(ic, c):
    for d in (-62, 62, -31, 31, 0):
        x, y = polar(32, 57, 30 if abs(d) != 62 else 21, d - 90)
        ic.glass(move(SHARD, x, y, 1.25 if abs(d) != 62 else .9, d), c)


@drawn(SKILL)
def glacial_orb(ic, c):
    for d in (-60, 0, 60, 120, 180, 240):
        ic.glass(move(SHARD, *polar(32, 32, 22, d - 90), .55, d), light(c), edge=2.2)
    ic.glass(ring(32, 32, 16, 8, -67.5), c)
    ic.poly([(24, 27), (30, 21), (33, 25), (27, 31)], WHITE, 0)


@drawn(SKILL)
def blizzard(ic, c):
    ic.oval(32, 48, 23, 8, c, 4, fill=dark(c))
    snow(ic, 32, 27, 19, light(c), 4)
    for x, y in ((12, 32), (52, 32)):
        ic.dot(x, y, 3.5, WHITE)


@drawn(SKILL)
def arcane_volley(ic, c):
    for x, y in ((40, 18), (47, 39)):
        ic.line([(x - 26, y + 17), (x - 9, y + 6)], mix(c, (.1, .04, .2), .25), 4.5, 2)
        ic.glass(move([(17, 0), (1, -10), (-5, -5), (-14, 0), (-5, 5), (1, 10)], x, y, .95, -33), c)
        ic.poly(move([(10, 0), (1, -4), (-3, 0), (1, 4)], x, y, 1, -33), WHITE, 0)


@drawn(SKILL)
def prism(ic, c):
    ic.line([(5, 42), (24, 35)], WHITE, 4)
    for y, k in ((16, light(c)), (33, c), (50, mix(c, (.4, .3, 1), .5))):
        ic.line([(28, 33), (58, y)], k, 4.5)
    ic.glass([(28, 9), (43, 48), (13, 48)], c, (26, 35))


@drawn(SKILL)
def arcane_ray(ic, c):
    ic.line([(18, 46), (57, 7)], c, 11)
    ic.line([(18, 46), (57, 7)], WHITE, 4, 0)
    for x, y in ((37, 27), (48, 16)):
        ic.line([(x - 9, y - 9), (x + 9, y + 9)], light(c), 3, 2)
    ic.glass(star(19, 45, 15, 6, 4), light(c), edge=2.5)


@drawn(SKILL)
def ember_flask(ic, c):
    flame(ic, 44, 17, .6, c, 2.5, 25)
    ic.glass(move(FLASK, 29, 37, 1.05, 25), mix(c, (.75, .8, .95), .75))
    ic.poly(move([(-11, 5), (11, 0), (11, 12), (6, 16), (-6, 16), (-11, 12)], 29, 37, 1.05, 25), c, 0)
    ic.poly(move([(0, 1), (5, 8), (2, 13), (-3, 13), (-5, 8)], 29, 37, 1.05, 25), light(c), 0)
    ic.line(move([(-7, -20), (7, -20)], 29, 37, 1.05, 25), BONE, 3, 2)


@drawn(SKILL)
def fire_wall(ic, c):
    flame(ic, 15, 35, .82, c)
    flame(ic, 49, 35, .82, c)
    flame(ic, 32, 29, 1.05, c)
    ic.glass([(8, 49), (56, 49), (56, 56), (8, 56)], mix(c, (.35, .2, .2), .55), edge=2.5)


@drawn(SKILL)
def meteor(ic, c):
    ic.glass([(57, 5), (45, 28), (33, 45), (17, 49), (15, 31), (28, 20), (31, 25), (42, 11), (43, 17)], c, (28, 36))
    ic.poly([(47, 16), (36, 40), (22, 30), (36, 24)], light(c), 0)
    ic.glass(ring(23, 41, 13, 7, -70), (.5, .36, .42))
    ic.dot(19, 38, 2.6, LEAD, 0)
    ic.dot(27, 45, 2.2, LEAD, 0)
    ic.line([(8, 58), (38, 58)], light(c), 2.5, 1.5)


def ghost(ic, x, y, s, c, deg):
    ic.glass(move([(-9, 0), (-6, -9), (3, -11), (10, -5), (11, 4), (6, 10), (-2, 10), (-11, 14), (-24, 11), (-14, 7)], x, y, s, deg), c, (x, y))
    for k in (-1, 6):
        ic.dot(*move([(k, -2)], x, y, s, deg)[0], 2.4 * s, LEAD, 0)


@drawn(SKILL)
def soul_bolts(ic, c):
    k = mix(c, WHITE, .3)
    ghost(ic, 47, 51, .75, k, 0)
    ghost(ic, 25, 39, .75, k, 0)
    ghost(ic, 41, 21, 1.2, mix(c, WHITE, .5), 0)


@drawn(SKILL)
def void_orb(ic, c):
    for i in range(4):
        arm = [polar(32, 32, r, 90 * i + a) for r, a in ((28, 0), (25, 28), (20, 56), (13, 80), (13, 40), (18, 14))]
        ic.glass(arm, mix(c, WHITE, .25), edge=2.2)
    ic.dot(32, 32, 14, mix(c, WHITE, .55), 3)
    ic.dot(32, 32, 10, LEAD, 0)
    ic.poly([(25, 30), (28, 25), (32, 24), (29, 28)], c, 0)


@drawn(SKILL)
def curse_ground(ic, c):
    ic.oval(32, 46, 24, 10, mix(c, WHITE, .3), 4, fill=dark(c))
    for x in (12, 52):
        ic.glass(move(DROP, x, 26, .5), c, edge=2.2)
    skull(ic, 32, 29, 1.2, mix(c, WHITE, .55))


@drawn(SKILL)
def spores(ic, c):
    ic.glass([(26, 34), (38, 34), (41, 54), (23, 54)], BONE)
    ic.glass([(10, 36), (14, 23), (24, 15), (40, 15), (50, 23), (54, 36), (32, 40)], c, (32, 32))
    for x, y, r in ((24, 27, 3.5), (37, 23, 3), (42, 32, 2.6)):
        ic.dot(x, y, r, light(c), 0)
    for x, y, r in ((12, 12, 4), (52, 11, 5), (32, 8, 3), (11, 50, 4.5), (53, 49, 3.5)):
        ic.dot(x, y, r, light(c))


@drawn(SKILL)
def bramble_wall(ic, c):
    k = mix(c, (.15, .3, .15), .4)
    for base, color, side in ((22, k, 1), (43, c, -1)):
        pts = [(x, base - side * 5 * math.sin((x - 6) / 52 * math.tau)) for x in range(6, 59, 4)]
        for i, up in ((1, 1), (4, -1), (6, 1), (9, -1), (11, 1)):
            x, y = pts[i]
            ic.poly([(x - 6, y), (x + 1, y - 15 * up), (x + 6, y)], light(c), 2.5)
        ic.line(pts, color, 7)


@drawn(SKILL)
def wisps(ic, c):
    ic.oval(32, 32, 22, 22, dark(c), 3)
    ic.glass([(32, 20), (40, 43), (32, 47), (24, 43)], mix(c, (.6, .6, .7), .7), edge=2.5)
    ic.dot(32, 21, 5.5, BONE)
    for d in (90, 210, 330):
        x, y = polar(32, 32, 22, d)
        ic.glass(ring(x, y, 8, 8, -67), c, edge=2.5)
        ic.dot(x, y, 3.2, WHITE, 0)


@drawn(SKILL)
def spark_burst(ic, c):
    pts = []
    for i, r in enumerate((40, 48, 42, 50, 42, 48, 40)):
        d = -153 + i * 21
        pts += [polar(32, 56, 20, d - 10), polar(32, 56, r, d)]
    pts += [polar(32, 56, 20, -17), (38, 58), (26, 58)]
    ic.glass(pts, c, (32, 50))
    ic.glass(star(32, 50, 11, 5, 4), WHITE, edge=2)


@drawn(SKILL)
def storm_beam(ic, c):
    ic.line([(7, 32), (57, 32)], c, 11)
    ic.line([(7, 32), (57, 32)], WHITE, 4, 0)
    k = mix(c, (.45, .7, 1), .35)
    ic.line([(16, 25), (22, 12), (29, 21), (36, 8), (43, 18), (50, 9)], k, 3.5)
    ic.line([(14, 55), (21, 45), (28, 53), (35, 42), (43, 54), (49, 40)], k, 3.5)


@drawn(SKILL)
def ball_lightning(ic, c):
    k = mix(c, (.45, .7, 1), .35)
    for i in range(5):
        d = -90 + 72 * i
        ic.line([polar(32, 32, 13, d), polar(32, 32, 19, d + 17), polar(32, 32, 21, d - 7), polar(32, 32, 28, d + 5)], k, 3.5, 2.2)
    ic.glass(ring(32, 32, 15, 10), c)
    ic.poly(move(BOLT, 32, 32, .55), WHITE, 2.5)


@drawn(RUNE)
def split(ic):
    for x in (15, 49):
        arrow(ic, (32, 40), (x, 22), BONE, 5, 7)
    ic.line([(32, 53), (32, 36)], GOLD, 6)
    arrow(ic, (32, 38), (32, 17), GOLD, 5, 7)


@drawn(RUNE)
def bounce(ic):
    ic.line([(14, 51), (50, 51)], GOLD, 6)
    arrow(ic, (32, 45), (46, 21), BONE, 5, 8)
    ic.line([(15, 19), (32, 44)], BONE, 5)
    ic.dot(15, 19, 6, GOLD)


@drawn(RUNE)
def chain(ic):
    for k in ((22, 42), (42, 22), (32, 32)):
        link = move([(-10, -3), (-7, -6), (7, -6), (10, -3), (10, 3), (7, 6), (-7, 6), (-10, 3)], *k, 1.05, -45)
        c = GOLD if k == (32, 32) else BONE
        ic.poly(link, None, 9)
        ic.poly(link, None, 4.5, c)


@drawn(RUNE)
def explode(ic):
    ic.glass(star(32, 32, 24, 11, 8), GOLD)
    ic.glass(star(32, 32, 12, 6, 8, -67.5), BONE, edge=1.5)


@drawn(RUNE)
def linger(ic):
    ic.oval(32, 44, 18, 7, GOLD, 4, fill=(.4, .28, .2))
    for x, y in ((22, 34), (32, 30), (42, 34)):
        ic.line([(x, y + 6), (x - 4, y), (x + 3, y - 7), (x, y - 13)], BONE, 4, 2.2)


@drawn(RUNE)
def echo(ic):
    for r, c in ((31, mix(BONE, (.3, .3, .45), .5)), (21.5, mix(BONE, (.3, .3, .45), .2)), (12, BONE)):
        ic.line([polar(18, 32, r, d) for d in range(-48, 49, 12)], c, 4.5, 2)
    ic.glass(ring(18, 32, 6.5, 8), GOLD, edge=2.5)


@drawn(PASSIVE)
def power(ic):
    steel = (.8, .84, .95)
    ic.glass([(32, 5), (39, 14), (37, 40), (27, 40), (25, 14)], steel, (32, 16))
    ic.line([(32, 47), (32, 53)], (.5, .33, .3), 5)
    ic.glass([(17, 38), (47, 38), (45, 45), (19, 45)], GOLD, edge=2.5)
    ic.dot(32, 56, 3.5, GOLD)
    for s in (-1, 1):
        ic.poly(move([(14, -10), (23, -16), (18, -5)], 32, 32, 1, 0, s), GOLD, 2.5)


@drawn(PASSIVE)
def haste(ic):
    for y, x in ((24, 9), (33, 6), (42, 9)):
        ic.line([(x, y), (x + 14, y)], GOLD, 3.5, 2)
    ic.line([(37, 10), (37, 18)], GOLD, 6)
    ic.dot(37, 34, 17, GOLD, 3)
    ic.dot(37, 34, 12, BONE, 2)
    ic.poly([(37, 26), (37, 34), (43, 38)], None, 4, LEAD, False)


@drawn(PASSIVE)
def vitality(ic):
    ic.glass(move(HEART, 32, 32, 1.12), (1, .55, .68), (32, 29))
    ic.poly([(29, 23), (35, 23), (35, 29), (41, 29), (41, 35), (35, 35), (35, 41), (29, 41), (29, 35), (23, 35), (23, 29), (29, 29)], WHITE, 0)


@drawn(PASSIVE)
def swift(ic):
    for i, (x, y) in enumerate(((7, 14), (9, 23), (13, 31))):
        ic.glass([(x, y), (31, y + 5), (31, y + 13), (x + 8, y + 9)], (.85, .95, 1), edge=2.4)
    ic.glass([(28, 13), (43, 13), (43, 34), (56, 40), (57, 48), (28, 48)], (.72, .45, .25), (37, 36))
    ic.poly([(27, 48), (58, 48), (58, 53), (27, 53)], GOLD, 2.5)
    ic.line([(27, 14), (44, 14)], GOLD, 4)


@drawn(PASSIVE)
def catalyst(ic):
    ic.dot(22, 38, 14, EL[0], 3)
    ic.dot(42, 38, 14, EL[2], 3)
    lens = [polar(42, 38, 14, d) for d in range(136, 225, 11)] + [polar(22, 38, 14, d) for d in range(-44, 45, 11)]
    ic.poly(lens, WHITE, 2)
    ic.poly([(11, 36), (14, 30), (20, 27), (16, 33)], WHITE, 0)
    ic.glass(star(32, 18, 13, 5, 4), GOLD, edge=2.5)


@drawn(PASSIVE)
def overflow(ic):
    c = EL[1]
    ic.line([(32, 44), (32, 54)], GOLD, 5)
    ic.glass([(23, 51), (41, 51), (45, 57), (19, 57)], GOLD, edge=2.5)
    ic.glass([(12, 25), (52, 25), (47, 39), (37, 47), (27, 47), (17, 39)], GOLD, (32, 32))
    ic.poly([(11, 22), (53, 22), (53, 40), (50, 43), (47, 40), (47, 29), (24, 29), (24, 35), (21, 38), (18, 35), (18, 29), (11, 27)], c, 2.8)
    ic.glass(move(DROP, 32, 13, .62), light(c), edge=2.5)
    ic.glass(move(DROP, 50, 51, .36), light(c), edge=2.2)


@drawn(PASSIVE)
def deep_chaos(ic):
    c = (.72, .5, 1)
    for i in range(8):
        arrow(ic, (32, 32), polar(32, 32, 19 if i % 2 else 21, 45 * i - 90), (light(c), c)[i % 2], 3.5, 5)
    ic.glass(ring(32, 32, 9, 8), GOLD, edge=2.5)
    ic.dot(32, 32, 3.5, LEAD, 0)


@drawn(PASSIVE)
def leech(ic):
    ic.glass(move(DROP, 32, 31, 1.4), (.85, .4, .75), (32, 34), edge=2.8)
    ic.glass(move(HEART, 32, 38, .52), (1, .88, .95), edge=2)


@drawn(PASSIVE)
def ward(ic):
    ic.glass([(32, 7), (52, 14), (50, 36), (43, 48), (32, 57), (21, 48), (14, 36), (12, 14)], (.4, .65, .95), (32, 30))
    ic.poly([(29, 17), (35, 17), (35, 26), (43, 26), (43, 32), (35, 32), (35, 47), (29, 47), (29, 32), (21, 32), (21, 26), (29, 26)], GOLD, 2)


@drawn(PASSIVE)
def medic(ic):
    ic.line([(25, 20), (25, 13), (39, 13), (39, 20)], GOLD, 4)
    ic.glass([(10, 20), (54, 20), (54, 50), (10, 50)], (.4, .8, .5), (32, 35), shine=.6)
    ic.poly([(28, 24), (36, 24), (36, 31), (43, 31), (43, 39), (36, 39), (36, 46), (28, 46), (28, 39), (21, 39), (21, 31), (28, 31)], WHITE, 2.5)


@drawn(PASSIVE)
def wide(ic):
    ic.oval(32, 32, 11, 11, EL[0], 4, fill=dark(EL[0]))
    ic.dot(32, 32, 3.5, WHITE, 0)
    for d in (-45, 45, 135, 225):
        arrow(ic, polar(32, 32, 14, d), polar(32, 32, 20, d), GOLD, 5, 7.5)


@drawn(PASSIVE)
def lucky(ic):
    c = (.42, .85, .4)
    ic.line([(33, 34), (37, 46), (45, 55)], dark(c), 4)
    for d in (0, 90, 180, 270):
        ic.glass(move([(0, 0), (-9, -8), (-10, -16), (-5, -20), (0, -17), (5, -20), (10, -16), (9, -8)], 32, 30, 1.05, d + 45), c, edge=2.6)
    ic.dot(32, 30, 3.5, GOLD, 2)


@drawn(CLASS)
def sorceress(ic, c):
    ic.glass([(37, 8), (44, 19), (39, 18), (47, 42), (17, 42), (27, 20)], mix(c, WHITE, .12), (33, 30))
    ic.glass([(6, 45), (17, 39), (47, 39), (58, 45), (46, 51), (18, 51)], mix(c, WHITE, .12), (32, 43))
    ic.poly([(19, 36), (45, 36), (47, 42), (17, 42)], GOLD, 2)
    ic.glass(star(32, 38, 9, 4, 4), light(EL[0]), edge=2)


@drawn(CLASS)
def warlock(ic, c):
    for s in (-1, 1):
        ic.glass(move([(7, -8), (16, -9), (19, -17), (15, -27), (25, -17), (25, -5), (17, 3), (9, 2)], 32, 36, 1, 0, s), BONE, edge=2.5)
    ic.glass([(32, 14), (44, 24), (48, 42), (44, 57), (20, 57), (16, 42), (20, 24)], mix(c, WHITE, .2), (32, 30))
    ic.poly([(32, 25), (40, 33), (40, 45), (32, 53), (24, 45), (24, 33)], LEAD, 0)
    for s in (-1, 1):
        ic.poly(move([(2, 3), (7, 0), (7, 4), (3, 6)], 32, 36, 1, 0, s), light(EL[4]), 0)


@drawn(CLASS)
def druid(ic, c):
    for s in (-1, 1):
        for branch in ([(3, 10), (9, -1), (19, -8), (25, -21)], [(9, -1), (8, -16)], [(17, -7), (16, -22)], [(13, -4), (25, -5)]):
            ic.poly(move(branch, 32, 30, 1, 0, s), None, 8, LEAD, False)
        for branch in ([(3, 10), (9, -1), (19, -8), (25, -21)], [(9, -1), (8, -16)], [(17, -7), (16, -22)], [(13, -4), (25, -5)]):
            ic.poly(move(branch, 32, 30, 1, 0, s), None, 3.6, BONE, False)
    leaf = move(LEAF, 32, 42, .9)
    ic.glass(leaf, mix(c, EL[4], .55), (32, 43))
    ic.poly([(32, 31), (32, 60)], None, 2.5, LEAD, False)
    for y in (40, 48):
        ic.poly([(24, y - 3), (32, y + 4), (40, y - 3)], None, 2.2, LEAD, False)


@drawn(CLASS)
def archer(ic, c):
    ic.poly([(17, 13), (17, 57)], None, 2.5, BONE, False)
    ic.line([(17, 13), (29, 15), (38, 24), (41, 35), (38, 46), (29, 55), (17, 57)], c, 5.5)
    ic.line([(12, 35), (46, 35)], BONE, 4)
    ic.glass([(57, 35), (43, 26), (46, 35), (43, 44)], EL[1], edge=2.5)
    ic.poly([(9, 28), (15, 28), (20, 35), (15, 42), (9, 42), (13, 35)], EL[1], 2.5)


@drawn(CLASS)
def alchemist(ic, c):
    ic.glass(move(FLASK, 32, 36, 1.2), (.72, .82, .92))
    ic.poly(move([(-9, 1), (9, 1), (11.5, 6), (11.5, 12), (7, 16.5), (-7, 16.5), (-11.5, 12), (-11.5, 6)], 32, 36, 1.2), mix(c, EL[2], .6), 0)
    ic.line([(24, 12), (40, 12)], BONE, 4, 2.2)
    for x, y, r in ((27, 45, 3.5), (37, 48, 2.6), (34, 40, 2.4)):
        ic.dot(x, y, r, light(EL[4]), 0)


@drawn(CLASS)
def chronomancer(ic, c):
    ic.glass([(18, 15), (46, 15), (44, 26), (34, 36), (44, 46), (46, 57), (18, 57), (20, 46), (30, 36), (20, 26)], mix(c, WHITE, .35), (32, 36))
    ic.poly([(24, 24), (40, 24), (32, 33)], GOLD, 0)
    ic.poly([(32, 41), (42, 54), (22, 54)], GOLD, 0)
    ic.poly([(32, 32), (32, 44)], None, 2.5, GOLD, False)
    for y in (13, 58):
        ic.line([(16, y), (48, y)], BONE, 5)


def element(i):
    c, ic = EL[i], Icon()
    if i == 0:
        snow(ic, 32, 32, 26, c, 6.5)
        ic.glass(ring(32, 32, 8, 6), light(c), edge=1.5)
    elif i == 1:
        ic.glass(star(32, 32, 29, 10, 4), c)
        ic.glass(star(32, 32, 13, 5, 4, -45), light(c), edge=1)
    elif i == 2:
        flame(ic, 32, 34, 1.5, c)
    elif i == 3:
        k = mix(c, WHITE, .12)
        outer = move([polar(-2, 0, 27, -52 - 32 * n) for n in range(9)], 32, 32, 1, -25)
        inner = move([polar(9, 0, 22, -75 - 26.25 * n) for n in range(9)], 32, 32, 1, -25)
        ic.poly(outer + inner[::-1], k, 6)
        for n in range(8):
            ic.poly([outer[n], outer[n + 1], inner[n + 1], inner[n]], mix(light(k), dark(k), n / 7), .5)
        ic.glass(star(45, 27, 12, 4.5, 4), light(c), edge=2.5)
    elif i == 4:
        ic.glass(move(LEAF, 32, 33, 1.45, 35), c)
        ic.poly(move([(0, -13), (0, 22)], 32, 33, 1.4, 35), None, 3.5, LEAD, False)
        for y in (-5, 3):
            ic.poly(move([(-7, y - 3), (0, y + 4), (7, y - 3)], 32, 33, 1.4, 35), None, 2.8, LEAD, False)
    else:
        ic.glass(move(BOLT, 32, 32, 1.4), c, (32, 32))
    return ic


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    count = 0
    for kind, names, table, back in (("skill", ids("SKILLS"), SKILL, lambda i: (tile(EL[SKILL_EL[i]]), EL[SKILL_EL[i]])),
                                     ("rune", ids("RUNES"), RUNE, lambda i: (stone(),)),
                                     ("passive", ids("PASSIVES"), PASSIVE, lambda i: (medal(),)),
                                     ("class", ids("CLASSES"), CLASS, lambda i: (arch(CLASS_COLOR[i]), CLASS_COLOR[i]))):
        if set(names) != set(table) or not names:
            sys.exit(f"{kind}: icons and data.gd differ: {set(names) ^ set(table)}")
        for name in names:
            args = back(name)
            table[name](*args)
            args[0].save(f"{kind}_{name}")
            count += 1
    for i in range(len(EL_IDS)):
        element(i).save(f"el_{i}")
        count += 1
    print(f"{count} icons, {sum(f.stat().st_size for f in OUT.glob('*.svg')) / 1e3:.0f} kB")


main()
