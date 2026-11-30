# Mapa do jogo

Página com tudo o que já está no jogo: ciclo, itens e receitas, mundo, coleta, construção,
quero-quero, telas e pontas soltas. Publicada em
https://claude.ai/artifact/LS4P5rYtMmAxvhnG5BK4hq (privada, do usuário).

Ela mostra só o que está no código, não o que está planejado.

## Arquivos
- `mapa_modelo.html`: a página. Os dados ficam no `<script>`: `ITEMS`, `PIECES`, `RECIPES`,
  `GAME_RECIPES`, `SOURCES`, `BIOMES`, `HARVEST`, `PIECE_GROUPS`, `ISSUES`. O texto das seções
  (Mundo, Construção, Quero-quero, Telas) fica no HTML.
- `gerar_mapa.py`: embute os ícones de `textures/itens` e grava `mapa_do_jogo.html` (fora do git).

## Atualizar (a cada commit, pela sessão commit)
1. Ver o que mudou no código desde a última atualização (a linha "retrato do código em …, commit …"
   no topo da página diz qual foi).
2. Acertar os dados conforme as fontes:
   - itens: `scripts/items/items.gd`
   - receitas e estações: `scripts/items/crafting.gd`
   - coleta (golpes, ferramenta, o que solta): `scripts/items/harvester.gd`
   - onde cada recurso nasce: `ChunkBuilder` (as `chances[Prop.…]`)
   - peças e custos: `scripts/building/build_pieces.gd`
   - telas, mob, mundo: os comentários do topo de cada script em `scripts/`
3. Revisar as pontas soltas e as contagens do topo (`counts`); trocar a data e o commit do topo.
4. Rodar `python3 "mapa do jogo/gerar_mapa.py"` e publicar `mapa do jogo/mapa_do_jogo.html` no
   mesmo link (Artifact com `url` acima; ler o artifact antes, se a sessão ainda não o leu).
5. Incluir `mapa_modelo.html` no commit.
