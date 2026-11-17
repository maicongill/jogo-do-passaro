## As animações do quero-quero, como funções do tempo (segundos) que devolvem a pose.
import math, copy
from mathutils import Vector, Euler
import quero_quero_anim as A
import quero_quero_rig as R
from quero_quero_anim import ease, smooth, lerp, clamp01

BASE = None
BODY_REST = None    # matriz de descanso do osso corpo: os pontos "presos ao corpo" giram com ela
POLE_REST = {}

def init(rig):
    global BASE, BODY_REST
    BASE = A.default_pose(rig)
    BODY_REST = rig.data.bones["corpo"].matrix_local.copy()
    for s in (".R", ".L"):
        POLE_REST[s] = rig.data.bones["polo" + s].head_local.copy()

def body_point(P, p):
    """Ponto dado na pose de descanso, levado junto com o corpo (raiz, inclinação e rolagem)."""
    m = BODY_REST.to_3x3()
    q = m @ Euler((math.radians(P["pitch"]), math.radians(P["roll"]), 0.0)).to_matrix() @ m.inverted()
    pivot = BODY_REST.translation
    return P["root"] + pivot + q @ (Vector(p) - pivot)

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
    pitch = ease([(0, -25), (0.4, -60), (0.68, -35), (0.88, 8), (1.0, 0)], s)
    curl = ease([(0, 10), (0.4, 45), (0.68, 35), (0.88, -5), (1.0, 0)], s)
    return Vector((x, y, rest.z + max(0.0, lift))), pitch, curl

def andando(t):
    P = new()
    ph = (t / WALK_T) % 1.0
    for s, off in ((".R", 0.0), (".L", 0.5)):
        rest = BASE["feet"][s]["pos"]
        pos, pitch, curl = foot_cycle((ph + off) % 1.0, rest)
        P["feet"][s].update(pos=pos, pitch=pitch, curl=curl)
    w = 2 * math.pi * ph
    P["root"] = Vector((0.006 * math.sin(w), 0, -WALK_CROUCH + 0.01 * math.cos(2 * w)))   # peso no apoio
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

FLAP_TOP, FLAP_BOTTOM = 55.0, -40.0
HAND_LAG = 0.06        # a mão chega atrasada em relação ao braço (fração da batida)
FLEX = 14.0            # quanto as pontas das primárias dobram com a pressão do ar (graus)

def flap_angle(p):
    """Ângulo da batida (0 = asa no alto, pi = embaixo). A descida ocupa DOWN do ciclo e a
    velocidade é contínua em toda a volta: a asa desacelera nas viradas sem parar seco."""
    p %= 1.0
    if p < DOWN:
        return math.pi * p / DOWN
    return math.pi + math.pi * (p - DOWN) / (1 - DOWN)

def flap_e(p):
    mid, amp = (FLAP_TOP + FLAP_BOTTOM) / 2, (FLAP_TOP - FLAP_BOTTOM) / 2
    return mid + amp * math.cos(flap_angle(p))

def flap(p):
    """Parâmetros da asa numa fase p (0 = asa no alto, começo da descida). A asa não se move
    como uma tábua:
    - a mão segue o braço com atraso (HAND_LAG): na descida a ponta fica para trás e para cima,
      e embaixo ela ainda termina de descer;
    - as pontas das penas dobram com o ar: para cima na descida, para baixo na subida, e as de
      dentro um pouco depois das de fora;
    - na subida o cotovelo e a mão dobram para trás e o leque fecha um pouco."""
    p %= 1.0
    th = flap_angle(p)
    e = flap_e(p)
    up = math.sin(math.pi * (p - DOWN) / (1 - DOWN)) ** 2 if p >= DOWN else 0.0   # zero e parado nas pontas
    he = 0.75 * (flap_e(p - HAND_LAG) - e)
    return dict(open=1.0, e=e, s=-1 + 3 * math.cos(th) + 12 * up, es=10 * up,
                tw=6 + 3 * math.sin(th) - 12 * up, hs=36 * up, he=he - 10 * up, fan=0.45 * up,
                flex=FLEX * math.sin(flap_angle(p - 0.03)),
                flex_in=0.5 * FLEX * math.sin(flap_angle(p - 0.06)))

FLY_BODY = dict(pitch=-24.0, neck=[-4.0, -4.0, 24.0])   # pescoço erguido; a junta da cabeça gira pouco

# Pernas no voo, no quadro do corpo (lado direito; o esquerdo é espelhado). O pé fica quase no
# alcance máximo da perna, então ela vira uma linha quase reta que sai da barriga para trás e um
# pouco para baixo: a coxa e o joelho ficam dentro do corpo, e só o tarso e os dedos aparecem,
# rentes à barriga e à cauda. O polo acima da perna faz o pouco que ela dobra ir para dentro.
FLY_FOOT = Vector((0.05, -0.45, 0.37))
GLIDE_FOOT = Vector((0.05, -0.45, 0.39))   # planando: mais rente à cauda
FLY_POLE = Vector((0.06, -0.2, 0.8))

def trailing_feet(P, k=1.0, foot=FLY_FOOT):
    """Pernas esticadas para trás no voo, dedos para trás e fechados. `k` mistura a partir dos
    pés no chão (decolagem)."""
    for s, sx in ((".R", 1), (".L", -1)):
        f = P["feet"][s]
        air = body_point(P, Vector((foot.x * sx, foot.y, foot.z)))
        pole = body_point(P, Vector((FLY_POLE.x * sx, FLY_POLE.y, FLY_POLE.z)))
        f["pos"] = f["pos"].lerp(air, k)
        f["pole"] = (P["root"] + POLE_REST[s]).lerp(pole, k)
        f["pitch"] = lerp(f["pitch"], -150, k)
        f["curl"] = lerp(f["curl"], 35, k)

def fly_body(P, p):
    """O corpo responde à batida: sobe na descida da asa (empurrão) e cai de leve na subida,
    um pouco depois dela. A cabeça fica estável, e a cauda e a crista seguem com atraso."""
    th = flap_angle(p - 0.12)
    P["root"] = Vector((0, 0, A.FLY_H + 0.014 * math.sin(th)))
    P["pitch"] = FLY_BODY["pitch"] + 2.5 * math.cos(th)
    n1, n2, h = FLY_BODY["neck"]
    P["neck"] = [n1, n2, h - 2.5 * math.cos(th)]   # a cabeça compensa o corpo
    P["crest"] = -14 + 3 * math.sin(flap_angle(p - 0.3))
    P["tail"] = 4.0 + 3 * math.sin(flap_angle(p - 0.22))

def voando(t):
    P = new()
    p = (t / FLAP_T) % 1.0
    fly_body(P, p)
    trailing_feet(P)
    for s in (".R", ".L"):
        P["wings"][s].update(flap(p))
    return P

# ---------- subindo: ganhar altitude, com as batidas fortes do fim da decolagem ----------
# Pose de pássaro subindo (referência: pintassilgo subindo): corpo bem inclinado para cima, cauda
# pendurada, pescoço reto com a cabeça alinhada, patas penduradas embaixo da barriga com os dedos
# fechados, e batidas fundas que levam a asa bem alto.
CLIMB_T = FLAP_T       # uma batida, no mesmo ritmo do voando, para misturar bem com ele
CLIMB_PITCH = 30.0     # inclinação do corpo para cima (graus, a partir do corpo em pé)
CLIMB_DROP = Vector((0.006, -0.03, -0.24))   # pé abaixo do quadril, no mundo: patas encolhidas sob a barriga

def subindo(t):
    """Batidas fundas como as do fim da decolagem: a asa sobe mais e desce mais e a mão dobra mais
    na subida. Laço de uma batida."""
    P = new()
    p = (t / CLIMB_T) % 1.0
    th = flap_angle(p - 0.12)     # o corpo responde à batida um pouco depois da asa
    P["root"] = Vector((0, 0, A.FLY_H + 0.022 * math.sin(th)))   # a descida empurra mais
    P["pitch"] = CLIMB_PITCH + 3.0 * math.cos(th)
    # pescoço reto e cabeça alinhada com ele: só a base gira, desfazendo a inclinação do corpo,
    # então o pescoço fica em pé como no chão e o bico na horizontal
    P["neck"] = [-P["pitch"], 0.0, 0.0]
    P["crest"] = -12 + 3 * math.sin(flap_angle(p - 0.3))
    P["tail"] = -18.0 + 4 * math.sin(flap_angle(p - 0.22))   # a cauda pende e segue a batida
    climb_feet(P)
    for s in (".R", ".L"):
        P["wings"][s].update(climb_wing(p))
    return P

def climb_feet(P, k=1.0):
    """Patas penduradas embaixo da barriga, dedos fechados; o joelho dobra para trás como no chão.
    `k` mistura a partir dos pés no chão (decolagem)."""
    for s, sx in ((".R", 1), (".L", -1)):
        f = P["feet"][s]
        hip = body_point(P, Vector((R.LEG["quadril"].x * sx, R.LEG["quadril"].y, R.LEG["quadril"].z)))
        f["pos"] = f["pos"].lerp(hip + Vector((CLIMB_DROP.x * sx, CLIMB_DROP.y, CLIMB_DROP.z)), k)
        f["pitch"] = lerp(f["pitch"], -50.0, k)
        f["curl"] = lerp(f["curl"], 60.0, k)

def climb_wing(p):
    """Batida da subida: como a do voando, mais funda (a asa vai de -45 a 78 graus), com a mão
    dobrando mais na subida e a asa um pouco mais para a frente na descida."""
    wing = flap(p)
    wing["e"] = lerp(-45, 78, (wing["e"] + 40) / 95)   # de -40..55 para -45..78
    wing["hs"] *= 1.2
    wing["he"] *= 1.25
    wing["flex"] *= 1.25       # batida mais forte, as pontas cedem mais
    wing["flex_in"] *= 1.25
    wing["s"] -= 4
    return wing

GLIDE_T = 2.0

def planando(t):
    P = new()
    w = 2 * math.pi * t / GLIDE_T
    fly_body(P, 0.0)
    P["root"] = Vector((0, 0, A.FLY_H + 0.008 * math.sin(w)))
    P["pitch"] = FLY_BODY["pitch"] + 1.5 * math.sin(w + 0.5)
    P["roll"] = 5 * math.sin(w)
    P["head_roll"] = -4.5 * math.sin(w)           # a cabeça segura o horizonte
    trailing_feet(P, foot=GLIDE_FOOT)
    for s, sgn in ((".R", 1), (".L", -1)):
        # asas um pouco curvadas para baixo nas pontas, ajustando com o balanço do corpo
        # as pontas cedem ao ar sem parar: uma ondulação lenta e um tremor fino nas primárias
        P["wings"][s].update(open=1.0, e=4 + 2.5 * sgn * math.sin(w), s=8, tw=6 + 2 * math.sin(w * 2),
                             hs=4, he=-10 - 2 * sgn * math.sin(w), fan=0.0, es=0.0,
                             flex=5 + 2.5 * math.sin(w * 2 + sgn) + 1.2 * math.sin(w * 9 + sgn * 2),
                             flex_in=3 + 1.5 * math.sin(w * 2 + sgn - 0.6))
    return P

# ---------- decolando: do parado até a subida, termina no começo do subindo ----------
TAKEOFF_T = 1.35
LIFT = 0.55            # começo da primeira descida da asa

def decolando(t):
    P = parado(0.0)
    # corpo: agacha, empurra para a frente e, já no ar, empina até a pose da subida
    stand_root_z = P["root"].z
    end = subindo(0.0)
    # antecipação: agacha mais fundo e segura um instante com as asas no alto antes do empurrão
    z = ease([(0.0, stand_root_z), (0.15, 0.0), (0.42, -0.105), (0.55, -0.115), (0.72, 0.03),
              (0.95, 0.20), (TAKEOFF_T, end["root"].z)], t)
    P["root"] = Vector((0, 0, z))
    P["pitch"] = ease([(0, P["pitch"]), (0.15, 0), (0.45, -20), (0.7, -24), (1.0, 8), (TAKEOFF_T, end["pitch"])], t)
    # pescoço: do parado até reto e em pé como na subida (a base desfaz a inclinação do corpo)
    k = smooth((t - 0.2) / 0.9)
    P["neck"] = [lerp(P["neck"][0], -P["pitch"], k), lerp(P["neck"][1], 0.0, k), lerp(P["neck"][2], 0.0, k)]
    P["neck"][0] += -10 * math.sin(math.pi * clamp01((t - 0.15) / 0.5))   # estica o pescoço no agachamento
    P["crest"] = ease([(0, 0), (0.45, -4), (0.75, -16), (TAKEOFF_T, end["crest"])], t)
    P["tail"] = ease([(0, 0), (0.5, 8), (0.8, 0), (TAKEOFF_T, end["tail"])], t)
    # pés: apoiados até o empurrão, o calcanhar sobe, depois encolhem embaixo da barriga
    for s in (".R", ".L"):
        f = P["feet"][s]
        f["pitch"] = ease([(0.5, 0), (0.68, -40), (0.8, -60)], t)
        f["curl"] = ease([(0.6, 0), (0.8, 40)], t)
    if t > 0.68:
        climb_feet(P, smooth((t - 0.68) / 0.45))
    # asas: soltam, sobem para trás e para cima e seguram; depois batem no ritmo da subida
    for s in (".R", ".L"):
        if t < LIFT:
            # chega à primeira batida exatamente com os valores dela, sem salto
            cw = climb_wing(0.0)
            P["wings"][s].update(open=smooth((t - 0.08) / 0.32),
                                 e=ease([(0.1, 20), (0.42, 74), (LIFT, cw["e"])], t),
                                 s=ease([(0.1, 30), (0.42, 20), (LIFT, cw["s"])], t),
                                 tw=ease([(0.1, -10), (0.42, -8), (LIFT, cw["tw"])], t),
                                 hs=ease([(0.1, 30), (0.42, 8), (LIFT, cw["hs"])], t),
                                 he=ease([(0.1, 8), (0.42, 8), (LIFT, cw["he"])], t),
                                 es=ease([(0.42, 0), (LIFT, cw["es"])], t),
                                 flex=ease([(0.42, 0), (LIFT, cw["flex"])], t),
                                 flex_in=ease([(0.42, 0), (LIFT, cw["flex_in"])], t),
                                 fan=ease([(0.1, 1.0), (0.4, 0.0), (LIFT, cw["fan"])], t))
        else:
            P["wings"][s].update(climb_wing((t - LIFT) / FLAP_T))
    return P

# ---------- pousando: do voo até o parado ----------
LAND_T = 1.3
TOUCH = 0.62

def pousando(t):
    P = voando(0.0)
    start = voando(0.0)
    stand = parado(0.0)
    # impacto: afunda ao pisar, passa um pouco do ponto ao se erguer e assenta
    z = ease([(0.0, start["root"].z), (0.3, 0.16), (TOUCH, 0.0), (0.72, -0.09), (0.92, 0.012),
              (1.08, -0.004), (LAND_T, stand["root"].z)], t)
    P["root"] = Vector((0, 0, z))
    P["pitch"] = ease([(0.0, start["pitch"]), (0.4, 8), (TOUCH, 4), (0.74, -12), (0.95, 2), (LAND_T, stand["pitch"])], t)
    k = smooth((t - 0.25) / 0.6)
    P["neck"] = [lerp(a, b, k) for a, b in zip(start["neck"], stand["neck"])]
    P["crest"] = ease([(0, start["crest"]), (0.6, -6), (0.75, 6), (0.9, -2), (LAND_T, 0)], t)
    P["tail"] = ease([(0, start["tail"]), (0.45, 14), (0.8, 4), (LAND_T, 0)], t)
    # pernas: vêm de trás para a frente e para baixo, pisam e ficam
    for s, sx in ((".R", 1), (".L", -1)):
        rest = BASE["feet"][s]["pos"]
        trail = body_point(P, Vector((FLY_FOOT.x * sx, FLY_FOOT.y, FLY_FOOT.z)))
        trail_pole = body_point(P, Vector((FLY_POLE.x * sx, FLY_POLE.y, FLY_POLE.z)))
        reach = rest + Vector((0.004 * sx, 0.05, 0.0))
        k = smooth((t - 0.1) / 0.4)
        if t < TOUCH:
            pos = trail.lerp(Vector((reach.x, reach.y, max(reach.z, z * 0.25 + reach.z))), k)
            P["feet"][s]["pole"] = trail_pole.lerp(P["root"] + POLE_REST[s], k)
        else:
            pos = reach.lerp(rest, smooth((t - TOUCH) / 0.4))
            P["feet"][s]["pole"] = None    # no chão, o joelho volta ao polo de descanso
        P["feet"][s]["pos"] = pos
        P["feet"][s]["pitch"] = ease([(0.0, -150), (0.45, 15), (TOUCH, 5), (0.75, 0)], t)
        P["feet"][s]["curl"] = ease([(0.0, 35), (0.4, -10), (TOUCH, 0)], t)
    # asas: abertas para frente freando, uma batida curta, erguidas ao pisar e depois fecham.
    # Cada parâmetro segue uma curva só, do começo do voando até a asa fechada, sem saltos.
    f = flap(0.0)
    beat = 0.435
    keys = {
        "e": [(0, f["e"]), (0.3, 18), (beat, 60), (TOUCH, -10), (0.8, 72), (0.95, 70), (1.2, 25)],
        "s": [(0, f["s"]), (0.3, -10), (beat, -4), (TOUCH, -8), (0.8, 22), (1.2, 30)],
        "tw": [(0, f["tw"]), (0.3, 22), (beat, 8), (TOUCH, 18), (0.8, -10)],
        "hs": [(0, f["hs"]), (0.3, 0), (beat, 18), (TOUCH, 2), (0.8, 8), (1.2, 30)],
        "he": [(0, f["he"]), (0.3, 8), (beat, -4), (TOUCH, 4), (0.75, 8)],
        "es": [(0, f["es"]), (0.3, 0), (beat, 8), (TOUCH, 0)],
        "fan": [(0, f["fan"]), (0.3, 0), (beat, 0.3), (TOUCH, 0), (0.85, 0), (1.15, 1)],
        # freando, as pontas cedem para cima com o ar; no chão param de dobrar
        "flex": [(0, f["flex"]), (0.3, 16), (beat, -6), (TOUCH, 12), (0.75, 0)],
        "flex_in": [(0, f["flex_in"]), (0.3, 8), (beat, -3), (TOUCH, 6), (0.75, 0)],
    }
    for s in (".R", ".L"):
        w = P["wings"][s]
        w.update({k: ease(v, t) for k, v in keys.items()})
        w["open"] = 1 - smooth((t - 0.88) / 0.35)
    return P
