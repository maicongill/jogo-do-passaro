## Monta models/jogador.glb com as animações do Mixamo (origem/mixamo/*.fbx). Cada FBX traz a mesma
## malha do Tripo, já com o esqueleto do Mixamo, e uma animação "in place". A malha e o esqueleto
## saem do Idle; as animações são recortadas nas fases que o jogo usa (pular, no ar, aterrissar,
## golpe) e passam para o mesmo esqueleto.
## Nos pulos o quadril sobe com o corpo no ar. No jogo quem sobe é a cápsula (física), então a
## subida do quadril acima da altura de pé é tirada e fica só a pose (pernas, braços, tronco).
## Uso: blender -b --python jogador_mixamo.py  -> jogador.blend ao lado e models/jogador.glb.
import bpy
from mathutils import Matrix, Vector

HERE = "/var/mnt/HD/Godot/jogo do passaro/fontes/jogador/"
SRC = HERE + "origem/mixamo/"
OUT_BLEND = HERE + "jogador.blend"
OUT_GLB = "/var/mnt/HD/Godot/jogo do passaro/models/jogador.glb"
H = 1.70  # altura final, em metros
PREFIX = "mixamorig:"  # a Godot não aceita ":" no nome do osso dentro de um caminho de trilha

## Peça do Tripo -> nome no jogo.
PARTS = {
    "tripo_part_0": "Cabeca",
    "tripo_part_new_0": "Camisa",
    "tripo_part_14": "Bracos",
    "tripo_part_1": "Calca",
    "tripo_part_9": "Botas",
    "tripo_part_20": "Faixa",
    "tripo_part_22": "Orelha.L",
    "tripo_part_23": "Orelha.R",
}

## Animação no jogo -> (arquivo, primeiro quadro, último quadro, tirar a subida do quadril).
## Os quadros foram escolhidos olhando a altura dos pés e do quadril em cada clipe:
## - Jumping_parado: agacha 14-26, decola 27, topo 35, toca o chão 43, assenta até 56.
##   O agachamento antes de sair fica de fora: no jogo o pulo sai na hora em que se aperta.
## - Jump_em_movimentaçao: decola no 1, topo 12, toca o chão com o pé direito 21, volta à corrida.
## - Attack: prepara 1-20 (machado acima da cabeça), desce 21-28 (mais rápido no 26), volta até 69.
##   Fica a parte do alto até o fim da descida, para caber no ritmo dos golpes (0,4 s).
CLIPS = {
    "parado": ("animação_Idle.fbx", 1, 301, False),
    "andar": ("animação_Walk.fbx", 1, 36, False),
    "correr": ("animação_Running.fbx", 1, 22, False),
    "pular": ("animação_Jumping_parado.fbx", 26, 36, True),
    "no_ar": ("animação_Jumping_parado.fbx", 36, 42, True),
    "aterrissar": ("animação_Jumping_parado.fbx", 43, 58, True),
    "pular_correndo": ("animação_Jump_em_movimentaçao.fbx", 1, 12, True),
    "no_ar_correndo": ("animação_Jump_em_movimentaçao.fbx", 12, 20, True),
    "aterrissar_correndo": ("animação_Jump_em_movimentaçao.fbx", 21, 31, True),
    "golpe": ("animação_Attack.fbx", 16, 34, False),
}


def clean():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.armatures, bpy.data.actions, bpy.data.materials,
            bpy.data.images):
        for d in list(coll):
            coll.remove(d)


def import_fbx(name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=SRC + name)
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == 'ARMATURE')
    assert arm.animation_data and arm.animation_data.action, "%s sem animação" % name
    for bone in arm.data.bones:
        assert bone.name.startswith(PREFIX), "osso fora do padrão do Mixamo: %s" % bone.name
        bone.name = bone.name[len(PREFIX):]
    return arm, new


def base_model():
    """Malha e esqueleto do Idle: escala para H, pés em z = 0, olhando para +Y (vira -Z na Godot,
    a frente do TestPlayer)."""
    arm, objs = import_fbx("animação_Idle.fbx")
    arm.name = "Esqueleto"
    arm.data.name = "Esqueleto"
    meshes = [o for o in objs if o.type == 'MESH']
    for o in objs:
        if o.type == 'EMPTY':
            bpy.data.objects.remove(o)
    for o in meshes:
        assert o.name in PARTS, "peça nova no FBX: %s" % o.name
        o.name = PARTS[o.name]
        o.data.name = o.name
        o.data.validate()
        for m in o.data.materials:
            plain_material(m, o.name)
    bpy.context.scene.frame_set(1)
    top = max((o.matrix_world @ v.co).z for o in meshes
            for v in o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh().vertices)
    s = H / top
    # Gira 180° em z: o Mixamo olha para -Y.
    arm.matrix_world = Matrix.Rotation(3.14159265, 4, 'Z') @ Matrix.Scale(s, 4) @ arm.matrix_world
    print("ESCALA", round(s, 4), "altura original", round(top, 4))
    arm.animation_data.action = None
    return arm, meshes


def plain_material(m, part):
    """O FBX liga a mesma textura em Base Color e em Alpha, e um mapa de normais sem imagem. Fica
    só a cor: o jogo troca o material pelo toon e lê a textura da cor (player_body.gd)."""
    nodes = m.node_tree.nodes
    bsdf = next(n for n in nodes if n.type == 'BSDF_PRINCIPLED')
    color = bsdf.inputs["Base Color"].links
    assert color, "%s sem textura na cor" % m.name
    image = color[0].from_node.image
    image.name = "jogador_" + part.lower().replace(".", "_")
    for n in list(nodes):
        if n.type == 'NORMAL_MAP' or (n.type == 'TEX_IMAGE' and n.image != image):
            nodes.remove(n)
    m.name = "jogador_" + part.lower().replace(".", "_")


def read_clip(src_arm, f0, f1, flatten):
    """Pose de cada osso em cada quadro (matrix_basis), com a subida do quadril tirada."""
    sc = bpy.context.scene
    hips = src_arm.pose.bones["Hips"]
    sc.frame_set(1)
    # Altura de pé: o quadril no primeiro quadro do arquivo (os dois pulos começam no chão).
    ground_z = (src_arm.matrix_world @ hips.head).z
    frames = []
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        pose = {pb.name: pb.matrix_basis.copy() for pb in src_arm.pose.bones}
        if flatten:
            rise = (src_arm.matrix_world @ hips.head).z - ground_z
            if rise > 0.0:
                # Desce o quadril em z do mundo, no espaço de repouso do osso.
                rest = src_arm.matrix_world @ hips.bone.matrix_local
                local = rest.to_3x3().inverted() @ Vector((0, 0, -rise))
                m = pose["Hips"]
                pose["Hips"] = Matrix.Translation(local) @ m
        frames.append(pose)
    return frames


def write_clip(arm, name, frames):
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = action
    for i, pose in enumerate(frames):
        for pb in arm.pose.bones:
            pb.matrix_basis = pose[pb.name]
            pb.keyframe_insert("location", frame=i)
            pb.keyframe_insert("rotation_quaternion", frame=i)
    arm.animation_data.action = None
    print("CLIPE", name, len(frames), "quadros", round((len(frames) - 1) / 30, 2), "s")


def build():
    clean()
    bpy.context.scene.render.fps = 30
    arm, meshes = base_model()
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    cache = {}
    for name, (fbx, f0, f1, flatten) in CLIPS.items():
        if fbx not in cache:
            src, objs = import_fbx(fbx)
            cache[fbx] = (src, objs)
        src = cache[fbx][0]
        missing = set(pb.name for pb in arm.pose.bones) ^ set(pb.name for pb in src.pose.bones)
        assert not missing, "%s com ossos diferentes: %s" % (fbx, missing)
        write_clip(arm, name, read_clip(src, f0, f1, flatten))
    for src, objs in cache.values():
        for o in objs:
            bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        if a.name not in CLIPS:
            bpy.data.actions.remove(a)
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    bpy.ops.export_scene.gltf(
        filepath=OUT_GLB,
        export_format='GLB',
        use_selection=False,
        export_animations=True,
        export_animation_mode='ACTIONS',
        export_force_sampling=True,
        export_frame_range=False,
        export_def_bones=False,
        export_skins=True,
        export_morph=False,
        export_apply=False,
        # As texturas vêm em PNG dentro do FBX (10 MB no glb). Em JPEG o Blender grava metadados
        # (APP1 "NeoGeo") que a Godot recusa ao importar; WebP com perda fica pequeno e a Godot lê.
        export_image_format='WEBP',
        export_image_quality=92,
    )
    print("EXPORTADO", OUT_GLB)


build()
