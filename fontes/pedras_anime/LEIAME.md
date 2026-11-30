# Pedras anime: o que vem em `models/pedras_anime*.glb`

> **Fora do jogo.** As pedras do mundo (rocha, rochedo, grupo, pedrinhas, menir, laje e lajes
> encostadas) agora são geradas por código em `scripts/terrain/rock_generator.gd`, no mesmo
> estilo: faces planas, chanfro fino e AO por face na cor de vértice. Os montes ficam em `RockGenerator.PILES` e as alturas em
> `PropMeshes.ROCK_HEIGHTS`. Estes modelos ficam só como referência.

Montes do mesmo tipo de pedra estilizada. Cada pedra é o casco convexo de pontos em volta de um
elipsoide, com as faces quase coplanares fundidas em faces grandes e um chanfro fino em todas as
arestas. O sombreamento é facetado. Entre os montes mudam o tamanho, a quantidade de pedras e a
quantidade e o tamanho das faces.

## Os quatro montes

| Arquivo | Monte | Pedras | Faces | Triângulos | Topo exportado | Altura no jogo, na escala do original |
|---|---|---|---|---|---|---|
| `pedras_anime.glb` | Original: grande, média e pequena encostadas | 3 | médias | 432 | 1,86 m | 3,0 m |
| `pedras_anime_2.glb` | Pedregulho maior com uma pedrinha no pé | 2 | muitas e pequenas | 528 | 2,14 m | 3,5 m |
| `pedras_anime_3.glb` | Quatro pedras médias agrupadas | 4 | poucas e grandes | 336 | 1,16 m | 1,9 m |
| `pedras_anime_4.glb` | Punhado de seis pedras pequenas | 6 | cada pedra com uma quantidade | 804 | 0,69 m | 1,1 m |

O jogo junta os nós `Pedra*` numa malha só e escala o grupo para `ROCK_HEIGHT` em
`scripts/terrain/prop_meshes.gd`. Todos os montes seguem o mesmo padrão, então o mesmo código
serve para os quatro, trocando só o arquivo. Para manter a diferença de tamanho entre eles, use a
altura da última coluna.

- **Posição:** o chão é y = 0. Cada pedra está enterrada cerca de 12% da própria altura, para não
  flutuar em terreno inclinado. As pedras de cada monte já estão posicionadas; instancie a cena
  inteira.
- **Normais:** são planas, uma por face. O shader não deve suavizar.
- **`COLOR`:** é AO por face, em cinza. Escurece onde as pedras se encostam e perto do chão.
  A mediana fica entre 0,67 e 0,96 e o mínimo perto de 0,31. O material que vem na importação não
  usa essa cor; o shader toon deve multiplicar a cor por ela.
- **Sem UV e sem textura.** A cor vem toda do material.
- **Material de importação:** `Pedra` (StandardMaterial3D, cinza-azulado). Serve para ver o modelo
  funcionando. O visual final é o shader toon.

## Shader toon (como ficou no Blender)

Rampa em degrau sobre a luz (com a sombra projetada), multiplicada pelo AO com força 1,2.
Cores em sRGB, com a posição de cada tom:

| Posição | Cor |
|---|---|
| 0,00 | (0,25; 0,28; 0,38) |
| 0,22 | (0,39; 0,43; 0,54) |
| 0,50 | (0,58; 0,62; 0,70) |
| 0,85 | (0,80; 0,82; 0,86) |

A sombra fica no mesmo matiz, mais fria, nunca cinza puro. As pedras não usam o gradiente na
direção do sol que a vegetação usa.

## Para refazer

Cada monte sai do mesmo script, escolhido pelo número da variante (`VARIANTS`, no começo de
`pedras_anime.py`). Cada pedra da lista tem semente, tamanho, posição, rotação, quantidade de
pontos (mais pontos dão mais faces e menores) e o ângulo de junção (maior funde mais faces
vizinhas, que ficam maiores). A variante 1 é o monte original e mantém o sorteio de antes; nas
outras os pontos são espalhados por igual, para pedras de poucas faces saírem arredondadas e não
pontudas. O nome do `.blend` e do glb vem da variante: a 1 é `pedras_anime`, as outras são
`pedras_anime_2` a `pedras_anime_4`. A prévia renderizada vai para uma pasta temporária (variável
`OUT`).

```bash
blender -b --python pedras_anime.py -- 2
blender -b pedras_anime_2.blend --python pedras_bake_ao.py
blender -b pedras_anime_2.blend --python pedras_export.py
```
