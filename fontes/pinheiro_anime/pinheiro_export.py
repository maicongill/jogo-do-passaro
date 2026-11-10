## Exporta o pinheiro para a Godot pronto para usar: malhas aplicadas, normais esféricas,
## AO em COLOR_0 e um material simples por parte (glTF não leva o shader toon do Blender).
## Folhas: textura de agulhas embutida, recorte por alpha (MASK 0.5), dois lados.
import bpy
OUT = "/var/mnt/HD/Godot/jogo do passaro/models/pinheiro_anime.glb"
leaves = bpy.data.objects["Pinheiro_Folhas"]; wood = bpy.data.objects["Pinheiro_Galhos"]

def lin(r, g, b):
    f = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (f(r), f(g), f(b), 1.0)

def export_material(name, color, image=None):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 1.0
    nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    if image is None:
        bsdf.inputs["Base Color"].default_value = color
        return mat
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = image
    mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = 'RGBA'; mix.blend_type = 'MULTIPLY'
    mix.inputs[0].default_value = 1.0
    a_col = next(s for s in mix.inputs if s.identifier == "A_Color")
    b_col = next(s for s in mix.inputs if s.identifier == "B_Color")
    res = next(s for s in mix.outputs if s.identifier == "Result_Color")
    nt.links.new(tex.outputs["Color"], a_col); b_col.default_value = color
    nt.links.new(res, bsdf.inputs["Base Color"])
    cut = nt.nodes.new("ShaderNodeMath"); cut.operation = 'ROUND'    # vira alphaMode MASK
    nt.links.new(tex.outputs["Alpha"], cut.inputs[0])
    nt.links.new(cut.outputs[0], bsdf.inputs["Alpha"])
    mat.use_backface_culling = False
    return mat

# troca os materiais toon pelos de exportação só durante a exportação
toon_leaf = leaves.data.materials[0]; toon_wood = wood.data.materials[0]
leaves.data.materials[0] = export_material("Pinheiro_Agulhas", lin(0.18, 0.49, 0.33), bpy.data.images["agulhas_pincelada"])
wood.data.materials[0] = export_material("Pinheiro_Casca", lin(0.27, 0.17, 0.13))
for o in bpy.context.view_layer.objects: o.select_set(False)
leaves.select_set(True); wood.select_set(True)
bpy.context.view_layer.objects.active = leaves
try:
    ret = bpy.ops.export_scene.gltf(
        filepath=OUT, export_format='GLB', use_selection=True, export_apply=True,
        export_normals=True, export_texcoords=True, export_materials='EXPORT',
        export_image_format='AUTO', export_vertex_color='ACTIVE',
        export_cameras=False, export_lights=False)
finally:
    leaves.data.materials[0] = toon_leaf; wood.data.materials[0] = toon_wood
print(ret)
bpy.ops.wm.save_mainfile()
