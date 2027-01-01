// 069, the sales report follow-up on Tim's side, against the mock database with invented data only ("Robin Rbfollow", "12 Rbsample
// Street"): Leads shows "Lives in <suburb>, looking at <suburbs>" on each sales report lead ("Saint", never "St"); the Sales report chip
// shows the sign-ups never opened as dashed "Waiting to open" rows (nothing made from them) and "Where people look from" (lives-in suburb
// to looked-at suburb, a tap shows who); the lead's page shows Relab's finds to tick once, and a tick makes Lives in with them its owner
// (typed address wins, with "Relab shows a different home"; "Not an owner on Relab"); the follow-up trail: "Call Robin" on Needs you,
// ticked off makes "Week check" (7 days after the sign-up), "I've connected" stops it, closing stops it; only Tim reads any of it;
// no sideways scroll at 390 px in light and dark. Screenshots: tests/out/report_follow_up_*.
const { chromium } = require('playwright'), plus = require('./add-kit.js'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}; const errs = [];
const ago = h => new Date(Date.now() - h * 3600e3).toISOString();
const AGENT = 'agent-test@example.com';
const ct = (id, name, h) => ({ id, kind: 'person', display_name: name, status: 'active', relationship: 'lead', marketing_consent: 'unknown', aml_status: 'none', created_at: ago(h), updated_at: ago(h) });
const lead = (id, cid, h, from) => ({ id, kind: 'buyer', status: 'open', place: '', property_id: null, contact_id: cid, came_from: from || 'Dunedin sales report, online', link: '', told_by: '', said: '', notes: '', connected_at: null, created_at: ago(h), updated_at: ago(h), created_by: from ? AGENT : 'sales report' });
const su = (id, first, last, h, more) => Object.assign({ id, first_name: first, last_name: last, email: 'rb-' + last.toLowerCase() + '@example.com', mobile: '029 9999 98' + id.slice(1).padStart(2, '0'), mainly: null, wants_update: false,
  consent: false, consent_at: null, consent_words: null, via: 'online', tag: '', created_at: ago(h), opened_at: ago(h - 1), last_opened_at: ago(h - 1), open_count: 1, contact_id: null, lead_id: null,
  suburbs_viewed: [], address: '', timing: null, call_asked_at: null, call_mailed_at: null, call_mail_error: null, relab_state: null, relab_finds: [], relab_looked_at: null, relab_pick: null, relab_ticked_at: null }, more);
const seed = () => ({
  properties: [], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [],
  cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [], appraisal_views: [], record_shelf: [],
  crm_contacts: [ct('C1', 'Robin Rbfollow', 48), ct('C2', 'Jamie Rbtyped', 30), ct('C3', 'Kim Rbnone', 20), ct('C4', 'Lee Rbwait', 10), ct('C5', 'Sam Rbother', 9)],
  crm_contact_methods: [], crm_property_links: [],
  leads: [lead('L1', 'C1', 47), lead('L2', 'C2', 29), lead('L3', 'C3', 19), lead('L4', 'C4', 9), lead('L5', 'C5', 8, 'Facebook group')],
  lead_people: ['1', '2', '3', '4', '5'].map(i => ({ id: 'LP' + i, lead_id: 'L' + i, contact_id: 'C' + i, part: 'buyer', connect_first: true, created_at: ago(9) })),
  person_links: ['1', '2', '3', '4', '5'].map(i => ({ id: 'PL' + i, contact_id: 'C' + i, source: 'lead', source_id: 'L' + i, property_id: null, role: null, matched_by: 'new' })),
  crm_tasks: [{ id: 'T1', title: 'Call Robin', due_at: ago(23), done_at: null, contact_id: 'C1', property_id: null, lead_id: 'L1', source: 'report_trail:1', created_at: ago(47), updated_at: ago(47) },
    { id: 'T3', title: 'Call Kim', due_at: ago(-30), done_at: null, contact_id: 'C3', property_id: null, lead_id: 'L3', source: 'report_trail:1', created_at: ago(19), updated_at: ago(19) }],
  report_signups: [
    su('S1', 'Robin', 'Rbfollow', 48, { contact_id: 'C1', lead_id: 'L1', suburbs_viewed: ['saint-clair', 'andersons-bay'], relab_state: 'found', relab_looked_at: ago(30),
      relab_finds: [{ address: '12 Rbsample Street', suburb: 'Mosgiel', since: 2016 }, { address: '4 Rbexample Road', suburb: 'Waverley', since: 2009 }, { address: '88 Rbmadeup Lane', suburb: 'Fairfield', since: null }] }),
    su('S2', 'Jamie', 'Rbtyped', 30, { contact_id: 'C2', lead_id: 'L2', address: '5 Rbtyped Road, Mosgiel', suburbs_viewed: ['saint-clair'], relab_state: 'found', relab_looked_at: ago(20),
      relab_finds: [{ address: '9 Rbother Road', suburb: 'Rbdale', since: 2001 }], relab_pick: 0, relab_ticked_at: ago(19) }),
    su('S3', 'Kim', 'Rbnone', 20, { contact_id: 'C3', lead_id: 'L3', suburbs_viewed: ['brighton'], relab_state: 'none', relab_looked_at: ago(10) }),
    su('S4', 'Lee', 'Rbwait', 10, { contact_id: 'C4', lead_id: 'L4', suburbs_viewed: ['roslyn'] }),
    su('S6', 'Morgan', 'Rbpending', 2, { opened_at: null, last_opened_at: null, open_count: 0, via: 'print', tag: 'rb-flyer', last_sent_at: ago(2) })],
});
(async () => {
  const b = await chromium.launch();
  const expect = (c, m) => { if (!c) errs.push(m); };
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 844 }, colorScheme: scheme, hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(8000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch|not found/.test(m.text())) errs.push('console: ' + m.text().slice(0, 300)); });
    return { ctx, p };
  };
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const txt = (p, s) => p.evaluate(s => { const f = s === '#pfTexts' && document.querySelector('#ldReport'); if (f) f.open = true; return (document.querySelector(s) || {}).innerText || ''; }, s);   // 105: what the sign-up said is a fold under What they get from you
  const db = p => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  try {
    for (const scheme of ['light', 'dark']) {
      const { ctx, p } = await mk(390, scheme);
      await p.goto(PB);
      await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [seed(), AGENT]);
      await p.goto(PB); await p.waitForTimeout(1200);
      // the trail's step shows on Needs you as any due step does
      const needs = await txt(p, '#pNeeds');
      expect(/Call Robin/.test(needs) && !/Call Kim/.test(needs), scheme + ': Needs you shows the trail\'s step due (and not one due later): ' + needs.slice(0, 300));
      // Leads, All: Lives in and looking at on each sales report lead
      await p.goto(PB + 'leads'); await p.waitForTimeout(1200);
      const l1 = await txt(p, 'li[data-lead="L1"]'), l2 = await txt(p, 'li[data-lead="L2"]'), l3 = await txt(p, 'li[data-lead="L3"]'), l4 = await txt(p, 'li[data-lead="L4"]'), l5 = await txt(p, 'li[data-lead="L5"]');
      out[scheme] = { l1, l2, l3, l4 };
      expect(/Lives in \? \(Relab finds to tick on the lead\), looking at Saint Clair, Andersons Bay/.test(l1), scheme + ': L1 waits for the tick, looking at: ' + l1);
      expect(/Lives in Mosgiel, looking at Saint Clair/.test(l2), scheme + ': L2 lives where they typed: ' + l2);
      expect(/Not an owner on Relab, looking at Brighton/.test(l3), scheme + ': L3 not an owner: ' + l3);
      expect(/Lives in \? \(Relab check to come\), looking at Roslyn/.test(l4), scheme + ': L4 waits for Relab: ' + l4);
      expect(l5 && !/Lives in|looking at/i.test(l5), scheme + ': a lead from elsewhere has no such line');
      expect(!(await p.$('[data-rswait]')) && !(await p.$('#ldMoves')), scheme + ': All shows no waiting rows or moves panel');
      expect(!(await side(p)), scheme + ': Leads, no sideways scroll at 390');
      // the Sales report chip
      const chip = await txt(p, '[data-ldtab="report"]');
      expect(/Sales report\s*5/.test(chip), scheme + ': the chip counts 4 people and 1 waiting: ' + chip);
      await p.click('[data-ldtab="report"]'); await p.waitForSelector('#ldMoves');
      expect(!(await p.$('li[data-lead="L5"]')) && !!(await p.$('li[data-lead="L1"]')), scheme + ': the chip shows only sales report leads');
      const w = await txt(p, '#ldWaits');
      expect(/Morgan Rbpending/.test(w) && /Waiting to open/.test(w) && /Not proven yet/.test(w) && /Printed QR code \(rb-flyer\)/.test(w) && /Signed up today/.test(w) && !/@example\.com/.test(w), scheme + ': the waiting row: ' + w);
      expect(await p.evaluate(() => getComputedStyle(document.querySelector('li.ld-wait')).borderTopStyle === 'dashed'), scheme + ': the waiting row is dashed');
      const mv = await txt(p, '#ldMoves');
      expect(/Where people look from/.test(mv) && /Mosgiel to Saint Clair/.test(mv) && /Unknown to Saint Clair/.test(mv) && /Unknown to Andersons Bay/.test(mv) && /Unknown to Roslyn/.test(mv) && !/Brighton/.test(mv.replace(/Unknown to Brighton/, 'X')), scheme + ': where people look from: ' + mv);
      const line = await p.$('#ldMoves button.ld-mv:has-text("Mosgiel to Saint Clair")');
      expect(await line.evaluate(e => e.nextElementSibling.hidden), scheme + ': who is hidden until tapped');
      await line.click();
      const who = await line.evaluate(e => e.nextElementSibling.hidden ? '' : e.nextElementSibling.innerText);
      expect(/Jamie Rbtyped/.test(who), scheme + ': a tap shows who: ' + who);
      expect(!(await side(p)), scheme + ': the Sales report chip, no sideways scroll at 390');
      await p.screenshot({ path: 'report_follow_up_leads_' + scheme + '.png', fullPage: true });
      // the lead with an address typed and a different Relab home
      await p.goto(PB + 'leads/L2'); await p.waitForTimeout(1200);
      const f2 = await txt(p, '#pfTexts');
      expect(/Lives in Mosgiel, looking at Saint Clair/.test(f2) && /5 Rbtyped Road, Mosgiel \(the address they gave\)/.test(f2) && /Relab shows a different home: 9 Rbother Road, Rbdale/.test(f2), scheme + ': typed wins, with the note: ' + f2);
      await p.goto(PB + 'leads/L3'); await p.waitForTimeout(1200);
      expect(/Not an owner on Relab/.test(await txt(p, '#pfTexts')), scheme + ': not an owner on Relab');
      // the lead with Relab's finds to tick
      await p.goto(PB + 'leads/L1'); await p.waitForTimeout(1200);
      const f1 = await txt(p, '#pfTexts');
      expect(/Relab finds 3 owners with this name/.test(f1) && /12 Rbsample Street, Mosgiel/.test(f1) && /owned since 2016/.test(f1) && /None of these/.test(f1), scheme + ': the finds to tick: ' + f1);
      expect(!(await side(p)), scheme + ': the lead with finds, no sideways scroll at 390');
      await p.screenshot({ path: 'report_follow_up_finds_' + scheme + '.png', fullPage: true });
      if (scheme === 'light') {
        await p.click('[data-rstick="S1"][data-rsc="0"]'); await p.waitForFunction(() => /Lives in, with them as its owner/.test(document.body.innerText));
        const d = await db(p), l = d.leads.find(x => x.id === 'L1'), s = d.report_signups.find(x => x.id === 'S1');
        expect(s.relab_pick === 0 && l.kind === 'seller' && l.property_id && l.place === '12 Rbsample Street, Mosgiel' && d.crm_property_links.some(x => x.contact_id === 'C1' && x.property_id === l.property_id && x.role === 'owner')
          && d.crm_tasks.find(x => x.id === 'T1').property_id === l.property_id, 'the tick: a seller lead at that place, them its owner, the step moved with it');
        await p.waitForTimeout(600);
        const f1b = await txt(p, '#pfTexts');
        expect(/Lives in Mosgiel, looking at/.test(f1b) && /from Relab, you ticked it/.test(f1b) && !(await p.$('[data-rstick]')), 'after the tick: Lives in Mosgiel, no more to tick: ' + f1b);
      } else {
        await p.click('[data-rstick="S1"][data-rsc="-1"]'); await p.waitForFunction(() => /none of these is their home/.test(document.body.innerText));
        const d = await db(p);
        expect(d.report_signups.find(x => x.id === 'S1').relab_pick === -1 && d.leads.find(x => x.id === 'L1').kind === 'buyer', 'None of these: nothing linked');
        await p.waitForTimeout(600);
        expect(/Not an owner on Relab/.test(await txt(p, '#pfTexts')), 'None of these: Not an owner on Relab');
      }
      // the trail: ticked off makes the week check, due 7 days after the sign-up
      await p.click('#ldStepDone'); await p.waitForFunction(() => /Ticked off/.test(document.body.innerText)); await p.waitForTimeout(600);
      let d = await db(p); const wk = d.crm_tasks.find(x => x.lead_id === 'L1' && !x.done_at), su1 = d.report_signups.find(x => x.id === 'S1');
      expect(wk && wk.title === 'Week check: call Robin' && wk.source === 'report_trail:7' && Math.abs(Date.parse(wk.due_at) - (Date.parse(su1.created_at) + 7 * 864e5)) < 1000, scheme + ': ticked off: the week check: ' + JSON.stringify(wk));
      expect(/Week check: call Robin/.test(await txt(p, '#ldStepV')), scheme + ': the lead shows the week check as its next step');
      // I've connected stops the trail
      await p.click('#pfConnect'); await p.waitForTimeout(1200);
      d = await db(p);
      expect(!d.crm_tasks.some(x => x.lead_id === 'L1' && !x.done_at) && d.crm_tasks.filter(x => x.lead_id === 'L1').length === 2, scheme + ': "I\'ve connected": the trail stops, nothing follows');
      // closing stops it
      await p.evaluate(async () => { const sb = window.supabase.createClient('x', 'y'); await sb.rpc('agent_lead_close', { p_id: 'L3', p_reason: 'not_selling', p_note: '' }); });
      d = await db(p);
      expect(!d.crm_tasks.some(x => x.lead_id === 'L3' && !x.done_at), scheme + ': closed: the trail step is closed');
      // nothing else changed: no email, nothing to LockedOn
      expect(!(d.email_log || []).length && !d.leads.some(x => x.lockedon_added_at), scheme + ': no email and nothing to LockedOn');
      // nobody but Tim reads any of it
      await p.evaluate(() => localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'v-1', email: 'rb-vendor@example.com' } }))); await p.goto(PB); await p.waitForTimeout(600);
      const refused = await p.evaluate(async () => { const sb = window.supabase.createClient('x', 'y'); const r = [];
        for (const [f, a] of [['agent_report_waiting', {}], ['agent_report_relab_waiting', {}], ['agent_report_follow', {}], ['agent_report_moves', {}], ['agent_report_relab_fill', { p_signup: 'S4', p_finds: [] }], ['agent_report_relab_tick', { p_signup: 'S3', p_choice: -1 }]]) {
          const x = await sb.rpc(f, a); r.push(!!x.error); } return r; });
      expect(refused.every(Boolean), scheme + ': a vendor is refused every follow-up function: ' + refused);
      await ctx.close();
    }
    // the Relab run's side, through the mock: waiting, fill once, never over a filled one
    const { ctx, p } = await mk(390, 'light');
    await p.goto(PB);
    await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, [seed(), AGENT]);
    await p.goto(PB); await p.waitForTimeout(800);
    const run = await p.evaluate(async () => { const sb = window.supabase.createClient('x', 'y');
      const w = (await sb.rpc('agent_report_relab_waiting')).data;
      const bad = (await sb.rpc('agent_report_relab_fill', { p_signup: 'S4', p_finds: [{ address: '3 Rbwait Lane', owner: 'Someone' }] })).error;
      const f = (await sb.rpc('agent_report_relab_fill', { p_signup: 'S4', p_finds: [{ address: '3 Rbwait Lane', suburb: 'St Kilda', since: 2019 }] })).data;
      const again = (await sb.rpc('agent_report_relab_fill', { p_signup: 'S4', p_finds: [] })).data;
      const un = (await sb.rpc('agent_report_relab_fill', { p_signup: 'S6', p_finds: [] })).error;
      return { w, bad: bad && bad.message, f, again, un: un && un.message, s: JSON.parse(localStorage.getItem('mockdb')).report_signups.find(x => x.id === 'S4') }; });
    expect(run.w.length === 1 && run.w[0].id === 'S4' && run.w[0].first_name === 'Lee' && JSON.stringify(run.w[0].looked_at) === '["roslyn"]', 'the run\'s waiting list: only the one not yet looked up: ' + JSON.stringify(run.w));
    expect(/Each home is/.test(run.bad || '') && run.f.state === 'found' && run.again.already === true && run.s.relab_finds.length === 1 && run.s.relab_finds[0].suburb === 'Saint Kilda'
      && /hasn't been opened/.test(run.un || ''), 'fill: no owner names, once only, the report\'s spelling, never an unopened one: ' + JSON.stringify(run));
    // (second review) the suburb of a typed address is never the city, region, country or postcode; with no comma, the end of the
    // address against the Sales library's suburbs; the same home written two ways is no "different home"
    const subs = [['12 Rbsample Street, Rbmosgiel, Dunedin', 'Rbmosgiel'], ['12 Rbsample Street, Rbwaverley, Dunedin, New Zealand', 'Rbwaverley'], ['12 Rbsample St, Rbmosgiel 9024', 'Rbmosgiel'],
      ['12 rbsample street rbmosgiel', 'Rbmosgiel'], ['12 rbsample street south rbmosgiel', 'South Rbmosgiel'], ['12 rbsample street st rbkilda dunedin 9012', 'Saint Rbkilda'], ['12 Rbsample Street, Dunedin', ''],
      ['12 Rbsample Street, Mosgiel', 'Mosgiel']];
    await p.evaluate(subs => { const d = JSON.parse(localStorage.getItem('mockdb'));
      d.market_sales = ['Rbmosgiel', 'South Rbmosgiel', 'St Rbkilda', 'Dunedin'].map((s, i) => ({ id: 'MS' + i, suburb: s, sold_on: '2000-01-01', price: 1, address: i + ' Rbtest Sale Lane' }));
      subs.forEach(([a], i) => d.report_signups.push({ id: 'SX' + i, first_name: 'Rbsub', last_name: 'Case', email: 'rb-sub-' + i + '@example.com', created_at: new Date().toISOString(), opened_at: new Date().toISOString(),
        lead_id: 'L4', contact_id: 'C4', address: a, suburbs_viewed: [], relab_state: i === 7 ? 'found' : null, relab_finds: i === 7 ? [{ address: '12 Rbsample St', suburb: 'Mosgiel', since: null }] : [], relab_pick: i === 7 ? 0 : null }));
      localStorage.setItem('mockdb', JSON.stringify(d)); }, subs);
    await p.goto(PB); await p.waitForTimeout(800);
    const fol = await p.evaluate(async () => (await window.supabase.createClient('x', 'y').rpc('agent_report_follow')).data);
    subs.forEach(([a, want], i) => { const f = fol.find(x => x.id === 'SX' + i); expect(f && f.lives.suburb === want, 'the suburb of "' + a + '" is "' + want + '": ' + JSON.stringify(f && f.lives)); });
    const same = fol.find(x => x.id === 'SX7');
    expect(same && same.lives.source === 'typed' && same.lives.other === null, '"12 Rbsample Street, Mosgiel" typed and Relab\'s "12 Rbsample St", Mosgiel: the same home, no note: ' + JSON.stringify(same && same.lives));
    await ctx.close();

    // (third review) odd suburbs (a country word inside the part, Mount and the library's Mt, South Island, Dunedin North as typed) and
    // a flat and its street number staying two homes
    {
      const { ctx, p } = await mk(390, 'light');
      await p.goto(PB);
      const odd = [['12 Rbsample Street, Mosgiel NZ', 'Mosgiel'], ['12 Rbsample Street, Mount Rbcargill', 'Mt Rbcargill'], ['12 rbsample street mount rbcargill', 'Mt Rbcargill'],
        ['12 Rbsample Street, South Island', ''], ['12 Rbsample Street, Rbmosgiel, South Island, NZ', 'Rbmosgiel'], ['12 Rbsample Street, Dunedin North', 'Dunedin North'],
        ['12 Rbsample Street, North Dunedin', 'North Dunedin'], ['12 Rbsample Street, rbmosgiel', 'Rbmosgiel'],
        // Relab's flat 1/2 is not the typed 12; flat 21 at number 2 is not flat 2 at number 12; "Flat 2, 12 ... Road" is "2/12 ... Rd"
        ['12 Rbsample St, Rbmosgiel', 'Rbmosgiel', '1/2 Rbsample St'], ['Flat 21, 2 Rbsample St, Rbmosgiel', 'Rbmosgiel', '2/12 Rbsample St'], ['Flat 2, 12 Rbsample Road, Rbmosgiel', 'Rbmosgiel', '2/12 Rbsample Rd']];
      await p.evaluate(([s, ag, odd]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } }));
        s.market_sales = ['Rbmosgiel', 'Mt Rbcargill', 'North Dunedin', 'Dunedin'].map((x, i) => ({ id: 'MS' + i, suburb: x, sold_on: '2000-01-01', price: 1, address: i + ' Rbtest Sale Lane' }));
        odd.forEach(([a, , rel], i) => s.report_signups.push({ id: 'SO' + i, first_name: 'Rbodd', last_name: 'Case', email: 'rb-odd-' + i + '@example.com', created_at: new Date().toISOString(), opened_at: new Date().toISOString(),
          lead_id: 'L4', contact_id: 'C4', address: a, suburbs_viewed: [], relab_state: rel ? 'found' : null, relab_finds: rel ? [{ address: rel, suburb: 'Rbmosgiel', since: null }] : [], relab_pick: rel ? 0 : null }));
        s.report_signups.push({ id: 'SOR', first_name: 'Rbodd', last_name: 'Relab', email: 'rb-odd-r@example.com', created_at: new Date().toISOString(), opened_at: new Date().toISOString(), lead_id: 'L4', contact_id: 'C4',
          address: '', suburbs_viewed: [], relab_state: 'found', relab_finds: [{ address: '8 Rbsample Road', suburb: 'Mount Rbcargill', since: null }], relab_pick: 0 });
        localStorage.setItem('mockdb', JSON.stringify(s)); }, [seed(), AGENT, odd]);
      await p.goto(PB); await p.waitForTimeout(800);
      const fo = await p.evaluate(async () => (await window.supabase.createClient('x', 'y').rpc('agent_report_follow')).data);
      odd.forEach(([a, want, rel], i) => { const f = fo.find(x => x.id === 'SO' + i);
        expect(f && f.lives.suburb === want, 'the suburb of "' + a + '" is "' + want + '": ' + JSON.stringify(f && f.lives));
        if (rel) expect(f && (rel === '2/12 Rbsample Rd' ? f.lives.other === null : f.lives.other === rel + ', Rbmosgiel'), '"' + a + '" and Relab\'s "' + rel + '": ' + (rel === '2/12 Rbsample Rd' ? 'one home' : 'two homes') + ': ' + JSON.stringify(f && f.lives)); });
      const fr = fo.find(x => x.id === 'SOR');
      expect(fr && fr.lives.suburb === 'Mt Rbcargill', 'Relab\'s "Mount Rbcargill" is the library\'s "Mt Rbcargill": ' + JSON.stringify(fr && fr.lives));
      await ctx.close();
    }

    // (third review) the Next step editor on a trail step: only the day moved keeps it the trail's (ticked, the week check follows); new
    // words make it Tim's own step ("I've connected" leaves it open; ticked, no week check follows)
    {
      const { ctx, p } = await mk(390, 'light');
      await p.goto(PB);
      await p.evaluate(([s, ag]) => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([ag])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: ag } }));
        s.crm_tasks.push({ id: 'T4', title: 'Call Lee', due_at: new Date(Date.now() + 864e5).toISOString(), done_at: null, contact_id: 'C4', property_id: null, lead_id: 'L4', source: 'report_trail:1', created_at: new Date().toISOString(), updated_at: new Date().toISOString() });
        localStorage.setItem('mockdb', JSON.stringify(s)); }, [seed(), AGENT]);
      const day = n => new Date(Date.now() + n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
      const editStep = async (lid, title, due) => {
        await p.goto(PB + 'leads/' + lid); await p.waitForSelector('.ld-next [data-adder]');
        await plus(p, '#ldStepFold'); if (title != null) await p.fill('#ldStepT', title); await p.fill('#ldStepD', due);
        const was = await p.evaluate(l => JSON.stringify(JSON.parse(localStorage.getItem('mockdb')).crm_tasks.find(x => x.lead_id === l && !x.done_at)), lid);
        await p.click('#ldStepSave');
        await p.waitForFunction(([l, w]) => JSON.stringify(JSON.parse(localStorage.getItem('mockdb')).crm_tasks.find(x => x.lead_id === l && !x.done_at)) !== w, [lid, was]);
        await p.waitForTimeout(600);
      };
      // only the day moved: still the trail's, and ticking it makes the week check
      await editStep('L3', null, day(3));
      let d = await db(p), t3 = d.crm_tasks.find(x => x.id === 'T3');
      expect(t3.source === 'report_trail:1' && t3.title === 'Call Kim' && t3.due_at.slice(0, 10) >= day(2), 'only the day moved: still the trail\'s step: ' + JSON.stringify(t3));
      await p.click('#ldStepDone'); await p.waitForFunction(() => /Ticked off/.test(document.body.innerText)); await p.waitForTimeout(400);
      d = await db(p);
      expect(d.crm_tasks.some(x => x.lead_id === 'L3' && !x.done_at && x.source === 'report_trail:7' && x.title === 'Week check: call Kim'), 'only the day moved, then ticked: the trail carries on with the week check');
      // new words, then "I've connected": his step stays open
      await editStep('L1', 'Rbown: ring about the open home', day(2));
      d = await db(p); const t1 = d.crm_tasks.find(x => x.id === 'T1');
      expect(t1.source === 'lead' && t1.title === 'Rbown: ring about the open home', 'new words: Tim\'s own step now: ' + JSON.stringify(t1));
      await p.click('#pfConnect'); await p.waitForTimeout(1200);
      d = await db(p);
      expect(d.crm_tasks.some(x => x.id === 'T1' && !x.done_at) && d.crm_tasks.filter(x => x.lead_id === 'L1').length === 1, 'new words, then "I\'ve connected": his step stays open, nothing made');
      // new words, then ticked: no week check
      await editStep('L4', 'Rbown: send the Mosgiel numbers', day(1));
      await p.click('#ldStepDone'); await p.waitForFunction(() => /Ticked off/.test(document.body.innerText)); await p.waitForTimeout(400);
      d = await db(p);
      expect(!d.crm_tasks.some(x => x.lead_id === 'L4' && !x.done_at) && d.crm_tasks.filter(x => x.lead_id === 'L4').length === 1, 'new words, then ticked: no week check follows');
      expect(!(await side(p)), 'the lead page after the step changes, no sideways scroll at 390');
      await ctx.close();
    }
  } catch (e) { errs.push('crashed: ' + e.stack); }
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})();
