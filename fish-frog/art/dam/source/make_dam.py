"""Build the junk-dam chunks: rectangular prisms (planks, crates, bricks,
slabs) mashed together, each block tinted a mossy green or a trashy
brown/rust/faded-plastic colour in its vertex colours.

Every variant is one joined mesh with its origin at the bottom centre, about
1.6 m across before scaling, so the Terrain3D Instancer and the Dam brush
(addons/dam_brush) can scale it up or down. Colour is in COLOR_0; the Godot
side uses assets/materials/dam.tres (two-tone, vertex palette on).

Run from the project root:
  blender -b --python art/dam/source/make_dam.py -- art/dam/source/dam.blend art/dam
"""
import math
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

out_blend, out_dir = sys.argv[sys.argv.index("--") + 1:][:2]

# Mossy greens are the main tone; the junk colours are mixed in. These are
# display (sRGB) colours, bright because the two-tone light darkens a lot.
GREENS = [
    (0.36, 0.55, 0.22),  # algae
    (0.47, 0.62, 0.25),  # moss
    (0.58, 0.66, 0.30),  # olive
    (0.28, 0.45, 0.24),  # dark weed
    (0.62, 0.72, 0.40),  # pale lichen
]
JUNK = [
    (0.55, 0.40, 0.25),  # waterlogged wood
    (0.45, 0.36, 0.25),  # mud
    (0.72, 0.40, 0.20),  # rust
    (0.35, 0.55, 0.70),  # faded blue plastic
    (0.80, 0.78, 0.66),  # dirty white
    (0.58, 0.58, 0.52),  # grey concrete
    (0.78, 0.66, 0.28),  # mustard tarp
    (0.75, 0.47, 0.50),  # faded pink plastic
]

# name: (seed, footprint x, footprint z (depth), height, block count, shape)
VARIANTS = {
    "dam_heap": (11, 1.3, 0.9, 0.8, 60, "heap"),
    "dam_wall": (23, 2.0, 0.6, 0.7, 70, "wall"),
    "dam_lump": (37, 0.8, 0.7, 0.55, 34, "heap"),
    "dam_stack": (51, 0.9, 0.7, 1.2, 55, "stack"),
}


def block_shape(rng):
    """A random prism's size: plank, crate, slab, brick or post."""
    kind = rng.choices(["plank", "crate", "slab", "brick", "post"],
                       weights=[3, 4, 3, 3, 0.6])[0]
    if kind == "plank":
        return Vector((rng.uniform(0.45, 0.85), rng.uniform(0.05, 0.09), rng.uniform(0.12, 0.22)))
    if kind == "crate":
        s = rng.uniform(0.25, 0.42)
        return Vector((s * rng.uniform(0.9, 1.2), s * rng.uniform(0.8, 1.0), s * rng.uniform(0.9, 1.2)))
    if kind == "slab":
        return Vector((rng.uniform(0.45, 0.7), rng.uniform(0.07, 0.12), rng.uniform(0.35, 0.55)))
    if kind == "brick":
        return Vector((rng.uniform(0.18, 0.28), rng.uniform(0.09, 0.13), rng.uniform(0.09, 0.14)))
    return Vector((rng.uniform(0.08, 0.12), rng.uniform(0.35, 0.6), rng.uniform(0.08, 0.12)))


def place(rng, shape, width, depth, height):
    """A point inside the variant's envelope, piled higher in the middle."""
    x = rng.uniform(-0.5, 0.5)
    z = rng.uniform(-0.5, 0.5)
    if shape == "wall":
        # Long and fairly even along x, thin in depth.
        crest = 1.0 - 0.35 * abs(2 * x) ** 2
        z *= 0.7
    elif shape == "stack":
        crest = 1.0 - 0.5 * (abs(2 * x) + abs(2 * z)) * 0.5
    else:
        crest = max(0.15, 1.0 - math.hypot(2 * x, 2 * z) * 0.75)
    y = rng.uniform(0.0, 1.0) ** 0.8 * crest * height
    return Vector((x * width, y, z * depth))


def build(name, seed, width, depth, height, count, shape):
    rng = random.Random(seed)
    bm = bmesh.new()
    color_layer = bm.loops.layers.color.new("Col")
    for i in range(count):
        size = block_shape(rng)
        at = place(rng, shape, width, depth, height)
        # Mostly lying flat-ish and knocked askew; posts lean, long pieces less.
        tilt = 0.45 if size.y > 0.3 else (0.18 if size.x > 0.45 else 0.32)
        rot = Euler((rng.uniform(-tilt, tilt), rng.uniform(-math.pi, math.pi),
                     rng.uniform(-tilt, tilt)), "YXZ")
        # Built y-up (Godot) then turned to Blender's z-up at the end.
        m = Matrix.Translation(at) @ rot.to_matrix().to_4x4() @ Matrix.Diagonal(size.to_4d())
        made = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
        base = rng.choice(GREENS) if rng.random() < 0.62 else rng.choice(JUNK)
        shade = rng.uniform(0.85, 1.12)
        # A byte colour layer: values are sRGB, made linear on glTF export.
        col = [min(1.0, c * shade) for c in base]
        faces = {f for v in made["verts"] for f in v.link_faces}
        for f in faces:
            # A little grime on the lower faces, so blocks read apart.
            dim = 0.8 if f.normal.y < -0.5 else 1.0
            for loop in f.loops:
                loop[color_layer] = (col[0] * dim, col[1] * dim, col[2] * dim, 1.0)

    # Sit the pile on y = 0, a little sunk so it beds into the ground.
    low = min(v.co.y for v in bm.verts)
    for v in bm.verts:
        v.co.y -= low + 0.05
    # Godot y-up → Blender z-up: (x, y, z) → (x, -z, y).
    bmesh.ops.transform(bm, matrix=Matrix.Rotation(math.radians(90), 4, "X"), verts=bm.verts)
    bm.normal_update()

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    # glTF export writes the active colour attribute as COLOR_0.
    mesh.color_attributes.active_color = mesh.color_attributes["Col"]
    mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
    for poly in mesh.polygons:
        poly.use_smooth = False
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mat = bpy.data.materials.get("Dam") or bpy.data.materials.new("Dam")
    mat.diffuse_color = (1, 1, 1, 1)
    mesh.materials.append(mat)
    return obj


bpy.ops.wm.read_factory_settings(use_empty=True)
objects = [build(name, *spec) for name, spec in VARIANTS.items()]
bpy.ops.wm.save_as_mainfile(filepath=bpy.path.abspath(out_blend))

for obj in objects:
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=f"{out_dir}/{obj.name}.glb",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_materials="PLACEHOLDER",
    )
    print("wrote", obj.name, tuple(round(d, 2) for d in obj.dimensions))
