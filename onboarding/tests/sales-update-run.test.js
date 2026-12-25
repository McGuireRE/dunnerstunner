// The scripts written in SALES-UPDATE-RUN.md, run as they stand there on a pretend REINZ page: reading how a home was advertised can fail in
// any way (REINZ moves it, the line was never confirmed) and the sale, or the rest of the fill, still goes through with no advert.
const fs = require('fs'), path = require('path');
const md = fs.readFileSync(path.join(__dirname, '..', 'SALES-UPDATE-RUN.md'), 'utf8'), errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
const block = name => { const i = md.indexOf('\n' + name); const a = md.indexOf('```js\n', i) + 6; if (i < 0 || a < 6) throw new Error('no ' + name); return md.slice(a, md.indexOf('\n```', a)); };
const AF = Object.getPrototypeOf(async () => {}).constructor;
const rows = [1, 2, 3].map(n => ({ Address: `${n} Sample Street, Sampleton`, Suburb: 'Sampleton', 'Sale Date': `0${n} Nov 2026`, 'Sale Price': `$${n}00,000` }));
// the page: a list of cards, and the panel the last "View" pressed opened
function page(advert) {
  const w = { panel: '', __rows: rows, __lib: rows.map((r, i) => ({ d: `2026-11-0${i + 1}`, p: (i + 1) * 100000, a: `${i + 1} Sample Street`, s: 'Sampleton' })), __ph: {} };
  Object.assign(w, { window: w, __sleep: async () => {}, __iso: d => '2026-11-' + d.slice(0, 2), __count: () => [rows.length], __goPageC: async () => 'ok', __busy: () => false, __bgs: () => [], __pair: () => '1',
    __panelAddr: () => w.panel, __views: () => rows.map(r => ({ r, click() { w.panel = r.Address.split(',')[0]; } })), __cardInfo: b => ({ addr: b.r.Address, sold: b.r['Sale Date'], price: b.r['Sale Price'] }) });
  if (advert) w.__advert = () => advert(w.panel); return w; }
const run = (w, code) => new AF('w', 'with (w) {\n' + code + '\n}')(w);   // its window's own names are plain names there, as in a browser
(async () => {
  try {
    const ns = block('NEW SALES'), a = ns.indexOf('window.__one = '), one = ns.slice(a, ns.indexOf('return r; };', a) + 12); expect(a > 0 && /__advert\(\)/.test(one), 'the script for one new sale');
    const sp = "const sp = s => (s || '').replace(/\\s+/g, ' ').trim(), newest = 43180000;\n", oneOf = async adv => { const w = page(adv); await run(w, sp + one); return { r: await w.__one(w.__views()[0], rows[0]).catch(e => 'STOPPED: ' + e), w }; };
    const boom = () => { throw new TypeError('no such heading'); };
    let x = await oneOf(boom); out.one = x.r; expect(x.r.panelOk === true && x.r.ad === '' && x.r.baths === '1' && Object.keys(x.w.__ph).length === 1, 'an advert that can\'t be read never costs the sale: ' + JSON.stringify(x.r));
    x = await oneOf(() => ({ toString: boom })); expect(x.r.ad === '' && x.r.panelOk, 'nor one that can\'t be turned into words: ' + JSON.stringify(x.r));
    x = await oneOf(null); expect(x.r.ad === '' && x.r.panelOk, 'no reader at all'); x = await oneOf(() => ' Sunny. '); expect(x.r.ad === 'Sunny.', 'and one that works is kept: ' + x.r.ad);
    const fill = async adv => { const w = page(adv); await run(w, block('FILL START (')); for (let i = 0; i < 200 && !w.__fill.finished; i++) await new Promise(r => setTimeout(r, 5)); return w.__fill; };
    process.on('unhandledRejection', e => errs.push('the fill stopped: ' + e));
    let f = await fill(p => { if (/^2 /.test(p)) boom(); return 'Advert for ' + p; }); out.fill = f;
    expect(f.finished && f.done === 2 && f.none === 1 && f.ads.map(q => q.address).join() === '1 Sample Street,3 Sample Street' && !f.err.length, 'one that fails, and the fill carries on: ' + JSON.stringify(f));
    f = await fill(null); expect(f.finished && f.none === 3 && !f.ads.length, 'no reader: nothing read, and it finishes: ' + JSON.stringify(f));
  } catch (e) { errs.push('crashed: ' + e.stack); }
  await new Promise(r => setTimeout(r, 50)); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1)); process.exit(errs.length ? 1 : 0);
})();
