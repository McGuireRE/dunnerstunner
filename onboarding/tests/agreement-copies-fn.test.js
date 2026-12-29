// Each seller's copy of the agency agreement (fn/agreement_copies.ts), run as it is with invented people: who is due one, that nothing goes twice,
// that a failed email is tried again, and what each email says. No email is sent.
const path = require('path');
(async () => {
  const errs = [], out = {}, expect = (ok, msg) => { if (!ok) errs.push(msg); };
  const M = await import(path.join(__dirname, '..', '..', 'fn', 'agreement_copies.ts'));
  const T = n => new Date(Date.UTC(2026, 0, 1, 0, n)).toISOString(), clone = x => JSON.parse(JSON.stringify(x));
  const W = () => { const w = { ag: { address: '9 Rbhome <b>Street</b>', status: 'sent' }, people: [{ id: 'A', legal_name: 'Robin Rbowner', pref_name: 'Robin', email: 'a@example.com' }, { id: 'B', legal_name: 'Casey Rbother', email: 'b@example.com' }, { id: 'C', legal_name: 'Sam Rbthird', email: '' }, { id: 'X', legal_name: '', email: 'x@example.com' }], events: [], mails: [], pdfs: 0, n: 10, cut: false };
    w.go = () => M.sendCopies(clone(w.ag), clone(w.people), { events: async () => clone(w.events), pdf: async () => { w.pdfs++; return { filename: 'f.pdf', bytes: new Uint8Array([1]) }; }, esc: s => String(s).replace(/</g, '&lt;'), wrap: h => h, tim: 'tim@example.test', allMail: () => 'ALL',
      send: async (kind, m) => { if (w.cut === true || w.cut === m.to) throw new Error('No post'); w.mails.push(Object.assign({ kind }, m)); }, log: async d => { w.events.push({ at: T(w.n++), kind: 'copy_emailed', detail: d }); }, mark: async r => { Object.assign(w.ag, r); } });
    w.sign = id => { w.people.find(p => p.id === id).signed_at = T(w.n++); }; return w; };
  const w = W(); let r = await w.go(); expect(r.ok && !w.mails.length && !w.pdfs, 'nobody has signed: nothing goes, and no PDF is made');
  w.sign('A'); r = await w.go(); let m = w.mails[0];
  expect(r.sent === 1 && w.mails.length === 1 && m.kind === 'part_copy' && m.to === 'a@example.com' && m.bcc === 'tim@example.test' && !m.cc && m.attachments.length === 1, 'the first one gets their own copy, alone: ' + JSON.stringify(w.mails)); out.part = m.html;
  expect(/Kia ora Robin,/.test(m.html) && /Thank you for agreeing to the agency agreement for <strong>9 Rbhome &lt;b>Street&lt;\/b><\/strong>\. Your copy is attached\./.test(m.html) && /Casey and Sam are still to agree\. Once everyone has, I'll sign too and send you the finished copy\./.test(m.html), 'in the words Tim saw');
  await w.go(); expect(w.mails.length === 1, 'asked again: nothing goes twice');
  w.sign('B'); r = await w.go(); expect(r.sent === 1 && w.mails.length === 2 && w.mails[1].to === 'b@example.com' && /Sam is still to agree/.test(w.mails[1].html), 'the second gets theirs, and the first isn\'t sent another');
  w.sign('C'); w.ag.status = 'signed'; r = await w.go(); m = w.mails[2]; expect(m.kind === 'signed_copy' && m.to.join() === 'a@example.com,b@example.com' && m.html === 'ALL' && !!w.ag.copy_sent_at, 'everyone has: the email that has always gone, to all with an address');
  await w.go(); expect(w.mails.length === 3, 'once');
  w.ag.status = 'countersigned'; r = await w.go(); m = w.mails[3]; out.finished = m.html; expect(m.kind === 'finished_copy' && m.to.length === 2 && /Kia ora Robin, Casey and Sam,/.test(m.html) && /I've now signed the agency agreement for .* too\. Your finished copy, with everyone's signatures, is attached\./.test(m.html), 'Tim signs: the finished copy, to all of them');
  await w.go(); expect(w.mails.length === 4, 'once too');
  expect(w.events.every(e => Object.values(e.detail).every(v => typeof v === 'object' || !/^[A-C]$/.test(v))), 'the history shows no ids');
  for (const st of ['ended', 'cancelled']) { const z = W(); z.sign('A'); z.ag.status = st; await z.go(); expect(!z.mails.length, st + ': nothing goes'); }
  // signed again after being taken back: that is a new copy
  const q = W(); q.sign('A'); await q.go(); q.sign('A'); await q.go(); expect(q.mails.length === 2, 'a new signature, a new copy');
  // an email that fails: said so, and tried again next time; one person's failure doesn't stop another's
  const f = W(); f.sign('A'); f.sign('B'); f.cut = 'a@example.com'; r = await f.go(); expect(!r.ok && r.sent === 1 && f.mails[0].to === 'b@example.com' && f.pdfs === 1, 'one fails, the other still goes, from one PDF'); f.cut = false; r = await f.go(); expect(r.ok && f.mails.length === 2 && f.mails[1].to === 'a@example.com', 'and the one that failed goes next time');
  const c = W(); c.sign('A'); c.ag.status = 'countersigned'; c.ag.copy_sent_at = T(1); c.cut = true; r = await c.go(); expect(!r.ok && c.ag.copy_error === 'No post' && !c.events.length, 'the finished copy failed: kept for Tim to see'); c.cut = false; r = await c.go(); expect(r.ok && c.ag.copy_error === null && c.mails.length === 1 && c.ag.copy_sent_at === T(1), 'then goes, and the note clears');
  const o = W(); o.people = [o.people[0]]; o.sign('A'); o.ag.status = 'signed'; await o.go(); expect(o.mails.length === 1 && o.mails[0].kind === 'signed_copy', 'one owner alone: the usual email straight away');
  const n = W(); n.people = [{ id: 'A', legal_name: 'Robin Rbowner', email: '' }]; n.sign('A'); n.ag.status = 'countersigned'; r = await n.go(); expect(!r.ok && /email address/.test(r.error), 'nobody to send to: said so');
  const src = require('fs').readFileSync(path.join(__dirname, '..', '..', 'fn', 'notify.ts'), 'utf8'); expect(/type === "signed"\) \{[\s\S]{0,200}sendCopies\(ag, people/.test(src) && /Everyone has now signed the Sole and Exclusive/.test(src), 'notify uses it, with the usual email word for word');
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
