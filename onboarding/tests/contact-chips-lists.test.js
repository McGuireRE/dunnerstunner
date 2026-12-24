// "Edit these chips" on Comparables and the First visit (085, part 2; Tim, 25 December 2026, "Yes to all"). (1) the link and the panel under
// every list he can add to; (2) a hidden, removed or renamed chip is not offered, but stays shown and tapped wherever it was tapped, can be
// untapped, is never lost when another chip is tapped, and nothing saved is rewritten; (3) the words the drafting reads are the standard
// chips' own, as before; (4) what depends on a list (the hint under a building reason, the rooms' extra spaces, the agreement's chattels)
// reads what is saved; (5) with no signal the lists come from the phone, hidden ones left off, and the panel says an edit needs signal;
// (6) someone met living at a home who later owns it is no longer listed as living there. Invented people and places only.
require('./contact-chips-kit.js')('contact-chips-lists', async T => {
  const fs = require('fs'), path = require('path'); const { expect, out, mk, wait, go, db, text, side, chip, small, pic, part, noSignal, seed, prop, AGENT } = T;
  global.window = global; require('../src/property-lists.js'); const PL = global.PLISTS;
  const J = JSON.stringify, li = x => `#chipSheet li[data-chip="${x}"]`, done = async p => { await p.click('#chipDone'); await wait(p, 300); }, hide = async (p, x) => { await p.click(li(x) + ' [data-chiphide]'); await wait(p, 300); };
  const rows = (d, l) => (d.tap_list_extras || []).filter(r => r.list === l).map(r => [r.item, r.hidden ? 'hidden' : r.archived_at ? 'aside' : 'on'].join(':')).join();
  const own = (list, item) => ({ id: list + item, list, item, archived_at: null, hidden: false });

  // ── Comparables ──
  const AV = '11111111-aaaa-4aaa-8aaa-0000000000d1', P1 = '22222222-bbbb-4bbb-8bbb-0000000000d1', A = '33333333-cccc-4ccc-8ccc-0000000000d1', B = '33333333-cccc-4ccc-8ccc-0000000000d2', now = new Date().toISOString();
  const comp = (id, position, address, o) => Object.assign({ id, appraisal_id: AV, position, shown: true, status: 'sold', address, suburb: 'Kenmure', price: 640000 + position * 9000, sold_on: '2026-10-1' + position, listed_on: null, method: 'Deadline sale', days_to_sell: 20, bedrooms: 3, bathrooms: 1, floor_m2: 120, land_m2: 600, cv: null, agency: '', sold_by_tim: false,
    ad_text: '', compare_text: '', compare_ticked: false, compare_step: 0, compare_lifted: [], compare_held: [], private_note: '', ring: 'suburb', distance_m: 300, source: 'reinz', photo_hints: [], created_at: now, updated_at: now }, o || {});
  const compSeed = () => seed({ properties: [prop(P1, '4 Example Road, Kenmure')], tap_list_extras: [own('comp_lifted', 'Wide harbour outlook')], storage_objects: {}, appraisal_media: [],
    appraisal_views: [{ id: AV, property_id: P1, title: 'x', address: '4 Example Road, Kenmure', prepared_for: 'Robin', prepared_on: '2026-12-01', status: 'draft', created_by: AGENT, created_at: now, updated_at: now, setup: { v: 1, suburb: 'Kenmure', basis: 'comparables', header: 'claude', tabs: { reinz: true }, method: 'deadline', plan: 'premium', campaign: { kind: 'standard' }, market: false }, kind: 'standard', private_notes: '', fields: {}, sections: [] }],
    appraisal_comps: [comp(A, 1, '12 Sample Street, Kenmure', { compare_lifted: ['Renovated kitchen', 'Wide harbour outlook'], compare_held: ['Steep driveway', 'Building issues'] }), comp(B, 2, '5 Example Terrace, Kenmure', { compare_held: ['Parking'] })] });
  const comps = p => go(p, 'appraisals/' + AV + '/comps', 1500), cOf = async (p, id) => (await db(p)).appraisal_comps.find(c => c.id === id);
  const cChips = (p, id, k, on) => p.evaluate(([i, l, o]) => [...document.querySelectorAll(`#cmpScale-${i} [data-cmp-chip="${l}"]${o ? '[aria-pressed="true"]' : ''}`)].map(x => x.dataset.v), [id, k, on]);

  await part('1', async () => {
    const { ctx, p } = await mk({ seed: compSeed() }); await comps(p); const was = J((await db(p)).appraisal_comps); await pic(p, 'comparables-light');
    expect((await p.$$('[data-chipedit="comp_lifted"]')).length === 2 && (await p.$$('[data-chipedit="comp_held"]')).length === 2 && !(await small(p, '#cmpPage .cmp-scale button, #cmpPage .cmp-own summary')).length && !(await side(p)), '1: the link under both lists of each home, 44 px, no sideways scroll: ' + await small(p, '#cmpPage .cmp-scale button, #cmpPage .cmp-own summary'));
    expect(await p.evaluate(i => { const e = document.querySelector(`#cmpScale-${i} [data-cmp-own="l"] summary`); return e.textContent === '+ Add' && !!(e.compareDocumentPosition(document.getElementById('cmpEd-l-' + i)) & 4); }, A), '1: + Add, then the link, as he was shown');
    // from the second home: hide two standard chips, one of them tapped on the first home, and rename his own, tapped there too
    await p.click('#cmpEd-l-' + B); await wait(p, 400); const t = await text(p, '#chipSheet'); expect(/^Edit these chips ?What lifted this home ?Your chips ?Wide harbour outlook ?yours ?Rename ?Remove ?Standard chips ?Superior presentation ?Hide/.test(t) && /Homes you've already marked keep the chips you tapped\./.test(t), '1: the panel: ' + t); await pic(p, 'comparables-panel');
    await hide(p, 'Renovated kitchen'); await hide(p, 'Views'); await p.click(li('Wide harbour outlook') + ' [data-chiprengo]'); await p.fill('#chipRen', 'Harbour outlook'); await p.click('[data-chipren]'); await wait(p, 400); expect(/Homes already marked "Wide harbour outlook" keep that word/.test(await text(p, li('Harbour outlook'))), '1: renamed, and said');
    await p.evaluate(() => { document.querySelector('.tl-sheet-in').scrollTop = 0; }); expect(await p.evaluate(() => { const r = document.getElementById('chipDone').getBoundingClientRect(); return r.top > 0 && r.bottom <= innerHeight; }), '1: Done stays on the screen');
    expect(!(await small(p, '#chipSheet .btn')).length && !(await side(p)), '1: the panel at 390 px'); await done(p);
    expect(await p.evaluate(i => document.activeElement.id === 'cmpEd-l-' + i, B), '1: the keyboard is back on that home\'s link');
    // 2: the first home keeps all three, tapped; the second is offered none of the old ones; nothing saved moved
    const a = await cChips(p, A, 'l'), b = await cChips(p, B, 'l'); out.a = a; expect((await cChips(p, A, 'l', 1)).sort().join() === 'Renovated kitchen,Wide harbour outlook' && a.includes('Harbour outlook') && !a.includes('Views'), '2: tapped ones stay, in his old words: ' + a);
    expect(!b.some(x => ['Renovated kitchen', 'Views', 'Wide harbour outlook'].includes(x)) && b.includes('Harbour outlook') && b.includes('Outdoor living'), '2: not offered elsewhere: ' + b); expect(J((await db(p)).appraisal_comps) === was, '2: no home was saved again');
    // another chip tapped there: none of the kept ones is lost; a kept one untapped goes, and only that one
    await p.click(`#cmpScale-${A} [data-v="Outdoor living"]`); await wait(p, 500); expect((await cOf(p, A)).compare_lifted.join() === 'Renovated kitchen,Wide harbour outlook,Outdoor living', '2: another tap keeps them'); await p.click(`#cmpScale-${A} [data-v="Renovated kitchen"]`); await wait(p, 500);
    expect((await cOf(p, A)).compare_lifted.join() === 'Wide harbour outlook,Outdoor living' && !(await cChips(p, A, 'l')).includes('Renovated kitchen'), '2: untapped, and no longer offered');
    // 4: the hint under a building reason reads what is tapped, not the list
    await p.click('#cmpEd-h-' + A); await wait(p, 400); expect(/What held this home back/.test(await text(p, '#chipSheet .chip-for')), '1: the other list'); await hide(p, 'Building issues'); await hide(p, 'Steep driveway'); await done(p);
    expect(await p.isVisible('#cmpHintNever-' + A) && (await cChips(p, A, 'h', 1)).join() === 'Steep driveway,Building issues', '4: the building hint still shows: ' + await cChips(p, A, 'h', 1)); await p.click(`#cmpScale-${A} [data-v="Building issues"]`); await wait(p, 500); expect(!(await p.$('#cmpHintNever-' + A)) && (await cOf(p, A)).compare_held.join() === 'Steep driveway', '4: and goes when it is untapped');
    // his own added, half typed while another list is edited, kept; a hidden standard chip typed there comes back, in its own words
    await p.click(`#cmpScale-${B} [data-cmp-own="l"] summary`); await p.fill(`#cmpScale-${B} [data-fvown-in="comp_lifted"]`, 'renovated KITCHEN'); await p.click('#cmpEd-l-' + B); await wait(p, 400); await done(p); expect((await p.inputValue(`#cmpScale-${B} [data-fvown-in="comp_lifted"]`)) === 'renovated KITCHEN', '1: something half typed stays');
    await p.click('#cmpOwn-l-' + B); await wait(p, 700); expect((await cOf(p, B)).compare_lifted.join() === 'Renovated kitchen' && (await cChips(p, B, 'l')).filter(x => /kitchen/i.test(x)).length === 1 && /Added/.test(await text(p, '#bn-cmpOwn-l-' + B)), '2: added again: shown again, tapped, once');
    await comps(p); expect((await cChips(p, B, 'l')).includes('Harbour outlook') && !(await cChips(p, B, 'l')).includes('Views') && !(await cChips(p, B, 'h')).includes('Building issues') && (await cChips(p, A, 'l', 1)).join() === 'Outdoor living,Wide harbour outlook', '2: the same after a reload'); await ctx.close();
  });

  // 3: the drafting keeps its own words for every standard chip, so hiding one never changes what a home already marked is drafted from
  { const fn = fs.readFileSync(path.join(__dirname, '..', '..', 'fn', 'prefill_shared.ts'), 'utf8').toLowerCase(), miss = PL.COMP_LIFTED.concat(PL.COMP_HELD).filter(x => !fn.includes(`"${x.toLowerCase()}"`)); expect(miss.join() === 'Building issues,Consenting issues,Drainage issues', '3: the drafting has soft words for every standard chip but the three it never names: ' + miss); }

  // ── the First visit ──
  const fact = k => `[data-fvfact="${k}"]`, link = k => `${fact(k)} [data-chipedit]`, fOn = (p, k) => p.evaluate(s => [...document.querySelectorAll(s + ' .ichip input:checked')].map(x => x.value), k), fAll = (p, k) => p.evaluate(s => [...document.querySelectorAll(s + ' .ichip input')].map(x => x.value), k);
  const tap = async (p, box, x) => { await p.evaluate(([s, v]) => { const i = [...document.querySelectorAll(s + ' .ichip input')].find(y => y.value === v); if (!i) throw new Error('no chip ' + v); i.click(); }, [box, x]); await wait(p, 150); };
  const step = async (p, k) => { await p.click(`[data-fvsec="${k}"]`); await wait(p, 300); }, openAll = p => p.evaluate(() => document.querySelectorAll('.fv-group').forEach(d => { d.open = true; }));
  const start = async p => { await go(p, 'processes/first-visit', 900); if (!(await p.$('#fvAddr'))) throw new Error('no first visit start: ' + await T.at(p)); await p.fill('#fvAddr', '3 Sample Rise, Kenmure'); await p.click('#fvStartAddr'); await wait(p, 1200); };
  const addRoom = async (p, b) => { await p.click('#fvAddRoom'); await wait(p, 100); await p.click(`#fvAddRooms [data-fvaddroom="${b}"]`); await wait(p, 250); }, saved = async p => { await wait(p, 1500); return db(p); };

  await part('4', async () => {
    const { ctx, p } = await mk({ seed: seed({ tap_list_extras: [own('ideal_for', 'Kayakers')] }) }); await start(p);
    // a room's features
    await step(p, 'rooms'); await addRoom(p, 'sleepout'); await addRoom(p, 'bedroom'); const F = '.fv-room.open [data-fvchips^="feat_"]'; await tap(p, F, 'Heat pump'); await p.fill('.fv-room.open [data-fvown-in]', 'Reading nook');
    expect((await p.$$('.fv-room.open [data-chipedit="room_features"]')).length === 1 && !(await small(p, '.fv-room.open [data-chipedit]')).length, '1: the link under a room\'s features'); await p.click('.fv-room.open [data-chipedit]'); await wait(p, 400); expect(/Features of a room/.test(await text(p, '#chipSheet .chip-for')) && /Rooms you've already marked keep the chips you tapped/.test(await text(p, '#chipSheet')), '1: its panel');
    await hide(p, 'Heat pump'); out.foot = await text(p, '#chipSaid'); expect(await p.isVisible('#chipSaid') && out.foot === 'Heat pump: hidden from your chips.', '1: a long list says it above Done, where he is: ' + out.foot); await hide(p, 'Fireplace'); await done(p);
    expect((await fOn(p, F)).join() === 'Heat pump' && !(await fAll(p, F)).includes('Fireplace') && (await p.inputValue('.fv-room.open [data-fvown-in]')) === 'Reading nook', '2: the tapped feature stays, the other goes, half typed words stay'); await tap(p, F, 'Carpet'); let d = await saved(p); const bed = () => d.property_rooms.find(r => r.base === 'bedroom');
    expect(bed().features.slice().sort().join() === 'Carpet,Heat pump', '2: another tap keeps it: ' + bed().features); await tap(p, F, 'Heat pump'); d = await saved(p); expect(bed().features.join() === 'Carpet', '2: and it can be untapped');

    // the property: every list has the link and its own row, House included (its key has a capital letter, which the table never took)
    await step(p, 'property'); await openAll(p); const facts = PL.FACTS.filter(f => f[3]); await tap(p, fact('pType'), 'House'); await tap(p, fact('chattels_std'), 'Heat pumps'); await p.click(fact('chattels_std') + ' [data-fvchn="1"]'); await wait(p, 150);
    expect(facts.length === 14 && (await p.$$('#fvSec [data-chipedit]')).length === 14 && (await p.evaluate(() => [...document.querySelectorAll('#fvSec [data-fvown]')].every(b => b.closest('.fv-own').nextElementSibling.matches('.chip-editrow')))) && !(await small(p, '#fvSec [data-chipedit]')).length && !(await side(p)), '1: the link under each of the fourteen lists: ' + (await p.$$('#fvSec [data-chipedit]')).length);
    out.lists = []; for (const [k, label, , list] of facts) { const x = k === 'pType' ? 'House' : k === 'extra_spaces' ? 'Sleepout' : k === 'chattels_std' ? 'Heat pumps' : list[1]; await p.click(link(k)); await wait(p, 250); const h = await text(p, '#chipSheet .chip-for'); await hide(p, x); const e = await text(p, '#chipSheet .btn-note[data-kind="err"]'); await done(p); out.lists.push(PL.listOf(k)); const keep = ['House', 'Sleepout', 'Heat pumps'].includes(x);
      d = await db(p); expect(h === label && !e && rows(d, PL.listOf(k)) === x + ':hidden' && (await fAll(p, fact(k))).includes(x) === keep, `1: ${label}: hidden and saved: ${[h, e, rows(d, PL.listOf(k))]}`); }
    // 2 and 4: what was tapped, and what the rooms worked out, still show and still count
    expect((await fOn(p, fact('pType'))).join() === 'House' && (await fOn(p, fact('extra_spaces'))).join() === 'Sleepout' && /From your rooms/.test(await text(p, fact('extra_spaces'))), '4: the rooms still tick their extra space'); await tap(p, fact('extra_spaces'), 'Pool');
    await tap(p, fact('chattels_std'), 'Dishwasher'); await wait(p, 200); expect(/Heat pumps/.test(await text(p, fact('chattels_std') + ' .fv-chatn')) && /Chattels: Dishwasher, Heat pump/.test(await text(p, '#fvChatAg')) && /Heat pumps \(2\)/.test(await text(p, '#fvChatAg')), '4: the agreement\'s chattels read what is tapped: ' + await text(p, '#fvChatAg'));
    // his own, added to Property type for good; a name he already has is tapped in its own words, never twice
    await p.fill(fact('pType') + ' [data-fvown-in]', 'Bach'); await p.click('#fvown_property_type'); await wait(p, 500); expect(/Added "Bach" to your list/.test(await text(p, '#bn-fvown_property_type')) && (await fOn(p, fact('pType'))).join() === 'Bach', '1: his own property type joins the list: ' + await text(p, '#bn-fvown_property_type'));
    await p.fill(fact('outlook') + ' [data-fvown-in]', 'sea VIEWS'); await p.click('#fvown_outlook'); await wait(p, 500); expect((await fOn(p, fact('outlook'))).join() === 'Sea views', '2: typed again, tapped in its own words: ' + await fOn(p, fact('outlook')));
    d = await saved(p); const val = k => (d.property_fact_values || []).filter(v => v.key === k && v.source === 'tim').map(v => v.value).pop(); out.vals = ['extra_spaces', 'chattels_std', 'pType', 'outlook'].map(k => J(val(k))); expect(J((val('extra_spaces') || []).slice().sort()) === J(['Pool', 'Sleepout']) && J((val('chattels_std') || []).slice().sort()) === J(['Dishwasher', 'Heat pumps (2)']) && val('pType') === 'Bach', '2: saved whole: ' + out.vals); await pic(p, 'first-visit-property');

    // ideal for, his own renamed while it is tapped: the visit keeps the old words
    await step(p, 'buyers'); const I = '[data-fvchips="ideal_for"]'; await tap(p, I, 'Kayakers'); await tap(p, I, 'Gardeners'); await p.click('#fvSec [data-chipedit="ideal_for"]'); await wait(p, 400); await hide(p, 'Gardeners'); await p.click(li('Kayakers') + ' [data-chiprengo]'); await p.fill('#chipRen', 'Paddlers'); await p.press('#chipRen', 'Enter'); await wait(p, 400); await done(p);
    expect((await fOn(p, I)).sort().join() === 'Gardeners,Kayakers' && (await fAll(p, I)).includes('Paddlers'), '2: ideal for keeps his old words beside the new chip: ' + await fOn(p, I)); await tap(p, I, 'Artists and creators'); d = await saved(p); out.ideal = (d.qa_answers.find(a => a.question_key === 'ideal_for') || {}).value; expect((out.ideal || []).slice().sort().join() === 'Artists and creators,Gardeners,Kayakers', '2: and saves them: ' + J(out.ideal));

    // 5: no signal. The panel says an edit needs signal, nothing moves; opened from closed, the phone's lists leave the hidden ones off
    await p.click('#fvSec [data-chipedit="ideal_for"]'); await wait(p, 300); expect(!(await p.isVisible('#chipNoSig')), '5: with signal, no line'); await noSignal(ctx, p, true); expect(await p.isVisible('#chipNoSig') && /Changing your chips needs signal/.test(await text(p, '#chipNoSig')), '5: the panel says it needs signal'); await pic(p, 'panel-nosignal'); await hide(p, 'Students');
    expect(/Not saved\. Check you have signal/.test(await text(p, li('Students'))) && !!(await p.$('#chipStd li[data-chip="Students"]')), '5: and nothing moves'); await done(p); await noSignal(ctx, p, false); await wait(p, 900);
    await p.evaluate(() => { localStorage.setItem('mockOffline', '1'); localStorage.setItem('fakeOffline', '1'); }); await p.reload(); await wait(p, 1800); expect((await fOn(p, I)).sort().join() === 'Artists and creators,Gardeners,Kayakers' && (await fAll(p, I)).includes('Paddlers') && (await fAll(p, I)).includes('Students'), '5: opened with no signal: his chips, and what he tapped');
    await step(p, 'property'); await openAll(p); const L5 = await fAll(p, fact('cladding')); expect(!L5.includes('Brick') && L5.includes('Stone') && !(await fAll(p, fact('pType'))).includes('House') && (await fAll(p, fact('pType'))).includes('Bach'), '5: the hidden ones are left off from the phone: ' + L5);
    await p.click(link('cladding')); await wait(p, 300); expect(await p.isVisible('#chipNoSig') && !!(await p.$('#chipHid li[data-chip="Brick"]')), '5: said as the panel opens'); await ctx.close();
  });

  // dark, and the panel on a long list; Escape closes it
  await part('5', async () => {
    const { ctx, p } = await mk({ dark: true }); await start(p); await step(p, 'property'); await openAll(p); expect(!(await side(p)), '1: dark, no sideways scroll'); await p.click(link('chattels_removed')); await wait(p, 400); await pic(p, 'long-dark'); expect(!(await side(p)) && await p.evaluate(() => { const f = document.querySelector('.chip-foot'); return getComputedStyle(f).backgroundColor === getComputedStyle(document.querySelector('.tl-sheet-in')).backgroundColor && f.getBoundingClientRect().bottom <= innerHeight + 1; }), '1: the foot sits on the panel, in dark too');
    await p.click('#chipAddOne'); await p.fill('#chipNew', 'Boat trailer'); await p.press('#chipNew', 'Enter'); await wait(p, 400); await p.keyboard.press('Escape'); await wait(p, 300); expect(!(await p.$('#chipSheet')) && (await fAll(p, fact('chattels_removed'))).includes('Boat trailer'), '1: added there, offered here'); await ctx.close();
  });

  // 6: met living there, and later they own it
  await part('6', async () => {
    const { ctx, p } = await mk({ run: { kind: 'door', name: 'Sample Street, Kenmure', at: Date.now(), n: 0 } }); const door = async owns => { await go(p, 'leads/met', 900); await p.fill('#mtNo', '14'); await p.fill('#mtFirst', 'Pat'); await chip(p, 'met_who', 'Neighbour'); if (owns) await p.check('#mtOwn'); await p.click('#mtNext'); await wait(p, 900); };
    await door(false); let d = await db(p); const c = d.crm_contacts[0]; await go(p, 'people/' + c.id, 1200); expect(/^Lives: 14 Sample Street/.test(await text(p, '#ppLives')), '6: met living there: ' + await text(p, '#ppLives'));
    await door(true); d = await db(p); const L = d.crm_property_links.filter(x => x.contact_id === c.id); expect(d.crm_contacts.length === 1 && L.length === 2 && L.find(x => x.role === 'owner').is_current && !L.find(x => x.role === 'occupier').is_current && !!L.find(x => x.role === 'occupier').ended_on, '6: they own it: the owner, the other link ended and kept: ' + J(L.map(x => [x.role, x.is_current])));
    await go(p, 'people/' + c.id, 1200); expect(!(await p.$('#ppLives')) && /14 Sample Street/.test(await text(p, '#ppOwns')) && /Owns now/.test(await text(p, '#ppOwns')), '6: their page says owns, not lives'); await ctx.close();
  });
});
