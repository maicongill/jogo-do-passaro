# Machado de madeira: o que vem no `models/machado_madeira.glb`

Modelo 3D do item `wood_axe` (Machado de madeira, em `scripts/items/items.gd`). O mesmo cabo de
madeira clara da picareta de madeira, uma lâmina larga de madeira mais escura que se abre até um
fio curvo, com uma nuca curta do outro lado, e amarras de corda na junta.

## Conteúdo

| Nó | O que é | Triângulos | Material |
|---|---|---|---|
| `Machado_Cabo` | Cabo, um pouco oval, que afina para cima, com pomo embaixo | 240 | `Machado_Cabo` |
| `Machado_Lamina` | Lâmina com a nuca; afina até o fio | 1.136 | `Machado_Lamina` |
| `Machado_Amarra` | Duas voltas de corda no cabo e uma em volta da lâmina | 1.344 | `Machado_Corda` |

- **Eixos:** o cabo fica em pé no eixo Y da Godot, com a ponta de baixo na origem. A lâmina abre
  para +X. O ponto de pega fica perto da base do cabo (y entre 0,05 e 0,2), como na picareta.
- **Tamanho:** cerca de 0,62 m de altura e 0,21 m da nuca ao fio.
- **Normais:** suaves.
- **`COLOR`:** é AO por vértice, em cinza. Escurece a junta da lâmina com o cabo e embaixo das
  amarras. O material de importação não usa essa cor; o shader toon deve multiplicar a cor por ela.
- **Sem UV e sem textura.** A cor vem toda do material.
- **Materiais de importação:** StandardMaterial3D com o tom de cada rampa onde a luz bate de
  frente. Servem para ver o modelo funcionando. O visual final é o shader toon.

## Shader toon (como ficou no Blender)

As mesmas rampas da picareta de madeira (`fontes/picareta_madeira/LEIAME.md`): a do cabo para o
cabo, a da cabeça para a lâmina e a da corda para as amarras.

## Para refazer

```bash
blender -b --python machado_madeira.py
blender -b machado_madeira.blend --python machado_bake_ao.py
blender -b machado_madeira.blend --python machado_export.py
```
