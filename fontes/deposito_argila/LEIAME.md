# Depósito de argila: o que vem no `models/deposito_argila.glb`

Monte de blocos de argila laranja sobre um calçamento de blocos menores, com pedrinhas cinzas
em volta (referência do usuário; as touceiras de grama e a mancha de terra embaixo ficaram de
fora: o depósito fica direto no chão do jogo). Estilo das pedras: faces planas, chanfro nos blocos grandes, uma cor por
nó e AO na cor de vértice.

| Nó | O que é | Triângulos | Cor do material (sRGB) |
|---|---|---|---|
| `Argila_Blocos` | 8 blocos grandes empilhados no meio | 352 | (0,82; 0,42; 0,24) |
| `Argila_Calcamento` | Blocos baixos e chatos em volta, mais altos perto do monte | 1.188 | (0,70; 0,36; 0,22) |
| `Argila_Pedrinhas` | 16 pedrinhas na terra | 320 | (0,58; 0,56; 0,56) |

Ao todo, cerca de 1.860 triângulos.

## Tamanho e onde fica o y = 0

- **y = 0 é o nível do chão.** O centro do depósito fica na origem.
- Tudo fica acima do chão, porque o terreno do jogo cobre o que fica abaixo de y = 0: o pé dos
  blocos fica a 0,03 m.
- Cerca de 3,1 m de diâmetro com as pedrinhas (o calçamento de argila ocupa uns 2,1 m). O topo do monte fica a
  0,76 m.

## No jogo

- Os nós começam com `Argila`, e a cor de cada um está no material: monta com
  `PropMeshes._merged(scene, "Argila*", altura, cor)`.
- **Escala:** `_merged` escala o grupo para `altura`. Para manter o tamanho real, passe o topo do
  modelo, 0,761. O teste usou isso, com o `prop_toon`.
- **Normais:** planas, uma por face.
- **`COLOR`:** AO por face, em cinza; `_merged` multiplica a cor do material por ele.

## Para refazer

Monta, calcula o AO (a mancha de terra ainda é montada, só para fazer o papel do chão no AO, e
sai antes de salvar), salva o `.blend` e exporta o glb:

```bash
blender -b --python deposito_argila.py
```
