# Histórico de alterações (sessão Construção)

Este documento descreve as mecânicas e os recursos que a sessão Construção adicionou ao jogo: o
sistema de construção do jogador, com peças modulares e grade opcional. Ele é atualizado a cada
commit dessa sessão: quando algo daqui muda, a descrição é corrigida e a mudança entra no
registro do fim. Os itens, o craft e o conteúdo dos baús são da sessão Logística; as telas, da
sessão UI; o save do mundo, da sessão que criou `scripts/save/`.

## Recursos atuais

### Peças

Arquivo: `scripts/building/build_pieces.gd`.

- As peças são caixas (algumas inclinadas) que viram uma malha só, com cor por vértice no
  `prop_toon` (contorno só na silhueta). A arte é provisória; as medidas, não.
- Escala: célula da grade de 5 m e parede de 4 m de altura (o jogador é uma cápsula de 1,8 m).
  As peças são desenhadas em "unidades de desenho" e crescem por `SCALE` = (2; 1,6; 2): mudar o
  tamanho de tudo é mudar só isso. Caixas inclinadas (telhado, escada) são recalculadas para a
  inclinação continuar certa com a escala diferente na altura.
- Materiais: madeira (gasta tábuas) e pedra (gasta blocos de pedra). Porta, janela e baú são
  sempre de madeira; as estações têm custo e modelo próprios.
- Grupos e peças, com o custo em unidades do material:
  - Base: fundação (6), piso (3), parede (4), pilar (2).
  - Aberturas: parede com vão de porta (3), parede com vão de janela (3), porta (4 tábuas e 2
    gravetos), janela (2 tábuas e 2 gravetos). O vão da porta tem 2 x 3,2 m; o da janela, 2 x
    1,68 m com o peitoril a 1,28 m.
  - Telhado e escada: telhado (4), cumeeira (4), escada (5).
  - Meias peças: meia parede (2), meio piso (2).
  - Estações e móveis: bancada geral (6 troncos, 4 pedras e 2 cordas), mesa de corte (8
    troncos, 1 serra de pedra e 2 engrenagens de madeira), fornalha (12 pedras e 6 argilas) e
    baú (8 tábuas). A fornalha e o baú ficam em meia célula.
- Porta e janela são peças separadas: a parede tem só o vão, que fica aberto ou recebe a peça.
- O pilar fica em pé (nas quinas) ou deitado (nas linhas), encosta na face das paredes e tem
  altura escolhida.
- A escada vai da borda da célula até o topo da peça logo depois da ponta de cima (sem peça, a
  altura de uma parede), de 0,5 a 5 m (45°, o máximo que o jogador sobe), com degraus de uns
  30 cm (pelo menos 8). O jogador sobe por uma rampa invisível pelo meio dos degraus.
- Estações de craft (`Crafting.STATIONS`): bancada geral (`workbench`), mesa de corte
  (`cutting_table`) e fornalha (`furnace`). Os modelos vêm do Blender (`fontes/estacoes_anime/`,
  `BuildPieces.MODELS`), montados numa malha só com a cor no vértice. A colisão é feita de
  caixas (`BuildPieces.parts`), sem os enfeites miúdos: tampo e pernas da bancada, tampo e disco
  da serra da mesa de corte, corpo e chaminé da fornalha.
- Baú: cerca de 2 x 1 x 1,4 m (`CHEST_SCALE`), com tampa, cintas e fecho.

### Peças de tamanho livre

Arquivos: `scripts/building/build_pieces.gd` e `scripts/building/builder.gd`. Esta parte vale
por cima do que a seção Peças diz das peças de tamanho fixo.

- Grupos: Base (fundação, piso, parede, pilar), Aberturas (vão de porta, vão de janela, porta,
  janela), Telhado e escada (telhado, cumeeira, oitão, escada) e Estações e móveis. As meias
  peças e as paredes com vão saíram: os saves antigos viram a peça nova com o formato certo
  (`Builder.OLD_PIECES`), com a porta ou janela no vão do meio.
- As peças de base, o telhado e a escada são esticadas com o mouse, e o custo é por metro
  quadrado (ou por metro, no pilar):
  - Parede e escada: o 1º clique marca o começo, o mouse estica o comprimento, o 2º fixa, o
    mouse escolhe a altura e o 3º coloca. A parede pode ir em qualquer ângulo, e as pontas
    encaixam nas de outras paredes, fechando a quina.
  - Piso e fundação: dois cantos, num retângulo que segue a grade da construção; a fundação
    ainda sobe a altura antes do 3º clique. O piso esticado até uma parede cobre o topo dela.
  - Pilar: em pé, marca um ponto e sobe a altura (embaixo de uma peça, fica pendurado nela);
    deitado (a viga), marca uma ponta e estica até a outra, rente à parede em que começou.
  - Telhado e cumeeira: dois cantos e a altura. A água sobe para longe da câmera, e a tecla de
    girar vira de 90° em 90°. O oitão fecha o triângulo embaixo do telhado. Na cumeeira, o
    beiral da frente pode ficar em outra altura.
  - Telhado pronto: mirando nele com a mesma peça, o lado mais perto da mira fica marcado; o
    clique pega, o mouse estica ou encolhe (ao longo da subida a inclinação fica a mesma) e o
    2º clique confirma, pagando a diferença ou devolvendo. ↑/↓ sobem e descem o lado pego: o
    topo, o beiral ou, pela lateral, o telhado inteiro.
  - As paredes embaixo de um telhado sobem até ele (o enchimento acompanha a inclinação).
  - Escada: largura e número de degraus escolhidos (↑/↓, ações `build_more` e `build_less`),
    de 1 a 8 m de largura e 2 a 40 degraus; também desce, do alto de uma base até o chão.
- O clique direito sem arrastar volta um passo. As medidas aparecem em cima do fantasma
  ("3,5 × 4 m"), e a grade aparece em volta da mira, com as pontas em passos fixos.
- Vão de porta e de janela: ferramentas que abrem o buraco numa parede pronta. O 1º clique
  marca um canto e o mouse estica o vão até o tamanho escolhido; o 2º abre. Mostra o tamanho e
  quanto sobra de parede de cada lado, e a porta ou janela entra esticada no tamanho do vão. A tecla
  de desmontar mirando num vão aberto fecha. Porta e janela entram no vão mirado do tipo delas.
- Menu de peças em duas linhas: em cima a estrutura, embaixo o que entra nela.
- Bigorna (`anvil`): estação de ferraria em meia célula, por 5 barras de ferro, 10 pedras e 2
  engrenagens de madeira.

### Colocar e desmontar

Arquivos: `scripts/building/builder.gd` e `scripts/terrain_demo.gd`.

- O martelo (item da Logística, receita 1 tronco e 2 pedras) na hotbar liga a construção. A mira
  mostra a peça como fantasma: verde se pode colocar, vermelho se não, e o motivo aparece no
  painel ("Já tem uma peça aqui", "Você está no caminho", "Longe demais", "Falta material", "Mire
  numa parede com vão de porta"...). Clicar sem poder faz o fantasma tremer.
- Colocar gasta o material na hora (no modo criativo, nada), com um pulinho da peça e poeira.
  Alcance de 12 m do jogador.
- Grade ligada: cada construção tem a própria grade, alinhada à primeira peça (que segue a
  direção da câmera, em qualquer lugar do terreno). As peças seguintes encaixam nela: piso e
  telhado no meio das células, paredes nas linhas, pilar em pé nas quinas, altura em passos de
  2 m. Mirando no chão perto de uma construção (até 5 m), a peça encaixa no nível dela.
- Grade desligada: posição exata da mira e giro de 15° em 15°.
- Teclas (ações do GameSettings, trocáveis no menu de pausa): B menu de peças, T girar (90° com a
  grade), V grade, X desmontar, C deitar ou levantar o pilar, ↑/↓ mais ou menos degraus na
  escada. A altura das peças é escolhida com o mouse (Peças de tamanho livre).
- Altura (↑/↓, passos de 25 cm): a primeira fundação de uma construção fica de 0 a 2 m acima do
  chão; o pilar, de 0 a 4 m acima do nível da grade ou do pé da parede.
- A conferência de sobreposição encolhe cada caixa 25 cm de cada lado: encostar pode (paredes na
  mesma quina, escada entre paredes), entrar não. Na escada contam os degraus, a meia espessura
  de parede para dentro das pontas da célula.
- Desmontar (X com o martelo) devolve tudo o que foi pago, com a porta ou janela do vão. Baú com
  itens não desmonta ("Esvazie o baú primeiro").
- Quebrar golpeando: sem o martelo, o ataque golpeia a peça mirada a até 3 m, um golpe a cada
  0,4 s segurando. Madeira em 5 golpes e pedra em 8 com a mão; machado e picareta aceleram como
  nas árvores e pedras. A peça treme a cada golpe e mostra "Quebrando ... %" embaixo da mira;
  quebrada, devolve metade do que custou.
- Porta: sem o martelo, o clique abre (para o lado de longe do jogador) e fecha.
- Baú: sem o martelo, o clique abre (`chest_opened`, a tela é da UI); longe mais de 4,5 m, o
  Builder avisa (`chest_left`). Cada baú tem o próprio inventário de 24 espaços.
- Estação: mirando nela a até 3,5 m (`Builder.aimed_station`, a mesma mira do baú), a tecla de
  usar abre a tela de craft dela; a tela fecha 1 m além disso. `station_of(peça)` diz a
  estação de uma peça.
- `struck` a cada golpe numa peça (para a animação da ferramenta na mão) e `placed_positions()`
  para o mapa do jogador marcar as construções.

### Menu de peças e painel

Arquivos: `scripts/building/build_menu.gd`, `scripts/building/build_hud.gd` e
`scripts/building/build_thumbnails.gd`.

- Menu (tecla B com o martelo): material em cima (Madeira, Pedra), peças em cartões por grupo com
  miniatura 3D, nome e custo (vermelho se falta), descrição e custo contra o que tem embaixo.
  Clicar escolhe e fecha; B, Esc ou clique fora fecham. Cabe numa janela de 1152 x 648.
- Miniaturas desenhadas uma vez ao abrir o jogo numa SubViewport com mundo próprio.
- Painel no canto de baixo à esquerda (o da direita é a ajuda de teclas), só com o martelo:
  miniatura, nome, grade, altura, custo contra o que tem, motivo de não poder colocar, a peça
  sob a mira para desmontar e as teclas. Com o painel do desenvolvedor aberto, ele desvia.
- Embaixo da mira: abrir ou fechar a porta, abrir o baú e o progresso de quebrar.

### Save

- As peças entram no save do mundo na seção "construcao": tipo, material, posição, grade, o que
  foi pago, formato (pilar em pé, altura da escada), porta ou janela do vão (aberta ou fechada) e
  o conteúdo dos baús. Peça que não existe mais é descartada com erro.

### Degrau do jogador

Arquivo: `scripts/test_player.gd`.

- Andando, o jogador sobe sozinho quinas de até 50 cm (pedrinhas, quinas do relevo, fundação
  baixa): se o passo bate numa quina baixa, ele sobe por cima e o encaixe no chão o desce do
  outro lado. Teto em cima ou parede mais alta continuam bloqueando.

### Testes

- `tests/test_building.gd`: peças de tamanho livre (parede, fundação e piso, pilar, telhado e
  cumeeira em cima de quatro paredes, saves antigos), encaixe, custo e devolução, vãos, bloqueios, altura, pilar, escada
  (altura medida, entre paredes), estações (modelo, custo e mira), baú, quebrar golpeando e save.
- `tests/test_movement.gd`: o jogador passa por borda, pedrinha e degrau de 40 cm e para na parede
  de 1,2 m, com colisão de verdade.

## Registro

### 2026-11-22

- Sistema de construção: martelo, peças de madeira e pedra, grade por construção, porta e janela
  nos vãos, menu de peças e painel, fundação e pilar com altura, escada até o topo da peça à
  frente, fornalha, baú, desmontar e quebrar golpeando, save das peças e degrau do jogador.
  Commit conjunto com o trabalho pendente das outras sessões.

### 2026-11-29

- Bancada geral e mesa de corte entram como estações, e as três estações (com a fornalha) usam
  os modelos do Blender, com colisão em caixas e custo dos itens novos. A estação abre mirando
  nela, como o baú, em vez de pela distância.

### 2026-12-16

- Peças de tamanho livre esticadas com o mouse: parede, piso, fundação, pilar e viga, telhado,
  cumeeira, oitão e escada com largura e degraus escolhidos. Vãos de porta e janela abertos numa
  parede pronta; as meias peças e as paredes com vão saíram, com conversão dos saves. Menu de
  peças em duas linhas e bigorna como estação.

### 2026-12-19

- Vãos de porta e janela com tamanho escolhido, telhado pronto que estica e sobe pelos lados,
  cumeeira com beirais em alturas diferentes e paredes que sobem até o telhado.
