# Histórico de alterações (sessão Vegetação)

Este documento descreve as mecânicas e os recursos que a sessão Vegetação adicionou ao jogo:
árvores, pinheiros, cactos e pedras no mapa, grama, folhas caindo e a terra das clareiras. Ele é
atualizado a cada commit dessa sessão: quando algo daqui muda, a descrição é corrigida e a
mudança entra no registro do fim. Os modelos do Blender, a luz toon, o contorno, o céu e as
nuvens são da sessão Design (`historico.md`).

## Recursos atuais

### Árvores, pinheiros, cactos e pedras no mapa

Arquivos: `scripts/terrain/prop_meshes.gd` (malhas), `scripts/terrain/chunk_builder.gd`
(posições), `shaders/prop_textured.gdshader` (copas) e `shaders/prop_toon.gdshader` (troncos e
pedras).

- **Malhas:**
  - A árvore e o pinheiro vêm do Blender e são escalados para 10 m e 12 m.
  - Os galhos levam a cor do tronco por vértice. A copa é feita de cartões fechados no próprio
    centro: o canto fica no UV2, e o shader abre cada cartão de frente para a câmera.
  - Na sombra, a "câmera" é o sol, então a sombra da copa também sai cheia.
  - O cacto (4,5 m) e o monte de pedras (3 m) juntam as peças do arquivo numa malha só
    (`_merged`). Cada peça leva a cor do próprio material, e o AO vem da cor por vértice.
  - O cacto não leva contorno, de perto e de longe: o material marca rugosidade 0,25 e o
    contorno pula esses pixels. O impostor copia essa marca.
- **Copa:**
  - Uma rampa de luz em degraus multiplica a cor base, então o matiz não muda.
  - O AO do Blender escurece o miolo dos tufos.
  - Um gradiente escurece o lado da copa oposto ao sol, igual em toda árvore.
- **Vento** em duas camadas: o tufo balança, com peso pela altura para o tronco ficar parado,
  e cada folha gira no próprio centro.
- **Posições:**
  - O mapa é uma grade. Cada célula sorteia um objeto conforme o bioma e sai um pouco do
    centro. A posição depende só da célula, então chunks vizinhos concordam.
  - Dois objetos nunca ficam mais perto que a soma dos raios de chão. Na árvore, o raio é o
    tronco, então as copas podem se tocar. Na disputa, árvore ganha de cacto, que ganha de
    pedra.
  - A pedra acompanha 70% da inclinação do chão e afunda o resto, para não ficar com vão.
  - Cada tipo tem escala e variedade de tamanho próprias.

Menu, na aba Vegetação, em "Vegetação e rochas":
- **Densidade:** espaçamento da grade e a quantidade de cada objeto por bioma.
- **Aparência:** escala geral e inclinação máxima.
- **Tamanho de cada objeto:** escala e variedade da árvore, do pinheiro, do cacto e da rocha.
- **Vento:** força do movimento e velocidade.
- **Distâncias:** impostores ligados ou não e onde cada nível de detalhe começa.

### Recursos do mundo

Arquivos: `scripts/terrain/chunk_builder.gd` (posições), `scripts/terrain/prop_meshes.gd`
(malhas), `scripts/terrain/terrain_chunk.gd`, `shaders/prop_toon.gdshader` e
`shaders/terrain_toon.gdshader`. O que cada um solta é da sessão Logística.

- **Tipos novos** em `ChunkBuilder.Prop`, no fim da lista para não mexer nos mundos salvos
  (perdem a disputa de lugar para os antigos):
  - moita de fibra (`fontes/arbusto_anime/`), montada como a árvore;
  - lascas de pedra soltas no chão e de 1 a 3 em volta de cada pedra ou minério (chance
    `flints_near`), feitas por código;
  - minérios de ferro, cobre e estanho com modelo novo (`fontes/minerios/`): pedra lascada com
    veios em relevo, em quatro formas, com três tons por peça; cobre e estanho em duas formas;
  - depósitos de argila (beira de rio e lago, manchas na terra baixa e fundo dos vales), de
    areia (praia e deserto) e de pedra, com modelos de `fontes/deposito_*`.
- Miúdos (fibra, lasca) e depósitos não têm colisão nem impostor e só são desenhados de perto.
- **Depósitos no chão:** a base dobra para seguir o relevo (8 desníveis medidos em volta vão ao
  shader pelo INSTANCE_CUSTOM), a grama sai de cima deles (círculos que a `GrassField` confere
  em cada tufo) e, na argila e na pedra, o chão em volta fica revolvido
  (`textures/chao_deposito.png`, de `fontes/chao_deposito/`), com a borda recortada por ruído.
  Nenhum depósito chega perto da borda do chunk.
- **Menu**, em "Vegetação e rochas": "Recursos do mundo" (quantidade de cada um) e "Depósitos no
  chão" (quanto a base segue o relevo, altura, raio sem grama e raio, tamanho e recorte do chão
  revolvido). Cada recurso tem escala e variedade em "Tamanho de cada objeto".

### Flores e borboletas

Arquivos: `scripts/terrain/grass_field.gd`, `scripts/terrain/butterflies.gd`,
`shaders/flower.gdshader` e `shaders/butterfly.gdshader`. Imagens em `registro/flores/` e
`registro/borboletas/`.

- Sete flores do campo: malva, tremoço, papoula, margarida, centáurea, dedaleira e genciana.
  Cada flor são dois cartões de pé cruzados, com o desenho de lado, e um deitado com o desenho
  visto de cima. O caule e as folhas pegam a cor da grama do chão; só as pétalas têm cor própria.
- Nascem no lugar de alguns tufos de grama, em manchas de uma espécie só com outras espalhadas,
  e herdam do tufo tudo o que decide onde há grama (bioma, clareiras, depósitos, chão cavado). O
  jogador não amassa as flores.
- Menu Vegetação e rochas > Flores: densidade na planície e na floresta, quanto do campo tem
  flores, tamanho das manchas e das flores. Um submenu por bioma dá o peso de cada espécie (na
  floresta, mais dedaleira e genciana).
- Borboletas: algumas flores ganham uma, que voa em volta dela batendo as asas e às vezes
  plana. Todo o voo é do shader. O menu Borboletas ajusta quantas a cada 100 flores, tamanho,
  raio, altura, velocidade do voo e batida das asas.

### Folhas caindo

Arquivo: `scripts/terrain/falling_leaves.gd`.

- Só as 10 árvores mais perto da câmera, até 45 m, soltam folhas.
- Um grupo pequeno de emissores passa de árvore em árvore conforme a câmera anda, então o
  resto da floresta não custa nada.
- As folhas nascem na casca da copa, usam o material da copa sem vento e duram 7 segundos.

Menu: Vegetação e rochas > Folhas caindo (liga e desliga, folhas por árvore).

### Grama pintada

Arquivos: `scripts/terrain/grass_field.gd` e `shaders/grass.gdshader`. Guia de referência:
`guias/grama-pintada.md`.

- A grama só existe num raio em volta do jogador, dividido em blocos de 16 m. Cada bloco é um
  MultiMesh gerado numa thread, e os blocos entram e saem conforme a câmera anda.
- Cada tufo é um cartão recortado em pincelada, com 4 desenhos.
- O tufo pega a cor e a luz do chão no ponto onde nasce, então sai do terreno sem emenda.
- A folha tem degradê: base escura e ponta clara puxada para o amarelo.
- A grama encolhe até sumir nos últimos 25% do raio, para a borda não aparecer.
- **O jogador amassa a grama:** um rastro de até 24 pontos deita os tufos por onde ele passa.
  Eles levantam aos poucos.
- **Planície e floresta têm parâmetros próprios.** Os vales da montanha usam os da floresta.
  O chunk diz, por vértice, quanto do chão é floresta, e cada tufo mistura os dois conjuntos.
- **Clareiras:**
  - Um ruído grande decide onde a grama é cheia, rala ou some.
  - A "quantidade" é a fração da área que vira clareira. Uma tabela de quantis
    (`GrassField.clearing_threshold`) converte essa fração no corte do ruído.
  - O tamanho escala o ruído sem mudar a quantidade.
- O ruído usa um hash sem seno (Hoskins), que dá o mesmo valor na GPU e no GDScript. Assim a
  grama, gerada no script, e a terra, pintada no shader, concordam.

Menu: Vegetação e rochas > Grama.
- Liga e desliga, raio em volta do jogador.
- Pisada: liga e desliga, quanto a grama deita, segundos para levantar.

Menu: Vegetação e rochas > Grama da planície e Grama da floresta e vales. Cada um tem:
- tufos por m²;
- quantidade de clareiras;
- tamanho das clareiras;
- passagem até a grama cheia;
- tamanho dos tufos e variação de tamanho;
- escuro da base e brilho da ponta;
- manchas de cor no chão e o tamanho delas.

### Grama nos vales da montanha

Arquivos: `scripts/terrain/chunk_builder.gd` e `scripts/terrain/world_gen.gd` (`valley_at`).

- O fundo dos vales da montanha vira gramado verde, com a grama da floresta.
- O trecho do vale que passa de rocha a gramado é `VALLEY_GRASS`.
- O vale nunca recebe neve, mesmo acima da linha da neve.

### Cor do chão em manchas orgânicas

Arquivo: `shaders/terrain_color.gdshaderinc`, usado pelo terreno e pela grama.

- As manchas de cor usam ruído Perlin em fbm de 4 oitavas, giradas e com distorção, como
  pinceladas que se ligam.
- Cada bioma tem a própria força e o próprio tamanho das manchas.

### Terra nas clareiras

Arquivos: `shaders/terrain_color.gdshaderinc` e `textures/terra_pincelada.png`.

- Onde a grama fica abaixo de uma densidade, o chão vira terra pintada. A grama e a terra leem
  o mesmo ruído, então a grama some exatamente onde a terra aparece.
- A borda é torta e manchada, como pincelada, com largura ajustável.
- A textura é uma imagem pintada sem emenda, de 512 px, com tons de marrom e pedrinhas.
- No jogo, a imagem é lida duas vezes em escalas e ângulos diferentes, misturadas por ruído,
  para não se notar a repetição. Por cima vão manchas úmidas e secas.

Menu: aba Terreno > Terra.
- **Onde aparece:** força na planície, força na floresta e vales, onde a grama tem menos de,
  suavidade da borda.
- **Aparência:** tamanho da textura, quebra da repetição, brilho, manchas úmidas e secas e o
  tamanho delas.

## Registro

### 2026-11-10

- **Commit `ac669f4`** (feito junto com a sessão Design):
  - Árvore, pinheiro e pedras no mapa, com copa em cartões, rampa de luz, AO, vento e
    impostores ajustados.
  - Distância mínima entre objetos, pedras inclinadas com o chão e tamanho por objeto.
  - Folhas caindo.
  - Grama pintada com pisada, parâmetros por bioma e grama nos vales.
  - Manchas do chão em Perlin.
  - Terra nas clareiras com o menu Terra.
  - Hash sem seno.
- **Commit `b508f91`:**
  - O cacto passa a ser o modelo do Blender, montado como as pedras, e fica sem contorno.
  - As clareiras da grama ganham quantidade e tamanho separados por bioma.
- **Criação deste documento.**

### 2026-11-29

- Recursos do mundo: moita de fibra, lascas, minérios de ferro, cobre e estanho com modelo novo
  e depósitos de argila, areia e pedra que seguem o relevo, tiram a grama e revolvem o chão em
  volta. Commit conjunto feito pela sessão commit.

### 2026-12-16

- Flores do campo em manchas no meio da grama, com sete espécies e pesos por bioma, e borboletas
  voando em volta delas.
