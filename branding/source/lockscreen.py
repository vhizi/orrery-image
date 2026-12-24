# The lock screen and the mark, in every Orrery theme.
#
#   python3 lockscreen.py [--fonts DIR]
#
# Writes:
#   logo/themes/orrery-mark-<id>.svg          the mark in each theme's colours (start button, Helm, About, lock screen)
#   preview/lockscreen/<id>.png               the lock screen design for each theme, 1920x1080, asking for the password
#   preview/lockscreen/calm-idle.png          Calm companion before a key is pressed: clock only
#   preview/lockscreen/all-themes.jpg         all 14 side by side
#   kde/lockscreen-theme/<id>.json            the values the lock screen's QML reads for each theme
#
# The pictures are the design. KDE's lock screen itself is QML that runs inside the screen locker, so it is built and
# tested in a virtual machine from these designs (see README, "Lock screen").
# Fonts come from branding/fonts; IBM Plex Mono and JetBrains Mono come from Fedora, so give --fonts a folder holding
# IBMPlexMono-Light.ttf and JetBrainsMono.ttf (the variable one) to draw those themes with their real fonts.
import json, math, os, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
THEMES = json.load(open(os.path.join(BASE, 'source', 'themes.json')))['themes']
EXTRA = sys.argv[sys.argv.index('--fonts') + 1] if '--fonts' in sys.argv else None
W, H = 1920, 1080

FONT_FILES = {
    'Manrope': 'source/fonts/Manrope.ttf', 'Sora': 'fonts/Sora[wght].ttf', 'Outfit': 'fonts/Outfit[wght].ttf',
    'Space Grotesk': 'fonts/SpaceGrotesk[wght].ttf', 'Space Mono': 'fonts/SpaceMono-Regular.ttf',
    'Inter Tight': 'fonts/InterTight[wght].ttf', 'Share Tech Mono': 'fonts/ShareTechMono-Regular.ttf',
    'IBM Plex Mono': 'IBMPlexMono-Light.ttf', 'JetBrains Mono': 'JetBrainsMono.ttf',
}

def font(name, size, weight):
    rel = FONT_FILES.get(name)
    path = None
    if rel and rel.endswith(('Mono-Light.ttf', 'JetBrainsMono.ttf')):
        path = os.path.join(EXTRA, rel) if EXTRA else None
    elif rel:
        path = os.path.join(BASE, rel)
    if not path or not os.path.exists(path):
        path = os.path.join(BASE, 'source', 'fonts', 'Manrope.ttf')  # stand-in, said in the report
    f = ImageFont.truetype(path, size)
    try:
        axes = f.get_variation_axes()
        f.set_variation_by_axes([max(a['minimum'], min(a['maximum'], weight)) if a['name'] in (b'Weight', 'Weight')
                                 else a['default'] for a in axes])
    except Exception:
        pass
    return f

def first(css):
    return css.split(',')[0].strip().strip("'\"")

def rgb(h, a=255):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (a,)

def parse(c):  # '#RRGGBB' or 'rgba(r,g,b,a)'
    if c.startswith('rgba'):
        r, g, b, a = [float(v) for v in c[5:-1].split(',')]
        return (int(r), int(g), int(b), int(a * 255))
    return rgb(c)

def lum(h):
    r, g, b = rgb(h)[:3]
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255

# ---------- the mark ----------
def on_tilted(theta):
    a, r = math.radians(theta), math.radians(-24)
    x, y = 92 * math.cos(a), 34 * math.sin(a)
    return 100 + x * math.cos(r) - y * math.sin(r), 100 + x * math.sin(r) + y * math.cos(r)

P3 = on_tilted(min(range(360), key=lambda d: (on_tilted(d)[0] - 182) ** 2 + (on_tilted(d)[1] - 64) ** 2))

def mark_colours(t):
    acc = t['colours']['accents']
    light = lum(t['colours']['background']) > 0.5
    return acc[0], acc[3], acc[1], (t['colours']['text'] if light else '#FFFFFF')

def mark_svg(t, size=200):
    c1, c2, c3, sun = mark_colours(t)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 200 200">'
            f'<g fill="none" stroke-width="2">'
            f'<circle cx="100" cy="100" r="40" stroke="{c1}" stroke-opacity="0.7"/>'
            f'<circle cx="100" cy="100" r="66" stroke="{c2}" stroke-opacity="0.55"/>'
            f'<ellipse cx="100" cy="100" rx="92" ry="34" stroke="{c3}" stroke-opacity="0.6" transform="rotate(-24 100 100)"/></g>'
            f'<circle cx="100" cy="100" r="13" fill="{sun}"/>'
            f'<circle cx="140" cy="100" r="6" fill="{c1}"/><circle cx="53.33" cy="53.33" r="8" fill="{c2}"/>'
            f'<circle cx="{P3[0]:.2f}" cy="{P3[1]:.2f}" r="5" fill="{c3}"/></svg>\n')

def draw_mark(img, cx, cy, size, t):
    """The mark drawn straight onto a picture, 4x oversampled for smooth edges."""
    c1, c2, c3, sun = mark_colours(t)
    k = 4
    s = size * k
    m = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(m)
    u = s / 200
    lw = max(2, round(2 * u))
    def ring(r, col, op):
        d.ellipse([(100 - r) * u, (100 - r) * u, (100 + r) * u, (100 + r) * u], outline=rgb(col, int(255 * op)), width=lw)
    ring(40, c1, 0.7); ring(66, c2, 0.55)
    pts = [on_tilted(a) for a in range(0, 361, 2)]
    d.line([(x * u, y * u) for x, y in pts], fill=rgb(c3, int(255 * 0.6)), width=lw)
    for (x, y, r, col) in [(100, 100, 13, sun), (140, 100, 6, c1), (53.33, 53.33, 8, c2), (P3[0], P3[1], 5, c3)]:
        d.ellipse([(x - r) * u, (y - r) * u, (x + r) * u, (y + r) * u], fill=rgb(col))
    m = m.resize((size, size), Image.LANCZOS)
    img.alpha_composite(m, (int(cx - size / 2), int(cy - size / 2)))

# ---------- the lock screen ----------
def theme_values(t):
    c, ty, sh = t['colours'], t['type'], t['shape']
    light = lum(c['background']) > 0.5
    radius = 26 if sh.get('button') == 'pill' else min(int(sh.get('corner_radius_px', 8)), 26)
    return {
        'id': t['id'], 'name': t['name'], 'light': light,
        'background': c['background'], 'text': c['text'], 'dim_text': c['dim_text'],
        'surface': c['surface'], 'line': c['line'], 'accent': c['accents'][0], 'alert': c['alert'],
        'display_font': first(ty['display']), 'display_weight': ty.get('display_weight', 300),
        'body_font': first(ty['body']), 'upper_case': ty.get('case') == 'upper',
        'letter_spacing_em': float(str(ty.get('letter_spacing', '0')).replace('em', '') or 0),
        'radius': radius, 'glow': float(sh.get('glow', 0) or 0),
        'dim_wallpaper': 0.35 if light else 0.5,
        'wallpaper': t['wallpaper']['file_stem'],
    }

def spaced(draw, xy, text, f, fill, spacing_px, anchor_centre=True):
    """Draws text with letter spacing; centred on xy[0] if anchor_centre."""
    widths = [draw.textlength(ch, font=f) for ch in text]
    total = sum(widths) + spacing_px * (len(text) - 1)
    x = xy[0] - total / 2 if anchor_centre else xy[0]
    for ch, w in zip(text, widths):
        draw.text((x, xy[1]), ch, font=f, fill=fill)
        x += w + spacing_px
    return total

def lock(t, asking=True, name='Harvey'):
    v = theme_values(t)
    up = (lambda s: s.upper()) if v['upper_case'] else (lambda s: s)
    wp = Image.open(os.path.join(BASE, 'wallpapers', f"{v['wallpaper']}-1920x1080.jpg")).convert('RGBA')
    veil = Image.new('RGBA', (W, H), rgb(v['background'], int(255 * v['dim_wallpaper'])))
    img = Image.alpha_composite(wp, veil)
    if asking:  # the sky softens a little while the password is asked for, so the form reads first
        img = Image.alpha_composite(img.filter(ImageFilter.GaussianBlur(6)), Image.new('RGBA', (W, H), rgb(v['background'], 40)))
    d = ImageDraw.Draw(img)
    text, dim, accent = rgb(v['text']), rgb(v['dim_text']), rgb(v['accent'])

    # the mark, small, top left
    draw_mark(img, 72, 72, 44, t)

    # clock and date
    clock = font(v['display_font'], 168 if not asking else 132, v['display_weight'])
    cy = H * (0.36 if not asking else 0.27)
    ls = v['letter_spacing_em'] * clock.size
    spaced(d, (W / 2, cy - clock.size * 0.62), '16:47', clock, text, ls)
    date = font(v['body_font'], 30, 400)
    spaced(d, (W / 2, cy + clock.size * 0.68), up('Wednesday 23 December'), date, dim, v['letter_spacing_em'] * 30)

    if asking:
        # who
        ay = H * 0.555
        av = 84
        layer = Image.new('RGBA', (W, H), (0, 0, 0, 0)); ld = ImageDraw.Draw(layer)
        sf = parse(v['surface']); sf = sf[:3] + (max(sf[3], 40),)
        ld.ellipse([W / 2 - av / 2, ay - av / 2, W / 2 + av / 2, ay + av / 2], fill=sf, outline=parse(v['line']), width=2)
        img.alpha_composite(layer); d = ImageDraw.Draw(img)
        ini = font(v['display_font'], 38, 500)
        d.text((W / 2, ay), name[0], font=ini, fill=text, anchor='mm')
        nm = font(v['body_font'], 26, 500)
        d.text((W / 2, ay + av / 2 + 30), up(name), font=nm, fill=text, anchor='mm')
        # the password box
        bw, bh = 420, 56
        bx, by = W / 2 - bw / 2, ay + av / 2 + 70
        if v['glow'] and not v['light']:
            g = Image.new('RGBA', (W, H), (0, 0, 0, 0))
            ImageDraw.Draw(g).rounded_rectangle([bx - 4, by - 4, bx + bw + 4, by + bh + 4], v['radius'] + 4, fill=rgb(v['accent'], int(90 * v['glow'])))
            img.alpha_composite(g.filter(ImageFilter.GaussianBlur(14)))
            d = ImageDraw.Draw(img)
        field = rgb(v['background'], 150) if not v['light'] else (255, 255, 255, 190)
        layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(layer).rounded_rectangle([bx, by, bx + bw, by + bh], v['radius'], fill=field, outline=accent, width=2)
        img.alpha_composite(layer); d = ImageDraw.Draw(img)
        dots = 8
        for i in range(dots):
            x = bx + 26 + i * 20
            d.ellipse([x - 5, by + bh / 2 - 5, x + 5, by + bh / 2 + 5], fill=text)
        # the unlock button, inside the box on the right
        r = bh / 2 - 7
        cx, cyb = bx + bw - bh / 2, by + bh / 2
        if v['radius'] >= 20:
            d.ellipse([cx - r, cyb - r, cx + r, cyb + r], fill=accent)
        else:
            d.rounded_rectangle([cx - r, cyb - r, cx + r, cyb + r], max(2, v['radius'] // 2), fill=accent)
        arrow = rgb(v['background'])
        d.line([(cx - 8, cyb), (cx + 7, cyb)], fill=arrow, width=3)
        d.line([(cx + 1, cyb - 7), (cx + 8, cyb), (cx + 1, cyb + 7)], fill=arrow, width=3)
        # caps lock or wrong password line sits here when needed
        hint = font(v['body_font'], 20, 400)
        d.text((W / 2, by + bh + 34), up('Caps Lock is on'), font=hint, fill=rgb(v['alert']), anchor='mm')
        # actions
        act = font(v['body_font'], 20, 500)
        labels = [up(s) for s in ('Sleep', 'Switch user', 'Keyboard: English (UK)')]
        gap = 56
        widths = [d.textlength(s, font=act) for s in labels]
        x = W / 2 - (sum(widths) + gap * (len(labels) - 1)) / 2
        for s, wdt in zip(labels, widths):
            d.text((x, H - 70), s, font=act, fill=dim)
            x += wdt + gap
    else:
        hint = font(v['body_font'], 22, 400)
        d.text((W / 2, H - 80), up('Press any key to unlock'), font=hint, fill=dim, anchor='mm')
    return img.convert('RGB'), v

def main():
    marks = os.path.join(BASE, 'logo', 'themes'); os.makedirs(marks, exist_ok=True)
    prev = os.path.join(BASE, 'preview', 'lockscreen'); os.makedirs(prev, exist_ok=True)
    vals = os.path.join(BASE, 'kde', 'lockscreen-theme'); os.makedirs(vals, exist_ok=True)
    shots = []
    for t in THEMES:
        open(os.path.join(marks, f'orrery-mark-{t["id"]}.svg'), 'w').write(mark_svg(t))
        img, v = lock(t)
        img.save(os.path.join(prev, f'{t["id"]}.png'))
        json.dump(v, open(os.path.join(vals, f'{t["id"]}.json'), 'w'), indent=2)
        shots.append((t['id'], img))
    idle, _ = lock(THEMES[0], asking=False)
    idle.save(os.path.join(prev, 'calm-idle.png'))
    cols, tw, th = 4, 480, 270
    sheet = Image.new('RGB', (cols * tw, math.ceil(len(shots) / cols) * th), (0, 0, 0))
    for i, (tid, im) in enumerate(shots):
        sheet.paste(im.resize((tw, th), Image.LANCZOS), ((i % cols) * tw, (i // cols) * th))
    sheet.save(os.path.join(prev, 'all-themes.jpg'), quality=88)
    missing = sorted({first(t['type']['body']) for t in THEMES} | {first(t['type']['display']) for t in THEMES})
    if not EXTRA:
        print('IBM Plex Mono and JetBrains Mono drawn with Manrope: give --fonts for the real ones')
    print('wrote', len(shots), 'lock screens and marks')

if __name__ == '__main__':
    main()
