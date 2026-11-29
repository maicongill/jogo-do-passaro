## Arbusto anime, com a técnica da árvore (guias/arvore-anime-folhagem.md): tufos de cartões com o
## cacho de folhas (textures/folhas_cacho.png), normal esférica por tufo, cartões extras na casca
## e AO por cartão em cor de vértice. A copa é uma moita em cúpula que encosta no chão, com galhos
## curtos por dentro. Modelado em metros, no tamanho do jogo: os cartões têm o mesmo tamanho dos da
## árvore já em jogo, para as folhas baterem.
## Monta, calcula o AO, salva o .blend e exporta models/arbusto_anime.glb.
## Rodar: blender -b --python arbusto_anime.py
import bpy, math, random, os
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SEED = 5
CARD = 0.4                   # lado do cartão
CARDS, EDGE_CARDS = 330, 170
SQUASH = Vector((1.0, 1.0, 0.9))
# Tufos: (x, y, z, raio). O grande no meio e a roda em volta, de alturas diferentes.
TUFTS = [(0.0, 0.0, 0.72, 0.52), (0.5, 0.12, 0.5, 0.42), (-0.48, 0.2, 0.55, 0.43),
         (0.1, 0.5, 0.48, 0.42), (-0.12, -0.5, 0.5, 0.44), (0.42, -0.4, 0.38, 0.36),
         (-0.5, -0.32, 0.36, 0.36), (0.45, 0.5, 0.33, 0.32), (-0.36, 0.55, 0.34, 0.33)]
TUFTS = [(Vector(t[:3]), t[3]) for t in TUFTS]
CENTER = Vector((0, 0, 0.35))

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
sc = bpy.context.scene
rnd = random.Random(SEED)

def direction():
    return Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()

verts, faces, normals = [], [], []
def card(p, n):
    size = CARD * rnd.uniform(0.75, 1.25)
    ang = rnd.uniform(0, 2 * math.pi)
    face_n = (n + direction() * 0.9).normalized()
    helper = Vector((0, 0, 1)) if abs(face_n.z) < 0.9 else Vector((1, 0, 0))
    e1 = helper.cross(face_n).normalized(); e2 = face_n.cross(e1)
    ax = (e1 * math.cos(ang) + e2 * math.sin(ang)) * size * 0.5
    ay = (-e1 * math.sin(ang) + e2 * math.cos(ang)) * size * 0.5
    first = len(verts)
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        verts.append(p + ax * sx + ay * sy)
        normals.append(n)
    faces.append((first, first + 1, first + 2, first + 3))

def scatter(total, depth, accept):
    """Espalha cartões na superfície dos tufos, na proporção da área de cada um."""
    weights = [r * r for _, r in TUFTS]
    made = 0
    while made < total:
        c, r = rnd.choices(TUFTS, weights=weights)[0]
        d = direction()
        p = c + Vector((d.x * SQUASH.x, d.y * SQUASH.y, d.z * SQUASH.z)) * r * rnd.uniform(*depth)
        if p.z < 0.1 or not accept(p, d):
            continue
        card(p, d)
        made += 1

scatter(CARDS, (0.7, 1.0), lambda p, d: True)
# casca: só onde o tufo olha para fora e o ponto não está dentro de outro tufo
scatter(EDGE_CARDS, (0.85, 1.0), lambda p, d: d.dot((p - CENTER).normalized()) > 0.4
        and all((p - c).length > r * 0.85 for c, r in TUFTS))

leaf_me = bpy.data.meshes.new("Arbusto_Folhas")
leaf_me.from_pydata([tuple(v) for v in verts], [], faces)
uv = leaf_me.uv_layers.new(name="UVMap")
corner = ((0, 0), (1, 0), (1, 1), (0, 1))
for loop in leaf_me.loops:
    uv.data[loop.index].uv = corner[loop.vertex_index % 4]
for p in leaf_me.polygons:
    p.use_smooth = True
leaf_me.normals_split_custom_set_from_vertices([tuple(n) for n in normals])
leaves = bpy.data.objects.new("Arbusto_Folhas", leaf_me)
sc.collection.objects.link(leaves)

# ---------- galhos: saem juntos do chão e abrem até o meio de cada tufo ----------
wv, wf = [], []
def branch(points, radii, sides=5):
    first = len(wv)
    for i, p in enumerate(points):
        t = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        a = t.cross(Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))).normalized()
        b = t.cross(a)
        for k in range(sides):
            g = 2 * math.pi * k / sides
            wv.append(p + (a * math.cos(g) + b * math.sin(g)) * radii[i])
    for i in range(len(points) - 1):
        for k in range(sides):
            a0 = first + i * sides + k; b0 = first + i * sides + (k + 1) % sides
            wf.append((a0, b0, b0 + sides, a0 + sides))
for c, r in TUFTS:
    start = Vector((c.x * 0.12, c.y * 0.12, -0.15))
    mid = Vector((c.x * 0.4, c.y * 0.4, c.z * 0.45))
    branch([start, mid, c], [0.035, 0.024, 0.008])
wood_me = bpy.data.meshes.new("Arbusto_Galhos")
wood_me.from_pydata([tuple(v) for v in wv], [], wf)
for p in wood_me.polygons:
    p.use_smooth = True
wood = bpy.data.objects.new("Arbusto_Galhos", wood_me)
sc.collection.objects.link(wood)

# ---------- AO por cartão ----------
dg = bpy.context.evaluated_depsgraph_get()
tree = BVHTree.FromObject(leaves, dg)
RAYS, DIST = 24, 0.3
dirs = [direction() for _ in range(RAYS)]
values = []
for p in leaf_me.polygons:
    n = normals[p.vertices[0]]
    hits = 0.0
    for d in dirs:
        d = -d if d.dot(n) < 0 else d
        loc, _, _, dist = tree.ray_cast(p.center + d * 0.06, d, DIST)
        if loc is not None:
            hits += 1.0 - 0.8 * dist / DIST
    values.append(1.0 - 0.9 * hits / RAYS)
ao = leaf_me.color_attributes.new("AO", 'BYTE_COLOR', 'CORNER')
leaf_me.color_attributes.active_color = ao
colors = np.ones((len(leaf_me.loops), 4), np.float32)
for p, value in zip(leaf_me.polygons, values):
    for li in p.loop_indices:
        colors[li, :3] = value
ao.data.foreach_set("color", colors.ravel())

# ---------- materiais toon para ver no Blender (Shader to RGB -> Color Ramp) ----------
def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)
def toon(name, stops, image=None):
    mat = bpy.data.materials.new(name); mat.use_nodes = True
    nt = mat.node_tree; nodes, links = nt.nodes, nt.links
    for n in list(nodes):
        nodes.remove(n)
    out = nodes.new("ShaderNodeOutputMaterial")
    rgb = nodes.new("ShaderNodeShaderToRGB")
    links.new(nodes.new("ShaderNodeBsdfDiffuse").outputs[0], rgb.inputs[0])
    ramp = nodes.new("ShaderNodeValToRGB"); cr = ramp.color_ramp; cr.interpolation = 'CONSTANT'
    cr.elements.remove(cr.elements[-1])
    cr.elements[0].position, cr.elements[0].color = stops[0][0], lin(*stops[0][1])
    for pos, col in stops[1:]:
        cr.elements.new(pos).color = lin(*col)
    links.new(rgb.outputs[0], ramp.inputs[0])
    emit = nodes.new("ShaderNodeEmission")
    color = ramp.outputs[0]
    if image:
        tex = nodes.new("ShaderNodeTexImage"); tex.image = image
        attr = nodes.new("ShaderNodeVertexColor"); attr.layer_name = "AO"
        for factor in (tex.outputs["Color"], attr.outputs["Color"]):
            mul = nodes.new("ShaderNodeVectorMath"); mul.operation = 'MULTIPLY'
            links.new(color, mul.inputs[0]); links.new(factor, mul.inputs[1])
            color = mul.outputs[0]
    links.new(color, emit.inputs["Color"])
    surface = emit.outputs[0]
    if image:
        cut = nodes.new("ShaderNodeMath"); cut.operation = 'GREATER_THAN'; cut.inputs[1].default_value = 0.5
        links.new(tex.outputs["Alpha"], cut.inputs[0])
        mix = nodes.new("ShaderNodeMixShader")
        links.new(cut.outputs[0], mix.inputs[0])
        links.new(nodes.new("ShaderNodeBsdfTransparent").outputs[0], mix.inputs[1])
        links.new(surface, mix.inputs[2])
        surface = mix.outputs[0]
    links.new(surface, out.inputs["Surface"])
    return mat
leaf_img = bpy.data.images.load(os.path.join(ROOT, "textures", "folhas_cacho.png"))
leaf_me.materials.append(toon("arbusto_folhas", [(0.0, (0.36, 0.5, 0.62)), (0.15, (0.58, 0.72, 0.76)),
                              (0.4, (0.82, 0.9, 0.86)), (0.7, (1.0, 1.0, 0.94))], leaf_img))
wood_me.materials.append(toon("arbusto_galhos", [(0.0, (0.36, 0.28, 0.27)), (0.3, (0.66, 0.53, 0.43))]))
sun = bpy.data.objects.new("Sol", bpy.data.lights.new("Sol", 'SUN'))
sun.data.energy = 4.0; sun.rotation_euler = (math.radians(45), 0, math.radians(-40))
sc.collection.objects.link(sun)
sc.view_settings.view_transform = 'Standard'

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "arbusto_anime.blend"))
for o in bpy.context.view_layer.objects:
    o.select_set(o in (leaves, wood))
bpy.context.view_layer.objects.active = leaves
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "models", "arbusto_anime.glb"), export_format='GLB',
    use_selection=True, export_normals=True, export_texcoords=True, export_materials='NONE',
    export_vertex_color='ACTIVE', export_active_vertex_color_when_no_material=True,
    export_cameras=False, export_lights=False)
zs = [v.z for v in verts]; xs = [v.x for v in verts]
print("ARBUSTO cartoes", len(faces), "topo", round(max(zs), 2), "base", round(min(zs), 2),
      "largura", round(max(xs) - min(xs), 2), "AO mediana", round(float(np.median(values)), 2))
