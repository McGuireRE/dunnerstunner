// The directory (Lawyers and Agents, part 1; onboarding/DIRECTORY-PLAN.md), against the mock database, with invented people, firms, agencies,
// phones and licence numbers only (every name Rb). Home's Look up row, the two tabs and their addresses, the empty state, the line from
// the register, search, the Property lawyers chip, a row opened one at a time with its call link, corrections (Tim's value, "The register
// says", "Use the register's") that hold through a refresh, a firm corrected once for all its people, someone off the register, McGuire
// Real Estate's own people, a page at a time, a vendor shown nothing, no signal. 390 and 1280 px, light and dark, no sideways scroll.
// The database's own rules are proved in tests/directory-rollback.sql; the mock is held to them by tests/directory-parity.js.
// Pictures: tests/out/directory_*.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', TIM = 'agent-test@example.com', VENDOR = 'rb-owner@example.com';
let stay = false; const dialogs = [], out = {}, errs = [], expect = (c, m) => { if (!c) errs.push(m); };
const day = n => new Date(Date.now() - n * 864e5).toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const nice = d => new Date(d + 'T12:00:00').toLocaleDateString('en-NZ', { day: 'numeric', month: 'short', year: 'numeric' });
fs.mkdirSync(path.join(__dirname, 'out'), { recursive: true });
const LAW = [
  { name: 'Anna Rbtest', firm: 'Rb and Partners', areas: ['Property', 'Trusts and estates'], phone: '03 999 9001', email: 'anna.rbtest@example.com', address: '1 Rbtest Street, Rbvale', postal_address: 'PO Box 9991, Rbvale', firm_phone: '03 999 9000' },
  { name: 'Ben Rbtest', firm: 'Rb and Partners', areas: ['Relationship property', 'Family law'], phone: '03 999 9002' },
  { name: 'Mārama O\'Rbtest', firm: 'Rbvale Law', property_section: true, accredited: true, email: 'marama@example.com' },
  { name: 'Cass Rblong-Hyphenated-Surnameson', firm: 'Rbverylongfirmname Hyphenated Barristers Solicitors and Notaries Public Limited', email: 'cass.a.very.long.address.for.the.phone@rbverylongfirmname.example.com' },
  { name: 'Dee Rbtest' }];
const AG = [
  { name: 'Ada Rbagent', agency: 'Rb Realty', office: 'Rbhill', company: 'Rbgroup Realty Limited', licence_number: '99900001' },
  { name: 'Bo Rbagent', agency: 'Rb Realty', office: 'Rbvale', company: 'Rbgroup Realty Limited' },
  { name: 'Di Rbagent', agency: 'McGuire Real Estate', office: 'Rbtown', company: 'McGuire Real Estate Limited', licence_number: '99900004' }];
const batch = (list, rows, on, full) => ({ format: 'mre.directory/1', list, source: list === 'lawyers' ? 'nzls' : 'rea', gathered_on: on, full: full !== false, rows });
const SEED = { properties: [], property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [] };

(async () => {
  const b = await chromium.launch();
  const mk = async (w, scheme) => {
    const ctx = await b.newContext({ viewport: { width: w, height: 900 }, colorScheme: scheme || 'light', hasTouch: w < 500, isMobile: w < 500 }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/onboarding/assets/**', r => r.fulfill({ status: 404, body: '' }));
    await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    const p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('dialog', d => { dialogs.push(d.message()); return stay ? d.dismiss() : d.accept(); });
    p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|permission denied|Failed to fetch|net::ERR|Agent only/.test(m.text())) errs.push('console: ' + m.text()); });
    return { ctx, p };
  };
  const wait = (p, ms) => p.waitForTimeout(ms || 500), shot = (p, n) => p.screenshot({ path: path.join(__dirname, 'out', `directory_${n}.png`), fullPage: true });
  const side = p => p.evaluate(() => Math.max(document.documentElement.scrollWidth, document.body.scrollWidth) > window.innerWidth);
  const at = p => p.evaluate(() => location.pathname), txt = (p, s) => p.$eval(s, e => e.textContent.replace(/\s+/g, ' ').trim()).catch(() => null);
  const signIn = async (p, email, seed) => { await p.goto(PB); await p.evaluate(([s, em, tim]) => { if (s) { localStorage.clear(); localStorage.setItem('mockdb', JSON.stringify(s)); } localStorage.setItem('mockAgents', JSON.stringify([tim])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: em === tim ? 'agent-1' : 'vendor-1', email: em } })); }, [seed || null, email, TIM]); };
  const rpc = async (p, name, args) => p.evaluate(([n, a]) => window.supabase.createClient().rpc(n, a), [name, args]);
  const open = async (p, to) => { await p.goto(PB + to); await wait(p, 1000); };
  const names = p => p.$$eval('#dirList .fs-row strong', l => l.map(x => x.textContent));
  const row = (p, n) => p.locator('#dirList .fs-row', { hasText: n });
  const fact = (p, f) => txt(p, `[data-dirf="${f}"]`);
  const fill = async (p, q) => { await p.fill('#dirQ', q); await wait(p, 600); };

  // ── phone, light: from Home, empty, then loaded ──
  let X = await mk(390), p = X.p; await signIn(p, TIM, SEED); await open(p, '');
  await p.click('[data-phtile="look"]'); await p.click('#pLookUp [data-look="directory"] a'); await wait(p, 900);
  expect((await at(p)) === '/portal/people/professionals/lawyers', 'Home\'s Look up row opens the lawyers (115): ' + await at(p)); await open(p, 'directory');
  expect((await at(p)) === '/portal/directory' && (await txt(p, '#dirPage h1')) === 'Lawyers and agents', 'the register\'s own list: ' + await at(p));
  expect((await txt(p, '#dirLine')) === 'No lawyers loaded yet.' && !(await p.isVisible('#dirFind')) && !(await p.isVisible('#dirChips')), 'empty before the first load: ' + await txt(p, '#dirLine'));
  await shot(p, 'empty_390_light'); await p.click('#dirTab-agents'); await wait(p, 800);
  expect((await at(p)) === '/portal/directory/agents' && (await txt(p, '#dirLine')) === 'No agents loaded yet.', 'the Agents tab has its own address, and is empty too');
  let r = await rpc(p, 'agent_directory_refresh', { p_batch: batch('lawyers', LAW, day(10)) }); expect(!r.error && r.data.added === 5, 'five lawyers filed: ' + JSON.stringify(r.error || r.data.added));
  r = await rpc(p, 'agent_directory_refresh', { p_batch: batch('agents', AG, day(9)) }); expect(!r.error && r.data.added === 3 && r.data.places.added === 3, 'three agents filed');
  await open(p, 'directory');
  out.line = await txt(p, '#dirLine');
  expect(out.line === `From the NZ Law Society register, ${nice(day(10))}. 5 lawyers at 3 firms.`, 'the line from the register: ' + out.line);
  out.names = await names(p); expect(out.names.join('|') === 'Anna Rbtest|Ben Rbtest|Cass Rblong-Hyphenated-Surnameson|Dee Rbtest|Mārama O\'Rbtest', 'everyone, in name order: ' + out.names);
  expect(await p.evaluate(() => document.querySelector('#dirFind').compareDocumentPosition(document.querySelector('#dirBody')) & 4), 'the search box comes before the list');
  out.prop = await p.$$eval('#dirList .fs-row', l => l.filter(x => /Property/.test(x.querySelector('.dir-tags').textContent)).map(x => x.querySelector('strong').textContent));
  expect(out.prop.join('|') === 'Anna Rbtest|Mārama O\'Rbtest', 'the Property mark: lists it, or is in the section or accredited, never relationship property: ' + out.prop);
  expect(!(await side(p)), 'the list: no sideways scroll at 390'); await shot(p, 'lawyers_390_light');
  // search and the chip
  await fill(p, 'orbtest marama'); expect((await names(p)).join() === 'Mārama O\'Rbtest' && (await txt(p, '#dirCount')) === '1 match.' && await p.evaluate(() => document.activeElement.id === 'dirQ'), 'search as he types: words in any order, macron and apostrophe left out, the box keeps his place');
  await fill(p, 'partners'); expect((await names(p)).join('|') === 'Anna Rbtest|Ben Rbtest', 'search by firm');
  await fill(p, 'zzz'); expect((await txt(p, '#dirCount')) === 'No one matches.' && !(await p.$('#dirList')), 'nobody matches is said');
  await fill(p, ''); await p.check('#dirProp'); await wait(p, 500); expect((await names(p)).join('|') === 'Anna Rbtest|Mārama O\'Rbtest', 'the Property lawyers chip'); await p.uncheck('#dirProp'); await wait(p, 500);
  // a row opened, one at a time
  await row(p, 'Ben').click(); await wait(p); await row(p, 'Anna').click(); await wait(p);
  expect((await p.$$('#dirMore')).length === 1 && (await p.$$('.fs-row[aria-expanded="true"]')).length === 1, 'one row open at a time');
  out.anna = await txt(p, '#dirMore');
  expect((await p.getAttribute('[data-dirf="lawyer.phone"] a', 'href')) === 'tel:+6439999001' && (await p.getAttribute('[data-dirf="lawyer.email"] a', 'href')) === 'mailto:anna.rbtest@example.com', 'a phone to tap and an email');
  expect(/1 Rbtest Street/.test(out.anna) && /PO Box 9991/.test(out.anna) && /Property, Trusts and estates/.test(out.anna) && /Firm's phone ?03 999 9000/.test(out.anna) && !/Firm's address/.test(out.anna) && !/register says/.test(out.anna), 'addresses, areas and the firm\'s phone; nothing for a blank: ' + out.anna);
  await shot(p, 'open_390_light');
  // a correction
  await p.click('#dirCorrect'); await wait(p, 300); await shot(p, 'correct_390_light'); expect(!(await side(p)), 'the form: no sideways scroll');
  await p.click('#dirSave'); await wait(p, 300); expect((await txt(p, '#bn-dirSave')) === 'Nothing changed.', 'saving nothing says so');
  await p.fill('#dirI-email', 'nope'); await p.click('#dirSave'); await wait(p, 400); expect(/^Email: Not saved: That doesn't look like an email address/.test(await txt(p, '#bn-dirSave')), 'a wrong email is refused in words: ' + await txt(p, '#bn-dirSave'));
  await p.fill('#dirI-email', 'tim.knows@example.com'); await p.fill('#dirI-phone', '021 999 901'); await p.click('#dirSave'); await wait(p, 700);
  out.email = await fact(p, 'lawyer.email');
  expect((await txt(p, '#dirFlash')) === 'Saved as yours.' && /tim\.knows@example\.com Yours The register says anna\.rbtest@example\.com ?Use the register's/.test(out.email), 'his value, with the register\'s under it: ' + out.email); await shot(p, 'corrected_390_light');
  // it holds through a refresh; a refresh that agrees shows no difference
  const L2 = LAW.map(x => Object.assign({}, x)); L2[0].email = 'later@example.com'; L2[0].phone = '021 999901'; L2[0].firm = 'Rb And Partners';
  r = await rpc(p, 'agent_directory_refresh', { p_batch: batch('lawyers', L2.slice(0, 4), day(5)) }); expect(!r.error && r.data.gone === 1, 'the next month: one no longer found: ' + JSON.stringify(r.error || r.data.gone));
  await open(p, 'directory'); await row(p, 'Anna').click(); await wait(p);
  expect(/tim\.knows@example\.com Yours The register says later@example\.com/.test(await fact(p, 'lawyer.email')), 'his correction holds through a refresh, beside the register\'s new value');
  expect(!/register says|Yours/.test(await fact(p, 'lawyer.phone')), 'once the register agrees it is no longer shown as a difference: ' + await fact(p, 'lawyer.phone'));
  await p.click('#dirUn-lawyer-email'); await wait(p, 700); expect(!/register says/.test(await fact(p, 'lawyer.email')) && /later@example\.com/.test(await fact(p, 'lawyer.email')), '"Use the register\'s" puts the register\'s back');
  // a firm, once for all its people
  await p.click('#dirCorrectPlace'); await wait(p, 300); expect((await txt(p, '#dirAll')) === 'This changes the firm for all 2 of its people.', 'a firm says who else it changes');
  await p.fill('#dirI-name', 'Rb Partners Rbgroup'); await p.click('#dirSave'); await wait(p, 700); await fill(p, 'rbgroup');
  expect((await names(p)).join('|') === 'Anna Rbtest|Ben Rbtest', 'a firm corrected once shows, and is found, for all its people'); await row(p, 'Ben').click(); await wait(p); expect(/Rb Partners Rbgroup Yours The register says Rb And Partners/.test(await fact(p, 'firm.name')), 'and reads as his on each'); await fill(p, '');
  // the register's own value typed back takes his correction off, and it says so
  await row(p, 'Ben').click(); await wait(p); await p.click('#dirCorrect'); await p.fill('#dirI-phone', '021 999 955'); await p.click('#dirSave'); await wait(p, 700); expect((await txt(p, '#dirFlash')) === 'Saved as yours.', 'a correction to take off');
  await p.click('#dirCorrect'); await p.fill('#dirI-phone', '03 999 9002'); await p.click('#dirSave'); await wait(p, 700); out.off = await txt(p, '#dirFlash');
  expect(out.off === 'One value is the register\'s own, so your correction there was taken off.' && !/Yours|register says/.test(await fact(p, 'lawyer.phone')), 'typing the register\'s value back says the correction was taken off: ' + out.off);
  await p.click('#dirCorrect'); await p.fill('#dirI-phone', '021 999 955'); await p.click('#dirSave'); await wait(p, 700); await p.click('#dirCorrect'); await p.fill('#dirI-phone', '03 999 9002'); await p.fill('#dirI-address', '9 Rbtest Street'); await p.click('#dirSave'); await wait(p, 700);
  expect((await txt(p, '#dirFlash')) === 'Saved as yours. One value is the register\'s own, so your correction there was taken off.', 'one of each: both said: ' + await txt(p, '#dirFlash')); await p.click('#dirUn-lawyer-address'); await wait(p, 700);
  // something typed and not saved is never lost without asking, in the page
  dialogs.length = 0; await p.click('#dirCorrect'); await p.fill('#dirI-phone', '021 999 977'); await row(p, 'Anna').click(); await wait(p, 300);
  expect(await p.isVisible('#dirUnsaved') && (await p.inputValue('#dirI-phone')) === '021 999 977' && !dialogs.length, 'another row tapped: asked in the page, nothing lost'); await shot(p, 'unsaved_390_light'); expect(!(await side(p)), 'the question: no sideways scroll');
  await p.click('#dirStay'); expect(!(await p.isVisible('#dirUnsaved')) && (await p.inputValue('#dirI-phone')) === '021 999 977', 'Keep typing keeps it');
  await p.fill('#dirQ', 'anna'); await wait(p, 600); expect(await p.isVisible('#dirUnsaved') && (await p.inputValue('#dirI-phone')) === '021 999 977', 'so does a search'); await p.click('#dirStay'); expect((await p.inputValue('#dirQ')) === '', 'and the search box goes back');
  await p.check('#dirProp').catch(() => { }); await wait(p, 300); expect(await p.isVisible('#dirUnsaved'), 'so does the chip'); await p.click('#dirStay'); expect(!(await p.isChecked('#dirProp')), 'and the chip goes back');
  // 113: leaving the page asks nothing, as the words are kept on the device, and shown with whose they are when he is back
  const held = () => p.evaluate(() => Object.keys(localStorage).filter(x => /page:directory$/.test(x)).flatMap(x => Object.values(JSON.parse(localStorage.getItem(x)).v)).join('|'));
  await p.click('#dirTab-agents'); await wait(p, 800); expect(!dialogs.length && (await at(p)) === '/portal/directory/agents' && await held() === '021 999 977', 'leaving the page keeps it: ' + dialogs.length + await held()); await p.click('#dirTab-lawyers'); await wait(p, 1200);
  expect(/Ben[^:]*: Phone\s*021 999 977/.test(await txt(p, '.kp-cut')), 'shown when he is back: ' + await txt(p, '.kp-cut')); await p.click('[data-kpdrop]'); await p.click('[data-kpdrop]'); await wait(p, 400); expect(!await held() && !(await p.$('.kp-cut')), 'let go');
  await row(p, 'Ben').click(); await wait(p, 300); await p.click('#dirCorrect'); await p.fill('#dirI-phone', '021 999 977'); await wait(p, 600);
  await row(p, 'Anna').click(); await wait(p, 300); await p.click('#dirLeave'); await wait(p); expect((await p.$$('#dirMore')).length === 1 && (await p.getAttribute('.fs-row[aria-expanded="true"] strong', 'translate')) === 'no' && /Anna/.test(await txt(p, '.fs-row[aria-expanded="true"]')) && !(await p.$('#dirForm')) && !(await held()), 'Leave without saving goes to the row he tapped, and keeps nothing: ' + await held());
  await p.click('#dirCorrect'); const kept = await p.inputValue('#dirI-phone'); await p.fill('#dirI-phone', '1'); await p.fill('#dirI-phone', kept); await row(p, 'Ben').click(); await wait(p, 300); expect(/Ben/.test(await txt(p, '.fs-row[aria-expanded="true"]')), 'typed and put back is nothing to ask about');
  dialogs.length = 0; await p.click('#dirCorrect'); await p.fill('#dirI-phone', '021 999 966'); await p.click('#dirCancel'); await p.click('#dirTab-agents'); await wait(p, 800); expect(!dialogs.length && (await at(p)) === '/portal/directory/agents', 'after Cancel nothing asks'); await p.click('#dirTab-lawyers'); await wait(p, 800);
  // it saved, and then the list didn't come back
  await row(p, 'Ben').click(); await wait(p, 300); await p.click('#dirCorrect'); await p.fill('#dirI-phone', '021 999 944'); await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_directory')); await p.click('#dirSave'); await wait(p, 700); out.savedErr = await txt(p, '#dirErr');
  expect(/^Saved as yours\. Only the list didn't come back\./.test(out.savedErr || ''), 'a save that worked says so when the list doesn\'t load after it: ' + out.savedErr); await p.evaluate(() => localStorage.removeItem('mockFailRpc')); await open(p, 'directory');
  await row(p, 'Ben').click(); await wait(p, 300); expect(/021 999 944 Yours/.test(await fact(p, 'lawyer.phone')), 'and it had saved'); await p.click('#dirUn-lawyer-phone'); await wait(p, 700);
  // what a tap on a phone rings, and an email opens
  out.tel = [];
  for (const [t, want] of [['03 999 9001', '+6439999001'], ['(03) 999-9001', '+6439999001'], ['+64 (0)3 999 9001', '+6439999001'], ['+64 3 999 9001', '+6439999001'], ['0064 3 999 9001', '+6439999001'], ['64 21 999 902', '+6421999902'], ['021 999 9020', '+64219999020'], ['0800 999 999', '+64800999999'],
    ['03 999 9001 or 021 999 902', '+6439999001,+6421999902'], ['03 999 9001 / 021 999 902', '+6439999001,+6421999902'], ['03 999 9001 ext 12', ''], ['03 999 9001 x12', ''], ['477 1234', ''], ['03 999 9001/2', ''], ['03 999 9001 or 9002', ''], ['03 999 9001 021 999 902', ''], ['+61 2 9999 9001', ''], ['03 999 900', ''], ['ring 03 999 9001', '']]) {
    const id = await p.evaluate(() => document.querySelector('.fs-row[aria-expanded="true"]').dataset.dirOpen); await rpc(p, 'agent_directory_correct', { p_kind: 'lawyer', p_id: id, p_field: 'phone', p_value: t }); await open(p, 'directory'); await row(p, 'Ben').click(); await wait(p, 200);
    const got = await p.$$eval('[data-dirf="lawyer.phone"] .v a', l => l.map(a => a.getAttribute('href')).join()), shown = await fact(p, 'lawyer.phone'); out.tel.push(t + ' -> ' + (got || 'words')); expect(got === want.split(',').filter(Boolean).map(x => 'tel:' + x).join() && shown.includes(t), `"${t}" rings ${want || 'nobody'}: ${got} (${shown})`); }
  { const id = await p.evaluate(() => document.querySelector('.fs-row[aria-expanded="true"]').dataset.dirOpen); await rpc(p, 'agent_directory_uncorrect', { p_kind: 'lawyer', p_id: id, p_field: 'phone' }); await rpc(p, 'agent_directory_correct', { p_kind: 'lawyer', p_id: id, p_field: 'email', p_value: 'a?bcc=z@example.com' }); await open(p, 'directory'); await row(p, 'Ben').click(); await wait(p, 200);
    out.mail = await p.getAttribute('[data-dirf="lawyer.email"] a', 'href'); expect(out.mail === 'mailto:a%3Fbcc%3Dz@example.com', 'an address is the whole address, never a hidden copy: ' + out.mail); await rpc(p, 'agent_directory_uncorrect', { p_kind: 'lawyer', p_id: id, p_field: 'email' }); }
  // off the register
  expect(!(await names(p)).includes('Dee Rbtest') && (await txt(p, '#dirGoneChip')) === 'Show 1 other no longer on the register', 'someone gone is left out, and counted: ' + await txt(p, '#dirGoneChip'));
  await p.check('#dirShowGone'); await wait(p); expect(/Off the register/.test(await row(p, 'Dee').textContent()), 'and there when asked for'); await row(p, 'Dee').click(); await wait(p); expect((await txt(p, '#dirGone')) === `Not on the register now. Last seen on it ${nice(day(10))}.`, 'with the day they were last seen'); await p.uncheck('#dirShowGone'); await wait(p);
  // a search typed just before the other tab is tapped: it never runs there, nor is the other list asked for twice
  await p.evaluate(() => { const box = document.querySelector('#dirQ'); box.value = 'zzz'; box.dispatchEvent(new Event('input', { bubbles: true })); document.querySelector('#dirTab-agents').click();
    let was = null; window.__draws = 0; new MutationObserver(() => { const l = document.querySelector('#dirTab-agents[aria-selected="true"]') && document.querySelector('#dirList'); if (l && l !== was) { was = l; window.__draws++; } }).observe(document.body, { childList: true, subtree: true }); });
  await wait(p, 1200); out.tabs = [await names(p), await p.inputValue('#dirQ'), await p.evaluate(() => window.__draws), await p.$('#dirCount') ? 'count' : ''];
  expect((await at(p)) === '/portal/directory/agents' && out.tabs[0].length === 3 && out.tabs[1] === '' && out.tabs[2] === 1 && !out.tabs[3], 'a search still being typed on Lawyers never draws on Agents: ' + JSON.stringify(out.tabs));
  await p.click('#dirTab-lawyers'); await wait(p, 900); expect((await names(p)).length === 4 && (await p.inputValue('#dirQ')) === '', 'and Lawyers comes back whole');
  // agents
  await p.click('#dirTab-agents'); await wait(p, 900);
  expect((await txt(p, '#dirLine')) === `From the Real Estate Authority register, ${nice(day(9))}. 3 agents at 3 agency offices.` && !(await p.isVisible('#dirChips')), 'the agents\' own line, and no lawyers\' chip: ' + await txt(p, '#dirLine'));
  out.own = await p.$$eval('#dirList .fs-row', l => l.map(x => x.querySelector('strong').textContent + ':' + x.querySelector('.dir-tags').textContent.trim())); expect(out.own.join('|') === 'Ada Rbagent:|Bo Rbagent:|Di Rbagent:Your agency', 'only McGuire Real Estate\'s own people are marked: ' + out.own);
  expect(!/rival|compet|exclude/i.test(await txt(p, '#dirPage')), 'agents are shown neutrally');
  await fill(p, 'rbhill ada'); await row(p, 'Ada').click(); await wait(p); out.ada = await txt(p, '#dirMore'); expect(/Licence number ?99900001/.test(out.ada) && /Licensed company ?Rbgroup Realty Limited/.test(out.ada), 'found by office and name, with the licence number: ' + out.ada);
  expect(!(await side(p)), 'agents: no sideways scroll'); await shot(p, 'agents_390_light');
  expect((await txt(p, '#pUp')).endsWith('Home'), 'the up link goes Home'); await p.goBack(); await wait(p, 900); expect((await at(p)) === '/portal/directory', 'Back returns to Lawyers');
  // the run note's own steps for the first load, on an invented Sheet: pasted, headings read, made into rows
  { const md = fs.readFileSync(path.join(__dirname, '..', 'DIRECTORY-RUN.md'), 'utf8'), step = k => md.split('\n' + k)[1].split('```js\n')[1].split('```')[0], go = k => p.evaluate(c => (0, eval)(c), step(k));
    await go('PASTE BOX'); await p.fill('#dirPaste', 'Name\tFirm\tAreas of practice\tProperty Law Section\tPhone\tEmail\tNotes\nIda Rbsheet\tRb, Sons\tProperty, Wills\tYes\t03 999 9031\t\tx\n"Jo ""J"" Rbsheet"\t"Rb\nLaw"\t\tNo\t\tjo@example.com\t\n');
    const h = JSON.parse(await go('READ HEADINGS')), m = JSON.parse(await go('MAKE ROWS')); out.sheet = await p.evaluate(() => window.__rows);
    expect(h.rows === 2 && h.headings.length === 7 && m.rows === 2 && m.noName === 0 && m.notMapped.join() === 'Notes' && !m.missing.length && !(await p.$('#dirPaste')) && JSON.stringify(out.sheet) === JSON.stringify([{ name: 'Ida Rbsheet', firm: 'Rb, Sons', areas: ['Property', 'Wills'], property_section: true, phone: '03 999 9031' }, { name: 'Jo "J" Rbsheet', firm: 'Rb\nLaw', property_section: false, email: 'jo@example.com' }]), 'the run note\'s steps turn a pasted Sheet into rows: ' + JSON.stringify([h, m, out.sheet])); }
  // a page at a time
  r = await rpc(p, 'agent_directory_refresh', { p_batch: batch('lawyers', Array.from({ length: 60 }, (_, i) => ({ name: 'Rbmany Person' + String(i).padStart(2, '0') })), day(4), false) }); expect(!r.error && r.data.gone === 0, 'a part batch marks nobody gone');
  await open(p, 'directory'); expect((await txt(p, '#dirLine')).startsWith(`From the NZ Law Society register, ${nice(day(5))}. `), 'the heading keeps the day of the last whole register, not of a part list: ' + await txt(p, '#dirLine')); expect(/^1 to 50 of 64$/.test(await txt(p, '#dirPager .small')) && (await names(p)).length === 50, 'fifty at a time'); await p.click('#dirNext'); await wait(p, 700); expect((await names(p)).length === 14 && (await p.isDisabled('#dirNext')), 'then the rest');
  await fill(p, 'anna'); expect((await names(p)).join() === 'Anna Rbtest', 'a new search starts at the first page');
  // the signal drops
  await p.evaluate(() => localStorage.setItem('mockFailRpc', 'agent_directory')); await fill(p, 'ben'); expect(/didn't load/.test(await txt(p, '#dirErr') || ''), 'a failed look up says so'); await p.evaluate(() => localStorage.removeItem('mockFailRpc')); await p.click('#dirGo'); await wait(p, 600); expect((await names(p)).join() === 'Ben Rbtest', 'and Search tries again');
  const saved = await p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  // a vendor signed in
  await signIn(p, VENDOR); await open(p, 'directory'); expect(!(await p.$('#dirPage')), 'a vendor sees no directory'); r = await rpc(p, 'agent_directory', { p_list: 'lawyers' }); expect(r.error && r.error.message === 'Agent only', 'and the database refuses them');
  await X.ctx.close();

  // ── phone dark, laptop light and dark: the pictures ──
  saved.lawyers = saved.lawyers.filter(x => !/^Rbmany/.test(x.name));
  for (const [w, scheme] of [[390, 'dark'], [1280, 'light'], [1280, 'dark']]) {
    X = await mk(w, scheme); p = X.p; const k = `${w}_${scheme}`; await signIn(p, TIM, saved);
    await open(p, ''); await shot(p, 'home_' + k);
    await open(p, 'directory'); await shot(p, 'lawyers_' + k); expect(!(await side(p)), k + ': no sideways scroll'); await row(p, 'Ben').click(); await wait(p); await shot(p, 'open_' + k);
    await p.click('#dirCorrect'); await wait(p, 300); await shot(p, 'correct_' + k); expect(!(await side(p)), k + ': open, no sideways scroll');
    if (w === 1280) { out['wide_' + scheme] = await p.$eval('#dirList', e => Math.round(e.getBoundingClientRect().width)); expect(out['wide_' + scheme] > 1000, k + ': the list uses the wide frame: ' + out['wide_' + scheme]); }
    await open(p, 'directory/agents'); await shot(p, 'agents_' + k); expect(!(await side(p)), k + ': agents, no sideways scroll'); await X.ctx.close();
  }
  await b.close(); console.log(JSON.stringify({ out, errs }, null, 1)); if (errs.length) process.exitCode = 1;
})().catch(e => { console.log(JSON.stringify({ out, errs: errs.concat('crashed: ' + e.message) }, null, 1)); process.exit(1); });
