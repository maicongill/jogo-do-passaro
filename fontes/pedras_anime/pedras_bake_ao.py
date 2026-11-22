## AO por face em cor de vértice: raios no hemisfério da normal de cada face, contra as pedras
## do monte e o chão. Escurece onde as pedras se encostam e perto da base.
import bpy, random
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

NAMES = tuple(o.name for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith("Pedra"))
dg = bpy.context.evaluated_depsgraph_get()
def world_bvh(ob):
    me = ob.evaluated_get(dg).to_mesh()
    verts = [ob.matrix_world @ v.co for v in me.vertices]
    polys = [tuple(p.vertices) for p in me.polygons]
    ob.evaluated_get(dg).to_mesh_clear()
    return BVHTree.FromPolygons(verts, polys)
trees = [world_bvh(bpy.data.objects[n]) for n in NAMES + ("Chao",)]

RAYS, DIST = 32, 1.2
rnd = random.Random(2)
dirs = [Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized() for _ in range(RAYS)]
report = {}
for name in NAMES:
    ob = bpy.data.objects[name]; me = ob.data
    if "AO" in me.color_attributes:
        me.color_attributes.remove(me.color_attributes["AO"])
    ao = me.color_attributes.new("AO", 'BYTE_COLOR', 'CORNER')
    me.color_attributes.active_color = ao
    me.color_attributes.render_color_index = me.color_attributes.find("AO")
    normal_m = ob.matrix_world.to_3x3()
    colors = np.ones((len(me.loops), 4), np.float32)
    values = []
    for poly in me.polygons:
        c = ob.matrix_world @ poly.center
        n = (normal_m @ poly.normal).normalized()
        hits = 0.0
        for d in dirs:
            if d.dot(n) < 0:
                d = -d
            for tree in trees:
                loc, _, _, dist = tree.ray_cast(c + n * 0.01, d, DIST)
                if loc is not None:
                    hits += 1.0 - 0.6 * dist / DIST
                    break
        value = 1.0 - 0.7 * hits / RAYS
        values.append(value)
        for li in poly.loop_indices:
            colors[li, :3] = value
    ao.data.foreach_set("color", colors.ravel())
    v = np.array(values)
    report[name] = (round(float(v.min()), 2), round(float(np.median(v)), 2))
print("AO min/mediana", report)
bpy.ops.wm.save_mainfile()
