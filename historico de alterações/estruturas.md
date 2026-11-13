# Histórico de alterações (sessão Estruturas)

Este documento descreve as estruturas que a sessão Estruturas adicionou ao mundo. Elas existem
para dar ao jogador vontade de explorar o mapa. O documento é atualizado a cada commit da
sessão: quando algo daqui muda, a descrição é corrigida e a mudança entra no registro do fim. A
aba Estruturas e o botão de teleporte do painel de dev são da sessão UI.

## Recursos atuais

### Torre de pedra abandonada (modelo)

Arquivos: `fontes/torre_anime/` (scripts do Blender e `LEIAME.md`) e `models/torre_anime.glb`.

- Torre oca montada bloco a bloco, com faces planas e chanfro fino nas quinas, no estilo das
  pedras. Tem 9,9 m de altura e 2,3 m de raio.
- Porta em arco no alto de uma escadinha, três janelas estreitas, faixa de pedra no meio da
  altura, mísulas, parapeito e ameias.
- O lado de trás do topo desabou num V, com blocos caídos no chão. A altura que ficou de pé
  depende só do ângulo, então nenhum bloco flutua sobre um vão.
- Restos de muralha saem da lateral: um trecho grudado na torre, um vão com entulho, um trecho
  solto e um toco do outro lado. Há musgo no alto de alguns blocos.
- O AO, com um tom leve por bloco, vai na cor por vértice. O interior é mais escuro, para a porta
  e o desabamento lerem como vão.
- Pedra em cinza quente, com sombra puxando para o roxo, para não se confundir com as pedras
  soltas, que são azuladas.
- São 18 932 triângulos, nos nós `Torre`, `Muralha` e `Escombros`.

### Torres no mundo

Arquivos: `scripts/structures/structure_sites.gd` e `scripts/structures/structure_manager.gd`.
Ligações: `scripts/terrain/world_gen.gd` (`world.structures`), `scripts/terrain/chunk_builder.gd`,
`scripts/terrain/terrain_params.gd` (aba Estruturas) e `scripts/terrain_demo.gd`.

- **Onde nasce:** cada região de `tower_spacing` metros (700 por padrão) tem chance
  `tower_chance` (0,6) de ter uma torre. O lugar é sorteado com a seed, então é sempre o mesmo.
  O sorteio tenta até 6 pontos da região e aceita o primeiro que for terra firme, estiver a
  30 m de rio e lago e tiver desnível de até `tower_max_drop` (5 m) num raio de 13 m.
- **Chão:** o chunk aplaina o chão até a altura média do lugar num raio de 13 m e volta suave ao
  relevo em mais 10 m. Isso acontece antes dos rios, então as bordas dos chunks continuam batendo.
  Não nasce árvore nem pedra num raio de 14 m, e não há grama dentro da torre.
- **Desenho:** a torre aparece quando o chunk dela já está na tela com o chão novo. O manager só
  usa lugares que os chunks já calcularam, sem conta pesada na thread principal. As três peças
  viram uma malha só, com o `prop_toon` das pedras. O AO é esticado de 0,5 a 1, para a torre não
  ficar mais escura que o resto.
- **Contorno:** o `prop_toon` ganhou `silhouette_only` (rugosidade 0,75). O `outline_post`
  desenha só a silhueta nessas peças, sem a linha de quina em cada bloco, que escurecia a parede
  inteira. A faixa que reconhece a vegetação passou a ir de 0,3 a 0,64.
- **Colisão:** a própria malha (`create_trimesh_shape`). Dá para subir a escada, entrar pela
  porta e andar nos escombros.
- **Aba Estruturas:** "Gerar estruturas", "Tamanho da região", "Chance por região" e "Desnível
  máximo do chão". Mudar qualquer um deles regera o mundo.
- **Teleporte:** o botão "Estrutura mais próxima" (feito pela sessão UI) usa
  `world.structures.nearest()` e deixa o jogador a 10 m da porta.

## Registro

### 2026-11-13

- Torre de pedra abandonada com restos de muralha, gerada no mundo com chão aplainado, colisão,
  ajustes na aba Estruturas e teleporte no painel de dev. A torre tem contorno só na silhueta.
