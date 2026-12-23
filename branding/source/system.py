# Orrery's system screens: boot splash (Plymouth), installer art, sign-in and lock background, boot menu background,
# terminal banner, and the JPEG wallpapers that ship. Everything uses the Calm companion colours, the default theme.
import os as _os
BASE = _os.path.dirname(_os.path.dirname(_os.path.abspath(__file__)))  # the branding/ folder
BUILD = _os.path.join(BASE, '.build')  # big PNG masters, not committed
import math, os, shutil
import numpy as np, cv2, cairosvg, cairocffi as cairo

L = _os.path.join(BASE, 'logo')
BG, C1, C2, C3, INK, DIM = '#0B0D1A', '#A9BCFF', '#C9B6FF', '#FFB38A', '#ECEFF7', '#9AA1B6'

def rgb01(h):
    h = h.lstrip('#'); return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))

def surface(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h); return s, cairo.Context(s)

def svg_png(src, dst, w):
    cairosvg.svg2png(url=src, write_to=dst, output_width=w)

# ---------- 1. Boot splash: a Plymouth "script" theme. Orbits are one still image; the sun and planets are sprites
# that the script moves, so the orrery turns slowly while Orrery starts. Images are drawn at 2x; the script scales
# them down on screens under 1800 px tall.
P = _os.path.join(BASE, 'plymouth', 'orrery')
os.makedirs(P, exist_ok=True)
S = 2  # image scale
BOX = 240 * S  # the mark's size, as on the boot screen board

def glow_dot(name, r, colour, glow=2.6):
    size = int(r * glow * 2 + 8)
    s, ctx = surface(size, size)
    c = size / 2
    g = cairo.RadialGradient(c, c, 0, c, c, size / 2)
    g.add_color_stop_rgba(0, *rgb01(colour), 0.55); g.add_color_stop_rgba(1, *rgb01(colour), 0)
    ctx.set_source(g); ctx.paint()
    ctx.arc(c, c, r, 0, 2 * math.pi); ctx.set_source_rgba(*rgb01(colour), 1); ctx.fill()
    s.write_to_png(f'{P}/{name}.png')

k = BOX / 200
glow_dot('sun', 13 * k, '#FFFFFF', 2.2)
glow_dot('planet-1', 6 * k, C1)
glow_dot('planet-2', 8 * k, C2)
glow_dot('planet-3', 5 * k, C3)

# orbits, with a soft wash behind them
s, ctx = surface(BOX, BOX)
ctx.scale(k, k)
for (r, col, a) in ((40, C1, 0.7), (66, C2, 0.55)):
    ctx.new_path(); ctx.arc(100, 100, r, 0, 2 * math.pi); ctx.set_source_rgba(*rgb01(col), a); ctx.set_line_width(2 / k * 2); ctx.stroke()
ctx.save(); ctx.translate(100, 100); ctx.rotate(math.radians(-24)); ctx.scale(92, 34)
ctx.new_path(); ctx.arc(0, 0, 1, 0, 2 * math.pi); ctx.restore()
ctx.set_source_rgba(*rgb01(C3), 0.6); ctx.set_line_width(2 / k * 2); ctx.stroke()
s.write_to_png(f'{P}/orbits.png')

svg_png(f'{L}/orrery-wordmark.svg', f'{P}/wordmark.png', 300 * S)

def rounded(name, w, h, fill, alpha, stroke=None):
    s, ctx = surface(w, h)
    r = h / 2
    ctx.new_path(); ctx.arc(r, r, r - 1, math.pi / 2, 3 * math.pi / 2); ctx.arc(w - r, r, r - 1, -math.pi / 2, math.pi / 2); ctx.close_path()
    ctx.set_source_rgba(*rgb01(fill), alpha); ctx.fill_preserve()
    if stroke: ctx.set_source_rgba(*rgb01(stroke), 0.6); ctx.set_line_width(2); ctx.stroke()
    s.write_to_png(f'{P}/{name}.png')

rounded('progress-track', 280 * S, 3 * S, C1, 0.15)
rounded('progress-bar', 280 * S, 3 * S, C1, 1)
rounded('entry', 340 * S, 44 * S, '#151A33', 0.9, C1)
glow_dot('bullet', 4 * S, INK, 1.25)
# a small lock for the disk password prompt
s, ctx = surface(28 * S, 28 * S)
ctx.scale(S, S); ctx.set_source_rgba(*rgb01(C1), 1); ctx.set_line_width(2)
ctx.new_path(); ctx.arc(14, 11, 6, math.pi, 0); ctx.stroke()
ctx.rectangle(6, 11, 16, 12); ctx.fill()
s.write_to_png(f'{P}/lock.png')

open(f'{P}/orrery.plymouth', 'w').write('''[Plymouth Theme]
Name=Orrery
Description=Orrery's start-up screen: the orrery turns slowly while the system starts.
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/orrery
ScriptFile=/usr/share/plymouth/themes/orrery/orrery.script
''')

open(f'{P}/orrery.script', 'w').write(r'''# Orrery start-up screen. Images are drawn at twice their shown size; under 1800 px tall they are halved.
Window.SetBackgroundTopColor(0.043, 0.051, 0.102);
Window.SetBackgroundBottomColor(0.020, 0.024, 0.039);

fun load(name) {
  img = Image(name + ".png");
  if (k != 1) img = img.Scale(Math.Int(img.GetWidth() * k), Math.Int(img.GetHeight() * k));
  return img;
}

orbits = Sprite(); sun = Sprite(); s1 = Sprite(); s2 = Sprite(); s3 = Sprite();
word = Sprite(); track = Sprite(); bar = Sprite(); message = Sprite();
lock = Sprite(); entry = Sprite(); prompt = Sprite(); bullets[0] = Sprite();   # written as global.bullets inside functions
s1.SetZ(4); s2.SetZ(4); s3.SetZ(4);
done = 0; asking = 0; asked_text = ""; asked_count = 0;
tried = ""; wrong = 0; message_text = "";

# Works out where everything goes. The screen often starts small and changes to its full size once the graphics driver
# loads, so this runs again whenever the size changes. "global" makes a value last after the function ends.
fun layout() {
  global.sw = Window.GetWidth(); global.sh = Window.GetHeight();
  global.k = 1;
  if (sh < 1800) global.k = 0.5;
  global.box = 480 * k;              # the orrery's size on screen
  global.cx = sw / 2;
  global.cy = sh * 0.42;
  global.unit = box / 200;           # the mark is designed on a 200 x 200 grid

  orbits.SetImage(load("orbits"));
  orbits.SetPosition(cx - box / 2, cy - box / 2, 1);
  sun_img = load("sun");
  sun.SetImage(sun_img);
  sun.SetPosition(cx - sun_img.GetWidth() / 2, cy - sun_img.GetHeight() / 2, 3);
  global.p1 = load("planet-1"); global.p2 = load("planet-2"); global.p3 = load("planet-3");

  word_img = load("wordmark");
  word.SetImage(word_img);
  word_y = cy + box / 2 + 56 * k;
  word.SetPosition(cx - word_img.GetWidth() / 2, word_y, 2);
  global.below = word_y + word_img.GetHeight() + 64 * k;   # everything else sits under the wordmark, never across it

  global.track_img = load("progress-track"); global.bar_img = load("progress-bar");
  track.SetImage(track_img);
  track.SetPosition(cx - track_img.GetWidth() / 2, below, 2);
  bar.SetPosition(cx - track_img.GetWidth() / 2, below, 3);
  draw_bar();

  message.SetPosition(48 * k, sh - 72 * k, 5);

  global.lock_img = load("lock"); global.entry_img = load("entry"); global.bullet_img = load("bullet");
  global.ey0 = below + 36 * k;       # the password box; its prompt sits just above it
  if (asking) ask_password(asked_text, asked_count);
}

fun draw_bar() {
  w = Math.Int(track_img.GetWidth() * done);
  if (w < 1) w = 1;
  bar.SetImage(bar_img.Scale(w, bar_img.GetHeight()));
}

t = 0;
fun place(sprite, img, x, y) {
  sprite.SetImage(img);
  sprite.SetX(Math.Int(x - img.GetWidth() / 2));
  sprite.SetY(Math.Int(y - img.GetHeight() / 2));
}

fun refresh() {
  if (Window.GetWidth() != sw || Window.GetHeight() != sh) layout();
  global.t = global.t + 1;                        # about 50 a second; global, or each call would get its own copy
  t = global.t;
  a1 = t * 2 * Math.Pi / (50 * 14);               # inner planet: once every 14 seconds
  a2 = 3.927 - t * 2 * Math.Pi / (50 * 24);       # middle planet: once every 24 seconds, the other way
  a3 = t * 2 * Math.Pi / (50 * 36);               # outer planet, on the tilted orbit: once every 36 seconds
  place(s1, p1, cx + 40 * unit * Math.Cos(a1), cy + 40 * unit * Math.Sin(a1));
  place(s2, p2, cx + 66 * unit * Math.Cos(a2), cy + 66 * unit * Math.Sin(a2));
  ex = 92 * Math.Cos(a3); ey = 34 * Math.Sin(a3);
  tc = 0.9135; ts = -0.4067;                      # cos and sin of -24 degrees
  place(s3, p3, cx + (ex * tc - ey * ts) * unit, cy + (ex * ts + ey * tc) * unit);
}
Plymouth.SetRefreshFunction(refresh);

fun progress(duration, fraction) {
  global.done = fraction;
  draw_bar();
}
Plymouth.SetBootProgressFunction(progress);

# Messages, such as "Checking the disk", in the bottom corner
fun draw_message() {
  text = message_text;
  if (wrong) text = "That password didn't work. Try again.";   # any other message comes back once this one goes
  if (text == "") message.SetOpacity(0);
  else {
    message.SetImage(Image.Text(text, 0.60, 0.63, 0.71));
    message.SetOpacity(1);
  }
}
fun show_message(text) { global.message_text = text; draw_message(); }
Plymouth.SetMessageFunction(show_message);

# The disk password prompt
fun ask_password(text, count) {
  global.asking = 1; global.asked_text = text; global.asked_count = count;
  track.SetOpacity(0); bar.SetOpacity(0);
  entry.SetOpacity(1); lock.SetOpacity(1); prompt.SetOpacity(1);
  entry.SetImage(entry_img); entry.SetPosition(cx - entry_img.GetWidth() / 2, ey0, 6);
  lock.SetImage(lock_img); lock.SetPosition(cx - entry_img.GetWidth() / 2 + 14 * k, ey0 + (entry_img.GetHeight() - lock_img.GetHeight()) / 2, 7);
  # Linux's own wording ends in the disk's long code. Any other question, such as a recovery key or a PIN, is shown as asked.
  if (text == "" || String(text).SubString(0, 32) == "Please enter passphrase for disk") {
    # Linux asks for the same disk again only when the password was wrong
    if (tried != "" && tried == asked_text && count == 0) global.wrong = 1;
    if (count > 0) global.wrong = 0;
    global.tried = "";
    draw_message();
    text = "Enter the password to unlock this disk";
  }
  p = Image.Text(text, 0.93, 0.94, 0.97);
  prompt.SetImage(p); prompt.SetPosition(cx - p.GetWidth() / 2, ey0 - p.GetHeight() - 14 * k, 6);
  for (i = 0; bullets[i] || i < count; i++) {
    if (!global.bullets[i]) global.bullets[i] = Sprite();
    if (i < count && i < 12) {   # the box fits 12 dots; longer passwords still work
      bullets[i].SetImage(bullet_img);
      bullets[i].SetPosition(cx - entry_img.GetWidth() / 2 + 14 * k + lock_img.GetWidth() + 14 * k + i * 22 * k, ey0 + (entry_img.GetHeight() - bullet_img.GetHeight()) / 2, 7);
      bullets[i].SetOpacity(1);
    } else {
      bullets[i].SetOpacity(0);
    }
  }
}
Plymouth.SetDisplayPasswordFunction(ask_password);

fun back_to_normal() {
  if (asking) global.tried = asked_text;
  global.asking = 0; global.wrong = 0;
  draw_message();
  entry.SetOpacity(0); lock.SetOpacity(0); prompt.SetOpacity(0);
  for (i = 0; bullets[i]; i++) bullets[i].SetOpacity(0);
  track.SetOpacity(1); bar.SetOpacity(1);
}
Plymouth.SetDisplayNormalFunction(back_to_normal);

layout();
''')

# ---------- 2. Installer art: the side panel and its logo, and the top bar. Claude Code matches the file names
# and sizes to what this Anaconda version expects.
I = _os.path.join(BASE, 'installer')
os.makedirs(I, exist_ok=True)
H2, W2 = 2000, 460
yy, xx = np.mgrid[0:H2, 0:W2].astype(np.float32)
top, bot = np.array(rgb01('#1B2146'))[::-1], np.array(rgb01(BG))[::-1]
img = top + (bot - top) * (yy / H2)[..., None] ** 0.7
s, ctx = surface(W2, H2)
for r, col, a in ((520, C1, 0.18), (760, C2, 0.14), (1020, C3, 0.12)):
    ctx.new_path(); ctx.arc(W2 * 1.15, H2 * 0.62, r, 0, 2 * math.pi); ctx.set_source_rgba(*rgb01(col), a); ctx.set_line_width(3); ctx.stroke()
a = np.frombuffer(s.get_data(), np.uint8).reshape(H2, W2, 4).astype(np.float32) / 255
img = img * (1 - a[..., 3:4]) + a[..., :3]
img = img * 255 + np.random.default_rng(3).normal(0, 1.2, (H2, W2))[..., None]
cv2.imwrite(f'{I}/sidebar-bg.png', np.clip(img, 0, 255).astype(np.uint8))
svg_png(f'{L}/orrery-lockup-stacked.svg', f'{I}/sidebar-logo.png', 280)
Ht, Wt = 120, 2400
img = np.zeros((Ht, Wt, 3), np.float32)
img[:] = np.array(rgb01('#121733'))[::-1]
xs = np.linspace(0, 1, Wt)[None, :, None]
img = img + (np.array(rgb01('#2A3570'))[::-1] - img) * np.exp(-((xs - 0.8) / 0.25) ** 2) * 0.7
cv2.imwrite(f'{I}/topbar-bg.png', np.clip(img * 255, 0, 255).astype(np.uint8))

# ---------- 3. Wallpapers to ship (JPEG, much smaller than the PNG masters), plus sign-in and lock versions,
# a little dimmer and softer so the sign-in box and clock read clearly over them.
WP = _os.path.join(BUILD, 'wallpapers')
SH = _os.path.join(BASE, 'wallpapers')
os.makedirs(SH, exist_ok=True)
for f in sorted(os.listdir(WP)):
    if f.endswith('.png'):
        im = cv2.imread(f'{WP}/{f}')
        cv2.imwrite(f'{SH}/{f[:-4]}.jpg', im, [cv2.IMWRITE_JPEG_QUALITY, 94, cv2.IMWRITE_JPEG_SAMPLING_FACTOR, cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444])
SG = _os.path.join(BASE, 'sign-in')
os.makedirs(SG, exist_ok=True)
for size in ('3840x2160', '1920x1080'):
    im = cv2.imread(f'{WP}/orrery-calm-companion-{size}.png').astype(np.float32)
    im = cv2.GaussianBlur(im, (0, 0), 2 if size == '1920x1080' else 4) * 0.72
    cv2.imwrite(f'{SG}/orrery-sign-in-{size}.jpg', np.clip(im, 0, 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 94])

# ---------- 4. Boot menu background (the menu only shows when held or after a failed start)
G = _os.path.join(BASE, 'boot-menu')
os.makedirs(G, exist_ok=True)
im = cv2.imread(f'{WP}/orrery-calm-companion-1920x1080.png').astype(np.float32) * 0.45
cv2.imwrite(f'{G}/background.png', np.clip(im, 0, 255).astype(np.uint8))

# ---------- 5. Terminal banner
os.makedirs(_os.path.join(BASE, 'terminal'), exist_ok=True)
open(_os.path.join(BASE, 'terminal', 'motd.txt'), 'w').write('''  Orrery {version}

  Updates install by themselves, and the last good build is kept.
  If an update won't start, Orrery goes back to the last good one by itself.

  Report a problem   https://github.com/vhizi/orrery-image/issues

  Hide this message  orrery-motd off
''')
print('ok')
