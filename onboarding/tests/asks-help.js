// What the tests of the questions between an appraisal's pages share (128). Invented data only.
const path = require('path'), K = require('./campaign-seed.js'), ASK = require('../src/asks-core.js'); const { wait, db } = K;
module.exports = X => {
  const shot = (p, n, full) => p.screenshot({ path: path.join(__dirname, 'out', 'asks_' + n + '.png'), fullPage: !!full });
  const pop = p => p.evaluate(() => { const c = document.querySelector('.ask-ov .ask-card'); if (!c) return null; const t = s => { const e = c.querySelector(s); return e ? e.textContent.trim() : ''; }; return { head: t('.ask-h'), lead: t('.ask-lead'), q: t('.ask-q'), go: t('[data-ask-go]'), off: !!(c.querySelector('[data-ask-go]') || {}).disabled, skip: !!c.querySelector('[data-ask-skip]'), say: t('.ask-say') }; });
  const page = p => p.evaluate(() => { const d = document.querySelector('.apv-doc'), on = [...d.querySelectorAll('.apv-page')].filter(x => getComputedStyle(x).display !== 'none').map(x => x.dataset.page); return [...new Set(on)].join('+'); });
  const tap = (p, s) => p.evaluate(s => { const L = [...document.querySelectorAll(s)].filter(x => x.offsetParent); if (!L.length) throw new Error('nothing to tap: ' + s); L[0].click(); }, s), go = async p => { await tap(p, '[data-ask-go]'); await wait(p, 180); };
  const pick = async (p, t, s) => { await p.evaluate(([t, s]) => { const b = [...document.querySelectorAll((s || '.ask-ov') + ' .ask-o')].find(x => (x.querySelector('b') || x).textContent.trim() === t); if (!b) throw new Error('no choice ' + t); b.click(); }, [t, s]); };
  const answers = async p => { const o = {}; (await db(p)).qa_answers.filter(a => a.source === 'appraisal_priorities').forEach(a => { o[a.question_key] = a.value; }); return o; };

  // the campaign tests' shared style shows every page at once: these look at one page at a time
  const open = async (p, u) => { await p.goto(u); await wait(p, 2200); await p.evaluate(() => { const s = document.getElementById('bothPages'); if (s) s.remove(); }); };
  const toPrice = async p => { await tap(p, '[data-to-price] button, [data-to-price] [data-apv-page]'); await wait(p, 400); };
  // answers a popup's questions as they come, the first choice unless told otherwise. Gives back what was asked
  const F = ASK.face(ASK.clean(), true), F2 = ASK.face(ASK.clean({ v: 2 }), true), all = F.qs.concat(F2.qs, ASK.face(ASK.clean({ v: 2 }), false).qs); const walk = async (p, ans) => { const seen = [], at = await page(p); for (let n = 0; n < 12; n++) { const q = await pop(p); if (!q || !q.q) break; seen.push(q.q); const k = all.find(x => x.text.toLowerCase() === q.q.toLowerCase()) || {}; if (!k.key) { X.errs.push('not a standard question: ' + q.q); break; } const a = ans[k.key];
      if (k.type === 'who') { await p.evaluate(() => document.querySelectorAll('.ask-ov [data-who]').forEach(b => { if (b.getAttribute('aria-pressed') !== 'true') b.click(); })); } else if (k.type === 'money') await p.fill('.ask-ov [data-money]', String(a || 500000)); else if (k.type === 'date') { await p.fill('.ask-ov [data-date]', a || '2027-03-28'); await p.fill('.ask-ov [data-text]', 'AK the new place settles'); } else if (k.type === 'text') await p.fill('.ask-ov [data-text]', a || 'AK some words'); else await pick(p, a || k.choices[0].t);
      X.expect(!(await pop(p)).off, 'answered, so it can go on: ' + k.key); await go(p); if ((await page(p)) !== at && !(await pop(p))) break; } return seen; };
  return { shot, pop, page, tap, go, pick, answers, open, toPrice, F, F2, walk };
};
