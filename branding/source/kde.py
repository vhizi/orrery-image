# Builds Orrery's KDE themes: for every Orrery theme, a complete KDE "look-and-feel" package (splash, colour scheme,
# window frames, icons, cursor, fonts and wallpaper) so that choosing an Orrery theme can switch KDE with it.
#
#   python3 kde.py            writes everything into branding/kde/
#
# Reads themes.json, a copy of design/themes.json from the orrery repo (the design canvas is the source of truth).
# The wallpaper pictures are not copied here: install-kde.sh copies them from branding/wallpapers/ at image build time.
import json, math, os, shutil, re

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))  # the branding/ folder
OUT = os.path.join(BASE, 'kde')
THEMES = json.load(open(os.path.join(BASE, 'source', 'themes.json')))['themes']
WORDMARK = open(os.path.join(BASE, 'logo', 'orrery-wordmark.svg')).read()

# ---------- colour helpers ----------
def rgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

def hexc(c):
    return '#%02X%02X%02X' % tuple(max(0, min(255, round(v))) for v in c)

def mix(a, b, f):  # f = how much of b
    a, b = rgb(a), rgb(b)
    return hexc(tuple(a[i] + (b[i] - a[i]) * f for i in range(3)))

def lum(h):
    def ch(v):
        v /= 255
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (ch(v) for v in rgb(h))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b

def contrast(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)

def hue(h):
    r, g, b = (v / 255 for v in rgb(h))
    mx, mn = max(r, g, b), min(r, g, b)
    if mx == mn:
        return None  # grey, white or black: no hue
    d = mx - mn
    if mx == r:
        hh = ((g - b) / d) % 6
    elif mx == g:
        hh = (b - r) / d + 2
    else:
        hh = (r - g) / d + 4
    return hh * 60

def nearest_hue(colours, target, fallback):
    best = None
    for c in colours:
        h = hue(c)
        if h is None:
            continue
        d = min(abs(h - target), 360 - abs(h - target))
        if d <= 25 and (best is None or d < best[0]):
            best = (d, c)
    return best[1] if best else fallback

def readable(fg, bg, need):
    """Moves fg towards white or black, a little at a time, until it reaches the contrast it needs on bg."""
    target = '#FFFFFF' if lum(bg) < 0.5 else '#000000'
    f, c = 0.0, fg
    while contrast(c, bg) < need and f < 1:
        f += 0.05
        c = mix(fg, target, f)
    return c

def kde(h):
    return '%d,%d,%d' % rgb(h)

# ---------- names ----------
def slug(t):  # e.g. calm -> CalmCompanion
    return ''.join(w.capitalize() for w in re.split(r'[^A-Za-z0-9]+', t['name']) if w)

def lnf_id(t):
    return f'org.orrery.{t["id"]}.desktop'

def first_font(css):
    return css.split(',')[0].strip().strip("'\"")

# ---------- 1. colour scheme ----------
def colour_scheme(t):
    c = t['colours']
    bg, text, dim, acc, alert = c['background'], c['text'], c['dim_text'], c['accents'], c['alert']
    light = lum(bg) > 0.5
    tint = mix(bg, acc[0], 0.03 if light else 0.07)   # surfaces lean a little towards the theme's first accent
    view = mix(tint, text, 0.03)
    window = mix(tint, text, 0.05)
    button = mix(tint, text, 0.09)
    header = mix(mix(bg, acc[0], 0.06 if light else 0.11), text, 0.06)
    dim = readable(dim, window, 4.5)
    link = readable(acc[0], view, 4.5)
    visited = readable(acc[3], view, 4.5)
    sel = acc[0]
    # selected text: the theme's own background or text colour if either reads well, else plain white or black
    sel_fg = max([bg, text, '#FFFFFF', '#000000'], key=lambda f: (contrast(f, sel) >= 4.5 and f in (bg, text), contrast(f, sel)))
    positive = readable(nearest_hue(acc, 150, '#3DD68C' if not light else '#1E8A55'), view, 3)
    neutral = readable(nearest_hue(acc, 40, '#F2B84B' if not light else '#9A6A00'), view, 3)
    negative = readable(alert, view, 3)

    def group(back, alt, fore=text):
        return (f'BackgroundAlternate={kde(alt)}\nBackgroundNormal={kde(back)}\n'
                f'DecorationFocus={kde(sel)}\nDecorationHover={kde(sel)}\n'
                f'ForegroundActive={kde(link)}\nForegroundInactive={kde(dim)}\nForegroundLink={kde(link)}\n'
                f'ForegroundNegative={kde(negative)}\nForegroundNeutral={kde(neutral)}\n'
                f'ForegroundNormal={kde(fore)}\nForegroundPositive={kde(positive)}\nForegroundVisited={kde(visited)}\n')

    s = '[ColorEffects:Disabled]\nColor=56,56,56\nColorAmount=0\nColorEffect=0\nContrastAmount=0.65\nContrastEffect=1\n' \
        'IntensityAmount=0.1\nIntensityEffect=2\n\n'
    s += '[ColorEffects:Inactive]\nChangeSelectionColor=true\nEnable=false\n\n'
    s += '[Colors:Button]\n' + group(button, mix(button, text, 0.03)) + '\n'
    s += '[Colors:Complementary]\n' + group(mix(bg, text, 0.02), mix(bg, text, 0.05)) + '\n'
    s += '[Colors:Header]\n' + group(header, mix(header, text, 0.03)) + '\n'
    s += '[Colors:Header][Inactive]\n' + group(window, mix(window, text, 0.03)) + '\n'
    s += '[Colors:Selection]\n' + group(sel, mix(sel, bg, 0.15), sel_fg) + '\n'
    s += '[Colors:Tooltip]\n' + group(button, mix(button, text, 0.03)) + '\n'
    s += '[Colors:View]\n' + group(view, mix(view, text, 0.025)) + '\n'
    s += '[Colors:Window]\n' + group(window, mix(window, text, 0.03)) + '\n'
    s += (f'[General]\nColorScheme=Orrery{slug(t)}\nName=Orrery {t["name"]}\nshadeSortColumn=true\n\n'
          f'[KDE]\ncontrast=4\n\n'
          f'[WM]\nactiveBackground={kde(header)}\nactiveBlend={kde(header)}\nactiveForeground={kde(text)}\n'
          f'inactiveBackground={kde(window)}\ninactiveBlend={kde(window)}\ninactiveForeground={kde(dim)}\n')
    checks = {
        'text on window': (contrast(text, window), 7),
        'dim text on window': (contrast(dim, window), 4.5),
        'link on view': (contrast(link, view), 4.5),
        'selected text': (contrast(sel_fg, sel), 4.5),
        'title on frame': (contrast(text, header), 7),
    }
    return s, checks, light

# ---------- 2. splash ----------
def on_tilted(theta_deg):
    a = math.radians(theta_deg)
    x, y = 92 * math.cos(a), 34 * math.sin(a)
    r = math.radians(-24)
    return 100 + x * math.cos(r) - y * math.sin(r), 100 + x * math.sin(r) + y * math.cos(r)

P3_ANGLE = min(range(0, 360), key=lambda d: (on_tilted(d)[0] - 182) ** 2 + (on_tilted(d)[1] - 64) ** 2)

def splash_svgs(t, light):
    c = t['colours']
    acc = c['accents']
    c1, c2, c3 = acc[0], acc[3], acc[1]
    sun = c['text'] if light else '#FFFFFF'
    glow = t['shape'].get('glow', 1)
    halo = '' if light or not glow else (
        f'<defs><radialGradient id="h"><stop offset="0" stop-color="{c1}" stop-opacity="0.35"/>'
        f'<stop offset="1" stop-color="{c1}" stop-opacity="0"/></radialGradient></defs>'
        f'<circle cx="100" cy="100" r="46" fill="url(#h)"/>')
    mark = (f'<svg xmlns="http://www.w3.org/2000/svg" width="400" height="400" viewBox="0 0 200 200">{halo}'
            f'<g fill="none" stroke-width="1.6">'
            f'<circle cx="100" cy="100" r="40" stroke="{c1}" stroke-opacity="0.7"/>'
            f'<circle cx="100" cy="100" r="66" stroke="{c2}" stroke-opacity="0.55"/>'
            f'<ellipse cx="100" cy="100" rx="92" ry="34" stroke="{c3}" stroke-opacity="0.6" transform="rotate(-24 100 100)"/></g>'
            f'<circle cx="100" cy="100" r="13" fill="{sun}"/></svg>\n')
    # the background: the theme's colour with its wallpaper's main wash of light
    w = t['wallpaper']['renderer_settings']
    wash = w.get('wash') or [[0.7, 0.4, 0.6, mix(c['background'], c1, 0.15), 0.6]]
    stops = ''
    grads = ''
    for i, (x, y, r, col, a) in enumerate(wash[:3]):
        grads += (f'<radialGradient id="w{i}" cx="{x}" cy="{y}" r="{r}"><stop offset="0" stop-color="{col}" '
                  f'stop-opacity="{min(a, 1) * (0.55 if light else 0.8)}"/><stop offset="1" stop-color="{col}" stop-opacity="0"/>'
                  f'</radialGradient>')
        stops += f'<rect width="1600" height="900" fill="url(#w{i})"/>'
    bgsvg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="1600" height="900" viewBox="0 0 1600 900" '
             f'preserveAspectRatio="xMidYMid slice"><defs>{grads}</defs>'
             f'<rect width="1600" height="900" fill="{c["background"]}"/>{stops}</svg>\n')
    word = WORDMARK.replace('#ECEFF7', c['text'])
    return mark, bgsvg, word, (c1, c2, c3)

SPLASH_QML = '''// Orrery's splash: shown by KDE after sign-in, while the desktop starts. One per Orrery theme; only colours differ.
// KDE sets "stage" from 1 to 6 as the desktop gets ready.
import QtQuick

Rectangle {
    id: root
    color: "%(bg)s"
    property int stage
    property real box: Math.round(Math.min(width, height) * 0.24)
    property real u: box / 200                   // the mark is drawn on a 200 x 200 grid
    property real spin: 0

    onStageChanged: {
        if (stage == 1) intro.start()
        progress.to = Math.min(stage, 6) / 6
        progress.restart()
    }
    Component.onCompleted: intro.start()

    Image { anchors.fill: parent; source: "images/background.svg"; fillMode: Image.PreserveAspectCrop
            sourceSize.width: width; sourceSize.height: height }

    Item {
        id: content
        anchors.fill: parent
        opacity: 0

        Item {
            id: mark
            width: root.box; height: root.box
            x: (root.width - width) / 2
            y: root.height * 0.42 - height / 2
            Image { anchors.fill: parent; source: "images/mark.svg"; sourceSize.width: width * 2; sourceSize.height: height * 2; smooth: true }

            // three planets, each moving round its own orbit
            Repeater {
                model: [
                    { "c": "%(c1)s", "r": 6, "kind": 0, "start": 0,   "speed": 1.0 },
                    { "c": "%(c2)s", "r": 8, "kind": 1, "start": 225, "speed": 0.62 },
                    { "c": "%(c3)s", "r": 5, "kind": 2, "start": %(p3)d, "speed": 0.4 }
                ]
                delegate: Item {
                    required property var modelData
                    required property int index
                    property real a: (modelData.start + root.spin * modelData.speed) * Math.PI / 180
                    property real px: modelData.kind === 0 ? 100 + 40 * Math.cos(a)
                                    : modelData.kind === 1 ? 100 + 66 * Math.cos(a)
                                    : 100 + 92 * Math.cos(a) * Math.cos(-0.4189) - 34 * Math.sin(a) * Math.sin(-0.4189)
                    property real py: modelData.kind === 0 ? 100 + 40 * Math.sin(a)
                                    : modelData.kind === 1 ? 100 + 66 * Math.sin(a)
                                    : 100 + 92 * Math.cos(a) * Math.sin(-0.4189) + 34 * Math.sin(a) * Math.cos(-0.4189)
                    x: px * root.u; y: py * root.u
                    Image {       // soft light round the planet
                        source: "images/glow-" + index + ".svg"
                        width: modelData.r * 6 * root.u; height: width
                        x: -width / 2; y: -height / 2
                        sourceSize.width: 64; sourceSize.height: 64
                        opacity: %(glow)s
                    }
                    Rectangle {
                        width: modelData.r * 2 * root.u; height: width; radius: width / 2
                        x: -width / 2; y: -height / 2
                        color: modelData.c
                    }
                }
            }
        }

        Image {
            id: word
            source: "images/wordmark.svg"
            height: Math.round(root.box * 0.19); width: Math.round(height * 497 / 110)
            sourceSize.width: width * 2; sourceSize.height: height * 2
            x: (root.width - width) / 2
            y: mark.y + mark.height + root.box * 0.16
        }

        Rectangle {   // how far the desktop has got: a hairline that fills from the left
            id: track
            width: word.width; height: Math.max(1, Math.round(root.u * 1.2))
            x: (root.width - width) / 2
            y: word.y + word.height + root.box * 0.2
            radius: height / 2
            color: "%(line)s"
            Rectangle {
                id: bar
                property real done: 0
                width: parent.width * done; height: parent.height; radius: parent.radius
                color: "%(c1)s"
            }
        }
    }

    NumberAnimation { id: progress; target: bar; property: "done"; duration: 400; easing.type: Easing.OutCubic }
    NumberAnimation { id: intro; target: content; property: "opacity"; from: 0; to: 1; duration: 600; easing.type: Easing.OutCubic }
    NumberAnimation on spin { from: 0; to: 360; duration: 9000; loops: Animation.Infinite; running: true }
}
'''

def splash_qml(t, light, c123):
    c = t['colours']
    line = mix(c['background'], c['text'], 0.18)
    glow = 0 if light else 0.6 * float(t['shape'].get('glow', 1) or 0)
    return SPLASH_QML % {'bg': c['background'], 'c1': c123[0], 'c2': c123[1], 'c3': c123[2],
                         'p3': P3_ANGLE, 'line': line, 'glow': f'{glow:.2f}'}

# ---------- 3. look-and-feel defaults ----------
SOUND_KEYS = {'Soft pads': 'soft-pads', 'Bright arpeggios': 'bright-arpeggios', 'Relays and clicks': 'relays',
              'Glass chimes': 'glass-chimes', 'Sonar': 'sonar', 'Pop synth': 'pop-synth', 'Paper and print': 'paper-and-print',
              'Single tones': 'single-tones', 'Machine shop': 'machine-shop'}

def defaults(t, light):
    body = first_font(t['type']['body'])
    mono_theme = 'Mono' in body or body.endswith('Mono')
    fixed = body if mono_theme else 'JetBrains Mono'
    return (f'[kdeglobals][KDE]\nwidgetStyle=Breeze\n\n'
            f'[kdeglobals][General]\nColorScheme=Orrery{slug(t)}\nfont={body},10\nmenuFont={body},10\n'
            f'toolBarFont={body},10\nsmallestReadableFont={body},8\nfixed={fixed},10\n\n'
            f'[kdeglobals][WM]\nactiveFont={body},10\n\n'
            f'[kdeglobals][Icons]\nTheme={"Orrery" if light else "Orrery-dark"}\n\n'
            f'[plasmarc][Theme]\nname={"default" if light else "breeze-dark"}\n\n'
            f'[ksplashrc][KSplash]\nTheme={lnf_id(t)}\n\n'
            f'[kcminputrc][Mouse]\ncursorTheme=Orrery{slug(t)}\n\n'
            f'[kdeglobals][Sounds]\nTheme=orrery-{SOUND_KEYS[t["sound_set"]]}\n\n'
            f'[kwinrc][org.kde.kdecoration2]\nlibrary=org.kde.breeze\ntheme=Breeze\n\n'
            f'[Wallpaper]\nImage=Orrery{slug(t)}\n')

def lnf_metadata(t):
    return json.dumps({
        'KPackageStructure': 'Plasma/LookAndFeel',
        'KPlugin': {
            'Authors': [{'Name': 'Orrery'}],
            'Description': f'Orrery\u2019s {t["name"]} theme for KDE: colours, window frames, splash and wallpaper',
            'Id': lnf_id(t),
            'Name': f'Orrery {t["name"]}',
            'Version': '1.0',
        },
        'X-Plasma-APIVersion': '2',
        'X-Plasma-MainScript': 'defaults',
    }, indent=2) + '\n'

def wallpaper_metadata(t):
    return json.dumps({
        'KPackageStructure': 'Wallpaper/Images',
        'KPlugin': {'Authors': [{'Name': 'Orrery'}], 'Id': f'Orrery{slug(t)}', 'Name': f'Orrery {t["name"]}',
                    },
    }, indent=2) + '\n'


# ---------- 4. Konsole colours ----------
def konsole(t):
    c = t['colours']
    bg, text, dim, acc = c['background'], c['text'], c['dim_text'], c['accents']
    light = lum(bg) > 0.5
    def pick(target, fallback):
        return readable(nearest_hue(acc + [c['alert']], target, fallback), bg, 3)
    base = {
        0: mix(bg, text, 0.18), 1: readable(c['alert'], bg, 3), 2: pick(140, '#3DD68C' if not light else '#1E8A55'),
        3: pick(50, '#F2C14E' if not light else '#9A6A00'), 4: pick(220, '#5B8CFF' if not light else '#2343C0'),
        5: pick(300, '#C77DFF' if not light else '#8A2BB0'), 6: pick(185, '#4DD8E8' if not light else '#00798A'),
        7: readable(dim, bg, 4.5),
    }
    s = f'[General]\nDescription=Orrery {t["name"]}\nOpacity=1\nBlur=false\n\n'
    s += f'[Background]\nColor={kde(bg)}\n\n[BackgroundIntense]\nColor={kde(mix(bg, text, 0.05))}\n\n'
    s += f'[BackgroundFaint]\nColor={kde(bg)}\n\n'
    s += f'[Foreground]\nColor={kde(text)}\n\n[ForegroundIntense]\nColor={kde(readable(text, bg, 12))}\n\n'
    s += f'[ForegroundFaint]\nColor={kde(readable(dim, bg, 4.5))}\n\n'
    for i in range(8):
        col = base[i]
        s += f'[Color{i}]\nColor={kde(col)}\n\n'
        s += f'[Color{i}Intense]\nColor={kde(mix(col, "#FFFFFF" if not light else "#000000", 0.25))}\n\n'
        s += f'[Color{i}Faint]\nColor={kde(mix(col, bg, 0.35))}\n\n'
    return s

# ---------- write it all ----------
def main():
    for sub in ('color-schemes', 'look-and-feel', 'wallpapers', 'konsole'):  # lockscreen-theme/ belongs to lockscreen.py
        if os.path.isdir(os.path.join(OUT, sub)):
            shutil.rmtree(os.path.join(OUT, sub))
    report = []
    for t in THEMES:
        scheme, checks, light = colour_scheme(t)
        d = os.path.join(OUT, 'color-schemes')
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, f'Orrery{slug(t)}.colors'), 'w').write(scheme)

        lnf = os.path.join(OUT, 'look-and-feel', lnf_id(t))
        img = os.path.join(lnf, 'contents', 'splash', 'images')
        os.makedirs(img)
        open(os.path.join(lnf, 'metadata.json'), 'w').write(lnf_metadata(t))
        open(os.path.join(lnf, 'contents', 'defaults'), 'w').write(defaults(t, light))
        mark, bgsvg, word, c123 = splash_svgs(t, light)
        open(os.path.join(img, 'mark.svg'), 'w').write(mark)
        open(os.path.join(img, 'background.svg'), 'w').write(bgsvg)
        open(os.path.join(img, 'wordmark.svg'), 'w').write(word)
        for i, col in enumerate(c123):
            open(os.path.join(img, f'glow-{i}.svg'), 'w').write(
                f'<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64"><defs><radialGradient id="g">'
                f'<stop offset="0" stop-color="{col}" stop-opacity="0.55"/><stop offset="1" stop-color="{col}" stop-opacity="0"/>'
                f'</radialGradient></defs><circle cx="32" cy="32" r="32" fill="url(#g)"/></svg>\n')
        open(os.path.join(lnf, 'contents', 'splash', 'Splash.qml'), 'w').write(splash_qml(t, light, c123))

        kd = os.path.join(OUT, 'konsole'); os.makedirs(kd, exist_ok=True)
        open(os.path.join(kd, f'Orrery{slug(t)}.colorscheme'), 'w').write(konsole(t))
        wp = os.path.join(OUT, 'wallpapers', f'Orrery{slug(t)}')
        os.makedirs(os.path.join(wp, 'contents', 'images'))
        open(os.path.join(wp, 'metadata.json'), 'w').write(wallpaper_metadata(t))
        open(os.path.join(wp, 'source'), 'w').write(t['wallpaper']['file_stem'] + '\n')

        worst = [f'{k} {v:.1f} (needs {n})' for k, (v, n) in checks.items() if v < n]
        report.append((t['id'], 'light' if light else 'dark', ', '.join(worst) or 'all pass'))
    for r in report:
        print('%-9s %-5s %s' % r)

if __name__ == '__main__':
    main()
