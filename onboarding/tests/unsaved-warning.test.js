// "You have typed something on this page that is not saved yet" (Tim, 26 December 2026: it came up site wide even when he had saved), against
// the mock database with invented data only. Checked: 1. the keeper on its own (src/unsaved-core.js), in a page: saved by the words that went,
// by a Save button for the page or the card, by a box that saves itself; not by a call that fails, by one that only reads or drafts, by another
// card's button, or by what was typed before a change made while it saved; undone typing and boxes the page emptied hold nothing to lose.
// 2. the portal: leaving asks nothing after a save (the sales report picture as Tim met it, a lead's notes, About
// and contact), by a link, by Back and on reload; and still asks, each time, when something not saved can't be kept on the device either
// (113: words that can be are kept, and nothing is asked: keep-tap.test.js).
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..'), rd = (...f) => fs.readFileSync(path.join(ROOT, ...f)), str = (...f) => rd(...f).toString();
const bundle = str('onboarding', 'portal.js'), shell = str('portal', 'index.html'), cat = str('catalogue.js'), mock = str('onboarding', 'tests', 'mock.js'), core = str('onboarding', 'src', 'unsaved-core.js');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/', AGENT = 'agent-test@example.com', ORIG = rd('sales-report', 'share.jpg');
const out = {}, errs = [], expect = (c, m) => { if (!c) errs.push(m); };
(async () => {
  const b = await chromium.launch();
  // ── 1. the keeper on its own ──
  { const p = await b.newPage(); p.on('pageerror', e => errs.push('core page: ' + e.message));
    await p.setContent(`<div id="main"><div class="card" id="c1"><textarea id="note"></textarea><input type="checkbox" id="tick"><button id="add">Add</button><button id="rm">Remove</button></div>
      <div class="card" id="c2"><input id="name"><input id="fig"><select id="sel"><option>a</option><option>b</option></select><button id="b2">Save</button></div>
      <input type="radio" name="r" value="1"><input type="radio" name="r" value="2"><button id="all">Save this picture</button><ul id="list"><li><input type="checkbox"></li></ul></div><button id="over">Send</button>`);
    await p.addScriptTag({ content: core });
    await p.evaluate(() => { const main = document.getElementById('main'); window.K = UNSAVED.make({ root: () => main });
      document.addEventListener('beforeinput', e => K.before(e), true); document.addEventListener('input', e => K.typed(e), true); document.addEventListener('change', e => K.changed(e), true);
      document.addEventListener('click', e => { const x = e.target.closest('button'); if (x) K.pressed(x); }, true);
      window.send = (sent, res, name, quiet) => K.watch({ then: (f, r) => Promise.resolve(res || { data: 1, error: null }).then(f, r) }, sent, name || 'agent_x_save', quiet); });
    const quiet = s => p.evaluate(async s => { await send(s, undefined, 'agent_repo_add', true); }, s), any = () => p.evaluate(() => K.any()), send = (s, r, n) => p.evaluate(async ([s, r, n]) => { await send(s, r || undefined, n); }, [s, r, n]);
    const type = async (id, t) => { await p.click(id); await p.keyboard.type(t); }, fresh = () => p.evaluate(() => { document.querySelectorAll('input,textarea').forEach(x => { if (/radio|checkbox/.test(x.type)) x.checked = false; else x.value = ''; }); K.clear(); });
    await type('#note', 'Rang about the roof'); expect(await any(), 'typed: unsaved');
    await send({ p: { deep: ['He said: rang about the ROOF.'] } }, { data: null, error: { message: 'Failed to fetch' } }); expect(await any(), 'a call that fails saves nothing');
    await send({ q: 'Rang about the roof' }, null, 'agent_lead_get'); await send({ q: 'Rang about the roof' }, null, 'doc-prefill'); expect(await any(), 'nor one that only reads or drafts');
    await send({ p: 'something else' }); expect(await any(), 'nor one that sent something else');
    await send({ p: { deep: ['He said: rang about the ROOF.'] } }); expect(!(await any()), 'the words went: saved');
    await fresh(); await type('#note', 'first line'); await p.keyboard.press('Enter'); await p.keyboard.type('the second'); await send({ tips: ['first line', 'the second'] }); expect(!(await any()), 'sent line by line: saved');
    await fresh(); await type('#note', 'abc'); for (let i = 0; i < 3; i++) await p.keyboard.press('Backspace'); expect(!(await any()), 'typed and taken out again: nothing to lose');
    await fresh(); await type('#note', 'abc'); await p.evaluate(() => { document.getElementById('note').value = ''; }); expect(!(await any()), 'emptied by the page: nothing to lose');
    await fresh(); await type('#fig', '1.25m'); await p.click('#b2'); await send({ price: 1250000 }); expect(!(await any()), 'its own card\'s Save, whatever it was sent as');
    await fresh(); await type('#name', 'Sample'); await p.click('#add'); await send({ other: 1 }); expect(await any(), 'another card\'s button leaves it');
    await fresh(); await type('#note', 'Sample'); await p.click('#rm'); await send({ id: 1 }); expect(await any(), 'Remove is not a save');
    await fresh(); await type('#name', 'Sample'); await p.click('#all'); await send({ other: 1 }); expect(!(await any()), 'the page\'s Save covers the page');
    await fresh(); await type('#name', 'Sample'); await p.click('#all'); await send({ a: 1 }); await send({ b: 1 }, { data: null, error: { message: 'no' } }); expect(await any(), 'a second call that fails under the same press: still unsaved');
    await p.click('#all'); await send({ a: 1 }); expect(!(await any()), 'and saved on the next try');
    await fresh(); await type('#name', 'Sample'); await p.evaluate(() => { const done = send({ n: 'Sample' }, new Promise(r => { window.go = () => r({ data: 1, error: null }); })); window.w = done.then(() => { }); }); await type('#name', ' two'); await p.evaluate(async () => { go(); await w; }); expect(await any(), 'typed on while it saved: that is still unsaved');
    await fresh(); await p.click('#tick'); expect(await any(), 'a tick counts'); await p.click('#tick'); expect(!(await any()), 'ticked and unticked: nothing');
    await p.click('#tick'); await send({ on: true }); expect(!(await any()), 'a tick that saves itself');
    await fresh(); await p.click('input[value="2"]'); expect(await any(), 'a choice counts'); await p.click('#all'); await send({ key: 'x' }); expect(!(await any()), 'and is saved by the page\'s Save');
    await fresh(); await p.click('input[value="2"]'); await p.evaluate(() => { document.querySelectorAll('[name=r]').forEach(x => { x.checked = false; }); }); expect(!(await any()), 'cancelled: nothing chosen, nothing to lose');
    await fresh(); await type('#note', 'Kept'); await p.evaluate(() => { const o = document.getElementById('note'), n = o.cloneNode(); n.value = o.value; o.replaceWith(n); }); expect(await any(), 'drawn again with his words in it: still unsaved'); await p.evaluate(() => { document.getElementById('note').remove(); }); 
    // two small forms open side by side, neither in a card of its own: one's Save leaves the other
    await fresh(); await p.evaluate(() => { document.getElementById('c1').insertAdjacentHTML('afterend', '<details open id="fold"><div><div id="f1"><input id="n1"><p><button id="s1">Save</button></p></div></div><div><div id="f2"><input id="n2"><select id="r2"><option>a</option><option>b</option></select><p><button id="x2">Cancel</button></p></div></div></details>'); });
    await type('#n2', 'Second note'); await p.selectOption('#r2', 'b'); await type('#n1', 'x'); await p.click('#s1'); await send({ id: 1 }); expect(await any(), 'saving one form leaves the other unsaved'); await send({ note: 'Second note' }); expect(await any(), 'its choice too');
    await p.click('#x2'); expect(await any(), 'Cancel counts only once the form is put away'); await p.evaluate(() => { document.getElementById('f2').hidden = true; }); expect(!(await any()), 'cancelled and put away: nothing to lose'); await p.evaluate(() => document.getElementById('fold').remove());
    // two saves in one part of the page, and a call that only drafts
    await fresh(); await p.evaluate(() => { document.getElementById('c1').insertAdjacentHTML('afterend', '<details open id="fold"><div><input id="d1"><p><button id="ds">Save</button></p><textarea id="d2"></textarea><p><button id="dw">Save wording</button></p></div></details>'); });
    await type('#d1', '9'); await type('#d2', 'Our own words'); await p.click('#dw'); await send({ other: 1 }); expect(await any(), 'Save wording leaves the days above it, which have their own Save'); await p.click('#ds'); await send({ other: 1 }); expect(!(await any()), 'and their own Save takes them'); await p.evaluate(() => document.getElementById('fold').remove());
    await fresh(); await type('#name', 'Vendor to clear the gutters'); await send({ action: 'write_clause', ask: 'Vendor to clear the gutters' }, null, 'offer-draft'); expect(await any(), 'asking the AI for a clause saves nothing');
    await fresh(); await type('#fig', '7'); const late = await p.evaluate(() => { const i = document.getElementById('fig'); i.value = '78'; i.dispatchEvent(new Event('input', { bubbles: true })); const r = K.last(); K.kept(r); return [!!r, K.any()]; }); expect(late[0] && !late[1], 'kept on the phone by the page itself');
    // from the review: what must still ask
    await fresh(); await type('#name', 'Owner Sample'); await p.click('#main', { position: { x: 1, y: 1 } }); await quiet({ path: 'x.jpg' }); expect(await any(), 'a photo going up in the background doesn\'t save the box just left'); await send({ other: 'x' }); expect(await any(), 'nor does another call straight after, without the words');
    await quiet({ owners: 'Owner Sample' }); expect(await any(), 'nor one sent late with the very same words: they may be another record\'s');
    await p.evaluate(() => { window.done = K.carried({ owners: ['Someone else'] }); done(); }); expect(await any(), 'a page\'s own background save lets go of what it carried, and no more'); await p.evaluate(() => { window.done = K.carried({ owners: ['Owner Sample'] }); }); await type('#name', 's'); await p.evaluate(() => done()); expect(await any(), 'not what he has typed since'); await p.evaluate(() => { K.carried(['Owner Samples'])(); }); expect(!(await any()), 'and lets go of it once it has gone');
    await fresh(); await type('#name', 'Owner Sample'); await p.evaluate(() => { document.getElementById('main').inert = true; const o = document.createElement('div'); o.className = 'bd-over'; document.body.append(o); }); await send({ owners: 'Owner Sample' }); expect(await any(), 'nor does a page standing over this one');
    await p.evaluate(() => document.querySelector('.bd-over').remove()); await send({ owners: 'Owner Sample' }); expect(!(await any()), 'but one sent as he leaves, while the next page waits, does'); await p.evaluate(() => { document.getElementById('main').inert = false; });
    await fresh(); await type('#fig', '3'); await send({ position: 3 }); expect(!(await any()) === false, 'a figure still being typed isn\'t taken as sent by another 3');
    await fresh(); await type('#name', 'Kenmure'); await send({ address: '12 Sample Place, Kenmure' }); expect(await any(), 'a word found inside something else isn\'t taken as sent');
    await fresh(); await type('#name', 'Sample'); await p.click('#b2'); await p.evaluate(() => K.refused(document.getElementById('b2'))); await send({ other: 1 }); expect(await any(), 'a Save the page turned down saves nothing, whatever is sent next');
    await fresh(); await type('#name', 'Sample'); await p.click('#b2'); await p.waitForTimeout(3300); await send({ other: 1 }); expect(await any(), 'nor does one that sent nothing');
    await fresh(); await type('#name', 'Sample'); await p.click('#b2'); await p.evaluate(async () => { await send({ a: 1 }, new Promise(r => setTimeout(() => r({ data: 1, error: null }), 3400)), 'agent_x_get'); await send({ b: 1 }); }); expect(!(await any()), 'a slow Save in two calls still counts');
    await fresh(); await type('#name', 'Sample'); await p.click('#over'); await send({ message: 1 }); expect(await any(), 'Send in a panel over the page leaves the page');
    await fresh(); await type('#name', 'Sample'); await p.click('#b2'); await send({ p: 'Sample' }, { data: { stale: true }, error: null }); expect(await any(), 'changed on another device: not saved');
    await fresh(); await p.click('#list input'); await p.evaluate(() => { const l = document.getElementById('list'); l.innerHTML = '<li><input type="checkbox" checked></li>'; }); expect(await any(), 'a tick drawn again: still unsaved'); await p.click('#all'); await send({ list: [1] }); expect(!(await any()), 'until the page\'s Save');
    await fresh(); expect(await p.evaluate(async () => { const f = await K.watch({ then: (a, b) => Promise.reject(new Error('down')).then(a, b) }, {}, 'agent_x_save').then(() => 'no', e => e.message), c = {}; c.me = c; return f + '|' + (await K.watch({ then: (a, b) => Promise.resolve(7).then(a, b) }, c, 'x')); }) === 'down|7', 'a call\'s own answer and error come through untouched');
    await p.close(); }

  // ── 2. the portal ──
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true }); ctx.setDefaultTimeout(10000); const cors = { 'Access-Control-Allow-Origin': '*' };
  await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
  await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
  await ctx.route('https://*.supabase.co/**', r => r.fulfill({ status: 400, contentType: 'application/json', body: '{}' }));
  await ctx.route('https://portal.dunnerstunner.co.nz/**', r => r.fulfill({ headers: cors, contentType: 'text/html', body: '' }));
  await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: cors, body: bundle }));
  await ctx.route(PK + '/catalogue.js*', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
  await ctx.route(PK + '/sales-report/share.jpg', r => r.fulfill({ headers: cors, contentType: 'image/jpeg', body: ORIG }));
  const p = await ctx.newPage(); let asked = [], stay = false; p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('dialog', d => { asked.push(d.type() + ': ' + d.message()); stay ? d.dismiss() : d.accept(); });
  const wait = ms => p.waitForTimeout(ms || 700), at = () => p.evaluate(() => location.pathname.replace('/portal/', '')), set = (k, v) => p.evaluate(([k, v]) => v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v), [k, v]);
  const nav = async x => { await p.evaluate(x => document.querySelector(`#pNav a[data-plink="${x}"]`).click(), x); await wait(900); };
  const none = m => { expect(!asked.length, m + ': it asked: ' + asked.join(' / ')); asked = []; }, once = m => { expect(asked.length === 1 && /not saved yet/.test(asked[0]), m + ': asked ' + JSON.stringify(asked)); asked = []; };
  await p.goto(PB); await p.evaluate(a => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify([a])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: a } })); localStorage.setItem('mockdb', JSON.stringify({ properties: [], storage_objects: {} })); }, AGENT);
  await p.goto(PB + 'leads'); await wait(1200);

  // the sales report picture, as in Tim's screenshot: choose, save, leave
  await nav('appraisals'); await p.evaluate(() => document.querySelector('a[data-plink="settings/report-picture"]').click()); await p.waitForSelector('#shPage'); await wait();
  const choose = async () => { await p.$$eval('input[name="shPick"]', l => l[0].click()); await p.waitForSelector('#shSave:not([hidden])'); };
  await choose(); stay = true; await nav('people'); once('a picture chosen and not saved'); expect(await at() === 'settings/report-picture', 'and he can stay'); stay = false;
  await p.click('#shBack'); await wait(); await nav('people'); none('chosen, then cancelled');
  await p.goBack(); await p.waitForSelector('#shPage'); await wait(); await choose(); await p.click('#shSave'); await p.waitForFunction(() => /^Saved\./.test((document.getElementById('bn-shSave') || {}).textContent || '')); 
  await p.goBack(); await wait(900); none('picture saved, then Back'); expect(await at() !== 'settings/report-picture', 'and he has gone back');

  // About and contact: a page that keeps its own "holds a change" mark still asks, and lets go when saved
  await p.goto(PB + 'settings/about'); await p.waitForSelector('#spPage'); await wait(); asked = [];
  const box = '#spPage input[type="text"]'; await p.evaluate(() => { window.realSet = Storage.prototype.setItem; Storage.prototype.setItem = function () { throw new Error('full'); }; }); await p.click(box); await p.keyboard.type('x'); stay = true; await nav('prospecting'); once('a detail changed and not saved'); expect(await at() === 'settings/about', 'and he can stay'); stay = false; await p.evaluate(() => { Storage.prototype.setItem = window.realSet; });
  await p.click('#spSave'); await p.waitForFunction(() => /^Saved/.test((document.getElementById('bn-spSave') || {}).textContent || '')); await nav('prospecting'); none('details saved');

  // a lead: made, then its notes
  const id = await p.evaluate(async () => { const r = await window.supabase.createClient('x', 'y').rpc('agent_lead_create', { p: { kind: 'seller', name: 'Owner Sample', address: '12 Sample Place, Kenmure, Dunedin' } }); return r.data && r.data.id; });
  out.lead = !!id; await p.goto(PB + 'leads/' + id); await p.waitForSelector('#ldPage'); await wait();
  const say = async t => { await p.evaluate(() => { document.getElementById('ldSeenFold').open = true; }); await p.click('#ldENotes'); await p.keyboard.type(t); };
  // 113: they save as he types, so nothing is ever asked, and words whose save failed wait on the device
  await set('mockFailRpc', 'agent_lead_keep'); await say('Rang about the roof. '); await wait(1300); await nav('people'); none('notes whose save failed: kept on the device'); await set('mockFailRpc', null);
  await p.goBack(); await p.waitForSelector('#ldPage'); await wait(1800); expect(/Rang about the roof/.test(await p.$eval('#ldNotesV', x => x.textContent)), 'the notes are saved'); await nav('people'); none('notes saved, then the menu');
  await p.goBack(); await p.waitForSelector('#ldPage'); await wait(); await say('More. '); await p.reload(); await wait(1500); none('a reload straight after typing'); expect(/More\./.test(await p.$eval('#ldENotes', x => x.value)), 'and the words are there');
  await p.waitForSelector('#ldPage'); await say('Again. '); await wait(1300); await p.reload(); await wait(1000); none('saved, then a reload');
  // a First visit keeps every change on the phone as it is made: nothing to ask, and a box waiting for its own button is kept too (113)
  await p.goto(PB + 'processes/first-visit'); await p.waitForSelector('#fvStartNone'); await p.click('#fvStartNone'); await p.waitForSelector('#fvNotes'); await wait(); asked = [];
  await p.click('#fvNotes'); await p.keyboard.type('ok'); await wait(900); await nav('people'); none('visit notes, two letters, no address yet (kept on the phone)');
  await p.goBack(); await p.waitForSelector('#fvNotes'); await wait(); expect(await p.inputValue('#fvNotes') === 'ok', 'and they are still there');
  await p.click('#fvAddrEdit'); await p.keyboard.type('12 Sample Place'); await wait(600); await nav('people'); none('an address typed and not yet saved with its button'); await p.goBack(); await p.waitForSelector('#fvNotes'); await wait(1500); expect(await p.inputValue('#fvAddrEdit') === '12 Sample Place', 'it is there when he is back');
  await wait(300);
  await ctx.setOffline(true); await p.click('#fvAddrSave'); await p.waitForFunction(() => /Saved on this phone/.test((document.getElementById('bn-fvAddrSave') || {}).textContent || '')); await wait(300); await nav('people'); none('the address, saved on the phone with no signal'); await ctx.setOffline(false);
  // a search is nothing to save
  asked = []; await p.goto(PB + 'people'); await wait(900); asked = []; await nav('prospecting'); none('just looking around');
  await b.close();
  console.log(JSON.stringify(Object.assign(out, { errs }), null, 1));
})().catch(e => { console.log(JSON.stringify(Object.assign(out, { errs: errs.concat('crashed: ' + e.message) }), null, 1)); process.exit(1); });
