# Árvore anime e variantes: o que vem em `models/arvore_anime*.glb`

Feitas no Blender com a técnica de `guias/arvore-anime-folhagem.md`. A copa é feita de tufos de
cartões com alpha, e cada cartão usa a normal da esfera que envolve o seu tufo. Cada cartão
mostra um cacho de folhas pequenas (`textures/folhas_cacho.png`, de `folhas_cacho.py`). A casca
da copa tem cartões extras, para a borda não ficar vazada.

## As quatro árvores

| Arquivo | Forma | Cartões | Topo exportado | Altura no jogo, na mesma escala da original |
|---|---|---|---|---|
| `arvore_anime.glb` | Original: copa oval e tronco reto | 2.594 | 15,3 m | 10 m |
| `arvore_anime_2.glb` | Alta: copa estreita e comprida | 2.410 | 18,0 m | 11,8 m |
| `arvore_anime_3.glb` | Larga: copa baixa e espalhada | 3.041 | 12,9 m | 8,5 m |
| `arvore_anime_4.glb` | Torta: tronco inclinado, copa para um lado (+X) | 2.228 | 13,6 m | 8,9 m |

O jogo escala cada árvore para a `height` do `TREE` em `scripts/terrain/prop_meshes.gd`. Para
manter a diferença de tamanho entre elas, use a altura da última coluna.

## Conteúdo de cada glb

Todas têm os mesmos nós e os mesmos dados, então o código da árvore original serve para as
outras trocando só o arquivo.

| Nó | O que é |
|---|---|
| `Arvore_Galhos` | Tronco e galhos em malha, sem material (o jogo pinta com a cor do tronco) |
| `Arvore_Folhas` | Cartões quadrados com UV de 0 a 1, normais da esfera do tufo e AO em `COLOR` |

- **Posição:** a base do tronco está na origem, e a escala já está aplicada na malha.
- **Normais de `Arvore_Folhas`:** são as normais esféricas de cada tufo, não as do plano do
  cartão. O shader não pode recalcular essas normais.
- **`COLOR` de `Arvore_Folhas`:** é AO por cartão, em cinza de cerca de 0,11 a 1. A mediana fica
  entre 0,55 e 0,59.
- **Sem UV2:** `PropMeshes._collapse_cards` fecha cada cartão no centro e monta o UV2 do billboard
  na importação.
- **Sem material e sem textura no glb:** a textura do cacho e a rampa de luz vêm de
  `prop_textured.gdshader`.

## Para refazer

Cada árvore sai do mesmo script, escolhida pelo número da variante (`VARIANTS`, no começo de
`arvore_anime.py`). A variante 1 é a árvore original: os mesmos sorteios dão os mesmos cartões.
O nome do `.blend` e do glb vem da variante: a 1 é `arvore_anime`, as outras são
`arvore_anime_2` a `arvore_anime_4`.

```bash
blender -b --python arvore_anime.py -- 2
blender -b arvore_anime_2.blend --python bake_ao.py
blender -b arvore_anime_2.blend --python export.py
```

A imagem do cacho de folhas é separada e serve para as quatro árvores:

```bash
blender -b --python folhas_cacho.py
```
