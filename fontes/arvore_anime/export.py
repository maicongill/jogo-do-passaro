## Exporta a árvore aberta para models/, com o mesmo nome do .blend (arvore_anime_2.blend vira
## arvore_anime_2.glb).
import bpy, numpy as np
leaves = bpy.data.objects["Arvore_Folhas"]; wood = bpy.data.objects["Arvore_Galhos"]
dg = bpy.context.evaluated_depsgraph_get()
ev = leaves.evaluated_get(dg).to_mesh()
info = {"uv": [u.name for u in ev.uv_layers], "colors": [c.name for c in ev.color_attributes],
        "verts": len(ev.vertices), "faces": len(ev.polygons)}
leaves.evaluated_get(dg).to_mesh_clear()
for o in bpy.context.view_layer.objects: o.select_set(False)
leaves.select_set(True); wood.select_set(True)
bpy.context.view_layer.objects.active = leaves
ret = bpy.ops.export_scene.gltf(
    filepath="/var/mnt/HD/Godot/jogo do passaro/models/" + bpy.path.basename(bpy.data.filepath).replace(".blend", ".glb"), export_format='GLB',
    use_selection=True, export_apply=True, export_normals=True, export_texcoords=True,
    export_materials='NONE', export_vertex_color='ACTIVE',
    export_active_vertex_color_when_no_material=True, export_cameras=False, export_lights=False)
print(ret, info)
bpy.ops.wm.save_mainfile()
