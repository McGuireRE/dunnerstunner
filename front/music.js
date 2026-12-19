/* Dunedin Sound music (Tim, 20 Dec 2026: 8:04am "Thinking some Dunedin Sound midi tracks on an unmute button could be fun"; 8:12am "The
   buttons need to be along the top in line with the fun button on the opposite side"; 8:13am "Yes and yes" (front page first; silent on
   every visit, even for people who turned it on last time); 8:21am his card, "Original tunes in the style"; 9:01am "1 yes", build it).
   Three original tunes written for this page in the style (chiming 12-string guitar, a droning organ, simple drums), played by the
   browser itself: no sound files, no real song, nothing fetched. Silent until the visitor taps the speaker, every visit, and nothing is
   remembered. Stops in the elegant look and when the tab is hidden. Front page only: it also gathers the weather's pause and fast
   forward into one row at the top right, level with the look switch (the sales report keeps its own button spot). */
(function () {
  'use strict';
  var root = document.documentElement;
  var grow = document.querySelector('.grow');
  if (!grow || !(window.AudioContext || window.webkitAudioContext)) return;

  // ---------- the tunes (all original; names are local places)
  var CH = {
    D: [50, 57, 62, 66], G: [43, 47, 50, 55, 59, 67], A: [45, 52, 57, 61, 64], Bm: [47, 54, 59, 62, 66],
    Em: [40, 47, 52, 55, 59, 64], C: [48, 52, 55, 60, 64], Am: [45, 52, 57, 60, 64], E: [40, 47, 52, 56, 59, 64],
    Fsm: [42, 49, 54, 57, 61, 66]
  };
  var ROOT = { D: 38, G: 31, A: 33, Bm: 35, Em: 28, C: 36, Am: 33, E: 28, Fsm: 30 };
  var TUNES = [
    { name: 'Saint Clair Jangle', bpm: 132, guitar: 'jangle', lead: 'jangle',
      chords: 'D D G A D D G A Bm G D A Bm G D A',
      strum: 'D.Du.uDuD.Du.uDu', bass: 'x.x.x.x.x.x.x.x.',
      kick: 'x.......x.x.....', snare: '....x.......x...', hat: 'x.x.x.x.x.x.x.x.',
      tune: ['A4 D5 F#5 A5 F#5 D5 E5 F#5', 'A5 - F#5 E5 D5 - . .', 'B4 D5 G5 B5 A5 G5 F#5 G5', 'E5 - C#5 A4 E5 - . .',
        'A4 D5 F#5 A5 F#5 D5 E5 F#5', 'A5 - F#5 E5 D5 - . .', 'B4 D5 G5 B5 A5 G5 F#5 G5', 'E5 F#5 G5 A5 - - . .',
        'F#5 - - D5 B4 - D5 F#5', 'G5 - F#5 E5 D5 - B4 .', 'A4 - D5 - F#5 - A5 -', 'C#6 - B5 A5 E5 - . .',
        'F#5 - - D5 B4 - D5 F#5', 'G5 - F#5 E5 D5 - B4 .', 'A4 - D5 - F#5 - A5 -', 'A5 - - - . . . .'] },
    { name: 'Octagon Drone', bpm: 112, guitar: 'jangle', lead: 'organ',
      chords: 'Em C G D Em C G D Am C Em D',
      strum: 'a.a.a.a.a.a.a.a.', bass: 'x.......x.......',
      kick: 'x.....x...x.....', snare: '....x.......x...', hat: 'x...x...x...x...',
      tune: ['B4 - E5 - G5 - F#5 E5', 'E5 - - - G5 - E5 -', 'D5 - B4 - D5 - G5 -', 'F#5 - - - A5 - F#5 D5',
        'B4 - E5 - G5 - B5 -', 'C6 - B5 - G5 - E5 -', 'D5 - G5 - B5 - A5 G5', 'F#5 - - - - - . .',
        'A5 - E5 - C5 - E5 -', 'G5 - E5 - C5 - G4 -', 'B4 - E5 - G5 - B5 -', 'A5 - F#5 - D5 - A4 -'] },
    { name: 'Peninsula Fuzz', bpm: 150, guitar: 'fuzz', lead: 'jangle',
      chords: 'A E Fsm D A E Fsm D D E A A',
      strum: 'D.D.D.D.D.D.D.D.', bass: 'x.x.x.x.x.x.x.x.',
      kick: 'x...x...x...x...', snare: '....x.......x...', hat: 'x.x.x.x.x.x.x.x.',
      tune: ['E5 - C#5 - A4 - C#5 E5', 'B4 - - - G#4 - B4 -', 'C#5 - A4 - F#4 - A4 C#5', 'D5 - - - F#5 - E5 -',
        'E5 - C#5 - A4 - C#5 E5', 'B4 - - - G#4 - B4 -', 'C#5 - A4 - F#4 - A4 C#5', 'A5 - - - E5 - . .',
        'F#5 - A5 - F#5 - D5 -', 'G#5 - B5 - G#5 - E5 -', 'A5 - E5 - C#5 - E5 -', 'A5 - - - - - . .'] }
  ];
  function midi(n) {
    var m = /^([A-G])(#|b)?(\d)$/.exec(n); if (!m) return null;
    return 12 * (Number(m[3]) + 1) + { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 }[m[1]] + (m[2] === '#' ? 1 : m[2] === 'b' ? -1 : 0);
  }
  // each tune's lead line as [step, note, length in steps]
  TUNES.forEach(function (t) {
    t.bars = t.chords.split(' ');
    t.notes = [];
    t.tune.forEach(function (bar, b) {
      var tok = bar.split(' '), last = null;
      tok.forEach(function (x, i) {
        var s = b * 16 + i * 2;
        if (x === '-') { if (last) last[2] += 2; }
        else if (x === '.') last = null;
        else { last = [s, midi(x), 2]; t.notes.push(last); }
      });
    });
  });

  // ---------- the sound engine (built on the first tap only)
  var ac, out, wet, verb, buffers = {}, noise, fuzzCurve, chorusIn;
  function hz(m) { return 440 * Math.pow(2, (m - 69) / 12); }
  function setup() {
    ac = new (window.AudioContext || window.webkitAudioContext)();
    var comp = ac.createDynamicsCompressor(); comp.connect(ac.destination);
    out = ac.createGain(); out.gain.value = 0; out.connect(comp);
    // a small room
    verb = ac.createConvolver(); var len = ac.sampleRate * 2.2, ir = ac.createBuffer(2, len, ac.sampleRate);
    for (var c = 0; c < 2; c++) { var d = ir.getChannelData(c); for (var i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / len, 3); }
    verb.buffer = ir; wet = ac.createGain(); wet.gain.value = 0.28; verb.connect(wet); wet.connect(out);
    // chorus for the chiming guitars (the 12-string shimmer)
    chorusIn = ac.createGain(); chorusIn.connect(out); chorusIn.connect(verb);
    var dl = ac.createDelay(0.05); dl.delayTime.value = 0.012; var lfo = ac.createOscillator(), dep = ac.createGain();
    lfo.frequency.value = 0.9; dep.gain.value = 0.004; lfo.connect(dep); dep.connect(dl.delayTime); lfo.start();
    var cg = ac.createGain(); cg.gain.value = 0.6; chorusIn.connect(dl); dl.connect(cg); cg.connect(out);
    noise = ac.createBuffer(1, ac.sampleRate, ac.sampleRate); var nd = noise.getChannelData(0);
    for (var k = 0; k < nd.length; k++) nd[k] = Math.random() * 2 - 1;
    fuzzCurve = new Float32Array(1024); for (var j = 0; j < 1024; j++) { var x = j / 512 - 1; fuzzCurve[j] = Math.tanh(4 * x); }
  }
  // a plucked string (Karplus-Strong), made once per note
  function pluck(m) {
    if (buffers[m]) return buffers[m];
    var sr = ac.sampleRate, n = Math.round(sr / hz(m)), len = Math.round(sr * 2.2), b = ac.createBuffer(1, len, sr), y = b.getChannelData(0);
    for (var i = 0; i < n; i++) y[i] = (Math.random() * 2 - 1) * 0.8;
    for (i = n; i < len; i++) y[i] = 0.4985 * (y[i - n] + y[i - n - 1 < 0 ? 0 : i - n - 1]);
    return (buffers[m] = b);
  }
  function string(m, t, vel, dest, rate) {
    var s = ac.createBufferSource(); s.buffer = pluck(m); s.playbackRate.value = rate || 1;
    var g = ac.createGain(); g.gain.value = vel; s.connect(g); g.connect(dest); s.start(t); s.stop(t + 2.2);
  }
  var held = null;
  function strum(chord, t, down, vel, kind) {
    if (held) held.gain.setTargetAtTime(0, t, 0.025);
    var g = ac.createGain(); g.gain.value = 1; held = g;
    if (kind === 'fuzz') {
      var sh = ac.createWaveShaper(); sh.curve = fuzzCurve; var lp = ac.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 2600;
      var fg = ac.createGain(); fg.gain.value = 0.35; g.connect(sh); sh.connect(lp); lp.connect(fg); fg.connect(out); fg.connect(verb);
    } else g.connect(chorusIn);
    var notes = down ? chord : chord.slice(-3).reverse();
    notes.forEach(function (m, i) {
      var at = t + i * (down ? 0.011 : 0.008);
      string(m, at, vel, g); string(m + 12, at + 0.003, vel * 0.35, g, 1.002); // the octave string of a 12-string
    });
  }
  function bassNote(m, t, len) {
    var o = ac.createOscillator(), o2 = ac.createOscillator(), f = ac.createBiquadFilter(), g = ac.createGain();
    o.type = 'triangle'; o2.type = 'sawtooth'; o.frequency.value = o2.frequency.value = hz(m);
    f.type = 'lowpass'; f.frequency.value = 520; var g2 = ac.createGain(); g2.gain.value = 0.25;
    o.connect(f); o2.connect(g2); g2.connect(f); f.connect(g); g.connect(out);
    g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(0.5, t + 0.01); g.gain.setTargetAtTime(0, t + len * 0.8, 0.05);
    o.start(t); o2.start(t); o.stop(t + len + 0.3); o2.stop(t + len + 0.3);
  }
  function organ(m, t, len) {
    var g = ac.createGain(), f = ac.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 2200; f.connect(g); g.connect(out); g.connect(verb);
    var vib = ac.createOscillator(), vd = ac.createGain(); vib.frequency.value = 5.5; vd.gain.value = 6; vib.connect(vd);
    ['square', 'sawtooth'].forEach(function (ty, i) {
      var o = ac.createOscillator(); o.type = ty; o.frequency.value = hz(m); o.detune.value = i ? 7 : -4; vd.connect(o.detune);
      var og = ac.createGain(); og.gain.value = i ? 0.06 : 0.07; o.connect(og); og.connect(f); o.start(t); o.stop(t + len + 0.2);
    });
    vib.start(t); vib.stop(t + len + 0.2);
    g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(1, t + 0.02); g.gain.setValueAtTime(1, t + len - 0.03); g.gain.linearRampToValueAtTime(0, t + len + 0.05);
  }
  function hit(kind, t) {
    var g = ac.createGain(); g.connect(out);
    if (kind === 'kick') {
      var o = ac.createOscillator(); o.frequency.setValueAtTime(120, t); o.frequency.exponentialRampToValueAtTime(45, t + 0.12);
      g.gain.setValueAtTime(0.9, t); g.gain.exponentialRampToValueAtTime(0.001, t + 0.3); o.connect(g); o.start(t); o.stop(t + 0.32); return;
    }
    var s = ac.createBufferSource(); s.buffer = noise; var f = ac.createBiquadFilter();
    if (kind === 'snare') { f.type = 'bandpass'; f.frequency.value = 1800; f.Q.value = 0.7; g.gain.setValueAtTime(0.45, t); g.gain.exponentialRampToValueAtTime(0.001, t + 0.18); g.connect(verb); }
    else { f.type = 'highpass'; f.frequency.value = 7000; g.gain.setValueAtTime(0.12, t); g.gain.exponentialRampToValueAtTime(0.001, t + 0.045); }
    s.connect(f); f.connect(g); s.start(t, Math.random() * 0.5); s.stop(t + 0.2);
  }

  // ---------- the player
  var tune = Math.floor(Math.random() * TUNES.length), step = 0, next = 0, timer = 0, playing = false, arp = 0;
  function sched(st, t) {
    var T = TUNES[tune], len = T.bars.length * 16, s = st % len, b = Math.floor(s / 16), i = s % 16, c = T.bars[b], sx = 60 / T.bpm / 4;
    var p = T.strum[i];
    if (p === 'D') strum(CH[c], t, true, 0.32, T.guitar);
    else if (p === 'u') strum(CH[c], t, false, 0.18, T.guitar);
    else if (p === 'a') { var ch = CH[c], g = ac.createGain(); g.connect(chorusIn); var am = ch[arp++ % ch.length]; string(am, t, 0.3, g); string(am + 12, t + 0.004, 0.1, g, 1.002); }
    if (T.bass[i] === 'x') bassNote(ROOT[c], t, sx * (T.bass === 'x.......x.......' ? 8 : 2));
    if (T.kick[i] === 'x') hit('kick', t);
    if (T.snare[i] === 'x') hit('snare', t);
    if (T.hat[i] === 'x') hit('hat', t);
    T.notes.forEach(function (n) {
      if (n[0] !== s) return;
      if (T.lead === 'organ') organ(n[1], t, n[2] * sx);
      else { var lg = ac.createGain(); lg.connect(chorusIn); string(n[1], t, 0.42, lg); string(n[1] + 12, t + 0.004, 0.12, lg, 1.002); }
    });
  }
  function pump() {
    var sx = 60 / TUNES[tune].bpm / 4;
    while (next < ac.currentTime + 0.15) { sched(step, next); next += sx; step++; }
  }
  function start() {
    if (!ac) setup();
    if (ac.state === 'suspended') ac.resume();
    playing = true; step = 0; arp = 0; next = ac.currentTime + 0.08; held = null;
    out.gain.cancelScheduledValues(ac.currentTime); out.gain.setValueAtTime(0, ac.currentTime); out.gain.linearRampToValueAtTime(0.5, ac.currentTime + 0.4);
    clearInterval(timer); timer = setInterval(pump, 25); pump();
    tell(TUNES[tune].name); paint();
  }
  function stop() {
    playing = false; paint();
    if (!ac) return;
    out.gain.cancelScheduledValues(ac.currentTime); out.gain.setTargetAtTime(0, ac.currentTime, 0.08);
    clearInterval(timer); timer = 0;
  }

  // ---------- the speaker button, beside the weather's pause and fast forward
  var btn = document.createElement('button'); btn.type = 'button'; btn.className = 'wxsnd';
  function paint() {
    btn.setAttribute('aria-pressed', String(playing));
    btn.setAttribute('aria-label', playing ? 'Mute the music' : 'Play some music');
    btn.innerHTML = playing
      ? '<svg viewBox="0 0 20 20" aria-hidden="true"><path d="M3 7h3l4-4v14l-4-4H3z" fill="currentColor"/><path d="M13 6.5a5 5 0 010 7M15.5 4a8.5 8.5 0 010 12" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>'
      : '<svg viewBox="0 0 20 20" aria-hidden="true"><path d="M3 7h3l4-4v14l-4-4H3z" fill="currentColor"/><path d="M13 7.5l5 5M18 7.5l-5 5" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>';
  }
  btn.addEventListener('click', function () { if (playing) stop(); else start(); });
  grow.appendChild(btn); paint();
  // Tim, 20 Dec 2026, 8:12am: "The buttons need to be along the top in line with the fun button on the opposite side".
  // One row at the top right of the poster, level with "Less fun please": music, fast forward, pause.
  var bar = document.createElement('div'); bar.className = 'wxbar';
  [btn, grow.querySelector('.wxff'), grow.querySelector('.wxpause:not(.wxff)')].forEach(function (b) { if (b) bar.appendChild(b); });
  document.getElementById('poster').appendChild(bar);
  // the "now playing" line, for a few seconds
  var note = document.createElement('p'); note.className = 'wxnow'; note.setAttribute('aria-live', 'polite'); bar.after(note);
  var noteT = 0;
  function tell(name) {
    note.innerHTML = '<span aria-hidden="true">♪</span> ' + name + '<small>An original tune in the Dunedin Sound style</small>';
    note.classList.add('on'); clearTimeout(noteT); noteT = setTimeout(function () { note.classList.remove('on'); }, 5000);
  }

  // elegant look: stop and hide; hidden tab: pause the sound
  new MutationObserver(function () { if (root.getAttribute('data-look') === 'elegant' && playing) stop(); })
    .observe(root, { attributes: true, attributeFilter: ['data-look'] });
  document.addEventListener('visibilitychange', function () {
    if (!ac) return; if (document.hidden) ac.suspend(); else if (playing) ac.resume();
  });

  // a small hook for front-page.test.js (and the mock-up's tune picker)
  window.DSOUND = {
    tunes: TUNES.map(function (t) { return t.name; }),
    play: function (i) { tune = i; start(); }, stop: stop,
    state: function () { return { playing: playing, tune: tune, ctx: !!ac, ctxState: ac ? ac.state : null }; }
  };
})();
