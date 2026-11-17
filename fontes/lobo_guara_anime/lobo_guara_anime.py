## Lobo-guará anime estilizado, mob terrestre: de pé, cabeça erguida e boca aberta. Mesmas
## diretrizes do quero-quero: corpo de metaballs fundidas numa malha lisa, manchas da pelagem
## cortadas na malha por planos (borda reta, sem escada), um material por cor com a rampa toon em
## degraus (Shader to RGB -> Color Ramp, AO multiplicado) e AO gravado na cor de vértice.
## Referência: vídeo do canal Animal TV (youtube 9chRMO_JcXU): pelagem canela-alaranjada, juba
## preta da nuca ao meio das costas, pernas compridas pretas como meias, focinho escuro com nariz
## preto, garganta branca, orelhas enormes brancas por dentro e cauda peluda de ponta branca.
## Estilizado: orelhas, olhos e pernas um pouco maiores que no animal.
## O lobo olha para +Y (vira -Z, a frente, na Godot) e pisa em z = 0.
import bpy, math
import bmesh
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

OUT = "/tmp/claude-1000/-var-mnt-HD-Godot-jogo-do-passaro/e9ea1f73-169d-4b4a-87c3-1964adef30fc/scratchpad/anime/"
BLEND = "/var/mnt/HD/Godot/jogo do passaro/fontes/lobo_guara_anime/lobo_guara_anime.blend"

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

# ---------- limpeza ----------
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.node_groups,
             bpy.data.lights, bpy.data.cameras, bpy.data.metaballs):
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
cam.location = (2.6, 1.7, 1.25)
cam.rotation_euler = (Vector((0, 0.05, 0.72)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
sc.camera = cam

# ---------- material toon (Shader to RGB -> Color Ramp), igual ao do quero-quero ----------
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
    # AO gravado na cor de vértice (lobo_guara_bake_ao.py), o mesmo que vai para a Godot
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

# Cada cor com a sombra no próprio matiz, puxada para o frio, nunca cinza puro.
STOPS = {
    "laranja": [(0.00, (0.42, 0.19, 0.22)), (0.22, (0.70, 0.33, 0.20)), (0.50, (0.90, 0.50, 0.24)),
                (0.82, (0.99, 0.68, 0.38))],
    "preto": [(0.00, (0.07, 0.06, 0.11)), (0.22, (0.14, 0.12, 0.17)), (0.62, (0.27, 0.24, 0.29))],
    "branco": [(0.00, (0.56, 0.56, 0.70)), (0.22, (0.78, 0.78, 0.86)), (0.50, (0.98, 0.95, 0.90))],
    "focinho": [(0.00, (0.24, 0.13, 0.15)), (0.22, (0.40, 0.23, 0.19)), (0.50, (0.56, 0.35, 0.25))],
    "boca": [(0.00, (0.32, 0.08, 0.15)), (0.22, (0.56, 0.17, 0.25)), (0.50, (0.74, 0.30, 0.36))],
    "lingua": [(0.00, (0.58, 0.25, 0.37)), (0.22, (0.86, 0.45, 0.52)), (0.50, (0.97, 0.62, 0.64))],
    "dente": [(0.00, (0.66, 0.64, 0.70)), (0.22, (0.88, 0.86, 0.84)), (0.50, (1.00, 0.98, 0.93))],
    "ambar": [(0.00, (0.45, 0.24, 0.12)), (0.22, (0.78, 0.48, 0.14)), (0.50, (0.95, 0.70, 0.25))],
    "pupila": [(0.00, (0.03, 0.03, 0.05)), (0.60, (0.10, 0.08, 0.10))],
}
MATS = list(STOPS)
M = {name: i for i, name in enumerate(MATS)}
materials = [toon("lobo_" + name, STOPS[name], 0.6 if name == "preto" else 1.0) for name in MATS]
grass_mat = toon("grama_anime", [(0.00, (0.42, 0.52, 0.36)), (0.30, (0.70, 0.76, 0.44))])

# ---------- tubo liso varrido ao longo de um caminho (o mesmo do quero-quero) ----------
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

def tube(bm, spec, sides=16, steps=6, cap_start=True, cap_end=True, side_hint=Vector((1, 0, 0))):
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
    # malha inválida quebra o AO e o export mais tarde; aqui o erro aparece na hora
    assert not me.validate(verbose=True), "malha inválida em " + name
    for p in me.polygons:
        p.use_smooth = smooth
    for m in materials:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    return ob

def cut_by_planes(bm, planes):
    """Corta a malha em cada plano: a borda entre duas cores vira uma linha limpa."""
    for co, no in planes.values():
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=Vector(no).normalized())
    bm.normal_update()

def ahead(planes, name, c):
    co, no = planes[name]
    return (c - Vector(co)).dot(Vector(no)) > 0

# ---------- corpo, pescoço, cabeça e focinho: metaballs fundidas numa malha só ----------
# Com rigidez 2 e limiar 0,6 a superfície fica a 0,575 do raio do elemento, então cada medida
# abaixo já é o tamanho da superfície (semi-eixos x, y, z).
META_SURFACE = 0.575
META_RES = 0.008
TRIS_BODY = 12000
HEAD = Vector((0, 0.45, 1.15))

def meta_element(mb, kind, co, size, rot=None, half_length=0.0):
    el = mb.elements.new(type=kind)
    el.co = co
    el.stiffness = 2.0
    el.radius = max(size) / META_SURFACE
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

pitch = lambda deg: Matrix.Rotation(math.radians(deg), 4, 'X').to_quaternion()
mb = bpy.data.metaballs.new("Lobo_Meta")
mb.resolution = mb.render_resolution = META_RES
mb.threshold = 0.6
# tronco: peito fundo na frente, barriga que sobe para trás, garupa redonda
meta_element(mb, 'ELLIPSOID', (0, 0.15, 0.74), (0.12, 0.15, 0.16))                   # peito
meta_element(mb, 'ELLIPSOID', (0, 0.12, 0.85), (0.09, 0.12, 0.07))                   # cernelha
meta_element(mb, 'ELLIPSOID', (0, -0.07, 0.79), (0.11, 0.24, 0.12), pitch(-6))       # barriga
meta_element(mb, 'ELLIPSOID', (0, -0.33, 0.81), (0.11, 0.13, 0.11))                  # garupa
# a musculatura de cima das pernas faz parte do corpo: ombro e braço até o cotovelo na frente,
# coxa até o joelho atrás, com uma dobra de flanco ligando a barriga à coxa
for sx in (1, -1):
    meta_element(mb, 'ELLIPSOID', (0.075 * sx, 0.16, 0.76), (0.06, 0.09, 0.13), pitch(15))  # ombro
    capsule(mb, (0.08 * sx, 0.17, 0.66), (0.082 * sx, 0.14, 0.51), 0.045)           # braço
    meta_element(mb, 'BALL', (0.082 * sx, 0.135, 0.5), (0.036, 0.036, 0.036))       # cotovelo
    meta_element(mb, 'ELLIPSOID', (0.08 * sx, -0.32, 0.68), (0.075, 0.13, 0.17), pitch(20))  # coxa
    capsule(mb, (0.085 * sx, -0.3, 0.6), (0.088 * sx, -0.3, 0.48), 0.048)           # coxa até o joelho
    meta_element(mb, 'ELLIPSOID', (0.06 * sx, -0.21, 0.7), (0.06, 0.08, 0.08))      # flanco
# pescoço erguido e cabeça
capsule(mb, (0, 0.25, 0.86), (0, 0.39, 1.07), 0.075)
meta_element(mb, 'ELLIPSOID', HEAD, (0.097, 0.112, 0.095), pitch(-8))                # crânio
for y, z, tilt in ((0.33, 1.1, -40), (0.25, 1.01, -30), (0.16, 0.965, -15), (0.06, 0.94, -5)):
    meta_element(mb, 'ELLIPSOID', (0, y, z), (0.036, 0.075, 0.072), pitch(tilt))      # crista da juba
# focinho comprido de raposa que afina até o nariz; a boca abre embaixo dele (mandíbula separada)
meta_element(mb, 'ELLIPSOID', (0, 0.55, 1.135), (0.058, 0.085, 0.05), pitch(-6))
meta_element(mb, 'ELLIPSOID', (0, 0.635, 1.123), (0.038, 0.07, 0.034), pitch(-6))
meta_element(mb, 'BALL', (0, 0.692, 1.118), (0.026, 0.026, 0.026))                    # nariz
for sx in (1, -1):
    meta_element(mb, 'ELLIPSOID', (0.064 * sx, 0.42, 1.19), (0.058, 0.048, 0.042))  # base da orelha
meta_ob = bpy.data.objects.new("Lobo_Meta", mb)
sc.collection.objects.link(meta_ob)
dg = bpy.context.evaluated_depsgraph_get()
dense = bpy.data.meshes.new_from_object(meta_ob.evaluated_get(dg))
bpy.data.objects.remove(meta_ob); bpy.data.metaballs.remove(mb)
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

SOCK_FRONT, SOCK_BACK = 0.47, 0.38
BODY_PLANES = {
    "nariz": ((0, 0.675, 0), (0, 1, 0)),                     # ponta preta
    "focinho": ((0, 0.57, 1.13), (0, 1, 0.55)),              # diagonal do olho ao nariz
    "focinho_zona": ((0, 0.5, 0), (0, 1, 0)),                # os planos do focinho só valem na cabeça
    "labio": ((0, 0.56, 1.106), (0, 0.15, -1)),              # beirada de baixo do focinho: lábio preto
    "garganta": ((0, 0.42, 1.03), (0, 0.3, -1)),             # mancha branca embaixo do queixo
    "garganta_frente": ((0, 0.34, 0), (0, 1, 0)),
    "garganta_baixo": ((0, 0, 0.94), (0, 0, 1)),             # só no alto do pescoço
    "garganta_dir": ((0.045, 0, 0.94), (-1, 0, 0.45)),       # e estreita para baixo: um triângulo
    "garganta_esq": ((-0.045, 0, 0.94), (1, 0, 0.45)),
    "juba": ((0, 0.1, 0.955), (0, -0.3, 1)),                 # acima é a juba preta, só no dorso
    "juba_fim": ((0, -0.12, 0), (0, 1, 0)),                  # vai até o meio das costas
    "juba_nuca": ((0, 0.385, 0), (0, -1, 0)),                # e para atrás da cabeça
    # meias pretas: na frente logo abaixo do cotovelo, atrás do meio da canela para baixo
    "meia_frente": ((0, 0, SOCK_FRONT), (0, 0, -1)),
    "meia_tras": ((0, 0, SOCK_BACK), (0, 0, -1)),
}
cut_by_planes(bm, BODY_PLANES)
for f in bm.faces:
    c = f.calc_center_median()
    a = lambda name: ahead(BODY_PLANES, name, c)
    if a("nariz"):
        mat = "preto"
    elif a("focinho_zona") and a("labio"):
        mat = "preto"                                        # lábio
    elif a("focinho_zona") and a("focinho"):
        mat = "focinho"
    elif (a("garganta") and a("garganta_frente") and a("garganta_baixo")
          and a("garganta_dir") and a("garganta_esq")):
        mat = "branco"                                       # garganta branca
    elif a("meia_frente" if c.y > -0.1 else "meia_tras"):
        mat = "preto"                                        # começo da meia no corpo
    elif a("juba") and a("juba_fim") and a("juba_nuca"):
        mat = "preto"                                        # juba
    else:
        mat = "laranja"
    f.material_index = M[mat]
body = make_object("LoboGuara_Corpo", bm)
head_tree = BVHTree.FromPolygons([v.co for v in body.data.vertices],
                                 [tuple(p.vertices) for p in body.data.polygons])

# ---------- boca aberta: mandíbula, céu da boca, língua e caninos ----------
HINGE = Vector((0, 0.48, 1.09))
JAW_ANGLE = 26                                               # graus abaixo do focinho
jaw_dir = Vector((0, math.cos(math.radians(JAW_ANGLE + 4)), -math.sin(math.radians(JAW_ANGLE + 4))))
jaw_up = Vector((1, 0, 0)).cross(jaw_dir)
JAW_LENGTH = 0.205
bm = bmesh.new()
# mandíbula mais larga que alta, com a parte de cima rosa (dentro da boca)
spec = []
for t in (0.0, 0.3, 0.65, 1.0):
    p = HINGE + jaw_dir * JAW_LENGTH * t
    r = 0.03 * (1 - t) + 0.015 * t
    spec.append((p.x, p.y, p.z, r, 1.5))
jaw_faces = tube(bm, spec, sides=16, steps=4)
for f in jaw_faces:
    c = f.calc_center_median()
    up = (c - HINGE).dot(jaw_up)
    along = (c - HINGE).dot(jaw_dir) / JAW_LENGTH
    if up > 0.008:
        mat = "boca"                                         # parte de dentro, embaixo da língua
    elif up > -0.004:
        mat = "preto"                                        # lábio
    elif along < 0.5 and up < -0.015:
        mat = "branco"                                       # queixo branco
    else:
        mat = "focinho"
    f.material_index = M[mat]
# céu da boca: placa fina e achatada colada embaixo do focinho
faces = tube(bm, [(0, 0.47, 1.094, 0.012, 2.6), (0, 0.57, 1.095, 0.011, 2.4),
                  (0, 0.665, 1.098, 0.008, 2.2)], sides=14, steps=4)
for f in faces:
    f.material_index = M["boca"]
# fundo da garganta: rosa-escuro pequeno entre as mandíbulas
faces = tube(bm, [(0, 0.455, 1.08, 0.022, 1.3), (0, 0.5, 1.07, 0.02, 1.3)], sides=12, steps=3)
for f in faces:
    f.material_index = M["boca"]
# língua: fina e larga, deitada na mandíbula e um pouco para fora
tongue = []
for t, lift, half_h in ((0.1, 0.031, 0.008), (0.55, 0.025, 0.008), (1.02, 0.019, 0.006)):
    p = HINGE + jaw_dir * JAW_LENGTH * t + jaw_up * lift
    tongue.append((p.x, p.y, p.z, half_h, 3.0))
faces = tube(bm, tongue, sides=14, steps=4, side_hint=Vector((1, 0, 0)))
for f in faces:
    f.material_index = M["lingua"]
# caninos: dois em cima apontando para baixo e dois embaixo apontando para cima
def fang(base, direction, length, radius):
    faces = tube(bm, [(*base, radius, 1.0), (*(base + direction * length), 0.002, 1.0)],
                 sides=8, steps=2, cap_end=False)
    for f in faces:
        f.material_index = M["dente"]
for sx in (1, -1):
    fang(Vector((0.022 * sx, 0.65, 1.1)), Vector((0, 0.15, -1)).normalized(), 0.038, 0.007)
    low = HINGE + jaw_dir * JAW_LENGTH * 0.86 + jaw_up * 0.01 + Vector((0.02 * sx, 0, 0))
    fang(low, (jaw_up + jaw_dir * 0.15).normalized(), 0.032, 0.007)
mouth = make_object("LoboGuara_Boca", bm)

# ---------- olhos: íris âmbar, pupila preta e um brilho, assentados na pele da cabeça ----------
bm = bmesh.new()
for sx in (1, -1):
    n = Vector((0.66 * sx, 0.64, 0.36)).normalized()
    hit, _, _, _ = head_tree.ray_cast(HEAD, n, 0.3)
    assert hit is not None, "o raio do olho não achou a cabeça"
    center = hit - n * 0.004
    rot = n.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    # brilho: um ponto branco no alto da pupila, do lado de fora
    glint = rot @ Vector((0.006 * sx, 0.009, 0))
    for radius, push, flat, mat, shift in ((0.031, 0.0, 0.5, "ambar", Vector()),
                                           (0.02, 0.013, 0.5, "pupila", Vector()),
                                           (0.0065, 0.021, 0.5, "dente", glint)):
        ret = bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=8, radius=radius)
        for v in ret["verts"]:
            v.co = center + n * push + shift + (rot @ Vector((v.co.x, v.co.y * 1.15, v.co.z * flat)))
        for f in {f for v in ret["verts"] for f in v.link_faces}:
            f.material_index = M[mat]
eyes = make_object("LoboGuara_Olhos", bm)

# ---------- orelhas enormes: funil em concha, laranja por fora e branco por dentro ----------
EAR_H = 0.25                 # altura
EAR_HALF_W = 0.088          # meia largura na base
EAR_DEPTH = 0.5              # profundidade da concha em relação à largura
EAR_SHELL = 0.012            # espessura da casca
EAR_OPEN = math.radians(105) # quanto a casca dá a volta a partir de trás; o resto é a abertura
# Saia no pé da orelha: a casca se alarga um pouco e os anéis de baixo são puxados até a pele da
# cabeça; o anel do pé fica rente ao crânio. Assim a orelha se funde na cabeça com uma curva lisa,
# como o olho assentado, em vez de entrar na pele numa quina fina.
EAR_SKIRT = 0.22             # fração da altura que forma a saia
EAR_SKIRT_FLARE = 0.018      # quanto a base se alarga
EAR_SKIN_GAP = 0.002         # o pé fica só um pouco para dentro da pele

def ear(bm, mirror):
    """Casca em C: vista de cima é um arco que abraça a orelha por trás e pelos lados e deixa
    a frente aberta. A base é quase um círculo e entra no crânio; sobe afinando até uma ponta
    arredondada. No quadro local a altura vai em +Z e a abertura olha para +Y."""
    nu, nv = 20, 12
    def skirt(u):
        f = max(0.0, 1 - u / EAR_SKIRT)
        return f * f
    def ring(u, inset):
        # a casca afina até zero na ponta: as duas superfícies se encontram num ponto só e a
        # orelha fica fechada em cima
        a = EAR_HALF_W * math.sqrt(max(0.0, 1 - u ** 2.4)) * (1 - 0.25 * u) + EAR_SKIRT_FLARE * skirt(u)
        a = max(0.0, a - inset * (1 - u))
        return a, a * EAR_DEPTH
    def point(u, k, inset):
        a, b = ring(u, inset)
        th = -EAR_OPEN + 2 * EAR_OPEN * k / nv
        return Vector((a * math.sin(th), -b * math.cos(th), u * EAR_H))
    # mais anéis perto da base, onde a saia faz a curva
    def U(i):
        return (i / nu) ** 1.35
    xf = (Matrix.Translation((0.064, 0.42, 1.195))
          @ Matrix.Rotation(math.radians(22), 4, 'Y')        # abre para fora
          @ Matrix.Rotation(math.radians(-8), 4, 'X')        # inclina para trás
          @ Matrix.Rotation(math.radians(14), 4, 'Z'))       # a abertura vira um pouco para o lado
    def V(p, u, depth):
        q = xf @ p
        if mirror:
            q.x = -q.x
        w = skirt(u)
        if w > 0:
            # puxa para a pele da cabeça: o anel do pé (w = 1) encosta nela
            skin, normal, _, _ = head_tree.find_nearest(q)
            assert skin is not None, "a saia da orelha não achou a cabeça"
            q = q.lerp(skin - normal * depth, w)
        return bm.verts.new(q)
    outer = [[V(point(U(i), k, 0.0), U(i), EAR_SKIN_GAP) for k in range(nv + 1)] for i in range(nu + 1)]
    inner = [[V(point(U(i), k, EAR_SHELL), U(i), EAR_SKIN_GAP + EAR_SHELL) for k in range(nv + 1)]
             for i in range(nu + 1)]
    def face(vs, mat):
        f = bm.faces.new(vs[::-1] if mirror else vs)
        f.material_index = M[mat]
    for i in range(nu):
        u = (U(i) + U(i + 1)) / 2
        for k in range(nv):
            side = abs((k + 0.5) / nv * 2 - 1)               # 0 no fundo da concha, 1 na borda
            face((outer[i][k], outer[i + 1][k], outer[i + 1][k + 1], outer[i][k + 1]), "laranja")
            fur = "branco" if side < 0.78 and u < 0.82 else "laranja"   # borda laranja por dentro
            face((inner[i][k], inner[i][k + 1], inner[i + 1][k + 1], inner[i + 1][k]), fur)
        # borda da abertura, dos dois lados
        face((outer[i][0], inner[i][0], inner[i + 1][0], outer[i + 1][0]), "laranja")
        face((outer[i][nv], outer[i + 1][nv], inner[i + 1][nv], inner[i][nv]), "laranja")
    # fundo da base (fica dentro da cabeça)
    for k in range(nv):
        face((outer[0][k], outer[0][k + 1], inner[0][k + 1], inner[0][k]), "laranja")

bm = bmesh.new()
ear(bm, False)
ear(bm, True)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)   # a ponta fecha num ponto
# na ponta as faces viram triângulos ou somem: tira as que ficaram sem área
bmesh.ops.dissolve_degenerate(bm, dist=1e-6, edges=bm.edges[:])
ears = make_object("LoboGuara_Orelhas", bm)

# ---------- pernas compridas: laranja em cima e pretas como meias embaixo ----------
bm = bmesh.new()
# Começam dentro do cotovelo e do joelho do corpo, que já têm a musculatura de cima.
LEGS = [
    # frente: cotovelo, meio do antebraço, pulso, pata
    ((0.082, 0.135, 0.5, 0.04), (0.082, 0.15, 0.3, 0.03), (0.082, 0.19, 0.12, 0.022), (0.082, 0.225, 0.035, 0.026)),
    ((-0.082, 0.13, 0.5, 0.04), (-0.082, 0.12, 0.3, 0.03), (-0.082, 0.12, 0.12, 0.022), (-0.082, 0.155, 0.035, 0.026)),
    # trás: joelho, meio da canela, tornozelo, pata; retas e em pé, como as da frente
    ((0.088, -0.3, 0.48, 0.045), (0.088, -0.31, 0.3, 0.032), (0.088, -0.315, 0.12, 0.022), (0.088, -0.29, 0.035, 0.026)),
    ((-0.088, -0.3, 0.48, 0.045), (-0.088, -0.32, 0.3, 0.032), (-0.088, -0.33, 0.12, 0.022), (-0.088, -0.305, 0.035, 0.026)),
]
for joints in LEGS:
    tube(bm, [(x, y, z, r, 1.0) for x, y, z, r in joints], sides=12, steps=5, cap_start=False)
    paw = Vector(joints[-1][:3])
    # pata: almofada achatada na frente do tornozelo
    p = paw + Vector((0, 0.035, -0.012))
    tube(bm, [(*(paw - Vector((0, 0.01, 0))), 0.03, 1.15), (*p, 0.026, 1.25)], sides=12, steps=3)
# a borda da meia é um corte reto, na mesma altura do corpo
LEG_PLANES = {"frente": ((0, 0, SOCK_FRONT), (0, 0, -1)), "tras": ((0, 0, SOCK_BACK), (0, 0, -1))}
cut_by_planes(bm, LEG_PLANES)
for f in bm.faces:
    c = f.calc_center_median()
    sock = ahead(LEG_PLANES, "frente" if c.y > -0.1 else "tras", c)
    f.material_index = M["preto" if sock else "laranja"]
legs = make_object("LoboGuara_Pernas", bm)

# ---------- cauda peluda: laranja com a ponta branca ----------
bm = bmesh.new()
TAIL = [(0, -0.47, 0.84, 0.045, 1.0), (0, -0.58, 0.78, 0.07, 1.0), (0, -0.66, 0.66, 0.085, 1.0),
        (0, -0.7, 0.52, 0.08, 1.0), (0, -0.7, 0.42, 0.05, 1.0)]
faces = tube(bm, TAIL, sides=18, steps=6)
TAIL_PLANES = {"ponta": ((0, 0, 0.57), (0, 0, -1))}
cut_by_planes(bm, TAIL_PLANES)
for f in bm.faces:
    f.material_index = M["branco" if ahead(TAIL_PLANES, "ponta", f.calc_center_median()) else "laranja"]
tail = make_object("LoboGuara_Cauda", bm)

# ---------- chão ----------
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
ground = bpy.context.object; ground.name = "Chao"
ground.data.materials.append(grass_mat)

bpy.ops.wm.save_as_mainfile(filepath=BLEND)
PARTS = (body, mouth, eyes, ears, legs, tail)
print("TRIS", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in PARTS})
print("ALTURA", round(max((o.matrix_world @ v.co).z for o in PARTS for v in o.data.vertices), 3))
