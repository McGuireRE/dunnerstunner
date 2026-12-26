// 107, a do-not-contact mark LockedOn gave that is held until its person comes in by another way: met on a run (with a name, and with the name added in
// To tidy after), kept from a letter's reply, renamed on their page, and archived and brought back. Each says it, everything closes, and no earlier
// "no" of theirs is blamed. And what the page says of letters. 390 px and a laptop, light and dark. Everyone is invented.
const { chromium } = require('playwright'); const H = require('./pipeline-help.js');
const errs = [], out = {};
(async () => {
  const b = await chromium.launch(), ok = (c, m) => { if (!c) errs.push(m); };
  for (const [width, scheme] of [[390, 'light'], [1440, 'dark']]) { const T = await H.open(b, { width, scheme, errs }), p = T.p, w = `${width} ${scheme}: `;
    const c = async n => { const d = await T.db(), x = d.crm_contacts.find(y => y.display_name === n); if (!x) return null; const l = d.crm_contact_methods.filter(m => m.contact_id === x.id); return { id: x.id, st: x.status, no: x.marketing_consent, arch: !!x.archived_at, open: l.filter(m => !m.opted_out_at).length, all: l.length }; }, shut = x => !!x && x.st === 'do_not_contact' && x.open === 0;
    const toast = () => p.evaluate(() => [...document.querySelectorAll('.toast')].map(x => x.textContent).join(' ')), says = t => p.evaluate(s => document.body.innerText.includes(s), t), side = async m => ok(!(await T.side()), w + 'no sideways scroll: ' + m);
    await T.go('leads/lockedon', 900); if (!(await T.has('#loPick'))) await p.click('[data-loother]');
    await p.setInputFiles('#loPick', { name: 'x.csv', mimeType: 'text/csv', buffer: Buffer.from('Property ID,Address,Suburb,Status,Name,Email,Mobile,Do Not Contact\n' + [['Uma Metlater', '', '021 555 0901'], ['Vic Namelater', '', '021 555 0902'], ['Wes Lettered', '', '021 555 0903'], ['Xia Renamed', 'xia@example.com', '']].map(([n, e, f], i) => `M${i},13${i} Brandnew Street,Kaikorai,Sold,${n},${e},${f},Yes`).join('\n') + '\n') }); await T.wait(400);
    await p.click('#loCheck'); await T.wait(600); await p.click('#loIn'); await T.wait(700); ok(!(await c('Uma Metlater')), w + 'nobody is here yet: the marks are held');

    // ── met on a run, with a name ──
    const chip = (k, t) => p.evaluate(([a, s]) => { const e = [...document.querySelectorAll(`#mtPage [data-chipset="${a}"] label, #mtPage [data-chipset="${a}"] .ichip`)].find(x => x.textContent.trim() === s); (e.querySelector('input') || e).click(); }, [k, t]);
    const meet = async (first, phone) => { await chip('met_who', 'Neighbour'); await chip('met_sit', 'Happy to get updates'); if (first) await p.fill('#mtFirst', first); await p.fill('#mtPhone', phone); await p.click('#mtNext'); await T.wait(1200); return T.txt('#bn-mtNext'); };
    await T.go('leads/met/door', 700); await p.fill('#mtName', 'Brandnew Street, Kaikorai'); await p.click('#mtGo'); await T.wait(900);
    out.met = await meet('Uma Metlater', '021 555 0901'); let x = await c('Uma Metlater'); ok(/LockedOn says do not contact for this phone number\. Added with emails off\./.test(out.met) && !/said no to emails before/.test(out.met) && shut(x), w + 'met with a name: ' + out.met + JSON.stringify(x)); await side('the run');
    // ── met with a phone only, and named in To tidy ──
    out.phone = await meet('', '021 555 0902'); ok(!/LockedOn says/.test(out.phone), w + 'with no name, nothing is said: ' + out.phone); await T.go('', 1400);
    { const d = await T.db(), m = d.crm_contact_methods.find(y => y.value_norm === '0215550902'), li = p.locator('#pTidy li', { has: p.locator(`a[data-plink="people/${m.contact_id}"]`) }); await li.locator('[data-tdname]').click(); await li.locator('input[id^="tdN_"]').fill('Vic Namelater'); await li.locator('[data-tdsave]').click(); await T.wait(1200); }
    out.tidy = await toast(); x = await c('Vic Namelater'); ok(/LockedOn says do not contact for this [a-z ]+\. Added with emails off\./.test(out.tidy) && !/said no to emails before/.test(out.tidy) && shut(x), w + 'and the name after: ' + out.tidy + JSON.stringify(x)); await side('Home');

    // ── kept from a letter's reply ──
    await T.rpc('agent_outreach_file', { p_batch: { format: 'mre.outreach/1', batch: 'rb-marks', name: 'Rb marks', kind: 'letter', suburb: 'Kaikorai', rows: [{ address: '141 Brandnew Street', names: 'Wes Lettered' }] } }); let d = await T.db(); const r = d.outreach_rows.find(y => /141 Brandnew/.test(y.address)); ok(r.send + ' ' + r.why === 'left_out stop' && /^Wes Lettered \(marked in LockedOn\)$/.test((d.outreach_stops.find(y => y.id === r.flags[0].stop) || {}).names), w + 'their letter is left out, by the name LockedOn gave: ' + JSON.stringify(r.flags));
    await T.rpc('agent_outreach_stop', { p: { stop: r.flags[0].stop, lift: true } });   // he lifts it, and they answer
    await T.rpc('agent_outreach_reply', { p: { row: r.id, how: 'called', said: 'later', phone: '021 555 0903', client_key: 'rbmarks-1' } });
    await T.go(`prospecting/batch/${r.batch_id}/${r.id}`, 1200); await p.click('#prGo-contact'); await T.wait(1200); out.next = await toast(); x = await c('Wes Lettered'); ok(/^Saved in People\. LockedOn says do not contact for this phone number\. Added with emails off\./.test(out.next) && shut(x), w + 'kept from a letter: ' + out.next + JSON.stringify(x)); await side('the letter');

    // ── renamed on their page, and what is said of letters there ──
    await T.go('leads', 600); await T.rpc('agent_lead_create', { p: { kind: 'seller', address: '142 Brandnew Street, Kaikorai', name: 'Xia Othername', email: 'xia@example.com' } }); x = await c('Xia Othername'); ok(x.st === 'active', w + 'in another name she is not marked'); await T.rpc('agent_contact_save', { p_contact: x.id, p: { name: 'Xia Renamed' } }); x = await c('Xia Renamed'); ok(shut(x), w + 'renamed, she is: ' + JSON.stringify(x));
    await T.go('people/' + x.id, 1200); out.letters = await T.txt('#ppMarkLetters'); ok(out.letters === 'Letters are separate. If Prospecting has stopped letters to them, they stay stopped until you lift that there.' && await T.has('#ppMarkOff'), w + 'what is said of letters: ' + out.letters); await side('her page');
    // ── archived, she is still do not contact, so a letter batch leaves her out; and brought back ──
    { d = await T.db(); const l = d.leads.find(y => y.contact_id === x.id && y.status === 'open'); await T.rpc('agent_lead_close', { p_id: l.id, p_reason: 'other', p_note: '' }); await T.rpc('agent_person_archive', { p_contact: x.id }); x = await c('Xia Renamed'); ok(x.arch && x.st === 'do_not_contact', w + 'archived, she stays do not contact: ' + JSON.stringify(x)); await T.rpc('agent_person_restore', { p_contact: x.id }); ok(shut(await c('Xia Renamed')) && !(await c('Xia Renamed')).arch, w + 'and brought back'); }
    await T.ctx.close(); }
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1)); if (errs.length) process.exit(1);
})().catch(e => { console.error(e); process.exit(1); });
