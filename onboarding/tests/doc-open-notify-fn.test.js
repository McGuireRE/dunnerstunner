// Tests of the notify function's document-open emails (051): fn/appraisal_notify_handler.ts types ap_doc_open and ap_doc_sweep, with
// fakes for the database and the mail server (nothing is sent anywhere; every address is invented). Covers: only a vendor who may read
// the copy (their own token) can ask, never anyone else; nothing goes before the batch is due; one email to Tim listing every open in the
// batch, subject "<first name> opened <title>" ("and N more" for several), the address, each time in New Zealand time and the portal link;
// never to the vendor; a claim is taken once (a second call sends nothing); the sweep is Tim's alone and sends each due batch once.
// 052: the five-minute cron job's call (mode cron) needs the secret; a wrong, missing or unreadable secret is refused, and a vendor's
// token with mode cron is refused too. The secret here is a fake made for the test.
const path = require('path');
(async () => {
  const errs = [], out = {};
  const expect = (ok, msg) => { if (!ok) errs.push(msg); };
  require(path.join(__dirname, '..', 'src', 'mail-core.js'));
  const H = await import(path.join(__dirname, '..', '..', 'fn', 'appraisal_notify_handler.ts'));
  const SID = 'bbbbbbbb-2222-4222-8222-000000000051', AID = 'cccccccc-3333-4333-8333-000000000051', SID2 = 'bbbbbbbb-2222-4222-8222-000000000052';
  const sent = []; let due = false; let kept = 'fake-test-secret-' + 'f'.repeat(48);
  const batch = { opens: [{ item: 'rea_agency', title: 'REA Agency Agreement Guide', at: '2026-12-02T02:10:00Z' }, { item: 'g-x', title: 'RB Selling guide', at: '2026-12-02T02:14:00Z' }],
    address: 'RB 6 Library Lane, Rbvale', appraisal_id: AID, version: 1, who: 'Robin Rbowner', email: 'rb-owner@example.com' };
  const claimed = new Set();
  const deps = {
    json: (b, s) => new Response(JSON.stringify(b), { status: s || 200, headers: { 'Content-Type': 'application/json' } }),
    appUrl: 'https://packages.dunnerstunner.co.nz/onboarding/', portalUrl: 'https://portal.dunnerstunner.co.nz/', timEmail: 'tim-test@example.com', MAIL: globalThis.MAIL,
    isAgent: async a => a === 'Bearer tim', eventMine: async () => false,
    takeMail: async () => null, finishMail: async () => false, snapshot: async () => null, takeEvent: async () => null,
    send: async (kind, msg) => { sent.push(Object.assign({ kind }, msg)); },
    callerEmail: async a => a === 'Bearer owner' ? 'RB-Owner@example.com' : a === 'Bearer tim' ? 'tim-test@example.com' : '',
    docMine: async (a, sid) => a === 'Bearer owner' && (sid === SID || sid === SID2),
    claimDocOpens: async (sid, em) => { const k = sid + em; if (!due || claimed.has(k) || em !== 'rb-owner@example.com') return null; claimed.add(k); return sid === SID ? batch : Object.assign({}, batch, { opens: [batch.opens[0]] }); },
    dueDocOpens: async () => due ? [{ snapshot_id: SID2, actor: 'rb-owner@example.com' }] : [],
    cronSecret: async () => kept,
  };
  const h = H.makeAppraisalNotify(deps);
  const call = async (body, auth) => { const r = await h(new Request('https://x/notify', { method: 'POST', headers: auth ? { Authorization: auth } : {} }), body); return { status: r.status, body: await r.json() }; };
  let r = await call({ type: 'ap_doc_open', snapshot_id: 'x' }, 'Bearer owner'); expect(r.status === 400, 'a bad id refused');
  r = await call({ type: 'ap_doc_open', snapshot_id: SID }, 'Bearer stranger'); expect(r.status === 403 && !sent.length, 'someone who may not read the copy is refused');
  r = await call({ type: 'ap_doc_open', snapshot_id: SID }, 'Bearer tim'); expect(r.status === 403 && !sent.length, 'Tim\'s own token never sends (his opens are never emailed)');
  r = await call({ type: 'ap_doc_open', snapshot_id: SID }, 'Bearer owner'); expect(r.body.ok && /nothing due/.test(r.body.note) && !sent.length, 'nothing goes before the batch is ten minutes old');
  due = true;
  r = await call({ type: 'ap_doc_open', snapshot_id: SID }, 'Bearer owner');
  expect(r.body.ok && r.body.sent === 2 && sent.length === 1, 'one email for the batch: ' + JSON.stringify(r.body));
  const m = sent[0] || {};
  out.subject = m.subject; out.html = String(m.html || '').slice(0, 600);
  expect(m.to === 'tim-test@example.com' && m.kind === 'appraisal_doc_open', 'to Tim only');
  expect(m.subject === 'Robin opened REA Agency Agreement Guide and 1 more', 'the subject names them and the document: ' + m.subject);
  expect(/RB 6 Library Lane, Rbvale/.test(m.html) && /REA Agency Agreement Guide, 2 Dec, 3:10pm \(New Zealand time\)/.test(m.html) && /RB Selling guide, 2 Dec, 3:14pm/.test(m.html) && m.html.includes('https://portal.dunnerstunner.co.nz/appraisals/' + AID),
    'the address, each document with its time in New Zealand time, and the portal link: ' + out.html);
  r = await call({ type: 'ap_doc_open', snapshot_id: SID }, 'Bearer owner'); expect(sent.length === 1, 'a batch is emailed once');
  r = await call({ type: 'ap_doc_sweep' }, 'Bearer owner'); expect(r.status === 403 && sent.length === 1, 'the sweep is Tim\'s alone');
  r = await call({ type: 'ap_doc_sweep' }, 'Bearer tim');
  expect(r.body.sent === 1 && sent.length === 2 && sent[1].subject === 'Robin opened REA Agency Agreement Guide' && sent[1].to === 'tim-test@example.com', 'the sweep sends each due batch once, one document named alone: ' + JSON.stringify(sent[1] && sent[1].subject));
  r = await call({ type: 'ap_doc_sweep' }, 'Bearer tim'); expect(r.body.sent === 0 && sent.length === 2, 'and never twice');
  // 052: the cron job's path (a fresh due batch for it)
  const SID3 = 'bbbbbbbb-2222-4222-8222-000000000053';
  deps.dueDocOpens = async () => due ? [{ snapshot_id: SID3, actor: 'rb-owner@example.com' }] : [];
  const before = sent.length;
  r = await call({ type: 'ap_doc_sweep', mode: 'cron' }); expect(r.status === 403 && sent.length === before, 'cron with no secret refused');
  r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: 'fake-test-secret-' + 'f'.repeat(47) + 'e' }); expect(r.status === 403 && sent.length === before, 'cron with a wrong secret refused');
  r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: 'fake-test-secret' }); expect(r.status === 403 && sent.length === before, 'cron with a shorter secret refused');
  r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: 'x' }, 'Bearer tim'); expect(r.status === 403 && sent.length === before, 'mode cron never falls back to Tim\'s token');
  r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: kept }, 'Bearer owner');
  expect(r.status === 200 && r.body.sent === 1 && sent.length === before + 1 && sent[before].to === 'tim-test@example.com', 'cron with the secret sends the due batch to Tim: ' + JSON.stringify(r.body));
  r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: kept }); expect(r.body.sent === 0 && sent.length === before + 1, 'cron never sends a batch twice');
  r = await call({ type: 'ap_doc_sweep' }, 'Bearer tim'); expect(r.body.sent === 0 && sent.length === before + 1, 'nor does Tim\'s Home after the cron job sent it');
  // 086: the same call carries a seller's changed answers: claimed once, one email to Tim, the questions and never an answer
  { const n0 = sent.length, took = [], C = { questions: ['When would you like to be sold?', 'Are you ready to start now?'], address: 'RB 6 Library Lane, Rbvale', appraisal_id: AID, version: 1, who: 'Robin Rbowner', email: 'rb-owner@example.com' };
    deps.dueDocOpens = async () => [{ snapshot_id: SID3, actor: 'rb-owner@example.com' }]; deps.claimDocOpens = async () => null; deps.claimChanges = async (sid, em) => { if (took.length) return null; took.push([sid, em]); return C; };
    r = await call({ type: 'ap_doc_sweep' }, 'Bearer owner'); expect(r.status === 403 && !took.length, 'changed answers: never on a seller\'s own say');
    r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: kept }); const x = sent[n0] || {}; out.changed = x.html;
    expect(r.body.sent === 1 && sent.length === n0 + 1 && took[0][0] === SID3 && x.kind === 'appraisal_answer_changed' && x.to === 'tim-test@example.com' && x.subject === 'Robin changed 2 answers: RB 6 Library Lane, Rbvale' && /When would you like to be sold\?/.test(x.html) && /ready to start now/.test(x.html) && x.html.includes('/appraisals/' + AID), 'one email naming both questions and where to look: ' + x.subject);
    r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: kept }); expect(r.body.sent === 0 && sent.length === n0 + 1, 'and never twice');
    // both kinds due for one person, and the first failing to send, still carries the other
    took.length = 0; deps.claimDocOpens = async () => batch; const s0 = deps.send; deps.send = async (k, m) => { if (k === 'appraisal_doc_open') throw new Error('no'); return s0(k, m); }; r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: kept }); expect(r.body.sent === 1 && sent.length === n0 + 2, 'one failing never stops the other'); deps.send = s0;
    // the database change not there yet: nothing to claim, nothing breaks
    delete deps.claimChanges; deps.claimDocOpens = async () => null; r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: kept }); expect(r.status === 200 && r.body.sent === 0, 'without the new function it carries on as before'); }
  const k0 = kept; kept = '';
  r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: '' }); expect(r.status === 403, 'an unreadable secret refuses everything, even an empty one');
  kept = 'short'; r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: 'short' }); expect(r.status === 403, 'a stored secret under 32 characters is never accepted');
  kept = k0; deps.cronSecret = async () => { throw new Error('db down'); };
  r = await call({ type: 'ap_doc_sweep', mode: 'cron', secret: kept }); expect(r.status === 403, 'a failed secret read refuses');
  expect(sent.every(x => x.to === 'tim-test@example.com' && !x.bcc), 'never to the vendor');
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify({ crashed: String(e && e.stack || e), errs: ['crashed'] })); });
