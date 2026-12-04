// Practice copy of the portal: the built pages on the tests' mock database. Nothing here touches the live site or database.
const { chromium } = require('playwright-core'); const fs = require('fs'), path = require('path');
const REPO = process.env.REPO || '/home/claude/dunnerstunner';
const T = path.join(REPO, 'onboarding', 'tests');
const read = f => fs.readFileSync(f, 'utf8');
const PK = 'https://packages.dunnerstunner.co.nz', PB = PK + '/portal/';
const now = new Date().toISOString();
const prop = (id, address, extra) => Object.assign({ id, address, title_ref: null, owners_on_title: null, ownership: {}, description: {}, disclosures: {}, found: {}, provenance: {}, stage: 'appraisal', stage_at: now, created_at: now, updated_at: now }, extra || {});
async function boot(seed, opts) {
  opts = opts || {};
  const bundle = read(path.join(T, '..', 'portal.js')), html = read(path.join(T, '..', 'index.html'));
  const shell = read(path.join(REPO, 'portal', 'index.html')), cat = read(path.join(REPO, 'catalogue.js')), mock = read(path.join(T, 'mock.js'));
  const b = await chromium.launch({ executablePath: '/usr/bin/google-chrome', args: ['--no-sandbox'] });
  const ctx = await b.newContext({ viewport: { width: opts.width || 390, height: 844 }, colorScheme: opts.scheme || 'light', hasTouch: true, isMobile: true, deviceScaleFactor: 2 }); ctx.setDefaultTimeout(8000);
  await ctx.route('https://cdn.jsdelivr.net/**', r => r.fulfill({ contentType: 'application/javascript', body: mock }));
  await ctx.route('https://fonts.googleapis.com/**', r => r.fulfill({ contentType: 'text/css', body: '' }));
  await ctx.route(PK + '/**', r => r.fulfill({ status: 404, contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/onboarding/**', r => r.fulfill({ contentType: 'text/html', body: html }));
  await ctx.route(PK + '/portal**', r => r.fulfill({ contentType: 'text/html', body: shell }));
  await ctx.route(PK + '/onboarding/portal.js', r => r.fulfill({ contentType: 'application/javascript', body: bundle }));
  await ctx.route(PK + '/catalogue.js', r => r.fulfill({ contentType: 'application/javascript', body: cat }));
  const p = await ctx.newPage(); const errs = [];
  p.on('pageerror', e => errs.push('page: ' + e.message));
  p.on('console', m => { if (m.type() === 'error' && !/Failed to load resource|Failed to fetch/.test(m.text())) errs.push('console: ' + m.text().slice(0, 200)); });
  p.on('dialog', d => d.accept());
  await p.goto(PB);
  await p.evaluate(s => { localStorage.clear(); localStorage.setItem('mockAgents', JSON.stringify(['agent-test@example.com'])); localStorage.setItem('mocksession', JSON.stringify({ user: { id: 'agent-1', email: 'agent-test@example.com' } })); localStorage.setItem('mockdb', JSON.stringify(s)); }, seed);
  const go = async (a, ms) => { await p.goto(PB + a); await p.waitForTimeout(ms || 900); };
  const shot = (n, full) => p.screenshot({ path: path.join(__dirname, 'shots', n + '.png'), fullPage: full !== false });
  const db = () => p.evaluate(() => JSON.parse(localStorage.getItem('mockdb')));
  // every field Tim could fill on the page in front of him: its label, kind, and what it already holds
  const fields = () => p.evaluate(() => {
    const vis = e => e.offsetParent !== null && e.type !== 'hidden' && e.type !== 'file';
    const lab = e => { let l = e.id && document.querySelector(`label[for="${CSS.escape(e.id)}"]`); if (l) return l.textContent; l = e.closest('label'); if (l) return l.textContent; const a = e.getAttribute('aria-label') || e.placeholder || e.name || e.id || ''; return a; };
    const seen = new Set(), out = [];
    for (const e of document.querySelectorAll('#main input, #main textarea, #main select')) {
      if (!vis(e)) continue;
      if (e.type === 'radio' || e.type === 'checkbox') { const k = e.name || lab(e); if (e.type === 'radio') { if (seen.has(k)) continue; seen.add(k); const on = document.querySelector(`input[name="${CSS.escape(e.name)}"]:checked`); out.push({ l: (e.closest('.choices,.chip-row,fieldset') || e).previousElementSibling ? ((e.closest('.choices,.chip-row,fieldset') || e).previousElementSibling.textContent || '').trim().slice(0, 70) : k, t: 'choice', v: on ? on.value : '' }); } else out.push({ l: lab(e).trim().slice(0, 70), t: 'tick', v: e.checked ? 'yes' : '' }); continue; }
      out.push({ l: lab(e).trim().replace(/\s+/g, ' ').slice(0, 70), t: e.tagName === 'SELECT' ? 'pick' : e.tagName === 'TEXTAREA' ? 'long text' : (e.type || 'text'), v: (e.value || '').slice(0, 60) });
    }
    return out;
  });
  const text = () => p.evaluate(() => (document.querySelector('#main') || document.body).innerText);
  const at = () => p.evaluate(() => location.pathname);
  return { b, ctx, p, go, shot, db, fields, text, at, errs, PB };
}
module.exports = { boot, prop, now };
