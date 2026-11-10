## Exporta o cacto para a Godot pronto para usar: quatro nós (corpo, espinhos, flor e miolo),
## normais suaves, AO em COLOR_0 e materiais simples (o glTF não leva o shader toon do Blender).
## O chão fica de fora.
import bpy
OUT = "/var/mnt/HD/Godot/jogo do passaro/models/cacto_anime.glb"

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

# Nó -> (material de importação, cor do tom do meio da rampa toon, em sRGB).
PARTS = {
    "Cacto_Corpo": ("Cacto", (0.38, 0.63, 0.36)),
    "Cacto_Espinhos": ("Cacto_Espinho", (0.95, 0.92, 0.80)),
    "Cacto_Flor": ("Cacto_Flor", (0.90, 0.47, 0.62)),
    "Cacto_Miolo": ("Cacto_Miolo", (1.0, 0.82, 0.32)),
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

parts = [bpy.data.objects[n] for n in PARTS]
toon = [p.data.materials[0] for p in parts]
for p in parts:
    p.data.materials[0] = simple_material(*PARTS[p.name])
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
    for p, m in zip(parts, toon):
        p.data.materials[0] = m
print(ret)
bpy.ops.wm.save_mainfile()
