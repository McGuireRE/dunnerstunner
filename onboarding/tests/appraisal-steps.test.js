// The appraisal's set-up as seven steps, then Check and send (steps-core.js, steps-ui.js), at 390 px in light and dark and at a laptop width,
// against the mock database. Made-up homes. The boxes themselves: appraisal-setup.test.js, appraisal-b.test.js and keep-appraisal.test.js.
const K = require('./diary-kit.js'), { ID } = K, S = require('../src/steps-core.js'), fs = require('fs');
const errs = [], OUT = __dirname + '/out/'; fs.mkdirSync(OUT, { recursive: true });
const is = (a, b, m) => { if (JSON.stringify(a) !== JSON.stringify(b)) errs.push(`rules: ${m}: ${JSON.stringify(a)}`); };
// the rules alone
{ const rec = { id: 'A', status: 'draft', setup: { v: 1, method: 'deadline' }, fields: {} };
  is(S.missing(rec).map(x => x.n), [1, 4, 5, 6], 'what a new one needs'); is([S.doneCount(rec), S.next(rec)], [0, 1], 'nothing done yet');
  const full = { id: 'A', setup: { v: 1, method: 'auction', preparedFor: 'Jo', campaign: { kind: 'standard' }, plan: 'premium' }, fields: { ranges: [{ key: 'A', option: 'Your home', low: 5, high: 6 }] } };
  is([S.missing(full).length, S.stateOf(full, 1), S.next(full)], [0, 'look', 1], 'filled in, but not looked at');
  full.setup.steps = S.tick(full, 3); full.setup.steps = S.tick(full, 1); is([full.setup.steps, S.doneCount(full), S.next(full)], [{ a: 'A', done: [1, 3] }, 2, 2], 'ticked');
  is(S.doneCount(Object.assign({}, full, { id: 'B' })), 0, 'a copy of it starts afresh'); full.setup.steps = { a: 'A', done: [1, 2, 3, 4, 5, 6, 7] }; is([S.next(full), S.upNext(full)], [8, 'Next: check and send.'], 'all done');
  full.fields = {}; is([S.stateOf(full, 4), S.next(full)], ['needs', 4], 'a range taken out again'); is([S.near(1, -1), S.near(7, 1), S.near(8, 1), S.near(2, 1, true)], [null, 8, null, 4], 'before and after');
  is(['note', 'ranges', 'lines', 'adBody', 'plan', 'closer', 'private_notes', 'clip', 'tabs'].map(S.stepOf), [2, 4, 2, 6, 6, 7, 8, 1, 0], 'where each box is'); }
(async () => {
  const b = await K.chromium.launch();
  await Promise.all(['light', 'dark'].map(async scheme => {
    const k = await K.kit(b, errs, { scheme }), p = k.p, expect = (c, m) => { if (!c) errs.push(scheme + ': ' + m); };
    const shot = async n => { await p.evaluate(() => scrollTo(0, 0)); await p.screenshot({ path: `${OUT}steps_${n}_${scheme}.png` }); };
    const fine = async w => { expect(!(await k.side()), 'sideways scroll: ' + w); expect(!/\u2014/.test(await p.evaluate(() => document.getElementById('main').innerText)), w + ': an em dash'); };
    const pick = (n, v) => p.click(n === 'apsPlan' ? `#apsPlan [data-pkg="${v}"]` : `label:has(input[name="${n}"][value="${v}"])`), next = async ms => { await p.click('#next'); await k.wait(ms || 2600); };
    const heads = () => p.evaluate(() => [...document.querySelectorAll('#stPage h2')].filter(h => h.offsetParent).map(h => h.textContent.trim())), at = k.where;
    const s = K.seed(); s.property_documents = []; await k.signIn(s); await k.go('', 800);
    // one started as seven steps, as those before 138 were, opens at step 1
    await k.go('appraisals/' + (await p.evaluate(async h => (await window.supabase.createClient('x', 'y').rpc('agent_appraisal_create', { p_property: h, p_address: '' })).data.appraisal_id, ID.P14)) + '/step/1', 3000); const id = ((await at()).match(/^appraisals\/([^/]+)\/step\/1$/) || [])[1]; expect(!!id, 'starts at step 1: ' + await at()); const av = async () => (await k.db()).appraisal_views.find(x => x.id === id);
    { const h = await heads(); expect(h[0] === 'Your fee for them' && h.includes('The home') && h.includes('Who it\'s for') && h.includes('Header photo or video') && !h.includes('Your range') && !h.includes('Header image or video') && !h.includes('What I heard from you'), 'step 1 shows only its own: ' + h.join(' | ')); }
    expect(await p.locator('#pNav').isHidden() && await p.locator('#next').isVisible(), 'its own bar at the foot'); await fine('step 1'); await shot('1');
    // it can't be ticked without who it's for; he can leave it
    await p.fill('#apsFor', ''); await next(); expect(/still needs who it's for/.test(await k.text('#stMsg')), 'needs a name: ' + await k.text('#stMsg')); expect(!((await av()).setup.steps), 'not ticked'); await p.click('#stLater'); await k.wait(2500); expect(/step\/2$/.test(await at()), 'left for later: ' + await at());
    await p.click('#back'); await k.wait(2500); await p.fill('#apsFor', 'Jo and Sam'); await next(); let r = await av(); expect(/step\/2$/.test(await at()) && r.setup.preparedFor === 'Jo and Sam' && String(r.setup.steps.done) === '1', 'ticked: ' + JSON.stringify([await at(), r.setup.preparedFor, r.setup.steps]));
    // step 2: what he heard (Sections' own) and his note (the set-up's) are both saved by the one button, and neither writes over the other
    { const h = await heads(); expect(String(h) === String(['Video introduction', 'What I heard from you', 'Your note to them']), 'step 2: ' + h.join(' | ')); } await fine('step 2');
    await p.click('#absHeardAdd'); await k.wait(300); await p.fill('#absL0', 'You want a quick move'); await p.click('label:has([data-abt="0"])'); await p.fill('#apsNote', 'A letter for you.'); await shot('2');
    await next(3200); r = await av(); expect(/step\/3$/.test(await at()) && r.setup.note === 'A letter for you.' && (r.setup.heard.lines[0] || {}).text === 'You want a quick move' && r.setup.heard.lines[0].ticked && String(r.setup.steps.done) === '1,2' && r.setup.preparedFor === 'Jo and Sam', 'both saved: ' + JSON.stringify([await at(), r.setup.note, r.setup.heard, r.setup.steps])); expect(!k.asked.length, 'never asked about unsaved work: ' + k.asked.join());
    // step 3: Comparables, in the step
    expect(await p.locator('#stPage #cmpPage').count() === 1 && /Browser tabs/.test(await k.text('#stTabs')), 'Comparables'); await fine('step 3'); await shot('3'); await next();
    // step 4: half a range is refused by name; then saved
    { const h = await heads(); expect(h.includes('What your comparables sold for') && h.includes('Your range') && h.includes('Before you sell') && h.includes('Your price wording') && !h.includes('Marketing plan'), 'step 4: ' + h.join(' | ')); }
    await p.fill('#apsLo0', '520000'); await next(); expect(/step\/4$/.test(await at()) && /low and a high/.test(await k.text('#stMsg')), 'half a range: ' + await k.text('#stMsg')); await p.fill('#apsHi0', '575000'); await fine('step 4'); await shot('4'); await next(); r = await av(); expect(/step\/5$/.test(await at()) && r.fields.ranges[0].high === 575000, 'the range: ' + JSON.stringify(r.fields));
    // step 5: the start date is with the weeks
    { const h = await heads(); expect(String(h) === String(['Way of selling', 'How long the campaign should be']), 'step 5: ' + h.join(' | ')); } expect(/Your campaign/.test(await k.text('#stCal')), 'the calendar'); await pick('apsCamp', 'standard'); await pick('apsMethod', 'auction'); await p.fill('#apsStart', '2027-02-01'); await fine('step 5'); await shot('5'); await next();
    r = await av(); expect(r.setup.method === 'auction' && r.setup.startDate === '2027-02-01' && r.setup.campaign.kind === 'standard', 'how it sells: ' + JSON.stringify([r.setup.method, r.setup.startDate, r.setup.campaign]));
    // step 6: words that can't go in the advertisement stop it there, and are kept
    { const h = await heads(); expect(String(h) === String(['Their home as a mockup listing', 'The ideal buyers', 'Google reviews', 'Example pictures', 'Marketing plan']), 'step 6: ' + h.join(' | ')); } await fine('step 6');
    await p.fill('#absAdTitle', 'To the sun'); await p.fill('#absAdBody', 'Call 021 000 0000'); await pick('apsPlan', 'premium'); await next(3000); expect(/step\/6$/.test(await at()) && (await k.text('#stMsg')).length > 10 && !/021 000/.test(JSON.stringify((await av()).setup)), 'refused: ' + await k.text('#stMsg'));
    // gone to Home part way: his words are kept, and Carry on brings him back to this step
    k.answer = true; await p.click('#actHome'); await k.wait(2000); expect(/Appraisal sections: 14 Example Street/.test(await k.text('#pKeep')), 'on Home: ' + await k.text('#pKeep')); await p.click('#pKeep li:has-text("Appraisal sections") .rowgo'); await k.wait(3500); expect(/step\/6$/.test(await at()) && /021 000/.test(await p.inputValue('#absAdBody')), 'back at step 6: ' + await at());
    // from another step he is told what is waiting, and where
    await k.go(`appraisals/${id}/check`, 2500); expect(/Typed, but not in it yet/.test(await k.text('#stCheck')) && /step 6/.test(await k.text('#stHeld')), 'Check and send says so: ' + await k.text('#stHeld')); await shot('check_held');
    await k.go(`appraisals/${id}/step/6`, 3000); await p.fill('#absAdBody', 'A bright home by the park.'); await shot('6'); await next(3200); r = await av(); expect(/step\/7$/.test(await at()) && r.setup.home.ad.body === 'A bright home by the park.' && r.setup.plan === 'premium' && r.sections.length > 5, 'saved, and the appraisal written: ' + JSON.stringify([await at(), r.setup.home, r.setup.plan, r.sections.length, await k.text('#stMsg')]));
    { const h = await heads(); expect(String(h) === String(['Key documents', 'The closing panel', 'Questions']), 'step 7: ' + h.join(' | ')); } await fine('step 7'); await shot('7');
    // the hub, the home's page and the list all lead here
    await k.go(`appraisals/${id}/steps`, 1500); expect(/6 of 7 done/.test(await k.text('#stHub')) && /Next: Details and sign-up/.test(await k.text('#stHub')), 'the hub: ' + (await k.text('#stHub')).slice(0, 200)); await fine('the hub'); await shot('hub');
    await k.go('properties/' + ID.P14, 2500); await p.click('#pf-apr > summary'); expect(/6 of 7 done/.test(await k.text('#apsTile .st-card')), 'the progress card: ' + await k.text('#apsTile')); await fine('the property'); await p.locator('#apsTile').scrollIntoViewIfNeeded(); await p.screenshot({ path: `${OUT}steps_card_${scheme}.png` }); await p.click('#apsTile .st-card .btn.primary'); await k.wait(2800); expect(/step\/7$/.test(await at()), 'Carry on: ' + await at());
    await next(); expect(/\/check$/.test(await at()), 'then Check and send: ' + await at()); expect(/Nothing it needs is missing/.test(await k.text('#stCheck')) && !/Not looked at yet|Typed, but/.test(await k.text('#stCheck')) && await k.text('#next') === 'On to send', 'ready: ' + await k.text('#stCheck')); await fine('Check and send'); await shot('check');
    await p.click('#stMore > summary'); await p.fill('#apsPrivate', 'Steep drive.'); await next(); expect(/\/send$/.test(await at()) && (await av()).private_notes === 'Steep drive.', 'on to send: ' + await at());
    await k.go('appraisals', 1500); await p.click(`[data-apvrow="${id}"] .lt-go`); await k.wait(1500); expect(/\/steps$/.test(await at()) && /7 of 7 done/.test(await k.text('#stHub')), 'from Appraisals: ' + await at());
    // no signal: nothing is lost, and it doesn't move on
    await k.go(`appraisals/${id}/step/2`, 3000); await k.set({ mockFailRpc: 'agent_appraisal_keep' }); await p.fill('#apsNote', 'Another letter.'); await next(); expect(/step\/2$/.test(await at()) && /Not saved/.test(await k.text('#stMsg')), 'refused: ' + await at()); await k.set({ mockFailRpc: null }); await next(3000); expect((await av()).setup.note === 'Another letter.' && /step\/3$/.test(await at()), 'then saved');
    // changed on the laptop while Sections' part is being saved here: both are kept
    await k.go(`appraisals/${id}/step/2`, 3000); r = await av(); await k.rpc('agent_appraisal_keep', { p_id: id, p_seen: r.updated_at, p_setup: Object.assign({}, r.setup, { methodText: 'From the laptop.' }) }); await p.fill('#absL0', 'You want a quiet move'); await next(3200); r = await av(); expect(r.setup.methodText === 'From the laptop.' && r.setup.heard.lines[0].text === 'You want a quiet move', 'both kept: ' + JSON.stringify([r.setup.methodText, r.setup.heard]));
    // sent: no steps, and the way to it
    await p.evaluate(id => { const d = JSON.parse(localStorage.getItem('mockdb')); d.appraisal_views.find(x => x.id === id).status = 'sent'; localStorage.setItem('mockdb', JSON.stringify(d)); }, id); await k.go(`appraisals/${id}/step/4`, 1500); expect(/has been sent/.test(await k.text('#stNone')) && await p.locator('#apsPage').count() === 0 && await p.locator('#actions').isHidden(), 'a sent one'); await k.go('properties/' + ID.P14, 2000); expect(await p.locator('.st-card').count() === 0, 'and no progress card');
    // a template has the steps that suit it
    const t = (await k.db()).appraisal_templates[0], tp = async () => (await k.db()).appraisal_templates.find(x => x.id === t.id); await k.go(`appraisals/templates/${t.id}/steps`, 1500); expect(await p.locator('#stList .st-row').count() === 7, 'a template\'s steps: ' + await k.text('#stList')); await fine('a template'); await k.go(`appraisals/templates/${t.id}/step/6`, 2500);
    const was = !!((t.setup.reviews || {}).on); await p.click('label:has(#absRevOn)'); await next(3000); expect(/step\/7$/.test(await at()) && !!((await tp()).setup.reviews || {}).on !== was, 'a template saves: ' + await at() + await k.text('#stMsg'));
    expect(k.asked.filter(x => !x).length <= 1 && k.asked.every(x => !x || /saved/i.test(x)), 'asked: ' + JSON.stringify(k.asked));   // ('' is the browser's own, leaving step 6 with the refused words)
    await k.ctx.close();
  }));
  // a laptop: the steps down the left, one step on the right
  { const k = await K.kit(b, errs, {}), p = k.p; await p.setViewportSize({ width: 1366, height: 820 }); await k.signIn(K.seed()); await k.go('', 800); const made = await k.rpc('agent_appraisal_create', { p_property: ID.P14, p_address: null, p_kind: 'standard' }), id = made.data.appraisal_id;
    await k.go(`appraisals/${id}/step/4`, 3000); if (!(await p.locator('.st-side').isVisible()) || await k.side()) errs.push('laptop: the steps down the side'); await p.screenshot({ path: OUT + 'steps_laptop.png' });
    await p.click('.st-side a:has-text("How it sells")'); await k.wait(2500); if (!/step\/5$/.test(await k.where())) errs.push('laptop: the side goes to a step: ' + await k.where()); await k.ctx.close(); }
  // words typed for one home and left unsaved never turn up on another home's same step
  { const k = await K.kit(b, errs, {}), p = k.p; await k.signIn(K.seed()); await k.go('', 800); const mk = async x => (await k.rpc('agent_appraisal_create', { p_property: x, p_address: null, p_kind: 'standard' })).data.appraisal_id, one = await mk(ID.P12), two = await mk(ID.P14);
    for (const n of [1, 2, 3, 4, 5, 6, 7]) { await k.go(`appraisals/${one}/step/${n}`, 2600);
      const typed = await p.evaluate(() => [...document.querySelectorAll('#main input, #main textarea')].filter(e => e.offsetParent && !e.readOnly && !e.disabled && /^(text|search|textarea)$/.test(e.type) && !/numeric|decimal/.test(e.inputMode)).map(e => { e.focus(); e.dispatchEvent(new InputEvent('beforeinput', { bubbles: true })); e.value = 'ONLY FOR ONE'; e.dispatchEvent(new Event('input', { bubbles: true })); }).length);
      const seen = () => p.evaluate(() => [...document.querySelectorAll('#main input, #main textarea')].some(e => /ONLY FOR ONE/.test(e.value)) || /ONLY FOR ONE/.test(document.getElementById('main').textContent));
      if (!typed && n !== 5) errs.push(`two homes, step ${n}: nothing to type in`); if (typed && !(await seen())) errs.push(`two homes, step ${n}: the check sees nothing`);
      await p.evaluate(([a, z]) => { history.pushState(null, '', location.pathname.replace(a, z)); dispatchEvent(new PopStateEvent('popstate')); }, [one, two]); await k.wait(2600); if (!(await k.where()).includes(two) || await seen()) errs.push(`two homes, step ${n}: the first one's words on the second`);
      await k.go(`appraisals/${two}/step/${n}`, 2600); if (await seen()) errs.push(`two homes, step ${n}: and after opening it again`); }
    if (/ONLY FOR ONE/.test(JSON.stringify((await k.db()).appraisal_views.find(x => x.id === two)))) errs.push('two homes: saved on the wrong one'); await k.ctx.close(); }
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); if (errs.length) process.exit(1);
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat(errs) }, null, 1)); process.exit(1); });
