# Pictures of the boot splash, built from the real Plymouth images with the script's own layout.
import os as _os
BASE = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))  # the branding/ folder
BUILD = _os.path.join(BASE, '.build')  # big PNG masters, not committed
import math, sys, numpy as np
from PIL import Image, ImageDraw, ImageFont
P = _os.path.join(BASE, 'plymouth', 'orrery') + '/'
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'  # Plymouth draws its text with the system's default sans

def frame(W, H, t, password=None, frac=0.62, msg=None):
    k = 0.5 if H < 1800 else 1
    def load(n):
        im = Image.open(P + n + '.png').convert('RGBA')
        return im if k == 1 else im.resize((int(im.width * k), int(im.height * k)), Image.LANCZOS)
    top, bot = np.array([0.043, 0.051, 0.102]), np.array([0.020, 0.024, 0.039])
    g = (top + (bot - top) * np.linspace(0, 1, H)[:, None])[:, None, :].repeat(W, 1)
    im = Image.fromarray((g * 255).astype(np.uint8)).convert('RGBA')
    box = 480 * k; cx = W / 2; cy = H * 0.42; unit = box / 200
    def put(img, x, y): im.alpha_composite(img, (int(x), int(y)))
    put(load('orbits'), cx - box / 2, cy - box / 2)
    sun = load('sun'); put(sun, cx - sun.width / 2, cy - sun.height / 2)
    a1 = t * 2 * math.pi / (50 * 14); a2 = 3.927 - t * 2 * math.pi / (50 * 24); a3 = t * 2 * math.pi / (50 * 36)
    for n, (x, y) in (('planet-1', (cx + 40 * unit * math.cos(a1), cy + 40 * unit * math.sin(a1))),
                      ('planet-2', (cx + 66 * unit * math.cos(a2), cy + 66 * unit * math.sin(a2)))):
        p = load(n); put(p, x - p.width / 2, y - p.height / 2)
    ex, ey, tc, ts = 92 * math.cos(a3), 34 * math.sin(a3), 0.9135, -0.4067
    p = load('planet-3'); put(p, cx + (ex * tc - ey * ts) * unit - p.width / 2, cy + (ex * ts + ey * tc) * unit - p.height / 2)
    w = load('wordmark'); wy = cy + box / 2 + 56 * k; put(w, cx - w.width / 2, wy); below = wy + w.height + 64 * k
    d = ImageDraw.Draw(im); f = ImageFont.truetype(FONT, int(17 * k * 2))
    if password is None:
        tr = load('progress-track'); put(tr, cx - tr.width / 2, below)
        b = load('progress-bar'); b = b.resize((max(1, int(tr.width * frac)), b.height)); put(b, cx - tr.width / 2, below)
    else:
        e = load('entry'); ey0 = below + 36 * k; put(e, cx - e.width / 2, ey0)
        lk = load('lock'); put(lk, cx - e.width / 2 + 14 * k, ey0 + (e.height - lk.height) / 2)
        txt = 'Enter the password to unlock this disk'; tw = d.textlength(txt, font=f); bb = d.textbbox((0, 0), txt, font=f)
        d.text((cx - tw / 2, ey0 - (bb[3] - bb[1]) - 14 * k - bb[1]), txt, fill=(237, 240, 247), font=f)
        bl = load('bullet')
        for i in range(min(password, 12)):
            put(bl, cx - e.width / 2 + 14 * k + lk.width + 14 * k + i * 22 * k, ey0 + (e.height - bl.height) / 2)
    if msg: d.text((48 * k, H - 72 * k), msg, fill=(153, 161, 181), font=f)
    return im.convert('RGB')

if __name__ == '__main__':
    o = _os.path.join(BASE, 'preview') + '/'; _os.makedirs(o, exist_ok=True)
    frame(1920, 1080, 300).save(o + 'splash-mock.png')
    frame(1920, 1080, 420, password=7).save(o + 'splash-mock-password.png')
    print('ok')
