## Montes de pedras estilizadas: faces grandes e planas (casco convexo de pontos aleatórios),
## chanfro fino nas quinas e a mesma rampa toon da vegetação (Shader to RGB -> Color Ramp, AO).
## Rodar: blender -b --python pedras_anime.py -- <variante>, com a variante de 1 a 4.
import bpy, math, random, sys
import numpy as np
from mathutils import Vector

# Variantes do mesmo tipo de pedra. Cada uma é uma lista de pedras:
# (nome, semente, tamanho x y z, posição, rotação em graus, pontos, ângulo de junção).
# Mais pontos dão mais faces e menores; um ângulo de junção maior funde mais faces vizinhas e
# deixa as faces maiores. Os nomes começam com "Pedra" porque o jogo junta os nós "Pedra*" numa
# malha só. A 1 é o monte original.
VARIANTS = {
    "1": [("Pedra_Grande", 3, (1.0, 0.8, 1.25), (0.0, 0.0, 0.0), (6, -4, 20), 16, 8),
          ("Pedra_Media", 11, (0.75, 0.6, 0.6), (0.95, -0.3, 0.0), (0, 18, -35), 16, 8),
          ("Pedra_Pequena", 23, (0.42, 0.36, 0.3), (-0.55, -0.7, 0.0), (10, 0, 50), 16, 8)],
    # pedregulho maior sozinho, com uma pedrinha no pé; muitas faces pequenas
    "2": [("Pedra_Grande", 131, (1.45, 1.15, 1.3), (0.0, 0.0, 0.0), (4, 6, -25), 30, 5),
          ("Pedra_Pequena", 137, (0.4, 0.34, 0.3), (1.3, -0.55, 0.0), (8, 0, 35), 22, 5)],
    # quatro pedras médias de poucas faces, grandes e chapadas
    "3": [("Pedra_Grande", 151, (0.8, 0.7, 0.85), (0.0, 0.0, 0.0), (5, -6, 10), 11, 14),
          ("Pedra_Media", 157, (0.65, 0.55, 0.6), (0.95, 0.35, 0.0), (0, 12, -40), 10, 14),
          ("Pedra_Media_2", 163, (0.55, 0.5, 0.45), (-0.85, 0.45, 0.0), (10, 0, 70), 11, 14),
          ("Pedra_Pequena", 167, (0.35, 0.3, 0.28), (0.3, -0.85, 0.0), (0, 8, 20), 10, 14)],
    # punhado de seis pedras pequenas, cada uma com uma quantidade de faces
    "4": [("Pedra_A", 171, (0.5, 0.42, 0.45), (0.0, 0.0, 0.0), (8, 0, 15), 18, 8),
          ("Pedra_B", 173, (0.4, 0.34, 0.32), (0.75, 0.3, 0.0), (0, 12, -40), 11, 12),
          ("Pedra_C", 179, (0.34, 0.3, 0.3), (-0.65, 0.4, 0.0), (10, 5, 80), 24, 6),
          ("Pedra_D", 181, (0.28, 0.24, 0.22), (0.35, -0.65, 0.0), (0, 0, 25), 9, 14),
          ("Pedra_E", 191, (0.22, 0.2, 0.18), (-0.45, -0.5, 0.0), (15, 0, -60), 14, 8),
          ("Pedra_F", 193, (0.18, 0.16, 0.14), (1.15, -0.3, 0.0), (0, 20, 10), 12, 10)],
}
VARIANT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "1"
NAME = "pedras_anime" if VARIANT == "1" else "pedras_anime_" + VARIANT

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

CROWN = Vector((0, 0, 1.0))
SCALE = 1.0                               # o pinheiro já é modelado no tamanho final (14 m)
LEAF_TOTAL = 2400
sun_data = bpy.data.lights.new("Sol", 'SUN')
sun_data.energy = 4.0
sun_data.angle = math.radians(2)
sun = bpy.data.objects.new("Sol", sun_data)
sc.collection.objects.link(sun)
sun.location = CROWN * SCALE                      # o gradiente usa as coordenadas do sol
sun.rotation_euler = (math.radians(50), 0, math.radians(-45))

cam_data = bpy.data.cameras.new("Camera"); cam_data.lens = 85
cam = bpy.data.objects.new("Camera", cam_data)
sc.collection.objects.link(cam)
cam.location = (2.5, -12.5, 2.6)
cam.rotation_euler = (math.radians(82), 0, math.radians(11))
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
# Rampa de pedra cinza-azulada: sombra no mesmo matiz, mais fria; claro quase branco nas faces ao sol.
ROCK_STOPS = [
    (0.00, (0.25, 0.28, 0.38)),
    (0.22, (0.39, 0.43, 0.54)),
    (0.50, (0.58, 0.62, 0.70)),
    (0.85, (0.80, 0.82, 0.86)),
]
GRASS_STOPS = [
    (0.00, (0.22, 0.46, 0.25)),
    (0.30, (0.47, 0.73, 0.26)),
]
rock_mat = toon("pedra_anime", ROCK_STOPS, ao_power=1.2, light_gradient=False)
grass_mat = toon("chao_anime", GRASS_STOPS, ao_power=1.0, light_gradient=False)

# ---------- pedras: casco convexo de pontos num elipsoide, com chanfro ----------
import bmesh
from mathutils import Euler

def spread_directions(r, count, tries=12):
    """Direções espalhadas por igual: cada nova é a mais longe das já escolhidas entre algumas
    sorteadas. Com poucos pontos, o casco sai arredondado em vez de pontudo como um caco."""
    chosen = []
    for _ in range(count):
        best, best_gap = None, -1.0
        for _ in range(tries):
            d = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))).normalized()
            gap = min((d - c).length for c in chosen) if chosen else 1.0
            if gap > best_gap:
                best, best_gap = d, gap
        chosen.append(best)
    return chosen

def rock(name, seed, size, location, rotation, points=16, join_angle=8, even=False):
    r = random.Random(seed)
    bm = bmesh.new()
    if even:
        directions = spread_directions(r, points)
    else:
        directions = (Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))).normalized()
                      for _ in range(points))
    for d in directions:
        bm.verts.new(Vector((d.x * size.x, d.y * size.y, d.z * size.z)) * r.uniform(0.82, 1.0))
    bmesh.ops.convex_hull(bm, input=bm.verts)
    # junta faces quase coplanares: menos faces, maiores e mais gráficas
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(join_angle), verts=bm.verts, edges=bm.edges)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(size) * 0.06, segments=1, affect='EDGES')
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    for p in me.polygons:
        p.use_smooth = False                      # facetado: cada face pega um degrau da rampa
    me.materials.append(rock_mat)
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    ob.rotation_euler = Euler([math.radians(a) for a in rotation])
    # apoia no chão, enterrando um pouco
    bpy.context.view_layer.update()
    zmin = min((ob.matrix_world @ v.co).z for v in me.vertices)
    ob.location = Vector(location) + Vector((0, 0, -zmin - size.z * 0.12))
    return ob

# O monte original mantém o sorteio de antes; os outros espalham os pontos por igual.
rocks = [rock(name, seed, Vector(size), location, rotation, points, join_angle, even=VARIANT != "1")
         for name, seed, size, location, rotation, points, join_angle in VARIANTS[VARIANT]]

# ---------- chão ----------
bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, 0))
ground = bpy.context.object; ground.name = "Chao"
ground.data.materials.append(grass_mat)

sc.render.filepath = OUT + NAME + "_render.png"
bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_as_mainfile(filepath="/var/mnt/HD/Godot/jogo do passaro/fontes/pedras_anime/" + NAME + ".blend")
print("variante", VARIANT, {o.name: len(o.data.polygons) for o in rocks},
      "topo", round(max((o.matrix_world @ v.co).z for o in rocks for v in o.data.vertices), 2))
