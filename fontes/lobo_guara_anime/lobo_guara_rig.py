## Esqueleto do lobo-guará: coluna em duas metades (pelve para trás e peito para a frente, a
## partir do meio do tronco), pescoço, cabeça, mandíbula, orelhas, cauda e quatro pernas de
## canídeo com três segmentos cada. Os dois de cima de cada perna usam IK (o cotovelo dobra
## para trás e o joelho para a frente); a mão e o metatarso seguem um controle de rotação, e a
## pata dobra sozinha. Os pesos saem da mesma geometria do lobo_guara_anime.py.
## A pose de descanso é a do modelo: em pé, cabeça erguida e boca aberta.
import bpy, math
from mathutils import Vector

# pontos do lado direito (+X); o esquerdo é espelhado, mas cada perna usa as próprias juntas
# do modelo, porque as patas não estão alinhadas na pose de descanso
LEGS = {   # nome: (ombro/quadril, cotovelo/joelho, punho/tornozelo, pata)
    "frente.R": ((0.08, 0.17, 0.74), (0.082, 0.135, 0.5), (0.082, 0.19, 0.12), (0.082, 0.225, 0.035)),
    "frente.L": ((-0.08, 0.17, 0.74), (-0.082, 0.13, 0.5), (-0.082, 0.12, 0.12), (-0.082, 0.155, 0.035)),
    "tras.R": ((0.08, -0.33, 0.74), (0.088, -0.3, 0.48), (0.088, -0.315, 0.12), (0.088, -0.29, 0.035)),
    "tras.L": ((-0.08, -0.33, 0.74), (-0.088, -0.3, 0.48), (-0.088, -0.33, 0.12), (-0.088, -0.305, 0.035)),
}
# nomes dos ossos de cada perna: (cima, meio, baixo, pata)
LEG_BONES = {"frente": ("braco", "antebraco", "mao", "pata"), "tras": ("coxa", "canela", "metatarso", "pata_tras")}
TOE = Vector((0, 0.05, -0.02))   # da junta da pata até a ponta dos dedos
JOINT_BLEND = (0.08, 0.05)        # transição do cotovelo/joelho: abaixo e acima da junta, em m

CENTER = Vector((0, -0.08, 0.8))  # meio do tronco: o osso corpo
# Coluna ao longo da linha do dorso, em quatro ossos: a dobra se divide entre três juntas e gira
# em volta das costas, não do meio do tronco. Assim o dorso faz uma curva lisa em vez de um
# pico (ao juntar) ou um vale (ao esticar).
SPINE = [Vector(p) for p in ((0, -0.36, 0.84), (0, -0.22, 0.85), (0, -0.08, 0.86), (0, 0.06, 0.86),
                             (0, 0.2, 0.85))]
HIP, CHEST = SPINE[0], SPINE[4]
# ossos da coluna (de trás para a frente) e o meio de cada um em Y, para os pesos
SPINE_BONES = ("pelve", "lombo", "dorso", "peito")
SPINE_Y = (-0.32, -0.16, 0.0, 0.14)
NECK_TOP = Vector((0, 0.39, 1.07))
JAW_HINGE = Vector((0, 0.48, 1.09))
JAW_ANGLE = 26
EARS = {".R": Vector((0.064, 0.42, 1.195)), ".L": Vector((-0.064, 0.42, 1.195))}
TAIL = [Vector(p) for p in ((0, -0.42, 0.85), (0, -0.58, 0.78), (0, -0.67, 0.62), (0, -0.7, 0.42))]

def leg_side(name):
    return name.split(".")[0], "." + name.split(".")[1]

def bone_names(leg):
    part, s = leg_side(leg)
    return [b + s for b in LEG_BONES[part]]

def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length, t

def islands(me):
    parent = list(range(len(me.vertices)))
    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]; a = parent[a]
        return a
    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            parent[max(a, b)] = min(a, b)
    groups = {}
    for v in me.vertices:
        groups.setdefault(find(v.index), []).append(v.index)
    return [groups[k] for k in sorted(groups)]

def smoothstep(a, b, x):
    k = max(0.0, min(1.0, (x - a) / (b - a)))
    return k * k * (3 - 2 * k)

def build():
    sc = bpy.context.scene
    for o in list(bpy.data.objects):
        if o.type == 'ARMATURE':
            bpy.data.objects.remove(o, do_unlink=True)
    data = bpy.data.armatures.new("LoboGuara_Esqueleto")
    rig = bpy.data.objects.new("LoboGuara", data)
    sc.collection.objects.link(rig)
    rig.show_in_front = True
    bpy.context.view_layer.objects.active = rig
    for o in bpy.context.view_layer.objects:
        o.select_set(o == rig)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = data.edit_bones

    def bone(name, head, tail, parent=None, deform=True, roll_z=(0, 0, 1), connect=False):
        b = eb.new(name)
        b.head, b.tail = Vector(head), Vector(tail)
        b.align_roll(Vector(roll_z))
        if parent:
            b.parent = eb[parent]
            b.use_connect = connect
        b.use_deform = deform
        return b

    bone("raiz", (0, 0, 0), (0, 0.15, 0))
    bone("corpo", CENTER, CENTER + Vector((0, 0.08, 0)), "raiz")
    bone("lombo", SPINE[2], SPINE[1], "corpo")
    bone("pelve", SPINE[1], SPINE[0], "lombo", connect=True)
    bone("dorso", SPINE[2], SPINE[3], "corpo")
    bone("peito", SPINE[3], SPINE[4], "dorso", connect=True)
    bone("pescoco", CHEST + Vector((0, 0.05, 0.03)), NECK_TOP, "peito")
    bone("cabeca", NECK_TOP, NECK_TOP + Vector((0, 0.25, 0.05)), "pescoco", connect=True)
    jaw_dir = Vector((0, math.cos(math.radians(JAW_ANGLE + 4)), -math.sin(math.radians(JAW_ANGLE + 4))))
    bone("mandibula", JAW_HINGE, JAW_HINGE + jaw_dir * 0.2, "cabeca")
    for s, base in EARS.items():
        bone("orelha" + s, base, base + Vector((0.09 * (1 if s == ".R" else -1), -0.03, 0.24)), "cabeca",
             roll_z=(0, 1, 0))
    for i in range(3):
        bone(f"cauda{i + 1}", TAIL[i], TAIL[i + 1], "pelve" if i == 0 else f"cauda{i}", connect=i > 0,
             roll_z=(1, 0, 0))

    for leg, (top, mid, low, paw) in LEGS.items():
        part, s = leg_side(leg)
        up, middle, lower, foot = bone_names(leg)
        parent = "peito" if part == "frente" else "pelve"
        bone(up, top, mid, parent, roll_z=(1, 0, 0))
        bone(middle, mid, low, up, connect=True, roll_z=(1, 0, 0))
        bone(lower, low, paw, middle, connect=True, roll_z=(1, 0, 0))
        bone(foot, paw, Vector(paw) + TOE, lower, connect=True, roll_z=(0, 0, 1))
        # controles: alvo da junta de baixo (IK), rotação do segmento de baixo, e o polo, que
        # segue o corpo: atrás do cotovelo na frente, na frente do joelho atrás
        bone("alvo_" + leg, low, Vector(low) + Vector((0, 0, -0.06)), "raiz", deform=False, roll_z=(1, 0, 0))
        bone("giro_" + leg, low, paw, "raiz", deform=False, roll_z=(1, 0, 0))
        pole_y = -0.35 if part == "frente" else 0.35
        pole = Vector(mid) + Vector((0, pole_y, 0))
        bone("polo_" + leg, pole, pole + Vector((0, 0, 0.05)), "corpo", deform=False)

    bpy.ops.object.mode_set(mode='POSE')
    for leg in LEGS:
        up, middle, lower, foot = bone_names(leg)
        ik = rig.pose.bones[middle].constraints.new('IK')
        ik.target, ik.subtarget = rig, "alvo_" + leg
        ik.pole_target, ik.pole_subtarget = rig, "polo_" + leg
        ik.chain_count = 2
        cr = rig.pose.bones[lower].constraints.new('COPY_ROTATION')
        cr.target, cr.subtarget = rig, "giro_" + leg
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    bpy.ops.object.mode_set(mode='OBJECT')
    # ângulo do polo que deixa cada perna exatamente como no modelo
    for leg, joints in LEGS.items():
        up, middle, lower, foot = bone_names(leg)
        ik = rig.pose.bones[middle].constraints[0]
        rest = Vector(joints[1])
        best = None
        for step in [a * 0.5 for a in range(-360, 360)]:
            ik.pole_angle = math.radians(step)
            bpy.context.view_layer.update()
            err = (rig.pose.bones[middle].head - rest).length
            if best is None or err < best[0]:
                best = (err, step)
        ik.pole_angle = math.radians(best[1])
    bpy.context.view_layer.update()
    return rig

def weights(rig):
    bones = rig.data.bones
    def head(n): return bones[n].head_local
    def tail(n): return bones[n].tail_local

    def assign(ob, table):
        ob.vertex_groups.clear()
        groups = {}
        for vi, ws in enumerate(table):
            ws = dict(sorted(ws.items(), key=lambda kv: -kv[1])[:4])   # a Godot usa até 4 ossos
            tot = sum(ws.values())
            for name, w in ws.items():
                if w / tot < 1e-3:
                    continue
                g = groups.get(name) or ob.vertex_groups.new(name=name)
                groups[name] = g
                g.add([vi], w / tot, 'REPLACE')
        ob.parent = rig
        ob.matrix_parent_inverse = rig.matrix_world.inverted()
        mod = ob.modifiers.get("Esqueleto") or ob.modifiers.new("Esqueleto", 'ARMATURE')
        mod.object = rig

    def spine_weights(p):
        """Tronco, pescoço e cabeça: peso pela posição ao longo da coluna, com transições
        largas, para o corpo dobrar como um tubo."""
        y = p.y
        neck = smoothstep(0.14, 0.3, y) * smoothstep(0.78, 0.92, p.z)
        headw = smoothstep(0.33, 0.42, y) * smoothstep(0.97, 1.05, p.z)
        # interpolação linear entre os meios dos ossos da coluna: a pele dobra por igual
        ws = {}
        if y <= SPINE_Y[0]:
            ws[SPINE_BONES[0]] = 1.0
        elif y >= SPINE_Y[-1]:
            ws[SPINE_BONES[-1]] = 1.0
        else:
            for i in range(len(SPINE_Y) - 1):
                if SPINE_Y[i] <= y <= SPINE_Y[i + 1]:
                    k = (y - SPINE_Y[i]) / (SPINE_Y[i + 1] - SPINE_Y[i])
                    ws = {SPINE_BONES[i]: 1 - k, SPINE_BONES[i + 1]: k}
        ws = {n: w * (1 - neck) for n, w in ws.items()}
        ws["pescoco"] = neck * (1 - headw)
        ws["cabeca"] = neck * headw + (1 - neck) * headw
        return ws

    # corpo: coluna, mais a musculatura de cima das pernas, que segue o osso de cima de cada perna
    body = bpy.data.objects["LoboGuara_Corpo"]
    table = []
    for v in body.data.vertices:
        p = v.co
        ws = spine_weights(p)
        if p.y < -0.48 and p.z > 0.75:      # raiz da cauda
            k = smoothstep(-0.48, -0.56, p.y)
            ws = {n: w * (1 - k) for n, w in ws.items()}
            ws["cauda1"] = ws.get("cauda1", 0) + k
        for leg, joints in LEGS.items():
            part, s = leg_side(leg)
            sx = 1 if s == ".R" else -1
            if p.x * sx < 0.015:
                continue
            up, middle, lower, foot = bone_names(leg)
            d, t = seg_dist(p, head(up), tail(up))
            # perto do osso e abaixo do tronco a pele segue a perna; no alto, o tronco
            near = 1 - smoothstep(0.06, 0.12, d)
            low = 1 - smoothstep(0.6, 0.74, p.z)
            w = near * max(low, 0.25 * near) * (0.35 + 0.65 * t)
            if p.z < joints[1][2] + 0.1:       # o cotovelo/joelho inteiro segue a perna
                w = max(w, near)
            if w > 0:
                # na junta do cotovelo/joelho a pele se divide como o tubo da perna, pela altura,
                # para os dois dobrarem juntos sem abrir uma fresta
                a = smoothstep(joints[1][2] - JOINT_BLEND[0], joints[1][2] + JOINT_BLEND[1], p.z)
                tot = sum(ws.values())
                ws = {n: x / tot * (1 - w) for n, x in ws.items()}
                ws[up] = ws.get(up, 0) + w * a
                ws[middle] = ws.get(middle, 0) + w * (1 - a)
        table.append(ws)
    assign(body, table)

    eyes = bpy.data.objects["LoboGuara_Olhos"]
    assign(eyes, [{"cabeca": 1.0} for _ in eyes.data.vertices])

    # boca: ilhas na ordem do modelo: mandíbula, céu da boca, fundo do céu, língua e os caninos
    # (de cima e de baixo, um lado e depois o outro); a mandíbula leva a língua e os de baixo
    mouth = bpy.data.objects["LoboGuara_Boca"]
    isl = islands(mouth.data)
    assert len(isl) == 8, len(isl)
    jaw_islands = {0, 3, 5, 7}
    table = [None] * len(mouth.data.vertices)
    for i, group in enumerate(isl):
        for vi in group:
            table[vi] = {"mandibula" if i in jaw_islands else "cabeca": 1.0}
    assign(mouth, table)

    ears = bpy.data.objects["LoboGuara_Orelhas"]
    table = []
    for v in ears.data.vertices:
        s = ".R" if v.co.x > 0 else ".L"
        k = smoothstep(1.2, 1.26, v.co.z)       # o pé fica preso na cabeça
        table.append({"orelha" + s: k, "cabeca": 1 - k})
    assign(ears, table)

    tail_ob = bpy.data.objects["LoboGuara_Cauda"]
    names = ("cauda1", "cauda2", "cauda3")
    table = []
    for v in tail_ob.data.vertices:
        ws = {}
        for n in names:
            d, _ = seg_dist(v.co, head(n), tail(n))
            ws[n] = 1.0 / (d + 0.03) ** 4
        table.append(ws)
    assign(tail_ob, table)

    # pernas: cada perna é um tubo mais a almofada da pata; o peso segue a altura ao longo da
    # perna, com transição curta nas juntas
    legs = bpy.data.objects["LoboGuara_Pernas"]
    isl = islands(legs.data)
    assert len(isl) == 8, len(isl)
    order = list(LEGS)
    table = [None] * len(legs.data.vertices)
    for i, group in enumerate(isl):
        leg = order[i // 2]
        top, mid, low, paw = (Vector(j) for j in LEGS[leg])
        up, middle, lower, foot = bone_names(leg)
        for vi in group:
            z = legs.data.vertices[vi].co.z
            if i % 2 == 1:                    # almofada da pata
                table[vi] = {foot: 1.0}
                continue
            a = smoothstep(mid.z - JOINT_BLEND[0], mid.z + JOINT_BLEND[1], z)   # acima do cotovelo: braço
            b = smoothstep(low.z - 0.03, low.z + 0.03, z)          # acima do punho: antebraço
            c = smoothstep(paw.z - 0.005, paw.z + 0.03, z)         # acima da pata: mão
            table[vi] = {up: a, middle: b * (1 - a), lower: c * (1 - b), foot: 1 - c}
    assign(legs, table)
