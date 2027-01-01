// Share, update and withdraw a sent appraisal (Tim, December 2026; onboarding/APPRAISAL-SHARING-PLAN.md; migration 092).
//   Checked here, on the pages themselves, with the database's rules in the mock (every cell of the plan's table is checked against the
//   real functions by tests/appraisal-sharing-rollback.sql):
//   1. a seller shares with one named person: the card, the form, the refusals in plain words, the emails, "Who it has been shared with" for every
//      owner, stopping; the draft agreement offered to a lawyer; nothing shared twice.
//   2. the shared person: the sealed copy, whose it is, their name on every printed page, and none of the seller's things; anyone else
//      with the link; "Anything you'd like changed?"; Tim's Needs you, his card, sharing for a seller, stopping, an email that failed.
//   3. an updated version: "What's changed" first for everyone, the shares ticked, the one unticked keeps version 1, the earlier version.
//   4. withdrawing: the screen, the agreement taken back, the notice, the ask, the signed agreement's one exception, and a new version.
//   390 px, light and dark. Invented data only (every email at example.com); nothing is sent to anyone.
//   SHOTS=<folder> takes the pictures of each new screen, light and dark, at twice the size.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process'), os = require('os');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', OB = PK + '/onboarding/';
const errs = [], asked = []; const expect = (c, m) => { if (!c) errs.push(m); };
const AV = '11111111-aaaa-4aaa-8aaa-000000000092', P1 = '22222222-bbbb-4bbb-8bbb-000000000092', ADDR = '22 Sample Street, Sampleton';
const TIM = 'agent-test@example.com', JO = 'jo.bennett@example.com', KIT = 'kit.bennett@example.com', SAM = 'sam@samplelaw.example.com', ACC = 'ash@sums.example.com', EVE = 'someone.else@example.com';
const AG1 = '55555555-eeee-4eee-8eee-000000000091', AG2 = '55555555-eeee-4eee-8eee-000000000092';
const at0 = '2027-01-13T20:20:00Z';   // 9:20 am on 14 January here
const person = (n, name, email, role) => ({ id: '44444444-dddd-4ddd-8ddd-0000000000' + n, property_id: P1, position: +n % 10, legal_name: name, pref_name: '', email, phone: '', user_id: null, source: 'agreement', name_from: 'agreement', role: role || 'owner', created_at: at0, updated_at: at0 });
const SEED = () => ({ properties: [{ id: P1, address: ADDR, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: at0, cycle_at: null, created_at: at0, updated_at: at0 }],
  property_people: [person('91', 'Jo Bennett', JO), person('92', 'Kit Bennett', KIT)],
  agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], property_fact_values: [], property_profile: [], lawyer_links: [], signatures: [],
  appraisal_views: [{ id: AV, property_id: P1, title: 'Your appraisal', address: ADDR, prepared_for: 'Jo and Kit', prepared_on: '2027-01-14', status: 'draft', created_by: TIM, created_at: at0, updated_at: at0, setup: { v: 1, suburb: 'Sampleton' }, kind: 'standard', private_notes: 'PRIVATE-NOTE',
    fields: { ranges: [{ key: 'A', option: 'Your home', low: 720000, high: 760000 }], method: { name: 'Deadline sale', key: 'deadline' } },
    sections: [{ type: 'para', text: 'Thank you for having me through your home.' }, { type: 'plans', items: [{ key: 'premium', name: 'Premium', price: 5800, rec: true }, { key: 'custom', name: 'Build your own' }] }, { type: 'heading', text: 'The price estimate' }, { type: 'opinion' }, { type: 'closer', start: '2027-02-14' }] }],
  appraisal_comps: [], appraisal_media: [], storage_objects: {}, suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] });

(async () => {
  const b = await chromium.launch();
  const SH = process.env.SHOTS || '';
  const mk = async (scheme, dsf) => {
    const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, colorScheme: scheme, hasTouch: true, isMobile: true, deviceScaleFactor: dsf || 1 }); ctx.setDefaultTimeout(10000); await require('./both-pages.js')(ctx);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(OB + '**', r => r.fulfill({ contentType: 'text/html', body: html }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message));
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|row-level security|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    p.on('dialog', d => { asked.push(d.message()); d.accept(); });
    return p;
  };
  const p = await mk('light', SH ? 2 : 1); if (SH) fs.mkdirSync(SH, { recursive: true });
  const wait = ms => p.waitForTimeout(ms || 500), at = t => p.clock.setFixedTime(new Date(t));
  const as = email => p.evaluate(([em, tim]) => { localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'u-' + em, email: em } })); }, [email, TIM]);
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const edit = f => p.evaluate(s => { const d = JSON.parse(localStorage.getItem('mockdb')); (new Function('d', s))(d); localStorage.setItem('mockdb', JSON.stringify(d)); }, f);
  const mails = async () => (await p.evaluate(() => JSON.parse(localStorage.getItem('apMail') || '[]'))), clearMails = () => p.evaluate(() => localStorage.removeItem('apMail'));
  const txt = s => p.$eval(s, e => e.innerText.replace(/\s+/g, ' ').trim()).catch(() => '');
  const has = s => p.$(s).then(x => !!x);
  const note = id => p.evaluate(i => { const n = document.getElementById('bn-' + i); return n && !n.hidden ? n.textContent.trim() : ''; }, id);
  const rpc = (fn, args) => p.evaluate(async ([f, a]) => { const r = await window.supabase.createClient().rpc(f, a); return r.error ? { err: r.error.message } : { data: r.data }; }, [fn, args]);
  const seller = async (email, q) => { await as(email); await p.goto(OB + '?appraisal=' + AV + (q || '')); await wait(1100); };
  const portal = async (to, ms) => { await as(TIM); await p.goto(PB + (to || '')); await wait(ms || 1200); };
  // each new screen: no sideways scroll, every button at least 44 px (inline links apart), and its picture when asked
  const look = async (name, sel, o) => { o = o || {};
    expect(!(await p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth)), name + ': no sideways scroll');
    const small = await p.evaluate(s => [...document.querySelectorAll(s)].flatMap(r => [...r.querySelectorAll('button:not(.link):not(.qm):not(.rowgo), a.btn:not(.link), .ichip, label.choice')]).filter(e => !e.closest('#apvDoc') && e.getClientRects().length && e.getBoundingClientRect().height < 43.5).map(e => e.textContent.trim().slice(0, 30) + ' ' + Math.round(e.getBoundingClientRect().height)), sel || 'main');
    expect(!small.length, name + ': taps under 44 px: ' + small.join(', '));
    expect(!/—|–|undefined|null|NaN|\[object/.test(await txt(sel || 'main')), name + ': a dash or a slip in the words');
    if (!SH) return;
    for (const scheme of ['light', 'dark']) { await p.emulateMedia({ colorScheme: scheme });
      const el = await p.$(o.at || sel || 'main'); if (el) await el.evaluate((e, block) => { e.scrollIntoView({ block: block || 'start' }); if (!block) window.scrollBy(0, -125); }, o.block); if (o.full) await p.evaluate(() => window.scrollTo(0, 0)); await wait(250);
      await p.screenshot({ path: path.join(SH, `sharing-${name}-${scheme}.png`), fullPage: !!o.full }); }
    await p.emulateMedia({ colorScheme: 'light' }); };

  // ── 1. a seller shares it ──
  await p.goto(PB); await at(at0); await p.evaluate(s => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); }, SEED()); await as(TIM); await p.goto(PB); await wait(900);
  const sent = await rpc('agent_appraisal_send', { p_id: AV, p_recipients: [JO, KIT], p_subject: 'Your appraisal', p_body: 'Hello [the appraisal link]', p_extras: { book: 2 } });
  expect(sent.data && sent.data.version === 1 && !(await db()).appraisal_snapshots[0].content.whats_changed, 'version 1 sent, with no "What\'s changed": ' + JSON.stringify(sent));
  const S1 = sent.data.snapshot_id;
  await at('2027-01-14T20:00:00Z'); await seller(JO);
  expect(/Want advice from someone you trust\? Share this appraisal with your lawyer, accountant or a family member\. Only the person you name can open it\./.test(await txt('#apvShare')), 'the card: ' + await txt('#apvShare'));
  expect(await p.evaluate(() => { const y = i => document.querySelector(i).getBoundingClientRect().top; return y('#apvDoc') < y('#apvShare'); }), 'near the foot, under the appraisal');
  expect(!(await has('#apvShares')) && !(await has('#apvProceed')) && await has('#apvDoc [data-pri-open]') && await has('#aplPack [data-tick]'), 'the seller\'s own page is as it was');
  await look('01-seller-card', '#apvShare');
  await p.click('#apvShareGo'); await wait();
  expect(/anyone except another real estate agent/.test(await txt('#apvShare')) && !(await has('#apsAg')) && !(await has('[name=apsFor]')), 'the form: not an agent, no agreement to send yet');
  const press = async () => { await p.click('#apsGo'); await wait(500); return note('apsGo'); };
  expect(await press() === 'Add their full name.', 'no name');
  await p.fill('#apsName', 'Sam Taylor'); expect(await press() === 'Choose who they are.', 'no kind');
  expect(await txt('#apsGo') === 'Share with Sam' && /Sam will see: The appraisal, campaign plan and marketing costs, just as Tim sent them on 14 January\. Sam won't see: Your answers to Tim's questions, or anything else of yours\./.test(await txt('#apvShare')), 'who sees what: ' + await txt('#apvShare'));
  const pickAs = v => p.click(`.ichip:has(input[name=apsAs][value="${v}"])`);
  await pickAs('Lawyer'); await p.fill('#apsEmail', 'sam@'); expect(/Check their email/.test(await press()), 'a bad email');
  await p.fill('#apsEmail', KIT); expect(/^Not shared\. That email belongs to an owner here, so there's no need to share it/.test(await press()), 'an owner\'s email: ' + await note('apsGo'));
  await p.fill('#apsEmail', 'tim@mcguire.co.nz'); expect(/Tim's own email/.test(await press()), 'Tim\'s email: ' + await note('apsGo'));
  await p.fill('#apsNote', 'See https://x.example'); await p.fill('#apsEmail', SAM); expect(/Leave web links out/.test(await press()), 'a link in the note');
  await p.fill('#apsNote', 'Could you look over the marketing costs?'); await p.fill('#apsFirm', 'Sample Law');
  await look('02-share-form', '#apvShare');
  expect(!((await db()).named_shares || []).length, 'nothing shared by a refusal'); await clearMails();
  await press(); await wait(700);
  let d = await db(), n = d.named_shares[0];
  expect(d.named_shares.length === 1 && n.copies.length === 1 && n.copies[0] === S1 && n.person_email === SAM && n.shared_by_email === JO, 'one share, of this copy: ' + JSON.stringify(n));
  expect(/Shared\. We've emailed Sam a link\. It stays open until 14 February\./.test(await txt('#apvShareSaid')), 'what it said: ' + await txt('#apvShareSaid'));
  expect(/Who it has been shared with Sam Taylor Your lawyer, Sample Law Shared today, 9:00am Not opened yet Open until 14 February Stop sharing/.test(await txt('#apvShare')), 'the list: ' + await txt('#apvShare'));
  let m = await mails();
  expect(m.length === 3 && m[0].to === 'tim' && /Jo Bennett shared the appraisal with Sam Taylor/.test(m[0].subject) && m.find(x => x.to === SAM).label === 'Open the appraisal' && /"Could you look over the marketing costs\?"/.test(m.find(x => x.to === SAM).body) && !!m.find(x => x.to === JO), 'three emails: ' + JSON.stringify(m.map(x => [x.to, x.subject])));
  expect(!/760|720|dollars|\$/.test(JSON.stringify(m)), 'no price in any of them');
  const link = d.person_links.find(l => l.source === 'named_share'), who = link && d.crm_contacts.find(c => c.id === link.contact_id);
  expect(who && who.marketing_consent === 'unknown' && !who.legal_name && d.crm_relationships.some(r => r.to_contact_id === who.id && r.relationship === 'lawyer'), 'into People once, beside Jo, not for marketing: ' + JSON.stringify(who));
  // the other owner sees the list too, and may stop it; sharing with the same person again is refused in words
  await seller(KIT); await p.evaluate(() => document.querySelector('.apv-next button').click()); await wait(500); expect(await has('.ask-ov .ask-q'), 'an owner is asked the questions between the pages (128)'); await p.keyboard.press('Escape'); await wait(300); expect(/Sam Taylor Jo's lawyer/.test(await txt('#apvShares')) && /Every owner Tim sent this to can see this list/.test(await txt('#apvShare')), 'Kit sees who can see it: ' + await txt('#apvShares'));
  await p.click('#apvShareGo'); await wait(300); await p.fill('#apsName', 'Sam Taylor'); await pickAs('Lawyer'); await p.fill('#apsEmail', SAM); expect(/Sam Taylor can already open this, until 14 February/.test(await press()), 'twice: ' + await note('apsGo'));
  await p.click('#apsCancel'); await wait(500); expect(await has('#apvShares'), 'Cancel goes back');

  // ── 2. the person it is shared with ──
  await seller(EVE); const none = await txt('#main'); expect(/^This appraisal isn't here/.test(none) && !/Jo|Sample Street|Sam|Tim sent it to Sam/.test(none.replace(EVE, '')), 'someone else with the link learns nothing: ' + none); await look('04-not-yours');
  await p.goto(OB + '?appraisal=77777777-aaaa-4aaa-8aaa-000000000000'); await wait(900); expect(await txt('#main') === none, 'the same words as for a link to nothing');
  await clearMails(); await at('2027-01-15T01:00:00Z'); await seller(SAM);
  expect(await txt('#apvSharedTop') === 'Shared with Sam Taylor by Jo Bennett. Read only. Confidential to Sam. Open until 14 February.', 'whose it is: ' + await txt('#apvSharedTop'));
  expect(/\$720,000 to \$760,000/.test(await txt('#apvDoc')) && /Sealed .* Version 1/.test(await txt('.apv-seal')), 'the sealed copy itself');
  for (const s of ['#apvProceed', '#apvNext', '#apvShare', '#apvMyPlan', '#apvBuild', '[data-pri-open]', '.qa-box', '#apvEarlier']) expect(!(await has(s)), 'the shared person never gets ' + s);
  expect(/Questions\? .*or reply to the email\./.test(await txt('#apvReach')), 'how to reach Tim'); await look('05-shared-page', 'main', { at: '#apvSharedTop' });
  { const vis = await rpc('vendor_appraisals_mine', {}); expect(vis.data.length === 1 && vis.data[0].shared_by === 'Jo Bennett', 'their list'); }
  for (const [f, a] of [['vendor_appraisal_proceed', {}], ['vendor_appraisal_shares', {}], ['vendor_priorities_read', {}], ['vendor_appraisal_plan_save', { p_plan: { sel: { a: 1 }, total: 1 } }], ['vendor_appraisal_share', { p_name: 'X Y', p_email: 'x@example.com', p_as: 'Family' }]]) expect(/^Not found/.test((await rpc(f, Object.assign({ p_snapshot: S1 }, a))).err || ''), 'refused to a shared person: ' + f);
  // printed: their name at the top of every page
  await p.evaluate(() => { for (let i = 0; i < 90; i++) document.querySelector('#apvDoc').insertAdjacentHTML('beforeend', '<p>A line of the appraisal to fill the pages.</p>'); });
  { const f = path.join(os.tmpdir(), 'ap-share-' + process.pid + '.pdf'); fs.writeFileSync(f, await p.pdf({ format: 'A4', printBackground: true })); let pages = null; try { pages = execFileSync('pdftotext', ['-layout', f, '-']).toString().split('\f').filter(x => x.trim()); } catch (_) { } fs.unlinkSync(f);
    if (pages) expect(pages.length > 2 && pages.every(x => /Confidential to Sam Taylor\. Shared by Jo Bennett\. Read only\./.test(x)), 'their name on every printed page: ' + pages.length + ' pages, ' + pages.filter(x => /Confidential to Sam/.test(x)).length + ' named');
    else expect(await p.evaluate(() => !!document.querySelector('.ap-conf thead')), 'the heading row (no pdftotext here to read the pages)'); }
  // "Anything you'd like changed?"
  await at('2027-01-15T01:05:00Z'); await seller(SAM); await p.click('#apvChangeGo'); await wait(200); expect(/Type what you'd like changed/.test(await note('apvChangeGo')), 'nothing typed');
  await p.fill('#apvChangeText', 'Please check the floor area on page two.\nIt may be 142 square metres.'); await look('08-change-box', '#apvChange'); await clearMails(); await p.click('#apvChangeGo'); await wait(700);
  expect(/Sent today, 2:05pm\. Tim will reply, or send an updated appraisal\./.test(await txt('#apvAskedList')) && /floor area/.test(await txt('#apvAskedList')), 'after: ' + await txt('#apvAskedList')); await look('08b-change-sent', '#apvChange');
  m = await mails(); expect(m.length === 2 && m[0].to === 'tim' && /Sam Taylor asked for changes/.test(m[0].subject) && m[1].to === JO, 'to Tim and to Jo: ' + JSON.stringify(m.map(x => [x.to, x.subject])));
  await seller(SAM); expect(/floor area/.test(await txt('#apvAskedList')), 'still there next time');
  await seller(JO); expect(/Opened today, 2:00pm/.test(await txt('#apvShares')), 'Jo sees it was opened: ' + await txt('#apvShares')); await look('06-who-can-see', '#apvShare');

  // Tim: Needs you, the card, sharing for a seller
  await portal('', 1800); let nd = await txt('#pHome .ph-feed');
  expect(/Jo Bennett shared the appraisal with Sam Taylor \(lawyer, Sample Law\)/.test(nd) && /Sam Taylor, Jo's lawyer opened it/.test(nd) && /Sam Taylor asked for changes/.test(nd) && /Please check the floor area/.test(nd) && /Make an updated version/.test(nd) && /Reply by email/.test(nd), 'Needs you: ' + nd);
  expect(/opened it/.test(await txt('#pNewsList')) && /asked for changes/.test(await txt('#pNeeds')), 'an open is News, an ask for changes needs him'); await look('09-needs-you', '#pHome .ph-feed');
  await portal('appraisals/' + AV, 1600); let card = await txt('#apSent');
  expect(/Sam Taylor, Jo's lawyer \(Sample Law\): opened once, last .*Open until 14 February/.test(card) && /Jo Bennett: opened (2|3) times/.test(card) && /Sam Taylor asked for changes/.test(card), 'the card: ' + card);
  expect(await p.$eval('[data-apchange] a', a => a.href).then(h => h.startsWith('mailto:sam%40samplelaw')), 'reply by email'); await look('07-tim-card', '#apSent', { at: '#apVisits', block: 'center' });
  await p.click('#apShareFor'); await wait(300); expect(await p.$$eval('[name=apsFor]', l => l.length) === 2, 'for which seller');
  await p.fill('#apsName', 'Ash Sums'); await pickAs('Accountant'); await p.fill('#apsEmail', ACC); expect(await press() === 'Choose who it is for.', 'which seller first');
  await p.click('.ichip:has(input[name=apsFor][value="1"])'); await look('07b-tim-share-for', '#apShareBox'); await clearMails(); await p.evaluate(() => localStorage.setItem('mockShareMailFail', '1')); await press(); await wait(1500);
  expect(/Ash can open it now, until 14 February, but the email didn't go/.test(await txt('#apShareSaid')) && /The email to Ash Sums with their link didn't go: smtp down/.test(await txt('#apSent')), 'an email that failed, said: ' + await txt('#apShareSaid'));
  await portal('', 1600); expect(/An email about sharing didn't go/.test(await txt('#pNeeds')), 'and on Needs you');
  await p.evaluate(() => localStorage.removeItem('mockShareMailFail')); await portal('appraisals/' + AV, 1500); const ashMail = (await db()).appraisal_share_mail.find(x => x.to_email === ACC).id;
  await p.click(`[data-apsmailgo="${ashMail}"]`); await wait(1500); m = await mails(); expect(m.length === 1 && m[0].to === ACC && !(await db()).appraisal_events.some(e => e.kind === 'shared' && e.detail.name === 'Ash Sums' && !e.notified_at), 'sent again, and Tim isn\'t emailed about his own');
  expect(/You shared the appraisal with Ash Sums \(accountant\) for Kit/.test(await txt('#apEvents')), 'what happened: ' + await txt('#apEvents'));
  // stopped by an owner: closed at once, for good, and the same words as any other link
  await seller(ACC); expect(await has('#apvSharedTop'), 'Ash opens it'); await seller(JO); const ash = (await db()).named_shares.find(x => x.person_email === ACC).id;
  await p.click(`[data-sharestop="${ash}"]`); await wait(700); expect(/Stop Ash seeing this appraisal/.test(asked[asked.length - 1]) && /Ash Sums Kit's accountant .*Stopped by you/.test(await txt('#apvShares')), 'stopped: ' + await txt('#apvShares')); await look('06b-stopped', '#apvShare');
  await seller(ACC); expect(/^This appraisal isn't here/.test(await txt('#main')), 'closed to Ash');
  // a former owner's share dies with them; run out: closed at midnight here after the 30th day
  await edit(`d.property_people.find(x=>x.email==='${JO}').role='former'`); await seller(SAM); expect(/^This appraisal isn't here/.test(await txt('#main')), 'Jo is former: Sam\'s goes too');
  await edit(`d.property_people.find(x=>x.email==='${JO}').role='owner'`); await at('2027-02-14T10:59:00Z'); await seller(SAM); expect(await has('#apvSharedTop'), 'open to the end of 14 February'); await at('2027-02-14T11:00:00Z'); await seller(SAM); expect(/^This appraisal isn't here/.test(await txt('#main')), 'closed at midnight');

  // ── 3. an updated version ──
  await at('2027-01-15T20:00:00Z'); await as(TIM); await p.goto(PB); await wait(600);
  await seller(KIT); await p.click('#apvShareGo'); await wait(300); await p.fill('#apsName', 'Lee Kin'); await pickAs('Family'); await p.fill('#apsEmail', 'lee@example.com'); await press(); await wait(600);
  await portal('appraisals/' + AV, 1500); await p.click('[data-apchnew]'); await wait(1800); const v2 = (await db()).appraisal_views.find(v => v.status === 'draft').id;
  await portal('appraisals/' + v2 + '/send', 1500);
  expect(await p.$$eval('#apSendShares input', l => l.map(x => x.checked).join()) === 'true,true' && !(await txt('#apSendShares')).includes('Ash'), 'the live shares, ticked: ' + await txt('#apSendShares'));
  // someone both owners share with is one person: unticking either line unticks both
  await edit("const x = d.named_shares.find(n => /sam/i.test(n.person_name)); d.named_shares.push({ ...x, id: 'aaaaaaaa-0000-4000-8000-00000000ffff', shared_by_email: d.named_shares.find(n => /lee/i.test(n.person_name)).shared_by_email });");
  await portal('appraisals/' + v2 + '/send', 1500); { const t = () => p.$$eval('#apSendShares label', l => l.filter(x => /Sam/.test(x.textContent)).map(x => x.querySelector('input').checked).join()), tap = i => p.evaluate(i => [...document.querySelectorAll('#apSendShares label')].filter(x => /Sam/.test(x.textContent))[i].click(), i);
    const a = await t(); await tap(0); const b = await t(); await tap(1); expect([a, b, await t()].join(' ') === 'true,true false,false true,true', 'one person, two lines: ' + [a, b, await t()].join(' ')); }
  await edit("d.named_shares = d.named_shares.filter(n => n.id !== 'aaaaaaaa-0000-4000-8000-00000000ffff')"); await portal('appraisals/' + v2 + '/send', 1500);
  await p.fill('#apChanged', 'The agent\'s fee is lower.'); await p.evaluate(() => { document.querySelector('#apRead').click(); }); await p.click('#apSendBtn'); await wait(300); expect(/What's changed: fees and commission/.test(await note('apSendBtn')), 'the fee stays out: ' + await note('apSendBtn'));
  await p.fill('#apChanged', 'I have corrected the floor area to 142 square metres, and added last week\'s sale in Example Road.');
  await p.evaluate(() => { const x = [...document.querySelectorAll('[data-apto]')][1]; x.click(); }); await wait(200); expect(await p.$$eval('#apSendShares input', l => l.map(x => x.checked + '/' + x.disabled).join()) === 'false/true,true/false', 'Kit not chosen: Lee waits too'); await p.evaluate(() => { [...document.querySelectorAll('[data-apto]')][1].click(); }); await wait(200);
  await p.evaluate(() => { const l = [...document.querySelectorAll('#apSendShares label')].find(x => /Lee/.test(x.textContent)); l.click(); }); await look('09b-send-version-2', '#apSendPage', { at: '#apSharesH' });
  await clearMails(); await p.click('#apSendBtn'); await wait(1800); expect(/Sent: version 2/.test(await txt('#apSentNote')) && /can open it too, and has been emailed/.test(await txt('#apSentShares')), 'sent: ' + await txt('#apSentNote') + await note('apSendBtn'));
  m = await mails(); expect(m.length === 2 && m[1].to === SAM && /What's changed: I have corrected the floor area/.test(m[1].body), 'Sam is told: ' + JSON.stringify(m.map(x => x.to)));
  d = await db(); const s1 = d.appraisal_snapshots[0], s2 = d.appraisal_snapshots[1];
  expect(/^I have corrected/.test(s2.content.whats_changed) && d.named_shares.find(x => x.person_email === SAM).copies.join() === s1.id + ',' + s2.id && d.named_shares.find(x => x.person_email === 'lee@example.com').copies.join() === s1.id && d.named_shares.find(x => x.person_email === SAM).expires_at === n.expires_at, 'sealed in version 2; Sam has both, Lee the first; the days not restarted');
  expect((await rpc('agent_appraisal_seal_check', { p_snapshot: s1.id })).data.ok, 'version 1\'s seal still matches');
  for (const [em, nm] of [[JO, 'the seller'], [SAM, 'the shared person']]) { await seller(em);
    expect(/Version 2\. Updated by Tim McGuire/.test(await txt('#apvSentLine')) && /What's changed I have corrected the floor area/.test(await txt('#apvChanged')) && await p.evaluate(() => document.querySelector('#apvChanged').getBoundingClientRect().top < document.querySelector('#apvDoc').getBoundingClientRect().top), nm + ' sees what changed first');
    expect(/Earlier version Version 1 Sealed 14 Jan(uary)?\. Kept exactly as it was sent\./.test(await txt('#apvEarlier')), nm + '\'s earlier version: ' + await txt('#apvEarlier')); }
  await look('10-whats-changed', 'main', { at: '#apvSharedTop' }); await look('10b-earlier-version', '#apvEarlier', { block: 'center' });
  await p.click('[data-apearlier="1"]'); await wait(900); expect(/Version 1/.test(await txt('.apv-seal')) && !(await has('#apvChanged')) && await has('#apvNewer') && await has('#apvSharedTop'), 'version 1 as it was, with the way to the newest');
  await seller('lee@example.com'); expect(/Version 1/.test(await txt('.apv-seal')) && !(await has('#apvNewer')) && !/version 2/i.test(await txt('#main')), 'Lee keeps version 1, and isn\'t told of another'); await seller('lee@example.com', '&v=2'); expect(/^This appraisal isn't here/.test(await txt('#main')), 'nor can Lee open it by its number');
  await seller(JO, '&v=1'); expect(!(await has('#apvShare')) && await has('#apvNewer'), 'an old version isn\'t the one to share');
  // Lee, left on version 1: both lists say so; shared again, this copy goes on the share they have, for another 30 days, and they are emailed
  const row = (l, who) => p.$$eval(l, (x, w) => (x.map(e => e.innerText.replace(/\s+/g, ' ').trim()).find(s => s.includes(w)) || ''), who), dayOff = async () => (await db()).named_shares.find(x => x.person_email === 'lee@example.com');
  await seller(JO); expect(/Can open version 1 until 15 February, not this one\. To give Lee this one, share it with them again\./.test(await row('#apvShares li', 'Lee Kin')) && /Open until 14 February/.test(await row('#apvShares li', 'Sam Taylor')), 'the list is honest about Lee: ' + await txt('#apvShares')); await look('10c-older-version-only', '#apvShare');
  await portal('appraisals/' + s2.appraisal_id, 1500); expect(/Can open version 1 until 15 February, not version 2\. To give Lee the newest, share it with them again\./.test(await row('[data-apshare]', 'Lee Kin')) && /Open until 14 February/.test(await row('[data-apshare]', 'Sam Taylor')), 'and Tim\'s: ' + await row('[data-apshare]', 'Lee Kin')); await look('10d-tim-older-version-only', '#apSent');
  await p.evaluate(() => localStorage.setItem('mockSharesOpenFail', '1')); await portal('appraisals/' + s2.appraisal_id, 1500); expect(/couldn't be checked/.test(await row('[data-apshare]', 'Lee Kin')), 'said when it can\'t be checked: ' + await row('[data-apshare]', 'Lee Kin')); await p.evaluate(() => localStorage.removeItem('mockSharesOpenFail'));
  const leeWas = await dayOff(), nShares = (await db()).named_shares.length; await at('2027-01-20T20:00:00Z'); await seller(KIT); await clearMails(); await p.click('#apvShareGo'); await wait(300); await p.fill('#apsName', 'Lee Kin'); await pickAs('Family'); await p.fill('#apsEmail', 'lee@example.com'); await press(); await wait(700);
  const leeNow = await dayOff(); m = await mails(); expect(/Shared\. We've emailed Lee a link\. It stays open until 20 February\./.test(await txt('#apvShareSaid')) && leeNow.id === leeWas.id && (await db()).named_shares.length === nShares && leeNow.copies.join() === s1.id + ',' + s2.id && leeNow.expires_at > leeWas.expires_at && m.some(x => x.to === 'lee@example.com'), 'shared again: ' + await txt('#apvShareSaid') + JSON.stringify(m.map(x => x.to)));
  expect(/Open until 20 February/.test(await row('#apvShares li', 'Lee Kin')), 'and the list says so: ' + await row('#apvShares li', 'Lee Kin')); await seller('lee@example.com'); expect(/Version 2\./.test(await txt('#apvSentLine')) && /Open until 20 February/.test(await txt('#apvSharedTop')), 'Lee opens version 2: ' + await txt('#apvSharedTop')); await at('2027-01-15T20:00:00Z');
  await portal('appraisals/' + s2.appraisal_id + '/copy', 1300); expect(/What's changed/.test(await txt('#apvChanged')), 'Tim\'s look at it has it too');

  // the draft agreement, offered on the share screen to a lawyer only, by its own link
  const chain = s1.chain_id, perma = v => OB + '?appraisal=' + chain + '&v=' + v;
  await edit(`d.agreements=[{id:'${AG1}',ref:'RB-1',address:'${ADDR}',property_id:'${P1}',status:'countersigned',config:{appr:'done',apprUrl:'${perma(1)}'},answers:{},legal:{},created_at:'${at0}',updated_at:'${at0}',signed_at:'${at0}'},{id:'${AG2}',ref:'RB-2',address:'${ADDR}',property_id:'${P1}',status:'sent',config:{appr:'done',apprUrl:'${perma(2)}'},answers:{},legal:{},created_at:'2027-01-15T20:00:00Z',updated_at:'${at0}'}];
    d.agreement_people=[{id:'${AG1.replace(/^5/, '6')}',agreement_id:'${AG1}',position:1,legal_name:'Kit Bennett',pref_name:'',email:'${KIT}',phone:'',user_id:'u-${KIT}',signed_at:'${at0}'},{id:'${AG2.replace(/^5/, '6')}',agreement_id:'${AG2}',position:1,legal_name:'Jo Bennett',pref_name:'',email:'${JO}',phone:'',user_id:null,signed_at:null}]`);
  await seller(JO); await p.click('#apvShareGo'); await wait(300); await p.fill('#apsName', 'Lou Counsel'); await pickAs('Accountant'); expect(await p.$eval('#apsAgWrap', e => e.hidden), 'the agreement: only to a lawyer');
  await pickAs('Lawyer'); await p.fill('#apsEmail', 'lou@samplelaw.example.com'); expect(!(await p.$eval('#apsAgWrap', e => e.hidden)) && !(await p.$eval('#apsAg', e => e.checked)), 'offered, not ticked'); await p.click('#apsAgWrap'); await look('02b-with-agreement', '#apvShare', { at: '#apsAgWrap', block: 'center' }); await press(); await wait(900);
  d = await db(); expect(d.lawyer_links.length === 1 && d.lawyer_links[0].agreement_id === AG2 && d.lawyer_links[0].email === 'lou@samplelaw.example.com' && d.agreements[1].status === 'parked' && /The draft agreement has gone to them too/.test(await txt('#apvShareSaid')), 'by the lawyer\'s own link: ' + await txt('#apvShareSaid'));

  // ── 4. withdrawing ──
  await rpc('vendor_appraisal_proceed', { p_snapshot: s2.id }); expect((await db()).prelistings.some(l => (l.appraisal || {}).price), 'the fixture\'s copied price');
  await at('2027-02-01T20:00:00Z'); await portal('appraisals/' + s2.appraisal_id, 1500); await p.click('#apSent [data-plink$="/withdraw"]'); await wait(1200);
  expect(/22 Sample Street, Sampleton, version 2, sent 16 January/.test(await txt('#apWdPage')) && await p.$$eval('[data-apwdag]', l => l.length === 1 && l[0].checked) && /Not signed\. Ticked for you, as it carries your fee/.test(await txt('#apWdPage')) && /names version 1 of this appraisal/.test(await txt('#apWdKept')), 'the screen: ' + await txt('#apWdPage'));
  await p.click('#apWdGo'); await wait(200); expect(await note('apWdGo') === 'Choose what has changed.', 'why first');
  await p.click('.ichip:has(input[value="property"])'); expect(/^What I know about the property has changed/.test(await p.inputValue('#apWdMsg')), 'the words follow the reason'); await p.click('.ichip:has(input[value="market"])');
  const MSG = 'The market has moved since I sent this, so I\'d like to give you an up-to-date one. I\'ll be in touch.'; expect(await p.inputValue('#apWdMsg') === MSG, 'the words to start with');
  await p.fill('#apWdPriv', 'Two close sales nearby'); await look('13-withdraw', '#apWdPage', { full: true }); await clearMails(); await p.click('#apWdGo'); await wait(1500);
  expect(/Nobody can open it any more, except the version a signed agreement names\. 5 people have been emailed/.test(await txt('#apWdDone')), 'done: ' + await txt('#apWdDone') + await note('apWdGo')); await look('13b-withdrawn', '#apWdDone');
  m = await mails(); d = await db(); expect(m.length === 5 && m.every(x => x.body.includes(MSG) && !/Two close sales/.test(JSON.stringify(x))), 'told: ' + JSON.stringify(m.map(x => x.to)));
  expect(d.agreements[1].status === 'draft' && !d.agreements[1].config.apprUrl && d.agreements[0].status === 'countersigned' && d.agreements[0].config.apprUrl === perma(1), 'the unsigned one taken back, the signed one untouched');
  expect(!d.prelistings.some(l => (l.appraisal || {}).price) && d.appraisal_withdrawals[0].held.length === 1, 'the copied price is out of Questions before we meet, and kept for Tim');
  await portal('appraisals/' + s2.appraisal_id, 1500); card = await txt('#apSent'); expect(/Withdrawn 2 February: The market\./.test(card) && /Two close sales/.test(card) && !/What they see now/i.test(card) && !(await has('#apShareFor')) && /Taken out of their Questions before we meet: \$720,000 to \$760,000/.test(card), 'Tim\'s card: ' + card); await look('13c-tim-card-withdrawn', '#apSent');
  // everyone sees the notice and nothing else
  for (const [em, q] of [[JO, ''], [JO, '&v=1'], [SAM, ''], ['lee@example.com', ''], [KIT, '&v=2']]) { await seller(em, q); const t = await txt('#main');
    expect(/^This appraisal is no longer available 22 Sample Street, Sampleton The market has moved/.test(t) && /Tim, 2 February/.test(t) && !/\$7|PRIVATE|Two close|142/.test(t) && await has('#apvSalesReport'), 'the notice for ' + em + q + ': ' + t); }
  await seller(JO); await look('14-no-longer-available'); expect(!(await has('#apvSignedWay')), 'Jo hasn\'t signed');
  await clearMails(); await p.click('#apvAskUpdate'); await wait(600); expect(await note('apvAskUpdate') === 'Tim has been asked. He\'ll be in touch.' && /You withdrew the one they had|asked for an updated appraisal/.test((await mails())[0].subject), 'asked');
  await seller(EVE); expect(await txt('#main') === none, 'a stranger still learns nothing');
  // the one exception: Kit signed an agreement naming version 1
  await seller(KIT); expect(/The agreement you signed names version 1/.test(await txt('#apvSignedWay')), 'Kit\'s way to it: ' + await txt('#main')); await look('14b-signed-seller'); await p.click('#apvSignedOpen'); await wait(1000);
  expect(/Tim has withdrawn this appraisal/.test(await txt('#apvSignedNote')) && /\$720,000/.test(await txt('#apvDoc')) && !(await has('#apvProceed')) && !(await has('#apvShare')) && !(await has('[data-pri-open]')), 'version 1, to read only'); await look('14c-signed-version', 'main', { at: '#apvSignedNote' });
  await seller(KIT, '&v=2'); expect(await has('#apvWithdrawn'), 'never version 2');
  await edit(`d.agreements[0].config.apprUrl='See the appraisal I was given'`); await seller(KIT, '&v=1'); expect(await has('#apvWithdrawn'), 'named any other way: closed');
  // Kit's exception is for an agreement signed before the withdrawal: one signed since opens nothing
  await edit(`d.agreements[0].config.apprUrl='${perma(1)}'; d.agreement_people.find(x=>x.agreement_id==='${AG1}').signed_at='2027-02-03T00:00:00Z'`); await seller(KIT); expect(await has('#apvWithdrawn') && !(await has('#apvSignedWay')), 'signed after it was withdrawn: no way in'); await seller(KIT, '&v=1'); expect(await has('#apvWithdrawn'), 'nor by the version\'s own link');
  await edit(`d.agreements[0].config.apprUrl='See the appraisal I was given'; d.agreement_people.find(x=>x.agreement_id==='${AG1}').signed_at='${at0}'`);
  // the agreement taken back: signing in again (which claims a seller's agreements) doesn't bring it back; sent again, it does
  const jo2 = async () => (await db()).agreement_people.find(x => x.agreement_id === AG2).user_id; await as(JO); await p.goto(OB); await wait(1200); expect(!((await rpc('claim_my_agreements')).data || []).includes(AG2) && !(await jo2()), 'a draft isn\'t claimed: ' + await jo2());
  await edit(`d.agreements[1].status='sent'`); await p.goto(OB); await wait(1200); expect(((await rpc('claim_my_agreements')).data || []).includes(AG2) && await jo2() === 'u-' + JO, 'sent again, it is'); await edit(`d.agreements[1].status='draft'; d.agreement_people.find(x=>x.agreement_id==='${AG2}').user_id=null`);
  // his other pages leave it alone
  await portal('', 1700); nd = await txt('#pNeeds'); expect(/Jo Bennett asked for an updated appraisal/.test(nd) && !/expires|expired/.test(nd), 'Needs you after: ' + nd);
  await edit(`d.agreements[0].config.apprUrl='${perma(1)}'`); await portal('appraisals/' + s2.appraisal_id + '/withdraw', 1000); expect(/Already withdrawn/.test(await txt('#main')), 'not twice');
  expect(/isn't the permanent link|That isn/.test((await p.evaluate(async ([id, u]) => { const r = await window.supabase.createClient().from('agreements').update({ config: { appr: 'done', apprUrl: u } }).eq('id', id); return (r.error || {}).message || 'saved'; }, [AG2, perma(2)]))), 'a withdrawn link can\'t go on an agreement');
  // version 3 opens normally for whoever it goes to; the first two stay closed
  await portal('appraisals/' + s2.appraisal_id, 1500); await p.click('#apNewVer'); await wait(1600); const v3 = (await db()).appraisal_views.find(v => v.status === 'draft').id; await portal('appraisals/' + v3 + '/send', 1500);
  expect(/you have withdrawn it since/.test(await txt('#apSendPage')), 'the Send page says so'); await p.fill('#apChanged', 'A new price range for February.'); await p.evaluate(() => { [...document.querySelectorAll('#apSendShares label')].filter(x => !/Sam/.test(x.textContent)).forEach(x => x.click()); document.querySelector('#apRead').click(); }); await p.click('#apSendBtn'); await wait(1800);
  await seller(JO); expect(/Version 3/.test(await txt('#apvSentLine')) && !(await has('#apvEarlier')) && await has('#apvShare'), 'version 3, with no way back to a withdrawn one: ' + await txt('#main').then(t => t.slice(0, 200))); await seller(SAM); expect(await has('#apvSharedTop') && /Version 3/.test(await txt('#apvSentLine')), 'Sam too');
  await seller('lee@example.com'); expect(await has('#apvWithdrawn') && await has('#apvAskUpdate') && !/updated one since/.test(await txt('#main')), 'Lee: the notice, and no word of version 3'); await seller(JO, '&v=2'); expect(await has('#apvWdNewest'), 'an old link leads to the newest');
  await portal('appraisals/' + v3, 1500); expect(/Version 3 What they see now/i.test(await txt('#apSent')) && await has('#apShareFor'), 'Tim\'s card, open again');

  await b.close();
  console.log(JSON.stringify({ pictures: SH ? fs.readdirSync(SH).filter(f => /^sharing-/.test(f)).length : 0, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})().catch(e => { console.log(JSON.stringify({ errs: errs.concat(String(e && e.stack || e)) }, null, 1)); process.exit(1); });
