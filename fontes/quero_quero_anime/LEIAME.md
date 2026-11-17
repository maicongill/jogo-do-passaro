# Quero-quero anime: o que vem no `models/quero_quero_anime.glb`

Um quero-quero estilizado, de pé, com as asas erguidas e abertas e o bico aberto, como se
estivesse cantando. O corpo, o pescoço e a cabeça são metaballs fundidas numa malha só e lisa.
Não há bola de ombro no corpo: a raiz da asa entra direto nele, para a junta ficar lisa em
qualquer ângulo da asa. As manchas da plumagem são cortes retos na malha, um material por cor, então as
bordas ficam limpas como num desenho.

## Conteúdo

| Nó | O que é | Triângulos | Cores |
|---|---|---|---|
| `QueroQuero_Corpo` | Corpo, cauda, pescoço e cabeça | 12.149 | branco, cinza, preto, oliva |
| `QueroQuero_Asas` | 34 penas soltas por asa, em três camadas | 9.392 | branco, preto, oliva, bronze |
| `QueroQuero_Pernas` | Pernas e dedos | 2.164 | vermelho |
| `QueroQuero_Olhos` | Íris e pupila dos dois olhos | 896 | vermelho, pupila |
| `QueroQuero_Bico` | Mandíbulas de cima e de baixo, abertas | 792 | bico, preto na ponta |
| `QueroQuero_Crista` | Três fios finos na nuca | 594 | preto |

Ao todo, são cerca de 26.000 triângulos.

- **Eixos e posição:**
  - O bico aponta para -Z, a frente da Godot.
  - Os pés estão em y = 0.
  - As seis peças já estão no lugar; instancie a cena inteira.
- **Tamanho:**
  - Cerca de 1,03 m do chão ao topo da cabeça, 1,28 m até a ponta das asas e 1,12 m de uma
    ponta de asa à outra.
  - É uma escala de trabalho. A altura certa no jogo se acerta na cena.
- **Superfícies:** cada nó tem uma superfície por cor, com um material de importação para cada
  uma: `QueroQuero_Branco`, `_Cinza`, `_Preto`, `_Oliva`, `_Bronze`, `_Vermelho`, `_Bico` e
  `_Pupila`.
- **Normais:** suaves.
- **`COLOR`:** é AO por vértice, em cinza.
  - Escurece onde as asas entram no corpo, embaixo da barriga, entre as penas e em volta do bico
    e dos olhos.
  - A mediana fica entre 0,8 e 0,99, e o mínimo perto de 0,26.
  - O material de importação não usa essa cor; o shader toon deve multiplicar a cor por ela.
- **Asas:** cada asa é um braço com 34 penas soltas, placas finas fechadas dos dois lados, em
  três camadas (a tabela fica em `quero_quero_asa.py`):
  - **Rêmiges, as penas longas:** 3 terciárias oliva no úmero; 6 secundárias de base branca e
    ponta preta no antebraço; 7 primárias pretas na mão.
  - **Grandes coberteiras:** 6 oliva de ponta branca sobre as secundárias (a barra branca) e 4
    pretas sobre as primárias.
  - **Pequenas coberteiras:** 8 ao longo do braço, que formam o bordo de ataque: bronze no ombro
    e no antebraço, oliva na mão.
  - Por baixo, as coberteiras são brancas.
- **Sem UV e sem textura.** A cor vem toda do material.
- **Esqueleto e animações:** um `Skeleton3D` com 95 ossos e um `AnimationPlayer` com sete
  animações. A pose de descanso é a do modelo (asas erguidas e bico aberto); no jogo ele fica
  sempre numa das animações. Veja "Animações" abaixo.
- **Materiais de importação:** StandardMaterial3D com o tom de cada rampa onde a luz bate de
  frente. Servem para ver o modelo funcionando. O visual final é o shader toon.

## Animações

Gravadas a 30 quadros por segundo, um quadro por chave. O movimento segue o quero-quero de
verdade; a referência quadro a quadro está em `referencias/animacao_quero_quero.md`.

| Nome | Duração | Laço | O que faz |
|---|---|---|---|
| `parado` | 4,0 s | sim | Respira, vira a cabeça em sacadas (vira rápido e segura), inclina a cabeça para olhar de lado; a crista atrasa quando a cabeça mexe. |
| `andando` | 1,0 s | sim | Dois passos lentos e firmes. O pé sai com os dedos fechados e para trás, a junta dobra para trás e os dedos só abrem antes de pisar. A cabeça fica quase parada. |
| `decolando` | 1,33 s | não | Agacha fundo e segura um instante com as asas erguidas bem alto, mostrando o branco de baixo (antecipação). Bate forte enquanto as pernas empurram e sobe. Já no ar, empina o corpo, endireita o pescoço e encolhe as patas embaixo da barriga: termina na pose do `subindo`. |
| `voando` | 0,4 s | sim | Uma batida funda (2,5 por segundo). Na descida a asa vai esticada; na subida a mão dobra para trás e as penas fecham um pouco. Pernas no voo (veja abaixo), cabeça estável. |
| `subindo` | 0,4 s | sim | Ganha altitude como um pássaro subindo: corpo bem inclinado para cima, cauda pendurada, pescoço reto e em pé com a cabeça alinhada (bico na horizontal), patas encolhidas embaixo da parte de trás da barriga com os dedos fechados. As batidas são fortes como no fim da decolagem: a asa sobe bem alto e desce mais que no `voando`, e a mão dobra mais na subida. |
| `planando` | 2,0 s | sim | Asas abertas com as pontas um pouco caídas, balançando devagar; a cabeça segura o horizonte. Pernas no voo, um pouco mais rentes à cauda. |
| `pousando` | 1,3 s | não | Empina o corpo, abre as asas para a frente para frear, dá uma batida curta e estica as pernas para a frente. Pisa e afunda com o impacto, passa um pouco do ponto ao se erguer e assenta. Ergue as asas um instante (como o quero-quero faz) e fecha. |

- **Laço:** os nomes não terminam em `loop`, então a Godot importa todas sem laço. Ligue
  `loop_mode = Animation.LOOP_LINEAR` em `parado`, `andando`, `voando`, `subindo` e `planando`, nas opções
  de importação ou por código. O último quadro é igual ao primeiro, então a volta não tem salto.
- **Sem deslocamento:** nenhuma animação anda com o nó. O jogo move o nó.
  - `andando` anda 0,15 m por passo, ou 0,30 m/s na escala do modelo. Para os pés não
    escorregarem, use `speed_scale = velocidade / (0,30 × escala do nó)`.
  - No voo, o corpo fica 0,35 m acima da origem (`FLY_H`), vezes a escala do nó. `decolando`
    sobe do chão até essa altura, e `pousando` desce dela até o chão. Em voo, ponha o nó 0,35 m
    abaixo de onde o corpo deve passar.
- **Emendas:** cada animação começa e termina numa pose que casa com a próxima:
  - `parado` e `andando` se misturam bem com uma transição curta (0,15 a 0,2 s).
  - `decolando` começa como `parado` e termina exatamente no começo de `subindo`. Depois da
    decolagem, toque `subindo` e, quando o pássaro chegar à altura, passe para `voando` ou
    `planando` com uma transição de uns 0,3 s (o corpo e as patas mudam bastante de posição).
  - `voando` e `planando` se misturam com uma transição de 0,3 s.
  - `subindo` tem uma batida no mesmo ritmo do `voando`, com a asa no alto no começo. A batida
    casa em qualquer ponto, mas o corpo e as patas mudam bastante: use uma transição de uns 0,3 s.
  - `pousando` começa no começo de `voando` e termina exatamente no começo de `parado`.
- **Trocar entre `voando` e `subindo` no mesmo ponto da batida:** as duas têm a mesma batida
  (0,4 s, asa no alto no começo). A mistura de 0,3 s da Godot começa a animação nova do zero,
  enquanto a anterior está num ponto qualquer da batida, e a asa amolece por um instante. Para
  ficar liso, comece a nova no mesmo ponto: guarde `current_animation_position` antes de
  `play(nova, 0.3)` e chame `seek()` com essa posição logo depois.
- **Ossos úteis para o jogo:**
  - `raiz` (no chão, na origem) é o pai de tudo.
  - `corpo` é o tronco.
  - `cabeca` pode ser girado por código para olhar para algo.
  - `bico` é a mandíbula de baixo; ele já vem fechado nas animações.
- **Asa fechada:** dobra em Z, como a de um pássaro de verdade (`wing_folded` em
  `quero_quero_poses.py`):
  - o úmero vai para trás junto ao corpo, o antebraço volta para a frente ao lado dele e a mão
    vai de novo para trás;
  - cada pena tem o seu osso (o nome da pena com `.L` ou `.R`), gira na raiz e deita para trás;
  - as camadas ficam umas sobre as outras: pequenas coberteiras por fora, depois as grandes e
    as rêmiges. As primárias pretas cruzam sobre a cauda.
  - Como as penas são rígidas, nada estica nem amassa ao dobrar.
  - Na batida, a subida da asa dobra a mão e fecha um pouco o leque, misturando a pose aberta
    com a fechada.
- **Pernas no voo:** a coxa e o joelho ficam dentro do corpo, como num pássaro de verdade. Só o
  tarso e os dedos (fechados) aparecem: uma linha quase reta que sai de baixo da barriga para trás
  e passa rente à cauda, com os dedos logo depois dela.
  - O pé e o polo do joelho seguem o corpo (`FLY_FOOT`, `GLIDE_FOOT` e `FLY_POLE`, no quadro do
    corpo, em `quero_quero_clips.py`). Por isso a perna não sai do corpo quando ele inclina.
  - O começo de `pousando` usa a mesma pose.
- **Pescoço:** a pele é pesada ao longo do comprimento do pescoço, com transições largas
  (`NECK_BLEND`) entre corpo, os dois ossos do pescoço e a cabeça, que é rígida. A dobra se
  espalha como num tubo, sem vinco nem costura. No voo, o pescoço fica erguido, quase como no
  chão (`FLY_BODY`): assim o peito não afunda e a junta da cabeça gira pouco, sem estufar a nuca.
- **Ombro e peito:** a pele em volta do ombro segue metade do giro do úmero (`ombro.L` e
  `ombro.R`, `SHOULDER_FOLLOW`), com no máximo 30% de peso. O peito acompanha a batida de leve,
  sem torcer.
- **AO:** foi calculado na pose do modelo, com as asas erguidas. Com a asa fechada, o
  escurecimento da junta não acompanha a asa.

## Como a asa se move

A batida não é uma tábua: cada parte segue a anterior com atraso, como numa asa de verdade.
- **Curvas contínuas:** a batida é um cosseno sobre a fase, e a descida ocupa 55% dela. A asa
  desacelera nas viradas sem parar seco. As chaves das outras animações passam por uma curva
  cúbica que não para em cada chave (`ease` em `quero_quero_anim.py`).
- **Mão atrasada:** a mão segue o braço com atraso (`HAND_LAG`). Na descida a ponta fica para
  trás e para cima, e embaixo ela ainda termina de descer.
- **Penas que cedem ao ar:** as pontas das primárias dobram para cima na descida e para baixo
  na subida (`FLEX`). As de fora dobram mais, e as secundárias dobram um pouco depois.
  - Na `subindo` as pontas dobram mais, porque a batida é mais forte.
  - Na `planando` as pontas ondulam devagar e tremem de leve.
  - Na `pousando` as pontas cedem para cima enquanto ele freia.
- **Cotovelo:** na subida da asa o cotovelo e a mão dobram para trás e o leque fecha um pouco.
- **Corpo:** responde à batida um pouco depois da asa. A cauda e a crista seguem ainda depois.

## Shader toon (como ficou no Blender)

Rampa em degrau sobre a luz (com a sombra projetada), multiplicada pelo AO, que é elevado a 1
(0,6 no preto) e esticado de 0,45 a 1. Igual ao cacto: a luz do Blender é um sol de força 4 sobre
um difuso branco, sem luz do mundo. Cores em sRGB, com a posição de cada tom:

| Cor | Posição: cor |
|---|---|
| Branco | 0,00: (0,56; 0,58; 0,72) · 0,22: (0,78; 0,80; 0,88) · 0,50: (0,97; 0,96; 0,92) |
| Cinza | 0,00: (0,40; 0,41; 0,53) · 0,22: (0,60; 0,61; 0,67) · 0,50: (0,79; 0,79; 0,78) |
| Preto | 0,00: (0,07; 0,07; 0,12) · 0,22: (0,14; 0,14; 0,20) · 0,62: (0,27; 0,27; 0,33) |
| Oliva | 0,00: (0,26; 0,27; 0,30) · 0,22: (0,41; 0,40; 0,35) · 0,50: (0,56; 0,53; 0,42) · 0,82: (0,70; 0,66; 0,50) |
| Bronze | 0,00: (0,36; 0,23; 0,24) · 0,22: (0,60; 0,37; 0,24) · 0,50: (0,79; 0,53; 0,31) |
| Vermelho | 0,00: (0,46; 0,17; 0,25) · 0,22: (0,74; 0,29; 0,32) · 0,50: (0,89; 0,44; 0,42) |
| Bico | 0,00: (0,58; 0,24; 0,32) · 0,22: (0,86; 0,39; 0,40) · 0,50: (0,97; 0,56; 0,52) |
| Pupila | 0,00: (0,03; 0,03; 0,05) · 0,60: (0,10; 0,08; 0,10) |

A sombra de cada cor fica no mesmo matiz, puxada para o lavanda, nunca cinza puro. O
`shaders/prop_cactus.gdshader` faz isso para o cacto e serve de modelo: uma rampa por cor e o
AO multiplicado.

## Para refazer

Rode no Blender, nesta ordem:
1. `quero_quero_anime.py` gera a cena e grava por cima do `.blend`. Ajustes feitos à mão no
   `.blend` se perdem. As penas da asa vêm da tabela de `quero_quero_asa.py`, que o esqueleto
   também usa.
2. `quero_quero_bake_ao.py` calcula o AO e renderiza a prévia.
3. `quero_quero_animar.py` monta o esqueleto e os pesos e grava as sete animações. Ele usa:
   - `quero_quero_rig.py`: os ossos e os pesos, pela mesma geometria do modelo;
   - `quero_quero_poses.py`: a asa fechada e as poses montadas por direção;
   - `quero_quero_anim.py`: a pose por parâmetros e a gravação quadro a quadro;
   - `quero_quero_clips.py`: cada animação, com os tempos e ângulos.
4. `quero_quero_export.py` exporta o glb com o esqueleto e as animações.

A pasta de saída da prévia é temporária; ajuste a variável `OUT` antes de rodar. Os quatro
rodam também sem abrir a janela:

```bash
blender -b --python quero_quero_anime.py
blender -b quero_quero_anime.blend --python quero_quero_bake_ao.py
blender -b quero_quero_anime.blend --python quero_quero_animar.py
blender -b quero_quero_anime.blend --python quero_quero_export.py
```
