// The small icons in place of red words (onboarding/src/add-core.js, ADDER.pen and ADDER.icon; Tim, 28 December 2026: "many menus across Portal
// are cluttered with text"): a pen at the top right changes what a card says, a small bin takes a row away, arrows move one. A bin still asks
// "Tap again to remove", in words, before anything goes; every icon has a name for a screen reader and 44 px to tap; and a row that one tap would
// lose for good keeps the word Remove. Made-up people only, at 390 px in light and dark, and at laptop width.
const { chromium } = require('playwright'); const K = require('./diary-kit.js'), plus = require('./add-kit.js');
const errs = [];
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); }, J = JSON.stringify;
  await Promise.all([['light', 390], ['light', 1280], ['dark', 390]].map(async ([scheme, width]) => {
    const T = await K.kit(b, errs, { scheme }), p = T.p, S = `${scheme} ${width}: `, JO = K.ID.JO; await p.setViewportSize({ width, height: 844 });
    const vis = s => p.evaluate(s => { const e = document.querySelector(s); return !!e && e.getClientRects().length > 0; }, s), at = () => p.evaluate(() => document.activeElement && document.activeElement.id);
    // every icon on the page: big enough, named, its word out of sight, its picture there, and nothing over it
    const icons = async (where, least) => { const L = await p.$$eval('.ic, .add-pen', L => L.filter(e => e.getClientRects().length).map(e => { const r = e.getBoundingClientRect(), pen = e.matches('.add-pen'), a = getComputedStyle(e, pen ? '::after' : '::before');
      return { name: e.getAttribute('aria-label') || e.textContent.trim(), tip: e.title, w: Math.round(r.width) + (pen ? 14 : 0), h: Math.round(r.height) + (pen ? 14 : 0), pic: pen ? !!e.querySelector('svg') : /svg/.test(a.maskImage || a.webkitMaskImage), hid: pen || parseFloat(getComputedStyle(e).textIndent) > 44, off: r.right > innerWidth }; }));
      ok(L.length >= least, S + where + ': icons there: ' + L.length); const bad = L.filter(x => !x.name || !x.tip || x.w < 44 || x.h < 44 || !x.pic || !x.hid || x.off); ok(!bad.length, S + where + ': each icon is named and easy to tap: ' + J(bad)); ok(!(await T.side()), S + where + ': no sideways scroll'); };
    const s = K.seed(); await T.signIn(s);

    // a bin on a person: it asks, in words, and one tap takes nothing away
    await T.go('people/' + JO, 1200); const r = await T.rpc('agent_person_around', { p_contact: JO, p: { as: 'neighbour', contact_id: K.ID.ARI } }); ok(!r.err, S + 'someone around them: ' + r.err);
    await T.go('people/' + JO, 1400); await p.$eval('#pf-around', d => { d.open = true; }); await icons('person', 1);
    const bin = '#ppAround [data-arrm]', links = async () => (await p.$$(bin)).length; ok(await links() === 1, S + 'one bin'); await p.click(bin); await T.wait(300);
    const asks = await p.$eval(bin, e => ({ t: e.innerText.trim(), indent: getComputedStyle(e).textIndent, w: e.offsetWidth, h: e.offsetHeight, icon: getComputedStyle(e, '::before').content })); ok(asks.t === 'Tap again to remove' && asks.indent === '0px' && asks.w > 100 && asks.h >= 44 && asks.icon === 'none', S + 'the bin asks in words: ' + J(asks));
    ok(await links() === 1 && !(await T.side()), S + 'nothing has gone yet'); await p.click(bin); await T.wait(1400); ok(await links() === 0, S + 'the second tap takes it away');

    // the next step: a + while there is none, a pen once there is
    await T.go('leads/' + K.ID.LEAD, 1400); const step = '.ld-next [data-adder]', say = () => p.$eval(step, e => e.getAttribute('aria-label'));
    ok(await say() === 'Add the next step' && !(await vis('#ldStepFold')), S + 'no step yet: a +'); await p.click(step); await T.wait(200); ok(await at() === 'ldStepT', S + 'in its box: ' + await at());
    await p.fill('#ldStepT', 'Ring about the open home'); await p.click('#ldStepSave'); await T.wait(1400); ok(await say() === 'Change the next step' && !(await vis('#ldStepFold')), S + 'then a pen: ' + await say());
    await icons('lead', 2); await p.click(step); await T.wait(200); ok(await p.inputValue('#ldStepT') === 'Ring about the open home', S + 'the pen opens what is there'); await p.click(step); await T.wait(200); ok(!(await vis('#ldStepFold')) && await p.$eval(step, e => getComputedStyle(e).transform) === 'none', S + 'and puts it away');
    ok(await p.$eval('#ldSeen .add-head', e => e.querySelectorAll('.add-pen').length === 1), S + 'the sighting has its pen'); await plus(p, '#ldSeenFold'); ok(await vis('#ldEPlace'), S + 'which opens it');
    const red = await p.$$eval('#ldPage .btn.link:not(.ic), #ldPage summary', L => L.filter(e => e.getClientRects().length && /^(Edit|Change|Set|Remove|Up|Down)\b/.test(e.textContent.trim())).map(e => e.textContent.trim())); ok(red.every(x => x === 'Edit the sighting'), S + 'no red Edit or Change left shut: ' + red.join(' | '));

    // chips: the pen sits after + Add
    await T.go('leads/met/one', 1200); await icons('someone you met', 3); await p.click('[data-chipset="met_how"] [data-chipedit]'); await T.wait(400); ok(await vis('#chipSheet'), S + 'the pen opens the chips panel');

    // arrows and bins on a list being set up; a row one tap would lose keeps its word
    await T.go('appraisals/templates', 1500); const id = ((await T.db()).appraisal_templates || [])[0].id; await T.go('appraisals/templates/' + id, 1800); await icons('template set-up', 10);
    const ord = () => p.$$eval('#apsOrder [data-ord]', L => L.map(x => x.dataset.ord)), o0 = await ord(); await p.click('#apsOrder [data-aps-ord-down="0"]'); await T.wait(300); const o1 = await ord(); ok(o1[0] === o0[1] && o1[1] === o0[0], S + 'the down arrow moves a section down');
    const n = (await p.$$('[data-aps-pri-rm]')).length; if (n) { T.answer = false; await p.click('[data-aps-pri-rm="0"]'); await T.wait(200); ok((await p.$$('[data-aps-pri-rm]')).length === n && /Remove/.test(T.asked.join()), S + 'the bin on a question still asks first'); T.answer = true; }
    const word = await p.$$eval('[data-aps-doc-rm], [data-aps-rm], [data-aps-prep-rm]', L => L.filter(e => e.matches('.ic')).length); ok(!word, S + 'what one tap would lose keeps its word: ' + word);
    await T.ctx.close();
  }));
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); console.log(errs.length ? 'FAIL icon-buttons' : 'PASS icon-buttons'); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.error(e); console.log(JSON.stringify({ errs })); process.exit(1); });
