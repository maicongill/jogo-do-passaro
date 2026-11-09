# Guia: grama estilizada com cara de pintura

**Fonte:** "Creating Painterly Grass in Blender - EASY Step by Step Tutorial", de SouthernShotty,
15:57. https://www.youtube.com/watch?v=mkPvj6ytPa0
**Analisado por:** sessão Tradutor, em 2026-11-09, com legendas automáticas em inglês e quadros
do vídeo.
**Engine do vídeo:** Blender 5 (Geometry Nodes "Scatter on Surface" e Eevee). **Destino:**
Godot 4.7, Forward+, neste projeto.

> **Fluxo do projeto:** só os **cartões de grama** (os desenhos das folhas) são feitos no
> Blender e exportados em glTF. O espalhamento, a cor, o vento e o recorte em pincelada são
> feitos na Godot, porque a grama precisa acompanhar o terreno procedural, que é gerado em
> chunks e não existe no Blender. Onde a solução é uma decisão minha, e não algo mostrado no
> vídeo, isso está marcado como **(adaptação)**.

---

## 1. A ideia em uma frase

Cada tufo de grama é um **cartão recortado no formato de pinceladas**. O truque principal é que
**a folha pega a cor do chão exatamente no ponto onde nasce**: chão e grama leem a mesma textura
pintada na mesma posição. Assim a grama "sai" do chão sem emenda, e o conjunto parece uma
pintura, não um monte de folhas. Por cima vêm um **vento por ruído**, que gira cada tufo pela
base, e uma **sombra de nuvem** que desliza devagar.

## 2. Como isso se encaixa no projeto hoje

- **Não existe grama ainda.** O terreno é colorido por `shaders/terrain_toon.gdshader`: cor do
  bioma por vértice (`COLOR`), manchas de tom por ruído na posição do mundo (`large`), e areia,
  rocha e neve recortadas por regra de altura e inclinação, com borda dura.
- **Os props** (árvores, pinheiros, cactos e rochas) são espalhados em
  `scripts/terrain/chunk_builder.gd`, função `_place_props()`. Ela usa uma grade fixa com sorteio
  por célula, o peso dos biomas, e gera buffers de `MultiMesh` (transform + cor) por chunk. A
  grama pode seguir o mesmo padrão, mas com outra densidade e outro raio.
- **A cor do chão não vem de uma textura com UV**, como no vídeo, e sim de regras no shader. Por
  isso a técnica de "herdar a cor" muda na Godot (seção 4.C).
- **A luz** é toon de 2 tons (`shade_tint`, `shade_threshold`), com sombra projetada. O vídeo
  ignora a luz; aqui a grama precisa usar a mesma luz do chão, senão aparece a emenda.
- **Referências de visual:** `referencias/grama_2.jpg` e `referencias/grama_3.jpg`.

---

## 3. O passo a passo do vídeo

### Texturas (0:30)
- O autor usa duas texturas: **Grass Card Textures** (os desenhos brancos das folhas, com alpha)
  e **Grass_Texture** (uma pintura de grama verde, usada como cor). Ele oferece as duas de graça
  no Patreon, mas é preciso uma conta gratuita para baixar.

### Passo 1: recortar os cartões (0:40 a 3:00)
- Importar a textura dos cartões como plano (**Shift A > Image > Mesh Plane**), na vista de
  cima.
- Em Edit Mode, usar a **Knife (K)** para contornar cada desenho de folha e apertar **Enter** ao
  fechar. Cada contorno tem que virar **uma face só**.
- Selecionar as faces dos contornos, **Ctrl I** para inverter a seleção e apagar o resto.
- **P > By Loose Parts** para separar cada tufo num objeto.
- Mover cada tufo para que **a base fique no cursor 3D**, e usar **Set Origin > Origin to 3D
  Cursor**. Assim todos giram a partir da base.
- Girar **90° em X**, para ficarem de pé, e aplicar a rotação (**Ctrl A > Rotation**).
- **M** para mover todos para uma coleção nova `Grass_Cards`, e esconder essa coleção.
- O recorte pelo contorno é o que deixa a grama com cara de pincelada: não é um retângulo com
  alpha, é a forma do traço.

### Passo 2: espalhar no chão (4:20 a 6:00)
- Num plano (`Grass_Plane`), adicionar o modifier **Scatter on Surface**. Os valores lidos na
  tela:

| Opção | Valor |
|---|---|
| Distribution Method | **Poisson Disk** |
| Density | **150** por m² |
| Minimum Distance | **0.08 m** (evita sobreposição) |
| Instance Type | **Collection** = `Grass_Cards`, com **Pick Instance** ligado |
| Align Rotation | ligado, eixo **Z** (segue a normal do chão) |
| Randomize Rotation | **45°** em X, Y e Z |
| Scale Axes | **Uniform**, Scale **0.5** de variação |
| Viewport Visibility | **1.0** |

- Dá para pintar onde a grama aparece com um Vertex Group (Distribution Mask).
- A grama é dinâmica: deformando o plano (morrinhos com proportional editing), ela acompanha.

### Passo 3: vento (6:05 a 9:45)
- O Scatter on Surface é um grupo de Geometry Nodes pronto. É preciso desempacotá-lo para
  editar.
- Montagem:
  - `Scene Time.Frame ÷ velocidade` → `Combine XYZ` (só no **X**);
  - somado à `Position` (Vector Math Add) → entrada `Vector` de uma **Noise Texture** (Scale
    **5.0**, Detail **2.0**, Roughness **0.5**, Lacunarity **2.0**, Distortion **0**);
  - a `Color` do ruído menos **0.5** (centraliza o ruído em zero) → `Rotation` de um
    **Rotate Instances** em **Local Space**, logo depois do `Instance on Points`.
- Velocidade: dividir o frame por **125** dá um vento lento e natural. Dividir por pouco deixa
  o movimento rápido demais.
- O autor expõe `Animation Speed` e um `Animation Toggle` (com um nó `Switch`) no painel do
  modifier.

### Passo 4: guardar dados para o material (9:50 a 11:10)
- Dois **Store Named Attribute** nos pontos, antes do `Instance on Points`:
  - `is_grass` (Float): 0 no chão e **1** nas folhas, para o material saber quem é quem;
  - um vetor com a informação do chão no ponto (a fala diz "hill normal", e no quadro aparece a
    lista com `UVMap`). Na prática, o que o material usa depois é a **UV do chão na raiz** de
    cada tufo.
- Um **Set Material** nas instâncias, com o material exposto no painel.

### Passo 5: material, a grama herda a cor do chão (11:10 a 14:00)
- Apagar o Principled BSDF. O autor diz que, para o estilo, **não liga para a luz**: a cor da
  textura vai direto para a saída.
- Três nós **Attribute**:
  - `is_grass` (tipo **Instancer**), que vira uma máscara preta e branca;
  - `UVMap` (tipo **Geometry**), a UV do próprio chão;
  - `UVMap` (tipo **Instancer**), a UV do chão **no ponto onde o tufo nasceu**.
- Um **Mix (Vector)** com Factor = `is_grass`, A = UV da geometria, B = UV do instancer. Assim o
  chão usa a própria UV e cada folha usa a UV da sua raiz.
- Esse vetor passa por um **Mapping** (Point) e vai para a **Grass_Texture**.
- Mapping com escala **X 0.16, Y 0.48**: estica a textura, dando "uma queda mais natural nas
  sombras".
- **Sombra de nuvem animada:** no Location X do Mapping, a expressão `#frame / -15000`. A
  textura desliza devagar, como sombra de nuvem passando.

### Passo 6: recorte em pincelada só nas folhas (14:00 a 15:30)
- O Alpha da **Grass Card Textures** entra numa conta que vale só nas folhas:
  - `alpha × is_grass` (Multiply);
  - `1 − is_grass` (Subtract);
  - a soma dos dois (Add, com **Clamp**).
  - Resultado: o chão fica sempre opaco, e as folhas usam o alpha do desenho.
- Esse valor é o Factor de um **Mix Shader** entre **Transparent BSDF** e a cor.
- Como o recorte deixa a grama mais rala, o autor **diminui o Minimum Distance** para
  compensar.
- Para um visual ainda mais pintado, ele cita um filtro Kuwahara no shader, mas isso é de outro
  vídeo dele.

---

## 4. Tradução para a Godot

### O que muda e por quê

| Vídeo (Blender) | Projeto (Godot) | Motivo |
|---|---|---|
| Cartões recortados com a Knife | **Igual**, feitos no Blender e exportados em glb | É modelagem pura |
| Scatter on Surface (150/m²) | `MultiMesh` por chunk, só num raio perto da câmera | Mundo aberto; 150/m² no mapa inteiro é inviável |
| Cor pela UV do chão | O shader da grama calcula **a mesma cor do terreno** na posição da raiz | O terreno não usa textura com UV |
| Material sem luz | **Mesma luz toon do terreno**, com a normal do chão | Sem isso a grama não combina com o chão iluminado |
| Vento com Rotate Instances | `vertex()` dobra o cartão pela base | Mesmo efeito, roda na GPU |
| `#frame / -15000` no Mapping | Sombra de nuvem por ruído com `TIME`, igual no chão e na grama | Precisa valer no terreno também |
| Máscara `is_grass` | **Não precisa**: chão e grama têm shaders separados | No Blender era um material só |

### 4.A No Blender: os cartões

1. Seguir o Passo 1 do vídeo como está. A textura dos cartões pode ser a do autor (Patreon) ou
   uma própria: 5 a 8 desenhos de tufos em branco, com alpha, em pinceladas.
2. **(adaptação)** Juntar todos os tufos num **arquivo só**, com um objeto por variação (por
   exemplo, `Grama_0` a `Grama_5`), base na origem e de pé (eixo Y para cima na Godot).
3. **Altura em metros reais.** Na escala do projeto (árvore de 8 a 10 m), um tufo de 0.3 a
   0.6 m.
4. **UV:** a UV de cada cartão é a posição dele na textura de cartões, e deve ser mantida. O
   shader vai usar o alpha dessa textura para o recorte.
5. **Normais:** todas para cima (0, 1, 0). Assim a luz trata a folha como se fosse o chão, que
   é o que o visual pede (ver 4.C). Isso dá para fazer no Blender (Normals > Set from Faces e
   depois um Data Transfer de um plano) ou direto no shader. No shader é mais simples.
6. Exportar para `models/grama_cartoes.glb`, com a textura em `textures/grama_cartoes.png`.

### 4.B Na Godot: espalhar só perto da câmera

- **(adaptação)** Não colocar a grama em todos os chunks carregados. Criar um gerenciador de
  grama que cobre só um **raio de 30 a 60 m em volta do jogador**, em blocos (por exemplo, de
  16 × 16 m) que entram e saem com o movimento. Cada bloco é um `MultiMeshInstance3D` por
  variação de cartão.
- **Densidade:** 150/m² é para render. No jogo, começar com **8 a 20 por m²**, com cartões
  maiores. Medir numa GPU real, não no llvmpipe.
- **Onde nasce:** usar a mesma ideia do `_place_props()`: grade fixa com sorteio por célula, e
  `world.rand01()` para a posição. Assim o mesmo lugar sempre tem a mesma grama. A densidade em
  cada ponto vem do ruído descrito abaixo.
- **Altura da raiz:** `ChunkManager.height_at(x, z)` já existe e dá a altura do chão.
- **Pular** água, areia, rocha e neve. Essas regras estão no `terrain_toon.gdshader` (altura,
  inclinação e ruído). A forma mais segura é **reaproveitar as mesmas regras no shader da
  grama**: onde o chão seria areia, rocha ou neve, o tufo encolhe para tamanho zero no
  `vertex()`. Assim a grama nunca discorda do chão, nem na borda com ruído.
- **Variação** igual ao vídeo: rotação aleatória em Y (no vídeo, 45° em todos os eixos; em Y,
  usar 360°), uma inclinação pequena em X e Z (até cerca de 15°), e escala de 0.5 a 1.0.
- **Alinhamento ao chão:** o vídeo usa Align Rotation pela normal. Em encosta, inclinar o tufo
  um pouco na direção da normal do chão, sem alinhar 100%, porque grama cresce para cima.
- **Borda do raio:** encolher os tufos perto do limite, para não haver "pop". Como a grama tem a
  cor do chão (4.C), a borda praticamente some. É o mesmo truque que faz a grama do vídeo sair
  do chão sem emenda.
- **Sombra:** `cast_shadow` **desligado** nos tufos, porque centenas de milhares de cartões
  projetando sombra é caro e não aparece. Receber sombra continua ligado.

#### Densidade por ruído (adaptação)

O vídeo não faz isso: lá a densidade é a mesma em todo o plano, e só dá para mudar pintando um
Vertex Group à mão, o que não serve para terreno procedural. Com ruído, o gramado ganha
clareiras, touceiras cheias e partes ralas, o que quebra a uniformidade e combina com o visual
pintado.

1. **Ruído de manchas grandes:** usar o **mesmo** ruído das manchas de tom do terreno, o `large`
   do `terrain_toon.gdshader`:
   `value_noise(p * 0.018) * 0.65 + value_noise(p * 0.07) * 0.35`, com `p` = posição XZ no
   mundo. Ele dá manchas de cerca de 15 a 55 m. Assim a grama densa coincide com o verde mais
   escuro do chão, e a rala com o claro, como uma pintura em que o pincel passou mais vezes.
   - Esse ruído hoje só existe no shader. Para usar ao espalhar, ele precisa de uma cópia em
     GDScript **idêntica** (mesmo `hash`, mesma interpolação). Se o shader mudar, o GDScript
     muda junto. Uma ideia é anotar isso nos dois arquivos.
   - Atenção: o `hash` com `sin()` do shader pode dar resultados um pouco diferentes na GPU e na
     CPU. Para a densidade isso não importa, porque é uma diferença pequena.
2. **Curva:** transformar o ruído em densidade com um `smoothstep`, e não uma escala linear.
   Assim aparecem **clareiras de verdade** (densidade zero), e não só regiões um pouco menos
   cheias:
   `fator = smoothstep(clareira, cheio, ruido)`, com valores de partida `clareira = 0.35` e
   `cheio = 0.65`.
3. **Peso do bioma:** multiplicar pelo peso da planície e da floresta, como `_place_props()` faz
   com `chance_tree`. Por exemplo, `bioma = plains * 1.0 + forest * 0.7`, porque a floresta tem
   sombra e menos grama. A grama cai junto na transição para deserto e montanha, sem uma borda
   reta.
4. **Detalhe pequeno (opcional):** um segundo ruído de escala pequena (manchas de 1 a 3 m), com
   peso baixo (0.2 a 0.3), quebra a borda das clareiras para ela não ficar redonda e lisa.
5. **Sorteio:** em cada célula da grade, o tufo nasce se
   `world.rand01(cx, cz, semente) < densidade_máxima_da_célula × fator × bioma`. É a mesma
   lógica do `roll < chance_tree` em `_place_props()`.
6. **Tamanho junto com a densidade:** nas bordas das clareiras, além de ter menos tufos, eles
   ficam **menores**: escala multiplicada por `mix(0.5, 1.0, fator)`. A grama "afina" até sumir,
   em vez de acabar de repente.
7. **Parâmetros no menu:** expor `grass_density` (máximo, por m²), `grass_clearing` e
   `grass_full` (os dois limites do `smoothstep`) em `TerrainParams`, para ajustar no jogo.

Isso é calculado **na CPU, na hora de espalhar**, e não no shader. Assim o tufo que não nasce
não custa nada, e o FPS melhora nas clareiras.

### 4.C Na Godot: a grama herda a cor do chão (o truque principal)

No vídeo, chão e folha leem a mesma textura na mesma UV. Aqui, a "textura" do chão é o cálculo
do `terrain_toon.gdshader`. Então a grama precisa **fazer o mesmo cálculo, na posição da raiz**.

1. **(adaptação)** Tirar a parte de cor do `terrain_toon.gdshader` para um arquivo de include,
   `shaders/terrain_color.gdshaderinc`, com uma função que recebe a posição no mundo, a cor do
   bioma e a inclinação, e devolve a cor. Os dois shaders incluem esse arquivo. Isso evita que
   a cor da grama e a do chão fiquem diferentes quando alguém mexer numa só.
2. **Cor do bioma na raiz:** o terreno pega do `COLOR` dos vértices. Para a grama, gravar essa
   cor na **cor da instância** do `MultiMesh` na hora de espalhar, lendo a mesma cor que o
   chunk usa naquele ponto.
3. **Posição da raiz:** no `vertex()`, a origem da instância no mundo é
   `(MODEL_MATRIX * vec4(0, 0, 0, 1)).xyz`. Na Godot 4, para `MultiMesh`, o `MODEL_MATRIX` já
   inclui a transform da instância, mas vale confirmar. Passar para o `fragment()` por um
   `varying`, e usar essa posição (não a do pixel) na função de cor. **Todo o tufo** recebe a
   cor de um ponto só, como no vídeo.
4. **Variação dentro do tufo:** se ficar chapado demais, escurecer um pouco a base pela altura
   do vértice, por exemplo `mix(0.8, 1.0, UV.y)`. Isso não está no vídeo.
5. **Luz:** usar o mesmo `light()` do terreno (2 tons, `shade_tint`, `shade_threshold`) com a
   **normal do chão**, ou simplesmente para cima, em vez da normal do cartão. Assim a folha
   acende e apaga junto com o chão onde nasce, e a emenda some.
6. **Sombra de nuvem (opcional):** um ruído de escala grande na posição do mundo, deslizando com
   `TIME`, que escurece a cor. Precisa entrar **nos dois shaders**, terreno e grama, pelo
   mesmo include. A velocidade do vídeo é muito lenta: cerca de 1 metro a cada vários segundos.

### 4.D Na Godot: recorte em pincelada

- No `fragment()` da grama, ler o alpha da `grama_cartoes.png` na `UV` do cartão e fazer
  `discard` abaixo de um corte (0.5 como ponto de partida). É o mesmo que o
  `prop_textured.gdshader` já faz com `alpha_cut`.
- `render_mode cull_disabled`, para o cartão aparecer dos dois lados.
- Não usar transparência com blend (`ALPHA`), só `discard`. Transparência de verdade com tantos
  cartões pesa muito e ordena mal.
- Se o recorte deixar a grama rala, aumentar a densidade, como o autor faz ao reduzir o Minimum
  Distance.

### 4.E Na Godot: vento

O nó do vídeo vira `vertex()`:
- ler uma `NoiseTexture2D` (ou o `value_noise` que já existe no `terrain_toon.gdshader`) na
  **posição da raiz** no mundo, com X deslocado por `TIME × velocidade`, exatamente como o vídeo
  soma o frame no X;
- subtrair 0.5 do resultado, para o vento ir para os dois lados;
- **dobrar** o cartão pela base: deslocar o vértice na direção do vento, com peso pela altura do
  vértice (`VERTEX.y`, ou `UV.y` invertido), para a raiz ficar presa no chão. O vídeo gira o
  tufo inteiro em torno da base, e o resultado visual é parecido;
- valores de partida: escala do ruído de cerca de 0.1 a 0.3 por metro (o vídeo usa 5 num plano
  de 2 m, mas o mundo aqui é bem maior); velocidade de cerca de 0.2 por segundo (o vídeo divide o
  frame por 125, a 24 fps); inclinação máxima de 15° a 25°;
- expor `wind_speed`, `wind_strength` e `wind_on` como parâmetros. O vídeo faz isso com
  `Animation Speed` e `Animation Toggle`, e no projeto podem ir para o menu do `TerrainParams`;
- usar o **mesmo** vento das árvores (ver `guias/arvore-anime-folhagem.md`, seção 4.C), para
  tudo balançar junto.

### Ordem das sessões (cerca de 2 horas cada)

1. **Blender:** recortar 5 a 8 cartões (Passo 1 do vídeo e 4.A) e exportar.
2. **Godot:** gerenciador de grama em volta do jogador, `MultiMesh`, densidade por ruído e
   recorte em pincelada (4.B e 4.D), com uma cor fixa só para testar.
3. **Godot:** include de cor do terreno, grama herdando a cor e luz do chão (4.C). É aqui que o
   visual acontece.
4. **Godot:** vento e sombra de nuvem (4.E e o item 6 da 4.C).

---

## 5. Pontos importantes e armadilhas

- **A cor herdada é o que faz a técnica funcionar.** Grama com cor própria, mesmo que bonita,
  vira "tapete de folhas" em cima do chão. Testar sempre olhando a borda do raio da grama: ela
  deve sumir.
- **A cor do tufo vem da raiz, não do pixel.** Se usar a posição de cada pixel, a ponta da folha
  pega a cor de outro lugar e aparecem listras.
- **A luz do tufo vem do chão, não do cartão.** Com a normal do cartão, cada folha acende de um
  jeito e o efeito de pintura some.
- **A origem do cartão na base** (Passo 1, Set Origin to 3D Cursor) é obrigatória. Sem ela, o
  vento gira o tufo pelo meio e a raiz sai do chão.
- **Densidade e raio são os números que mais pesam no FPS.** Começar baixo e subir. Cartões
  recortados pelo contorno desenham menos pixels transparentes que retângulos, e isso ajuda no
  overdraw.
- **Sem sombra projetada** nos tufos (4.B).
- **O ruído da densidade tem que ser o mesmo das manchas do chão.** Com um ruído diferente, a
  grama densa cai em cima do verde claro e o efeito de pintura se perde. Se alguém mudar o
  `large` do `terrain_toon.gdshader`, a cópia em GDScript precisa mudar junto.
- **As texturas do autor** precisam de uma conta gratuita no Patreon. Elas são do autor; para o
  jogo final, o melhor é desenhar as próprias, no mesmo estilo.
- **As regras de areia, rocha e neve** existem num lugar só (o include). Se a grama tiver as
  próprias regras, ela vai nascer em cima da areia.

## 6. Checklist de teste no jogo

- [ ] Na borda do raio, a grama some no chão sem linha visível.
- [ ] Na transição de bioma (planície e floresta), a grama muda de cor junto com o chão.
- [ ] Não nasce grama na areia, na rocha, na neve nem dentro da água.
- [ ] Há clareiras e touceiras visíveis, e as bordas delas afinam aos poucos, sem corte reto.
- [ ] A grama densa coincide com as manchas de verde escuro do chão, vista do alto.
- [ ] Com o sol baixo, a grama na sombra do morro escurece junto com o chão.
- [ ] O vento não arranca a raiz do chão, e tufos vizinhos se movem parecido, mas não iguais.
- [ ] Andando rápido, os blocos de grama entram sem "pop" visível.
- [ ] O FPS numa GPU real, num gramado denso, com e sem grama.
- [ ] Comparação lado a lado com o quadro de 13:25 do vídeo e com `referencias/grama_3.jpg`.

## 7. Material de apoio

- Texturas do autor (conta gratuita no Patreon):
  https://www.patreon.com/southernshotty/posts/stylized-grass-169620012. Não foram baixadas.
- Quadros-chave do vídeo:
  - 1:20: recorte com a Knife;
  - 5:10 e 5:40: configuração do Scatter on Surface;
  - 8:25: ruído e Rotate Instances;
  - 10:50: Store Named Attribute;
  - 12:10: Attribute `is_grass`;
  - 13:05: mistura das UVs;
  - 13:25: Mapping com escala 0.16 e 0.48;
  - 14:55: material completo com transparência.
- O autor cita outros dois vídeos dele, que não foram analisados: um material estilizado com
  efeito Kuwahara (https://youtu.be/AVf8bPOulkI) e raios de luz com Geometry Nodes
  (https://youtu.be/4d28MtXdan8).
