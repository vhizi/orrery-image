# Orrery's nine sound sets, one per Juno shell family, synthesised from scratch (no samples, nothing borrowed).
#
#   python3 sounds.py            (needs numpy, scipy and ffmpeg with libvorbis)
#
# Writes kde/sounds/orrery-<set>/ as freedesktop sound themes (index.theme + stereo/*.oga), so KDE plays them for
# its own events, plus Orrery's own events under orrery-*.oga names. And preview/sounds/<set>.oga: every sound in turn.
#
# Events (freedesktop name -> what it is):
#   message-new-instant  a notification            dialog-warning   a warning          dialog-error  an error
#   complete             something finished         device-added     plugged in         device-removed unplugged
#   service-login        signing in                 orrery-juno      Juno speaks up     orrery-launch launching a game
#   orrery-unlock        an unlock is earned        orrery-card      a card is revealed
import os, shutil, subprocess, tempfile
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(BASE, 'kde', 'sounds')
PREV = os.path.join(BASE, 'preview', 'sounds')
SR = 48000
rng = np.random.default_rng(7)

def t_(d):
    return np.arange(int(d * SR)) / SR

def env(n, a, r, curve=4.0):
    """Attack then exponential-ish release over n samples."""
    e = np.ones(n)
    na = max(1, int(a * SR))
    e[:na] = np.linspace(0, 1, na) ** 1.5
    rest = n - na
    if rest > 0:
        e[na:] = np.exp(-curve * np.linspace(0, 1, rest)) * (1 - np.linspace(0, 1, rest) ** 6)
    return e

def lp(x, f, order=2):
    return sosfilt(butter(order, min(f, SR / 2 - 100), 'low', fs=SR, output='sos'), x)

def hp(x, f, order=2):
    return sosfilt(butter(order, f, 'high', fs=SR, output='sos'), x)

def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, min(hi, SR / 2 - 100)], 'band', fs=SR, output='sos'), x)

def hz(semi, root):
    return root * 2 ** (semi / 12)

def reverb(stereo, size=1.2, mix=0.25, tone=6000):
    n = int(size * SR)
    out = []
    for ch in range(2):
        ir = rng.standard_normal(n) * np.exp(-6 * np.linspace(0, 1, n))
        ir = lp(ir, tone)
        ir /= np.sqrt(np.sum(ir ** 2))
        w = fftconvolve(stereo[ch], ir)
        out.append(np.pad(w, (0, max(0, len(stereo[ch]) + n - len(w))))[:len(stereo[ch]) + n])
    dry = [np.pad(stereo[ch], (0, n)) for ch in range(2)]
    return np.array([dry[ch] * (1 - mix) + out[ch] * mix for ch in range(2)])

def delay(stereo, secs, fb, mix):
    d = int(secs * SR)
    n = stereo.shape[1] + d * 6
    y = np.zeros((2, n)); y[:, :stereo.shape[1]] = stereo
    wet = np.zeros((2, n))
    for k in range(1, 6):
        g = fb ** k
        ch = k % 2  # ping-pong
        wet[ch, d * k:d * k + stereo.shape[1]] += stereo[ch] * g
    return y + wet * mix

# ---------- voices: (frequency, duration, velocity) -> mono samples ----------
def v_pad(f, d, v):
    t = t_(d + 0.6)
    x = sum(np.sin(2 * np.pi * f * (1 + dt) * t) for dt in (-0.004, 0, 0.0035)) / 3
    x += 0.25 * np.sin(2 * np.pi * 2 * f * t)
    return lp(x, 2400) * env(len(t), 0.12, 0, 3.0) * v

def v_arp(f, d, v):
    t = t_(d + 0.15)
    x = sum(np.sin(2 * np.pi * f * k * t) / k for k in range(1, 9))  # bright saw-like
    return lp(x, 7000) * env(len(t), 0.004, 0, 7) * v * 0.55

def v_relay(f, d, v):
    t = t_(0.12)
    click = rng.standard_normal(len(t)) * np.exp(-t * 260)
    beep = np.sign(np.sin(2 * np.pi * f * t)) * env(len(t), 0.002, 0, 9) * 0.35
    return (bp(click, 1500, 7000) * 0.9 + lp(beep, 5000)) * v

def v_glass(f, d, v):
    t = t_(max(d, 1.6))
    parts = [(1, 1, 1.2), (2.76, 0.45, 2.2), (5.4, 0.25, 3.5), (8.93, 0.12, 5)]  # bell-like, inharmonic
    x = sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t * dcy) for r, a, dcy in parts)
    return x * env(len(t), 0.003, 0, 0.5) * v * 0.6

def v_sonar(f, d, v):
    """A soft underwater ping: gentle attack, a small pitch settle, dark and round."""
    t = t_(1.4)
    sweep = f * (1 + 0.015 * np.exp(-t * 12))
    ph = 2 * np.pi * np.cumsum(sweep) / SR
    x = np.sin(ph) + 0.12 * np.sin(2 * ph)
    return lp(x, 1600) * env(len(t), 0.012, 0, 3.2) * v * 0.8

def v_pop(f, d, v):
    t = t_(d + 0.12)
    x = np.sign(np.sin(2 * np.pi * f * t)) * 0.5 + np.sin(2 * np.pi * f * 2 * t) * 0.3
    cut = 900 + 5000 * np.exp(-t * 25)
    y = np.zeros_like(x)  # a filter sweep, done in short blocks
    blk = 256
    for i in range(0, len(x), blk):
        y[i:i + blk] = lp(x[max(0, i - 512):i + blk], cut[i])[-len(x[i:i + blk]):]
    return y * env(len(t), 0.002, 0, 5) * v * 0.7

def v_paper(f, d, v):
    """A pencil tap on paper with a small stamp of ink: a woody knock at the note's pitch, a short paper brush."""
    t = t_(0.35)
    knock = (np.sin(2 * np.pi * f * t) + 0.4 * np.sin(2 * np.pi * f * 2.7 * t)) * np.exp(-t * 32)
    n = rng.standard_normal(len(t))
    brush = bp(n, 1200, 4500) * np.exp(-t * 55) * 0.18
    return (knock * 0.8 + brush) * v

def v_tone(f, d, v):
    t = t_(d + 0.4)
    return np.sin(2 * np.pi * f * t) * env(len(t), 0.006, 0, 3.2) * v * 0.8

def v_machine(f, d, v):
    """A tuned steel bar struck with a soft mallet, and a breath of air: workshop, not alarm."""
    t = t_(0.9)
    modes = [(1, 1, 5), (2.0, 0.35, 8), (3.01, 0.18, 12), (4.2, 0.06, 18)]  # nearly harmonic, so it sounds tuned
    x = sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t * k) for r, a, k in modes)
    air = bp(rng.standard_normal(len(t)), 2500, 7000) * np.exp(-t * 45) * 0.06
    return lp(x + air, 5000) * env(len(t), 0.004, 0, 1) * v * 0.6

# ---------- the sets ----------
# root: Hz of note 0; voice; space: reverb size and mix; delay: ping-pong (secs, feedback, mix) or None
SETS = {
    'soft-pads':        dict(name='Soft pads',        voice=v_pad,     root=392.0, rev=(2.2, 0.35), dly=None,              themes='Calm companion'),
    'bright-arpeggios': dict(name='Bright arpeggios', voice=v_arp,     root=523.3, rev=(1.0, 0.2),  dly=(0.11, 0.45, 0.4), themes='Spectrum holo, Spectrum holo classic'),
    'relays':           dict(name='Relays and clicks', voice=v_relay,  root=880.0, rev=(0.4, 0.12), dly=None,              themes='Tactical bridge, Colour-coded bridge'),
    'glass-chimes':     dict(name='Glass chimes',     voice=v_glass,   root=659.3, rev=(2.6, 0.35), dly=(0.18, 0.3, 0.2),  themes='Aurora glass'),
    'sonar':            dict(name='Sonar',            voice=v_sonar,   root=440.0, rev=(2.0, 0.3, 2600), dly=(0.26, 0.35, 0.22), themes='Abyssal, Reef'),
    'pop-synth':        dict(name='Pop synth',        voice=v_pop,     root=523.3, rev=(0.6, 0.12), dly=None,              themes='Technicolour day, Technicolour night'),
    'paper-and-print':  dict(name='Paper and print',  voice=v_paper,   root=587.3, rev=(0.45, 0.1),  dly=None,              themes='Riso print'),
    'single-tones':     dict(name='Single tones',     voice=v_tone,    root=880.0, rev=(1.2, 0.15), dly=None,              themes='Monolith, Spectrum monolith'),
    'machine-shop':     dict(name='Machine shop',     voice=v_machine, root=329.6, rev=(0.9, 0.18, 4500), dly=None,              themes='Industrial'),
}

# Each event: notes as (start s, semitone, length s, velocity). The same gestures in every set, so a sound means the
# same thing whichever theme is on; only the voice and space change. Single tones plays only the first note of each.
EVENTS = {
    'message-new-instant': [(0, 0, 0.18, 0.8), (0.11, 7, 0.3, 0.7)],
    'dialog-warning':      [(0, 5, 0.2, 0.8), (0.2, 5, 0.3, 0.8)],
    'dialog-error':        [(0, 5, 0.2, 0.9), (0.17, -2, 0.45, 0.9)],
    'complete':            [(0, 0, 0.2, 0.7), (0.09, 4, 0.2, 0.7), (0.18, 7, 0.5, 0.8)],
    'device-added':        [(0, 0, 0.15, 0.7), (0.1, 12, 0.25, 0.7)],
    'device-removed':      [(0, 12, 0.15, 0.7), (0.1, 0, 0.25, 0.7)],
    'service-login':       [(0, -12, 1.4, 0.5), (0.0, -5, 1.4, 0.4), (0.25, 4, 1.2, 0.5), (0.5, 7, 1.2, 0.5), (0.75, 14, 1.0, 0.45)],
    'orrery-juno':         [(0, 7, 0.16, 0.7), (0.13, 11, 0.16, 0.65), (0.26, 14, 0.4, 0.7)],
    'orrery-launch':       [(0, -5, 0.15, 0.6), (0.07, 0, 0.15, 0.65), (0.14, 4, 0.15, 0.7), (0.21, 7, 0.15, 0.75), (0.28, 12, 0.6, 0.85)],
    'orrery-unlock':       [(0, 7, 0.15, 0.7), (0.1, 12, 0.15, 0.75), (0.2, 16, 0.15, 0.8), (0.3, 19, 0.7, 0.85)],
    'orrery-card':         [(0, 12, 0.1, 0.4), (0.06, 16, 0.1, 0.45), (0.12, 19, 0.1, 0.5), (0.18, 24, 0.1, 0.55), (0.3, 0, 0.9, 0.8), (0.3, 7, 0.9, 0.6)],
}

MAX_LEN = {'message-new-instant': 1.4, 'dialog-warning': 1.4, 'dialog-error': 1.6, 'device-added': 1.2,
           'device-removed': 1.2, 'complete': 1.8, 'orrery-juno': 1.6, 'orrery-launch': 2.4, 'orrery-unlock': 2.6,
           'orrery-card': 2.8, 'service-login': 4.0}  # seconds: short events stay out of the way

def render(sset, notes, cap=3.0):
    voice = sset['voice']
    if voice is v_tone and notes is not EVENTS['dialog-warning'] and notes is not EVENTS['dialog-error']:
        notes = notes[-1:]  # one pure note, the gesture's last; warning and error keep their two
    parts = []
    for i, (st, semi, d, vel) in enumerate(notes):
        x = voice(hz(semi, sset['root']), d, vel)
        pan = 0.5 + 0.25 * np.sin(i * 1.7)
        parts.append((int(st * SR), x, pan))
    n = max(s + len(x) for s, x, _ in parts)
    y = np.zeros((2, n))
    for s, x, pan in parts:
        y[0, s:s + len(x)] += x * np.cos(pan * np.pi / 2)
        y[1, s:s + len(x)] += x * np.sin(pan * np.pi / 2)
    if sset['dly']:
        y = delay(y, *sset['dly'])
    y = reverb(y, *sset['rev'])
    # trim silence, fade the tail, and set a common loudness: peak at -3 dBFS, RMS near -20 dBFS
    a = np.abs(y).max(axis=0)
    last = np.nonzero(a > 1e-3 * a.max())[0][-1] + int(0.05 * SR)
    y = y[:, :min(last, int(cap * SR))]
    fade = min(int((0.35 if y.shape[1] >= int(cap * SR) - 1 else 0.08) * SR), y.shape[1])
    y[:, -fade:] *= np.linspace(1, 0, fade)
    rms = np.sqrt(np.mean(y ** 2)) + 1e-9
    y *= min(10 ** (-20 / 20) / rms, 10 ** (-3 / 20) / np.abs(y).max())
    return y

def write_oga(path, y):
    with tempfile.NamedTemporaryFile(suffix='.raw', delete=False) as f:
        f.write((y.T * 32767).astype('<i2').tobytes())
        raw = f.name
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 's16le', '-ar', str(SR), '-ac', '2', '-i', raw,
                    '-c:a', 'libvorbis', '-q:a', '5', path], check=True)
    os.unlink(raw)

def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(PREV, exist_ok=True)
    for key, s in SETS.items():
        d = os.path.join(OUT, f'orrery-{key}')
        st = os.path.join(d, 'stereo'); os.makedirs(st)
        open(os.path.join(d, 'index.theme'), 'w').write(
            f'[Sound Theme]\nName=Orrery {s["name"]}\nComment=Orrery\u2019s {s["name"]} sounds ({s["themes"]})\n'
            f'Inherits=ocean,freedesktop\nDirectories=stereo\n\n[stereo]\nOutputProfile=stereo\n')
        reel = []
        for ev, notes in EVENTS.items():
            y = render(s, notes, MAX_LEN[ev])
            write_oga(os.path.join(st, f'{ev}.oga'), y)
            reel += [y, np.zeros((2, int(0.6 * SR)))]
        write_oga(os.path.join(PREV, f'{key}.oga'), np.concatenate(reel, axis=1))
        print('wrote', s['name'])

if __name__ == '__main__':
    main()
