// 108 beside Your campaign (098), with an invented home and people. A. Tim's timeline page with a campaign planned: the road and its campaign line
// first, then the chart, then touch points and Tied in with, then the nine stages; his own next step is not lost among the campaign's; one way to
// Your campaign. B. His Your campaign page and "Show the campaign" (the sellers may be beside him) have nothing of 108. C. The sellers' own Your
// campaign: nothing of it in the page or in what is sent, and its three functions refuse them. SHOTS=folder keeps the pictures.
const path = require('path'), K = require('./campaign-seed.js'); const { P1, TIM, OWNER, PB, OB, day, wait, db, signIn, side, has, text } = K; const out = {};
const P2 = '22222222-bbbb-4bbb-8bbb-0000000000d2', T1 = '99999999-aaaa-4aaa-8aaa-0000000000d1', TIE = '99999999-aaaa-4aaa-8aaa-0000000000d2';
const MINE = /CMPAINTER|CMRANG|CMNEXTDOOR|Harbourline|Touch points|Tied in/, OURS = '[class^="ht-"], [class*=" ht-"], [id^="ht"], .tlg-mark, [href*="timeline/chart"]';
let X;
(async () => {
  X = await K.open(); const { expect, errs } = X, now = new Date().toISOString();
  const seed = () => { const s = K.SEED(); s.properties.push(Object.assign({}, s.properties[0], { id: P2, address: '3 Harbourline Road, Cmvale' }));
    s.crm_tasks = [{ id: T1, property_id: P1, lead_id: null, contact_id: null, title: 'CMPAINTER ring the painter', due_at: day(1) + 'T00:00:00Z', done_at: null, created_at: now }];
    s.crm_communications = [{ id: 'cm-c1', channel: 'call', direction: 'out', occurred_at: new Date(Date.now() - 2 * 864e5).toISOString(), summary: 'CMRANG about the range', created_at: now }];
    s.crm_communication_links = [{ id: 'cm-l1', communication_id: 'cm-c1', contact_id: null, property_id: P1, lead_id: null, role: 'about', created_at: now }];
    s.property_ties = [{ id: TIE, property_id: P1, other_id: P2, words: 'CMNEXTDOOR may sell after them', made_at: now, made_by: TIM, ended_at: null, ended_by: null, created_at: now, updated_at: now }];
    s.buyer_plans = [{ property_id: P1, shots: ['CM the deck at dusk'], tips: [], targets: [], spaces: [], summary: '', headline: '', ad_line: '', vision: '', private_note: '', version: 1, created_at: now, updated_at: now }]; s.buyer_profiles = []; return s; };
  const shot = (p, n) => process.env.SHOTS ? p.screenshot({ path: path.join(process.env.SHOTS, n + '.png'), fullPage: true }) : null;
  const ours = p => p.evaluate(q => [...document.querySelectorAll(q)].map(e => e.className || e.id || e.href), OURS), html = p => p.evaluate(() => { const c = document.body.cloneNode(true); c.querySelectorAll('script, style').forEach(x => x.remove()); return c.innerHTML; });
  const A = await X.mk(390), p = A.p; await signIn(p, TIM, seed()); await p.goto(PB + 'properties/' + P1 + '/campaign'); await wait(p, 1800);
  for (const [k, v] of [['prep', 'declutter_style'], ['market', 'deadline_4wk'], ['photos', 'twilight'], ['settle', 'settlement_4wk']]) { await p.selectOption('#cpP-' + k, v); await wait(p, 600); }
  await p.fill('#cpDate', day(200)); await p.locator('#cpDate').dispatchEvent('change'); await wait(p, 200); await p.click('#cpUse'); await wait(p, 900);
  expect(!(await ours(p)).length && !MINE.test(await html(p)), 'his Your campaign page has nothing of it: ' + await ours(p)); const planned = await db(p);

  // ── A. his timeline page, and B. Show the campaign ──
  for (const [width, scheme] of [[390, 'light'], [390, 'dark'], [1440, 'light'], [1440, 'dark']]) {
    const V = await X.mk(width, scheme), q = V.p, w = `${width} ${scheme}: `; await signIn(q, TIM, planned); await q.goto(PB + 'properties/' + P1 + '/timeline'); await wait(q, 1800);
    const at = out.order = await q.evaluate(() => ['#tlRoad', '#tlGantt', '#htTp', '#htTies', '#tlStages'].map(s => { const e = document.querySelector(s), r = e && e.getBoundingClientRect(); return r ? [Math.round(r.top + scrollY), Math.round(r.bottom + scrollY)] : null; }));
    expect(at.every(Boolean) && at[0][1] <= at[1][0] && at[1][1] <= at[2][0] && at[2][1] <= at[4][0] && at[3][1] <= at[4][0] && (width < 900 ? at[2][1] <= at[3][0] : at[2][0] === at[3][0]), w + 'the road, the chart, touch points and ties, then the stages, none over another: ' + JSON.stringify(at));
    if (width < 900) { await q.locator('#tlRoad button', { hasText: 'Show all nine stops' }).click(); await wait(q, 300); }
    await q.evaluate(() => { const e = [...document.querySelectorAll('#tlRoad [data-j="7"]')].find(x => x.getClientRects().length); if (e) e.dispatchEvent(new MouseEvent('click', { bubbles: true })); }); await wait(q, 300);
    const road = out.road = await text(q, '#tlRoad'); expect(/On the market is the Campaign stage\. The campaign outline is planned: \d+ steps/.test(road), w + 'the road\'s line on the campaign is there: ' + road);
    const tp = out.touch = await q.$$eval('#htTp > ul > li', l => l.map(e => e.textContent.replace(/\s+/g, ' ').trim())); expect(tp.length === 4 && /CMPAINTER/.test(tp[0]) && /^\d+ more$/.test(await text(q, '#htTp > details summary')), w + 'his own next step comes first, and the rest of the campaign is folded: ' + JSON.stringify(tp));
    expect(/Harbourline Road.*CMNEXTDOOR/.test(await text(q, '#htTies')) && (await q.$$('#tlGantt .tlg-mark.step')).length > 5, w + 'its tie, and the campaign\'s steps on the chart');
    expect((await q.$$eval('#tlGantt a, #tlGantt button', l => l.filter(e => e.textContent.trim() === 'Your campaign').length)) === 1, w + 'one way to Your campaign'); expect(!(await side(q)), w + 'no sideways page'); await shot(q, `one-home-campaign-${width}-${scheme}`);
    await q.goto(PB + 'properties/' + P1 + '/timeline/show'); await wait(q, 1500); const sh = await q.evaluate(() => document.body.innerText), seen = await q.evaluate(s => [...document.querySelectorAll(s)].filter(e => e.getClientRects().length).length, OURS);
    expect(/Goes live online/.test(sh) && !seen && !MINE.test(sh), w + 'Show the campaign has none of it'); await V.ctx.close(); }

  // ── C. the sellers' own page ──
  await p.goto(PB + 'properties/' + P1 + '/campaign/programme'); await wait(p, 1800); expect(!(await ours(p)).length && !MINE.test(await html(p)), 'nor has his Programme'); await p.click('#cpShareGo'); await wait(p, 900); const shared = await db(p);
  for (const [width, scheme] of [[390, 'light'], [1440, 'dark']]) {
    const V = await X.mk(width, scheme), o = V.p, w = `the sellers, ${width} ${scheme}: `; await signIn(o, OWNER, shared); await o.goto(OB + '?campaign=' + P1); await wait(o, 1800);
    expect(await has(o, '#cvPage') && /CM the deck at dusk/.test(await text(o, '#cvPage')), w + 'their campaign opens'); expect(!(await ours(o)).length && !MINE.test(await html(o)), w + 'nothing of it is in the page: ' + await ours(o)); await shot(o, `sellers-campaign-${width}-${scheme}`);
    const r = await o.evaluate(async ([pid, tie]) => { const c = window.supabase.createClient('x', 'y'), one = async (n, a) => { const { data, error } = await c.rpc(n, a); return [JSON.stringify(data) || '', (error || {}).message]; };
      return { read: await one('vendor_campaign_read', { p_property: pid }), line: await one('vendor_timeline_read', { p_property: pid }), all: await one('agent_home_timelines'), ties: await one('agent_home_ties', { p_property: pid }), tie: await one('agent_home_tie', { p: { do: 'undo', id: tie } }) }; }, [P1, TIE]);
    expect(r.read[0].length > 50 && r.line[0].length > 50 && !MINE.test(r.read[0] + r.line[0]), w + 'nor in what is sent'); out.refused = [r.all, r.ties, r.tie].map(x => x[1]); expect(out.refused.every(m => m === 'Agent only'), w + 'and its functions are his: ' + out.refused);
    await o.goto(OB + '?timeline=' + P1); await wait(o, 1800); expect(/Goes live online|Your campaign/.test(await text(o, '#main')) && !(await ours(o)).length && !MINE.test(await html(o)), w + 'nor is it on their timeline'); await V.ctx.close(); }
  await X.b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); if (errs.length) process.exit(1);
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'].concat((X || {}).errs || []), out }, null, 1)); process.exit(1); });
