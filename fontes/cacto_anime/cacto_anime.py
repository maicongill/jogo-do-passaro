## Cacto anime estilizado (saguaro): tronco e três braços com gomos, ponta arredondada,
## espinhos em pontinhos claros nas cristas e uma flor rosa no topo. Mesma rampa toon das
## pedras e das árvores (Shader to RGB -> Color Ramp em degraus, AO multiplicado).
import bpy, math, random
import bmesh
from mathutils import Vector

OUT = "/tmp/claude-1000/-var-mnt-HD-Godot-jogo-do-passaro/e9ea1f73-169d-4b4a-87c3-1964adef30fc/scratchpad/anime/"
BLEND = "/var/mnt/HD/Godot/jogo do passaro/fontes/cacto_anime/cacto_anime.blend"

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

sun_data = bpy.data.lights.new("Sol", 'SUN')
sun_data.energy = 4.0
sun_data.angle = math.radians(2)
sun = bpy.data.objects.new("Sol", sun_data)
sc.collection.objects.link(sun)
sun.rotation_euler = (math.radians(50), 0, math.radians(-45))

cam_data = bpy.data.cameras.new("Camera"); cam_data.lens = 50
cam = bpy.data.objects.new("Camera", cam_data)
sc.collection.objects.link(cam)
cam.location = (3.0, -13.0, 2.4)
cam.rotation_euler = (math.radians(90), 0, math.radians(13))
sc.camera = cam

# ---------- material toon (Shader to RGB -> Color Ramp), igual ao das pedras ----------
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

def toon(name, stops, ao_power=1.2):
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
    # AO gravado na cor de vértice (cacto_bake_ao.py), o mesmo que vai para a Godot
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

# Verde de cacto puxado para o azul na sombra, nunca cinza; claro amarelado no sol.
CACTUS_STOPS = [
    (0.00, (0.13, 0.32, 0.31)),
    (0.22, (0.22, 0.47, 0.34)),
    (0.48, (0.38, 0.63, 0.36)),
    (0.82, (0.62, 0.80, 0.44)),
]
SPINE_STOPS = [
    (0.00, (0.62, 0.58, 0.52)),
    (0.40, (0.95, 0.92, 0.80)),
]
FLOWER_STOPS = [
    (0.00, (0.64, 0.30, 0.46)),
    (0.30, (0.90, 0.47, 0.62)),
    (0.75, (1.00, 0.72, 0.80)),
]
CENTER_STOPS = [
    (0.00, (0.78, 0.52, 0.18)),
    (0.35, (1.00, 0.82, 0.32)),
]
SAND_STOPS = [
    (0.00, (0.66, 0.56, 0.46)),
    (0.30, (0.93, 0.84, 0.62)),
]
cactus_mat = toon("cacto_anime", CACTUS_STOPS)
spine_mat = toon("espinho_anime", SPINE_STOPS, ao_power=0.6)
flower_mat = toon("flor_anime", FLOWER_STOPS, ao_power=0.8)
center_mat = toon("miolo_anime", CENTER_STOPS, ao_power=0.8)
sand_mat = toon("areia_anime", SAND_STOPS, ao_power=1.0)

# ---------- gomos: um anel em estrela varrido ao longo de cada caminho ----------
RIBS = 10
SIDES = RIBS * 4

def rib_radius(angle):
    # crista arredondada e vale em V: a sombra toon desenha uma linha em cada vale
    return 0.86 + 0.14 * abs(math.cos(angle * RIBS / 2.0)) ** 0.55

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

def limb(bm, points, radius_base, radius_top, steps=6, twist=0.0):
    """Varre o anel ao longo dos pontos e fecha a ponta com uma cúpula. Devolve as cristas
    (pontos, normais) para os espinhos."""
    path = catmull([Vector(p) for p in points], steps)
    # quadro por transporte paralelo: o anel não torce nas curvas
    tangent = (path[1] - path[0]).normalized()
    side = Vector((1, 0, 0)) if abs(tangent.x) < 0.9 else Vector((0, 1, 0))
    side = (side - tangent * side.dot(tangent)).normalized()
    lengths = [0.0]
    for a, b in zip(path, path[1:]):
        lengths.append(lengths[-1] + (b - a).length)
    total = lengths[-1]
    rings, frames = [], []
    for i, p in enumerate(path):
        if i > 0:
            new_t = (path[min(i + 1, len(path) - 1)] - path[i - 1]).normalized()
            side = (side - new_t * side.dot(new_t)).normalized()
            tangent = new_t
        frames.append((p, tangent, side, tangent.cross(side)))
    # cúpula: anéis extras que encolhem num quarto de círculo
    dome = 5
    p_end, t_end, s_end, u_end = frames[-1]
    rings_spec = []
    for i, (p, t, s, u) in enumerate(frames):
        k = lengths[i] / total
        # leve barriga no meio e afinando para a ponta
        r = (radius_base + (radius_top - radius_base) * k) * (1.0 + 0.05 * math.sin(k * math.pi))
        rings_spec.append((p, s, u, r))
    for j in range(1, dome + 1):
        a = j / (dome + 1) * math.pi / 2
        rings_spec.append((p_end + t_end * radius_top * 0.95 * math.sin(a), s_end, u_end,
                           radius_top * math.cos(a)))
    crests = []
    for ri, (p, s, u, r) in enumerate(rings_spec):
        ring = []
        for k in range(SIDES):
            ang = 2 * math.pi * k / SIDES + twist
            rr = r * rib_radius(ang)
            d = s * math.cos(ang) + u * math.sin(ang)
            ring.append(bm.verts.new(p + d * rr))
            if k % 4 == 0 and ri < len(frames):
                crests.append((p + d * rr, d))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(SIDES):
            bm.faces.new((a[k], a[(k + 1) % SIDES], b[(k + 1) % SIDES], b[k]))
    apex = bm.verts.new(p_end + t_end * radius_top * 0.95)
    last = rings[-1]
    for k in range(SIDES):
        bm.faces.new((last[k], last[(k + 1) % SIDES], apex))
    return crests, apex.co.copy(), t_end

bm = bmesh.new()
crests = []
c, trunk_top, trunk_dir = limb(bm, [(0, 0, -0.4), (0, 0, 1.2), (0.04, 0.0, 2.6), (0.02, 0.0, 3.9)],
                               0.52, 0.46, steps=8)
crests += c
# braço grande para a direita, cotovelo baixo
c, _, _ = limb(bm, [(0.0, 0.0, 1.45), (0.55, 0.06, 1.5), (0.95, 0.1, 1.72), (1.08, 0.12, 2.2),
                    (1.1, 0.12, 3.05)], 0.31, 0.27, twist=0.15)
crests += c
# braço do outro lado, mais alto e mais curto
c, _, _ = limb(bm, [(0.0, 0.0, 2.25), (-0.5, -0.1, 2.3), (-0.84, -0.16, 2.52), (-0.95, -0.18, 2.95),
                    (-0.97, -0.18, 3.45)], 0.27, 0.24, twist=0.4)
crests += c
# broto curto virado para a frente, para a silhueta não ficar simétrica
c, _, _ = limb(bm, [(0.0, 0.0, 2.85), (0.04, -0.42, 2.92), (0.06, -0.56, 3.12), (0.06, -0.58, 3.38)],
               0.18, 0.16, steps=5, twist=0.8)
crests += c

me = bpy.data.meshes.new("Cacto_Corpo")
bm.to_mesh(me); bm.free()
for p in me.polygons:
    p.use_smooth = True                       # liso: os gomos é que fazem os degraus da rampa
me.materials.append(cactus_mat)
body = bpy.data.objects.new("Cacto_Corpo", me)
sc.collection.objects.link(body)

# ---------- espinhos: tufinhos de 3 pontas claras, espaçados ao longo das cristas ----------
rnd = random.Random(7)
bm = bmesh.new()
spine_count = 0
for i, (pos, normal) in enumerate(crests):
    if pos.z < 0.05 or rnd.random() > 0.42:
        continue
    up = Vector((0, 0, 1)) if abs(normal.z) < 0.9 else Vector((1, 0, 0))
    a = normal.cross(up).normalized()
    b = normal.cross(a).normalized()
    base = pos - normal * 0.01
    for k in range(3):
        ang = k * 2 * math.pi / 3 + rnd.uniform(0, 1)
        tip = base + normal * 0.07 + (a * math.cos(ang) + b * math.sin(ang)) * 0.06
        w = (a * math.cos(ang + 1.57) + b * math.sin(ang + 1.57)) * 0.008
        v = [bm.verts.new(base + w), bm.verts.new(base - w), bm.verts.new(tip)]
        bm.faces.new(v)
    spine_count += 1
sp = bpy.data.meshes.new("Cacto_Espinhos")
bm.to_mesh(sp); bm.free()
sp.materials.append(spine_mat)
spines = bpy.data.objects.new("Cacto_Espinhos", sp)
sc.collection.objects.link(spines)

# ---------- flor no topo: cinco pétalas e o miolo ----------
bm = bmesh.new()
top = trunk_top - trunk_dir * 0.03
for k in range(5):
    ang = k * 2 * math.pi / 5 + 0.3
    d = Vector((math.cos(ang), math.sin(ang), 0))
    ret = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=1.0)
    verts = ret["verts"]
    for v in verts:
        co = v.co.copy()
        # pétala: elipse achatada, apontando para fora e um pouco para cima
        local = Vector((co.x * 0.17, co.y * 0.1, co.z * 0.04))
        rot = d.to_track_quat('X', 'Z')
        v.co = top + d * 0.15 + Vector((0, 0, 0.06)) + rot @ local
        v.co.z += max(co.x, 0) * 0.05
flower_me = bpy.data.meshes.new("Cacto_Flor")
bm.to_mesh(flower_me); bm.free()
for p in flower_me.polygons:
    p.use_smooth = True
flower_me.materials.append(flower_mat)
flower = bpy.data.objects.new("Cacto_Flor", flower_me)
sc.collection.objects.link(flower)

bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.08,
                          matrix=__import__("mathutils").Matrix.Translation(top + Vector((0, 0, 0.08))))
center_me = bpy.data.meshes.new("Cacto_Miolo")
bm.to_mesh(center_me); bm.free()
for p in center_me.polygons:
    p.use_smooth = True
center_me.materials.append(center_mat)
center = bpy.data.objects.new("Cacto_Miolo", center_me)
sc.collection.objects.link(center)

# ---------- chão ----------
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
ground = bpy.context.object; ground.name = "Chao"
ground.data.materials.append(sand_mat)

bpy.ops.wm.save_as_mainfile(filepath=BLEND)
print({"corpo_tris": sum(len(p.vertices) - 2 for p in me.polygons), "espinhos": spine_count,
       "altura": round(max(v.co.z for v in me.vertices), 2)})
