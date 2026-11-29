## Minérios do jogo (referência do usuário: referencias/minerios.png): pedras angulosas de faces
## grandes, com veios em relevo, uns caroços facetados meio enterrados na face da pedra. A mesma
## forma serve para ferro, cobre e estanho; o jogo pinta a rocha e o veio com a cor de cada um.
## Cada forma sai num glb próprio, com dois nós: `Minerio_Rocha` e `Minerio_Veio`. AO e o tom de
## cada face (escuro, base ou claro) na cor de vértice.
## Já na escala do jogo: y = 0 é o chão e o centro do monte fica na origem. Cada pedra entra uns
## 12% da própria altura no chão, para não flutuar em encosta.
## Monta as quatro formas, calcula o AO, salva o .blend e exporta models/minerio_<forma>.glb.
## Rodar: blender -b --python minerios.py
import bpy, bmesh, math, random, os
import numpy as np
from mathutils import Vector, Euler, Quaternion
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BURY = 0.12

# Cada pedra: (x, y, meia largura, meia profundidade, meia altura, inclinação em graus,
# pontos do casco, quantos veios). Menos pontos dão faces maiores e mais angulosas.
SHAPES = {
    # Como na referência: pedra alta inclinada, outra mais baixa encostada e pedrinhas no pé.
    "monte": (3, [
        (-0.25, 0.15, 0.8, 0.7, 1.65, 10, 19, 3),
        (0.95, 0.35, 0.8, 0.65, 0.8, 6, 20, 2),
        (-1.05, -0.75, 0.42, 0.38, 0.32, 4, 18, 1),
        (-0.15, -1.0, 0.5, 0.42, 0.38, 4, 18, 1),
        (0.6, -0.75, 0.2, 0.18, 0.16, 0, 17, 0),
        (-0.55, -1.45, 0.15, 0.14, 0.12, 0, 16, 0),
    ]),
    # Um pedregulho largo e alto com duas pedras no pé.
    "pedregulho": (7, [
        (0.0, 0.0, 1.25, 1.1, 1.95, 6, 21, 4),
        (1.25, -0.8, 0.45, 0.4, 0.38, 4, 18, 1),
        (-0.9, -1.05, 0.28, 0.25, 0.22, 0, 17, 0),
    ]),
    # Quatro pedras médias juntas.
    "grupo": (13, [
        (-0.35, 0.3, 0.7, 0.6, 1.55, 8, 19, 2),
        (0.75, 0.15, 0.65, 0.55, 1.15, 6, 19, 2),
        (0.1, -0.75, 0.6, 0.5, 0.9, 5, 18, 1),
        (-1.0, -0.45, 0.45, 0.4, 0.6, 4, 18, 1),
    ]),
    # Punhado de seis pedras pequenas.
    "punhado": (19, [
        (0.0, 0.1, 0.5, 0.45, 0.9, 8, 18, 2),
        (0.75, 0.35, 0.4, 0.35, 0.6, 5, 18, 1),
        (-0.7, 0.3, 0.38, 0.33, 0.5, 5, 18, 1),
        (0.4, -0.6, 0.35, 0.3, 0.42, 4, 17, 1),
        (-0.45, -0.6, 0.28, 0.25, 0.32, 0, 17, 0),
        (1.1, -0.35, 0.2, 0.18, 0.18, 0, 16, 0),
    ]),
}

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.collections):
    for d in list(coll):
        coll.remove(d)
sc = bpy.context.scene

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

# Cores só para ver no Blender: o jogo troca pela cor de cada minério (aqui, o ferro).
COLORS = {"Rocha": (0.33, 0.31, 0.33), "Veio": (0.78, 0.20, 0.20)}
MATERIALS = {}
for part, color in COLORS.items():
    mat = bpy.data.materials.new("Minerio_" + part)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs["Base Color"].default_value = lin(*color)
    bsdf.inputs["Roughness"].default_value = 1.0
    mat.diffuse_color = lin(*color)
    MATERIALS[part] = mat

def hull(rnd, size, points, join_angle, cuts=()):
    """Casco convexo de pontos espalhados por igual num elipsoide (espiral de Fibonacci com um
    pouco de sorteio), com as faces quase coplanares fundidas. Espalhados por igual, os pontos
    dão pedra blocuda em vez de pontuda. Cada corte (normal, fração) achata os pontos que passam
    do plano, o que deixa uma face grande e reta, como pedra lascada."""
    bm = bmesh.new()
    turn = rnd.uniform(0, 2 * math.pi)
    for i in range(points):
        z = 1 - 2 * (i + 0.5) / points
        a = turn + i * math.pi * (3 - math.sqrt(5)) + rnd.uniform(-0.35, 0.35)
        r = math.sqrt(1 - z * z)
        d = Vector((r * math.cos(a), r * math.sin(a), z + rnd.uniform(-0.12, 0.12))).normalized()
        p = Vector((d.x * size.x, d.y * size.y, d.z * size.z)) * rnd.uniform(0.9, 1.0)
        for n, fraction in cuts:
            reach = Vector((n.x * size.x, n.y * size.y, n.z * size.z)).length * fraction
            if p.dot(n) > reach:
                p -= n * (p.dot(n) - reach)
        bm.verts.new(p)
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(join_angle), verts=bm.verts, edges=bm.edges)
    return bm

def append(target, bm):
    me = bpy.data.meshes.new("tmp")
    bm.to_mesh(me); bm.free()
    target.from_mesh(me)
    bpy.data.meshes.remove(me)

def build_rock(rnd, rock_bm, vein_bm, x, y, sx, sy, sz, tilt, points, veins):
    # topo cortado em diagonal e dois lados lascados
    top = Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), 1)).normalized()
    cuts = [(top, rnd.uniform(0.6, 0.75))]
    for _ in range(2):
        a = rnd.uniform(0, 2 * math.pi)
        cuts.append((Vector((math.cos(a), math.sin(a), rnd.uniform(-0.2, 0.4))).normalized(),
                     rnd.uniform(0.7, 0.82)))
    bm = hull(rnd, Vector((sx, sy, sz)), points, 10, cuts)
    for v in bm.verts:                            # base mais larga que o alto
        v.co.xy *= 1.08 - 0.22 * (v.co.z / sz)
    turn = Euler((math.radians(rnd.uniform(-tilt, tilt)), math.radians(rnd.uniform(-tilt, tilt)),
                  rnd.uniform(0, 2 * math.pi)))
    bmesh.ops.rotate(bm, verts=bm.verts, matrix=turn.to_matrix())
    zmin = min(v.co.z for v in bm.verts)
    zmax = max(v.co.z for v in bm.verts)
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector((x, y, -zmin - (zmax - zmin) * BURY)))
    height = (zmax - zmin) * (1 - BURY)
    # Veios: nas faces maiores que olham para o lado ou para cima, uma placa facetada deitada na
    # face, com um terço da espessura para fora, às vezes com uma ou duas menores do lado.
    bm.normal_update()
    faces = sorted((f for f in bm.faces if f.normal.z > -0.1 and f.calc_center_median().z > 0.2 * height),
                   key=lambda f: -f.calc_area())
    for face in faces[:veins]:
        normal = face.normal.copy()
        center = face.calc_center_median()
        corner = rnd.choice(face.verts).co
        edge = max(face.edges, key=lambda e: e.calc_length())
        along = (edge.verts[1].co - edge.verts[0].co).normalized()
        along.rotate(Quaternion(normal, rnd.uniform(-0.4, 0.4)))
        side = normal.cross(along)
        frame = np.array([along, side, normal]).T
        size = min(math.sqrt(face.calc_area()) * 0.6, min(sx, sy, sz) * 0.9)
        spot = center.lerp(corner, rnd.uniform(0.0, 0.25))
        for k in range(rnd.choice((1, 2, 2, 3))):
            length = size * (1.0 if k == 0 else rnd.uniform(0.35, 0.5))
            thick = length * 0.3
            lump = hull(rnd, Vector((length, length * rnd.uniform(0.5, 0.7), thick)), 14, 12)
            offset = Vector((0, 0, 0)) if k == 0 else \
                (along * rnd.choice((-1, 1)) * size * 1.15 + side * rnd.uniform(-0.4, 0.4) * size)
            for v in lump.verts:
                v.co = Vector(frame @ np.array(v.co)) + spot + offset - normal * thick * 0.35
            append(vein_bm, lump)
    append(rock_bm, bm)

def make_object(name, bm, part, collection):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me); bm.free()
    assert not me.validate(verbose=True), "malha inválida em " + name
    for p in me.polygons:
        p.use_smooth = False                     # facetado, como as pedras
    me.materials.append(MATERIALS[part])
    ob = bpy.data.objects.new(name, me)
    collection.objects.link(ob)
    return ob

# Tom de cada face, gravado no verde da cor de vértice: 0 é o escuro, 0,5 o tom base e 1 o claro.
# O jogo troca pelo tom de cada minério. Na rocha a maior parte é base, com algumas faces mais
# claras ou mais escuras, como pinceladas; no veio as faces viradas para cima brilham e as outras
# se dividem entre os três tons, como um cristal facetado.
TONE_DARK, TONE_BASE, TONE_LIGHT = 0.0, 0.5, 1.0

def face_tone(part, normal, rnd):
    roll = rnd.random()
    if part == "Rocha":
        return TONE_LIGHT if roll < 0.25 else TONE_DARK if roll < 0.5 else TONE_BASE
    if normal.z > 0.6 or roll < 0.3:
        return TONE_LIGHT
    return TONE_DARK if roll < 0.55 else TONE_BASE

def bake_ao(parts, rnd):
    """AO por face contra as peças e um chão em y = 0, que só serve para escurecer o pé. O AO vai
    no vermelho e no azul da cor de vértice e o tom da face (face_tone), no verde."""
    ground = bmesh.new()
    bmesh.ops.create_grid(ground, x_segments=1, y_segments=1, size=6.0)
    trees = [BVHTree.FromBMesh(ground)]
    dg = bpy.context.evaluated_depsgraph_get()
    trees += [BVHTree.FromObject(o, dg) for o in parts]
    ground.free()
    dirs = [Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized() for _ in range(32)]
    reach = 0.8
    report = {}
    for ob, part in zip(parts, ("Rocha", "Veio")):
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
                for tree in trees:
                    loc, _, _, dist = tree.ray_cast(p.center + n * 0.005, d, reach)
                    if loc is not None:
                        hits += 1.0 - 0.6 * dist / reach
                        break
            value = 1.0 - 0.7 * hits / len(dirs)
            vals.append(value)
            tone = face_tone(part, n, rnd)
            for li in p.loop_indices:
                colors[li, :3] = (value, tone, value)
        ao.data.foreach_set("color", colors.ravel())
        report[ob.name] = round(float(np.median(vals)), 2)
    return report

built = {}
for shape, (seed, rocks) in SHAPES.items():
    rnd = random.Random(seed)
    collection = bpy.data.collections.new(shape)
    sc.collection.children.link(collection)
    rock_bm, vein_bm = bmesh.new(), bmesh.new()
    for rock in rocks:
        build_rock(rnd, rock_bm, vein_bm, *rock)
    title = shape.capitalize()
    parts = (make_object(title + "_Rocha", rock_bm, "Rocha", collection),
             make_object(title + "_Veio", vein_bm, "Veio", collection))
    built[shape] = (parts, bake_ao(parts, rnd))

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "minerios.blend"))
# No glb os nós saem como Minerio_Rocha e Minerio_Veio, o nome que o jogo procura.
for shape, (parts, report) in built.items():
    names = [o.name for o in parts]
    for o, part in zip(parts, ("Rocha", "Veio")):
        o.name = "Minerio_" + part
    for o in bpy.context.view_layer.objects:
        o.select_set(o in parts)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "models", "minerio_%s.glb" % shape),
        export_format='GLB', use_selection=True, export_normals=True, export_materials='EXPORT',
        export_vertex_color='ACTIVE', export_cameras=False, export_lights=False)
    for o, name in zip(parts, names):
        o.name = name
    allz = [v.co.z for o in parts for v in o.data.vertices]
    allx = [v.co.x for o in parts for v in o.data.vertices]
    print("MINERIO", shape, "tris", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in parts},
          "topo", round(max(allz), 3), "largura", round(max(allx) - min(allx), 2), "AO", report)
