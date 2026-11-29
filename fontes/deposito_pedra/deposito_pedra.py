## Depósito de pedra (referência do usuário: referencias/depositos/deposito_pedra.png): pedras cinzas
## grandes e médias amontoadas no meio, cercadas de pedrinhas, numa mancha de terra marrom de borda
## irregular. As rochas são feitas como as pedras do jogo
## (pedras_anime): casco convexo de pontos, faces grandes fundidas e sombreado facetado. Uma cor
## por nó e AO na cor de vértice, como o depósito de argila.
## y = 0 é o nível do chão e o centro do depósito fica na origem. Tudo fica acima do chão, porque o
## terreno do jogo cobre o que fica abaixo de y = 0; só a beirada da terra e o pé das rochas descem
## para dentro dele, para cobrir encosta suave sem fresta.
## Monta, calcula o AO, salva o .blend e exporta models/deposito_pedra.glb.
## Rodar: blender -b --python deposito_pedra.py
import bpy, bmesh, math, random, os
import numpy as np
from mathutils import Vector, Matrix, Euler
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SEED = 11
R_DIRT = 1.75                # raio da mancha de terra (antes dos lóbulos)
R_PILE = 1.35                # raio até onde vão as pedras médias
DIRT_Z = 0.03                # terra rente ao chão
SKIRT = -0.12                # beirada da terra dentro do chão

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
for coll in (bpy.data.meshes, bpy.data.materials):
    for d in list(coll):
        coll.remove(d)
sc = bpy.context.scene
rnd = random.Random(SEED)

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

# Cores em sRGB. O material leva a cor para o jogo (PropMeshes._merged lê albedo_color).
# Cinza quase neutro, só um pouco frio, como na referência.
COLORS = {
    "Pedra_Rochas": (0.62, 0.62, 0.64),
    "Pedra_Cascalho": (0.52, 0.52, 0.55),
    "Pedra_Terra": (0.58, 0.42, 0.26),
}

def make_object(name, bm, facing_up=False):
    """`facing_up`: superfície aberta vista de cima; as faces viradas para baixo são desviradas,
    porque o jogo não desenha o lado de trás."""
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    if facing_up:
        bmesh.ops.reverse_faces(bm, faces=[f for f in bm.faces if f.normal.z < 0])
        bm.normal_update()
    bm.to_mesh(me); bm.free()
    assert not me.validate(verbose=True), "malha inválida em " + name
    for p in me.polygons:
        p.use_smooth = False                     # facetado, como as pedras
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs["Base Color"].default_value = lin(*COLORS[name])
    bsdf.inputs["Roughness"].default_value = 1.0
    mat.diffuse_color = lin(*COLORS[name])
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    return ob

def rock(bm, center, size, points=14, join_angle=10, bury=0.15):
    """Rocha como as do jogo: casco convexo de pontos num elipsoide, faces quase coplanares
    fundidas e um pouco enterrada (`bury`, em fração da altura)."""
    local = bmesh.new()
    rot = Euler((rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), rnd.uniform(0, 6.3))).to_matrix()
    for _ in range(points):
        d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
        p = Vector((d.x * size.x, d.y * size.y, d.z * size.z)) * rnd.uniform(0.82, 1.0)
        local.verts.new(rot @ p)
    bmesh.ops.convex_hull(local, input=local.verts)
    bmesh.ops.delete(local, geom=[v for v in local.verts if not v.link_faces], context='VERTS')
    bmesh.ops.dissolve_limit(local, angle_limit=math.radians(join_angle), verts=local.verts, edges=local.edges)
    zmin = min(v.co.z for v in local.verts)
    lift = center + Vector((0, 0, -zmin - size.z * 2 * bury))
    for v in local.verts:
        v.co += lift
    me = bpy.data.meshes.new("tmp")
    local.to_mesh(me); local.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)

# ---------- terra: mancha marrom de borda em lóbulos ----------
SIDES = 36
lobes = [1 + 0.1 * math.sin(4 * a + 0.7) + 0.07 * math.sin(7 * a + 2.1) + 0.05 * math.sin(11 * a)
         for a in (2 * math.pi * k / SIDES for k in range(SIDES))]
def dirt_point(r, k, z):
    a = 2 * math.pi * k / SIDES
    return Vector((math.cos(a) * r * lobes[k], math.sin(a) * r * lobes[k], z))
bm = bmesh.new()
center = bm.verts.new(Vector((0, 0, DIRT_Z)))
rings = [[bm.verts.new(dirt_point(R_DIRT * f, k, z)) for k in range(SIDES)]
         for f, z in ((0.45, DIRT_Z), (0.8, DIRT_Z), (1.0, DIRT_Z * 0.6), (1.12, SKIRT))]
for k in range(SIDES):
    bm.faces.new((center, rings[0][k], rings[0][(k + 1) % SIDES]))
for a, b in zip(rings, rings[1:]):
    for k in range(SIDES):
        j = (k + 1) % SIDES
        bm.faces.new((a[k], a[j], b[j], b[k]))
terra = make_object("Pedra_Terra", bm, facing_up=True)

# ---------- rochas: as grandes amontoadas no meio e as médias em volta ----------
bm = bmesh.new()
BIG = [  # (x, y, meia largura, meia profundidade, meia altura)
    (-0.15, 0.3, 0.45, 0.38, 0.38), (0.4, -0.1, 0.4, 0.35, 0.34), (-0.35, -0.4, 0.38, 0.32, 0.3),
    (0.15, 0.78, 0.3, 0.27, 0.24), (0.8, 0.45, 0.3, 0.26, 0.24), (0.25, -0.72, 0.28, 0.25, 0.22),
    (-0.8, 0.15, 0.27, 0.24, 0.2),
]
for x, y, sx, sy, sz in BIG:
    rock(bm, Vector((x, y, DIRT_Z)), Vector((sx, sy, sz)), points=16, join_angle=10)
placed = 0
while placed < 18:
    a = rnd.uniform(0, 2 * math.pi)
    r = rnd.uniform(0.6, R_PILE)
    c = Vector((math.cos(a) * r, math.sin(a) * r, DIRT_Z))
    if any((c - Vector((x, y, DIRT_Z))).length < max(sx, sy) + 0.08 for x, y, sx, sy, _ in BIG):
        continue
    s_ = rnd.uniform(0.11, 0.19)
    rock(bm, c, Vector((s_, s_ * rnd.uniform(0.8, 1.0), s_ * rnd.uniform(0.7, 0.9))), points=11, join_angle=12)
    placed += 1
rochas = make_object("Pedra_Rochas", bm)

# ---------- cascalho: pedrinhas espalhadas na terra, mais juntas perto do monte ----------
bm = bmesh.new()
placed = 0
while placed < 40:
    a = rnd.uniform(0, 2 * math.pi)
    r = R_DIRT * 0.9 * math.sqrt(rnd.random())
    c = Vector((math.cos(a) * r, math.sin(a) * r, DIRT_Z))
    s_ = rnd.uniform(0.05, 0.09)
    rock(bm, c, Vector((s_, s_ * 0.9, s_ * 0.6)), points=8, join_angle=14, bury=0.1)
    placed += 1
cascalho = make_object("Pedra_Cascalho", bm)

# ---------- AO por face contra todas as peças ----------
# A mancha de terra não vai para o jogo: ela só faz o papel do chão no AO, para escurecer o pé
# das peças, e some antes de salvar.
PARTS = (rochas, cascalho)
dg = bpy.context.evaluated_depsgraph_get()
trees = [BVHTree.FromObject(o, dg) for o in PARTS + (terra,)]
dirs = [Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized() for _ in range(32)]
report = {}
for ob in PARTS:
    me = ob.data
    ao = me.color_attributes.new("AO", 'BYTE_COLOR', 'CORNER')
    me.color_attributes.active_color = ao
    colors = np.ones((len(me.loops), 4), np.float32)
    vals = []
    for p in me.polygons:
        n = p.normal
        hits = 0.0
        for d in dirs:
            d = -d if d.dot(n) < 0 else d
            if d.z < -0.05:
                continue                          # abaixo é o chão do jogo, que não está aqui
            for tree in trees:
                loc, _, _, dist = tree.ray_cast(p.center + n * 0.003, d, 0.35)
                if loc is not None:
                    hits += 1.0 - 0.6 * dist / 0.35
                    break
        value = 1.0 - 0.7 * hits / len(dirs)
        vals.append(value)
        for li in p.loop_indices:
            colors[li, :3] = value
    ao.data.foreach_set("color", colors.ravel())
    report[ob.name] = round(float(np.median(vals)), 2)

bpy.data.meshes.remove(terra.data)

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "deposito_pedra.blend"))
for o in bpy.context.view_layer.objects:
    o.select_set(o in PARTS)
bpy.context.view_layer.objects.active = rochas
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "models", "deposito_pedra.glb"), export_format='GLB',
    use_selection=True, export_normals=True, export_materials='EXPORT', export_vertex_color='ACTIVE',
    export_cameras=False, export_lights=False)
allz = [v.co.z for o in PARTS for v in o.data.vertices]
allx = [v.co.x for o in PARTS for v in o.data.vertices]
print("DEPOSITO tris", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in PARTS},
      "topo", round(max(allz), 3), "fundo", round(min(allz), 3), "largura", round(max(allx) - min(allx), 2),
      "AO", report)
