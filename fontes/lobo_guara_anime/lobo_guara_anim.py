## Pose paramétrica do lobo-guará e a gravação das animações. Cada animação é uma função do
## tempo que devolve os parâmetros da pose (tronco, coluna, pescoço, cabeça, boca, orelhas,
## cauda e as quatro patas); `apply` transforma isso em rotações dos ossos e `bake` grava um
## quadro por vez. As rotações são dadas em graus em volta dos eixos do mundo na pose de
## descanso: X = arfagem (+ levanta a frente), Y = rolagem, Z = guinada (+ vira para a esquerda).
import bpy, math, copy
from mathutils import Vector, Matrix, Quaternion, Euler
import lobo_guara_rig as R

FPS = 30

def clamp01(x):
    return max(0.0, min(1.0, x))

def smooth(x):
    x = clamp01(x)
    return x * x * (3 - 2 * x)

def lerp(a, b, t):
    return a + (b - a) * t

def ease(keys, t):
    """Interpola uma lista de (tempo, valor) por uma curva cúbica monótona (PCHIP): passa pelas
    chaves sem parar em cada uma e sem passar do valor entre elas. Só para nas pontas."""
    if t <= keys[0][0]:
        return keys[0][1]
    if t >= keys[-1][0]:
        return keys[-1][1]
    ts = [k[0] for k in keys]
    vs = [k[1] for k in keys]
    n = len(keys)
    slopes = [(vs[i + 1] - vs[i]) / (ts[i + 1] - ts[i]) for i in range(n - 1)]
    tang = [0.0] * n
    for i in range(1, n - 1):
        a_, b_ = slopes[i - 1], slopes[i]
        if a_ * b_ > 0:
            w1 = 2 * (ts[i + 1] - ts[i]) + (ts[i] - ts[i - 1])
            w2 = (ts[i + 1] - ts[i]) + 2 * (ts[i] - ts[i - 1])
            tang[i] = (w1 + w2) / (w1 / a_ + w2 / b_)
    for i in range(n - 1):
        if t <= ts[i + 1]:
            h = ts[i + 1] - ts[i]
            u = (t - ts[i]) / h
            h00 = 2 * u ** 3 - 3 * u ** 2 + 1
            h10 = u ** 3 - 2 * u ** 2 + u
            h01 = -2 * u ** 3 + 3 * u ** 2
            h11 = u ** 3 - u ** 2
            return h00 * vs[i] + h10 * h * tang[i] + h01 * vs[i + 1] + h11 * h * tang[i + 1]
    return vs[-1]

def loop_wave(p, keys):
    """Valor de uma curva em laço: chaves (fase de 0 a 1, valor), a primeira repetida no fim."""
    k = sorted(keys)
    ext = [(f - 1, v) for f, v in k[-2:]] + k + [(f + 1, v) for f, v in k[:2]]
    return ease(ext, p % 1.0)

REACH = 0.97            # fração do comprimento da perna que o alvo pode alcançar
PAW_REST = {leg: Vector(j[3]) for leg, j in R.LEGS.items()}
LOW_REST = {leg: Vector(j[2]) for leg, j in R.LEGS.items()}

def default_pose():
    return dict(
        pos=Vector((0, 0, 0)), pitch=0.0, roll=0.0, yaw=0.0,   # tronco inteiro, em volta do meio
        flex=0.0,             # coluna: + arqueia (pelve e peito descem nas pontas), - estica
        neck=0.0, head=0.0, head_yaw=0.0, head_roll=0.0,
        jaw=0.0,              # graus que a boca fecha a partir da boca aberta do modelo
        ears={".R": (0.0, 0.0), ".L": (0.0, 0.0)},   # (para trás, para fora), em graus
        tail=[0.0, 0.0, 0.0], tail_yaw=0.0,           # + abaixa a cauda; guinada da cauda toda
        legs={leg: dict(paw=PAW_REST[leg].copy(), tilt=0.0, toe=0.0) for leg in R.LEGS},
    )

def new():
    return copy.deepcopy(default_pose())

# ---------- ossos ----------
def _reset(rig):
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)

def _upd():
    bpy.context.view_layer.update()

def _rotw(rig, name, axis, deg):
    """Gira o osso em volta de um eixo do mundo (na pose de descanso)."""
    if not deg:
        return
    pb = rig.pose.bones[name]
    local = (pb.bone.matrix_local.to_3x3().inverted() @ Vector(axis)).normalized()
    pb.rotation_quaternion = Quaternion(local, math.radians(deg)) @ pb.rotation_quaternion

def _rot_body(P):
    return (Euler((0, 0, math.radians(P["yaw"]))).to_matrix()
            @ Euler((math.radians(P["pitch"]), math.radians(P["roll"]), 0)).to_matrix())

def body_point(P, p, part=None):
    """Ponto dado na pose de descanso, levado junto com o tronco (e com a metade da coluna da
    perna, quando `part` é "frente" ou "tras")."""
    p = Vector(p)
    if part:
        pivot = R.SPINE[2]
        sign = -1 if part == "frente" else 1
        p = pivot + Matrix.Rotation(math.radians(P["flex"] * sign), 3, 'X') @ (p - pivot)
    return R.CENTER + P["pos"] + _rot_body(P) @ (p - R.CENTER)

def apply(rig, P):
    _reset(rig)
    pb = rig.pose.bones
    pb["corpo"].location = pb["corpo"].bone.matrix_local.to_3x3().inverted() @ P["pos"]
    _rotw(rig, "corpo", (1, 0, 0), P["pitch"])
    _rotw(rig, "corpo", (0, 1, 0), P["roll"])
    _rotw(rig, "corpo", (0, 0, 1), P["yaw"])
    # a dobra se divide entre a junta do meio e as duas de cada lado
    _rotw(rig, "lombo", (1, 0, 0), P["flex"] * 0.5)
    _rotw(rig, "pelve", (1, 0, 0), P["flex"] * 0.5)
    _rotw(rig, "dorso", (1, 0, 0), -P["flex"] * 0.5)
    _rotw(rig, "peito", (1, 0, 0), -P["flex"] * 0.5)
    _rotw(rig, "pescoco", (1, 0, 0), P["neck"])
    _rotw(rig, "pescoco", (0, 0, 1), P["head_yaw"] * 0.45)
    _rotw(rig, "cabeca", (1, 0, 0), P["head"])
    _rotw(rig, "cabeca", (0, 0, 1), P["head_yaw"] * 0.55)
    _rotw(rig, "cabeca", (0, 1, 0), P["head_roll"])
    _rotw(rig, "mandibula", (1, 0, 0), P["jaw"])
    for s, (back, out) in P["ears"].items():
        sx = 1 if s == ".R" else -1
        _rotw(rig, "orelha" + s, (1, 0, 0), -back)
        _rotw(rig, "orelha" + s, (0, 1, 0), out * sx)
    for i, a in enumerate(P["tail"]):
        _rotw(rig, f"cauda{i + 1}", (1, 0, 0), a)
    _rotw(rig, "cauda1", (0, 0, 1), P["tail_yaw"])
    _upd()
    # pernas: o alvo do IK fica no punho/tornozelo, que é a pata menos o segmento de baixo
    # girado; o controle de giro leva esse segmento, e a pata compensa para ficar no chão
    for leg, L in P["legs"].items():
        up, middle, lower, foot = R.bone_names(leg)
        rot = Matrix.Rotation(math.radians(L["tilt"]), 3, 'X')
        seg = rot @ (PAW_REST[leg] - LOW_REST[leg])
        wrist = L["paw"] - seg
        # a perna nunca estica até ficar reta: com o alvo fora do alcance o IK escolhe o lado
        # do cotovelo/joelho ao acaso e a junta vira de um quadro para o outro
        top = pb[up].head
        reach = REACH * (pb[up].bone.length + pb[middle].bone.length)
        if (wrist - top).length > reach:
            wrist = top + (wrist - top).normalized() * reach
        alvo, giro = pb["alvo_" + leg], pb["giro_" + leg]
        alvo.matrix = Matrix.Translation(wrist) @ alvo.bone.matrix_local.to_3x3().to_4x4()
        giro.matrix = Matrix.Translation(wrist) @ (rot @ giro.bone.matrix_local.to_3x3()).to_4x4()
        _rotw(rig, foot, (1, 0, 0), L["toe"] - L["tilt"])
    _upd()

# ---------- gravação ----------
def bake(rig, name, fn, seconds, loop):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data_create()
    # as trilhas já gravadas ficam mudas: senão elas mexem no primeiro quadro da ação nova
    for tr in rig.animation_data.nla_tracks:
        tr.mute = True
    rig.animation_data.action = act
    frames = int(round(seconds * FPS))
    prev = {}
    for fr in range(0, frames + 1):
        # o último quadro cai exatamente no fim (no laço, igual ao primeiro)
        t = (fr % frames if loop else fr) / frames * seconds
        apply(rig, fn(t))
        for pb in rig.pose.bones:
            q = pb.rotation_quaternion.copy()
            if pb.name in prev and prev[pb.name].dot(q) < 0:
                q = -q
            pb.rotation_quaternion = q
            prev[pb.name] = q
            for path in ("rotation_quaternion", "location", "scale"):
                pb.keyframe_insert(path, frame=fr, group=pb.name)
    for fc in _fcurves(act):
        for kp in fc.keyframe_points:
            kp.interpolation = 'LINEAR'
    act.frame_range = (0, frames)
    act.use_frame_range = True
    track = rig.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 0, act)
    rig.animation_data.action = None
    for tr in rig.animation_data.nla_tracks:
        tr.mute = False
    return act

def _fcurves(act):
    if hasattr(act, "fcurves") and len(getattr(act, "fcurves", [])):
        return list(act.fcurves)
    out = []
    for layer in getattr(act, "layers", []):
        for strip in layer.strips:
            for bag in strip.channelbags:
                out.extend(bag.fcurves)
    return out
