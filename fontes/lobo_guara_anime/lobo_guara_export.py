## Exporta o lobo-guará para a Godot: seis nós (corpo, boca, olhos, orelhas, pernas e cauda)
## presos ao esqueleto, normais suaves, AO em COLOR_0, materiais simples por cor (o glTF não
## leva o shader toon do Blender) e as quatro animações do lobo_guara_animar.py. Só os ossos que
## deformam vão; o IK das pernas já está gravado nas animações. O chão, o sol e a câmera ficam
## de fora. Mesmo esquema do quero_quero_export.py.
import bpy
OUT = "/var/mnt/HD/Godot/jogo do passaro/models/lobo_guara_anime.glb"
PARTS = ("LoboGuara_Corpo", "LoboGuara_Boca", "LoboGuara_Olhos", "LoboGuara_Orelhas",
         "LoboGuara_Pernas", "LoboGuara_Cauda")

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

# Material toon -> (material de importação, tom da rampa onde a luz bate de frente, em sRGB).
COLORS = {
    "lobo_laranja": ("LoboGuara_Laranja", (0.90, 0.50, 0.24)),
    "lobo_preto": ("LoboGuara_Preto", (0.14, 0.12, 0.17)),
    "lobo_branco": ("LoboGuara_Branco", (0.98, 0.95, 0.90)),
    "lobo_focinho": ("LoboGuara_Focinho", (0.56, 0.35, 0.25)),
    "lobo_boca": ("LoboGuara_Boca", (0.74, 0.30, 0.36)),
    "lobo_lingua": ("LoboGuara_Lingua", (0.97, 0.62, 0.64)),
    "lobo_dente": ("LoboGuara_Dente", (1.00, 0.98, 0.93)),
    "lobo_ambar": ("LoboGuara_Ambar", (0.95, 0.70, 0.25)),
    "lobo_pupila": ("LoboGuara_Pupila", (0.03, 0.03, 0.05)),
}

def simple_material(name, color):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = lin(*color)
    bsdf.inputs["Roughness"].default_value = 1.0
    nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    return mat

simple = {toon: simple_material(*spec) for toon, spec in COLORS.items()}
parts = [bpy.data.objects[n] for n in PARTS]
toon_slots = [list(p.data.materials) for p in parts]
for p in parts:
    for i, m in enumerate(p.data.materials):
        p.data.materials[i] = simple[m.name]
for o in bpy.context.view_layer.objects:
    o.select_set(False)
rig = bpy.data.objects["LoboGuara"]
for p in parts + [rig]:
    p.select_set(True)
bpy.context.view_layer.objects.active = rig
try:
    ret = bpy.ops.export_scene.gltf(
        filepath=OUT, export_format='GLB', use_selection=True, export_apply=True,
        export_normals=True, export_texcoords=True, export_materials='EXPORT',
        export_vertex_color='ACTIVE', export_cameras=False, export_lights=False,
        export_skins=True, export_def_bones=True, export_animations=True,
        export_animation_mode='ACTIONS', export_force_sampling=True, export_frame_step=1,
        export_reset_pose_bones=True, export_optimize_animation_size=False)
finally:
    for p, slots in zip(parts, toon_slots):
        for i, m in enumerate(slots):
            p.data.materials[i] = m
    for m in simple.values():
        bpy.data.materials.remove(m)
print(ret)
bpy.ops.wm.save_mainfile()
