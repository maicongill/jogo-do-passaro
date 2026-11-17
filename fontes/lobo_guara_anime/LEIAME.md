# Lobo-guará anime: o que vem no `models/lobo_guara_anime.glb`

Um lobo-guará estilizado, de pé, com a cabeça erguida e a boca aberta. O modelo é gerado pelo
`lobo_guara_anime.py`, da sessão Design, com as mesmas regras do quero-quero:
- o corpo é feito de metaballs fundidas numa malha lisa;
- as manchas da pelagem são cortes retos;
- cada cor tem um material, com a rampa toon;
- o AO fica gravado na cor de vértice.

O esqueleto e as animações são da sessão Animador.

## Conteúdo

| Nó | O que é |
|---|---|
| `LoboGuara_Corpo` | Tronco, pescoço, cabeça, focinho e a musculatura de cima das pernas |
| `LoboGuara_Pernas` | As quatro pernas, das juntas do cotovelo e do joelho para baixo, com as patas |
| `LoboGuara_Boca` | Mandíbula, céu da boca, língua e caninos |
| `LoboGuara_Orelhas` | As duas orelhas em concha |
| `LoboGuara_Olhos` | Íris, pupila e brilho |
| `LoboGuara_Cauda` | Cauda peluda de ponta branca |

- **Eixos:** o focinho aponta para -Z, a frente da Godot, e as patas estão em y = 0.
- **Materiais de importação:** um StandardMaterial3D por cor: `LoboGuara_Laranja`, `_Preto`,
  `_Branco`, `_Focinho`, `_Boca`, `_Lingua`, `_Dente`, `_Ambar` e `_Pupila`. Cada um tem o tom
  da rampa onde a luz bate de frente. O visual final é um shader toon que multiplica a cor
  pelo AO (`COLOR`).
- **Esqueleto:** um `Skeleton3D` com 30 ossos.
  - A coluna tem quatro ossos ao longo da linha do dorso, saindo do `corpo`: `lombo` e
    `pelve` para trás, `dorso` e `peito` para a frente. A dobra se divide entre as três juntas,
    então as costas fazem uma curva lisa, sem pico ao juntar nem vale ao esticar.
  - A cabeça tem `pescoco`, `cabeca` e `mandibula`.
  - As orelhas são `orelha.L` e `orelha.R`, e a cauda vai de `cauda1` a `cauda3`.
  - Cada perna tem três segmentos e a pata. Na frente: `braco`, `antebraco`, `mao` e `pata`. Atrás:
    `coxa`, `canela`, `metatarso` e `pata_tras`. Todos levam `.L` ou `.R`.
  - O cotovelo dobra para trás e o joelho para a frente, como num canídeo.
- **Pose de descanso:** a do modelo, com a cabeça erguida e a boca aberta. No jogo ele fica
  sempre numa das animações.

## Animações

Gravadas a 30 quadros por segundo. Referências: o vídeo do canal Animal TV (youtube
`9chRMO_JcXU`) e, para o galope, um ciclo de corrida de cachorro (youtube `xNdxbfbl4RA`),
analisados quadro a quadro em `referencias/animacao_lobo_guara.md`.

| Nome | Duração | Laço | O que faz |
|---|---|---|---|
| `parado` | 4,0 s | sim | Em pé e atento. Respira, desloca o peso devagar e olha em volta em viradas rápidas que seguram, com as orelhas se abrindo para os lados. Fareja no meio do laço: abaixa o focinho e dá duas fungadas. As orelhas giram uma de cada vez e passam um pouco do ponto ao voltar, e a cauda balança devagar em S. |
| `andando` | 1,1 s | sim | Andadura, como no vídeo: as patas do mesmo lado saem juntas (a de trás um pouco antes). O corpo balança para o lado que está apoiado, a cabeça vai baixa e estável e a cauda balança atrasada. O punho dobra bem no passo. |
| `correndo` | 0,5 s | sim | Galope, refeito a partir de um ciclo de corrida de cachorro (youtube `xNdxbfbl4RA`). A coluna estica toda quando as patas da frente alcançam lá na frente e junta forte quando as de trás passam à frente das da frente, embaixo do peito. As patas pousam frente, frente, trás, trás. A cabeça vai nivelada e esticada para a frente, as orelhas deitadas, a boca entreaberta, e a cauda sobe e desce com a coluna. |
| `pulando` | 1,6 s | não | O bote. Espreita com a cabeça baixa, agacha fundo a traseira e segura um instante (antecipação). Salta em arco, esticando no empurrão e juntando no ar, com as patas da frente encolhidas sob o peito e as de trás esticadas. Desce de focinho para baixo e pousa primeiro com as patas da frente, depois com as de trás. Afunda com o impacto, passa um pouco do ponto ao se erguer e assenta na pose do `parado`; as orelhas e a cauda balançam depois do pouso. |

- **Laço:** a Godot importa todas sem laço. Ligue `loop_mode = Animation.LOOP_LINEAR` em
  `parado`, `andando` e `correndo`. O último quadro é igual ao primeiro, então a volta não tem
  salto.
- **Sem deslocamento:** nenhuma animação anda com o nó. O jogo move o nó.
  - `andando` anda 0,42 m/s na escala 1, e `correndo` 3,2 m/s. Para as patas não
    escorregarem, use `speed_scale = velocidade / (velocidade da animação × escala do nó)`.
  - `pulando` só sobe e desce (até uns 0,42 m acima do chão no meio do salto). O avanço é do
    jogo: o lobo sai do chão aos 0,46 s e as patas da frente tocam o chão aos 0,88 s. Mova o
    nó para a frente nesse intervalo.
- **Emendas:**
  - `pulando` começa e termina exatamente no primeiro quadro do `parado`. Depois do pulo, toque
    `parado` sem transição, ou passe para `andando` ou `correndo` com uma transição de 0,2 s.
  - Entre `parado`, `andando` e `correndo`, use transições de 0,2 a 0,3 s. As misturas foram
    conferidas: nenhuma perna cruza o corpo nem dobra para o lado errado no meio da troca.
- **Pernas:** o alvo de cada perna nunca passa de 97% do comprimento dela (`REACH`). Assim o
  cotovelo e o joelho nunca viram para o outro lado.

## Os 12 princípios da animação

Cada animação foi revisada contra os 12 princípios:
- **Antecipação:** o pulo agacha fundo e segura antes do empurrão.
- **Comprimir e esticar:** a coluna estica no empurrão e no galope e junta no ar e quando as
  patas de trás passam à frente.
- **Peso e impacto:** o corpo afunda ao pousar e passa um pouco do ponto ao se erguer, e no
  galope e no andar cai a cada apoio.
- **Continuidade e ação sobreposta:** as orelhas e a cauda seguem atrasadas e passam do ponto.
- **Ação secundária:** fareja e abre as orelhas no `parado`; as orelhas balançam no andar e
  sacodem no galope.
- **Arcos:** no ar, as patas viram no máximo 16° por quadro. As viradas maiores ficam no
  instante em que a pata pousa ou sai do chão.
- **Aceleração e desaceleração e tempo:** as chaves passam por curvas suaves, e os tempos vêm
  das referências.
- **Encenação e silhueta:** as poses foram conferidas por trás e de cima, como pela câmera do
  jogo.

## Para refazer

Rode no Blender, nesta ordem:
1. `lobo_guara_anime.py` gera a cena e grava por cima do `.blend`.
2. `lobo_guara_bake_ao.py` calcula o AO.
3. `lobo_guara_animar.py` monta o esqueleto e os pesos e grava as quatro animações. Ele usa:
   - `lobo_guara_rig.py`: os ossos, o IK das pernas e os pesos, pela geometria do modelo;
   - `lobo_guara_anim.py`: a pose por parâmetros e a gravação quadro a quadro;
   - `lobo_guara_clips.py`: cada animação, com os tempos e ângulos.
4. `lobo_guara_export.py` exporta o glb com o esqueleto e as animações.

```bash
blender -b --python lobo_guara_anime.py
blender -b lobo_guara_anime.blend --python lobo_guara_bake_ao.py
blender -b lobo_guara_anime.blend --python lobo_guara_animar.py
blender -b lobo_guara_anime.blend --python lobo_guara_export.py
```
