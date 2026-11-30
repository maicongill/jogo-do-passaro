"""Monta mapa_do_jogo.html a partir de mapa_modelo.html, embutindo os ícones de textures/itens.

Rodar da raiz do projeto: python3 "mapa do jogo/gerar_mapa.py"
"""
import base64
import glob
import json
import os

PASTA = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.dirname(PASTA)

icones = {}
for caminho in sorted(glob.glob(os.path.join(RAIZ, "textures", "itens", "*.png"))):
    with open(caminho, "rb") as f:
        icones[os.path.basename(caminho)[:-4]] = "data:image/png;base64," + base64.b64encode(f.read()).decode()

with open(os.path.join(PASTA, "mapa_modelo.html"), encoding="utf-8") as f:
    modelo = f.read()
assert "/*ICONS*/{}" in modelo, "mapa_modelo.html perdeu o marcador /*ICONS*/{}"

saida = os.path.join(PASTA, "mapa_do_jogo.html")
with open(saida, "w", encoding="utf-8") as f:
    f.write(modelo.replace("/*ICONS*/{}", json.dumps(icones)))
print(f"{len(icones)} ícones, {os.path.getsize(saida)} bytes -> {saida}")
