# Histórico de alterações (sessão Logística)

Este documento descreve as mecânicas e os recursos que a sessão Logística adicionou ao jogo:
itens, recursos, coleta e craft. Ele é atualizado a cada commit dessa sessão: quando algo daqui
muda, a descrição é corrigida e a mudança entra no registro do fim. A tela do inventário é da
sessão UI; as malhas e as posições das árvores e pedras, da sessão Vegetação.

## Recursos atuais

### Colisão das árvores e pedras

Arquivos: `scripts/terrain/prop_colliders.gd`, `scripts/terrain/terrain_chunk.gd` e
`scripts/terrain/prop_lods.gd`.

- Árvore e pinheiro bloqueiam só no tronco: um cilindro de 4 m de altura (raio 0,35 m na árvore e
  0,45 m no pinheiro, na escala 1). A copa fica livre.
- O cacto e a pedra usam o fecho convexo da própria malha (`Mesh.create_convex_shape`).
- As formas entram no mesmo corpo do chão do chunk, então só os chunks perto do jogador têm
  colisão, como o chão.
- As posições vêm dos dados do chunk, não do MultiMesh: sem tela (headless) a Godot não guarda o
  buffer do MultiMesh.

### Quebrar árvores e pedras

Arquivos: `scripts/items/harvester.gd`, `scripts/terrain/chunk_manager.gd`,
`scripts/terrain/terrain_chunk.gd` e `scripts/terrain/chunk_builder.gd`.

- Segurando a ação "attack" (botão esquerdo, configurável no menu de atalhos), o jogador dá um
  golpe a cada 0,4 s no objeto mais perto, até 1,4 m da borda dele, e vira de frente para ele.
  Montado ou voando, não golpeia.
- Com a mão: árvore em 4 golpes (3 madeiras), pinheiro em 5 (4 madeiras) e pedra em 6 (3
  pedras). O cacto não quebra.
- A ferramenta escolhida na hotbar dá mais dano por golpe ("power"): o machado em árvores e
  pinheiros, a picareta em pedras. Madeira 1,5, pedra 2, ferro 3 e aço 4; a mão e a ferramenta
  errada dão 1. Na árvore: mão 4 golpes, madeira 3, pedra 2, ferro 2, aço 1.
- Cada golpe balança o objeto e solta lascas da cor da madeira ou da pedra. No último, a árvore
  tomba para longe do jogador e some; a pedra se desfaz.
- Cada objeto tem um nome fixo: a célula da grade em que nasce (`prop_cells` no ChunkBuilder). O
  ChunkManager guarda as células quebradas em `broken_props`, e o chunk não as desenha de novo
  quando recarrega. Um mundo gerado de novo começa sem nada quebrado.

### Itens e inventário

Arquivos: `scripts/items/items.gd` e `scripts/items/inventory.gd`.

- `Items.DATA`: id → nome, descrição e tamanho da pilha; as ferramentas têm também "tool" e
  "power".
  - Recursos (pilha de 50): madeira (`wood`), pedra (`stone`), minério de ferro (`iron_ore`),
    barra de ferro (`iron_bar`) e barra de aço (`steel_bar`). O minério e as barras ainda não
    podem ser obtidos no mundo.
  - Ferramentas (pilha de 1): machado e picareta de madeira, pedra, ferro e aço
    (`wood_axe`, `stone_pickaxe`...).
- `Inventory`: mochila de 24 espaços e hotbar de 9, todos em `slots` (a hotbar nos índices 24
  a 32, via `hotbar_slot(k)`). Cada espaço é vazio ou {id, count}.
- Guarda completando pilhas iguais e depois nos vazios, sempre a hotbar antes da mochila, e
  devolve o que não coube. Tira da mochila antes da hotbar. Também conta e move entre quaisquer
  espaços (junta pilhas iguais).
- Espaço escolhido da hotbar: `selected`, `select(k)` e `selected_item()`. Ainda nenhum item tem
  efeito ao ser usado.
- Sinais `changed`, `item_added`, `no_room` e `selected_changed`, que as telas da sessão UI usam.
- `room_for(id)`: quanto do item ainda cabe.
- A instância fica em `terrain_demo.gd` (`inventory`).

### Craft e modo criativo

Arquivo: `scripts/items/crafting.gd`. A tela é da sessão UI (`scripts/ui/crafting_panel.gd`).

- Tudo é fabricado na mão, direto do inventário. Bancada e fornalha ficam para quando o minério
  puder ser obtido.
- Receitas (`Crafting.RECIPES`, por grupo):
  - Ferramentas: de madeira, 3 madeiras; de pedra, 2 madeiras + 3 pedras; de ferro, 2 madeiras + 3
    barras de ferro; de aço, 2 madeiras + 3 barras de aço.
  - Materiais: barra de ferro = 2 minérios de ferro; barra de aço = 2 barras de ferro (vai pedir
    carvão quando ele existir).
- `missing` diz o que falta, `blocker` diz por que não dá ("Falta material" ou "Inventário
  cheio") e `craft` gasta e guarda.
- Modo criativo (`Crafting.creative`): fabricar não pede nem gasta ingredientes; só o
  inventário cheio impede. Quem liga é o interruptor do menu de pausa (sessão UI).

## Registro

### 2026-11-13

- Colisão nas árvores, pinheiros, cactos e pedras; quebrar árvores e pedras; itens, inventário e
  hotbar (commit conjunto com a sessão UI).
- Craft na mão, machados e picaretas de madeira, pedra, ferro e aço, minério e barras de ferro e
  aço, ferramentas reduzindo os golpes e modo criativo (commit conjunto com a sessão UI).
