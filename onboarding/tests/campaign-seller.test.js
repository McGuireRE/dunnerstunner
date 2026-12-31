// The seller's own view of Your campaign (098, CAMPAIGN-PAGE-PLAN.md section 4), against the mock database, invented data only.
// A. Not shared: their link says so and nothing leaks, not even from the function itself. B. Shared: the Programme and the Calendar, from the link,
//    from their own list and from the appraisal's closing button. C. Never a price, a note, a hidden step or stage, a buyer, a reading, someone
//    else's comment, or a fee, in the page or in what the function sends. D. A comment on any line reaches Tim. E. Print. F. Stop sharing.
//    G. Somebody else, and somebody not signed in. 390 light and dark, and wide. Screenshots: tests/out/campaign_seller_*.
const K = require('./campaign-seed.js'); const { AV, P1, TIM, OWNER, CO, PB, OB, day, wait, db, edit, signIn, side, shot, has, text } = K; const out = {};
let X;
(async () => {
  X = await K.open(); const { expect, errs } = X, A = await X.mk(390), p = A.p, LINK = OB + '?campaign=' + P1;
  const rpc = (p, n, a) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, error: r.error && r.error.message }; }, [n, a]);
  await signIn(p, TIM, K.SEED({ ask: false })); await K.ready(p); await K.send(p);
  // Tim sets it up through his own functions: templates, dates, package, buyers; then his private things
  await p.goto(PB + 'properties/' + P1 + '/campaign'); await wait(p, 1800); for (const [k, v] of [['prep', 'declutter_style'], ['market', 'deadline_4wk'], ['photos', 'twilight'], ['settle', 'settlement_4wk']]) { await p.selectOption('#cpP-' + k, v); await wait(p, 600); }
  await p.fill('#cpDate', day(200)); await p.locator('#cpDate').dispatchEvent('change'); await wait(p, 200); await p.click('#cpUse'); await wait(p, 900);
  await p.goto(PB + 'properties/' + P1 + '/campaign/package'); await wait(p, 1800); await p.click('#cpPkg [data-pkg="premium"]'); await wait(p, 400); await p.fill('#cbOverride', '7123'); await p.locator('#cbOverride').blur(); await wait(p, 600);
  await edit(p, `const t = d.property_timelines.find(x => x.property_id === '${P1}'), S = d.timeline_steps.filter(x => x.timeline_id === t.id), hid = S.find(x => x.title === 'Second open home'); hid.hidden = true; hid.title = 'CMHIDDEN step';
    d.timeline_stages.filter(s => s.timeline_id === t.id && s.stage === 7).forEach(s => { s.hidden = true; }); d.timeline_stages.filter(s => s.timeline_id === t.id).forEach(s => { s.note = 'CMPRIVATE note'; });
    d.timeline_comments = [{ id: '77777777-aaaa-4aaa-8aaa-0000000000d2', timeline_id: t.id, stage: 5, from_email: '${CO}', name: 'Sam', words: 'CMSAMS words to Tim', message_id: null, at: new Date().toISOString(), seen_at: null, seen_by: null }];
    d.buyer_plans = [{ property_id: '${P1}', words: 'CMWORDS', shots: ['CM the deck at dusk'], objections: ['CMOBJECTION'], version: 1, updated_at: new Date().toISOString() }]; d.buyer_profiles = [{ id: '66666666-aaaa-4aaa-8aaa-0000000000d1', property_id: '${P1}', name: 'CMBUYER name', position: 1 }];`);
  const NEVER = /CMHIDDEN|CMPRIVATE|CMSAMS|CMWORDS|CMOBJECTION|CMBUYER|7123|\$|[Cc]ommission|Fees and agreement|Only you see|Tim's read|private/;

  // ── A. not shared yet ──
  const O = await X.mk(390), o = O.p; await signIn(o, OWNER, await db(p)); await o.goto(LINK); await wait(o, 1800);
  expect(await has(o, '#cvMissing') && /There's no campaign here for cm-owner@example\.com/.test(await text(o, '#cvMissing')) && (await rpc(o, 'vendor_campaign_read', { p_property: P1 })).error === 'Not found', 'until he shares it, there is nothing there');
  expect((await rpc(o, 'agent_campaign_show', { p_property: P1 })).error === 'Agent only' && (await rpc(o, 'agent_campaign_share', { p_timeline: 'x', p_on: true })).error === 'Agent only', 'and his functions are his');
  await o.goto(OB); await wait(o, 1800); expect(!(await has(o, '[data-opencp]')) && await has(o, '.apv-cp-btn'), 'their own page opens the appraisal, as it always has');
  await o.evaluate(() => document.querySelector('.apv-next button').click()); await o.click('.apv-cp-btn:not([data-apv-page])'); await wait(o, 1500); expect(!(await has(o, '#cvPage')) && /Thank you/i.test(await text(o, '#main') + await text(o, 'body')), 'the closing button finishes and says thank you while there is no campaign to open');

  // ── B. shared ──
  await p.goto(PB + 'properties/' + P1 + '/campaign/programme'); await wait(p, 1800); await p.evaluate(s => localStorage.setItem('mockdb', s), JSON.stringify(await db(o))); await p.reload(); await wait(p, 1800); await p.click('#cpShareGo'); await wait(p, 900);
  await o.evaluate(s => localStorage.setItem('mockdb', s), JSON.stringify(await db(p))); await o.goto(LINK); await wait(o, 1800); out.page = await text(o, '#cvPage');
  expect(/Sale method: Deadline(?! for)/.test(out.page) && (out.page.match(/Deadline (closes|for offers)/g) || []).length === 1 && /Week 1 from/.test(out.page) && /Goes live online/.test(out.page) && /Shot list, from your buyers ?CM the deck at dusk/.test(out.page) && /Premium package/.test(out.page) && await has(o, '#cvCal .tl-vg'), 'the Programme and the Calendar: ' + out.page.slice(0, 200));
  await shot(o, '#cvPage', 'seller_390_light'); expect(!(await side(o)), '390: no sideways scroll');

  // ── C. never ──
  out.raw = await rpc(o, 'vendor_campaign_read', { p_property: P1 }); const raw = JSON.stringify(out.raw.data); const html = await o.evaluate(() => document.querySelector('#main').innerHTML);
  expect(!NEVER.test(html), 'nothing of his in the page: ' + (NEVER.exec(html) || [''])[0]); expect(!NEVER.test(raw) && !/price|override|quoted|note|from_email|campaign_shared_by/.test(raw), 'nor in what the function sends: ' + (NEVER.exec(raw) || /.{40}(price|override|quoted|note|from_email|campaign_shared_by)/.exec(raw) || [''])[0]); out.raw = 'checked';
  expect(!(out.page.includes('Conditions')), 'a stage he has hidden is not in the Calendar');

  // ── from their own list, and from the appraisal ──
  await o.goto(OB); await wait(o, 1800); out.home = await text(o, '#main'); expect(await has(o, '[data-opencp]') && await has(o, '[data-openap]'), 'their page lists the campaign with the appraisal: ' + out.home); await o.click('[data-opencp]'); await wait(o, 1200); expect(await has(o, '#cvPage'), 'and it opens');
  await o.goto(OB); await wait(o, 1800); await o.click('[data-openap]'); await wait(o, 1800); await o.evaluate(() => document.querySelector('.apv-next button').click()); expect(await text(o, '.apv-cp .apv-cp-btn') === 'I\'m ready to go through the agreement' && !(await has(o, '[data-plan-open]')), 'the closing card ends on its one button: ' + await text(o, '.apv-cp'));
  const L20 = await db(o); await edit(o, 'd.appraisal_snapshots[0].content.look = 19;'); await o.goto(OB + '?appraisal=' + AV); await wait(o, 2500); await o.evaluate(() => document.querySelector('.apv-next button').click()); expect(await text(o, '.apv-cp .apv-cp-btn') === 'Request a fee discussion', 'one sent before keeps its button'); await o.click('.apv-doc [data-plan-open]'); await wait(o, 1800); expect(await has(o, '#cvPage'), 'and its way into the campaign'); await o.evaluate(s => localStorage.setItem('mockdb', s), JSON.stringify(L20));

  // ── D. comments ──
  await o.goto(LINK); await wait(o, 1800); await o.click('#cvPage [data-cpsay][data-title="First open home"]'); const id = await o.evaluate(() => document.querySelector('.cp-form textarea').id);
  await o.click('#' + id + '-go'); await wait(o, 200); expect(/Write your comment first/.test(await text(o, '#cvPage')), 'an empty one is not sent'); await o.fill('#' + id, 'CM could it be a Sunday?'); await shot(o, '.cp-wk:has(.cp-form)', 'seller_comment_390_light');
  await o.evaluate(() => localStorage.setItem('mockOffline', '1')); await o.click('#' + id + '-go'); await wait(o, 500); expect(/Not sent\. Check you have signal/.test(await text(o, '#cvPage')) && await o.evaluate(i => document.getElementById(i).value, id) === 'CM could it be a Sunday?', 'no signal: it says so and keeps the words'); await o.evaluate(() => localStorage.removeItem('mockOffline'));
  await o.click('#' + id + '-go'); await wait(o, 900); expect(/Sent\. Tim will see it/.test(await text(o, '#cvPage')), 'sent'); let d = await db(o), c = d.timeline_comments.find(x => x.from_email === OWNER);
  expect(c && c.stage === 5 && c.words === 'About "First open home": CM could it be a Sunday?' && d.contact_messages.length === 1, 'it is on the timeline he reads, at the right stage, with the notice Tim already gets: ' + JSON.stringify(c));
  await o.click('#cvPage [data-cpsay="pk"]'); const pk = await o.evaluate(() => [...document.querySelectorAll('.cp-form textarea')].pop().id); await o.fill('#' + pk, 'CM can we add a video?'); await o.click('#' + pk + '-go'); await wait(o, 900); d = await db(o); expect(d.timeline_comments.some(x => x.stage === null && /^About "Your marketing package": CM can we add a video/.test(x.words)), 'on the package too');

  // ── E. print ──
  await o.emulateMedia({ media: 'print' }); out.print = await o.evaluate(() => { const vis = s => [...document.querySelectorAll(s)].some(e => e.getClientRects().length); return { head: vis('.phead img'), buttons: [...document.querySelectorAll('#cvPage button:not([data-tlg]), .cp-form')].filter(e => e.getClientRects().length).map(e => e.outerHTML.slice(0, 200))[0] || '', weeks: vis('.cp-wk'), top: vis('header.top') }; }); await o.emulateMedia({ media: null }); expect(out.print.head && out.print.weeks && !out.print.buttons && !out.print.top, 'print: letterhead and programme, no buttons: ' + JSON.stringify(out.print));

  // dark, wide
  const Dk = await X.mk(390, 'dark'); await signIn(Dk.p, CO, d); await Dk.p.goto(LINK); await wait(Dk.p, 1800); expect(await has(Dk.p, '#cvPage') && !/CMSAMS/.test(await Dk.p.evaluate(() => document.querySelector('#main').innerHTML)) && !(await side(Dk.p)), 'the other owner opens it too'); await shot(Dk.p, '#cvPage', 'seller_390_dark');
  const W = await X.mk(1280); await signIn(W.p, OWNER, d); await W.p.goto(LINK); await wait(W.p, 1800); expect(!(await side(W.p)), 'wide: no sideways scroll'); await shot(W.p, '#cvPage', 'seller_1280_light');

  // ── G. somebody else, and not signed in ──
  const S = await X.mk(390); await signIn(S.p, 'cm-stranger@example.com', d); await S.p.goto(LINK); await wait(S.p, 1800); expect(await has(S.p, '#cvMissing') && !/Campaign Road/.test(await text(S.p, 'body')), 'a stranger learns nothing, not even the address'); expect((await rpc(S.p, 'vendor_timeline_comment', { p_property: P1, p_stage: 5, p_words: 'x' })).error === 'Not found', 'and cannot comment');
  await S.p.evaluate(() => localStorage.removeItem('mocksession')); await S.p.goto(LINK); await wait(S.p, 1500); expect(await has(S.p, '#loginEmail') && /campaign/i.test(await text(S.p, '#main')) && !/Campaign Road/.test(await text(S.p, 'body')), 'not signed in: sign in to see it: ' + await text(S.p, '#main'));
  await S.p.evaluate(e => localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'vendor-9', email: e } })), OWNER); await S.p.goto(OB); await wait(S.p, 1800); expect(await has(S.p, '#cvPage'), 'and once signed in it opens by itself');
  await S.p.goto(OB); await wait(S.p, 1800); expect(!(await has(S.p, '#cvPage')), 'once only');

  // ── F. stop sharing ──
  await p.evaluate(s => localStorage.setItem('mockdb', s), JSON.stringify(d)); await p.goto(PB + 'properties/' + P1 + '/campaign/programme'); await wait(p, 1800); expect(/CM could it be a Sunday/.test(await text(p, '#cpSaid')) && /CMSAMS/.test(await text(p, '#cpSaid')), 'Tim sees what each of them said'); await p.click('#cpShareGo'); await wait(p, 900);
  await o.evaluate(s => localStorage.setItem('mockdb', s), JSON.stringify(await db(p))); await o.goto(LINK); await wait(o, 1800); expect(await has(o, '#cvMissing'), 'stop sharing: the link shows nothing again');
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat((X || {}).errs || []), out }, null, 1)); process.exit(1); });
