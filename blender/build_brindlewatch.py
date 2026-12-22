"""Build the Brindlewatch village and Mossfang Glade set in Blender 4.5.

Run headless:
  blender.exe -b -P blender/build_brindlewatch.py

Outputs:
  blender/brindlewatch.blend                 editable source, textures packed
  assets/world/brindlewatch_set.glb          textured runtime set for Godot
  renders/blender_brindlewatch.png           workbench preview

The set uses CC0 textures and prop models from Poly Haven (assets/kit).
Units are metres. Godot (x, y, z) maps to Blender (x, -z, y), after the
glTF Y-up conversion. Meshes whose name starts with COL_ get trimesh
collision in Godot; VIS_ meshes are visual only.
"""

import math
import os
import random
import sys

import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KIT = os.path.join(ROOT, "assets", "kit")
TEX = os.path.join(KIT, "textures")
MODELS = os.path.join(KIT, "models")
BLEND = os.path.join(ROOT, "blender", "brindlewatch.blend")
GLB = os.path.join(ROOT, "assets", "world", "brindlewatch_set.glb")
RENDER = os.path.join(ROOT, "renders", "blender_brindlewatch.png")
LOG = os.path.join(ROOT, "proof", "blender_brindlewatch.log")

os.makedirs(os.path.dirname(GLB), exist_ok=True)
os.makedirs(os.path.dirname(RENDER), exist_ok=True)
os.makedirs(os.path.dirname(LOG), exist_ok=True)


def log(message):
    print("[brindlewatch] " + str(message), flush=True)
    with open(LOG, "a", encoding="utf-8") as handle:
        handle.write(str(message) + "\n")


if os.path.exists(LOG):
    os.remove(LOG)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"


def g(x, y, z):
    """Godot world point to Blender point."""
    return Vector((x, -z, y))


def rot_y(local, yaw_deg):
    """Rotate a local Godot offset around +Y, then convert to Blender."""
    a = math.radians(yaw_deg)
    return Vector((local[0] * math.cos(a) + local[2] * math.sin(a),
                   local[1],
                   -local[0] * math.sin(a) + local[2] * math.cos(a)))


# ------------------------------------------------------------------ materials

def image(name):
    path = os.path.join(TEX, name)
    if not os.path.exists(path):
        raise RuntimeError("missing CC0 texture: " + path)
    img = bpy.data.images.load(path, check_existing=True)
    img.pack()
    return img


def textured(name, diffuse, normal, tint=(1, 1, 1, 1), rough=0.86, uv_scale=0.35):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = tint
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.0
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = image(diffuse)
    tex.interpolation = "Linear"
    tex.extension = "REPEAT"
    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if normal:
        ntex = nodes.new("ShaderNodeTexImage")
        ntex.image = image(normal)
        ntex.image.colorspace_settings.name = "Non-Color"
        nmap = nodes.new("ShaderNodeNormalMap")
        nmap.inputs["Strength"].default_value = 0.7
        links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def plain(name, color, rough=0.7, metallic=0.0, emission=None, strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = (*color, 1.0)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    return mat


MAT = {
    "grass": textured("CC0 | grass rock", "aerial_grass_rock_Diffuse_1k.jpg",
                      "aerial_grass_rock_nor_gl_1k.jpg", (0.72, 0.82, 0.62, 1), 0.95),
    "cobble": textured("CC0 | cobblestone", "cobblestone_floor_08_Diffuse_1k.jpg",
                       "cobblestone_floor_08_nor_gl_1k.jpg", (0.86, 0.82, 0.72, 1), 0.9),
    "mud": textured("CC0 | mud and leaves", "brown_mud_leaves_01_Diffuse_1k.jpg",
                    "brown_mud_leaves_01_nor_gl_1k.jpg", (0.9, 0.78, 0.6, 1), 0.98),
    "sand": textured("CC0 | packed sand", "sand_01_Diffuse_1k.jpg",
                     "sand_01_nor_gl_1k.jpg", (0.92, 0.82, 0.64, 1), 0.92),
    "wood": textured("CC0 | brown planks", "brown_planks_05_Diffuse_1k.jpg",
                     "brown_planks_05_nor_gl_1k.jpg", (0.9, 0.8, 0.66, 1), 0.82),
    "bark": textured("CC0 | brown bark", "bark_brown_02_Diffuse_1k.jpg",
                     "bark_brown_02_nor_gl_1k.jpg", (0.8, 0.72, 0.6, 1), 0.95),
    "thatch": textured("CC0 | straw thatch", "sand_01_Diffuse_1k.jpg",
                       "sand_01_nor_gl_1k.jpg", (1.0, 0.76, 0.42, 1), 0.98),
    "plaster": textured("CC0 | plaster sand", "sand_01_Diffuse_1k.jpg",
                        "sand_01_nor_gl_1k.jpg", (1.0, 0.94, 0.82, 1), 0.9),
    "stone": textured("CC0 | stone", "aerial_grass_rock_Diffuse_1k.jpg",
                      "aerial_grass_rock_nor_gl_1k.jpg", (0.72, 0.76, 0.72, 1), 0.94),
    "dark": plain("Wood | dark", (0.10, 0.065, 0.038), 0.8),
    "metal": plain("Metal | iron", (0.30, 0.32, 0.33), 0.4, 0.7),
    "brass": plain("Metal | brass", (0.62, 0.42, 0.15), 0.35, 0.75),
    "ember": plain("Light | ember", (1.0, 0.35, 0.08), 0.4, 0.0, (1.0, 0.30, 0.05), 5.0),
    "leaf": plain("Foliage | deep green", (0.12, 0.26, 0.13), 0.9),
    "teal": plain("Cloth | teal", (0.08, 0.28, 0.26), 0.85),
}

# ------------------------------------------------------------------- geometry

OBJECTS = []


def uv_project(mesh, scale):
    layer = mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in poly.loop_indices:
            co = mesh.vertices[mesh.loops[loop].vertex_index].co
            if az >= ax and az >= ay:
                u, v = co.x, co.y
            elif ax >= ay:
                u, v = co.y, co.z
            else:
                u, v = co.x, co.z
            layer.data[loop].uv = (u * scale, v * scale)


def mesh_object(name, verts, faces, material, uv=0.4, collide=False, smooth=False):
    mesh = bpy.data.meshes.new(name + "Mesh")
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.validate()
    mesh.update()
    if uv > 0:
        uv_project(mesh, uv)
    mesh.materials.append(material)
    obj = bpy.data.objects.new(("COL_" if collide else "VIS_") + name, mesh)
    scene.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = smooth
    OBJECTS.append(obj)
    return obj


def box(name, center, size, mat_key, yaw=0.0, uv=0.5, collide=True):
    c = Vector(center)
    # size = (width, height, depth) in Godot axes. Blender horizontal Y is depth; Z is height.
    hx, hy, hz = size[0] * 0.5, size[2] * 0.5, size[1] * 0.5
    a = math.radians(yaw)
    verts = []
    for yy in (-hy, hy):
        for xx, zz in ((-hx, -hz), (hx, -hz), (hx, hz), (-hx, hz)):
            x = xx * math.cos(a) - yy * math.sin(a)
            y = xx * math.sin(a) + yy * math.cos(a)
            verts.append(c + Vector((x, y, zz)))
    faces = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2),
             (2, 6, 7, 3), (3, 7, 4, 0)]
    return mesh_object(name, verts, faces, MAT[mat_key], uv, collide)


def disc(name, center, radius, segments, mat_key, y=0.04, uv=0.16, collide=False, jitter=0.0):
    center = Vector(center)
    verts = []
    for i in range(segments):
        a = 2 * math.pi * i / segments
        r = radius * (1.0 + (random.uniform(-jitter, jitter) if jitter else 0.0))
        verts.append(center + Vector((math.cos(a) * r, math.sin(a) * r, 0)))
    faces = [tuple(range(segments - 1, -1, -1))]
    return mesh_object(name, verts, faces, MAT[mat_key], uv, collide)


def cylinder(name, center, radius, height, mat_key, segments=20, uv=0.5, collide=True,
             top_radius=None, smooth=True):
    c = Vector(center)
    r0 = top_radius if top_radius is not None else radius
    lo, hi = [], []
    for i in range(segments):
        a = 2 * math.pi * i / segments
        lo.append(c + Vector((math.cos(a) * radius, math.sin(a) * radius, -height * 0.5)))
        hi.append(c + Vector((math.cos(a) * r0, math.sin(a) * r0, height * 0.5)))
    verts = lo + hi
    faces = []
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((i, j, segments + j, segments + i))
    faces.append(tuple(range(segments - 1, -1, -1)))
    faces.append(tuple(range(segments, segments * 2)))
    return mesh_object(name, verts, faces, MAT[mat_key], uv, collide, smooth)


def cone(name, center, radius, height, mat_key, segments=20, uv=0.5, collide=True):
    c = Vector(center)
    verts = [c + Vector((0, 0, height * 0.5))]
    for i in range(segments):
        a = 2 * math.pi * i / segments
        verts.append(c + Vector((math.cos(a) * radius, math.sin(a) * radius, -height * 0.5)))
    faces = []
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((0, 1 + j, 1 + i))
    faces.append(tuple(range(segments, 0, -1)))
    return mesh_object(name, verts, faces, MAT[mat_key], uv, collide)


def boulder(name, center, radii, mat_key="stone", seed=1, collide=True, uv=0.18):
    rng = random.Random(seed)
    c = Vector(center)
    rings, segs = 6, 12
    verts = []
    for r in range(rings + 1):
        phi = -math.pi * 0.5 + math.pi * r / rings
        for s in range(segs):
            a = 2 * math.pi * s / segs
            wobble = 1.0 + rng.uniform(-0.10, 0.10)
            verts.append(c + Vector((math.cos(phi) * math.cos(a) * radii[0] * wobble,
                                     math.cos(phi) * math.sin(a) * radii[1] * wobble,
                                     math.sin(phi) * radii[2] * wobble)))
    faces = []
    for r in range(rings):
        for s in range(segs):
            ns = (s + 1) % segs
            a = r * segs + s
            b = r * segs + ns
            c2 = (r + 1) * segs + ns
            d = (r + 1) * segs + s
            faces.append((a, b, c2, d))
    return mesh_object(name, verts, faces, MAT[mat_key], uv, collide, True)


def group_box(group, name, local_center, size, mat_key, yaw=0.0, uv=0.5, collide=True):
    """Place a local Godot offset under a village root."""
    origin, root_yaw = group
    offset = rot_y(local_center, root_yaw)
    p = Vector(origin) + offset
    return box(name, g(p.x, p.y, p.z), size, mat_key, root_yaw + yaw, uv, collide)


# -------------------------------------------------------------------- terrain

log("build terrain from CC0 textures")
mesh_object("Ground", [g(-37.5, 0.012, 34), g(37.5, 0.012, 34),
                       g(37.5, 0.012, -99), g(-37.5, 0.012, -99)],
            [(0, 1, 2, 3)], MAT["grass"], 0.075)
disc("Plaza", g(0, 0.045, 14.5), 11.4, 56, "cobble", uv=0.32)
disc("PlazaInlay", g(0, 0.052, 14.5), 6.3, 48, "sand", uv=0.24)
disc("GladeMoss", g(0, 0.042, -64.0), 26.4, 56, "grass", uv=0.20)
disc("GladeHeart", g(0, 0.050, -64.0), 12.6, 48, "mud", uv=0.24)
# Trail is one long strip, with a slight width taper on the way south.
for i in range(14):
    z0 = 5.6 - i * 3.0
    width = 5.6 if z0 > -36 else 4.4
    box("Trail_%02d" % i, g(0, 0.044, z0 - 1.45), (width, 0.02, 3.02),
        "mud", 0, 0.28, False)
# Short spur into the village plaza.
box("PlazaPath", g(0, 0.046, 8.0), (5.2, 0.02, 6.5), "mud", 0, 0.28, False)

# -------------------------------------------------------------------- village

log("build four village huts")
huts = [
    ("HutNW", (-10.8, 0, 7.6), 25.0),
    ("HutNE", (10.8, 0, 8.0), -25.0),
    ("HutSW", (-10.0, 0, 22.6), 150.0),
    ("HutSE", (10.4, 0, 22.8), -150.0),
]
for index, (name, pos, yaw) in enumerate(huts):
    group = (pos, yaw)
    log("hut %s at %s yaw %.0f" % (name, str(pos), yaw))
    # Stone foot, plastered ring wall, broad thatch roof, timber trim.
    cylinder("COL_" + name + "_Foot", g(pos[0], 0.18, pos[2]), 3.0, 0.36,
             "stone", 18, 0.4, True)
    cylinder("COL_" + name + "_Wall", g(pos[0], 1.62, pos[2]), 2.68, 2.6,
             "plaster", 18, 0.35, True, 2.56)
    cone("COL_" + name + "_Roof", g(pos[0], 4.12, pos[2]), 3.66, 2.9,
         "thatch", 20, 0.28, True)
    cylinder("COL_" + name + "_Ridge", g(pos[0], 5.66, pos[2]), 0.38, 0.42,
             "wood", 10, 0.45, True)
    group_box(group, "HutDoor", (0, 1.12, 2.62), (1.10, 2.16, 0.22), "wood", 0, 0.7)
    group_box(group, "HutDoorLintel", (0, 2.32, 2.64), (1.46, 0.18, 0.28), "bark", 0, 0.7)
    group_box(group, "HutWindowL", (-1.55, 1.93, 2.24), (0.62, 0.64, 0.18), "dark", 28, 0.6)
    group_box(group, "HutWindowR", (1.55, 1.93, 2.24), (0.62, 0.64, 0.18), "dark", -28, 0.6)
    group_box(group, "HutBeamL", (-2.34, 1.55, 2.02), (0.22, 2.6, 0.24), "bark", 20, 0.8)
    group_box(group, "HutBeamR", (2.34, 1.55, 2.02), (0.22, 2.6, 0.24), "bark", -20, 0.8)
    group_box(group, "HutChimney", (1.54, 4.45, -0.75), (0.64, 1.9, 0.64), "stone", 0, 0.6)
    group_box(group, "HutBanner", (-2.82, 3.35, 1.96), (0.62, 1.15, 0.06), "teal", 0, 0.5, False)

log("build gate, board, supply, smithy")
# North gate at z=5.4.
for side in (-1, 1):
    box("COL_GatePost%d" % side, g(3.5 * side, 2.3, 5.4), (0.64, 4.6, 0.64),
        "bark", 0, 0.8)
    for p in range(4):
        x = side * (4.5 + p * 1.08)
        box("COL_Palisade%d_%d" % (side, p), g(x, 1.45, 5.4), (0.94, 2.9, 0.42),
            "wood", 0, 0.8)
        cone("COL_PalisadeTip%d_%d" % (side, p), g(x, 3.18, 5.4), 0.48, 0.62,
             "wood", 6, 0.8)
box("COL_GateBeam", g(0, 4.5, 5.4), (9.0, 0.6, 0.74), "bark", 0, 0.8)
box("VIS_GateSign", g(0, 4.36, 5.84), (4.2, 0.74, 0.10), "wood", 0, 0.6, False)
box("VIS_GateBannerL", g(-3.5, 3.15, 5.79), (0.78, 1.7, 0.06), "teal", 0, 0.4, False)
box("VIS_GateBannerR", g(3.5, 3.15, 5.79), (0.78, 1.7, 0.06), "mud", 0, 0.4, False)

# Quest board, matched to the QuestBoard interactable at (-4.6, 0, 9.0).
for side in (-1, 1):
    box("COL_BoardPost%d" % side, g(-4.6 + 1.26 * side, 1.48, 9.0), (0.26, 3.0, 0.26),
        "bark", 0, 0.8)
box("COL_BoardPanel", g(-4.6, 1.95, 9.0), (2.98, 1.74, 0.18), "wood", 0, 0.7)
box("COL_BoardRoof", g(-4.6, 2.95, 9.16), (3.56, 0.22, 0.88), "bark", 0, 0.6)
box("VIS_NoticeA", g(-5.48, 2.16, 9.105), (0.46, 0.6, 0.03), "sand", 3, 0.8, False)
box("VIS_NoticeB", g(-4.72, 2.02, 9.105), (0.52, 0.68, 0.03), "sand", -2, 0.8, False)
box("VIS_NoticeC", g(-3.92, 2.2, 9.105), (0.44, 0.54, 0.03), "sand", 2, 0.8, False)
box("VIS_BoardSeal", g(-4.72, 1.8, 9.12), (0.12, 0.12, 0.04), "ember", 45, 0.5, False)
box("VIS_BoardLantern", g(-3.0, 2.9, 9.1), (0.28, 0.34, 0.28), "ember", 0, 0.4, False)

# Supply chest at (4.6, 0, 9.0).
box("COL_ChestBase", g(4.6, 0.48, 9.0), (1.7, 0.86, 1.04), "wood", 0, 0.7)
box("COL_ChestLid", g(4.6, 0.99, 9.0), (1.86, 0.28, 1.16), "bark", -3, 0.7)
for side in (-1, 1):
    box("VIS_ChestBand%d" % side, g(4.6 + 0.56 * side, 0.57, 9.0), (0.13, 0.98, 1.08),
        "brass", 0, 0.5, False)
box("VIS_ChestLock", g(4.6, 0.91, 9.54), (0.24, 0.3, 0.16), "brass", 0, 0.5, False)
box("COL_SupplyCrate", g(5.85, 0.26, 9.22), (0.72, 0.52, 0.58), "wood", 15, 0.8)
cylinder("COL_SupplySack", g(3.35, 0.3, 9.3), 0.32, 0.6, "sand", 9, 0.7)

# Smithy at (-11.2, 0, 15.0), root yaw 90. Local +Z faces the plaza.
smithy = ((-11.2, 0, 15.0), 90.0)
group_box(smithy, "ForgeBase", (0, 0.62, -0.15), (3.5, 1.26, 2.55), "stone", 0, 0.5)
group_box(smithy, "ForgeTop", (0, 1.32, -0.15), (3.66, 0.2, 2.7), "dark", 0, 0.5)
group_box(smithy, "ForgeCoals", (0.25, 1.44, 0.05), (1.72, 0.14, 1.28), "ember", 0, 0.4, False)
group_box(smithy, "Chimney", (-1.02, 2.08, -0.88), (1.02, 3.4, 1.02), "stone", 0, 0.45)
group_box(smithy, "ChimneyCap", (-1.02, 3.86, -0.88), (1.34, 0.24, 1.34), "dark", 0, 0.5)
group_box(smithy, "Canopy", (0, 3.1, 0.25), (4.5, 0.2, 3.4), "bark", 0, 0.6, True)
for side in (-1, 1):
    group_box(smithy, "CanopyPost%d" % side, (2.0 * side, 1.55, 1.6), (0.22, 3.1, 0.22),
              "bark", 0, 0.8)
group_box(smithy, "AnvilStump", (1.85, 0.31, 2.12), (0.98, 0.62, 0.98), "bark", 0, 0.8)
group_box(smithy, "AnvilBase", (1.85, 0.76, 2.12), (0.54, 0.3, 0.4), "metal", 0, 0.5, True)
group_box(smithy, "AnvilTop", (1.62, 0.98, 2.12), (1.2, 0.24, 0.46), "metal", 0, 0.5, True)
group_box(smithy, "TemperBarrel", (-2.2, 0.46, 2.1), (0.88, 0.92, 0.88), "wood", 0, 0.7)
group_box(smithy, "TemperWater", (-2.2, 0.93, 2.1), (0.66, 0.04, 0.66), "teal", 0, 0.4, False)
group_box(smithy, "QuenchBlade", (-2.2, 1.38, 2.1), (0.07, 1.1, 0.17), "metal", 18, 0.4, False)

# Village clutter and life.
for idx, (x, z, yaw) in enumerate([(-6.2, 18.8, 15), (6.4, 19.1, -20), (-2.4, 22.7, 80),
                                    (13.8, 11.4, -10), (-14.6, 20.2, 35)]):
    cylinder("COL_Barrel%d" % idx, g(x, 0.44, z), 0.38, 0.86, "wood", 12, 0.9)
    cylinder("VIS_BarrelBand%d" % idx, g(x, 0.67, z), 0.395, 0.10, "metal", 12, 0.6, False)
for idx, (x, z) in enumerate([(-6.0, 12.4), (5.3, 12.1), (-7.6, 23.6), (7.4, 24.4)]):
    box("VIS_Crate%d" % idx, g(x, 0.35, z), (0.9, 0.7, 0.9), "wood", 8 * idx - 10, 0.8, False)
    box("VIS_CrateLid%d" % idx, g(x, 0.73, z), (0.96, 0.06, 0.96), "bark", 8 * idx - 10, 0.7, False)
# Lantern posts.
for idx, (x, z) in enumerate([(-5.0, 18.6), (5.0, 18.6), (-2.2, 22.6), (2.2, 22.6)]):
    cylinder("COL_LanternPost%d" % idx, g(x, 0.95, z), 0.08, 1.9, "bark", 7, 1.0)
    box("VIS_Lantern%d" % idx, g(x, 2.05, z), (0.32, 0.38, 0.32), "ember", 0, 0.4, False)

# --------------------------------------------------------------- trail set

log("build trail landmarks")
# Fallen log across the trail. Vault anchor stays procedural in Godot.
fallen_log = cylinder("COL_FallenLog", g(0, 0.66, -18.0), 0.66, 13.0, "bark", 14, 0.8, True,
                       smooth=False)
fallen_log.rotation_euler[0] = math.radians(90)
for idx, off in enumerate([-4.2, -1.8, 2.4, 4.8]):
    cylinder("COL_LogStub%d" % idx, g(off, 1.24, -18.3), 0.16, 1.4, "bark", 7, 0.9,
             True, 0.30)
# Trail markers and stumps (the stumps are downloaded CC0 models).
for idx, (x, z) in enumerate([(-3.9, -9.0), (3.7, -22.0), (-4.2, -30.0)]):
    cylinder("COL_TrailPost%d" % idx, g(x, 1.0, z), 0.08, 2.0, "bark", 7, 1.0)
    box("VIS_TrailLantern%d" % idx, g(x, 2.12, z), (0.3, 0.36, 0.3), "ember", 0, 0.4, False)

# ------------------------------------------------------------------- glade

log("build glade arch, boulder ring and den")
# Arch at z=-36.5.
for side in (-1, 1):
    box("COL_ArchPillar%d" % side, g(3.5 * side, 2.16, -36.5), (1.0, 4.4, 1.0),
        "stone", 0, 0.35)
    boulder("COL_ArchMoss%d" % side, g(3.4 * side, 4.9, -36.5),
            (1.1, 0.55, 0.9), "stone", 10 + side, True, 0.3)
box("COL_ArchLintel", g(0, 4.55, -36.5), (8.6, 0.84, 1.12), "stone", 0, 0.35)
box("COL_ArchCap", g(0, 5.16, -36.5), (6.8, 0.44, 1.25), "dark", 0, 0.5)

# Ring of cliffs with an entrance facing the village (+Z).
ring_count = 26
for i in range(ring_count):
    a = 2 * math.pi * i / ring_count
    if abs(math.atan2(math.sin(a - math.pi * 0.5), math.cos(a - math.pi * 0.5))) < math.radians(19):
        continue
    radius = 31.5 + random.uniform(-0.8, 1.2)
    x, z = math.cos(a) * radius, -64.0 + math.sin(a) * radius
    sx = random.uniform(3.4, 4.4)
    sy = random.uniform(4.5, 7.4)
    sz = random.uniform(3.2, 4.2)
    boulder("COL_Cliff%02d" % i, g(x, sy * 0.42, z), (sx, sz, sy), "stone", 100 + i,
            True, 0.16)
    if i % 2 == 0:
        boulder("VIS_CliffMoss%02d" % i, g(x, sy * 0.66, z),
                (sx * 0.45, sz * 0.65, 0.9), "thatch", 200 + i, False, 0.3)

# Den boulders at (14, -84).
for idx, (dx, dz, r) in enumerate([(-3.6, 0.4, (2.5, 3.0, 4.4)),
                                  (3.7, 0.3, (2.6, 3.1, 4.5)),
                                  (0.2, -3.0, (3.8, 2.2, 4.7))]):
    boulder("COL_DenRock%d" % idx, g(14 + dx, 2.1, -84 + dz), r, "stone", 300 + idx,
            True, 0.2)
box("COL_DenRoof", g(14, 4.95, -84.4), (8.4, 0.86, 4.5), "stone", 6, 0.25)

# Standing stones at (-10.5, -73.5).
for idx, (sx, sz, yaw, h) in enumerate([(0, 0, 0, 4.4), (3.6, 1.2, 75, 3.5),
                                        (-3.3, 1.6, -60, 3.1), (1.2, 4.3, 15, 2.6),
                                        (-1.8, -3.6, 40, 2.4)]):
    box("COL_StandingStone%d" % idx, g(-10.5 + sx, h * 0.5, -73.5 + sz),
        (1.35, h, 0.82), "stone", yaw, 0.4)
    box("VIS_StoneRune%d" % idx, g(-10.5 + sx, h * 0.55, -73.5 + sz),
        (0.22, h * 0.55, 0.08), "teal", yaw, 0.4, False)

# ---------------------------------------------------------- downloaded props

log("import downloaded CC0 props")


def import_prop(asset, target_height, pos, yaw=0.0, name=None):
    path = os.path.join(MODELS, asset, asset + "_1k.gltf")
    if not os.path.exists(path):
        log("skip missing prop: " + path)
        return
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    if not new:
        log("skip empty prop: " + asset)
        return
    bpy.ops.object.select_all(action="DESELECT")
    for obj in new:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = new[0]
    if len(new) > 1:
        bpy.ops.object.join()
    obj = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # The Poly Haven scans are very dense. Keep a 4k-face budget per prop so the
    # RX 580 can draw the whole set at 60 fps.
    if len(obj.data.polygons) > 4000:
        ratio = 4000.0 / float(len(obj.data.polygons))
        dec = obj.modifiers.new("RX580_Decimate", "DECIMATE")
        dec.ratio = ratio
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=dec.name)
        log("decimated %s to %d faces" % (asset, len(obj.data.polygons)))
    # Fit height to target and put the base on the ground.
    bpy.context.view_layer.update()
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    zmin = min(c.z for c in corners)
    zmax = max(c.z for c in corners)
    height = max(0.001, zmax - zmin)
    scale = target_height / height
    obj.scale = (scale, scale, scale)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.context.view_layer.update()
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    cx = sum(c.x for c in corners) / 8.0
    cy = sum(c.y for c in corners) / 8.0
    zmin = min(c.z for c in corners)
    p = g(pos[0], pos[1], pos[2])
    obj.location = Vector((p.x - cx, p.y - cy, p.z - zmin))
    obj.rotation_euler[2] = math.radians(-yaw)
    obj.name = ("COL_Prop_" if name else "VIS_Prop_") + asset + "_" + str(len(OBJECTS))
    obj.data.name = obj.name + "Mesh"
    OBJECTS.append(obj)
    log("prop %s height %.2f at %s" % (asset, target_height, str(pos)))


for idx, (x, z, yaw) in enumerate([(-14.8, 4.2, 25), (15.4, 3.2, -15),
                                    (-13.6, 28.8, 70), (14.5, 27.0, 160)]):
    import_prop("potted_plant_01", 0.9, (x, 0.06, z), yaw)
for idx, (x, z, yaw) in enumerate([(-8.0, -5.0, 10), (7.2, -13.0, 70),
                                    (-6.8, -26.0, 20), (9.0, -31.5, 120),
                                    (-20.0, -57.0, 15), (21.0, -74.0, 95)]):
    import_prop("tree_stump_01", 1.0, (x, 0.02, z), yaw)
for idx, (x, z, h, yaw) in enumerate([(-5.0, 12.0, 1.7, 15), (7.5, 12.6, 1.6, 95),
                                      (-19.5, -60.0, 2.2, 30), (19.0, -83.0, 2.4, 140),
                                      (4.0, -43.0, 2.0, 220)]):
    import_prop("boulder_01", h, (x, 0.02, z), yaw)
for idx, (x, z, h, yaw) in enumerate([(-7.0, 0.0, 1.6, 40), (8.0, -8.0, 1.8, 130),
                                      (-21.0, -70.0, 2.0, 300), (20.0, -48.0, 1.8, 60)]):
    import_prop("rock_moss_set_01", h, (x, 0.02, z), yaw)

# --------------------------------------------------------- glade stream + life

log("build glade stream, bridge and extra life")
# A shallow winding stream on the east side of the glade (kept off the main
# x=0 fight lane and off the spawn/den anchors).
stream_points = [(-10.0, -52.0), (-2.0, -54.5), (8.0, -56.0), (16.0, -58.0),
                 (22.0, -61.0), (24.0, -66.0)]
for idx, (x, z) in enumerate(stream_points):
    box("VIS_StreamBed%d" % idx, g(x, 0.035, z), (7.5, 0.012, 3.2), "sand", 10, 0.22, False)
    box("VIS_StreamWater%d" % idx, g(x, 0.048, z), (6.8, 0.006, 2.6), "teal", 10, 0.18, False)
# Stepping stones across the stream (visual only, no collision on the path).
for idx, (x, z, yaw) in enumerate([(4.0, -55.0, 12), (10.0, -57.0, -8),
                                    (16.0, -59.0, 18)]):
    boulder("VIS_StreamStone%d" % idx, g(x, 0.12, z), (0.9, 0.7, 0.35), "stone",
            410 + idx, False, 0.35)
# A small stone footbridge on the east side, away from the combat lane.
box("COL_StreamBridgeDeck", g(18.0, 0.32, -59.0), (4.6, 0.16, 2.4), "stone", -20, 0.3, True)
for side in (-1, 1):
    box("COL_StreamBridgeRail%d" % side, g(18.0 + 1.9 * side * 0.94, 0.52, -59.0 + 1.9 * side * 0.34),
        (0.16, 0.32, 2.4), "stone", -20, 0.3, True)
# A few extra CC0 props for life (kept small to protect the 60 fps budget).
for idx, (x, z, yaw) in enumerate([(-16.0, 13.0, 30), (16.2, 14.5, -40)]):
    import_prop("potted_plant_01", 0.75, (x, 0.06, z), yaw)
for idx, (x, z, yaw) in enumerate([(-22.0, -70.0, 120), (24.0, -52.0, 200)]):
    import_prop("tree_stump_01", 0.85, (x, 0.02, z), yaw)
# A small campfire ring off the trail (not on x=0 path).
for idx in range(8):
    a = 2 * math.pi * idx / 8
    boulder("VIS_CampStone%d" % idx, g(-6.5 + math.cos(a) * 1.2, 0.12, -28.0 + math.sin(a) * 1.2),
            (0.30, 0.26, 0.20), "stone", 420 + idx, False, 0.4)
box("VIS_CampEmber", g(-6.5, 0.06, -28.0), (0.45, 0.04, 0.45), "ember", 0, 0.3, False)

# --------------------------------------------------------------- stage/export

log("set stage and render preview")
world = bpy.data.worlds.new("BrindlewatchWorld")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.36, 0.48, 0.40, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.55
scene.world = world

sun_data = bpy.data.lights.new("Sun", "SUN")
sun_data.energy = 2.5
sun_data.angle = math.radians(4)
sun = bpy.data.objects.new("Sun", sun_data)
scene.collection.objects.link(sun)
sun.rotation_euler = (math.radians(52), math.radians(6), math.radians(38))

cam_data = bpy.data.cameras.new("PreviewCamera")
cam_data.lens = 38
cam = bpy.data.objects.new("PreviewCamera", cam_data)
scene.collection.objects.link(cam)
cam.location = (25.0, -37.0, 22.0)
target = Vector((0.0, -12.0, 2.2))
cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
scene.camera = cam

scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.studio_light = "paint.sl"
scene.display.shading.color_type = "TEXTURE"
scene.display.shading.show_shadows = True
scene.display.shading.show_cavity = True
scene.display.shading.cavity_type = "WORLD"
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.render.resolution_percentage = 100
scene.render.film_transparent = False
scene.render.image_settings.file_format = "PNG"
scene.render.filepath = RENDER

bpy.ops.wm.save_as_mainfile(filepath=BLEND)
try:
    bpy.ops.render.render(write_still=True)
    log("preview written: " + RENDER)
except Exception as exc:
    log("preview render failed: " + repr(exc))

bpy.ops.object.select_all(action="DESELECT")
for obj in OBJECTS:
    if obj and obj.name in bpy.data.objects and obj.type == "MESH":
        obj.select_set(True)
bpy.context.view_layer.objects.active = next(o for o in OBJECTS if o.type == "MESH")
bpy.ops.export_scene.gltf(
    filepath=GLB,
    export_format="GLB",
    use_selection=True,
    export_apply=True,
    export_yup=True,
    export_materials="EXPORT",
    export_cameras=False,
    export_lights=False,
    export_extras=True,
    export_image_format="AUTO",
)
total_tris = sum(len(o.data.polygons) for o in OBJECTS if o and o.type == "MESH")
log("meshes=%d polygons=%d" % (len(OBJECTS), total_tris))
log("glb=%s bytes=%s" % (GLB, os.path.getsize(GLB) if os.path.exists(GLB) else "MISSING"))
log("DONE")

