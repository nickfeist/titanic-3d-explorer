"""Method A: take an anatomical body from MPFB, as arrays, and leave MPFB behind.

Only the hm08 base mesh, its shape targets, UV map and "game_engine" rig are used. All
are CC0 data inside the add-on. No separate asset pack is needed. See README.md for the
private Blender folder it runs from.
"""
import glob
import os

import bpy
import numpy as np

from part import Part


def available():
    import addon_utils
    try:
        addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)
        import bl_ext.user_default.mpfb  # noqa: F401
        return True
    except Exception as err:  # noqa: BLE001
        print("MPFB is not available:", err)
        return False


class Body:
    """whole: every vertex of the base mesh, helpers included, as one Part.
    masks: {vertex group: boolean mask}. joints: {bone: (head, tail)}. parents: {bone: parent}."""


def load(macro, details):
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.locationservice import LocationService
    from bl_ext.user_default.mpfb.services.targetservice import TargetService
    info = TargetService.get_default_macro_info_dict()
    info.update(macro)
    ob = HumanService.create_human(mask_helpers=False, detailed_helpers=True, extra_vertex_groups=True,
                                   feet_on_ground=True, macro_detail_dict=info)
    folder = LocationService.get_mpfb_data("targets")
    for name, weight in details.items():
        found = glob.glob(os.path.join(folder, "**", name + ".target.gz"), recursive=True)
        assert len(found) == 1, f"No single target called {name}: {found}"
        TargetService.load_target(ob, found[0], weight=weight, name=name)
    TargetService.bake_targets(ob)
    rig = HumanService.add_builtin_rig(ob, "game_engine")
    rig_bones = {b.name for b in rig.data.bones}

    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    turn = np.array([-1, -1, 1])   # MPFB faces -Y. Figures here face +Y.
    co = co.reshape(-1, 3) * turn
    uv_flat = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv_flat)
    uv_flat = uv_flat.reshape(-1, 2)
    names = [g.name for g in ob.vertex_groups]
    groups = {g: np.zeros(n) for g in names}
    for v in me.vertices:
        for g in v.groups:
            groups[names[g.group]][v.index] = g.weight
    floor = co[groups["body"] > 0][:, 2].min()
    co[:, 2] -= floor

    b = Body()
    b.whole = Part("body", co, [tuple(p.vertices) for p in me.polygons],
                   [[tuple(uv_flat[i]) for i in p.loop_indices] for p in me.polygons],
                   {k: w for k, w in groups.items() if k in rig_bones})
    b.masks = {k: w > 0 for k, w in groups.items() if k not in rig_bones}
    world = rig.matrix_world
    b.joints, b.parents = {}, {}
    for bone in rig.data.bones:
        ends = [np.array(world @ p) * turn - (0, 0, floor) for p in (bone.head_local, bone.tail_local)]
        b.joints[bone.name] = tuple(ends)
        b.parents[bone.name] = bone.parent.name if bone.parent else None
    for o in (ob, rig):
        bpy.data.objects.remove(o)
    return b
