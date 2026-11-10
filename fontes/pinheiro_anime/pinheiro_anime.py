## Pinheiro estilo anime, com a mesma técnica da arvore_anime.py (guias/arvore-anime-folhagem.md).
## Copa: tufos achatados em andares, cartões de agulhas com alpha, normais esféricas por tufo, cartões girados em 3D,
## shader Diffuse -> Shader to RGB -> Color Ramp, AO multiplicado e gradiente na luz.
import bpy, math, random
import numpy as np
from mathutils import Vector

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

# ---------- textura: tufo de agulhas em estrela, sem miolo (só o alpha importa) ----------
N = 256
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
alpha = np.zeros((N, N), np.float32)
rng = np.random.RandomState(5)
base = np.array((N * 0.5, N * 0.45))                  # centro do tufo
RX, RY = N * 0.27, N * 0.23
rx, ry = xx - base[0], yy - base[1]
# agulhas saindo do centro em volta, mais raras embaixo
for k in range(30):
    ang = math.radians(-120 + 240 * k / 29 + rng.uniform(-3, 3))
    d = np.array((math.sin(ang), math.cos(ang)))
    edge = 1 / math.sqrt((d[0] / RX) ** 2 + (d[1] / RY) ** 2)
    length = edge + N * rng.uniform(0.1, 0.15) * (1.0 - 0.35 * abs(ang) / math.radians(120))
    u = (rx * d[0] + ry * d[1]) / length
    v = np.abs(rx * d[1] - ry * d[0])
    half = 5.5 * (1 - np.clip(u, 0, 1)) ** 0.45 + 1.2
    cov = np.clip((half - v) * 0.8 + 0.5, 0, 1) * ((u > 0) & (u < 1))
    alpha = np.maximum(alpha, cov)
# talo do ramo
m = (np.abs(xx - N * 0.5) < 2.5) & (yy < base[1]) & (yy > N * 0.34)   # talo curto
alpha[m] = 1.0
pix = np.ones((N, N, 4), np.float32)
pix[..., 3] = alpha
leaf_img = bpy.data.images.new("agulhas_pincelada", N, N, alpha=True)
leaf_img.pixels.foreach_set(pix.ravel())
leaf_img.filepath_raw = OUT + "agulhas_pincelada.png"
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

CROWN = Vector((0, 0, 7.5))
SCALE = 1.0                               # o pinheiro já é modelado no tamanho final (14 m)
LEAF_TOTAL = 2400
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
cam.location = (0, -125, 7.2)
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
# Rampa de verde-azulado de pinheiro: mais escuro e mais frio que a árvore comum, sombra no mesmo matiz.
LEAF_STOPS = [
    (0.00, (0.07, 0.26, 0.27)),
    (0.30, (0.12, 0.39, 0.32)),
    (0.52, (0.22, 0.54, 0.35)),
    (0.76, (0.45, 0.73, 0.40)),
]
BARK_STOPS = [
    (0.00, (0.14, 0.09, 0.08)),
    (0.30, (0.27, 0.17, 0.13)),
    (0.70, (0.42, 0.28, 0.20)),
]
GRASS_STOPS = [
    (0.00, (0.22, 0.46, 0.25)),
    (0.30, (0.47, 0.73, 0.26)),
]
leaf_mat = toon("agulhas_anime", LEAF_STOPS, normal_attr="normal_tufo", alpha_image=leaf_img)
bark_mat = toon("tronco_pinheiro", BARK_STOPS, light_gradient=False)
grass_mat = toon("chao_anime", GRASS_STOPS, ao_power=1.0, light_gradient=False)

# ---------- forma: andares de galhos, cada galho com tufos achatados ----------
rnd = random.Random(14)
HEIGHT = 14.0
trunk_pts = [Vector((math.sin(z * 0.3) * 0.08, 0.04 * math.cos(z * 0.7), z)) for z in np.linspace(0, HEIGHT, 14)]
def trunk_at(z):
    return Vector((math.sin(z * 0.3) * 0.08, 0.04 * math.cos(z * 0.7), z))

tufts = []          # (centro, raio horizontal, raio vertical)
branches = []       # (início, meio, ponta)
WHORLS = 10
for w in range(WHORLS):
    t = w / (WHORLS - 1)
    z = 2.6 + t * (HEIGHT - 3.6)
    reach = 4.1 * (1 - t) ** 0.95 + 0.6              # cone: galhos curtos no alto
    count = 5 if t < 0.6 else 4
    phase = rnd.uniform(0, 2 * math.pi)
    for k in range(count):
        az = phase + 2 * math.pi * k / count + rnd.uniform(-0.25, 0.25)
        out = Vector((math.cos(az), math.sin(az), 0))
        length = reach * rnd.uniform(0.85, 1.1)
        droop = rnd.uniform(-0.18, 0.05) * length       # pontas caem um pouco
        start = trunk_at(z)
        tip = start + out * length + Vector((0, 0, droop))
        mid = start.lerp(tip, 0.5) + Vector((0, 0, 0.12 * length))
        branches.append((start, mid, tip))
        # tufos ao longo do galho, mais largos perto do tronco
        steps = max(1, round(length / 1.3))
        for i in range(steps):
            f = (i + 1) / steps
            c = start.lerp(tip, f) + Vector((0, 0, 0.1 + 0.08 * math.sin(f * math.pi) * length))
            rh = (0.8 + 0.6 * (1 - f)) * min(1.0, 0.45 + reach / 4.1)
            tufts.append((c, rh, rh * 0.45))
# ponta do pinheiro
top = trunk_at(HEIGHT)
tufts.append((top - Vector((0, 0, 0.5)), 0.55, 0.9))
tufts.append((top - Vector((0, 0, 1.4)), 0.8, 0.6))

# ---------- cartões de agulhas, girados em 3D em volta da normal do tufo ----------
verts, faces, uvs, normals = [], [], [], []
area = sum(rh * rh for _, rh, _ in tufts)
for c, rh, rv in tufts:
    count = max(6, round(LEAF_TOTAL * rh * rh / area))
    for _ in range(count):
        d = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
        q = Vector((d.x * rh, d.y * rh, d.z * rv)) * rnd.uniform(0.7, 1.0)
        p = c + q
        n = Vector((q.x / rh ** 2, q.y / rh ** 2, q.z / rv ** 2)).normalized()
        size = 0.95 * rnd.uniform(0.75, 1.25)
        ang = rnd.uniform(0, 2 * math.pi)
        # agulhas mais deitadas que as folhas: o andar lê como uma prateleira clara em cima
        face_n = (n + Vector((0, 0, 0.6)) + Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))) * 0.6).normalized()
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

leaf_me = bpy.data.meshes.new("Pinheiro_Folhas")
leaf_me.from_pydata([tuple(v) for v in verts], [], faces)
uv_layer = leaf_me.uv_layers.new(name="UVMap")
attr = leaf_me.attributes.new("normal_tufo", 'FLOAT_VECTOR', 'POINT')
attr.data.foreach_set("vector", [x for n in normals for x in n])
for loop in leaf_me.loops:
    uv_layer.data[loop.index].uv = uvs[loop.vertex_index]
for poly in leaf_me.polygons:
    poly.use_smooth = True
leaf_me.normals_split_custom_set_from_vertices([tuple(n) for n in normals])
leaf_me.materials.append(leaf_mat)
leaves = bpy.data.objects.new("Pinheiro_Folhas", leaf_me)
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

tube(trunk_pts, [0.3 * (1 - i / 13) ** 0.8 + 0.03 for i in range(14)], 8)
for start, mid, tip in branches:
    tube([start, mid, tip], [0.07, 0.04, 0.015], 5)
wood_me = bpy.data.meshes.new("Pinheiro_Galhos")
wood_me.from_pydata([tuple(v) for v in wv], [], wf)
for poly in wood_me.polygons:
    poly.use_smooth = True
wood_me.materials.append(bark_mat)
wood = bpy.data.objects.new("Pinheiro_Galhos", wood_me)
sc.collection.objects.link(wood)

# ---------- chão ----------
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
ground = bpy.context.object; ground.name = "Chao"
ground.data.materials.append(grass_mat)

sc.render.filepath = OUT + "pinheiro_render.png"
bpy.ops.render.render(write_still=True)
cam.location = (8, -62, 7.0); cam.rotation_euler = (math.radians(90), 0, math.radians(7))
sc.render.filepath = OUT + "pinheiro_perto.png"
bpy.ops.render.render(write_still=True)
cam.location = (0, -125, 7.2); cam.rotation_euler = (math.radians(90), 0, 0)
bpy.ops.wm.save_as_mainfile(filepath=OUT + "pinheiro_anime.blend")
print("tufos", len(tufts), "cartoes", len(faces))
