// The Sales library update looks back three months (129): the scripts in SALES-UPDATE-RUN.md that read REINZ one month at a time, compare all the months together and
// open the new sales month by month, run as they stand there on a pretend REINZ page (a real browser page with its table, pages, date picker, cards and panel), with
// invented sales only. What it can't show is REINZ's own page: the run's first go is watched.
const fs = require('fs'), path = require('path'), { chromium } = require('playwright');
const md = fs.readFileSync(path.join(__dirname, '..', 'SALES-UPDATE-RUN.md'), 'utf8'), errs = [], out = {}; const expect = (c, m) => { if (!c) errs.push(m); };
const step = name => { const m = new RegExp('^' + name + '[^\\n]*\\n(?:[^`\\n][^\\n]*\\n)*```js\\n([\\s\\S]*?)```', 'm').exec(md); if (!m) throw new Error('no step ' + name); return m[1].trim(); };
// as the browser tool runs one: the last line's value is the answer
const wrap = c => { const at = Math.max(c.lastIndexOf('\nJSON.stringify('), c.lastIndexOf('; JSON.stringify(') + 1, c.startsWith('JSON.stringify(') ? 0 : -1); return at >= 0 && /JSON\.stringify\(/.test(c.slice(at, at + 20)) ? c.slice(0, at) + '\nreturn ' + c.slice(at).trim() : c; };
// four months of invented sales: 130 in October (two pages), 105 in November, 40 in December, none yet in January
const M = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const made = (ym, n) => Array.from({ length: n }, (_, i) => ({ ym, addr: `${i + 1} Rb${M[+ym.slice(5) - 1]} Street, Rbtown`, sub: 'Rbvale', day: 1 + (i % 28), price: 400000 + i * 1000 + +ym.slice(5) }));
const ALL = [...made('2026-10', 130), ...made('2026-11', 105), ...made('2026-12', 40)];
// the pretend page. window.TRIP makes it misbehave: 'label' (the picker stays where it was), 'short' (a row goes missing), 'stuck' (page 2 doesn't open: page 1 stays), 'kept' (a new search
// stays on the page number the last one was left on)
const PAGE = `<!doctype html><body><button id="date">Dec '25 - Dec '26</button><div id="pick"></div><button class="btn-primary" id="go">Search</button><button id="tab">Table</button><span id="n"></span>
<select id="per"><option>20</option><option>100</option></select><div id="list"></div><ul class="pagination" id="pg"></ul><div id="panel"></div><script>
const M=${JSON.stringify(M)}, S=window.S={from:[2025,11],to:[2026,11],page:1,per:20,cards:false,hits:[]}, $=i=>document.getElementById(i);
$('pick').innerHTML=[0,1].map(b=>'<div style="display:inline-block;width:300px"><select data-b="'+b+'"><option>2025</option><option>2026</option><option>2027</option></select>'+M.map((m,i)=>'<button data-b="'+b+'" data-m="'+i+'">'+m+'</button>').join('')+'</div>').join('');
const lab=()=>{ if(window.TRIP==='label') return; const f=x=>M[x[1]]+" '"+String(x[0]).slice(2); $('date').innerText=f(S.from)+' - '+f(S.to); };
document.querySelectorAll('#pick select').forEach(s=>s.addEventListener('change',()=>{ (s.dataset.b==='0'?S.from:S.to)[0]=+s.value; lab(); }));
document.querySelectorAll('#pick button').forEach(b=>b.addEventListener('click',()=>{ (b.dataset.b==='0'?S.from:S.to)[1]=+b.dataset.m; lab(); }));
const ym=x=>x[0]+'-'+String(x[1]+1).padStart(2,'0'), sd=r=>r.day+' '+M[+r.ym.slice(5)-1]+' '+r.ym.slice(0,4), pr=r=>'$'+r.price.toLocaleString('en-NZ');
function draw(){ const t=S.hits.length, a=S.hits.slice((S.page-1)*S.per,S.page*S.per); $('n').innerText=t+' out of '+t+' records'; let rows=a; if(window.TRIP==='short'&&S.page===2) rows=a.slice(1);
  $('list').innerHTML=S.cards?rows.map((r,i)=>'<div class="c"><div>'+r.addr+'</div><div>Suburb: '+r.sub+'</div><div>Sale Date: '+sd(r)+'</div><div>Sale Price: '+pr(r)+'</div><button data-i="'+i+'">View</button></div>').join('')
    :'<table><thead><tr><th>Address</th><th>Suburb</th><th>Sale Price</th><th>Sale Date</th><th>Sale Category</th><th></th></tr></thead><tbody>'+rows.map((r,i)=>'<tr><td>'+r.addr+'</td><td>'+r.sub+'</td><td>'+pr(r)+'</td><td>'+sd(r)+'</td><td>House</td><td><button data-i="'+i+'">View</button></td></tr>').join('')+'</tbody></table>';
  $('list').querySelectorAll('button').forEach(b=>b.addEventListener('click',()=>{ const r=rows[+b.dataset.i]; if(!S.cards){ S.cards=true; draw(); return; } window.OPENED=(window.OPENED||[]).concat(r.addr.split(',')[0]);
    $('panel').innerHTML='<div class="primary-address">'+r.addr.split(',')[0]+'</div><div class="pair-title">Bathrooms</div><div>2</div>'; }));
  $('pg').innerHTML=Array.from({length:Math.ceil(t/S.per)},(_,i)=>'<li class="'+(i+1===S.page?'active':'')+'"><a href="#">'+(i+1)+'</a>'+(window.TRIP==='words'&&i+1===S.page?'<span> (current)</span>':'')+'</li>').join('');
  $('pg').querySelectorAll('a').forEach(x=>x.addEventListener('click',e=>{ e.preventDefault(); if(window.TRIP==='stuck'&&x.innerText==='2') return; S.page=+x.innerText; draw(); })); }
$('go').addEventListener('click',()=>{ S.hits=window.ALL.filter(r=>r.ym>=ym(S.from)&&r.ym<=ym(S.to)).slice(0,500); if(window.TRIP!=='kept'||S.page>Math.ceil(S.hits.length/S.per)) S.page=1; S.cards=false; draw(); });
$('tab').addEventListener('click',()=>{ S.cards=false; $('panel').innerHTML=''; draw(); });
$('per').addEventListener('change',()=>{ if(+$('per').value!==S.per){ S.per=+$('per').value; S.page=1; } draw(); });
</script></body>`;
(async () => {
  const b = await chromium.launch(), p = await (await b.newContext({ viewport: { width: 1280, height: 900 } })).newPage(); p.on('pageerror', e => errs.push('pageerror: ' + e.message));
  try {
    await p.setContent(PAGE); await p.evaluate(a => { window.ALL = a; }, ALL);
    const run = async c => { const r = await p.evaluate(code => (new Function('return (async () => {' + code + '\n})()'))(), wrap(c)); return typeof r === 'string' && /^[[{]/.test(r) ? JSON.parse(r) : r; };
    const go = (name, edit) => run(edit ? edit(step(name)) : step(name)), quick = () => p.evaluate(() => { window.__sleep = () => new Promise(r => setTimeout(r, 5)); });
    const month = async ym => { await run(`await __setYears(${ym.slice(0, 4)}, ${ym.slice(0, 4)}); __monthBtns('${M[+ym.slice(5) - 1]}')[1].click(); __monthBtns('${M[+ym.slice(5) - 1]}')[0].click();`); return go('SEARCH AND READ', c => c.replace("MONTH = '2026-11'", `MONTH = '${ym}'`)); };
    await go('REINZ HELPERS'); await quick();
    expect(await p.evaluate(() => __iso('3 Oct 2026') === '2026-10-03' && __iso('') === null && __monthLabel('2027-01') === "Jan '27 - Jan '27"), 'the helpers');
    // ═══ one month at a time, oldest first; a wrong label or a short page keeps nothing ═══
    out.oct = await month('2026-10'); expect(out.oct.ok && out.oct.rows === 130 && out.oct.total === 130 && out.oct.label === "Oct '26 - Oct '26", 'October, two pages: ' + JSON.stringify(out.oct));
    await p.evaluate(() => { window.TRIP = 'label'; }); out.wrong = await month('2026-11'); expect(!out.wrong.ok && out.wrong.total === 130 && out.wrong.read.join() === '2026-10', 'a label that didn\'t move: nothing kept: ' + JSON.stringify(out.wrong));
    await p.evaluate(() => { window.TRIP = 'short'; }); out.short = await month('2026-11'); expect(!out.short.ok && out.short.rows === 104 && out.short.total === 130, 'a row missing: nothing kept: ' + JSON.stringify(out.short));
    // page 2 never opens, and 100 rows are left on it, so page 1 read twice would add up: still not a whole month
    await p.evaluate(all => { window.TRIP = 'stuck'; window.KEEP = window.ALL; window.ALL = all; }, made('2026-11', 200)); out.stuck = await month('2026-11'); expect(!out.stuck.ok && out.stuck.rows === 200 && out.stuck.total === 130, 'a page that never opened: nothing kept: ' + JSON.stringify(out.stuck));
    // a search that opens on page 2 is read from page 1 all the same
    await p.evaluate(() => { window.TRIP = 'kept'; window.S.page = 2; }); out.kept = await month('2026-11'); expect(out.kept.ok && out.kept.rows === 200 && (await p.evaluate(() => new Set(__byMonth['2026-11'].map(r => r.Address)).size)) === 200, 'read from its first page: ' + JSON.stringify(out.kept)); expect(out.kept.log[0] === 'ok' && out.kept.log[1] === '1:100', 'it did open on page 2, and went back to page 1: ' + out.kept.log);
    // a page number with words after it is still that page
    await p.evaluate(() => { window.TRIP = 'words'; }); out.words = await month('2026-11'); expect(out.words.ok && out.words.log.join() === '1:100,ok,2:100', 'the page number, whatever is written beside it: ' + JSON.stringify(out.words)); await p.evaluate(() => { window.TRIP = 'kept'; });
    out.wait = await p.evaluate(async code => { const had = !!window.__read, run = (new Function('return (async () => {' + code + '\n})()'))(), mid = window.__read; await run; return [had, mid, !!window.__read]; }, wrap(step('SEARCH AND READ'))); expect(JSON.stringify(out.wait) === '[true,null,true]', 'while a month is being read, the last answer is gone: ' + JSON.stringify(out.wait));
    await p.evaluate(() => { window.TRIP = ''; window.ALL = KEEP; }); out.nov = await month('2026-11'); await month('2026-11'); out.dec = await month('2026-12'); out.jan = await month('2027-01');
    expect(out.nov.ok && out.dec.ok && out.jan.ok && out.jan.rows === 0 && out.jan.total === 275 && out.jan.read.join() === '2026-10,2026-11,2026-12,2027-01', 'all four, a month read twice counted once, a month with none yet: ' + JSON.stringify([out.nov, out.dec, out.jan]));
    // ═══ all the months compared together: three late sales in October and November and one in December are new; one held sale isn't on REINZ ═══
    const isNew = a => ['5 RbOct Street', '120 RbOct Street', '101 RbNov Street', '7 RbDec Street'].includes(a);
    await p.evaluate(([all, neu]) => { window.__lib = all.filter(r => !neu.includes(r.addr.split(',')[0])).map((r, i) => ({ id: 'S' + i, d: r.ym + '-' + String(r.day).padStart(2, '0'), p: r.price, a: r.addr.split(',')[0], s: r.sub })).concat([{ id: 'X', d: '2026-11-09', p: 1, a: '900 Rbgone Street', s: 'Rbvale' }]); },
      [ALL, ALL.map(r => r.addr.split(',')[0]).filter(isNew)]);
    out.cmp = await go('COMPARE'); expect(out.cmp.todo === 4 && out.cmp.byAddr === 271 && !out.cmp.notRead.length && out.cmp.libUnused.join() === '2026-11-09 900 Rbgone Street' && JSON.stringify(out.cmp.months.map(m => [m.month, m.reinz_total])) === '[["2026-10",130],["2026-11",105],["2026-12",40],["2027-01",0]]', 'compared: ' + JSON.stringify(out.cmp));
    out.gap = await p.evaluate(async code => { const k = window.__byMonth, rows = window.__rows; window.__rows = [...k['2026-10'], ...k['2026-11']]; window.__byMonth = { '2026-10': k['2026-10'], '2026-11': k['2026-11'] }; const r = JSON.parse(await (new Function('return (async () => {' + code + '\n})()'))()); window.__byMonth = k; window.__rows = rows; return r.notRead; }, wrap(step('COMPARE'))); expect(out.gap.join() === '2026-12', 'a month held here but never read is said: ' + out.gap); expect(await p.evaluate(() => __libUnused.length > 6), 'and every held sale without a row is kept, not only six');
    out.empty = await p.evaluate(async code => { __lib.push({ id: 'Y', d: '2027-01-02', p: 5, a: '3 Rbown Street', s: 'Rbvale' }); const r = JSON.parse(await (new Function('return (async () => {' + code + '\n})()'))()); __lib.pop(); return [r.notRead, r.readEmpty, r.libUnused]; }, wrap(step('COMPARE')));
    expect(JSON.stringify(out.empty) === '[[],["2027-01"],["2026-11-09 900 Rbgone Street","2027-01-02 3 Rbown Street"]]', 'a month read with no sales, with one held here, is not called unread: ' + JSON.stringify(out.empty));
    await go('COMPARE'); await p.evaluate(() => { __todo.push({ ...__rows.find(r => r.Address.startsWith('2 RbOct')) }); });   // a held sale left in the new ones, as a copy: MATCH takes it out by what it is
    // ═══ held sales go to the importer 100 at a time, their answers put back together ═══
    await p.evaluate(() => { window.BATCHES = []; window.__iwait = {}; window.__dw = {}; window.FAIL = 0;
      window.__mw = { postMessage: m => { const say = o => setTimeout(() => { const w = __iwait[m.id]; delete __iwait[m.id]; w(o); }, 1); if (m.kind !== 'import') return; const s = m.batch.sales; BATCHES.push([s.length, m.batch.dry_run]);
        if (FAIL && BATCHES.length === FAIL) return say({ error: 'RB busy' });
        const hot = s.map((x, i) => ({ x, n: i + 1 })).filter(o => o.x.address === '2 RbOct Street' || o.x.address === '40 RbDec Street');
        say({ data: { dry_run: m.batch.dry_run, added: m.batch.dry_run === undefined ? s.length : 0, updated: hot.length, unchanged: s.length - hot.length, skipped: [], notes: hot.map(o => ({ n: o.n, notes: ['RB note'] })), outcomes: hot.map(o => ({ n: o.n, fields: [{ field: 'price' }] })) } }); } }; });
    out.match = await go('MATCH'); expect(out.match.byAddress === 271 && out.match.todo === 4 && !out.match.unsure.length, 'matched: ' + JSON.stringify(out.match));
    out.held = await go('HELD DRY RUN'); out.batches = await p.evaluate(() => BATCHES);
    expect(JSON.stringify(out.batches) === '[[100,true],[100,true],[71,true]]' && out.held.sent === 271 && out.held.of === 271 && !out.held.error && out.held.updated === 2 && out.held.unchanged === 269 && out.held.first.map(x => x.a).join() === '2 RbOct Street,40 RbDec Street' && out.held.notes.join() === '2 RbOct Street: RB note,40 RbDec Street: RB note', 'in batches, each answer to its own sale: ' + JSON.stringify([out.batches, out.held]));
    await p.evaluate(() => { BATCHES = []; FAIL = 2; }); out.stop = await go('HELD DRY RUN'); expect(out.stop.error === 'RB busy' && out.stop.sent === 100 && (await p.evaluate(() => BATCHES.length)) === 2, 'one that fails stops there and says how far it got: ' + JSON.stringify(out.stop));
    out.twice = await p.evaluate(async code => { FAIL = 0; BATCHES = []; const f = () => (new Function('return (async () => {' + code + '\n})()'))(); const a = f(), b = await f().catch(e => e.message), mid = window.__heldOut; await a; return [b, mid, __heldOut.sent, BATCHES.length]; }, wrap(step('HELD DRY RUN')));
    expect(/still sending/.test(out.twice[0]) && out.twice[1] === null && out.twice[2] === 271 && out.twice[3] === 3, 'run again while it is still sending: refused, nothing sent twice: ' + JSON.stringify(out.twice));
    // ═══ the new sales opened month by month, newest first, then filed together ═══
    out.months = await go('NEW MONTHS'); expect(out.months.join() === '2026-12,2026-11,2026-10', 'only the months with a new sale: ' + out.months);
    const tab = async () => { await p.click('#tab'); return go('BACK TO THE TABLE'); }, view = () => p.evaluate(() => { [...document.querySelectorAll('button')].find(x => x.innerText === 'View').click(); }), done = () => p.waitForFunction(() => window.__state.finished, null, { timeout: 60000 });
    for (const [i, m] of out.months.entries()) { const t = await tab(); expect(t.table && t.noPanel, 'back to the table: ' + JSON.stringify(t)); const r = await month(m); expect(r.ok && r.total === 275, 'back to ' + m + ': ' + JSON.stringify(r)); await view(); await go(i ? 'NEXT MONTH' : 'NEW SALES'); await done(); if (!i) out.leftAfterOne = await p.evaluate(() => __left()); }
    out.left = await p.evaluate(() => __left()); out.opened = await p.evaluate(() => OPENED); out.state = await p.evaluate(() => __state);
    expect(out.leftAfterOne.length === 3 && !out.left.length && out.opened.sort().join() === '101 RbNov Street,120 RbOct Street,5 RbOct Street,7 RbDec Street' && out.state.done === 4 && !out.state.err.length, 'each opened once, none left: ' + JSON.stringify([out.leftAfterOne, out.left, out.opened, out.state]));
    await p.evaluate(() => { BATCHES = []; FAIL = 0; }); out.file = await go('FILE'); expect(out.file.sent === 4 && out.file.added === 4 && !out.file.error && (await p.evaluate(() => __entries.every(e => e.bathrooms === 2))), 'filed together: ' + JSON.stringify(out.file));
    // ═══ the library's own list: four pages at a time, and never sent short ═══
    out.lib = await p.evaluate(async code => { const res = []; for (const trip of ['', 'error', 'short', 'slow']) { window.__slow = trip === 'slow'; const seen = []; let live = 0, most = 0; window.__linked = false; window.opener = { postMessage: m => seen.push(m) };
        const all = Array.from({ length: 460 }, (_, i) => ({ id: 'L' + i, sold_on: '2026-11-01', price: i, address: i + ' Rb', suburb: 'Rb' }));
        window.__c = { rpc: async (n, a) => { most = Math.max(most, ++live); await new Promise(r => setTimeout(r, 3)); live--; const pg = a.p_filter.page; if (trip === 'error' && pg === 5) return { error: { message: 'RB slow' } }; return { data: { total: 460, size: 50, rows: trip === 'short' && pg === 9 ? [] : all.slice(pg * 50, pg * 50 + 50) } }; } };
        const r = JSON.parse(await (new Function('return (async () => {' + code + '\n})()'))()); res.push([r.err, r.keys, seen.length, seen[0] ? seen[0].rows.map(x => x.p).join() === all.map(x => x.price).join() : null, most]); } return res; }, wrap(step('PORTAL LINK')));
    expect(JSON.stringify(out.lib[0]) === '[null,460,1,true,4]' && out.lib[1][0] === 'RB slow' && out.lib[1][2] === 0 && out.lib[2][0] === 'only 450 of 460 read' && out.lib[2][2] === 0 && JSON.stringify(out.lib[3]) === '[null,460,1,true,1]', 'the library\'s list, whole and in order or not sent: ' + JSON.stringify(out.lib));
  } catch (e) { errs.push('crashed: ' + e.stack); }
  await b.close(); console.log(JSON.stringify(Object.assign(out, { errs }), null, 1).slice(0, 9000)); process.exit(errs.length ? 1 : 0);
})();
