# Pinheiro anime: o que vem no `models/pinheiro_anime.glb`

Feito no Blender com a técnica de `guias/arvore-anime-folhagem.md`: a copa é feita de tufos de
cartões com alpha, e cada cartão usa a normal de uma esfera que envolve o seu tufo.

## Conteúdo

| Nó | O que é | Dados |
|---|---|---|
| `Pinheiro_Galhos` | tronco e galhos em malha, cerca de 800 vértices | material `Pinheiro_Casca`: cor sólida, sem textura |
| `Pinheiro_Folhas` | 2.392 cartões de agulhas, 9.568 vértices | material `Pinheiro_Agulhas`: textura de agulhas com alpha scissor 0,5 e dois lados |

- **Tamanho:** cerca de 14 m de altura, com a base do tronco na origem. A escala está aplicada na malha.
- **Normais de `Pinheiro_Folhas`:** são as normais esféricas de cada tufo, não as do plano do cartão.
  O shader não pode recalcular essas normais.
- **`COLOR` de `Pinheiro_Folhas`:** é AO por cartão, em cinza de 0,40 a 1,0. O material que vem da
  importação não usa essa cor (`vertex_color_use_as_albedo` desligado). O shader toon deve multiplicar
  a cor por ela.
- **`UV`:** é a UV da textura de agulhas. A textura vem embutida no glb, e a Godot a extrai na
  importação como `pinheiro_anime_agulhas_pincelada.png`. A mesma textura também está em
  `textures/agulhas_pincelada.png`.
- **Billboard:** nenhum. Os cartões têm rotação fixa e já cobrem todos os ângulos.

## Material de importação

O material que vem no glb (StandardMaterial3D) serve para ver o modelo funcionando. O visual final é
o shader toon, que o glTF não leva. Ele está descrito na seção 4.C do guia:
- uma rampa de 4 tons verde-azulados em degrau, com a sombra no mesmo matiz;
- a luz entra na rampa como metade luz real com sombra e metade meio Lambert na normal do tufo;
- a cor é multiplicada pelo AO e por um gradiente na direção do sol.

Cores da rampa no Blender, em sRGB, com a posição de cada tom:

| Posição | Cor |
|---|---|
| 0,00 | (0,07; 0,26; 0,27) |
| 0,30 | (0,12; 0,39; 0,32) |
| 0,52 | (0,22; 0,54; 0,35) |
| 0,76 | (0,45; 0,73; 0,40) |

Tronco, em 3 tons: (0,14; 0,09; 0,08), (0,27; 0,17; 0,13) e (0,42; 0,28; 0,20).

## Para refazer

Rode os scripts no Blender, nesta ordem: `pinheiro_anime.py` (gera a cena e renderiza),
`pinheiro_bake_ao.py` (AO em cor de vértice) e `pinheiro_export.py` (exporta o glb). As
pastas de saída dos dois primeiros apontam para um diretório temporário. Ajuste a variável
`OUT` antes de rodar.
