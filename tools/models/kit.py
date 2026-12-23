"""Mesh kit shared by every model. Blender axes: +Z up, front is -Y (becomes +Z in glTF)."""
import math
from contextlib import contextmanager

import bpy
from mathutils import Matrix, Vector

# Four tones each, dark to light. Faces pick a tone from the direction they face.
RAMPS = {
    "ink": "0d0b16 181524 2a2640 433d60",
    "steel": "1f2533 38425a 5a6884 93a3bd",
    "stone": "1b1926 2d2a3a 423e52 5f5a72",
    "bone": "54453f 877562 bba985 e6d8b8",
    "skin": "7a4a40 b87860 dca27e f6ccaa",
    "leather": "241513 3f261e 5f3b2a 8a5a3a",
    "gold": "6b4420 a87428 e4b040 ffe482",
    "bronze": "231c1c 40332c 66513a 987a4a",
    "blue": "18286a 2c50b4 4c86f4 92c6ff",
    "plum": "231039 40215f 663697 9a60d6",
    "green": "143620 27622a 48982f 8ccc4c",
    "tan": "64451f 9c7638 d6ab5c f4da96",
    "orange": "642a10 ab5218 e88628 ffbc58",
    "teal": "10393f 1f6c74 3aaaac 88e4d6",
    "silver": "6c7390 a4aec8 dce4f4 ffffff",
    "husk": "150e18 2a1c2b 453043 6a4d63",
}
# These shine by themselves: near-black albedo plus full emission, so light cannot wash them out.
# RED is Data.DANGER and is only for foes.
GLOWS = {
    "RED": "98060f ff141f ff141f ff4038",
    "ICE": "2f7cc0 5cc8ff 80dcff b4f0ff",
    "PINK": "9a329c e858e0 ff73f2 ffb0f8",
    "VIOLET": "4a2cb4 7c4cf0 9c70ff c4a4ff",
    "LIME": "2f8a2a 58e044 7cff60 b8ff90",
    "AMBER": "b85a0c f08a1c ffac38 ffdc78",
}
ROWS = list(RAMPS) + list(GLOWS)
FPS = 30


def T(x=0.0, y=0.0, z=0.0):
    return Matrix.Translation((x, y, z))


def R(x=0.0, y=0.0, z=0.0):
    """Degrees, applied X then Y then Z. Positive x leans towards the front."""
    d = math.radians
    return Matrix.Rotation(d(z), 4, "Z") @ Matrix.Rotation(d(y), 4, "Y") @ Matrix.Rotation(d(x), 4, "X")


def S(x, y, z):
    return Matrix.Diagonal((x, y, z, 1))


class Kit:
    """Collects closed shapes. Colours are ramp names; each + or - after one shifts it a tone."""

    def __init__(self):
        self.verts, self.bones, self.faces, self.colors = [], [], [], []
        self.m = Matrix()
        self.bone = "root"

    @contextmanager
    def at(self, m=None, bone=None):
        old = self.m, self.bone
        self.m = self.m @ (m or Matrix())
        self.bone = bone or self.bone
        yield
        self.m, self.bone = old

    def solid(self, verts, faces, colors, bones=None):
        """Add one closed shape and turn its faces outwards."""
        pts = [self.m @ Vector(v) for v in verts]
        volume = 0.0
        for f in faces:
            for i in range(1, len(f) - 1):
                volume += pts[f[0]].dot(pts[f[i]].cross(pts[f[i + 1]]))
        base = len(self.verts)
        self.verts += pts
        self.bones += bones or [self.bone] * len(pts)
        for f, c in zip(faces, colors):
            f = f if volume > 0 else f[::-1]
            self.faces.append([base + i for i in f])
            self.colors.append(c)

    def _skin_rings(self, rings, bones, color, caps):
        """rings: lists of points; a ring of one point closes to a tip."""
        verts, faces, colors, vb, starts = [], [], [], [], []
        for ring, bone in zip(rings, bones):
            starts.append(len(verts))
            verts += ring
            vb += [bone or self.bone] * len(ring)
        pick = color if callable(color) else (lambda seg, side: color[min(seg, len(color) - 1)]) \
            if isinstance(color, (list, tuple)) else (lambda seg, side: color)
        n = max(len(r) for r in rings)
        for s in range(len(rings) - 1):
            a, b, la, lb = starts[s], starts[s + 1], len(rings[s]), len(rings[s + 1])
            for i in range(n):
                j = (i + 1) % n
                if la == 1:
                    faces.append([a, b + j, b + i])
                elif lb == 1:
                    faces.append([a + i, a + j, b])
                else:
                    faces.append([a + i, a + j, b + j, b + i])
                colors.append(pick(s, i))
        if len(rings[0]) > 1:
            faces.append(list(range(n))[::-1])
            colors.append(caps[0] or pick(0, 0))
        if len(rings[-1]) > 1:
            faces.append([starts[-1] + i for i in range(n)])
            colors.append(caps[1] or pick(len(rings) - 2, 0))
        self.solid(verts, faces, colors, vb)

    def loft(self, rings, color, n=8, jag=0.0, caps=(None, None), turn=0.5):
        """Stacked rings (z, rx, ry=rx, x=0, y=0, bone=None). Side 0 is at the front, counting
        towards +X. color: name, one per segment, or f(segment, side). jag: ragged first ring."""
        out, bones = [], []
        for k, ring in enumerate(rings):
            z, rx = ring[0], ring[1]
            ry = ring[2] if len(ring) > 2 and ring[2] is not None else rx
            x, y = (ring[3] if len(ring) > 3 else 0), (ring[4] if len(ring) > 4 else 0)
            bones.append(ring[5] if len(ring) > 5 else None)
            if rx == 0:
                out.append([(x, y, z)])
                continue
            pts = []
            for i in range(n):
                a = (i - turn) / n * math.tau
                up = jag * (i % 2) if k == 0 else 0
                pts.append((x + rx * math.sin(a), y - ry * math.cos(a), z + up))
            out.append(pts)
        self._skin_rings(out, bones, color, caps)

    def ball(self, at, r, color, n=8, squash=(1, 1, 1), cuts=3):
        with self.at(T(*at) @ S(*squash)):
            rings = [(-r, 0)]
            for i in range(1, cuts + 1):
                a = i / (cuts + 1) * math.pi
                rings.append((-r * math.cos(a), r * math.sin(a)))
            self.loft(rings + [(r, 0)], color, n)

    def gem(self, at, r, h, color, n=4, low=None):
        """Bipyramid of radius r; h above and low below the centre."""
        with self.at(T(*at)):
            self.loft([(-(h if low is None else low), 0), (0, r), (h, 0)], color, n, turn=0)

    def tube(self, points, radii, color, n=5, bones=None, flat=1.0, caps=(None, None)):
        """Bent limb through points. A radius of 0 makes a tip."""
        pts = [Vector(p) for p in points]
        rings, side = [], None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if side is None:
                side = d.cross(Vector((0, 1, 0)) if abs(d.y) < 0.8 else Vector((1, 0, 0)))
            side = (side - d * side.dot(d)).normalized()
            up = d.cross(side)
            if radii[i] == 0:
                rings.append([p])
            else:
                rings.append([p + (side * math.cos(a) + up * math.sin(a) * flat) * radii[i]
                              for a in (j / n * math.tau for j in range(n))])
        self._skin_rings(rings, bones or [None] * len(pts), color, caps)

    def box(self, at, size, color, top=1.0):
        """top scales the upper face."""
        with self.at(T(*at)):
            x, y, z = (v / 2 for v in size)
            self._skin_rings([[(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z)],
                              [(-x * top, -y * top, z), (x * top, -y * top, z), (x * top, y * top, z), (-x * top, y * top, z)]],
                             [None, None], color, (None, None))

    def plate(self, outline, thick, color, edge=None):
        """Flat shape drawn in X/Z, centred on Y=0."""
        n = len(outline)
        verts = [(x, -thick / 2, z) for x, z in outline] + [(x, thick / 2, z) for x, z in outline]
        faces = [list(range(n)), list(range(n, 2 * n))[::-1]]
        faces += [[j, i, i + n, j + n] for i in range(n) for j in [(i + 1) % n]]
        self.solid(verts, faces, [color, color] + [edge or color] * n)

    def hoop(self, inner, outer, thick, color, n=12):
        """Flat ring in X/Z, centred on Y=0. color may be f(i)."""
        verts, faces, colors = [], [], []
        for i in range(n):
            a = i / n * math.tau
            s, c, j = math.sin(a), math.cos(a), (i + 1) % n
            verts += [(s * inner, -thick / 2, c * inner), (s * outer, -thick / 2, c * outer),
                      (s * outer, thick / 2, c * outer), (s * inner, thick / 2, c * inner)]
            for q in range(4):
                p = (q + 1) % 4
                faces.append([i * 4 + q, i * 4 + p, j * 4 + p, j * 4 + q])
                colors.append(color(i) if callable(color) else color)
        self.solid(verts, faces, colors)

    def mesh_object(self, name, material):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.materials.append(material)
        uv = mesh.uv_layers.new(name="UVMap")
        for poly, color in zip(mesh.polygons, self.colors):
            base = color.rstrip("+-")
            up = poly.normal.z
            tone = (2 if up > 0.45 else 1 if up > -0.25 else 0) + color.count("+") - color.count("-")
            u = (min(max(tone, 0), 3) + 0.5) / 4
            v = 1 - (ROWS.index(base) + 0.5) / len(ROWS)
            for loop in poly.loop_indices:
                uv.data[loop].uv = (u, v)
        mesh.validate()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def _image(name, rows):
    img = bpy.data.images.new(name, 4, len(rows))
    px = []
    for row in reversed(rows):
        for h in row.split():
            px += [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)] + [1.0]
    img.pixels = px
    img.file_format = "PNG"
    img.pack()
    return img


def palette_material():
    mat = bpy.data.materials.new("palette")
    mat.use_nodes = True
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    bsdf.inputs["Emission Strength"].default_value = 1.0
    black = "000000 " * 4
    dark = [" ".join("".join(f"{int(h[i:i + 2], 16) // 4:02x}" for i in (0, 2, 4)) for h in row.split()) for row in GLOWS.values()]
    for name, rows, socket in [
        ("palette", [*RAMPS.values(), *dark], "Base Color"),
        ("palette_glow", [black] * len(RAMPS) + [*GLOWS.values()], "Emission Color"),
    ]:
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = _image(name, rows)
        tex.interpolation = "Closest"
        links.new(tex.outputs["Color"], bsdf.inputs[socket])
    return mat
