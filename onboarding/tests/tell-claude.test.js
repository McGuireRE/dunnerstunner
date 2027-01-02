// Tell Claude, Tim's side (src/claude-ui.js, 111, TELL-CLAUDE-PLAN.md): Home's cards, the marks on a person's and a property's page, the page "Claude",
// approving the connection, and the photo link, at 390 px in light and dark. Made-up people. The database's own rules: tell-claude-rollback.sql.
const K = require('./diary-kit.js'), { ID } = K, crypto = require('crypto');
const FID = n => `aaaaaaaa-0000-4000-8000-0000000000${String(n).padStart(2, '0')}`;
function seed(o) {
  const s = K.seed(), now = Date.now(), at = m => new Date(now - m * 1000).toISOString(), day = new Date(now + 5 * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' }), today = new Date(now).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
  const ari = { kind: 'person', id: ID.ARI, name: 'Ari <b>Example</b>' }, jo = { kind: 'person', id: ID.JO, name: 'Jo Sample' }, lead = { kind: 'lead', id: ID.LEAD, name: 'Wattle Bay' }, home = { kind: 'property', id: ID.P12, name: '12 Example Street, Testville' };
  const f = (n, kind, state, words, about, detail, made) => ({ id: FID(n), at: at(100 - n), kind, state, words, about, detail: detail || {}, made: made || {}, settled_at: null, settled_by: null });
  s.crm_contact_methods = [{ id: 'M1', contact_id: ID.ARI, kind: 'mobile', value: '021 555 0142', value_norm: '+64215550142', is_primary: true, created_at: at(9e5) }, { id: 'M2', contact_id: ID.ARI, kind: 'phone', value: '021 555 0199', value_norm: '+64215550199', created_at: at(9e5) }];
  s.crm_tasks = [{ id: 'T1', lead_id: ID.LEAD, contact_id: ID.ARI, title: 'Ring about Wattle Bay', due_at: day + 'T00:00:00Z', done_at: null, created_at: at(50) }];
  s.claude = Object.assign({ conn: { on_at: at(86400), last_used_at: at(60), off_at: null }, filings: [f(1, 'note', 'in', 'Roof redone.\n<img src=x onerror=alert(1)>', [jo, home]), f(2, 'step', 'in', 'Ring about Wattle Bay', [ari, lead], { title: 'Ring about Wattle Bay', due_on: day, lead: ID.LEAD }, { task: 'T1' }),
    f(3, 'entry', 'waiting', 'They want to be closer to family.', [ari, lead], { how: 'call', on: today }), f(4, 'ask', 'waiting', 'Remove 021 555 0199 from Ari Example?', [ari], { what: 'remove_contact', method: 'M2', person: ID.ARI }),
    f(5, 'ask', 'waiting', 'Hi Ari, is Tuesday & 10am good?', [ari], { what: 'message', how: 'text', person: ID.ARI }), f(6, 'ask', 'waiting', 'Change it for Jo Sample?', [jo], { what: 'change_contact', signin: true, method: 'M9', new_value: 'x@example.com' }), f(7, 'entry', 'waiting', 'Not one to keep.', [jo], { how: 'meeting', on: today })] }, (o || {}).claude);
  if (o && o.step) s.claude.filings.push(f(8, 'ask', 'waiting', 'Send the letter', [ari, lead], { what: 'change_step', lead: ID.LEAD, title: 'Send the letter', due_on: day, was: { title: 'Ring about <b>Wattle</b> Bay', due_on: day } }));
  if (o && o.none) delete s.claude; return s;
}
(async () => {
  const errs = [], out = {}, expect = (c, m) => { if (!c) errs.push(m); }, b = await K.chromium.launch();
  for (const scheme of ['light', 'dark']) {
    const k = await K.kit(b, errs, { scheme }), p = k.p; let sent = null; await k.ctx.route('https://claude.ai/**', r => { sent = r.request().url(); return r.fulfill({ contentType: 'text/html', body: 'claude' }); });
    const row = n => `[data-cl="${FID(n)}"]`, cl = async () => (await k.db()).claude, st = async n => (await cl()).filings.find(x => x.id === FID(n)).state;
    const fine = async w => { expect(!(await k.side()), scheme + ': sideways scroll: ' + w); expect(!/\u2014/.test(await p.evaluate(() => document.getElementById('main').innerText)), w + ': an em dash'); };
    await k.signIn(seed()); await k.go('', 1800);
    // Home
    let t = await k.text('#pClaude'); expect(/From Claude today/.test(t) && /Note Roof redone\./.test(t) && /Next step/.test(t) && /Ari <b>Example<\/b> and Jo Sample/.test(t), 'today: ' + t); expect(await p.locator('#pClaude img').count() === 0, 'words are never drawn as a page');
    t = await k.text('#pClaudeW'); expect(/Diary entry to check Phone call with Ari <b>Example<\/b>/.test(t) && /Remove 021 555 0199/.test(t) && /To Ari .*, 021 555 0142/.test(t), 'waiting: ' + t);
    expect(await k.text('.ph-seg [data-phn]') === '5', 'the count has Claude\'s in it: ' + await k.text('.ph-seg [data-phn]')); expect(!(await p.locator('#pNeeds > .okc').isVisible().catch(() => false)), 'it never says nothing is waiting while something is');
    expect(await p.locator(row(4) + ' a[href*="people/' + ID.ARI + '"]').count() === 1, 'a removal says whose it is, with a link to them'); await fine('Home'); await k.shot('claude_home');
    expect(await p.getAttribute(row(5) + ' [data-clsend]', 'href') === 'sms:+64215550142?&body=' + encodeURIComponent('Hi Ari, is Tuesday & 10am good?'), 'his own text, ready to send');
    // undo, put back
    await p.click(row(1) + ' [data-clundo]'); await k.wait(400); expect(await st(1) === 'undone' && /Undone Put back/.test(await k.text(row(1))), 'undone'); await p.click(row(1) + ' [data-clback]'); await k.wait(400); expect(await st(1) === 'in' && await p.locator(row(1) + ' [data-clundo]').count() === 1, 'put back');
    // change an entry: another tap on the page never loses it, and leaving asks
    await p.click(row(3) + ' [data-cledit]'); await p.fill(row(3) + ' textarea', 'They want to be closer to family by March.'); await p.click(row(4) + ' [data-clyes]'); await k.wait(500);
    expect(await st(4) === 'done' && (await k.db()).crm_contact_methods.length === 1, 'removed on his yes'); expect(await p.inputValue(row(3) + ' textarea') === 'They want to be closer to family by March.', 'what he was changing is still there');
    k.answer = false; k.asked.length = 0; await p.click('#acctBtn'); await p.click('#acctMenu .acct-g:has-text("Connections")'); await p.click('#acctMenu a[data-plink="claude"]'); await k.wait(300); expect(k.asked.length === 1, 'leaving asks about it: ' + k.asked.length); k.answer = true;
    await p.fill(row(3) + ' textarea', ' '); await p.click(row(3) + ' [data-clyes]'); await k.wait(300); expect(await st(3) === 'waiting' && /Write a few words/.test(await k.text(row(3))), 'never an empty entry'); await p.fill(row(3) + ' textarea', 'They want to be closer to family by March.');
    await k.set({ mockFailRpc: 'agent_claude_yes' }); await p.click(row(3) + ' [data-clyes]'); await k.wait(400); expect(/Not saved\. Check you have signal/.test(await k.text(row(3))) && await p.inputValue(row(3) + ' textarea') !== '', 'no signal: it says so, and keeps the words'); await k.set({ mockFailRpc: null });
    await p.click(row(3) + ' [data-clyes]'); await k.wait(900); expect(await st(3) === 'done' && await p.locator(row(3)).count() === 0, 'kept'); expect((await k.db()).crm_communications.some(x => x.summary === 'They want to be closer to family by March.'), 'in the Diary, as he changed it');
    // a change the database asks about first; one left out; his own text
    await p.click(row(6) + ' [data-clyes]'); await k.wait(400); expect(await st(6) === 'waiting' && /They sign in with this email/.test(await k.text(row(6))) && /Change it anyway/.test(await k.text(row(6))), 'asked first: ' + await k.text(row(6))); await p.click(row(6) + ' [data-clyes]'); await k.wait(400); expect(await st(6) === 'done', 'then changed');
    await p.click(row(7) + ' [data-clno]'); await k.wait(400); expect(await st(7) === 'no', 'left out'); await p.click(row(5) + ' [data-clyes]'); await k.wait(400); expect(await st(5) === 'done' && await k.text('.ph-seg [data-phn]') === '' && await p.locator('#pNeeds > .okc').count() === 1, 'all done, and the count goes');
    k.asked.length = 0; await k.go('people/' + ID.ARI, 1500); expect(!k.asked.length, 'nothing typed is left to ask about');
    // a person's page, a home's
    t = await k.text('[data-clabout]'); expect(/^From Claude Next step/.test(t), 'on their page: ' + t); expect(await p.locator('#ldStepV .cl-tag').count() === 1, 'the next step is marked'); await fine('a person'); await k.shot('claude_person');
    await p.click('[data-clabout] [data-clundo]'); await k.wait(1500); expect(await p.locator('#ldStepV .cl-tag').count() === 0 && /None set/.test(await k.text('#ldStepV')) && !(await p.locator('[data-clabout]').isVisible()), 'undone from here: the step has gone');
    await k.go('properties/' + ID.P12, 1800); t = await k.text('[data-clabout]'); expect(/^From Claude Note Roof redone\./.test(t) && /Jo Sample/.test(t), 'on the property file: ' + t); await fine('a property');
    // the photo link
    await k.go(`properties/${ID.P14}/photos`, 1800); expect(await k.where() === 'properties/' + ID.P14 && /^Photos for 14 Example Street/.test(await k.text('#clPhotos')) && await p.getAttribute('#clPick', 'capture') === null, 'the photo link: ' + await k.text('#clPhotos')); await fine('photos'); await k.shot('claude_photos');
    await p.setInputFiles('#clPick', [{ name: 'a.png', mimeType: 'image/png', buffer: K.png }, { name: 'b.png', mimeType: 'image/png', buffer: K.png }]); await k.wait(2500); expect(/^2 photos added\. Private until you share them/.test(await k.text('#clPicked')), 'added: ' + await k.text('#clPicked')); expect((await k.db()).property_documents.filter(d => d.property_id === ID.P14 && d.kind === 'Photo' && !d.shared_at).length === 2, 'filed on that home by the one uploader');
    // the page, on and off
    await p.click('#acctBtn'); await p.click('#acctMenu .acct-g:has-text("Connections")'); await p.click('#acctMenu a[data-plink="claude"]'); await k.wait(900); t = await k.text('#clPage'); expect(await k.where() === 'claude' && /Connection Connected/.test(t) && /Last used/.test(t) && /Notes 1/.test(t), 'the page: ' + t); await fine('Claude'); await k.shot('claude_page');
    await p.click('#clOff'); await k.wait(200); expect(!(await cl()).conn.off_at, 'one tap only asks'); await p.click('#clOff'); await k.wait(700); t = await k.text('#clPage'); expect((await cl()).conn.off_at && /Connection Off/.test(t) && t.includes('https://hwpwyjxhdvlqrjwzxzqz.supabase.co/functions/v1/tell-claude'), 'off, and how to turn it on again: ' + t); await fine('off'); await k.shot('claude_off');
    // approving. The state goes back exactly as it came, and the database is given only the code's print
    const CH = 'c'.repeat(43), S = "s t&x=/+'é" + 'z'.repeat(1900); await k.go('claude?connect=' + CH + '&state=' + encodeURIComponent(S), 1000); t = await k.text('#clAsk'); expect(/Only approve this if you just tapped Connect in Claude/.test(t) && /Send, sign, seal, delete or replace/.test(t) && /If someone isn't a lead, it's told only their name, whether they're marked do not contact or archived, and their home if two people share that name/.test(t) && /On a lead Claude started, it reads back only the phone and email you gave it, unless you have your own lead open for that person/.test(t) && /Anyone using your Claude account could look those up and add things/.test(t), 'asked: ' + t); await fine('approving'); await k.shot('claude_approve');
    await p.click('#clNot'); await k.wait(700); let u = new URL(sent); expect(u.origin + u.pathname === 'https://claude.ai/api/mcp/auth_callback' && u.searchParams.get('error') === 'access_denied' && u.searchParams.get('state') === S && !u.searchParams.get('code'), 'not now: ' + sent);
    await k.go('claude?connect=' + CH + '&state=' + encodeURIComponent(S), 1000); expect(!((await cl()).codes || []).length, 'nothing made until he taps Approve'); await p.click('#clYes'); await k.wait(900); u = new URL(sent); await k.go('claude', 900); const c = (await cl()).codes;
    expect(c.length === 1 && c[0].challenge === CH && u.searchParams.get('state') === S && crypto.createHash('sha256').update(u.searchParams.get('code')).digest('hex') === c[0].print && !JSON.stringify(c).includes(u.searchParams.get('code')), 'approved: ' + sent);
    await k.go('claude?connect=short&state=x', 900); expect(await p.locator('#clAsk').count() === 0, 'a request that isn\'t whole isn\'t one');
    // signed out when Claude sends him: after signing in he is back at the request
    await p.evaluate(() => localStorage.removeItem('mocksession')); await k.go('claude?connect=' + CH + '&state=' + encodeURIComponent(S), 900); expect(await p.locator('#clAsk').count() === 0, 'signed out: never the request'); await p.fill('#loginEmail', K.AGENT); await p.click('#loginBtn'); await k.wait(400); await k.as(K.AGENT); await k.go('', 1200); expect(await p.locator('#clAsk').count() === 1 && (await k.where()).startsWith('claude?connect=' + CH), 'back to it after signing in: ' + await k.where());
    // a next step to change says which one goes
    await k.signIn(seed({ step: true })); await k.go('', 1500); t = await k.text(row(8)); expect(/Send the letter/.test(t) && /It takes the place of Ring about <b>Wattle<\/b> Bay, /.test(t), 'which step goes: ' + t);
    // a database without 111: nothing of it shows
    await k.signIn(seed({ none: true })); await k.go('', 1500); expect(await k.text('#pClaude') === '' && await k.text('#pClaudeW') === '' && await p.locator('#pNeeds').count() === 1, 'without 111 Home is as it was'); await k.go('people/' + ID.ARI, 1300); expect(await p.locator('#ppPage').count() === 1 && !(await p.locator('[data-clabout]').isVisible()), 'and their page');
    await k.ctx.close();
  }
  await b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] }, null, 1)); process.exit(1); });
