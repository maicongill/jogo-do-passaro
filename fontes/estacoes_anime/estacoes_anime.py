## Estações de trabalho (referência do usuário): bancada geral, mesa de corte e fornalha. A
## bigorna ficou de fora. Estilo das pedras e depósitos: faces planas, chanfro nas peças, uma cor
## por nó e AO na cor de vértice.
## Blender em metros, Z para cima. A frente de cada estação olha para +Y do Blender, que vira -Z
## no Godot (a frente das peças da construção). y = 0 do Godot é o chão; o centro da base fica na
## origem.
## Para cada estação: monta, calcula o AO, salva fontes/estacoes_anime/<nome>.blend, exporta
## models/<nome>.glb e renderiza fontes/estacoes_anime/previa_<nome>.png.
## Rodar: blender -b --python estacoes_anime.py
import bpy, bmesh, math, random, os
import numpy as np
from mathutils import Vector, Matrix, Euler
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SEED = 11
AO_RAYS = 32
AO_REACH = 0.5

# Cores em sRGB. O material leva a cor para o jogo (PropMeshes._merged lê albedo_color).
COLORS = {
    "Madeira": (0.66, 0.42, 0.24),
    "MadeiraEscura": (0.47, 0.29, 0.17),
    "MadeiraClara": (0.86, 0.68, 0.42),
    "Ferro": (0.44, 0.46, 0.5),
    "Pano": (0.88, 0.8, 0.6),
    "Pedra": (0.62, 0.6, 0.58),
    "PedraEscura": (0.45, 0.43, 0.42),
    "Fundo": (0.16, 0.11, 0.1),
    "Carvao": (0.22, 0.22, 0.25),
    "Fogo": (1.0, 0.56, 0.12),
    "Chama": (1.0, 0.86, 0.36),
}

rnd = random.Random(SEED)


def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
        for d in list(coll):
            coll.remove(d)


class Station:
    """Junta a geometria por cor: cada cor vira um nó "<Prefixo>_<Cor>" no glb."""

    def __init__(self, prefix):
        self.prefix = prefix
        self.parts = {}

    def bm(self, color):
        assert color in COLORS, "cor desconhecida: " + color
        if color not in self.parts:
            self.parts[color] = bmesh.new()
        return self.parts[color]

    # ---------- peças ----------
    def box(self, color, center, size, rot=(0, 0, 0), bevel=0.0, jitter=0.0):
        """Caixa de medidas inteiras `size`. Com chanfro, cada canto vira três pontos recuados ao
        longo das arestas, e o casco convexo corta a quina. `jitter` deixa a pedra irregular."""
        half = Vector(size) * 0.5
        points = []
        for cx in (-1, 1):
            for cy in (-1, 1):
                for cz in (-1, 1):
                    corner = Vector((cx * half.x * (1 + rnd.uniform(-jitter, jitter)),
                                     cy * half.y * (1 + rnd.uniform(-jitter, jitter)),
                                     cz * half.z * (1 + rnd.uniform(-jitter, jitter))))
                    if bevel <= 0:
                        points.append(corner)
                        continue
                    b = min(bevel, half.x * 0.45, half.y * 0.45, half.z * 0.45)
                    for axis in range(3):
                        p = corner.copy()
                        p[axis] -= (cx, cy, cz)[axis] * b
                        points.append(p)
        self._hull(color, points, center, rot)

    def cylinder(self, color, center, radius, depth, rot=(0, 0, 0), segments=10, radius2=None):
        bm = self.bm(color)
        m = Matrix.Translation(Vector(center)) @ Euler(rot).to_matrix().to_4x4()
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments,
                              radius1=radius, radius2=radius if radius2 is None else radius2,
                              depth=depth, matrix=m)

    def cone(self, color, base, radius, height, segments=6, lean=(0, 0)):
        """Chama: cone de base em `base`, com a ponta deslocada por `lean`."""
        bm = self.bm(color)
        verts = [bm.verts.new(Vector(base) + Vector((math.cos(a) * radius, math.sin(a) * radius, 0)))
                 for a in (2 * math.pi * k / segments for k in range(segments))]
        tip = bm.verts.new(Vector(base) + Vector((lean[0], lean[1], height)))
        for k in range(segments):
            bm.faces.new((verts[k], verts[(k + 1) % segments], tip))
        bm.faces.new(list(reversed(verts)))

    def prism(self, color, outline, thickness, place):
        """Perfil plano `outline` (pontos x, z) com espessura no y local, posto por `place`."""
        bm = self.bm(color)
        front = [bm.verts.new(place @ Vector((x, thickness * 0.5, z))) for x, z in outline]
        back = [bm.verts.new(place @ Vector((x, -thickness * 0.5, z))) for x, z in outline]
        n = len(outline)
        bm.faces.new(front)
        bm.faces.new(list(reversed(back)))
        for k in range(n):
            j = (k + 1) % n
            bm.faces.new((front[j], front[k], back[k], back[j]))

    def _hull(self, color, points, center, rot):
        rotm = Euler(rot).to_matrix()
        local = bmesh.new()
        for p in points:
            local.verts.new(Vector(center) + rotm @ p)
        bmesh.ops.convex_hull(local, input=local.verts)
        bmesh.ops.delete(local, geom=[v for v in local.verts if not v.link_faces], context='VERTS')
        bmesh.ops.dissolve_limit(local, angle_limit=math.radians(2), verts=local.verts,
                                 edges=local.edges)
        me = bpy.data.meshes.new("tmp")
        local.to_mesh(me)
        local.free()
        self.bm(color).from_mesh(me)
        bpy.data.meshes.remove(me)

    # ---------- saída ----------
    def build(self):
        objects = []
        for color, bm in self.parts.items():
            name = "%s_%s" % (self.prefix, color)
            me = bpy.data.meshes.new(name)
            # As peças são postas com o lado esquerdo de quem olha a frente em -X; o espelho
            # deixa como na referência (barril à esquerda da boca, manivela na ponta direita).
            bmesh.ops.scale(bm, vec=(-1, 1, 1), verts=bm.verts)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bm.normal_update()
            bm.to_mesh(me)
            bm.free()
            assert not me.validate(verbose=True), "malha inválida em " + name
            for p in me.polygons:
                p.use_smooth = False
            mat = bpy.data.materials.new(name)
            mat.use_nodes = True
            bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
            bsdf.inputs["Base Color"].default_value = lin(*COLORS[color])
            bsdf.inputs["Roughness"].default_value = 1.0
            mat.diffuse_color = lin(*COLORS[color])
            me.materials.append(mat)
            ob = bpy.data.objects.new(name, me)
            bpy.context.scene.collection.objects.link(ob)
            objects.append(ob)
        self.parts = {}
        return objects


# ---------- AO por face, contra todas as peças e um chão ----------
def bake_ao(objects):
    """O fogo e a chama não escurecem: são a luz da fornalha."""
    ground = bpy.data.meshes.new("chao")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=6.0)
    bm.to_mesh(ground)
    bm.free()
    chao = bpy.data.objects.new("chao", ground)
    bpy.context.scene.collection.objects.link(chao)
    dg = bpy.context.evaluated_depsgraph_get()
    trees = [BVHTree.FromObject(o, dg) for o in objects + [chao]]
    dirs = [Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
            for _ in range(AO_RAYS)]
    report = {}
    for ob in objects:
        me = ob.data
        ao = me.color_attributes.new("AO", 'BYTE_COLOR', 'CORNER')
        me.color_attributes.active_color = ao
        colors = np.ones((len(me.loops), 4), np.float32)
        lit = ob.name.endswith(("_Fogo", "_Chama"))
        vals = []
        for p in me.polygons:
            value = 1.0
            if not lit:
                n = p.normal
                hits = 0.0
                for d in dirs:
                    d = -d if d.dot(n) < 0 else d
                    for tree in trees:
                        loc, _, _, dist = tree.ray_cast(p.center + n * 0.003, d, AO_REACH)
                        if loc is not None:
                            hits += 1.0 - 0.6 * dist / AO_REACH
                            break
                value = 1.0 - 0.7 * hits / len(dirs)
            vals.append(value)
            for li in p.loop_indices:
                colors[li, :3] = value
        ao.data.foreach_set("color", colors.ravel())
        report[ob.name] = round(float(np.median(vals)), 2)
    bpy.data.objects.remove(chao, do_unlink=True)
    bpy.data.meshes.remove(ground)
    return report


def preview(objects, path):
    """Prévia em Workbench, com a cor do material e a luz de estúdio, de frente e de lado."""
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.color_type = 'MATERIAL'
    sc.display.shading.show_shadows = True
    sc.display.shading.show_cavity = False
    sc.render.resolution_x = 900
    sc.render.resolution_y = 700
    sc.render.film_transparent = False
    world = bpy.data.worlds.get("World") or bpy.data.worlds.new("World")
    sc.world = world
    corners = [ob.matrix_world @ Vector(c) for ob in objects for c in ob.bound_box]
    low = Vector([min(c[i] for c in corners) for i in range(3)])
    high = Vector([max(c[i] for c in corners) for i in range(3)])
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    target = (low + high) * 0.5
    distance = (high - low).length * 1.55
    cam.location = target + Vector((distance * 0.62, distance * 0.78, distance * 0.42))
    cam.rotation_euler = (cam.location - target).to_track_quat('Z', 'Y').to_euler()
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam, do_unlink=True)


def finish(name, objects):
    report = bake_ao(objects)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, name + ".blend"))
    for o in bpy.context.view_layer.objects:
        o.select_set(o in objects)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "models", name + ".glb"),
                              export_format='GLB', use_selection=True, export_normals=True,
                              export_materials='EXPORT', export_vertex_color='ACTIVE',
                              export_cameras=False, export_lights=False)
    try:
        preview(objects, os.path.join(HERE, "previa_" + name + ".png"))
    except RuntimeError as error:
        print("PREVIA falhou:", error)
    verts = [ob.matrix_world @ v.co for ob in objects for v in ob.data.vertices]
    print("ESTACAO", name, "tris", sum(sum(len(p.vertices) - 2 for p in o.data.polygons)
                                         for o in objects),
          "x", round(min(v.x for v in verts), 2), round(max(v.x for v in verts), 2),
          "y", round(min(v.y for v in verts), 2), round(max(v.y for v in verts), 2),
          "z", round(min(v.z for v in verts), 3), round(max(v.z for v in verts), 3), "AO", report)


# ---------- partes comuns das bancadas ----------
def trestle_bench(st, length, depth, height, top_thick=0.14):
    """Bancada de cavalete: tampo de tábuas, quatro pernas grossas, travessas em baixo, mãos
    francesas em diagonal e cantoneiras de ferro. Devolve a altura do tampo."""
    leg = 0.17
    legs_x = length * 0.5 - 0.26
    legs_y = depth * 0.5 - 0.14
    top_z = height - top_thick * 0.5
    # Tampo: tábuas ao longo do comprimento, com uma fresta entre elas.
    boards = 4
    width = depth / boards
    for k in range(boards):
        y = -depth * 0.5 + width * (k + 0.5)
        st.box("Madeira", (rnd.uniform(-0.02, 0.02), y, top_z + rnd.uniform(-0.006, 0.006)),
               (length + rnd.uniform(-0.04, 0.02), width - 0.018, top_thick), bevel=0.02)
    # Vigas sob o tampo, nas pontas.
    for x in (-legs_x, legs_x):
        st.box("MadeiraEscura", (x, 0, height - top_thick - 0.06), (0.22, depth + 0.06, 0.12),
               bevel=0.02)
    for x in (-legs_x, legs_x):
        for y in (-legs_y, legs_y):
            st.box("Madeira", (x, y, (height - top_thick) * 0.5), (leg, leg, height - top_thick),
                   bevel=0.025)
            # Sapata na base da perna.
            st.box("MadeiraEscura", (x, y, 0.04), (leg + 0.07, leg + 0.07, 0.08), bevel=0.015)
        # Travessa baixa entre as pernas de cada ponta.
        st.box("MadeiraEscura", (x, 0, 0.28), (0.11, depth - 0.1, 0.11), bevel=0.015)
    # Longarina baixa no comprimento e mãos francesas das pernas até o tampo.
    st.box("MadeiraEscura", (0, 0, 0.3), (legs_x * 2, 0.11, 0.11), bevel=0.015)
    brace_len = 0.62
    for sx in (-1, 1):
        for y in (-legs_y, legs_y):
            x = sx * (legs_x - 0.22)
            st.box("MadeiraEscura", (x, y, height - top_thick - 0.3), (brace_len, 0.08, 0.09),
                   rot=(0, sx * math.radians(42), 0), bevel=0.012)
    # Cantoneiras de ferro nas quinas do tampo e nas pernas.
    for x in (-length * 0.5 + 0.05, length * 0.5 - 0.05):
        for y in (-depth * 0.5 - 0.005, depth * 0.5 + 0.005):
            st.box("Ferro", (x, y, top_z), (0.1, 0.03, top_thick + 0.03), bevel=0.008)
    for x in (-legs_x, legs_x):
        for y in (-legs_y, legs_y):
            st.box("Ferro", (x, y + math.copysign(leg * 0.5 + 0.008, y), height - top_thick - 0.12),
                   (leg + 0.02, 0.025, 0.12), bevel=0.006)
    return height


# ---------- bancada geral ----------
def bancada_geral():
    st = Station("Bancada")
    length, depth = 2.3, 0.95
    top = trestle_bench(st, length, depth, 1.0)
    # Pano dobrado sobre o tampo, caindo pela frente.
    st.box("Pano", (-0.15, 0.08, top + 0.008), (0.72, depth - 0.12, 0.02))
    st.box("Pano", (-0.12, depth * 0.5 + 0.02, top - 0.2), (0.66, 0.02, 0.42),
           rot=(math.radians(-6), 0, 0))
    st.box("Pano", (-0.12, depth * 0.5 + 0.03, top - 0.42), (0.6, 0.02, 0.06),
           rot=(math.radians(-14), 0, math.radians(4)))
    # Marreta deitada à esquerda.
    st.box("MadeiraEscura", (-0.78, 0.12, top + 0.04), (0.62, 0.06, 0.06),
           rot=(0, 0, math.radians(-18)), bevel=0.01)
    st.box("Ferro", (-1.03, 0.2, top + 0.075), (0.13, 0.26, 0.13),
           rot=(0, 0, math.radians(-18)), bevel=0.02)
    # Martelo pequeno sobre o pano.
    st.box("MadeiraEscura", (-0.08, -0.05, top + 0.045), (0.36, 0.04, 0.04),
           rot=(0, 0, math.radians(25)), bevel=0.008)
    st.box("Ferro", (0.06, 0.02, top + 0.055), (0.05, 0.16, 0.06),
           rot=(0, 0, math.radians(25)), bevel=0.01)
    # Caixote no fundo.
    cx, cy = 0.2, -0.2
    st.box("MadeiraEscura", (cx, cy, top + 0.13), (0.4, 0.3, 0.26), bevel=0.015)
    for z in (0.07, 0.19):
        st.box("Madeira", (cx, cy + 0.155, top + z), (0.42, 0.02, 0.07), bevel=0.006)
    st.box("Madeira", (cx, cy, top + 0.265), (0.36, 0.26, 0.015))
    # Balde com formões à direita.
    bx, by = 0.68, -0.15
    st.cylinder("Madeira", (bx, by, top + 0.16), 0.15, 0.32, segments=10, radius2=0.17)
    for z in (0.08, 0.26):
        st.cylinder("Ferro", (bx, by, top + z), 0.165 + z * 0.06, 0.03, segments=10)
    for k, (dx, dy) in enumerate(((-0.05, -0.03), (0.0, 0.05), (0.06, -0.02))):
        st.box("MadeiraEscura", (bx + dx, by + dy, top + 0.4), (0.035, 0.035, 0.22),
               rot=(math.radians(dy * 120), math.radians(dx * 120), 0), bevel=0.006)
        st.box("Ferro", (bx + dx * 1.3, by + dy * 1.3, top + 0.55), (0.03, 0.012, 0.12),
               rot=(math.radians(dy * 120), math.radians(dx * 120), 0))
    return st.build()


# ---------- mesa de corte ----------
def mesa_de_corte():
    st = Station("MesaCorte")
    length, depth = 2.6, 1.05
    top = trestle_bench(st, length, depth, 0.95)
    # Disco da serra em pé, no plano da largura, com os dentes para fora.
    blade_x, blade_z, radius, teeth = 0.25, top + 0.12, 0.48, 22
    outline = []
    for k in range(teeth):
        a0 = 2 * math.pi * k / teeth
        a1 = 2 * math.pi * (k + 0.72) / teeth
        outline.append((math.cos(a0) * (radius - 0.06), math.sin(a0) * (radius - 0.06)))
        outline.append((math.cos(a1) * radius, math.sin(a1) * radius))
    place = Matrix.Translation((blade_x, 0, blade_z)) @ Matrix.Rotation(math.pi / 2, 4, 'Z')
    st.prism("Ferro", outline, 0.02, place)
    st.cylinder("MadeiraEscura", (blade_x, 0, blade_z), 0.08, 0.08, rot=(0, math.pi / 2, 0))
    # Fenda no tampo por onde o disco passa (escura) e guias dos dois lados.
    st.box("Fundo", (blade_x, 0, top + 0.002), (0.05, depth * 0.78, 0.01))
    for y in (-0.36, 0.36):
        st.box("MadeiraEscura", (blade_x, y, top + 0.09), (0.12, 0.1, 0.18), bevel=0.015)
    # Eixo ao longo do comprimento até a manivela na ponta direita, num mancal em pé.
    axle_end = length * 0.5 + 0.2
    st.cylinder("Ferro", ((blade_x + axle_end) * 0.5, 0, blade_z), 0.035, axle_end - blade_x,
                rot=(0, math.pi / 2, 0), segments=8)
    post_x = length * 0.5 - 0.12
    st.box("Madeira", (post_x, 0, (top + blade_z) * 0.5 + 0.05), (0.14, 0.16, blade_z - top + 0.2),
           bevel=0.02)
    st.box("Ferro", (post_x, 0, blade_z), (0.17, 0.2, 0.1), bevel=0.01)
    # Volante da manivela: aro de segmentos, raios, cubo e pegador.
    wheel_x, wheel_r = axle_end, 0.3
    segments = 14
    for k in range(segments):
        a = 2 * math.pi * (k + 0.5) / segments
        st.box("Ferro", (wheel_x, math.cos(a) * wheel_r, blade_z + math.sin(a) * wheel_r),
               (0.05, 2 * math.pi * wheel_r / segments + 0.01, 0.05), rot=(a + math.pi / 2, 0, 0))
    for k in range(4):
        a = math.pi * k / 4
        st.box("Ferro", (wheel_x, 0, blade_z), (0.03, wheel_r * 2, 0.03), rot=(a, 0, 0))
    st.cylinder("Ferro", (wheel_x, 0, blade_z), 0.07, 0.1, rot=(0, math.pi / 2, 0), segments=8)
    st.cylinder("MadeiraEscura", (wheel_x + 0.1, 0, blade_z + wheel_r), 0.03, 0.18,
                rot=(0, math.pi / 2, 0), segments=6)
    # Tábua sendo serrada, na metade esquerda.
    st.box("MadeiraClara", (-0.5, 0.05, top + 0.04), (1.2, 0.42, 0.08), bevel=0.01)
    # Pilha de tábuas encostada na ponta direita, no chão.
    for k in range(4):
        st.box("MadeiraClara", (length * 0.5 + 0.12 + k * 0.03, 0.4 - k * 0.02, 0.05 + k * 0.09),
               (0.7, 0.24, 0.08), rot=(0, 0, math.radians(85 + rnd.uniform(-6, 6))), bevel=0.01)
    st.box("MadeiraClara", (length * 0.5 + 0.32, 0.25, 0.4), (0.07, 0.22, 0.8),
           rot=(0, math.radians(-22), math.radians(8)), bevel=0.01)
    return st.build()


# ---------- fornalha ----------
def fornalha():
    st = Station("Fornalha")
    course = 0.27
    body_top = 2.16                          # o corpo afina até a largura da chaminé
    mouth_half, mouth_top = 0.42, 0.78       # vão da boca e onde começa o arco
    arch_r = mouth_half
    mouth_side = mouth_half + 0.26           # meia largura do vão com as ombreiras
    mouth_high = mouth_top + arch_r + 0.24   # topo do arco

    def size_at(z):
        t = min(z / body_top, 1.0)
        return 1.95 - 0.95 * t, 1.7 - 0.75 * t   # largura, fundo

    # Corpo: fiadas de blocos em volta, cada uma recuada, com as juntas desencontradas. Atrás de
    # cada fiada, um núcleo escuro tapa as frestas.
    z = 0.0
    row = 0
    while z < body_top - 0.01:
        h = min(course, body_top - z)
        w, d = size_at(z + h * 0.5)
        st.box("Fundo", (0, 0, z + h * 0.5), (w - 0.3, d - 0.3, h))
        for side in range(4):
            along = w if side in (0, 2) else d
            step = along / max(2, round(along / 0.48))
            pieces = []
            s = -along * 0.5
            first = True
            while s < along * 0.5 - 0.06:
                piece = min(step * (0.5 if first and (row + side) % 2 else 1.0), along * 0.5 - s)
                pieces.append((s, s + piece))
                s += piece
                first = False
            if side == 0 and z < mouth_high:
                # A boca corta a fiada da frente: sobra o que fica fora do vão.
                cut = []
                for a, b in pieces:
                    cut += [(a, min(b, -mouth_side)), (max(a, mouth_side), b)]
                pieces = [(a, b) for a, b in cut if b - a > 0.1]
            for a, b in pieces:
                s, piece = (a + b) * 0.5, b - a - 0.025
                if side == 0:
                    center, size = (s, d * 0.5 - 0.11, z + h * 0.5), (piece, 0.24, h - 0.025)
                elif side == 2:
                    center, size = (s, -d * 0.5 + 0.11, z + h * 0.5), (piece, 0.24, h - 0.025)
                elif side == 1:
                    center, size = (w * 0.5 - 0.11, s, z + h * 0.5), (0.24, piece, h - 0.025)
                else:
                    center, size = (-w * 0.5 + 0.11, s, z + h * 0.5), (0.24, piece, h - 0.025)
                color = "PedraEscura" if rnd.random() < 0.22 else "Pedra"
                st.box(color, center, size, bevel=0.035, jitter=0.04)
        z += h
        row += 1
    front_y = lambda zz: size_at(zz)[1] * 0.5 - 0.11
    # Ombreiras da boca e o arco de aduelas.
    for sx in (-1, 1):
        for k in range(3):
            zz = 0.13 + k * 0.26
            st.box("Pedra", (sx * (mouth_half + 0.13), front_y(zz) + 0.02, zz),
                   (0.26, 0.28, 0.24), bevel=0.035, jitter=0.03)
    stones = 7
    for k in range(stones):
        a = math.pi * (k + 0.5) / stones
        rr = arch_r + 0.13
        x, zz = math.cos(a) * rr, mouth_top + math.sin(a) * rr
        st.box("PedraEscura" if k == stones // 2 else "Pedra", (x, front_y(zz) + 0.03, zz),
               (0.25, 0.3, 0.2), rot=(0, -(a - math.pi / 2), 0), bevel=0.03, jitter=0.03)
    # Pedras que fecham os cantos entre o arco e o recorte reto das fiadas.
    for sx in (-1, 1):
        zz = mouth_high - 0.14
        st.box("Pedra", (sx * (mouth_side - 0.14), front_y(zz) + 0.01, zz), (0.27, 0.26, 0.26),
               bevel=0.035, jitter=0.04)
    # Interior da boca: fundo escuro, cama de carvão, fogo e chamas.
    mouth_y = front_y(0.4)
    st.box("Fundo", (0, mouth_y - 0.25, 0.55), (mouth_half * 2 + 0.02, 0.5, 1.1))
    for k in range(9):
        st.box("Carvao", (rnd.uniform(-0.3, 0.3), mouth_y - rnd.uniform(0.05, 0.4), 0.1),
               (0.13, 0.12, 0.1), rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)),
               jitter=0.25)
    for k, (x, h, r) in enumerate(((-0.2, 0.42, 0.13), (0.0, 0.62, 0.17), (0.2, 0.46, 0.13),
                                   (-0.08, 0.34, 0.1), (0.12, 0.3, 0.1))):
        y = mouth_y - 0.2 + (k % 2) * 0.08
        st.cone("Fogo", (x, y, 0.12), r, h, lean=(rnd.uniform(-0.05, 0.05), 0.03))
        st.cone("Chama", (x, y + 0.04, 0.12), r * 0.55, h * 0.62, lean=(0, 0.02))
    # Grade de ferro na frente do fogo.
    grate_y = mouth_y + 0.08
    st.box("Ferro", (0, grate_y, 0.42), (mouth_half * 2 - 0.04, 0.04, 0.04))
    st.box("Ferro", (0, grate_y, 0.12), (mouth_half * 2 - 0.04, 0.04, 0.04))
    for k in range(6):
        x = -mouth_half + 0.1 + k * (mouth_half * 2 - 0.2) / 5
        st.box("Ferro", (x, grate_y, 0.28), (0.035, 0.035, 0.36))
    # Viga de madeira sobre o arco, com chapas de ferro nas pontas.
    beam_z = 1.36
    beam_y = front_y(beam_z) + 0.2
    st.box("Madeira", (0, beam_y, beam_z), (1.5, 0.18, 0.2), bevel=0.025)
    for sx in (-1, 1):
        st.box("Ferro", (sx * 0.66, beam_y + 0.005, beam_z), (0.14, 0.2, 0.23), bevel=0.01)
        st.box("Ferro", (sx * 0.66, beam_y + 0.1, beam_z), (0.06, 0.02, 0.06))
    # Chaminé: fiadas mais estreitas, oca em cima.
    chim = 0.82
    zz = body_top
    k = 0
    while zz < 3.55:
        h = course - 0.02
        for side in range(4):
            if side % 2 == 0:
                y = (chim * 0.5 - 0.1) * (1 if side == 0 else -1)
                st.box("PedraEscura" if rnd.random() < 0.2 else "Pedra", (0, y, zz + h * 0.5),
                       (chim + (0.0 if k % 2 else -0.2), 0.2, h - 0.025), bevel=0.035, jitter=0.04)
            else:
                x = (chim * 0.5 - 0.1) * (1 if side == 1 else -1)
                st.box("Pedra", (x, 0, zz + h * 0.5),
                       (0.2, chim - (0.2 if k % 2 else 0.0), h - 0.025), bevel=0.035, jitter=0.04)
        zz += h
        k += 1
    st.box("Fundo", (0, 0, zz - 0.3), (chim - 0.38, chim - 0.38, 0.5))
    # Degraus na frente da boca.
    st.box("Pedra", (0, front_y(0.1) + 0.42, 0.07), (1.15, 0.46, 0.14), bevel=0.03, jitter=0.03)
    st.box("Pedra", (0, front_y(0.1) + 0.24, 0.19), (0.95, 0.3, 0.12), bevel=0.03, jitter=0.03)
    # Barril de carvão à esquerda.
    bx, by = -1.25, 0.55
    st.cylinder("Madeira", (bx, by, 0.3), 0.3, 0.6, segments=12, radius2=0.3)
    st.cylinder("Madeira", (bx, by, 0.3), 0.33, 0.3, segments=12)
    for z in (0.1, 0.5):
        st.cylinder("Ferro", (bx, by, z), 0.325, 0.05, segments=12)
    for k in range(10):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0, 0.2)
        st.box("Carvao", (bx + math.cos(a) * r, by + math.sin(a) * r, 0.62 + rnd.uniform(0, 0.06)),
               (0.13, 0.12, 0.1), rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)),
               jitter=0.25)
    # Tenaz encostada na parede, à esquerda da boca.
    for dx in (-0.03, 0.03):
        st.box("Ferro", (-0.78 + dx, front_y(0.5) + 0.2, 0.48), (0.035, 0.035, 0.92),
               rot=(math.radians(-12), math.radians(dx * 120), 0))
    st.box("Ferro", (-0.78, front_y(0.5) + 0.18, 0.58), (0.12, 0.04, 0.04),
           rot=(math.radians(-12), 0, 0))
    # Monte de carvão no chão, à direita.
    for k in range(16):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0, 0.32)
        st.box("Carvao", (1.15 + math.cos(a) * r, 0.6 + math.sin(a) * r * 0.8,
                          0.05 + (0.32 - r) * 0.45 + rnd.uniform(0, 0.03)),
               (0.15, 0.13, 0.11), rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)),
               jitter=0.25)
    return st.build()


for name, make in (("bancada_geral", bancada_geral), ("mesa_de_corte", mesa_de_corte),
                   ("fornalha", fornalha)):
    clear_scene()
    finish(name, make())
