"""Convert an FBX (or glTF) file to GLB with Blender.

Usage:
    blender --background --factory-startup --python tools/fbx_to_glb.py -- \
        IN.fbx OUT.glb [--texture TEX.png] [--zup] [--inspect] \
        [--skeleton RIG.glb] [--clip NAME] [--material-name NAME] \
        [--drop-material NAME] [--scale FACTOR] [--join]

IN can also be a .gltf or .glb file.

--texture  assign TEX.png as base color of every material and embed it in the
           GLB. Without it, the GLB has no textures, and Defold's glTF
           materials then ignore any base color texture set on the model.
--zup      keep Blender's Z-up axes instead of converting to glTF's Y-up.
           For Defold scenes laid out on the XY plane: the
           character stands along +Z and faces -Y.
--inspect  print the imported scene and exit without exporting.
--skeleton move the meshes and clips onto the armature of RIG.glb (whose own
           are dropped), so all characters and clips have the very same
           skeleton, down to the order of the bones. The bones must have the same names and rest pose.
--clip     export only the skeleton and this one of the file's clips, named
           after OUT.glb.
--material-name  rename the (single) material, so characters can swap
           meshes in Defold, which binds materials by name.
--drop-material  delete the faces with this material (e.g. see-through glass,
           which would need a material of its own).
--scale    make the model FACTOR times as big, for packs that aren't in
           meters. Use the same factor for characters and their clips.
--join     join all meshes into one. Static props made of parts (a car and
           its wheels) also get their lowest point at z = 0.

Rotation and scale of top-level objects are applied, so the GLB root has an
identity transform and units are meters.
"""
import os
import sys

import bmesh
import bpy
from mathutils import Matrix


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    inspect = "--inspect" in argv
    zup = "--zup" in argv
    def take(flag):
        if flag not in argv:
            return None
        i = argv.index(flag)
        value = argv[i + 1]
        del argv[i:i + 2]
        return value
    texture = take("--texture")
    skeleton = take("--skeleton")
    clip = take("--clip")
    drop_material = take("--drop-material")
    material_name = take("--material-name")
    scale = float(take("--scale") or 1)
    join = "--join" in argv
    paths = [a for a in argv if not a.startswith("--")]
    if len(paths) < 1 or (not inspect and len(paths) < 2):
        sys.exit("usage: ... -- IN.fbx OUT.glb [--texture TEX.png] [--zup] [--inspect]"
                 " [--skeleton RIG.glb] [--clip NAME] [--material-name NAME]"
                 " [--drop-material NAME] [--scale FACTOR] [--join]")
    return (paths[0], (paths[1] if len(paths) > 1 else None), texture, zup, inspect,
            skeleton, clip, drop_material, material_name, scale, join)


def set_materials(texture):
    """Replace the materials' image textures with TEX.png, or drop them
    (the FBX paths are broken) and leave the texture to the game."""
    img = bpy.data.images.load(texture, check_existing=True) if texture else None
    for mat in bpy.data.materials:
        mat.use_nodes = True
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue
        for n in [n for n in nodes if n.type == "TEX_IMAGE"]:
            nodes.remove(n)
        if img:
            tex = nodes.new("ShaderNodeTexImage")
            tex.image = img
            links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        # Flat-shaded palette textures: no metal, matte surface.
        bsdf.inputs["Metallic"].default_value = 0.0
        bsdf.inputs["Roughness"].default_value = 1.0


def action_fcurves(action):
    """All F-curves of an action (Blender 4.4+ layered actions, or legacy)."""
    if hasattr(action, "layers"):
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    yield from bag.fcurves
    else:
        yield from action.fcurves


def scale_bone_locations(action, factor):
    """Rescale pose-bone location keys. transform_apply rescales the rest
    pose but not the animation, whose translations are in the old units."""
    for fc in action_fcurves(action):
        if fc.data_path.startswith("pose.bones[") and fc.data_path.endswith(".location"):
            for kp in fc.keyframe_points:
                kp.co[1] *= factor
                kp.handle_left[1] *= factor
                kp.handle_right[1] *= factor
            fc.update()


def import_fbx(path):
    bpy.ops.import_scene.fbx(
        filepath=path,
        automatic_bone_orientation=False,
        ignore_leaf_bones=True,
    )


def import_model(path):
    if path.lower().endswith((".gltf", ".glb")):
        # "BLENDER" keeps the file's bone axes, so they're the same in every file.
        bpy.ops.import_scene.gltf(filepath=path, bone_heuristic="BLENDER",
                                  disable_bone_shape=True)
    else:
        import_fbx(path)


def scale_model(factor):
    """Scale about the origin."""
    for ob in bpy.data.objects:
        if ob.parent is None:
            ob.matrix_world = Matrix.Scale(factor, 4) @ ob.matrix_world
    bpy.context.view_layer.update()


def join_meshes():
    armature = next((ob for ob in bpy.data.objects if ob.type == "ARMATURE"), None)
    meshes = [ob for ob in bpy.data.objects if ob.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for ob in meshes:
        if armature:
            if not any(mod.type == "ARMATURE" for mod in ob.modifiers):
                sys.exit(f"{ob.name} isn't skinned")
        else:
            world = ob.matrix_world.copy()
            ob.parent = None
            ob.matrix_world = world
        ob.select_set(True)
    # The biggest part gives the joined mesh its name.
    body = max(meshes, key=lambda ob: len(ob.data.vertices))
    bpy.context.view_layer.objects.active = body
    if len(meshes) > 1:
        bpy.ops.object.join()
    if armature:
        body.name = body.data.name = "Mesh"
        return
    for ob in [ob for ob in bpy.data.objects if ob != body]:
        bpy.data.objects.remove(ob)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    lowest = min(v.co.z for v in body.data.vertices)
    body.data.transform(Matrix.Translation((0, 0, -lowest)))
    body.data.update()


def drop_faces(material_name):
    dropped = 0
    for ob in [ob for ob in bpy.data.objects if ob.type == "MESH"]:
        index = ob.data.materials.find(material_name)
        if index < 0:
            continue
        mesh = bmesh.new()
        mesh.from_mesh(ob.data)
        faces = [f for f in mesh.faces if f.material_index == index]
        dropped += len(faces)
        bmesh.ops.delete(mesh, geom=faces, context="FACES")
        mesh.to_mesh(ob.data)
        mesh.free()
        ob.data.materials.pop(index=index)
    if not dropped:
        sys.exit(f"no faces with the material {material_name}")


def use_skeleton(path):
    old_objects, old_actions = set(bpy.data.objects), set(bpy.data.actions)
    old_arm = next(ob for ob in old_objects if ob.type == "ARMATURE")
    import_model(path)
    new_objects = set(bpy.data.objects) - old_objects
    new_arm = next(ob for ob in new_objects if ob.type == "ARMATURE")
    for ob in new_objects - {new_arm}:
        bpy.data.objects.remove(ob)
    clear_animation(new_arm)
    for action in set(bpy.data.actions) - old_actions:
        bpy.data.actions.remove(action)

    old_bones, new_bones = old_arm.data.bones, new_arm.data.bones
    if set(old_bones.keys()) != set(new_bones.keys()):
        sys.exit(f"bones differ: {sorted(set(old_bones.keys()) ^ set(new_bones.keys()))}")
    for bone in new_bones:
        a = old_arm.matrix_world @ old_bones[bone.name].matrix_local
        b = new_arm.matrix_world @ bone.matrix_local
        if max(abs(a[i][j] - b[i][j]) for i in range(3) for j in range(4)) > 0.001:
            sys.exit(f"the rest pose of {bone.name} differs")

    for ob in [o for o in old_objects if o.type == "MESH"]:
        world = ob.matrix_world.copy()
        ob.parent = new_arm
        ob.matrix_world = world
        for mod in ob.modifiers:
            if mod.type == "ARMATURE":
                mod.object = new_arm
    bpy.data.objects.remove(old_arm)


def clear_animation(armature):
    armature.animation_data_clear()
    for bone in armature.pose.bones:
        bone.matrix_basis = Matrix()


def keep_clip(name):
    armature = next(ob for ob in bpy.data.objects if ob.type == "ARMATURE")
    clip = bpy.data.actions.get(name)
    if clip is None:
        sys.exit(f"no clip {name}; there are {sorted(a.name for a in bpy.data.actions)}")
    clear_animation(armature)
    for ob in [ob for ob in bpy.data.objects if ob != armature]:
        bpy.data.objects.remove(ob)
    for action in [a for a in bpy.data.actions if a != clip]:
        bpy.data.actions.remove(action)
    data = armature.animation_data_create()
    data.action = clip
    data.action_slot = clip.slots[0]


def apply_root_transforms():
    scales = {}
    for ob in bpy.data.objects:
        if ob.type == "ARMATURE":
            s = ob.scale
            if abs(s.x - s.y) > 1e-6 or abs(s.x - s.z) > 1e-6:
                sys.exit(f"non-uniform armature scale on {ob.name}: {tuple(s)}")
            scales[ob.name] = s.x
    bpy.ops.object.select_all(action="DESELECT")
    for ob in bpy.data.objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = next(
        ob for ob in bpy.data.objects if ob.parent is None)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    done = set()
    for ob in bpy.data.objects:
        ad = ob.animation_data
        if ob.name in scales and ad and ad.action and ad.action not in done:
            scale_bone_locations(ad.action, scales[ob.name])
            done.add(ad.action)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # The clips' own rate: at another one, their ends fall between frames and
    # are cut off, so they don't loop well.
    bpy.context.scene.render.fps = 30


def report():
    print("=== scene report ===")
    print(f"unit scale: {bpy.context.scene.unit_settings.scale_length}")
    for ob in bpy.data.objects:
        line = f"{ob.type:9} {ob.name!r} parent={ob.parent.name if ob.parent else None} " \
               f"loc={tuple(round(v, 4) for v in ob.location)} " \
               f"rot={tuple(round(v, 4) for v in ob.rotation_euler)} " \
               f"scale={tuple(round(v, 4) for v in ob.scale)} " \
               f"dims={tuple(round(v, 4) for v in ob.dimensions)}"
        print(line)
        if ob.type == "MESH":
            me = ob.data
            print(f"          verts={len(me.vertices)} polys={len(me.polygons)} "
                  f"uv_layers={[uv.name for uv in me.uv_layers]} "
                  f"vgroups={len(ob.vertex_groups)} "
                  f"materials={[m.name if m else None for m in me.materials]} "
                  f"shape_keys={len(me.shape_keys.key_blocks) if me.shape_keys else 0}")
            for mod in ob.modifiers:
                print(f"          modifier {mod.type} {mod.name!r}")
        if ob.type == "ARMATURE":
            bones = ob.data.bones
            print(f"          bones={len(bones)} roots={[b.name for b in bones if b.parent is None]}")
    for mat in bpy.data.materials:
        imgs = []
        if mat.use_nodes:
            imgs = [n.image.filepath for n in mat.node_tree.nodes
                    if n.type == "TEX_IMAGE" and n.image]
        print(f"material {mat.name!r} images={imgs}")
    for act in bpy.data.actions:
        print(f"action {act.name!r} frames={tuple(act.frame_range)}")
    print("=== end report ===")


def main():
    (src, dst, texture, zup, inspect, skeleton, clip, drop_material, material_name,
     scale, join) = parse_args()
    clear_scene()
    import_model(src)
    if skeleton:
        use_skeleton(skeleton)
    if inspect:
        report()
        return
    if clip:
        keep_clip(clip)
    if drop_material:
        drop_faces(drop_material)
    if scale != 1:
        scale_model(scale)
    if join:
        join_meshes()
    apply_root_transforms()
    set_materials(texture)
    if material_name:
        used = {slot.material for ob in bpy.data.objects if ob.type == "MESH"
                for slot in ob.material_slots if slot.material}
        if len(used) != 1:
            sys.exit(f"--material-name needs exactly one material, found {len(used)}")
        for mat in bpy.data.materials:
            if mat not in used and mat.name == material_name:
                mat.name = material_name + "_unused"
        used.pop().name = material_name
    # Name the clip after the output file (FBX names it "Armature|<take>|BaseLayer").
    if len(bpy.data.actions) == 1:
        bpy.data.actions[0].name = os.path.splitext(os.path.basename(dst))[0]
    report()
    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format="GLB",
        export_yup=not zup,
        export_apply=False,
        export_skins=True,
        export_animations=True,
        export_materials="EXPORT",
        # The materials don't use vertex colors; don't ship them.
        export_vertex_color="NONE",
        export_all_vertex_colors=False,
    )
    print(f"exported {dst}")


main()
