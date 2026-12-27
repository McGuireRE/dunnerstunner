// 105 and 106, what the independent review found: Call, Text and Email never offered to someone who said no; an old goal of an archived person still opens;
// something saved in a goal keeps what is half typed elsewhere on the page; a video still going when the page changes is never lost.
// The invented world is tiles-help's: Ana (C1) sells R1 (L1) and buys (L2), C6 buys (L7), L10 is Dev's (C4) goal on the file R8.
const { chromium } = require('playwright'); const { open, seed, PB, pic } = require('./tiles-help.js');
const errs = [], out = { errs }, ok = (c, m) => { if (!c) errs.push(m); };
const world = () => { const s = seed(), m = (id, contact_id, kind, value) => ({ id, contact_id, kind, value, value_norm: value.replace(/\s/g, ''), is_primary: true, source: 'tim', created_at: s.leads[0].created_at });
  s.crm_contact_methods = [m('M1', 'C1', 'mobile', '021 555 0101'), m('M2', 'C1', 'email', 'ana@example.com'), m('M3', 'C2', 'mobile', '021 555 0102'), m('M4', 'C2', 'email', 'ben@example.com'), m('M5', 'C3', 'mobile', '64 21 555 0103')];
  const t = s.leads[0].created_at; s.report_signups = [{ id: 'S1', first_name: 'Ana', last_name: 'Sample', email: 'ana@example.com', mobile: '021 555 0101', mainly: 'buying', contact_id: 'C1', lead_id: 'L2', consent: true, created_at: t, suburbs_viewed: [], open_count: 0 }];
  s.person_links.push({ id: 'PLD', source: 'lead', source_id: 'L7', contact_id: 'C6', property_id: null, role: 'buyer', matched_by: 'new', doubt: 'They have the same name.', doubt_contact_id: 'C5', created_at: t }); return s; };
(async () => {
  const b = await chromium.launch();
  for (const [width, scheme] of [[390, 'light'], [1280, 'dark']]) {
    const T = await open(b, { width, scheme, errs, seed: world }), p = T.p, S = `${width}: `, at = () => new URL(p.url()).pathname.replace(/^.*?\/portal\//, '');
    const edit = (fn, a) => p.evaluate(([f, x]) => { const d = JSON.parse(localStorage.getItem('mockdb')); (0, eval)('(' + f + ')')(d, x); localStorage.setItem('mockdb', JSON.stringify(d)); }, [String(fn), a]);
    let asked = 0; p.on('dialog', d => { if (/not saved yet/.test(d.message()) || d.type() === 'beforeunload') asked++; });
    const leave = async () => { asked = 0; await p.evaluate(() => document.querySelector('#pNav a[data-plink="people"]').click()); await T.wait(900); return asked; };
    const type = (id, v) => p.$eval('#' + id, (e, x) => { for (let d = e.closest('details'); d; d = d.parentElement.closest('details')) d.open = true; e.value = x; e.dispatchEvent(new Event('input', { bubbles: true })); }, v), val = id => p.$eval('#' + id, e => e.value).catch(() => 'gone'), tap = async (s, ms) => { await p.$eval(s, e => e.click()); await T.wait(ms || 1500); };
    const reach = async c => { await T.go('people/' + c, 1300); return (await T.all('#pfReach a')).join(); };
    try {
      // ── the quick buttons ──
      ok(await reach('C3') === 'Call', S + 'a mobile written a way that can\'t be checked against the stops: no Text: ' + await reach('C3'));
      const links = () => p.$$eval('#ldReport a[href^="tel:"], #ldReport a[href^="mailto:"]', l => l.length); await T.go('people/C1', 1300); ok(await links() === 2, S + 'the sales report\'s number and email can be tapped: ' + await links());
      await edit(d => { d.crm_contacts.find(x => x.id === 'C1').status = 'do_not_contact'; }); await T.go('people/C1', 1300); ok(await links() === 0 && /021 555 0101/.test(await T.txt('#ldReport')), S + 'do not contact: plain words there too'); await edit(d => { d.crm_contacts.find(x => x.id === 'C1').status = 'active'; });
      ok(await reach('C1') === 'Call,Text,Email', S + 'all three for someone who has said nothing: ' + await reach('C1'));
      await edit(d => { d.crm_contacts.find(x => x.id === 'C1').marketing_consent = 'opted_out'; }); ok(await reach('C1') === 'Call,Text', S + 'no to emails: no Email');
      await edit(d => { d.text_log = [{ id: 'TX1', to_norm: '+64215550101', status: 'note', purpose: 'stop', created_at: new Date().toISOString() }]; }); ok(await reach('C1') === 'Call', S + 'a number that asked the texts to stop: no Text');
      ok(await reach('C2') === 'Call,Text,Email', S + 'and nobody else changes');
      await edit(d => { d.outreach_stops = [{ id: 'OS1', contact_id: 'C2', lifted_at: null }]; }); ok(await reach('C2') === '', S + 'a letter answered "do not contact": none of them');
      await edit(d => { d.outreach_stops[0].lifted_at = new Date().toISOString(); }); ok(await reach('C2') === 'Call,Text,Email', S + 'lifted: back');
      await edit(d => { d.crm_contacts.find(x => x.id === 'C2').status = 'do_not_contact'; }); ok(await reach('C2') === '', S + 'marked do not contact: none of them'); await edit(d => { d.crm_contacts.find(x => x.id === 'C2').status = 'active'; });
      await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_person_reach')); ok(await reach('C2') === '' && await T.has('[data-pf-name]'), S + 'not known: none of them, and the page still opens'); await p.evaluate(() => localStorage.removeItem('mockFailRpc'));

      // ── typed in one part of a goal, saved in another; and "I've connected" ──
      await edit(d => { d.crm_contacts.find(x => x.id === 'C1').marketing_consent = 'unknown'; d.text_log = []; });
      await T.go('people/C1/goals/L1', 1500); await type('ldENotes', 'half a note'); await type('ldStepT', 'Ring them'); await tap('#ldStepSave');
      ok(await val('ldENotes') === 'half a note' && /Ring them/.test(await T.txt('#ldStepV')), S + 'a note half typed is still there after the step is saved: ' + await val('ldENotes')); await tap('#pfConnect'); ok(await val('ldENotes') === 'half a note' && await T.has('#pfUndo'), S + 'and after "I\'ve connected"');
      ok(await leave() === 1, S + 'leaving still asks: ' + asked); await edit(d => { Object.assign(d.crm_contacts.find(x => x.id === 'C1'), { relationship: 'lead' }); });
      await T.go('people/C1/goals/L1', 1500); await type('ldENotes', 'a whole note'); await tap('#ldESave'); ok(await val('ldENotes') === 'a whole note' && await leave() === 0, S + 'saved: leaving doesn\'t ask');
      await T.go('people/C1/goals/L1', 1500); await type('ldStepT', 'half a step'); await tap('#ldCloseGo'); await p.$eval('input[name="ldWhy"]', e => { e.checked = true; }); await tap('#ldCloseGo', 0); await p.waitForFunction(() => /couldn't be kept/.test(document.body.textContent), null, { timeout: 6000 }).catch(() => errs.push(S + 'what has nowhere to go back to is said')); await T.go('people/C1/goals/L1', 1300); await tap('#ldReopen');
      // saved elsewhere on the page: what is half typed in the goal stays, and leaving asks
      await type('ldENotes', 'half in the goal'); await type('ppNotes', 'Likes a garden'); await tap('#ppSave', 1800); ok(await val('ldENotes') === 'half in the goal' && await val('ppNotes') === 'Likes a garden' && await leave() === 1, S + 'their own notes saved: ' + await val('ldENotes') + ' / asked ' + asked);
      // "Add a goal" half filled in for a buyer, then connected: still the buyer's boxes
      await edit(d => { d.crm_contacts.find(x => x.id === 'C1').relationship = 'lead'; }); await T.go('people/C1/goals/L1', 1500); await tap('input[name="pgKind"][value="buyer"]', 100); const shown = () => p.$$eval('[id^="pg"]', l => l.filter(e => !e.closest('[hidden]')).map(e => e.id).join()); const was = await shown(); await tap('#pfConnect', 1800); ok(await p.isChecked('input[name="pgKind"][value="buyer"]') && await shown() === was, S + 'a goal half added keeps its own boxes: ' + was + ' / ' + await shown());
      await edit(d => { d.crm_contacts.find(x => x.id === 'C1').relationship = 'lead'; });
      // a slow signal: what is typed while a save or a redraw is under way is kept, and leaving asks all along
      const slow = ms => p.evaluate(x => x ? localStorage.setItem('mockSlowRpc', JSON.stringify(x)) : localStorage.removeItem('mockSlowRpc'), ms);
      await T.go('people/C1/goals/L1', 1500); await slow({ agent_person_reach: 2500, agent_lead_get: 2500 }); await type('ldENotes', 'first words'); await tap('#ldStepSave', 900); await type('ldENotes', 'first words and more'); asked = 0; await T.wait(5500);
      ok(await val('ldENotes') === 'first words and more', S + 'typed while it was drawn again: ' + await val('ldENotes')); await type('ppNotes', 'Saved bit'); await tap('#ppSave', 900); await type('ppNotes', 'Saved bit, then more'); await type('ldESaid', 'they said'); await T.wait(5500);
      ok(await val('ppNotes') === 'Saved bit, then more' && await val('ldESaid') === 'they said', S + 'typed on in the box just saved: ' + await val('ppNotes') + ' / ' + await val('ldESaid')); ok((await T.db()).crm_contacts.find(x => x.id === 'C1').notes === 'Saved bit', S + 'and what was sent is what was saved');
      await edit(d => { d.crm_contacts.find(x => x.id === 'C1').relationship = 'lead'; }); await T.go('people/C1/goals/L1', 5000); await type('ppNotes', 'only about Ana'); await tap('#pfConnect', 900); ok(await leave() === 1, S + 'leaving while it is drawn again asks: ' + asked); await p.evaluate(() => { history.pushState(null, '', '/portal/people/C2'); dispatchEvent(new PopStateEvent('popstate')); }); await T.wait(6500);
      ok(/^people\/C2/.test(at()) && await val('ppNotes') === '', S + 'and nothing typed about one person lands on another: ' + await val('ppNotes')); await slow(null); await edit(d => { d.crm_contacts.find(x => x.id === 'C1').relationship = 'lead'; });
      // half typed about them, then a tag taken off; and a tap on where a lead came from
      await T.go('people/C1/goals/L1', 1500); await type('ppNotes', 'half about them'); await tap('#ldStepDone', 1800); ok(await val('ppNotes') === 'half about them', S + 'a step ticked: ' + await val('ppNotes')); const rm = '[data-ptrm], [data-tagoff], #ppTags [data-tag]'; if (await T.has(rm)) { await tap(rm, 1800); ok(await val('ppNotes') === 'half about them' && await leave() === 1, S + 'a tag taken off: ' + await val('ppNotes') + ' / asked ' + asked); }
      await T.go('people/C1/goals/L1', 1500); await type('ldENotes', 'half a note'); await tap('#ldPage [data-la="source"]', 1200); ok(await leave() === 1, S + 'a source tapped: leaving still asks: ' + asked);
      // the street address, saved from the goal: said plainly
      await T.go('people/C1/goals/L1', 1500); await type('ldAddr', '77 Made Up Road, Dunedin'); await tap('#ldAddrSave', 0); await p.waitForFunction(() => /Address saved|couldn't be kept/.test(document.querySelector('#toast').textContent), null, { timeout: 6000 }).catch(() => {}); ok(/Address saved/.test(await T.txt('#toast')), S + 'the address: ' + await T.txt('#toast'));
      // whom a touch was with is not something typed
      await T.go('people/C2/goals/L6', 1500); await p.$eval('#ldTouchWho', e => { e.value = 'C5'; e.dispatchEvent(new Event('input', { bubbles: true })); e.dispatchEvent(new Event('change', { bubbles: true })); }); await type('ldTouchSum', 'Rang them'); await tap('[data-touch="call"]', 2000); ok(await leave() === 0, S + 'a touch logged: leaving doesn\'t ask');
      // saved, but the goal can't be read back: the rest still counts as typed, and what was saved doesn't
      await T.go('people/C1/goals/L1', 1500); await type('ppNotes', 'half a word on them'); await type('ldPName', 'Someone Told'); await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_lead_get')); await tap('#ldPSave', 1500); await p.evaluate(() => localStorage.removeItem('mockFailRpc')); ok(await val('ldPName') === '' && await val('ppNotes') === 'half a word on them' && await leave() === 1, S + 'saved and not read back: ' + await val('ldPName') + ' / asked ' + asked);
      // the join puts both sets of notes on the one kept: words typed over the old ones never go over those
      await edit(d => { const o = (x, n) => { d.crm_contacts.find(c => c.id === x).notes = n; }; o('C5', 'Kept notes'); o('C6', 'Joined notes'); });
      const before = await T.db(); await T.go('people/C6/goals/L7', 1500); await type('ppNotes', 'Joined notes, and more'); await tap('[data-dsame]', 0); await p.waitForFunction(() => /couldn't be kept/.test(document.querySelector('#toast').textContent), null, { timeout: 6000 }).catch(() => errs.push(S + 'same person: not told that his words weren\'t kept')); await T.wait(300);
      ok(/^people\/C5/.test(at()) && /Kept notes/.test(await val('ppNotes')) && !/and more/.test(await val('ppNotes')), S + 'same person: the kept notes are there: ' + await val('ppNotes')); await edit((d, x) => { Object.keys(x).forEach(k => { d[k] = x[k]; }); }, before);
      // "Same person" inside the goal, with something half typed on the page: he lands on the one kept, and the goal with them
      await T.go('people/C6/goals/L7', 1500); await type('ldENotes', 'half a note'); await tap('[data-dsame]', 2500); ok(/^people\/C5/.test(at()) && await val('ldENotes') === 'half a note', S + 'same person: ' + at() + ' ' + await val('ldENotes')); await T.go('people/C1', 1300);

      // ── two saves close together, and what a small button may count as its own ──
      const lead = () => edit(d => { d.crm_contacts.find(x => x.id === 'C1').relationship = 'lead'; }), fail = n => p.evaluate(x => x ? localStorage.setItem('mockFailRpc', x) : localStorage.removeItem('mockFailRpc'), n || '');
      await lead(); await T.go('people/C1/goals/L1', 1500); await slow({ agent_person_reach: 2500 }); await type('ppNotes', 'half words'); await type('ppMKind', 'phone'); await type('ppMValue', '03 555 0177'); await tap('#ppMSave', 1200); await tap('#pfConnect', 6500); await slow(null);
      ok(await val('ppNotes') === 'half words' && await val('ppMValue') === '' && await leave() === 1, S + 'two saves close together: ' + await val('ppNotes') + ' / ' + await val('ppMValue') + ' / asked ' + asked);
      await lead(); await T.go('people/C1/goals/L1', 1500); await type('ppMValue', '03 555 01'); await tap('[data-pen="names"]', 300); await type('ppNPref', 'Annie'); await tap('#ppNSave', 1500); ok(await val('ppMValue') === '03 555 01' && await leave() === 1, S + 'a name saved, a number half typed: ' + await val('ppMValue') + ' / asked ' + asked);
      await T.go('people/C1/goals/L1', 1500); await type('piAddr', '12 Half Typed Street'); await tap('#ptAdd', 500); await type('ptQ', 'Surf'); await T.wait(200); await tap('#ptList [data-tagon]', 1500); ok(await val('piAddr') === '12 Half Typed Street' && await leave() === 1, S + 'a tag put on, a home half typed: ' + await val('piAddr') + ' / asked ' + asked);
      // a save with several calls: what is typed on while they go is kept, and what was there at the press is what is saved
      await T.go('people/C1/goals/L1', 1500); await slow({ agent_contact_save: 1200 }); await type('ppNotes', 'First'); await type('ppMot', 'moving'); await tap('#ppSave', 500); await type('ppNotes', 'First and more words'); await T.wait(4500); await slow(null);
      ok(await val('ppNotes') === 'First and more words' && (await T.db()).crm_contacts.find(x => x.id === 'C1').notes === 'First' && await leave() === 1, S + 'typed on during a longer save: ' + await val('ppNotes') + ' / asked ' + asked);
      // saved, but the page can't be read back: the box is empty, so a second tap can't save it twice
      const notes = async () => JSON.stringify(await T.db()).split('Seen from the road').length - 1;
      await T.go('properties/R3', 1500); await type('ldPNote', 'Seen from the road'); await fail('agent_home_profile'); await tap('#ldPNoteSave', 1500); await fail(); const once = await notes(); await tap('#ldPNoteSave', 1500); ok(once > 0 && await notes() === once && await val('ldPNote') === '' && await leave() === 0, S + 'a note on a home, not read back: ' + once + ' then ' + await notes() + ' / asked ' + asked);
      // told that something couldn't be kept: leaving doesn't then ask about a box that has gone
      await T.go('people/C1/goals/L1', 1500); await tap('[data-pen="names"]', 300); await type('ppNPref', 'Half'); await tap('#pfConnect', 1800); ok(!(await T.has('#ppNPref')) && await leave() === 0, S + 'after "couldn\'t be kept": asked ' + asked); await lead();

      // ── a save that stops half way: what didn't go stays on the page, and leaving asks ──
      const nth = x => p.evaluate(v => { localStorage.setItem('mockFailNth', v); localStorage.removeItem('mockFailNthSeen'); }, x), pick = s => p.$eval(s, e => { e.checked = true; e.dispatchEvent(new Event('change', { bubbles: true })); });
      await T.go('people/C1/goals/L1', 1500); await type('ppNotes', 'N one'); await type('ppMot', 'moving south'); await nth('agent_contact_save:2'); await tap('#ppSave', 1500); await tap('#pfConnect', 1800);
      ok(await val('ppNotes') === 'N one' && await val('ppMot') === 'moving south' && await leave() === 1, S + 'wants not saved, then another save: ' + await val('ppNotes') + ' / ' + await val('ppMot') + ' / asked ' + asked); await lead();
      // a goal added, its next step not: he is told, the words stay, and the button sends only what is left
      const goals = async () => (await T.db()).leads.length, had = await goals(); await T.go('people/C1/goals/L1', 1500); await pick('[name=pgPlace][value=unknown]'); await type('pgStep', 'Ring next week'); await type('pgDue', '2027-01-05'); await nth('agent_lead_step:1'); await tap('#pgSave', 1500);
      ok(/The goal is added, but the next step didn't save/.test(await T.txt('#ppAddGoal')) && await val('pgStep') === 'Ring next week', S + 'the step didn\'t go: ' + await val('pgStep')); ok(!(await T.side()), S + 'no sideways scroll');
      await tap('#pgSave', 2000); ok(await goals() === had + 1 && /Ring next week/.test(await T.txt('#ldPage')) && await val('pgStep') === '' && await leave() === 0, S + 'the rest sent, on the same goal: ' + had + ' then ' + await goals() + ' / asked ' + asked);
      await T.go('people/C1/goals/L1', 1500); await pick('[name=pgKind][value=buyer]'); await type('pgBWish', 'A north facing deck'); await nth('agent_lead_want:1'); await tap('#pgSave', 1500); ok(/what they want didn't save/.test(await T.txt('#ppAddGoal')), S + 'the wants didn\'t go: ' + await T.txt('#ppAddGoal'));
      await tap('#pgSave', 2000); ok(await goals() === had + 2 && /north facing deck/.test(JSON.stringify((await T.db()).crm_profiles.filter(x => x.lead_id))) && await leave() === 0, S + 'the wants sent: ' + await goals() + ' / asked ' + asked);
      await T.go('people/C1/goals/L1', 1500); await pick('[name=pgPlace][value=unknown]'); await type('pgStep', 'Ring in spring'); await type('pgDue', '2027-09-05'); await nth('agent_lead_step:1'); await tap('#pgSave', 1500); ok(await leave() === 1, S + 'leaving with the step not sent: asked ' + asked);
      // an email change still waiting for his Yes isn't saved: leaving asks
      const ppl = (await T.db()).property_people; await edit(d => { d.crm_contact_methods.push({ id: 'M77', contact_id: 'C1', kind: 'email', value: 'signin@example.com', value_norm: 'signin@example.com', source: 'tim', created_at: new Date().toISOString() }); const x = d.property_people.find(z => z.role === 'owner') || {}; x.contact_id = 'C1'; x.email = 'signin@example.com'; });
      await T.go('people/C1/goals/L1', 1500); await tap('[data-pen="m:M77"]', 400); await type('ppMEVal', 'new.signin@example.com'); await tap('#ppMESave', 1200); ok(await T.has('#ppMEYes') && await leave() === 1, S + 'an email change not yet agreed: ' + await T.has('#ppMEYes') + ' / asked ' + asked); await edit((d, x) => { d.property_people = x; d.crm_contact_methods = d.crm_contact_methods.filter(m => m.id !== 'M77'); }, ppl);
      // a price that isn't a number is said, not dropped
      await T.go('people/C1/goals/L1', 1500); await type('ppHope', 'about 700k'); await tap('#ppSave', 1200); ok(/Type the price as a number/.test(await T.txt('#ppEdit')) && await val('ppHope') === 'about 700k', S + 'a price in words: ' + await val('ppHope')); await type('ppHope', '$700,000'); await tap('#ppSave', 1800); ok(await val('ppHope') === '700000', S + 'and as a number: ' + await val('ppHope'));

      // the rest of a goal is remembered however often the page is drawn again: never a second goal, and what has saved can't be typed over there
      const n0 = await goals(); await T.go('people/C1/goals/L1', 1500); await pick('[name=pgKind][value=buyer]'); await type('pgBMin', '500000'); await type('pgStep', 'Send three homes'); await type('pgDue', '2027-03-05'); await nth('agent_lead_step:1'); await tap('#pgSave', 1500);
      ok(await p.$eval('#pgBMin', e => e.disabled) && !(await p.$eval('#pgStep', e => e.disabled)), S + 'the price has saved, the step can be typed'); await type('ppNotes', 'Another note'); await tap('#ppSave', 1800);
      ok(await T.txt('#pgSave') === 'Save the rest' && await val('pgStep') === 'Send three homes' && /the next step didn't save/.test(await T.txt('#ppAddGoal')), S + 'after another save: ' + await T.txt('#pgSave')); await tap('#pgSave', 2000);
      ok(await goals() === n0 + 1 && /Send three homes/.test(await T.txt('#ldPage')) && /500,000/.test(await T.txt('#ldPage')) && await T.txt('#pgSave') === 'Add the goal' && await leave() === 0, S + 'one goal, with both: ' + n0 + ' then ' + await goals() + ' / asked ' + asked);
      // wants that saved on a first try, cleared before the second, are cleared
      await edit(d => { d.crm_profiles = d.crm_profiles.filter(x => x.contact_id !== 'C1' || x.lead_id); }); await T.go('people/C1/goals/L1', 1500); await type('ppMot', 'Downsizing'); await type('ppMin', '400000'); await nth('agent_contact_save:3'); await tap('#ppSave', 1500); await type('ppMot', ''); await tap('#ppSave', 1800); ok(await val('ppMot') === '' && await val('ppMin') === '400000', S + 'cleared on the second try: ' + await val('ppMot') + ' / ' + await val('ppMin'));
      // DNC: Call and Text go at once even when the page can't be read again, and come back when it is taken off
      await T.go('people/C1/goals/L1', 1500); ok(await T.has('#pfReach'), S + 'Call and Text to begin with'); await fail('agent_person_get'); await tap('#ppMarkOn', 1500); ok(!(await T.has('#pfReach')) && await T.has('#ppDncTag') && /You marked them/.test(await T.txt('#ppMark')), S + 'marked, not read again: ' + await T.txt('#ppMark')); await fail();
      await T.go('people/C1/goals/L1', 1500); ok(!(await T.has('#pfReach')), S + 'marked: none'); await tap('#ppMarkOff', 200); await tap('#ppMarkOff', 1800); ok(await T.has('#pfReach') && await T.has('#ppStop'), S + 'taken off: back, and letters are still stopped'); await tap('#ppLetGo', 2000); ok(await T.has('#pfReach') && !(await T.has('#ppStop')), S + 'letters let go');
      // a marked person beside a home's lead, and on its tile in Properties
      await edit(d => { d.crm_contacts.find(x => x.id === 'C2').status = 'do_not_contact'; }); await T.go('properties', 1500); ok((await p.$$eval('#pPropList .lt:has(abbr.dnc)', l => l.length)) > 0 && !(await T.side()), S + 'DNC on the tile in Properties'); await T.go('properties/R3', 1500); const hs = await T.txt('#hmGoals summary'); ok(await T.has('#hmPeople abbr.dnc') === await T.has('#hmGoals summary abbr.dnc'), S + 'and on its lead: ' + hs); await edit(d => { d.crm_contacts.find(x => x.id === 'C2').status = 'active'; });

      // ── a goal whose person is archived ──
      await edit(d => { const t = new Date().toISOString(); ['C5', 'C6'].forEach(c => { d.crm_contacts.find(x => x.id === c).archived_at = t; }); d.leads.filter(l => l.id === 'L7').forEach(l => { l.status = 'closed'; l.closed_reason = 'no_reply'; l.closed_at = t; }); });
      await T.go('leads/L7', 1400); ok(await T.has('#ldAlone #ldPage') && /Closed/.test(await T.txt('#ldAlone')), S + 'a buyer\'s goal by itself: ' + at() + ' ' + (await T.txt('#main')).slice(0, 80)); ok(!(await T.side()), S + 'no sideways scroll');
      await edit(d => { const t = new Date().toISOString(); d.crm_contacts.filter(x => ['C2', 'C5'].includes(x.id)).forEach(x => { x.archived_at = t; }); d.leads.filter(l => l.id === 'L6').forEach(l => { l.status = 'closed'; l.closed_reason = 'no_reply'; l.closed_at = t; }); });
      await T.go('leads/L6', 1400); ok(/^properties\/R5/.test(at()) && await T.has('[data-pf-name]'), S + 'a seller\'s goal on its home: ' + at());

      // ── half typed elsewhere on the page ──
      const half = async () => p.evaluate(() => { const x = [...document.querySelectorAll('#main textarea, #main input')].find(e => !e.closest('#ldPage') && !e.hasAttribute('data-nodirty') && (e.tagName === 'TEXTAREA' || e.type === 'text') && !e.value); if (!x) return ''; x.value = 'half typed words'; x.dataset.half = '1'; x.dispatchEvent(new Event('input', { bubbles: true })); return x.id || x.name || 'a box'; });
      const kept = () => p.$eval('[data-half]', e => e.value).catch(() => 'gone');
      for (const [page, goal] of [['people/C1/goals/L1', 'L1'], ['leads/L10', 'L10']]) {
        await T.go(page, 1500); const box = await half(); ok(box, S + page + ': nothing to type in'); await p.$eval('#ldStepT', e => { for (let d = e.closest('details'); d; d = d.parentElement.closest('details')) d.open = true; e.value = 'Drop in a card'; });
        await p.$eval('#ldStepSave', e => e.click()); await T.wait(1300);
        ok(await kept() === 'half typed words', `${S}${page}: ${box} is kept: ${await kept()}`); ok(/Drop in a card/.test(await T.txt('#ldPage')) && await p.locator('#ldPage').count() === 1, S + page + ': and the goal shows its new step');
        const line = await T.txt(`[data-goal="${goal}"] > summary`); ok(goal === 'L10' || /Drop in a card/.test(line), S + page + ': and on its line: ' + line);
        ok(await leave() === 1, S + page + ': leaving asks: ' + asked); await T.go(page, 1500); await half(); await p.$eval('#ldStepT', e => { for (let d = e.closest('details'); d; d = d.parentElement.closest('details')) d.open = true; });
        await p.$eval('[data-half]', e => { e.value = ''; }); await p.$eval('#ldStepT', e => { e.value = 'Ring in the morning'; }); await p.$eval('#ldStepSave', e => e.click()); await T.wait(1500); ok(!(await T.has('[data-half]')) && /Ring in the morning/.test(await T.txt('#ldPage')), S + page + ': nothing half typed: the whole page is drawn again');
      }

      // a property file: its own Save keeps what is half typed in the lead on it
      await T.go('properties/R8', 1800); await type('ldENotes', 'half in the lead'); const sv = await T.has('#pfSave'); if (sv) await tap('#pfSave', 2500); ok(sv && await val('ldENotes') === 'half in the lead' && await leave() === 1, S + 'the file saved: ' + sv + ' ' + await val('ldENotes') + ' / asked ' + asked);

      // ── a video still going when the page is drawn again, and when he goes to another ──
      await T.go('properties/R3', 1500);
      const clip = Buffer.from(await p.evaluate(async () => { const c = document.createElement('canvas'); c.width = 320; c.height = 180; const g = c.getContext('2d'), r = new MediaRecorder(c.captureStream(20), { mimeType: 'video/webm' }), parts = []; r.ondataavailable = e => parts.push(e.data); let n = 0; const t = setInterval(() => { g.fillStyle = n++ % 2 ? '#5A7F9C' : '#9C7F5A'; g.fillRect(0, 0, 320, 180); }, 50);
        r.start(); await new Promise(x => setTimeout(x, 700)); await new Promise(x => { r.onstop = x; r.stop(); }); clearInterval(t); return [...new Uint8Array(await new Blob(parts).arrayBuffer())]; }));
      const send = async (page, n) => { await T.go(page, 1500); await p.click('[data-pf-pictures]'); await T.wait(800); await p.evaluate(() => localStorage.setItem('mockUploadDelay', '1500')); await p.setInputFiles('#pfPicAdd', { name: `clip${n}.webm`, mimeType: 'video/webm', buffer: Buffer.concat([clip, Buffer.alloc(n)]) }); await T.wait(700); };
      const got = async own => (await T.db()).property_documents.filter(x => Object.keys(own).every(k => x[k] === own[k]) && x.video_path).length, header = a => T.rpc('agent_profile_pics', Object.assign({ p_contact: null, p_property: null }, a)).then(r => r.data.header || {});
      await send('people/C1', 1); await p.$eval('#pfConnect', e => e.click()); await p.waitForSelector('#pfUndo'); await T.wait(5500);
      ok(await got({ contact_id: 'C1' }) === 1, S + 'drawn again: the video is filed'); ok(!!(await header({ p_contact: 'C1' })).video, S + 'and picked: ' + JSON.stringify(await header({ p_contact: 'C1' }))); await p.waitForSelector('[data-pf-bg] video', { timeout: 5000 }).catch(() => errs.push(S + 'and shows on the page he is on'));
      await send('properties/R3', 2); await p.evaluate(() => { const a = document.createElement('a'); a.href = 'https://packages.dunnerstunner.co.nz/portal/people'; a.dataset.link = 'people'; document.body.appendChild(a); }); await p.evaluate(() => { history.pushState(null, '', '/portal/people'); dispatchEvent(new PopStateEvent('popstate')); }); await T.wait(6000);
      ok(at() === 'people', S + 'on another page: ' + at()); ok(await got({ property_id: 'R3' }) === 1 && !!(await header({ p_property: 'R3' })).video, S + 'gone to another page: the video is filed and picked');
      // drawn again, and another picked while it was going: his newer pick stays
      await p.evaluate(() => localStorage.removeItem('mockUploadDelay')); await edit(d => { d.crm_contacts.find(x => x.id === 'C1').relationship = 'lead'; }); await send('people/C1', 5); await tap('#pfConnect', 1000); await T.rpc('agent_profile_picture', { p_contact: 'C1', p_property: null, p_slot: 'header', p: { doc: 'D2' } }); await T.wait(5000);
      ok((await header({ p_contact: 'C1' })).doc === 'D2' && await got({ contact_id: 'C1' }) === 2, S + 'the newer pick stays, and the video is filed: ' + JSON.stringify(await header({ p_contact: 'C1' })));
      // or "Show none" while it was going
      await T.rpc('agent_profile_picture', { p_contact: 'C1', p_property: null, p_slot: 'header', p: {} }); await edit(d => { d.crm_contacts.find(x => x.id === 'C1').relationship = 'lead'; }); await p.evaluate(() => localStorage.removeItem('mockUploadDelay')); await send('people/C1', 6); await tap('#pfConnect', 1000); await T.rpc('agent_profile_picture', { p_contact: 'C1', p_property: null, p_slot: 'header', p: { none: true } }); await T.wait(5000);
      ok(!(await header({ p_contact: 'C1' })).doc && await got({ contact_id: 'C1' }) === 3, S + 'Show none stays: ' + JSON.stringify(await header({ p_contact: 'C1' })));
      // the page not drawn again: a pick made while it was going still stays
      await T.rpc('agent_profile_picture', { p_contact: 'C1', p_property: null, p_slot: 'header', p: {} }); await p.evaluate(() => localStorage.removeItem('mockUploadDelay')); await send('people/C1', 7); await p.click('[data-pf-none]'); await T.wait(5500);
      ok(!(await header({ p_contact: 'C1' })).doc && await got({ contact_id: 'C1' }) === 4 && /What you picked since/.test(await T.txt('#pfPicsSaid')), S + 'picked while it was going: ' + await T.txt('#pfPicsSaid'));
      // it didn't go, and he has moved on: he is told
      await send('properties/R2', 3); await p.evaluate(() => { localStorage.setItem('mockFailRpc', 'agent_photo_video'); history.pushState(null, '', '/portal/people'); dispatchEvent(new PopStateEvent('popstate')); });
      await p.waitForFunction(() => /didn't send\. Its still picture is filed/.test(document.body.textContent), null, { timeout: 8000 }).catch(() => errs.push(S + 'moved on, and not told that the video didn\'t send')); await p.evaluate(() => { localStorage.removeItem('mockFailRpc'); localStorage.removeItem('mockUploadDelay'); });
    } catch (e) { errs.push(S + String(e.message || e).split('\n').slice(0, 3).join(' ') + ' ' + ((e.stack || '').match(/review\.test\.js:\d+/) || [''])[0]); }
    await T.ctx.close();
  }
  await b.close(); console.log(JSON.stringify(out, null, 1));
})();
