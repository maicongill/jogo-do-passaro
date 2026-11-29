# Depósito de pedra: o que vem no `models/deposito_pedra.glb`

Pedras cinzas grandes e médias amontoadas no meio e cascalho espalhado em volta (referência do
usuário: `referencias/depositos/deposito_pedra.png`, sem as touceiras de grama e sem a mancha de
terra embaixo: o depósito fica direto no chão do jogo). As rochas são feitas como as pedras do jogo (casco convexo, faces
grandes fundidas, sombreado facetado). Uma cor por nó e AO na cor de vértice, como o depósito de
argila.

| Nó | O que é | Triângulos | Cor do material (sRGB) |
|---|---|---|---|
| `Pedra_Rochas` | 7 pedras grandes no monte e 18 médias em volta | 502 | (0,62; 0,62; 0,64) |
| `Pedra_Cascalho` | 40 pedrinhas espalhadas na terra | 476 | (0,52; 0,52; 0,55) |

Ao todo, cerca de 980 triângulos.

## Tamanho e onde fica o y = 0

- **y = 0 é o nível do chão.** O centro do depósito fica na origem.
- Tudo fica acima do chão, porque o terreno do jogo cobre o que fica abaixo de y = 0: só o pé das
  pedras desce um pouco para dentro do chão.
- Cerca de 3,1 m de diâmetro, como o depósito de argila. O topo da pedra mais alta
  fica a 0,57 m.

## No jogo

- Os nós começam com `Pedra_`, e a cor de cada um está no material: monta como o de argila, com
  `PropMeshes._merged(scene, "Pedra_*", altura, cor)`.
- **Cuidado com o padrão:** as pedras soltas do jogo usam `"Pedra*"`; aqui os nós também casam com
  ele, então use o arquivo do depósito, não o das pedras.
- **Escala:** `_merged` escala o grupo para `altura`. Para manter o tamanho real, passe o topo do
  modelo, 0,569. O teste usou isso, com o `prop_toon`, ao lado dos depósitos de argila e de areia.
- **Normais:** planas, uma por face.
- **`COLOR`:** AO por face, em cinza; `_merged` multiplica a cor do material por ele.

## Para refazer

Monta, calcula o AO (a mancha de terra ainda é montada, só para fazer o papel do chão no AO, e
sai antes de salvar), salva o `.blend` e exporta o glb:

```bash
blender -b --python deposito_pedra.py
```
