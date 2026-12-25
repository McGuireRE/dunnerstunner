// 101 "Edit these chips" (storyboard 17 December 2026, screen 7): hide and show again, his own renamed and removed, + Add a chip; the
// four "who" chips stay; what is already tapped or saved keeps its words; refusals and no signal said at the button; the keyboard.
require('./contact-chips-kit.js')('contact-chips-edit', async T => {
  const fs = require('fs'), path = require('path'); const { expect, out, mk, wait, go, db, text, side, chip, chips, on, small, pic, tagsOf, part, noSignal, seed } = T;
  const run = { kind: 'door', name: 'Sample Street, Kenmure', at: Date.now(), n: 0 }, open = async (p, l) => { await p.click(`#mtPage [data-chipset="${l}"] [data-chipedit]`); await wait(p, 500); }, li = x => `#chipSheet li[data-chip="${x}"]`;
  const row = (p, l) => p.evaluate(x => (JSON.parse(localStorage.getItem('mockdb')).tap_list_extras || []).filter(r => r.list === x).map(r => [r.item, r.hidden ? 'hidden' : r.archived_at ? 'aside' : 'on'].join(':')).join(), l);

  await part('1', async () => {
    const { ctx, p } = await mk({ run, seed: seed({ tap_list_extras: [{ id: 1, list: 'met_sit', item: 'Moving to Sample Bay', archived_at: null, hidden: false }] }) }); await go(p, 'leads/met', 1000); await chip(p, 'met_who', 'Just met'); await p.fill('#mtFirst', 'Pat'); await chip(p, 'met_sit', 'Moving to Sample Bay'); await chip(p, 'met_sit', 'Downsizing');
    await open(p, 'met_sit'); await pic(p, 'edit'); const t = await text(p, '#chipSheet'); expect(/^Edit these chips ?Where things stand ?Your chips ?Moving to Sample Bay ?yours ?Rename ?Remove/.test(t) && /Standard chips ?Not selling now ?Hide/.test(t) && !/Hidden/.test(t) && /People you've already marked keep the chips you tapped\./.test(t) && /\+ Add a chip ?Done$/.test(t), '1: the panel: ' + t);
    expect(!(await small(p, '#chipSheet .btn')).length && !(await side(p)), '1: 44 px taps, no sideways scroll: ' + await small(p, '#chipSheet .btn'));
    // hide a standard chip: it moves to Hidden, and can be shown again
    await p.click(li('Renting it out') + ' [data-chiphide]'); await wait(p, 500); expect(!!(await p.$('#chipHid li[data-chip="Renting it out"]')) && /Hidden from your chips/.test(await text(p, li('Renting it out'))) && await row(p, 'met_sit') === 'Moving to Sample Bay:on,Renting it out:hidden', '1: hidden, said there: ' + await row(p, 'met_sit'));
    await p.click(li('Downsizing') + ' [data-chiphide]'); await wait(p, 500); await pic(p, 'edit-hidden'); await p.click(li('Renting it out') + ' [data-chipshow]'); await wait(p, 500); expect(!!(await p.$('#chipStd li[data-chip="Renting it out"]')), '1: Show again');
    // rename his own; a standard chip has no Rename
    expect(!(await p.$('#chipStd [data-chiprengo]')), '1: a standard chip is never renamed'); await p.click(li('Moving to Sample Bay') + ' [data-chiprengo]'); expect(!(await small(p, '#chipSheet .btn')).length, '1: the rename row too'); await p.fill('#chipRen', 'Call back'); await p.click('[data-chipren]'); await wait(p, 200); expect(/You already have that chip/.test(await text(p, li('Moving to Sample Bay'))), '1: never two the same'); await p.fill('#chipRen', 'downsizing'); await p.click('[data-chipren]'); await wait(p, 200); expect(/standard chip you have hidden/.test(await text(p, li('Moving to Sample Bay'))), '1: nor a hidden one');
    await p.fill('#chipRen', 'Moving to Example Bay'); await p.press('#chipRen', 'Enter'); await wait(p, 500); expect(/Renamed\. People already marked "Moving to Sample Bay" keep that word\./.test(await text(p, li('Moving to Example Bay'))), '1: renamed, and said');
    // add one here
    await p.click('#chipAddOne'); await p.fill('#chipNew', 'Has a boat'); await p.click('[data-chipnew]'); await wait(p, 500); expect(!!(await p.$('#chipMine li[data-chip="Has a boat"]')), '1: + Add a chip'); await p.click('#chipDone'); await wait(p, 300);
    // back on the page: what he had typed and tapped is there, a chip hidden while tapped stays for this save, the renamed one keeps its tap
    expect(!(await p.$('#chipSheet')) && (await p.inputValue('#mtFirst')) === 'Pat' && (await on(p, 'met_sit')).sort().join() === 'Downsizing,Moving to Example Bay' && (await chips(p, 'met_sit')).includes('Has a boat') && await p.evaluate(() => document.activeElement.dataset.chipedit === 'met_sit'), '1: back where he was: ' + await on(p, 'met_sit'));
    await p.fill('#mtNo', '14'); await p.click('#mtNext'); await wait(p, 900); let d = await db(p); const c = d.crm_contacts[0]; expect(tagsOf(d, c.id).join() === 'Downsizing,Just met,Moving to Example Bay', '1: saved with them: ' + tagsOf(d, c.id)); expect(!(await chips(p, 'met_sit')).includes('Downsizing'), '1: the next person\'s row leaves the hidden one off');
    // remove his own: the person keeps the tag
    await open(p, 'met_sit'); await p.click(li('Moving to Example Bay') + ' [data-chiprm]'); await wait(p, 500); expect(/"Moving to Example Bay" is off your chips/.test(await text(p, '#chipSaid')) && !(await p.$(li('Moving to Example Bay'))), '1: removed, and said'); await p.keyboard.press('Escape'); await wait(p, 300); d = await db(p); expect(!(await p.$('#chipSheet')) && !(await chips(p, 'met_sit')).includes('Moving to Example Bay') && tagsOf(d, c.id).includes('Moving to Example Bay'), '1: whoever is marked keeps it');
    // a hidden chip added again from the row is shown again, never a second one; the lists come back after a reload
    await p.click('[data-chipset="met_sit"] [data-chipadd]'); await p.fill('[data-chipset="met_sit"] .chip-addbox input', 'DOWNSIZING'); await p.press('[data-chipset="met_sit"] .chip-addbox input', 'Enter'); await wait(p, 600); expect((await on(p, 'met_sit')).join() === 'Downsizing' && (await chips(p, 'met_sit')).filter(x => /downsizing/i.test(x)).length === 1, '1: added again: shown again'); await go(p, 'leads/met', 1000); out.list = await chips(p, 'met_sit'); expect(out.list.includes('Downsizing') && out.list.includes('Has a boat') && out.list.length === 9, '1: the same after a reload: ' + out.list); await ctx.close();
  });

  await part('2', async () => {
    const { ctx, p } = await mk({ run, dark: true }); await go(p, 'leads/met', 1000); await open(p, 'met_who'); expect(!(await p.$('#chipSheet [data-chiphide]')) && (await text(p, '#chipStd')).match(/Always shown/g).length === 4 && /These four decide where the person is saved/.test(await text(p, '#chipSheet')), '2: the four who chips stay'); await pic(p, 'edit-who-dark'); await p.click('#chipDone');
    // how you met: the run's own chip hidden is still tapped for this run
    await open(p, 'met_how'); await p.click(li('Door knock') + ' [data-chiphide]'); await wait(p, 500); await p.click('#chipDone'); await wait(p, 200); expect((await on(p, 'met_how')).join() === 'Door knock', '2: the run keeps how you met');
    // no signal: nothing changes, and it says so at the button
    await open(p, 'met_how'); await noSignal(ctx, p, true); await p.click(li('Event') + ' [data-chiphide]'); await wait(p, 500); expect(/Not saved\. Check you have signal/.test(await text(p, li('Event'))) && !!(await p.$('#chipStd li[data-chip="Event"]')), '2: with no signal it says so and nothing moves');
    // the keyboard stays inside the panel
    await p.focus('#chipDone'); await p.keyboard.press('Tab'); expect(await p.evaluate(() => !!document.activeElement.closest('#chipSheet')), '2: the keyboard stays in the panel'); await ctx.close();
  });

  // the panel's lists: the contact chips here; Comparables and the First visit (every fact with a chip list) are in contact-chips-lists.test.js
  const app = fs.readFileSync(path.join(__dirname, '..', 'src', 'app.js'), 'utf8'), sets = /const CHIP_SETS = \{([\s\S]*?)\n  \};/.exec(app)[1]; expect((sets.match(/^\s{4}(\w+): \{/gm) || []).map(x => x.trim().split(':')[0]).join() === 'met_how,met_who,met_sit,comp_lifted,comp_held,room_features,ideal_for', '3: the lists with the panel');
});
