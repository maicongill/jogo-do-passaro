# Cacto anime: o que vem no `models/cacto_anime.glb`

Um cacto estilizado tipo saguaro, com 10 gomos, dois braços, um broto virado para a frente, tufos
de espinhos nas cristas e uma flor rosa no topo. Os gomos têm crista arredondada e vale em V,
então a luz toon desenha uma faixa escura em cada vale.

## Conteúdo

| Nó | Tamanho aproximado (x, y, z) em m | Triângulos | Material |
|---|---|---|---|
| `Cacto_Corpo` | 2,6 × 4,7 × 1,2 | 8720 | `Cacto` |
| `Cacto_Espinhos` | 2,7 × 3,9 × 1,4 | 1200 | `Cacto_Espinho` |
| `Cacto_Flor` | 0,6 × 0,1 × 0,6 | 500 | `Cacto_Flor` |
| `Cacto_Miolo` | 0,15 × 0,16 × 0,16 | 100 | `Cacto_Miolo` |

- **Posição:** o chão é y = 0. O tronco desce 0,4 m abaixo do chão, para não flutuar em terreno
  inclinado; a parte visível tem cerca de 4,3 m. As quatro peças já estão no lugar; instancie a
  cena inteira.
- **Normais:** suaves no corpo (é isso que faz os gomos virarem faixas). O shader não deve
  achatar.
- **`COLOR`:** é AO por vértice, em cinza. Escurece os vales dos gomos, as axilas dos braços e a
  base. No corpo o mínimo fica perto de 0,25 e a mediana em 0,86. O material de importação não usa
  essa cor; o shader toon deve multiplicar a cor por ela.
- **Espinhos:** triângulos soltos de face única, pequenos. Valem para perto da câmera; de longe
  podem ser escondidos ou cortados no LOD sem mudar a silhueta.
- **Sem UV e sem textura.** A cor vem toda do material.
- **Materiais de importação:** StandardMaterial3D com a cor do tom do meio de cada rampa. Servem
  para ver o modelo funcionando. O visual final é o shader toon.

## Shader toon (como ficou no Blender)

Rampa em degrau sobre a luz (com a sombra projetada), multiplicada pelo AO. Cores em sRGB:

| Peça | Posição: cor |
|---|---|
| Corpo | 0,00: (0,13; 0,32; 0,31) · 0,22: (0,22; 0,47; 0,34) · 0,48: (0,38; 0,63; 0,36) · 0,82: (0,62; 0,80; 0,44) |
| Espinhos | sombra (0,62; 0,58; 0,52) · luz (0,95; 0,92; 0,80) |
| Flor | (0,64; 0,30; 0,46) · (0,90; 0,47; 0,62) · (1,00; 0,72; 0,80) |
| Miolo | (0,78; 0,52; 0,18) · (1,00; 0,82; 0,32) |

O verde puxa para o azul na sombra e para o amarelado na luz, como nas árvores.

## Para refazer

Rode no Blender, nesta ordem: `cacto_anime.py` (gera a cena), `cacto_bake_ao.py` (AO e prévia) e
`cacto_export.py` (exporta o glb). A pasta de saída da prévia é temporária; ajuste a variável
`OUT` antes de rodar.
