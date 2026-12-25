"""Cut the real Boat Deck seen from the Grand Staircase windows into its own GLB.

The exterior is hidden while the player is indoors, so the room carries this
piece: decks, rails, lifeboats, davits and neighbouring houses, in ship space.
The entrance house itself is left out, because the room stands in its place.
Finishes stay on the exterior. scripts/world/deck_view.gd looks them up by name.

Rerun after rebuilding titanic_exterior, boat_deck_details or ship_detail:

  blender --background --factory-startup --python-exit-code 1 \
      --python tools/blender/build_deck_view.py
"""
import json
import os

import bmesh
import bpy

MODELS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "models")
SOURCES = ("exterior/titanic_exterior.glb", "props/boat_deck_details.glb", "props/ship_detail.glb")
OUT = os.path.abspath(os.path.join(MODELS, "interiors", "staircase_deck_view.glb"))

INNER_X = 5.40                      # just inside the room's panes, so nothing nearer can be seen
FLOOR_Y, TOP_Y = 17.3, 27.0
FORE_Z, AFT_Z = -80.0, 12.0
HOUSE_X, HOUSE_Z = 5.75, (-49.95, -41.1)
SKIP = ("Hull", "SternGear", "Anchors", "Masts", "Superstructure")
# Rope and canvas lashings are far denser than a view through glass needs.
THIN = {"Hemp": .3, "BoundCanvas": .25, "BoatCanvas": .5, "davit_iron": .5, "boat_trim": .6}


def crop(obj, deck):
    if obj.data.users > 1:
        obj.data = obj.data.copy()  # Seats and life preservers share one mesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.transform(obj.matrix_world)
    if deck:
        # Plates run right across the ship. Cut them at the house walls.
        for x in (-INNER_X, INNER_X):
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(x, 0, 0), plane_no=(1, 0, 0))
    drop = []
    for f in bm.faces:
        c = f.calc_center_median()
        x, y, z = abs(c.x), c.z, -c.y
        keep = x > INNER_X
        if not deck:
            in_house = x < HOUSE_X and HOUSE_Z[0] < z < HOUSE_Z[1]
            keep = keep and FLOOR_Y < y < TOP_Y and FORE_Z < z < AFT_Z and not in_house
        if not keep:
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    left = len(bm.faces)
    if left:
        bm.to_mesh(obj.data)
        obj.parent = None
        obj.matrix_world.identity()
    bm.free()
    return left


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    owner = {}
    for path in SOURCES:
        before = set(bpy.data.materials)
        bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, path))
        with open(os.path.join(MODELS, path), "rb") as file:
            size = int.from_bytes(file.read(20)[12:16], "little")
            named = {m["name"] for m in json.loads(file.read(size))["materials"]}
        for mat in set(bpy.data.materials) - before:
            if mat.name not in named:
                # The importer splits a finish in two where only some of its meshes carry colours.
                mat.user_remap(bpy.data.materials[mat.name.rsplit(".", 1)[0]])
                bpy.data.materials.remove(mat)
                continue
            # A renamed duplicate would silently pick up the wrong finish.
            assert mat.name not in owner, mat.name
            owner[mat.name] = path

    kept = []
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and not obj.name.startswith(SKIP) and crop(obj, obj.name == "BoatDeck"):
            kept.append(obj)
    for obj in list(bpy.data.objects):
        if obj not in kept:
            bpy.data.objects.remove(obj, do_unlink=True)

    # One mesh for each finish keeps draw calls few.
    for obj in kept:
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        if len(obj.data.materials) > 1:
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.separate(type="MATERIAL")
            bpy.ops.object.mode_set(mode="OBJECT")
    groups = {}
    for obj in bpy.data.objects:
        used = {p.material_index for p in obj.data.polygons}
        assert len(used) == 1, (obj.name, used)
        mat = obj.data.materials[used.pop()]
        ratio = THIN.get(mat.name)
        if ratio:
            mod = obj.modifiers.new("Thin", "DECIMATE")
            mod.ratio = ratio
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.data.materials.clear()
        obj.data.materials.append(mat)
        obj.data.polygons.foreach_set("material_index", [0] * len(obj.data.polygons))
        groups.setdefault(mat.name, []).append(obj)

    final, tris = [], 0
    for name, objs in sorted(groups.items()):
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objs:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        whole = bpy.context.view_layer.objects.active
        whole.name = whole.data.name = "View_" + name.replace(".", "_").replace(" ", "_")
        final.append(whole)
        count = sum(len(p.vertices) - 2 for p in whole.data.polygons)
        tris += count
        print(f"[deck_view] {name}: {count}")
    for mat in bpy.data.materials:
        # Names only. Textures already live with the exterior.
        mat.use_nodes = True
        mat.node_tree.nodes.clear()
        end = mat.node_tree.nodes.new("ShaderNodeOutputMaterial")
        bsdf = mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
        mat.node_tree.links.new(bsdf.outputs[0], end.inputs[0])
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=True, export_materials="EXPORT")
    print(f"[deck_view] {tris} triangles, {os.path.getsize(OUT) // 1024} KiB")


main()
