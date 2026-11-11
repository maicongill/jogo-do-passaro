# Referência de movimento: quero-quero

O que eu observei, quadro a quadro, nos vídeos de referência, e o que isso vira na animação.

Fontes:
- `QQandando.mp4` e `QQdecolando.mp4`: o usuário mandou. São quero-queros reais, a 16 fps e
  3,56 s cada. Os 12 primeiros quadros dos dois são iguais (o mesmo passo).
- YouTube `nMSYC4U5I4o`, "Bird Flying Animation": um pássaro genérico em 3D, não é um
  quero-quero. Serve como modelo de ciclo de voo para jogo.

## Postura parado

- O corpo fica inclinado cerca de 25–30° (o peito mais alto que a cauda). A cauda e as pontas
  das asas fechadas formam uma linha reta para trás e para baixo.
- O pescoço é vertical e curto. A cabeça fica alta, com o bico na horizontal.
- As asas ficam fechadas sobre o dorso. O ombro bronze aparece, e o branco fica escondido.
- A crista é um fio fino que aponta para trás e um pouco para cima.

## Andar (QQandando)

- O passo é lento e deliberado: cerca de 1,5 s por passo no vídeo (cerca de 24 quadros a
  16 fps). Pode estar em câmera lenta; no jogo eu usaria cerca de 2 passos/s para andar
  calmo.
- Perna no ar:
  - O pé sai do chão ainda atrás do corpo, e os dedos se fecham e arrastam para trás
    (quadros 0–7).
  - O tarso vai à frente com a "dobra para trás" (o tornozelo), e os dedos só se abrem
    pouco antes de tocar o chão (quadros 8–15).
- A perna de apoio fica quase reta. O corpo sobe e desce muito pouco.
- O corpo não balança de lado, e a inclinação continua igual.
- Cabeça:
  - Fica quase parada em relação ao corpo, com um leve avanço e recuo do pescoço.
  - Não tem o "pombo" exagerado.
  - De vez em quando ela vira a cabeça para olhar (quadros 44–56, quando ela vira o rosto
    para a câmera).
- As asas ficam fechadas e imóveis o tempo todo.

## Decolagem (QQdecolando, a 16 fps)

1. **0–11:** termina o passo. Ela está andando, sem pausa antes.
2. **12–15, as asas soltam:**
   - As pontas das asas se separam da cauda.
   - O cotovelo sobe, e o branco de baixo da asa começa a aparecer.
3. **16–22, as asas sobem para trás e para cima:**
   - As pernas dobram, e o corpo baixa (agachamento).
   - O corpo inclina mais para a frente.
4. **23–31, asas no alto, acima das costas:**
   - É o ponto máximo da subida, cerca de 0,5 s.
   - As penas primárias ficam abertas como um leque. Aparecem o verde-claro e o branco de
     baixo da asa e a mancha branca da barriga.
   - As pernas continuam dobradas e o corpo agachado.
   - Essa mesma pose serve para o alarme ("asas erguidas") que o modelo já tem.
5. **32–37, primeira descida da asa (forte, de cima para a frente e para baixo):**
   - As pernas esticam e empurram.
   - O corpo fica quase na horizontal.
6. **37–41, impulso:**
   - A perna estica toda para trás, e só os dedos tocam o chão.
   - O corpo sai do chão em diagonal para a frente.
7. **42–56, já no ar:**
   - Ciclo de asa a cerca de 6–7 quadros (cerca de 2,5 batidas/s, profundas, de "remo").
   - As pernas ficam esticadas para trás e para baixo, com os dedos pendurados e um pouco
     fechados. Elas só recolhem depois.
   - A cabeça fica estável, na frente, com o pescoço encolhido.
   - A cauda branca abre um pouco.

## Ciclo de voo para jogo (vídeo do YouTube)

- A descida da asa é rápida (cerca de 6 quadros a 24 fps, de cima até embaixo), e a subida
  é mais lenta.
- Depois das batidas ela segura as asas abertas e planas, planando por vários segundos.
  Também tem um instante com as asas fechadas junto ao corpo (voo em "saltos").
- O corpo fica estável, com só um leve sobe e desce oposto à asa.
- Os pés ficam recolhidos sob o corpo, e os dedos fecham.
- Para o jogo, isso vira animações separadas que se misturam: `voar` (batendo, em loop),
  `planar` (em loop) e as transições.

## O que isso pede do rig

- Pernas com IK: coxa, tíbia, tarso, dedos e dedo de trás. O dedo precisa fechar e abrir, e
  isso aparece muito no andar e no voo.
- A asa precisa de úmero, antebraço e mão, e de um controle de abertura do leque das
  primárias. A asa sobe muito acima das costas, então o ombro precisa de amplitude grande.
- O pescoço precisa de 2 a 3 ossos e da cabeça com estabilização. A cauda precisa abrir em
  leque. A crista precisa de 1 osso, com movimento secundário.
- O bico precisa abrir e fechar, para o grito.
