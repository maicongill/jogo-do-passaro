# Chão revolvido dos depósitos

`textures/chao_deposito.png`: terra revolvida com pedrisco, pintada pelo shader do terreno
(`shaders/terrain_toon.gdshader`) embaixo e em volta dos depósitos de argila e de pedra.

Gerada por `gerar_textura.gd`. Para refazer, rode da pasta do projeto:

    godot --headless --script fontes/chao_deposito/gerar_textura.gd

Tons e quantidade de pedrinhas ficam nas constantes do começo do script.
