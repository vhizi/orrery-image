# Orrery wallpapers for all 14 themes. Each keeps the orrery on the right, so the desktop side stays quiet, and
# draws it in that theme's own manner: glow or none, ink on paper, misregistered inks, scanlines, grids, particles.
# Colours come from the design canvas's theme table (gen/found.py).
import os as _os
BASE = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))  # the branding/ folder
BUILD = _os.path.join(BASE, '.build')  # big PNG masters, not committed
import math, os, sys
import numpy as np, cv2, cairocffi as cairo

W, H = 3840, 2160
OUT = _os.path.join(BUILD, 'wallpapers')
os.makedirs(OUT, exist_ok=True)

def rgb(h):
    h = h.lstrip('#'); return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255

def c01(h): return tuple(float(v) for v in rgb(h))

# style keys: glow (0..2), lw (line width at 4K), stars, tex (extra texture), ink (light theme, drawn as ink on paper)
THEMES = {
    'calm-companion':      dict(n='Calm companion', grp='Launch five', bg='#0B0D1A', c=('#A9BCFF', '#C9B6FF', '#FFB38A', '#8FE3C7'), sun='#FFFFFF', glow=1.0, lw=3, stars=520,
                                wash=[(0.74, 0.44, 0.55, '#2A3570', 0.9), (0.15, 0.95, 0.6, '#1B1638', 0.6), (0.95, 0.05, 0.4, '#2B2148', 0.5)]),
    'spectrum-holo':       dict(n='Spectrum holo', grp='Launch five', bg='#03050A', c=('#4DE8FF', '#7C6CFF', '#FF4FD8', '#FFB443'), sun='#EAF4FF', glow=1.3, lw=3, stars=520, tex=['scan-soft'], spectrum=True,
                                wash=[(0.74, 0.44, 0.5, '#12345A', 0.8), (0.9, 0.9, 0.45, '#3A1050', 0.55), (0.1, 0.1, 0.5, '#0B1A33', 0.5)]),
    'tactical-bridge':     dict(n='Tactical bridge', grp='Launch five', bg='#0C1112', c=('#57E3B0', '#7FB7FF', '#FF6B4A', '#F2C14E'), sun='#D6EFE6', glow=0.3, lw=3, stars=300, tex=['grid'], ticks=True, dashed=True,
                                wash=[(0.74, 0.44, 0.6, '#14302A', 0.7), (0.1, 0.9, 0.5, '#0F1A1C', 0.5)]),
    'aurora-glass':        dict(n='Aurora glass', grp='Launch five', bg='#07060F', c=('#8EF0FF', '#B9A2FF', '#FF8FD0', '#FFD38E'), sun='#F4F2FF', glow=0.9, lw=3, stars=420, tex=['aurora'],
                                wash=[(0.15, 0.1, 0.45, '#3A2A9A', 0.55), (0.9, 0.9, 0.5, '#9A2F7A', 0.4), (0.7, 0.4, 0.5, '#1E1840', 0.7)]),
    'abyssal':             dict(n='Abyssal', grp='Launch five', bg='#020A10', c=('#3CF2C5', '#7FD8FF', '#FF5FA2', '#B9A2FF'), sun='#D8FFF5', glow=1.2, lw=3, stars=0, tex=['particles'],
                                wash=[(0.5, 1.2, 0.75, '#06333A', 1.0), (0.74, 0.45, 0.4, '#082630', 0.6)]),
    'technicolour-day':    dict(n='Technicolour day', grp='Bright', bg='#F5F0E6', c=('#2340FF', '#FF2E88', '#00B386', '#FFC400'), sun='#FFC400', ink='#1A1A2E', glow=0, lw=7, stars=0, tex=['stripes'], chunky=True,
                                wash=[]),
    'technicolour-night':  dict(n='Technicolour night', grp='Bright', bg='#0E0A2E', c=('#00E5FF', '#FF3DF5', '#FFE600', '#5CFF9D'), sun='#FFFFFF', glow=1.8, lw=6, stars=380, tex=['stripes-dark'],
                                wash=[(0.5, 0.3, 0.6, '#2A1670', 1.0), (0.74, 0.45, 0.35, '#3A1A8A', 0.6)]),
    'riso-print':          dict(n='Riso print', grp='Bright', bg='#F4EFE4', c=('#0078BF', '#FF48B0', '#00A95C', '#FFE800'), sun='#FFE800', glow=0, lw=6, stars=0, riso=True, wash=[]),
    'monolith':            dict(n='Monolith', grp='Dark and stark', bg='#000000', c=('#FFFFFF', '#FFFFFF', '#FF3B2F', '#FFFFFF'), sun='#FFFFFF', glow=0, lw=2, stars=0, wash=[], quiet=True),
    'spectrum-monolith':   dict(n='Spectrum monolith', grp='Dark and stark', bg='#000000', c=('#2F6BFF', '#FF3D8B', '#FFD600', '#FFFFFF'), sun='#FFFFFF', glow=0, lw=2, stars=0, wash=[], quiet=True, tex=['spec-edge'], orbit_col='#FFFFFF'),
    'industrial':          dict(n='Industrial', grp='Dark and stark', bg='#0B0904', c=('#FFB547', '#FFD99A', '#FF5A36', '#FFB547'), sun='#FFD99A', glow=0.9, lw=3, stars=160, tex=['scan', 'crt'], dashed=True,
                                wash=[(0.74, 0.45, 0.55, '#2A1C08', 0.9)]),
    'colour-coded-bridge': dict(n='Colour-coded bridge', grp='Colourful variants', bg='#101218', c=('#3D8BFF', '#2EE59D', '#FF3D9A', '#FF7A2F'), sun='#E8ECF5', glow=0.2, lw=3, stars=260, tex=['grid'], ticks=True, dashed=True,
                                wash=[(0.74, 0.44, 0.6, '#1A2236', 0.8)]),
    'spectrum-holo-classic': dict(n='Spectrum holo classic', grp='Colourful variants', bg='#03070B', c=('#5CE1FF', '#5CE1FF', '#FF9E3D', '#5CE1FF'), sun='#DDF6FF', glow=1.6, lw=3, stars=480, tex=['scan-soft'],
                                wash=[(0.74, 0.45, 0.5, '#0B2230', 1.0)]),
    'reef':                dict(n='Reef', grp='Colourful variants', bg='#02131A', c=('#3CF2E0', '#9D7BFF', '#FF5FD2', '#B4FF4D'), sun='#FFFFFF', glow=1.5, lw=3, stars=0, tex=['particles'],
                                wash=[(0.5, 1.1, 0.7, '#08414A', 1.0), (0.74, 0.45, 0.4, '#0A2F3A', 0.6), (0.98, 0.95, 0.45, '#5A1E4A', 0.75), (0.05, 0.05, 0.4, '#0E3A2A', 0.5)]),
}

def surface(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h); return s, cairo.Context(s)

def to_np(s):
    a = np.frombuffer(s.get_data(), np.uint8).reshape(s.get_height(), s.get_stride() // 4, 4)[:, :s.get_width()]
    return a.astype(np.float32) / 255  # premultiplied BGRA

def background(t):
    q = 4; w, h = W // q, H // q
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    img = np.broadcast_to(rgb(t['bg']), (h, w, 3)).copy()
    for cx, cy, r, col, k in t['wash']:
        d2 = ((xx / w - cx) * (w / h)) ** 2 + (yy / h - cy) ** 2
        img += (rgb(col) - rgb(t['bg'])) * k * np.exp(-d2 / (r * r))[..., None]
    if not t.get('ink') and not t.get('riso') and not t.get('quiet'):
        d2 = ((xx / w - 0.5) * 1.6) ** 2 + (yy / h - 0.5) ** 2
        img *= (1 - 0.35 * np.clip(d2, 0, 1))[..., None]
    return cv2.resize(img, (W, H), interpolation=cv2.INTER_CUBIC)[..., ::-1].copy()  # BGR 0..1

CX, CY, U = 0.735 * W, 0.45 * H, H
ORB = dict(r1=0.17 * U, r2=0.29 * U, erx=0.42 * U, ery=0.155 * U, tilt=-24)
PLANETS = [('r1', 0, 0.011, 0), ('r2', 225, 0.015, 1), ('e', 2, 0.009, 2), ('r2', 70, 0.006, 3), ('e', 165, 0.007, 1)]

def planet_xy(orbit, ang):
    if orbit == 'e':
        tt, a = math.radians(ang), math.radians(ORB['tilt'])
        x, y = ORB['erx'] * math.cos(tt), ORB['ery'] * math.sin(tt)
        return CX + x * math.cos(a) - y * math.sin(a), CY + x * math.sin(a) + y * math.cos(a)
    r = ORB[orbit]; a = math.radians(ang); return CX + r * math.cos(a), CY + r * math.sin(a)

def ellipse_path(ctx, dx=0, dy=0):
    ctx.save(); ctx.translate(CX + dx, CY + dy); ctx.rotate(math.radians(ORB['tilt'])); ctx.scale(ORB['erx'], ORB['ery'])
    ctx.new_path(); ctx.arc(0, 0, 1, 0, 2 * math.pi); ctx.restore()

def draw_orrery(ctx, t, k=1.0, glow_pass=False, only=None, dx=0, dy=0):
    """only: draw just 'orbits' or 'bodies' (used for ink layers)"""
    c = [c01(x) for x in t['c']]
    lw = t['lw'] * (4 if glow_pass else 1)
    oc = [c01(t['orbit_col'])] * 3 if t.get('orbit_col') else c
    ink = c01(t['ink']) if t.get('ink') else None
    ctx.save(); ctx.scale(k, k)
    def stroke(col, a, width, dash=None):
        ctx.set_source_rgba(*col, a); ctx.set_line_width(width); ctx.set_dash(dash or []); ctx.stroke()
    if only in (None, 'orbits'):
        if not t.get('quiet') and not glow_pass:
            for i, r in enumerate((0.5 * U, 0.66 * U, 0.84 * U)):
                ctx.new_path(); ctx.arc(CX + dx, CY + dy, r, 0, 2 * math.pi)
                stroke(ink or c[i % 3], 0.1 if (ink or t.get('riso')) else 0.07, max(2, lw * 0.6), [2, 22] if t.get('dashed') else [6, 18])
        a = (1, 1, 1) if (ink or t.get('riso')) else ((0.55, 0.45, 0.6) if t.get('quiet') else (0.5, 0.42, 0.5))
        ctx.new_path(); ctx.arc(CX + dx, CY + dy, ORB['r1'], 0, 2 * math.pi); stroke(ink or oc[0], a[0], lw)
        ctx.new_path(); ctx.arc(CX + dx, CY + dy, ORB['r2'], 0, 2 * math.pi); stroke(ink or oc[1], a[1], lw)
        ellipse_path(ctx, dx, dy)
        if t.get('spectrum') and not glow_pass:
            g = cairo.LinearGradient(CX - ORB['erx'], CY, CX + ORB['erx'], CY)
            for o, col in ((0, c[0]), (0.5, c[1]), (1, c[2])): g.add_color_stop_rgba(o, *col, 0.8)
            ctx.set_source(g); ctx.set_line_width(lw); ctx.set_dash([]); ctx.stroke()
        else:
            stroke(ink or oc[2], a[2], lw, [10, 14] if (t.get('dashed') and not glow_pass) else None)
        if t.get('ticks') and not glow_pass:
            for r, col in ((ORB['r1'], c[0]), (ORB['r2'], c[1])):
                for d in range(0, 360, 10):
                    an = math.radians(d); L = 18 if d % 30 == 0 else 9
                    ctx.new_path(); ctx.move_to(CX + r * math.cos(an), CY + r * math.sin(an))
                    ctx.line_to(CX + (r + L) * math.cos(an), CY + (r + L) * math.sin(an)); stroke(col, 0.45, 2)
    if only in (None, 'bodies'):
        bodies = [(CX, CY, 0.026 * U, c01(t['sun']))] + [(*planet_xy(o, an), rad * U, c[ci]) for o, an, rad, ci in PLANETS]
        if t.get('chunky') and not glow_pass:  # hard offset shadows, then the shape with an ink outline
            for x, y, r, col in bodies:
                ctx.new_path(); ctx.arc(x + 14, y + 14, r * 1.35, 0, 2 * math.pi); ctx.set_source_rgba(*ink, 1); ctx.fill()
        for x, y, r, col in bodies:
            rr = r * (1.8 if glow_pass else 1) * (1.35 if t.get('chunky') or t.get('riso') else 1)
            ctx.new_path(); ctx.arc(x + dx, y + dy, rr, 0, 2 * math.pi); ctx.set_source_rgba(*col, 1)
            if t.get('chunky') and not glow_pass:
                ctx.fill_preserve(); ctx.set_source_rgba(*ink, 1); ctx.set_line_width(6); ctx.stroke()
            else:
                ctx.fill()
    ctx.restore()

def stars(ctx, t, rng):
    c = [c01(x) for x in t['c']]
    for _ in range(t['stars']):
        x, y = rng.random() * W, rng.random() * H
        b = rng.random() ** 3
        col = (1, 1, 1) if rng.random() < 0.75 else c[rng.integers(0, 3)]
        if t['n'] == 'Industrial': col = c01('#FFB547')
        ctx.new_path(); ctx.arc(x, y, 1.2 + 2.6 * b, 0, 2 * math.pi); ctx.set_source_rgba(*col, 0.18 + 0.6 * b); ctx.fill()

def textures(t, img, rng, stage):
    tex = t.get('tex', [])
    c = [rgb(x)[::-1] for x in t['c']]
    if stage == 'under':
        if 'grid' in tex:
            g = np.zeros((H, W), np.float32); step = 120
            for x in range(int(CX) % step, W, step): g[:, x:x + 2] = 1
            for y in range(int(CY) % step, H, step): g[y:y + 2, :] = 1
            img += g[..., None] * 0.035 * c[0]
        if 'stripes' in tex or 'stripes-dark' in tex:  # diagonal stripes, as on the theme's cards
            yy, xx = np.mgrid[0:H // 4, 0:W // 4].astype(np.float32)
            s = ((xx + yy) % 24 < 12).astype(np.float32)
            s = cv2.resize(s, (W, H), interpolation=cv2.INTER_LINEAR)[..., None]
            if 'stripes' in tex: img -= s * 0.025 * (1 - rgb(t['ink'])[::-1] * 0 + 0)
            else: img += s * 0.018
        if 'aurora' in tex:
            q = 4; w4, h4 = W // q, H // q
            acc = np.zeros((h4, w4, 3), np.float32)
            for col, y0, amp, ph in ((t['c'][0], 0.16, 0.06, 0.4), (t['c'][1], 0.24, 0.07, 1.7), (t['c'][2], 0.10, 0.05, 3.1)):
                s, ctx = surface(w4, h4); ctx.new_path()
                for xi in range(0, w4 + 1, 6):
                    xf = xi / w4; y = (y0 + amp * math.sin(xf * 3.6 + ph) + 0.025 * math.sin(xf * 13 + ph * 2)) * h4
                    (ctx.move_to if xi == 0 else ctx.line_to)(xi, y)
                ctx.set_source_rgba(*c01(col), 0.9); ctx.set_line_width(10); ctx.stroke()
                band = to_np(s)[..., :3]
                kern = np.zeros((61, 1), np.float32); kern[30:, 0] = np.exp(-np.arange(31) / 10); kern /= kern.sum()
                band = cv2.GaussianBlur(cv2.filter2D(band, -1, kern), (0, 0), sigmaX=3, sigmaY=8)
                streak = cv2.GaussianBlur(rng.random((1, w4)).astype(np.float32), (0, 0), 1.6)
                streak = (streak - streak.min()) / (np.ptp(streak) + 1e-6)
                acc += band * (0.45 + 0.75 * streak)[..., None]
            fade = np.linspace(0.35, 1.0, w4)[None, :, None]
            img += cv2.resize(acc * fade, (W, H), interpolation=cv2.INTER_CUBIC) * 0.55
        if 'particles' in tex:
            q = 2; s, ctx = surface(W // q, H // q)
            for _ in range(360):
                x, y = rng.random() * W / q, rng.random() * H / q
                r = (0.6 + 3 * rng.random() ** 4) * 2
                ctx.new_path(); ctx.arc(x, y, r, 0, 2 * math.pi)
                ctx.set_source_rgba(*c01(t['c'][rng.integers(0, 2)]), 0.1 + 0.4 * rng.random() ** 2); ctx.fill()
            a = to_np(s)[..., :3]; a = 0.6 * a + 0.8 * cv2.GaussianBlur(a, (0, 0), 3)
            img += cv2.resize(a, (W, H), interpolation=cv2.INTER_LINEAR) * 0.7
        if 'spec-edge' in tex:  # a thin spectrum along the left edge, like the theme's cards
            cols = [rgb(x)[::-1] for x in ('#2F6BFF', '#FF3D8B', '#FFD600', '#FFFFFF')]
            ys = np.linspace(0, len(cols) - 1, H)
            band = np.stack([np.interp(ys, range(len(cols)), [cc[i] for cc in cols]) for i in range(3)], -1)
            img[:, :14] = band[:, None, :]
    if stage == 'over':
        if 'scan' in tex: img[::4] *= 0.78; img[1::4] *= 0.9
        if 'scan-soft' in tex: img[::6] *= 0.94
        if 'crt' in tex:
            yy, xx = np.mgrid[0:H // 8, 0:W // 8].astype(np.float32)
            d2 = ((xx / (W // 8) - 0.5) * 1.3) ** 2 + ((yy / (H // 8) - 0.5) * 1.3) ** 2
            v = cv2.resize(1 - 0.55 * np.clip(d2, 0, 1) ** 1.5, (W, H))[..., None]
            img *= v
    return img

def riso(t, rng):
    """Inks laid over paper and multiplied, each a little out of register, with halftone shading."""
    paper = rgb(t['bg'])[::-1]
    img = np.broadcast_to(paper, (H, W, 3)).copy()
    def layer(fn):
        s, ctx = surface(W, H); ctx.set_antialias(cairo.ANTIALIAS_BEST); fn(ctx); return to_np(s)[..., 3]
    inks = []
    # halftone glow behind the sun, in pink
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    step = 22; d = np.exp(-(((xx - CX) ** 2 + (yy - CY) ** 2) / (0.36 * U) ** 2))
    gx, gy = (xx % step) - step / 2, (yy % step) - step / 2
    dots = (np.sqrt(gx ** 2 + gy ** 2) < (step / 2) * np.sqrt(d * 0.9)).astype(np.float32)
    inks.append((dots * 0.55, '#FF48B0'))
    inks.append((layer(lambda ctx: draw_orrery(ctx, t, only='orbits', dx=-5, dy=3)), '#0078BF'))
    def bodies(col_idx, dx, dy):
        def f(ctx):
            for o, an, rad, ci in PLANETS:
                if ci == col_idx:
                    x, y = planet_xy(o, an); ctx.new_path(); ctx.arc(x + dx, y + dy, rad * U * 1.35, 0, 2 * math.pi); ctx.set_source_rgba(0, 0, 0, 1); ctx.fill()
        return f
    inks.append((layer(lambda ctx: (ctx.arc(CX + 6, CY - 4, 0.026 * U * 1.35, 0, 2 * math.pi), ctx.set_source_rgba(0, 0, 0, 1), ctx.fill())), '#FFE800'))
    inks.append((layer(bodies(0, -5, 3)), '#0078BF'))
    inks.append((layer(bodies(1, 7, -2)), '#FF48B0'))
    inks.append((layer(bodies(2, 2, 6)), '#00A95C'))
    inks.append((layer(bodies(3, 7, -2)), '#FF48B0'))
    for a, col in inks:
        inkc = rgb(col)[::-1]
        img *= 1 - a[..., None] * (1 - inkc)
    # paper fibre and uneven ink
    n = cv2.GaussianBlur(rng.random((H // 2, W // 2)).astype(np.float32), (0, 0), 1.2)
    img *= (0.97 + 0.04 * cv2.resize(n, (W, H)))[..., None]
    return img

def render(key):
    t = THEMES[key]
    rng = np.random.default_rng(7)
    if t.get('riso'):
        img = riso(t, rng)
    else:
        img = background(t)
        img = textures(t, img, rng, 'under')
        if t['glow'] > 0:
            q = 4; s, ctx = surface(W // q, H // q)
            draw_orrery(ctx, t, k=1 / q, glow_pass=True)
            g = to_np(s)[..., :3]
            g = cv2.GaussianBlur(g, (0, 0), 10) * 0.9 + cv2.GaussianBlur(g, (0, 0), 40) * 1.2
            img += cv2.resize(g, (W, H), interpolation=cv2.INTER_CUBIC) * 0.55 * t['glow']
        s, ctx = surface(W, H); ctx.set_antialias(cairo.ANTIALIAS_BEST)
        if t['stars']: stars(ctx, t, rng)
        draw_orrery(ctx, t)
        sh = to_np(s)
        img = img * (1 - sh[..., 3:4]) + sh[..., :3]
        img = textures(t, img, rng, 'over')
    img = img * 255 + np.random.default_rng(1).normal(0, 1.3, img.shape[:2])[..., None]
    out = np.clip(img, 0, 255).astype(np.uint8)
    cv2.imwrite(f'{OUT}/orrery-{key}-3840x2160.png', out)
    for w, h in ((2560, 1440), (1920, 1080)):
        cv2.imwrite(f'{OUT}/orrery-{key}-{w}x{h}.png', cv2.resize(out, (w, h), interpolation=cv2.INTER_AREA))
    s16 = cv2.resize(out, (round(2400 * 16 / 9), 2400), interpolation=cv2.INTER_CUBIC)
    x0 = (s16.shape[1] - 3840) // 2 + 160
    cv2.imwrite(f'{OUT}/orrery-{key}-3840x2400.png', s16[:, x0:x0 + 3840])
    SHIP = _os.path.join(BASE, 'wallpapers'); os.makedirs(SHIP, exist_ok=True)
    for f in os.listdir(OUT):
        if f.startswith(f'orrery-{key}-') and f.endswith('.png'):
            cv2.imwrite(f'{SHIP}/{f[:-4]}.jpg', cv2.imread(f'{OUT}/{f}'), [cv2.IMWRITE_JPEG_QUALITY, 94, cv2.IMWRITE_JPEG_SAMPLING_FACTOR, cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444])
    print(key, 'done', flush=True)

if __name__ == '__main__':
    for k in (sys.argv[1:] or THEMES):
        render(k)
