// Each seller's copy of the agency agreement (fn/agreement_copies.ts), run as it is with invented people: who is due one, that nothing goes twice,
// that a failed email is tried again, and what each email says. No email is sent.
const path = require('path');
(async () => {
  const errs = [], out = {}, expect = (ok, msg) => { if (!ok) errs.push(msg); };
  const M = await import(path.join(__dirname, '..', '..', 'fn', 'agreement_copies.ts'));
  const base = Date.UTC(2026, 0, 1), T = n => new Date(base + n * 60000).toISOString(), clone = x => JSON.parse(JSON.stringify(x));
  const W = () => { const w = { ag: { address: '9 Rbhome <b>Street</b>', status: 'sent' }, people: [{ id: 'A', legal_name: 'Robin Rbowner', pref_name: 'Robin', email: 'a@example.com' }, { id: 'B', legal_name: 'Casey Rbother', email: 'b@example.com' }, { id: 'C', legal_name: 'Sam Rbthird', email: '' }, { id: 'X', legal_name: '', email: 'x@example.com' }], events: [], mails: [], pdfs: 0, n: 10, id: 0, cut: false, nolog: '', onpdf: null };
    const beat = () => new Promise(z => setTimeout(z, 1));
    w.go = () => M.sendCopies({ now: () => base + w.n * 60000, read: async () => { await beat(); return clone({ ag: w.ag, people: w.people, events: w.events }); }, pdf: async () => { w.pdfs++; await beat(); if (w.pdf === false) throw new Error('No PDF'); const f = w.onpdf; w.onpdf = null; if (f) f(); return { filename: 'f.pdf', bytes: new Uint8Array([w.people.filter(p => p.signed_at).length]) }; }, esc: x => String(x).replace(/</g, '&lt;'), wrap: h => h, tim: 'tim@example.test', allMail: () => 'ALL',
      send: async (kind, m) => { await beat(); if (w.cut === true || w.cut && [m.to].flat().includes(w.cut)) throw new Error('No post'); w.mails.push(Object.assign({ kind }, m)); }, log: async (kind, d) => { await beat(); if (w.nolog && w.nolog.kind === kind && w.nolog.times-- > 0) throw new Error('Not written'); w.events.push({ id: ++w.id, at: T(w.n), kind, detail: clone(d) }); return w.id; }, mark: async r => { Object.assign(w.ag, r); } });
    w.sign = id => { w.people.find(p => p.id === id).signed_at = T(++w.n); }; w.gone = () => w.mails.map(m => m.kind + ':' + m.to).join(' '); return w; };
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
  expect(w.events.every(e => Object.values(e.detail).every(v => typeof v === 'object' || !/^[A-C]$/.test(v))) && w.events.filter(e => e.kind === 'copy_emailed').length === 4, 'the history shows no ids, and one line for each that went');
  for (const st of ['ended', 'cancelled']) { const z = W(); z.sign('A'); z.ag.status = st; await z.go(); expect(!z.mails.length, st + ': nothing goes'); }
  // signed again after being taken back: that is a new copy
  const q = W(); q.sign('A'); await q.go(); q.sign('A'); await q.go(); expect(q.mails.length === 2, 'a new signature, a new copy');
  // an email that fails: said so, and tried again next time; one person's failure doesn't stop another's
  const f = W(); f.sign('A'); f.sign('B'); f.cut = 'a@example.com'; r = await f.go(); expect(!r.ok && r.sent === 1 && f.mails[0].to === 'b@example.com' && f.pdfs === 1, 'one fails, the other still goes, from one PDF'); f.cut = false; r = await f.go(); expect(r.ok && f.mails.length === 2 && f.mails[1].to === 'a@example.com', 'and the one that failed goes next time');
  const c = W(); c.sign('A'); c.ag.status = 'countersigned'; c.ag.copy_sent_at = T(1); c.cut = true; r = await c.go(); expect(!r.ok && c.ag.copy_error === 'No post' && !c.events.some(e => e.kind === 'copy_emailed') && c.events.some(e => e.kind === 'copy_failed' && e.detail.error === 'No post'), 'the finished copy failed: kept for Tim to see'); c.cut = false; r = await c.go(); expect(r.ok && c.ag.copy_error === null && c.mails.length === 1 && c.ag.copy_sent_at === T(1), 'then goes, and the note clears');
  const o = W(); o.people = [o.people[0]]; o.sign('A'); o.ag.status = 'signed'; await o.go(); expect(o.mails.length === 1 && o.mails[0].kind === 'signed_copy', 'one owner alone: the usual email straight away');
  const n = W(); n.people = [{ id: 'A', legal_name: 'Robin Rbowner', email: '' }]; n.sign('A'); n.ag.status = 'countersigned'; r = await n.go(); expect(!r.ok && /email address/.test(r.error), 'nobody to send to: said so');
  // two asks at once: each copy goes once
  const t1 = W(); t1.sign('A'); await Promise.all([t1.go(), t1.go(), t1.go()]); expect(t1.gone() === 'part_copy:a@example.com', 'three asks at once, one email: ' + t1.gone());
  const t2 = W(); t2.sign('A'); t2.ag.status = 'countersigned'; await Promise.all([t2.go(), t2.go()]); expect(t2.mails.length === 1, 'the finished copy too: ' + t2.gone());
  // B signs while A's PDF is being made: A once, B once, and the names left are as they stand
  const t3 = W(); t3.sign('A'); let other; t3.onpdf = () => { t3.sign('B'); other = t3.go(); }; await t3.go(); await other; expect(t3.mails.length === 2 && ['a', 'b'].every(x => t3.gone().includes('part_copy:' + x + '@')) && t3.mails.every(m => /^.*Sam is still to agree/s.test(m.html) && m.attachments[0].content[0] === 2), 'signed while another\'s was being made: ' + t3.gone());
  // the last one signs while the first one's is being made: no email that says somebody is still to
  const t4 = W(); t4.people = t4.people.slice(0, 2); t4.sign('A'); t4.onpdf = () => { t4.sign('B'); t4.ag.status = 'signed'; }; await t4.go(); expect(t4.gone() === 'signed_copy:a@example.com,b@example.com' && t4.mails[0].attachments[0].content[0] === 2, 'everyone has by then: the usual email instead: ' + t4.gone());
  // the history not taking a line: tried again, and never sent without a line first
  const t5 = W(); t5.sign('A'); t5.nolog = { kind: 'copy_emailed', times: 2 }; r = await t5.go(); await t5.go(); expect(r.ok && t5.mails.length === 1 && t5.events.some(e => e.kind === 'copy_emailed'), 'a line that didn\'t take is written again, and the email isn\'t');
  const t6 = W(); t6.sign('A'); t6.nolog = { kind: 'copy_started', times: 1 }; r = await t6.go(); expect(!r.ok && !t6.mails.length, 'no line, no email'); await t6.go(); expect(t6.mails.length === 1, 'and the next ask sends it');
  // the function stopped half way: held off for a few minutes, then sent
  const t7 = W(); t7.sign('A'); t7.events.push({ id: ++t7.id, at: T(t7.n), kind: 'copy_started', detail: { stage: 'part', who: { id: 'A' } } }); t7.n += 1; await t7.go(); expect(!t7.mails.length, 'another ask looks to be sending it'); t7.n += 5; await t7.go(); expect(t7.mails.length === 1, 'it never did: sent now');
  const t8 = W(); t8.sign('A'); t8.pdf = false; r = await t8.go(); expect(!r.ok && r.error === 'No PDF' && t8.events.some(e => e.kind === 'copy_failed' && e.detail.who.id === 'A'), 'no PDF: written down for Tim'); t8.pdf = true; await t8.go(); expect(t8.mails.length === 1, 'and goes next time');
  // who may ask
  const ID = '11111111-1111-4111-8111-111111111111', SN = '22222222-2222-4222-8222-222222222222', ask = (readable, st, a = ID, sn = SN) => M.mayAsk(a, sn, { readable: async () => readable, state: async () => { if (st === 'x') throw new Error('x'); return st; } });
  expect(await ask(true, null) === true, 'anyone who can read the agreement'); expect(await ask(false, { agreed: { agreement_id: ID } }) === true, 'an owner who has agreed to it by tapping, though it is still a draft they can\'t read');
  expect(!(await ask(false, { agreed: { agreement_id: SN } })) && !(await ask(false, { agreed: null, open: true })) && !(await ask(false, null)) && !(await ask(false, 'x')) && !(await ask(false, { agreed: { agreement_id: undefined } }, undefined)) && !(await ask(false, { agreed: { agreement_id: ID } }, ID, 'nope')), 'nobody else: another agreement, a page only open, no answer, no ids');
  const src = require('fs').readFileSync(path.join(__dirname, '..', '..', 'fn', 'notify.ts'), 'utf8'); expect(/type === "signed"\) \{[\s\S]{0,260}sendCopies\(\{/.test(src) && /type === "signed" \? await mayAsk\(agreement_id, body\.snapshot_id/.test(src) && /if \(!allowed\) return json\(\{ error: "Not allowed" \}, 403\)/.test(src) && /Everyone has now signed the Sole and Exclusive/.test(src), 'notify uses it, with the usual email word for word');
  console.log(JSON.stringify({ out, errs }, null, 1));
})();
