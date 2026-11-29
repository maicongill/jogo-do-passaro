## Picareta de pedra anime (item "stone_pickaxe"), feita a partir da picareta de madeira
## (fontes/picareta_madeira): o mesmo cabo de madeira clara e as mesmas amarras de corda, com a
## cabeça curva trocada por pedra lascada cinza, de faces planas como as pedras do jogo, com as
## duas pontas afinando. Mesmo estilo dos outros modelos: formas lisas, um material por
## cor com a rampa toon em degraus (Shader to RGB -> Color Ramp, AO multiplicado) e AO na cor
## de vértice.
## O cabo fica em pé no eixo Z (ponta de baixo em z = 0) e a cabeça abre no eixo X, com a parte
## de golpe para +Y apontando para a frente. Tamanho real: cerca de 0,6 m.
## Rodar: blender -b --python picareta_pedra.py
import bpy, math, random
import bmesh
import numpy as np
from mathutils import Vector, Matrix

OUT = "/tmp/claude-1000/-var-mnt-HD-Godot-jogo-do-passaro/ad3fe165-0f60-471a-ab78-b0aeed6c0b2b/scratchpad/picareta/"
BLEND = "/var/mnt/HD/Godot/jogo do passaro/fontes/picareta_pedra/picareta_pedra.blend"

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
cam.location = (0.4, -0.95, 0.5)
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

# Madeira do cabo clara e quente; a pedra da cabeça cinza puxando para o azul, como as pedras do jogo.
STOPS = {
    "cabo": [(0.00, (0.42, 0.25, 0.22)), (0.22, (0.66, 0.43, 0.28)), (0.50, (0.85, 0.62, 0.40)),
             (0.85, (0.95, 0.78, 0.55))],
    "pedra": [(0.00, (0.30, 0.31, 0.38)), (0.22, (0.46, 0.48, 0.56)), (0.50, (0.64, 0.66, 0.74)),
              (0.85, (0.80, 0.82, 0.88))],
    "corda": [(0.00, (0.52, 0.42, 0.40)), (0.22, (0.74, 0.63, 0.48)), (0.50, (0.90, 0.81, 0.62))],
}
MATS = list(STOPS)
M = {name: i for i, name in enumerate(MATS)}
materials = [toon("picareta_" + n, STOPS[n]) for n in MATS]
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
handle = make_object("Picareta_Cabo", bm)

# ---------- cabeça: arco de pedra lascada com as duas pontas afinando para baixo ----------
# O mesmo arco da picareta de madeira, mas com menos lados e menos anéis, e cada vértice um pouco
# fora do lugar: as faces saem planas e tortas, como pedra lascada a golpes.
# A linha do meio é um arco em XZ. A seção é um losango arredondado que afina nas pontas; a
# ponta de +X é mais longa e fina (ponta de cavar), a de -X um pouco mais curta e larga (talhadeira).
def head_center(s):
    """s de -1 a 1 ao longo da cabeça."""
    reach = 0.2 if s > 0 else 0.18
    x = s * reach
    z = HEAD_Z + 0.035 - 0.07 * s * s
    return Vector((x, 0, z))

def head_section(s):
    a = abs(s)
    if s > 0:
        h, w = 0.034 * (1 - a) ** 0.8 + 0.003, 0.026 * (1 - a) ** 0.9 + 0.002
    else:
        h, w = 0.03 * (1 - a) ** 0.6 + 0.004, 0.028 * (1 - a) ** 0.5 + 0.004
    return h, w

bm = bmesh.new()
rnd = random.Random(4)
rings = []
N = 14
SIDES = 6
for i in range(N + 1):
    s = -1 + 2 * i / N
    c = head_center(s)
    c2 = head_center(min(1, s + 0.01)) if s < 1 else c
    c1 = head_center(max(-1, s - 0.01)) if s > -1 else c
    tangent = (c2 - c1).normalized()
    up = Vector((0, 0, 1)) - tangent * tangent.z
    up.normalize()
    side = Vector((0, 1, 0))
    h, w = head_section(s)
    ring = []
    tip = i in (0, N)                     # nas pontas, sem sorteio, para não rachar a ponta
    for k in range(SIDES):
        ang = 2 * math.pi * k / SIDES
        cu, cs = math.cos(ang), math.sin(ang)
        bump = 1.0 if tip else rnd.uniform(0.82, 1.12)
        ring.append(c + (up * cu * h + side * cs * w) * bump)
    rings.append(ring)
loft(bm, rings, "pedra")
# miolo: bloco de pedra mais grosso onde o cabo atravessa a cabeça, lascado como o resto
ret = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
for v in ret["verts"]:
    v.co = Vector((v.co.x * 0.042, v.co.y * 0.032, v.co.z * 0.048)) * rnd.uniform(0.9, 1.08) \
        + Vector((0, 0, HEAD_Z + 0.03))
for f in {f for v in ret["verts"] for f in v.link_faces}:
    f.material_index = M["pedra"]
head = make_object("Picareta_Pedra", bm, smooth=False)    # facetada, como as pedras do jogo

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
for dx in (-0.046, 0.046):
    rope_ring(Vector((dx, 0, HEAD_Z + 0.03)), Vector((1, 0, 0)), 0.031, 0.026, 0.0036)
rope = make_object("Picareta_Amarra", bm)

# ---------- chão e pose de prévia: a picareta deitada de leve ----------
bpy.ops.mesh.primitive_plane_add(size=50, location=(0, 0, -0.02))
ground = bpy.context.object; ground.name = "Chao"
ground.data.materials.append(grass_mat)

bpy.ops.wm.save_as_mainfile(filepath=BLEND)
PARTS = (handle, head, rope)
print("TRIS", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in PARTS})
print("TAMANHO", tuple(round(max(v.co[i] for o in PARTS for v in o.data.vertices)
                             - min(v.co[i] for o in PARTS for v in o.data.vertices), 3) for i in range(3)))
