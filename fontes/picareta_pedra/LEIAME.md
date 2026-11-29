# Picareta de pedra: o que vem no `models/picareta_pedra.glb`

Modelo 3D do item `stone_pickaxe` (Picareta de pedra, em `scripts/items/items.gd`), feito a partir
da picareta de madeira (`fontes/picareta_madeira`). O cabo de madeira clara e as amarras de corda
são os mesmos; a cabeça curva virou pedra lascada cinza, com as duas pontas afinando (a de +X mais
longa e fina, a de -X mais curta e larga). A pedra tem poucos lados e cada vértice um pouco fora
do lugar, então as faces saem planas e tortas, como pedra lascada a golpes.

## Conteúdo

| Nó | O que é | Triângulos | Material |
|---|---|---|---|
| `Picareta_Cabo` | Cabo, um pouco oval, que afina para cima | 240 | `Picareta_Cabo` |
| `Picareta_Pedra` | Cabeça curva de pedra e o miolo onde o cabo entra | 200 | `Picareta_Pedra` |
| `Picareta_Amarra` | Duas voltas de corda no cabo e uma em cada braço da cabeça | 1.792 | `Picareta_Corda` |

- **Eixos:** iguais aos da picareta de madeira: o cabo fica em pé no eixo Y da Godot, com a ponta
  de baixo na origem, e a cabeça abre no eixo X. O ponto de pega fica perto da base do cabo.
- **Tamanho:** cerca de 0,6 m de altura e 0,38 m de uma ponta à outra da cabeça.
- **Normais:** suaves no cabo e na corda; planas na pedra, uma por face.
- **`COLOR`:** é AO por vértice, em cinza, como na picareta de madeira.
- **Sem UV e sem textura.** A cor vem toda do material.

## No jogo

`scripts/items/held_tool.gd` mostra o modelo na mão quando a picareta de pedra está escolhida na
hotbar. A peça `Picareta_Pedra` usa a rampa 3 do `shaders/held_tool.gdshader`, a da pedra.

## Shader toon (como ficou no Blender)

Rampa em degrau sobre a luz, multiplicada pelo AO, que é esticado de 0,45 a 1. Cores em sRGB:

| Peça | Posição: cor |
|---|---|
| Cabo | 0,00: (0,42; 0,25; 0,22) · 0,22: (0,66; 0,43; 0,28) · 0,50: (0,85; 0,62; 0,40) · 0,85: (0,95; 0,78; 0,55) |
| Pedra | 0,00: (0,30; 0,31; 0,38) · 0,22: (0,46; 0,48; 0,56) · 0,50: (0,64; 0,66; 0,74) · 0,85: (0,80; 0,82; 0,88) |
| Corda | 0,00: (0,52; 0,42; 0,40) · 0,22: (0,74; 0,63; 0,48) · 0,50: (0,90; 0,81; 0,62) |

## Para refazer

```bash
blender -b --python picareta_pedra.py
blender -b picareta_pedra.blend --python picareta_bake_ao.py
blender -b picareta_pedra.blend --python picareta_export.py
```

A prévia renderizada vai para uma pasta temporária (variável `OUT` do `picareta_bake_ao.py`);
a cópia dela está em `previa.png`.
