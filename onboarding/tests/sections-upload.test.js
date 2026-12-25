// The Sections screen of an appraisal while a header photo or an introduction video is going up (25 December 2026), against the mock
// database, with invented data only. The fault this guards: choosing a file on one appraisal, then opening another's Sections before it
// had finished, saved the second one's wording and private notes onto the first.
//   a. Leaving asks first. Staying: it goes on. Leaving: it stops, nothing of it is kept, and neither appraisal is changed. A save on its
//      way is finished before he goes. The plain links and the browser's Back both ask.
//   b. One file at a time. A redraw keeps what is said. What he types while a photo is saved stays, and stays unsaved.
//   c. Saves that fail, or whose answer is lost: the file in use is the one the appraisal names, and no other is left behind.
//   d. The AI's draft arriving after he has left changes nothing.
//   e. Slow signal: once he has left, the old screen is greyed and takes no typing; and a first appraisal still loading when a second is
//      opened never draws under the second's address.
const { chromium } = require('playwright'); const fs = require('fs'), path = require('path');
const ROOT = path.join(__dirname, '..', '..');
const bundle = fs.readFileSync(path.join(__dirname, '..', 'portal.js'), 'utf8');
const shell = fs.readFileSync(path.join(ROOT, 'portal', 'index.html'), 'utf8');
const cat = fs.readFileSync(path.join(ROOT, 'catalogue.js'), 'utf8');
const mock = fs.readFileSync(path.join(__dirname, 'mock.js'), 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const out = {}, errs = [], expect = (c, m) => { if (!c) errs.push(m); };
const now = new Date().toISOString();
const SETUP = { v: 1, suburb: 'Rbvale', preparedFor: 'Robin', note: 'Thanks for having me through.', campaign: { kind: 'standard' }, method: 'deadline', plan: 'premium', basis: 'comparables', header: 'own', tabs: { reinz: true } };
const view = (id, word, o) => ({ id, property_id: null, title: word + ': Market Appraisal', address: 'RB ' + word + ' Road, Rbvale', prepared_for: 'Robin', prepared_on: now.slice(0, 10), status: 'draft', created_by: 'agent-test@example.com', created_at: now, updated_at: now, kind: 'standard',
  private_notes: word + ' notes', setup: Object.assign(JSON.parse(JSON.stringify(SETUP)), { home: { ad: { title: 'To ' + word, body: word + ' ad', ticked: false } } }, o || {}),
  fields: { ranges: [{ key: 'A', option: 'Your home', involves: '', low: 520000, high: 575000 }] }, sections: [{ type: 'para', text: 'Hello.' }] });
const SEED = () => ({ properties: [], property_people: [], agreements: [], agreement_people: [], agreement_events: [], prelistings: [], property_documents: [], property_rooms: [], first_visits: [], qa_answers: [], property_fact_values: [], property_profile: [],
  appraisal_views: [view('ONE', 'ONE'), view('TWO', 'TWO', { buyers: { text: 'TWO buyers', tags: ['two'], ticked: true } })], appraisal_comps: [], appraisal_media: [], suburb_groups: [], market_months: [], market_sales: [], appraisal_reports: [], appraisal_buyer_checks: [], appraisal_assets: [], appraisal_drafts: [], tim_reviews: [], ai_calls: [] });
// uploads, saves and drafts that take their time or lose the signal, in turn: ups, saves and drafts, each [{ d: ms, fail, lost }]
const slow = () => { const sl = ms => new Promise(r => setTimeout(r, ms)), next = k => { const q = JSON.parse(localStorage.getItem(k) || '[]'), x = q.shift(); localStorage.setItem(k, JSON.stringify(q)); return x || {}; }, lost = { data: null, error: { message: 'Failed to fetch' } }; let real;
  Object.defineProperty(window, 'supabase', { configurable: true, get: () => real, set: v => { const make = v.createClient; v.createClient = (...a) => { const c = make(...a), from = c.storage.from.bind(c.storage), rpc = c.rpc.bind(c), inv = c.functions.invoke.bind(c.functions); window.__kept = window.__kept || {};
    c.storage.from = b => { const o = from(b), up = o.upload, rm = o.remove; o.upload = async (...x) => { const n = next('ups'); if (n.d) await sl(n.d); if (n.fail) return lost; const r = await up.apply(o, x); if (!r.error) window.__kept[x[0]] = 1; return r; }; o.remove = async l => { l.forEach(k => delete window.__kept[k]); return rm.call(o, l); }; return o; };
    c.functions.invoke = async (n, x) => { if (!(x && x.body && x.body.mode === 'appraisal_draft')) return inv(n, x); const q = next('drafts'); if (q.d) await sl(q.d); return { data: { ok: true, result: { summary: 'DRAFTED buyers', tags: ['drafted'], private_note: '', problems: [] } }, error: null }; };
    const tbl = c.from.bind(c); c.from = t => { const q = tbl(t); if (t !== 'record_shelf') return q; const r = next('gate'); if (!r.d) return q; const th = q.then.bind(q); q.then = (y, z) => sl(r.d).then(() => th(y, z)); return q; };
    c.rpc = (n, ...x) => { if (n !== 'agent_appraisal_save') return rpc(n, ...x); const q = next('saves'); if (!q.d) return rpc(n, ...x); return (async () => { await sl(q.d); if (q.fail) return lost; const r = await rpc(n, ...x); return q.lost ? lost : r; })(); }; return c; }; real = v; } }); };
const ONLY = process.argv.slice(2).filter(x => /^[a-e]$/.test(x)), run = x => !ONLY.length || ONLY.includes(x);

(async () => {
  const b = await chromium.launch(); let ctx, p, asks = [], answer = true;
  const wait = ms => p.waitForTimeout(ms), db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  const until = async (f, ms) => { const end = Date.now() + (ms || 9000); while (Date.now() < end) { if (await f()) return true; await wait(60); } return false; };
  const go = async w => { ctx = await b.newContext({ viewport: { width: w || 390, height: 844 } }); ctx.setDefaultTimeout(10000);
    await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
    await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
    await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/portal**', r => r.fulfill({ status: 200, contentType: 'text/html', body: shell }));
    await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', headers: { 'Access-Control-Allow-Origin': '*' }, body: bundle }));
    await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
    p = await ctx.newPage(); p.on('pageerror', e => errs.push('page: ' + e.message)); p.on('dialog', d => { asks.push(d.message()); return answer ? d.accept() : d.dismiss(); });
    await p.goto(PB); await p.evaluate(s => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify(['agent-test@example.com'])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: 'agent-test@example.com' } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, SEED());
    await p.addInitScript(slow); await p.goto(PB + sect('ONE')); await p.waitForSelector('#absPage'); await wait(400); };
  const sect = a => 'appraisals/' + a + '/sections';
  const nav = to => p.evaluate(u => { history.pushState({}, '', u); window.dispatchEvent(new PopStateEvent('popstate', { state: {} })); }, PB + to);
  const slowly = q => p.evaluate(x => ['ups', 'saves', 'drafts', 'gate'].forEach(k => localStorage.setItem(k, JSON.stringify(x[k] || []))), q);
  const note = id => p.evaluate(i => { const n = document.getElementById('bn-' + i); return n && !n.hidden ? n.textContent : ''; }, id);
  const said = (r, id) => until(async () => r.test(await note(id || 'absHeaderFile')));
  const jpg = async name => ({ name, mimeType: 'image/jpeg', buffer: Buffer.from(await p.evaluate(() => { const c = document.createElement('canvas'); c.width = 1600; c.height = 900; const g = c.getContext('2d'); g.fillStyle = '#2a6'; g.fillRect(0, 0, 1600, 900); return c.toDataURL('image/jpeg').split(',')[1]; }), 'base64') });
  const head = async n => p.setInputFiles('#absHeaderFile', [await jpg(n)]);
  const av = async a => (await db()).appraisal_views.find(x => x.id === a), files = async () => (await db()).appraisal_assets.map(a => a.file_name + '@' + a.appraisal_id).join();
  const kept = () => p.evaluate(() => Object.keys(window.__kept).length);
  const used = async a => { const h = ((await av(a)).setup.headerOpt || {}).asset, x = (await db()).appraisal_assets.find(y => y.id === h); return h ? x ? x.file_name : 'MISSING FILE' : 'none'; };
  const on = a => p.$eval('#absPage .lede', (e, x) => e.textContent.includes(x), 'RB ' + a + ' ').catch(() => false);
  const leave = async (yes, how) => { answer = yes; asks = []; await how(); await wait(700); answer = true; return JSON.stringify(asks); };
  const words = async a => { const v = await av(a); return [v.private_notes, v.setup.home.ad.body, (v.setup.buyers || {}).text || ''].join('/'); };

  if (run('a')) {
    await go(); await slowly({ ups: [{ d: 2500 }] }); await head('a.jpg'); await said(/^Uploading/);
    let q = await leave(false, () => nav(sect('TWO'))); expect(/still going up/.test(q) && await on('ONE'), 'a: Back asks first: ' + q); expect(await said(/^Uploaded/) && await used('ONE') === 'a.jpg', 'a: he stayed, so it goes on: ' + await used('ONE'));
    await slowly({ ups: [{ d: 2500 }] }); await head('b.jpg'); await said(/^Uploading/);
    q = await leave(false, () => p.click('#absPage [data-plink="appraisals/ONE/setup"]')); expect(/still going up/.test(q) && await on('ONE'), 'a: a link asks too: ' + q);
    expect(await p.evaluate(() => { const e = new Event('beforeunload', { cancelable: true }); window.dispatchEvent(e); return e.defaultPrevented; }), 'a: and closing the tab');
    q = await leave(true, () => nav(sect('TWO'))); await until(() => on('TWO')); await p.fill('#absPrivate', 'TWO typed'); await wait(3200);
    out.two = [await words('ONE'), await used('ONE'), await words('TWO'), await used('TWO'), await files(), await kept(), await p.$eval('#absPrivate', e => e.value)].join('|');
    expect(out.two === 'ONE notes/ONE ad/|a.jpg|TWO notes/TWO ad/TWO buyers|none|a.jpg@ONE|1|TWO typed', 'a: he left: it stopped, nothing of it is kept, and nothing of the other appraisal is on the first: ' + out.two);
    expect(!(await note('absHeaderFile')), 'a: and nothing is said about it on the second');
    // a save on its way when he leaves is finished first
    await nav(sect('ONE')); await until(() => on('ONE')); await slowly({ saves: [{ d: 1500 }] }); await p.fill('#absPrivate', 'saved on the way out'); await p.click('#absSave'); asks = []; await nav(sect('TWO')); await until(() => on('TWO'));
    expect(!asks.length && await words('ONE') === 'saved on the way out/ONE ad/' && await words('TWO') === 'TWO notes/TWO ad/TWO buyers' && await used('ONE') === 'a.jpg', 'a: a save on its way is finished before he goes: ' + JSON.stringify(asks) + await words('ONE')); await ctx.close();
  }
  if (run('b')) {
    await go(1280); await slowly({ ups: [{ d: 1200 }, { d: 300, fail: 1 }] }); await head('c.jpg'); await said(/^Uploading/); await p.setInputFiles('#absIntroFile', [{ name: 'v.mp4', mimeType: 'video/mp4', buffer: Buffer.from('xx') }]); await wait(150);
    expect(/^Waiting for the other file/.test(await note('absIntroFile')), 'b: a second file waits its turn: ' + await note('absIntroFile')); await until(async () => /^Not uploaded/.test(await note('absIntroFile')), 20000);
    out.both = [await note('absHeaderFile'), await note('absIntroFile')].join('|'); expect(/^Uploaded.*\|Not uploaded/.test(out.both), 'b: both say how they ended: ' + out.both);
    await slowly({ ups: [{ d: 900, fail: 1 }] }); await head('d.jpg'); await said(/^Uploading/); await p.click('#absHeardAdd'); expect(await said(/^Uploading/), 'b: a redraw keeps "Uploading"'); expect(await said(/^Not uploaded/) && await used('ONE') === 'c.jpg', 'b: a failed upload says so after a redraw: ' + await note('absHeaderFile'));
    // typing while it saves
    await slowly({ saves: [{ d: 1200 }] }); await head('e.jpg'); await said(/^Saving/, 'absSave'); await p.click('#absPrivate'); await p.fill('#absPrivate', 'typed while it saved'); await p.evaluate(() => document.querySelector('#absPrivate').setSelectionRange(5, 5)); await said(/^Uploaded/); await wait(200);
    out.typed = await p.evaluate(() => [document.querySelector('#absPrivate').value, document.activeElement.id + document.activeElement.selectionStart, /Using e\.jpg/.test(document.querySelector('#absHeader').textContent)].join('|')) + '|' + await note('absSave');
    expect(out.typed === 'typed while it saved|absPrivate5|true|What you changed while it saved isn\'t saved yet: save again.', 'b: what he typed is still there, and it says it isn\'t saved: ' + out.typed); expect((await av('ONE')).private_notes === 'ONE notes', 'b: and it isn\'t');
    const q = await leave(false, () => nav(sect('TWO'))); expect(/not saved yet/.test(q), 'b: so leaving asks: ' + q);
    await p.click('#absSave'); expect(await said(/^Saved/, 'absSave') && (await av('ONE')).private_notes === 'typed while it saved' && await used('ONE') === 'e.jpg', 'b: saved again, all of it');
    // the same file can be chosen again, and a photo can be taken off
    await p.click('#absHeaderRm'); expect(await said(/^Removed/) && await used('ONE') === 'none' && await files() === '' && !(await p.$('#absHeaderRm')), 'b: taken off: ' + await used('ONE') + await files()); await head('e.jpg'); expect(await said(/^Uploaded/) && await used('ONE') === 'e.jpg' && await kept() === 1, 'b: and put on again'); await ctx.close();
  }
  if (run('c')) {
    await go(); await head('f.jpg'); await said(/^Uploaded/); await slowly({ saves: [{ d: 1000, fail: 1 }] }); await head('g.jpg'); await until(async () => /g\.jpg/.test(await files())); await p.click('#absHeardAdd'); await p.fill('#absL0', 'a line'); await p.click('#absSave');   // his own save waits behind the one that fails
    await until(async () => ((await av('ONE')).setup.heard || { lines: [] }).lines.length === 1); await wait(500); out.kept = [await used('ONE'), await files(), await kept(), await p.$eval('#absHeader', e => /Using f\.jpg/.test(e.textContent))].join('|');
    expect(out.kept === 'f.jpg|f.jpg@ONE|1|true', 'c: not saved: the one in use stays, through his own save straight after: ' + out.kept);
    await slowly({ saves: [{ d: 300, fail: 1 }] }); await p.click('#absHeaderRm'); expect(await said(/^Not removed/) && await used('ONE') === 'f.jpg', 'c: not removed: still in use'); await p.click('#absSave'); await wait(700); expect(await used('ONE') === 'f.jpg', 'c: and after a save');
    await slowly({ saves: [{ d: 200, lost: 1 }] }); await head('h.jpg'); expect(await said(/^Uploaded/) && await used('ONE') === 'h.jpg' && await files() === 'h.jpg@ONE' && await kept() === 1, 'c: saved, though its answer was lost: it stays on: ' + await used('ONE') + ' ' + await files()); await ctx.close();
  }
  if (run('d')) {
    await go(); await slowly({ drafts: [{ d: 1500 }] }); await p.click('#absbuyersDraft'); await wait(200); await nav(sect('TWO')); await until(() => on('TWO')); await wait(2000); out.draft = await p.$eval('#absBuyText', e => e.value); expect(await on('TWO') && out.draft === 'TWO buyers', 'd: a draft for the first doesn\'t land on the second: ' + out.draft);
    await nav(sect('ONE')); await until(() => on('ONE')); await slowly({ drafts: [{ d: 900 }] }); await p.click('#absbuyersDraft'); await p.fill('#absPrivate', 'typed while it drafted'); await said(/^Drafted/, 'absbuyersDraft'); out.drafted = await p.evaluate(() => document.querySelector('#absBuyText').value + '|' + document.querySelector('#absPrivate').value);
    expect(out.drafted === 'DRAFTED buyers|typed while it drafted', 'd: he stayed: the draft arrives, and his typing stays: ' + out.drafted); expect(!(await p.evaluate(() => document.documentElement.scrollWidth > innerWidth)), 'd: no sideways scroll at 390 px'); await ctx.close();
  }
  if (run('e')) {
    await go(); await slowly({ gate: [{ d: 1500 }] }); await nav(sect('TWO')); await wait(500); out.left = await p.evaluate(() => { const e = document.querySelector('#absPage'), t = document.querySelector('#absPrivate'); t.focus(); return [e.inert, getComputedStyle(e).pointerEvents, document.activeElement === t].join(); });
    expect(await on('ONE') && out.left === 'true,none,false', 'e: he has left: the old screen is out of reach: ' + out.left); expect(await until(() => on('TWO')) && !(await p.$eval('#absPage', e => e.inert)), 'e: and the next one isn\'t');
    await nav(sect('ONE')); await until(() => on('ONE')); await nav('appraisals'); await until(async () => !(await p.$('#absPage'))); await slowly({ gate: [{ d: 900 }, { d: 1800 }] }); await nav(sect('ONE')); await wait(100); await nav(sect('TWO')); await wait(1300); out.late = await on('ONE'); expect(!out.late, 'e: the first, late, doesn\'t draw under the second\'s address'); expect(await until(() => on('TWO')) && await p.$eval('#absPrivate', e => e.value) === 'TWO notes', 'e: the second does'); await ctx.close();
  }
  await b.close(); out.errs = errs; console.log(JSON.stringify(out, null, 1));
})().catch(e => { errs.push('crash: ' + e.stack); out.errs = errs; console.log(JSON.stringify(out, null, 1)); process.exit(1); });
