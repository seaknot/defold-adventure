"""Cut a KayKit road tile into quarters for the irregular grid, with Blender.

Usage:
    blender --background --factory-startup --python tools/make_road_pieces.py -- \
        TILE.gltf OUT_DIR COUNT

Writes OUT_DIR/<tile>_0.glb to <tile>_<COUNT - 1>.glb. Quarter 0 is the tile's
+X +Y one, and the others follow counterclockwise. COUNT is 2 for tiles that
look the same turned by 180 degrees, else 4.

A quarter fills one cell (see Machi/levels/blocks/roads.lua): X and Y from -0.5
to 0.5, with the tile's center at -X -Y. It's turned so that all quarters lie
the same way. Z is in cells too, with the asphalt at 0.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix

ASPHALT = 0.07  # its height in the tile, which is 2 x 2


def main():
    src, out, count = sys.argv[sys.argv.index("--") + 1:]
    tile = os.path.splitext(os.path.basename(src))[0]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    source = next(ob for ob in bpy.data.objects if ob.type == "MESH")
    material = bpy.data.materials.new("M_ROAD")
    for q in range(int(count)):
        bm = bmesh.new()
        bm.from_mesh(source.data)
        bm.transform(Matrix.Rotation(-math.pi / 2 * q, 4, "Z") @ source.matrix_world)
        for normal in ((1, 0, 0), (0, 1, 0)):
            bmesh.ops.bisect_plane(
                bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5,
                plane_co=(0, 0, 0), plane_no=normal, clear_inner=True)
        bm.transform(Matrix.Translation((-0.5, -0.5, -ASPHALT)))
        name = f"{tile}_{q}"
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.clear()
        mesh.materials.append(material)
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(ob)
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.ops.export_scene.gltf(
            filepath=os.path.join(out, name + ".glb"), export_format="GLB",
            use_selection=True, export_yup=False, export_animations=False,
            export_vertex_color="NONE", export_all_vertex_colors=False)


main()
