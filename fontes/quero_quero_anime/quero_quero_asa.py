## Asa do quero-quero, compartilhada pelo modelo (quero_quero_anime.py) e pelo esqueleto
## (quero_quero_rig.py). A asa é um braço (úmero, antebraço e mão) com penas soltas em três
## camadas, como numa asa de verdade:
##   1. rêmiges: as penas longas (terciárias no úmero, secundárias no antebraço, primárias na mão);
##   2. grandes coberteiras: cobrem a base das rêmiges (a ponta branca faz a barra branca);
##   3. pequenas coberteiras: cobrem o braço e formam o bordo de ataque (o ombro bronze).
## Cada pena é uma placa rígida presa a um osso próprio. Assim a asa dobra em Z sem amassar:
## o braço dobra e as penas giram na raiz e se empilham.
## Quadro local da asa: envergadura +X, corda para trás -Y, face de cima +Z, em metros antes de
## WING_SCALE. `wing_xf` leva para o mundo, já erguida como no modelo.
import math
from mathutils import Vector, Matrix

WING_SCALE = 1.2
SHOULDER = Vector((0.07, 0.06, 0.675))
PIVOT = Vector((0.045, SHOULDER.y, SHOULDER.z - 0.01))   # junta do ombro, dentro do corpo

# juntas ao longo do bordo de ataque (x local)
ELBOW_X, WRIST_X, HAND_X = 0.11, 0.25, 0.42

def wing_xf(mirror):
    xf = (Matrix.Translation(PIVOT)
          @ Matrix.Scale(WING_SCALE, 4)
          @ Matrix.Rotation(math.radians(-18), 4, 'Z')         # pontas um pouco para trás
          @ Matrix.Rotation(math.radians(-62), 4, 'Y')         # erguida
          @ Matrix.Rotation(math.radians(62), 4, 'X'))         # a asa fica de frente
    if mirror:
        xf = Matrix.Scale(-1, 4, (1, 0, 0)) @ xf
    return xf

def segment(x):
    return "umero" if x < ELBOW_X else "antebraco" if x < WRIST_X else "mao"

def _dir(angle):
    """Direção no plano da asa: 0° = para fora (+X), 90° = para trás (-Y)."""
    a = math.radians(angle)
    return Vector((math.cos(a), -math.sin(a), 0.0))

# cores: (cima, baixo) por trecho da pena ao longo do comprimento (u de 0 na raiz a 1 na ponta)
def _two(base, tip, cut):
    return lambda u: base if u < cut else tip

FEATHERS = []   # cada pena: nome, camada, raiz, direção, comprimento, largura, z, cor de cima, de baixo

def _add(name, layer, root, angle, length, width, top, bottom):
    z = {1: 0.0, 2: 0.006, 3: 0.012}[layer]
    FEATHERS.append(dict(name=name, layer=layer, root=Vector((root[0], root[1], 0.0)), dir=_dir(angle),
                         length=length, width=width, z=z, top=top, bottom=bottom,
                         segment=segment(root[0])))

# 1. rêmiges
for k in range(3):        # terciárias: oliva, por cima do dorso quando a asa fecha
    _add(f"terciaria{k}", 1, (0.025 + 0.03 * k, -0.02), 100 - 3 * k, 0.17 + 0.01 * k, 0.055,
         _two("oliva", "oliva", 1), _two("branco", "branco", 1))
for k in range(6):        # secundárias: base branca, ponta preta
    _add(f"secundaria{k}", 1, (0.115 + 0.026 * k, -0.02), 92 - 3 * k, 0.18, 0.048,
         _two("branco", "preto", 0.45), _two("branco", "preto", 0.6))
PRIMARY_LEN = (0.25, 0.28, 0.31, 0.34, 0.36, 0.37, 0.35)
for k in range(7):        # primárias: pretas, abrem em leque a partir da mão
    _add(f"primaria{k}", 1, (0.255 + 0.024 * k, -0.02 + 0.004 * k), 72 - 10 * k, PRIMARY_LEN[k], 0.055,
         _two("preto", "preto", 1), _two("preto", "preto", 1))
# 2. grandes coberteiras
for k in range(6):        # das secundárias: oliva com a ponta branca (a barra branca da asa)
    _add(f"coberteira_grande{k}", 2, (0.115 + 0.026 * k, -0.006), 92 - 3 * k, 0.13, 0.056,
         _two("oliva", "branco", 0.72), _two("branco", "branco", 1))
for k in range(4):        # das primárias: pretas
    _add(f"coberteira_primaria{k}", 2, (0.262 + 0.034 * k, -0.006), 70 - 12 * k, 0.13, 0.056,
         _two("preto", "preto", 1), _two("branco", "branco", 1))
# 3. pequenas coberteiras: bronze no ombro e no antebraço, oliva na mão
for k in range(8):
    x = 0.012 + 0.05 * k
    _add(f"coberteira_pequena{k}", 3, (x, 0.012), 95 - 6 * k, 0.13 if x < WRIST_X else 0.1, 0.07,
         _two("bronze" if x < 0.2 else "oliva", "oliva", 0.75), _two("branco", "branco", 1))

def feather_bone(f):
    """Cabeça e cauda do osso da pena, no quadro local."""
    return f["root"], f["root"] + f["dir"] * f["length"] * 0.9
