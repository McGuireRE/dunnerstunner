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
// the answer held back or lost, as the test says: tHold (ms), tLost (the table)
const SLOW = () => { let v; Object.defineProperty(window, 'supabase', { configurable: true, get: () => v, set(s) { const make = s.createClient; s.createClient = (...a) => { const c = make(...a), from = c.from.bind(c); c.from = n => { const q = from(n); const lost = localStorage.getItem('tLost') === n; if (n !== 'signup_settings' && !lost) return q; const then = q.then.bind(q), h = +localStorage.getItem('tHold') || 0;
  q.then = (ok, no) => new Promise(r => setTimeout(r, h)).then(() => lost ? { data: null, error: { message: 'Failed to fetch' } } : new Promise((a2, b2) => then(a2, b2))).then(ok, no); return q; }; return c; }; v = s; } }); };
(async () => {
  const b = await K.chromium.launch();
  await Promise.all(['light', 'dark'].map(async scheme => {
    const k = await K.kit(b, errs, { scheme }), p = k.p, expect = (c, m) => { if (!c) errs.push(scheme + ': ' + m); }, J = JSON.stringify; await k.ctx.addInitScript(SLOW);
    const fine = async w => { expect(!(await k.side()), 'sideways scroll: ' + w); expect(!/\u2014/.test(await p.evaluate(() => document.getElementById('main').innerText)), w + ': an em dash'); };
    const put = s => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, s);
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
    await open({ views: [appr({}, { fee: { aboveType: 'whole', pct: '2', min: '4,000' } })] }); expect(await boxes() === J(['whole', '', '', '2', '', '4,000']), 'the appraisal\'s percentage: ' + await boxes()); expect(/^Filled in from the appraisal\./.test(await says()), 'and says where from: ' + await says());
    await open({ views: [appr({}, { fee: { aboveType: 'none', min: '5,000', by: '3' } })] }); await k.wait(900); expect(await boxes() === J(['none', '21,450', '', '', '', '5,000']) && fee((await rec()).config) === await boxes() && !('by' in (await rec()).config), 'a fixed amount, worked out from the range: ' + await boxes());
    // his usual figures changed since: what is set for this home stays, sent or not
    for (const st of ['draft', 'sent']) { await open({ usual: { aboveType: 'whole', pct: '4', min: '6,000' }, views: [appr({ status: st }, { fee: { aboveType: 'none', min: '5,000', by: '3' } })] }); expect(await boxes() === J(['none', '21,450', '', '', '', '5,000']), st + ', his usual one changed: this home\'s stays: ' + await boxes()); }
    await open({ views: [appr({}, { fee: { aboveType: 'split', pct: '1', pct2: '10', min: '5,000', by: '80' } })] }); await k.wait(900); expect(await boxes() === J(['split', '', '552,000', '1', '10', '5,000']) && fee((await rec()).config) === await boxes(), 'the kicker, its price from the range: ' + await boxes());
    // the newest appraisal decides, even when it has no fee of its own
    await open({ views: [appr({ updated_at: at(-600) }, { fee: { aboveType: 'whole', pct: '2', min: '4,000' } }), appr({ id: AP2, updated_at: at(-5) }, {})] }); expect(await boxes() === J(['whole', '', '', '3', '', '5,000']), 'the newest appraisal, with no fee set: his usual one: ' + await boxes());
    // never one he has removed or put away, or one made for the owners before: the next newest, or his usual one
    const TWOPC = appr({ updated_at: at(-600) }, { fee: { aboveType: 'whole', pct: '2', min: '4,000' } }), ONEPC = o => appr(Object.assign({ id: AP2, updated_at: at(-5) }, o), { fee: { aboveType: 'whole', pct: '1', min: '1,000' } });
    for (const st of ['removed', 'archived']) { await open({ views: [TWOPC, ONEPC()], more: { record_shelf: [{ kind: 'appraisal', record_id: AP2, state: st, at: at(-4) }] } }); await k.wait(700); expect(await boxes() === J(['whole', '', '', '2', '', '4,000']) && fee((await rec()).config) === await boxes(), st + ': the one before it: ' + await boxes()); }
    await open({ views: [ONEPC({ created_at: at(-9000) })], more: { properties: K.seed().properties.map(x => Object.assign(x, { cycle_at: at(-4000) })) } }); await k.wait(700); expect(await boxes() === J(['whole', '', '', '3', '', '5,000']), 'the owners before: his usual one: ' + await boxes());
    for (const t of ['record_shelf', 'properties']) { await open({ views: [ONEPC()] }, 2600); await k.set({ tLost: t }); await put(`d.agreements[0].config = ${J(agr({}).config)};`); await k.go(edit2, 2600); expect(!(await rec()).config.pct, t + ' not read: nothing goes in'); await k.set({ tLost: null }); }
    // the owners are choosing from two: nothing goes in, nor when that can't be read
    const OFF = { more: { signup_offers: [{ agreement_id: AG, offers: [{ aboveType: 'whole', pct: '3', min: '5,000' }, { aboveType: 'none', flat: '20,000', min: '5,000' }], picks: {} }] } };
    await open(OFF); expect(await p.locator('#tFeeOffered').count() === 1 && !(await rec()).config.pct, 'being chosen from: left alone');
    await open(OFF, 2600, { tLost: 'signup_offers' }); await k.wait(700); expect(!(await rec()).config.pct && !(await rec()).config.min && /^The fee didn't load\./.test(await says()), 'whether they are choosing isn\'t known: nothing goes in: ' + await says() + fee((await rec()).config));
    // two fees, or one not finished: neither goes in, and the way to settle it is there
    const TWO = { offers: [{ aboveType: 'whole', pct: '3', min: '5,000' }, { aboveType: 'split', pct: '1', thr: '552,000', pct2: '10', min: '5,000' }] };
    for (const [st, to] of [['draft', `appraisals/${AP}/step/1`], ['sent', `appraisals/${AP}`]]) { await open({ views: [appr({ status: st }, { fee: TWO })] }); await k.wait(700); expect(await boxes() === J(['whole', '', '', '', '', '']) && /^Nothing filled in yet\. Open "Your fee for them", or type one here\.$/.test(await says()), st + ', two fees: ' + await boxes() + await says()); expect((await p.getAttribute('#tFeeFrom a', 'href')).endsWith(to), 'the link: ' + await p.getAttribute('#tFeeFrom a', 'href')); expect(!(await rec()).config.pct && !(await rec()).config.min, 'nothing on the agreement'); await fine('two fees'); }
    await p.click('#tFeeFrom a'); await k.wait(2000); expect(await k.where() === `appraisals/${AP}`, 'and it goes there: ' + await k.where());
    await open({ views: [appr({ fields: {} }, { fee: { aboveType: 'split', pct: '1', pct2: '10', by: '80' } })] }); expect(await boxes() === J(['whole', '', '', '', '', '']) && /^Nothing filled in yet\./.test(await says()), 'unfinished: ' + await says());
    await open({ usual: {} }); expect(await boxes() === J(['whole', '', '', '', '', '']) && /^Set your usual fee once, and it fills in here\.$/.test(await says()), 'none kept yet: ' + await says());

    // an older blank one (a set fee up to 250,000 and nothing else) is blank too
    await open({ ag: agr({ thr: '250000', aboveType: 'pct' }) }); await k.wait(900); expect(fee((await rec()).config) === J(['whole', '', '', '3', '', '5,000']), 'an older blank one: ' + fee((await rec()).config));
    // never over anything of his: a figure, another shape, or one that is sent, signed or part signed
    for (const [w, c] of [['the older shape with its set fee', { aboveType: 'pct', thr: '250000', flat: '9,000' }], ['a percentage alone', { aboveType: 'whole', pct: '2' }], ['a minimum alone', { aboveType: 'whole', min: '7,000' }], ['another price', { aboveType: 'pct', thr: '300000' }], ['a kicker begun', { aboveType: 'split', thr: '600,000' }]]) {
      await open({ ag: agr(c) }, 2000); await k.wait(500); expect(!(await says()), w + ': nothing said'); const r = (await rec()).config; expect(FEES.filter(f => f !== 'aboveType').every(f => (r[f] || '') === (c[f] || '')), w + ': left alone: ' + fee(r)); }
    for (const o of [{ status: 'sent', sent_at: at(-20) }, { status: 'signed', sent_at: at(-20), signed_at: at(-10) }]) { await open({ ag: agr({ thr: '250000', aboveType: 'pct' }, o) }, 2000); await k.wait(500); expect(fee((await rec()).config) === J(['pct', '', '250000', '', '', '']) && !(await says()), o.status + ': never touched: ' + fee((await rec()).config)); }

    // he types before the answer comes: his stays, whole
    await open({}, 900, { tHold: '2500' }); await p.fill('#t_pct', '2'); await k.wait(3200); expect(await boxes() === J(['whole', '', '', '2', '', '']) && !(await says()), 'he got there first: ' + await boxes());
    // a box he is in keeps its place when the fee goes in round it
    await open({}, 900, { tHold: '2500' }); await p.click('#t_min'); await k.wait(3200); expect(await p.evaluate(() => document.activeElement.id) === 't_min' && await p.inputValue('#t_min') === '5,000', 'he stays in the box: ' + await p.evaluate(() => document.activeElement.id));
    // another shape chosen before the answer comes
    await open({}, 900, { tHold: '2500' }); await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'none'); await k.wait(3200); expect(await p.inputValue('#t_aboveType') === 'none' && await p.inputValue('#t_flat') === '', 'another shape chosen first: ' + await boxes());
    // gone to another page before the answer: nothing lands there, and it is filled in when he is back
    await open({}, 900, { tHold: '2500' }); await p.click('[data-tp="0"]'); await k.wait(3200); expect(!(await rec()).config.pct, 'nothing written from a page he has left'); await k.set({ tHold: null }); await p.click('[data-tp="1"]'); await k.wait(1800); expect(await p.inputValue('#t_pct') === '3', 'back on it: filled in');
    // no answer: said, nothing guessed, and there the next time
    await open({}, 2200, { tLost: 'signup_settings' }); expect(await boxes() === J(['whole', '', '', '', '', '']) && /^The fee didn't load\./.test(await says()) && !(await rec()).config.pct, 'no signal: ' + await says()); await k.set({ tLost: null }); await k.go(edit2, 2400); expect(await p.inputValue('#t_pct') === '3', 'and filled in the next time');

    // a brand new agreement, from the property: a percentage of the whole price, filled in once it is a draft
    await open({ at: `properties/${ID.P14}/agreement/new`, more: { agreements: [], agreement_people: [] } }); await p.fill('#t_ask', '700000'); await p.locator('#tPeople [data-pk="legal_name"]').first().fill('Jo Sample'); await p.click('[data-tp="1"]'); await k.wait(3500); { const a = (await k.db()).agreements[0]; expect(a && fee(a.config) === J(['whole', '', '', '3', '', '5,000']), 'a new one: ' + J(a && a.config)); }
    await p.click('#tFeeHow summary'); await p.selectOption('#t_aboveType', 'pct'); expect(await p.locator('#t_flat').count() === 1, 'and the older shape is still there to choose');

    // ── the appraisal's set-up: the fee comes first, before there is a range ──
    await open({ at: `appraisals/${AP}/step/1`, views: [appr({ fields: {} }, {})], more: { agreements: [], agreement_people: [] } }, 3200);
    const heads = () => p.evaluate(() => [...document.querySelectorAll('#stPage h2')].filter(h => h.offsetParent).map(h => h.textContent.trim())); { const h = await heads(); expect(h[0] === 'Your fee for them' && h.filter(x => x === 'Your fee for them').length === 1 && h.includes('The home'), 'first, and once: ' + h.join(' | ')); }
    expect(await p.inputValue('#apsF_whole_pct') === '3' && await p.inputValue('#apsF_min') === '5,000' && /your usual fee/.test(await k.text('#apsFeeNote')), 'his usual one shows: ' + await k.text('#apsFeeNote')); await fine('step 1'); await p.evaluate(() => scrollTo(0, 0)); await p.screenshot({ path: path.join(__dirname, 'out', `fee_start_step1_${scheme}.png`) });
    const view = async () => (await k.db()).appraisal_views[0]; await p.check('#apsFee [data-fee-on="split"]'); await p.uncheck('#apsFee [data-fee-on="whole"]'); await k.wait(2500); expect(/Filled in once your range is in, in step 4\./.test(await k.text('#apsFee')), 'a kicker before there is a range: ' + (await k.text('#apsFee')).slice(0, 300)); { const f = (await view()).setup.fee; expect(f && f.aboveType === 'split' && f.pct === '1' && !f.thr, 'kept: ' + J(f)); }
    await k.go(`appraisals/${AP}/step/4`, 3000); await p.fill('#apsLo0', '690000'); await p.fill('#apsHi0', '740000'); await p.click('#next'); await k.wait(3000); await k.go(`appraisals/${AP}/step/1`, 3000); expect(await p.inputValue('#apsF_split_thr') === '552,000', 'the range is in, so its price is: ' + await p.inputValue('#apsF_split_thr'));
    // another figure changed, and then the range: its price isn't kept as if he had typed it, so it follows
    await p.fill('#apsF_min', '6,000'); await k.wait(2500); { const f = (await view()).setup.fee; expect(f.min === '6,000' && !f.thr, 'what the range comes to isn\'t kept: ' + J(f)); }
    await k.go(`appraisals/${AP}/step/4`, 3000); await p.fill('#apsLo0', '900000'); await p.fill('#apsHi0', '950000'); await p.click('#next'); await k.wait(3000); await k.go(`appraisals/${AP}/step/1`, 3000); expect(await p.inputValue('#apsF_split_thr') === '720,000', 'the range moved, and its price with it: ' + await p.inputValue('#apsF_split_thr'));
    await p.fill('#apsF_split_thr', '600,000'); await k.wait(2500); expect((await view()).setup.fee.thr === '600,000' && /80% of your range's bottom would be \$720,000\./.test(await k.text('#apsFee')), 'his own price is kept, with the other beside it');
    // a figure he types is his, even when it is the one worked out; and a worked out one never follows his usual figures
    await p.fill('#apsF_split_thr', '720000'); await k.wait(2200); expect((await view()).setup.fee.thr === '720000' && !(await view()).setup.fee.by, 'typed the same: his');
    await p.check('#apsFee [data-fee-on="none"]'); await p.uncheck('#apsFee [data-fee-on="split"]'); await k.wait(2200); { const f = (await view()).setup.fee; expect(f.aboveType === 'none' && !f.flat && f.by === '3' && await p.inputValue('#apsF_none_flat') === '27,750', 'a fixed amount, kept as what it is worked out from: ' + J(f)); }
    await put(`d.signup_settings[0].usual.pct = '4';`); await k.go(`appraisals/${AP}/step/1`, 3000); expect(await p.inputValue('#apsF_none_flat') === '27,750' && /Filled in for you: 3% of \$925,000/.test(await k.text('#apsFee')), 'his usual percentage changed: this home\'s is the same: ' + await p.inputValue('#apsF_none_flat'));
    await p.fill('#apsF_min', '6,500'); await k.wait(2200); expect((await view()).setup.fee.by === '3', 'and still after another change'); await p.fill('#apsF_none_flat', '27,750'); await k.wait(2200); expect((await view()).setup.fee.flat === '27,750' && !(await view()).setup.fee.by, 'typed: his');
    await k.go(`appraisals/${AP}/step/7`, 3000); { const h = await heads(); expect(!h.includes('Your fee for them'), 'and not in step 7 as well: ' + h.join(' | ')); }
    await k.ctx.close();
  }));
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exitCode = 1;
})().catch(e => { errs.push('crashed'); console.log(JSON.stringify({ crashed: String(e.stack || e).slice(0, 900), errs }, null, 1)); process.exit(1); });
