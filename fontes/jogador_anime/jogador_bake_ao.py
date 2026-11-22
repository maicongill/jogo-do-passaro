## AO por vértice em cor de vértice ("AO"): raios no hemisfério da normal de cada vértice,
## contra todas as peças e o chão. Escurece as dobras entre a roupa e o corpo, embaixo do cabelo,
## das axilas e da barra da túnica. Depois renderiza a prévia.
import bpy, random
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

OUT = "/tmp/claude-1000/-var-mnt-HD-Godot-jogo-do-passaro/e9ea1f73-169d-4b4a-87c3-1964adef30fc/scratchpad/anime/"
PARTS = tuple(sorted(o.name for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith("Jogador")))
# Os detalhes do rosto são decalques colados na pele: pequenos demais para fazer sombra útil.
NO_SHADOW = {"Jogador_Rosto"}
dg = bpy.context.evaluated_depsgraph_get()

def world_bvh(ob):
    me = ob.evaluated_get(dg).to_mesh()
    verts = [ob.matrix_world @ v.co for v in me.vertices]
    polys = [tuple(p.vertices) for p in me.polygons]
    ob.evaluated_get(dg).to_mesh_clear()
    return BVHTree.FromPolygons(verts, polys)

trees = [world_bvh(bpy.data.objects[n]) for n in PARTS + ("Chao",) if n not in NO_SHADOW]

RAYS, DIST = 24, 0.2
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
    if name == "Chao" or name in NO_SHADOW:
        ao.data.foreach_set("color", colors.ravel())
        continue
    normal_m = ob.matrix_world.to_3x3()
    values = []
    for v in me.vertices:
        c = ob.matrix_world @ v.co
        n = (normal_m @ v.normal).normalized()
        hits = 0.0
        for d in dirs:
            if d.dot(n) < 0:
                d = -d
            for tree in trees:
                loc, _, _, dist = tree.ray_cast(c + n * 0.003, d, DIST)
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
sc.render.filepath = OUT + "jogador_render.png"
bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_mainfile()
print("AO min/mediana", report)
