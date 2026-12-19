# Histórico de alterações (sessão Design)

Este documento descreve as mecânicas e os recursos visuais que a sessão Design adicionou ao jogo.
Ele é atualizado a cada commit dessa sessão: quando algo daqui muda, a descrição é corrigida e a
mudança entra no registro do fim. O terreno, os rios, os impostores, o menu e o jogador de teste
são da sessão Terreno e ficam na parte dela, no fim deste documento.

## Recursos atuais

### Luz toon

Arquivo: `shaders/toon_light.gdshaderinc`. É a luz comum do terreno, das rochas, dos troncos e da
grama. Cada material inclui o arquivo e chama `toon_light()` dentro de `light()`.

- A sombra própria é um degrau curto, num tom frio e lavanda da própria cor, nunca cinza.
- A sombra projetada fica um degrau mais escura que a sombra própria.
- O brilho é grande e de borda macia, só onde a luz bate em cheio.
- O rim é fino e claro, no contorno do lado iluminado.
- Do lado da sombra, a borda recebe uma luz rebatida fraca.
- Cada shader ajusta os valores com `#define` antes de incluir o arquivo (`TOON_SHADE`,
  `TOON_HIGHLIGHT`, `TOON_RIM` e outros).

Menu: Visual > Luz (altura, direção e força do sol, luz ambiente, distância da sombra).

### Contorno

Arquivo: `shaders/outline_post.gdshader`, montado em `scripts/terrain_demo.gd`
(`_build_outline`).

- É um pós-processamento: um quadrado preso à câmera lê a profundidade e a normal da tela.
- Desenha linha na silhueta, onde o vizinho está bem mais longe, e na quina, onde a normal vira
  de repente.
- A linha usa a cor do objeto escurecida e puxada para roxo escuro, nunca preto chapado.
- Afina e some com a distância (60 a 220 m).
- Os materiais marcam na rugosidade o que o contorno deve pular:
  - 0,5 marca vegetação (árvores e grama);
  - 0,25 marca peças que nunca levam contorno (o cacto).

Menu: Visual > Contorno.
- "Espessura do contorno": 0 desliga e tira o custo.
- "Contorno em árvores e grama".

### Céu anime

Arquivo: `shaders/sky_anime.gdshader`, montado em `_build_environment` de
`scripts/terrain_demo.gd`.

- Degradê do topo para o horizonte, com uma curva ajustável.
- Disco do sol e halo em volta.
- As nuvens só aparecem na tela, não no reflexo. Por isso o reflexo usa uma resolução pequena
  (64).

### Nuvens com sombra no chão

Arquivos:
- `shaders/clouds.gdshaderinc`;
- as imagens `textures/nuvem_perlin_1.tres`, `nuvem_perlin_2.tres` e `nuvem_perlin_3.tres`;
- as globais em `project.godot > [shader_globals]`;
- a parte de script em `_apply_clouds` de `scripts/terrain_demo.gd`.

Como funcionam:
- As nuvens ficam numa camada plana, na altura do menu.
- A forma soma três imagens de ruído Perlin sem emenda:
  - a grande dá o formato da nuvem;
  - a média quebra o contorno;
  - a pequena deixa a borda fofa.
- Cada imagem é lida girada num ângulo diferente, e a grande é lida duas vezes. Um ruído de
  região bem maior deixa umas áreas mais carregadas e outras limpas. Isso evita fileiras e
  repetição.
- No céu, a nuvem é pintada com quatro cores: luz, base, meia sombra e sombra. A luz vem da
  diferença de densidade na direção do sol, com ruído para dar o aspecto fofo.
- No chão, o ponto da camada é achado na direção do sol. Como o céu e o chão leem a mesma
  densidade, a sombra cai embaixo da nuvem que aparece no céu.
- A sombra multiplica a sombra projetada, e a luz toon recorta o resultado no mesmo degrau. Ela
  aparece no terreno, nas rochas, nos troncos, na grama, nas copas, nos impostores e no cacto.

Menu: Visual > Nuvens.
- Formato:
  - quantidade;
  - tamanho das nuvens (300 a 12.000 m);
  - altura;
  - velocidade;
  - suavidade da borda;
  - variação entre regiões.
- Camadas: peso das imagens grande, média e pequena, e quantas vezes a média e a pequena se
  repetem.
- Pintura do céu:
  - as quatro cores;
  - onde começa cada faixa e a largura da passagem entre elas;
  - deslocamento da luz e contraste;
  - escuro do miolo;
  - quantidade e tamanho do ruído.
- Sombra:
  - "Sombra no chão" liga e desliga;
  - "Tamanho da sombra" de 0,3 a 2, com 1 igual à nuvem.

### Modelos anime feitos no Blender

Cada modelo tem uma pasta em `fontes/` com os scripts que geram, calculam o AO e exportam, e o
`.blend`. Todos seguem o mesmo estilo:
- formas grandes e claras;
- cor em rampa de degraus (Shader to RGB e Color Ramp constante), com a sombra no mesmo matiz,
  puxada para o frio;
- AO calculado por raios e gravado na cor de vértice, que vai para o glb como `COLOR_0`.

A sessão Vegetação é quem coloca os modelos no mapa.

| Modelo | Arquivo no jogo | Fonte | O que é |
|---|---|---|---|
| Árvore | `models/arvore_anime.glb` | `fontes/arvore_anime/` | Galhos em malha e copa em tufos de cartões com alpha, com a normal de esfera por tufo. |
| Pinheiro | `models/pinheiro_anime.glb` | `fontes/pinheiro_anime/` | Mesma técnica da árvore, com cartões de agulhas. |
| Pedras | `models/pedras_anime*.glb` (fora do jogo) | `fontes/pedras_anime/` | Montes de pedras facetadas, com chanfro fino e AO por face. Hoje só referência: o jogo gera as pedras por código. |
| Cacto | `models/cacto_anime.glb` | `fontes/cacto_anime/` | Saguaro de 10 gomos, dois braços e um broto, com espinhos em tufos e uma flor rosa no topo. |

Detalhes no jogo:
- **Tronco da árvore:** marrom pastel e claro, `Color(0.66, 0.53, 0.43)`, no `TREE` de
  `scripts/terrain/prop_meshes.gd`. O pinheiro continua com o tronco escuro.
- **Cacto:**
  - Tem shader próprio, `shaders/prop_cactus.gdshader`, que repete o material do Blender:
    - cada peça (corpo, espinhos, flor e miolo) tem a própria rampa em degraus;
    - o AO segue a mesma curva do Blender, elevado à força da peça e esticado de 0,45 a 1;
    - não tem brilho nem rim;
    - desenha os dois lados, para os espinhos aparecerem também de trás.
  - `PropMeshes._merged` grava a peça no UV.x da malha.
  - O impostor de longe ainda usa a luz de dois tons comum.

### Pedras geradas por código

`scripts/terrain/rock_generator.gd` faz as pedras do mundo no lugar dos `pedras_anime*.glb`:
- Há seis pedras-base fixas (`RockGenerator.Base`), cada uma com a silhueta de uma pedra da
  referência: matacão, pico, agulha, oval, bola e cunha. Pontos-chave dão o volume e cortes
  lascados por cima dão as faces quebradas, com um chanfro fino nas arestas.
- O gerador não inventa formas: junta de 1 a 5 pedras-base num grupo, mudando escala, esticada,
  giro e inclinação. Os mesmos parâmetros (`DEFAULT_PARAMS`) e a mesma semente dão sempre o
  mesmo grupo.
- Cada tipo de pedra do mundo é uma receita (`RockGenerator.RECIPES`) com semente fixa,
  escalada para a altura do jogo (`PropMeshes.ROCK_HEIGHTS`) e sem passar da vaga que o terreno
  reserva para ela.
- A cor é o cinza-azulado `ROCK_BASE`, com ±5% de tom por face, como pincelada. O AO vai na cor
  de vértice, por face: escurece perto do chão e onde uma pedra encosta na outra.
- A vitrine das pedras fica na cena de teste do desenvolvedor (`scripts/terrain/rock_showcase.gd`):
  as pedras-base, uma grade de grupos com os parâmetros de um menu (R troca a semente) e os
  tipos do mundo na altura do jogo, todos com colisão.

### Nuvens 3D

Arquivos: `scripts/terrain/cloud_meshes.gd` e `shaders/cloud_mesh.gdshader`.

- Visual > Nuvens > "Tipo de nuvem" escolhe entre a camada plana pintada no céu e as nuvens 3D
  (o padrão). As 3D são blocos de esferas em cima das partes grossas da camada, com a mesma conta
  do `clouds.gdshaderinc` feita na CPU; a camada some do céu e a sombra no chão continua a dela.
- A luz usa a direção que sai do centro da nuvem, e não a de cada esfera, então a nuvem inteira
  pega luz e sombra como uma forma só, nas mesmas faixas de cor da camada. Ruído na superfície,
  base mais escura e borda clara com o sol atrás.
- As esferas andam com o vento junto com a sombra. As nuvens são refeitas em volta da câmera
  quando ela se afasta, numa grade fixa no mundo.
- O submenu Visual > Nuvens 3D ajusta espessura mínima, distância entre nuvens, largura, esferas
  por nuvem, tamanho e altura das esferas, sorteio, luz e borda.
- Os protótipos das outras opções de nuvem (camada com cartões, híbrido e volume) ficam em
  `prototipos/nuvens/`, abertos pela página Protótipos do menu de mundos.

## Registro

### 2026-11-10

- **Commit `ac669f4`:**
  - Árvore, pinheiro e monte de pedras anime.
  - Luz toon comum.
  - Contorno em pós-processamento, com espessura e opção de pular a vegetação.
  - Tronco da árvore em marrom pastel.
  - Céu anime.
  - Nuvens de três imagens Perlin com quatro cores, sombra no chão e todos os ajustes no menu.
- **Commit `0b7ad05`:**
  - Cacto anime no Blender, exportado para `models/`.
  - Opção "Tamanho das nuvens" com faixa maior (300 a 12.000 m).
  - Nova opção "Tamanho da sombra".
- **Commit `0499b2d`:** shader próprio do cacto (`prop_cactus`), com as rampas e o AO do
  Blender, no lugar do `prop_toon`.
- **Criação deste documento.**

### 2026-11-30

- **Pedras geradas por código:** `RockGenerator` no lugar dos `pedras_anime*.glb`, com três
  formas novas (menir, laje e lajes encostadas).

### 2026-12-16

- Pedras refeitas a partir de seis pedras-base fixas juntadas em grupos, com a vitrine na cena
  de teste do desenvolvedor.
- Nuvens 3D de esferas (o novo padrão), com submenu próprio, e os protótipos de nuvem.

---

# Sessão Terreno

Esta parte descreve as mecânicas e os recursos que a sessão Terreno adicionou: o mundo
procedural, os biomas, as anomalias, os rios, o carregamento por chunks, os impostores, o menu
lateral, o mapa, o jogador e a câmera de teste. Ela é atualizada só quando o usuário pede um
commit: o que mudou é corrigido aqui e entra no registro do fim.

A vegetação (grama, folhas caindo, terra nas clareiras, variedade dos objetos) é da sessão
Vegetação, e a luz, o contorno, o céu e as nuvens são da sessão Design.

## Recursos atuais

### Mundo determinístico

Arquivo: `scripts/terrain/world_gen.gd`.

- O mundo é uma função pura da seed e dos parâmetros. A ordem em que os chunks são gerados não
  muda nada, e o mesmo lugar sempre sai igual.
- Toda a aleatoriedade passa por um hash inteiro estável (`hash_int`).
- Qualquer mudança no menu gera um novo `WorldGen`. Os chunks antigos ficam na tela até os novos
  ficarem prontos, e o mundo velho só é liberado quando nenhuma thread usa mais ele.

### Terreno plano

Arquivos: `scripts/terrain/world_gen.gd` e `scripts/terrain/terrain_params.gd`.

- Parâmetro `terrain_type` (`WorldGen.TerrainType`): normal ou plano. No plano tudo fica na
  altura da planície, e os biomas só mudam a cor e a vegetação. Não há mar, anomalias nem rios.
- É escolhido ao criar o mundo (menu de mundos) e gravado no save dele (`WorldSession`).

### Biomas e sinergia

Cinco biomas: planície, floresta, montanha, mar e deserto.

- O mapa é dividido em regiões. Cada região é uma célula com um ponto sorteado dentro dela
  (irregularidade ajustável), e a borda entre regiões é distorcida por ruído.
- Um ruído Perlin de clima diz quanto cada bioma combina com a região. A quantidade de cada
  bioma pesa nessa escolha.
- **Sinergia:** cada par de biomas tem uma afinidade de 0 a 1 (por exemplo, deserto + mar 1,0 e
  deserto + montanha 0). Em três passadas, cada região olha as oito vizinhas e pode trocar para
  o bioma que combina melhor. Só metade das regiões muda por passada, para duas não ficarem
  trocando entre si.
- **Bioma tampão:** na última passada, uma região que ainda encosta num vizinho incompatível
  (afinidade abaixo de 0,15) vira o bioma que melhor faz a ponte entre os dois.
- **Tamanho de cada bioma:** cada bioma tem um multiplicador de 0,25 a 10. Uma região grande
  ocupa o lugar das vizinhas.
- A transição entre biomas é uma mistura de pesos que soma 1, com largura ajustável.

### Relevo

- Cada bioma tem a própria forma:
  - planície e floresta baixas e onduladas;
  - montanha com picos agudos (ruído ridged com agudeza e frequência próprias);
  - mar abaixo do nível da água, com profundidade ajustável;
  - deserto com dunas.
- O ruído do relevo é Perlin com oitavas, lacunaridade e ganho no menu.
- **Suavização** (`_apply_smoothing` em `scripts/terrain/chunk_builder.gd`):
  - mistura o relevo com uma versão borrada dele, na medida de cada bioma;
  - o raio vai até 400 m;
  - o borrão é feito numa grade que engrossa junto com o raio, então o custo quase não muda;
  - a grade é presa ao mundo, então a borda entre chunks continua batendo.
- O fundo dos vales da montanha vira gramado, e a cor e a grama de lá seguem a floresta.

### Anomalias

Manchas de relevo diferente dentro de um bioma:
- **Morros** na planície e na floresta;
- **Vales** na montanha;
- **Ilhas** no mar.

Como funcionam:
- Só o topo de um ruído Perlin vira relevo. Como o ruído segue quase uma curva normal (desvio
  medido de 0,23), a incidência é um corte por quantil: incidência 0,3 quer dizer cerca de 30%
  do bioma dentro de alguma mancha.
- A forma sobe aos poucos até o ponto mais forte do ruído, em cúpula, e não vira uma mesa.
- Cada anomalia tem duas camadas, uma de manchas maiores e outra de menores. A "Variação de
  tamanho" afasta as duas: com 0 são iguais; com 1 uma tem o dobro e a outra a metade.
- As anomalias aparecem no mapa, cada uma com a sua cor.

Menu: Anomalias, com incidência, tamanho, variação de tamanho e altura (ou profundidade) de cada
uma.

### Rios e lagos (desligados por padrão)

Arquivo: `scripts/terrain/river_network.gd`. A escavação e a água estão em
`scripts/terrain/chunk_builder.gd`. A opção "Gerar rios" começa desligada.

- **Nascentes só nas montanhas.** Cada uma procura um destino (mar ou lago) pelo grafo de
  regiões.
- **Campo de escoamento comum:** dois rios que se encontram viram um só, com a largura somada,
  em vez de se cruzarem.
- **Pesos do curso:** a nota de cada caminho junta rios mais compridos, seguir o declive, evitar
  cristas e um pouco de acaso.
- **Ramificações:** com uma chance e uma diferença de nota aceita, o rio se divide abaixo de uma
  altitude máxima. Braços quase paralelos não contam.
- **Busca pelo fundo do vale:** o rio procura, em faixas para os lados, o caminho mais baixo, e
  evita subidas.
- **Física:** a profundidade do canal vem da fórmula de Manning. A largura cresce pelo caminho,
  da nascente até a largura máxima.
- **Declives e cachoeiras:** onde o terreno cai mais que o declive máximo, o rio vira uma queda,
  com um poço no pé.
- **Lagos de cachoeira:** no pé da queda forma-se um lago, se o terreno em volta for plano o
  bastante. O tamanho segue a largura do rio.
- **Lagos soltos**, com densidade e raio próprios.
- **Interferência no terreno:** quanto o rio cava o vale e rompe cristas.

Ligação entre chunks:
- Cada chunk tem um plano leve (`ChunkPlan`), que existe mesmo sem o chunk estar carregado. Ele
  guarda os trechos de rio, as cachoeiras e as portas por onde o rio cruza a borda.
- Antes de gerar a malha, o chunk lê o próprio plano e o dos vizinhos. Assim o vale e a margem
  continuam sem emenda na borda.

Água:
- A água de rios e lagos é uma grade como o terreno. A margem nasce onde ela afunda no barranco,
  e dois rios que se juntam viram uma superfície só.
- `shaders/water_toon.gdshader` pinta faixas de cor pela profundidade e espuma dura na margem. A
  inclinação da água vira corredeira e, na parede, cachoeira.

Limitações conhecidas: com os rios ligados ainda há quinas e cortes no terreno em alguns lugares.

### Carregamento por chunks

Arquivos: `scripts/terrain/chunk_manager.gd` e `scripts/terrain/terrain_chunk.gd`.

- Os chunks em volta do jogador são carregados por distância, do mais perto para o mais longe.
  Raio padrão de 24 chunks, até 48.
- A geração roda no `WorkerThreadPool`, com threads ajustáveis. O resultado entra na cena
  aos poucos, alguns chunks por frame.
- Ao sair do raio mais a margem de descarte, o chunk é descartado.
- Os pesos dos biomas são calculados a cada 4 vértices e interpolados. A grade é alinhada ao
  mundo, por isso as bordas batem.
- **Colisão** só nos chunks em volta do jogador. O jogador espera o chão ter colisão antes de cair.
- A névoa começa numa fração da distância carregada e esconde a borda do mundo.

### Objetos no mapa e impostores

Posição dos objetos (`_place_props` em `scripts/terrain/chunk_builder.gd`):
- Uma grade fixa no mundo, com um sorteio por célula. O mesmo lugar sempre tem a mesma árvore.
- A densidade vem dos pesos dos biomas, então ela cai junto na transição.
- Cada objeto ocupa um raio no chão. Quando dois disputam o lugar, o mais importante fica.
- A pedra acompanha só parte da inclinação e afunda o que sobra de vão.

Impostores (`scripts/terrain/impostor_baker.gd`, `scripts/terrain/prop_lods.gd`,
`shaders/impostor.gdshader`):
- **Octaédricos de hemisfério:** cada atlas guarda o objeto visto de 8 × 8 direções de cima,
  em quadros de 128 px, com cor e normal.
- Os atlas são gerados ao abrir o jogo, numa única renderização: cada cópia do objeto é girada
  e posta na sua célula, diante de uma câmera ortográfica.
- As normais do atlas mantêm a sombra toon igual à da malha. A folhagem usa a mesma rampa de luz,
  e o cacto continua sem contorno.
- O nível de detalhe do atlas é calculado à mão, porque o modo de compatibilidade não tem
  `textureQueryLod`. Isso impede o objeto de sumir ao longe.
- **Três distâncias** (`PropLods.Tier`), decididas por chunk cinco vezes por segundo:
  - **perto** (até 80 m): malha normal;
  - **longe** (até 160 m): impostor com sombra, misturando as três vistas vizinhas;
  - **muito longe** (até 1.600 m): impostor sem sombra e com uma vista só.
- Trocar de distância só troca a malha e o material das instâncias, então é barato.

Menu: Vegetação > Distâncias.

### Menu lateral

Arquivo: `scripts/ui/control_panel.gd`. Os parâmetros ficam em
`scripts/terrain/terrain_params.gd`.

- O menu é montado a partir de `TerrainParams.schema()`: um parâmetro novo só precisa de uma
  linha lá.
- Duas abas, Terreno e Vegetação. Os grupos aceitam um nível de submenu ("Relevo/Montanha").
- Cada parâmetro diz o que fazer quando muda: regerar o mundo, refazer tudo, só mudar o
  carregamento, aplicar na hora ou ser lido a cada frame.
- Mudanças seguidas de um slider são agrupadas antes de regerar.
- Botões: Nova seed, Padrões, Salvar e Carregar. O salvo fica em
  `user://terreno_parametros.cfg` e volta ao abrir o jogo.
- Teleporte para cada bioma, com um botão na cor dele, e para a cachoeira mais próxima.
- Legenda de teclas.
- Informações:
  - FPS e tempo de GPU;
  - quantos chunks estão em cada distância;
  - bioma do chunk atual e dos vizinhos, e por onde o rio entra e sai.
- Tab esconde o menu.

Depuração:
- contorno dos chunks;
- rota dos rios;
- linhas de topografia em `shaders/terrain_toon.gdshader`, com intervalo ajustável e uma linha
  mais grossa a cada cinco.

### Mapa

- Minimapa no menu, com os biomas, as anomalias e os rios nas cores do mapa, gerado numa thread.
- Clicar amplia o mapa por cima de tudo. A roda muda a escala e outro clique fecha.
- A seta do jogador gira junto com a câmera.

### Jogador e câmera de teste

Arquivos: `scripts/test_player.gd` e `scripts/orbit_camera.gd`.

- WASD anda, Shift corre, Espaço pula.
- F liga o voo sem colisão: Espaço sobe e Ctrl desce.
- R volta ao início.
- A câmera tem três modos: terceira pessoa, primeira pessoa e vista de cima. O menu ajusta
  distância, altura, campo de visão, sensibilidade, suavização e alcance de desenho.
- Primeira pessoa: a câmera fica na altura dos olhos (0,7 m acima do centro; montado, no ponto
  da terceira pessoa, para o pescoço da montaria não tapar), o corpo olha para onde a câmera
  olha e some da câmera, mas continua fazendo sombra (`show_body`). O mouse trava sempre.
- Segurar o botão direito gira a câmera, e a roda dá zoom.
- A roda só conta ao apertar, e não conta com o mouse em cima do menu ou do mapa.

### Cavar e aterrar

Arquivos: `scripts/terrain/terrain_sculpt.gd`, `scripts/terrain/voxel_mesher.gd`,
`scripts/terrain/ore_veins.gd`, `scripts/items/digger.gd` e os shaders `terrain_sculpt` e
`sculpt_wire`.

- Com a pá ou a picareta na hotbar, o botão de ataque mirando o chão cava um pouco a cada golpe.
  O que sai é contado por volume e por material (terra, pedra e os minérios dos veios): cada
  porção completa vira um item, e um anel em volta da mira mostra, na cor do material, quanto
  falta para o próximo.
- A pá só tira terra: na pedra ela não entra e pede a picareta. A picareta tira tudo, mas rende
  menos na terra. Material duro e ferramenta fraca cavam menos por golpe. Com o inventário
  cheio, o que sobra fica guardado (até algumas porções).
- Com terra na hotbar, o mesmo botão gasta uma e aterra onde a mira está (o que foi posto fica
  terra, mesmo no fundo). Uma esfera mostra onde o golpe cai: marrom para cavar, verde para
  aterrar e vermelha quando não dá (aterrar em cima do jogador, ou a pá na pedra).
- Colunas de 8 × 8 m viram voxels (malha por surface nets, montada numa thread pelo
  `VoxelMesher`) quando editadas, e aí dá para esculpir em qualquer direção: paredes, túneis,
  saliências. O chunk abre um buraco na malha e na colisão onde há coluna esculpida (também na
  saia da divisa com o vizinho), põe os objetos na superfície nova e tira a grama dali.
- **Camadas:** o chão mexido mostra o material de cada ponto: terra até a profundidade escolhida
  abaixo do chão original, pedra mais fundo e os veios de minério no meio da pedra.
- **Veios de minério** (`OreVeins`): cada minério é um tubo comprido e torto, como função pura do
  ponto e da semente (nada é guardado além do que foi cavado), numa faixa de profundidade que
  some aos poucos nas pontas: cobre de 4 a 25 m, estanho de 10 a 35 m e ferro de 16 a 60 m.
- **Água e câmera no buraco:** a água some abaixo do chão original das colunas cavadas em volta
  do jogador (o mar não aparece no fundo de um poço), e o jogador não boia num túnel abaixo do
  nível do mar. A câmera em terceira pessoa chega perto até não ter parede entre ela e o jogador.
- As edições ficam fora dos chunks, então sobrevivem quando um chunk é descartado ou refeito, e
  vão para a seção "terreno_editado" do save (comprimidas, com os materiais postos). Um mundo
  gerado de novo começa sem nada cavado.
- Menu "Edição do terreno": malha em wireframe, resolução dos voxels (1 m a 0,25 m, reamostrando
  o que já foi editado), raio do buraco, quanto cada golpe cava e a camada de terra. O submenu
  Minérios ajusta o tamanho das curvas, a grossura e a faixa de profundidade de cada veio.

### Cenas de teste

Arquivos: `dev_teste.tscn` com `scripts/dev_teste.gd`, `dev_construcao.tscn` com
`scripts/dev_construcao.gd` e `shaders/grade_prototipo.gdshader`.

- Modo desenvolvedor: chão plano em y = 0 com grade de protótipo (linha a cada metro e mais
  marcada a cada 5 m) e colisão infinita, o jogador e a câmera do jogo, sem terreno gerado. Os
  objetos testados ficam no nó "Pedras", na frente de onde o jogador nasce; hoje é a vitrine das
  pedras.
- Teste da construção: o mesmo chão, de 200 × 200 m, com o martelo, as peças e o modo criativo,
  além de degraus de 1 e 2 m e uma rampa num canto. Uma tecla troca a câmera.
- Nada é salvo, e o Esc volta ao menu de mundos. O jogador e a câmera aceitam o terreno nulo
  (o chão é só o da física).

### Testes

Arquivo: `tests/test_sculpt.gd` confere a edição do terreno sem abrir o jogo: a pá cava a terra e
para na pedra, a picareta quebra a pedra e tira minério dos veios, a terra aterra, o chunk abre o buraco, a mira reconhece o chão e o save
devolve o mesmo relevo.

Arquivo: `tests/test_terrain.gd`. Testa:
- a distribuição dos biomas e o tamanho de cada um;
- as anomalias;
- a emenda entre chunks;
- a independência da ordem de geração;
- os rios;
- a velocidade de geração.

### Capturas de tela

A pasta `registro/` guarda os prints de cada mudança, numerados em ordem.

## Registro

### 2026-11-06

- **Commit `feb1cf2`:**
  - Terreno procedural com chunks e Perlin.
  - Cinco biomas e sinergia.
  - Primeira versão dos rios.
  - Menu lateral, jogador e câmera de teste.
  - Pasta `registro/`.
- **Commit `97d50f1`:**
  - Rios com física, bifurcações, cachoeiras e lagos de cachoeira.
  - Submenus por bioma.
  - Suavização do relevo.
  - Teleporte, legenda de teclas e mapa ampliado.
  - Parâmetros salvos em disco.
- **Commit `31c7a98`:**
  - Pesos no curso dos rios e prioridade para os mais compridos.
  - Impostores octaédricos em três distâncias.
  - Raio de carregamento três vezes maior.

### 2026-11-07

- **Commit `c330efb`:**
  - Correções nas cachoeiras, na água e nas margens.
  - Correções nos impostores.
  - Rios desligados por padrão.
  - Tamanho de cada bioma.
- **Commit `a88914e`:**
  - Anomalias: morros, vales e ilhas, com variação de tamanho, também no mapa.
  - Linhas de topografia.
  - Suavização até 400 m.
  - A seta do mapa gira com a câmera.
- **Commit `20b6067`:** a roda do mouse não mexe na câmera sobre o menu e o mapa.

### 2026-11-10

- **Commit `e8bb1a1`:** o contorno desenha só a linha e vai antes da água. Ele repintava a tela
  com a imagem de antes da água, e o mar ficava transparente.
- **Criação desta parte do documento.**

### 2026-11-29

- Terreno plano escolhido ao criar o mundo.
- Primeira pessoa na altura dos olhos, com o corpo fazendo sombra e o mouse sempre travado.

### 2026-12-16

- Cavar com a pá e aterrar com terra: colunas editadas viram voxels, com camadas de terra e
  pedra, save próprio e o menu "Edição do terreno". Teste em `tests/test_sculpt.gd`.
- Cenas de teste em chão plano em grade: Modo desenvolvedor e Teste da construção.

### 2026-12-19

- Cavar por material: a pá tira terra, a picareta tira pedra e os minérios, e um anel na mira
  mostra quanto falta para o próximo item. Veios de minério no subsolo, malha dos voxels numa
  thread, água escondida no fundo dos buracos e câmera que não entra na parede do túnel.

---

# Sessão Otimização

Esta parte registra o que a sessão Otimização já otimizou, para não repetir o trabalho. Cada item
entra aqui depois que o usuário aprova o resultado.

## Itens otimizados

### Grama: cor do chão calculada uma vez por bloco

Arquivos: `scripts/terrain/grass_field.gd`, `shaders/grass.gdshader` e o novo
`shaders/grass_ground_bake.gdshader`.

- Antes, cada vértice de cada tufo rodava a conta inteira da cor do chão
  (`terrain_ground_color`, com vários ruídos), a cada frame. Eram cerca de 247 mil tufos e 3
  milhões de vértices nas opções do usuário.
- Agora cada bloco de grama desenha essa conta uma vez numa SubViewport pequena, um pixel por
  tufo. O `grass.gdshader` só lê o pixel do próprio tufo pelo `INSTANCE_ID`.
- Os sliders de cor do chão redesenham só essas imagens, sem refazer os tufos.
- A pisada só é enviada aos blocos perto do jogador.
- Resultado: imagem igual (diferença média de 0,05 em 255) e tempo de GPU 50% menor no teste. O
  tempo de carregamento ficou igual ao de antes.

### Terreno com detalhe por distância

Arquivos: `scripts/terrain/chunk_builder.gd`, `scripts/terrain/world_gen.gd`,
`scripts/terrain/chunk_manager.gd`, `scripts/terrain/terrain_chunk.gd` e
`scripts/terrain/terrain_params.gd`.

- O chão tem 3 níveis de detalhe (`ChunkBuilder.LOD_COUNT`): completo perto, metade dos pontos
  na média distância e um quarto longe. Os níveis simples passam pelos mesmos pontos do completo,
  então o relevo é o mesmo.
- O detalhe completo cobre sempre o raio da grama, que lê a malha do chão.
- Cada chunk tem uma saia na borda, escondida embaixo do chão do vizinho, que tapa a fresta entre
  níveis diferentes.
- O chunk no nível antigo fica na tela até o novo ficar pronto. Perder detalhe tem uma folga de 1
  chunk, para não regerar o mesmo chunk ao andar em volta de um limite.
- Menu: Mundo > Carregamento > "Detalhe total do chão até" (400 m) e "Detalhe médio do chão até"
  (800 m).
- Resultado nas opções do usuário: de 3,1 milhões para 711 mil triângulos no chão, mundo todo
  carregado em 11,8 s em vez de 18,5 s, imagem igual (diferença média de 0,17 em 255).

### Objetos nascem como impostor

Arquivos: `scripts/terrain/chunk_manager.gd`, `scripts/terrain/terrain_chunk.gd` e
`scripts/terrain/prop_lods.gd`.

- Os objetos de um chunk novo aparecem como impostor e sobem para a versão certa aos poucos,
  2 chunks por frame, do mais perto para o mais longe. Perder detalhe continua imediato.
- Enquanto os atlas dos impostores são gerados, na abertura do jogo, os objetos ficam escondidos.

### Chão distante com cores lisas

Arquivos: `shaders/terrain_color.gdshaderinc`, `shaders/terrain_toon.gdshader` e
`scripts/terrain/chunk_manager.gd`.

- Longe, as manchas do gramado e a textura de terra viram as suas cores médias. As clareiras
  continuam, só sem a borda torta de pincelada.
- As médias saem dos próprios parâmetros do menu. A parte de cada mancha foi medida numa cópia do
  ruído em 200 mil pontos, e a terra usa o último mipmap da textura.
- O chão liso começa junto com o chão mais simples, em "Detalhe médio do chão até". A passagem é
  gradual, de 70% dessa distância até ela.
- A grama continua com o desenho completo.
- Resultado no teste, numa vista alta: tempo de GPU 14% menor (309 → 265 ms no llvmpipe).

### Passada de distâncias sem picos

Arquivos: `scripts/terrain/chunk_manager.gd`, `scripts/terrain/terrain_chunk.gd` e
`scripts/terrain/grass_field.gd`.

- Cada chunk guarda o meio na altura do chão quando carrega, e a passada não precisa mais
  calcular a altura a cada vez.
- As folhas caindo recebem só os chunks perto do jogador, não o mundo inteiro.
- A grama recebe os blocos prontos a cada frame, assim que a thread termina, em vez de todos
  juntos a cada 0,2 s.
- As distâncias, as folhas e a grama rodam em frames seguidos, e não mais no mesmo frame.
- Resultado com 1793 chunks: a passada caiu de cerca de 7,6 ms num frame só para no máximo
  cerca de 2 ms por frame. O p99 do frame andando caiu de 10 para 8 ms.

### Borda de chunk sem pico

Arquivo: `scripts/terrain/chunk_manager.gd`.

- Ao cruzar a borda de um chunk, a lista do que carregar lê do menu as distâncias do detalhe do
  chão uma vez só, não mais uma vez para cada chunk do raio.
- O ChunkManager guarda quais chunks têm colisão (até 3x3 em volta do jogador) e liga ou desliga
  só esses, sem passar por todos os chunks carregados.
- Resultado com 1793 chunks, andando: a lista caiu de 15,6 para 5 ms, e o pior frame, de 23
  para 9,6 ms.

### Primeira torre sem pico

Arquivo: `scripts/structures/structure_manager.gd`.

- A física monta a busca da colisão por malha da torre (cerca de 19 mil triângulos) na primeira
  vez que a forma entra num corpo da cena. Antes isso caía no frame em que a primeira torre
  aparecia.
- Agora um corpo de passagem com a forma entra e sai da cena logo que a torre é montada, no começo
  do mundo, enquanto os chunks ainda carregam.
- Resultado: a primeira torre entra em 0,02 ms em vez de 23 ms.

### Grama rala ao longe

Arquivos: `scripts/terrain/grass_field.gd` e `shaders/grass.gdshader`.

- Até 25 m da câmera todos os tufos aparecem; dali até 90 m a quantidade cai para 30%
  (`THIN_START`, `THIN_END` e `THIN_KEEP`). Os que ficam alargam até 1,5 vez.
- Cada bloco limita os tufos com o `visible_instance_count` do MultiMesh. Os tufos ficam em ordem
  sorteada pela seed, para o corte ralear por igual, e o shader encolhe cada um antes do corte.
- A conta de `_keep` existe no script e no shader: se mudar num, mude no outro.
- Resultado no teste, com raio de 115 m: 33% menos tufos desenhados e grama de 23% a 28% mais
  barata no llvmpipe, com a imagem quase igual.

### Árvores e cacto com níveis de detalhe

Arquivos: `scripts/terrain/prop_mesh_lods.gd` (novo) e `scripts/terrain/chunk_manager.gd`.

- A copa das árvores e do pinheiro fica com metade dos cartões de folha a partir de uns 60 m e um
  quarto a partir de uns 130 m (`LEAF_LODS`). Os que ficam são maiores, para a copa continuar
  cheia.
- O cacto usa a simplificação da Godot (`ImporterMesh.generate_lods`).
- A Godot troca o nível sozinha (mesh LOD), também na sombra, pelo ponto do chunk mais perto da
  câmera. As distâncias valem para 1920 de largura e crescem com a resolução.
- Os níveis entram depois que os impostores são gerados, e levam 0,2 s para montar.
- Com mesh LOD, o contador de primitivas da Godot conta uma instância só do MultiMesh: para medir,
  usar o tempo da placa de vídeo.
- Resultado no teste, no llvmpipe e com 1360 de largura: frame 44% mais leve na floresta vista do
  alto e de 14% a 16% no deserto.

## Registro

### 2026-11-10

- Grama otimizada (aprovada pelo usuário).

### 2026-11-11

- Terreno com detalhe por distância e objetos nascendo como impostor (aprovados pelo usuário).

### 2026-11-12

- Chão distante com cores lisas (aprovado pelo usuário).
- Passada de distâncias sem picos (aprovada pelo usuário).

### 2026-11-17

- Borda de chunk sem pico (aprovada pelo usuário).
- Primeira torre sem pico (aprovada pelo usuário).

### 2026-11-23

- Grama rala ao longe (aprovada pelo usuário).

### 2026-11-25

- Árvores e cacto com níveis de detalhe (aprovados pelo usuário).

---

# Sessão Animador

Esta parte descreve o que a sessão Animador fez: esqueletos e animações dos objetos do jogo no
Blender, sempre seguindo a anatomia e o comportamento do bicho de verdade. Ela é atualizada só
quando o usuário pede um commit.

## Recursos atuais

### Quero-quero: esqueleto e sete animações

Arquivos: `fontes/quero_quero_anime/` (scripts `quero_quero_asa.py`, `quero_quero_rig.py`,
`quero_quero_poses.py`, `quero_quero_anim.py`, `quero_quero_clips.py` e `quero_quero_animar.py`)
e `models/quero_quero_anime.glb`. A descrição completa está no `LEIAME.md` da pasta.

- **Referência:** vídeos de quero-quero de verdade, andando e decolando, analisados quadro a
  quadro em `referencias/animacao_quero_quero.md`.
- **Animações:** `parado` (respira e vira a cabeça em sacadas), `andando`, `decolando`, `subindo`,
  `voando` (2,5 batidas por segundo), `planando` e `pousando`. Todas a 30 qps e sem deslocamento:
  o jogo move o nó. No voo, o corpo fica 0,35 m acima da origem.
- **Emendas:** `decolando` termina exatamente no começo de `subindo`, e `pousando` começa no
  começo de `voando` e termina no de `parado`. Os laços fecham sem salto.
- **Subindo:** pose de pássaro ganhando altitude. O corpo fica inclinado para cima, a cauda
  pendurada e o pescoço reto. As patas ficam encolhidas sob a barriga, e as batidas são fortes como
  no fim da decolagem.
- **Asa:** feita como no rig de asa do Auto-Rig Pro.
  - É um braço com 34 penas soltas em três camadas: rêmiges, grandes coberteiras e pequenas
    coberteiras.
  - Cada pena tem um osso e é rígida.
  - A asa fecha com a dobra em Z de um pássaro de verdade.
- **Corpo:** sem bola de ombro, para a asa entrar lisa no corpo. O peito acompanha um pouco a
  asa.
- **Pescoço:** pesado ao longo do comprimento, com transições largas, para dobrar sem vincar. No
  voo fica erguido, para o peito não afundar e a nuca não estufar.
- **Pernas:** IK nos pés, dedos que fecham no passo e se abrem antes de pisar.
  - No voo, a coxa e o joelho ficam dentro do corpo, e só o tarso aparece, reto para trás e rente
    à cauda.
  - O alvo do pé e o polo do joelho seguem a inclinação do corpo.
- **Asa no voo:** não se move como uma tábua.
  - A batida é uma curva contínua, sem parar seco nas viradas.
  - A mão segue o braço com atraso.
  - As pontas das penas cedem ao ar: para cima na descida e para baixo na subida, as de fora
    mais que as de dentro.
  - O corpo, a cauda e a crista respondem à batida com atraso.
- **Fluidez:** as chaves passam por uma curva cúbica que não para em cada uma. As emendas
  continuam exatas, e as misturas do jogo foram conferidas sem membros cruzando o corpo.
- **Esqueleto:** 95 ossos.

### Lobo-guará: esqueleto e quatro animações

Arquivos: `fontes/lobo_guara_anime/` (scripts `lobo_guara_rig.py`, `lobo_guara_anim.py`,
`lobo_guara_clips.py`, `lobo_guara_animar.py` e `lobo_guara_export.py`) e
`models/lobo_guara_anime.glb`. A descrição completa está no `LEIAME.md` da pasta. O modelo
(`lobo_guara_anime.py`) é da sessão Design e ainda não tinha sido exportado.

- **Referências:** o vídeo do canal Animal TV (youtube `9chRMO_JcXU`) e, para o galope, um ciclo de
  corrida de cachorro (youtube `xNdxbfbl4RA`), analisados em `referencias/animacao_lobo_guara.md`.
- **Animações:** `parado`, `andando` (andadura, com as patas do mesmo lado juntas), `correndo`
  (galope, com a coluna esticando e juntando) e `pulando` (bote, que começa e termina no
  `parado`). Todas a 30 qps e sem deslocamento.
- **Esqueleto:** 30 ossos.
  - Coluna em quatro ossos ao longo do dorso, para as costas dobrarem sem pico nem vale.
  - Pernas de canídeo com IK, com o cotovelo dobrando para trás e o joelho para a frente.
  - O alvo de cada perna nunca passa de 97% do comprimento, para a junta não virar.
- **12 princípios:** todas as animações foram revisadas por eles: antecipação, peso e impacto,
  continuidade, ação secundária, arcos e silhuetas pela câmera do jogo.

### Jogador: corpo animado

Arquivos: `fontes/jogador/` (`jogador_mixamo.py` e `LEIAME.md`), `models/jogador.glb`,
`scripts/player/player_body.gd` e `shaders/jogador.gdshader`. Teste em
`tests/test_player_body.gd`.

- **Modelo:** rapaz de túnica clara, faixa marrom, calça larga e botas, com 1,70 m. A malha veio
  do Tripo; o esqueleto (65 ossos) e as animações, do Mixamo. `jogador_mixamo.py` monta tudo no
  Blender e exporta o glb, com as texturas em WebP.
- **Animações:** parado, andar, correr, pular, no ar e aterrissar, com versões parado e em
  movimento para o pulo, e o golpe. O ritmo de andar e correr acompanha a velocidade. Nos pulos a
  subida do quadril foi tirada: quem sobe é a cápsula da física.
- **No jogo:** o `PlayerBody` substitui a cápsula laranja dentro do jogador e só lê o estado dele
  (velocidade, chão, voo, montaria) para escolher a animação. O golpe (`strike`, pelos sinais do
  Harvester e do Builder) toca só da coluna para cima, acelerado para caber no intervalo entre
  golpes. Em primeira pessoa o corpo vira só sombra. O material vira o toon do jogo com a
  textura do Tripo.

## Registro

### 2026-11-11

- Esqueleto e seis animações do quero-quero, com a asa refeita em penas soltas e a malha do
  modelo ajustada (sem bola de ombro, asa em três camadas de penas).

### 2026-11-12

- Pata do voo sem o "V": o joelho fica dentro do corpo.
- Peito e pescoço do voo sem afundar nem estufar.
- Nova animação `subindo`, na pose de referência de um pássaro subindo. A decolagem agora termina
  nela.
- Primeiro quadro de cada animação corrigido: as animações já gravadas não mexem mais nele. O fim
  da decolagem cai no último quadro.

### 2026-11-13

- Animações retrabalhadas para ficar mais fluidas: asa com atraso da mão e penas que cedem ao ar
  no voo, na subida, no planeio e no pouso, e curvas contínuas entre as chaves.
- LEIAME com a seção "Como a asa se move" e a dica de trocar entre `voando` e `subindo` no mesmo
  ponto da batida.

### 2026-11-17

- Lobo-guará com esqueleto e as animações parado, andando, correndo e pulando, exportado para
  `models/lobo_guara_anime.glb`.
- Revisão pelos 12 princípios da animação no lobo-guará e no quero-quero. O quero-quero agacha
  mais fundo e segura antes de decolar, e afunda e assenta ao pousar.

### 2026-11-30

- Corpo animado do jogador no lugar da cápsula: modelo do Tripo com esqueleto e animações do
  Mixamo (parado, andar, correr, pulos e golpe por cima das pernas). Os arquivos de origem
  pesados (`fontes/jogador/jogador.blend` e `origem/`) ficaram fora do git.

# Sessão Mob Passivo

Animais pacíficos e as mecânicas deles. Os modelos vêm da sessão Design e as animações, da
sessão Animador; esta sessão põe os dois no jogo.

## Recursos atuais

### Quero-quero montável

Arquivos: `scripts/mobs/quero_quero.gd` e `shaders/quero_quero.gdshader`. Um só, criado por
`scripts/terrain_demo.gd` em terra firme a 12 m do início do jogador.

- **Tamanho:** o modelo (`models/quero_quero_anime.glb`) entra 6 vezes maior, com uns 6 m de
  altura, para o jogador caber nas costas. O tamanho muda na hora pelo menu.
- **Sem física:** o chão vem de `ChunkManager.height_at`. Ele não entra no mar nem passa para um
  chunk que ainda não carregou.
- **Solto:**
  - passeia num raio de 20 m em volta de casa, alternando `parado` e `andando`;
  - para quando o jogador chega a 12 m, para dar tempo de montar;
  - solto no ar, desce e pousa, e se estiver em cima do mar volta voando para casa.
- **Montar (E, a até 7 m):**
  - o jogador perde a colisão e as teclas próprias (`TestPlayer.ride`);
  - ele senta acima do osso `corpo` e inclina junto com o pássaro;
  - E de novo desce, também no ar;
  - se o menu teleportar o jogador, o pássaro vai junto.
- **No chão:** WASD anda na direção da câmera a 3,6 m/s, Shift corre a 8 m/s e Espaço decola.
  A velocidade da animação de andar acompanha a do movimento, para o pé não escorregar.
- **No ar, batendo as asas:**
  - WASD voa a 14 m/s e Shift a 45 m/s, e nada passa de 60 m/s;
  - a velocidade cresce e cai aos poucos, e a subida e a descida também;
  - Espaço sobe e Ctrl desce;
  - sem tecla ele freia até ficar parado no ar.
- **Modo planar (Q), com sustentação simulada:**
  - o bico define o ângulo da trajetória, e a gravidade troca altura por velocidade ao longo
    dela, com arrasto que cresce com o quadrado da velocidade;
  - sem tecla o bico fica 5° para baixo e ele plana a uns 23 m/s;
  - Espaço empina (até 25°): sobe perdendo velocidade; Ctrl mergulha (até -35°): desce ganhando;
  - abaixo de 7 m/s ele perde a sustentação e o bico cai sozinho até ganhar velocidade;
  - ao entrar e sair do planeio ele mantém a velocidade e o ângulo que tinha;
  - rente ao mar ele não mergulha mais;
  - o modo desliga ao pousar e ao descer do pássaro.
- **Curvas:**
  - são arcos: o giro tem limite por segundo e ele voa para onde o bico aponta;
  - virando sem subir, ele plana na curva (cerca de 50°/s);
  - virando e subindo, a curva fica mais fechada (cerca de 100°/s) e a velocidade cai pela
    metade.
- **Pouso:** perto do chão e descendo, ele pousa sozinho e freia em menos de um segundo.
- **Animações:**
  - `parado` e `andando` no chão; `decolando` e `pousando` nas passagens;
  - `voando` para a frente;
  - `subindo` ao subir, parado no ar e descendo sem sair do lugar, só devagar (até 10 m/s);
    rápido ele sobe e freia com o `voando`;
  - `planando` no modo planar e nas curvas sem subir;
  - as de laço são ligadas por código;
  - as transições seguem o LEIAME: 0 saindo de `decolando` (que emenda direto em `subindo`) e
    de `pousando`, e 0,3 s entre as animações do voo.
- **Inclinação no voo:** só o modelo gira, em volta da altura do corpo.
  - Empina até 35° na subida e abaixa na descida (fora do `subindo`, que já empina).
  - Deita até 35° para dentro da curva.
  - Volta reto no chão, ao decolar e ao pousar.
- **Visual:** shader toon com a rampa de cada cor do Blender, AO da cor por vértice e a sombra
  das nuvens. Tem contorno, como personagem.
- **Teclas na tela:** um aviso no pé da tela mostra as teclas de cada momento; a legenda do menu
  ganhou E e Q, e as informações mostram "montado". No ar o aviso mostra a velocidade em km/h e a
  vertical, e sem sustentação ele avisa em laranja.
- **Menu:** aba Quero-quero, com 39 parâmetros em sete seções (tamanho e montaria, solto, no chão,
  voo batendo as asas, curvas, planeio e inclinação do corpo). Ficam em
  `scripts/terrain/terrain_params.gd` com chaves `qq_*`, são lidos a cada frame e entram em
  Padrões, Salvar e Carregar. Ângulos e giros em graus. No script ficam só os valores que vêm do
  modelo e das animações.

## Registro

### 2026-11-12

- Quero-quero montável com as sete animações: passeio solto, montar e descer, andar, decolar,
  voar, subir, pairar, planar (Q), curvas em arco, inclinação do corpo e do jogador, e pouso.
- A decolagem passa direto para `subindo`, sem o salto de antes pelo `voando`.

### 2026-11-13

- Voo com aceleração gradual e velocidade máxima (60 m/s), e planeio com sustentação: empinar,
  mergulhar e perder a sustentação.
- Subindo rápido ele usa o `voando`; o `subindo` fica para quando está devagar.
- Aba Quero-quero no menu com todos os parâmetros do pássaro.

---

# Sessão UI

Interface do jogo: menus, telas e painéis. Esta sessão não cria mecânica nova sem perguntar.

## Recursos atuais

### Menu de pausa (Esc)

Arquivos: `scripts/ui/pause_menu.gd` e `scripts/ui/game_settings.gd`. Criado por
`scripts/terrain_demo.gd`.

- Esc abre o menu e pausa o jogo. Esc volta uma tela e, na tela principal, fecha o menu.
- **Tela principal:**
  - Continuar;
  - Configurações;
  - Salvar o jogo: grava a seed e os parâmetros (o mesmo Salvar do painel) e avisa
    "✓ Jogo salvo";
  - Modo desenvolvedor: interruptor que mostra o painel lateral com os parâmetros;
  - Modo criativo: interruptor que liga `Crafting.creative` da Logística (fabricar não pede
    nem gasta materiais). Fica gravado em `GameSettings.creative`;
  - Sair do jogo: pede confirmação, com Salvar e sair, Sair sem salvar e Cancelar.
- **Configurações**, em três abas:
  - Gráficos: distância de visão (em metros), distância da grama, névoa e V-Sync;
  - Câmera e mouse: terceira ou primeira pessoa, sensibilidade do mouse e travar o mouse (em
    primeira pessoa ele trava sempre);
  - Atalhos: clicar na ação e apertar a tecla ou o botão do mouse novo (Esc cancela). Se o
    atalho já era de outra ação, as duas trocam e um aviso diz qual. Tem "Restaurar atalhos
    padrão". Fixos e mostrados na lista: Esc (menu), 1 a 9 e a roda (hotbar) e o botão direito
    (câmera).
- **Travar o mouse:** o cursor some e o mouse gira a câmera sem segurar o botão direito. Com o
  painel do desenvolvedor aberto o mouse fica livre para clicar nele.
- **Gravação:** tudo vai para `user://configuracoes.cfg` a cada mudança, separado dos parâmetros
  do terreno. Distância de visão, grama, névoa, câmera e sensibilidade gravadas ali valem por
  cima do arquivo de parâmetros.
- **Visual:** painel escuro centralizado sobre a tela escurecida, botões arredondados, aba e
  valor marcados em laranja e uma dica curta embaixo de cada opção.

### Teclas configuráveis

- As teclas fixas do jogador (`scripts/test_player.gd`) e do quero-quero
  (`scripts/mobs/quero_quero.gd`) viraram ações do InputMap, registradas por `GameSettings`. O
  comportamento é o mesmo.
- Um atalho pode ser tecla ou botão do mouse. Por isso as ações são lidas em
  `_unhandled_input`, não em `_unhandled_key_input`.
- `GameSettings` também registra as ações de outras partes do jogo:
  - "Golpear" (`attack`, botão esquerdo), lida pela coleta da Logística;
  - "Abrir o inventário" (`inventory`, Tab);
  - "Abrir o mapa" (`map`, M);
  - "Montar no quero-quero / usar estação de trabalho" (`mount`, E);
  - "Usar item da hotbar" (`use_item`, G), ainda sem efeito: a Logística lê quando um item
    tiver uso;
  - "Zoom da câmera" (`zoom_modifier`, Alt): o zoom é a roda com essa tecla segura, porque a
    roda sozinha é da hotbar. Não é Ctrl porque Ctrl desce no voo.
- Os atalhos gravados levam uma versão: quando os padrões mudam de um jeito que bate com o que
  estava gravado, os atalhos voltam ao padrão uma vez.
- Os avisos do quero-quero e a ajuda das teclas no canto da tela escrevem a tecla que o jogador
  escolheu.

### Painel do desenvolvedor

- O painel lateral (`scripts/ui/control_panel.gd`) só aparece com o modo desenvolvedor ligado.
  Vem desligado e fica gravado. Ligado, F1 esconde e mostra.
- Aba Estruturas, para a sessão Estruturas: toda entrada do schema com grupo começando com
  "Estruturas/" (`ControlPanel.STRUCTURES_GROUP`) vai para ela, e o resto do caminho vira seção.
  Sem nenhuma entrada, a aba mostra "Nenhuma estrutura configurável ainda" com uma explicação.
- Aba Criar (`scripts/ui/resource_spawner.gd`): um botão por tipo de objeto do mundo, por grupo.
  Escolhido o tipo, um fantasma segue a mira (verde pode, vermelho não); o clique cria o objeto
  (`ChunkManager.spawn_prop`, quebrável mas não salvo), a roda gira, e o botão direito, Esc ou
  o mesmo botão saem. As abas ficam em duas linhas.
- Com o painel aberto, a hotbar centraliza no resto da tela e a ajuda das teclas sobe acima
  dela.

### Ajuda das teclas

- A ajuda das teclas, no canto de baixo à direita, tem o título "Teclas" e um botão Ocultar. A
  tecla H (ação "keys_help", configurável) ou o botão trocam a ajuda por um botão pequeno que a
  mostra de novo. A escolha fica gravada nas configurações.

### Menu de mundos: nome, testes e protótipos

Arquivo: `scripts/ui/world_menu.gd`.

- O jogo passa a se chamar **Fledge** no título do menu e no `project.godot` (que agora pede a
  Godot 4.8).
- No pé da lista ficam os testes fora dos mundos: Modo desenvolvedor, Teste da construção e
  Protótipos. Passar o mouse num botão troca a linha de baixo pela explicação dele.
- Protótipos abre uma página com as cenas soltas de visual (as quatro opções de nuvem e a torre procedural),
  cada uma com um painel de parâmetros. Nada é salvo, e o Esc lá dentro volta para a página.

### Mapa (M) e minimapa

Arquivo: `scripts/ui/map_screen.gd`. As imagens vêm do ChunkManager, o mesmo do painel.

- Minimapa redondo no canto de cima à direita, que gira com a câmera, com o "N". Os avisos de
  item ficam embaixo dele.
- M abre o mapa em tela cheia, com o norte para cima, a seta do jogador, zoom na roda e a
  legenda dos biomas. M, Esc ou clicar fecham; a hotbar e a mira somem enquanto ele está aberto.
- Os dois marcam o quero-quero (círculo claro; fora do minimapa, preso na borda apontando para
  ele) e cada peça construída (quadradinho cor de madeira, `Builder.placed_positions`).

### Mira e câmera em terceira pessoa

- `scripts/ui/crosshair.gd`: mira no centro da tela, um ponto e quatro traços brancos com
  contorno escuro. Some na vista de cima e com o inventário aberto. Por enquanto só visual: o
  golpe continua acertando o objeto mais perto do jogador.
- Em terceira pessoa, a câmera e o ponto para onde ela olha vão juntos para a esquerda
  (`scripts/orbit_camera.gd`), e o jogador fica à direita da mira. O deslocamento é
  `camera_shoulder` × a distância da câmera (0,12, cerca de 2 m no padrão), então vale com
  qualquer zoom. Fica no painel do desenvolvedor, em Câmera.

### Inventário (Tab)

Arquivo: `scripts/ui/inventory_screen.gd`. Só desenha o `Inventory` da Logística
(`scripts/items/inventory.gd`).

- Abre e fecha com Tab; Esc e clicar fora do painel também fecham. O jogo continua, o mouse
  fica livre (mesmo com "Travar o mouse") e os cliques não chegam ao jogo.
- Mochila de 24 espaços (8 colunas) com ícone e quantidade, e embaixo a linha dos 9 espaços da
  hotbar, da mesma largura, com o número de cada um e o escolhido marcado.
- Passando o mouse num espaço ou numa receita: nome, quantidade e descrição, numa caixa de altura
  fixa. Nos materiais, a pilha máxima e o total no inventário; nas ferramentas, os golpes com
  ela na hotbar contra os golpes na mão em cada objeto que ela quebra (mesma conta do
  `Harvester`: cada golpe tira o "power" dos "hits").
- Arrastar e soltar chama `inventory.move`, também entre mochila e hotbar. O espaço de origem
  fica apagado e o de destino ganha contorno laranja.
- Avisos no canto de cima à direita: "+3 Madeira" quando entra item e "Inventário cheio · sobrou
  N Pedra" em vermelho. Avisos iguais ainda na tela somam. Ficam numa camada abaixo da tela,
  então com o inventário aberto os painéis ficam por cima deles.

### Fabricar

Arquivo: `scripts/ui/crafting_panel.gd`, à direita do inventário, na mesma tela do Tab. Só
desenha as receitas de `Crafting` (`scripts/items/crafting.gd`, da Logística) e chama
`Crafting.craft`.

- Receitas por grupo (os da Logística: Materiais, Ferramentas, Fogo e um por estação), cada uma
  com o ícone e o nome do resultado e os ingredientes com ícone e "tem/precisa", em vermelho o
  que falta. As ferramentas que não se gastam ("tools", como o pilão) ficam numa linha embaixo.
- As receitas de estação aparecem quando o jogador usa a estação mirando nela
  (`scripts/ui/station_prompt.gd`: "E  usar bancada geral", com o nome da estação). A tela fecha
  ao se afastar.
- Botão Fabricar em laranja quando dá para fazer. Quando não dá, a receita fica apagada e o
  botão desativado mostra o motivo ("Falta material" ou "Inventário cheio").
- O aviso "+1 Machado de pedra" vem do inventário, como na coleta.
- No modo criativo, o painel avisa "Modo criativo: fabricar não gasta materiais" e os
  ingredientes ficam apagados.

### Hotbar

Arquivo: `scripts/ui/hotbar.gd`.

- 9 espaços no pé da tela, o escolhido com contorno laranja. Ao trocar, o nome do item aparece
  em cima por um instante.
- Teclas 1 a 9 escolhem direto e a roda passa de um em um (`inventory.select`).
- Some enquanto o inventário está aberto, que já mostra a linha da hotbar.
- O aviso de teclas do quero-quero subiu para ficar acima dela.

### Ícones e estilo das telas

- Os ícones vêm da folha `fontes/icones/Ícones de Mineração e Recursos.png`,
  recortada por `fontes/icones/recortar_folha.gd` em `textures/itens/<id>.png` (128×128, fundo
  transparente). Cada desenho é copiado só com os próprios pixels, porque as caixas das
  ferramentas se sobrepõem. O LEIAME de lá explica como pôr um item novo. Os
  itens novos têm ícone avulso em pixel art (`fontes/icones/avulsos/`): fibra, lasca, argila,
  areia, minérios de cobre e estanho, corda, engrenagem, fogueira, carvão, serra de pedra, pilão,
  mistura de bronze, barras de cobre, bronze e aço, tijolo e vidro. Faltam as ferramentas de
  cobre.
- O baú tem ícone próprio (`chest`), usado no menu de construção no lugar da miniatura 3D
  (`BuildThumbnails.ICONS`) e no título da tela do baú.
- `scripts/ui/item_icons.gd` desenha o ícone e a quantidade no inventário, na hotbar, no craft e
  nos avisos. Item sem imagem mostra a inicial do nome num círculo.
- `scripts/ui/ui_style.gd` guarda as cores e o tema do menu de pausa, usados também no
  inventário e no craft (com o estilo do botão desativado).

## Registro

### 2026-11-13

- Menu de pausa no Esc com configurações de gráficos, câmera e mouse, atalhos, salvar, modo
  desenvolvedor e sair.
- Teclas do jogador e do quero-quero passam a ser configuráveis.
- Atalhos aceitam botão do mouse; Golpear e Abrir o inventário entram no menu de atalhos; o
  painel do desenvolvedor passa para F1.
- Tela do inventário com arrastar e soltar e avisos de item, hotbar de 9 espaços (1 a 9 e
  roda), ícones provisórios, Usar item (G) no menu de atalhos e zoom da câmera em Alt + roda.
- Painel Fabricar ao lado do inventário, modo criativo no menu de pausa, golpes das ferramentas
  na caixa de detalhes e ícones de todos os itens recortados da folha de ícones.
- Mira no centro da tela, câmera em terceira pessoa deslocada para a esquerda e aba Estruturas
  no painel do desenvolvedor.

### 2026-11-29

- Mapa na tecla M e minimapa no canto, com o quero-quero e as construções marcados.
- Aba Criar no painel do desenvolvedor; hotbar e ajuda das teclas desviam do painel aberto.
- Menu de mundos com o tipo de terreno (normal ou plano) no novo mundo e no cartão.
- Craft com a linha de ferramentas que não se gastam, estação aberta pela mira e ícones dos
  itens novos. Caixa de detalhes do inventário com altura fixa e texto cortado em "…".

### 2026-11-30

- Ícones em pixel art de carvão, serra de pedra, pilão, mistura de bronze, barras de cobre,
  bronze e aço, tijolo e vidro; corda, engrenagem, fibra e fogueira redesenhados à mão (saiu o
  `desenhar_avulsos.gd`). Ícone do baú no menu de construção e na tela do baú.

### 2026-12-16

- Ajuda das teclas com botão Ocultar e tecla H, gravada nas configurações.
- O jogo passa a se chamar Fledge. Menu de mundos com os testes e a página Protótipos.
