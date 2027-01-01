// The marketing list (132, look 21; Tim, 1 January 2027: "make the premium 12k. never pay more with removal ... $85 for bronze", "Yes, Elite to $12,000"). No browser: just node.
// 1. today's prices, and the old ones a choice made before keeps. 2. Taking something out never costs more, adding never costs less, from every package at both price
// lists. 3. Going to and from a campaign's package. 4. A copy sent at any look from 1 to 20 draws letter for letter as it did. 5. 132 seals the look the page draws.
const { execFileSync } = require('child_process'), path = require('path'), vm = require('vm'), fs = require('fs'); const errs = [], out = {}, expect = (c, m) => { if (!c) errs.push(m); }, ROOT = path.join(__dirname, '..', '..');
const read = (...p) => fs.readFileSync(path.join(ROOT, ...p), 'utf8'), C = {}; C.window = C; vm.createContext(C); vm.runInContext(read('catalogue.js'), C); vm.runInContext(read('onboarding', 'src', 'plan-core.js'), C);
const A = C.APL, get = x => vm.runInContext(x, C), ITEMS = get('ITEMS'), PK = get('PACKAGES'), KEYS = Object.keys(PK);

// ── 1. prices ──
expect(KEYS.map(k => PK[k].price).join() === '3000,6000,12000' && ITEMS.rc_bronze.price === 85 && ITEMS.rc_silver.price === 275, 'today\'s prices: ' + KEYS.map(k => PK[k].price)); expect(A.now() === 2, 'the price list has a number');
out.saving = {}; for (const k of KEYS) for (const b of ['tm_lo', 'tm_mid', 'tm_hi']) { const p = A.price(A.start(k, b)); expect(p.total === Math.min(PK[k].price, p.items) && p.saving >= 0, `${k} ${b} costs what it says: ` + JSON.stringify(p)); if (b === 'tm_mid') out.saving[k] = p.saving; }
expect(JSON.stringify(out.saving) === '{"digital":45,"premium":299.25,"elite":686.95}', 'the savings he was told: ' + JSON.stringify(out.saving));
{ const old = A.start('elite', 'tm_mid', 1), none = Object.assign({}, old); delete none.book; for (const p of [old, none, A.clean(none)]) expect(A.price(p).total === 11000 && A.stale(p) && A.price(A.today(p)).total === 12000, 'an Elite chosen before today stays $11,000 until he says');
  expect(A.unit('rc_bronze', {}, 1) === 289 && A.unit('rc_bronze', {}) === 85 && A.unit('rc_bronze', {}, 2) === 85, 'Bronze too'); expect(!A.stale(A.start('elite', 'tm_mid')) && !A.stale(A.start('premium', 'tm_mid', 1)), 'and nothing is said where nothing would move');
  expect([0, -1, 99, '2; x', null, NaN].every(b => A.bookOf({ book: b }) === 1) && A.bookOf({ book: 2 }) === 2, 'a number that isn\'t a price list is the old one, never today\'s'); }

// ── 2. the rule ──
{ let seed = 7; const rnd = n => (seed = (seed * 1103515245 + 12345) % 2147483648) % n, ids = Object.keys(ITEMS).filter(k => !ITEMS[k].fixed && !ITEMS[k].required); let taken = 0, put = 0, worst = null;
  for (const book of [1, 2]) for (const k of KEYS.concat('')) for (let w = 0; w < 40; w++) { let p = A.start(k, ['tm_lo', 'tm_mid', 'tm_hi'][w % 3], book);
    for (let n = 0; n < 14; n++) { const id = ids[rnd(ids.length)], had = p.sel[id] || 0, q = ITEMS[id].qty ? rnd(ITEMS[id].max + 1) : had ? 0 : 1, was = A.price(p), nx = A.set(p, id, q), now = A.price(nx), less = Object.keys(Object.assign({}, p.sel, nx.sel)).every(x => (nx.sel[x] || 0) <= (p.sel[x] || 0)), more = Object.keys(Object.assign({}, p.sel, nx.sel)).every(x => (nx.sel[x] || 0) >= (p.sel[x] || 0));
      if (less) { taken++; if (now.total > was.total) worst = ['took out', id, k, book, was.total, now.total]; } if (more) { put++; if (now.total < was.total) worst = ['added', id, k, book, was.total, now.total]; } if (now.total > now.items || now.saving < 0) worst = ['over', id, k]; p = nx; } }
  out.walk = [taken, put]; expect(!worst && taken > 1000 && put > 1000, 'taking out never costs more, adding never costs less: ' + JSON.stringify([worst, taken, put])); }
{ const t = (k, ...ch) => A.price(ch.reduce((p, [i, n]) => A.set(p, i, n), A.start(k, 'tm_mid'))).total;
  expect(t('elite', ['brochures', 0]) === 12000, 'Elite less its $100 brochures is still $12,000: ' + t('elite', ['brochures', 0])); expect(t('premium', ['rc_gold', 1]) === 6000 + (449 + get('DX_PRICE').rc_gold) - (275 + get('DX_PRICE').rc_silver), 'Silver to Gold adds the difference, with its Digital Exposure: ' + t('premium', ['rc_gold', 1]));
  expect(t('premium', ['x_twilight', 1]) === 6299, 'an extra adds its price'); expect(t('premium', ['x_twilight', 1], ['x_twilight', 0]) === 6000, 'and off again'); }

// ── 3. to a campaign's package and back ──
for (const k of KEYS) for (const book of [1, 2]) { const p = A.set(A.start(k, 'tm_mid', book), 'x_twilight', 1), c = A.toPackage(p), b = A.fromPackage(c, []); expect(c.book === book && b.book === book && A.price(b).total === A.price(p).total && A.toSave(p).book === book, `${k}: the price list goes with it`); delete c.book; expect(!A.fromPackage(c, []).book && A.price(A.fromPackage(c, [])).total === A.price(Object.assign({}, p, { book: 1 })).total, k + ': one with none is at the old prices'); }
{ const t = A.ticksOf(A.set(A.start('premium', 'tm_hi'), 'flyers', 0)), r = A.recommended('premium', 'tm_lo', t); expect(t.TM === 1 && r.sel.tm_lo === 1 && !r.sel.tm_hi && !r.sel.flyers && r.base === 'premium' && A.pure(A.recommended('premium', 'tm_lo', null)), 'his own ticks follow the home\'s price band: ' + JSON.stringify(t)); }

// ── 4. what has been sent ──
const load = s => { const w = {}; w.window = w; const c = vm.createContext(Object.assign(w, { console, URL, Date, Math, JSON, Intl })); vm.runInContext(s, c); return w.APPR; };
const NEW = load(read('onboarding', 'src', 'appraisal-core.js')), OLD = load(execFileSync('git', ['show', '705f4989:onboarding/src/appraisal-core.js'], { cwd: ROOT, encoding: 'utf8', maxBuffer: 1 << 26 }));
const plans = n => ({ type: 'plans', included: 'RB included', items: [{ key: 'premium', name: 'Premium', price: 6000, tagline: 'RB', items: ['RB photos', 'RB sign'], rec: n !== 3 }, { key: 'elite', name: 'Elite', price: 11000, items: ['RB'] }, { key: 'custom', name: 'Build your own', rec: n === 3 }].slice(0, n || 3) });
const secs = n => [{ type: 'heard', items: ['RB heard'] }, { type: 'prep', items: [{ tag: 'rec', what: 'RB prep' }] }, { type: 'heading', text: 'The price opinion' }, { type: 'opinion' }, { type: 'heading', text: 'Marketing plans' }, plans(n), { type: 'closer', heading: 'RB choosing' }];
const rec = (look, n) => ({ title: 'RB', address: '1 Rb Road, Rbvale', status: 'sent', setup: { v: 1 }, fields: { ranges: [{ key: 'A', option: 'Your home', low: 600000, high: 660000 }], method: { key: 'auction', name: 'Auction', text: 'RB' } }, sections: secs(n), look });
let same = 0; for (let l = 1; l <= 20; l++) for (const n of [0, 1, 2, 3]) { const a = NEW.render(rec(l, n), {}), o = OLD.render(rec(l, n), {}); if (a === o && a.includes('11,000') === (n !== 1)) same++; else errs.push(`look ${l}, ${n}: a sent copy changed`); } out.same = same; expect(same === 80 && OLD.LOOK === 20 && NEW.LOOK === 21, 'every copy already sent is as it was, its old prices too: ' + same);
{ const h = NEW.render(rec(21), {}); expect(/data-plan-box/.test(h) && !/class="apv-plans|apv-pdot|plan is shown first/.test(h) && /apv-packs apv-print-only/.test(h), 'from look 21 the open list goes there, and the packages in words only on paper'); }

// ── 5. the migration ──
{ const m = read('onboarding', 'migrations', '132_marketing_list.sql'), u = read('onboarding', 'migrations', '132_marketing_list_undo.sql'); expect(m.includes(`$s$'look', ${NEW.LOOK},$s$`) && u.includes("$s$'look', 21,$s$, $s$'look', 20,$s$"), '132 seals the look the page draws, and its undo goes back to 20');
  const pr = read('onboarding', 'tests', 'marketing-list-practice.sql'); expect(pr.split(m).length === 4 && pr.split(u).length === 3, 'the practice run holds the migration and the undo as they are now'); expect(!/drop (table|column)|delete from|truncate|disable trigger/i.test(m), 'nothing is dropped'); }
console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exitCode = errs.length ? 1 : 0;
