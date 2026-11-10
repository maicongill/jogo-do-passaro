## AO por cartão em cor de vértice. O bake de AO do Cycles saiu todo preto neste Blender, então
## o AO é calculado aqui mesmo: raios do centro de cada cartão no hemisfério da normal do tufo.
import bpy, math, random, time
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sc = bpy.context.scene
leaves = bpy.data.objects["Pinheiro_Folhas"]
wood = bpy.data.objects["Pinheiro_Galhos"]
dg = bpy.context.evaluated_depsgraph_get()
trees = [BVHTree.FromObject(leaves, dg), BVHTree.FromObject(wood, dg)]

me = leaves.data
if "AO" in me.color_attributes:
    me.color_attributes.remove(me.color_attributes["AO"])
ao = me.color_attributes.new("AO", 'BYTE_COLOR', 'CORNER')
me.color_attributes.active_color = ao
me.color_attributes.render_color_index = me.color_attributes.find("AO")

normal_tufo = np.zeros(len(me.vertices) * 3, np.float32)
me.attributes["normal_tufo"].data.foreach_get("vector", normal_tufo)
normal_tufo = normal_tufo.reshape(-1, 3)

RAYS, DIST = 24, 0.8   # copa densa: raio curto e oclusão mais fraca
rnd = random.Random(1)
dirs = []
while len(dirs) < RAYS:
    d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
    dirs.append(d)
t = time.time()
card_ao = []
for poly in me.polygons:
    c = Vector(poly.center)
    n = Vector(normal_tufo[poly.vertices[0]])
    hits = 0.0
    for d in dirs:
        if d.dot(n) < 0:
            d = -d
        origin = c + d * 0.05
        for tree in trees:
            loc, _, _, dist = tree.ray_cast(origin, d, DIST)
            if loc is not None:
                hits += 1.0 - 0.5 * dist / DIST      # oclusão perto pesa mais
                break
    card_ao.append(1.0 - 0.6 * hits / RAYS)
colors = np.ones((len(me.loops), 4), np.float32)
for poly, value in zip(me.polygons, card_ao):
    for li in poly.loop_indices:
        colors[li, :3] = value
ao.data.foreach_set("color", colors.ravel())
v = np.array(card_ao)
print("s", round(time.time() - t, 1), "AO min/med/max", v.min().round(3), np.median(v).round(3), v.max().round(3))
bpy.ops.wm.save_mainfile()
