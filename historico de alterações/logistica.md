# Histórico de alterações (sessão Logística)

Este documento descreve as mecânicas e os recursos que a sessão Logística adicionou ao jogo:
itens, recursos, coleta, craft e o save dos mundos. Ele é atualizado a cada commit dessa sessão:
quando algo daqui muda, a descrição é corrigida e a mudança entra no registro do fim. As telas
(inventário, craft, baú, menu de mundos) são da sessão UI; as malhas e as posições das árvores e
pedras, da sessão Vegetação; a fornalha e o baú como peças, da sessão Construção.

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
- Com a mão: árvores (todos os tipos) em 4 golpes (3 troncos e 2 gravetos), pinheiro em 5 (4
  troncos e 2 gravetos) e pedras (todos os tipos) em 6 (3 pedras). O cacto não quebra.
- Pedras com minério de ferro dão 2 minérios em 8 golpes e só quebram com a picareta de pedra
  ou melhor ("needs"); com ferramenta fraca, o golpe não faz efeito e o Harvester emite
  `needs_tool` (acrescentado por outra sessão no commit conjunto 6acbc8f).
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
  - Recursos (pilha de 50): tronco de madeira (`wood`), tábua de madeira (`plank`), graveto
    (`stick`), pedra (`stone`), bloco de pedra (`stone_block`), carvão (`coal`), minério de
    ferro (`iron_ore`), barra de ferro (`iron_bar`) e barra de aço (`steel_bar`).
  - Ferramentas (pilha de 1): machado e picareta de madeira, pedra, ferro e aço
    (`wood_axe`, `stone_pickaxe`...) e o martelo da construção (`hammer`).
- `Inventory`: o do jogador tem mochila de 24 espaços e hotbar de 9, todos em `slots` (a hotbar
  nos índices 24 a 32, via `hotbar_slot(k)`). Cada espaço é vazio ou {id, count}. O tamanho é
  por instância (`size`, `hotbar_size`): um baú é `Inventory.new(Inventory.CHEST_SIZE, 0)`, com
  24 espaços e sem hotbar.
- Guarda completando pilhas iguais e depois nos vazios, sempre a hotbar antes da mochila, e
  devolve o que não coube. Tira da mochila antes da hotbar. Também conta e move entre quaisquer
  espaços (junta pilhas iguais).
- Espaço escolhido da hotbar: `selected`, `select(k)` e `selected_item()`. Ainda nenhum item tem
  efeito ao ser usado.
- Sinais `changed`, `item_added`, `no_room` e `selected_changed`, que as telas da sessão UI usam.
- `room_for(id)`: quanto do item ainda cabe; `is_empty()`.
- `Inventory.transfer(origem, espaço, destino, espaço_destino := -1)`: move entre dois
  inventários (o jogador e um baú) ou dentro de um. Com espaço de destino, troca ou junta pilhas
  iguais; com -1, guarda a pilha inteira no outro (o shift + clique da tela) e o que não couber
  fica.
- `save_state` / `load_state` para o save do mundo; item que não existe mais no jogo é
  descartado com erro.
- A instância do jogador fica em `terrain_demo.gd` (`inventory`); a de cada baú, na peça da
  construção, salva na seção da Construção.

### Craft e modo criativo

Arquivo: `scripts/items/crafting.gd`. A tela é da sessão UI (`scripts/ui/crafting_panel.gd`).

- Fabricado direto do inventário. A maioria das receitas é feita na mão; as que têm "station"
  precisam de uma estação perto (`Crafting.STATIONS`, hoje só a fornalha, `furnace`).
- Receitas (`Crafting.RECIPES`, por grupo):
  - Ferramentas: martelo, 1 tronco + 2 pedras; de madeira, 3 troncos; de pedra, 2 troncos + 3
    pedras; de ferro, 2 troncos + 3 barras de ferro; de aço, 2 troncos + 3 barras de aço.
  - Materiais (na mão): 1 tronco → 4 tábuas; 1 tronco → 4 gravetos; 2 pedras → 1 bloco de pedra.
  - Fornalha: 1 tronco → 1 carvão; 2 minérios de ferro + 1 carvão → 1 barra de ferro; 2 barras
    de ferro + 1 carvão → 1 barra de aço. A fornalha é instantânea (sem tempo de queima).
- `missing` diz o que falta, `blocker(inventário, receita, estações := [])` diz por que não dá
  ("Precisa de fornalha perto", "Falta material" ou "Inventário cheio") e `craft` gasta e
  guarda. As estações perto do jogador vêm de `Builder.stations_near` (sessão Construção).
- Modo criativo (`Crafting.creative`): fabricar não pede nem gasta ingredientes, mas a estação
  continua exigida e o inventário cheio impede. Quem liga é o interruptor do menu de pausa
  (sessão UI).

### Save dos mundos

Arquivos: `scripts/save/world_saves.gd` e `scripts/save/world_session.gd`. O menu de mundos é da
sessão UI.

- Cada mundo é um arquivo `user://mundos/<id>.cfg` (ConfigFile). A seção `[mundo]` tem nome,
  seed e as datas de criação e da última vez jogado.
- `WorldSaves` (estático): `list` (do jogado por último para o mais antigo), `create(nome, seed
  := -1)` (sorteia a seed com -1; nomes repetidos ganham ids diferentes), `rename`, `delete`,
  `info`, `exists`. `WorldSaves.current` é o mundo que a cena do jogo abre.
- `WorldSession` (o nó `world` em `terrain_demo.gd`): `open(params)` escolhe o mundo (o atual,
  senão o último jogado, senão cria "Mundo 1" com a seed que estava no painel) e põe a seed dele
  nos parâmetros antes de gerar o terreno. Os outros parâmetros do terreno e o modo criativo
  valem para todos os mundos.
- Cada sistema registra a própria seção com `add_section(nome, salvar, carregar)`; o carregar
  roda na hora do registro. Seções hoje: terreno (objetos quebrados), inventário, jogador
  (posição, direção, voo), quero-quero (posição, direção, montado) e construção (sessão
  Construção).
- Salva sozinho a cada 2 minutos, ao fechar o jogo e por `save()` (botão do menu de pausa e
  volta ao menu de mundos), e emite `saved`.
- Os objetos quebrados só são apagados quando o mundo é gerado de novo pelo painel, não ao abrir
  o mundo.

## Registro

### 2026-11-13

- Colisão nas árvores, pinheiros, cactos e pedras; quebrar árvores e pedras; itens, inventário e
  hotbar (commit conjunto com a sessão UI).
- Craft na mão, machados e picaretas de madeira, pedra, ferro e aço, minério e barras de ferro e
  aço, ferramentas reduzindo os golpes e modo criativo (commit conjunto com a sessão UI).

### 2026-11-22

- Entraram no commit conjunto 6acbc8f (feito pela sessão Construção a pedido do usuário):
  tábua, graveto (também cai das árvores) e bloco de pedra; o item "Madeira" passou a se chamar
  "Tronco de madeira"; save dos mundos com o jogador, o inventário, o quero-quero e os objetos
  quebrados; carvão e receitas de fornalha (as barras passaram a ser feitas na fornalha e
  gastam carvão); inventário com tamanho por instância e transferência para o baú.
