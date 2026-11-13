# Ícones dos itens

`Ícones de Mineração e Recursos.png` é a folha com os desenhos de todos os itens, com fundo
transparente. `recortar_folha.gd` separa cada desenho em `textures/itens/<id>.png` (128×128,
fundo transparente), que `scripts/ui/item_icons.gd` usa no inventário, na hotbar, no craft e nos
avisos.

- Linha de cima: picaretas e machados de madeira, pedra, ferro e aço.
- Linha de baixo: madeira, pedra, minério de ferro, barra de ferro e barra de aço.

Para rodar de novo, da raiz do projeto:

    godot --headless --script fontes/icones/recortar_folha.gd

Item novo: acrescentar o desenho na folha (ou numa folha nova), pôr o id na lista TOP ou BOTTOM
do script, na ordem da folha, e o id em `ItemIcons.TEXTURES`. Sem imagem, o item aparece com a
inicial do nome num círculo.
