# Ícones dos itens

## Folha

`Ícones de Mineração e Recursos.png` é a folha com os desenhos de todos os itens, com fundo
transparente. `recortar_folha.gd` separa cada desenho em `textures/itens/<id>.png` (128×128,
fundo transparente), que `scripts/ui/item_icons.gd` usa no inventário, na hotbar, no craft e nos
avisos.

- Linha de cima: picaretas e machados de madeira, pedra, ferro e aço. Os de madeira saíram do
  jogo e não viram ícone.
- Linha de baixo: madeira, pedra, minério de ferro, barra de ferro e barra de aço.

Para rodar de novo, da raiz do projeto:

    godot --headless --script fontes/icones/recortar_folha.gd

## Imagens avulsas

`avulsos/<id>.png` são ícones em pixel art, um por arquivo, já quadrados e com fundo
transparente. Hoje: `wood`, `stone`, `plank`, `stick`, `stone_block`, `iron_ore`, `iron_bar`,
`wood_axe`, `wood_pickaxe`, `stone_axe`, `stone_pickaxe`, `iron_axe`, `iron_pickaxe`, `hammer`, `fiber`, `flint`, `clay`, `sand`,
`copper_ore` e `tin_ore` (os dois últimos são o `iron_ore` com outra cor), e `rope`, `wood_gear`
e `campfire`. `wood_axe` e `wood_pickaxe` ficaram aqui, mas os itens saíram do jogo.
`rope`, `wood_gear` e `campfire` são desenhados em código por `desenhar_avulsos.gd` (16x16);
para mudar um deles, edite o script e rode de novo, antes de `recortar_avulsos.gd`:

    godot --headless --script fontes/icones/desenhar_avulsos.gd

As avulsas valem no lugar do desenho pintado da folha: `recortar_folha.gd` pula os ids que têm imagem
avulsa. As ferramentas de aço e a barra de aço ainda usam a folha. `recortar_avulsos.gd` reduz cada um para
`textures/itens/<id>.png` (128×128) sem suavizar, para os pixels continuarem nítidos:

    godot --headless --script fontes/icones/recortar_avulsos.gd

## Item novo

Imagem avulsa: salvar em `avulsos/<id do item>.png`, rodar `recortar_avulsos.gd` e pôr o id em
`ItemIcons.TEXTURES`. Na folha: acrescentar o desenho na folha (ou numa folha nova), pôr o id na lista TOP ou BOTTOM
do script, na ordem da folha, e o id em `ItemIcons.TEXTURES`. Sem imagem, o item aparece com a
inicial do nome num círculo.
