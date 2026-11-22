## Exporta o monte de pedras aberto para a Godot pronto para usar: um nó por pedra, faces planas,
## AO em COLOR_0 e um material simples (o glTF não leva o shader toon do Blender). O glb tem o
## nome do .blend (pedras_anime_2.blend vira models/pedras_anime_2.glb).
import bpy
OUT = ("/var/mnt/HD/Godot/jogo do passaro/models/"
       + bpy.path.basename(bpy.data.filepath).replace(".blend", ".glb"))
NAMES = tuple(o.name for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith("Pedra"))

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

mat = bpy.data.materials.get("Pedra") or bpy.data.materials.new("Pedra")
mat.use_nodes = True
nt = mat.node_tree
for n in list(nt.nodes):
    nt.nodes.remove(n)
out = nt.nodes.new("ShaderNodeOutputMaterial")
bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
bsdf.inputs["Base Color"].default_value = lin(0.58, 0.62, 0.70)
bsdf.inputs["Roughness"].default_value = 1.0
nt.links.new(bsdf.outputs[0], out.inputs["Surface"])

rocks = [bpy.data.objects[n] for n in NAMES]
toon = [r.data.materials[0] for r in rocks]
for r in rocks:
    r.data.materials[0] = mat
for o in bpy.context.view_layer.objects:
    o.select_set(False)
for r in rocks:
    r.select_set(True)
bpy.context.view_layer.objects.active = rocks[0]
try:
    ret = bpy.ops.export_scene.gltf(
        filepath=OUT, export_format='GLB', use_selection=True, export_apply=True,
        export_normals=True, export_texcoords=True, export_materials='EXPORT',
        export_vertex_color='ACTIVE', export_cameras=False, export_lights=False)
finally:
    for r, m in zip(rocks, toon):
        r.data.materials[0] = m
print(ret)
bpy.ops.wm.save_mainfile()
