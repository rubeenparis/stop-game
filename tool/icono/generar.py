"""T-051: genera los iconos de Android a partir de tool/icono/original.jpg.

Uso: python tool/icono/generar.py   (necesita Pillow y numpy)
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

AQUI = Path(__file__).parent
RES = AQUI.parents[1] / "android/app/src/main/res"
DENSIDADES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
RADIO = 205  # radio de las esquinas de la imagen original
IMAGEN_DP = 78  # tamaño de la imagen dentro del lienzo adaptativo de 108 dp

orig = Image.open(AQUI / "original.jpg").convert("RGB")
N = orig.width
px = np.asarray(orig).astype(float)

# Esquinas redondeadas (con margen para no arrastrar el borde blanco).
def esquinas(margen):
    m = Image.new("L", (N * 2, N * 2), 0)
    ImageDraw.Draw(m).rounded_rectangle(
        (margen * 2, margen * 2, (N - margen) * 2 - 1, (N - margen) * 2 - 1),
        RADIO * 2, fill=255)
    return m.resize((N, N), Image.LANCZOS)

# Degradado azul: ajuste cuadrático sobre los píxeles de fondo, lejos de la señal.
yy, xx = np.mgrid[0:N, 0:N]
u, v = xx / N - 0.5, yy / N - 0.5
fondo = (np.asarray(esquinas(12)) == 255) & (np.hypot(u, v) > 0.47)
def base(u, v):
    return np.stack([np.ones_like(u), u, v, u * u, u * v, v * v], -1)
coef, *_ = np.linalg.lstsq(base(u[fondo], v[fondo]), px[fondo], rcond=None)

L = round(N * 108 / IMAGEN_DP)  # lienzo adaptativo en píxeles de la original
o = (L - N) // 2
yy, xx = np.mgrid[0:L, 0:L]
gu = np.clip((xx - o) / N - 0.5, -0.5, 0.5)
gv = np.clip((yy - o) / N - 0.5, -0.5, 0.5)
degradado = Image.fromarray(np.clip(base(gu, gv) @ coef, 0, 255).astype("uint8"))

completo = degradado.copy()
suave = esquinas(24).filter(ImageFilter.GaussianBlur(9))
completo.paste(orig, (o, o), suave)

# Icono monocromo (iconos temáticos): lo rojo opaco, letras y filete calados.
rojo = np.clip((px[..., 0] - px[..., 2] - 40) / 80, 0, 1) * 255
mono = Image.new("RGBA", (L, L), (255, 255, 255, 0))
alfa = Image.new("L", (L, L), 0)
alfa.paste(Image.fromarray(rojo.astype("uint8")), (o, o))
mono.putalpha(alfa)

clasico = orig.convert("RGBA")
clasico.putalpha(esquinas(3))

for nombre, f in DENSIDADES.items():
    d = RES / f"mipmap-{nombre}"
    a = (round(108 * f),) * 2
    degradado.resize(a, Image.LANCZOS).save(d / "ic_launcher_background.png")
    completo.resize(a, Image.LANCZOS).save(d / "ic_launcher_foreground.png")
    mono.resize(a, Image.LANCZOS).save(d / "ic_launcher_monochrome.png")
    clasico.resize((round(48 * f),) * 2, Image.LANCZOS).save(d / "ic_launcher.png")

v26 = RES / "mipmap-anydpi-v26"
v26.mkdir(exist_ok=True)
(v26 / "ic_launcher.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
""", encoding="utf-8")

# Vista previa: círculo, cuadrado redondeado, temático y clásico.
T = 432
vis = lambda im: im.crop((L // 6, L // 6, L - L // 6, L - L // 6)).resize((T, T), Image.LANCZOS)
def recorte(im, r):
    m = Image.new("L", (T * 2, T * 2), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, T * 2 - 1, T * 2 - 1), r * 2, fill=255)
    im = im.convert("RGBA"); im.putalpha(m.resize((T, T), Image.LANCZOS)); return im
tema = Image.new("RGBA", (T, T), (215, 227, 255, 255))
tinta = Image.new("RGBA", (T, T), (27, 56, 110, 255)); tinta.putalpha(vis(mono).getchannel("A"))
tema.alpha_composite(tinta)
previa = Image.new("RGBA", (T * 4 + 100, T + 40), (235, 235, 235, 255))
for i, im in enumerate([recorte(vis(completo), T // 2), recorte(vis(completo), 110),
                        recorte(tema, T // 2), clasico.resize((T, T), Image.LANCZOS)]):
    previa.alpha_composite(im, (20 + i * (T + 20), 20))
(AQUI.parents[1] / "build").mkdir(exist_ok=True)
previa.convert("RGB").save(AQUI.parents[1] / "build/icono_previa.png")
