## Esqueleto do quero-quero: ossos do corpo, pescoço, cabeça, bico, crista, cauda, pernas com
## IK, dedos e asas (úmero, antebraço, mão e um osso por pena, das três camadas da tabela de
## quero_quero_asa.py). Cada pena é rígida no seu osso e o corpo mistura os ossos vizinhos.
## A pose de descanso é a do modelo: asas erguidas e bico aberto.
import bpy, math, os, sys
from mathutils import Vector, Matrix
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from quero_quero_asa import (SHOULDER, ELBOW_X, WRIST_X, HAND_X, FEATHERS, wing_xf, feather_bone)

NECK_REACH = 0.1        # até onde, a partir da linha do pescoço, a pele segue o pescoço
NECK_BLEND = (0.06, 0.06, 0.06, 0.1, 0.025)   # janelas: corpo antes/depois, meio, cabeça antes/depois
SHOULDER_REACH = 0.14   # até onde a pele do ombro e do peito segue a asa

LEG = {  # pontos da perna do lado +X (o outro é espelhado)
    "quadril": Vector((0.044, -0.03, 0.44)),
    "joelho": Vector((0.058, -0.065, 0.235)),   # tornozelo, dobra para trás
    "pe": Vector((0.063, -0.01, 0.018)),
}

def side_name(sx):
    return ".R" if sx > 0 else ".L"   # o pássaro olha para +Y: +X é a direita dele

def islands(me):
    """Ilhas de vértices conectados, na ordem em que foram criadas."""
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

def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length, t

def build():
    sc = bpy.context.scene
    for o in list(bpy.data.objects):
        if o.type == 'ARMATURE':
            bpy.data.objects.remove(o, do_unlink=True)
    arm_data = bpy.data.armatures.new("QueroQuero_Esqueleto")
    rig = bpy.data.objects.new("QueroQuero", arm_data)
    sc.collection.objects.link(rig)
    rig.show_in_front = True
    bpy.context.view_layer.objects.active = rig
    for o in bpy.context.view_layer.objects:
        o.select_set(o == rig)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm_data.edit_bones

    def bone(name, head, tail, parent=None, deform=True, roll_z=None, connect=False):
        b = eb.new(name)
        b.head, b.tail = Vector(head), Vector(tail)
        if roll_z is not None:
            b.align_roll(Vector(roll_z))
        else:
            b.roll = 0.0
        if parent:
            b.parent = eb[parent]
            b.use_connect = connect
        b.use_deform = deform
        return b

    bone("raiz", (0, 0, 0), (0, 0.15, 0), roll_z=(0, 0, 1))
    bone("corpo", (0, -0.03, 0.52), (0, 0.15, 0.67), "raiz")
    bone("pescoco1", (0, 0.15, 0.67), (0, 0.18, 0.765), "corpo", connect=True)
    bone("pescoco2", (0, 0.18, 0.765), (0, 0.205, 0.86), "pescoco1", connect=True)
    bone("cabeca", (0, 0.205, 0.86), (0, 0.235, 1.0), "pescoco2", connect=True)
    lower = Vector((0, math.cos(math.radians(-30)), math.sin(math.radians(-30))))
    beak_base = Vector((0, 0.296, 0.94))
    bone("bico", beak_base, beak_base + lower * 0.13, "cabeca")
    bone("crista1", (0, 0.215, 1.015), (0, 0.145, 1.07), "cabeca")
    bone("crista2", (0, 0.145, 1.07), (0, 0.0, 1.11), "crista1", connect=True)
    bone("cauda", (0, -0.2, 0.47), (0, -0.4, 0.44), "corpo")

    for sx in (1, -1):
        s = side_name(sx)
        q, j, p = (Vector((LEG[k].x * sx, LEG[k].y, LEG[k].z)) for k in ("quadril", "joelho", "pe"))
        bone("coxa" + s, q, j, "corpo")
        bone("tarso" + s, j, p, "coxa" + s, connect=True)
        foot = p.copy()
        bone("dedos" + s, foot, foot + Vector((0, 0.045, 0)), "tarso" + s, roll_z=(0, 0, 1))
        bone("dedos_ponta" + s, foot + Vector((0, 0.045, 0)), foot + Vector((0, 0.09, 0)),
             "dedos" + s, roll_z=(0, 0, 1), connect=True)
        bone("halux" + s, foot, foot + Vector((0.009 * sx, -0.03, 0.0)), "tarso" + s, roll_z=(0, 0, 1))
        # controles (não deformam): alvo do pé e polo que mantém a dobra para trás
        bone("alvo_pe" + s, foot, foot + Vector((0, 0.09, 0)), "raiz", deform=False, roll_z=(0, 0, 1))
        bone("polo" + s, Vector((0.06 * sx, -0.5, 0.24)), Vector((0.06 * sx, -0.55, 0.24)), "raiz",
             deform=False)

        xf = wing_xf(sx < 0)
        normal = (xf.to_3x3() @ Vector((0, 0, 1))).normalized()
        P = lambda x, y=0.0: xf @ Vector((x, y, 0))
        bone("umero" + s, P(0), P(ELBOW_X), "corpo", roll_z=normal)
        bone("antebraco" + s, P(ELBOW_X), P(WRIST_X), "umero" + s, roll_z=normal, connect=True)
        bone("mao" + s, P(WRIST_X), P(HAND_X), "antebraco" + s, roll_z=normal, connect=True)
        # ombro: pele do ombro e do peito, segue parte do giro do úmero (SHOULDER_FOLLOW)
        bone("ombro" + s, P(0), P(ELBOW_X), "corpo", roll_z=normal)
        for f in FEATHERS:
            a, b = feather_bone(f)
            bone(f["name"] + s, xf @ a, xf @ b, f["segment"] + s, roll_z=normal)

    bpy.ops.object.mode_set(mode='POSE')
    for sx in (1, -1):
        s = side_name(sx)
        ik = rig.pose.bones["tarso" + s].constraints.new('IK')
        ik.target, ik.subtarget = rig, "alvo_pe" + s
        ik.pole_target, ik.pole_subtarget = rig, "polo" + s
        ik.pole_angle = 0.0
        ik.chain_count = 2
        cr = rig.pose.bones["dedos" + s].constraints.new('COPY_ROTATION')
        cr.target, cr.subtarget = rig, "alvo_pe" + s
    bpy.ops.object.mode_set(mode='OBJECT')
    # ângulo do polo que deixa a perna exatamente como no modelo
    for sx in (1, -1):
        s = side_name(sx)
        ik = rig.pose.bones["tarso" + s].constraints[0]
        rest_knee = rig.data.bones["tarso" + s].head_local.copy()
        best = None
        for step in [a * 0.25 for a in range(-720, 720)]:
            ik.pole_angle = math.radians(step)
            bpy.context.view_layer.update()
            err = (rig.pose.bones["tarso" + s].head - rest_knee).length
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
        """`table`: lista por vértice de {osso: peso}."""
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

    def soft(p, names, power=6.0, eps=0.012):
        ws = {}
        for n in names:
            d, _ = seg_dist(p, head(n), tail(n))
            ws[n] = 1.0 / (d + eps) ** power
        return ws

    # corpo: mistura suave entre os ossos do tronco, pescoço, cabeça e cauda
    body = bpy.data.objects["QueroQuero_Corpo"]
    trunk = ("corpo", "pescoco1", "pescoco2", "cabeca", "cauda")
    table = []
    # pescoço: peso ao longo do comprimento, com transições largas entre corpo, pescoço e
    # cabeça, para a dobra se espalhar como num tubo em vez de vincar numa junta só
    chain = [head("pescoco1"), head("pescoco2"), head("cabeca")]
    lens = [(b - a).length for a, b in zip(chain, chain[1:])]
    joints = [0.0, lens[0], lens[0] + lens[1]]

    def along_neck(p):
        """Posição ao longo da linha do pescoço (prolongada nas pontas) e distância até ela."""
        best = None
        for i, (a, b) in enumerate(zip(chain, chain[1:])):
            ab = b - a
            t = (p - a).dot(ab) / ab.length_squared
            if i > 0:
                t = max(t, 0.0)
            if i < len(lens) - 1:
                t = min(t, 1.0)
            d = (p - (a + ab * t)).length
            if best is None or d < best[1]:
                best = (joints[i] + t * lens[i], d)
        return best

    def blend(s, a, b):
        k = max(0.0, min(1.0, (s - a) / (b - a)))
        return k * k * (3 - 2 * k)

    for v in body.data.vertices:
        p = v.co
        s, d = along_neck(p)
        if s > joints[2] + NECK_BLEND[4]:   # a cabeça inteira, rígida
            table.append({"cabeca": 1.0})
            continue
        c = blend(s, joints[0] - NECK_BLEND[0], joints[0] + NECK_BLEND[1])     # corpo -> pescoço 1
        n2 = blend(s, joints[1] - NECK_BLEND[2], joints[1] + NECK_BLEND[2])    # pescoço 1 -> 2
        h = blend(s, joints[2] - NECK_BLEND[3], joints[2] + NECK_BLEND[4])     # pescoço 2 -> cabeça
        chain_ws = {"corpo": 1 - c, "pescoco1": c * (1 - n2), "pescoco2": c * n2 * (1 - h), "cabeca": c * n2 * h}
        ws = soft(p, ("corpo", "cauda"))
        tot = sum(ws.values())
        # perto da linha do pescoço vale a corrente; longe, o tronco; no meio, uma mistura suave
        near = 1 - blend(d, NECK_REACH - 0.03, NECK_REACH + 0.03)
        ws = {n: w / tot * (1 - near) for n, w in ws.items()}
        for n, w in chain_ws.items():
            ws[n] = ws.get(n, 0.0) + w * near
        # peito e ombro acompanham um pouco a asa: o músculo do voo puxa a pele junto
        for sx in (1, -1):
            if p.x * sx < -0.01:
                continue
            d = (p - Vector((SHOULDER.x * sx, SHOULDER.y, SHOULDER.z))).length
            k = max(0.0, min(1.0, (d - 0.055) / (SHOULDER_REACH - 0.055)))
            w = 0.3 * (1 - k * k * (3 - 2 * k))
            if w > 0:
                tot = sum(ws.values())
                ws = {n: v / tot * (1 - w) for n, v in ws.items()}
                ws["ombro" + side_name(sx)] = w
        table.append(ws)
    assign(body, table)

    for name in ("QueroQuero_Olhos",):
        ob = bpy.data.objects[name]
        assign(ob, [{"cabeca": 1.0} for _ in ob.data.vertices])

    beak = bpy.data.objects["QueroQuero_Bico"]
    isl = islands(beak.data)
    table = [None] * len(beak.data.vertices)
    for i, group in enumerate(isl):
        for vi in group:
            table[vi] = {"cabeca" if i == 0 else "bico": 1.0}
    assign(beak, table)

    crest = bpy.data.objects["QueroQuero_Crista"]
    table = []
    for v in crest.data.vertices:
        table.append(soft(v.co, ("crista1", "crista2"), power=4, eps=0.02))
    assign(crest, table)

    legs = bpy.data.objects["QueroQuero_Pernas"]
    isl = islands(legs.data)
    table = [None] * len(legs.data.vertices)
    for i, group in enumerate(isl):
        s = side_name(1 if i < 5 else -1)
        part = i % 5
        for vi in group:
            p = legs.data.vertices[vi].co
            if part == 0:   # perna: coxa acima do tornozelo, tarso abaixo, mistura curta na junta
                t = max(0.0, min(1.0, (p.z - 0.205) / 0.06))
                table[vi] = {"coxa" + s: t, "tarso" + s: 1 - t}
                if p.z > 0.43:
                    table[vi] = {"coxa" + s: 0.6, "corpo": 0.4}
            elif part == 4:
                table[vi] = {"halux" + s: 1.0}
            else:          # dedos da frente: base e ponta
                foot = head("dedos" + s)
                along = (p - foot).length
                t = max(0.0, min(1.0, (along - 0.035) / 0.02))
                table[vi] = {"dedos" + s: 1 - t, "dedos_ponta" + s: t}
                if along < 0.012:
                    table[vi] = {"dedos" + s: 0.5, "tarso" + s: 0.5}
    assign(legs, table)

    # asas: as ilhas vêm na ordem da tabela, primeiro a asa direita e depois a esquerda
    wings = bpy.data.objects["QueroQuero_Asas"]
    isl = islands(wings.data)
    n = len(FEATHERS)
    assert len(isl) == 2 * n, (len(isl), n)
    table = [None] * len(wings.data.vertices)
    for i, group in enumerate(isl):
        bone_name = FEATHERS[i % n]["name"] + side_name(1 if i < n else -1)
        for vi in group:
            table[vi] = {bone_name: 1.0}
    assign(wings, table)
