# Jogador

Personagem do jogador: rapaz de túnica clara, faixa marrom, calça larga e botas. A malha veio do
Tripo e o esqueleto e as animações do Mixamo (`origem/mixamo/*.fbx`, cada FBX com a malha, o
esqueleto e uma animação "in place"). No jogo: `models/jogador.glb`, usado por
`scripts/player/player_body.gd` com o shader `shaders/jogador.gdshader` (textura do Tripo + luz
toon comum).

## Como gerar

```
blender -b --python jogador_mixamo.py   # -> jogador.blend e models/jogador.glb
```

`jogador_mixamo.py` pega a malha e o esqueleto do Idle, tira o prefixo `mixamorig:` dos ossos (a
Godot não aceita `:` no caminho da trilha), põe o personagem com 1,70 m, pisando em z = 0 e
olhando para -Z da Godot. Depois recorta cada animação no trecho que o jogo usa e grava no mesmo
esqueleto. As texturas vão em WebP: o JPEG que o Blender grava traz metadados que a Godot recusa.

Nos pulos o quadril do Mixamo sobe junto com o corpo. No jogo quem sobe é a cápsula (física), então
a subida do quadril acima da altura de pé é tirada e fica só a pose.

## Esqueleto

O do Mixamo, 65 ossos: `Hips` (raiz) > `Spine` > `Spine1` > `Spine2` > `Neck` > `Head`; `Spine2` >
`LeftShoulder` > `LeftArm` > `LeftForeArm` > `LeftHand` > dedos (`LeftHandIndex1`...); `Hips` >
`LeftUpLeg` > `LeftLeg` > `LeftFoot` > `LeftToeBase`. O lado direito é `Right...`.

## Animações (30 qps)

| no jogo | arquivo | quadros | repete | observação |
|---|---|---|---|---|
| parado | Idle | 1-301 | sim | |
| andar | Walk | 1-36 | sim | ciclo a 1,31 m/s |
| correr | Running | 1-22 | sim | ciclo a 3,66 m/s |
| pular | Jumping_parado | 26-36 | não | da extensão ao topo (o agachamento antes fica de fora: o pulo sai na hora) |
| no_ar | Jumping_parado | 36-42 | vai e volta | queda |
| aterrissar | Jumping_parado | 43-58 | não | amortece e assenta |
| pular_correndo | Jump_em_movimentaçao | 1-12 | não | passada no ar até o topo |
| no_ar_correndo | Jump_em_movimentaçao | 12-20 | vai e volta | descida |
| aterrissar_correndo | Jump_em_movimentaçao | 21-31 | não | volta à corrida |
| golpe | Attack | 16-34 | não | do machado no alto até o fim da descida; no jogo a 1,6× (0,375 s), só da `Spine` para cima |
