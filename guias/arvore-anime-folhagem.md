# Guia: árvore estilo anime (folhagem em cartões com normais esféricas)

**Fonte:** "Anime Tree Tutorial | Blender (include Project Files)", de trungduyng, 18:38.
https://www.youtube.com/watch?v=52sTppv7Y-E (o link enviado começa em 9:10, no shader).
**Analisado por:** sessão Tradutor, em 2026-11-09, com legendas oficiais em inglês e quadros do vídeo.
**Engine do vídeo:** Blender (Eevee e Goo Engine). **Destino:** Godot 4.7, Forward+, neste projeto.

> **Fluxo do projeto:** o modelo é feito no Blender seguindo o vídeo e depois exportado em glTF
> para a Godot. A maior parte do vídeo vale como está. O que **não sobrevive à exportação**
> está listado na seção 4 e precisa ser refeito na Godot. Onde a solução é uma decisão minha, e
> não algo mostrado no vídeo, isso está marcado como **(adaptação)**.
>
> **Fora do escopo:** o projeto **não usa** cartões virados para a câmera (billboard). O Passo 1
> do vídeo é pulado, e os cartões ficam fixos na malha, com rotações variadas.

---

## 1. A ideia em uma frase

A copa é feita de muitos **cartões pequenos com alpha em forma de pincelada**. As **normais desses cartões são trocadas pelas normais de uma esfera** que
envolve cada tufo. Assim a luz toon pinta o tufo inteiro como uma bola, e não cada cartão como
um plano chapado. A cor sai de uma **rampa de cores** sobre a luz. Por cima vêm **AO**, um
**gradiente escuro do lado oposto ao sol** e um **vento** feito com ruído.

## 2. Como isso se encaixa no projeto hoje

O que já existe, e é o ponto de partida:
- `models/arvore.glb` tem duas partes, `Arvore_Galhos` e `Arvore_Folhas`, e a copa já é feita de
  cartões com alpha. O código está em `scripts/terrain/prop_meshes.gd`, função `_tree()`.
- `shaders/prop_textured.gdshader` já tem `cull_disabled`, alpha scissor com `discard`, toon de
  2 tons (`shade_tint`, `shade_threshold`, `shade_softness`) e a normal da malha valendo dos dois
  lados.
- As árvores são instanciadas por chunk e têm LOD com impostores (`prop_lods.gd`,
  `impostor_baker.gd`, `shaders/impostor.gdshader`). O impostor é gerado a partir da malha.
- A skill de arte do projeto (`arte-cel-shaded-godot`) pede, para vegetação: sem rim, sem
  retícula, sem outline, alpha scissor e sombra no mesmo matiz.

O que o vídeo acrescenta, em ordem de impacto visual:
1. Normais esféricas por tufo. É **o** truque central, e sem ele o resto fica chapado.
2. Rampa de cores (3 a 5 verdes) no lugar dos 2 tons.
3. Gradiente escuro do lado da sombra e AO.
4. Vento com duas camadas.

---

## 3. O passo a passo do vídeo

### Preparação (2:16 a 3:07)
- Usar uma imagem de referência de árvore jovem em estilo anime.
- Mudar Color Management > View Transform para **Standard**, para o tonemap não alterar as cores.
  No projeto isso já está feito com `TONE_MAPPER_LINEAR` em `terrain_demo.gd`.
- Colocar a força do fundo do World em **0**, para o céu não iluminar a cena.
- Usar uma câmera com focal alta (teleobjetiva), que achata a perspectiva e deixa o visual mais
  anime.

### Passo 1: o cartão da folha (3:08 a 3:55)
- Criar um plano do tamanho de uma folha e aplicar a escala.
- **Pular o Geometry Nodes `GN_QuadmeshToBillboard`** do vídeo, que vira o cartão para a câmera.
  Ele está fora do escopo do projeto.

### Passo 2: tufo com sistema de partículas (3:55 a 6:44)
- Emissor: um **cubo** (não uma esfera, porque a esfera distribui mal os pontos) com modifier
  Subdivide e Shade Smooth.
- Particle System: tipo **Hair** com Hair Length 0; Render As **Object**; Scale **1**;
  **Scale Randomness** cerca de 0.25.
- Em Advanced, marcar **Rotation**. **(adaptação)** O vídeo usa Orientation Axis **None** e
  Randomize 0, porque quem gira os cartões é o billboard. Sem billboard, isso deixaria todos os
  cartões paralelos, e eles sumiriam vistos de lado. Por isso, usar um **Randomize** alto, entre
  0.5 e 1.0, para os cartões apontarem para direções variadas e o tufo ficar cheio de qualquer
  ângulo.
- No plano da folha, adicionar o modifier **Particle Instance**: Object = Emitter, Particle System =
  o criado; Create Instances com **Size** ligado; **Amount baixo** (0.03 a 0.04 nos quadros); Axis
  **Y**.
- Dica do autor: poucas folhas por tufo dão um resultado melhor, e emissores maiores pedem mais.

### Passo 3: transferir as normais e inflar (6:44 a 8:29)
- **Problema** (7:00): com as normais originais, todos os cartões apontam para o mesmo lado e o
  tufo vira uma cor chapada. Uma esfera com o mesmo shader fica bem sombreada.
- **Solução:** usar o modifier **Data Transfer** no tufo, com Source = o emissor:
  - **desmarcar "Object Transform"**, senão o resultado fica estranho quando o tufo se move;
  - marcar **Face Corner Data** e escolher **Custom Normals**;
  - ligar Auto Smooth. Isso só vale até o Blender 3.x; no 4.x não precisa.
- O autor diz que essa técnica (Transfer Vertex Normal) é essencial para folhagem 3D em qualquer
  software.
- **Inflar:** um segundo Geometry Nodes que só escala as faces do cartão, deixando as folhas
  maiores sem mudar onde ficam. Pela fala, deve ser um "Scale Elements", mas o nó não aparece
  com clareza nos quadros.

### Passo 4: shader (8:29 a 12:57)
- Luz: só um **Sun**, com intensidade baixa. Girar o sol até a luz e a sombra no tufo ficarem
  equilibradas. O autor diz que o ângulo da luz faz ou estraga a arte.
- **Alpha** (9:43, quadro em 10:14): textura de folha em pincelada (`Leave_alpha_single.png`) →
  Alpha no `Fac` de um `Mix Shader` entre `Transparent BSDF` e o shader de cor. Blend Mode e
  Shadow Mode em **Alpha Clip**. No Blender 4.2 é Render Method "Dithered" com "Transparent
  Shadow".
- **Cor** (10:19, quadro em 10:30): `Diffuse BSDF` (Roughness 0) → **`Shader to RGB`** →
  **`Color Ramp`**. É o método clássico de cel shading: a luz vira um número de 0 a 1 e a rampa
  escolhe a cor. O autor diz que é aqui que se passa mais tempo, e que é preciso escolher
  "cores de anime".
- **Valor e escuros** (11:08, quadro em 11:40): ligar o AO no render. No shader, o nó `Ambient
  Occlusion` (Samples 16, Distance 1.0) **multiplica** a cor com um `Mix Color` em modo
  Multiply, Factor 1.0. Para reforçar, um `Math` com **Power** sobre o AO. A referência citada é
  "Meu Amigo Totoro": as manchas escuras dentro da copa dão profundidade.
- **Gradiente lateral** (12:14, quadro em 12:35): `Texture Coordinate` (**Object = a luz**) →
  `Mapping` (Point) → `Gradient Texture` (**Easing**) → **multiplica** a cor. Como as coordenadas
  são as da luz, o gradiente fica alinhado igual em todos os tufos, seja qual for a rotação de
  cada um. O autor diz que este passo deve ser feito com a forma da árvore pronta.
- No shader final (12:35) aparece um detalhe que não é dito: o Alpha da textura passa por um
  **`Clamp`** (Min Max, mínimo perto de 0.01) antes do Mix Shader.

### Passo 5: dar forma à árvore (12:57 a 15:06)
- Duplicar o tufo várias vezes, variando **tamanho, rotação e quantidade de folhas**, e
  posicionar à mão seguindo a referência. A árvore final do vídeo tem cerca de **40 tufos**.
- É um processo de ir e voltar, não linear: vale "trapacear" no 3D, porque o que importa é a
  vista final.
- Regras do autor para arte boa:
  - forma clara e agradável;
  - claro e escuro equilibrados;
  - detalhe suficiente sem distrair;
  - simplicidade acima de tudo.

### Efeito: vento (15:16 a 16:20, quadro em 16:10, nó `GN_FoliageWind`)
São duas camadas iguais, cada uma assim:
`Scene Time.Seconds × velocidade` → `W` de um **Noise Texture 4D** (Scale = escala do vento,
Detail 2.0, Roughness 0.5, Distortion 0.2) → `Color − 0.5` → `Scale × intensidade` → `Multiply`
por um vetor.

| Camada | Velocidade | Escala | Intensidade | Vetor | Uso |
|---|---|---|---|---|---|
| Pequena (folha) | 0.010 | 5.0 | 1.7 | (1, 1, 0.25) | vira ângulo de um `Vector Rotate` (Axis Angle): Vector = Position, Center = centro da face (`Evaluate on Domain`, Face), Axis = **Normal** |
| Grande (galho) | 0.050 | 0.3 | 0.5 | (1, 1, 1) | vira `Offset` de um `Set Position` |

- A camada pequena gira cada folha em torno do próprio centro. A grande move o tufo inteiro.
- A Noise Texture usa a posição, então folhas próximas se movem juntas.
- Para copiar o vento para os outros tufos: Modifier > **Copy to Selected**.

### Efeitos extras (16:23 a 17:56)
- **Folhas caindo:** partículas saindo de um plano dentro da copa, usando um modelo de folha com
  o mesmo shader (ajustando a UV), com força de vento e turbulência.
- **Grama:** a mesma técnica dos tufos, aplicada no chão. O autor não detalha.

---

## 4. Do Blender para a Godot

### O que sobrevive à exportação em glTF

| Parte do vídeo | Sobrevive? | O que fazer |
|---|---|---|
| Tufos com Particle Instance, tamanhos e rotações | **Sim**, se os modifiers forem aplicados na exportação | Nada além de marcar "Apply Modifiers" |
| Normais transferidas (Data Transfer, Custom Normals) | **Sim**: o glTF exporta as normais | Marcar a exportação de normais e conferir na Godot |
| Inflar (escala das faces) | **Sim** | Nada |
| Textura de alpha da folha | **Sim** como textura | Já existe `textures/folhas_alpha.png` |
| Shader (Shader to RGB, Color Ramp, AO, gradiente) | **Não**: o glTF só leva o básico do Principled BSDF | Refazer no `prop_textured.gdshader` (4.B) |
| AO do Eevee e Goo Engine | **Não** | Bake de AO para cor de vértice no Blender (4.A) |
| Vento (`GN_FoliageWind` com Scene Time) | **Não**: é animação de geometria por frame | Refazer no `vertex()` (4.C) |
| Folhas caindo (partículas) | **Não** | `GPUParticles3D` na Godot (4.D) |

Ou seja: **a modelagem vem pronta do Blender; o que é animado e o material precisam ser
refeitos na Godot.**

### 4.A No Blender, antes de exportar (adaptação)

O vídeo é seguido como está, sem o Passo 1 (billboard), com duas mudanças:

1. **Rotação aleatória dos cartões** no sistema de partículas (Passo 2), já que não há billboard.
2. **AO em cor de vértice.** Faça um bake de Ambient Occlusion (Cycles, alvo **Color
   Attribute**) com a árvore montada. Assim as manchas escuras dentro da copa (11:08 no vídeo)
   vão junto no glTF como `COLOR`. O `prop_textured.gdshader` já lê `COLOR`.

Ordem dos modifiers em cada tufo: Particle Instance → Data Transfer (normais) → inflar.

Exportação glTF: marcar Apply Modifiers, Normals, UVs e Vertex Colors (Color Attributes). Manter
os nomes `Arvore_Galhos` e `Arvore_Folhas`, que o código procura em `prop_meshes.gd`.

### 4.B Na Godot: o shader (Shader to RGB, Color Ramp, AO, gradiente)

| Blender | Godot |
|---|---|
| Shader to RGB → Color Ramp | `light()` calcula `ndotl × 0.5 + 0.5` vezes a sombra e lê uma `GradientTexture1D` (3 a 5 verdes, interpolação Constant) |
| AO node + Math Power | `pow(COLOR.r, força)` multiplicando o `ALBEDO`, com o AO do bake |
| Gradient Texture mapeada na luz | `dot(posição − centro da árvore, direção do sol)` por um `smoothstep`, multiplicando a cor |
| Alpha Clip | já existe: `discard` com `alpha_cut` |
| View Transform Standard | já existe: tonemap Linear em `terrain_demo.gd` |

- Na Godot, a luz fica em `light()`, que roda uma vez por luz. Com um só DirectionalLight isso
  não é problema, mas a luz ambiente se soma por cima, o que deixa a sombra mais clara que no
  Blender, onde o fundo do World estava em 0.
- A direção do sol vem do nó `$Sun`, que gira com `sun_height` e `sun_angle`. Uma opção é um
  uniform global atualizado em `_apply_visuals()`, que o impostor também pode ler.
- A rampa segue a referência `02-luz-e-sombra-irregular` da skill de arte: sombra no mesmo
  matiz, nunca cinza.

### 4.C Na Godot: vento

O `GN_FoliageWind` do vídeo vira `vertex()`, com a mesma estrutura:
- uma `NoiseTexture2D` lida pela posição no mundo, deslocada por `TIME × velocidade`;
- **camada pequena (folha)**: o vídeo gira cada cartão em torno do próprio centro, mas o shader
  não sabe onde fica esse centro. **(adaptação)** Usar um deslocamento pequeno por vértice, ao
  longo da `NORMAL`, com ruído de escala alta. O efeito é parecido: as folhas tremem. Se for
  preciso o giro de verdade, a sessão do Blender pode gravar o centro do cartão num atributo
  (`Store Named Attribute` com `Evaluate on Domain`, Face), exportado como UV2 e cor de vértice;
- **camada grande (galho)**: desloca o vértice inteiro, com peso pela altura, para o tronco não
  sair do lugar;
- os valores da tabela da seção 3 servem de ponto de partida. Eles estão numa escala de cena
  pequena, então multiplique a escala do ruído por cerca de 0.1 a 0.3 para uma árvore de 8 a
  10 m;
- com o LOD de impostor, desligar o vento ao longe é aceitável.

### 4.D Na Godot: folhas caindo (opcional)

`GPUParticles3D` dentro da copa, usando o mesmo material das folhas num quad pequeno, com
`turbulence` ligada e gravidade baixa. Vale só perto da câmera.

### Ordem das sessões (cerca de 2 horas cada)

1. **Blender:** seguir o vídeo até o Passo 5, sem o Passo 1 e com as mudanças da 4.A, e
   exportar.
2. **Godot:** shader com rampa, AO e gradiente (4.B).
3. **Godot:** vento (4.C), e depois as folhas caindo (4.D), se quiser.

A sessão 1 pode testar a exportação cedo, com um tufo só, antes de montar a árvore inteira.

---

## 5. Pontos importantes e armadilhas

- **Sem a transferência de normais (Passo 3), o resto não vale quase nada:** o tufo fica com
  uma cor chapada, como o autor mostra em 7:00. Conferir na Godot, logo depois da primeira
  exportação, se as normais chegaram.
- **Sem billboard, a rotação aleatória é obrigatória.** Se os cartões ficarem paralelos, o tufo
  some quando visto de lado (ver Passo 2).
- **Poucos cartões e maiores** ficam melhor que muitos pequenos, segundo o autor, e na Godot
  isso também significa menos overdraw. Alpha scissor com muitas camadas sobrepostas pesa na
  GPU, então medir o FPS numa GPU real, não no llvmpipe.
- **A rampa de cor é onde a arte acontece.** Use cores de anime saturadas, e uma sombra no
  mesmo matiz, mais escura, nunca cinza.
- **O ângulo do sol muda tudo.** Testar com `sun_height` e `sun_angle` no menu.
- **"Object Transform" desmarcado** no Data Transfer, senão a sombra fica errada quando o tufo
  é movido.
- **Blender 4.x:** não existe mais "Auto Smooth". As custom normals funcionam direto, e o glTF
  exporta essas normais.
- **O vídeo é feito para uma câmera fixa de render.** O autor diz que "pode parecer estranho na
  cena 3D, o que importa é a vista final". No jogo a câmera orbita, então a árvore precisa ficar
  bonita de qualquer ângulo. Girar a vista em volta no Blender enquanto monta. Tufos montados
  à mão para um ângulo só não funcionam aqui.
- **O Goo Engine** (12:01) é uma versão do Blender para anime e não tem equivalente na Godot.
  O AO extra que ele dá deve vir do bake de AO em cor de vértice (4.A).
- **O que se vê no viewport do Blender não é o que a Godot mostra.** O material do Blender não
  vai junto; o visual final depende do shader da Godot (4.B). Ajuste as cores da rampa na Godot.

## 6. Checklist de teste no jogo

- [ ] Com o sol de lado, cada tufo tem um lado claro e um escuro (normais do Passo 3).
- [ ] Orbitando a câmera, a copa continua cheia de todos os ângulos, sem buracos de cartões vistos de lado.
- [ ] A transição de malha para impostor não muda de cor de forma visível.
- [ ] O vento não arranca o tronco do lugar e as copas vizinhas não se movem em sincronia.
- [ ] O FPS numa GPU real, numa floresta densa, fica dentro do aceitável antes e depois.
- [ ] Comparação lado a lado com o quadro de 12:35 do vídeo e com `referencias/grama_3.jpg`.

## 7. Material de apoio

- O autor diz que a textura de alpha da folha (`Leave_alpha_single.png`) e o Geometry Nodes do
  vento estão nos "Project Files" ligados na descrição do vídeo. Esses arquivos não foram
  baixados.
- Quadros-chave do vídeo:
  - 5:20: configuração das partículas;
  - 8:00: Data Transfer;
  - 10:30: Shader to RGB e Color Ramp;
  - 11:40: AO;
  - 12:35: shader final com o gradiente;
  - 16:10: nós do vento.
