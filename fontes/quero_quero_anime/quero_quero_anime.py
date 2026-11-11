## Quero-quero anime estilizado: de pé, asas erguidas e abertas, bico aberto, crista fina na
## nuca. Formas grandes e lisas; as manchas da plumagem (máscara e peito pretos, cabeça cinza,
## costas oliva, ombro bronze, barriga branca) são materiais por face, cada um com a rampa toon
## em degraus das pedras, das árvores e do cacto (Shader to RGB -> Color Ramp, AO multiplicado).
## O pássaro olha para +Y (vira -Z, a frente, na Godot) e pisa em z = 0.
import bpy, math, os, sys
import bmesh
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quero_quero_asa as ASA

OUT = "/tmp/claude-1000/-var-mnt-HD-Godot-jogo-do-passaro/e9ea1f73-169d-4b4a-87c3-1964adef30fc/scratchpad/anime/"
BLEND = "/var/mnt/HD/Godot/jogo do passaro/fontes/quero_quero_anime/quero_quero_anime.blend"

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

# ---------- cena: Standard, fundo sem luz, um sol ----------
sc.render.engine = 'BLENDER_EEVEE'
sc.view_settings.view_transform = 'Standard'
sc.render.resolution_x, sc.render.resolution_y = 1280, 960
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

sun_data = bpy.data.lights.new("Sol", 'SUN')
sun_data.energy = 4.0
sun_data.angle = math.radians(2)
sun = bpy.data.objects.new("Sol", sun_data)
sc.collection.objects.link(sun)
sun.rotation_euler = (math.radians(45), 0, math.radians(120))

cam_data = bpy.data.cameras.new("Camera"); cam_data.lens = 50
cam = bpy.data.objects.new("Camera", cam_data)
sc.collection.objects.link(cam)
cam.location = (2.45, 1.25, 0.95)
cam.rotation_euler = (Vector((0, 0.0, 0.66)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
sc.camera = cam

# ---------- material toon (Shader to RGB -> Color Ramp), igual ao do cacto ----------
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

def toon(name, stops, ao_power=1.0):
    mat = bpy.data.materials.new(name)
    nt, nodes, links = new_nodes(mat)
    out = nodes.new("ShaderNodeOutputMaterial")
    diffuse = nodes.new("ShaderNodeBsdfDiffuse")
    diffuse.inputs["Color"].default_value = (1, 1, 1, 1)
    diffuse.inputs["Roughness"].default_value = 0.0
    to_rgb = nodes.new("ShaderNodeShaderToRGB")
    links.new(diffuse.outputs[0], to_rgb.inputs[0])
    r = ramp(nodes, stops)
    links.new(to_rgb.outputs["Color"], r.inputs["Fac"])
    color = r.outputs["Color"]
    # AO gravado na cor de vértice (quero_quero_bake_ao.py), o mesmo que vai para a Godot
    attr = nodes.new("ShaderNodeVertexColor"); attr.layer_name = "AO"
    pw = nodes.new("ShaderNodeMath"); pw.operation = 'POWER'; pw.inputs[1].default_value = ao_power
    links.new(attr.outputs["Color"], pw.inputs[0])
    ao_range = nodes.new("ShaderNodeMapRange")
    ao_range.inputs["To Min"].default_value = 0.45
    links.new(pw.outputs[0], ao_range.inputs["Value"])
    color = multiply(nodes, links, color, ao_range.outputs["Result"])
    emit = nodes.new("ShaderNodeEmission")
    links.new(color, emit.inputs["Color"])
    links.new(emit.outputs[0], out.inputs["Surface"])
    return mat

# Cada cor com a sombra no próprio matiz, puxada para o frio (lavanda), nunca cinza puro.
STOPS = {
    "branco": [(0.00, (0.56, 0.58, 0.72)), (0.22, (0.78, 0.80, 0.88)), (0.50, (0.97, 0.96, 0.92))],
    "cinza": [(0.00, (0.40, 0.41, 0.53)), (0.22, (0.60, 0.61, 0.67)), (0.50, (0.79, 0.79, 0.78))],
    "preto": [(0.00, (0.07, 0.07, 0.12)), (0.22, (0.14, 0.14, 0.20)), (0.62, (0.27, 0.27, 0.33))],
    "oliva": [(0.00, (0.26, 0.27, 0.30)), (0.22, (0.41, 0.40, 0.35)), (0.50, (0.56, 0.53, 0.42)),
              (0.82, (0.70, 0.66, 0.50))],
    "bronze": [(0.00, (0.36, 0.23, 0.24)), (0.22, (0.60, 0.37, 0.24)), (0.50, (0.79, 0.53, 0.31))],
    "vermelho": [(0.00, (0.46, 0.17, 0.25)), (0.22, (0.74, 0.29, 0.32)), (0.50, (0.89, 0.44, 0.42))],
    "bico": [(0.00, (0.58, 0.24, 0.32)), (0.22, (0.86, 0.39, 0.40)), (0.50, (0.97, 0.56, 0.52))],
    "pupila": [(0.00, (0.03, 0.03, 0.05)), (0.60, (0.10, 0.08, 0.10))],
}
MATS = list(STOPS)
M = {name: i for i, name in enumerate(MATS)}
materials = [toon("quero_" + name, STOPS[name], 0.6 if name == "preto" else 1.0) for name in MATS]
grass_mat = toon("grama_anime", [(0.00, (0.42, 0.52, 0.36)), (0.30, (0.70, 0.76, 0.44))])

# ---------- tubo liso varrido ao longo de um caminho ----------
def catmull(points, steps):
    pts = [points[0]] + points + [points[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for s in range(steps):
            t = s / steps
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t))
    out.append(points[-1])
    return out

def tube(bm, spec, sides=24, steps=6, cap_start=True, cap_end=True, side_hint=Vector((1, 0, 0))):
    """`spec`: pontos (x, y, z, raio, largura/altura). O anel é uma elipse: a largura vai no
    eixo `side_hint` (transportado ao longo do caminho) e a altura no outro. Fecha as pontas
    com cúpulas. Devolve as faces criadas."""
    path = catmull([np.array(p, float) for p in spec], steps)
    pos = [Vector(p[:3]) for p in path]
    frames = []
    side = side_hint.copy()
    for i, p in enumerate(pos):
        t = (pos[min(i + 1, len(pos) - 1)] - pos[max(i - 1, 0)]).normalized()
        side = (side - t * side.dot(t)).normalized()
        frames.append((p, t, side, t.cross(side)))
    rings_spec = [(f[0], f[2], f[3], max(path[i][3], 1e-4), path[i][4]) for i, f in enumerate(frames)]
    dome = 4
    if cap_end:
        p, t, s, u = frames[-1]; r, w = path[-1][3], path[-1][4]
        for j in range(1, dome + 1):
            a = j / (dome + 1) * math.pi / 2
            rings_spec.append((p + t * r * math.sin(a), s, u, r * math.cos(a), w))
    if cap_start:
        p, t, s, u = frames[0]; r, w = path[0][3], path[0][4]
        for j in range(1, dome + 1):
            a = j / (dome + 1) * math.pi / 2
            rings_spec.insert(0, (p - t * r * math.sin(a), s, u, r * math.cos(a), w))
    rings = []
    for p, s, u, r, w in rings_spec:
        ring = []
        for k in range(sides):
            ang = 2 * math.pi * k / sides
            ring.append(bm.verts.new(p + s * math.cos(ang) * r * w + u * math.sin(ang) * r))
        rings.append(ring)
    faces = []
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            faces.append(bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k])))
    if cap_end:
        p, t, _, _, _ = rings_spec[-1]
        apex = bm.verts.new(frames[-1][0] + frames[-1][1] * path[-1][3])
        for k in range(sides):
            faces.append(bm.faces.new((rings[-1][k], rings[-1][(k + 1) % sides], apex)))
    if cap_start:
        apex = bm.verts.new(frames[0][0] - frames[0][1] * path[0][3])
        for k in range(sides):
            faces.append(bm.faces.new((rings[0][(k + 1) % sides], rings[0][k], apex)))
    return faces

def make_object(name, bm, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me); bm.free()
    for p in me.polygons:
        p.use_smooth = smooth
    for m in materials:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    return ob

# ---------- corpo, pescoço e cabeça: metaballs fundidas numa malha só ----------
# As peças se juntam lisas, sem emenda nem dobra: pescoço na cabeça, peito no corpo, cauda e
# os ombros onde as asas entram. Com rigidez 2 e limiar 0,6 a superfície fica a 0,575 do raio
# do elemento, então cada medida abaixo já é o tamanho da superfície.
META_SURFACE = 0.575
META_RES = 0.007
TRIS_BODY = 9000
HEAD = Vector((0, 0.245, 0.95))
SHOULDER = Vector((0.07, 0.06, 0.675))

def meta_element(mb, kind, co, size, rot=None, half_length=0.0):
    """`size`: semi-eixos da superfície (x, y, z); a cápsula usa o x como raio."""
    el = mb.elements.new(type=kind)
    el.co = co
    el.stiffness = 2.0
    radius = max(size) / META_SURFACE
    el.radius = radius
    if kind == 'ELLIPSOID':
        el.size_x, el.size_y, el.size_z = (s / max(size) for s in size)
    if kind == 'CAPSULE':
        el.size_x = half_length
    if rot is not None:
        el.rotation = rot

def capsule(mb, a, b, r):
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    meta_element(mb, 'CAPSULE', (a + b) / 2, (r, r, r),
                 Vector((1, 0, 0)).rotation_difference(d), (b - a).length / 2)

mb = bpy.data.metaballs.new("QueroQuero_Meta")
mb.resolution = mb.render_resolution = META_RES
mb.threshold = 0.6
pitch = lambda deg: Matrix.Rotation(math.radians(deg), 4, 'X').to_quaternion()
meta_element(mb, 'ELLIPSOID', (0, -0.06, 0.52), (0.145, 0.225, 0.14), pitch(8))     # corpo
meta_element(mb, 'BALL', (0, 0.07, 0.585), (0.125, 0.125, 0.125))                 # peito
meta_element(mb, 'ELLIPSOID', (0, -0.31, 0.455), (0.09, 0.165, 0.034), pitch(10))  # cauda
capsule(mb, (0, 0.15, 0.67), (0, 0.205, 0.86), 0.056)                               # pescoço
meta_element(mb, 'ELLIPSOID', HEAD, (0.072, 0.085, 0.078), pitch(-6))               # cabeça
meta_element(mb, 'BALL', (0, 0.288, 0.948), (0.04, 0.04, 0.04))                    # testa
# Sem bola de ombro: a raiz da asa entra direto no corpo, e a junta fica lisa em qualquer
# ângulo da asa (com a bola, ela virava uma corcova quando a asa abaixava ou fechava).
meta_ob = bpy.data.objects.new("QueroQuero_Meta", mb)
sc.collection.objects.link(meta_ob)
dg = bpy.context.evaluated_depsgraph_get()
dense = bpy.data.meshes.new_from_object(meta_ob.evaluated_get(dg))
bpy.data.objects.remove(meta_ob); bpy.data.metaballs.remove(mb)
# Reduz para um número de triângulos de jogo, mantendo a forma.
tmp = bpy.data.objects.new("tmp", dense)
sc.collection.objects.link(tmp)
dec = tmp.modifiers.new("Reduz", 'DECIMATE')
dec.ratio = min(1.0, TRIS_BODY / max(1, sum(len(p.vertices) - 2 for p in dense.polygons)))
dg = bpy.context.evaluated_depsgraph_get()
light = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg))
bpy.data.objects.remove(tmp); bpy.data.meshes.remove(dense)
bm = bmesh.new()
bm.from_mesh(light)
bpy.data.meshes.remove(light)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
# As manchas são separadas por planos, e a malha é cortada em cada um: a borda vira uma linha
# limpa em vez da escada das faces.
PLANES = {
    "cauda_ponta": ((0, -0.37, 0), (0, -1, 0)),
    "cauda": ((0, -0.30, 0), (0, -1, 0)),
    "cabeca": ((0, 0, 0.86), (0, 0, 1)),
    "pescoco": ((0, 0, 0.67), (0, 0, 1)),
    "testa": ((0, 0.292, 0.95), (0, 1, 0.25)),             # máscara na frente da cabeça
    "queixo": ((0, 0.25, 0.925), (0, 0.5, -1)),            # e embaixo, até a garganta
    "garganta": ((0, 0.228, 0.9), (0, 1, 0)),              # o queixo só vale na frente do pescoço
    # risco preto na frente do pescoço que alarga para baixo até virar o babador do peito
    "risco": ((0, 0.205, 0.75), (0, 1, -0.45)),
    "peito_baixo": ((0, 0.15, 0.575), (0, 0.45, 1)),       # babador termina em V na frente
    "flanco": ((0, -0.1, 0.56), (0, 0.2, 1)),              # acima é costas
    "nuca": ((0, 0.02, 0.62), (0, 1, 0.6)),                # costas oliva, nuca cinza
}
for co, no in PLANES.values():
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=Vector(no).normalized())
bm.normal_update()

def ahead(name, c):
    co, no = PLANES[name]
    return (c - Vector(co)).dot(Vector(no)) > 0

for f in bm.faces:
    c = f.calc_center_median()
    if ahead("cauda_ponta", c):
        mat = "preto"                                          # cauda branca com a ponta preta
    elif ahead("cauda", c):
        mat = "branco"
    elif ahead("cabeca", c):
        mat = "preto" if ahead("testa", c) or (ahead("queixo", c) and ahead("garganta", c)) else "cinza"
    elif ahead("peito_baixo", c) and ahead("risco", c):
        mat = "preto"                                          # risco do pescoço e babador
    elif ahead("pescoco", c):
        mat = "cinza"
    elif ahead("flanco", c):
        mat = "cinza" if ahead("nuca", c) else "oliva"
    else:
        mat = "branco"                                         # flancos e barriga
    f.material_index = M[mat]
body = make_object("QueroQuero_Corpo", bm)

# ---------- crista: três fios finos saindo da nuca para trás ----------
bm = bmesh.new()
for dx, back, rise in ((0.0, 1.0, 1.0), (0.016, 0.82, 0.8), (-0.016, 0.7, 0.9)):
    tube(bm, [(dx * 0.4, 0.215, 1.015, 0.016, 1.0),
              (dx * 0.8, 0.215 - 0.07 * back, 1.06 + 0.01 * rise, 0.012, 1.0),
              (dx, 0.215 - 0.15 * back, 1.085 + 0.02 * rise, 0.008, 1.0),
              (dx * 1.1, 0.215 - 0.22 * back, 1.09 + 0.045 * rise, 0.002, 1.0)],
         sides=6, steps=4, cap_start=False, side_hint=Vector((1, 0, 0)))
for f in bm.faces:
    f.material_index = M["preto"]
crest = make_object("QueroQuero_Crista", bm)

# ---------- bico aberto: mandíbula de cima e de baixo, rosa com a ponta preta ----------
bm = bmesh.new()
base = Vector((0, 0.296, 0.948))                    # dentro da cabeça: a pele cobre a base
for name, angle, length, lift in (("cima", 9, 0.15, 0.008), ("baixo", -24, 0.132, -0.008)):
    d = Vector((0, math.cos(math.radians(angle - 6)), math.sin(math.radians(angle - 6))))
    up = Vector((1, 0, 0)).cross(d)
    start = base + up * lift
    hook = -0.012 if name == "cima" else 0.004               # ponta de cima curva um pouco para baixo
    pts = []
    for k, s in enumerate((0.0, 0.35, 0.7, 1.0)):
        p = start + d * length * s + up * hook * s * s
        r = 0.016 * (1 - s) ** 0.8 + 0.0015
        pts.append((p.x, p.y, p.z, r, 1.25))
    faces = tube(bm, pts, sides=12, steps=4, cap_start=False)
    for f in faces:
        along = (f.calc_center_median() - start).dot(d) / length
        f.material_index = M["preto" if along > 0.64 else "bico"]
beak = make_object("QueroQuero_Bico", bm)

# ---------- olhos: íris vermelha com a pupila preta, assentados na pele da cabeça ----------
head_tree = BVHTree.FromPolygons([v.co for v in body.data.vertices],
                                 [tuple(p.vertices) for p in body.data.polygons])
bm = bmesh.new()
for sx in (1, -1):
    n = Vector((0.86 * sx, 0.38, 0.33)).normalized()
    hit, _, _, _ = head_tree.ray_cast(HEAD, n, 0.2)
    center = hit - n * 0.005
    rot = n.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    for radius, push, flat, mat in ((0.027, 0.0, 0.55, "vermelho"), (0.014, 0.0125, 0.5, "pupila")):
        ret = bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=8, radius=radius)
        for v in ret["verts"]:
            v.co = center + n * push + (rot @ Vector((v.co.x, v.co.y, v.co.z * flat)))
        for f in {f for v in ret["verts"] for f in v.link_faces}:
            f.material_index = M[mat]
eyes = make_object("QueroQuero_Olhos", bm)

# ---------- pernas compridas e dedos, vermelho-rosado ----------
bm = bmesh.new()
for sx in (1, -1):
    x = 0.055 * sx
    tube(bm, [(x * 0.8, -0.03, 0.44, 0.022, 1.0), (x, -0.05, 0.33, 0.014, 1.0),
              (x * 1.05, -0.065, 0.235, 0.013, 1.0), (x * 1.1, -0.035, 0.12, 0.011, 1.0),
              (x * 1.15, -0.01, 0.018, 0.012, 1.0)], sides=10, steps=4, cap_start=False)
    foot = Vector((x * 1.15, -0.01, 0.014))
    for ang, length in ((-32, 0.075), (0, 0.088), (32, 0.075), (180, 0.03)):
        a = math.radians(ang + 6 * sx)
        d = Vector((math.sin(a) * (1 if ang != 180 else 0.3 * sx), math.cos(a), 0)).normalized()
        tip = foot + d * length
        tube(bm, [(*foot, 0.008, 1.0), (*(foot + d * length * 0.6 + Vector((0, 0, 0.002))), 0.006, 1.0),
                  (*tip, 0.0035, 1.0)], sides=8, steps=3, cap_start=False)
for f in bm.faces:
    f.material_index = M["vermelho"]
legs = make_object("QueroQuero_Pernas", bm)

# ---------- asas erguidas: penas soltas em três camadas (quero_quero_asa.py) ----------
def slab(bm, point, nu, nv, thick, mat_of):
    """Placa fina feita de uma superfície `point(u, v)` (no plano local da asa, normal +Z)
    com espessura `thick(u, v)`: faces de cima, de baixo e da borda. `mat_of(u, v, lado)`."""
    top, bot = [], []
    for i in range(nu + 1):
        rt, rb = [], []
        for j in range(nv + 1):
            u, v = i / nu, j / nv
            p = point(u, v); h = thick(u, v) * 0.5
            rt.append(p + Vector((0, 0, h))); rb.append(p - Vector((0, 0, h)))
        top.append(rt); bot.append(rb)
    return top, bot

def emit_slab(bm, top, bot, mat_of, xf, mirror):
    nu, nv = len(top) - 1, len(top[0]) - 1
    def V(p):
        q = xf @ p
        if mirror:
            q.x = -q.x
        return bm.verts.new(q)
    vt = [[V(p) for p in row] for row in top]
    vb = [[V(p) for p in row] for row in bot]
    def face(vs, mat):
        f = bm.faces.new(vs[::-1] if mirror else vs)
        f.material_index = M[mat]
    for i in range(nu):
        for j in range(nv):
            u, v = (i + 0.5) / nu, (j + 0.5) / nv
            face((vt[i][j], vt[i + 1][j], vt[i + 1][j + 1], vt[i][j + 1]), mat_of(u, v, "cima"))
            face((vb[i][j], vb[i][j + 1], vb[i + 1][j + 1], vb[i + 1][j]), mat_of(u, v, "baixo"))
    # bordas
    for i in range(nu):
        u = (i + 0.5) / nu
        face((vt[i][0], vb[i][0], vb[i + 1][0], vt[i + 1][0]), mat_of(u, 0.0, "cima"))
        face((vt[i + 1][nv], vb[i + 1][nv], vb[i][nv], vt[i][nv]), mat_of(u, 1.0, "cima"))
    for j in range(nv):
        v = (j + 0.5) / nv
        face((vt[0][j + 1], vb[0][j + 1], vb[0][j], vt[0][j]), mat_of(0.0, v, "cima"))
        face((vt[nu][j], vb[nu][j], vb[nu][j + 1], vt[nu][j + 1]), mat_of(1.0, v, "cima"))

def feather_point(origin, d, length, width, z0, curl):
    perp = Vector((-d.y, d.x, 0))
    def point(u, t):
        s = u
        t = t * 2 - 1
        # largura: base estreita, corpo cheio e ponta arredondada
        w = width * (0.55 + 0.45 * min(1.0, s * 3.0))
        if s > 0.55:
            w *= math.sqrt(max(0.0, 1 - ((s - 0.55) / 0.45) ** 2)) * 0.9 + 0.1
        p = origin + d * length * s + perp * t * w
        return p + Vector((0, 0, z0 - curl * math.sin(math.pi * s * 0.8) - 0.0015 * t * t))
    return point

def wing(bm, mirror):
    """Uma pena por vez, na ordem da tabela: a ordem das ilhas é a que o esqueleto usa."""
    xf = ASA.wing_xf(False)
    for f in ASA.FEATHERS:
        small = f["layer"] > 1
        pt = feather_point(f["root"], f["dir"], f["length"], f["width"] * 0.5, f["z"],
                           0.002 if small else 0.004)
        mat = lambda u, v, side, f=f: f["top"](u) if side == "cima" else f["bottom"](u)
        thick = lambda u, v, small=small: (0.005 if small else 0.006) * (1 - 0.5 * u)
        top, bot = slab(bm, pt, 6 if small else 10, 3, thick, mat)
        emit_slab(bm, top, bot, mat, xf, mirror)

bm = bmesh.new()
wing(bm, False)
wing(bm, True)
wings = make_object("QueroQuero_Asas", bm)

# ---------- chão ----------
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
ground = bpy.context.object; ground.name = "Chao"
ground.data.materials.append(grass_mat)

bpy.ops.wm.save_as_mainfile(filepath=BLEND)
PARTS = (body, crest, beak, eyes, legs, wings)
print("TRIS", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in PARTS})
print("ALTURA", round(max((o.matrix_world @ v.co).z for o in PARTS for v in o.data.vertices), 3))
