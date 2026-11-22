## AO por face em cor de vértice ("AO"), contra a torre inteira e o chão, vezes um tom leve por
## bloco: blocos vizinhos na mesma face da parede não ficam idênticos e a alvenaria aparece.
## Depois renderiza as prévias (frente e lado desabado) na pasta do argumento, se houver.
## Rodar: blender -b torre_anime.blend --python torre_bake_ao.py -- <pasta das prévias>
import bpy, random, sys, math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

PARTS = ("Torre", "Muralha", "Escombros")
PREVIEW = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else None

verts, polys = [], []
for name in PARTS + ("Chao",):
    ob = bpy.data.objects[name]
    base = len(verts)
    verts += [ob.matrix_world @ v.co for v in ob.data.vertices]
    polys += [tuple(base + i for i in p.vertices) for p in ob.data.polygons]
tree = BVHTree.FromPolygons(verts, polys)

def islands(me):
    """Índice do bloco (parte solta) de cada vértice."""
    parent = list(range(len(me.vertices)))
    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            parent[a] = b
    return [find(i) for i in range(len(me.vertices))]

RAYS, DIST = 32, 1.5
# Os blocos encostados deixam o AO bem mais forte que o das pedras: ele é esticado a partir
# daqui, para a fachada não ficar mais escura que o resto do mundo. O interior escurece depois
# disso, para continuar um vão escuro.
AO_FLOOR = 0.5
TOWER_R, TOWER_WALL = 2.3, 0.6      # mesmas medidas do torre_anime.py

def inside_tower(c, n):
    """Face de dentro da torre oca: a parede vista por dentro ou o chão de dentro. Fica na
    sombra, para a porta e o desabamento lerem como um vão escuro, como nas referências."""
    rc = Vector((c.x, c.y, 0))
    if rc.length < TOWER_R - TOWER_WALL + 0.1:
        return True
    return rc.length < TOWER_R and Vector((n.x, n.y, 0)).dot(rc.normalized()) < -0.3
rnd = random.Random(2)
dirs = [Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized() for _ in range(RAYS)]
report = {}
for name in PARTS:
    ob = bpy.data.objects[name]; me = ob.data
    if "AO" in me.color_attributes:
        me.color_attributes.remove(me.color_attributes["AO"])
    ao = me.color_attributes.new("AO", 'BYTE_COLOR', 'CORNER')
    me.color_attributes.active_color = ao
    me.color_attributes.render_color_index = me.color_attributes.find("AO")
    block = islands(me)
    tint = {b: random.Random(b * 7919 + len(name)).uniform(0.86, 1.04) for b in set(block)}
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
            loc, _, _, dist = tree.ray_cast(c + n * 0.01, d, DIST)
            if loc is not None:
                hits += 1.0 - 0.6 * dist / DIST
        occlusion = 1.0 - 0.72 * hits / RAYS
        value = (AO_FLOOR + (1.0 - AO_FLOOR) * occlusion) * tint[block[poly.vertices[0]]]
        if name == "Torre" and inside_tower(c, n):
            value *= 0.4
        value = min(value, 1.0)
        values.append(value)
        for li in poly.loop_indices:
            colors[li, :3] = value
    ao.data.foreach_set("color", colors.ravel())
    v = np.array(values)
    report[name] = (round(float(v.min()), 2), round(float(np.median(v)), 2))
print("AO min/mediana", report)
bpy.ops.wm.save_mainfile()

if PREVIEW:
    sc = bpy.context.scene
    target = bpy.data.objects.new("Alvo", None); sc.collection.objects.link(target)
    target.location = (1.8, 0.0, 4.2)
    cam_data = bpy.data.cameras.new("Camera"); cam_data.lens = 50
    cam = bpy.data.objects.new("Camera", cam_data); sc.collection.objects.link(cam)
    track = cam.constraints.new('TRACK_TO'); track.target = target
    sc.camera = cam
    views = {"frente": (5.0, -25.0, 4.5), "desabado": (-17.0, 17.0, 7.0), "alto": (14.0, -14.0, 14.0)}
    for label, pos in views.items():
        cam.location = pos
        sc.render.filepath = PREVIEW + "torre_" + label + ".png"
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam, do_unlink=True)
    bpy.data.objects.remove(target, do_unlink=True)
