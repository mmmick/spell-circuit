"""One skeleton and one set of skill clips for all casters."""
import bpy
from mathutils import Euler, Quaternion, Vector
from math import radians

from kit import FPS

SHOULDER, ELBOW, WRIST, FIST = (0.27, 0.0, 0.98), (0.42, 0.02, 0.77), (0.47, -0.09, 0.56), (0.48, -0.13, 0.46)
# name: parent, head, tail. Names ending in _l are mirrored to _r.
BONES = {
    "root": (None, (0, 0, 0), (0, 0, 0.2)),
    "hips": ("root", (0, 0, 0.5), (0, 0, 0.68)),
    "chest": ("hips", (0, 0, 0.68), (0, 0, 1.05)),
    "head": ("chest", (0, 0, 1.05), (0, 0, 1.4)),
    "hat": ("head", (0, 0, 1.4), (0, 0, 1.7)),
    "back": ("chest", (0, 0.16, 0.98), (0, 0.26, 0.5)),
    "arm_l": ("chest", SHOULDER, ELBOW),
    "fore_l": ("arm_l", ELBOW, WRIST),
    "hand_l": ("fore_l", WRIST, FIST),
    "leg_l": ("root", (0.12, 0, 0.48), (0.12, 0, 0.08)),
}


def side(p, s):
    return (p[0] * s, p[1], p[2])


def make_skeleton():
    data = bpy.data.armatures.new("rig")
    obj = bpy.data.objects.new("rig", data)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (parent, head, tail) in BONES.items():
        for s, end in ((1, "_l"), (-1, "_r")) if name.endswith("_l") else ((1, ""),):
            b = data.edit_bones.new(name.removesuffix("_l") + end)
            b.head, b.tail = side(head, s), side(tail, s)
            if parent:
                b.parent = data.edit_bones[parent.removesuffix("_l") + (end if parent.endswith("_l") else "")]
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


# Frame (30 per second) -> pose. Turns are degrees (lean to the front, roll to its left, twist to its left).
# Arms are (upper arm, forearm) directions as (outwards, front, up) seen from the chest.
# "move" shifts the hips (left, front, up). Every clip starts and ends at rest.
CLIPS = {
    # One-handed thrust: wind the right hand back over the shoulder, then punch the palm out.
    "cast": {
        3: {"hips": (0, 0, -14), "chest": (-10, 4, -34), "head": (4, 0, 34), "hat": (8, 0, 0), "back": (-8, 0, 0),
               "r": ((0.8, -0.65, 0.15), (0.25, 0.35, 0.95)), "l": ((0.5, 0.8, 0.0), (-0.2, 1, 0.35)), "move": (0, -0.06, -0.03)},
        5: {"hips": (4, 0, 12), "chest": (16, -4, 34), "head": (-8, 0, -34), "hat": (-18, 0, 0), "back": (26, 0, 0),
               "r": ((0.25, 1, 0.12), (-0.1, 1, 0.18)), "l": ((0.7, -0.8, -0.35), (0.5, -0.6, 0.1)), "move": (0, 0.1, -0.05)},
        8: {"hips": (3, 0, 9), "chest": (13, -3, 28), "head": (-6, 0, -28), "hat": (6, 0, 0), "back": (14, 0, 0),
               "r": ((0.28, 1, 0.05), (-0.05, 1, 0.12)), "l": ((0.7, -0.7, -0.5), (0.5, -0.4, -0.2)), "move": (0, 0.08, -0.04)},
        12: {},
    },
    # Overarm lob: right arm far up and behind, then whipped down across the body.
    "throw": {
        4: {"hips": (-6, 0, -16), "chest": (-20, 12, -30), "head": (8, 0, 26), "hat": (12, 0, 0), "back": (-14, 0, 0),
               "r": ((0.55, -0.5, 0.85), (0.1, -0.75, 0.75)), "l": ((0.35, 0.95, 0.25), (0.0, 1, 0.35)), "move": (0, -0.09, -0.04)},
        6: {"hips": (4, 0, 6), "chest": (10, 0, 10), "head": (-4, 0, -10), "hat": (-10, 0, 0), "back": (18, 0, 0),
               "r": ((0.35, 0.45, 1), (0.05, 0.9, 0.7)), "l": ((0.8, 0.2, -0.3), (0.4, 0.5, 0)), "move": (0, 0.06, 0.02)},
        8: {"hips": (8, 0, 16), "chest": (26, -8, 30), "head": (-14, 0, -26), "hat": (-20, 0, 0), "back": (30, 0, 0),
               "r": ((0.1, 1, -0.1), (-0.5, 0.9, -0.45)), "l": ((0.75, -0.8, 0.0), (0.4, -0.7, 0.3)), "move": (0, 0.12, -0.07)},
        10: {"hips": (5, 0, 10), "chest": (18, -5, 20), "head": (-8, 0, -18), "hat": (6, 0, 0), "back": (12, 0, 0),
               "r": ((0.2, 0.9, -0.4), (-0.4, 0.7, -0.6)), "l": ((0.75, -0.5, -0.4), (0.4, -0.4, -0.2)), "move": (0, 0.08, -0.05)},
        14: {},
    },
    # Both fists overhead, rise, then crash down in front.
    "slam": {
        5: {"hips": (-8, 0, 0), "chest": (-18, 0, 0), "head": (-6, 0, 0), "hat": (14, 0, 0), "back": (-10, 0, 0),
               "r": ((0.6, -0.1, 1), (-0.25, -0.15, 1)), "l": ((0.6, -0.1, 1), (-0.25, -0.15, 1)), "move": (0, -0.05, 0.08)},
        7: {"hips": (-9, 0, 0), "chest": (-20, 0, 0), "head": (-8, 0, 0), "hat": (10, 0, 0), "back": (-8, 0, 0),
               "r": ((0.6, -0.2, 1), (-0.25, -0.25, 1)), "l": ((0.6, -0.2, 1), (-0.25, -0.25, 1)), "move": (0, -0.05, 0.1)},
        9: {"hips": (14, 0, 0), "chest": (32, 0, 0), "head": (-22, 0, 0), "hat": (-24, 0, 0), "back": (40, 0, 0),
               "r": ((0.35, 1, -0.25), (-0.1, 0.8, -0.6)), "l": ((0.35, 1, -0.25), (-0.1, 0.8, -0.6)), "move": (0, 0.08, -0.15)},
        12: {"hips": (12, 0, 0), "chest": (27, 0, 0), "head": (-18, 0, 0), "hat": (8, 0, 0), "back": (18, 0, 0),
               "r": ((0.42, 1, -0.2), (0.0, 0.8, -0.55)), "l": ((0.42, 1, -0.2), (0.0, 0.8, -0.55)), "move": (0, 0.07, -0.13)},
        16: {},
    },
    # Gather at the chest, then hold both palms high while the spell pours.
    "channel": {
        4: {"hips": (4, 0, 0), "chest": (10, 0, 0), "head": (10, 0, 0), "hat": (-6, 0, 0), "back": (6, 0, 0),
               "r": ((0.9, -0.35, -0.3), (-0.85, 0.9, 0.3)), "l": ((0.9, -0.35, -0.3), (-0.85, 0.9, 0.3)), "move": (0, -0.03, -0.06)},
        6: {"hips": (-4, 0, 0), "chest": (-14, 0, 0), "head": (-6, 0, 0), "hat": (14, 0, 0), "back": (20, 0, 0),
               "r": ((0.85, 0.5, 0.6), (0.35, 0.55, 1)), "l": ((0.85, 0.5, 0.6), (0.35, 0.55, 1)), "move": (0, 0.03, 0.05)},
        10: {"hips": (-3, 0, 3), "chest": (-11, 0, 4), "head": (-6, 0, 0), "hat": (6, 0, 0), "back": (28, 0, 0),
               "r": ((0.95, 0.5, 0.5), (0.45, 0.6, 0.95)), "l": ((0.8, 0.5, 0.7), (0.3, 0.5, 1)), "move": (0, 0.03, 0.04)},
        13: {"hips": (-4, 0, -3), "chest": (-13, 0, -4), "head": (-6, 0, 0), "hat": (10, 0, 0), "back": (22, 0, 0),
               "r": ((0.8, 0.5, 0.7), (0.3, 0.5, 1)), "l": ((0.95, 0.5, 0.5), (0.45, 0.6, 0.95)), "move": (0, 0.03, 0.05)},
        18: {},
    },
}


def _direction(v, s):
    return Vector((v[0] * s, -v[1], v[2])).normalized()


def _pose(bones, pose):
    """Turns per bone, measured in body axes on top of the parent's turn."""
    turns = {name: Quaternion() for name in bones.keys()}
    for name in ("hips", "chest", "head", "hat", "back"):
        if name in pose:
            lean, roll, twist = (radians(a) for a in pose[name])
            turns[name] = Euler((lean, roll, twist), "XYZ").to_quaternion()
    for end, s in (("l", 1), ("r", -1)):
        if end in pose:
            upper, lower = (_direction(v, s) for v in pose[end])
            rest = [(bones[n + end].tail_local - bones[n + end].head_local) for n in ("arm_", "fore_")]
            turns["arm_" + end] = rest[0].rotation_difference(upper)
            turns["fore_" + end] = rest[1].rotation_difference(turns["arm_" + end].inverted() @ lower)
    return turns


def add_clips(rig):
    bpy.context.scene.render.fps = FPS
    rig.animation_data_create()
    bones = rig.data.bones
    for clip, keys in CLIPS.items():
        action = bpy.data.actions.new(clip)
        action.use_fake_user = True
        rig.animation_data.action = action
        for frame, pose in {0: {}, **keys}.items():
            for name, turn in _pose(bones, pose).items():
                pb = rig.pose.bones[name]
                rest = bones[name].matrix_local.to_quaternion()
                pb.rotation_quaternion = rest.inverted() @ turn @ rest
                pb.keyframe_insert("rotation_quaternion", frame=frame)
            x, front, up = pose.get("move", (0, 0, 0))
            hips = rig.pose.bones["hips"]
            hips.location = bones["hips"].matrix_local.to_quaternion().inverted() @ Vector((x, -front, up))
            hips.keyframe_insert("location", frame=frame)
        for curve in action.fcurves:
            for key in curve.keyframe_points:
                key.interpolation = "LINEAR" if 2 < key.co.x < 9 else "BEZIER"
                key.handle_left_type = key.handle_right_type = "AUTO_CLAMPED"
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = (0, 0, 0)


def attach(obj, rig, vertex_bones):
    for name in rig.data.bones.keys():
        group = obj.vertex_groups.new(name=name)
        group.add([i for i, b in enumerate(vertex_bones) if b == name], 1.0, "REPLACE")
    obj.parent = rig
    obj.modifiers.new("rig", "ARMATURE").object = rig
