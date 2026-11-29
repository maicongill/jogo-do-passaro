## Exporta o machado de madeira para a Godot pronto para usar: três nós (cabo, lâmina e amarra),
## normais suaves, AO em COLOR_0 e materiais simples (o glTF não leva o shader toon do Blender).
## O chão, o sol e a câmera ficam de fora.
## Rodar: blender -b machado_madeira.blend --python machado_export.py
import bpy
OUT = "/var/mnt/HD/Godot/jogo do passaro/models/machado_madeira.glb"
PARTS = ("Machado_Cabo", "Machado_Lamina", "Machado_Amarra")

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

# Material toon -> (material de importação, tom da rampa onde a luz bate de frente, em sRGB).
COLORS = {
    "machado_cabo": ("Machado_Cabo", (0.85, 0.62, 0.40)),
    "machado_cabeca": ("Machado_Lamina", (0.68, 0.42, 0.26)),
    "machado_corda": ("Machado_Corda", (0.90, 0.81, 0.62)),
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
for p in parts:
    p.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
try:
    ret = bpy.ops.export_scene.gltf(
        filepath=OUT, export_format='GLB', use_selection=True, export_apply=True,
        export_normals=True, export_texcoords=True, export_materials='EXPORT',
        export_vertex_color='ACTIVE', export_cameras=False, export_lights=False)
finally:
    for p, slots in zip(parts, toon_slots):
        for i, m in enumerate(slots):
            p.data.materials[i] = m
    for m in simple.values():
        bpy.data.materials.remove(m)
print(ret)
bpy.ops.wm.save_mainfile()
