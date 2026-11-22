## AO por vértice em cor de vértice ("AO"): raios no hemisfério da normal de cada vértice, contra
## todas as peças. Escurece a junta da cabeça com o cabo, embaixo das amarras e entre as voltas
## do couro. Depois renderiza a prévia.
import bpy, random
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

OUT = "/tmp/claude-1000/-var-mnt-HD-Godot-jogo-do-passaro/e9ea1f73-169d-4b4a-87c3-1964adef30fc/scratchpad/anime/"
PARTS = tuple(sorted(o.name for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith("Picareta")))
dg = bpy.context.evaluated_depsgraph_get()

def world_bvh(ob):
    me = ob.evaluated_get(dg).to_mesh()
    verts = [ob.matrix_world @ v.co for v in me.vertices]
    polys = [tuple(p.vertices) for p in me.polygons]
    ob.evaluated_get(dg).to_mesh_clear()
    return BVHTree.FromPolygons(verts, polys)

trees = {n: world_bvh(bpy.data.objects[n]) for n in PARTS}
# Peças que se enrolam em si mesmas (a tira de couro, as voltas de corda) e o miolo da cabeça,
# que fica dentro do arco: contra elas mesmas cada volta faria sombra na vizinha.
SELF_SKIP = {"Picareta_Empunhadura", "Picareta_Amarra", "Picareta_Cabeca"}
RAYS, DIST = 32, 0.05
rnd = random.Random(2)
dirs = [Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized() for _ in range(RAYS)]
report = {}
for name in PARTS + ("Chao",):
    ob = bpy.data.objects[name]; me = ob.data
    if "AO" in me.color_attributes:
        me.color_attributes.remove(me.color_attributes["AO"])
    ao = me.color_attributes.new("AO", 'BYTE_COLOR', 'POINT')
    me.color_attributes.active_color = ao
    me.color_attributes.render_color_index = me.color_attributes.find("AO")
    colors = np.ones((len(me.vertices), 4), np.float32)
    if name == "Chao":
        ao.data.foreach_set("color", colors.ravel())
        continue
    normal_m = ob.matrix_world.to_3x3()
    others = [t for n, t in trees.items() if not (n == name and name in SELF_SKIP)]
    values = []
    for v in me.vertices:
        c = ob.matrix_world @ v.co
        n = (normal_m @ v.normal).normalized()
        hits = 0.0
        for d in dirs:
            if d.dot(n) < 0:
                d = -d
            for tree in others:
                loc, _, _, dist = tree.ray_cast(c + n * 0.0008, d, DIST)
                if loc is not None:
                    hits += 1.0 - 0.6 * dist / DIST
                    break
        value = 1.0 - 0.75 * hits / RAYS
        values.append(value)
        colors[v.index, :3] = value
    ao.data.foreach_set("color", colors.ravel())
    vals = np.array(values)
    report[name] = (round(float(vals.min()), 2), round(float(np.median(vals)), 2))

sc = bpy.context.scene
sc.render.filepath = OUT + "picareta_render.png"
bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_mainfile()
print("AO min/mediana", report)
