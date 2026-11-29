# Picareta de madeira: o que vem no `models/picareta_madeira.glb`

Modelo 3D do item `wood_pickaxe` (Picareta de madeira, em `scripts/items/items.gd`). Cabo de
madeira clara com pomo arredondado, cabeça curva de madeira mais escura com as duas pontas
afinando (a de +X mais longa e fina, a de -X mais curta e larga) e amarras de corda na junta.

## Conteúdo

| Nó | O que é | Triângulos | Material |
|---|---|---|---|
| `Picareta_Cabo` | Cabo, um pouco oval, que afina para cima | 240 | `Picareta_Cabo` |
| `Picareta_Cabeca` | Cabeça curva e o miolo onde o cabo entra | 1.108 | `Picareta_Cabeca` |
| `Picareta_Amarra` | Duas voltas de corda no cabo e uma em cada braço da cabeça | 1.792 | `Picareta_Corda` |

- **Eixos:** o cabo fica em pé no eixo Y da Godot, com a ponta de baixo na origem. A cabeça abre
  no eixo X. Para segurar na mão, o ponto de pega fica perto da base do cabo (y entre 0,05 e 0,2).
- **Tamanho:** cerca de 0,6 m de altura e 0,38 m de uma ponta à outra da cabeça.
- **Normais:** suaves.
- **`COLOR`:** é AO por vértice, em cinza. Escurece a junta da cabeça com o cabo e embaixo das
  amarras. O material de importação não usa essa cor; o shader toon deve multiplicar a cor por ela.
- **Sem UV e sem textura.** A cor vem toda do material.
- **Materiais de importação:** StandardMaterial3D com o tom de cada rampa onde a luz bate de
  frente. Servem para ver o modelo funcionando. O visual final é o shader toon.

## Shader toon (como ficou no Blender)

Rampa em degrau sobre a luz, multiplicada pelo AO, que é esticado de 0,45 a 1. Cores em sRGB:

| Peça | Posição: cor |
|---|---|
| Cabo | 0,00: (0,42; 0,25; 0,22) · 0,22: (0,66; 0,43; 0,28) · 0,50: (0,85; 0,62; 0,40) · 0,85: (0,95; 0,78; 0,55) |
| Cabeça | 0,00: (0,30; 0,15; 0,15) · 0,22: (0,50; 0,28; 0,20) · 0,50: (0,68; 0,42; 0,26) · 0,85: (0,82; 0,57; 0,36) |
| Corda | 0,00: (0,52; 0,42; 0,40) · 0,22: (0,74; 0,63; 0,48) · 0,50: (0,90; 0,81; 0,62) |

## Para refazer

```bash
blender -b --python picareta_madeira.py
blender -b picareta_madeira.blend --python picareta_bake_ao.py
blender -b picareta_madeira.blend --python picareta_export.py
```

A prévia renderizada vai para uma pasta temporária (variável `OUT` do `picareta_bake_ao.py`).
