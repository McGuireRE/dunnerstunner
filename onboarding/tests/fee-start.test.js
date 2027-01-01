// What a new agreement's fee starts as (Tim, 1 January 2027): the fee set on the home's newest appraisal, or else his usual one, as a percentage of the whole
// price with a minimum; and the fee coming first in the appraisal's set-up. At 390 px in light and dark, against the mock database. Made-up homes, people and figures.
const K = require('./diary-kit.js'), { ID } = K, path = require('path');
const errs = [], AP = '99999999-aaaa-4aaa-8aaa-0000000000a1', AP2 = '99999999-aaaa-4aaa-8aaa-0000000000a2', AG = '99999999-cccc-4ccc-8ccc-0000000000a1', VER = 'v3.15-26102026';
const now = Date.now(), at = m => new Date(now + m * 6e4).toISOString(), FEES = ['aboveType', 'flat', 'thr', 'pct', 'pct2', 'min'];
const USUAL = { aboveType: 'whole', pct: '3', min: '5,000' }, KICK = { low: '1', high: '10', from: '80' }, RANGE = [{ key: 'A', option: 'Your home', low: 690000, high: 740000 }];
const appr = (o, setup) => Object.assign({ id: AP, property_id: ID.P14, title: 'x', address: '14 Example Street, Testville', prepared_for: 'Jo', prepared_on: '2027-01-01', status: 'draft', created_by: K.AGENT, created_at: at(-90), updated_at: at(-60), kind: 'standard', private_notes: '', fields: { ranges: RANGE }, sections: [], asks: { v: 1, mode: 'none' },
  setup: Object.assign({ v: 1, suburb: 'Testville', preparedFor: 'Jo', note: '', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'claude', tabs: {}, market: false }, setup) }, o);
const agr = (config, o) => Object.assign({ id: AG, property_id: ID.P14, ref: 'T-1', address: '14 Example Street, Testville', status: 'draft', agreement_version: VER, legal: {}, created_at: at(-50), updated_at: at(-50), config: Object.assign({ appr: 'done', ask: '700,000', aml: 'Manual', approach: 'invited', mktMode: 'later' }, config),
  answers: { capacity: 'Owners', gst: 'no', titleOk: true, work: 'no', wt: 'no', meth: 'no', def: 'no', prior: 'none', pBed: '3', pBath: '1', pType: 'House' } }, o);
// the answer held back or lost, as the test says: window.__hold (ms), window.__lost
const SLOW = () => { let v; Object.defineProperty(window, 'supabase', { configurable: true, get: () => v, set(s) { const make = s.createClient; s.createClient = (...a) => { const c = make(...a), from = c.from.bind(c); c.from = n => { const q = from(n); if (n !== 'signup_settings') return q; const then = q.then.bind(q), h = +localStorage.getItem('tHold') || 0, lost = localStorage.getItem('tLost') === '1';
  q.then = (ok, no) => new Promise(r => setTimeout(r, h)).then(() => lost ? { data: null, error: { message: 'Failed to fetch' } } : new Promise((a2, b2) => then(a2, b2))).then(ok, no); return q; }; return c; }; v = s; } }); };
(async () => {
  const b = await K.chromium.launch();
  await Promise.all(['light', 'dark'].map(async scheme => {
    const k = await K.kit(b, errs, { scheme }), p = k.p, expect = (c, m) => { if (!c) errs.push(scheme + ': ' + m); }, J = JSON.stringify; await k.ctx.addInitScript(SLOW);
    const fine = async w => { expect(!(await k.side()), 'sideways scroll: ' + w); expect(!/\u2014/.test(await p.evaluate(() => document.getElementById('main').innerText)), w + ': an em dash'); };
    const edit2 = `properties/${ID.P14}/agreement/${AG}/edit/2`, rec = async () => (await k.db()).agreements.find(a => a.id === AG), fee = c => J(FEES.map(f => c[f] || '')), says = () => k.text('#tFeeFrom');
    const boxes = () => p.evaluate(F => JSON.stringify(F.map(f => { const e = document.querySelector('#t_' + f); return e ? e.value : ''; })), FEES);
    const open = async (o, ms, ls) => { const s = K.seed(); Object.assign(s, { signup_settings: [{ id: true, usual: o.usual || USUAL, kicker: KICK }], appraisal_views: o.views || [], agreements: [o.ag || agr({})], agreement_people: [{ id: 'N1', agreement_id: AG, position: 1, legal_name: 'Jo Sample', pref_name: 'Jo', email: 'jo@example.com', phone: '', signed_at: null, created_at: at(-50), updated_at: at(-50) }] }, o.more);
      await k.signIn(s); if (ls) await k.set(ls); await k.go(o.at || edit2, ms || 2600); };

    // no appraisal: his usual fee, said, saved by itself, and his to change
    await open({}); expect(await boxes() === J(['whole', '', '', '3', '', '5,000']), 'his usual fee: ' + await boxes()); expect(/^Filled in for you\. Change anything you agree differently\.$/.test(await says()), 'and says so: ' + await says()); expect(/21,000/.test(await k.text('#tCalcOut')), 'and what it comes to: ' + await k.text('#tCalcOut'));
    await k.wait(1200); { const c = (await rec()).config; expect(fee(c) === J(['whole', '', '', '3', '', '5,000']) && !('thr' in c) && !('flat' in c), 'it is on the agreement: ' + J(c)); expect(c.ask === '700,000' && c.mktMode === 'later', 'and nothing else of it changed'); } await fine('filled in');
    await p.locator('#tFeeBoxes').scrollIntoViewIfNeeded(); await p.screenshot({ path: path.join(__dirname, 'out', `fee_start_agreement_${scheme}.png`) });
    { const r = await rec(); await k.go(edit2, 2200); expect(await boxes() === J(['whole', '', '', '3', '', '5,000']) && !(await says()), 'opened again: as it was, and no longer said'); expect(fee((await rec()).config) === fee(r.config), 'nothing written over it'); }
    // undo takes it off, and it doesn't come straight back
    await open({}); await k.wait(1200); await p.click('#tKeepSlot [data-kpundo]'); await k.wait(1500); expect(!(await rec()).config.pct && !(await rec()).config.min, 'undone: ' + fee((await rec()).config)); await p.click('#tKeepSlot [data-kpundo]'); await k.wait(1500); expect((await rec()).config.pct === '3', 'put back');
    // typed over: his figure stays
    await p.fill('#t_pct', '2.5'); await p.press('#t_pct', 'Tab'); await k.wait(1500); await k.go(edit2, 2200); expect(await p.inputValue('#t_pct') === '2.5' && (await rec()).config.pct === '2.5', 'changed: kept');

    // the appraisal's own fee comes before his usual one
    await open({ views: [appr({}, { fee: { aboveType: 'whole', pct: '2', min: '4,000' } })] }); expect(await boxes() === J(['whole', '', '', '2', '', '4,000']), 'the appraisal\'s percentage: ' + await boxes());
    await open({ views: [appr({}, { fee: { aboveType: 'none', min: '5,000' } })] }); await k.wait(900); expect(await boxes() === J(['none', '21,450', '', '', '', '5,000']) && fee((await rec()).config) === await boxes(), 'a fixed amount, worked out from the range: ' + await boxes());
    await open({ views: [appr({}, { fee: { aboveType: 'split', pct: '1', pct2: '10', min: '5,000' } })] }); await k.wait(900); expect(await boxes() === J(['split', '', '552,000', '1', '10', '5,000']) && fee((await rec()).config) === await boxes(), 'the kicker, its price from the range: ' + await boxes());
    // the newest appraisal decides, even when it has no fee of its own
    await open({ views: [appr({ updated_at: at(-600) }, { fee: { aboveType: 'whole', pct: '2', min: '4,000' } }), appr({ id: AP2, updated_at: at(-5) }, {})] }); expect(await boxes() === J(['whole', '', '', '3', '', '5,000']), 'the newest appraisal, with no fee set: his usual one: ' + await boxes());
    // two fees, or one not finished: neither goes in, and the way to settle it is there
    const TWO = { offers: [{ aboveType: 'whole', pct: '3', min: '5,000' }, { aboveType: 'split', pct: '1', thr: '552,000', pct2: '10', min: '5,000' }] };
    for (const [st, to] of [['draft', `appraisals/${AP}/step/1`], ['sent', `appraisals/${AP}`]]) { await open({ views: [appr({ status: st }, { fee: TWO })] }); await k.wait(700); expect(await boxes() === J(['whole', '', '', '', '', '']) && /^The appraisal offers a choice of fees\. Open "Your fee for them", or type one here\.$/.test(await says()), st + ', two fees: ' + await boxes() + await says()); expect((await p.getAttribute('#tFeeFrom a', 'href')).endsWith(to), 'the link: ' + await p.getAttribute('#tFeeFrom a', 'href')); expect(!(await rec()).config.pct && !(await rec()).config.min, 'nothing on the agreement'); await fine('two fees'); }
    await p.click('#tFeeFrom a'); await k.wait(2000); expect(await k.where() === `appraisals/${AP}`, 'and it goes there: ' + await k.where());
    await open({ views: [appr({ fields: {} }, { fee: { aboveType: 'split', pct: '1', pct2: '10' } })] }); expect(await boxes() === J(['whole', '', '', '', '', '']) && /The fee on the appraisal isn't finished\./.test(await says()), 'unfinished: ' + await says());
    await open({ usual: {} }); expect(await boxes() === J(['whole', '', '', '', '', '']) && /^Set your usual fee once, and it fills in here\.$/.test(await says()), 'none kept yet: ' + await says());

    // an older blank one (a set fee up to 250,000 and nothing else) is blank too
    await open({ ag: agr({ thr: '250000', aboveType: 'pct' }) }); await k.wait(900); expect(fee((await rec()).config) === J(['whole', '', '', '3', '', '5,000']), 'an older blank one: ' + fee((await rec()).config));
    // never over anything of his: a figure, another shape, or one that is sent, signed or part signed
    for (const [w, c] of [['the older shape with its set fee', { aboveType: 'pct', thr: '250000', flat: '9,000' }], ['a percentage alone', { aboveType: 'whole', pct: '2' }], ['a minimum alone', { aboveType: 'whole', min: '7,000' }], ['another price', { aboveType: 'pct', thr: '300000' }], ['a kicker begun', { aboveType: 'split', thr: '600,000' }]]) {
      await open({ ag: agr(c) }, 2000); await k.wait(500); expect(!(await says()), w + ': nothing said'); const r = (await rec()).config; expect(FEES.filter(f => f !== 'aboveType').every(f => (r[f] || '') === (c[f] || '')), w + ': left alone: ' + fee(r)); }
    for (const o of [{ status: 'sent', sent_at: at(-20) }, { status: 'signed', sent_at: at(-20), signed_at: at(-10) }]) { await open({ ag: agr({ thr: '250000', aboveType: 'pct' }, o) }, 2000); await k.wait(500); expect(fee((await rec()).config) === J(['pct', '', '250000', '', '', '']) && !(await says()), o.status + ': never touched: ' + fee((await rec()).config)); }

    // he types before the answer comes: his stays, whole
    await open({}, 900, { tHold: '2500' }); await p.fill('#t_pct', '2'); await k.wait(3200); expect(await boxes() === J(['whole', '', '', '2', '', '']) && !(await says()), 'he got there first: ' + await boxes());
    // another shape chosen before the answer comes
    await open({}, 900, { tHold: '2500' }); await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'none'); await k.wait(3200); expect(await p.inputValue('#t_aboveType') === 'none' && await p.inputValue('#t_flat') === '', 'another shape chosen first: ' + await boxes());
    // gone to another page before the answer: nothing lands there, and it is filled in when he is back
    await open({}, 900, { tHold: '2500' }); await p.click('[data-tp="0"]'); await k.wait(3200); expect(!(await rec()).config.pct, 'nothing written from a page he has left'); await k.set({ tHold: null }); await p.click('[data-tp="1"]'); await k.wait(1800); expect(await p.inputValue('#t_pct') === '3', 'back on it: filled in');
    // no answer: said, nothing guessed, and there the next time
    await open({}, 2200, { tLost: '1' }); expect(await boxes() === J(['whole', '', '', '', '', '']) && /^Your usual fee didn't load\./.test(await says()) && !(await rec()).config.pct, 'no signal: ' + await says()); await k.set({ tLost: null }); await k.go(edit2, 2400); expect(await p.inputValue('#t_pct') === '3', 'and filled in the next time');

    // a brand new agreement, from the property: a percentage of the whole price, filled in once it is a draft
    await open({ at: `properties/${ID.P14}/agreement/new`, more: { agreements: [], agreement_people: [] } }); await p.fill('#t_ask', '700000'); await p.locator('#tPeople [data-pk="legal_name"]').first().fill('Jo Sample'); await p.click('[data-tp="1"]'); await k.wait(3500); { const a = (await k.db()).agreements[0]; expect(a && fee(a.config) === J(['whole', '', '', '3', '', '5,000']), 'a new one: ' + J(a && a.config)); }
    await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'pct'); expect(await p.locator('#t_flat').count() === 1, 'and the older shape is still there to choose');

    // ── the appraisal's set-up: the fee comes first, before there is a range ──
    await open({ at: `appraisals/${AP}/step/1`, views: [appr({ fields: {} }, {})], more: { agreements: [], agreement_people: [] } }, 3200);
    const heads = () => p.evaluate(() => [...document.querySelectorAll('#stPage h2')].filter(h => h.offsetParent).map(h => h.textContent.trim())); { const h = await heads(); expect(h[0] === 'Your fee for them' && h.filter(x => x === 'Your fee for them').length === 1 && h.includes('The home'), 'first, and once: ' + h.join(' | ')); }
    expect(await p.inputValue('#apsF_whole_pct') === '3' && await p.inputValue('#apsF_min') === '5,000' && /your usual fee/.test(await k.text('#apsFeeNote')), 'his usual one shows: ' + await k.text('#apsFeeNote')); await fine('step 1'); await p.evaluate(() => scrollTo(0, 0)); await p.screenshot({ path: path.join(__dirname, 'out', `fee_start_step1_${scheme}.png`) });
    const view = async () => (await k.db()).appraisal_views[0]; await p.check('#apsFee [data-fee-on="split"]'); await p.uncheck('#apsFee [data-fee-on="whole"]'); await k.wait(2500); expect(/Filled in once your range is in, in step 4\./.test(await k.text('#apsFee')), 'a kicker before there is a range: ' + (await k.text('#apsFee')).slice(0, 300)); { const f = (await view()).setup.fee; expect(f && f.aboveType === 'split' && f.pct === '1' && !f.thr, 'kept: ' + J(f)); }
    await k.go(`appraisals/${AP}/step/4`, 3000); await p.fill('#apsLo0', '690000'); await p.fill('#apsHi0', '740000'); await p.click('#next'); await k.wait(3000); await k.go(`appraisals/${AP}/step/1`, 3000); expect(await p.inputValue('#apsF_split_thr') === '552,000', 'the range is in, so its price is: ' + await p.inputValue('#apsF_split_thr'));
    await k.go(`appraisals/${AP}/step/7`, 3000); { const h = await heads(); expect(!h.includes('Your fee for them'), 'and not in step 7 as well: ' + h.join(' | ')); }
    await k.ctx.close();
  }));
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exitCode = 1;
})().catch(e => { errs.push('crashed'); console.log(JSON.stringify({ crashed: String(e.stack || e).slice(0, 900), errs }, null, 1)); process.exit(1); });
