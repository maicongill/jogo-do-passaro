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

### Quebrar árvores e pedras e catar recursos

Arquivos: `scripts/items/harvester.gd`, `scripts/terrain/chunk_manager.gd`,
`scripts/terrain/terrain_chunk.gd` e `scripts/terrain/chunk_builder.gd`. Teste em
`tests/test_harvest.gd`: acha no mundo um exemplo de cada recurso, quebra com a ferramenta
exigida e confere o que entra no inventário.

- Segurando a ação "attack" (botão esquerdo, configurável no menu de atalhos), o jogador dá um
  golpe a cada 0,4 s no objeto mais perto, até 1,4 m da borda dele, e vira de frente para ele.
  Montado ou voando, não golpeia.
- Com a mão só se catam os recursos do chão, num golpe: a moita de fibra (2 fibras e 1 galho) e
  a lasca de pedra (1 lasca).
- Árvores e pedras pedem a ferramenta de pedra ou melhor ("needs"); com ferramenta
  fraca o golpe não faz efeito e o Harvester emite `needs_tool`. Com força 1: árvores em 4
  golpes (3 troncos e 2 galhos), pinheiro em 5 (4 troncos e 2 galhos), pedras em 6 (3 pedras
  e 1 lasca). O machado e a picareta de pedra são a primeira ferramenta, feita do que se cata
  com a mão. O cacto não quebra.
- Os minérios de ferro, cobre e estanho saem cavando os veios do subsolo com a picareta (sessão
  Terreno). Os depósitos de argila, areia e pedra saíram, e hoje **argila e areia não têm de onde
  sair**: a fornalha, o tijolo e o vidro só funcionam no modo criativo.
- A ferramenta escolhida na hotbar dá mais dano por golpe ("power"): o machado em árvores e
  pinheiros, a picareta em pedras e minérios. Pedra 2, cobre 2,5, ferro 3 e aço 4.
- Cada golpe emite `swung`, acertando ou não, para a animação da ferramenta na mão
  (`scripts/items/held_tool.gd`).
- Cada golpe balança o objeto e solta lascas da cor dele. No último, a árvore tomba para longe
  do jogador e some; o resto se desfaz.
- Cada objeto tem um nome fixo: a célula da grade em que nasce (`prop_cells` no ChunkBuilder). O
  ChunkManager guarda as células quebradas em `broken_props`, e o chunk não as desenha de novo
  quando recarrega. Um mundo gerado de novo começa sem nada quebrado.

### Ferramenta na mão

Arquivos: `scripts/items/held_tool.gd` e `shaders/held_tool.gdshader`. Hoje só o machado
e a picareta de pedra têm modelo na mão (`models/machado_pedra.glb` e
`models/picareta_pedra.glb`). Os de madeira (`fontes/machado_madeira/`,
`fontes/picareta_madeira/`) ficaram nas fontes, mas os itens saíram do jogo.

- O machado ou a picareta escolhidos na hotbar aparecem ao lado do jogador (que ainda é uma
  cápsula, sem mão) ou, em primeira pessoa, presos à câmera. Item sem modelo não mostra nada.
- A cada golpe (`Harvester.swung` e `Builder.struck`) a ferramenta desce rápido e volta devagar,
  dentro do intervalo entre golpes.
- O shader pinta cabo, cabeça, amarra e pedra com rampas de luz próprias.

### Itens e inventário

Arquivos: `scripts/items/items.gd` e `scripts/items/inventory.gd`.

- `Items.DATA`: id → nome, descrição e tamanho da pilha; as ferramentas têm também "tool" e
  "power".
  - Recursos (pilha de 50): tronco de madeira (`wood`), tábua de madeira (`plank`), galho
    (`stick`, antes "Graveto"), fibra (`fiber`), corda (`rope`), engrenagem de madeira
    (`wood_gear`), pedra (`stone`), lasca de pedra (`flint`), argila (`clay`), areia (`sand`),
    bloco de pedra (`stone_block`), carvão (`coal`), minérios de ferro, cobre e estanho
    (`iron_ore`, `copper_ore`, `tin_ore`), tijolo (`brick`), vidro (`glass`), mistura de bronze
    (`bronze_mix`) e barras de cobre, bronze, ferro e aço (`copper_bar`, `bronze_bar`,
    `iron_bar`, `steel_bar`).
  - Fogueira (`campfire`, pilha de 10), ainda sem uso.
  - Ferramentas (pilha de 1): machado e picareta de pedra, cobre, ferro e aço
    (`stone_axe`, `copper_pickaxe`...), a serra de pedra (`stone_saw`), o pilão (`pestle`) e o
    martelo da construção (`hammer`). As de madeira saíram do jogo.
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

- Fabricado direto do inventário, seguindo o mapa de itens do usuário. O nível 0 é feito na
  mão; o resto pede uma estação ("station"): bancada geral (`workbench`), mesa de corte
  (`cutting_table`) e fornalha (`furnace`), em `Crafting.STATIONS`. Cada estação é uma peça da
  construção.
- Receitas (`Crafting.RECIPES`, por grupo):
  - Nível 0, na mão: 3 fibras → 1 corda; 2 troncos → 1 engrenagem de madeira; machado e
    picareta de pedra, 2 galhos + 2 lascas + 1 corda; martelo, 1 tronco + 2 pedras; fogueira,
    4 galhos + 4 pedras.
  - Bancada geral: serra de pedra (2 galhos + 3 lascas + 1 corda), pilão (2 pedras + 1
    galho), mistura de bronze (3 minérios de cobre + 1 de estanho, com o pilão no inventário),
    e machado e picareta de cobre, ferro e aço (3 barras + 2 galhos).
  - Mesa de corte: 1 tronco → 4 tábuas.
  - Fornalha: 1 tronco → 1 carvão; 2 minérios de cobre + 1 carvão → 1 barra de cobre; 1 mistura
    de bronze + 1 carvão → 1 barra de bronze; 1 argila → 1 tijolo; 1 areia → 1 vidro; 2
    minérios de ferro + 1 carvão → 1 barra de ferro; 2 barras de ferro + 1 carvão → 1 barra de
    aço. A fornalha é instantânea (sem tempo de queima).
  - Bigorna (`anvil`, custo alto): 2 barras de cobre, ferro ou aço → 1 chapa do mesmo metal;
    1 barra de ferro → 4 pregos; 4 barras de ferro → 1 engrenagem de ferro.
  - Pá de pedra, na mão: 2 galhos + 2 lascas + 1 corda.
- Tudo o que se faz na mão também sai na bancada geral (`Crafting.made_at`).
  - Saíram: as ferramentas de madeira, os galhos e o bloco de pedra feitos na mão.
- "tools" numa receita: itens que precisam estar no inventário mas não se gastam (o pilão).
- `missing` diz o que falta (também as "tools"), `blocker(inventário, receita, estações := [])`
  diz por que não dá ("Precisa de fornalha perto", "Falta material" ou "Inventário cheio") e
  `craft` gasta e guarda. A estação vem da peça sob a mira (`Builder.aimed_station`, sessão
  Construção).
- Modo criativo (`Crafting.creative`): fabricar não pede nem gasta ingredientes, mas a estação
  continua exigida e o inventário cheio impede. Quem liga é o interruptor do menu de pausa
  (sessão UI).

### Save dos mundos

Arquivos: `scripts/save/world_saves.gd` e `scripts/save/world_session.gd`. O menu de mundos é da
sessão UI.

- Cada mundo é um arquivo `user://mundos/<id>.cfg` (ConfigFile). A seção `[mundo]` tem nome,
  seed, tipo de terreno (`WorldGen.TerrainType`, normal ou plano; mundos antigos são normais) e
  as datas de criação e da última vez jogado.
- `WorldSaves` (estático): `list` (do jogado por último para o mais antigo), `create(nome, seed
  := -1, tipo_de_terreno := NORMAL)` (sorteia a seed com -1; nomes repetidos ganham ids diferentes), `rename`, `delete`,
  `info`, `exists`. `WorldSaves.current` é o mundo que a cena do jogo abre.
- `WorldSession` (o nó `world` em `terrain_demo.gd`): `open(params)` escolhe o mundo (o atual,
  senão o último jogado, senão cria "Mundo 1" com a seed que estava no painel) e põe a seed e o tipo de
  terreno dele nos parâmetros antes de gerar o terreno. Os outros parâmetros do terreno e o modo criativo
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

### 2026-11-29

- Itens e receitas dos níveis 0 e 1 do mapa de itens: fibra, corda, engrenagem de madeira,
  lasca de pedra, argila, areia, minérios de cobre e estanho, tijolo, vidro, mistura de bronze,
  barras de cobre e bronze, fogueira, serra de pedra, pilão e ferramentas de cobre. As
  ferramentas de madeira saíram; árvore, pedra e minério pedem a ferramenta de pedra.
- Recursos catados com a mão no chão e depósitos infinitos de argila, areia e pedra; as pedras
  soltam lascas. Receitas por estação (bancada geral, mesa de corte, fornalha) e ferramentas que
  não se gastam ("tools"). Teste da coleta em `tests/test_harvest.gd`.
- Machado e picareta na mão, balançando a cada golpe.
- Tipo de terreno gravado no save do mundo.

### 2026-12-16

- Bigorna como estação, com chapas de cobre, ferro e aço, pregos e engrenagem de ferro.
- Pá de pedra (ferramenta "shovel") e terra, o item que sai ao cavar e aterra o chão (a
  mecânica é da sessão Terreno). O inventário explica a pá na caixa de detalhes.

### 2026-12-19

- A bancada geral também faz as receitas da mão. A pá só cava terra; a pedra e os minérios pedem
  a picareta (sessão Terreno). Argila e areia ficaram sem origem com a saída dos depósitos.
