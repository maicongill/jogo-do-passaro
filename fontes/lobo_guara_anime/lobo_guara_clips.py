## As animações do lobo-guará, como funções do tempo (segundos) que devolvem a pose. Tudo sem
## deslocamento: o jogo move o nó. Referência: vídeo do canal Animal TV (youtube 9chRMO_JcXU),
## analisado quadro a quadro.
import math
from mathutils import Vector
import lobo_guara_anim as A
import lobo_guara_rig as R
from lobo_guara_anim import ease, loop_wave, smooth, lerp, clamp01

SIDE = {"frente.R": 1, "tras.R": 1, "frente.L": -1, "tras.L": -1}

def part(leg):
    return leg.split(".")[0]

# ---------- parado: 4 s em laço ----------
IDLE_T = 4.0
IDLE_YAW = [(0.0, 0.0), (0.12, 0.0), (0.2, 22.0), (0.42, 22.0), (0.5, -8.0), (0.68, -8.0),
            (0.76, -26.0), (0.88, -26.0), (0.96, 0.0)]
IDLE_JAW = 21.0          # a boca fica quase fechada

def parado(t):
    """Em pé, atento: respira, desloca o peso devagar, olha em volta em viradas rápidas que
    seguram (como os canídeos fazem), mexe uma orelha de cada vez e balança a cauda devagar."""
    P = A.new()
    p = (t / IDLE_T) % 1.0
    w = 2 * math.pi * p
    breath = math.sin(3 * w)
    P["pos"] = Vector((0.006 * math.sin(w), 0, 0.003 * breath))
    P["roll"] = -0.8 * math.sin(w)
    P["flex"] = 0.6 * breath
    # fareja no meio do laço: abaixa o focinho um pouco e dá duas fungadas rápidas
    sniff = loop_wave(p, [(0.0, 0), (0.48, 0), (0.53, 1), (0.6, 1), (0.66, 0)])
    sniffs = sniff * 2.5 * max(0.0, math.sin(2 * math.pi * 8 * p)) ** 2
    P["neck"] = -6 + 1.5 * math.sin(w + 1) - 7 * sniff
    P["head"] = 4 - 6 * sniff - sniffs
    P["head_yaw"] = loop_wave(p, IDLE_YAW)
    P["head_roll"] = loop_wave(p, [(0.0, 0), (0.22, 6), (0.4, 6), (0.48, 0)])
    P["jaw"] = IDLE_JAW - 2 * max(0.0, math.sin(3 * w))
    # cada orelha gira para trás um instante e volta, em momentos diferentes
    # orelhas: cada uma gira para trás um instante, passa um pouco do ponto ao voltar, e as duas
    # se abrem para os lados quando ele olha em volta
    look = abs(P["head_yaw"]) / 26
    P["ears"] = {".R": (loop_wave(p, [(0.0, 0), (0.28, 0), (0.31, 20), (0.36, 20), (0.41, -4), (0.46, 0)]),
                        2 + 6 * look),
                 ".L": (loop_wave(p, [(0.0, 0), (0.62, 0), (0.65, 18), (0.72, 18), (0.77, -4), (0.82, 0)]),
                        2 + 6 * look)}
    # a cauda balança devagar em S: a base vai na frente e a ponta segue atrasada
    P["tail"] = [2 + 1.5 * math.sin(w), 2 + 1.5 * math.sin(w - 0.8), 2 + 1.5 * math.sin(w - 1.6)]
    P["tail_yaw"] = 7 * math.sin(w + 0.5)
    return P

# ---------- passo de cada pata ----------
def foot_cycle(leg, phase, duty, sweep, lift, tilts, toes, reach=0.0):
    """Pata no chão de 0 a `duty` (desliza para trás com o chão), no ar no resto. `tilts` e
    `toes` são chaves (fase, graus) do segmento de baixo e dos dedos ao longo da volta."""
    rest = A.PAW_REST[leg]
    center = rest.y + reach
    if phase < duty:
        k = phase / duty
        y = center + sweep / 2 - sweep * k
        z = rest.z
    else:
        s = (phase - duty) / (1 - duty)
        y = center - sweep / 2 + sweep * (0.5 - 0.5 * math.cos(math.pi * s))
        z = rest.z + lift * math.sin(math.pi * s) ** 1.2
    return Vector((rest.x, y, z)), loop_wave(phase, tilts), loop_wave(phase, toes)

# ---------- andando: andadura, as duas patas do mesmo lado juntas ----------
# No vídeo o lobo-guará anda em andadura: a pata da frente e a de trás do mesmo lado saem e
# pousam quase juntas (a de trás um pouco antes), e o corpo balança de um lado para o outro.
WALK_T = 1.1
WALK_SPEED = 0.42        # m/s na escala 1
WALK_DUTY = 0.62
WALK_PHASE = {"tras.R": 0.0, "frente.R": 0.06, "tras.L": 0.5, "frente.L": 0.56}
WALK_FRONT_TILT = [(0.0, 8), (0.45, -6), (0.62, -40), (0.74, -95), (0.88, -35), (0.97, 8)]
WALK_HIND_TILT = [(0.0, 4), (0.45, -10), (0.62, -28), (0.78, -32), (0.92, -4), (0.98, 4)]
WALK_TOE = [(0.0, 0), (0.55, 0), (0.65, -25), (0.8, -35), (0.93, 5), (0.98, 0)]

def andando(t):
    P = A.new()
    p = (t / WALK_T) % 1.0
    sweep = WALK_SPEED * WALK_T * WALK_DUTY
    for leg, off in WALK_PHASE.items():
        front = part(leg) == "frente"
        ph = (p - off) % 1.0
        paw, tilt, toe = foot_cycle(leg, ph, WALK_DUTY, sweep, 0.075 if front else 0.05,
                                    WALK_FRONT_TILT if front else WALK_HIND_TILT, WALK_TOE,
                                    reach=0.0 if front else -0.035)
        P["legs"][leg].update(paw=paw, tilt=tilt, toe=toe)
    w = 2 * math.pi * p
    # o peso vai para o lado que está no chão: com as patas direitas apoiadas (começo da
    # volta) o corpo desloca e rola para a direita
    P["pos"] = Vector((0.014 * math.cos(w - 0.6), 0, -0.012 + 0.01 * math.cos(2 * w - 0.8)))
    P["roll"] = 3.0 * math.cos(w - 0.6)
    P["yaw"] = 1.5 * math.sin(w)
    P["pitch"] = 0.8 * math.cos(2 * w)
    P["flex"] = 1.0 * math.cos(2 * w + 0.5)
    # cabeça baixa e estável: o pescoço compensa o balanço do corpo
    P["neck"] = -32 + 1.5 * math.cos(2 * w - 1.2)
    P["head"] = 20 - 0.8 * math.cos(2 * w)
    P["head_yaw"] = -2.0 * math.sin(w)
    P["head_roll"] = -2.0 * math.cos(w - 0.6)
    P["jaw"] = IDLE_JAW
    # as orelhas grandes balançam de leve a cada passo, atrasadas em relação ao corpo
    P["ears"] = {".R": (-4 + 2.5 * math.cos(2 * w - 2.0), 1), ".L": (-4 + 2.5 * math.cos(2 * w - 2.2), 1)}
    P["tail"] = [6 + 2.5 * math.cos(2 * w - 1.5), 3 + 1.5 * math.cos(2 * w - 2.1), 2 + math.cos(2 * w - 2.7)]
    P["tail_yaw"] = -6 * math.cos(w - 1.4)            # a cauda balança atrasada, ao contrário do corpo
    return P

# ---------- correndo: galope ----------
# Referência: ciclo de corrida de cachorro (youtube xNdxbfbl4RA), 11,5 quadros a 23 qps por
# passada. A coluna estica toda quando as patas da frente alcançam lá na frente e junta forte
# quando as de trás passam à frente das da frente, embaixo do peito. As patas pousam frente,
# frente, trás, trás; o corpo fica mais alto no instante em que está todo junto.
RUN_T = 0.5
RUN_SPEED = 3.2
# coluna: + junta (arqueia), - estica
RUN_FLEX = [(0.0, -6), (0.15, -2), (0.3, 7), (0.46, 15), (0.62, 8), (0.78, -2), (0.92, -7)]
RUN_PHASE = {"frente.L": 0.0, "frente.R": 0.08, "tras.R": 0.38, "tras.L": 0.46}   # quando pousa
# Trajetória de cada pata ao longo da sua volta (fase 0 = pousa): (fase, à frente do descanso,
# acima do chão). No chão ela anda para trás em linha reta, na velocidade do corpo; no ar segue
# as chaves.
RUN_FRONT_PATH = [(0.0, 0.3), (0.3, -0.18)]          # apoio: de onde pousa até onde sai
RUN_FRONT_AIR = [(0.3, -0.18, 0.0), (0.42, -0.25, 0.12), (0.55, -0.1, 0.26), (0.7, 0.16, 0.25),
                 (0.85, 0.36, 0.15), (0.95, 0.33, 0.04), (1.0, 0.3, 0.0)]
RUN_HIND_PATH = [(0.0, 0.33), (0.42, -0.34)]   # apoio mais longo que o da frente, mesmo avanço
RUN_HIND_AIR = [(0.42, -0.34, 0.0), (0.53, -0.42, 0.06), (0.66, -0.36, 0.14), (0.78, -0.12, 0.2),
                (0.9, 0.18, 0.12), (0.97, 0.32, 0.03), (1.0, 0.33, 0.0)]
# segmento de baixo (graus, + leva a pata para a frente) e dedos ao longo da volta
RUN_FRONT_TILT = [(0.0, 18), (0.15, 0), (0.28, -30), (0.4, -78), (0.52, -115), (0.62, -100), (0.74, -45), (0.86, 12)]
RUN_HIND_TILT = [(0.0, 8), (0.2, -5), (0.42, -40), (0.55, -60), (0.68, -75), (0.8, -30), (0.92, 0)]
RUN_TOE = [(0.0, 5), (0.25, 0), (0.33, -30), (0.5, -40), (0.75, -15), (0.92, 8)]

def run_paw(leg, ph):
    rest = A.PAW_REST[leg]
    front = part(leg) == "frente"
    (s0, y0), (s1, y1) = RUN_FRONT_PATH if front else RUN_HIND_PATH
    if ph < s1:
        y, z = lerp(y0, y1, ph / s1), 0.0
    else:
        air = RUN_FRONT_AIR if front else RUN_HIND_AIR
        y = ease([(a, b) for a, b, _ in air], ph)
        z = ease([(a, c) for a, _, c in air], ph)
    return Vector((rest.x, rest.y + y, rest.z + z))

def correndo(t):
    P = A.new()
    p = (t / RUN_T) % 1.0
    w = 2 * math.pi * p
    # coluna: estica toda com as patas da frente lá na frente (fim da volta) e junta forte quando
    # as de trás vêm embaixo do peito (meio da volta)
    P["flex"] = loop_wave(p, RUN_FLEX)
    P["pos"] = Vector((0, 0, -0.03 + loop_wave(p, [(0.0, -0.015), (0.15, -0.05), (0.32, 0.012),
                                                    (0.46, 0.048), (0.62, 0.0), (0.92, 0.012)])))
    # a frente desce quando as patas da frente apoiam e sobe quando as de trás empurram
    P["pitch"] = loop_wave(p, [(0.0, -2), (0.15, -7), (0.35, -1), (0.6, 6), (0.82, 2)])
    P["roll"] = 1.2 * math.sin(w)
    for leg, off in RUN_PHASE.items():
        front = part(leg) == "frente"
        ph = (p - off) % 1.0
        P["legs"][leg].update(paw=run_paw(leg, ph),
                              tilt=loop_wave(ph, RUN_FRONT_TILT if front else RUN_HIND_TILT),
                              toe=loop_wave(ph, RUN_TOE))
    # cabeça esticada para a frente e estável: o pescoço desfaz a arfagem do tronco e a parte
    # da coluna que leva o peito
    # (o peito gira -flex com a coluna; o pescoço desfaz isso e a arfagem, e a cabeça fica
    # nivelada, com o focinho para a frente, como no cachorro da referência)
    P["neck"] = -50 - P["pitch"] + P["flex"]
    P["head"] = 20
    P["jaw"] = IDLE_JAW - 7 - 3 * math.sin(w)        # boca entreaberta, ofegando
    # orelhas deitadas para trás, sacudindo com o impacto das patas da frente (ação secundária)
    flap_ear = 28 + loop_wave(p - 0.06, [(0.0, 0), (0.15, 7), (0.32, -3), (0.6, 2), (0.85, -1)])
    P["ears"] = {".R": (flap_ear, -4), ".L": (flap_ear - 1.5, -4)}
    # a cauda sobe quando o corpo junta e abaixa quando ele estica, um pouco atrasada
    lag = loop_wave(p - 0.08, RUN_FLEX)
    P["tail"] = [-20 - 0.5 * lag, -6 - 0.3 * lag, -4 - 0.2 * lag]
    return P

# ---------- pulando: o bote ----------
# No vídeo (12:46 a 12:56) ele espreita com a cabeça baixa e as orelhas para a frente, agacha
# a traseira, salta em arco com as patas da frente encolhidas e as de trás esticadas, desce de
# focinho para baixo, pousa primeiro com as da frente e depois com as de trás, e se recompõe.
JUMP_T = 1.6
CROUCH, PUSH, PEAK, LAND_F, LAND_H, SETTLE = 0.3, 0.46, 0.66, 0.88, 1.0, 1.15

def pulando(t):
    P = parado(0.0)
    base = parado(0.0)
    rest = {leg: A.PAW_REST[leg] for leg in R.LEGS}
    def k(keys):
        return ease(keys, t)
    # tronco: abaixa (mais atrás), empurra, sobe no arco, desce de frente e se recompõe
    # antecipação: agacha fundo e segura um instante antes do empurrão; impacto: afunda ao
    # pousar, passa um pouco do ponto ao se erguer e assenta
    z = k([(0, base["pos"].z), (CROUCH, -0.12), (0.38, -0.13), (PUSH, 0.06), (PEAK, 0.44), (LAND_F, 0.1),
           (LAND_H, -0.06), (1.06, -0.09), (1.24, 0.012), (1.4, -0.004), (JUMP_T, base["pos"].z)])
    P["pos"] = Vector((0, 0, z))
    P["pitch"] = k([(0, base["pitch"]), (CROUCH, 9), (0.38, 10), (PUSH, 18), (0.56, 10), (PEAK, -6),
                    (0.8, -26), (LAND_F, -20), (LAND_H, -6), (1.06, -3), (1.24, 1), (JUMP_T, base["pitch"])])
    P["flex"] = k([(0, base["flex"]), (CROUCH, 8), (0.38, 9), (PUSH, -12), (PEAK, 8), (0.8, 12), (LAND_F, 4),
                   (LAND_H, 8), (1.06, 9), (1.24, 0), (JUMP_T, base["flex"])])
    P["roll"] = k([(0, base["roll"]), (CROUCH, 0), (JUMP_T, base["roll"])])
    # cabeça mirando a presa: baixa na espreita, focinho para baixo na descida
    P["neck"] = k([(0, base["neck"]), (CROUCH, -26), (PUSH, -36), (0.56, -34), (PEAK, -30), (LAND_F, -30),
                   (SETTLE, -24), (JUMP_T, base["neck"])])
    P["head"] = k([(0, base["head"]), (CROUCH, 6), (PUSH, -4), (PEAK, -14), (LAND_F, -8),
                   (SETTLE, 2), (JUMP_T, base["head"])])
    P["head_yaw"] = k([(0, base["head_yaw"]), (CROUCH, 0), (JUMP_T, base["head_yaw"])])
    P["head_roll"] = k([(0, base["head_roll"]), (CROUCH, 0), (JUMP_T, base["head_roll"])])
    P["jaw"] = k([(0, base["jaw"]), (PUSH, IDLE_JAW), (PEAK, 12), (LAND_F, 6), (SETTLE, 14),
                  (JUMP_T, base["jaw"])])
    ear = k([(0, 0), (CROUCH, -16), (PUSH, -6), (PEAK, 14), (LAND_F, -14), (1.0, 10), (1.14, -6),
             (1.3, 3), (JUMP_T, 0)])
    P["ears"] = {s: (base["ears"][s][0] + ear, base["ears"][s][1]) for s in (".R", ".L")}
    P["tail"] = [k([(0, base["tail"][0]), (CROUCH, 6), (PUSH, -12), (PEAK, -28), (LAND_F, -18),
                    (1.02, 12), (1.2, -5), (1.38, 4), (JUMP_T, base["tail"][0])]),
                 k([(0, base["tail"][1]), (PUSH, -4), (PEAK, -10), (LAND_F, -2), (JUMP_T, base["tail"][1])]),
                 k([(0, base["tail"][2]), (PUSH, -4), (PEAK, -8), (LAND_F, 4), (JUMP_T, base["tail"][2])])]
    P["tail_yaw"] = k([(0, base["tail_yaw"]), (CROUCH, 0), (JUMP_T, base["tail_yaw"])])
    # patas: no chão até o empurrão; no ar presas ao corpo (as da frente encolhidas e depois
    # esticadas para a aterrissagem, as de trás esticadas para trás); pousam na posição do parado
    for leg in R.LEGS:
        front = part(leg) == "frente"
        L = P["legs"][leg]
        r = rest[leg]
        if front:
            lift_off, touch = PUSH - 0.04, LAND_F
            tuck = Vector((0, -0.08, 0.32))     # encolhidas sob o peito, no quadro do corpo
            reach = Vector((0, 0.16, 0.06))      # esticadas para a frente e para baixo
            air = [(lift_off, Vector()), (0.55, tuck), (PEAK, tuck * 0.6 + reach * 0.4), (0.8, reach)]
            tilts = [(0, 0), (lift_off, -10), (0.55, -95), (PEAK, -40), (0.8, 6), (touch, 4), (SETTLE, 0)]
        else:
            lift_off, touch = PUSH + 0.02, LAND_H
            back = Vector((0, -0.16, 0.06))      # esticadas para trás no empurrão
            fold = Vector((0, 0.02, 0.18))       # recolhidas sob a barriga para pousar
            air = [(lift_off, Vector()), (0.58, back), (PEAK, back * 0.5 + fold * 0.5), (0.9, fold)]
            tilts = [(0, 0), (CROUCH, 12), (lift_off - 0.04, -28), (0.58, -55), (PEAK, -45),
                     (0.9, -10), (touch, 4), (SETTLE, 0)]
        if t <= lift_off or t >= touch:
            L["paw"] = r.copy()
        else:
            # no ar: a pata segue o corpo, mais um deslocamento que vai e volta suavemente
            u = (t - lift_off) / (touch - lift_off)
            off = Vector((0, ease([(a, v.y) for a, v in air] + [(touch, 0.0)], t),
                          ease([(a, v.z) for a, v in air] + [(touch, 0.0)], t)))
            follow = body_point_paw(P, leg) + off
            blend = smooth(min(u, 1 - u) * 3)          # sai do chão e volta a ele sem salto
            L["paw"] = r.lerp(follow, blend)
            L["paw"].z = max(L["paw"].z, r.z)
        L["tilt"] = ease(tilts, t)
        L["toe"] = ease([(0, 0), (lift_off, 0), ((lift_off + touch) / 2, -30), (touch - 0.02, 4),
                         (touch + 0.06, 0)], t)
    return P

def body_point_paw(P, leg):
    """Onde a pata ficaria se seguisse o tronco a partir da pose de descanso."""
    return A.body_point(P, A.PAW_REST[leg], part(leg))
