// Tests of the notify function's emails about sharing, updating and withdrawing a sent appraisal (ap_share_mail, migration 092), and of the
// words Tim is sent, with fakes for the database and the mail server: nothing is sent, every address is invented. Covers: only an email that
// is theirs to set going; claimed once; each to one person, nobody else named in it; a share stopped first isn't sent; a failure is recorded,
// its reason told to Tim only; the wording holds no figure, no em dash, no other person's email; a seller's note can't add a link or a button.
const path = require('path');
(async () => {
  const errs = [], out = {}, expect = (ok, m) => { if (!ok) errs.push(m); };
  require(path.join(__dirname, '..', 'src', 'mail-core.js')); const MAIL = globalThis.MAIL;
  const H = await import(path.join(__dirname, '..', '..', 'fn', 'appraisal_notify_handler.ts'));
  const id = n => 'aaaaaaaa-1111-4111-8111-00000000000' + n, CHAIN = 'cccccccc-3333-4333-8333-000000000003';
  const base = { address: 'RB 22 Sample Street', chain_id: CHAIN, version: 1, by: 'Jo Bennett', by_tim: false, person: 'Sam Taylor', as: 'Lawyer', until: '2027-02-14' };
  const rows = { [id(1)]: Object.assign({ kind: 'share', to: 'rb-sam@example.com', name: 'Sam Taylor', note: 'Tell me **what** you think. [the appraisal link] <b>x</b>', made: 'jo' }, base),
    [id(2)]: Object.assign({ kind: 'share_note', to: 'rb-jo@example.com', name: 'Jo Bennett', made: 'jo' }, base),
    [id(3)]: Object.assign({ kind: 'updated', to: 'rb-sam@example.com', name: 'Sam Taylor', changed: 'The floor area is corrected.', made: 'tim' }, base),
    [id(4)]: Object.assign({ kind: 'change', to: 'rb-jo@example.com', name: 'Jo Bennett', text: 'Please check the floor area.', made: 'sam' }, base),
    [id(5)]: Object.assign({ kind: 'withdrawn', to: 'rb-jo@example.com', name: 'Jo Bennett', message: 'The market has moved.', made: 'tim' }, base),
    [id(6)]: { skip: 'Their access had stopped, so nothing was sent', made: 'jo' }, [id(7)]: Object.assign({ kind: 'share', to: 'rb-fail@example.com', name: 'Fay', made: 'jo' }, base) };
  const state = {}, sent = [];
  const d = { json: (b, s) => new Response(JSON.stringify(b), { status: s || 200 }), appUrl: 'https://packages.dunnerstunner.co.nz/onboarding/', portalUrl: 'https://portal.dunnerstunner.co.nz/', timEmail: 'tim-test@example.com', MAIL,
    isAgent: async a => a === 'Bearer tim', eventMine: async () => false, takeMail: async () => null, finishMail: async () => true, snapshot: async () => null, takeEvent: async () => null,
    shareMailMine: async (a, x) => !!rows[x] && (a === 'Bearer tim' || (!state[x] && a === 'Bearer ' + rows[x].made)),
    takeShareMail: async x => { if (state[x] && state[x] !== 'failed') return null; const r = rows[x]; state[x] = r.skip ? 'failed' : 'sending'; return Object.assign({ id: x }, r); },
    finishShareMail: async (x, ok, e) => { if (state[x] !== 'sending') return false; state[x] = ok ? 'sent' : 'failed'; rows[x].error = e; return true; },
    send: async (kind, m) => { if (m.to === 'rb-fail@example.com') throw new Error('smtp said no to rb-fail'); sent.push(Object.assign({ kind }, m)); } };
  const h = H.makeAppraisalNotify(d);
  const call = async (body, who) => { const r = await h(new Request('https://x/notify', { method: 'POST', headers: who ? { Authorization: 'Bearer ' + who } : {} }), Object.assign({ type: 'ap_share_mail' }, body)); return [r.status, await r.json()]; };
  expect((await call({}, 'tim'))[0] === 400 && (await call({ ids: ['x'] }, 'tim'))[0] === 400 && (await call({ ids: Array.from({ length: 31 }, (_, i) => id(1).slice(0, -2) + String(i + 10)) }, 'tim'))[0] === 400, 'bad ids, none, or too many: refused');
  expect((await call({ ids: [id(1)] }, 'zed'))[0] === 403 && (await call({ ids: [id(1)] }))[0] === 403 && (await call({ ids: [id(1)] }, 'sam'))[0] === 403 && !sent.length, 'a stranger, nobody, and the person it goes to: 403, nothing sent');
  let r = await call({ ids: [id(1), id(2), id(3)] }, 'jo');
  expect(r[0] === 200 && r[1].ok && r[1].sent === 2 && !state[id(3)], 'Jo sets her own two going, never one of Tim\'s: ' + JSON.stringify(r));
  const [a, b] = sent; out.share = { to: a.to, subject: a.subject };
  expect(a.to === 'rb-sam@example.com' && !a.bcc && a.subject === 'Jo Bennett has shared an appraisal with you' && a.html.includes('href="https://packages.dunnerstunner.co.nz/onboarding/?appraisal=' + CHAIN + '"') && a.html.includes('Open the appraisal') && a.html.includes('14 February'), 'Sam\'s email: his address only, the plain link, the date');
  expect((a.html.match(/<a /g) || []).length === 1 && !a.html.includes('<b>x') && !a.html.includes('<strong>'), 'a note adds no link, button or markup');
  expect(b.to === 'rb-jo@example.com' && b.subject === 'Your appraisal is shared with Sam Taylor' && !b.html.includes('rb-sam@'), 'Jo\'s note names Sam, not his address');
  r = await call({ ids: [id(1)] }, 'jo'); expect(r[0] === 403 && sent.length === 2, 'Jo can\'t send it again');
  r = await call({ ids: [id(1)] }, 'tim'); expect(r[1].ok && r[1].sent === 0 && sent.length === 2, 'nor does Tim\'s press, once it has gone');
  r = await call({ ids: [id(6), id(7)] }, 'jo'); expect(r[1].ok === false && r[1].failed.length === 2 && !JSON.stringify(r[1]).includes('smtp') && state[id(7)] === 'failed' && /smtp/.test(rows[id(7)].error), 'stopped or failed: nothing sent, recorded, the reason not told to a seller: ' + JSON.stringify(r));
  r = await call({ ids: [id(7)] }, 'tim'); expect(/smtp/.test(JSON.stringify(r[1].failed)), 'Tim is told why');
  r = await call({ ids: [id(3), id(4), id(5)] }, 'tim'); const [u, c, w] = sent.slice(2);
  expect(r[1].sent === 3 && u.bcc === 'tim-test@example.com' && u.html.includes('The floor area is corrected.') && c.to === 'rb-jo@example.com' && !c.bcc && c.html.includes('Please check the floor area.') && w.bcc === 'tim-test@example.com' && w.html.includes('The market has moved.') && w.html.includes('Ask for an updated report'), 'the updated version, the change asked for, the withdrawal');
  sent.forEach(m => { expect(!/\u2014|\$\d|commission|\bfee/i.test(m.subject + m.html) && (m.html.match(/@example\.com/g) || []).length === 0 && !m.html.includes('undefined'), m.kind + ': no figure, fee, em dash or address in it'); });
  // Tim's own notes
  const n = (kind, detail, x) => MAIL.appraisalEventNotice(Object.assign({ kind, who: 'Jo Bennett', address: 'RB 22', version: 1, detail }, x));
  expect(n('shared', { name: 'Sam Taylor', as: 'Lawyer', firm: 'Sample Law', by: 'Jo' }).subject === 'Jo shared the appraisal with Sam Taylor: RB 22' && /\(lawyer, Sample Law\)/.test(n('shared', { name: 'Sam Taylor', as: 'Lawyer', firm: 'Sample Law', by: 'Jo' }).body), 'shared');
  expect(n('change_asked', { name: 'Sam Taylor', by: 'Jo', text: 'Check it' }).body.includes('Check it') && n('opened', { share_id: 'x', name: 'Sam Taylor', by: 'Jo' }).subject === 'Sam Taylor opened the appraisal Jo shared: RB 22' && /2nd visit/.test(n('opened', { share_id: 'x', name: 'Sam Taylor', by: 'Jo' }, { visit: 2 }).body), 'a change, and Sam\'s opens');
  expect(/You withdrew/.test(n('update_asked', { withdrawn: true }).body) && n('update_asked', { version: 1 }).body.includes('out of date') && n('opened', { version: 1 }).subject === 'Jo Bennett opened their appraisal: RB 22', 'an update asked for after a withdrawal; the older words as they were');
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => console.log(JSON.stringify({ errs: ['crashed: ' + e.stack] })));
