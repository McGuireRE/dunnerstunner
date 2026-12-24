// 081 (review, 25 December 2026): the source and sign chips on a lead's page, tapped faster than the database answers. Every tap counts, one save
// goes at a time with the newest state last, a failed save puts the chips back to what is really stored and says so, a reply lost after the save
// had landed is not called a failure, and the page is never read again before the save lands. Against the mock database (tiles-help.js).
const { chromium } = require('playwright'); const H = require('./tiles-help.js');
const errs = [], out = {};
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); };
  const T = await H.open(b, { width: 390, scheme: 'light', errs }), p = T.p;
  // window.__s: { ms, how: ['ok' | 'fail' | 'refuse' | 'lost', ...] } for the saves to come; __log: each save with when it went and came back
  await T.ctx.addInitScript(() => { window.__s = { ms: 0, how: [], getFails: false }; window.__log = []; const t = setInterval(() => { if (!window.supabase || window.supabase.__w) return; const c0 = window.supabase.createClient; window.supabase.__w = 1; clearInterval(t);
    window.supabase.createClient = (...a) => { const c = c0(...a), r0 = c.rpc.bind(c); c.rpc = async (n, x) => { if (n === 'agent_lead_get' && window.__s.getFails) return { data: null, error: { message: 'TypeError: Failed to fetch' } }; if (n !== 'agent_lead_save') return r0(n, x);
      const e = { p: JSON.parse(JSON.stringify(x.p)), at: performance.now() }; window.__log.push(e); const how = window.__s.how.shift() || 'ok'; await new Promise(r => setTimeout(r, window.__s.ms));
      const r = how === 'fail' ? { data: null, error: { message: 'TypeError: Failed to fetch' } } : how === 'refuse' ? { data: null, error: { message: 'Choose where it came from' } } : await r0(n, x); e.end = performance.now(); return how === 'lost' ? { data: null, error: { message: 'TypeError: Failed to fetch' } } : r; }; return c; }; }, 1); });
  const set = s => p.evaluate(s => { Object.assign(window.__s, { ms: 0, how: [], getFails: false }, s); window.__log.length = 0; }, s), log = () => p.evaluate(() => window.__log);
  const tap = async (...l) => { for (const [k, v] of l) await p.evaluate(([k, v]) => document.querySelector(`[data-la="${k}"][data-v="${v}"]`).click(), [k, v]); };   // as fast as a finger, or faster
  const on = k => p.$$eval(`[data-la="${k}"][aria-pressed="true"]`, l => l.map(x => x.dataset.v).join()), held = async () => { const l = (await T.db()).leads.find(x => x.id === 'L3'); return [l.source || '', l.signs.join()].join('|'); };
  const said = () => p.$$eval('#ldAbout .btn-note', l => l.filter(x => !x.hidden && x.textContent).map(x => x.textContent).join(' / '));
  const apart = l => l.every((e, i) => !i || e.at >= l[i - 1].end);
  const open = async () => { await T.go('leads/L3', 1500); await p.click('[data-lapen="source"]'); await p.click('[data-lapen="signs"]'); };
  await open(); ok((await held()) === 'spotted|skip', 'the lead starts as made: ' + await held());

  // ── two quick taps, then a third, with a slow reply ──
  await set({ ms: 700 }); await tap(['signs', 'vacant'], ['signs', 'garden']); ok((await on('signs')) === 'vacant,skip,garden' && (await T.txt('#laSignsV')) === 'Looks vacant, Skip out the front, Garden or landscaping', 'both show at once: ' + await on('signs')); ok(/^Saving\.\.\.$/.test(await said()) || (await T.wait(100), /^Saving\.\.\.$/.test(await said())), 'and it says it is saving: ' + await said());
  await T.wait(200); await tap(['signs', 'skip']); await T.wait(2000);
  let l = await log(); out.quick = l.map(e => e.p); ok(l.length === 2 && apart(l) && JSON.stringify(l[0].p) === '{"signs":["vacant","skip"]}' && JSON.stringify(l[1].p) === '{"signs":["vacant","garden"]}', 'one save at a time, the newest state last: ' + JSON.stringify(out.quick));
  ok((await held()) === 'spotted|vacant,garden' && (await on('signs')) === 'vacant,garden' && (await said()) === 'Saved.', 'every tap is kept: ' + await held() + ' ' + await said());
  // ── the source chips, and a source and a sign together ──
  await set({ ms: 500 }); await tap(['source', 'letter'], ['source', 'event'], ['signs', 'other']); ok((await on('source')) === 'event' && /Event/.test(await T.txt('#laSrcV')), 'the last source tapped shows'); await T.wait(1500); l = await log();
  ok(l.length === 2 && apart(l) && JSON.stringify(l[1].p) === '{"source":"event","signs":["vacant","garden","other"]}' && (await held()) === 'event|vacant,garden,other', 'the last source and the sign are both kept: ' + JSON.stringify(l.map(e => e.p)) + ' ' + await held());
  // ── the same chip twice, quickly ──
  await set({ ms: 400 }); await tap(['source', 'event'], ['source', 'event']); await T.wait(1200); ok((await held()).startsWith('event|') && (await on('source')) === 'event', 'on and off again ends as it began: ' + await held());

  // ── the first save fails, a newer tap is waiting: it carries both ──
  await set({ ms: 400, how: ['fail', 'ok'] }); await tap(['signs', 'painting'], ['source', 'online']); await T.wait(1400); l = await log(); ok(l.length === 2 && (await held()) === 'online|vacant,garden,painting,other' && (await said()) === 'Saved.', 'a tap after a failed save carries what that one held: ' + JSON.stringify(l.map(e => e.p)) + ' ' + await held());
  // ── a save that fails, with nothing after it ──
  await set({ ms: 300, how: ['fail', 'fail'] }); await tap(['signs', 'scaffolding'], ['signs', 'garden']); await T.wait(1500); out.failed = await said();
  ok((await on('signs')) === 'vacant,garden,painting,other' && (await T.txt('#laSignsV')) === 'Looks vacant, Garden or landscaping, Painting and touch-ups, Other' && (await held()) === 'online|vacant,garden,painting,other', 'the chips go back to what is stored: ' + await on('signs'));
  ok(out.failed === 'Not saved. Check you have signal, then try again. These are back to what is saved.', 'and it says so: ' + out.failed);
  await set({ ms: 200, how: ['refuse'] }); await tap(['source', 'phone']); await T.wait(900); ok((await on('source')) === 'online' && /^Choose where it came from\.? These are back to what is saved\.$/.test(await said()), 'a refusal says why, and goes back: ' + await said());
  await set({ ms: 200, how: ['fail'], getFails: true }); await tap(['source', 'phone']); await T.wait(900); ok((await on('source')) === 'online' && /^Not saved\./.test(await said()), 'with no signal to ask, back to the last answer'); await set({}); await tap(['source', 'phone']); await T.wait(500); ok((await held()).startsWith('phone|'), 'and the next tap saves: ' + await held());
  // ── the save lands but its reply is lost: the chips say what is stored ──
  await set({ ms: 200, how: ['lost'] }); await tap(['signs', 'vacant']); await T.wait(900); ok((await held()) === 'phone|garden,painting,other' && (await on('signs')) === 'garden,painting,other' && (await said()) === 'Saved.', 'a lost reply is not a failed save: ' + await on('signs') + ' ' + await said());

  // ── away from the page and back while it saves: nothing is lost, and the page waits for the save ──
  await set({ ms: 700 }); await tap(['signs', 'tidy'], ['signs', 'building']); await p.evaluate(() => { history.pushState(null, '', '/portal/leads'); window.dispatchEvent(new PopStateEvent('popstate')); }); await T.wait(150); await p.evaluate(() => { history.pushState(null, '', '/portal/leads/L3'); window.dispatchEvent(new PopStateEvent('popstate')); }); await T.wait(3000);
  ok((await held()) === 'phone|tidy,garden,building,painting,other' && (await T.txt('#laSignsV')) === 'Tidy-ups, Garden or landscaping, Building works, Painting and touch-ups, Other', 'left and come back: ' + await held() + ' ' + await T.txt('#laSignsV'));
  ok(!(await T.side()), 'no sideways scroll'); await T.ctx.close(); await b.close();
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
