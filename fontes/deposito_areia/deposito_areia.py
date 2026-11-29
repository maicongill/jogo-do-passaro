## Depósito de areia (referência do usuário: referencias/depositos/deposito_areia.png): dunas de
## areia baixas e arredondadas que se sobrepõem, uma pedra redonda apoiada na duna da frente e pedras
## arredondadas espalhadas em volta, sem a mancha de areia embaixo e sem as touceiras de grama.
## Estilo das pedras: faces planas, uma cor por nó e AO na cor de vértice, como os depósitos de
## argila e de pedra.
## y = 0 é o nível do chão e o centro do depósito fica na origem. A beirada das dunas e o pé das
## pedras descem um pouco para dentro do chão, para não ficar fresta.
## Monta, calcula o AO, salva o .blend e exporta models/deposito_areia.glb.
## Rodar: blender -b --python deposito_areia.py
import bpy, bmesh, math, random, os
import numpy as np
from mathutils import Vector, Euler
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SEED = 5
SINK = -0.05                 # beirada das dunas dentro do chão
JOIN_ANGLE = 4               # faces das dunas com menos que isso de diferença viram uma só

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
# Pedras num cinza puxado para o marrom, como na referência.
COLORS = {
    "Areia_Dunas": (0.80, 0.62, 0.38),
    "Areia_Pedras": (0.60, 0.53, 0.47),
    "Areia_Pedrinhas": (0.54, 0.48, 0.43),
}

def make_object(name, bm):
    me = bpy.data.meshes.new(name)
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

def rock(bm, center, size, points=20, join_angle=7, bury=0.2):
    """Pedra arredondada: casco convexo de pontos num elipsoide, faces quase coplanares fundidas e
    um pouco enterrada (`bury`, em fração da altura)."""
    local = bmesh.new()
    rot = Euler((rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), rnd.uniform(0, 6.3))).to_matrix()
    for _ in range(points):
        d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
        p = Vector((d.x * size.x, d.y * size.y, d.z * size.z)) * rnd.uniform(0.9, 1.0)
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

# ---------- dunas: domos baixos e arredondados que se sobrepõem ----------
# (x, y, direção da crista em graus, meio comprimento, meia largura do lado suave, meia largura
# do lado íngreme, altura). A de trás é a maior; as da frente encostam nela em degraus. Cada duna é
# uma malha própria e elas se atravessam, o que marca o vinco entre uma e outra.
DUNES = [
    (0.15, 0.3, 30, 0.95, 0.8, 0.62, 0.48),
    (-0.4, -0.3, 22, 0.75, 0.62, 0.48, 0.32),
    (0.55, -0.45, 38, 0.52, 0.45, 0.36, 0.22),
]
ROWS, COLS = 14, 6           # fatias ao longo da crista e de cada lado dela

def dune_local(u, v, length, soft, steep, height):
    """Altura no ponto (u ao longo da crista, v de lado): domo arredondado, um pouco mais curto de
    um lado, com contorno oval no chão."""
    width = steep if v > 0 else soft
    q = (u / length) ** 2 + (v / width) ** 2
    return height * max(0.0, 1 - q) ** 0.75

def to_local(x, y, cx, cy, deg):
    a = math.radians(deg)
    return ((x - cx) * math.cos(a) + (y - cy) * math.sin(a),
            -(x - cx) * math.sin(a) + (y - cy) * math.cos(a))

def dune_height(x, y):
    return max(dune_local(*to_local(x, y, cx, cy, deg), *rest) for cx, cy, deg, *rest in DUNES)

bm = bmesh.new()
for cx, cy, deg, length, soft, steep, height in DUNES:
    a = math.radians(deg)
    rows = []
    for i in range(ROWS + 1):
        t = -1 + 2 * i / ROWS
        u = length * t
        row = []
        for j in range(-COLS, COLS + 1):
            side = steep if j > 0 else soft
            v = side * math.sqrt(max(0.0, 1 - t * t)) * j / COLS
            edge = abs(j) == COLS or i in (0, ROWS)
            if not edge:                          # um pouco de irregularidade, fora da crista
                u_, v_ = u + rnd.uniform(-0.04, 0.04), v + (rnd.uniform(-0.03, 0.03) if j else 0.0)
            else:
                u_, v_ = u, v
            z = SINK if edge else dune_local(u_, v_, length, soft, steep, height)
            row.append(bm.verts.new((cx + u_ * math.cos(a) - v_ * math.sin(a),
                                     cy + u_ * math.sin(a) + v_ * math.cos(a), z)))
        rows.append(row)
    for i in range(ROWS):
        for j in range(2 * COLS):
            q = (rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1])
            bm.faces.new((q[0], q[1], q[2])); bm.faces.new((q[0], q[2], q[3]))
# as pontas das dunas fecham num ponto: junta os vértices repetidos e some com as faces achatadas
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
bmesh.ops.dissolve_degenerate(bm, dist=1e-4, edges=bm.edges)
bm.normal_update()
bmesh.ops.reverse_faces(bm, faces=[f for f in bm.faces if f.normal.z < 0])
bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(JOIN_ANGLE), verts=bm.verts, edges=bm.edges)
bmesh.ops.triangulate(bm, faces=bm.faces)
dunas = make_object("Areia_Dunas", bm)

# ---------- pedras: uma apoiada na duna da frente e as outras em volta, no chão ----------
bm = bmesh.new()
x, y = -0.55, -0.55
s_ = 0.21
rock(bm, Vector((x, y, dune_height(x, y))), Vector((s_, s_ * 0.95, s_ * 0.85)), bury=0.25)
for k in range(8):                                # em volta, sem amontoar num lado só
    a = 2 * math.pi * (k + rnd.uniform(-0.3, 0.3)) / 8
    r = rnd.uniform(1.3, 1.7)
    c = Vector((math.cos(a) * r, math.sin(a) * r, 0.0))
    c.z = dune_height(c.x, c.y)
    s_ = rnd.uniform(0.13, 0.24)
    rock(bm, c, Vector((s_, s_ * rnd.uniform(0.8, 1.0), s_ * rnd.uniform(0.65, 0.85))))
pedras = make_object("Areia_Pedras", bm)

# ---------- pedrinhas: no chão em volta e algumas no pé das dunas ----------
bm = bmesh.new()
placed = 0
while placed < 22:
    a = 2 * math.pi * (placed + rnd.random()) / 22
    r = rnd.uniform(0.6, 1.8)
    c = Vector((math.cos(a) * r, math.sin(a) * r, 0.0))
    h = dune_height(c.x, c.y)
    if h > 0.15:
        continue                                  # o alto das dunas fica limpo
    c.z = h
    s_ = rnd.uniform(0.05, 0.09)
    rock(bm, c, Vector((s_, s_ * 0.9, s_ * 0.7)), points=10, join_angle=12)
    placed += 1
pedrinhas = make_object("Areia_Pedrinhas", bm)

# ---------- AO por face contra todas as peças e o chão ----------
# O chão do jogo entra aqui como um plano, só para escurecer o pé das peças, e sai antes de salvar.
bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=3.0)
me_chao = bpy.data.meshes.new("Chao")
bm.to_mesh(me_chao); bm.free()
chao = bpy.data.objects.new("Chao", me_chao)
sc.collection.objects.link(chao)
PARTS = (dunas, pedras, pedrinhas)
dg = bpy.context.evaluated_depsgraph_get()
trees = [BVHTree.FromObject(o, dg) for o in PARTS + (chao,)]
dirs = [Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized() for _ in range(32)]
report = {}
for ob in PARTS:
    me = ob.data
    ao = me.color_attributes.new("AO", 'BYTE_COLOR', 'CORNER')
    me.color_attributes.active_color = ao
    colors = np.ones((len(me.loops), 4), np.float32)
    vals = []
    for p in me.polygons:
        n_ = p.normal
        hits = 0.0
        for d in dirs:
            d = -d if d.dot(n_) < 0 else d
            for tree in trees:
                loc, _, _, dist = tree.ray_cast(p.center + n_ * 0.003, d, 0.35)
                if loc is not None:
                    hits += 1.0 - 0.6 * dist / 0.35
                    break
        value = 1.0 - 0.7 * hits / len(dirs)
        vals.append(value)
        for li in p.loop_indices:
            colors[li, :3] = value
    ao.data.foreach_set("color", colors.ravel())
    report[ob.name] = round(float(np.median(vals)), 2)
bpy.data.meshes.remove(chao.data)

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "deposito_areia.blend"))
for o in bpy.context.view_layer.objects:
    o.select_set(o in PARTS)
bpy.context.view_layer.objects.active = dunas
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "models", "deposito_areia.glb"), export_format='GLB',
    use_selection=True, export_normals=True, export_materials='EXPORT', export_vertex_color='ACTIVE',
    export_cameras=False, export_lights=False)
allz = [v.co.z for o in PARTS for v in o.data.vertices]
allx = [v.co.x for o in PARTS for v in o.data.vertices]
print("DEPOSITO tris", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in PARTS},
      "topo", round(max(allz), 3), "fundo", round(min(allz), 3), "largura", round(max(allx) - min(allx), 2),
      "AO", report)
