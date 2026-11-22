## Árvore estilo anime, seguindo guias/arvore-anime-folhagem.md (sessão 1, Blender).
## Copa: tufos de cartões com alpha em pincelada, normais esféricas por tufo, cartões girados em 3D,
## shader Diffuse -> Shader to RGB -> Color Ramp, AO multiplicado e gradiente na luz.
## Rodar: blender -b --python arvore_anime.py -- <variante>, com a variante de 1 a 4 (VARIANTS).
import bpy, math, random, sys
import numpy as np
from mathutils import Vector

# Formas da árvore. A 1 é a árvore original; as outras mudam a copa e o tronco.
# crown/rad: centro e raios da copa oval. trunk_top: altura do tronco. lean: quanto o topo do
# tronco sai para o lado (x, y), em curva. branch_min: altura mínima onde saem os galhos.
VARIANTS = {
    "1": dict(seed=8, edge_seed=11, crown=(0, 0, 6.2), rad=(2.5, 2.5, 3.1), tufts=26,
              trunk_top=8.2, lean=(0.0, 0.0), branch_min=3.3),
    "2": dict(seed=21, edge_seed=22, crown=(0, 0, 7.2), rad=(2.0, 2.1, 3.9), tufts=26,
              trunk_top=9.6, lean=(0.0, 0.0), branch_min=4.2),       # alta e estreita
    "3": dict(seed=34, edge_seed=35, crown=(0, 0, 5.4), rad=(3.4, 3.1, 2.3), tufts=32,
              trunk_top=6.8, lean=(0.0, 0.0), branch_min=2.8),       # larga e baixa
    "4": dict(seed=47, edge_seed=48, crown=(2.2, 0.4, 5.7), rad=(2.8, 2.2, 2.5), tufts=24,
              trunk_top=7.2, lean=(2.3, 0.4), branch_min=2.6),       # torta, copa de lado
}
VARIANT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "1"
V = VARIANTS[VARIANT]
NAME = "arvore_anime" if VARIANT == "1" else "arvore_anime_" + VARIANT

OUT = "/tmp/claude-1000/-var-mnt-HD-Godot-jogo-do-passaro/e9ea1f73-169d-4b4a-87c3-1964adef30fc/scratchpad/anime/"

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

# ---------- limpeza ----------
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.node_groups,
             bpy.data.lights, bpy.data.cameras):
    for d in list(coll):
        coll.remove(d)

sc = bpy.context.scene

# ---------- textura: folha em pincelada (só o alpha importa) ----------
N = 256
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
u = (yy - 14) / (N - 28)                       # 0 na base, 1 na ponta
center = N * 0.5 + 16 * np.sin(np.pi * np.clip(u, 0, 1)) - 6
rng = np.random.RandomState(3)
ragged = np.ones(N, np.float32)
for f, a in ((5, 0.06), (11, 0.03)):
    ragged += a * np.sin(np.arange(N) * f / N * 2 * np.pi + rng.uniform(0, 6))
width = 62 * np.power(np.sin(np.pi * np.clip(u, 0, 1) ** 0.75), 0.85) * ragged[np.clip(yy.astype(int), 0, N - 1)]
width = np.where(u < 0.08, np.maximum(width, 3.0 * (u > 0)), width)   # talinho da pincelada
dist = np.abs(xx - center)
alpha = np.clip((width - dist) * 0.6 + 0.5, 0, 1) * ((u >= 0) & (u <= 1))
pix = np.ones((N, N, 4), np.float32)
pix[..., 3] = alpha
leaf_img = bpy.data.images.new("folha_pincelada", N, N, alpha=True)
leaf_img.pixels.foreach_set(pix.ravel())
leaf_img.filepath_raw = OUT + "folha_pincelada.png"
leaf_img.file_format = 'PNG'
leaf_img.save()

# ---------- cena: Standard, fundo sem luz, câmera teleobjetiva, um sol ----------
sc.render.engine = 'BLENDER_EEVEE'
sc.view_settings.view_transform = 'Standard'
sc.render.resolution_x, sc.render.resolution_y = 1280, 720
sc.eevee.taa_render_samples = 48

world = bpy.data.worlds.get("World") or bpy.data.worlds.new("World")
sc.world = world
world.use_nodes = True
wn = world.node_tree.nodes
for n in list(wn):
    wn.remove(n)
w_out = wn.new("ShaderNodeOutputWorld")
w_dark = wn.new("ShaderNodeBackground"); w_dark.inputs[1].default_value = 0.0
w_sky = wn.new("ShaderNodeBackground"); w_sky.inputs[0].default_value = lin(0.72, 0.86, 0.93); w_sky.inputs[1].default_value = 1.0
w_path = wn.new("ShaderNodeLightPath")
w_mix = wn.new("ShaderNodeMixShader")
wl = world.node_tree.links
wl.new(w_path.outputs["Is Camera Ray"], w_mix.inputs[0])
wl.new(w_dark.outputs[0], w_mix.inputs[1]); wl.new(w_sky.outputs[0], w_mix.inputs[2])
wl.new(w_mix.outputs[0], w_out.inputs[0])

CROWN = Vector(V["crown"])
RAD = Vector(V["rad"])
SCALE = 1.5                               # escala final da árvore inteira
# Cartões na proporção da superfície da copa: 1946 (e 650 na casca) na árvore original.
CROWN_AREA = (RAD.x * RAD.y + RAD.x * RAD.z + RAD.y * RAD.z) / 21.75
LEAF_TOTAL = round(1946 * CROWN_AREA)
sun_data = bpy.data.lights.new("Sol", 'SUN')
sun_data.energy = 4.0
sun_data.angle = math.radians(2)
sun = bpy.data.objects.new("Sol", sun_data)
sc.collection.objects.link(sun)
sun.location = CROWN * SCALE                      # o gradiente usa as coordenadas do sol
sun.rotation_euler = (math.radians(50), 0, math.radians(-45))

cam_data = bpy.data.cameras.new("Camera"); cam_data.lens = 135
cam = bpy.data.objects.new("Camera", cam_data)
sc.collection.objects.link(cam)
cam.location = (0, -117, 7.8)
cam.rotation_euler = (math.radians(90), 0, 0)
sc.camera = cam

# ---------- materiais toon (Shader to RGB -> Color Ramp) ----------
def new_nodes(mat):
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    return nt, nt.nodes, nt.links

def sock(node, identifier, outputs=False):
    for s in (node.outputs if outputs else node.inputs):
        if s.identifier == identifier:
            return s
    raise KeyError(identifier)

def ramp(nodes, stops):
    r = nodes.new("ShaderNodeValToRGB")
    cr = r.color_ramp
    cr.interpolation = 'CONSTANT'
    while len(cr.elements) > 1:
        cr.elements.remove(cr.elements[-1])
    cr.elements[0].position = stops[0][0]; cr.elements[0].color = lin(*stops[0][1])
    for pos, col in stops[1:]:
        e = cr.elements.new(pos); e.color = lin(*col)
    return r

def multiply(nodes, links, a, b):
    m = nodes.new("ShaderNodeMix"); m.data_type = 'RGBA'; m.blend_type = 'MULTIPLY'
    m.inputs[0].default_value = 1.0
    links.new(a, sock(m, "A_Color")); links.new(b, sock(m, "B_Color"))
    return sock(m, "Result_Color", True)

def toon(name, stops, normal_attr=None, alpha_image=None, ao_power=1.4, light_gradient=True):
    mat = bpy.data.materials.new(name)
    nt, nodes, links = new_nodes(mat)
    out = nodes.new("ShaderNodeOutputMaterial")
    diffuse = nodes.new("ShaderNodeBsdfDiffuse")
    diffuse.inputs["Color"].default_value = (1, 1, 1, 1)
    diffuse.inputs["Roughness"].default_value = 0.0
    if normal_attr:
        attr = nodes.new("ShaderNodeAttribute"); attr.attribute_name = normal_attr
        links.new(attr.outputs["Vector"], diffuse.inputs["Normal"])
    to_rgb = nodes.new("ShaderNodeShaderToRGB")
    links.new(diffuse.outputs[0], to_rgb.inputs[0])
    r = ramp(nodes, stops)
    if normal_attr:
        # Meio Lambert na normal do tufo, sem sombra projetada, misturado com a luz real.
        # Assim cada tufo lê como uma bola mesmo quando os cartões se sombreiam entre si.
        sun_dir = sun.matrix_world.to_3x3() @ Vector((0, 0, 1))
        sd = nodes.new("ShaderNodeCombineXYZ")
        for i, v in enumerate(sun_dir):
            sd.inputs[i].default_value = v
        dot = nodes.new("ShaderNodeVectorMath"); dot.operation = 'DOT_PRODUCT'
        links.new(attr.outputs["Vector"], dot.inputs[0]); links.new(sd.outputs[0], dot.inputs[1])
        half = nodes.new("ShaderNodeMath"); half.operation = 'MULTIPLY_ADD'
        half.inputs[1].default_value = 0.5; half.inputs[2].default_value = 0.5
        links.new(dot.outputs["Value"], half.inputs[0])
        bw = nodes.new("ShaderNodeRGBToBW")
        links.new(to_rgb.outputs["Color"], bw.inputs[0])
        blend = nodes.new("ShaderNodeMix"); blend.data_type = 'FLOAT'
        blend.inputs[0].default_value = 0.5
        links.new(bw.outputs[0], sock(blend, "A_Float")); links.new(half.outputs[0], sock(blend, "B_Float"))
        links.new(sock(blend, "Result_Float", True), r.inputs["Fac"])
    else:
        links.new(to_rgb.outputs["Color"], r.inputs["Fac"])
    color = r.outputs["Color"]
    # AO multiplicado, reforçado com Power (manchas escuras dentro da copa)
    ao = nodes.new("ShaderNodeAmbientOcclusion"); ao.samples = 16
    ao.inputs["Distance"].default_value = 1.0
    ao.inputs["Distance"].default_value = 0.6
    pw = nodes.new("ShaderNodeMath"); pw.operation = 'POWER'; pw.inputs[1].default_value = ao_power
    links.new(ao.outputs["AO"], pw.inputs[0])
    ao_range = nodes.new("ShaderNodeMapRange")
    ao_range.inputs["To Min"].default_value = 0.5
    links.new(pw.outputs[0], ao_range.inputs["Value"])
    color = multiply(nodes, links, color, ao_range.outputs["Result"])
    if light_gradient:
        # gradiente nas coordenadas do sol: o lado oposto à luz escurece igual em todos os tufos
        tc = nodes.new("ShaderNodeTexCoord"); tc.object = sun
        sep = nodes.new("ShaderNodeSeparateXYZ")
        links.new(tc.outputs["Object"], sep.inputs[0])
        mr = nodes.new("ShaderNodeMapRange"); mr.interpolation_type = 'SMOOTHSTEP'
        mr.inputs["From Min"].default_value = -3.2 * SCALE; mr.inputs["From Max"].default_value = 2.0 * SCALE
        mr.inputs["To Min"].default_value = 0.55; mr.inputs["To Max"].default_value = 1.0
        links.new(sep.outputs["Z"], mr.inputs["Value"])
        color = multiply(nodes, links, color, mr.outputs["Result"])
    emit = nodes.new("ShaderNodeEmission")
    links.new(color, emit.inputs["Color"])
    surface = emit.outputs[0]
    if alpha_image:
        tex = nodes.new("ShaderNodeTexImage"); tex.image = alpha_image; tex.extension = 'CLIP'
        clamp = nodes.new("ShaderNodeClamp"); clamp.inputs["Min"].default_value = 0.01
        cut = nodes.new("ShaderNodeMath"); cut.operation = 'GREATER_THAN'; cut.inputs[1].default_value = 0.5
        links.new(tex.outputs["Alpha"], clamp.inputs["Value"])
        links.new(clamp.outputs[0], cut.inputs[0])
        transp = nodes.new("ShaderNodeBsdfTransparent")
        mix = nodes.new("ShaderNodeMixShader")
        links.new(cut.outputs[0], mix.inputs[0])
        links.new(transp.outputs[0], mix.inputs[1]); links.new(surface, mix.inputs[2])
        surface = mix.outputs[0]
        mat.surface_render_method = 'DITHERED'
        mat.use_transparent_shadow = True
        mat.use_backface_culling = False
    links.new(surface, out.inputs["Surface"])
    return mat

# Rampa de verdes de anime: sombra no mesmo matiz, levemente fria, nunca cinza.
LEAF_STOPS = [
    (0.00, (0.11, 0.33, 0.31)),
    (0.30, (0.19, 0.48, 0.30)),
    (0.52, (0.40, 0.68, 0.25)),
    (0.78, (0.68, 0.87, 0.34)),
]
BARK_STOPS = [
    (0.00, (0.16, 0.10, 0.09)),
    (0.30, (0.30, 0.19, 0.14)),
    (0.70, (0.45, 0.30, 0.21)),
]
GRASS_STOPS = [
    (0.00, (0.22, 0.46, 0.25)),
    (0.30, (0.47, 0.73, 0.26)),
]
leaf_mat = toon("folha_anime", LEAF_STOPS, normal_attr="normal_tufo", alpha_image=leaf_img)
bark_mat = toon("tronco_anime", BARK_STOPS, light_gradient=False)
grass_mat = toon("chao_anime", GRASS_STOPS, ao_power=1.0, light_gradient=False)

# ---------- forma: tufos dentro de uma copa oval ----------
rnd = random.Random(V["seed"])
tufts = []                        # (centro, raio)
tries = 0
while len(tufts) < V["tufts"] and tries < 30000:
    tries += 1
    d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
    if d.length > 1 or d.length < 0.5:
        continue
    c = CROWN + Vector((d.x * RAD.x, d.y * RAD.y, d.z * RAD.z))
    r = rnd.uniform(1.15, 1.7) * (1.1 - 0.25 * max(0, d.z))
    if any((c - c2).length < (r + r2) * 0.5 for c2, r2 in tufts):
        continue
    tufts.append((c, r))

# ---------- cartões de folha, girados em 3D em volta da normal do tufo ----------
verts, faces, uvs, normals = [], [], [], []
area = sum(r * r for _, r in tufts)
for c, r in tufts:
    stretch = Vector((rnd.uniform(0.9, 1.15), rnd.uniform(0.9, 1.15), rnd.uniform(0.8, 1.0)))
    count = round(LEAF_TOTAL * r * r / area)
    for _ in range(count):
        # ponto na superfície do tufo (um pouco para dentro), como o emissor do vídeo
        d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
        p = c + Vector((d.x * stretch.x, d.y * stretch.y, d.z * stretch.z)) * r * rnd.uniform(0.75, 1.0)
        q = p - c
        n = Vector((q.x / stretch.x ** 2, q.y / stretch.y ** 2, q.z / stretch.z ** 2)).normalized()
        size = 0.32 * rnd.uniform(0.75, 1.25)          # Scale Randomness ~0.25
        ang = rnd.uniform(0, 2 * math.pi)
        face_n = (n + Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))) * 0.7).normalized()
        helper = Vector((0, 0, 1)) if abs(face_n.z) < 0.9 else Vector((1, 0, 0))
        e1 = helper.cross(face_n).normalized(); e2 = face_n.cross(e1)
        ax = (e1 * math.cos(ang) + e2 * math.sin(ang)) * size * 0.5
        ay = (-e1 * math.sin(ang) + e2 * math.cos(ang)) * size * 0.5
        first = len(verts)
        for sx, sy, uv in ((-1, -1, (0, 0)), (1, -1, (1, 0)), (1, 1, (1, 1)), (-1, 1, (0, 1))):
            verts.append(p + ax * sx + ay * sy)
            uvs.append(uv)
            normals.append(n)
        faces.append((first, first + 1, first + 2, first + 3))

# ---------- cartões extras na casca da copa ----------
# Com o cacho de folhas pequenas (folhas_cacho.py) a borda da copa ficava vazada. Os extras só
# nascem onde o tufo está virado para fora e perto da casca da copa. Sorteio próprio, para os
# cartões de cima continuarem nos mesmos lugares.
EDGE_TOTAL = round(650 * CROWN_AREA)
EDGE_FACING = 0.35           # quanto o ponto do tufo precisa olhar para fora da copa
EDGE_SHELL = 0.85            # distância mínima do centro, em fração do raio da copa
edge_rnd = random.Random(V["edge_seed"])
edge_count = 0
while edge_count < EDGE_TOTAL:
    c, r = edge_rnd.choices(tufts, weights=[r * r for _, r in tufts])[0]
    d = Vector((edge_rnd.gauss(0, 1), edge_rnd.gauss(0, 1), edge_rnd.gauss(0, 1))).normalized()
    p = c + d * r * edge_rnd.uniform(0.8, 1.0)
    rel = p - CROWN
    shell = Vector((rel.x / RAD.x, rel.y / RAD.y, rel.z / RAD.z))
    if shell.length < EDGE_SHELL or d.dot(shell.normalized()) < EDGE_FACING:
        continue
    n = d
    size = 0.32 * edge_rnd.uniform(0.75, 1.25)
    ang = edge_rnd.uniform(0, 2 * math.pi)
    face_n = (n + Vector((edge_rnd.gauss(0, 1), edge_rnd.gauss(0, 1), edge_rnd.gauss(0, 1))) * 0.7).normalized()
    helper = Vector((0, 0, 1)) if abs(face_n.z) < 0.9 else Vector((1, 0, 0))
    e1 = helper.cross(face_n).normalized(); e2 = face_n.cross(e1)
    ax = (e1 * math.cos(ang) + e2 * math.sin(ang)) * size * 0.5
    ay = (-e1 * math.sin(ang) + e2 * math.cos(ang)) * size * 0.5
    first = len(verts)
    for sx, sy, uv in ((-1, -1, (0, 0)), (1, -1, (1, 0)), (1, 1, (1, 1)), (-1, 1, (0, 1))):
        verts.append(p + ax * sx + ay * sy)
        uvs.append(uv)
        normals.append(n)
    faces.append((first, first + 1, first + 2, first + 3))
    edge_count += 1

leaf_me = bpy.data.meshes.new("Arvore_Folhas")
leaf_me.from_pydata([tuple(v) for v in verts], [], faces)
uv_layer = leaf_me.uv_layers.new(name="UVMap")
attr = leaf_me.attributes.new("normal_tufo", 'FLOAT_VECTOR', 'POINT')
attr.data.foreach_set("vector", [x for n in normals for x in n])
for loop in leaf_me.loops:
    uv_layer.data[loop.index].uv = uvs[loop.vertex_index]
for poly in leaf_me.polygons:
    poly.use_smooth = True
# Normais esféricas também como custom normals, que o glTF exporta.
leaf_me.normals_split_custom_set_from_vertices([tuple(n) for n in normals])
leaf_me.materials.append(leaf_mat)
leaves = bpy.data.objects.new("Arvore_Folhas", leaf_me)
sc.collection.objects.link(leaves)

# ---------- Geometry Nodes: inflar ----------
def gn_group(name):
    ng = bpy.data.node_groups.new(name, 'GeometryNodeTree')
    ng.interface.new_socket("Geometry", in_out='INPUT', socket_type='NodeSocketGeometry')
    ng.interface.new_socket("Geometry", in_out='OUTPUT', socket_type='NodeSocketGeometry')
    gi = ng.nodes.new("NodeGroupInput"); go = ng.nodes.new("NodeGroupOutput")
    return ng, gi, go

ng, gi, go = gn_group("GN_Inflar")
se = ng.nodes.new("GeometryNodeScaleElements"); se.domain = 'FACE'
se.inputs["Scale"].default_value = 1.3
ng.links.new(gi.outputs[0], se.inputs["Geometry"]); ng.links.new(se.outputs[0], go.inputs[0])
leaves.modifiers.new("Inflar", 'NODES').node_group = ng

# ---------- tronco e galhos (malha, ficam quase todos dentro da copa) ----------
wv, wf = [], []
def tube(points, radii, sides=7):
    t = (points[1] - points[0]).normalized()
    helper = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
    a = t.cross(helper).normalized()
    first = len(wv)
    for i, p in enumerate(points):
        if i > 0:
            t = (points[i] - points[i - 1]).normalized()
            a = (a - t * a.dot(t)).normalized()
        b = t.cross(a)
        for k in range(sides):
            ang = 2 * math.pi * k / sides
            wv.append(p + (a * math.cos(ang) + b * math.sin(ang)) * radii[i])
    for i in range(len(points) - 1):
        for k in range(sides):
            a0 = first + i * sides + k; b0 = first + i * sides + (k + 1) % sides
            wf.append((a0, b0, b0 + sides, a0 + sides))

TOP = V["trunk_top"]
def trunk_at(z):
    # ondulação leve e, na torta, a inclinação que cresce para cima
    bend = (z / TOP) ** 2
    return Vector((math.sin(z * 0.5) * 0.12 + V["lean"][0] * bend,
                   0.05 * math.cos(z) + V["lean"][1] * bend, z))

trunk = [trunk_at(z) for z in np.linspace(0, TOP, 10)]
tube(trunk, [0.17 * (1 - i / 9) ** 0.7 + 0.03 for i in range(10)], 8)
outer = sorted(tufts, key=lambda t: -(t[0] - CROWN).length)[:8]
for c, r in outer:
    z0 = max(V["branch_min"], min(TOP - 0.7, c.z - 1.2))
    start = trunk_at(z0)
    mid = start.lerp(c, 0.55) + Vector((0, 0, 0.35))
    tube([start, mid, c], [0.07, 0.045, 0.02], 5)
wood_me = bpy.data.meshes.new("Arvore_Galhos")
wood_me.from_pydata([tuple(v) for v in wv], [], wf)
for poly in wood_me.polygons:
    poly.use_smooth = True
wood_me.materials.append(bark_mat)
wood = bpy.data.objects.new("Arvore_Galhos", wood_me)
sc.collection.objects.link(wood)

# escala final: na malha, para o glTF sair já no tamanho certo
from mathutils import Matrix
for me in (leaf_me, wood_me):
    me.transform(Matrix.Scale(SCALE, 4))

# ---------- chão ----------
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
ground = bpy.context.object; ground.name = "Chao"
ground.data.materials.append(grass_mat)

sc.render.filepath = OUT + NAME + "_render.png"
bpy.ops.render.render(write_still=True)
cam.location = (9, -60, 9.0); cam.rotation_euler = (math.radians(90), 0, math.radians(8))
sc.render.filepath = OUT + NAME + "_render_perto.png"
bpy.ops.render.render(write_still=True)
cam.location = (0, -117, 7.8); cam.rotation_euler = (math.radians(90), 0, 0)
bpy.ops.wm.save_as_mainfile(filepath="/var/mnt/HD/Godot/jogo do passaro/fontes/arvore_anime/" + NAME + ".blend")
print("variante", VARIANT, "tufos", len(tufts), "cartoes", len(faces), "topo",
      round(max(v.co.z for v in leaf_me.vertices), 2))
