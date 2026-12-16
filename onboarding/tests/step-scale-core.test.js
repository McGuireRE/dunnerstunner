// The shared step scale (066, src/step-scale-core.js), loaded on its own with the portal's styles, in a browser at 390 px, light and dark.
// Covers: the markup (a radiogroup of radio buttons named by their labels, the middle one larger, nothing chosen for null, the end words);
// tap targets at least 44 px tall and seven steps on one line with no sideways scroll; a tap chooses and calls onPick(value, before) once;
// the arrow keys, Home and End move it with only one step in the tab order (roving tabindex); set() and value(); read-only draws the
// chosen step and refuses every tap and key; the chosen step stands out in light and dark. Made-up labels only; nothing about comparables.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const SRC = path.join(__dirname, '..', 'src');
const css = fs.readFileSync(path.join(SRC, 'styles.html'), 'utf8'), core = fs.readFileSync(path.join(SRC, 'step-scale-core.js'), 'utf8');
const out = {}; const errs = [];
const expect = (c, m) => { if (!c) errs.push(m); };
const STEPS = [[-3, 'Far below'], [-2, 'Below'], [-1, 'A little below'], [0, 'Level'], [1, 'A little above'], [2, 'Above'], [3, 'Far above']];
(async () => {
  const b = await chromium.launch();
  for (const scheme of ['light', 'dark']) {
    const ctx = await b.newContext({ viewport: { width: 390, height: 700 }, colorScheme: scheme, hasTouch: true, isMobile: true }); await ctx.route('https://**', r => r.fulfill({ status: 404, body: '' }));   // the styles' fonts: nothing leaves the machine
    const p = await ctx.newPage();
    p.on('pageerror', e => errs.push('page: ' + e.message));
    await p.setContent('<!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1">' + css + '</head><body><main style="padding:0 16px"><div class="card"><h4 id="h1">Where it sits</h4><div id="a"></div><div id="b"></div><div id="c"></div></div></main></body></html>');
    await p.addScriptTag({ content: core });
    await p.evaluate(steps => { const S = window.STEPSCALE; window.picks = [];
      document.getElementById('a').innerHTML = S.html({ id: 'sa', steps, value: null, ends: ['Below', 'Level', 'Above'], labelledby: 'h1' });
      document.getElementById('b').innerHTML = S.html({ id: 'sb', steps, value: -1, label: 'Second scale' });
      document.getElementById('c').innerHTML = S.html({ id: 'sc', steps, value: 2, label: 'Read only', disabled: true });
      S.wire(document.getElementById('sa'), { onPick: (v, before) => window.picks.push([v, before]) }); S.wire(document.getElementById('sa'), { onPick: () => window.picks.push('twice') });
      S.wire(document.getElementById('sc'), { onPick: (v, before) => window.picks.push(['ro', v, before]) }); }, STEPS);
    const st = id => p.evaluate(i => { const el = document.getElementById(i), r = [...el.querySelectorAll('[role=radio]')];
      return { group: el.querySelector('[role=radiogroup]').getAttribute('aria-labelledby') || el.querySelector('[role=radiogroup]').getAttribute('aria-label'), names: r.map(x => x.getAttribute('aria-label')),
        on: r.filter(x => x.getAttribute('aria-checked') === 'true').map(x => x.dataset.stpV), tab: r.filter(x => x.tabIndex === 0).map(x => x.dataset.stpV), mid: r.findIndex(x => x.classList.contains('mid')),
        dis: r.every(x => x.disabled), minH: Math.min(...r.map(x => x.getBoundingClientRect().height)), tops: [...new Set(r.map(x => Math.round(x.getBoundingClientRect().top)))].length,
        dot: r.map(x => x.querySelector('i').getBoundingClientRect().width), ends: [...el.querySelectorAll('.stp-ends span')].map(x => x.textContent).join('|'), value: window.STEPSCALE.value(el) }; }, id);
    let a = await st('sa'); out['a_' + scheme] = a;
    expect(a.group === 'h1' && a.names.join('|') === STEPS.map(s => s[1]).join('|') && !a.on.length && a.tab.join() === '0' && a.mid === 3 && a.value === null && a.ends === 'Below|Level|Above', scheme + ': null draws nothing chosen, the middle in the tab order: ' + JSON.stringify(a));
    expect(a.minH >= 44 && a.tops === 1 && a.dot[3] > a.dot[2], scheme + ': 44 px tall, one line, the middle larger: ' + JSON.stringify([a.minH, a.tops, a.dot]));
    expect(!(await p.evaluate(() => document.documentElement.scrollWidth > window.innerWidth)), scheme + ': no sideways scroll at 390 px');
    const bb = await st('sb'); expect(bb.on.join() === '-1' && bb.tab.join() === '-1' && bb.group === 'Second scale' && bb.value === -1, scheme + ': a value draws it chosen and in the tab order');
    // a tap
    await p.click('#sa [data-stp-v="1"]'); a = await st('sa');
    expect(a.on.join() === '1' && a.tab.join() === '1' && JSON.stringify(await p.evaluate(() => window.picks)) === '[[1,null]]', scheme + ': a tap chooses and calls onPick once (wired twice, once): ' + JSON.stringify(await p.evaluate(() => window.picks)));
    await p.click('#sa [data-stp-v="1"]'); expect((await p.evaluate(() => window.picks.length)) === 1, scheme + ': the same step again calls nothing');
    // keys
    await p.focus('#sa [data-stp-v="1"]'); await p.keyboard.press('ArrowRight'); await p.keyboard.press('ArrowDown'); await p.keyboard.press('ArrowRight'); a = await st('sa');
    out['keys_' + scheme] = await p.evaluate(() => [window.picks.map(x => x.join(':')).join(','), document.activeElement.getAttribute('aria-label')]);
    expect(a.on.join() === '3' && out['keys_' + scheme][0] === '1:,2:1,3:2' && out['keys_' + scheme][1] === 'Far above', scheme + ': the arrow keys move it and the focus, stopping at the end: ' + JSON.stringify(out['keys_' + scheme]));
    await p.keyboard.press('Home'); a = await st('sa'); expect(a.on.join() === '-3' && a.tab.join() === '-3', scheme + ': Home goes to the first');
    await p.keyboard.press('End'); await p.keyboard.press('ArrowLeft'); await p.keyboard.press('ArrowUp'); a = await st('sa'); expect(a.on.join() === '1', scheme + ': End, then back two: ' + a.on);
    // set and value
    await p.evaluate(() => window.STEPSCALE.set(document.getElementById('sa'), null)); a = await st('sa');
    expect(!a.on.length && a.tab.join() === '0' && a.value === null, scheme + ': set(null) clears it, the middle back in the tab order');
    const n0 = await p.evaluate(() => window.picks.length);
    await p.evaluate(() => window.STEPSCALE.set(document.getElementById('sa'), -2)); a = await st('sa');
    expect(a.on.join() === '-2' && (await p.evaluate(() => window.picks.length)) === n0, scheme + ': set() shows a value without calling onPick');
    // read-only
    let c = await st('sc'); await p.evaluate(() => document.querySelector('#sc [data-stp-v="-3"]').click()); await p.evaluate(() => document.querySelector('#sc [data-stp-v="2"]').dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowLeft', bubbles: true })));
    c = await st('sc'); expect(c.dis && c.on.join() === '2' && !(await p.evaluate(() => window.picks.some(x => x[0] === 'ro'))), scheme + ': read-only shows the value and refuses taps and keys: ' + JSON.stringify(c));
    // the chosen step stands out from the rest, in this scheme's colours
    out['look_' + scheme] = await p.evaluate(() => { const on = getComputedStyle(document.querySelector('#sb [aria-checked="true"] i')), off = getComputedStyle(document.querySelector('#sb [aria-checked="false"] i')); return { on: on.backgroundColor, off: off.backgroundColor, ring: off.borderTopColor, page: getComputedStyle(document.body).backgroundColor }; });
    expect(out['look_' + scheme].on !== out['look_' + scheme].off && out['look_' + scheme].ring !== out['look_' + scheme].off, scheme + ': the chosen step stands out: ' + JSON.stringify(out['look_' + scheme]));
    await p.screenshot({ path: path.join(__dirname, 'out', 'step_scale_core_390_' + scheme + '.png') });
    await ctx.close();
  }
  expect(out.look_light.page !== out.look_dark.page, 'light and dark draw differently');
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ errs: ['crash: ' + e.message] })); process.exit(1); });
