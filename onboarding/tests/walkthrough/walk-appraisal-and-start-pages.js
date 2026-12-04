// Walk-through, part 4: the invented 263 Pine Hill Road from first visit onward. At each later page, what is already filled in and
// what Tim is asked for again. Practice copy only (the tests' mock database).
const { boot, now } = require('./rig');
const fs = require('fs');
const show = (t, f, onlyEmpty) => { console.log('\n== ' + t); f.forEach(x => console.log(`  [${x.t}] ${x.l || '(no label)'}${x.v ? '  = ' + x.v : ''}`)); };
const step = async (name, fn) => { try { await fn(); } catch (e) { console.log('  !! ' + name + ': ' + String(e.message).split('\n')[0].slice(0, 160)); } };
(async () => {
  const seed = { properties: [], property_people: [], agreements: [], agreement_people: [], agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [], property_inspections: [], appraisal_views: [] };
  const r = await boot(seed); const p = r.p; p.setDefaultTimeout(4000);
  const txt = async n => (await r.text()).replace(/\s+/g, ' ').slice(0, n || 600);
  // ── First visit
  await r.go('processes/first-visit', 1500);
  await p.fill('#main input[type=text]', '263 Pine Hill Road, Liberton, Dunedin');
  await p.click('text=Start with this address'); await p.waitForTimeout(1800);
  const base = (await r.at()).replace('/portal/', ''); const pid = base.split('/')[1];
  await step('notes', async () => { await p.fill('#main textarea', 'Large practical family home backing onto the primary school. Bus stop outside.'); });
  await r.go(base + '/who', 1200);
  await step('who', async () => { await p.click('text=Add someone'); await p.waitForTimeout(400); await p.fill('[data-fvpf=name]', 'Owner One'); await p.fill('[data-fvpf=phone]', '021 555 0101'); await p.fill('[data-fvpf=email]', 'owner.one@example.com'); await p.locator('[data-fvpf=email]').blur(); await p.waitForTimeout(600); });
  await r.go(base + '/rooms', 1200);
  const tap = async (label, n) => { for (let i = 0; i < n; i++) { await p.locator('#main button', { hasText: new RegExp('^' + label + '$') }).first().click(); await p.waitForTimeout(250); } };
  await step('rooms', async () => { await tap('Bedroom', 4); await tap('Living', 3); await tap('Bathroom', 2); await tap('Kitchen', 1); await tap('Laundry', 1); await tap('Garage', 1); await step('more', async () => { await p.click('text=More spaces'); await p.waitForTimeout(300); await tap('Studio', 1); }); });

  // call each room (Tim's own judgement): open the card, tap what he calls it
  const call = async (prefix, what) => { const ids = await p.evaluate(pre => Array.from(document.querySelectorAll('.fv-room')).filter(c => c.querySelector('.fv-roomhead strong').textContent.trim().startsWith(pre)).map(c => c.dataset.fvroomid), prefix);
    for (const id of ids) await step('call ' + prefix, async () => { const card = p.locator(`.fv-room[data-fvroomid="${id}"]`); if (!(await card.evaluate(c => c.classList.contains('open')))) { await card.locator('.fv-roomhead').click(); await p.waitForTimeout(200); } await p.locator(`.fv-room[data-fvroomid="${id}"] [data-fvchips^="class_"] label.ichip`, { hasText: new RegExp('^' + what + '$') }).click(); await p.waitForTimeout(250); }); return ids.length; };
  console.log('called bedrooms:', await call('Bedroom', 'Bedroom'), 'living:', await call('Living', 'Living'), 'studio:', await call('Studio', 'Studio'));
  console.log('ROOMS headline: ' + (await txt(2000)).match(/Bedrooms, your call:[^.]*\./));
  await r.go(base + '/property', 1200);
  const pick = async (g, label) => { const ok = await p.evaluate(([g, label]) => { const grp = document.querySelector(`[data-fvchips="${g}"]`); if (!grp) return 'no group'; const l = Array.from(grp.querySelectorAll('label.ichip')).find(x => x.querySelector('span') && x.querySelector('span').textContent.trim() === label); if (!l) return 'no chip: ' + Array.from(grp.querySelectorAll('label.ichip span')).map(x => x.textContent.trim()).slice(0, 30).join('/'); l.querySelector('input').click(); return ''; }, [g, label]); if (ok) console.log('  !! ' + g + ':' + label + ' ' + ok); await p.waitForTimeout(150); };
  const before = await p.evaluate(() => Array.from(document.querySelectorAll('[data-fvchips="extra_spaces"] input:checked')).map(i => i.value));
  console.log('EXTRA SPACES already ticked after adding a Studio room:', JSON.stringify(before));
  await pick('pType', 'House'); await pick('cladding', 'Brick'); await pick('roofing', 'Decramastic'); await pick('flooring', 'Carpet'); await pick('flooring', 'Native timber'); await pick('glazing', 'Double'); await pick('levels', '2');
  await pick('extra_spaces', 'Studio'); await pick('extra_spaces', 'Workshop'); await pick('chattels_std', 'Stove'); await pick('chattels_std', 'Dishwasher'); await pick('chattels_std', 'Heat pumps'); await pick('outdoor', 'Drive-on access'); await pick('outdoor', 'Fully fenced'); await pick('outlook', 'Hill views');
  console.log('PROPERTY step, "On the agency agreement" part: ' + await p.evaluate(() => { const h = Array.from(document.querySelectorAll('#main h2,#main h3')).find(e => /On the agency agreement/.test(e.textContent)); let t = ''; let n = h && h.nextElementSibling; for (let i = 0; n && i < 3; i++, n = n.nextElementSibling) t += ' ' + n.textContent; return t.replace(/\s+/g, ' ').slice(0, 400); }));
  for (const s of ['/documents', '/buyers', '/finish']) { await r.go(base + s, 1300); show('FIRST VISIT ' + s, (await r.fields()).slice(0, 26)); console.log('  text: ' + await txt(650)); }
  await step('send', async () => { const b = p.locator('text=Send now'); if (await b.count()) { await b.first().click(); await p.waitForTimeout(1500); } });
  // ── The property file after the visit
  await r.go('properties/' + pid, 2000); console.log('\n== PROPERTY FILE after the first visit\n' + await txt(1500));
  let d = await r.db(); console.log('\nrows: ' + Object.keys(d).filter(k => Array.isArray(d[k]) && d[k].length).map(k => k + ':' + d[k].length).join(', '));
  const P = d.properties[0]; console.log('property.description:', JSON.stringify(P.description).slice(0, 500)); console.log('property people:', JSON.stringify((d.property_people || []).map(x => [x.legal_name, x.email, x.phone, x.role])));

  console.log('fact values:', JSON.stringify((d.property_fact_values || []).map(x => [x.key || x.fact_key, x.value, x.source]).slice(0, 40)));
  console.log('profile:', JSON.stringify((d.property_profile || []).map(x => [x.key || x.fact_key, x.value]).slice(0, 40)));
  // ── Appraisal report: start it, give it a range, a method and a start date
  await r.go('appraisals/new/' + pid, 1500);
  await step('create appraisal', async () => { await p.locator('#main button.primary, #main button:has-text("Start")').first().click(); await p.waitForTimeout(2000); });
  const aid = ((await r.at()).match(/appraisals\/([^/]+)/) || [])[1];
  await step('range', async () => { const lo = p.getByLabel('Low', { exact: true }).first(), hi = p.getByLabel('High', { exact: true }).first(); await lo.fill('780000'); await hi.fill('830000'); await p.locator('#main input[type=date]').first().fill('2027-01-18'); await p.waitForTimeout(300); const sv = p.locator('#main button:has-text("Save")').first(); await sv.click(); await p.waitForTimeout(1500); });
  d = await r.db(); const av = (d.appraisal_views || [])[0] || {}; console.log('\nappraisal saved: for=' + av.prepared_for + ' fields=' + JSON.stringify(av.fields || {}).slice(0, 300) + ' setup=' + JSON.stringify(av.setup || {}).slice(0, 400));
  await r.go('appraisals/' + aid, 1800); const drawn = await r.text(); const yi = drawn.search(/Your home|Yours/); console.log('\n== APPRAISAL as drawn (home part)\n' + drawn.replace(/\s+/g, ' ').slice(Math.max(0, drawn.replace(/\s+/g, ' ').search(/Your home/) - 100), Math.max(0, drawn.replace(/\s+/g, ' ').search(/Your home/)) + 900));
  await r.go('appraisals/' + aid + '/comps', 1500); show('APPRAISAL comparables page', (await r.fields()).slice(0, 30)); console.log('  text: ' + await txt(700));
  // ── Questions before we meet, after the appraisal exists
  await r.go('properties/' + pid + '/appraisal/new', 1500); show('QUESTIONS BEFORE WE MEET from the file, after the appraisal report', await r.fields());
  // ── Let's agree
  await r.go('properties/' + pid + '/agreement/new', 2000); const ag = await r.fields(); show("LET'S AGREE page 1 from the file", ag.filter(x => x.t !== 'tick' || x.v));
  console.log('  chattels ticked: ' + ag.filter(x => x.t === 'tick' && x.v).map(x => x.l).join(', '));
  // ── Starting other things by typing the same address: does it find the file or make a second one?
  const count = async () => (await r.db()).properties.length;
  await r.go('processes/inspection', 1500); console.log('\n== DISCLOSURES CHECK start: ' + await txt(300));
  await step('insp same address', async () => { await p.fill('#main input[type=text]', '263 Pine Hill Road, Liberton, Dunedin'); await p.waitForTimeout(900); console.log('  after typing: ' + await txt(500)); await p.locator('#main button:has-text("Start")').first().click(); await p.waitForTimeout(1800); });
  console.log('  now at ' + (await r.at()) + ' ; property files: ' + await count());
  show('DISCLOSURES CHECK first page', (await r.fields()).filter(x => x.t !== 'tick' || x.v).slice(0, 45)); console.log('  text: ' + await txt(600));
  await r.go('processes/first-visit', 1500);
  await step('fv same address', async () => { await p.fill('#main input[type=text]', '263 Pine Hill Road, Liberton, Dunedin'); await p.waitForTimeout(900); console.log('\n== FIRST VISIT start, same address typed: ' + await txt(500)); });
  await r.go('appraisals/new', 1500);
  await step('appraisal same address', async () => { console.log('\n== NEW APPRAISAL REPORT, picking: ' + await txt(400)); await p.fill('#main input[type=text]', '263 Pine Hill Road'); await p.waitForTimeout(900); console.log('  after typing: ' + await txt(500)); });
  await r.go('processes/appraisal', 1500);
  await step('qbwm same address', async () => { await p.fill('#main input[type=text]', '263 Pine Hill Road'); await p.waitForTimeout(900); console.log('\n== QUESTIONS BEFORE WE MEET from Processes, after typing: ' + await txt(350)); });
  await r.go('processes/agreement', 1800);
  await step('agree same address', async () => { await p.locator('#main input[type=text]').first().fill('263 Pine Hill Road'); await p.waitForTimeout(900); const f = await r.fields(); console.log("\n== LET'S AGREE from Processes, after typing the address: owner fields " + JSON.stringify(f.slice(0, 8).map(x => x.v))); });
  fs.writeFileSync('/home/claude/work/db_after.json', JSON.stringify(await r.db())); fs.writeFileSync('/home/claude/work/pid.txt', pid);
  console.log('errs', r.errs.slice(0, 8));
  await r.b.close();
})().catch(e => { console.error('FAILED', e.message); process.exit(1); });
