## Torre de pedra abandonada com restos de muralha, montada bloco a bloco.
## Cada bloco é uma caixa com chanfro fino e faces planas, como as pedras. A torre é oca, com
## porta em arco no alto de uma escadinha, janelas estreitas, faixa de pedra no meio, mísulas e
## ameias no topo. Um lado do topo desabou e os blocos caídos ficam no chão.
## Rodar: blender -b --python torre_anime.py   (depois torre_bake_ao.py e torre_export.py)
import bpy, bmesh, math, random
from mathutils import Vector, Matrix

DIR = "/var/mnt/HD/Godot/jogo do passaro/fontes/torre_anime/"
NAME = "torre_anime"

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

# ---------- cena: Standard, fundo sem luz, um sol (mesma luz das pedras) ----------
sc.render.engine = 'BLENDER_EEVEE'
sc.view_settings.view_transform = 'Standard'
sc.render.resolution_x, sc.render.resolution_y = 1280, 900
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
sun.rotation_euler = (math.radians(50), 0, math.radians(-45))

# ---------- materiais toon: rampa em degraus x AO assado na cor de vértice "AO" ----------
def sock(node, identifier, outputs=False):
    for s in (node.outputs if outputs else node.inputs):
        if s.identifier == identifier:
            return s
    raise KeyError(identifier)

def toon(name, stops, use_ao=True):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree; nodes = nt.nodes; links = nt.links
    for n in list(nodes):
        nodes.remove(n)
    out = nodes.new("ShaderNodeOutputMaterial")
    diffuse = nodes.new("ShaderNodeBsdfDiffuse")
    diffuse.inputs["Color"].default_value = (1, 1, 1, 1)
    diffuse.inputs["Roughness"].default_value = 0.0
    to_rgb = nodes.new("ShaderNodeShaderToRGB")
    links.new(diffuse.outputs[0], to_rgb.inputs[0])
    r = nodes.new("ShaderNodeValToRGB")
    cr = r.color_ramp
    cr.interpolation = 'CONSTANT'
    while len(cr.elements) > 1:
        cr.elements.remove(cr.elements[-1])
    cr.elements[0].position = stops[0][0]; cr.elements[0].color = lin(*stops[0][1])
    for pos, col in stops[1:]:
        e = cr.elements.new(pos); e.color = lin(*col)
    links.new(to_rgb.outputs["Color"], r.inputs["Fac"])
    color = r.outputs["Color"]
    if use_ao:
        # o AO (com o tom de cada bloco) só existe depois do torre_bake_ao.py
        ao = nodes.new("ShaderNodeVertexColor"); ao.layer_name = "AO"
        m = nodes.new("ShaderNodeMix"); m.data_type = 'RGBA'; m.blend_type = 'MULTIPLY'
        m.inputs[0].default_value = 1.0
        links.new(color, sock(m, "A_Color")); links.new(ao.outputs["Color"], sock(m, "B_Color"))
        color = sock(m, "Result_Color", True)
    emit = nodes.new("ShaderNodeEmission")
    links.new(color, emit.inputs["Color"])
    links.new(emit.outputs[0], out.inputs["Surface"])
    return mat

# Pedra de construção: cinza quente, para ler como obra e não como as pedras soltas (azuladas).
# A sombra puxa para o roxo, no mesmo matiz, nunca cinza puro.
STONE_STOPS = [
    (0.00, (0.31, 0.28, 0.36)),
    (0.22, (0.47, 0.43, 0.47)),
    (0.50, (0.67, 0.63, 0.60)),
    (0.85, (0.86, 0.83, 0.76)),
]
MOSS_STOPS = [
    (0.00, (0.20, 0.36, 0.24)),
    (0.30, (0.38, 0.58, 0.26)),
    (0.70, (0.56, 0.74, 0.32)),
]
GRASS_STOPS = [
    (0.00, (0.22, 0.46, 0.25)),
    (0.30, (0.47, 0.73, 0.26)),
]
stone_mat = toon("pedra_torre", STONE_STOPS)
moss_mat = toon("musgo_torre", MOSS_STOPS)
grass_mat = toon("chao_anime", GRASS_STOPS, use_ao=False)

# ---------- blocos ----------
rnd = random.Random(7)
UP = Vector((0, 0, 1))
GAP = 0.035          # junta entre blocos vizinhos
BEVEL = 0.035        # chanfro das quinas

def add_block(bm, center, size, ex, ey, moss=0.0):
    """Caixa com centro, tamanho (x, y, z) e eixos locais ex e ey (o z sai do produto).
    Com a chance `moss`, a face mais virada para cima fica com o material do musgo."""
    ex = ex.normalized(); ey = ey.normalized(); ez = ex.cross(ey).normalized()
    m = Matrix(((ex.x * size[0], ey.x * size[1], ez.x * size[2], center.x),
                (ex.y * size[0], ey.y * size[1], ez.y * size[2], center.y),
                (ex.z * size[0], ey.z * size[1], ez.z * size[2], center.z),
                (0, 0, 0, 1)))
    verts = bmesh.ops.create_cube(bm, size=1.0)["verts"]
    bmesh.ops.transform(bm, matrix=m, verts=verts)
    if rnd.random() < moss:
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.normal_update()
        top = max(faces, key=lambda f: f.normal.z)
        if top.normal.z > 0.6:
            top.material_index = 1

def tilted(ex, ey, pitch, roll):
    """Inclina os eixos de um bloco caído."""
    rot = Matrix.Rotation(pitch, 3, ex) @ Matrix.Rotation(roll, 3, ey)
    return rot @ ex, rot @ ey

def finish(bm, name):
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=BEVEL, segments=1, affect='EDGES',
                    clamp_overlap=True)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    for p in me.polygons:
        p.use_smooth = False                      # facetado: cada face pega um degrau da rampa
    me.materials.append(stone_mat)
    me.materials.append(moss_mat)
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    return ob

def ang_dist(a, b):
    return abs((a - b + math.pi) % (2 * math.pi) - math.pi)

# ---------- medidas da torre (metros; chão em z = 0) ----------
R = 2.3              # raio externo do corpo
WALL = 0.6           # espessura da parede
COURSE = 0.5         # altura de cada fiada
Z0 = -0.3            # a primeira fiada começa enterrada, para não flutuar em chão inclinado
BODY = 16            # fiadas do corpo: topo em Z0 + 16 * 0.5 = 7.7
BODY_TOP = Z0 + BODY * COURSE
DOOR_ANGLE = -math.pi / 2          # a porta olha para -Y
SILL = Z0 + 2 * COURSE             # soleira da porta, 0.7 m acima do chão
DOOR_W = 1.3
SPRING = SILL + 1.5                # onde o arco começa
ARCH_IN = DOOR_W / 2
ARCH_OUT = ARCH_IN + 0.42
PORTAL_HALF = DOOR_W / 2 + 0.55    # meia largura do portal com os pilares
PORTAL_TOP = Z0 + 8 * COURSE       # 3.7 m: o portal ocupa da soleira até aqui
PORTAL_OUT = 0.25                  # o portal sai da parede
STRING_Z = Z0 + 9 * COURSE         # faixa de pedra no meio da torre
# janelas estreitas: (ângulo, primeira fiada, quantas fiadas)
WINDOWS = [(math.radians(-30), 11, 2), (math.radians(160), 6, 2), (math.radians(-100), 13, 2)]
WINDOW_HALF = 0.2

# Desabamento: um setor do topo caiu num V. A altura que ainda está de pé depende só do ângulo
# (com uma ondulação fixa para serrilhar), então nenhum bloco fica flutuando sobre um vão.
RUIN_ANGLE = math.radians(150)
RUIN_HALF = math.radians(70)

def ruin_height(a):
    d = ang_dist(a, RUIN_ANGLE)
    if d >= RUIN_HALF:
        return 99.0
    wave = 0.45 * math.sin(a * 9.0 + 1.0) + 0.25 * math.sin(a * 23.0 + 2.0)
    return 4.0 + 5.5 * (d / RUIN_HALF) ** 1.4 + wave

def standing(a, z_top, loose=0.0):
    """O bloco que termina em z_top no ângulo a continua de pé? `loose` é a chance de faltar
    mesmo fora da quebra; só vale para a fiada mais alta (ameias), que não segura nada."""
    if z_top > ruin_height(a):
        return False
    return rnd.random() >= loose

def free_arcs(gaps, phase):
    """Arcos livres de uma volta inteira, tirando as aberturas (centro, meio ângulo)."""
    if not gaps:
        return [(phase, phase + 2 * math.pi)]
    cuts = sorted(((c - h) % (2 * math.pi), (c - h) % (2 * math.pi) + 2 * h) for c, h in gaps)
    arcs = []
    for i, (s, e) in enumerate(cuts):
        ns = cuts[(i + 1) % len(cuts)][0] + (2 * math.pi if i + 1 == len(cuts) else 0)
        if ns - e > 0.02:
            arcs.append((e, ns))
    return arcs

def ring_course(bm, z, h, r_out, depth, gaps=(), phase=0.0, width=0.85, moss=0.12,
                loose=0.0, jitter=0.03):
    """Uma fiada de blocos em volta da torre. A frente de cada bloco é plana e as quinas da
    frente se encostam, então a volta fica poligonal como pedra cortada."""
    for a0, a1 in free_arcs(gaps, phase):
        length = (a1 - a0) * r_out
        n = max(1, round(length / width))
        weights = [rnd.uniform(0.75, 1.25) for _ in range(n)]
        total = sum(weights)
        a = a0
        for wgt in weights:
            span = (a1 - a0) * wgt / total
            mid = a + span / 2
            a += span
            if not standing(mid, z + h, loose):
                continue
            w = 2 * r_out * math.tan(span / 2) - GAP
            radial = Vector((math.cos(mid), math.sin(mid), 0))
            tangent = Vector((-math.sin(mid), math.cos(mid), 0))
            # alguns blocos ficam um pouco para dentro ou para fora: a parede não fica lisa
            out = rnd.uniform(-jitter, jitter)
            if rnd.random() < 0.06:
                out -= 0.07
            center = radial * (r_out - depth / 2 + out) + UP * (z + h / 2)
            add_block(bm, center, (w, depth, h - GAP * rnd.uniform(0.6, 1.4)), tangent, radial, moss)

# ---------- torre ----------
tower = bmesh.new()
door_gap = (DOOR_ANGLE, math.asin(1.05 / R))
for k in range(BODY):
    z = Z0 + k * COURSE
    gaps = []
    if SILL - 0.01 <= z < PORTAL_TOP:
        gaps.append(door_gap)
    for angle, first, count in WINDOWS:
        if first <= k < first + count:
            gaps.append((angle, math.asin(WINDOW_HALF / R)))
    r_out = R + (0.16 if k == 0 else 0.08 if k == 1 else 0.0)   # base um pouco mais larga
    ring_course(tower, z, COURSE, r_out, WALL + (r_out - R), gaps, phase=(k % 2) * 0.19)

# verga e peitoril das janelas, saindo um pouco da parede
for angle, first, count in WINDOWS:
    if ruin_height(angle) < Z0 + (first + count) * COURSE + 0.4:
        continue
    radial = Vector((math.cos(angle), math.sin(angle), 0))
    tangent = Vector((-math.sin(angle), math.cos(angle), 0))
    for z, h in ((Z0 + (first + count) * COURSE, 0.32), (Z0 + first * COURSE - 0.14, 0.18)):
        add_block(tower, radial * (R - WALL / 2 + 0.06) + UP * (z + h / 2),
                  (2 * WINDOW_HALF + 0.5, WALL + 0.12, h), tangent, radial, 0.2)

# faixa de pedra no meio da torre
ring_course(tower, STRING_Z - 0.1, 0.22, R + 0.14, 0.5, phase=0.3, width=1.1, moss=0.3, jitter=0.0)

# mísulas embaixo do parapeito; entre elas fica o vão escuro
CORBELS = 22
for i in range(CORBELS):
    a = 2 * math.pi * i / CORBELS + 0.07
    if not standing(a, BODY_TOP + 0.45):
        continue
    radial = Vector((math.cos(a), math.sin(a), 0))
    tangent = Vector((-math.sin(a), math.cos(a), 0))
    add_block(tower, radial * (R - 0.05) + UP * (BODY_TOP + 0.2), (0.3, 0.75, 0.42), tangent, radial)

# parapeito em balanço e ameias
PARAPET_R = R + 0.3
PARAPET_BASE = BODY_TOP + 0.42
for k in range(2):
    ring_course(tower, PARAPET_BASE + k * COURSE, COURSE, PARAPET_R, 0.5, phase=k * 0.21, moss=0.1)
MERLONS = 9
crenels = [(2 * math.pi * (i + 0.5) / MERLONS, 0.55 / PARAPET_R / 2 * 1.1) for i in range(MERLONS)]
for k in range(2):
    ring_course(tower, PARAPET_BASE + 2 * COURSE + k * 0.4, 0.4, PARAPET_R, 0.5, crenels,
                width=0.55, moss=0.35 if k else 0.05, loose=0.12 if k else 0.0)

# chão de dentro, na altura da soleira
floor = bmesh.ops.create_cone(tower, cap_ends=True, segments=14, radius1=R - WALL + 0.05,
                              radius2=R - WALL + 0.05, depth=SILL - Z0)
bmesh.ops.translate(tower, vec=Vector((0, 0, (SILL + Z0) / 2)), verts=floor["verts"])

# portal: pilares, arco de aduelas e o enchimento até o topo, num plano à frente da parede
d_radial = Vector((math.cos(DOOR_ANGLE), math.sin(DOOR_ANGLE), 0))
d_tangent = Vector((-math.sin(DOOR_ANGLE), math.cos(DOOR_ANGLE), 0))
P_DEPTH = WALL + PORTAL_OUT + 0.08
P_MID = R + PORTAL_OUT - P_DEPTH / 2

def portal_block(x, z, w, h, moss=0.0, extra_out=0.0):
    center = d_radial * (P_MID + extra_out) + d_tangent * x + UP * z
    add_block(tower, center, (w - GAP, P_DEPTH + 2 * extra_out, h - GAP), d_tangent, d_radial, moss)

pillar_w = PORTAL_HALF - ARCH_IN
for side in (-1, 1):
    x = side * (ARCH_IN + pillar_w / 2)
    for k in range(3):
        portal_block(x + side * rnd.uniform(-0.02, 0.02), SILL + 0.25 + k * 0.5, pillar_w, 0.5)
VOUSSOIRS = 9
for i in range(VOUSSOIRS):
    t = math.pi * (i + 0.5) / VOUSSOIRS
    mid_r = (ARCH_IN + ARCH_OUT) / 2
    radial_arch = d_tangent * math.cos(t) + UP * math.sin(t)
    tangent_arch = d_tangent * -math.sin(t) + UP * math.cos(t)
    center = d_radial * (P_MID + 0.03) + d_tangent * (math.cos(t) * mid_r) + UP * (SPRING + math.sin(t) * mid_r)
    span = math.pi * mid_r / VOUSSOIRS - GAP
    add_block(tower, center, (span, P_DEPTH + 0.06, ARCH_OUT - ARCH_IN), tangent_arch, d_radial)
for z0 in (SPRING, SPRING + 0.5):
    reach = math.sqrt(max(0.0, ARCH_OUT ** 2 - (z0 + 0.25 - SPRING) ** 2))
    w = PORTAL_HALF - reach
    if w > 0.12:
        for side in (-1, 1):
            portal_block(side * (reach + w / 2), z0 + 0.25, w, 0.5)
LINTEL_Z = SPRING + 1.0
# verga em três blocos, com a pedra-chave do meio um pouco mais alta e saliente
key_w = 0.7
for x, w, lift, out in ((-(PORTAL_HALF + key_w / 2) / 2, PORTAL_HALF - key_w / 2, 0.0, 0.0),
                        (0.0, key_w, 0.08, 0.06),
                        ((PORTAL_HALF + key_w / 2) / 2, PORTAL_HALF - key_w / 2, 0.0, 0.0)):
    portal_block(x, (LINTEL_Z + PORTAL_TOP + lift) / 2, w, PORTAL_TOP - LINTEL_Z + lift, 0.3, 0.03 + out)

# escadinha até a soleira: três degraus, cada um com dois blocos
STEP_H = (SILL - 0.0) / 3
for i in range(3):
    top = SILL - i * STEP_H
    near = R + PORTAL_OUT + 0.38 * i
    depth = 0.4
    for side in (-1, 1):
        w = 0.8 + rnd.uniform(-0.06, 0.06)
        center = d_radial * (near + depth / 2) + d_tangent * (side * w / 2) + UP * ((top - 0.25) / 2)
        add_block(tower, center, (w - GAP, depth - GAP, top + 0.25), d_tangent, d_radial, 0.1)

tower_ob = finish(tower, "Torre")

# ---------- restos de muralha ----------
wall = bmesh.new()
W_COURSE = 0.45
W_DEPTH = 0.8

def wall_run(angle, s0, s1, h0, h1, origin=None):
    """Trecho de muralha reta no ângulo dado, de s0 a s1 metros. A altura de pé cai de h0
    para h1 ao longo do trecho, com o topo serrilhado."""
    u = Vector((math.cos(angle), math.sin(angle), 0))
    v = Vector((-math.sin(angle), math.cos(angle), 0))
    origin = origin or Vector()
    k = 0
    while Z0 + k * W_COURSE < max(h0, h1):
        z = Z0 + k * W_COURSE
        s = s0 - (0.4 if k % 2 else 0.0)          # junta desencontrada fiada a fiada
        while s < s1:
            w = rnd.uniform(0.6, 1.1)
            a, b = max(s, s0), min(s + w, s1)
            s += w
            if b - a < 0.25:
                continue
            mid = (a + b) / 2
            t = (mid - s0) / (s1 - s0)
            h = h0 + (h1 - h0) * t + rnd.uniform(-0.3, 0.3)
            if z + W_COURSE > h:
                continue
            if z + W_COURSE > h - 0.5 and rnd.random() < 0.25:
                continue
            side = rnd.uniform(-0.03, 0.03)
            center = origin + u * mid + v * side + UP * (z + W_COURSE / 2)
            add_block(wall, center, (b - a - GAP, W_DEPTH + rnd.uniform(-0.04, 0.04),
                                     W_COURSE - GAP), u, v, 0.4)
        k += 1

WALL_ANGLE = math.radians(-12)
wall_run(WALL_ANGLE, R - 0.45, R + 4.8, 3.3, 1.1)
wall_run(WALL_ANGLE, R + 6.3, R + 9.0, 1.8, 0.5)
wall_run(math.radians(200), R - 0.45, R + 2.2, 2.0, 0.8)
wall_ob = finish(wall, "Muralha")

# ---------- escombros: blocos caídos e algumas pedras, meio enterrados ----------
rubble = bmesh.new()

def fallen(center_xy, scale=1.0):
    size = (rnd.uniform(0.5, 0.9) * scale, rnd.uniform(0.4, 0.6) * scale, rnd.uniform(0.35, 0.5) * scale)
    yaw = rnd.uniform(0, math.pi)
    ex = Vector((math.cos(yaw), math.sin(yaw), 0)); ey = Vector((-math.sin(yaw), math.cos(yaw), 0))
    ex, ey = tilted(ex, ey, rnd.uniform(-0.45, 0.45), rnd.uniform(-0.45, 0.45))
    center = Vector((center_xy[0], center_xy[1], size[2] * 0.25))
    add_block(rubble, center, size, ex, ey, 0.45)

def boulder(center_xy, size):
    pts = []
    for _ in range(14):
        d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
        pts.append(rubble.verts.new(Vector((d.x * size[0], d.y * size[1], d.z * size[2])) * rnd.uniform(0.85, 1.0)
                                    + Vector((center_xy[0], center_xy[1], size[2] * 0.45))))
    bmesh.ops.convex_hull(rubble, input=pts)

# pé do lado desabado
for _ in range(16):
    a = RUIN_ANGLE + rnd.uniform(-1.1, 1.1)
    dist = R + rnd.uniform(0.4, 3.2)
    fallen((math.cos(a) * dist, math.sin(a) * dist), rnd.uniform(0.8, 1.15))
# vão entre os dois trechos de muralha
u = Vector((math.cos(WALL_ANGLE), math.sin(WALL_ANGLE), 0)); v = Vector((-math.sin(WALL_ANGLE), math.cos(WALL_ANGLE), 0))
for _ in range(9):
    p = u * rnd.uniform(R + 4.6, R + 6.6) + v * rnd.uniform(-1.3, 1.3)
    fallen((p.x, p.y))
# soltos pela frente e pedras grandes ao lado da escada, como na referência
for _ in range(5):
    a = rnd.uniform(-2.4, 0.4)
    dist = R + rnd.uniform(1.5, 4.0)
    fallen((math.cos(a) * dist, math.sin(a) * dist), 0.8)
side_pos = d_radial * (R + 1.0) + d_tangent * -1.9
boulder((side_pos.x, side_pos.y), (0.75, 0.6, 0.55))
side_pos = d_radial * (R + 1.8) + d_tangent * -1.2
boulder((side_pos.x, side_pos.y), (0.45, 0.4, 0.35))
side_pos = d_radial * (R + 0.6) + d_tangent * 1.8
boulder((side_pos.x, side_pos.y), (0.5, 0.45, 0.4))
rubble_ob = finish(rubble, "Escombros")

# ---------- chão (só para a prévia; não é exportado) ----------
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
ground = bpy.context.object; ground.name = "Chao"
ground.data.materials.append(grass_mat)

bpy.ops.wm.save_as_mainfile(filepath=DIR + NAME + ".blend")
parts = (tower_ob, wall_ob, rubble_ob)
print("triângulos", {o.name: len(o.data.polygons) for o in parts},
      "total", sum(len(o.data.polygons) for o in parts),
      "topo", round(max((o.matrix_world @ v.co).z for o in parts for v in o.data.vertices), 2))
