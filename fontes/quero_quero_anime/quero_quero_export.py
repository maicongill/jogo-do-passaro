## Exporta o quero-quero para a Godot pronto para usar: seis nós (corpo, asas, bico, olhos,
## pernas e crista) presos ao esqueleto, normais suaves, AO em COLOR_0, materiais simples por cor
## (o glTF não leva o shader toon do Blender) e as seis animações do quero_quero_animar.py.
## Só os ossos que deformam vão; o IK das pernas já está gravado nas animações. O chão, o sol e a
## câmera ficam de fora.
import bpy
OUT = "/var/mnt/HD/Godot/jogo do passaro/models/quero_quero_anime.glb"
PARTS = ("QueroQuero_Corpo", "QueroQuero_Asas", "QueroQuero_Bico", "QueroQuero_Olhos",
         "QueroQuero_Pernas", "QueroQuero_Crista")

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

# Material toon -> (material de importação, tom da rampa onde a luz bate de frente, em sRGB).
COLORS = {
    "quero_branco": ("QueroQuero_Branco", (0.97, 0.96, 0.92)),
    "quero_cinza": ("QueroQuero_Cinza", (0.79, 0.79, 0.78)),
    "quero_preto": ("QueroQuero_Preto", (0.14, 0.14, 0.20)),
    "quero_oliva": ("QueroQuero_Oliva", (0.56, 0.53, 0.42)),
    "quero_bronze": ("QueroQuero_Bronze", (0.79, 0.53, 0.31)),
    "quero_vermelho": ("QueroQuero_Vermelho", (0.89, 0.44, 0.42)),
    "quero_bico": ("QueroQuero_Bico", (0.97, 0.56, 0.52)),
    "quero_pupila": ("QueroQuero_Pupila", (0.03, 0.03, 0.05)),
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
rig = bpy.data.objects["QueroQuero"]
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
