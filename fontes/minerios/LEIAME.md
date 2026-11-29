# Minérios: o que vem em `models/minerio_*.glb`

Pedras lascadas, de faces grandes e retas, com veios em relevo: placas facetadas meio enterradas
nas faces maiores da pedra, às vezes com uma ou duas menores do lado (referência do usuário:
`referencias/minerios.png`). A forma é a mesma para ferro, cobre e estanho; o jogo pinta a rocha
e o veio com a cor de cada minério.

## As quatro formas

| Arquivo | Forma | Usada em | Topo exportado | Altura no jogo |
|---|---|---|---|---|
| `minerio_monte.glb` | Pedra alta inclinada, outra encostada e pedrinhas no pé, como na referência | ferro, cobre, estanho | 2,33 m | 3,0 m |
| `minerio_pedregulho.glb` | Pedregulho largo e alto com duas pedras no pé | ferro, cobre, estanho | 2,93 m | 3,5 m |
| `minerio_grupo.glb` | Quatro pedras médias juntas | ferro | 2,29 m | 2,85 m |
| `minerio_punhado.glb` | Seis pedras pequenas | ferro | 1,33 m | 1,65 m |

A altura no jogo é a dos montes de pedra que os minérios usavam antes, para o tamanho no mundo
não mudar.

Cada glb tem dois nós:

- `Minerio_Rocha`: as pedras.
- `Minerio_Veio`: os veios.

## Cores no jogo (sRGB, em `scripts/terrain/prop_meshes.gd`)

Cada peça tem três tons, escuro, base e claro, e o modelo diz qual vai em cada face. Na rocha um
quarto das faces fica mais claro e um quarto mais escuro, como pinceladas. No veio as faces
viradas para cima ficam claras e as outras se dividem entre os três tons, como um cristal
facetado.

| Minério | Rocha (escuro, base, claro) | Veio (escuro, base, claro) |
|---|---|---|
| Ferro | cinza escuro: (0,24; 0,22; 0,25), (0,33; 0,31; 0,33), (0,46; 0,43; 0,45) | vermelho, como o ícone: (0,55; 0,12; 0,14), (0,78; 0,20; 0,20), (0,96; 0,42; 0,36) |
| Cobre | ferrugem: (0,55; 0,25; 0,15), (0,72; 0,38; 0,24), (0,86; 0,52; 0,34) | laranja vivo: (0,84; 0,44; 0,22), (0,95; 0,60; 0,34), (1,0; 0,78; 0,52) |
| Estanho | cinza lilás: (0,38; 0,39; 0,50), (0,50; 0,51; 0,60), (0,66; 0,67; 0,76) | prateado azulado: (0,62; 0,70; 0,84), (0,84; 0,90; 0,98), (0,98; 1,0; 1,0) |

O material do glb leva uma cor só, do ferro, só para ver no Blender; o jogo troca pelos tons de
cada minério com `PropMeshes._ore(forma, cores)`, que junta os nós `Minerio_*` com `_merged`.

## Tamanho e onde fica o y = 0

- **y = 0 é o chão.** O centro do monte fica na origem.
- Cada pedra entra uns 12% da própria altura no chão, para não flutuar em encosta.
- **Normais:** planas, uma por face.
- **`COLOR`:** o vermelho e o azul são o AO por face; `_merged` multiplica a cor por ele. No AO
  entra um chão em y = 0 só para escurecer o pé das pedras. O verde é o tom da face: 0 escuro,
  0,5 base e 1 claro.

## Para refazer

Monta as quatro formas, calcula o AO, salva o `.blend` e exporta os glb:

```bash
blender -b --python minerios.py
```

As pedras de cada forma ficam em `SHAPES`, no começo do script: posição, tamanho, inclinação,
quantos pontos tem o casco (menos pontos dão faces maiores) e quantos veios. Cada pedra é cortada
por três planos (o topo em diagonal e dois lados), o que dá as faces grandes e retas.
