// Mock-up of three small changes, drawn in the practice copy with the portal's own styles. Pictures only: no code of the portal changes.
const { boot, prop, now } = require('./rig');
const path = require('path'), fs = require('fs');
(async () => {
  const seed = {
    properties: [prop('P1', '12 Sample Street, Liberton, Dunedin', { stage: 'live' }), prop('P4', '7 Practice Lane, Dalmore')],
    property_people: [{ id: 'PP1', property_id: 'P1', position: 1, legal_name: 'Owner One', pref_name: '', email: 'owner.one@example.com', phone: '', user_id: 'v-1', role: 'owner', source: 'agreement', name_from: 'agreement' }],
    agreements: [{ id: 'A1', ref: 'MRE-2026-1001', address: '12 Sample Street, Liberton, Dunedin', property_id: 'P1', status: 'countersigned', config: {}, answers: {}, legal: {}, created_at: now, updated_at: now, signed_at: now, countersigned_at: now }],
    agreement_people: [{ id: 'AP1', agreement_id: 'A1', position: 1, legal_name: 'Owner One', pref_name: '', email: 'owner.one@example.com', phone: '', user_id: 'v-1', signed_at: now }],
    agreement_events: [], signatures: [], lawyer_links: [], aml_files: [], aml_events: [], email_log: [], cancellation_requests: [], prior_agency_notices: [], prelistings: [], agreement_variations: [], property_forms: [], property_offers: [], property_inspections: [], appraisal_views: [],
  };
  const r = await boot(seed);
  const chip = (t, n, on) => `<button class="chip" type="button" style="${on ? 'border-color:var(--accent);background:var(--accent-soft)' : ''}">${t} <span class="small">${n}</span></button>`;
  const row = (a, sub, pill, cls, open) => `<tr class="click"><td><strong>${a}</strong><span class="small p-sub">${sub}</span></td><td><span class="pill ${cls}">${pill}</span></td><td style="text-align:right;white-space:nowrap"><button class="btn ghost" type="button" aria-label="More" style="font-size:20px;line-height:1;padding:6px 12px;min-height:0">&#8943;</button></td></tr>${open || ''}`;
  const openRow = h => `<tr><td colspan="3" style="background:var(--accent-soft)">${h}</td></tr>`;
  const head = `<span class="agent-flag af-plain" hidden>Only you see this</span><div class="p-head"><h1>Appraisals</h1><button class="btn primary" type="button">+ New</button></div>`;
  const chips = sel => `<div class="chip-row">${chip('Drafts', 3, sel === 'd')}${chip('Sent', 1, sel === 's')}${chip('Archived', 1, sel === 'a')}${chip('Removed', 1, sel === 'r')}</div>`;
  const libs = `<details class="pfold" style="margin-top:10px"><summary><span class="pfold-t">Libraries and settings</span><small class="pfold-f">Templates, sales, market, reviews</small></summary></details>`;
  const table = rows => `<div class="card tight" style="margin-top:10px"><table class="tbl" style="width:100%"><tbody>${rows}</tbody></table></div>`;
  const danger = 'color:#B3261E;border-color:#B3261E';
  const listShot = async n => { const h = await r.p.evaluate(() => { const nav = document.getElementById('pNav'); if (nav) nav.style.display = 'none'; window.scrollTo(0, 0); return Math.ceil(document.querySelector('#main .view-pad').getBoundingClientRect().bottom + 24); }); await r.p.screenshot({ path: path.join(__dirname, 'shots', n + '.png'), fullPage: true, clip: { x: 0, y: 0, width: 390, height: h } }); };
  // 1. the list, with one draft row opened
  await r.go('appraisals', 1200);
  await r.p.evaluate(h => { document.querySelector('#main .view-pad').innerHTML = h; }, head + chips('d') + table(
    row('3 Example Road', 'Pine Hill · Owner Two · updated today', 'Draft', 'of-draft') +
    row('7 Practice Lane', 'Dalmore · no owner yet · updated 1 Dec', 'Draft', 'of-draft', openRow(`<div class="toolbar" style="margin:0"><button class="btn ghost" type="button">Open</button><button class="btn ghost" type="button">Present</button><button class="btn ghost" type="button">Archive</button><button class="btn ghost" type="button" style="${danger}">Delete</button></div><p class="small" style="margin:8px 0 0">Never sent, so it can be deleted. It sits in Removed for 30 days first.</p>`)) +
    row('No address yet', 'Started today, nothing filled in', 'Draft', 'of-draft')) + libs);
  await listShot('m1');
  // 2. a sent one opened: archive only
  await r.p.evaluate(h => { document.querySelector('#main .view-pad').innerHTML = h; }, head + chips('s') + table(
    row('9 Trial Terrace', 'Liberton · Owner Three · sent 25 Nov', 'Sent', 'signed', openRow(`<div class="toolbar" style="margin:0"><button class="btn ghost" type="button">Open</button><button class="btn ghost" type="button">Their copy</button><button class="btn ghost" type="button">Archive</button></div><p class="small" style="margin:8px 0 0">Sent 25 Nov, so it can't be deleted. Archiving takes it off this list; their link and sealed copy stay as they are.</p>`))) + libs);
  await listShot('m2');
  // 3. Removed: bring back
  await r.p.evaluate(h => { document.querySelector('#main .view-pad').innerHTML = h; }, head + chips('r') + table(
    `<tr><td><strong>No address yet</strong><span class="small p-sub">Removed today · gone for good on 3 Jan</span></td><td style="text-align:right"><button class="btn ghost" type="button" style="white-space:nowrap">Bring back</button></td></tr>`) + `<p class="small" style="margin-top:10px">Removed appraisals wait here for 30 days, then they are deleted for good.</p>` + libs);
  await listShot('m3');
  // 4. a property file started by mistake: a fold at the foot
  await r.go('properties/P4', 1800);
  await r.p.evaluate(() => {
    const pad = document.querySelector('#main .view-pad') || document.querySelector('#main');
    const d = document.createElement('details'); d.className = 'pfold'; d.open = true;
    d.innerHTML = `<summary><span class="pfold-t">Remove this file</span><small class="pfold-f">Started by mistake?</small></summary><div class="pfold-b"><div class="card tight"><p class="small" style="margin:0 0 8px">Nothing here is signed, sent or filed, so this file can be removed. It waits in Properties, under Removed, for 30 days, and you can bring it back.</p><div class="toolbar" style="margin:0"><button class="btn ghost" type="button" style="color:#B3261E;border-color:#B3261E">Remove this file</button></div></div></div>`;
    pad.appendChild(d); const nav = document.getElementById('pNav'); if (nav) nav.style.display = 'none'; window.scrollTo(0, 0);
  });
  const box4 = await r.p.evaluate(() => { const d = Array.from(document.querySelectorAll('details.pfold')).pop(); const b = d.getBoundingClientRect(); return { y: Math.max(0, b.top + window.scrollY - 250), h: b.height + 270 }; });
  await r.p.screenshot({ path: path.join(__dirname, 'shots', 'm4.png'), fullPage: true, clip: { x: 0, y: box4.y, width: 390, height: Math.min(box4.h, 900) } });
  // 5. a signed property: the optional Healthy Homes start
  await r.go('properties/P1', 1800);
  await r.p.evaluate(() => {
    const d = document.querySelector('#pf-forms'); d.open = true; d.querySelector('.pfold-f').textContent = 'None yet';
    d.querySelector('.ptile').innerHTML = `<h3>Documents after signing</h3><p class="small" style="margin:0 0 8px">The vendor fills in the Vendor Declaration from their agreement page.</p><div class="fact"><div class="k">Healthy Homes checklist</div><div class="v" style="font-weight:400;display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap"><span class="small">Only if it is, or will be, a rental</span><button class="btn link" type="button">Start one</button></div></div>`;
    const nav = document.getElementById('pNav'); if (nav) nav.style.display = 'none'; window.scrollTo(0, 0);
  });
  const box5 = await r.p.evaluate(() => { const b = document.querySelector('#pf-forms').getBoundingClientRect(); return { y: Math.max(0, b.top + window.scrollY - 190), h: b.height + 215 }; });
  await r.p.screenshot({ path: path.join(__dirname, 'shots', 'm5.png'), fullPage: true, clip: { x: 0, y: box5.y, width: 390, height: Math.min(box5.h, 800) } });
  // one sheet with all five, captioned
  const b64 = n => fs.readFileSync(path.join(__dirname, 'shots', n + '.png')).toString('base64');
  const caps = [['m1', '1. Appraisals: compact rows, one "more" button each. A never-sent draft can be archived or deleted.'], ['m2', '2. A sent appraisal: archive only. Their link and sealed copy stay.'], ['m3', '3. Removed: 30 days to bring one back.'], ['m4', '4. A property file started by mistake: one fold at the foot, only when nothing is signed, sent or filed.'], ['m5', '5. A signed property: your own optional Healthy Homes start.']];
  const pg = await r.ctx.newPage(); await pg.setViewportSize({ width: 2080, height: 1000 });
  await pg.setContent(`<body style="margin:0;background:#EDEAE4;font-family:Inter,Arial,sans-serif"><h1 style="font:600 30px Georgia,serif;margin:28px 32px 6px">Proposed look: removals and the Healthy Homes start (mock-up, 4 December 2026)</h1><div style="display:flex;gap:24px;padding:16px 32px 32px;align-items:flex-start">${caps.map(([n, c]) => `<figure style="margin:0;width:380px"><figcaption style="font-size:17px;line-height:1.35;min-height:74px;margin-bottom:8px">${c}</figcaption><img src="data:image/png;base64,${b64(n)}" style="width:380px;border:1px solid #cfcac2;border-radius:14px;display:block"></figure>`).join('')}</div></body>`);
  await pg.waitForTimeout(400); await pg.screenshot({ path: path.join(__dirname, 'shots', 'Proposed look - removals and Healthy Homes start.png'), fullPage: true });
  console.log('errs', r.errs.slice(0, 5));
  await r.b.close();
})().catch(e => { console.error('FAILED', e.message); process.exit(1); });
