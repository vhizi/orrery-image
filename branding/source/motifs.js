// Orrery's unlock motifs: nine motif IDs drawn in every theme's own manner. The template is the design canvas's
// Card-Motifs board (same code); Comet, Orbit and Eclipse were added on 23 Dec 2026.  Run: node motifs.js
class Component {
  constructor(p) {
    
    this.MOT = [
      { k: 'strike', name: 'STRIKE', from: 'shooters' },
      { k: 'edge', name: 'EDGE', from: 'action, soulslikes' },
      { k: 'wake', name: 'WAKE', from: 'racing, sport' },
      { k: 'lattice', name: 'LATTICE', from: 'builders, strategy' },
      { k: 'sigil', name: 'SIGIL', from: 'RPGs' },
      { k: 'owl', name: 'NIGHT OWL', from: 'play through sunrise' },
      { k: 'comet', name: 'COMET', from: 'release day' },
      { k: 'orbit', name: 'ORBIT', from: 'the game you return to' },
      { k: 'eclipse', name: 'ECLIPSE', from: 'pull an eclipse card' }
    ];
    // c: main, fx, acc, alt · st: cursor, fill, trail, ring, glow, sw, riso, bgx
    this.TH = [
      { n: 'Calm companion', g: 'Launch five', bg: '#05060A', c: ['#A9BCFF', '#FFB38A', '#8FE3C7', '#C9B8FF'], st: { cur: 'dot', fill: false, trail: 'soft', ring: 'ripple', glow: 2.5, sw: 1.5, bgx: 'calm' } },
      { n: 'Spectrum holo', g: 'Launch five', bg: '#03050A', c: ['#4DE8FF', '#FF4FD8', '#FFB443', '#7C6CFF'], st: { cur: 'arrow', fill: false, trail: 'beam', ring: 'glow', glow: 2.2, sw: 1.8, bgx: 'holo' } },
      { n: 'Tactical bridge', g: 'Launch five', bg: '#0C1112', c: ['#57E3B0', '#57E3B0', '#FF6B4A', '#57E3B0'], st: { cur: 'reticle', fill: false, trail: 'ticks', ring: 'brackets', glow: 0, sw: 1.2, bgx: 'grid' } },
      { n: 'Aurora glass', g: 'Launch five', bg: '#07060F', c: ['#8EF0FF', '#FF8FD0', '#B9A2FF', '#FFD38E'], st: { cur: 'drop', fill: false, trail: 'glass', ring: 'glow', glow: 3, sw: 1.4, bgx: 'aurora' } },
      { n: 'Abyssal', g: 'Launch five', bg: '#020A10', c: ['#3CF2C5', '#FF5FA2', '#B9A2FF', '#7FD8FF'], st: { cur: 'dot', fill: false, trail: 'dots', ring: 'glow', glow: 2.6, sw: 1.4, bgx: 'deep' } },
      { n: 'Technicolour day', g: 'Bright', bg: '#F5F0E6', c: ['#1A1A2E', '#FF2E88', '#FFC400', '#00B386'], st: { cur: 'chunky', fill: true, trail: 'bold', ring: 'solid', glow: 0, sw: 5, bgx: 'stripe' } },
      { n: 'Technicolour night', g: 'Bright', bg: '#0E0A2E', c: ['#00E5FF', '#FF3DF5', '#FFE600', '#5CFF9D'], st: { cur: 'chunky', fill: true, trail: 'bold', ring: 'solid', glow: 2, sw: 5, bgx: 'stripeN' } },
      { n: 'Riso print', g: 'Bright', bg: '#F4EFE4', c: ['#1D1A2F', '#FF48B0', '#FFE800', '#00A95C'], st: { cur: 'arrow', fill: true, trail: 'bold', ring: 'halftone', glow: 0, sw: 4, riso: true, bgx: 'paper' } },
      { n: 'Monolith', g: 'Dark and stark', bg: '#000000', c: ['#FFFFFF', '#FFFFFF', '#FF3B2F', '#FFFFFF'], st: { cur: 'thin', fill: true, trail: 'hair', ring: 'hairdot', glow: 0, sw: 1, bgx: 'none' } },
      { n: 'Spectrum monolith', g: 'Dark and stark', bg: '#000000', c: ['#FFFFFF', '#FFFFFF', '#FF3D8B', '#2F6BFF'], st: { cur: 'thin', fill: true, trail: 'hair', ring: 'hairdot', glow: 0, sw: 1, bgx: 'spec' } },
      { n: 'Industrial', g: 'Dark and stark', bg: '#0B0904', c: ['#FFB547', '#FFB547', '#FF5A36', '#FFB547'], st: { cur: 'block', fill: false, trail: 'dash', ring: 'burst', glow: 1, sw: 1.6, bgx: 'hazard' } },
      { n: 'Colour-coded bridge', g: 'Colourful variants', bg: '#101218', c: ['#3D8BFF', '#FF3D9A', '#2EE59D', '#FF7A2F'], st: { cur: 'reticle', fill: false, trail: 'ticks', ring: 'brackets', glow: 0.8, sw: 1.3, bgx: 'grid' } },
      { n: 'Spectrum holo classic', g: 'Colourful variants', bg: '#03070B', c: ['#5CE1FF', '#FF9E3D', '#FF9E3D', '#5CE1FF'], st: { cur: 'arrow', fill: false, trail: 'beam', ring: 'glow', glow: 2.4, sw: 1.6, bgx: 'holo' } },
      { n: 'Reef', g: 'Colourful variants', bg: '#02131A', c: ['#3CF2E0', '#FF5FD2', '#B4FF4D', '#9D7BFF'], st: { cur: 'drop', fill: true, trail: 'dots', ring: 'ripple', glow: 1.6, sw: 1.6, bgx: 'reef' } }
    ];
  }
  poly(p) { return p.map((q) => q[0].toFixed(1) + ',' + q[1].toFixed(1)).join(' '); }
  sample(p, n) {
    const segs = []; let L = 0;
    for (let i = 1; i < p.length; i++) { const l = Math.hypot(p[i][0] - p[i - 1][0], p[i][1] - p[i - 1][1]); segs.push(l); L += l; }
    const out = [];
    for (let k = 0; k < n; k++) {
      let d = (k / (n - 1)) * L, i = 0;
      while (i < segs.length - 1 && d > segs[i]) { d -= segs[i]; i++; }
      const t = segs[i] ? d / segs[i] : 0; out.push([p[i][0] + (p[i + 1][0] - p[i][0]) * t, p[i][1] + (p[i + 1][1] - p[i][1]) * t]);
    }
    return out;
  }
  cursor(kind, x, y) {
    if (kind === 'dot') return { t: 'circle', x: x + 5, y: y + 5, r: 5 };
    if (kind === 'reticle') return { t: 'reticle', x: x + 7, y: y + 7 };
    if (kind === 'drop') return { t: 'path', d: 'M' + x + ' ' + y + ' C' + (x + 14) + ' ' + (y + 2) + ' ' + (x + 16) + ' ' + (y + 16) + ' ' + (x + 8) + ' ' + (y + 16) + ' C' + (x + 2) + ' ' + (y + 16) + ' ' + (x) + ' ' + (y + 10) + ' ' + x + ' ' + y + 'Z' };
    if (kind === 'chunky') return { t: 'path', d: 'M' + x + ' ' + y + ' l0 20 l5 -5 l4 8 l5 -2.5 l-4 -8 l7 0 Z', round: true };
    if (kind === 'block') return { t: 'path', d: 'M' + x + ' ' + y + ' h3 v3 h3 v3 h3 v3 h3 v3 h-6 v6 h-3 v-3 h-3 Z' };
    if (kind === 'thin') return { t: 'path', d: 'M' + x + ' ' + y + ' l0 15 l4 -4 l3 6 l2 -1 l-3 -6 l5 0 Z' };
    return { t: 'path', d: 'M' + x + ' ' + y + ' l0 17 l4.5 -4.5 l3.5 7 l3 -1.5 l-3.5 -7 l6.5 0 Z' };
  }
  prims(m, st) {
    const cur = (x, y) => Object.assign({ role: 'main' }, this.cursor(st.cur, x, y));
    if (m === 'strike') return [{ t: 'pts', p: [[46, 36], [160, 40]], role: 'fx' }, { t: 'ring', x: 170, y: 40, r: 7, role: 'acc' }, cur(20, 14)];
    if (m === 'edge') {
      const a = []; for (let i = 0; i <= 10; i++) { const t = i / 10, x = (1 - t) * (1 - t) * 50 + 2 * (1 - t) * t * 104 + t * t * 178, y = (1 - t) * (1 - t) * 64 + 2 * (1 - t) * t * (-6) + t * t * 42; a.push([x, y]); }
      return [{ t: 'pts', p: a, role: 'fx' }, { t: 'ring', x: 178, y: 42, r: 6, role: 'acc' }, { t: 'path', d: 'M24 14 l16 8 l-9 2 l-3 9 Z', role: 'main' }];
    }
    if (m === 'wake') return [{ t: 'pts', p: [[24, 28], [148, 30]], role: 'fx' }, { t: 'pts', p: [[42, 41], [148, 40]], role: 'fx2' }, { t: 'pts', p: [[60, 54], [148, 50]], role: 'fx' }, cur(152, 26)];
    if (m === 'lattice') {
      const out = [], nodes = [];
      [[18, 0], [39, 11], [60, 0]].forEach(([y, off]) => { for (let x = 74 + off; x <= 184; x += 22) nodes.push([x, y]); });
      nodes.forEach((a, i) => nodes.forEach((b, j) => { if (j > i) { const d = Math.hypot(a[0] - b[0], a[1] - b[1]); if (d < 25) out.push({ t: 'pts', p: [a, b], role: 'fx', short: true }); } }));
      nodes.forEach((n, i) => { if (i % 3 === 1) out.push({ t: 'ring', x: n[0], y: n[1], r: 3, role: 'acc', small: true }); });
      out.push(cur(20, 14));
      return out;
    }
    if (m === 'sigil') {
      const v = []; for (let i = 0; i < 5; i++) { const a = -Math.PI / 2 + i * 2 * Math.PI / 5; v.push([126 + 25 * Math.cos(a), 40 + 25 * Math.sin(a)]); }
      return [{ t: 'pts', p: [v[0], v[2], v[4], v[1], v[3], v[0]], role: 'fx' }, { t: 'ring', x: 126, y: 40, r: 5, role: 'acc' }, cur(22, 14)];
    }
    if (m === 'comet') {
      const a = []; for (let i = 0; i <= 12; i++) { const t = i / 12, x = (1 - t) * (1 - t) * 62 + 2 * (1 - t) * t * 104 + t * t * 150, y = (1 - t) * (1 - t) * 66 + 2 * (1 - t) * t * 58 + t * t * 30; a.push([x, y]); }
      const b = a.map((q, i) => [q[0] + 6 * (1 - i / 12), q[1] - 9 * (1 - i / 12)]);
      return [{ t: 'pts', p: b, role: 'fx2' }, { t: 'pts', p: a, role: 'fx' }, { t: 'pts', p: [[176, 12], [190, 22], [184, 58], [36, 62]], role: 'fx2', stars: true, nolink: true }, { t: 'ring', x: 152, y: 29, r: 6, role: 'acc' }, cur(20, 14)];
    }
    if (m === 'orbit') {
      const a = [], cx = 128, cy = 40, rot = -0.2; for (let i = 0; i <= 36; i++) { const t = i / 36 * 2 * Math.PI, x = 46 * Math.cos(t), y = 15 * Math.sin(t); a.push([cx + x * Math.cos(rot) - y * Math.sin(rot), cy + x * Math.sin(rot) + y * Math.cos(rot)]); }
      return [{ t: 'pts', p: a, role: 'fx' }, { t: 'ring', x: cx, y: cy, r: 6, role: 'acc' }, { t: 'circle', x: a[7][0], y: a[7][1], r: 3.5, role: 'fx2' }, cur(20, 14)];
    }
    if (m === 'eclipse') {
      return [{ t: 'corona', x: 128, y: 39, r: 15, role: 'acc' }, { t: 'ring', x: 128, y: 39, r: 15, role: 'acc' }, { t: 'disc', x: 131, y: 37, r: 12.5, role: 'fx' }, { t: 'pts', p: [[96, 39], [104, 39]], role: 'fx2' }, { t: 'pts', p: [[152, 39], [160, 39]], role: 'fx2' }, cur(20, 14)];
    }
    return [{ t: 'pts', p: [[132, 20], [150, 14], [168, 24], [182, 16], [176, 44]], role: 'fx2', stars: true }, { t: 'ring', x: 158, y: 58, r: 4, role: 'acc' },
      { t: 'path', d: 'M80 14 A26 26 0 1 0 104 58 A20 20 0 1 1 80 14 Z', role: 'main' }];
  }
  bgx(th) {
    const k = th.st.bgx, c = th.c;
    if (k === 'grid') { let s = ''; for (let x = 12; x < 200; x += 16) s += '<line x1="' + x + '" y1="0" x2="' + x + '" y2="78" stroke="' + c[0] + '" stroke-opacity="0.07"/>'; for (let y = 6; y < 78; y += 16) s += '<line x1="0" y1="' + y + '" x2="200" y2="' + y + '" stroke="' + c[0] + '" stroke-opacity="0.07"/>'; return s; }
    if (k === 'aurora') return '<circle cx="40" cy="10" r="40" fill="#5B3FD9" opacity="0.35" filter="url(#bl)"/><circle cx="170" cy="70" r="40" fill="#C04F98" opacity="0.28" filter="url(#bl)"/>';
    if (k === 'calm' || k === 'holo') return '<circle cx="100" cy="39" r="60" fill="' + c[1] + '" opacity="0.10" filter="url(#bl)"/>';
    if (k === 'stripe' || k === 'stripeN') { const cs = k === 'stripe' ? ['#2B44FF', '#FF2E88', '#FFC400', '#00B386', '#FF6A2B'] : ['#22F0FF', '#FF3DF2', '#FFE600', '#5CFF9D', '#FF7A2B']; return cs.map((q, i) => '<rect x="' + i * 40 + '" y="0" width="40" height="3" fill="' + q + '"/>').join(''); }
    if (k === 'hazard') { let s = '<rect x="0" y="72" width="200" height="6" fill="#FFB000"/>'; for (let x = -6; x < 200; x += 10) s += '<path d="M' + x + ' 78 l6 -6 h4 l-6 6 Z" fill="#120E06"/>'; return s; }
    if (k === 'deep' || k === 'reef') { let s = ''; const pts = [[12, 60], [30, 22], [64, 68], [92, 10], [118, 66], [190, 8], [196, 60], [140, 72]]; pts.forEach((q, i) => { s += '<circle cx="' + q[0] + '" cy="' + q[1] + '" r="' + (k === 'reef' ? 1.4 : 1) + '" fill="' + c[i % 4] + '" opacity="0.5"/>'; }); return s + '<rect x="0" y="50" width="200" height="28" fill="url(#deep)"/>'; }
    if (k === 'paper') { let s = ''; for (let x = 150; x < 200; x += 5) for (let y = 4; y < 34; y += 5) if ((x - 150) + (y - 4) < 50) s += '<circle cx="' + x + '" cy="' + y + '" r="0.9" fill="#F2D500"/>'; return s; }
    if (k === 'spec') return ['#4DE8FF', '#7C6CFF', '#FF4FD8', '#FFB443', '#5CFF9D'].map((q, i) => '<rect x="' + (16 + i * 8) + '" y="70" width="8" height="2" fill="' + q + '"/>').join('');
    return '';
  }
  draw(th, prims, ov, glowOK) {
    const st = th.st, col = (r) => ov || (r === 'main' ? th.c[0] : r === 'fx' ? th.c[1] : r === 'fx2' ? th.c[3] : th.c[2]);
    const gl = glowOK && st.glow ? ' filter="url(#gl)"' : '';
    let s = '';
    prims.forEach((p) => {
      const c = col(p.role), sw = p.short ? Math.max(1, st.sw * 0.5) : st.sw;
      if (p.t === 'pts') {
        const P = this.poly(p.p);
        if (p.stars) { p.p.forEach((q, i) => { s += '<circle cx="' + q[0] + '" cy="' + q[1] + '" r="' + (i % 2 ? 1.6 : 2.4) + '" fill="' + c + '"' + gl + '/>'; }); if (st.trail !== 'dots' && !p.nolink) s += '<polyline points="' + P + '" fill="none" stroke="' + c + '" stroke-opacity="0.35" stroke-width="0.8"' + (st.trail === 'dash' ? ' stroke-dasharray="3 3"' : '') + '/>'; return; }
        if (st.trail === 'beam') s += '<polyline points="' + P + '" fill="none" stroke="' + c + '" stroke-width="' + (sw * 1.6) + '" stroke-linecap="round" stroke-linejoin="round"' + gl + '/><polyline points="' + P + '" fill="none" stroke="#FFFFFF" stroke-width="0.8" stroke-opacity="0.9"/>';
        else if (st.trail === 'soft') s += '<polyline points="' + P + '" fill="none" stroke="' + c + '" stroke-width="7" stroke-opacity="0.18" stroke-linecap="round" stroke-linejoin="round"/><polyline points="' + P + '" fill="none" stroke="' + c + '" stroke-width="1.5" stroke-opacity="0.75" stroke-linecap="round"' + gl + '/>';
        else if (st.trail === 'glass') s += '<polyline points="' + P + '" fill="none" stroke="' + c + '" stroke-width="5" stroke-opacity="0.4" stroke-linecap="round" stroke-linejoin="round"' + gl + '/><polyline points="' + P + '" fill="none" stroke="#FFFFFF" stroke-width="0.8" stroke-opacity="0.6"/>';
        else if (st.trail === 'dots') { const n = p.short ? 3 : Math.max(5, Math.round(this.len(p.p) / 11)); this.sample(p.p, n).forEach((q, i) => { s += '<circle cx="' + q[0].toFixed(1) + '" cy="' + q[1].toFixed(1) + '" r="' + (p.short ? 1.2 : (1 + 2.6 * i / (n - 1))).toFixed(2) + '" fill="' + (i % 2 ? c : 'none') + '" stroke="' + c + '" stroke-width="0.8"' + gl + '/>'; }); }
        else if (st.trail === 'dash') s += '<polyline points="' + P + '" fill="none" stroke="' + c + '" stroke-width="' + sw + '" stroke-dasharray="6 4"' + gl + '/>';
        else if (st.trail === 'ticks') { s += '<polyline points="' + P + '" fill="none" stroke="' + c + '" stroke-width="0.9"/>'; if (!p.short) { const n = Math.max(4, Math.round(this.len(p.p) / 12)); this.sample(p.p, n).forEach((q) => { s += '<line x1="' + q[0].toFixed(1) + '" y1="' + (q[1] - 2.5).toFixed(1) + '" x2="' + q[0].toFixed(1) + '" y2="' + (q[1] + 2.5).toFixed(1) + '" stroke="' + c + '" stroke-width="1"/>'; }); } }
        else if (st.trail === 'bold') s += '<polyline points="' + P + '" fill="none" stroke="' + c + '" stroke-width="' + (p.short ? 2.5 : sw) + '" stroke-linecap="round" stroke-linejoin="round"' + gl + '/>';
        else s += '<polyline points="' + P + '" fill="none" stroke="' + c + '" stroke-width="' + sw + '"/>';
      } else if (p.t === 'ring') {
        const r = p.r;
        if (st.ring === 'glow') s += '<circle cx="' + p.x + '" cy="' + p.y + '" r="' + r + '" fill="none" stroke="' + c + '" stroke-width="1.5"' + gl + '/><circle cx="' + p.x + '" cy="' + p.y + '" r="' + (r * 0.35) + '" fill="' + c + '"/>';
        else if (st.ring === 'ripple') [1, 1.7, 2.4].forEach((k, i) => { s += '<circle cx="' + p.x + '" cy="' + p.y + '" r="' + (r * k * (p.small ? 0.6 : 1)) + '" fill="none" stroke="' + c + '" stroke-opacity="' + (0.9 - i * 0.3) + '" stroke-width="1.2"' + gl + '/>'; });
        else if (st.ring === 'brackets') { const q = r + 4, L = p.small ? 2 : 4; [[-1, -1], [1, -1], [1, 1], [-1, 1]].forEach(([sx, sy]) => { const x = p.x + sx * q, y = p.y + sy * q; s += '<path d="M' + x + ' ' + (y - sy * L) + ' L' + x + ' ' + y + ' L' + (x - sx * L) + ' ' + y + '" fill="none" stroke="' + c + '" stroke-width="1.2"/>'; }); s += '<circle cx="' + p.x + '" cy="' + p.y + '" r="1.4" fill="' + c + '"/>'; }
        else if (st.ring === 'burst') { let d = ''; for (let i = 0; i < 16; i++) { const a = i * Math.PI / 8, rr = i % 2 ? r * 0.4 : r * 1.3; d += (i ? 'L' : 'M') + (p.x + rr * Math.cos(a)).toFixed(1) + ' ' + (p.y + rr * Math.sin(a)).toFixed(1); } s += '<path d="' + d + 'Z" fill="' + c + '"' + gl + '/>'; }
        else if (st.ring === 'solid') s += '<circle cx="' + p.x + '" cy="' + p.y + '" r="' + (r * 1.1) + '" fill="' + c + '"' + gl + '/>';
        else if (st.ring === 'halftone') { for (let x = -r; x <= r; x += 2.6) for (let y = -r; y <= r; y += 2.6) if (x * x + y * y <= r * r) s += '<circle cx="' + (p.x + x).toFixed(1) + '" cy="' + (p.y + y).toFixed(1) + '" r="1" fill="' + c + '"/>'; }
        else s += '<circle cx="' + p.x + '" cy="' + p.y + '" r="' + (r * 0.45) + '" fill="' + c + '"/>';
      } else if (p.t === 'corona') {
        const w = Math.max(1.2, st.sw * 0.8), rw = Math.max(1, st.sw * 0.5);
        s += '<circle cx="' + p.x + '" cy="' + p.y + '" r="' + p.r + '" fill="none" stroke="' + c + '" stroke-width="' + w + '"' + gl + '/>';
        for (let i = 0; i < 12; i++) { const a = i * Math.PI / 6 + 0.26, r1 = p.r + 3, r2 = p.r + (i % 2 ? 6 : 9); s += '<line x1="' + (p.x + r1 * Math.cos(a)).toFixed(1) + '" y1="' + (p.y + r1 * Math.sin(a)).toFixed(1) + '" x2="' + (p.x + r2 * Math.cos(a)).toFixed(1) + '" y2="' + (p.y + r2 * Math.sin(a)).toFixed(1) + '" stroke="' + c + '" stroke-width="' + rw + '" stroke-linecap="round"' + gl + '/>'; }
      } else if (p.t === 'disc') {
        s += '<circle cx="' + p.x + '" cy="' + p.y + '" r="' + p.r + '" fill="' + th.bg + '" stroke="' + c + '" stroke-width="' + Math.max(1, st.sw * 0.7) + '"/>';
      } else if (p.t === 'circle') {
        s += st.fill ? '<circle cx="' + p.x + '" cy="' + p.y + '" r="' + p.r + '" fill="' + c + '"' + gl + '/>' : '<circle cx="' + p.x + '" cy="' + p.y + '" r="' + p.r + '" fill="' + c + '" fill-opacity="0.25" stroke="' + c + '" stroke-width="1.5"' + gl + '/>';
      } else if (p.t === 'reticle') {
        s += '<circle cx="' + p.x + '" cy="' + p.y + '" r="6" fill="none" stroke="' + c + '" stroke-width="1.2"/><path d="M' + (p.x - 10) + ' ' + p.y + 'h6M' + (p.x + 4) + ' ' + p.y + 'h6M' + p.x + ' ' + (p.y - 10) + 'v6M' + p.x + ' ' + (p.y + 4) + 'v6" stroke="' + c + '" stroke-width="1.2"/>';
      } else {
        s += st.fill ? '<path d="' + p.d + '" fill="' + c + '" stroke="' + (th.bg) + '" stroke-width="1" stroke-linejoin="round"' + gl + '/>' : '<path d="' + p.d + '" fill="' + c + '" fill-opacity="0.18" stroke="' + c + '" stroke-width="' + Math.max(1.2, st.sw * 0.8) + '" stroke-linejoin="round"' + gl + '/>';
      }
    });
    return s;
  }
  len(p) { let L = 0; for (let i = 1; i < p.length; i++) L += Math.hypot(p[i][0] - p[i - 1][0], p[i][1] - p[i - 1][1]); return L; }
  tile(th, m) {
    const pr = this.prims(m, th.st);
    let s = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 78"><defs><filter id="gl" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="' + (th.st.glow || 1) + '" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter><filter id="bl" x="-100%" y="-100%" width="300%" height="300%"><feGaussianBlur stdDeviation="14"/></filter><linearGradient id="deep" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="' + th.c[3] + '" stop-opacity="0"/><stop offset="1" stop-color="' + th.c[3] + '" stop-opacity="0.18"/></linearGradient></defs>';
    s += '<rect width="200" height="78" fill="' + th.bg + '"/>' + this.bgx(th);
    if (th.st.riso) s += '<g transform="translate(1.8 1.4)" opacity="0.85" style="mix-blend-mode:multiply">' + this.draw(th, pr, th.c[3], false) + '</g><g style="mix-blend-mode:multiply">' + this.draw(th, pr, null, false) + '</g>';
    else s += this.draw(th, pr, null, true);
    return s.replace('<svg ', '<svg width="400" height="156" ') + '</svg>';
  }
  renderVals() {
    if (!this._rows) {
      this._rows = this.TH.map((th, i) => ({
        name: th.n, group: th.g.toUpperCase(),
        labelStyle: 'position: absolute; left: 40px; top: ' + (186 + i * 80) + 'px; width: 250px; height: 70px; display: flex; flex-direction: column; justify-content: center; border-left: 3px solid ' + th.c[1] + '; padding-left: 12px; box-sizing: border-box',
        tiles: this.MOT.map((m, j) => ({ src: this.tile(th, m.k), alt: m.name + ' in ' + th.n, style: 'position: absolute; left: ' + (310 + j * 210) + 'px; top: ' + (182 + i * 80) + 'px; width: 200px; height: 78px; border-radius: 4px; display: block; box-shadow: 0 0 0 1px #ffffff14' }))
      }));
    }
    return {
      heads: this.MOT.map((m, j) => ({ name: m.name, from: m.from.toUpperCase(), style: 'position: absolute; left: ' + (310 + j * 210) + 'px; top: 136px; width: 200px' })),
      rows: this._rows
    };
  }
}

const C = new Component(); const fs = require('fs');
const out = {}; C.TH.forEach((th) => { out[th.n] = {}; C.MOT.forEach((m) => { out[th.n][m.k] = C.tile(th, m.k); }); });
// writes every motif in every theme as branding/motifs/<motif>/<theme>.svg
const path = require('path'); const ids = {'Calm companion':'calm','Spectrum holo':'spholo','Tactical bridge':'tac','Aurora glass':'aur','Abyssal':'aby','Technicolour day':'day','Technicolour night':'night','Riso print':'riso','Monolith':'mono','Spectrum monolith':'spmono','Industrial':'ind','Colour-coded bridge':'spbridge','Spectrum holo classic':'holo','Reef':'reef'};
const B = path.join(__dirname, '..', 'motifs'); for (const n in out) for (const k in out[n]) { fs.mkdirSync(path.join(B, k), { recursive: true }); fs.writeFileSync(path.join(B, k, ids[n] + '.svg'), out[n][k] + '\n'); }
if (process.argv.includes('--json')) fs.writeFileSync('tiles.json', JSON.stringify({ mot: C.MOT, th: C.TH.map(t => ({n: t.n, g: t.g, c: t.c})), tiles: out }));
