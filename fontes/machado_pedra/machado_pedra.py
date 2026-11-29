## Machado de pedra anime (item "stone_axe"), feito a partir do machado de madeira
## (fontes/machado_madeira): o mesmo cabo de madeira clara e as mesmas amarras de corda, com a
## lâmina larga trocada por pedra lascada cinza, de faces planas como as pedras do jogo, com o fio
## curvo e a nuca curta do outro lado. Mesmo estilo dos outros modelos: formas lisas, um material por
## cor com a rampa toon em degraus (Shader to RGB -> Color Ramp, AO multiplicado) e AO na cor
## de vértice.
## O cabo fica em pé no eixo Z (ponta de baixo em z = 0) e a lâmina abre para +X. Tamanho real:
## cerca de 0,6 m.
## Rodar: blender -b --python machado_pedra.py
import bpy, math, random
import bmesh
import numpy as np
from mathutils import Vector, Matrix

OUT = "/tmp/claude-1000/-var-mnt-HD-Godot-jogo-do-passaro/ad3fe165-0f60-471a-ab78-b0aeed6c0b2b/scratchpad/machado/"
BLEND = "/var/mnt/HD/Godot/jogo do passaro/fontes/machado_pedra/machado_pedra.blend"

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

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
sc.render.resolution_x, sc.render.resolution_y = 1000, 1000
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
sun.rotation_euler = (math.radians(40), 0, math.radians(-30))      # luz do lado da câmera
cam_data = bpy.data.cameras.new("Camera"); cam_data.lens = 50
cam = bpy.data.objects.new("Camera", cam_data)
sc.collection.objects.link(cam)
cam.location = (0.35, -0.95, 0.5)
cam.rotation_euler = (Vector((0, 0, 0.34)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
sc.camera = cam

# ---------- material toon (Shader to RGB -> Color Ramp), igual ao dos outros modelos ----------
def sock(node, identifier, outputs=False):
    for s in (node.outputs if outputs else node.inputs):
        if s.identifier == identifier:
            return s
    raise KeyError(identifier)

def toon(name, stops, ao_power=1.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree; nodes = nt.nodes; links = nt.links
    for n in list(nodes):
        nodes.remove(n)
    out = nodes.new("ShaderNodeOutputMaterial")
    diffuse = nodes.new("ShaderNodeBsdfDiffuse")
    diffuse.inputs["Color"].default_value = (1, 1, 1, 1)
    to_rgb = nodes.new("ShaderNodeShaderToRGB")
    links.new(diffuse.outputs[0], to_rgb.inputs[0])
    r = nodes.new("ShaderNodeValToRGB")
    cr = r.color_ramp; cr.interpolation = 'CONSTANT'
    while len(cr.elements) > 1:
        cr.elements.remove(cr.elements[-1])
    cr.elements[0].position = stops[0][0]; cr.elements[0].color = lin(*stops[0][1])
    for pos, col in stops[1:]:
        e = cr.elements.new(pos); e.color = lin(*col)
    links.new(to_rgb.outputs["Color"], r.inputs["Fac"])
    attr = nodes.new("ShaderNodeVertexColor"); attr.layer_name = "AO"
    pw = nodes.new("ShaderNodeMath"); pw.operation = 'POWER'; pw.inputs[1].default_value = ao_power
    links.new(attr.outputs["Color"], pw.inputs[0])
    ao_range = nodes.new("ShaderNodeMapRange")
    ao_range.inputs["To Min"].default_value = 0.45
    links.new(pw.outputs[0], ao_range.inputs["Value"])
    m = nodes.new("ShaderNodeMix"); m.data_type = 'RGBA'; m.blend_type = 'MULTIPLY'
    m.inputs[0].default_value = 1.0
    links.new(r.outputs["Color"], sock(m, "A_Color")); links.new(ao_range.outputs["Result"], sock(m, "B_Color"))
    emit = nodes.new("ShaderNodeEmission")
    links.new(sock(m, "Result_Color", True), emit.inputs["Color"])
    links.new(emit.outputs[0], out.inputs["Surface"])
    return mat

# Madeira do cabo clara e quente; a pedra da lâmina cinza puxando para o azul, como as pedras do jogo.
STOPS = {
    "cabo": [(0.00, (0.42, 0.25, 0.22)), (0.22, (0.66, 0.43, 0.28)), (0.50, (0.85, 0.62, 0.40)),
             (0.85, (0.95, 0.78, 0.55))],
    "pedra": [(0.00, (0.30, 0.31, 0.38)), (0.22, (0.46, 0.48, 0.56)), (0.50, (0.64, 0.66, 0.74)),
              (0.85, (0.80, 0.82, 0.88))],
        "corda": [(0.00, (0.52, 0.42, 0.40)), (0.22, (0.74, 0.63, 0.48)), (0.50, (0.90, 0.81, 0.62))],
}
MATS = list(STOPS)
M = {name: i for i, name in enumerate(MATS)}
materials = [toon("machado_" + n, STOPS[n]) for n in MATS]
grass_mat = toon("grama_anime", [(0.00, (0.42, 0.52, 0.36)), (0.30, (0.70, 0.76, 0.44))])

def make_object(name, bm, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me); bm.free()
    assert not me.validate(verbose=True), "malha inválida em " + name
    for p in me.polygons:
        p.use_smooth = smooth
    for m in materials:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    return ob

def loft(bm, rings, mat, cap_start=True, cap_end=True):
    """Liga anéis de vértices (listas de Vector com o mesmo tamanho) e fecha as pontas."""
    vs = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(rings[0])
    for a, b in zip(vs, vs[1:]):
        for k in range(n):
            f = bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
            f.material_index = M[mat]
    caps = ([(vs[0], True)] if cap_start else []) + ([(vs[-1], False)] if cap_end else [])
    for ring, flip in caps:
        center = bm.verts.new(sum((v.co for v in ring), Vector()) / n)
        for k in range(n):
            tri = (ring[k], ring[(k + 1) % n], center)
            f = bm.faces.new(tri[::-1] if flip else tri)
            f.material_index = M[mat]

# ---------- cabo: afina um pouco para cima, com pomo arredondado embaixo ----------
HANDLE_LEN = 0.56
HEAD_Z = 0.52
def handle_ring(z, r, sides=12):
    # seção oval e um leve "nó" de madeira: o cabo não é um cilindro perfeito
    return [Vector((math.cos(a) * r * 1.08, math.sin(a) * r * 0.92, z))
            for a in (2 * math.pi * k / sides for k in range(sides))]
bm = bmesh.new()
profile = [(0.0, 0.006), (0.006, 0.019), (0.016, 0.022), (0.03, 0.02), (0.05, 0.0175),
           (0.2, 0.0165), (0.35, 0.016), (0.48, 0.0155), (HANDLE_LEN, 0.0145), (HANDLE_LEN + 0.012, 0.01)]
loft(bm, [handle_ring(z, r) for z, r in profile], "cabo")
handle = make_object("Machado_Cabo", bm)

# ---------- lâmina: pedra lascada larga que afina até o fio, com a nuca curta do outro lado ----------
# O mesmo perfil do machado de madeira, com menos divisões e um pouco de sorteio no contorno e na
# espessura: as faces saem planas e tortas, como pedra lascada a golpes.
# Perfil visto de lado (no plano XZ): de x = 0 (no cabo) até o fio em x = BLADE_X. A lâmina cresce
# para cima e para baixo em direção ao fio, que é um arco. A espessura (em Y) diminui até quase
# zero no fio, e a nuca do outro lado é um bloco curto e grosso.
BLADE_X = 0.15
def blade_half_height(x):
    t = max(0.0, min(1.0, x / BLADE_X))
    return 0.028 + 0.055 * t ** 1.6           # estreita junto do cabo e abre até o fio
def blade_center_z(x):
    t = max(0.0, min(1.0, x / BLADE_X))
    return HEAD_Z + 0.03 - 0.012 * t * t      # o fio desce um pouco; o topo do cabo fica dentro
def blade_thickness(x):
    t = max(0.0, min(1.0, x / BLADE_X))
    return 0.036 * (1 - t) ** 0.9 + 0.003
BULGE = 0.012                                  # o fio é um arco: o meio sai mais que as pontas

bm = bmesh.new()
rnd = random.Random(6)
NX, NZ = 7, 6
grid_f, grid_b = [], []
for i in range(NX + 1):
    x = -0.045 + (BLADE_X + 0.045) * i / NX    # começa na nuca (x negativo)
    xb = max(x, 0.0)
    if x < 0:
        h, th = 0.03, 0.036                    # nuca: bloco curto e grosso
    else:
        h, th = blade_half_height(xb), blade_thickness(xb)
    zc = blade_center_z(xb)
    rf, rb = [], []
    for k in range(NZ + 1):
        v = -1 + 2 * k / NZ
        z = zc + v * h
        # o fio é curvo: perto da ponta, as linhas de cima e de baixo recuam
        edge = x + (BULGE * (1 - v * v) if x >= BLADE_X - 1e-6 else 0.0)
        bev = 1 - 0.35 * abs(v) ** 6           # quinas de cima e de baixo um pouco chanfradas
        # lascas: o fio e as beiradas de cima e de baixo ficam tortos, e o miolo mais grosso ou
        # mais fino em cada ponto
        if i == NX:
            edge += rnd.uniform(-0.006, 0.004)
        if k in (0, NZ) and i > 0:
            z += rnd.uniform(-0.005, 0.005)
        bev *= rnd.uniform(0.75, 1.15) if 0 < k < NZ and 0 < i < NX else 1.0
        rf.append(Vector((edge, th / 2 * bev, z)))
        rb.append(Vector((edge, -th / 2 * bev, z)))
    grid_f.append(rf); grid_b.append(rb)
vf = [[bm.verts.new(p) for p in row] for row in grid_f]
vb = [[bm.verts.new(p) for p in row] for row in grid_b]
def face(vs):
    f = bm.faces.new(vs); f.material_index = M["pedra"]
for i in range(NX):
    for k in range(NZ):
        face((vf[i][k], vf[i + 1][k], vf[i + 1][k + 1], vf[i][k + 1]))
        face((vb[i][k], vb[i][k + 1], vb[i + 1][k + 1], vb[i + 1][k]))
for i in range(NX):
    face((vf[i][0], vb[i][0], vb[i + 1][0], vf[i + 1][0]))             # beirada de baixo
    face((vf[i][NZ], vf[i + 1][NZ], vb[i + 1][NZ], vb[i][NZ]))         # beirada de cima
for k in range(NZ):
    face((vf[0][k], vf[0][k + 1], vb[0][k + 1], vb[0][k]))             # fundo da nuca
    face((vf[NX][k], vb[NX][k], vb[NX][k + 1], vf[NX][k + 1]))         # fio
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
head = make_object("Machado_Pedra", bm, smooth=False)    # facetada, como as pedras do jogo

# ---------- amarras: duas voltas de corda cruzando a junta ----------
bm = bmesh.new()
def rope_ring(center, axis, radius_a, radius_b, thick, sides=8, steps=28):
    a1 = axis.orthogonal().normalized()
    a2 = axis.cross(a1).normalized()
    rings = []
    for i in range(steps):
        t = 2 * math.pi * i / steps
        c = center + a1 * math.cos(t) * radius_a + a2 * math.sin(t) * radius_b
        tan = (-a1 * math.sin(t) * radius_a + a2 * math.cos(t) * radius_b).normalized()
        n1 = tan.orthogonal().normalized(); n2 = tan.cross(n1)
        rings.append([c + (n1 * math.cos(q) + n2 * math.sin(q)) * thick
                      for q in (2 * math.pi * k / sides for k in range(sides))])
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    for i in range(steps):
        a, b = vs[i], vs[(i + 1) % steps]
        for k in range(sides):
            f = bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
            f.material_index = M["corda"]
for dz, tilt in ((-0.026, 20), (-0.016, -20)):
    axis = Matrix.Rotation(math.radians(tilt), 3, 'Y') @ Vector((0, 0, 1))
    rope_ring(Vector((0, 0, HEAD_Z + dz)), axis, 0.018, 0.016, 0.0038)    # justa no cabo
for dx in (0.03,):
    # volta justa em volta da lâmina, logo ao lado do cabo
    rope_ring(Vector((dx, 0, HEAD_Z + 0.03)), Vector((1, 0, 0)), 0.036, 0.0165, 0.0034)
rope = make_object("Machado_Amarra", bm)

# ---------- chão e pose de prévia: o machado em pé ----------
bpy.ops.mesh.primitive_plane_add(size=50, location=(0, 0, -0.02))
ground = bpy.context.object; ground.name = "Chao"
ground.data.materials.append(grass_mat)

bpy.ops.wm.save_as_mainfile(filepath=BLEND)
PARTS = (handle, head, rope)
print("TRIS", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in PARTS})
print("TAMANHO", tuple(round(max(v.co[i] for o in PARTS for v in o.data.vertices)
                             - min(v.co[i] for o in PARTS for v in o.data.vertices), 3) for i in range(3)))
