## Textura da copa da árvore anime: um cacho de folhas pequenas, cada uma de um verde, numa
## imagem só. Cada cartão da copa mostra o cacho inteiro, então as folhas ficam bem menores que
## o cartão sem mudar o número de cartões.
## Cada folha tem uma metade um pouco mais escura (dobra na nervura) e uma borda fina mais
## escura, para as folhas da mesma cor se separarem quando se cobrem.
## Rodar: blender -b --python folhas_cacho.py
import bpy, math, random
import numpy as np

OUT = "/var/mnt/HD/Godot/jogo do passaro/textures/folhas_cacho.png"
N = 512
LEAVES = 80
# Raio do disco onde nascem as folhas, em fração do cartão. A folha mais longa a partir da borda
# do disco ainda cabe no cartão (0,29 + 0,2 < 0,5).
CLUSTER_RADIUS = 0.29
# Verdes em sRGB, com o peso de cada um. A luz do jogo multiplica por cima (prop_textured).
PALETTE = [
    ((0.58, 0.86, 0.30), 3),   # verde base da árvore
    ((0.70, 0.92, 0.36), 2),   # verde-limão claro
    ((0.48, 0.77, 0.30), 3),   # verde médio
    ((0.38, 0.66, 0.33), 2),   # verde fundo
    ((0.80, 0.90, 0.38), 1),   # verde-amarelado
    ((0.42, 0.74, 0.46), 1),   # verde frio
]
FOLD_SHADE = 0.88
RIM_SHADE = 0.8
RIM_PX = 2.0

rnd = random.Random(21)
colors = [c for c, w in PALETTE for _ in range(w)]
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
xx = (xx + 0.5) / N
yy = 1.0 - (yy + 0.5) / N                      # v para cima
rgb = np.zeros((N, N, 3), np.float32)
alpha = np.zeros((N, N), np.float32)

leaves = []
for _ in range(LEAVES):
    # Base dentro de um disco; a maioria aponta para fora do centro do cacho, com desvio.
    r = CLUSTER_RADIUS * math.sqrt(rnd.random())
    a = rnd.uniform(0, 2 * math.pi)
    base = (0.5 + r * math.cos(a), 0.5 + r * math.sin(a))
    out = math.atan2(base[1] - 0.5, base[0] - 0.5) if r > 0.02 else rnd.uniform(0, 6.3)
    # Um terço aponta para qualquer lado e fecha o meio do cacho.
    angle = out + rnd.gauss(0, 0.6) if rnd.random() > 0.33 else rnd.uniform(0, 2 * math.pi)
    length = rnd.uniform(0.14, 0.2)
    leaves.append((base, angle, length, rnd.uniform(0.36, 0.46), rnd.choice(colors)))
# As de dentro do cacho primeiro: as de fora, desenhadas por cima, formam a borda.
leaves.sort(key=lambda l: math.hypot(l[0][0] - 0.5, l[0][1] - 0.5))

for (bx, by), angle, length, ratio, color in leaves:
    ca, sa = math.cos(angle), math.sin(angle)
    dx, dy = xx - bx, yy - by
    s = (dx * ca + dy * sa) / length              # 0 na base, 1 na ponta
    t = (-dx * sa + dy * ca) / length             # para o lado
    half = ratio * 0.5 * np.power(np.clip(np.sin(np.pi * np.clip(s, 0, 1) ** 0.8), 0, 1), 0.9)
    # Distância até a borda, em pixels: positivo dentro.
    inside_px = (half - np.abs(t)) * length * N
    inside_px = np.where((s > 0) & (s < 1), inside_px, -1.0)
    cover = np.clip(inside_px + 0.5, 0, 1)
    shade = np.where(t < 0, FOLD_SHADE, 1.0)
    shade = np.where(inside_px < RIM_PX, shade * RIM_SHADE, shade)
    leaf_rgb = np.array(color, np.float32)[None, None, :] * shade[..., None]
    rgb = rgb * (1 - cover[..., None]) + leaf_rgb * cover[..., None]
    alpha = np.maximum(alpha, cover)

# Fora das folhas a cor repete a vizinha, para a borda não escurecer nos mipmaps.
pix = np.ones((N, N, 4), np.float32)
pix[..., :3] = rgb
pix[..., 3] = alpha
empty = alpha < 0.5
mean = rgb[~empty].mean(axis=0)
pix[empty, :3] = mean

# Linhas de cima para baixo no Blender: a imagem é gravada com v para cima.
img = bpy.data.images.new("folhas_cacho", N, N, alpha=True)
img.colorspace_settings.name = 'sRGB'
img.pixels.foreach_set(pix[::-1].ravel())
img.filepath_raw = OUT
img.file_format = 'PNG'
img.save()
print("FOLHAS", len(leaves), "cobertura", round(float((alpha > 0.5).mean()), 3))
