## Personagem do jogador, anime, em pose T. Segue a folha de referência (rapaz de cabelo castanho
## bagunçado, túnica clara com gola em V e manga até o cotovelo, faixa marrom amarrada na frente,
## calça larga marrom presa na canela e botas de cano alto) e o jeito de modelar do vídeo de
## referência (youtube Fa6EgDvqlXs): o corpo inteiro primeiro e as roupas como camadas separadas
## por cima dele, rosto limpo com olhos grandes assentados na pele e cabelo em mechas.
## Mesmas diretrizes dos outros modelos: formas lisas, um material por cor com a rampa toon em
## degraus (Shader to RGB -> Color Ramp, AO multiplicado) e AO na cor de vértice.
## O personagem olha para +Y (vira -Z, a frente, na Godot), pisa em z = 0 e tem os braços em +X/-X.
import bpy, math, random
import bmesh
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

OUT = "/tmp/claude-1000/-var-mnt-HD-Godot-jogo-do-passaro/e9ea1f73-169d-4b4a-87c3-1964adef30fc/scratchpad/anime/"
BLEND = "/var/mnt/HD/Godot/jogo do passaro/fontes/jogador_anime/jogador_anime.blend"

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
sun.rotation_euler = (math.radians(45), 0, math.radians(150))

cam_data = bpy.data.cameras.new("Camera"); cam_data.lens = 50
cam = bpy.data.objects.new("Camera", cam_data)
sc.collection.objects.link(cam)
cam.location = (1.4, 3.6, 1.2)
cam.rotation_euler = (Vector((0, 0, 0.85)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
sc.camera = cam

# ---------- material toon (Shader to RGB -> Color Ramp), igual ao dos outros modelos ----------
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
    # AO gravado na cor de vértice (jogador_bake_ao.py), o mesmo que vai para a Godot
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
    "pele": [(0.00, (0.72, 0.52, 0.55)), (0.22, (0.90, 0.68, 0.60)), (0.50, (0.99, 0.84, 0.72))],
    "tunica": [(0.00, (0.58, 0.55, 0.62)), (0.22, (0.78, 0.74, 0.70)), (0.50, (0.93, 0.89, 0.80)),
               (0.85, (0.98, 0.96, 0.90))],
    "calca": [(0.00, (0.22, 0.19, 0.20)), (0.22, (0.33, 0.28, 0.23)), (0.50, (0.46, 0.39, 0.30))],
    "bota": [(0.00, (0.18, 0.12, 0.13)), (0.22, (0.30, 0.20, 0.16)), (0.50, (0.44, 0.30, 0.21)),
             (0.85, (0.56, 0.40, 0.28))],
    "cinto": [(0.00, (0.22, 0.13, 0.13)), (0.22, (0.36, 0.22, 0.17)), (0.50, (0.50, 0.32, 0.22))],
    "cabelo": [(0.00, (0.13, 0.08, 0.10)), (0.22, (0.24, 0.15, 0.12)), (0.50, (0.38, 0.25, 0.18)),
               (0.85, (0.52, 0.36, 0.25))],
    "branco": [(0.00, (0.80, 0.80, 0.88)), (0.40, (0.98, 0.97, 0.95))],
    "iris": [(0.00, (0.20, 0.12, 0.10)), (0.40, (0.36, 0.22, 0.14))],
    "escuro": [(0.00, (0.08, 0.06, 0.07)), (0.40, (0.14, 0.10, 0.10))],
    "boca": [(0.00, (0.45, 0.25, 0.25)), (0.40, (0.62, 0.36, 0.33))],
}
MATS = list(STOPS)
M = {name: i for i, name in enumerate(MATS)}
materials = [toon("jogador_" + name, STOPS[name]) for name in MATS]
grass_mat = toon("grama_anime", [(0.00, (0.42, 0.52, 0.36)), (0.30, (0.70, 0.76, 0.44))])

# ---------- tubo liso varrido ao longo de um caminho (o mesmo dos animais) ----------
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

def tube(bm, spec, sides=12, steps=6, cap_start=True, cap_end=True, side_hint=Vector((1, 0, 0))):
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
    dome = 3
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
    """Corta a malha em cada plano: a borda entre duas regiões vira uma linha limpa."""
    for co, no in planes.values():
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=Vector(no).normalized())
    bm.normal_update()

def ahead(planes, name, c):
    co, no = planes[name]
    return (c - Vector(co)).dot(Vector(no)) > 0

# ---------- metaballs ----------
# Com rigidez 2 e limiar 0,6 a superfície fica a 0,575 do raio do elemento, então cada medida
# abaixo já é o tamanho da superfície (semi-eixos x, y, z).
META_SURFACE = 0.575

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

def metaball_mesh(name, build, res, tris):
    """Malha lisa das metaballs de `build(mb)`, reduzida para cerca de `tris` triângulos."""
    mb = bpy.data.metaballs.new(name)
    mb.resolution = mb.render_resolution = res
    mb.threshold = 0.6
    build(mb)
    ob = bpy.data.objects.new(name, mb)
    sc.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    dense = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bpy.data.objects.remove(ob); bpy.data.metaballs.remove(mb)
    tmp = bpy.data.objects.new("tmp", dense)
    sc.collection.objects.link(tmp)
    dec = tmp.modifiers.new("Reduz", 'DECIMATE')
    dec.ratio = min(1.0, tris / max(1, sum(len(p.vertices) - 2 for p in dense.polygons)))
    dg = bpy.context.evaluated_depsgraph_get()
    light = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg))
    bpy.data.objects.remove(tmp); bpy.data.meshes.remove(dense)
    bm = bmesh.new()
    bm.from_mesh(light)
    bpy.data.meshes.remove(light)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    return bm

# ---------- corpo: um rapaz magro de uns 1,65 m, cabeça um pouco grande (anime) ----------
HEAD = Vector((0, 0.0, 1.52))
SHOULDER_Z = 1.3
HAND_X = 0.75

def body_shape(mb):
    # a cabeça é esculpida à parte (sculpt_head); o pescoço sobe até dentro dela
    capsule(mb, (0, -0.005, 1.33), (0, -0.01, 1.47), 0.038)                            # pescoço
    meta_element(mb, 'ELLIPSOID', (0, 0, 1.22), (0.145, 0.085, 0.12))                  # peito
    meta_element(mb, 'ELLIPSOID', (0, 0, 1.06), (0.115, 0.072, 0.1))                   # cintura
    meta_element(mb, 'ELLIPSOID', (0, -0.005, 0.92), (0.135, 0.082, 0.09))             # quadril
    for sx in (1, -1):
        meta_element(mb, 'BALL', (0.165 * sx, 0, SHOULDER_Z), (0.052, 0.052, 0.052))     # ombro
        capsule(mb, (0.18 * sx, 0, SHOULDER_Z), (0.45 * sx, 0, SHOULDER_Z), 0.04)       # braço
        capsule(mb, (0.45 * sx, 0, SHOULDER_Z), (0.7 * sx, 0, SHOULDER_Z), 0.032)       # antebraço
        meta_element(mb, 'ELLIPSOID', (HAND_X * sx, 0, SHOULDER_Z), (0.048, 0.04, 0.018))  # palma
        capsule(mb, (0.085 * sx, 0, 0.86), (0.095 * sx, 0, 0.5), 0.066)                 # coxa
        capsule(mb, (0.095 * sx, 0, 0.5), (0.1 * sx, -0.005, 0.09), 0.046)              # canela
        meta_element(mb, 'ELLIPSOID', (0.1 * sx, 0.045, 0.04), (0.042, 0.105, 0.04))     # pé

# ---------- cabeça anime esculpida ----------
# Medidas do guia de proporção do tutorial (youtube fQZ7TEdFdMU, desenho da animeoutline), em
# frações da altura da cabeça H, contadas do topo:
# - a linha da metade passa no topo dos olhos; o olho fica logo abaixo dela;
# - nariz pouco acima de 3/4, boca pouco acima de 7/8, queixo em ponta embaixo;
# - de frente o rosto é largo (0,86 H), desce reto da linha dos olhos até a do nariz e fecha;
# - de lado a cabeça é quase tão funda quanto alta, a frente do rosto é reta da testa à boca e,
#   embaixo, a mandíbula sobe em diagonal do queixo até debaixo da orelha;
# - a orelha vai da linha dos olhos até a do nariz.
HEAD_TOP, CHIN = 1.625, 1.40
HEAD_H = HEAD_TOP - CHIN
def head_z(t):
    """Altura de uma fração t da cabeça, 0 no topo e 1 no queixo."""
    return HEAD_TOP - t * HEAD_H
EYE_LINE = head_z(0.5)
NOSE_LINE = head_z(0.74)
MOUTH_LINE = head_z(0.855)
BROW_LINE = head_z(0.43)
# Crânio (do topo até a linha dos olhos): círculos de verdade, em H. O de trás é um pouco maior:
# a nuca anime é grande e redonda.
SKULL_W, SKULL_F, SKULL_B = 0.43, 0.445, 0.465
# Rosto (da linha dos olhos até o queixo), por fração t: meia largura, frente e fundo (atrás do
# eixo), em H. Fundo negativo quer dizer que a fatia começa na frente do eixo: é a mandíbula
# subindo até a orelha. Os pontos são ligados por curva suave.
PROFILE_T = [0.5, 0.62, 0.7, 0.75, 0.8, 0.85, 0.88, 0.93, 0.97, 1.0]
PROFILE_W = [0.43, 0.43, 0.415, 0.39, 0.34, 0.28, 0.25, 0.15, 0.08, 0.02]
PROFILE_F = [0.445, 0.445, 0.44, 0.44, 0.435, 0.425, 0.42, 0.4, 0.385, 0.37]
PROFILE_B = [0.465, 0.43, 0.36, 0.25, -0.02, -0.12, -0.18, -0.26, -0.31, -0.34]
FRONT_FLAT = 2.4             # expoente da superelipse na frente: maior é mais plano
EYE_X = 0.247 * HEAD_H       # centro do olho, a partir do meio
EYE_HALF_W = 0.1 * HEAD_H    # meia largura do olho
EYE_HALF_H = 0.062 * HEAD_H  # meia altura: olho de rapaz, mais estreito que o do guia
EYE_Z = EYE_LINE - EYE_HALF_H
EYE_SOCKET = 0.004           # quanto a pele afunda onde o olho assenta

def smooth_profile(values):
    """Curva suave (Catmull-Rom) pelos pontos do perfil, amostrada fina para o np.interp."""
    curve = catmull([np.array((t, v), float) for t, v in zip(PROFILE_T, values)], 24)
    return [c[0] for c in curve], [c[1] for c in curve]
FACE_CURVES = [smooth_profile(prof) for prof in (PROFILE_W, PROFILE_F, PROFILE_B)]

def skull(t, radius):
    """Meia medida de um círculo de raio `radius` que encosta no topo da cabeça."""
    return math.sqrt(max(0.0, radius * radius - (radius - min(t, radius)) ** 2))

def head_section(z):
    """(meia largura, frente, fundo) da fatia da cabeça na altura z, em metros."""
    t = (HEAD_TOP - z) / HEAD_H
    if t <= 0.5:
        return tuple(skull(t, r) * HEAD_H for r in (SKULL_W, SKULL_F, SKULL_B))
    return tuple(float(np.interp(t, ts, vs)) * HEAD_H for ts, vs in FACE_CURVES)

def sculpt_head(bm):
    ret = bmesh.ops.create_uvsphere(bm, u_segments=64, v_segments=64, radius=1.0)
    for v in ret["verts"]:
        d = v.co.normalized()
        z = CHIN + HEAD_H * (1 - math.acos(max(-1.0, min(1.0, d.z))) / math.pi)
        a = math.atan2(d.x, d.y)                        # 0 é a frente (+Y)
        w, front, back = head_section(z)
        yc, depth = (front - back) / 2, (front + back) / 2
        sa, ca = math.sin(a), math.cos(a)
        p = FRONT_FLAT if ca > 0 else 2.0
        k = 1.0 / max(1e-9, (abs(sa) ** p + abs(ca) ** p)) ** (1.0 / p)
        x, y = w * sa * k, yc + depth * ca * k
        if ca > 0:
            # nariz: pontinha estreita que desce até logo acima da linha do nariz
            ridge = math.exp(-(x / 0.006) ** 2)
            along = max(0.0, min(1.0, (head_z(0.62) - z) / (head_z(0.62) - NOSE_LINE)))
            if z >= NOSE_LINE - 0.004:
                y += 0.009 * ridge * along ** 2.2
            else:
                y += 0.009 * ridge * math.exp(-((NOSE_LINE - z) / 0.004) ** 2)
            # cavidade rasa onde o olho assenta
            for sx in (1, -1):
                e = ((x - sx * EYE_X) / (EYE_HALF_W * 1.25)) ** 2 + ((z - EYE_Z) / (EYE_HALF_H * 1.5)) ** 2
                if e < 1:
                    y -= EYE_SOCKET * (1 - e) ** 2
            # sulco da boca
            y -= 0.0015 * math.exp(-((z - MOUTH_LINE) / 0.0018) ** 2) * math.exp(-(x / 0.012) ** 4)
        v.co = Vector((x, y, z))
    for f in {f for v in ret["verts"] for f in v.link_faces}:
        f.material_index = M["pele"]
    # orelhas: da linha dos olhos até a do nariz, um pouco para trás do meio
    ear_z = (EYE_LINE + NOSE_LINE) / 2
    for sx in (1, -1):
        ret = bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=1.0)
        rot = Matrix.Rotation(math.radians(14 * sx), 3, 'Z')
        center = Vector((sx * (head_section(ear_z)[0] - 0.005), -0.028, ear_z))
        for v in ret["verts"]:
            v.co = center + rot @ Vector((v.co.x * 0.011, v.co.y * 0.022, v.co.z * (EYE_LINE - NOSE_LINE) * 0.55))
        for f in {f for v in ret["verts"] for f in v.link_faces}:
            f.material_index = M["pele"]

bm = metaball_mesh("Jogador_Meta", body_shape, 0.007, 12000)
sculpt_head(bm)
body_bm = bm.copy()                       # superfície do corpo para as roupas e o cabelo
for f in bm.faces:
    f.material_index = M["pele"]
# dedos: quatro juntos e o polegar, na mão espalmada da pose T
for sx in (1, -1):
    for k, dz in enumerate((-0.022, -0.007, 0.008, 0.023)):
        length = (0.07, 0.078, 0.074, 0.06)[k]
        start = Vector((HAND_X * sx + 0.035 * sx, 0, SHOULDER_Z + dz * 0.95))
        faces = tube(bm, [(*start, 0.0085, 1.0), (*(start + Vector((length * 0.55 * sx, 0, 0))), 0.0078, 1.0),
                          (*(start + Vector((length * sx, -0.004, 0))), 0.0068, 1.0)], sides=8, steps=3,
                     cap_start=False)
        for f in faces:
            f.material_index = M["pele"]
    thumb = Vector((HAND_X * sx + 0.0, 0.03, SHOULDER_Z - 0.01))
    faces = tube(bm, [(*thumb, 0.01, 1.0), (*(thumb + Vector((0.03 * sx, 0.025, -0.005))), 0.009, 1.0),
                      (*(thumb + Vector((0.055 * sx, 0.035, -0.006))), 0.0075, 1.0)], sides=8, steps=3,
                 cap_start=False)
    for f in faces:
        f.material_index = M["pele"]
body = make_object("Jogador_Corpo", bm)
skin_tree = BVHTree.FromPolygons([v.co.copy() for v in body_bm.verts],
                                 [tuple(v.index for v in f.verts) for f in body_bm.faces])

# ---------- roupas: camadas separadas, moldadas a partir da pele ----------
def shell(bm, thickness):
    """Dá espessura para dentro com distância fixa pela normal. O solidify do Blender estica a
    espessura nas dobras fechadas da borda e joga vértices longe; este não estica."""
    bm.normal_update()
    outer_faces = list(bm.faces)
    boundary = [e for e in bm.edges if e.is_boundary]
    inner = {v: bm.verts.new(v.co - v.normal * thickness) for v in list(bm.verts)}
    for f in outer_faces:
        g = bm.faces.new([inner[v] for v in reversed(f.verts)])
        g.material_index = f.material_index
    for e in boundary:
        f = e.link_faces[0]
        # a ordem da face diz o sentido da aresta; a parede da borda vai no sentido contrário
        loop = next(l for l in f.loops if l.edge == e)
        a, b = loop.vert, loop.link_loop_next.vert
        bm.faces.new((b, a, inner[a], inner[b]))

def cloth(name, planes, keep, offset, thickness, mat, smooth_steps=2):
    """Copia a pele, corta nos `planes`, fica com as faces onde `keep(centro)` e afasta cada
    vértice pela normal da pele em `offset(posição)`. Depois dá espessura para fora."""
    bm = body_bm.copy()
    cut_by_planes(bm, planes)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())], context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.normal_update()
    moves = [(v, v.normal.copy() * offset(v.co)) for v in bm.verts]
    for v, d in moves:
        v.co += d
    for _ in range(smooth_steps):
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    shell(bm, thickness)
    for f in bm.faces:
        f.material_index = M[mat]
    return make_object(name, bm)

def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)

# túnica: do pescoço até o alto da coxa, manga até logo depois do cotovelo, gola em V na frente
TUNIC = {
    "gola": ((0, 0, 1.36), (0, 0.25, -1)),               # fica abaixo da gola
    "barra": ((0, 0, 0.8), (0, 0, 1)),                   # barra no alto da coxa
    "manga_dir": ((0.47, 0, 0), (-1, 0, 0)),             # manga termina depois do cotovelo
    "manga_esq": ((-0.47, 0, 0), (1, 0, 0)),
    "v_dir": ((0, 0, 1.25), (-1, 0, 0.42)),              # o V da gola
    "v_esq": ((0, 0, 1.25), (1, 0, 0.42)),
}
def tunic_keep(c):
    a = lambda n: ahead(TUNIC, n, c)
    if not (a("gola") and a("barra") and a("manga_dir") and a("manga_esq")):
        return False
    if c.z < 0.86 and abs(c.x) > 0.24:
        return False                                     # nada de manga nas pernas
    in_v = a("v_dir") and a("v_esq") and c.y > 0.02
    return not in_v
def tunic_offset(p):
    # folgada: mais solta embaixo (a barra abre um pouco) e na ponta da manga
    flare = 0.02 * smoothstep(1.0, 0.8, p.z) if abs(p.x) < 0.24 else 0.0
    sleeve = 0.018 * smoothstep(0.25, 0.47, abs(p.x)) if p.z > 1.15 else 0.0
    return 0.016 + flare + sleeve
tunic = cloth("Jogador_Tunica", TUNIC, tunic_keep, tunic_offset, 0.008, "tunica")

# calça larga: da cintura até a canela, estufada no joelho e presa embaixo
PANTS = {"cos": ((0, 0, 1.0), (0, 0, -1)), "punho": ((0, 0, 0.3), (0, 0, 1))}
def pants_keep(c):
    return ahead(PANTS, "cos", c) and ahead(PANTS, "punho", c) and abs(c.x) < 0.3
def pants_offset(p):
    balloon = 0.045 * math.exp(-((p.z - 0.5) / 0.17) ** 2)   # estufa em volta do joelho
    gather = 0.012 * smoothstep(0.42, 0.32, p.z)              # e volta a apertar na canela
    return 0.012 + balloon - gather
pants = cloth("Jogador_Calca", PANTS, pants_keep, pants_offset, 0.007, "calca", smooth_steps=3)

# botas de cano alto, com a boca do cano um pouco mais larga
BOOTS = {"cano": ((0, 0, 0.36), (0, 0, -1))}
def boots_keep(c):
    return ahead(BOOTS, "cano", c)
def boots_offset(p):
    return 0.012 + 0.012 * smoothstep(0.3, 0.35, p.z)
boots = cloth("Jogador_Botas", BOOTS, boots_keep, boots_offset, 0.006, "bota")

# ---------- faixa na cintura, amarrada na frente com as duas pontas caindo ----------
BELT_Z = 0.98
bm = bmesh.new()
belt_ring = []
tunic_tree = BVHTree.FromObject(tunic, bpy.context.evaluated_depsgraph_get())
for k in range(48):
    a = 2 * math.pi * k / 48
    d = Vector((math.cos(a), math.sin(a), 0))
    hit, normal, _, _ = tunic_tree.ray_cast(Vector((0, 0, BELT_Z)) + d * 0.4, -d, 0.5)
    assert hit is not None, "a faixa não achou a túnica"
    belt_ring.append(hit + d * 0.008)
H_BELT = 0.024
ring_lo = [bm.verts.new(p - Vector((0, 0, H_BELT))) for p in belt_ring]
ring_hi = [bm.verts.new(p + Vector((0, 0, H_BELT))) for p in belt_ring]
ring_lo_in = [bm.verts.new(p - Vector((0, 0, H_BELT)) - Vector((p.x, p.y, 0)).normalized() * 0.008) for p in belt_ring]
ring_hi_in = [bm.verts.new(p + Vector((0, 0, H_BELT)) - Vector((p.x, p.y, 0)).normalized() * 0.008) for p in belt_ring]
n = len(belt_ring)
for k in range(n):
    j = (k + 1) % n
    bm.faces.new((ring_lo[k], ring_lo[j], ring_hi[j], ring_hi[k]))
    bm.faces.new((ring_hi[k], ring_hi[j], ring_hi_in[j], ring_hi_in[k]))
    bm.faces.new((ring_lo_in[k], ring_lo_in[j], ring_lo[j], ring_lo[k]))
    bm.faces.new((ring_hi_in[k], ring_hi_in[j], ring_lo_in[j], ring_lo_in[k]))
# nó: um pouco à esquerda da frente, e as duas pontas descendo até o fim da túnica
knot_angle = math.radians(70)
knot = None
for p in belt_ring:
    if knot is None or abs(math.atan2(p.y, p.x) - knot_angle) < abs(math.atan2(knot.y, knot.x) - knot_angle):
        knot = p
out_dir = Vector((knot.x, knot.y, 0)).normalized()
tube(bm, [(*(knot - out_dir * 0.004), 0.02, 1.3), (*(knot + out_dir * 0.012), 0.022, 1.3)],
     sides=12, steps=2, side_hint=Vector((0, 0, 1)))
for i, (dx, length) in enumerate(((-0.012, 0.2), (0.014, 0.16))):
    top = knot + out_dir * 0.014 + Vector((dx, 0, -0.01))
    tail = [(*top, 0.006, 3.2), (*(top + out_dir * 0.01 + Vector((0, 0, -length * 0.5))), 0.005, 3.4),
            (*(top + out_dir * 0.016 + Vector((dx * 0.5, 0, -length))), 0.005, 3.4)]
    # tira chata: a largura vai na tangente da cintura
    tube(bm, tail, sides=8, steps=4, side_hint=Vector((0, 0, 1)).cross(out_dir).normalized())
for f in bm.faces:
    f.material_index = M["cinto"]
belt = make_object("Jogador_Faixa", bm)

# ---------- rosto: decalques assentados na pele (olhos grandes, sobrancelhas e boca) ----------
FACE_LAYER = 0.0012          # cada camada fica um pouco à frente da de baixo

def skin_point(x, z, layer):
    """Ponto da pele de frente para (x, z), afastado `layer` camadas pela normal."""
    hit, normal, _, _ = skin_tree.ray_cast(Vector((x, 0.5, z)), Vector((0, -1, 0)), 1.0)
    assert hit is not None, "o decalque do rosto não achou a pele em x=%.3f z=%.3f" % (x, z)
    return hit + normal * (0.0006 + FACE_LAYER * layer)

def ellipse_decal(bm, center, half, layer, mat, segments=20, rings=3):
    cx, cz = center
    hx, hz = half
    middle = bm.verts.new(skin_point(cx, cz, layer))
    grid = []
    for r in range(1, rings + 1):
        k = r / rings
        grid.append([bm.verts.new(skin_point(cx + math.cos(a) * hx * k, cz + math.sin(a) * hz * k, layer))
                     for a in (2 * math.pi * i / segments for i in range(segments))])
    faces = [bm.faces.new((middle, grid[0][i], grid[0][(i + 1) % segments])) for i in range(segments)]
    for a, b in zip(grid, grid[1:]):
        for i in range(segments):
            j = (i + 1) % segments
            faces.append(bm.faces.new((a[i], b[i], b[j], a[j])))
    for f in faces:
        f.material_index = M[mat]

def strip_decal(bm, points, widths, layer, mat, steps=6):
    """Tira ao longo dos pontos (x, z), com a largura de cada ponto."""
    path = catmull([np.array(p, float) for p in points], steps)
    wpath = np.interp(np.linspace(0, 1, len(path)), np.linspace(0, 1, len(widths)), widths)
    top, bottom = [], []
    for i, p in enumerate(path):
        a, b = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
        t = np.array(b) - np.array(a)
        n = np.array((-t[1], t[0])) / max(np.linalg.norm(t), 1e-9)
        top.append(bm.verts.new(skin_point(p[0] + n[0] * wpath[i], p[1] + n[1] * wpath[i], layer)))
        bottom.append(bm.verts.new(skin_point(p[0] - n[0] * wpath[i], p[1] - n[1] * wpath[i], layer)))
    for i in range(len(path) - 1):
        f = bm.faces.new((bottom[i], bottom[i + 1], top[i + 1], top[i]))
        f.material_index = M[mat]

bm = bmesh.new()
for sx in (1, -1):
    ex = EYE_X * sx
    # branco do olho: amêndoa, com o canto de fora um pouco mais alto
    ellipse_decal(bm, (ex, EYE_Z), (EYE_HALF_W, EYE_HALF_H), 1, "branco", 24, 4)
    # íris grande, cortada em cima pela pálpebra; pupila e dois brilhos
    ellipse_decal(bm, (ex - 0.0015 * sx, EYE_Z - 0.0015), (EYE_HALF_W * 0.55, EYE_HALF_H * 1.0), 2, "iris")
    ellipse_decal(bm, (ex - 0.0015 * sx, EYE_Z - 0.002), (EYE_HALF_W * 0.26, EYE_HALF_H * 0.55), 3, "escuro")
    ellipse_decal(bm, (ex + 0.003 * sx, EYE_Z + EYE_HALF_H * 0.35), (0.0032, 0.0032), 4, "branco", 12, 1)
    ellipse_decal(bm, (ex - 0.005 * sx, EYE_Z - EYE_HALF_H * 0.45), (0.0016, 0.0016), 4, "branco", 10, 1)
    # pálpebra de cima: traço grosso que cobre o topo da íris e passa do canto de fora
    lid = [(ex - EYE_HALF_W * 1.02 * sx, EYE_Z + EYE_HALF_H * 0.25),
           (ex - EYE_HALF_W * 0.5 * sx, EYE_Z + EYE_HALF_H * 0.95),
           (ex + EYE_HALF_W * 0.2 * sx, EYE_Z + EYE_HALF_H * 1.05),
           (ex + EYE_HALF_W * 0.85 * sx, EYE_Z + EYE_HALF_H * 0.75),
           (ex + EYE_HALF_W * 1.15 * sx, EYE_Z + EYE_HALF_H * 0.15)]
    strip_decal(bm, lid, [0.0012, 0.0028, 0.0034, 0.0034, 0.0016], 5, "escuro")
    # dobra da pálpebra, fina, um pouco acima
    strip_decal(bm, [(ex - EYE_HALF_W * 0.4 * sx, EYE_Z + EYE_HALF_H * 1.55),
                     (ex + EYE_HALF_W * 0.3 * sx, EYE_Z + EYE_HALF_H * 1.7),
                     (ex + EYE_HALF_W * 0.85 * sx, EYE_Z + EYE_HALF_H * 1.35)], [0.0006, 0.0008, 0.0005], 1, "boca")
    # cílio de baixo: só um traço curto no canto de fora
    strip_decal(bm, [(ex + EYE_HALF_W * 0.3 * sx, EYE_Z - EYE_HALF_H * 1.0),
                     (ex + EYE_HALF_W * 0.8 * sx, EYE_Z - EYE_HALF_H * 0.75)], [0.0007, 0.0009], 5, "escuro")
    # sobrancelha: reta e firme, um pouco mais grossa por dentro
    strip_decal(bm, [(ex - EYE_HALF_W * 1.0 * sx, BROW_LINE - 0.002), (ex + 0.002 * sx, BROW_LINE + 0.002),
                     (ex + EYE_HALF_W * 1.15 * sx, BROW_LINE - 0.001)], [0.0026, 0.0024, 0.0012], 1, "cabelo")
# boca: traço curto e reto dentro do sulco, de expressão séria
strip_decal(bm, [(-0.012, MOUTH_LINE), (0.0, MOUTH_LINE - 0.0004), (0.012, MOUTH_LINE)],
            [0.0008, 0.0011, 0.0008], 1, "boca")
face = make_object("Jogador_Rosto", bm)

# ---------- cabelo: touca rente à cabeça e mechas espetadas por cima ----------
HAIR = {
    "frente": ((0, 0.035, 0), (0, 1, 0)),
    "lado": ((0, -0.025, 0), (0, 1, 0)),
    "testa": ((0, 0, 1.592), (0, 0, 1)),        # na frente o cabelo começa no alto da testa
    "tempora": ((0, 0, 1.54), (0, 0, 1)),       # nos lados, acima das orelhas
    "nuca": ((0, 0, 1.43), (0, 0, 1)),          # atrás desce até a nuca
}
def hair_keep(c):
    if (c - HEAD).length > 0.17 or c.z < 1.4:
        return False
    a = lambda n: ahead(HAIR, n, c)
    if a("frente"):
        return a("testa")
    if a("lado"):
        return a("tempora")
    return a("nuca")
hair_cap = cloth("Jogador_Cabelo", HAIR, hair_keep, lambda p: 0.01, 0.01, "cabelo", smooth_steps=2)
hair_bm = bmesh.new()
hair_bm.from_mesh(hair_cap.data)
bpy.data.objects.remove(hair_cap)

def head_hit(direction):
    hit, normal, _, _ = skin_tree.ray_cast(HEAD + direction * 0.3, -direction, 0.5)
    assert hit is not None, "a mecha não achou a cabeça"
    return hit, normal

def strand(base, normal, grow, length, radius, width=1.7):
    """Mecha achatada que sai de dentro da touca e afina até a ponta."""
    side = grow.cross(normal)
    if side.length < 1e-4:
        side = Vector((1, 0, 0))
    side.normalize()
    p0 = base - normal * 0.004
    p1 = base + normal * 0.016 + grow * length * 0.35
    p2 = base + normal * (0.02 + 0.01 * random_hair.random()) + grow * length * 0.7
    p3 = base + normal * 0.014 + grow * length
    faces = tube(hair_bm, [(*p0, radius, width), (*p1, radius * 0.85, width), (*p2, radius * 0.5, width),
                           (*p3, 0.0015, width)], sides=6, steps=3, cap_end=False, side_hint=side)
    for f in faces:
        f.material_index = M["cabelo"]

random_hair = random.Random(17)
# mechas da copa e de trás: espalhadas por igual na parte do cabelo, caindo para baixo e para trás
golden = math.pi * (3 - math.sqrt(5))
count = 0
for i in range(400):
    zc = 1 - (i + 0.5) / 400 * 2
    r = math.sqrt(1 - zc * zc)
    d = Vector((math.cos(golden * i) * r, math.sin(golden * i) * r, zc))
    probe = HEAD + Vector((d.x * 0.09, d.y * 0.1, d.z * 0.11))
    if not hair_keep(probe) or d.y > 0.55 and d.z < 0.55:
        continue
    if i % 3:
        continue
    hit, normal = head_hit(d)
    if normal.z > 0.8 and random_hair.random() < 0.3:
        # algumas pontas espetadas na copa, deitadas para trás
        grow = (normal * 0.6 + Vector((random_hair.uniform(-0.4, 0.4), -0.6, 0))).normalized()
        length = random_hair.uniform(0.06, 0.09)
    elif normal.z > 0.45:
        # copa: penteada para trás e para os lados, rente à cabeça
        grow = (normal * 0.25 + Vector((d.x * 0.3, -0.7, -0.5))).normalized()
        length = random_hair.uniform(0.09, 0.13)
    else:
        # lados e nuca: caem para baixo
        grow = (normal * 0.25 + Vector((d.x * 0.2, -0.15, -1))).normalized()
        length = random_hair.uniform(0.08, 0.12)
    strand(hit, normal, grow, length, random_hair.uniform(0.02, 0.026), 2.2)
    count += 1
# franja: mechas que descem do alto da testa até perto das sobrancelhas
for k, x in enumerate((-0.05, -0.032, -0.014, 0.004, 0.022, 0.04, 0.054)):
    top_z, tip_z = 1.6 - 0.015 * (abs(x) / 0.05) ** 2, random_hair.uniform(EYE_Z + 0.034, EYE_Z + 0.048)
    top = skin_point(x, top_z, 0) + Vector((0, 0.006, 0))
    tip = skin_point(x * 1.04 + random_hair.uniform(-0.006, 0.006), tip_z, 0) + Vector((0, 0.014, 0))
    hit, normal, _, _ = skin_tree.ray_cast(Vector((x, 0.5, top_z)), Vector((0, -1, 0)), 1.0)
    grow = (tip - top).normalized()
    strand(top, normal, grow, (tip - top).length, random_hair.uniform(0.012, 0.015), 1.6)
hair = make_object("Jogador_Cabelo", hair_bm)

# ---------- chão ----------
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
ground = bpy.context.object; ground.name = "Chao"
ground.data.materials.append(grass_mat)

bpy.ops.wm.save_as_mainfile(filepath=BLEND)
PARTS = (body, tunic, pants, boots, belt, face, hair)
print("TRIS", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in PARTS})
print("ALTURA", round(max((o.matrix_world @ v.co).z for o in PARTS for v in o.data.vertices), 3))
