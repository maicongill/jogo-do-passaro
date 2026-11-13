## Exporta a torre aberta para a Godot: nós Torre, Muralha e Escombros, faces planas, AO (com o
## tom de cada bloco) em COLOR_0 e dois materiais simples, Pedra e Musgo (o glTF não leva o
## shader toon do Blender). Sai em models/torre_anime.glb.
## Rodar: blender -b torre_anime.blend --python torre_export.py
import bpy
OUT = "/var/mnt/HD/Godot/jogo do passaro/models/torre_anime.glb"
PARTS = ("Torre", "Muralha", "Escombros")

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

def plain(name, color):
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

export_mats = [plain("Pedra", (0.67, 0.63, 0.60)), plain("Musgo", (0.38, 0.58, 0.26))]
obs = [bpy.data.objects[n] for n in PARTS]
toon = [list(o.data.materials) for o in obs]
for o in obs:
    for i, m in enumerate(export_mats):
        o.data.materials[i] = m
for o in bpy.context.view_layer.objects:
    o.select_set(False)
for o in obs:
    o.select_set(True)
bpy.context.view_layer.objects.active = obs[0]
try:
    ret = bpy.ops.export_scene.gltf(
        filepath=OUT, export_format='GLB', use_selection=True, export_apply=True,
        export_normals=True, export_texcoords=True, export_materials='EXPORT',
        export_vertex_color='ACTIVE', export_cameras=False, export_lights=False)
finally:
    for o, mats in zip(obs, toon):
        for i, m in enumerate(mats):
            o.data.materials[i] = m
print(ret)
bpy.ops.wm.save_mainfile()
