// Shared by appraisal-cherries.test.js and appraisal-before-you-sell.test.js (not a test itself): reads how the pair of cherry piles
// (look 6 on: the "as it is" estimate beside the one with the work done) is laid out on the page, so both tests check the same things
// (Tim, 1 December 2026: "the misalignment of the two piles because of the differing sizes is not visually appealing"):
// plates on one line and headings on one row when side by side, the explainer and the base caption once, no text overlapping,
// each pile's labels inside its own column, and the smaller photo at about 70 per cent.
async function pairLayout(p) {
  return p.evaluate(() => {
    const g = document.querySelector('#apvDoc .apv-opinion .apv-pyrs.pair'); if (!g) return null;
    const vis = el => { const s = getComputedStyle(el); return s.display !== 'none' && s.visibility !== 'hidden' && el.getBoundingClientRect().width > 0; };
    const R = el => { const r = el.getBoundingClientRect(); return { l: r.left, t: r.top, r: r.right, b: r.bottom, w: r.width, h: r.height }; };
    const figs = [...g.querySelectorAll('.apv-cher')].map(f => {
      const svg = [...f.querySelectorAll('svg')].find(s => vis(s) && s.closest('div') && vis(s.closest('div')));
      const img = svg && (svg.querySelector('image') || svg.querySelector('.apv-pyr-green'));
      return { small: f.classList.contains('small'), fig: R(f), cap: R(f.querySelector('.apv-pyr-cap')), plate: img ? R(img) : null, svg: svg ? R(svg) : null,
        texts: svg ? [...svg.querySelectorAll('text')].map(t => Object.assign(R(t), { txt: t.textContent })) : [] };
    });
    // the words a reader sees in the pair (the screen-reader titles left out)
    const c = g.cloneNode(true); c.querySelectorAll('title, .apv-cher-fb').forEach(x => x.remove());
    if (g.querySelector('.apv-cher.failed')) { const c2 = g.cloneNode(true); c2.querySelectorAll('title, .apv-cher-art').forEach(x => x.remove()); c.innerHTML = c2.innerHTML; }
    const words = c.textContent;
    const count = s => words.split(s).length - 1;
    // every piece of text in the pair: the shared lines, the headings, and each drawing's labels (a drawing's own lines are spaced as the
    // single pile, checked in appraisal-cherries.test.js; here nothing of one may touch another: the piles, their headings, the shared lines)
    const boxes = [];
    [g.querySelector('.apv-cher-key'), g.querySelector('.apv-cher-base')].forEach((el, i) => { if (el) boxes.push(Object.assign({ who: i ? 'base' : 'key' }, R(el))); });
    figs.forEach((f, i) => { boxes.push(Object.assign({ who: 'cap' + i }, f.cap)); f.texts.forEach(t => boxes.push(Object.assign({}, t, { who: 'pile' + i + ':' + t.txt, grp: 'pile' + i }))); });
    const overlaps = [];
    for (let i = 0; i < boxes.length; i++) for (let j = i + 1; j < boxes.length; j++) { const a = boxes[i], b = boxes[j];
      if ((a.grp || a.who) !== (b.grp || b.who) && a.w && b.w && a.l < b.r - 0.5 && b.l < a.r - 0.5 && a.t < b.b - 0.5 && b.t < a.b - 0.5) overlaps.push(a.who + ' / ' + b.who); }
    const spill = []; figs.forEach((f, i) => f.texts.forEach(t => { if (t.l < f.fig.l - 1 || t.r > f.fig.r + 1) spill.push('pile' + i + ':' + t.txt); }));
    const key = g.querySelector('.apv-cher-key'), base = g.querySelector('.apv-cher-base');
    return { n: figs.length, small: figs.map(f => f.small), side: figs.length === 2 && figs[1].fig.l > figs[0].fig.r - 1,
      plateGap: figs.length === 2 && figs[0].plate && figs[1].plate ? Math.abs(figs[0].plate.b - figs[1].plate.b) : null,
      capGap: figs.length === 2 ? Math.abs(figs[0].cap.t - figs[1].cap.t) : null,
      ratio: figs.length === 2 && figs[0].plate && figs[1].plate ? Math.round(figs[0].plate.w / figs[1].plate.w * 100) / 100 : null,
      keyOnce: count('set by competition') === 1 && count('Cherry on top') === 1, baseOnce: count('Widest base') === 1,
      keyAbove: !!(key && figs.length && key.getBoundingClientRect().bottom <= figs[0].fig.t + 1), baseBelow: !!(base && figs.length && base.getBoundingClientRect().top >= Math.max(...figs.map(f => f.fig.b)) - 1),
      eachBracket: figs.every(f => f.texts.some(t => t.txt === 'Top of range') && f.texts.some(t => /^\$/.test(t.txt))), overlaps, spill,
      counts: { comp: count('set by competition'), top: count('Cherry on top'), base: count('Widest base') } };
  });
}
// the expectations, the same in both tests: side by side when wide, stacked on a phone
function checkPair(L, label, wide, expect) {
  expect(L && L.n === 2 && L.small[0] && !L.small[1], label + ': two piles, the smaller first: ' + JSON.stringify(L && L.small));
  if (!L) return;
  expect(wide ? L.side : !L.side, label + ': ' + (wide ? 'side by side' : 'stacked'));
  if (wide) {
    expect(L.plateGap !== null && L.plateGap <= 1.5, label + ': both plates on one line (gap ' + L.plateGap + ' px)');
    expect(L.capGap !== null && L.capGap <= 1, label + ': both headings level (gap ' + L.capGap + ' px)');
  }
  expect(L.keyOnce && L.baseOnce, label + ': the explainer and the base caption once each: ' + JSON.stringify(L.counts));
  expect(L.keyAbove && L.baseBelow, label + ': the explainer above the piles, the base caption under them');
  expect(L.eachBracket, label + ': each pile keeps its own bracket and figures');
  expect(!L.overlaps.length, label + ': no words overlap: ' + L.overlaps.join(', '));
  expect(!L.spill.length, label + ': each pile\'s labels inside its own column: ' + L.spill.join(', '));
  expect(L.ratio !== null && Math.abs(L.ratio - 0.7) < 0.03, label + ': the smaller photo at about 70 per cent: ' + L.ratio);
}
module.exports = { pairLayout, checkPair };
