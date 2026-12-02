"""Cut the mountain / tarn / waterfall massif out of twin-peaks.blend.

Run: blender -b twin-peaks.blend --python cut_mountain.py -- OUT.blend OUT.glb
"""
import sys
import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

out_blend, out_glb = sys.argv[sys.argv.index("--") + 1:][:2]

# The island base: everything under and around the mountains.
DROP = ["Sea level", "Seabed-col", "Beach-col", "Lowland grass-col"]
# Loose parts lying wholly east of this line are foothill and rock scraps out in the forest.
EAST_CUTOFF = 120.0

def is_tree(o):
    return o.name[:2].isdigit()

# The source was saved in Edit Mode.
if bpy.context.object and bpy.context.object.mode != "OBJECT":
    bpy.ops.object.mode_set(mode="OBJECT")

for name in DROP:
    bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)

terrain = [o for o in bpy.data.objects if o.type == "MESH" and not is_tree(o)]

# Remove the loose parts that lie wholly east of the cutoff.
for o in terrain:
    bm = bmesh.new()
    bm.from_mesh(o.data)
    seen, doomed = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        island, stack = [], [v]
        seen.add(v)
        while stack:
            a = stack.pop()
            island.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    stack.append(b)
        if min((o.matrix_world @ a.co).x for a in island) >= EAST_CUTOFF:
            doomed.extend(island)
    if doomed:
        print(f"{o.name}: removing {len(doomed)} verts east of x={EAST_CUTOFF}")
        bmesh.ops.delete(bm, geom=doomed, context="VERTS")
        bm.to_mesh(o.data)
    bm.free()

# Keep a tree only if it stands on the terrain that is left.
trees = [o for o in bpy.data.objects if is_tree(o) and o.type == "EMPTY" and o.parent is None]
ground = []
for o in terrain:
    if o.name == "Tarn cascade and estuary" or not o.data.polygons:
        continue
    mw = o.matrix_world
    verts = [mw @ v.co for v in o.data.vertices]
    ground.append(BVHTree.FromPolygons(verts, [p.vertices for p in o.data.polygons]))

kept = dropped = 0
for t in trees:
    origin = t.matrix_world.translation + Vector((0, 0, 3))
    on_ground = any(
        (hit := g.ray_cast(origin, Vector((0, 0, -1)), 6.0))[0] is not None for g in ground
    )
    if on_ground:
        kept += 1
        continue
    dropped += 1
    for c in list(t.children_recursive):
        bpy.data.objects.remove(c, do_unlink=True)
    bpy.data.objects.remove(t, do_unlink=True)
print(f"trees kept={kept} dropped={dropped}")

bpy.data.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=out_blend, compress=True, copy=False)

bpy.ops.export_scene.gltf(
    filepath=out_glb,
    export_format="GLB",
    export_cameras=False,
    export_lights=False,
)
