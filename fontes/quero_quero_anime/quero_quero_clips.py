## As animações do quero-quero, como funções do tempo (segundos) que devolvem a pose.
import math, copy
from mathutils import Vector
import quero_quero_anim as A
from quero_quero_anim import ease, smooth, lerp, clamp01

BASE = None

def init(rig):
    global BASE
    BASE = A.default_pose(rig)

def new():
    return copy.deepcopy(BASE)

def wrap_keys(keys, period):
    """Chaves de laço: repete a primeira no fim para fechar sem salto."""
    return keys + [(period, keys[0][1])]

def head_saccades(t, keys, period):
    """Movimentos de cabeça de pássaro: vira rápido e segura (sacadas)."""
    out = keys[0][1]
    for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
        if t0 <= t < t1:
            dur = min(0.14, t1 - t0)
            out = lerp(v0, v1, smooth((t - (t1 - dur)) / dur)) if t > t1 - dur else v0
    return out

def crest_lag(fn, t, gain=0.05, limit=12.0):
    """A crista atrasa quando a cabeça mexe rápido e volta sozinha."""
    dt = 1.0 / 60
    v = (fn(t) - fn(t - dt)) / dt
    return max(-limit, min(limit, -abs(v) * gain))

# ---------- parado: 4 s em laço ----------
IDLE_T = 4.0
IDLE_YAW = [(0.0, 0.0), (0.7, 28.0), (1.5, 28.0), (1.7, -12.0), (2.6, -12.0), (2.75, -34.0),
            (3.3, -34.0), (3.55, 0.0), (4.0, 0.0)]
IDLE_ROLL = [(0.0, 0.0), (0.7, 0.0), (0.85, 10.0), (1.5, 10.0), (1.7, 0.0), (4.0, 0.0)]

def parado(t):
    P = new()
    w = 2 * math.pi / IDLE_T
    breath = math.sin(w * 3 * t)                       # respiração: 3 ciclos no laço
    P["root"] = Vector((0.004 * math.sin(w * t), 0, 0.0015 * breath))
    P["pitch"] = 0.6 * breath
    yaw = lambda x: head_saccades(x % IDLE_T, IDLE_YAW, IDLE_T)
    P["head_yaw"] = yaw(t)
    P["head_roll"] = head_saccades(t, IDLE_ROLL, IDLE_T)
    P["neck"] = [0.8 * breath, 0.0, -0.8 * breath]     # a cabeça fica parada enquanto o peito respira
    P["crest"] = crest_lag(yaw, t)
    return P

# ---------- andando: 1 s em laço, dois passos ----------
WALK_T = 1.0 / (A.WALK_STEPS_PER_S / 2)
DUTY = 0.6
WALK_CROUCH = 0.03

def foot_cycle(phase, rest):
    """Pé no chão de 0 a DUTY (desliza para trás com o chão), no ar no resto."""
    stance_len = A.WALK_STEP * 2 * DUTY            # o quanto o pé corre para trás apoiado
    center = rest.y + 0.02
    if phase < DUTY:
        k = phase / DUTY
        y = center + stance_len / 2 - stance_len * k
        heel = smooth((k - 0.8) / 0.2)            # no fim do apoio o calcanhar já sobe
        return Vector((rest.x, y, rest.z + 0.012 * heel)), -25 * heel, 10 * heel
    s = (phase - DUTY) / (1 - DUTY)
    y = center - stance_len / 2 + stance_len * smooth(s)
    lift = 0.075 * math.sin(math.pi * min(1.0, s * 1.15)) ** 0.8
    x = rest.x * (1 - 0.12 * math.sin(math.pi * s))   # o pé passa rente ao outro
    # dedos: saem fechados e apontando para baixo, abrem pouco antes de pisar
    pitch = ease([(0, -25), (0.3, -60), (0.65, -35), (0.88, 8), (1.0, 0)], s)
    curl = ease([(0, 10), (0.3, 45), (0.65, 35), (0.88, -5), (1.0, 0)], s)
    return Vector((x, y, rest.z + max(0.0, lift))), pitch, curl

def andando(t):
    P = new()
    ph = (t / WALK_T) % 1.0
    for s, off in ((".R", 0.0), (".L", 0.5)):
        rest = BASE["feet"][s]["pos"]
        pos, pitch, curl = foot_cycle((ph + off) % 1.0, rest)
        P["feet"][s].update(pos=pos, pitch=pitch, curl=curl)
    w = 2 * math.pi * ph
    P["root"] = Vector((0.006 * math.sin(w), 0, -WALK_CROUCH + 0.007 * math.cos(2 * w)))
    P["pitch"] = -4 + 1.2 * math.cos(2 * w)
    P["roll"] = 1.5 * math.sin(w)
    # cabeça quase parada: o pescoço compensa o sobe e desce do corpo
    P["neck"] = [3 - 1.5 * math.cos(2 * w), 0.5, 1 + 1.0 * math.cos(2 * w)]
    P["tail"] = 1.5 * math.cos(2 * w + 0.6)
    P["crest"] = -2 + 2 * math.cos(2 * w + 1.0)
    return P

# ---------- voo ----------
FLAP_T = 0.4           # 2,5 batidas por segundo, fundas, como no vídeo de decolagem
DOWN = 0.55            # a descida da asa ocupa 55% do ciclo

def flap(p):
    """Parâmetros da asa numa fase p (0 = asa no alto, começo da descida)."""
    p %= 1.0
    if p < DOWN:
        k = smooth(p / DOWN)
        e = lerp(55, -40, k)
        return dict(open=1.0, e=e, s=lerp(2, -6, k), tw=lerp(4, 8, k), hs=0.0,
                    he=lerp(12, -6, smooth(p / DOWN * 1.3)), fan=0.0)
    k = smooth((p - DOWN) / (1 - DOWN))
    bend = math.sin(math.pi * k)                    # na subida a mão dobra para trás
    return dict(open=1.0, e=lerp(-40, 55, k), s=lerp(-6, 2, k) + 14 * bend, tw=lerp(8, 4, k) - 12 * bend,
                hs=38 * bend, he=lerp(-6, 12, k) - 18 * bend, fan=0.45 * bend)

FLY_BODY = dict(pitch=-24.0, neck=[-50.0, 18.0, 48.0])   # pescoço em S: a curva se divide entre as juntas

def trailing_feet(P, k=1.0):
    """Pernas esticadas para trás no voo, dedos para trás e fechados."""
    for s, sx in ((".R", 1), (".L", -1)):
        rest = BASE["feet"][s]["pos"]
        air = P["root"] + Vector((0.05 * sx, -0.41, 0.43))
        P["feet"][s]["pos"] = rest.lerp(air, k) if k < 1 else air
        P["feet"][s]["pitch"] = lerp(P["feet"][s]["pitch"], -150, k)
        P["feet"][s]["curl"] = lerp(P["feet"][s]["curl"], 35, k)

def fly_body(P, p):
    P["root"] = Vector((0, 0, A.FLY_H + 0.014 * math.sin(2 * math.pi * p)))   # sobe na descida
    P["pitch"] = FLY_BODY["pitch"] + 2.5 * math.cos(2 * math.pi * p)
    n1, n2, h = FLY_BODY["neck"]
    P["neck"] = [n1, n2, h - 2.5 * math.cos(2 * math.pi * p)]   # a cabeça fica estável
    P["crest"] = -14 + 3 * math.sin(2 * math.pi * p + 1.2)
    P["tail"] = 4.0

def voando(t):
    P = new()
    p = (t / FLAP_T) % 1.0
    fly_body(P, p)
    trailing_feet(P)
    for s in (".R", ".L"):
        P["wings"][s].update(flap(p))
    return P

GLIDE_T = 2.0

def planando(t):
    P = new()
    w = 2 * math.pi * t / GLIDE_T
    fly_body(P, 0.0)
    P["root"] = Vector((0, 0, A.FLY_H + 0.008 * math.sin(w)))
    P["pitch"] = FLY_BODY["pitch"] + 1.5 * math.sin(w + 0.5)
    P["roll"] = 5 * math.sin(w)
    P["head_roll"] = -4.5 * math.sin(w)           # a cabeça segura o horizonte
    trailing_feet(P)
    for s, sgn in ((".R", 1), (".L", -1)):
        # asas um pouco curvadas para baixo nas pontas, ajustando com o balanço do corpo
        P["wings"][s].update(open=1.0, e=4 + 2.5 * sgn * math.sin(w), s=8, tw=6 + 2 * math.sin(w * 2),
                             hs=4, he=-10 - 2 * sgn * math.sin(w), fan=0.0)
    return P

# ---------- decolando: do parado até o voo, termina no começo do voando ----------
TAKEOFF_T = 1.35
LIFT = 0.55            # começo da primeira descida da asa

def decolando(t):
    P = parado(0.0)
    # corpo: agacha, empurra e sobe até a altura de voo
    stand_root_z = P["root"].z
    end = voando(0.0)
    z = ease([(0.0, stand_root_z), (0.15, 0.0), (0.45, -0.075), (0.55, -0.08), (0.72, 0.03),
              (0.95, 0.20), (TAKEOFF_T, end["root"].z)], t)
    P["root"] = Vector((0, 0, z))
    P["pitch"] = ease([(0, P["pitch"]), (0.15, 0), (0.45, -16), (0.7, -30), (1.0, -26), (TAKEOFF_T, end["pitch"])], t)
    k = smooth((t - 0.2) / 0.9)
    P["neck"] = [lerp(a, b, k) for a, b in zip(P["neck"], end["neck"])]
    P["neck"][0] += -10 * math.sin(math.pi * clamp01((t - 0.15) / 0.5))   # estica o pescoço no agachamento
    P["crest"] = ease([(0, 0), (0.45, -4), (0.75, -16), (TAKEOFF_T, end["crest"])], t)
    P["tail"] = ease([(0, 0), (0.5, 8), (TAKEOFF_T, end["tail"])], t)
    # pés: apoiados até o empurrão, o calcanhar sobe, depois esticam para trás
    for s in (".R", ".L"):
        f = P["feet"][s]
        f["pitch"] = ease([(0.5, 0), (0.68, -40), (0.8, -80)], t)
        f["curl"] = ease([(0.6, 0), (0.8, 30)], t)
    if t > 0.68:
        trailing_feet(P, smooth((t - 0.68) / 0.45))
    # asas: soltam, sobem para trás e para cima e seguram; depois batem no ritmo do voo
    for s in (".R", ".L"):
        if t < LIFT:
            P["wings"][s].update(open=smooth((t - 0.08) / 0.32), e=ease([(0.1, 20), (0.42, 78)], t),
                                 s=ease([(0.1, 30), (0.42, 22)], t), tw=-10, hs=ease([(0.1, 30), (0.42, 8)], t),
                                 he=8, fan=ease([(0.1, 1.0), (0.4, 0.0)], t))
        else:
            p = (t - LIFT) / FLAP_T
            w = flap(p)
            boost = 1 - smooth((t - LIFT) / 0.3)       # a primeira batida sai do alto, mais funda
            w["e"] += 23 * boost if p % 1 < 0.2 else 0
            w["e"] += -10 * math.sin(math.pi * clamp01((t - LIFT) / (FLAP_T * DOWN))) * boost
            P["wings"][s].update(w)
    return P

# ---------- pousando: do voo até o parado ----------
LAND_T = 1.3
TOUCH = 0.62

def pousando(t):
    P = voando(0.0)
    start = voando(0.0)
    stand = parado(0.0)
    z = ease([(0.0, start["root"].z), (0.3, 0.16), (TOUCH, 0.0), (0.72, -0.05), (1.0, 0.0),
              (LAND_T, stand["root"].z)], t)
    P["root"] = Vector((0, 0, z))
    P["pitch"] = ease([(0.0, start["pitch"]), (0.4, 8), (TOUCH, 4), (0.75, -8), (LAND_T, stand["pitch"])], t)
    k = smooth((t - 0.25) / 0.6)
    P["neck"] = [lerp(a, b, k) for a, b in zip(start["neck"], stand["neck"])]
    P["crest"] = ease([(0, start["crest"]), (0.6, -6), (0.75, 6), (0.9, -2), (LAND_T, 0)], t)
    P["tail"] = ease([(0, start["tail"]), (0.45, 14), (0.8, 4), (LAND_T, 0)], t)
    # pernas: vêm de trás para a frente e para baixo, pisam e ficam
    for s, sx in ((".R", 1), (".L", -1)):
        rest = BASE["feet"][s]["pos"]
        trail = P["root"] + Vector((0.05 * sx, -0.41, 0.43))
        reach = rest + Vector((0.004 * sx, 0.05, 0.0))
        k = smooth((t - 0.1) / 0.4)
        if t < TOUCH:
            pos = trail.lerp(Vector((reach.x, reach.y, max(reach.z, z * 0.25 + reach.z))), k)
        else:
            pos = reach.lerp(rest, smooth((t - TOUCH) / 0.4))
        P["feet"][s]["pos"] = pos
        P["feet"][s]["pitch"] = ease([(0.0, -150), (0.45, 15), (TOUCH, 5), (0.75, 0)], t)
        P["feet"][s]["curl"] = ease([(0.0, 35), (0.4, -10), (TOUCH, 0)], t)
    # asas: abertas para frente freando, uma batida curta, erguidas ao pisar e depois fecham
    for s in (".R", ".L"):
        w = P["wings"][s]
        if t < 0.3:
            k = smooth(t / 0.3)
            f = flap(0.0)
            w.update(open=1, e=lerp(f["e"], 18, k), s=lerp(f["s"], -10, k), tw=lerp(f["tw"], 22, k),
                     hs=0, he=lerp(f["he"], 8, k), fan=0)
        elif t < TOUCH:
            p = clamp01((t - 0.3) / (TOUCH - 0.3))
            w.update(open=1, e=ease([(0, 18), (0.45, 60), (1.0, -10)], p), s=-12 + 10 * math.sin(math.pi * p),
                     tw=ease([(0, 22), (0.45, 5), (1.0, 25)], p), hs=20 * math.sin(math.pi * p), he=0,
                     fan=0.3 * math.sin(math.pi * p))
        else:
            w.update(open=1 - smooth((t - 0.88) / 0.35), e=ease([(TOUCH, -10), (0.75, 72), (0.9, 70), (1.2, 25)], t),
                     s=ease([(TOUCH, -4), (0.75, 22), (1.2, 30)], t), tw=-10, hs=ease([(0.8, 8), (1.2, 30)], t),
                     he=8, fan=ease([(0.85, 0), (1.15, 1)], t))
    return P
