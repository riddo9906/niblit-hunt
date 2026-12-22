import bpy
from mathutils import Vector

for obj in bpy.data.objects:
    if obj.type != "MESH":
        continue
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    zmin = min(c.z for c in corners)
    zmax = max(c.z for c in corners)
    x0 = sum(c.x for c in corners) / 8.0
    y0 = sum(c.y for c in corners) / 8.0
    if "Prop" in obj.name or zmin > 3.0:
        print("%s parent=%s loc=(%.1f,%.1f,%.1f) z=(%.1f..%.1f) verts=%d" % (
            obj.name, obj.parent.name if obj.parent else "-", x0, y0, zmin, zmin, zmax,
            len(obj.data.vertices)))
