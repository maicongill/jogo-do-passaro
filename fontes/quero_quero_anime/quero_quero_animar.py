## Monta o esqueleto do quero-quero, pinta os pesos e grava as sete animações (parado, andando,
## decolando, voando, subindo, planando e pousando) como ações separadas, prontas para o glb. Roda depois
## do quero_quero_bake_ao.py (o AO é calculado na pose do modelo) e antes do export.
import bpy, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quero_quero_rig as R
import quero_quero_anim as A
import quero_quero_clips as C

rig = R.build()
R.weights(rig)
A.setup(rig)
C.init(rig)
# a malha não precisa deformar enquanto grava: só os ossos importam
mods = [o.modifiers["Esqueleto"] for o in bpy.data.objects if "Esqueleto" in o.modifiers]
for m in mods:
    m.show_viewport = False
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
bpy.context.scene.render.fps = A.FPS
CLIPS = (("parado", C.IDLE_T, True), ("andando", C.WALK_T, True), ("decolando", C.TAKEOFF_T, False),
         ("voando", C.FLAP_T, True), ("planando", C.GLIDE_T, True), ("pousando", C.LAND_T, False),
         ("subindo", C.CLIMB_T, True))
for name, seconds, loop in CLIPS:
    A.bake(rig, name, getattr(C, name), seconds, loop)
for m in mods:
    m.show_viewport = True
A.apply(rig, C.parado(0.0))
bpy.ops.wm.save_mainfile()
print("ANIMACOES", [(n, round(s, 3), l) for n, s, l in CLIPS])
