# Arbusto anime: o que vem no `models/arbusto_anime.glb`

Moita em cúpula, com a técnica da árvore (`guias/arvore-anime-folhagem.md`): nove tufos de
cartões com o cacho de folhas (`textures/folhas_cacho.png`) e galhos curtos por dentro.

| Nó | O que é |
|---|---|
| `Arbusto_Galhos` | Nove galhos que saem juntos do chão, sem material |
| `Arbusto_Folhas` | 500 cartões (1.000 triângulos) com UV de 0 a 1, normais da esfera do tufo e AO em `COLOR` |

- **Tamanho:** cerca de 1,3 m de altura e 2,2 m de largura. O chão é y = 0; alguns cartões e os
  galhos entram até 0,16 m nele, para não flutuar em terreno inclinado.
- **No jogo:** os mesmos dados da árvore. `PropMeshes._foliage_tree` monta o arbusto com uma
  cópia do `TREE` trocando `scene`, `name` ("Arbusto") e `height` (1,4). O teste usou isso.
- **Normais:** são as do tufo, não as do plano do cartão; o shader não pode recalcular.
- **`COLOR`:** AO por cartão, com mediana de 0,25 (mais escuro que o da árvore).

Para refazer (monta, calcula o AO, salva o `.blend` e exporta o glb):

```bash
blender -b --python arbusto_anime.py
```
