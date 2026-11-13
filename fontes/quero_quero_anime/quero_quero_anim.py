## Pose paramétrica do quero-quero e as animações. Cada animação é uma função do tempo que
## devolve os parâmetros da pose (altura e inclinação do corpo, pescoço, bico, crista, pés e
## asas); `apply` transforma isso em rotações dos ossos e `bake` grava um quadro por vez.
import bpy, math
from mathutils import Vector, Matrix, Quaternion, Euler
import quero_quero_poses as PZ

FPS = 30
FLY_H = 0.35          # altura do corpo nas animações de voo (a decolagem sobe até aqui)
WALK_STEP = 0.15      # quanto o corpo anda por passo
WALK_STEPS_PER_S = 2.0
SHOULDER_FOLLOW = 0.5  # quanto do giro do úmero a pele do ombro acompanha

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

def wing_default():
    # es: recuo extra do antebraço (o cotovelo dobra); flex/flex_in: as pontas das primárias e
    # das secundárias dobram para cima (+) ou para baixo (-) com a pressão do ar, em graus
    return dict(open=0.0, e=0.0, s=10.0, tw=0.0, hs=0.0, he=0.0, fan=0.0, es=0.0, flex=0.0,
                flex_in=0.0)

def default_pose(rig):
    feet = {}
    for s, sx in PZ.SIDES:
        feet[s] = dict(pos=Vector(rig.data.bones["alvo_pe" + s].head_local), pitch=0.0, curl=0.0,
                       pole=None)   # polo do joelho no mundo; None = o do descanso
    return dict(
        root=Vector((0, 0, 0)), pitch=0.0, roll=0.0, yaw=0.0,
        neck=[0.0, 0.0, 0.0], head_yaw=0.0, head_roll=0.0,
        beak=0.0, crest=0.0, tail=0.0, feet=feet,
        wings={".R": wing_default(), ".L": wing_default()},
    )

# ---------- asas: fechada (pose fixa) e aberta (paramétrica) ----------
FOLDED = {}

def _wing_bone_names(s):
    from quero_quero_asa import FEATHERS
    return ["umero" + s, "antebraco" + s, "mao" + s] + [f["name"] + s for f in FEATHERS]

def _read(rig, names):
    return {n: (rig.pose.bones[n].rotation_quaternion.copy(), rig.pose.bones[n].location.copy(),
                rig.pose.bones[n].scale.copy()) for n in names}

def setup(rig):
    """Guarda os valores locais da asa fechada (calculados com o corpo em repouso)."""
    PZ.reset(rig)
    for s, sx in PZ.SIDES:
        PZ.wing_folded(rig, sx)
        FOLDED[s] = _read(rig, _wing_bone_names(s))
    PZ.reset(rig)

def _dir(e, s):
    e, s = math.radians(e), math.radians(s)
    return Vector((math.cos(e) * math.cos(s), -math.cos(e) * math.sin(s), math.sin(e)))

def _up(d, tw):
    n = Vector((0, 0, 1))
    n = (n - d * n.dot(d)).normalized()
    return Quaternion(d, math.radians(tw)) @ n

def wing_spread_local(rig, s, sx, w):
    """Asa aberta, lado direito no mundo e espelhada: elevação `e` (graus, + para cima),
    recuo `s` (+ para trás), torção `tw` (+ bordo de ataque para cima), mão com recuo e
    elevação extra `hs`/`he`. As penas ficam no leque do modelo."""
    names = _wing_bone_names(s)
    for n in names:
        pb = rig.pose.bones[n]
        pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0); pb.scale = (1, 1, 1)
    d = _dir(w["e"], w["s"])
    PZ.aim_side(rig, "umero", sx, d, _up(d, w["tw"]))
    de = _dir(w["e"], w["s"] + w["es"])
    PZ.aim_side(rig, "antebraco", sx, de, _up(de, w["tw"]))
    dh = _dir(w["e"] + w["he"], w["s"] + w["hs"])
    PZ.aim_side(rig, "mao", sx, dh, _up(dh, w["tw"] * 1.3))
    return _read(rig, names[:3])

def _blend(a, b, t):
    qa, la, sa = a
    qb, lb, sb = b
    if qa.dot(qb) < 0:
        qb = -qb
    return qa.slerp(qb, t), la.lerp(lb, t), sa.lerp(sb, t)

IDENT = (Quaternion(), Vector(), Vector((1, 1, 1)))

# Quanto cada pena dobra com a pressão do ar: as primárias de fora mais que as de dentro, as
# secundárias e terciárias com `flex_in`, as coberteiras pouco, porque são curtas e presas.
def feather_bend(name, w):
    prefix = name.rstrip("0123456789")
    k = int(name[len(prefix):]) if prefix != name else 0
    if prefix == "primaria":
        return w["flex"] * (0.55 + 0.45 * k / 6)
    if prefix == "coberteira_primaria":
        return w["flex"] * 0.35
    if prefix == "secundaria":
        return w["flex_in"] * (0.6 + 0.4 * k / 5)
    if prefix == "terciaria":
        return w["flex_in"] * 0.4
    if prefix == "coberteira_grande":
        return w["flex_in"] * 0.3
    return 0.0

# ---------- aplicar a pose ----------
def apply(rig, P):
    PZ.reset(rig)
    wings = {}
    for s, sx in PZ.SIDES:
        w = P["wings"][s]
        spread = wing_spread_local(rig, s, sx, w) if w["open"] > 0 else {}
        out = {}
        for n, folded in FOLDED[s].items():
            if n in spread:
                out[n] = _blend(folded, spread[n], smooth(w["open"]))
            else:   # penas: leque do modelo (identidade) quando aberta, fechado com `fan`
                closed = w["fan"] + (1 - w["fan"]) * (1 - w["open"])
                out[n] = _blend(IDENT, folded, closed)
        wings[s] = out
    PZ.reset(rig)
    pb = rig.pose.bones
    # o osso raiz aponta para +Y com Z para cima: local (x, y, z) = mundo (x, y, z)
    pb["raiz"].location = Vector((P["root"].x, P["root"].y, P["root"].z))
    pb["raiz"].rotation_quaternion = Euler((0, 0, math.radians(P["yaw"]))).to_quaternion()
    PZ.rot(rig, "corpo", x=P["pitch"], y=P["roll"])
    n1, n2, h = P["neck"]
    PZ.rot(rig, "pescoco1", x=n1, y=P["head_yaw"] * 0.25)
    PZ.rot(rig, "pescoco2", x=n2, y=P["head_yaw"] * 0.35)
    PZ.rot(rig, "cabeca", x=h, y=P["head_yaw"] * 0.4, z=P["head_roll"])
    PZ.rot(rig, "bico", x=31.0 * (1 - P["beak"]))
    PZ.rot(rig, "crista1", x=P["crest"])
    PZ.rot(rig, "crista2", x=P["crest"] * 0.6)
    PZ.rot(rig, "cauda", x=P["tail"])
    for s, sx in PZ.SIDES:
        f = P["feet"][s]
        PZ.foot(rig, sx, f["pos"] - P["root"], f["pitch"])   # pés no mundo, raiz sem giro
        if f["pole"] is not None:
            polo = pb["polo" + s]
            polo.location = f["pole"] - P["root"] - polo.bone.head_local
        PZ.rot(rig, "dedos_ponta" + s, x=-f["curl"])
        PZ.rot(rig, "halux" + s, x=f["curl"] * 0.6)
        w = P["wings"][s]
        for n, (q, l, sc) in wings[s].items():
            bend = feather_bend(n[:-2], w) * smooth(w["open"])
            if bend:
                # gira a pena em volta do eixo X dela (no plano da asa): a ponta sobe ou desce
                q = q @ Euler((math.radians(bend), 0, 0)).to_quaternion()
            pb[n].rotation_quaternion, pb[n].location, pb[n].scale = q, l, sc
        # o ombro segue só parte do giro do úmero: a pele acompanha a asa sem torcer
        q, l, sc = wings[s]["umero" + s]
        pb["ombro" + s].rotation_quaternion = Quaternion().slerp(q, SHOULDER_FOLLOW)
        pb["ombro" + s].location = l * SHOULDER_FOLLOW * 0.5
        pb["ombro" + s].scale = Vector((1, 1, 1)).lerp(sc, SHOULDER_FOLLOW)
    PZ.upd()

# ---------- gravação ----------
def bake(rig, name, fn, seconds, loop):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data_create()
    # as trilhas já gravadas ficam mudas: senão, no primeiro quadro (antes de a ação nova ter
    # chaves) elas sobrescrevem a pose montada aqui
    for tr in rig.animation_data.nla_tracks:
        tr.mute = True
    rig.animation_data.action = act
    frames = int(round(seconds * FPS))
    last = frames   # no laço, o último quadro repete o primeiro e fecha a volta
    prev = {}
    for fr in range(0, last + 1):
        # o último quadro cai exatamente no fim da animação, mesmo quando a duração não é
        # um número inteiro de quadros (a decolagem tem 1,35 s, ou 40,5 quadros)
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
    act.frame_range = (0, last)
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
