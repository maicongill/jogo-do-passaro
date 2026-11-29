# Depósito de areia: o que vem no `models/deposito_areia.glb`

Dunas de areia baixas e arredondadas que se sobrepõem em degraus, uma pedra redonda apoiada na duna da frente
e pedras arredondadas espalhadas em volta (referência do usuário:
`referencias/depositos/deposito_areia.png`, sem a mancha de areia embaixo e sem as touceiras de
grama: o depósito fica direto no chão do jogo). Feito no estilo dos depósitos de argila e de
pedra: faces planas, uma cor por nó e AO na cor de vértice.

| Nó | O que é | Triângulos | Cor do material (sRGB) |
|---|---|---|---|
| `Areia_Dunas` | 3 dunas em domo, um pouco mais curtas de um lado | 934 | (0,80; 0,62; 0,38) |
| `Areia_Pedras` | 1 pedra na duna e 8 em volta | 314 | (0,60; 0,53; 0,47) |
| `Areia_Pedrinhas` | 22 pedrinhas no chão e no pé das dunas | 344 | (0,54; 0,48; 0,43) |

Ao todo, cerca de 1.590 triângulos.

## Tamanho e onde fica o y = 0

- **y = 0 é o nível do chão.** O centro do depósito fica na origem.
- A beirada das dunas desce até 0,05 m para dentro do chão, para não ficar fresta; o pé das
  pedras também afunda um pouco.
- Cerca de 3,3 m de diâmetro com as pedras, perto dos depósitos de argila e de pedra. O topo da
  duna maior fica a 0,48 m.

## No jogo

- Os nós começam com `Areia_`, e a cor de cada um está no material: monta como o de argila, com
  `PropMeshes._merged(scene, "Areia_*", altura, cor)`.
- **Escala:** `_merged` escala o grupo para `altura`. Para manter o tamanho real, passe o topo do
  modelo, 0,48.
- **Normais:** planas, uma por face.
- **`COLOR`:** AO por face, em cinza; `_merged` multiplica a cor do material por ele. No AO, o
  chão do jogo entra como um plano só para escurecer o pé das peças, e sai antes de salvar.
- `origem/` guarda o modelo antigo do Tripo, que não é mais usado.

## Para refazer

Monta, calcula o AO, salva o `.blend` e exporta o glb:

```bash
blender -b --python deposito_areia.py
```
