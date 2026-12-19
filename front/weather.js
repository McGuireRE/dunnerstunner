/* Riviera weather (Tim, 19 Dec 2026: "the in-joke about dunedin is that it is the riviera of the south"; 12:11pm answers: sign, snow to
   come and go within 30s, all 3 scenes, cameos yes, viewer can pause or fast forward). The moving layer over the front page scenes:
   a summer's day with squalls, hail, sleet and now and then snow that settles and melts, plus cameos.
   Flat shapes only, no pictures. Stops when the tab is hidden; still for people who ask for less motion.
   The look switch (Tim, 19 Dec 2026): in the elegant look (data-look on <html>) everything stands still and nothing shows, and the
   animation frame is stopped; back in fun it starts again as on arrival. */
(function () {
  'use strict';
  var NS = 'http://www.w3.org/2000/svg';
  var main = document.getElementById('poster');
  var scenes = [].slice.call(document.querySelectorAll('.scene'));
  var rm0 = window.matchMedia('(prefers-reduced-motion: reduce)').matches, lessMotion = rm0;
  var root = document.documentElement;
  function active() { return root.getAttribute('data-look') !== 'elegant'; }
  function el(tag, a, p) { var e = document.createElementNS(NS, tag); for (var k in a) e.setAttribute(k, a[k]); if (p) p.appendChild(e); return e; }
  function rnd(a, b) { return a + Math.random() * (b - a); }
  function pick(a) { return a[Math.floor(Math.random() * a.length)]; }
  function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }

  // ---------- layers: one drawing over the scene (clouds, cameos) and one canvas for falling weather
  var ov = el('svg', { 'class': 'wxs', viewBox: '0 0 1280 800', 'aria-hidden': 'true', focusable: 'false' });
  var cv = document.createElement('canvas'); cv.className = 'wxc'; cv.setAttribute('aria-hidden', 'true');
  scenes[scenes.length - 1].after(ov); ov.after(cv);
  var ctx = cv.getContext('2d');
  var defs = el('defs', {}, ov);
  var seaClip = el('clipPath', { id: 'wxSea' }, defs);
  var seaPath = el('path', { 'clip-rule': 'evenodd', d: '' }, seaClip);
  var probe = el('path', { d: 'M0 0' }, defs);
  var dim = el('rect', { x: -1280, y: 0, width: 3840, height: 800, fill: '#1E2E3B', opacity: 0 }, ov);
  var skyG = el('g', {}, ov);
  var cloudG = el('g', {}, ov);
  var seaG = el('g', { 'clip-path': 'url(#wxSea)' }, ov);
  var landG = el('g', {}, ov);

  // ---------- where the ground is, per scene (the top of the front hill), and what part of the drawing is on screen
  var cur = Number(main.getAttribute('data-scene')) || 0, ground = [], B = {};
  var dpr = Math.min(2, window.devicePixelRatio || 1);
  function buildGround() {
    var ps = scenes[cur].querySelectorAll(':scope > path'), d = ps[ps.length - 1].getAttribute('d');
    probe.setAttribute('d', d);
    var L = probe.getTotalLength(), t = [];
    for (var i = 0; i <= 320; i++) t[i] = 800;
    for (var s = 0; s <= L; s += 2) { var p = probe.getPointAtLength(s); if (p.y < 799 && p.x >= 0 && p.x <= 1280) { var b = Math.round(p.x / 4); if (p.y < t[b]) t[b] = p.y; } }
    for (var j = 1; j <= 320; j++) if (t[j] >= 800) t[j] = t[j - 1];
    ground = t;
    var sea = [[404, 472, 494, 324, 792, 524], [404, 470, 476, 330, 804, 530], [0, 0, 0, 0, 0, 0]][cur];
    seaPath.setAttribute('d', 'M-1280 ' + sea[0] + 'H2560V' + sea[1] + 'H-1280Z M' + sea[2] + ' ' + sea[3] + 'H' + sea[4] + 'V' + sea[5] + 'H' + sea[2] + 'Z');
  }
  function gy(x) { x = x < 0 ? -x : x > 1280 ? 2560 - x : x; return ground[Math.round(clamp(x, 0, 1280) / 4)]; }
  function measure() {
    var r = scenes[cur].getBoundingClientRect(), m = main.getBoundingClientRect();
    B = { l: r.left - m.left, t: r.top - m.top, w: r.width, h: r.height, W: m.width, H: m.height };
    B.k = B.w / 1280; B.x0 = Math.max(-1200, -B.l / B.k); B.x1 = Math.min(2480, (B.W - B.l) / B.k); B.span = B.x1 - B.x0;
    ov.style.left = B.l + 'px'; ov.style.top = B.t + 'px'; ov.style.width = B.w + 'px'; ov.style.height = B.h + 'px';
    cv.width = Math.round(B.W * dpr); cv.height = Math.round(B.H * dpr); cv.style.width = B.W + 'px'; cv.style.height = B.H + 'px';
  }
  function Gy(xs) { return B.t + gy((xs - B.l) / B.k) * B.k; }

  // ---------- settled snow, laid into each scene at the right depth so the house still stands in front
  var SNOW = [
    [{ d: 'M0 372', fill: 0.6, cap: 12 }, { d: 'M0 402', fill: 0.5, cap: 10 }, { d: 'M0 560', fill: 0.55, cap: 10 }, { blob: '#0E4A54' },
      { after: 'M524 414', path: 'M505 406 L560 340 H720 L775 406', w: 9 }, { after: 'M524 414', path: 'M530 408 L586 336 L642 408', w: 7 },
      { afterRect: '700,326', path: 'M699 326 H723', w: 10 }, { d: 'M0 620', cap: 10 }],
    [{ d: 'M860 420 L930 330 L1060', fill: 0.55, cap: 10 }, { d: 'M860 420 L930 330 L980', fill: 0.4 }, { d: 'M0 516', fill: 0.85, cap: 8 },
      { after: 'M490 396 L556', path: 'M490 396 L556 324 L622 396', w: 9 }, { after: 'M630 346V398', path: 'M576 396 L612 346 H748 L788 396', w: 10 },
      { afterRect: '724,314', path: 'M723 314 H753', w: 9 }, { after: 'M636 406V420', path: 'M614 412 Q616 404 628 404 H790', w: 7 }, { after: 'M828 506', thermo: 'M843 414 L831 490' }, { d: 'M0 588', cap: 10 }],
    [{ d: 'M0 420 L240', fill: 0.5, cap: 12 }, { d: 'M0 500 C260', fill: 0.45, cap: 10 }, { blob: '#0F4F50' },
      { after: 'M500 424', path: 'M503 420 L548 357 H732 L777 420', w: 11 }, { afterRect: '560,330', path: 'M559 330 H587', w: 10 }, { d: 'M0 610', cap: 10 }]
  ];
  var fx = [], level = 0;
  function openD(d) { return d.replace(/\s*V\s*\d+\s*H\s*\d+\s*Z\s*$/i, ''); }
  function after(ref, node) { ref.parentNode.insertBefore(node, ref.nextSibling); return node; }
  SNOW.forEach(function (list, i) {
    var sc = scenes[i], paths = [].slice.call(sc.querySelectorAll('path'));
    list.forEach(function (it) {
      if (it.d) paths.filter(function (p) { return (p.getAttribute('d') || '').indexOf(it.d) === 0; }).forEach(function (p) {
        var last = p;
        if (it.fill) { var f = el('path', { 'class': 'wxfx', d: p.getAttribute('d'), fill: '#FFFFFF', 'fill-opacity': 0 }); last = after(p, f); fx.push({ t: 'fill', e: f, op: it.fill }); }
        if (it.cap) { var c = el('path', { 'class': 'wxfx', d: openD(p.getAttribute('d')), fill: 'none', stroke: '#FFFFFF', 'stroke-width': 0, 'stroke-linecap': 'round', 'stroke-linejoin': 'round' }); after(last, c); fx.push({ t: 'cap', e: c, w: it.cap }); }
      });
      if (it.blob) [].forEach.call(sc.querySelectorAll('ellipse[fill="' + it.blob + '"]'), function (e) {
        var cx = +e.getAttribute('cx'), cy = +e.getAttribute('cy'), rx = +e.getAttribute('rx'), ry = +e.getAttribute('ry');
        var b = el('ellipse', { 'class': 'wxfx', cx: cx, cy: cy - ry * 0.62, rx: rx * 0.72, ry: ry * 0.38, fill: '#FFFFFF', 'fill-opacity': 0 }); after(e, b); fx.push({ t: 'blob', e: b });
      });
      if (it.after || it.afterRect) {
        var refs = it.after ? paths.filter(function (p) { return (p.getAttribute('d') || '').indexOf(it.after) === 0; })
          : [].filter.call(sc.querySelectorAll('rect'), function (r) { return r.getAttribute('x') + ',' + r.getAttribute('y') === it.afterRect; });
        refs.forEach(function (r) {
          if (it.thermo) { var tp = el('path', { 'class': 'wxfx', d: it.thermo, stroke: '#FFFFFF', 'stroke-width': 6, fill: 'none' }); after(r, tp); var Lt = 78; tp.setAttribute('stroke-dasharray', Lt + ' ' + Lt); tp.setAttribute('stroke-dashoffset', Lt); fx.push({ t: 'thermo', e: tp, L: Lt }); return; }
          var c = el('path', { 'class': 'wxfx', d: it.path, fill: 'none', stroke: '#FFFFFF', 'stroke-width': 0, 'stroke-linecap': 'round', 'stroke-linejoin': 'round' }); after(r, c); fx.push({ t: 'cap', e: c, w: it.w });
        });
      }
    });
  });
  function setLevel(v) {
    level = v;
    fx.forEach(function (f) {
      if (f.t === 'fill') f.e.setAttribute('fill-opacity', (v * f.op).toFixed(3));
      else if (f.t === 'cap') f.e.setAttribute('stroke-width', (v * f.w).toFixed(2));
      else if (f.t === 'blob') f.e.setAttribute('fill-opacity', v.toFixed(3));
      else if (f.t === 'thermo') f.e.setAttribute('stroke-dashoffset', (f.L * (1 - v)).toFixed(1));
    });
  }

  // ---------- weather
  var KINDS = {
    squall: { dur: 14, rate: 300, wind: 320, dim: 0.32, cloud: ['#6F7E8A', '#5E6C78'] },
    hail: { dur: 9, rate: 120, wind: 70, dim: 0.2, cloud: ['#AEB9C2', '#98A5AF'] },
    sleet: { dur: 11, rate: 190, wind: 170, dim: 0.22, cloud: ['#97A4AE', '#84929D'] },
    snow: { dur: 10, rate: 130, wind: 35, dim: 0.12, cloud: ['#D3DBE1', '#C3CCD3'] }
  };
  var W = null, parts = [], snowHold = null, T = 0, listeners = [];
  function say(s) { listeners.forEach(function (f) { f(s); }); }
  function envelope(t, d) { var a = clamp(t / (d * 0.2), 0, 1), b = clamp((d - t) / (d * 0.2), 0, 1); return Math.min(a, b); }
  function startWeather(kind) {
    if (W || (kind === 'snow' && (level > 0 || snowHold))) return false;
    var k = KINDS[kind], dir = Math.random() < 0.5 ? -1 : 1;
    W = { kind: kind, t0: T, k: k, dir: dir, puffs: [] };
    cloudG.textContent = '';
    var n = kind === 'squall' ? 7 : 5;
    for (var i = 0; i < n; i++) {
      var g = el('g', {}, cloudG), y = rnd(40, 170), x = (i / n) * 900;
      el('ellipse', { cx: 0, cy: 0, rx: rnd(120, 200), ry: rnd(38, 60), fill: k.cloud[i % 2] }, g);
      el('ellipse', { cx: rnd(-60, 60), cy: -rnd(25, 45), rx: rnd(60, 110), ry: rnd(35, 55), fill: k.cloud[(i + 1) % 2] }, g);
      W.puffs.push({ g: g, x: x, y: y });
    }
    if (kind === 'squall') umbrellas.forEach(function (u, i) { if (i === 0) u.blowAt = T + k.dur * 0.35; });
    say(kind);
    return true;
  }
  function weatherStep(dt) {
    if (!W) return;
    var t = T - W.t0, d = W.k.dur, e = envelope(t, d);
    dim.setAttribute('opacity', (e * W.k.dim).toFixed(3));
    var travel = (B.span + 1500) * (t / d);
    W.puffs.forEach(function (p) {
      var x = W.dir > 0 ? B.x0 - 1000 + p.x + travel : B.x1 + 1000 - p.x - travel;
      p.g.setAttribute('transform', 'translate(' + x.toFixed(1) + ' ' + p.y + ')');
    });
    var scale = clamp(B.W / 1000, 0.45, 1.6), max = B.W < 700 ? 200 : 450;
    var want = e * W.k.rate * scale * dt;
    while (want > 0 && parts.length < max) { if (want < 1 && Math.random() > want) break; spawn(W.kind); want -= 1; }
    if (W.kind === 'snow') setLevel(Math.max(level, clamp(t / (d * 0.85), 0, 1)));
    if (t >= d) {
      if (W.kind === 'snow') { setLevel(1); snowHold = { t0: T }; say('settled'); }
      W = null; cloudG.textContent = ''; dim.setAttribute('opacity', 0);
      if (!snowHold) say('');
    }
  }
  var HOLD = 12, MELT = 8; // Tim, 19 Dec 2026, 12:11pm: snow to "come and go within 30s"
  function snowStep() {
    if (!snowHold) return;
    var t = T - snowHold.t0;
    if (t > HOLD) { setLevel(clamp(1 - (t - HOLD) / MELT, 0, 1)); if (t > HOLD + 1) say('melting'); }
    if (t > HOLD + MELT) { setLevel(0); snowHold = null; say(''); }
  }
  function spawn(kind) {
    var s = B.h / 800, wind = (W ? W.k.wind * W.dir : 0) * s;
    var p = { kind: kind, x: rnd(-0.25, 1.25) * B.W, y: rnd(-40, -5), vx: wind * rnd(0.8, 1.2), ph: rnd(0, 6.3) };
    if (kind === 'sleet') p.kind = Math.random() < 0.5 ? 'rain' : 'blob';
    if (p.kind === 'squall' || p.kind === 'rain') { p.kind = 'rain'; p.vy = rnd(900, 1150) * s; }
    else if (p.kind === 'hail') { p.vy = rnd(650, 850) * s; p.r = rnd(1.8, 3.4); }
    else if (p.kind === 'blob') { p.vy = rnd(420, 560) * s; p.r = rnd(1.8, 3); }
    else { p.vy = rnd(45, 95) * s; p.r = rnd(1.4, 3.8); }
    parts.push(p);
  }
  function partsStep(dt) {
    for (var i = parts.length - 1; i >= 0; i--) {
      var p = parts[i];
      if (p.kind === 'snow') p.x += Math.sin(p.ph + T * 1.6) * 22 * dt;
      if (p.b) p.vy += 2200 * dt;
      p.x += p.vx * dt; p.y += p.vy * dt;
      var g = Gy(p.x);
      if (p.y >= g) {
        if (p.kind === 'hail' && !p.b) { p.b = 1; p.y = g - 1; p.vy = -p.vy * 0.32; p.vx *= 0.5; continue; }
        parts.splice(i, 1); continue;
      }
      if (p.x < -200 || p.x > B.W + 200) parts.splice(i, 1);
    }
  }
  function draw() {
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0); ctx.clearRect(0, 0, B.W, B.H);
    if (!parts.length) return;
    ctx.strokeStyle = 'rgba(228,240,252,0.62)'; ctx.lineWidth = 1.5; ctx.lineCap = 'round'; ctx.beginPath();
    parts.forEach(function (p) { if (p.kind === 'rain') { ctx.moveTo(p.x, p.y); ctx.lineTo(p.x - p.vx * 0.02, p.y - p.vy * 0.02); } });
    ctx.stroke();
    ctx.fillStyle = 'rgba(255,255,255,0.95)'; ctx.beginPath();
    parts.forEach(function (p) { if (p.kind !== 'rain') { ctx.moveTo(p.x + p.r, p.y); ctx.arc(p.x, p.y, p.r, 0, 6.2832); } });
    ctx.fill();
  }

  // ---------- cameos: flat little figures in the scene's colours
  var cams = [];
  function penguin(blue) {
    var g = el('g', {}), back = blue ? '#4F7FB8' : '#4E6672', dark = blue ? '#3A6296' : '#3B505B';
    var b = el('g', {}, g);
    el('ellipse', { cx: -4, cy: 0, rx: 5, ry: 2.5, fill: '#F2A07B' }, b); el('ellipse', { cx: 7, cy: 0, rx: 5, ry: 2.5, fill: '#F2A07B' }, b);
    el('ellipse', { cx: 0, cy: -24, rx: 14, ry: 24, fill: back }, b);
    el('ellipse', { cx: 4, cy: -21, rx: 9, ry: 18, fill: '#FFF6E0' }, b);
    el('path', { d: 'M-8 -36 Q-19 -22 -12 -9 Q-5 -22 -4 -34Z', fill: dark }, b);
    el('circle', { cx: 3, cy: -46, r: 10, fill: back }, b);
    el('path', { d: 'M12 -46 L22 -43.5 L12 -40.5Z', fill: blue ? '#2B3A48' : '#D9C6A5' }, b);
    if (!blue) el('path', { d: 'M-6 -49 Q3 -57 13 -49', stroke: '#FFCE5C', 'stroke-width': 3.5, fill: 'none', 'stroke-linecap': 'round' }, b);
    el('circle', { cx: 8, cy: -47, r: 1.8, fill: blue ? '#FFF6E0' : '#FFCE5C' }, b);
    el('circle', { cx: 8.5, cy: -47, r: 0.9, fill: '#0B2A3A' }, b);
    return { g: g, body: b };
  }
  function seaLion() {
    var g = el('g', {});
    var bob = el('g', {}, g);
    el('path', { d: 'M-46 0 L-64 -8 L-61 4Z', fill: '#5E3E24' }, bob);
    el('path', { d: 'M-48 0 Q-50 -18 -26 -24 Q0 -30 18 -27 Q31 -24 35 -10 L37 0Z', fill: '#8A5D36' }, bob);
    el('path', { d: 'M-40 0 Q-6 -9 32 0Z', fill: '#6E4729' }, bob);
    el('path', { d: 'M12 -3 L30 3 L6 3Z', fill: '#5E3E24' }, bob);
    var head = el('g', {}, bob);
    el('path', { d: 'M16 -25 Q30 -50 44 -47 Q55 -44 52 -34 Q40 -31 34 -10Z', fill: '#8A5D36' }, head);
    el('ellipse', { cx: 52, cy: -38, rx: 7, ry: 5, fill: '#6E4729' }, head);
    el('circle', { cx: 44, cy: -42, r: 1.9, fill: '#0B2A3A' }, head);
    el('path', { d: 'M55 -37 l9 -2 M55 -35 l9 1', stroke: '#FFF6E0', 'stroke-width': 1, opacity: 0.8 }, head);
    return { g: g, bob: bob, head: head };
  }
  function tui() {
    var g = el('g', {});
    el('path', { d: 'M-13 2 L-32 9 L-29 -3Z', fill: '#12302F' }, g);
    var legs = el('path', { d: 'M-2 8 L-4 18 M4 8 L4 18', stroke: '#0B2A3A', 'stroke-width': 2 }, g);
    el('ellipse', { cx: 0, cy: 0, rx: 15, ry: 10, fill: '#1E3A3F' }, g);
    el('circle', { cx: 13, cy: -6, r: 7.5, fill: '#1E3A3F' }, g);
    el('path', { d: 'M19 -9 Q27 -8 28 -3 L19 -5Z', fill: '#0B2A3A' }, g);
    el('circle', { cx: 15.5, cy: -8, r: 1.4, fill: '#FFF6E0' }, g);
    el('circle', { cx: 16, cy: 2, r: 3.2, fill: '#FFFFFF' }, g); el('circle', { cx: 19.5, cy: 0.5, r: 2.6, fill: '#FFFFFF' }, g);
    var wing = el('path', { d: 'M-8 -3 Q0 -24 12 -5Z', fill: '#2E7F6B' }, g);
    return { g: g, wing: wing, legs: legs };
  }
  function umbrella(c1) {
    var g = el('g', {}), lean = el('g', {}, g);
    el('path', { d: 'M0 0 L0 -76', stroke: '#FFF6E0', 'stroke-width': 3.5 }, lean);
    var top = el('g', { transform: 'translate(0 -74)' }, lean), can = el('g', {}, top);
    var cols = [c1, '#FFF6E0', c1, '#FFF6E0', c1, '#FFF6E0'];
    for (var i = 0; i < 6; i++) {
      var a0 = Math.PI + i * Math.PI / 6, a1 = a0 + Math.PI / 6;
      el('path', { d: 'M0 0 L' + (40 * Math.cos(a0)).toFixed(1) + ' ' + (24 * Math.sin(a0)).toFixed(1) + ' L' + (40 * Math.cos(a1)).toFixed(1) + ' ' + (24 * Math.sin(a1)).toFixed(1) + 'Z', fill: cols[i] }, can);
    }
    el('circle', { cx: 0, cy: -24, r: 2.5, fill: '#0B2A3A' }, can);
    return { g: g, lean: lean, can: can };
  }
  function surfer() {
    var g = el('g', {});
    el('path', { d: 'M-90 4 Q-30 2 -4 -16 Q8 -30 22 -24 Q8 -18 10 -6 Q30 2 60 4Z', fill: '#FFF6E0', opacity: 0.92 }, g);
    var rider = el('g', {}, g);
    el('ellipse', { cx: 0, cy: -6, rx: 17, ry: 3, fill: '#FFB52E', transform: 'rotate(-8)' }, rider);
    el('path', { d: 'M-1 -9 L2 -26 M-9 -20 L11 -17 M2 -16 L-5 -8 M2 -16 L7 -8', stroke: '#0B2A3A', 'stroke-width': 3.5, 'stroke-linecap': 'round', fill: 'none' }, rider);
    el('circle', { cx: 3, cy: -30, r: 4.5, fill: '#0B2A3A' }, rider);
    return { g: g, rider: rider };
  }
  function note(x, y) {
    var g = el('g', { transform: 'translate(' + x + ' ' + y + ')' }, skyG);
    el('path', { d: 'M0 0 V-14 L9 -17 V-3', stroke: '#0B2A3A', 'stroke-width': 2, fill: 'none' }, g);
    el('ellipse', { cx: -2, cy: 0, rx: 3.5, ry: 2.6, fill: '#0B2A3A' }, g); el('ellipse', { cx: 7, cy: -3, rx: 3.5, ry: 2.6, fill: '#0B2A3A' }, g);
    return g;
  }
  function place(g, x, y, s, flip, rot) { g.setAttribute('transform', 'translate(' + x.toFixed(1) + ' ' + y.toFixed(1) + ') scale(' + (flip ? -s : s) + ' ' + s + ')' + (rot ? ' rotate(' + rot.toFixed(1) + ')' : '')); }

  var PERCH = [[711, 326], [738, 314], [573, 330]];
  var umbrellas = [];
  var MAKE = {
    penguin: function (still) {
      var blue = cur === 2, n = blue ? 2 : 1, list = [];
      var dir = Math.random() < 0.5 ? 1 : -1, stopX = B.x0 + B.span * rnd(0.3, 0.7);
      for (var i = 0; i < n; i++) {
        var pg = penguin(blue); landG.appendChild(pg.g);
        list.push({ pg: pg, off: i * 34, x: (dir > 0 ? B.x0 - 40 : B.x1 + 40) - dir * i * 34 });
      }
      var s = blue ? 0.78 : 1, wait = 0, phase = still ? 'still' : 'in';
      if (still) list.forEach(function (p, i) { p.x = B.x0 + B.span * 0.28 + i * 30; place(p.pg.g, p.x, gy(p.x), s, i === 1); });
      return { kind: 'penguin', els: list.map(function (p) { return p.pg.g; }), step: function (dt) {
        if (phase === 'still') return true;
        var sliding = level > 0.5, speed = sliding ? 95 : 36;
        if (phase === 'wait') { wait -= dt; if (wait <= 0) phase = 'out'; }
        list.forEach(function (p, i) {
          if (phase !== 'wait') p.x += dir * speed * dt;
          var wob = phase === 'wait' ? Math.sin(T * 3) * 3 : Math.sin(T * 11 + i) * 7;
          var lookBack = phase === 'wait' && Math.sin(T * 1.3) > 0.6;
          place(p.pg.g, p.x, gy(p.x) + (sliding ? -6 : 0), s, (dir < 0) !== lookBack, sliding ? 72 : wob);
        });
        if (phase === 'in' && (dir > 0 ? list[0].x >= stopX : list[0].x <= stopX)) { phase = 'wait'; wait = sliding ? 0.5 : 3.5; }
        var lastX = list[list.length - 1].x;
        return !(phase === 'out' && (dir > 0 ? lastX > B.x1 + 60 : lastX < B.x0 - 60));
      } };
    },
    sealion: function (still) {
      var sl = seaLion(); landG.appendChild(sl.g);
      var dir = Math.random() < 0.5 ? 1 : -1, start = dir > 0 ? B.x0 - 80 : B.x1 + 80, x = start;
      var stopX = B.x0 + B.span * (dir > 0 ? rnd(0.2, 0.35) : rnd(0.65, 0.8)), phase = still ? 'lie' : 'in', lie = 24, tt = 0;
      if (still) { x = B.x0 + B.span * 0.74; dir = -1; lie = 1e9; }
      return { kind: 'sealion', els: [sl.g], step: function (dt) {
        tt += dt;
        if (phase === 'in' || phase === 'out') {
          var hop = Math.max(0, Math.sin(tt * 7));
          x += (phase === 'in' ? dir : -dir) * 30 * (0.3 + hop) * dt;
          sl.bob.setAttribute('transform', 'translate(0 ' + (-hop * 4).toFixed(1) + ') scale(1 ' + (1 - hop * 0.06).toFixed(3) + ')');
          if (phase === 'in' && (dir > 0 ? x >= stopX : x <= stopX)) phase = 'lie';
        } else if (phase === 'lie') {
          lie -= dt; sl.bob.setAttribute('transform', '');
          var up = still ? 0 : Math.sin(tt * 0.6) > 0.3 ? 0 : 1;
          sl.head.setAttribute('transform', 'rotate(' + (up * 38) + ' 22 -18)');
          if (lie <= 0) phase = 'out';
        }
        place(sl.g, x, gy(x) + 2, 0.95, phase === 'out' ? dir > 0 : dir < 0);
        return !(phase === 'out' && Math.abs(x - start) < 5);
      } };
    },
    tui: function () {
      var t = tui(); skyG.appendChild(t.g);
      var dir = Math.random() < 0.5 ? 1 : -1, p0 = [dir > 0 ? B.x0 - 60 : B.x1 + 60, rnd(110, 170)], perch = PERCH[cur], p2 = [dir > 0 ? B.x1 + 80 : B.x0 - 80, rnd(80, 140)];
      var phase = 'in', tt = 0, sit = 8, notes = [], nextNote = 0.6;
      return { kind: 'tui', els: [t.g], step: function (dt) {
        tt += dt;
        var flap = Math.sin(tt * 26) > 0;
        if (phase === 'in' || phase === 'out') {
          var a = phase === 'in' ? p0 : perch, b = phase === 'in' ? perch : p2, u = clamp(tt / 4.5, 0, 1);
          var x = a[0] + (b[0] - a[0]) * u, y = a[1] + (b[1] - a[1]) * u - Math.sin(u * Math.PI) * 50 + Math.sin(tt * 9) * 4;
          t.wing.setAttribute('transform', flap ? 'translate(0 -3) scale(1 -0.7)' : ''); t.legs.setAttribute('opacity', 0);
          place(t.g, x, y - 18, 1, dir < 0);
          if (u >= 1) { if (phase === 'in') { phase = 'sit'; tt = 0; } else return false; }
        } else {
          t.wing.setAttribute('transform', ''); t.legs.setAttribute('opacity', 1);
          var bobH = Math.sin(tt * 5) > 0.7 ? 2 : 0;
          place(t.g, perch[0], perch[1] - 18 - bobH, 1, dir < 0);
          nextNote -= dt;
          if (nextNote <= 0) { notes.push({ g: note(perch[0] + (dir > 0 ? 22 : -22), perch[1] - 34), t: 0 }); nextNote = rnd(0.7, 1.4); }
          if (tt > sit) { phase = 'out'; tt = 0; }
        }
        notes = notes.filter(function (n) { n.t += dt; n.g.setAttribute('transform', 'translate(' + (perch[0] + (dir > 0 ? 22 : -22) + n.t * 14 * dir).toFixed(1) + ' ' + (perch[1] - 34 - n.t * 28).toFixed(1) + ')'); n.g.setAttribute('opacity', clamp(1 - n.t / 2, 0, 1)); if (n.t > 2) { n.g.remove(); return false; } return true; });
        return true;
      }, end: function () { notes.forEach(function (n) { n.g.remove(); }); } };
    },
    umbrellas: function (still) {
      if (cur !== 1) return null;
      var made = [];
      [[0.3, '#EB4A33', -6], [0.86, '#1C8C92', 7]].forEach(function (u, i) {
        var um = umbrella(u[1]); landG.appendChild(um.g);
        var o = { um: um, x: B.x0 + B.span * u[0], tilt: u[2], t: still ? 1 : 0, blowAt: null, fly: null, life: still ? 1e9 : 40 };
        made.push(o); umbrellas.push(o);
      });
      return { kind: 'umbrellas', els: made.map(function (o) { return o.um.g; }), step: function (dt) {
        var alive = false;
        made.forEach(function (o) {
          if (!o.um.g.isConnected) return;
          o.life -= dt; o.t += dt;
          if (o.blowAt && T >= o.blowAt && !o.fly) o.fly = { x: o.x, y: gy(o.x), vx: (W ? W.dir : 1) * 230, vy: -140, r: 0 };
          if (o.fly) {
            o.fly.x += o.fly.vx * dt; o.fly.y += o.fly.vy * dt; o.fly.vy += 30 * dt; o.fly.r += 360 * dt * (o.fly.vx > 0 ? 1 : -1);
            o.um.can.setAttribute('transform', 'scale(1 -0.7)');
            place(o.um.g, o.fly.x, o.fly.y, 1, false, o.fly.r);
            if (o.fly.x < B.x0 - 200 || o.fly.x > B.x1 + 200 || o.fly.y < -200) { o.um.g.remove(); return; }
          } else {
            var pop = o.life < 0.5 ? clamp(o.life / 0.5, 0, 1) : clamp(o.t / 0.5, 0, 1);
            var gust = W && W.kind === 'squall' ? Math.sin(T * 13 + o.x) * 6 : 0;
            o.um.can.setAttribute('transform', 'scale(' + pop.toFixed(3) + ')');
            place(o.um.g, o.x, gy(o.x) + 4, 1, false, o.tilt + gust);
            if (o.life <= 0) { o.um.g.remove(); return; }
          }
          alive = true;
        });
        if (!alive) umbrellas = umbrellas.filter(function (o) { return made.indexOf(o) < 0; });
        return alive;
      } };
    },
    surfer: function () {
      if (cur === 2) return null;
      var sf = surfer(); seaG.appendChild(sf.g);
      var dir = Math.random() < 0.5 ? 1 : -1, x = dir > 0 ? B.x0 - 120 : B.x1 + 120, y = cur === 1 ? 456 : 462, tt = 0;
      return { kind: 'surfer', els: [sf.g], step: function (dt) {
        tt += dt; x += dir * 55 * dt;
        place(sf.g, x, y + Math.sin(tt * 2.4) * 3, 0.9, dir < 0);
        sf.rider.setAttribute('transform', 'rotate(' + (Math.sin(tt * 1.7) * 6).toFixed(1) + ')');
        return dir > 0 ? x < B.x1 + 140 : x > B.x0 - 140;
      } };
    }
  };
  function cameo(name, still) {
    if (!still && cams.some(function (c) { return c.kind === name; })) return false;
    var c = MAKE[name] && MAKE[name](still);
    if (!c) return false;
    cams.push(c); if (still) c.step(0);
    return true;
  }
  function clearCameos() { cams.forEach(function (c) { if (c.end) c.end(); c.els.forEach(function (e) { e.remove(); }); }); cams = []; umbrellas = []; }
  var CAST = [['penguin', 'tui', 'surfer', 'sealion'], ['umbrellas', 'surfer', 'sealion', 'penguin', 'tui'], ['penguin', 'sealion']];

  // ---------- the Riviera line, on a beach sign (Tim, 19 Dec 2026, 12:11pm: "1. sign")
  var rivEls = [];
  function sign() {
    rivEls.forEach(function (e) { e.remove(); }); rivEls = [];
    var g = el('g', {}, landG), x = B.x0 + Math.min(70, B.span * 0.16);
    el('path', { d: 'M0 0 V-58', stroke: '#8A4B2A', 'stroke-width': 6 }, g);
    el('rect', { x: -56, y: -96, width: 112, height: 42, fill: '#FFF6E0', stroke: '#8A4B2A', 'stroke-width': 3 }, g);
    var t1 = el('text', { x: 0, y: -78, 'text-anchor': 'middle', 'font-family': 'Anybody, sans-serif', 'font-weight': 900, 'font-size': 15, fill: '#EB4A33' }, g); t1.textContent = 'RIVIERA';
    var t2 = el('text', { x: 0, y: -62, 'text-anchor': 'middle', 'font-family': 'Hanken Grotesk, sans-serif', 'font-weight': 700, 'font-size': 11, fill: '#0B2A3A' }, g); t2.textContent = 'OF THE SOUTH';
    place(g, x, gy(x) + 4, 1, false, -3); rivEls.push(g);
  }

  // ---------- the visit: what happens when, by chance (the real page's rule, proposed)
  var auto = true, nextCameo = 2.5, nextWeather = rnd(8, 13), snowAt = Math.random() < 0.25 ? rnd(10, 30) : null;
  function schedule() {
    if (!auto) return;
    if (T >= nextCameo) { var pool = CAST[cur].slice(); for (var i = 0; i < 4 && pool.length; i++) { var n = pool.splice(Math.floor(Math.random() * pool.length), 1)[0]; if (cameo(n)) break; } nextCameo = T + rnd(14, 26); }
    if (snowAt != null && T >= snowAt && !W) { startWeather('snow'); snowAt = null; nextWeather = T + 10 + HOLD + MELT + rnd(10, 20); }
    if (T >= nextWeather && !W && !snowHold && level === 0) { startWeather(pick(['squall', 'squall', 'sleet', 'hail'])); nextWeather = T + rnd(25, 45); }
  }

  // ---------- running, pausing, less motion
  var running = !lessMotion, speed = 1, last = 0, raf = 0;
  function frame(now) {
    raf = 0;
    var dt = last ? Math.min(0.05, (now - last) / 1000) * speed : 0; last = now;
    T += dt;
    schedule(); weatherStep(dt); snowStep(); partsStep(dt);
    cams = cams.filter(function (c) { var ok = c.step(dt); if (!ok) { if (c.end) c.end(); c.els.forEach(function (e) { e.remove(); }); } return ok; });
    draw();
    if (running && active() && !document.hidden) raf = requestAnimationFrame(frame);
  }
  function go() { if (!raf && running && active() && !document.hidden) { last = 0; raf = requestAnimationFrame(frame); } }
  document.addEventListener('visibilitychange', go);
  function stillLife() {
    clearCameos(); parts = []; W = null; cloudG.textContent = ''; dim.setAttribute('opacity', 0); draw();
    ({ 0: ['penguin'], 1: ['umbrellas', 'sealion'], 2: ['penguin'] })[cur].forEach(function (n) { cameo(n, true); });
  }

  // the pause button (anything that moves for more than five seconds needs one)
  var btn = document.createElement('button');
  btn.type = 'button'; btn.className = 'wxpause';
  function paintBtn() {
    btn.setAttribute('aria-label', running ? 'Pause the weather' : 'Play the weather');
    btn.innerHTML = running ? '<svg viewBox="0 0 20 20" aria-hidden="true"><path d="M5 3h3.5v14H5zM11.5 3H15v14h-3.5z" fill="currentColor"/></svg>'
      : '<svg viewBox="0 0 20 20" aria-hidden="true"><path d="M6 3l11 7-11 7z" fill="currentColor"/></svg>';
  }
  btn.addEventListener('click', function () { running = !running; paintBtn(); if (running) { if (lessMotion) { lessMotion = false; clearCameos(); } go(); } });
  // fast forward, for the viewer (Tim, 19 Dec 2026, 12:11pm: "allow the viewer to pause or fast forward too")
  var ff = document.createElement('button');
  ff.type = 'button'; ff.className = 'wxpause wxff'; ff.setAttribute('aria-pressed', 'false'); ff.setAttribute('aria-label', 'Fast forward the weather');
  ff.innerHTML = '<svg viewBox="0 0 20 20" aria-hidden="true"><path d="M2 4l8 6-8 6zM10 4l8 6-8 6z" fill="currentColor"/></svg>';
  ff.addEventListener('click', function () {
    var on = ff.getAttribute('aria-pressed') !== 'true'; ff.setAttribute('aria-pressed', String(on)); speed = on ? 4 : 1;
    if (on && !running) { running = true; if (lessMotion) { lessMotion = false; clearCameos(); } paintBtn(); go(); }
  });
  var grow = main.querySelector('.grow'); grow.style.position = 'relative'; grow.appendChild(ff); grow.appendChild(btn); paintBtn();

  // scene changes (the clock, or Show me another)
  new MutationObserver(function () {
    var n = Number(main.getAttribute('data-scene')) || 0; if (n === cur) return;
    cur = n; clearCameos(); measure(); buildGround(); sign();
    if (!active()) return;
    if (lessMotion) stillLife(); else if (auto) nextCameo = T + 1;
  }).observe(main, { attributes: true, attributeFilter: ['data-scene'] });
  window.addEventListener('resize', function () { measure(); sign(); if (lessMotion && active()) stillLife(); });

  // the look switch: elegant stops everything and clears it (cameos, clouds, rain, snow, the canvas, the animation frame); back in fun it
  // starts as it did on arrival (still for people who ask for less motion)
  function hush() {
    if (raf) { cancelAnimationFrame(raf); raf = 0; }
    clearCameos(); parts = []; W = null; cloudG.textContent = ''; dim.setAttribute('opacity', 0);
    snowHold = null; setLevel(0); say(''); draw();
  }
  function wake() {
    lessMotion = rm0; running = !rm0; speed = 1; ff.setAttribute('aria-pressed', 'false'); paintBtn();
    measure(); buildGround(); sign(); clearCameos();
    nextCameo = T + 1; nextWeather = T + rnd(8, 13);
    if (lessMotion) stillLife(); else go();
    draw();
  }
  new MutationObserver(function () { if (active()) wake(); else hush(); }).observe(root, { attributes: true, attributeFilter: ['data-look'] });

  measure(); buildGround(); sign();
  if (!active()) hush(); else if (lessMotion) stillLife(); else go();
  draw();

  // for the tests only
  window.WX = {
    weather: function (k) { if (lessMotion || !active()) return false; running = true; paintBtn(); go(); return startWeather(k); },
    cameo: function (n) { if (lessMotion || !active()) return false; return cameo(n); },
    setAuto: function (v) { auto = v; },
    state: function () { return { look: active() ? 'fun' : 'elegant', scene: cur, weather: W && W.kind, level: level, running: running && active(), speed: speed, lessMotion: lessMotion, cameos: cams.map(function (c) { return c.kind; }) }; }
  };
})();
