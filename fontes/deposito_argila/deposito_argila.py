## Depósito de argila (referência do usuário: monte de blocos de argila laranja sobre um
## calçamento de blocos menores, numa mancha de terra marrom de borda irregular, com pedrinhas
## cinzas). Estilo das pedras: faces planas, chanfro fino nos blocos grandes, uma cor por nó e AO
## na cor de vértice.
## y = 0 é o nível do chão e o centro do depósito fica na origem. Tudo fica acima do chão, porque o
## terreno do jogo cobre o que fica abaixo de y = 0; só a beirada da terra desce para dentro dele,
## para cobrir encosta suave sem fresta.
## Monta, calcula o AO, salva o .blend e exporta models/deposito_argila.glb.
## Rodar: blender -b --python deposito_argila.py
import bpy, bmesh, math, random, os
import numpy as np
from mathutils import Vector, Matrix, Euler
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SEED = 7
R_DIRT = 1.75                # raio da mancha de terra (antes dos lóbulos)
R_CLAY = 1.05                # raio do calçamento de argila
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
COLORS = {
    "Argila_Blocos": (0.82, 0.42, 0.24),
    "Argila_Calcamento": (0.70, 0.36, 0.22),
    "Argila_Terra": (0.58, 0.42, 0.26),
    "Argila_Pedrinhas": (0.58, 0.56, 0.56),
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

def block(bm, center, size, rot_z, tilt=0.0, bevel=0.0, jitter=0.1):
    """Bloco irregular de meias medidas `size`: casco convexo dos cantos sorteados. Com chanfro,
    cada canto vira três pontos recuados ao longo das arestas, e o casco corta a quina."""
    points = []
    for cx in (-1, 1):
        for cy in (-1, 1):
            for cz in (-1, 1):
                corner = Vector((cx * size.x * (1 + rnd.uniform(-jitter, jitter)),
                                 cy * size.y * (1 + rnd.uniform(-jitter, jitter)),
                                 cz * size.z * (1 + rnd.uniform(-jitter, jitter))))
                if bevel <= 0:
                    points.append(corner)
                    continue
                for axis in range(3):
                    p = corner.copy()
                    p[axis] -= (cx, cy, cz)[axis] * bevel
                    points.append(p)
    rot = Euler((rnd.uniform(-tilt, tilt), rnd.uniform(-tilt, tilt), rot_z)).to_matrix()
    local = bmesh.new()
    for p in points:
        local.verts.new(center + rot @ p)
    bmesh.ops.convex_hull(local, input=local.verts)
    bmesh.ops.delete(local, geom=[v for v in local.verts if not v.link_faces], context='VERTS')
    bmesh.ops.dissolve_limit(local, angle_limit=math.radians(2), verts=local.verts, edges=local.edges)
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
terra = make_object("Argila_Terra", bm, facing_up=True)

# ---------- calçamento: blocos baixos e chatos de argila cobrindo a mancha do meio ----------
bm = bmesh.new()
cells = []
step = 0.2
for i in range(-6, 7):
    for j in range(-6, 7):
        p = Vector((i * step + (j % 2) * step * 0.5 + rnd.uniform(-0.03, 0.03),
                    j * step * 0.9 + rnd.uniform(-0.03, 0.03), 0))
        r = p.length * (1 + 0.12 * math.sin(3 * math.atan2(p.y, p.x)))
        if r > R_CLAY:
            continue
        h = 0.035 + 0.04 * (1 - r / R_CLAY) + rnd.uniform(0, 0.02)
        block(bm, p + Vector((0, 0, DIRT_Z + h * 0.5)), Vector((0.088, 0.082, h * 0.5)),
              rnd.uniform(0, 1), tilt=0.06, jitter=0.15)
        cells.append(p)
calcamento = make_object("Argila_Calcamento", bm)

# ---------- monte: blocos grandes de argila empilhados no meio ----------
bm = bmesh.new()
PILE = [  # (x, y, z da base, meia largura, meia profundidade, meia altura, giro)
    (0.0, 0.05, 0.0, 0.27, 0.22, 0.2, 0.3), (0.38, -0.12, 0.0, 0.2, 0.24, 0.2, -0.4),
    (-0.32, 0.22, 0.0, 0.2, 0.17, 0.16, 0.9), (0.12, 0.42, 0.0, 0.16, 0.15, 0.13, 0.2),
    (-0.18, -0.3, 0.0, 0.18, 0.15, 0.12, -0.2), (0.05, -0.02, 0.4, 0.17, 0.15, 0.13, 1.1),
    (0.58, 0.25, 0.0, 0.13, 0.12, 0.1, 0.6), (-0.55, -0.15, 0.0, 0.12, 0.11, 0.09, 0.1),
]
for x, y, z, sx, sy, sz, g in PILE:
    block(bm, Vector((x, y, DIRT_Z + 0.04 + z + sz)), Vector((sx, sy, sz)), g, tilt=0.12,
          bevel=min(sx, sy, sz) * 0.18, jitter=0.12)
blocos = make_object("Argila_Blocos", bm)

# ---------- pedrinhas cinzas espalhadas na terra ----------
bm = bmesh.new()
placed = 0
while placed < 16:
    a = rnd.uniform(0, 2 * math.pi)
    r = rnd.uniform(R_CLAY + 0.05, R_DIRT * 0.95)
    s = rnd.uniform(0.04, 0.09)
    ret = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
    c = Vector((math.cos(a) * r, math.sin(a) * r, DIRT_Z + s * 0.35))
    for v in ret["verts"]:
        v.co = c + Vector((v.co.x * s * rnd.uniform(0.85, 1.15), v.co.y * s * rnd.uniform(0.85, 1.15),
                           v.co.z * s * 0.6))
    placed += 1
pedrinhas = make_object("Argila_Pedrinhas", bm)

# ---------- AO por face contra todas as peças ----------
# A mancha de terra não vai para o jogo: ela só faz o papel do chão no AO, para escurecer o pé
# das peças, e some antes de salvar.
PARTS = (blocos, calcamento, pedrinhas)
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

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "deposito_argila.blend"))
for o in bpy.context.view_layer.objects:
    o.select_set(o in PARTS)
bpy.context.view_layer.objects.active = blocos
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "models", "deposito_argila.glb"), export_format='GLB',
    use_selection=True, export_normals=True, export_materials='EXPORT', export_vertex_color='ACTIVE',
    export_cameras=False, export_lights=False)
allz = [v.co.z for o in PARTS for v in o.data.vertices]
allx = [v.co.x for o in PARTS for v in o.data.vertices]
print("DEPOSITO tris", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in PARTS},
      "topo", round(max(allz), 3), "fundo", round(min(allz), 3), "largura", round(max(allx) - min(allx), 2),
      "AO", report)
