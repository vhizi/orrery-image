# Orrery's cursor themes: the seven-cursor set from the design canvas's Foundations boards, in all 14 themes,
# made into real Xcursor themes KDE can use, at every size.
#
#   python3 cursors.py        (needs rsvg-convert and Pillow)
#
# Writes kde/cursors/Orrery<Name>/ (index.theme + cursors/), and preview/cursors/all-themes.png.
# The shapes are drawn exactly as on the canvas (gen/found.py, cursor_svg), with two additions for real use:
#   - every cursor gets a thin halo in the theme's background colour, so it stays visible on any page;
#   - "progress" (busy, but you can still click) is the pointer with a small busy ring, and the busy ring turns.
# Any cursor shape not in the set (crosshair, help, zoom...) comes from KDE's Breeze cursors.
import json, math, os, re, shutil, struct, subprocess, tempfile
from PIL import Image, ImageDraw

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
THEMES = json.load(open(os.path.join(BASE, 'source', 'themes.json')))['themes']
OUT = os.path.join(BASE, 'kde', 'cursors')
SIZES = [24, 30, 36, 48, 60, 72, 96]

def slug(t):
    return ''.join(w.capitalize() for w in re.split(r'[^A-Za-z0-9]+', t['name']) if w)

def canvas_theme(t):  # the field names the canvas generator used
    c, sh = t['colours'], t['shape']
    return dict(k=t['id'], cur=sh['cursor'], glow=sh.get('glow', 0) or 0, bg=c['background'], tx=c['text'],
                a=c['accents'], al=c['alert'])

# ---------- the canvas's drawing, unchanged apart from being a body without the outer <svg> ----------
def cursor_body(t, kind):
    fill = t['a'][0] if t['k'] not in ('mono', 'spmono', 'day', 'riso') else t['tx']
    if t['k'] in ('riso',): fill = t['a'][0]
    out = t['bg']; sw = 1.2
    if t['cur'] in ('chunky',): sw = 1.8
    if t['cur'] == 'thin': sw = 0.9
    G = ' filter="url(#g)"' if t['glow'] else ''
    lj = 'miter' if t['cur'] in ('block', 'reticle', 'thin') else 'round'
    st = f'stroke="{out}" stroke-width="{sw}" stroke-linejoin="{lj}"'
    if kind == 'pointer':
        c = t['cur']
        if c == 'dot': body = f'<circle cx="12" cy="12" r="6" fill="{fill}" fill-opacity="0.35" stroke="{fill}" stroke-width="1.6"{G}/><circle cx="12" cy="12" r="2" fill="{fill}"/>'
        elif c == 'reticle': body = f'<circle cx="14" cy="14" r="6" fill="none" stroke="{fill}" stroke-width="1.4"/><path d="M14 2v7M14 19v7M2 14h7M19 14h7" stroke="{fill}" stroke-width="1.4"/>'
        elif c == 'drop': body = f'<path d="M5 4 C19 6 21 20 13 21 C7 21 5 15 5 4Z" fill="{fill}" fill-opacity="0.3" stroke="{fill}" stroke-width="1.5"{G}/>'
        elif c == 'chunky': body = f'<path d="M5 3 l0 21 l5.5 -5.5 l4.5 8.5 l5 -2.5 l-4.5 -8.5 l7.5 0 Z" fill="{fill}" {st}{G}/>'
        elif c == 'block': body = f'<path d="M5 3 h3 v3 h3 v3 h3 v3 h3 v3 h-6 v6 h-3 v-3 h-3 Z" fill="{fill}" {st}{G}/>'
        elif c == 'thin': body = f'<path d="M5 3 l0 18 l4.5 -4.5 l3.5 7 l2.2 -1.1 l-3.5 -7 l6 0 Z" fill="{fill}" {st}/>'
        else: body = f'<path d="M5 3 l0 19 l5 -5 l4 8 l3.4 -1.7 l-4 -8 l7 0 Z" fill="{fill}" {st}{G}/>'
    elif kind == 'link':
        body = f'<path d="M5 3 l0 19 l5 -5 l4 8 l3.4 -1.7 l-4 -8 l7 0 Z" fill="{fill}" {st}{G}/><circle cx="21" cy="21" r="4.5" fill="none" stroke="{t["a"][1]}" stroke-width="1.6"{G}/>'
    elif kind == 'text':
        body = f'<path d="M10 4 h8 M14 4 v20 M10 24 h8" stroke="{fill}" stroke-width="{2.2 if t["cur"] == "chunky" else 1.6}" stroke-linecap="{"square" if lj == "miter" else "round"}"{G}/>'
    elif kind == 'busy':
        if t['k'] in ('ind',): body = ''.join(f'<rect x="{6 + i * 5}" y="11" width="3" height="6" fill="{fill}" opacity="{0.3 + i * 0.23}"/>' for i in range(4))
        else: body = f'<circle cx="14" cy="14" r="8" fill="none" stroke="{fill}" stroke-opacity="0.25" stroke-width="2.4"/><path d="M14 6 A8 8 0 0 1 22 14" fill="none" stroke="{t["a"][1]}" stroke-width="2.4" stroke-linecap="round"{G}/>'
    elif kind == 'move':
        body = f'<path d="M14 3 l4 5 h-3 v5 h5 v-3 l5 4 l-5 4 v-3 h-5 v5 h3 l-4 5 l-4 -5 h3 v-5 h-5 v3 l-5 -4 l5 -4 v3 h5 v-5 h-3 Z" fill="{fill}" {st}{G}/>'
    elif kind == 'resize':
        body = f'<path d="M5 5 h8 l-3 3 l10 10 l3 -3 v8 h-8 l3 -3 l-10 -10 l-3 3 Z" fill="{fill}" {st}{G}/>'
    else:  # not allowed
        body = f'<circle cx="14" cy="14" r="9" fill="none" stroke="{t["al"]}" stroke-width="2.2"/><path d="M7.6 7.6 L20.4 20.4" stroke="{t["al"]}" stroke-width="2.2"/>'
    return body

# ---------- what each real cursor is ----------
def hotspot(t, kind):
    if kind in ('pointer', 'progress'):
        return {'dot': (12, 12), 'reticle': (14, 14), 'drop': (5, 4)}.get(t['cur'], (5, 3))
    if kind == 'link':
        return (5, 3)
    return (14, 14)

def frames(t, kind):
    """A list of SVG bodies (more than one = animated), in 28 x 28 design units."""
    if kind.startswith('resize'):
        angle = {'resize': 0, 'resize_nesw': 90, 'resize_ew': -45, 'resize_ns': 45}[kind]
        return [f'<g transform="rotate({angle} 14 14)">{cursor_body(t, "resize")}</g>']
    if kind in ('busy', 'progress'):
        out = []
        for i in range(12):
            if t['k'] == 'ind':  # the bars light up in turn
                fill = t['a'][0]
                ring = ''.join(f'<rect x="{6 + j * 5}" y="11" width="3" height="6" fill="{fill}" opacity="{0.3 + ((j - i) % 4) * 0.23:.2f}"/>' for j in range(4))
            else:
                ring = f'<g transform="rotate({i * 30} 14 14)">{cursor_body(t, "busy")}</g>'
            if kind == 'progress':
                ring = f'{cursor_body(t, "pointer")}<g transform="translate(14 14) scale(0.5)">{ring}</g>'
            out.append(ring)
        return out
    return [cursor_body(t, kind)]

def svg(t, body, px):
    glow = ('<filter id="g" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.1" result="b"/>'
            '<feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>') if t['glow'] else ''
    halo = (f'<filter id="halo" x="-20%" y="-20%" width="140%" height="140%">'
            f'<feMorphology in="SourceAlpha" operator="dilate" radius="0.9" result="d"/>'
            f'<feFlood flood-color="{t["bg"]}" flood-opacity="0.85"/><feComposite in2="d" operator="in" result="h"/>'
            f'<feMerge><feMergeNode in="h"/><feMergeNode in="SourceGraphic"/></feMerge></filter>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{px}" height="{px}" viewBox="0 0 28 28">'
            f'<defs>{glow}{halo}</defs><g filter="url(#halo)">{body}</g></svg>')

def render(t, body, px, tmp):
    p = os.path.join(tmp, 'c.svg'); o = os.path.join(tmp, 'c.png')
    open(p, 'w').write(svg(t, body, px))
    subprocess.run(['rsvg-convert', '-w', str(px), '-h', str(px), '-o', o, p], check=True)
    return Image.open(o).convert('RGBA')

# ---------- Xcursor files ----------
def xcursor(images):
    """images: list of (nominal size, PIL image, hot x, hot y, delay ms)."""
    ntoc = len(images)
    header = struct.pack('<4sIII', b'Xcur', 16, 0x10000, ntoc)
    pos = 16 + ntoc * 12
    toc, chunks = b'', b''
    for size, im, hx, hy, delay in images:
        w, h = im.size
        raw = im.tobytes()  # RGBA
        px = bytearray(len(raw))
        for i in range(0, len(raw), 4):  # premultiplied ARGB, stored little endian as B G R A
            r, g, b, a = raw[i], raw[i + 1], raw[i + 2], raw[i + 3]
            px[i], px[i + 1], px[i + 2], px[i + 3] = b * a // 255, g * a // 255, r * a // 255, a
        chunk = struct.pack('<IIIIIIIII', 36, 0xfffd0002, size, 1, w, h, hx, hy, delay) + bytes(px)
        toc += struct.pack('<III', 0xfffd0002, size, pos)
        pos += len(chunk)
        chunks += chunk
    return header + toc + chunks

NAMES = {
    'pointer': ['left_ptr', 'default', 'arrow', 'top_left_arrow'],
    'link': ['pointer', 'hand1', 'hand2', 'pointing_hand', 'e29285e634086352946a0e7090d73106', '9d800788f1b08800ae810202380a0822'],
    'text': ['text', 'xterm', 'ibeam'],
    'busy': ['wait', 'watch'],
    'progress': ['progress', 'left_ptr_watch', 'half-busy', '3ecb610c1bf2410f44200f48c40d3599', '00000000000000020006000e7e9ffc3f'],
    'move': ['move', 'fleur', 'all-scroll', 'size_all', '4498f0e0c1937ffe01fd06f973665830', '9081237383d90e509aa00f00170e968f'],
    'resize': ['nwse-resize', 'nw-resize', 'se-resize', 'size_fdiag', 'top_left_corner', 'bottom_right_corner', 'bd_double_arrow', 'c7088f0f3e6c8088236ef8e1e3e70000'],
    'resize_nesw': ['nesw-resize', 'ne-resize', 'sw-resize', 'size_bdiag', 'top_right_corner', 'bottom_left_corner', 'fd_double_arrow', 'fcf1c3c7cd4491d801f1e1c78f100000'],
    'resize_ew': ['ew-resize', 'e-resize', 'w-resize', 'col-resize', 'size_hor', 'sb_h_double_arrow', 'h_double_arrow', 'left_side', 'right_side', 'split_h', '028006030e0e7ebffc7f7070c0600140', '14fef782d02440884392942c11205230'],
    'resize_ns': ['ns-resize', 'n-resize', 's-resize', 'row-resize', 'size_ver', 'sb_v_double_arrow', 'v_double_arrow', 'top_side', 'bottom_side', 'split_v', '00008160000006810000408080010102', '2870a09082c103050810ffdffffe0204'],
    'no': ['not-allowed', 'no-drop', 'forbidden', 'crossed_circle', 'circle', '03b6e0fcb3499374a867c041f52298f0'],
}

def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    tmp = tempfile.mkdtemp()
    sheet_rows = []
    for th in THEMES:
        t = canvas_theme(th)
        d = os.path.join(OUT, f'Orrery{slug(th)}')
        cd = os.path.join(d, 'cursors'); os.makedirs(cd)
        open(os.path.join(d, 'index.theme'), 'w').write(
            f'[Icon Theme]\nName=Orrery {th["name"]}\nComment=Orrery\u2019s {th["name"]} cursors\nInherits=breeze_cursors\n')
        row = []
        for kind, names in NAMES.items():
            hx, hy = hotspot(t, kind)
            bodies = frames(t, kind)
            imgs = []
            for size in SIZES:
                for b in bodies:
                    im = render(t, b, size, tmp)
                    imgs.append((size, im, round(hx * size / 28), round(hy * size / 28), 60 if len(bodies) > 1 else 0))
            open(os.path.join(cd, names[0]), 'wb').write(xcursor(imgs))
            for alias in names[1:]:
                os.symlink(names[0], os.path.join(cd, alias))
            row.append(render(t, bodies[0], 48, tmp))
        sheet_rows.append((th, row))
    # preview: each theme's set at 48 px, on its own background and on a mid grey
    cell, pad, label = 64, 12, 200
    W = label + len(NAMES) * cell * 2 + pad
    img = Image.new('RGB', (W, len(sheet_rows) * (cell + pad) + pad), (40, 40, 44))
    dr = ImageDraw.Draw(img)
    for r, (th, row) in enumerate(sheet_rows):
        y = pad + r * (cell + pad)
        dr.text((12, y + cell // 2 - 6), th['name'], fill=(220, 220, 225))
        bg = tuple(int(th['colours']['background'][i:i + 2], 16) for i in (1, 3, 5))
        for i, im in enumerate(row):
            x = label + i * cell * 2
            dr.rectangle([x, y, x + cell - 1, y + cell - 1], fill=bg)
            dr.rectangle([x + cell, y, x + 2 * cell - 1, y + cell - 1], fill=(235, 235, 235))
            img.paste(im, (x + 8, y + 8), im)
            img.paste(im, (x + cell + 8, y + 8), im)
    os.makedirs(os.path.join(BASE, 'preview', 'cursors'), exist_ok=True)
    img.save(os.path.join(BASE, 'preview', 'cursors', 'all-themes.png'))
    shutil.rmtree(tmp)
    print('wrote', len(THEMES), 'cursor themes,', len(NAMES), 'cursors each at', SIZES)

if __name__ == '__main__':
    main()
