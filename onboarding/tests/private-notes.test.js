// 124: Tim's private notes on an agency agreement, and what he writes about a request to cancel, are his alone: he keeps, changes and clears them as before, and nothing an
// owner's own page is sent has them in it. Invented people and homes only.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path'), R = f => fs.readFileSync(path.join(__dirname, f), 'utf8'), html = R('../index.html'), cat = R('../../catalogue.js'), mock = R('mock.js');
(async () => {
  const b = await chromium.launch(), errs = [], ctx = await b.newContext({ viewport: { width: 390, height: 844 } }), expect = (ok, m) => { if (!ok) errs.push(m); }, T0 = '2026-11-01T00:00:00Z';
  for (const [u, t, body] of [['https://cdn.jsdelivr.net/**', 'application/javascript', mock], ['https://fonts.googleapis.com/**', 'text/css', ''], ['https://packages.dunnerstunner.co.nz/catalogue.js*', 'application/javascript', cat], ['https://packages.dunnerstunner.co.nz/onboarding/**', 'text/html', html]]) await ctx.route(u, r => r.fulfill({ contentType: t, body }));
  const p = await ctx.newPage(); let down = false; p.on('pageerror', e => { if (!down) errs.push(e.message); }); const go = async () => { await p.goto('https://packages.dunnerstunner.co.nz/onboarding/'); await p.waitForTimeout(500); };
  const as = async (id, email) => { await p.evaluate(u => localStorage.setItem('mocksession', JSON.stringify({ user: u })), { id, email }); await go(); }, tim = () => as('agent-1', 'hello@timmcguire.co.nz'), owner = () => as('v-robin', 'robin@example.com');
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb'))), text = async () => (await p.textContent('main')).replace(/\s+/g, ' ');
  const open = async () => { await p.click('#navDash'); await p.waitForTimeout(400); await p.click('tr[data-ag="A1"]'); await p.waitForTimeout(400); await p.click('[data-agopen="A1"]'); await p.waitForTimeout(500); };
  // everything an owner may read about their own agreement, as their page asks for it
  const sent = () => p.evaluate(async () => { const sb = window.supabase.createClient(), out = {}; for (const [t, k] of [['agreements', 'id'], ['cancellation_requests', 'agreement_id'], ['agreement_notes', 'agreement_id'], ['signatures', 'agreement_id']]) out[t] = (await sb.from(t).select('*').eq(k, 'A1')).data; return out; });
  await go(); await p.evaluate(T => { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify({ agreements: [{ id: 'A1', ref: 'MRE-2026-1001', address: '9 Rbhome Street, Rbvale', status: 'countersigned', config: { approach: 'invited', flat: '1', thr: '250000', pct: '1', ask: '500000', appr: 'done', mktMode: 'build', aml: 'Manual' }, answers: { pBed: '3', titleOk: true }, legal: { choice: 'have' }, signed_at: T, cooling_off_until: T, created_at: T, updated_at: T, agreement_version: 'v3.15-26102026' }],
    agreement_people: [{ id: 'P1', agreement_id: 'A1', position: 1, legal_name: 'Robin Rbowner', pref_name: 'Robin', email: 'robin@example.com', phone: '', user_id: 'v-robin', signed_at: T }], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [],
    cancellation_requests: [{ id: 'R1', agreement_id: 'A1', person_id: 'P1', requested_by: 'Robin Rbowner', reasons: 'RB reasons', phone: '', acks: {}, requested_at: T, within_cooling_off: false, status: 'requested' }] })); }, T0);
  try {
    await tim(); await open(); const terms = JSON.stringify((await db()).agreements[0].config);
    await p.fill('#agNotes', 'RB private: ring after five'); await p.click('#saveAdj'); await p.waitForTimeout(600); let d = await db();
    expect(d.agreement_notes.length === 1 && d.agreement_notes[0].notes === 'RB private: ring after five' && JSON.stringify(d.agreements[0].config) === terms, 'kept apart, the agreement untouched: ' + JSON.stringify([d.agreement_notes, d.agreements[0].config]));
    expect(await p.inputValue('#agNotes') === 'RB private: ring after five', 'and shown to him again');
    await p.click('#saveAdj'); await p.waitForTimeout(400); expect((await db()).agreement_notes.length === 1, 'saved again with nothing changed: still one');
    await p.fill('#agNotes', 'RB private: ring before nine'); await p.click('#saveAdj'); await p.waitForTimeout(600); d = await db(); expect(d.agreement_notes.length === 1 && d.agreement_notes[0].notes === 'RB private: ring before nine', 'changed: ' + JSON.stringify(d.agreement_notes));
    await p.fill('[data-crnotes]', 'RB private: spoke at three'); await p.click('[data-crdo=continuing]'); await p.waitForTimeout(700); expect(/Notes: RB private: spoke at three/.test(await text()), 'what he wrote about the request is on his page: ' + (await text()).slice(-600));
    expect((await db()).cancellation_requests[0].agent_notes == null, 'and not on the owner\'s row');
    // the owner's own page
    await owner(); const s = await sent(), seen = JSON.stringify(s) + await p.content(); expect(s.agreements.length === 1 && s.cancellation_requests.length === 1 && !/RB private/.test(seen) && !s.agreement_notes.length, 'nothing an owner is sent has his notes: ' + JSON.stringify(s).slice(0, 400));
    expect(await p.evaluate(async () => !!(await window.supabase.createClient().from('agreement_notes').insert({ agreement_id: 'A1', notes: 'x' })).error), 'an owner can\'t write one');
    // a page opened before this one still saves them the old way
    await tim(); await p.evaluate(async () => { const sb = window.supabase.createClient(), g = (await sb.from('agreements').select('*').eq('id', 'A1').single()).data; await sb.from('agreements').update({ config: Object.assign({}, g.config, { agent_notes: 'RB private: old page' }) }).eq('id', 'A1'); });
    d = await db(); expect(JSON.stringify(d.agreements[0].config) === terms && d.agreement_notes[0].notes === 'RB private: ring before nine\n\nRB private: old page', 'an old page\'s notes go under what was there: ' + JSON.stringify(d.agreement_notes));
    // not read: the page says so, and never shows an empty box that would be saved over them
    down = true; await p.evaluate(() => localStorage.setItem('mockFailTable', 'agreement_notes')); await go(); await open(); expect(!(await p.$('#agNotes')), 'an unread note isn\'t shown as none'); await p.evaluate(() => localStorage.removeItem('mockFailTable'));
    await go(); down = false; await open(); await p.fill('#agNotes', ''); await p.click('#saveAdj'); await p.waitForTimeout(600); expect((await db()).agreement_notes[0].notes === '' && await p.inputValue('#agNotes') === '', 'and cleared');
  } catch (e) { errs.push(String(e.stack || e).slice(0, 700)); }
  await b.close(); console.log(JSON.stringify({ errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
