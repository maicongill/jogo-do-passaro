# Machado de pedra: o que vem no `models/machado_pedra.glb`

Modelo 3D do item `stone_axe` (Machado de pedra, em `scripts/items/items.gd`), feito a partir do
machado de madeira (`fontes/machado_madeira`). O cabo de madeira clara e as amarras de corda são os
mesmos; a lâmina virou pedra lascada cinza, com o fio curvo e a nuca curta do outro lado. A pedra
tem poucas divisões e um pouco de sorteio no contorno e na espessura, então as faces saem planas e
tortas, como pedra lascada a golpes.

## Conteúdo

| Nó | O que é | Triângulos | Material |
|---|---|---|---|
| `Machado_Cabo` | Cabo, um pouco oval, que afina para cima, com pomo embaixo | 240 | `Machado_Cabo` |
| `Machado_Pedra` | Lâmina de pedra com a nuca; afina até o fio | 220 | `Machado_Pedra` |
| `Machado_Amarra` | Duas voltas de corda no cabo e uma em volta da lâmina | 1.344 | `Machado_Corda` |

- **Eixos:** iguais aos do machado de madeira: o cabo fica em pé no eixo Y da Godot, com a ponta
  de baixo na origem, e a lâmina abre para +X. O ponto de pega fica perto da base do cabo.
- **Tamanho:** cerca de 0,62 m de altura e 0,21 m da nuca ao fio.
- **Normais:** suaves no cabo e na corda; planas na pedra, uma por face.
- **`COLOR`:** é AO por vértice, em cinza, como no machado de madeira.
- **Sem UV e sem textura.** A cor vem toda do material.

## No jogo

Para mostrar na mão, entra em `HeldTool.MODELS` (`scripts/items/held_tool.gd`) como
`"stone_axe"`. A peça `Machado_Pedra` usa a rampa `"Pedra"` (3) do `shaders/held_tool.gdshader`,
a mesma da picareta de pedra (`fontes/picareta_pedra/LEIAME.md`), com as cores da tabela abaixo.

## Shader toon (como ficou no Blender)

Rampa em degrau sobre a luz, multiplicada pelo AO, que é esticado de 0,45 a 1. Cores em sRGB:

| Peça | Posição: cor |
|---|---|
| Cabo | 0,00: (0,42; 0,25; 0,22) · 0,22: (0,66; 0,43; 0,28) · 0,50: (0,85; 0,62; 0,40) · 0,85: (0,95; 0,78; 0,55) |
| Pedra | 0,00: (0,30; 0,31; 0,38) · 0,22: (0,46; 0,48; 0,56) · 0,50: (0,64; 0,66; 0,74) · 0,85: (0,80; 0,82; 0,88) |
| Corda | 0,00: (0,52; 0,42; 0,40) · 0,22: (0,74; 0,63; 0,48) · 0,50: (0,90; 0,81; 0,62) |

## Para refazer

```bash
blender -b --python machado_pedra.py
blender -b machado_pedra.blend --python machado_bake_ao.py
blender -b machado_pedra.blend --python machado_export.py
```

A prévia renderizada vai para uma pasta temporária (variável `OUT` do `machado_bake_ao.py`);
a cópia dela está em `previa.png`.
