## Poses do quero-quero, montadas por direção no mundo (lado direito, +X) e espelhadas para o
## esquerdo. Cada pose é uma função que mexe no rig; a animação grava as rotações locais.
import bpy, math
from mathutils import Vector, Matrix, Quaternion, Euler

SIDES = ((".R", 1), (".L", -1))

def V(*a):
    return Vector(a)

def upd():
    bpy.context.view_layer.update()

def reset(rig):
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)
    upd()

def rot(rig, name, x=0.0, y=0.0, z=0.0):
    """Rotação local extra, em graus, nos eixos do osso (X = arfagem do tronco)."""
    pb = rig.pose.bones[name]
    q = Euler((math.radians(x), math.radians(y), math.radians(z)), 'XYZ').to_quaternion()
    pb.rotation_quaternion = pb.rotation_quaternion @ q

def mirror(v, sx):
    return Vector((v.x * sx, v.y, v.z))

def aim(rig, name, direction, up, scale=1.0, offset=(0, 0, 0)):
    """Aponta o osso (eixo Y) para `direction` com o eixo Z o mais perto possível de `up`,
    no espaço do mundo, mantendo a cabeça onde o pai a deixa."""
    pb = rig.pose.bones[name]
    y = Vector(direction).normalized()
    z = Vector(up)
    z = (z - y * z.dot(y)).normalized()
    x = y.cross(z)
    m = (Matrix((x, y, z)).transposed() * scale).to_4x4()
    m.translation = pb.head + Vector(offset)
    pb.matrix = m
    upd()

def aim_side(rig, base, sx, direction, up, scale=1.0, offset=(0, 0, 0)):
    aim(rig, base + (".R" if sx > 0 else ".L"), mirror(V(*direction), sx), mirror(V(*up), sx), scale,
        mirror(V(*offset), sx))

def foot(rig, sx, pos, pitch=0.0):
    """Alvo do pé no mundo e inclinação dos dedos (graus, + levanta a ponta)."""
    s = ".R" if sx > 0 else ".L"
    pb = rig.pose.bones["alvo_pe" + s]
    rest = rig.data.bones["alvo_pe" + s].head_local
    pb.location = Vector(pos) - rest   # osso sem rotação de descanso: local = mundo
    pb.rotation_quaternion = Euler((math.radians(pitch), 0, 0)).to_quaternion()

# ---------- asas ----------
# Dobra da asa fechada, lado direito no mundo. Cada pena aponta para trás, afinando junto com o
# corpo, e cada camada fica um pouco mais para fora que a de baixo.
FOLD_LAYER_OUT = {1: 0.0, 2: 0.007, 3: 0.014}
FOLD_FEATHER = {   # prefixo: (direção em função do índice k, normal da face de cima)
    "terciaria": (lambda k: (-0.30, -1.0, -0.02 + 0.02 * k), (0.4, 0.0, 1.0)),
    "secundaria": (lambda k: (-0.30, -1.0, -0.16 + 0.015 * k), (0.9, 0.0, 1.0)),
    "primaria": (lambda k: (-0.38 + 0.015 * k, -1.0, -0.24 + 0.01 * k), (0.8, 0.0, 1.0)),
    "coberteira_grande": (lambda k: (-0.22, -1.0, -0.05 + 0.015 * k), (0.9, 0.0, 1.0)),
    "coberteira_primaria": (lambda k: (-0.30, -1.0, -0.2 + 0.015 * k), (0.9, 0.0, 1.0)),
    "coberteira_pequena": (lambda k: (-0.14, -1.0, -0.14 + 0.01 * k), (1.0, 0.0, 0.7)),
}

def wing_folded(rig, sx):
    """Asa fechada como a de um pássaro de verdade: o úmero vai para trás e para baixo junto ao
    corpo, o antebraço volta para a frente ao lado dele e a mão vai de novo para trás (dobra em
    Z, tudo no plano da asa, face de cima para fora). As penas giram na raiz e deitam para trás
    em camadas: pequenas coberteiras por fora, grandes coberteiras e depois as rêmiges."""
    from quero_quero_asa import FEATHERS
    n = (1.0, 0.0, 0.8)
    aim_side(rig, "umero", sx, (0.7, -1.0, -0.35), n)
    aim_side(rig, "antebraco", sx, (0.1, 1.0, 0.1), n)
    aim_side(rig, "mao", sx, (0.05, -1.0, -0.1), n)
    for f in FEATHERS:
        prefix = f["name"].rstrip("0123456789")
        k = int(f["name"][len(prefix):])
        direction, up = FOLD_FEATHER[prefix]
        out = V(*up).normalized() * FOLD_LAYER_OUT[f["layer"]]
        aim_side(rig, f["name"], sx, direction(k), up, offset=tuple(out))
