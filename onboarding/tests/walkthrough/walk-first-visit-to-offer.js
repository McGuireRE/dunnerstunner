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
  console.log('COUNTS on step 4 after tapping 2 bathrooms, 3 living, 1 garage in step 3: ' + await p.evaluate(() => { const out = []; for (const k of ['dwellings', 'living_dining', 'pBath', 'ensuites', 'toilets', 'garaging', 'parking_spaces']) { const e = document.querySelector(`[data-fvcount="${k}"], [data-fvnum="${k}"], #fvn_${k}, input[name="fvn_${k}"]`); out.push(k + '=' + (e ? (e.value || e.textContent || '').trim() : '?')); } return out.join(', '); }));
  console.log('COUNTS markup: ' + await p.evaluate(() => { const h = Array.from(document.querySelectorAll('#main h2,#main h3')).find(e => /^Bathrooms$/.test(e.textContent.trim())); return h ? (h.outerHTML + (h.nextElementSibling ? h.nextElementSibling.outerHTML : '')).replace(/\s+/g, ' ').slice(0, 500) : 'no heading'; }));
  await pick('pType', 'House'); await pick('cladding', 'Brick'); await pick('roofing', 'Decramastic'); await pick('glazing', 'Double'); await pick('chattels_std', 'Stove');
  for (const s of ['/documents', '/buyers', '/finish']) { await r.go(base + s, 1300); show('FIRST VISIT ' + s, (await r.fields()).slice(0, 26)); console.log('  text: ' + await txt(650)); }
  await step('send', async () => { const b = p.locator('text=Send now'); if (await b.count()) { await b.first().click(); await p.waitForTimeout(1500); } });
  // ── The property file after the visit
  await r.go('properties/' + pid, 2000); console.log('\n== PROPERTY FILE after the first visit\n' + await txt(1500));
  let d = await r.db(); console.log('\nrows: ' + Object.keys(d).filter(k => Array.isArray(d[k]) && d[k].length).map(k => k + ':' + d[k].length).join(', '));
  const P = d.properties[0]; console.log('property.description:', JSON.stringify(P.description).slice(0, 500)); console.log('property people:', JSON.stringify((d.property_people || []).map(x => [x.legal_name, x.email, x.phone, x.role])));

  console.log('fact values:', JSON.stringify((d.property_fact_values || []).map(x => [x.key || x.fact_key, x.value, x.source]).slice(0, 40)));
  console.log('profile:', JSON.stringify((d.property_profile || []).map(x => [x.key || x.fact_key, x.value]).slice(0, 40)));

  // ── Disclosures check on the same file
  await r.go('processes/inspection', 1500);
  await step('insp', async () => { await p.fill('#main input[type=text]', '263 Pine Hill Road, Liberton, Dunedin'); await p.waitForTimeout(900); await p.click('text=Inspect this one'); await p.waitForTimeout(2000); });
  console.log('\n== DISCLOSURES CHECK at ' + await r.at()); const i1 = await r.fields(); show('page 1', i1.filter(x => x.t !== 'tick' || x.v).slice(0, 40)); console.log('  ticks offered: ' + i1.filter(x => x.t === 'tick').length + ' ; text: ' + await txt(700));
  const ibase = (await r.at()).replace('/portal/', '').replace(/\/\d+$/, '');
  for (const n of [2, 3]) { await r.go(ibase + '/' + n, 1300); const f = await r.fields(); show('page ' + n, f.filter(x => x.t !== 'tick' || x.v).slice(0, 30)); console.log('  text: ' + await txt(420)); }
  // ── Let's agree from Processes, full address typed
  await r.go('processes/agreement', 1800);
  await step('agree', async () => { const a = p.locator('#main input[type=text]').first(); await a.fill('263 Pine Hill Road, Liberton, Dunedin'); await a.blur(); await p.waitForTimeout(1200); console.log("\n== LET'S AGREE from Processes, full address typed: " + (await txt(3000)).match(/.{0,200}on file.{0,200}/i)); const f = await r.fields(); console.log('  first fields: ' + JSON.stringify(f.slice(0, 8).map(x => x.v)) + ' bedrooms=' + (f.find(x => x.l === 'Bedrooms') || {}).v); });
  // ── Signed and on the market (set directly in the practice data), then an offer filled in for a buyer
  await p.evaluate(([pid, now]) => { const d = JSON.parse(localStorage.getItem('mockdb')); const P = d.properties.find(x => x.id === pid); P.stage = 'live'; P.stage_at = now;
    d.agreements = (d.agreements || []).filter(a => a.property_id !== pid); d.agreements.push({ id: 'AGX', ref: 'MRE-2026-2001', address: P.address, property_id: pid, status: 'countersigned', config: { method: 'Deadline sale' }, answers: { chattels: ['Stove'] }, legal: {}, created_at: now, updated_at: now, signed_at: now, countersigned_at: now });
    d.agreement_people = (d.agreement_people || []).filter(a => a.agreement_id !== 'AGX'); d.agreement_people.push({ id: 'APX', agreement_id: 'AGX', position: 1, legal_name: 'Owner One', pref_name: '', email: 'owner.one@example.com', phone: '021 555 0101', user_id: null, signed_at: now });
    localStorage.setItem('mockdb', JSON.stringify(d)); }, [pid, now]);
  await r.go('properties/' + pid + '/offers/new', 2000); console.log('\n== FILL IN AN OFFER FOR A BUYER at ' + await r.at()); const o = await r.fields(); show('offer form', o.filter(x => x.t !== 'tick' || x.v).slice(0, 60)); console.log('  text: ' + await txt(900));
  await r.go('properties/' + pid, 2000); console.log('\n== PROPERTY FILE when signed: ' + await txt(900));
  console.log('errs', r.errs.slice(0, 8));
  await r.b.close();
})().catch(e => { console.error('FAILED', e.message); process.exit(1); });
