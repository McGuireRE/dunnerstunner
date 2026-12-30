// Tests of the notify function's appraisal emails (fn/appraisal_notify_handler.ts, LW3 phase E, migration 037), with fakes for the
// database and the mail server: nothing is sent anywhere, and every address is invented. Covers: ap_send is Tim's only; it sends
// exactly the reviewed email to exactly its people with [the appraisal link] as their button to the onboarding app (?appraisal=<the
// appraisal>), a copy to Tim; it is taken once (a second press is refused, nothing sent twice); a mail-server failure records
// "failed" with the reason and says nothing went; a send that can't be recorded says it may have gone. ap_event: only the vendor's
// own event (asked with their token), Tim emailed once with who and what, a second call tells nobody; bad requests refused.
// 070: each visit (an 'opened' row) emails Tim; a first visit, or an old row with no visit number, reads as before; a later visit reads
// "<who> came back to their appraisal: <address>" and "... again. That's their 2nd visit."
const path = require('path');
(async () => {
  const errs = [], out = {};
  const expect = (ok, msg) => { if (!ok) errs.push(msg); };
  require(path.join(__dirname, '..', 'src', 'mail-core.js'));
  const H = await import(path.join(__dirname, '..', '..', 'fn', 'appraisal_notify_handler.ts'));
  const MID = 'aaaaaaaa-1111-4111-8111-000000000001', SID = 'bbbbbbbb-2222-4222-8222-000000000002', CHAIN = 'cccccccc-3333-4333-8333-000000000003';
  const sent = [], mails = { [MID]: { id: MID, snapshot_id: SID, to_addr: ['rb-owner@example.com', 'rb-pl@example.com'], subject: 'Your appraisal: RB 9 Send Street', body: 'Hello Robin,\n\nIt is ready.\n\n[the appraisal link]\n\nTim', status: 'queued' } };
  const events = { 7: { id: 7, snapshot_id: SID, chain_id: CHAIN, kind: 'proceeded', actor: 'rb-owner@example.com', detail: {}, notified_at: null }, 8: { id: 8, snapshot_id: SID, chain_id: CHAIN, kind: 'plan_built', actor: 'rb-owner@example.com', detail: { total: 2450.5 }, notified_at: null },
    // 070: visits (one 'opened' row per person per appraisal per hour): an old-style first open (no visit number), a first visit, a later one
    9: { id: 9, snapshot_id: SID, chain_id: CHAIN, kind: 'opened', actor: 'rb-owner@example.com', detail: { version: 1 }, notified_at: null },
    10: { id: 10, snapshot_id: SID, chain_id: CHAIN, kind: 'opened', actor: 'rb-owner@example.com', detail: { version: 1, visit: 1 }, notified_at: null },
    11: { id: 11, snapshot_id: SID, chain_id: CHAIN, kind: 'opened', actor: 'rb-owner@example.com', detail: { version: 1, visit: 2 }, notified_at: null },
    12: { id: 12, snapshot_id: SID, chain_id: CHAIN, kind: 'opened', actor: 'rb-owner@example.com', detail: { version: 1, visit: 13 }, notified_at: null } };
  let failSend = false, failFinish = false;
  const deps = {
    json: (b, s) => new Response(JSON.stringify(b), { status: s || 200, headers: { 'Content-Type': 'application/json' } }),
    appUrl: 'https://packages.dunnerstunner.co.nz/onboarding/', portalUrl: 'https://portal.dunnerstunner.co.nz/', timEmail: 'tim-test@example.com', MAIL: globalThis.MAIL,
    isAgent: async a => a === 'Bearer tim',
    eventMine: async (a, id) => a === 'Bearer owner' && !!events[id] && !events[id].notified_at && events[id].actor === 'rb-owner@example.com',
    takeMail: async id => { const m = mails[id]; if (!m || !['queued', 'failed'].includes(m.status)) return null; m.status = 'sending'; return Object.assign({}, m); },
    finishMail: async (id, ok, error) => { if (failFinish) return false; const m = mails[id]; if (!m || m.status !== 'sending') return false; m.status = ok ? 'sent' : 'failed'; m.error = error; return true; },
    snapshot: async id => id === SID ? { id: SID, appraisal_id: CHAIN, chain_id: CHAIN, version: 1, recipients: [{ email: 'rb-owner@example.com', name: 'Robin' }], content: { address: 'RB 9 Send Street' } } : null,
    takeEvent: async id => { const e = events[id]; if (!e || e.notified_at) return null; e.notified_at = 'now'; return Object.assign({}, e); },
    send: async (kind, msg) => { if (failSend) throw new Error('smtp down'); sent.push(Object.assign({ kind }, msg)); },
  };
  const h = H.makeAppraisalNotify(deps);
  const call = (body, auth) => h(new Request('https://x/notify', { method: 'POST', headers: auth ? { Authorization: auth } : {} }), body);

  let r = await call({ type: 'ap_send', mail_id: MID }, 'Bearer owner'); expect(r.status === 403 && !sent.length && mails[MID].status === 'queued', 'a vendor can\'t send: 403, nothing taken');
  r = await call({ type: 'ap_send', mail_id: 'nope' }, 'Bearer tim'); expect(r.status === 400, 'bad id: 400');
  failSend = true; r = await call({ type: 'ap_send', mail_id: MID }, 'Bearer tim'); let j = await r.json(); failSend = false;
  expect(j.ok === false && /Nothing went/.test(j.error) && mails[MID].status === 'failed' && /smtp down/.test(mails[MID].error) && !sent.length, 'a mail-server failure: recorded as failed, "Nothing went"');
  r = await call({ type: 'ap_send', mail_id: MID }, 'Bearer tim'); j = await r.json();
  expect(j.ok === true && mails[MID].status === 'sent' && sent.length === 1, 'sent after a failure, and recorded');
  const m = sent[0]; out.sent = { to: m.to, bcc: m.bcc, subject: m.subject };
  expect(JSON.stringify(m.to) === JSON.stringify(['rb-owner@example.com', 'rb-pl@example.com']) && m.bcc === 'tim-test@example.com' && m.subject === 'Your appraisal: RB 9 Send Street' && m.kind === 'appraisal_sent', 'exactly its people, its subject, a copy to Tim');
  expect(m.html.includes('href="https://packages.dunnerstunner.co.nz/onboarding/?appraisal=' + CHAIN + '"') && m.html.includes('Open my appraisal') && !m.html.includes('[the appraisal link]') && m.html.includes('It is ready.'), 'the link to their appraisal, as a button, in Tim\'s words');
  r = await call({ type: 'ap_send', mail_id: MID }, 'Bearer tim'); j = await r.json(); expect(r.status === 409 && sent.length === 1, 'a second press: refused, nothing sent twice');
  // it went, but couldn't be recorded
  mails[MID].status = 'queued'; failFinish = true; r = await call({ type: 'ap_send', mail_id: MID }, 'Bearer tim'); j = await r.json(); failFinish = false;
  expect(j.ok === false && j.maybe_sent === true && /Check your sent mail/.test(j.error), 'unrecorded send: "may have gone"');

  // a vendor's own event, told to Tim once
  const before = sent.length;
  r = await call({ type: 'ap_event', event_id: 7 }, 'Bearer someone-else'); expect(r.status === 403 && sent.length === before && !events[7].notified_at, 'someone else\'s event: 403, Tim not told');
  r = await call({ type: 'ap_event', event_id: 'x' }, 'Bearer owner'); expect(r.status === 400, 'bad event id: 400');
  r = await call({ type: 'ap_event', event_id: 7 }, 'Bearer owner'); j = await r.json();
  const t = sent[sent.length - 1]; out.notice = { to: t.to, subject: t.subject };
  expect(j.ok && t.to === 'tim-test@example.com' && t.subject === 'Robin would like to proceed: RB 9 Send Street' && /portal\.dunnerstunner\.co\.nz\/appraisals\//.test(t.html) && !t.bcc, 'Tim alone is told, by name, with the portal link');
  r = await call({ type: 'ap_event', event_id: 7 }, 'Bearer owner'); expect(r.status === 403 && sent.length === before + 1, 'told once: a second call tells nobody');
  failSend = true; r = await call({ type: 'ap_event', event_id: 8 }, 'Bearer owner'); j = await r.json(); failSend = false;
  expect(j.ok === false && /Needs you/.test(j.note) && events[8].notified_at, 'a failed notice is not retried by the vendor; it waits on Tim\'s Needs you list');
  // 070: each visit is its own email to Tim; a first visit (or an old row with no visit number) reads exactly as before
  const visitMail = async id => { const n = sent.length; const rr = await call({ type: 'ap_event', event_id: id }, 'Bearer owner'); const jj = await rr.json(); return jj.ok && sent.length === n + 1 ? sent[sent.length - 1] : null; };
  const v0 = await visitMail(9), v1 = await visitMail(10), v2 = await visitMail(11), v13 = await visitMail(12);
  out.visits = [v0, v1, v2, v13].map(x => x && { to: x.to, subject: x.subject, body: x.html.replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim() });
  const first = { subject: 'Robin opened their appraisal: RB 9 Send Street', line: 'Robin has opened the appraisal you sent for RB 9 Send Street.' };
  expect(v0 && v0.subject === first.subject && v0.html.includes(first.line) && v0.to === 'tim-test@example.com', 'an old-style open (no visit number): exactly the old wording, to Tim: ' + JSON.stringify(out.visits[0]));
  expect(v1 && v1.subject === first.subject && v1.html.includes(first.line) && !/again|visit/.test(v1.html), 'a first visit: exactly the old wording: ' + JSON.stringify(out.visits[1]));
  expect(v2 && v2.subject === 'Robin came back to their appraisal: RB 9 Send Street' && /Robin opened the appraisal you sent for RB 9 Send Street again\. That(&#39;|&#x27;|')s their 2nd visit\./.test(v2.html) && /Open the appraisal/.test(v2.html) && /portal\.dunnerstunner\.co\.nz\/appraisals\//.test(v2.html) && v2.to === 'tim-test@example.com' && !v2.bcc,
    'a later visit: "came back", "That\'s their 2nd visit.", the link, to Tim alone: ' + JSON.stringify(out.visits[2]));
  expect(v13 && /That(&#39;|&#x27;|')s their 13th visit\./.test(v13.html), 'the 13th visit: "13th": ' + JSON.stringify(out.visits[3]));
  const M = globalThis.MAIL;
  expect(M.appraisalEventNotice({ kind: 'opened', who: 'Robin', address: 'RB 9', version: 2, visit: 3 }).body === "Robin opened the appraisal you sent for RB 9 (version 2) again. That's their 3rd visit."
    && M.appraisalEventNotice({ kind: 'opened', who: 'Robin', address: 'RB 9', visit: 21 }).body.includes('21st') && M.appraisalEventNotice({ kind: 'opened', who: 'Robin', address: 'RB 9', visit: 112 }).body.includes('112th')
    && M.appraisalEventNotice({ kind: 'proceeded', who: 'Robin', address: 'RB 9', visit: 4 }).subject === 'Robin would like to proceed: RB 9', 'the version note and ordinals; other kinds never read the visit');
  // 119: a request for a fee discussion, and the code for the sign-up page
  { const no = M.appraisalEventNotice({ kind: 'fee_asked', who: 'Robin', address: 'RB 9', detail: { everyone: true, choice: true, ready: false, yes: false } }), yes = M.appraisalEventNotice({ kind: 'fee_asked', who: 'Robin', address: 'RB 9', detail: { everyone: true, choice: true, ready: true, yes: true, sample: true } });
    expect(no.subject === 'Robin asked about your fee: RB 9' && /Not all three are yes yet/.test(no.body) && /Ready to sign that day: no\./.test(no.body) && /All three answers are yes/.test(yes.body) && /sample agreement/.test(yes.body), 'a fee request, in words: ' + no.body);
    const OPEN = 'dddddddd-4444-4444-8444-000000000004', n0 = sent.length; let made = 0, bad = false;
    deps.claimCode = async (a, id) => a === 'Bearer tim' || a === 'Bearer owner' ? { email: 'rb-owner@example.com', name: 'Robin', address: 'RB 9' } : { error: 'This page is locked' }; deps.makeCode = async e => { made++; if (bad) throw new Error('no'); return e === 'rb-owner@example.com' ? '482913' : ''; };
    r = await call({ type: 'ap_code', open_id: 'x' }, 'Bearer owner'); expect(r.status === 400, 'code: bad id');
    r = await call({ type: 'ap_code', open_id: OPEN }, 'Bearer other'); j = await r.json(); expect(r.status === 403 && j.error === 'This page is locked' && !made && sent.length === n0, 'code: not theirs, none made');
    r = await call({ type: 'ap_code', open_id: OPEN }, 'Bearer owner'); const text = await r.text(), c = sent[sent.length - 1]; expect(r.status === 200 && !text.includes('482913') && c.to === 'rb-owner@example.com' && !c.bcc && !c.subject.includes('482913') && c.html.includes('482913'), 'code: in that owner\'s email and nowhere else: ' + text);
    bad = true; r = await call({ type: 'ap_code', open_id: OPEN }, 'Bearer tim'); j = await r.json(); expect(r.status === 500 && /didn't send/.test(j.error) && sent.length === n0 + 1, 'code: a failure says so'); }
  r = await call({ type: 'ap_other' }, 'Bearer tim'); expect(r.status === 400, 'unknown type: 400');
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => console.log(JSON.stringify({ errs: ['crashed: ' + e.stack] })));
