## Monta o personagem do jogador com as quatro peças geradas no Tripo (pasta origem/): junta a
## cabeça com o corpo e veste a roupa e as botas. As peças vieram cada uma numa escala, então
## cada encaixe é medido nas próprias malhas:
## - cabeça: escalada pela largura do pescoço até bater com o pescoço do corpo, sem o pedaço de
##   ombro que veio embaixo dela, e unida ao corpo numa malha só;
## - roupa: colarinho na base do pescoço e barra da calça no tornozelo; as mangas vieram caídas e
##   o corpo está em T, então elas sobem girando no ombro;
## - botas: o par é separado e cada bota vai para o seu pé, no comprimento do pé e inclinada
##   como a canela.
## No fim tudo vai para 1,65 m, de frente para +Y (vira -Z na Godot) e pisando em z = 0.
## Rodar: blender -b --python jogador_montar.py
import bpy, math, os
import bmesh
import numpy as np
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "origem")
BLEND = os.path.join(HERE, "jogador_montado.blend")
HEIGHT = 1.65

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)
for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.cameras, bpy.data.lights):
    for d in list(coll):
        coll.remove(d)
sc = bpy.context.scene

def load(name, path):
    bpy.ops.wm.obj_import(filepath=os.path.join(SRC, path))
    ob = bpy.context.selected_objects[0]
    ob.name = name
    # o importador gira 90° em X; aplica para trabalhar com as coordenadas reais
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return ob

def verts(ob):
    return np.array([tuple(v.co) for v in ob.data.vertices])

def transform(ob, m):
    ob.data.transform(m)
    ob.data.update()

def slab(P, z, half):
    return P[np.abs(P[:, 2] - z) < half]

body = load("Jogador_Corpo", "tronco/tronco.obj")
head = load("Cabeca", "cabeça/anime_boy_3d_model.obj")
clothes = load("Jogador_Roupa", "roupa/roupa.obj")
boots = load("Jogador_Botas", "botas/botas.obj")

# ---------- medidas do corpo (sem cabeça, em pose T, de frente para -Y) ----------
B = verts(body)
neck_top = B[:, 2].max()
neck = slab(B, neck_top - 0.015, 0.006)
neck_c = Vector((neck[:, 0].mean(), (neck[:, 1].min() + neck[:, 1].max()) / 2, neck_top - 0.015))
neck_half = (neck[:, 0].max() - neck[:, 0].min()) / 2
feet = {}
for sx in (1, -1):
    f = B[(B[:, 2] < 0.03) & (B[:, 0] * sx > 0.02)]
    shin_lo = slab(B[B[:, 0] * sx > 0.02], 0.12, 0.01)
    shin_hi = slab(B[B[:, 0] * sx > 0.02], 0.32, 0.01)
    feet[sx] = dict(center=Vector((f[:, 0].mean(), (f[:, 1].min() + f[:, 1].max()) / 2, 0.0)),
                    length=f[:, 1].max() - f[:, 1].min(),
                    shin=Vector(shin_hi.mean(axis=0)) - Vector(shin_lo.mean(axis=0)))
# base do pescoço: a primeira fatia, descendo do topo, que já é bem mais larga que o pescoço
neck_base = neck_top
for z in np.arange(neck_top - 0.01, neck_top - 0.15, -0.004):
    s = slab(B, z, 0.003)
    if len(s) and (s[:, 0].max() - s[:, 0].min()) / 2 > neck_half * 2.2:
        neck_base = z
        break
ankle = 0.07
print("CORPO pescoço", tuple(round(x, 4) for x in neck_c), "meia largura", round(neck_half, 4),
      "base do pescoço", round(neck_base, 4))

# ---------- cabeça: escala pelo pescoço, sem o ombro de baixo ----------
H = verts(head)
# Nesta malha o pescoço vai da altura 0,17 à 0,23 (acima, o cabelo da nuca entra nas fatias;
# abaixo começa o pedaço de ombro). A malha é esparsa ali, então a largura é a mediana das fatias.
NECK_ZS = np.arange(0.17, 0.235, 0.01)
halves, centers = [], []
for z in NECK_ZS:
    s = slab(H, z, 0.006)
    assert len(s) >= 8, "fatia do pescoço da cabeça com poucos vértices em z=%.2f" % z
    halves.append((s[:, 0].max() - s[:, 0].min()) / 2)
    centers.append(((s[:, 0].max() + s[:, 0].min()) / 2, (s[:, 1].min() + s[:, 1].max()) / 2))
head_neck_z = 0.2
head_neck_half = float(np.median(halves))
head_neck_c = Vector((float(np.median([c[0] for c in centers])), float(np.median([c[1] for c in centers])), head_neck_z))
k = neck_half / head_neck_half                 # o pescoço da cabeça com a largura do pescoço do corpo
# corta o ombro que veio embaixo do pescoço
bm = bmesh.new(); bm.from_mesh(head.data)
cut = 0.15
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < cut], context='VERTS')
bm.to_mesh(head.data); bm.free()
transform(head, Matrix.Translation(neck_c) @ Matrix.Scale(k, 4) @ Matrix.Translation(-head_neck_c))
print("CABECA pescoço em", round(head_neck_z, 3), "meia largura", round(head_neck_half, 4), "escala", round(k, 4))

# une cabeça e corpo numa malha só
for o in bpy.context.view_layer.objects:
    o.select_set(False)
head.select_set(True); body.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()

# ---------- roupa: colarinho na base do pescoço, barra no tornozelo ----------
C = verts(clothes)
c_top, c_bottom = C[:, 2].max(), C[:, 2].min()
kc = (neck_base - ankle) / (c_top - c_bottom)
chest_z = neck_base - 0.16
body_chest = slab(B[np.abs(B[:, 0]) < 0.1], chest_z, 0.01)
c_chest = slab(C[np.abs(C[:, 0]) < 10], c_bottom + (chest_z - ankle) / kc, 1.0)
dy = (body_chest[:, 1].min() + body_chest[:, 1].max()) / 2 - (c_chest[:, 1].min() + c_chest[:, 1].max()) / 2 * kc
transform(clothes, Matrix.Translation((0, dy, ankle)) @ Matrix.Scale(kc, 4) @ Matrix.Translation((0, 0, -c_bottom)))

def arm_angle(P, sx, x0, x1, zmin):
    """Ângulo (em XZ) do eixo do braço ou da manga entre x0 e x1, medido pelos centros das fatias."""
    pts = []
    for x in (x0, x1):
        s = P[(np.abs(P[:, 0] * sx - x) < 0.01) & (P[:, 2] > zmin)]
        pts.append(Vector(s.mean(axis=0)))
    d = pts[1] - pts[0]
    return math.atan2(d.z, abs(d.x)), pts[0]

C = verts(clothes)
B2 = B                                          # o braço medido no corpo, antes de entrar a cabeça
bm = bmesh.new(); bm.from_mesh(clothes.data)
for sx in (1, -1):
    sleeve, s0 = arm_angle(C, sx, 0.16, 0.22, neck_base - 0.35)
    arm, a0 = arm_angle(B2, sx, 0.2, 0.28, neck_base - 0.2)
    lift = arm - sleeve
    # gira em volta do ponto do eixo da manga junto do ombro; depois o eixo da manga, já no
    # ângulo do braço, sobe ou desce até o eixo do braço
    pivot = Vector((0.11 * sx, s0.y, s0.z + (0.11 - 0.16) * math.tan(sleeve)))
    arm_z = a0.z + (0.11 - 0.2) * math.tan(arm)
    rot = Matrix.Rotation(-lift * sx, 3, 'Y')
    for v in bm.verts:
        ax = v.co.x * sx
        if ax < 0.08 or v.co.z < neck_base - 0.32:
            continue
        w = max(0.0, min(1.0, (ax - 0.08) / 0.07))
        w = w * w * (3 - 2 * w)
        target = pivot + rot @ (v.co - pivot) + Vector((0, 0, arm_z - pivot.z))
        v.co = v.co.lerp(target, w)
    print("MANGA", sx, "manga", round(math.degrees(sleeve), 1), "braço", round(math.degrees(arm), 1))
bm.to_mesh(clothes.data); bm.free()
print("ROUPA escala", round(kc, 6))

# ---------- botas: cada uma no seu pé ----------
bm = bmesh.new(); bm.from_mesh(boots.data)
T = np.array([tuple(v.co) for v in bm.verts])
soles = {}
for sx in (1, -1):
    s = T[(T[:, 2] < 2.0) & (T[:, 0] * sx > 0)]
    soles[sx] = dict(center=Vector((s[:, 0].mean(), (s[:, 1].min() + s[:, 1].max()) / 2, 0.0)),
                     length=s[:, 1].max() - s[:, 1].min())
kb = np.mean([feet[sx]["length"] for sx in (1, -1)]) * 1.18 / np.mean([soles[sx]["length"] for sx in (1, -1)])
for v in bm.verts:
    sx = 1 if v.co.x > 0 else -1
    shin = feet[sx]["shin"]
    tilt = math.atan2(shin.x, shin.z)          # a canela abre para o lado (pose em A nas pernas)
    local = (v.co - soles[sx]["center"]) * kb
    local = Matrix.Rotation(tilt, 3, 'Y') @ local
    v.co = feet[sx]["center"] + local
bm.to_mesh(boots.data); bm.free()
print("BOTAS escala", round(kb, 6))

# ---------- calça enfiada na bota ----------
# O cano não é redondo, então ele é medido na direção de cada vértice da calça: um raio sai do
# eixo da perna até a parede de dentro do cano, e a calça fica um pouco antes dela. Logo acima
# da boca do cano a calça volta ao normal, um pouco estufada.
from mathutils.bvhtree import BVHTree
Tb = verts(boots)
boot_top = Tb[:, 2].max()
TUCK = 0.8                                      # fração da distância até a parede do cano
boot_tree = BVHTree.FromObject(boots, bpy.context.evaluated_depsgraph_get())
def leg_axis(sx, z):
    s = slab(B[B[:, 0] * sx > 0.02], z, 0.008)
    return Vector((s[:, 0].mean(), s[:, 1].mean(), z))
bm = bmesh.new(); bm.from_mesh(clothes.data)
for v in bm.verts:
    if v.co.z > boot_top + 0.04 or abs(v.co.x) > 0.3:
        continue
    sx = 1 if v.co.x > 0 else -1
    axis = leg_axis(sx, max(min(v.co.z, boot_top - 0.02), 0.1))
    d = Vector((v.co.x - axis.x, v.co.y - axis.y, 0))
    if d.length < 1e-6:
        continue
    # acima da boca do cano usa a parede logo abaixo da dobra, onde o cano é fechado
    hit, _, _, wall = boot_tree.ray_cast(Vector((axis.x, axis.y, min(v.co.z, boot_top - 0.04))), d.normalized(), 0.3)
    assert hit is not None, "o raio da calça não achou o cano da bota em z=%.3f" % v.co.z
    limit = wall * TUCK
    if d.length <= limit:
        continue
    w = 1.0 if v.co.z < boot_top - 0.01 else 1 - (v.co.z - (boot_top - 0.01)) / 0.05
    w = max(0.0, min(1.0, w))
    v.co += -d.normalized() * (d.length - limit) * w
bm.to_mesh(clothes.data); bm.free()
print("CALCA enfiada até", round(boot_top, 3))

# ---------- pele escondida pela roupa ----------
# O corpo é mais musculoso que a roupa e as malhas geradas são irregulares, então deformar o
# corpo para caber nela deixa amassados. Em vez disso o corpo vestido perde a pele que fica
# totalmente coberta: um raio que sai do vértice pela normal bate no tecido ou na bota logo à
# frente. Abaixo da boca do cano o corpo está sempre dentro da bota. O corpo inteiro fica
# guardado, oculto, em Jogador_Corpo_Completo, para outras roupas.
REACH = 0.14
INSET = 0.04                                    # o raio parte de dentro: pega a pele que já furou o tecido
dg = bpy.context.evaluated_depsgraph_get()
covers = [BVHTree.FromObject(clothes, dg), BVHTree.FromObject(boots, dg)]
body = bpy.data.objects["Jogador_Corpo"]
full = body.copy(); full.data = body.data.copy(); full.name = "Jogador_Corpo_Completo"
sc.collection.objects.link(full)
full.hide_render = True; full.hide_set(True)
bm = bmesh.new(); bm.from_mesh(body.data)
bm.normal_update()
def covered(v):
    if v.co.z > neck_base:
        return False                            # cabeça e pescoço sempre à mostra
    if v.co.z < boot_top - 0.01:
        return True
    start = v.co - v.normal * INSET
    return any(t.ray_cast(start, v.normal, REACH)[0] is not None for t in covers)
hidden = {v for v in bm.verts if covered(v)}
# só some a face com todos os vértices cobertos; a borda fica, por baixo do tecido
gone = [f for f in bm.faces if all(v in hidden for v in f.verts)]
bmesh.ops.delete(bm, geom=gone, context='FACES')
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
bm.to_mesh(body.data); bm.free()
print("CORPO sem a pele coberta:", len(gone), "faces")

# ---------- escala final, de frente para +Y ----------
parts = [bpy.data.objects[n] for n in ("Jogador_Corpo", "Jogador_Roupa", "Jogador_Botas",
                                     "Jogador_Corpo_Completo")]
top = max(max((v.co.z for v in o.data.vertices)) for o in parts)
final = Matrix.Rotation(math.pi, 4, 'Z') @ Matrix.Scale(HEIGHT / top, 4)
for o in parts:
    transform(o, final)
    for p in o.data.polygons:
        p.use_smooth = True

bpy.ops.wm.save_as_mainfile(filepath=BLEND)
print("PRONTO", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in parts},
      "altura", round(max(max(v.co.z for v in o.data.vertices) for o in parts), 3))
