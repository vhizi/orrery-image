# Builds Orrery's master logo files: the mark, the wordmark (text turned into outlines), lockups and app icons.
# The mark's shape is the one on the design canvas (gen/brand.py); only the third planet is moved exactly onto its orbit.
import os as _os
BASE = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))  # the branding/ folder
BUILD = _os.path.join(BASE, '.build')  # big PNG masters, not committed
import math, os, subprocess
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

OUT = _os.path.join(BASE, 'logo')
os.makedirs(OUT, exist_ok=True)

# Calm companion, the default theme
BG, C1, C2, C3, INK, DIM = '#0B0D1A', '#A9BCFF', '#C9B6FF', '#FFB38A', '#ECEFF7', '#9AA1B6'

def on_tilted(theta_deg):
    t, a = math.radians(theta_deg), math.radians(-24)
    x, y = 92 * math.cos(t), 34 * math.sin(t)
    return 100 + x * math.cos(a) - y * math.sin(a), 100 + x * math.sin(a) + y * math.cos(a)

# pick the point on the tilted orbit closest to the canvas design's (182, 64)
best = min(range(0, 360), key=lambda d: (on_tilted(d)[0] - 182) ** 2 + (on_tilted(d)[1] - 64) ** 2)
P3 = tuple(round(v, 2) for v in on_tilted(best))

def mark_body(c1, c2, c3, sun, sw=2.0, op=(0.7, 0.55, 0.6), planets=True, small=False):
    if small:  # 32 px and under: the sun, one orbit and a planet on it, so it reads as an orbit, not an eye
        import math as _m
        px, py = 100 + 64 * _m.cos(_m.radians(-40)), 100 + 64 * _m.sin(_m.radians(-40))
        return (f'<circle cx="100" cy="100" r="64" fill="none" stroke="{c1}" stroke-width="13"/>'
                f'<circle cx="100" cy="100" r="27" fill="{sun}"/>'
                f'<circle cx="{px:.1f}" cy="{py:.1f}" r="22" fill="{c3}" stroke="{BG}" stroke-width="8"/>')
    s = (f'<g fill="none" stroke-width="{sw}">'
         f'<circle cx="100" cy="100" r="40" stroke="{c1}" stroke-opacity="{op[0]}"/>'
         f'<circle cx="100" cy="100" r="66" stroke="{c2}" stroke-opacity="{op[1]}"/>'
         f'<ellipse cx="100" cy="100" rx="92" ry="34" stroke="{c3}" stroke-opacity="{op[2]}" transform="rotate(-24 100 100)"/></g>'
         f'<circle cx="100" cy="100" r="13" fill="{sun}"/>')
    if planets:
        s += (f'<circle cx="140" cy="100" r="6" fill="{c1}"/><circle cx="53.33" cy="53.33" r="8" fill="{c2}"/>'
              f'<circle cx="{P3[0]}" cy="{P3[1]}" r="5" fill="{c3}"/>')
    return s

def svg(w, h, body, vb=None):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="{vb or f"0 0 {w} {h}"}">'
            f'{body}</svg>\n')

def write(name, text):
    open(f'{OUT}/{name}', 'w').write(text)

# --- wordmark as outlines: Manrope at weight 200, spaced 0.42em, as on the boot screen ---
font = TTFont(_os.path.join(BASE, 'source', 'fonts', 'Manrope.ttf'))
font = instantiateVariableFont(font, {'wght': 200})
gs, cmap, hmtx = font.getGlyphSet(), font.getBestCmap(), font['hmtx']
upm = font['head'].unitsPerEm
cap = font['OS/2'].sCapHeight
desc = -font['hhea'].descent  # positive, for the y's tail

def word_paths(text, size, tracking_em=0.42):
    scale = size / upm
    x, parts = 0.0, []
    for ch in text:
        g = cmap[ord(ch)]
        pen = SVGPathPen(gs)
        gs[g].draw(TransformPen(pen, (scale, 0, 0, -scale, x, 0)))
        parts.append(pen.getCommands())
        x += hmtx[g][0] * scale + tracking_em * size
    width = x - tracking_em * size  # no tracking after the last letter
    return ' '.join(parts), width, cap * scale, desc * scale

d, ww, ch, de = word_paths('Orrery', 100)
pad = 4
for n, col in (('orrery-wordmark.svg', INK), ('orrery-wordmark-dark.svg', BG)):
    write(n, svg(round(ww + 2 * pad), round(ch + de + 2 * pad),
          f'<path transform="translate({pad} {ch + pad})" fill="{col}" d="{d}"/>'))

# --- the mark ---
write('orrery-mark.svg', svg(200, 200, mark_body(C1, C2, C3, '#FFFFFF')))
write('orrery-mark-on-light.svg', svg(200, 200, mark_body('#4A5BB8', '#7A5CC9', '#D9773F', BG, op=(1, 1, 1))))
write('orrery-mark-mono.svg', svg(200, 200, mark_body('#FFFFFF', '#FFFFFF', '#FFFFFF', '#FFFFFF', sw=3, op=(0.9, 0.75, 0.8))))
write('orrery-mark-symbolic.svg', svg(16, 16, mark_body('currentColor', 'currentColor', 'currentColor', 'currentColor', small=True)
      .replace('stroke-width="13"', 'stroke-width="13" stroke-linecap="round"'), vb='0 0 200 200'))

# --- lockups: mark beside the wordmark, and mark above it ---
def lockup(h_mark, text_size, colour, sun, horizontal=True, c=(C1, C2, C3), op=(0.7, 0.55, 0.6)):
    d, w, chh, de = word_paths('Orrery', text_size)
    k = h_mark / 200
    m = f'<g transform="scale({k})">{mark_body(*c, sun, sw=2 / k ** 0.5, op=op)}</g>'
    if horizontal:
        gap = h_mark * 0.28
        W, H = h_mark + gap + w, h_mark
        t = f'<path fill="{colour}" transform="translate({h_mark + gap} {H / 2 + chh / 2})" d="{d}"/>'
    else:
        gap = h_mark * 0.22
        W, H = max(h_mark, w), h_mark + gap + chh + de
        m = f'<g transform="translate({(W - h_mark) / 2} 0)">{m}</g>'
        t = f'<path fill="{colour}" transform="translate({(W - w) / 2} {h_mark + gap + chh})" d="{d}"/>'
    return svg(round(W), round(H), m + t)

write('orrery-lockup-horizontal.svg', lockup(120, 64, INK, '#FFFFFF'))
write('orrery-lockup-stacked.svg', lockup(200, 64, INK, '#FFFFFF', horizontal=False))
write('orrery-lockup-horizontal-on-light.svg', lockup(120, 64, BG, BG, c=('#4A5BB8', '#7A5CC9', '#D9773F'), op=(1, 1, 1)))

# --- app icon: the mark on a deep rounded tile; under 48 px it uses the simplified mark ---
def icon(size):
    small = size <= 32
    r = 0.22 * 512
    sw = 2.6 if size >= 128 else 6  # thicker lines once the icon is small
    inner = mark_body(C1, C2, C3, '#FFFFFF', sw=sw, op=(0.95, 0.85, 0.95), small=small)
    k = 0.78 if not small else 0.86
    body = (f'<defs><radialGradient id="g" cx="50%" cy="42%" r="70%"><stop offset="0" stop-color="#1C2242"/>'
            f'<stop offset="1" stop-color="{BG}"/></radialGradient></defs>'
            f'<rect width="512" height="512" rx="{r}" fill="url(#g)"/>'
            f'<g transform="translate({256 - 100 * 512 / 200 * k} {256 - 100 * 512 / 200 * k}) scale({512 / 200 * k})">{inner}</g>')
    return svg(size, size, body, vb='0 0 512 512')

write('orrery-icon.svg', icon(512))
write('orrery-icon-small.svg', icon(32))
os.makedirs(f'{OUT}/png', exist_ok=True)
import cairosvg  # noqa: E402  (installed below if missing)
for s in (16, 22, 24, 32, 48, 64, 128, 256, 512):
    src = icon(s)
    cairosvg.svg2png(bytestring=src.encode(), write_to=f'{OUT}/png/orrery-icon-{s}.png', output_width=s, output_height=s)
for n, w in (('orrery-lockup-horizontal', 1200), ('orrery-mark', 512), ('orrery-mark-mono', 512)):
    cairosvg.svg2png(url=f'{OUT}/{n}.svg', write_to=f'{OUT}/png/{n}.png', output_width=w)
print('third planet', P3, 'theta', best)
print(sorted(os.listdir(OUT)), sorted(os.listdir(OUT + '/png')))
