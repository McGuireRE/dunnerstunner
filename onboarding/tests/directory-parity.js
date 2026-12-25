// Holds the mock's directory (lawyers and agents) to the real functions: the same invented batches, corrections and searches go through the
// migration on a LOCAL PostgreSQL stand-in (never the live project) and through the mock in a browser, and every answer must be the same,
// ids, times and ties aside. Rows are drawn from a small set of names, firms, licence numbers and offices, so shared names, moves, blanks, half
// read registers and people coming back all happen. Run: node onboarding/tests/directory-parity.js [seed] [steps]   (SR_PSQL, SR_CREATEDB,
// SR_DROPDB as in sales-report-race.js). Named .js, not .test.js, so run-all.js doesn't run it (it needs PostgreSQL).
const { execFileSync } = require('child_process'), fs = require('fs'), path = require('path'), { chromium } = require('playwright');
const DB = 'dirpar_' + process.pid, cmd = (v, d) => (process.env[v] || d).split(' '), DIR = path.join(__dirname, '..', 'migrations');
const [P0, ...PA] = cmd('SR_PSQL', 'sudo -u postgres psql'), [C0, ...CA] = cmd('SR_CREATEDB', 'sudo -u postgres createdb'), [D0, ...DA] = cmd('SR_DROPDB', 'sudo -u postgres dropdb');
let z = +(process.argv[2] || 7); const STEPS = +(process.argv[3] || 150), rnd = n => { z = (z + 0x6D2B79F5) | 0; let t = Math.imul(z ^ (z >>> 15), 1 | z); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) % n; }, pick = a => a[rnd(a.length)], maybe = (o, k, a) => { const v = pick(a); if (v !== undefined) o[k] = v; };
const NAMES = ['Ann Rbone', 'ann  rbone', 'Ben Rbtwo', 'Cy Rbthree', 'Cy Lee Rbthree', 'Māia O\'Rbfour', 'Maia ORbfour', 'Di Rbfive', 'Ed Rbsix'], FIRMS = [undefined, 'Rb & Co', 'RB and Co', 'Rbvale Law', 'Rbhill Legal', ''];
const law = () => { const o = { name: pick(NAMES) }; maybe(o, 'firm', FIRMS); maybe(o, 'phone', [undefined, undefined, '03 999 9001', '039999002', '']); maybe(o, 'email', [undefined, undefined, 'a@example.com', 'B@example.com', 'nope']); maybe(o, 'areas', [undefined, ['Property'], ['Wills', 'Family law'], ['Relationship property'], []]);
  maybe(o, 'property_section', [undefined, undefined, true, false, 'yes']); maybe(o, 'firm_phone', [undefined, undefined, '03 999 9100', '']); maybe(o, 'clear', [undefined, undefined, undefined, ['phone', 'email'], ['firm'], ['name', 'areas'], ['firm_phone']]); return o; };
const agent = () => { const o = { name: pick(NAMES) }; maybe(o, 'agency', ['Rb Realty', 'Rb Realty', 'RB REALTY', 'Rbother', undefined]); maybe(o, 'office', ['Rbhill', 'Rbvale', undefined, '']); maybe(o, 'company', [undefined, 'Rbgroup Limited', 'McGuire Real Estate Ltd']); maybe(o, 'licence_number', [undefined, '999001', '999 002', 999003, '999004']); maybe(o, 'clear', [undefined, undefined, undefined, ['licence_number'], ['company'], ['office']]); return o; };
// two or three of one name with their own emails, who move, swap firms, gain a middle name or change email; and people at offices whose
// agency, or agency and office together, Tim corrects to another one there is, with and without an office given
const twin = () => { const o = { name: pick(['Sam Rbsame', 'Sam Rbsame', 'Sam Rbsame', 'Sam Lee Rbsame', 'SAM RBSAME']) }; maybe(o, 'firm', ['Rba', 'Rbb', 'Rbc', undefined]); maybe(o, 'email', ['one@example.com', 'two@example.com', 'TWO@example.com', 'three@example.com', undefined]); maybe(o, 'phone', [undefined, undefined, '03 999 9001', '03 999 9002']); maybe(o, 'address', [undefined, undefined, '1 Rbtest Street']); return o; };
const mover = () => { const o = { name: pick(['Jo Rbone', 'K Rbtwo', 'Lou Rbthree']), agency: pick(['Rb', 'Rc', 'RC']) }; maybe(o, 'office', ['Hill', 'Hill', 'Vale', undefined, undefined]); maybe(o, 'company', [undefined, 'Rbone Limited', 'Rbone Ltd', 'Rbtwo Limited']); maybe(o, 'licence_number', [undefined, undefined, '999001', '999002']); maybe(o, 'clear', [undefined, undefined, undefined, undefined, undefined, undefined, undefined, ['office'], ['company']]); return o; };
// a row's fields in the order the database keeps them (shorter names first), so notes come in one order
const stored = o => Object.fromEntries(Object.keys(o).sort((x, y) => x.length - y.length || (x < y ? -1 : 1)).map(k => [k, o[k]]));
const VAL = { firm: { name: ['Rbvale Law', 'Rbnew Name', ''], phone: ['03 999 9100', '', 'x'] }, lawyer: { name: ['Ann Rbone', 'Rbcor Name', ' ', 'Sam Rbsame'], phone: ['03-999-9001', '021 999 9', null], email: ['A@example.com', 'bad', '', 'two@example.com', 'three@example.com'], areas: [['Property'], [], 'x'], accredited: [true, false, 'yes'] },
  agency: { agency: ['Rbother', 'Rbcor Realty', 'Rc', 'Rb'], office: ['Rbvale', '', 'Hill', ''], company: ['McGuire Real Estate Limited', ''] }, licensee: { name: ['Di Rbfive', 'Rbcor Agent'], licence_number: ['999001', '', '999 009'] } };
// an answer with what can differ taken off: ids and times; rows in one name order, told apart by everything else about them
const tidy = x => Array.isArray(x) ? x.map(tidy) : x && typeof x === 'object' ? Object.fromEntries(Object.keys(x).filter(k => !['id', 'at', 'by', 'run_at', 'run_by', 'firm_id', 'agency_id'].includes(k)).sort().map(k => [k, k === 'gone_at' ? !!x[k] : tidy(x[k])])) : x;
const shape = d => { const t = tidy(d); if (t && Array.isArray(t.rows)) t.rows = t.rows.map(r => JSON.stringify(r)).sort(); return JSON.stringify(t); };
(async () => {
  const errs = [], out = { steps: 0, refused: 0 }; execFileSync(C0, [...CA, DB], { cwd: '/tmp' }); const b = await chromium.launch();
  try {
    const run = sql => execFileSync(P0, [...PA, '-d', DB, '-Atq', '-v', 'ON_ERROR_STOP=1', '-f', '-'], { cwd: '/tmp', input: sql, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], maxBuffer: 1 << 26 }).trim();
    run(fs.readFileSync(path.join(__dirname, 'pg-standin.sql'), 'utf8') + '\n' + fs.readFileSync(path.join(DIR, fs.readdirSync(DIR).find(f => /^\d{3}_directory\.sql$/.test(f))), 'utf8')
      + `\ncreate function public.rb_try(q text) returns jsonb language plpgsql as $$ declare j jsonb; begin perform set_config('request.jwt.claims', '{"email":"agent@example.test"}', true); execute q into j; return jsonb_build_object('data', j); exception when others then return jsonb_build_object('error', sqlerrm); end $$;`);
    const lit = v => v === null ? 'null' : `'${String(v).replace(/'/g, "''")}'`, SIG = { agent_directory: ['p_list', 'p_q', 'p_opts'], agent_directory_refresh: ['p_batch'], agent_directory_correct: ['p_kind', 'p_id', 'p_field', 'p_value'], agent_directory_uncorrect: ['p_kind', 'p_id', 'p_field'] };
    const real = (fn, a) => JSON.parse(run(`select public.rb_try(${lit(`select public.${fn}(${SIG[fn].map(k => ['p_opts', 'p_batch', 'p_value'].includes(k) ? lit(a[k] === null ? null : JSON.stringify(a[k])) + '::jsonb' : lit(a[k])).join(', ')})`)});`));
    const p = await (await b.newContext()).newPage(); await p.route('**/*', r => r.fulfill({ contentType: 'text/html', body: '<p>x</p>' })); await p.goto('https://packages.dunnerstunner.co.nz/x');
    await p.evaluate(() => { localStorage.setItem('mockAgents', '["t@example.com"]'); localStorage.setItem('mocksession', '{"user":{"id":"a","email":"t@example.com"}}'); localStorage.setItem('mockdb', '{}'); }); await p.addScriptTag({ path: path.join(__dirname, 'mock.js') });
    const mocked = async (fn, a) => { const r = await p.evaluate(async ([f, x]) => { const r = await window.supabase.createClient().rpc(f, x); return { data: r.data, error: r.error && r.error.message }; }, [fn, a]); return r.error ? { error: r.error } : { data: r.data }; };
    const both = async (fn, a, a2) => { const x = real(fn, a), y = await mocked(fn, a2 || a); out.steps++; if (x.error) out.refused++; const X = x.error || shape(x.data), Y = y.error || shape(y.data); if (X !== Y) { errs.push({ step: out.steps, fn, a, real: X.slice(0, 3000), mock: Y.slice(0, 3000) }); throw new Error('differs'); } return [x, y]; };
    const all = { p_q: '', p_opts: { include_gone: true, limit: 200 } };
    for (let s = 0; s < STEPS; s++) {
      const list = pick(['lawyers', 'agents']), special = rnd(2), mk = list === 'lawyers' ? (special ? twin : law) : special ? mover : agent, what = rnd(10);
      if (what < 7) { const a = { p_batch: { format: 'mre.directory/1', list, source: pick([list === 'lawyers' ? 'nzls' : 'rea', 'tim']), gathered_on: '2026-1' + (s < STEPS / 2 ? 0 : 1) + '-1' + pick([2, 2, 2, 2, 2, 2, 1, 0]), full: !!rnd(2), allow_fewer: !!rnd(2), rows: Array.from({ length: 1 + rnd(special ? 4 : 7) }, () => stored(mk())) } }, [x] = await both('agent_directory_refresh', a); if (/the database said/.test(x.error || '')) { errs.push({ raw: a, error: x.error }); throw new Error('differs'); }
        const said = JSON.stringify((x.data || {}).notes || []); [['clash', /email is new here/], ['gone', /before with another email/], ['companies', /licensed companies/], ['licence', /another licence number: taken/]].forEach(([k, re]) => { if (re.test(said)) out[k] = (out[k] || 0) + 1; });
        // whatever the batch, the very same one again changes nobody and no firm or office; nor does it with its rows shuffled
        if (!x.error) for (const o of [0, 1]) { if (o) { const R = a.p_batch.rows = a.p_batch.rows.slice(); for (let i = R.length - 1; i > 0; i--) { const k = rnd(i + 1); [R[i], R[k]] = [R[k], R[i]]; } }
          const [y] = await both('agent_directory_refresh', a), d = y.data || {}; out.again = (out.again || 0) + 1; if (y.error || d.added + d.changed + d.gone + d.back + d.places.added + d.places.changed + d.places.gone + d.places.back) { errs.push({ again: a, first: x.data, second: y }); throw new Error('differs'); } } }
      else { // correct, or take off, one record found the same way on both sides
        const [x, y] = await both('agent_directory', Object.assign({ p_list: list }, all)), key = r => JSON.stringify(tidy(r)), i = x.data.rows.length ? rnd(x.data.rows.length) : -1; if (i < 0) continue;
        const R = x.data.rows[i], same = r => key(r) === key(R); if (x.data.rows.filter(same).length > 1) continue; const M = y.data.rows.find(same), place = list === 'agents' ? !!rnd(3) : !rnd(3), k = list === 'lawyers' ? (place ? 'firm' : 'lawyer') : (place ? 'agency' : 'licensee'), id = r => place ? r[k + '_id'] : r.id; if (!id(R)) continue;
        // an office's agency and its office name corrected together, as when Tim says one office is really another
        if (k === 'agency' && rnd(2)) { for (const [f, v] of [['agency', pick(['Rc', 'Rb', 'Rbother'])], ['office', pick(['Hill', 'Vale', ''])]]) await both('agent_directory_correct', { p_kind: k, p_id: id(R), p_field: f, p_value: v }, { p_kind: k, p_id: id(M), p_field: f, p_value: v }); out.together = (out.together || 0) + 1; }
        const f = pick(Object.keys(VAL[k])), v = pick(VAL[k][f]), arg = (r, off) => Object.assign({ p_kind: k, p_id: id(r), p_field: f }, off ? {} : { p_value: v }), off = !rnd(4);
        await both(off ? 'agent_directory_uncorrect' : 'agent_directory_correct', arg(R, off), arg(M, off));
      }
      for (const l of ['lawyers', 'agents']) await both('agent_directory', Object.assign({ p_list: l }, all));
      await both('agent_directory', { p_list: list, p_q: pick(['rb', 'maia', 'co ann', 'rbvale', 'O’R', '%']), p_opts: { property_only: !!rnd(2) } });
    }
  } catch (e) { if (e.message !== 'differs') errs.push(String(e.stderr || e.stack || e).slice(0, 1500)); } finally { await b.close(); execFileSync(D0, [...DA, DB], { cwd: '/tmp' }); }
  console.log(JSON.stringify({ out, errs }, null, 1)); process.exit(errs.length ? 1 : 0);
})();
