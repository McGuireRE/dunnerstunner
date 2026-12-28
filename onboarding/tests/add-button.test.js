// The one Add button (onboarding/src/add-core.js; Tim, 28 December 2026: "replace with an add button. if needed, create a dropdown for multiple
// options off the add button"): on a person's page every card's red "Add ..." lines are one + at the top right; one choice opens at once, several
// drop a short menu that a tap outside, Escape or a scroll puts away, and that works from the keyboard. The forms behind it save as before.
// Made-up people only, at 390 px in light and dark, and at laptop width.
const { chromium } = require('playwright'); const K = require('./diary-kit.js'), plus = require('./add-kit.js');
(async () => {
  const b = await chromium.launch(), errs = [], ok = (c, m) => { if (!c) errs.push(m); };
  for (const scheme of ['light', 'dark']) for (const width of scheme === 'light' ? [390, 1280] : [390]) {
    const T = await K.kit(b, errs, { scheme }), p = T.p, S = `${scheme} ${width}: `, JO = K.ID.JO; await p.setViewportSize({ width, height: 844 });
    const vis = s => p.evaluate(s => { const e = document.querySelector(s); return !!e && e.getClientRects().length > 0; }, s), at = () => p.evaluate(() => document.activeElement && document.activeElement.id);
    const menu = () => p.$$eval('.add-menu [role="menuitem"]', L => L.map(x => x.textContent)), exp = s => p.$eval(s + ' [data-adder]', x => x.getAttribute('aria-expanded'));
    await T.signIn(); await T.go('people/' + JO, 1500);
    const cards = { '#pfProps': 1, '#pfContact': 3, '#pfNotes': 3, '#ppTags': 2, '#ppGoals': 1 };
    for (const [c, n] of Object.entries(cards)) {
      if (!(await p.$(c))) { ok(false, S + c + ' is there'); continue; }
      const r = await p.$eval(c, e => { const x = e.querySelectorAll('.add-head > [data-adder]'), q = x[0].getBoundingClientRect(), k = e.getBoundingClientRect(), h = e.querySelector('h2').getBoundingClientRect(); return { n: x.length, items: JSON.parse(x[0].dataset.adder).length, right: k.right - q.right, level: q.top - h.top, name: x[0].getAttribute('aria-label') }; });
      ok(r.n === 1 && r.items === n && r.right < 24 && Math.abs(r.level) < 12 && /^Add/.test(r.name), S + c + ': one + at the top right: ' + JSON.stringify(r)); }
    const red = await p.$$eval('#ppCard .btn.link, #ppCard summary', L => L.filter(e => e.getClientRects().length && /^\+? ?Add /.test(e.textContent.trim())).map(e => e.textContent.trim()));
    ok(!red.length, S + 'no Add line left in red: ' + red.join(' | ')); ok(!(await T.side()), S + 'no sideways scroll');

    // one thing to add: the + opens it, and the same + puts it away
    ok(!(await vis('#ppAddOwn')), S + 'the form is out of sight'); await p.click('#pfProps [data-adder]'); await T.wait(200);
    ok(await vis('#ppOAddr') && await at() === 'ppOAddr' && await exp('#pfProps') === 'true', S + 'the + opens the property form, in its first box: ' + await at());
    await p.click('#pfProps [data-adder]'); await T.wait(200); ok(!(await vis('#ppAddOwn')) && await exp('#pfProps') === 'false', S + 'and puts it away');
    await p.click('#pfProps [data-adder]'); await p.fill('#ppOAddr', '9 Sample Lane, Testville'); await p.click('#ppOSave'); await T.wait(1500);
    ok(/9 Sample Lane/.test(await T.text('#pfProps')), S + 'a property added through it is saved'); ok(!(await vis('#ppAddOwn')), S + 'and the form is away again');

    // several: the menu
    await p.click('#pfContact [data-adder]'); ok((await menu()).join('|') === 'A way to reach them|What they like to be called|How you met', S + 'Contact drops its three: ' + (await menu()).join('|'));
    const m = await p.$eval('.add-menu', e => { const r = e.getBoundingClientRect(); return { l: r.left, r: innerWidth - r.right, t: r.top, b: innerHeight - r.bottom, h: Math.min(...[...e.children].map(x => x.offsetHeight)) }; });
    ok(m.l >= 0 && m.r >= 0 && m.t >= 0 && m.b >= 0 && m.h >= 44, S + 'the menu is on the screen and easy to tap: ' + JSON.stringify(m));
    await p.keyboard.press('Escape'); ok(!(await vis('.add-menu')) && await p.evaluate(() => document.activeElement.matches('#pfContact [data-adder]')), S + 'Escape puts it away, back on the +');
    await p.click('#pfContact [data-adder]'); await p.click('#pfContact h2'); ok(!(await vis('.add-menu')) && await exp('#pfContact') === 'false', S + 'so does a tap outside');
    await p.click('#pfContact [data-adder]'); await p.click('#pfContact [data-adder]'); ok(!(await vis('.add-menu')), S + 'and the same + again');
    await p.focus('#pfContact [data-adder]'); await p.keyboard.press('Enter'); await p.keyboard.press('ArrowDown'); await p.keyboard.press('Enter'); await T.wait(300);
    ok(await at() === 'ppNPref', S + 'by keyboard: What they like to be called lands in its box: ' + await at());
    await p.click('#ppEd [data-edcancel]'); ok(!(await vis('#ppEd')) && await p.evaluate(() => document.activeElement.matches('#pfContact [data-adder]')), S + 'Cancel goes back to the +');
    await plus(p, '#ppAddM'); await p.selectOption('#ppMKind', 'mobile'); await p.fill('#ppMValue', '021 000 0009'); await p.click('#ppMSave'); await T.wait(1500); ok(/021 000 0009/.test(await T.text('#pfContact')), S + 'a mobile added through it is saved');

    // notes, tags, and the pill inside a fold
    await plus(p, '#ppEdit', 1); await T.wait(200); ok(await at() === 'ppMot', S + 'What they want if selling lands on Motivation: ' + await at());
    if (await p.$('#ppTags')) { ok(!(await vis('#ptAdd')), S + 'the tag chip is out of sight'); await plus(p, '#ptAdd'); await T.wait(300); ok(await vis('#ptQ') && await at() === 'ptQ' && await vis('#ptAdd'), S + 'A tag opens the tag box, with a way to finish');
      await p.click('#ptAdd'); ok(!(await vis('#ptQ')) && !(await vis('#ptAdd')), S + 'and it closes'); await plus(p, '#piAdd'); await T.wait(300); ok(await at() === 'piAddr', S + 'a home they were interested in'); }
    await p.$eval('#pf-around', d => { d.open = true; }); const pill = await p.$eval('#ppArGo', e => ({ t: e.innerText.trim(), a: e.getAttribute('aria-label'), h: e.offsetHeight })); ok(pill.t === 'Add' && pill.a === 'Add someone around them' && pill.h >= 44, S + 'People around them: ' + JSON.stringify(pill));
    ok(!(await T.side()), S + 'still no sideways scroll'); await T.ctx.close();
  }
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); console.log(errs.length ? 'FAIL add-button' : 'PASS add-button'); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.error(e); process.exit(1); });
