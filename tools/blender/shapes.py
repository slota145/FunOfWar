"""Shapes for models written as code: every part is a closed solid with colours per face and bone weights.

Coordinates are the game's: x right, y up, -z forward, metres. Only write_glb() converts to Blender's.
"""
import math
import random
from collections import Counter

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree


def rgb(code):
    return tuple(int(code[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def shade(color, k):
    """k > 0 lightens, k < 0 darkens."""
    return tuple(c + (1 - c) * k if k > 0 else c * (1 + k) for c in color)


class Part:
    """verts, faces (counter-clockwise from outside), a colour per face, weights {bone: w} per vertex."""

    def __init__(self, verts, faces, colors, weights):
        self.verts, self.faces, self.colors, self.weights = verts, faces, colors, weights


class Model:
    def __init__(self, bones, seed=3):
        """bones: {name: (parent, (x, y, z))}, all with the same orientation as the model."""
        self.bones = bones
        self.parts = []
        self.rng = random.Random(seed)

    def add(self, verts, faces, color, weights, jitter=0.05):
        """color: one, or a list per face. weights: a bone name, or a list per vertex."""
        verts = [Vector(v) for v in verts]
        if isinstance(weights, str):
            weights = [{weights: 1.0}] * len(verts)
        colors = color if isinstance(color, list) else [color] * len(faces)
        colors = [shade(c, self.rng.uniform(-jitter, jitter)) for c in colors]
        # outward faces: the signed volume tells the winding
        volume = sum(verts[f[0]].dot(verts[f[i]].cross(verts[f[i + 1]])) for f in faces for i in range(1, len(f) - 1))
        if volume < 0:
            faces = [tuple(reversed(f)) for f in faces]
        self.parts.append(Part(verts, faces, colors, weights))

    def loft(self, rings, color, weights, bottom=None, **kw):
        """Skin over rings (lists of points, equal counts), closed at both ends.
        color: one, or a list per band between rings; weights: a bone, or a list per ring."""
        n = len(rings[0])
        verts = [p for ring in rings for p in ring]
        faces, colors = [], []
        for r in range(len(rings) - 1):
            for i in range(n):
                j = (i + 1) % n
                faces.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
                colors.append(color[r] if isinstance(color, list) else color)
        first = color[0] if isinstance(color, list) else color
        last = color[-1] if isinstance(color, list) else color
        faces += [tuple(reversed(range(n))), tuple((len(rings) - 1) * n + i for i in range(n))]
        colors += [bottom or first, last]
        if not isinstance(weights, str):
            weights = [{w: 1.0} if isinstance(w, str) else w for w in weights for _ in range(n)]
        self.add(verts, faces, colors, weights, **kw)

    def box(self, at, size, color, bone, turn=(0, 0, 0), taper=(1, 1), bevel=0.0, **kw):
        """taper: x and z scale of the top; bevel cuts the vertical edges and pulls in the front and back faces."""
        m = rotation(turn)
        hx, hy, hz = (s / 2 for s in size)
        rings = []
        if bevel:
            outline = [(-hx + bevel, -hy), (hx - bevel, -hy), (hx, -hy + bevel), (hx, hy - bevel),
                       (hx - bevel, hy), (-hx + bevel, hy), (-hx, hy - bevel), (-hx, -hy + bevel)]
            for z, k in ((hz, 1.0), (-hz + bevel * 0.6, 1.0), (-hz, 1.0 - bevel / max(hx, hy))):
                rings.append([Vector(at) + m @ Vector((x * k * (1 + (taper[0] - 1) * (y / hy + 1) / 2), y * k, z))
                              for x, y in outline])
        else:
            for y, tx, tz in ((-hy, 1, 1), (hy, taper[0], taper[1])):
                rings.append([Vector(at) + m @ Vector((sx * hx * tx, y, sz * hz * tz))
                              for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
        self.loft(rings, color, bone, **kw)

    def tube(self, points, radius, color, bone, sides=6, **kw):
        """A tube along points; radius: one, or per point, each a number or (sideways, upwards)."""
        points = [Vector(p) for p in points]
        rings = []
        for i, p in enumerate(points):
            along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            hint = Vector((0, 1, 0)) if abs(along.y) < 0.9 else Vector((0, 0, 1))
            side = along.cross(hint).normalized()
            up = side.cross(along)
            r = radius[i] if isinstance(radius, list) else radius
            a, b = r if isinstance(r, tuple) else (r, r)
            rings.append([p + side * a * math.cos(math.tau * (k + 0.5) / sides)
                          + up * b * math.sin(math.tau * (k + 0.5) / sides) for k in range(sides)])
        self.loft(rings, color, bone, **kw)

    def ribbon(self, points, out, width, thick, color, bone, **kw):
        """A flat strap along points, lying on a surface whose outward directions are given in out."""
        points = [Vector(p) for p in points]
        rings = []
        for i, p in enumerate(points):
            along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            o = Vector(out[i]).normalized()
            side = along.cross(o).normalized() * width / 2
            rings.append([p - side - o * thick, p + side - o * thick, p + side + o * thick, p - side + o * thick])
        self.loft(rings, color, bone, **kw)


def rotation(turn):
    """Euler angles in degrees, applied x, then y, then z."""
    x, y, z = (math.radians(a) for a in turn)
    return Matrix.Rotation(z, 3, "Z") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X")


def oval(y, rx, rz, x=0.0, z=0.0, sides=12, square=2.0, phase=0.5):
    """A horizontal ring; square > 2 makes it boxier."""
    ring = []
    for i in range(sides):
        a = math.tau * (i + phase) / sides
        c, s = math.cos(a), math.sin(a)
        k = (abs(c) ** square + abs(s) ** square) ** (-1.0 / square)
        ring.append(Vector((x + rx * c * k, y, z + rz * s * k)))
    return ring


# --- output -----------------------------------------------------------------------------------------------


def low_poly_faces(model, occlusion=0.55):
    """[(points, colours per corner, weights per corner)] with soft shadows in the corners."""
    verts, faces = [], []
    for part in model.parts:
        base = len(verts)
        verts += part.verts
        faces += [tuple(base + i for i in f) for f in part.faces]
    tree = BVHTree.FromPolygons(verts, faces)
    rays = _sphere(48)
    out = []
    for part in model.parts:
        for face, color in zip(part.faces, part.colors):
            points = [part.verts[i] for i in face]
            normal = _normal(points)
            middle = sum(points, Vector()) / len(points)
            colors = []
            for p in points:
                start = p.lerp(middle, 0.12) + normal * 0.003
                colors.append(tuple(c * (1 - occlusion * _covered(tree, start, normal, rays)) for c in color))
            out.append((points, colors, [part.weights[i] for i in face]))
    return out


def _sphere(count):
    golden = math.pi * (3 - math.sqrt(5))
    out = []
    for i in range(count):
        y = 1 - 2 * (i + 0.5) / count
        r = math.sqrt(1 - y * y)
        out.append(Vector((math.cos(golden * i) * r, y, math.sin(golden * i) * r)))
    return out


def _normal(points):
    n = Vector()
    for i in range(1, len(points) - 1):
        n += (points[i] - points[0]).cross(points[i + 1] - points[0])
    return n.normalized()


def _covered(tree, start, normal, rays):
    hit = total = 0.0
    for ray in rays:
        k = ray.dot(normal)
        if k > 0.1:
            total += k
            if tree.ray_cast(start, ray, 0.22)[0] is not None:
                hit += k
    return hit / total if total else 0.0


def write_glb(path, name, faces, bones=None):
    """One mesh, one draw call. Colours are stored as sRGB (the game's material reads them that way)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    turn = lambda p: (p[0], -p[2], p[1])  # the game's axes -> Blender's
    verts, index, polygons = [], {}, []
    for points, _, weights in faces:
        polygon = []
        for p, w in zip(points, weights):
            key = (round(p.x, 5), round(p.y, 5), round(p.z, 5), tuple(sorted(w.items())))
            if key not in index:
                index[key] = len(verts)
                verts.append((p, w))
            polygon.append(index[key])
        polygons.append(polygon)
    # two solids touching with the very same face: nobody sees it, and the exporter would drop one copy and
    # shift the normals of all later faces
    count = Counter(frozenset(p) for p in polygons)
    kept = [i for i, p in enumerate(polygons) if count[frozenset(p)] == 1]
    faces, polygons = [faces[i] for i in kept], [polygons[i] for i in kept]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([turn(p) for p, _ in verts], [], polygons)
    colors = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    corner = 0
    for _, look, _ in faces:
        for c in look:
            colors.data[corner].color = (*c, 1.0)
            corner += 1
    mesh.materials.append(bpy.data.materials.new(name))
    body = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(body)
    if bones:
        rig = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
        bpy.context.collection.objects.link(rig)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        for bone, (parent, at) in bones.items():
            b = rig.data.edit_bones.new(bone)
            b.head = turn(at)
            b.tail = (b.head[0], b.head[1], b.head[2] + 0.08)  # all alike: a bone's axes are the model's axes
            if parent:
                b.parent = rig.data.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        groups = {bone: body.vertex_groups.new(name=bone) for bone in bones}
        for i, (_, w) in enumerate(verts):
            for bone, k in w.items():
                groups[bone].add([i], k, "REPLACE")
        body.parent = rig
        body.modifiers.new("Rig", "ARMATURE").object = rig
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animations=False, export_yup=True)
    print("%s: %d triangles" % (path, sum(len(f[0]) - 2 for f in faces)))
