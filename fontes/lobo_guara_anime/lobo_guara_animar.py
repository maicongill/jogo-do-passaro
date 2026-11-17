## Monta o esqueleto do lobo-guará, pinta os pesos e grava as quatro animações (parado,
## andando, correndo e pulando) como ações separadas, prontas para o glb. Roda depois do
## lobo_guara_bake_ao.py (o AO é calculado na pose do modelo) e antes do export.
import bpy, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lobo_guara_rig as R
import lobo_guara_anim as A
import lobo_guara_clips as C

rig = R.build()
R.weights(rig)
# a malha não precisa deformar enquanto grava: só os ossos importam
mods = [o.modifiers["Esqueleto"] for o in bpy.data.objects if "Esqueleto" in o.modifiers]
for m in mods:
    m.show_viewport = False
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
bpy.context.scene.render.fps = A.FPS
CLIPS = (("parado", C.IDLE_T, True), ("andando", C.WALK_T, True), ("correndo", C.RUN_T, True),
         ("pulando", C.JUMP_T, False))
for name, seconds, loop in CLIPS:
    A.bake(rig, name, getattr(C, name), seconds, loop)
for m in mods:
    m.show_viewport = True
A.apply(rig, C.parado(0.0))
bpy.ops.wm.save_mainfile()
print("ANIMACOES", [(n, round(s, 3), l) for n, s, l in CLIPS])
