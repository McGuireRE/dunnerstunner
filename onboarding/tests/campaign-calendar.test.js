// The calendar link on the pages (098, CAMPAIGN-PAGE-PLAN.md section 5), against the mock database, invented data only.
// A. Tim's Programme: nothing until he shares, then one "Add to my calendar" with Google, Apple, Outlook and Copy the link. B. The sellers' page: the same
//    link, no way to replace it, and the edge function's own handler turns it into exactly their dates. C. Make a new link: asked first, the old one stops.
//    D. Nobody else gets the key: not beside him, not on paper, not in the history, a comment or an email. E. Stop sharing, and share again.
// 390 light and dark, and wide. Screenshots: tests/out/campaign_cal_*.
const path = require('path'), K = require('./campaign-seed.js'); const { P1, TIM, OWNER, CO, PB, OB, day, wait, db, put, side, shot, has, text } = K; const out = {};
let X;
(async () => {
  const H = await import(path.join(__dirname, '..', '..', 'fn', 'campaign_calendar_handler.ts'));
  X = await K.open(); const { expect, errs } = X, A = await X.mk(390), p = A.p, PROG = PB + 'properties/' + P1 + '/campaign/programme', LINK = OB + '?campaign=' + P1;
  const rpc = (p, n, a) => p.evaluate(async ([n, a]) => { const r = await window.supabase.createClient('x', 'y').rpc(n, a); return { data: r.data, error: r.error && r.error.message }; }, [n, a]);
  const go = async (p, u) => { await p.goto(u); await wait(p, 1800); }, key = async p => ((await db(p)).campaign_calendars || []).map(k => k.key);
  const links = p => p.evaluate(() => ({ url: document.querySelector('#calUrl').value, hidden: document.querySelector('#calUrl').hidden, a: Object.fromEntries([...document.querySelectorAll('#calBox [data-cal]')].map(a => [a.dataset.cal, { href: a.getAttribute('href'), rel: a.rel, target: a.target, h: a.getBoundingClientRect().height }])) }));
  // the function's own handler, over the same data: the key looked up as campaign_calendar_read does, the view as vendor_timeline_read gives it
  const fetchCal = async (owner, url, d) => { const h = H.makeHandler({ now: Date.now, read: async k => { const c = (d.campaign_calendars || []).find(x => x.key === k), t = c && d.property_timelines.find(x => x.id === c.timeline_id && !x.closed_at && x.campaign_shared_at); return t ? (await rpc(owner, 'vendor_timeline_read', { p_property: t.property_id })).data : null; } });
    const r = await h(new Request(url)); return { status: r.status, text: (await r.text()).replace(/\r\n /g, '') }; };

  await put(p, TIM, K.SEED()); await go(p, PROG); const tid = (await db(p)).property_timelines.find(t => t.property_id === P1).id;
  for (const [k, v] of [['prep', 'light_tidy'], ['market', 'deadline_4wk'], ['settle', 'settlement_4wk']]) await rpc(p, 'agent_campaign_part', { p_timeline: tid, p_part: k, p_key: v });
  out.dates = (await rpc(p, 'agent_timeline_dates', { p_timeline: tid, p_stages: [{ stage: 4, starts_on: day(20), ends_on: day(30), shift: 0 }, { stage: 5, starts_on: day(30), ends_on: day(58), shift: 0 }], p_target: null })).error;
  await K.edit(p, `d.timeline_steps.find(x => x.title === 'Second open home').title = 'CMHIDDEN step'; d.timeline_steps.find(x => x.title === 'CMHIDDEN step').hidden = true;`);

  // ── A. Tim ──
  await go(p, PROG); expect(await has(p, '#cpShareGo') && !(await has(p, '#calAdd')) && !(await key(p)).length, 'no calendar link until he shares'); expect((await rpc(p, 'agent_campaign_calendar_new', { p_timeline: tid })).error === 'Share the campaign with them first', 'and none to be had');
  await p.click('#cpShareGo'); await wait(p, 900); const [k1] = await key(p); expect(/^[A-Za-z0-9_-]{43}$/.test(k1) && await p.evaluate(() => document.querySelector('#calBox').hidden && document.querySelector('#calGo').getAttribute('aria-expanded') === 'false') && await text(p, '#calGo') === 'Add to my calendar', 'shared: one button, closed until he taps it');
  expect(/If you stop, their calendar link stops for good/.test(await text(p, '#cpShare')), 'and he is told what stopping does'); await p.click('#calGo'); await wait(p, 200); let L = await links(p); out.how = await text(p, '#calHow');
  expect(out.how === 'Pick your calendar. You only do this once: when a date changes here, it changes in your calendar by itself. Google can take up to a day.', 'plain words: ' + out.how); expect(L.url === 'https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/campaign-calendar/' + k1 + '.ics', 'the address is formed as the other functions\' are: ' + L.url);
  expect(L.a.apple.href === L.url.replace('https:', 'webcal:') && new URL(L.a.google.href).searchParams.get('cid') === L.a.apple.href && new URL(L.a.outlook.href).searchParams.get('url') === L.url && new URL(L.a.outlook.href).searchParams.get('name') === 'Your campaign: 8 Campaign Road, Cmvale', 'each opens its own calendar with it: ' + JSON.stringify(L.a));
  expect(Object.values(L.a).every(a => /noopener/.test(a.rel) && /noreferrer/.test(a.rel) && a.h >= 44) && L.a.google.target === '_blank' && !L.a.apple.target && !(await side(p)), 'big enough to tap, the page\'s own address is not passed on, and no sideways scroll at 390'); await shot(p, '#calAdd', 'cal_tim_390_light');
  await A.ctx.grantPermissions(['clipboard-read', 'clipboard-write'], { origin: 'https://packages.dunnerstunner.co.nz' }); await p.click('#calCopy'); await wait(p, 300); expect(await p.evaluate(() => navigator.clipboard.readText()) === L.url && /Copied/.test(await text(p, '#bn-calCopy')) && (await links(p)).hidden, 'Copy the link copies it');
  await p.evaluate(() => { navigator.clipboard.writeText = () => Promise.reject(new Error('no')); }); await p.click('#calCopy'); await wait(p, 300); expect(!(await links(p)).hidden && /Press and hold/.test(await text(p, '#bn-calCopy')) && !(await side(p)), 'and where it can\'t, the link shows to be copied by hand');

  // ── B. the sellers ──
  const O = await X.mk(390), o = O.p; await put(o, OWNER, await db(p)); await go(o, LINK);
  expect(await has(o, '#cvPage #calGo') && await o.evaluate(() => document.querySelectorAll('#cvPage #calGo').length === 1 && !!(document.querySelector('#calGo').compareDocumentPosition(document.querySelector('#cvCal')) & 4)) && !(await has(o, '#calNew')), 'one button for the Programme and the Calendar, and no way to replace the link'); await o.click('#calGo'); await wait(o, 200); L = await links(o); expect(L.url.includes(k1), 'the same link as Tim\'s');
  expect(/Anyone who has this link can see these dates/.test(await text(o, '#calBox')) && /For Google, do this on a computer/.test(await text(o, '#calBox')) && !(await side(o)), 'it says what the link is, and how for Google'); await shot(o, '#cvPage', 'cal_seller_390_light');
  let c = await fetchCal(o, L.url, await db(p)); const v = (await rpc(o, 'vendor_timeline_read', { p_property: P1 })).data, want = v.stages.flatMap(s => s.steps.filter(x => x.on_date && x.title !== 'Deadline closes').map(x => x.on_date.replace(/-/g, '') + ' ' + x.title)).sort(), got = [...c.text.matchAll(/DTSTART;VALUE=DATE:(\d+)\r\n[^]*?SUMMARY:([^\r]*)/g)].map(m => m[1] + ' ' + m[2].replace(/\\,.*$/, '')).filter(x => !/Deadline for offers/.test(x)).sort();
  expect(c.status === 200 && want.length > 5 && JSON.stringify(got) === JSON.stringify(want.map(x => x.replace(/,.*$/, ''))) && (c.text.match(/SUMMARY:Deadline/g) || []).length === 1 && /Deadline for offers/.test(c.text) && !/CMHIDDEN/.test(c.text), 'the link gives every date on their page, the finish once, and nothing hidden: ' + JSON.stringify([want, got]).slice(0, 700));
  expect((await rpc(o, 'agent_campaign_calendar_new', { p_timeline: tid })).error === 'Agent only' && /permission denied/.test((await rpc(o, 'campaign_calendar_read', { p_key: k1 })).error), 'they can\'t replace it, or use the calendar app\'s door');
  // the one-off file on the timeline page stays
  await go(o, OB + '?timeline=' + P1); expect(await has(o, '#tvIcs') && await text(o, '#tvIcs') === 'Add to my calendar' && !(await o.evaluate(() => document.documentElement.innerHTML)).includes(k1), 'the timeline page keeps its one-off download');
  // paper
  await go(o, LINK); await o.click('#calGo'); await o.emulateMedia({ media: 'print' }); expect(await o.evaluate(() => !document.querySelector('#calAdd').getClientRects().length), 'the link is never on paper'); await o.emulateMedia({ media: null });

  // ── C. a new link ──
  await go(p, PROG); await p.click('#calGo'); let asked = ''; p.removeAllListeners('dialog'); p.once('dialog', d => { asked = d.message(); d.dismiss(); }); await p.click('#calNew'); await wait(p, 400);
  expect(/The old one stops working straight away, and the sellers must add the new one/.test(asked) && (await key(p))[0] === k1, 'he is told first, and can change his mind: ' + asked); p.on('dialog', d => d.accept()); await p.click('#calNew'); await wait(p, 700); const [k2] = await key(p); L = await links(p);
  expect(k2 !== k1 && L.url.includes(k2) && !(await p.evaluate(() => document.documentElement.innerHTML)).includes(k1) && /This is the new link\. The old one has stopped/.test(await text(p, '#calBox')) && !(await p.evaluate(() => document.querySelector('#calBox').hidden)), 'the page has the new one'); await shot(p, '#calAdd', 'cal_new_390_light');
  await p.click('#calNew'); await wait(p, 700); const [k3] = await key(p); expect(k3 !== k2 && (await links(p)).url.includes(k3), 'and again');
  const d3 = await db(p), old = await fetchCal(o, L.url.replace(k2, k1), d3), wrong = await fetchCal(o, L.url.replace(k2, 'A'.repeat(43)), d3); expect(old.status === 404 && JSON.stringify(old) === JSON.stringify(wrong) && (await fetchCal(o, L.url.replace(k2, k3), d3)).status === 200, 'the old one is not found, like any that never was');
  await p.evaluate(() => localStorage.setItem('mockOffline', '1')); await p.click('#calNew'); await wait(p, 700); expect((await key(p))[0] === k3 && (await links(p)).url.includes(k3) && /signal/.test(await text(p, '#calBox')), 'no signal: it says so and the link stays'); await p.evaluate(() => localStorage.removeItem('mockOffline'));

  // ── D. nobody else ──
  await p.click('#cpShow'); await wait(p, 1500); expect(await has(p, '#cpOver .cp-wk') && !(await p.evaluate(() => document.documentElement.innerHTML)).includes(k3), 'not on the page he shows them'); await p.keyboard.press('Escape'); await wait(p, 1200);
  const D = await db(p), rest = JSON.stringify(Object.assign({}, D, { campaign_calendars: null })); expect([k1, k2, k3].every(k => !rest.includes(k)) && D.property_events.filter(e => e.kind === 'campaign_calendar_new').length === 2, 'noted in the history without the key, and in nothing else that is kept');
  expect((await p.evaluate(async () => { const r = await window.supabase.createClient('x', 'y').from('campaign_calendars').select('*'); return r.error && r.error.message; }).catch(e => e.message)).includes('permission denied'), 'the keys can\'t be read as a table, not even by him');
  const S = await X.mk(390); await put(S.p, 'cm-stranger@example.com', D); await go(S.p, LINK); expect(!(await has(S.p, '#calAdd')) && (await rpc(S.p, 'vendor_campaign_read', { p_property: P1 })).error === 'Not found', 'a stranger gets nothing');
  const Dk = await X.mk(390, 'dark'); await put(Dk.p, CO, D); await go(Dk.p, LINK); await Dk.p.click('#calGo'); await wait(Dk.p, 200); expect((await links(Dk.p)).url.includes(k3) && !(await side(Dk.p)) && await Dk.p.evaluate(() => getComputedStyle(document.querySelector('#calBox')).backgroundColor) !== 'rgb(255, 255, 255)', 'the other owner has it too, in dark'); await shot(Dk.p, '#calAdd', 'cal_seller_390_dark');
  const W = await X.mk(1280); await put(W.p, TIM, D); await go(W.p, PROG); await W.p.click('#calGo'); await wait(W.p, 200); await shot(W.p, '#cpPage', 'cal_tim_1280_light'); expect(!(await side(W.p)), 'wide: no sideways scroll');

  // ── E. stop, and share again ──
  await go(p, PROG); await p.click('#cpShareGo'); await wait(p, 900); expect(!(await has(p, '#calAdd')) && !(await key(p)).length && (await fetchCal(o, L.url.replace(k2, k3), await db(p))).status === 404, 'stop sharing: the link is gone');
  await p.click('#cpShareGo'); await wait(p, 900); const [k4] = await key(p); expect(k4 && ![k1, k2, k3].includes(k4) && await has(p, '#calAdd') && (await fetchCal(o, L.url.replace(k2, k3), await db(p))).status === 404, 'shared again: a new one, and the old stays dead');
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat((X || {}).errs || []), out }, null, 1)); process.exit(1); });
