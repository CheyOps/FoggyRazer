#!/usr/bin/env python3
"""Everything Foggy Cliff shows, made from the two pictures in art/ (the project owner's own):
art/logo-scene.png (logo) and art/wallpaper.png (desktop). Needs Pillow, numpy, scipy."""
import base64, io, struct
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd
H = Path(__file__).resolve().parent; OUT = H / "out"; OUT.mkdir(exist_ok=True)
P = np.asarray(Image.open(H / "art/logo-scene.png").convert("RGB"), np.float32); h, w = P.shape[:2]; K = w / 1568
yy, xx = np.mgrid[0:h, 0:w].astype(np.float32) / K
box = lambda x0, y0, x1, y1: (xx > x0) & (xx < x1) & (yy > y0) & (yy < y1)

# 1. lift the controller and the words off the scene, and fill the holes from their surroundings
pad, words = box(676, 384, 882, 492), box(415, 508, 1155, 626)
ink = (P[..., 2] > 118) & (pad | words)
hole = nd.binary_dilation(ink, iterations=7)
BG = P.copy(); idx = nd.distance_transform_edt(hole, return_distances=False, return_indices=True); BG[hole] = P[tuple(idx)][hole]
for _ in range(400): BG[hole] = nd.uniform_filter(BG, (5, 5, 0))[hole]
BG[hole] += np.random.default_rng(1).normal(0, 1, BG.shape)[hole]
A = np.clip((P[..., 2] - BG[..., 2] - 12) / np.maximum(150 - BG[..., 2], 60), 0, 1) * hole
# ink colour: nearest fully inked pixel, so soft edges don't carry the dark background with them
solid = nd.binary_erosion(A > .98, iterations=1); near = nd.distance_transform_edt(~solid, return_distances=False, return_indices=True)
INK = P[tuple(near)]
cut = Image.fromarray(np.dstack([INK, A * 255]).clip(0, 255).astype(np.uint8), "RGBA")
scale = lambda x0, y0, x1, y1: tuple(int(v * K) for v in (x0, y0, x1, y1))
def svg(im, name):
    b = io.BytesIO(); im.save(b, "PNG", optimize=True)
    (OUT / name).write_text(f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 {im.width} {im.height}">'
        f'<image width="{im.width}" height="{im.height}" xlink:href="data:image/png;base64,{base64.b64encode(b.getvalue()).decode()}"/></svg>\n')
logo = cut.crop(scale(415, 384, 1155, 626)); logo.save(OUT / "logo.png"); svg(logo, "logo.svg")

# 2. app icon: moon, cliff and controller, without the words
noword = np.where(words[..., None], BG, P); s = Image.fromarray(noword.clip(0, 255).astype(np.uint8)).crop(scale(564, 100, 994, 530)).resize((512, 512), Image.LANCZOS).convert("RGBA")
m = Image.new("L", (2048, 2048)); ImageDraw.Draw(m).rounded_rectangle((0, 0, 2047, 2047), 420, fill=255); s.putalpha(m.resize((512, 512), Image.LANCZOS))
s.save(OUT / "icon-512.png"); s.resize((256, 256), Image.LANCZOS).save(OUT / "icon-256.png"); svg(s.resize((256, 256), Image.LANCZOS), "icon.svg")
# the same idea with three shapes, for the menu button and other tiny places
(OUT / "mark.svg").write_text('''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs>
<linearGradient id="a" x1="0" y1="1" x2="1" y2="0"><stop offset="0" stop-color="#6D4AE8"/><stop offset="1" stop-color="#D3C1FF"/></linearGradient>
<linearGradient id="b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#E4E2FF"/><stop offset="1" stop-color="#8A7BE8"/></linearGradient></defs>
<path fill="url(#a)" d="M7 38 A25 25 0 1 1 56 33 L51 31.500 A21.500 21.500 0 1 0 7 38 Z"/>
<path fill="url(#b)" d="M4 56 L14 46 L20 44 L27 31 L38 31.500 L41 24 L44 32.500 L46 33 L48.500 27.500 L51 35.500 L61 46 L61 56 Z"/></svg>
''')

# 3. wallpaper
W = Image.open(H / "art/wallpaper.png").convert("RGB").resize((3840, 2161), Image.LANCZOS).crop((0, 0, 3840, 2160)); W.save(OUT / "wallpaper.jpg", quality=92, subsampling=0)

# 4. the moving picture's data: scene without and with the words, and how much each pixel belongs to the moon's glow
r = np.hypot(xx - 781, yy - 330); lum = P.max(2) / 255
glow = np.exp(-((r - 198) / 26) ** 2) * np.clip((306 - yy) / 40, 0, 1) + .55 * np.exp(-(((xx - 850) / 130) ** 2 + ((yy - 245) / 60) ** 2))
glow = np.clip(glow * np.clip((lum - .12) * 1.6, 0, 1), 0, 1)
Y = int(66 * K); FW, FH = 1672, 752
Z = np.random.default_rng(2)
q = lambda a: a[Y:Y + FH, :FW].clip(0, 255).astype(np.uint8)
(OUT / "scene.bin").write_bytes(b"FCS1" + struct.pack("<II", FW, FH) + q(BG).tobytes() + q(P).tobytes() + q(nd.gaussian_filter(glow, 1.5) * 255).tobytes())
Image.fromarray(q(P)).save(OUT / "scene.jpg", quality=93, subsampling=0)
Image.fromarray(P.astype(np.uint8)).resize((1280, 720), Image.LANCZOS).crop((0, 30, 1280, 670)).save(OUT / "social-1280x640.png")
