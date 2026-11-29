# Estações de trabalho: bancada geral, mesa de corte e fornalha

Três estações do mapa de itens, feitas a partir da referência do usuário (a bigorna ficou de
fora). Estilo das pedras e depósitos: faces planas, chanfro nas peças, uma cor por nó e AO na
cor de vértice.

| Arquivo | Estação | Triângulos | Tamanho (largura × fundo × altura) |
|---|---|---|---|
| `models/bancada_geral.glb` | Bancada geral: tampo de tábuas, pano, marreta, martelo, caixote e balde com formões | 1.908 | 2,3 × 1,0 × 1,6 m (tampo a 1,0 m) |
| `models/mesa_de_corte.glb` | Mesa de corte: disco de serra, eixo, volante de manivela, tábua e pilha de tábuas | 2.228 | 3,1 × 1,3 × 1,55 m (tampo a 0,95 m) |
| `models/fornalha.glb` | Fornalha: corpo de pedra afinando até a chaminé, boca em arco com fogo e grade, viga, degraus, barril e monte de carvão, tenaz | 6.824 | 3,1 × 2,2 × 3,65 m |

## Nós e cores

Cada nó é uma cor: `<Prefixo>_<Cor>`, com o prefixo `Bancada`, `MesaCorte` ou `Fornalha`. A cor
fica no material (sRGB):

| Cor | sRGB | Onde |
|---|---|---|
| `Madeira` | (0,66; 0,42; 0,24) | tampos, pernas, barril, viga |
| `MadeiraEscura` | (0,47; 0,29; 0,17) | travessas, cabos, caixote |
| `MadeiraClara` | (0,86; 0,68; 0,42) | tábuas da mesa de corte |
| `Ferro` | (0,44; 0,46; 0,50) | cantoneiras, ferramentas, disco, volante, grade |
| `Pano` | (0,88; 0,80; 0,60) | pano da bancada |
| `Pedra` / `PedraEscura` | (0,62; 0,60; 0,58) / (0,45; 0,43; 0,42) | blocos da fornalha |
| `Fundo` | (0,16; 0,11; 0,10) | dentro da boca, da chaminé e a fenda da serra |
| `Carvao` | (0,22; 0,22; 0,25) | carvão |
| `Fogo` / `Chama` | (1,0; 0,56; 0,12) / (1,0; 0,86; 0,36) | fogo da fornalha, sem AO (é a luz dela) |

## Posição

- **y = 0 é o chão** e o centro da base fica na origem. Só a base de pedra da fornalha desce
  até -0,03 m.
- **A frente olha para -Z no Godot** (+Y no Blender), como as peças da construção: a boca da
  fornalha, o pano da bancada e o lado da tábua na mesa de corte.
- O lado esquerdo de quem olha a frente é +X no Godot: o barril da fornalha e a marreta da
  bancada ficam ali, e a manivela da mesa de corte fica na ponta -X, à direita.

## No jogo

- Montagem como os outros objetos do Blender: `PropMeshes._merged(scene, "Fornalha_*", 3.651,
  Color.WHITE)` (a bancada é `"Bancada_*"` com 1,612 e a mesa de corte, `"MesaCorte_*"` com
  1,549). A altura é o topo real, então a escala fica 1. Testado assim, com o `prop_toon`.
- **Normais:** planas, uma por face.
- **`COLOR`:** AO por face, em cinza; `_merged` multiplica a cor do material por ele.
- O fogo não brilha sozinho: é só cor clara. Brilho ou partícula ficam com a sessão Efeito Visual.

## Para refazer

Monta cada estação, calcula o AO (com um chão provisório, que sai antes de salvar), salva o
`.blend`, exporta o glb e renderiza `previa_<nome>.png` em Workbench. `previa_godot.png` é a foto das três no Godot, montadas
como acima:

```bash
blender -b --python estacoes_anime.py
```

O Blender da Steam fica em `~/.local/share/Steam/steamapps/common/Blender/blender`.
