# Torre anime: o que vem em `models/torre_anime.glb`

Torre de pedra abandonada, a primeira estrutura do mundo e a referência do visual das torres
geradas pelo jogo (veja "No jogo", no fim). Ela foi montada bloco a bloco: cada
bloco é uma caixa com chanfro fino e faces planas, no mesmo estilo das pedras. A torre é oca e tem
uma porta em arco no alto de uma escadinha, três janelas estreitas, uma faixa de pedra na
metade da altura, mísulas e um parapeito com ameias. O lado de trás do topo desabou num V, e os
blocos que caíram ficam no chão. Do lado da torre saem restos de muralha.

## Nós

| Nó | O que é | Triângulos |
|---|---|---|
| `Torre` | corpo, portal, escada, chão de dentro, faixa, mísulas, parapeito e ameias | 14 948 |
| `Muralha` | trecho grudado na torre (de 3,3 m caindo para 1,1 m), um trecho solto depois de um vão, e um toco do outro lado | 2 244 |
| `Escombros` | blocos caídos e meio enterrados, mais três pedras grandes perto da escada | 1 740 |

Total: 18 932 triângulos. Todos os nós já estão posicionados; instancie a cena inteira.

- **Medidas:** o chão é y = 0. O corpo tem raio externo de 2,3 m e parede de 0,6 m, e o topo das
  ameias fica em 9,9 m. A porta olha para +Z na Godot (-Y no Blender), e a soleira fica a 0,7 m
  do chão. A muralha principal sai para +X. A primeira fiada começa 0,3 m abaixo do chão, para a
  torre não flutuar em terreno inclinado.
- **Interior:** é oco e dá para entrar pela porta. O chão de dentro fica na altura da soleira.
- **Normais:** são planas, uma por face. O shader não deve suavizar.
- **`COLOR`:** é o AO por face, esticado de 0,5 a 1, multiplicado por um tom leve por bloco
  (de 0,86 a 1,04). O AO da torre sai bem mais forte que o das pedras, por causa dos blocos
  encostados, e o esticamento evita que ela fique mais escura que o resto do mundo. O tom faz
  blocos vizinhos na mesma parede não ficarem iguais. Depois disso, as faces de dentro da torre
  recebem ×0,4, para a porta e o desabamento lerem como um vão escuro. O shader toon deve multiplicar a cor por
  ela.
- **Sem UV e sem textura.** A cor vem toda do material.
- **Materiais de importação:** `Pedra` (cinza quente) e `Musgo` (verde). O musgo fica nas faces de
  cima de alguns blocos: topos da muralha, ameias, escombros, faixa e degraus. Os materiais da
  importação servem só para ver o modelo funcionando; o visual final é o shader toon.

## Shader toon (como ficou no Blender)

Rampa em degrau sobre a luz (com a sombra projetada), multiplicada pela `COLOR`. As cores estão
em sRGB.

Pedra de construção: cinza quente, para não se confundir com as pedras soltas, que são azuladas.
A sombra puxa para o roxo.

| Posição | Cor |
|---|---|
| 0,00 | (0,31; 0,28; 0,36) |
| 0,22 | (0,47; 0,43; 0,47) |
| 0,50 | (0,67; 0,63; 0,60) |
| 0,85 | (0,86; 0,83; 0,76) |

Musgo:

| Posição | Cor |
|---|---|
| 0,00 | (0,20; 0,36; 0,24) |
| 0,30 | (0,38; 0,58; 0,26) |
| 0,70 | (0,56; 0,74; 0,32) |

## Para refazer

As medidas, a posição da porta e das janelas e o setor que desabou ficam no começo do
`torre_anime.py` (`R`, `BODY`, `WINDOWS`, `RUIN_ANGLE`, `WALL_ANGLE`...). A altura que ficou de pé
depende só do ângulo, então nenhum bloco fica flutuando sobre um vão. A semente é fixa, e o mesmo
script sempre gera a mesma torre.

O assado do AO também renderiza três prévias (frente, lado desabado e de cima) na pasta passada
depois do `--`.

```bash
blender -b --python torre_anime.py
blender -b torre_anime.blend --python torre_bake_ao.py -- /pasta/das/previas/
blender -b torre_anime.blend --python torre_export.py
```

## No jogo

O jogo não usa mais este modelo. As torres do mundo são montadas pelo
`scripts/structures/tower_builder.gd`, que é este mesmo algoritmo trazido para o jogo, com o
formato de cada torre sorteado (corpo redondo ou quadrado, altura, desabamento, muralhas,
hera...). Este modelo fica como referência do visual. O protótipo "Torre procedural", na
página Protótipos do menu de mundos, mostra todos os parâmetros. Como elas entram no mundo está
descrito em `historico de alterações/estruturas.md`.
