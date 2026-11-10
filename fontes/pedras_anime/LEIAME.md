# Monte de pedras anime: o que vem no `models/pedras_anime.glb`

São três pedras estilizadas e encostadas umas nas outras. Cada pedra é o casco convexo de
pontos aleatórios, com as faces quase coplanares fundidas em faces grandes e um chanfro fino
em todas as arestas. O sombreamento é facetado.

## Conteúdo

| Nó | Tamanho aproximado (x, y, z) em m | Triângulos |
|---|---|---|
| `Pedra_Grande` | 1,7 × 2,0 × 1,3 | 140 |
| `Pedra_Media` | 1,3 × 0,9 × 1,0 | 156 |
| `Pedra_Pequena` | 0,7 × 0,4 × 0,6 | 136 |

- **Posição:** o chão é y = 0. Cada pedra está enterrada cerca de 12% da própria altura, para não
  flutuar em terreno inclinado. As três já estão posicionadas no grupo; instancie a cena inteira.
- **Normais:** são planas, uma por face. O shader não deve suavizar.
- **`COLOR`:** é AO por face, em cinza. Escurece onde as pedras se encostam e perto do chão.
  A mediana fica entre 0,7 e 0,96 e o mínimo perto de 0,36. O material que vem na importação não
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

Rode no Blender, nesta ordem: `pedras_anime.py` (gera a cena e renderiza), `pedras_bake_ao.py`
(AO) e `pedras_export.py` (exporta o glb). A pasta de saída de `pedras_anime.py` é temporária.
Ajuste a variável `OUT` antes de rodar.
