'use strict';
// Cornerstone hub. Plain files, no build step. All data lives in the app's own database, never in these files.
// Settings that change with the host or database are in config.js. Demo mode (?demo) runs on made-up data from demo.js.
const C = window.CS_CONFIG, DEMO = new URLSearchParams(location.search).has('demo');
const TABLES = ['people', 'person_emails', 'roles', 'person_roles', 'services', 'slots', 'away', 'songs', 'service_songs', 'swaps', 'app_settings',
  'groups', 'group_leaders', 'offices', 'locations', 'sops', 'sop_roles', 'sop_files', 'vetting', 'supplies', 'receipts', 'bookings'];
const OFFICES = [['treasurer', 'Treasurer', 'Sees every receipt and marks them reimbursed'], ['vetting_agent', 'Vetting agent', 'Sees and records police vetting dates'],
  ['sop_editor', 'How-to editor', 'Can add, change and remove any how-to guide'], ['hall_bookings', 'Hall bookings', 'Adds and changes hall diary bookings']];
const $ = s => document.querySelector(s), app = $('#app');
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const today = () => new Date().toLocaleDateString('en-CA', { timeZone: 'Pacific/Auckland' });
const addDays = (d, n) => { const x = new Date(d + 'T12:00:00Z'); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10) };
const dstr = d => new Date(d + 'T12:00:00Z').toLocaleDateString('en-NZ', { weekday: 'short', day: 'numeric', month: 'short', timeZone: 'UTC' });
const days = (a, b) => Math.round((new Date(b + 'T12:00:00Z') - new Date(a + 'T12:00:00Z')) / 864e5);
const tstr = t => { if (!t) return ''; const [h, m] = t.split(':').map(Number); return ((h + 11) % 12 + 1) + (m ? ':' + String(m).padStart(2, '0') : '') + (h < 12 ? ' am' : ' pm') };
const span = (a, b) => a ? tstr(a) + (b ? ' to ' + tstr(b) : '') : '';
const money = n => '$' + Number(n).toFixed(2);
const rid = () => Math.random().toString(36).slice(2, 10);
const tip = t => `<span class="q" tabindex="0" role="note" aria-label="${esc(t)}" data-tip="${esc(t)}">?</span>`;
const linkify = s => esc(s).replace(/https?:\/\/[^\s<]+[^\s<.,;:)]/g, u => `<a href="${u}" target="_blank" rel="noopener">${u}</a>`);
let S = {}, me = [], VS = {}, view = 'home', sub = null, ed = null, filt = 'all', q = '', songSvc = null, sb = null, session = null, busy = false, stale = 0, installEvt = null;
function toast(m) { const t = $('#toast'); t.textContent = m; t.style.display = 'block'; clearTimeout(toast.t); toast.t = setTimeout(() => t.style.display = 'none', 3800) }

// ---------- data layer: the real database, or the made-up church in demo.js ----------
async function allRows(t) { let out = [], from = 0; for (;;) { const r = await sb.from(t).select('*').range(from, from + 999); if (r.error) throw r.error; out = out.concat(r.data); if (r.data.length < 1000) return out; from += 1000 } }
const real = {
  async load() { const r = await Promise.all(TABLES.map(allRows)), o = {}; TABLES.forEach((t, i) => o[t] = r[i]);
    const [m, v] = await Promise.all([sb.rpc('me_ids'), sb.rpc('vetting_states')]); if (m.error) throw m.error;
    const vs = {}; (v.data || []).forEach(x => vs[x.person_id] = x.state); return [o, m.data || [], vs] },
  async ins(t, row) { const r = await sb.from(t).insert(row).select(); if (r.error) throw r.error; return r.data[0] },
  async upd(t, match, patch) { const r = await sb.from(t).update(patch).match(match); if (r.error) throw r.error },
  async del(t, match) { const r = await sb.from(t).delete().match(match); if (r.error) throw r.error },
  async rpc(n, a) { const r = await sb.rpc(n, a); if (r.error) throw r.error; return r.data },
  async upload(path, file) { const r = await sb.storage.from(C.bucket).upload(path, file, { contentType: file.type || undefined, upsert: false }); if (r.error) throw r.error; return path },
  async fileUrl(path) { const r = await sb.storage.from(C.bucket).createSignedUrl(path, 300); if (r.error) throw r.error; return r.data.signedUrl }
};
const api = DEMO ? window.CS_DEMO : real;
// The one uploader: SOP attachments and receipt photos both go through here into the one private store.
async function putFile(kind, file) {
  if (file.size > 10 * 1024 * 1024) throw new Error('That file is over 10 MB. Try a smaller photo or PDF.');
  const safe = file.name.replace(/[^A-Za-z0-9._-]+/g, '-').slice(-60) || 'file';
  return api.upload(kind + '/' + rid() + rid() + '-' + safe, file);
}
const snapKey = 'cs_snap';
const readSnap = () => { try { return JSON.parse(localStorage.getItem(snapKey) || 'null') } catch (e) { return null } };

// ---------- helpers over the loaded data ----------
const P = id => S.people.find(p => p.id == id) || { name: '?' };
const G = id => S.groups.find(g => g.id == id) || { name: 'General', sort: 999, active: true };
const R = id => S.roles.find(r => r.id == id) || { label: '?', grp: null };
const L = id => S.locations.find(l => l.id == id);
const groups = all => S.groups.filter(g => all || g.active).sort((a, b) => a.sort - b.sort || a.name.localeCompare(b.name));
const roleSort = (a, b) => (G(a.grp).sort - G(b.grp).sort) || a.sort - b.sort || a.label.localeCompare(b.label);
const rolesOf = (g, all) => S.roles.filter(r => r.grp == g && (all || r.active)).sort(roleSort);
const actives = () => S.people.filter(p => p.active).sort((a, b) => a.name.localeCompare(b.name));
const myPeople = () => S.people.filter(p => me.includes(p.id));
const isAdmin = () => myPeople().some(p => p.level != 'member'), isWeb = () => myPeople().some(p => p.level == 'webmaster');
const office = o => S.offices.some(x => x.office == o && me.includes(x.person_id));
const leads = g => isAdmin() || S.group_leaders.some(l => l.group_id == g && me.includes(l.person_id));
const isLeader = () => isAdmin() || S.group_leaders.some(l => me.includes(l.person_id));
const myGroups = () => groups().filter(g => leads(g.id));
const canEditSop = g => isAdmin() || office('sop_editor') || (!!g && leads(g));
const anySop = () => isAdmin() || office('sop_editor') || isLeader();
const seesVetting = () => isWeb() || office('vetting_agent');
const seesReceipts = () => isWeb() || office('treasurer');
const runsBookings = () => isAdmin() || office('hall_bookings');
const svSlots = id => S.slots.filter(s => s.service_id == id);
function evRoles(sv) { const on = new Set(svSlots(sv.id).map(s => s.role_id));
  return S.roles.filter(r => on.has(r.id) || (r.active && G(r.grp).active && (sv.group_id ? r.grp == sv.group_id : G(r.grp).on_sunday))).sort(roleSort) }
const evName = sv => sv.group_id ? (sv.title || G(sv.group_id).name) : sv.kind == 'special' ? (sv.title || 'Special service') : 'Sunday service';
const evMeta = sv => [sv.group_id || sv.kind == 'special' ? evName(sv) : null, sv.passage, span(sv.start_time, sv.end_time), (L(sv.location_id) || {}).name].filter(Boolean).map(esc).join(' · ');
const canRoster = sv => isAdmin() || evRoles(sv).some(r => leads(r.grp));
const canEditEv = sv => isAdmin() || (!!sv.group_id && leads(sv.group_id));
const canPick = id => { const sv = S.services.find(s => s.id == id); return !!sv && !sv.group_id && (isAdmin() || svSlots(id).some(s => ['lead', 'chooser'].includes(s.role_id) && me.includes(s.person_id))) };
const upcoming = () => S.services.filter(s => s.date >= today()).sort((a, b) => a.date.localeCompare(b.date) || (a.group_id ? 1 : 0) - (b.group_id ? 1 : 0) || (a.start_time || '').localeCompare(b.start_time || ''));
const picks = id => S.service_songs.filter(x => x.service_id == id).sort((a, b) => a.bracket - b.bracket || a.position - b.position);
const isAway = (pid, date) => S.away.some(a => a.person_id == pid && a.from_date <= date && a.to_date >= date);
const sopsFor = roleId => S.sop_roles.filter(x => x.role_id == roleId).map(x => S.sops.find(s => s.id == x.sop_id)).filter(s => s && s.active);
const vet = pid => VS[pid] || 'none';
const vetOk = pid => ['current', 'due'].includes(vet(pid));
const vetChip = pid => ({ current: '<span class="chip acc">vetting current</span>', due: '<span class="chip warn">vetting due soon</span>', expired: '<span class="chip bad">vetting lapsed</span>', none: '<span class="chip bad">no vetting recorded</span>' }[vet(pid)]);
const kidsPeople = () => actives().filter(p => S.person_roles.some(x => x.person_id == p.id && R(x.role_id).needs_vetting && R(x.role_id).active));
function lastSung(songId, before) { let best = null; for (const x of S.service_songs) { if (x.song_id != songId) continue; const sv = S.services.find(s => s.id == x.service_id); if (sv && sv.date < before && (!best || sv.date > best)) best = sv.date } return best }
function ago(d, ref) { if (!d) return 'not sung lately'; const n = days(d, ref); if (n <= 0) return 'on this date'; if (n < 11) return n + ' days before'; return Math.round(n / 7) + ' weeks before' }

async function refresh() {
  try { [S, me, VS] = await api.load(); stale = 0; if (!DEMO) try { localStorage.setItem(snapKey, JSON.stringify({ S, me, VS, at: Date.now() })) } catch (e) { } }
  catch (e) { const snap = !DEMO && session && readSnap();
    if (snap) { ({ S, me, VS } = snap); stale = snap.at }
    else { app.innerHTML = '<div class="card"><p>Could not load just now.</p><p class="muted">' + esc(e.message || e) + '</p><div class="bar"><button data-a="reload">Try again</button></div></div>'; return } }
  render();
}
async function act(fn, msg) { if (busy) return; busy = true; try { await fn(); if (msg) toast(msg) } catch (e) { toast(e.message || String(e)) } busy = false; await refresh() }

// One pop-up form for every small add, change and "are you sure".
function sheet(o) { return new Promise(res => { const d = $('#dlg'); let done = false;
  const f = x => { const v = x.value ?? '', id = 'f_' + x.k, lab = `<label for="${id}">${esc(x.label)}${x.tip ? tip(x.tip) : ''}</label>`;
    if (x.type == 'select') return lab + `<select id="${id}" name="${x.k}">${x.options.map(o => `<option value="${esc(o[0])}" ${String(o[0]) == String(v) ? 'selected' : ''}>${esc(o[1])}</option>`).join('')}</select>`;
    if (x.type == 'textarea') return lab + `<textarea id="${id}" name="${x.k}" rows="${x.rows || 3}">${esc(v)}</textarea>`;
    if (x.type == 'checks') return `<label>${esc(x.label)}${x.tip ? tip(x.tip) : ''}</label><div class="checks">${x.options.map(o => `<label><input type="checkbox" name="${x.k}" value="${esc(o[0])}" ${(x.value || []).includes(o[0]) ? 'checked' : ''}>${esc(o[1])}</label>`).join('')}</div>`;
    if (x.type == 'check') return `<div class="checks" style="margin-top:12px"><label><input type="checkbox" name="${x.k}" ${x.value ? 'checked' : ''}>${esc(x.label)}</label>${x.tip ? tip(x.tip) : ''}</div>`;
    if (x.type == 'file') return lab + `<input id="${id}" name="${x.k}" type="file" accept="${x.accept || 'image/*,application/pdf'}">`;
    return lab + `<input id="${id}" name="${x.k}" type="${x.type || 'text'}" value="${esc(v)}"${x.step ? ` step="${x.step}"` : ''}${x.min != null ? ` min="${x.min}"` : ''}${x.inputmode ? ` inputmode="${x.inputmode}"` : ''}${x.placeholder ? ` placeholder="${esc(x.placeholder)}"` : ''}>` };
  d.innerHTML = `<form class="card" style="border:0;margin:0;padding:0"><h2>${esc(o.title)}</h2>${o.text ? `<p class="muted">${esc(o.text)}</p>` : ''}${(o.fields || []).map(f).join('')}<p class="err" id="dlgerr"></p><div class="bar"><button class="pri${o.danger ? ' danger' : ''}">${esc(o.ok || 'Save')}</button><button type="button" id="dlgx">Cancel</button></div></form>`;
  const form = d.querySelector('form'), close = v => { if (done) return; done = true; d.close(); res(v) };
  form.onsubmit = e => { e.preventDefault(); const out = {};
    for (const x of o.fields || []) {
      if (x.type == 'checks') out[x.k] = [...form.querySelectorAll(`[name="${x.k}"]:checked`)].map(c => c.value);
      else if (x.type == 'check') out[x.k] = form.elements[x.k].checked;
      else if (x.type == 'file') out[x.k] = form.elements[x.k].files[0] || null;
      else out[x.k] = form.elements[x.k].value.trim();
      if (x.req && (out[x.k] === '' || out[x.k] == null)) { $('#dlgerr').textContent = 'Fill in "' + x.label + '" first.'; return } }
    const bad = o.check && o.check(out); if (bad) { $('#dlgerr').textContent = bad; return } close(out) };
  $('#dlgx').onclick = () => close(null); d.oncancel = e => { e.preventDefault(); close(null) }; d.showModal() }) }
const sure = (title, text, ok = 'Yes, remove', danger = true) => sheet({ title, text, ok, danger, fields: [] });
const optNone = (list, none) => [['', none], ...list];
const locOpts = () => optNone(S.locations.filter(l => l.active).map(l => [l.id, l.name]), 'No place set');
const grpOpts = (list, none) => none ? optNone(list.map(g => [g.id, g.name]), none) : list.map(g => [g.id, g.name]);

// ---------- frame ----------
function render() {
  if (!DEMO && !session) return renderSignIn();
  $('#who').innerHTML = DEMO ? 'Demo, made-up people' : esc(myPeople().map(p => p.name).join(' and '));
  if (!me.length) { $('#nav').hidden = true; app.innerHTML = '<div class="card"><h2>Not on the list yet</h2><p>You are signed in, but this email address is not on the church team list. Ask your ministry leader or an admin to add you.</p><div class="bar"><button data-a="signout">Sign out</button></div></div>'; return }
  const tabs = [['home', 'Home'], ['roster', 'Roster'], ['sops', 'How-to'], ['supplies', 'Supplies'], ['more', 'More']];
  $('#nav').hidden = false; $('#nav').innerHTML = tabs.map(t => `<button data-a="tab" data-v="${t[0]}" class="${view == t[0] ? 'on' : ''}">${t[1]}</button>`).join('');
  const demoBar = DEMO ? `<div class="note">This is a demo with made-up people. Nothing here is saved. View as <select data-c="demoas" style="width:auto;min-height:0;padding:3px">${S.people.map(p => `<option value="${p.id}" ${p.id == api.as ? 'selected' : ''}>${esc(p.name)} (${esc(demoTag(p))})</option>`).join('')}</select></div>` : '';
  const staleBar = stale ? `<div class="note">No connection. Showing the copy saved ${esc(new Date(stale).toLocaleString('en-NZ', { weekday: 'short', hour: 'numeric', minute: '2-digit' }))}. Changes won't save until you are back online. <button class="link small" data-a="reload">Try again</button></div>` : '';
  app.innerHTML = demoBar + staleBar + ({ home: vHome, roster: vRoster, sops: vSops, supplies: vSupplies, more: vMore }[view])();
}
function demoTag(p) { if (p.level != 'member') return p.level; const l = S.group_leaders.filter(x => x.person_id == p.id).map(x => G(x.group_id).name);
  const o = S.offices.filter(x => x.person_id == p.id).map(x => (OFFICES.find(y => y[0] == x.office) || [])[1]); return [...(l.length ? ['leads ' + l.join(' and ')] : []), ...o].join(', ').toLowerCase() || 'member' }
function renderSignIn() { $('#nav').hidden = true; $('#who').textContent = '';
  const t = new URLSearchParams(location.search).get('t');
  app.innerHTML = t ? `<div class="card"><h2>Nearly there</h2><p>Tap the button to finish signing in.</p><div class="bar"><button class="pri" data-a="verify" data-t="${esc(t)}">Sign me in</button></div></div>`
    : `<div class="card"><h2>Sign in</h2><p class="muted">Enter the email address the church has for you and we will send you a sign-in link. No password needed.</p>
   <label for="em">Email</label><input id="em" type="email" autocomplete="email" inputmode="email"><div class="bar"><button class="pri" data-a="signin">Email me a link</button></div><p id="sim" class="muted"></p></div>` }
const backBtn = (label = 'Back') => `<p class="back"><button class="link" data-a="back">&larr; ${label}</button></p>`;

// ---------- home ----------
function vHome() { const t = today(), up = upcoming();
  const cover = S.swaps.filter(w => w.status == 'open' && !me.includes(w.requested_by)).map(w => { const s = S.slots.find(x => x.id == w.slot_id); if (!s) return ''; const sv = S.services.find(x => x.id == s.service_id); if (!sv || sv.date < t) return '';
    const who = myPeople().filter(p => S.person_roles.some(x => x.person_id == p.id && x.role_id == s.role_id) && !svSlots(sv.id).some(x => x.person_id == p.id && x.role_id == s.role_id)); if (!who.length) return '';
    return `<div class="note">${esc(P(w.requested_by).name)} needs cover for ${esc(R(s.role_id).label)} on ${dstr(sv.date)}${w.note ? ': ' + esc(w.note) : ''}<div class="bar">${who.map(p => `<button class="sm pri" data-a="take" data-id="${w.id}" data-as="${p.id}">I'll cover it${me.length > 1 ? ' (' + esc(p.name) + ')' : ''}</button>`).join('')}</div></div>` }).join('');
  const mineEv = up.filter(sv => svSlots(sv.id).some(s => me.includes(s.person_id))).slice(0, 6);
  const duties = mineEv.map(sv => { const lines = svSlots(sv.id).filter(s => me.includes(s.person_id)).sort((a, b) => roleSort(R(a.role_id), R(b.role_id))).map(s => { const r = R(s.role_id), w = S.swaps.find(x => x.slot_id == s.id && x.status == 'open');
      return `<div class="line"><div><b>${esc(r.label)}</b>${me.length > 1 ? ' <span class="muted small">' + esc(P(s.person_id).name) + '</span>' : ''}${w ? '<span class="chip warn">cover asked</span>' : ''}</div>
        <div style="text-align:right">${sopsFor(r.id).map(o => `<button class="sm" data-a="sop" data-id="${o.id}">How-to</button> `).join('')}${w ? `<button class="sm" data-a="cancelcover" data-id="${w.id}">I can make it</button>` : `<button class="sm" data-a="cant" data-id="${s.id}">Can't make it</button>`}</div></div>` }).join('');
    const n = days(t, sv.date);
    return `<div class="card mine"><h2>${dstr(sv.date)}<span class="chip acc">${n == 0 ? 'today' : n == 1 ? 'tomorrow' : 'in ' + n + ' days'}</span></h2><div class="muted">${evMeta(sv) || 'Sunday service'}</div>${sv.notes ? `<div class="muted small">${esc(sv.notes)}</div>` : ''}${lines}
      ${canPick(sv.id) && !sv.songs_confirmed_at ? `<div class="bar"><button class="sm" data-a="choose" data-id="${sv.id}">Choose songs</button></div>` : ''}</div>` }).join('');
  const att = [];
  const low = S.supplies.filter(u => u.active && u.low).length; if (low) att.push([low + (low == 1 ? ' item is' : ' items are') + ' running low', 'supplies', null]);
  if (seesReceipts()) { const n = S.receipts.filter(r => r.status == 'submitted').length; if (n) att.push([n + (n == 1 ? ' receipt' : ' receipts') + ' waiting to be reimbursed', 'supplies', null]) }
  const qd = S.receipts.filter(r => r.status == 'queried' && me.includes(r.person_id)).length; if (qd) att.push(['The treasurer has a question about ' + (qd == 1 ? 'your receipt' : qd + ' of your receipts'), 'supplies', null]);
  if (seesVetting() || S.roles.some(r => r.needs_vetting && r.active && leads(r.grp))) { const kp = kidsPeople(), bad = kp.filter(p => !vetOk(p.id)).length, due = kp.filter(p => vet(p.id) == 'due').length;
    if (bad) att.push([bad + (bad == 1 ? " children's worker has" : " children's workers have") + ' no current vetting', 'more', 'vetting']); if (due) att.push([due + ' vetting ' + (due == 1 ? 'renewal' : 'renewals') + ' due within three months', 'more', 'vetting']) }
  if (seesVetting()) { const n = S.vetting.filter(v => !v.person_id).length; if (n) att.push([n + ' vetting ' + (n == 1 ? 'record needs' : 'records need') + ' linking to a person', 'more', 'vetting']) }
  const open = S.swaps.filter(w => w.status == 'open').filter(w => { const s = S.slots.find(x => x.id == w.slot_id), sv = s && S.services.find(x => x.id == s.service_id); return sv && sv.date >= t && leads(R(s.role_id).grp) }).length;
  if (open) att.push([open + (open == 1 ? ' duty needs' : ' duties need') + ' cover', 'roster', null]);
  const ns = up.find(sv => !sv.group_id); if (ns && canPick(ns.id) && !ns.songs_confirmed_at && days(t, ns.date) < 7) att.push(['Songs for ' + dstr(ns.date) + ' are not confirmed yet', 'more', 'songs']);
  const inst = !localStorage.getItem('cs_noinstall') && !matchMedia('(display-mode: standalone)').matches && !navigator.standalone;
  return (inst ? `<div class="card"><h2>Put Cornerstone on your phone${tip('Installing adds an icon to your home screen and opens the app full screen. It keeps a copy of your roster and the how-to guides for when there is no signal.')}</h2>
      <div class="bar">${installEvt ? '<button class="pri sm" data-a="install">Install the app</button>' : '<button class="sm" data-a="go" data-v="more" data-s="settings">How to install</button>'}<button class="sm" data-a="noinstall">Not now</button></div></div>` : '')
    + cover + (att.length ? `<div class="card"><h2>Needs attention</h2>${att.map(a => `<div class="line tap" data-a="go" data-v="${a[1]}" data-s="${a[2] || ''}"><div>${esc(a[0])}</div><span class="muted">&rsaquo;</span></div>`).join('')}</div>` : '')
    + `<h3>My next duties</h3>` + (duties || '<div class="card"><p class="muted" style="margin:0">Nothing rostered for you at the moment.</p></div>');
}

// ---------- roster ----------
function namesFor(sv, role) { return svSlots(sv.id).filter(s => s.role_id == role.id).map(s => { const w = S.swaps.find(x => x.slot_id == s.id && x.status == 'open');
  return `<span class="${me.includes(s.person_id) ? 'me' : ''}">${esc(P(s.person_id).name)}</span>${w ? '<span class="chip warn">needs cover</span>' : ''}${isAway(s.person_id, sv.date) ? '<span class="chip warn">away</span>' : ''}` }).join(', ') }
function evCard(sv) { const roles = evRoles(sv).filter(r => filt == 'all' || r.grp == filt), slots = svSlots(sv.id), pk = picks(sv.id);
  const mine = slots.filter(s => me.includes(s.person_id) && (filt == 'all' || R(s.role_id).grp == filt));
  let rows = '', last = null;
  for (const r of roles) { const n = namesFor(sv, r); if (!n) continue;
    if (filt == 'all' && !sv.group_id && r.grp != last) { rows += `<h3>${esc(G(r.grp).name)}</h3>`; last = r.grp }
    rows += `<div class="row"><b>${esc(r.label)}</b><span>${n}</span></div>` }
  const gaps = (filt != 'all' || sv.group_id) ? roles.filter(r => r.active && leads(r.grp) && !slots.some(s => s.role_id == r.id)).map(r => r.label) : [];
  const swaps = S.swaps.filter(w => w.status == 'open' && slots.some(s => s.id == w.slot_id && (filt == 'all' || R(s.role_id).grp == filt))).map(w => { const s = S.slots.find(x => x.id == w.slot_id), r = R(s.role_id), own = me.includes(w.requested_by);
    return `<div class="note">${esc(P(w.requested_by).name)} needs cover for ${esc(r.label)}${w.note ? ': ' + esc(w.note) : ''}<div class="bar">${own ? '' : myPeople().map(p => `<button class="sm pri" data-a="take" data-id="${w.id}" data-as="${p.id}">I'll cover it${me.length > 1 ? ' (' + esc(p.name) + ')' : ''}</button>`).join('')}${own || leads(r.grp) ? `<button class="sm" data-a="cancelcover" data-id="${w.id}">${own ? 'I can make it after all' : 'Cancel request'}</button>` : ''}</div></div>` }).join('');
  const mineBtns = mine.filter(s => !S.swaps.some(w => w.slot_id == s.id && w.status == 'open')).map(s => `<button class="sm" data-a="cant" data-id="${s.id}">I can't make ${esc(R(s.role_id).label)}${me.length > 1 ? ' (' + esc(P(s.person_id).name) + ')' : ''}</button>`).join('');
  const showSongs = !sv.group_id && (filt == 'all' || filt == 'music');
  return `<div class="card ${mine.length ? 'mine' : ''}"><h2>${dstr(sv.date)}${sv.group_id ? `<span class="chip">${esc(G(sv.group_id).name)}</span>` : sv.kind == 'special' ? '<span class="chip acc">Special service</span>' : ''}${mine.length ? '<span class="chip acc">You\'re on</span>' : ''}</h2>
    <div class="muted">${evMeta(sv)}</div>${sv.notes ? `<div class="muted small">${esc(sv.notes)}</div>` : ''}
    ${rows || '<p class="muted small" style="margin:6px 0 0">Nobody rostered yet.</p>'}${gaps.length ? `<p class="small" style="margin:6px 0 0"><span class="chip warn" style="margin-left:0">still to fill</span> ${esc(gaps.join(', '))}</p>` : ''}${swaps}
    ${showSongs ? `<h3>Songs ${sv.songs_confirmed_at ? '<span class="chip acc">confirmed</span>' : pk.length ? '<span class="chip warn">not confirmed yet</span>' : ''}</h3>
    ${pk.length ? '<div class="small">' + pk.map(x => esc((S.songs.find(g => g.id == x.song_id) || {}).title)).join(' · ') + '</div>' : '<div class="muted small">Not chosen yet.</div>'}` : ''}
    <div class="bar">${mineBtns}${showSongs && canPick(sv.id) ? `<button class="sm" data-a="choose" data-id="${sv.id}">Choose songs</button>` : ''}${canRoster(sv) ? `<button class="sm" data-a="edit" data-id="${sv.id}">Edit roster</button>` : ''}</div></div>` }
function vRoster() {
  if (ed && ed.t == 'ev') { const sv = S.services.find(s => s.id == ed.id); if (sv) return vEdit(sv); ed = null }
  const gs = groups(); if (filt != 'all' && !gs.some(g => g.id == filt)) filt = 'all';
  const chips = `<div class="filters"><button data-a="filt" data-g="all" class="${filt == 'all' ? 'on' : ''}">Everything</button>${gs.filter(g => rolesOf(g.id).length).map(g => `<button data-a="filt" data-g="${g.id}" class="${filt == g.id ? 'on' : ''}">${esc(g.name)}</button>`).join('')}</div>`;
  const list = upcoming().filter(sv => filt == 'all' || (sv.group_id ? sv.group_id == filt : G(filt).on_sunday));
  const mg = myGroups().filter(g => !g.on_sunday || isAdmin());
  const adds = (isAdmin() ? `<button class="sm" data-a="newsv" data-k="sunday">Add a Sunday</button><button class="sm" data-a="newsv" data-k="special">Add a special service</button>` : '')
    + (mg.length ? `<button class="sm" data-a="adddates">Add dates for a group</button>${tip('For duties that are not part of a Sunday service, such as a cleaning week or a Foodshare day. You can add one date or repeat it weekly.')}` : '');
  return chips + (adds ? `<div class="bar" style="margin-top:0">${adds}</div>` : '') + (list.map(evCard).join('') || '<div class="card"><p class="muted" style="margin:0">Nothing coming up here yet.</p></div>') }
function vEdit(sv) { const full = canEditEv(sv), act_ = actives();
  let lastG = null; const rows = evRoles(sv).filter(r => leads(r.grp)).map(r => { const head = !sv.group_id && r.grp != lastG ? `<h3>${esc(G(r.grp).name)}</h3>` : ''; lastG = r.grp; const on = svSlots(sv.id).filter(s => s.role_id == r.id), can = id => S.person_roles.some(x => x.person_id == id && x.role_id == r.id);
    const opts = [...act_.filter(p => can(p.id)), ...act_.filter(p => !can(p.id))].filter(p => !on.some(s => s.person_id == p.id)).map(p => { const blocked = r.needs_vetting && !vetOk(p.id);
      return `<option value="${p.id}" ${blocked ? 'disabled' : ''}>${esc(p.name)}${can(p.id) ? '' : ' (not usual)'}${isAway(p.id, sv.date) ? ' (away)' : ''}${blocked ? ' (no current vetting)' : ''}</option>` }).join('');
    return head + `<div class="line"><div style="flex:1"><b>${esc(r.label)}</b>${r.needs_vetting ? '<span class="chip">vetted only</span>' : ''} ${on.map(s => `<span class="chip">${esc(P(s.person_id).name)} <button class="link small" data-a="unslot" data-id="${s.id}">remove</button></span>`).join('')}</div>
      <select data-c="slot" data-sv="${sv.id}" data-role="${r.id}" style="width:130px" aria-label="Add someone to ${esc(r.label)}"><option value="">Add...</option>${opts}</select></div>` }).join('');
  const inp = (label, f, type = 'text') => `<label>${label}</label><input type="${type}" data-c="svf" data-f="${f}" value="${esc(type == 'time' ? (sv[f] || '').slice(0, 5) : sv[f])}">`;
  return backBtn('Roster') + `<div class="card"><h2>${dstr(sv.date)} <span class="muted">${esc(evName(sv))}</span></h2>
    ${full ? `<details class="fold"><summary>Date, time, place and notes</summary>${inp('Date', 'date', 'date')}${sv.group_id || sv.kind == 'special' ? inp('Title', 'title') : ''}${sv.group_id ? '' : inp('Passage', 'passage')}
      <label>Place</label><select data-c="svf" data-f="location_id">${locOpts().map(o => `<option value="${o[0]}" ${o[0] == (sv.location_id || '') ? 'selected' : ''}>${esc(o[1])}</option>`).join('')}</select>
      ${inp('Starts', 'start_time', 'time')}${inp('Ends', 'end_time', 'time')}${inp('Notes', 'notes')}</details>` : ''}
    <h3>Who's on</h3>${rows || '<p class="muted">No duties to roster here.</p>'}
    <div class="bar"><button class="pri" data-a="back">Done</button>${full ? `<button data-a="delsv" data-id="${sv.id}">Delete this date</button>` : ''}</div></div>` }

// ---------- how-to guides (SOPs) ----------
function vSops() {
  if (ed && ed.t == 'sopedit') return vSopEdit(ed.id == 'new' ? { id: 'new', title: '', body: '', group_id: ed.g || null, audience: 'all', active: true } : S.sops.find(s => s.id == ed.id));
  if (ed && ed.t == 'sop') { const o = S.sops.find(s => s.id == ed.id); if (o) return vSop(o); ed = null }
  const ql = q.toLowerCase(), hit = o => !ql || o.title.toLowerCase().includes(ql) || o.body.toLowerCase().includes(ql);
  const line = o => `<div class="line tap" data-a="sop" data-id="${o.id}"><div><b>${esc(o.title)}</b>${o.audience == 'group' ? '<span class="chip">team only</span>' : o.audience == 'admins' ? '<span class="chip">admins only</span>' : ''}${o.body.trim().length < 120 ? '<span class="chip warn">to be written</span>' : ''}
    <div class="muted small">${esc(S.sop_roles.filter(x => x.sop_id == o.id).map(x => R(x.role_id).label).join(', '))}</div></div><span class="muted">&rsaquo;</span></div>`;
  const live = S.sops.filter(o => o.active && hit(o)), gone = S.sops.filter(o => !o.active);
  const secs = [...groups(true), { id: null, name: 'General' }].map(g => { const l = live.filter(o => (o.group_id || null) == g.id).sort((a, b) => a.title.localeCompare(b.title)); return l.length ? `<div class="card"><h2>${esc(g.name)}</h2>${l.map(line).join('')}</div>` : '' }).join('');
  return `<input placeholder="Search the how-to guides" data-c="q" value="${esc(q)}" aria-label="Search the how-to guides">${anySop() ? `<div class="bar"><button class="sm pri" data-a="newsop">Add a how-to</button></div>` : ''}`
    + (secs || '<div class="card"><p class="muted" style="margin:0">No guides match.</p></div>')
    + (gone.length ? `<details class="fold"><summary>Removed guides (${gone.length})</summary><div class="card">${gone.map(o => `<div class="line"><div>${esc(o.title)}</div><button class="sm" data-a="sopactive" data-id="${o.id}" data-on="1">Put back</button></div>`).join('')}</div></details>` : '') }
function vSop(o) { const can = canEditSop(o.group_id), files = S.sop_files.filter(f => f.sop_id == o.id), duties = S.sop_roles.filter(x => x.sop_id == o.id).map(x => R(x.role_id).label);
  return backBtn('How-to guides') + `<div class="card"><h2>${esc(o.title)}</h2>
    <div class="muted small">${esc(G(o.group_id).name)}${duties.length ? ' · for ' + esc(duties.join(', ')) : ''}${o.audience == 'group' ? ' · team only' : o.audience == 'admins' ? ' · admins only' : ''}</div>
    <div class="body" style="margin-top:10px">${linkify(o.body) || '<span class="muted">Nothing written yet.</span>'}</div>
    ${files.length ? `<h3>Attached</h3>${files.map(f => `<div class="line"><div>${esc(f.name)}</div><div><button class="sm" data-a="openfile" data-p="${esc(f.path)}">Open</button>${can ? ` <button class="sm" data-a="delsopfile" data-id="${f.id}">Remove</button>` : ''}</div></div>`).join('')}` : ''}
    <p class="muted small" style="margin-bottom:0">${o.author ? 'Written by ' + esc(o.author) + '. ' : ''}Last changed ${esc(new Date(o.updated_at).toLocaleDateString('en-NZ', { day: 'numeric', month: 'short', year: 'numeric' }))}${o.updated_by ? ' by ' + esc(P(o.updated_by).name) : ''}.</p>
    ${can ? `<div class="bar"><button class="sm pri" data-a="editsop" data-id="${o.id}">Edit</button><button class="sm" data-a="attach" data-id="${o.id}">Attach a file</button><button class="sm" data-a="sopactive" data-id="${o.id}" data-on="">Remove</button></div>` : ''}</div>` }
function vSopEdit(o) { const isNew = o.id == 'new', gs = isAdmin() || office('sop_editor') ? groups() : myGroups(), on = isNew ? [] : S.sop_roles.filter(x => x.sop_id == o.id).map(x => x.role_id);
  const wide = isAdmin() || office('sop_editor');
  return backBtn('Cancel') + `<div class="card"><h2>${isNew ? 'Add a how-to' : 'Edit how-to'}</h2>
    <label for="st">Title</label><input id="st" value="${esc(o.title)}">
    <label for="sg">Group</label><select id="sg">${(wide ? [['', 'General (no group)']] : []).concat(gs.map(g => [g.id, g.name])).map(x => `<option value="${x[0]}" ${x[0] == (o.group_id || '') ? 'selected' : ''}>${esc(x[1])}</option>`).join('')}</select>
    <label for="sa">Who can read it${tip('Everyone means anyone signed in. Team only means people in that group, its leaders and admins. Admins only is for sensitive procedures.')}</label>
    <select id="sa"><option value="all" ${o.audience == 'all' ? 'selected' : ''}>Everyone</option><option value="group" ${o.audience == 'group' ? 'selected' : ''}>Team only</option>${wide ? `<option value="admins" ${o.audience == 'admins' ? 'selected' : ''}>Admins only</option>` : ''}</select>
    <label>Show it on these duties${tip('People rostered on a ticked duty get a How-to button for this guide on their Home page.')}</label>
    <div class="checks">${S.roles.filter(r => r.active && (wide || leads(r.grp))).sort(roleSort).map(r => `<label><input type="checkbox" class="sr" value="${r.id}" ${on.includes(r.id) ? 'checked' : ''}>${esc(r.label)}</label>`).join('')}</div>
    <label for="sbd">The guide${tip('Plain text. Leave a blank line between steps. Web links become tappable. You can paste straight from Word.')}</label><textarea id="sbd" rows="16">${esc(o.body)}</textarea>
    <label for="sau">Written by (optional)</label><input id="sau" value="${esc(o.author)}">
    <div class="bar"><button class="pri" data-a="savesop" data-id="${o.id}">Save</button><button data-a="back">Cancel</button></div></div>` }

// ---------- supplies and receipts ----------
function vSupplies() { const act_ = S.supplies.filter(u => u.active), low = act_.filter(u => u.low).sort((a, b) => (a.low_at || '').localeCompare(b.low_at || ''));
  const canS = u => isAdmin() || (u.group_id && leads(u.group_id)), where = u => [(L(u.location_id) || {}).name, u.buy_from ? 'buy from ' + u.buy_from : null].filter(Boolean).join(' · ');
  const buy = low.map(u => `<div class="line"><div><b>${esc(u.name)}</b><div class="muted small">${esc(where(u))}${u.low_by ? ' · flagged by ' + esc(P(u.low_by).name) : ''}</div></div><button class="sm pri" data-a="flag" data-id="${u.id}" data-low="">Restocked</button></div>`).join('');
  const secs = S.locations.concat([{ id: null, name: 'Anywhere' }]).map(l => { const items = act_.filter(u => (u.location_id || null) == l.id).sort((a, b) => (G(a.group_id).sort - G(b.group_id).sort) || a.sort - b.sort || a.name.localeCompare(b.name)); if (!items.length) return '';
    let h = '', last; for (const u of items) { if (u.group_id != last) { h += `<h3>${esc(G(u.group_id).name)}</h3>`; last = u.group_id }
      h += `<div class="line"><div>${esc(u.name)}${u.low ? '<span class="chip warn">low</span>' : ''}<div class="muted small">${esc([u.keep ? 'Keep: ' + u.keep : null, u.buy_from, u.note].filter(Boolean).join(' · '))}</div></div>
        <div style="white-space:nowrap">${u.low ? '' : `<button class="sm" data-a="flag" data-id="${u.id}" data-low="1">Running low</button>`}${canS(u) ? ` <button class="sm" data-a="editsupply" data-id="${u.id}">Edit</button>` : ''}</div></div>` }
    return `<details class="fold" ${low.length ? '' : ''}><summary>${esc(l.name)} (${items.length})</summary><div class="card">${h}</div></details>` }).join('');
  const st = r => r.status == 'reimbursed' ? '<span class="chip acc">reimbursed</span>' : r.status == 'queried' ? '<span class="chip warn">question</span>' : '<span class="chip">waiting</span>';
  const rline = (r, treas) => `<div class="line"><div><b>${money(r.amount)}</b> ${esc(r.what)}${st(r)}<div class="muted small">${treas ? esc(P(r.person_id).name) + ' · ' : ''}bought ${dstr(r.purchased_on)}${r.group_id ? ' · ' + esc(G(r.group_id).name) : ''}</div>${r.reply ? `<div class="small">Treasurer: ${esc(r.reply)}</div>` : ''}</div>
    <div style="white-space:nowrap">${r.file_path ? `<button class="sm" data-a="openfile" data-p="${esc(r.file_path)}">Photo</button> ` : ''}${treas && r.status != 'reimbursed' ? `<button class="sm pri" data-a="paid" data-id="${r.id}">Reimbursed</button> <button class="sm" data-a="query" data-id="${r.id}">Ask</button>` : ''}${!treas && r.status != 'reimbursed' ? `<button class="sm" data-a="delreceipt" data-id="${r.id}">Withdraw</button>` : ''}</div></div>`;
  const mineR = S.receipts.filter(r => me.includes(r.person_id)).sort((a, b) => b.created_at.localeCompare(a.created_at)).slice(0, 8);
  const wait = seesReceipts() ? S.receipts.filter(r => r.status != 'reimbursed').sort((a, b) => a.created_at.localeCompare(b.created_at)) : [];
  return `<div class="card"><h2>To buy${tip('Anyone can flag an item as running low. Whoever restocks it taps Restocked, then lodges the receipt below.')}</h2>${buy || '<p class="muted" style="margin:0">Nothing is flagged as running low.</p>'}</div>`
    + (seesReceipts() ? `<div class="card"><h2>Receipts to reimburse${wait.length ? ` <span class="chip warn">${money(wait.reduce((a, r) => a + Number(r.amount), 0))}</span>` : ''}</h2>${wait.map(r => rline(r, true)).join('') || '<p class="muted" style="margin:0">All reimbursed.</p>'}</div>` : '')
    + `<div class="card"><h2>My receipts${tip('Photograph the receipt and lodge it here. Only you, the treasurer and the webmaster can see it. Keep church shopping on its own receipt.')}</h2>${mineR.map(r => rline(r, false)).join('') || '<p class="muted" style="margin:0">None lodged yet.</p>'}
      <div class="bar"><button class="sm pri" data-a="newreceipt">Lodge a receipt</button></div></div>`
    + `<h3>What we keep, and where</h3>` + secs + (isLeader() ? `<div class="bar"><button class="sm" data-a="editsupply" data-id="new">Add an item</button></div>` : '') }

// ---------- more ----------
function vMore() {
  if (sub == 'songs') return backBtn('More') + vSongs(); if (sub == 'away') return backBtn('More') + vAway(); if (sub == 'people') return vPeople();
  if (sub == 'groups') return backBtn('More') + vGroups(); if (sub == 'hall') return backBtn('More') + vHall(); if (sub == 'vetting') return backBtn('More') + vVetting(); if (sub == 'settings') return backBtn('More') + vSettings();
  const item = (s, name, hint) => `<div class="line tap" data-a="go" data-v="more" data-s="${s}"><div><b>${name}</b><div class="muted small">${hint}</div></div><span class="muted">&rsaquo;</span></div>`;
  return `<div class="card">${item('songs', 'Songs', 'Choose and confirm the songs for each service')}${item('away', 'Away dates', "Dates you can't do, so you aren't rostered on")}
    ${item('people', 'People', 'Everyone on the teams, and what they can do')}${item('groups', 'Groups and duties', 'Ministries, their leaders, duties and places')}
    ${item('hall', 'Hall diary', 'Bookings and what is on where')}${isLeader() || seesVetting() ? item('vetting', 'Police vetting', "Children's workers: who is current and who is due") : ''}
    ${item('settings', 'App and sign-in', 'Install on your phone, sign out')}</div>` }

function vSongs() { const up = upcoming().filter(s => !s.group_id); if (!up.length) return '<p class="muted">No services coming up.</p>';
  if (!songSvc || !up.some(s => s.id == songSvc)) songSvc = (up.find(s => svSlots(s.id).some(x => x.role_id == 'lead' && me.includes(x.person_id))) || up[0]).id;
  const sv = up.find(s => s.id == songSvc), can = canPick(sv.id), pk = picks(sv.id), Sg = id => S.songs.find(g => g.id == id) || {};
  const mix = { modern: 0, old: 0, none: 0 }; pk.forEach(x => mix[Sg(x.song_id).era || 'none']++);
  const item = x => { const g = Sg(x.song_id), ls = lastSung(g.id, sv.date), soon = ls && days(ls, sv.date) < 29;
    return `<div class="line"><div><b>${esc(g.title)}</b> <span class="muted small">${esc(x.key || g.key || '')}</span>${g.era ? `<span class="chip">${g.era}</span>` : ''}${soon ? `<span class="chip warn">sung ${ago(ls, sv.date)}</span>` : ''}${g.sheet_url ? ` <a class="small" href="${esc(g.sheet_url)}" target="_blank" rel="noopener">music</a>` : ''}</div>
      ${can ? `<div style="white-space:nowrap"><button class="sm" data-a="mv" data-id="${x.id}" data-d="-1" aria-label="Move up">↑</button> <button class="sm" data-a="mv" data-id="${x.id}" data-d="1" aria-label="Move down">↓</button> <button class="sm" data-a="br" data-id="${x.id}">${x.bracket == 1 ? 'After break' : 'Before break'}</button> <button class="sm" data-a="unpick" data-id="${x.id}" aria-label="Remove">✕</button></div>` : ''}</div>` };
  const b1 = pk.filter(x => x.bracket == 1), b2 = pk.filter(x => x.bracket != 1);
  const chosen = pk.length ? `<h3>First bracket</h3>${b1.map(item).join('') || '<p class="muted small">None yet.</p>'}<h3>After the break</h3>${b2.map(item).join('') || '<p class="muted small">None yet.</p>'}
    <p class="small muted">Mix: ${mix.modern} modern, ${mix.old} old${mix.none ? ', ' + mix.none + ' untagged' : ''}</p>` : '<p class="muted">No songs chosen yet.</p>';
  const folder = (S.app_settings.find(x => x.key == 'music_folder_url') || {}).value;
  const taken = new Set(pk.map(x => x.song_id)), ql = q.toLowerCase();
  const list = S.songs.filter(g => g.active && !taken.has(g.id) && (!ql || g.title.toLowerCase().includes(ql))).map(g => ({ g, ls: lastSung(g.id, sv.date) }))
    .sort((a, b) => (b.g.preferred - a.g.preferred) || ((a.ls || '')).localeCompare(b.ls || '') || a.g.title.localeCompare(b.g.title))
    .map(({ g, ls }) => { const soon = ls && days(ls, sv.date) < 29; return `<div class="line"><div><b>${esc(g.title)}</b> <span class="muted small">${esc(g.key || '')}</span>${g.era ? `<span class="chip">${g.era}</span>` : ''}${g.preferred ? '' : '<span class="chip">not on preferred list</span>'}<div class="small ${soon ? '' : 'muted'}">${soon ? '<span class="chip warn" style="margin-left:0">' : ''}${ls ? 'Last sung ' + dstr(ls) + ', ' + ago(ls, sv.date) : 'Not sung lately'}${soon ? '</span>' : ''}</div></div>
      <div style="white-space:nowrap">${can ? `<button class="sm pri" data-a="pick" data-id="${g.id}">Add</button>` : ''}${isAdmin() ? ` <button class="sm" data-a="editsong" data-id="${g.id}">Edit</button>` : ''}</div></div>` }).join('');
  return `<div class="card"><label>Songs for</label><select data-c="songsvc">${up.map(s => `<option value="${s.id}" ${s.id == sv.id ? 'selected' : ''}>${dstr(s.date)}${s.title ? ' · ' + esc(s.title) : ''}</option>`).join('')}</select>
    ${sv.passage ? `<p class="muted small">${esc(sv.passage)}</p>` : ''}${chosen}
    ${can ? `<div class="bar"><button class="pri" data-a="confirm" data-id="${sv.id}" ${pk.length ? '' : 'disabled'}>${sv.songs_confirmed_at ? 'Confirm again and re-send' : 'Confirm and send to the team'}</button></div>${sv.songs_confirmed_at ? '<p class="muted small">Confirmed. Change anything and confirm again to send an updated list.</p>' : ''}` : '<p class="muted small">Only that day\'s song leader or an admin can change these.</p>'}
    ${folder ? `<p class="small"><a href="${esc(folder)}" target="_blank" rel="noopener">Open the music folder</a></p>` : ''}</div>
    <div class="card"><h2>Song list</h2><p class="muted small">Least recently sung first. Any song can be used; the preferred list is a guide.</p>
    <input placeholder="Search songs" data-c="q" value="${esc(q)}" aria-label="Search songs">${list || '<p class="muted">No songs match.</p>'}
    ${can ? `<div class="bar"><button data-a="newsong">Add a song that isn't listed</button></div>` : ''}</div>` }

function vAway() { const t = today(), who = myPeople();
  const mine = S.away.filter(a => me.includes(a.person_id) && a.to_date >= t).sort((a, b) => a.from_date.localeCompare(b.from_date));
  const others = S.away.filter(a => !me.includes(a.person_id) && a.to_date >= t).sort((a, b) => a.from_date.localeCompare(b.from_date));
  const li = (a, del) => `<div class="line"><div><b>${esc(P(a.person_id).name)}</b> ${dstr(a.from_date)}${a.to_date != a.from_date ? ' to ' + dstr(a.to_date) : ''}${a.note ? `<div class="muted small">${esc(a.note)}</div>` : ''}</div>${del ? `<button class="sm" data-a="delaway" data-id="${a.id}">Remove</button>` : ''}</div>`;
  return `<div class="card"><h2>When I'm away</h2><p class="muted small">Add dates you can't do so you aren't rostered on. No reason needed.</p>${mine.map(a => li(a, true)).join('') || '<p class="muted">No away dates.</p>'}
    <div class="bar"><button class="sm pri" data-a="addaway">Add away dates</button></div></div>
    <div class="card"><h2>Others away</h2>${others.map(a => li(a, isAdmin())).join('') || '<p class="muted">Nobody else has away dates coming up.</p>'}</div>` }

function vPeople() {
  if (ed && ed.t == 'person') return vPerson(ed.id == 'new' ? { id: 'new', name: '', level: 'member', active: true } : S.people.find(p => p.id == ed.id));
  const ql = q.toLowerCase(), ppl = S.people.filter(p => !ql || p.name.toLowerCase().includes(ql)).sort((a, b) => (b.active - a.active) || a.name.localeCompare(b.name)), showVet = isLeader() || seesVetting();
  const folder = (S.app_settings.find(x => x.key == 'music_folder_url') || {}).value || '';
  return backBtn('More') + `<input placeholder="Search people" data-c="q" value="${esc(q)}" aria-label="Search people">${isLeader() ? `<div class="bar"><button class="sm pri" data-a="person" data-id="new">Add a person</button></div>` : ''}<div class="card">${ppl.map(p => { const em = S.person_emails.filter(e => e.person_id == p.id).map(e => e.email);
    const rl = S.person_roles.filter(x => x.person_id == p.id).map(x => R(x.role_id)).filter(r => r.grp).sort(roleSort).map(r => r.label).join(', ');
    const ld = S.group_leaders.filter(l => l.person_id == p.id).map(l => `<span class="chip acc">leads ${esc(G(l.group_id).name)}</span>`).join(''), of = S.offices.filter(o => o.person_id == p.id).map(o => `<span class="chip acc">${esc((OFFICES.find(x => x[0] == o.office) || [])[1])}</span>`).join('');
    const kid = showVet && S.person_roles.some(x => x.person_id == p.id && R(x.role_id).needs_vetting);
    return `<div class="line"><div><b>${esc(p.name)}</b>${p.level != 'member' ? `<span class="chip acc">${p.level}</span>` : ''}${ld}${of}${p.active ? '' : '<span class="chip">left</span>'}${em.length || !p.active ? '' : '<span class="chip warn">no login</span>'}${kid ? vetChip(p.id) : ''}
      <div class="muted small">${em.map(e => `<a href="mailto:${esc(e)}">${esc(e)}</a>`).join(', ')}${p.phone ? (em.length ? ' · ' : '') + esc(p.phone) : ''}</div><div class="muted small">${esc(rl)}</div></div>
      ${(isAdmin() && (p.level != 'webmaster' || isWeb())) || (!isAdmin() && isLeader() && p.active) ? `<button class="sm" data-a="person" data-id="${p.id}">Edit</button>` : ''}</div>` }).join('') || '<p class="muted" style="margin:0">Nobody matches.</p>'}</div>`
    + (isAdmin() ? `<div class="card"><h2>Music folder</h2><p class="muted small">The link to the team's music folder. It goes in the song list email.</p><input id="mf" value="${esc(folder)}" placeholder="https://drive.google.com/..."><div class="bar"><button data-a="savefolder">Save link</button></div></div>` : '') }
function vPerson(p) { const isNew = p.id == 'new', adm = isAdmin(), em = isNew ? [] : S.person_emails.filter(e => e.person_id == p.id).map(e => e.email), has = r => !isNew && S.person_roles.some(x => x.person_id == p.id && x.role_id == r);
  const gsec = groups().map(g => { const rs = rolesOf(g.id).filter(r => leads(r.grp)); return rs.length ? `<h3>${esc(g.name)}</h3><div class="checks">${rs.map(r => `<label><input type="checkbox" class="pr" value="${r.id}" ${has(r.id) ? 'checked' : ''}>${esc(r.label)}</label>`).join('')}</div>` : '' }).join('');
  const leadsOf = isNew ? [] : S.group_leaders.filter(l => l.person_id == p.id).map(l => l.group_id), offs = isNew ? [] : S.offices.filter(o => o.person_id == p.id).map(o => o.office);
  return backBtn('People') + `<div class="card"><h2>${isNew ? 'Add a person' : esc(p.name)}</h2>
    ${adm || isNew ? `<label for="pn">Name</label><input id="pn" value="${esc(p.name)}">` : ''}
    ${adm ? `<label for="pe">Email (their login). Separate two addresses with a comma.</label><input id="pe" value="${esc(em.join(', '))}" inputmode="email">` : isNew ? '<p class="muted small">An admin adds their login email afterwards.</p>' : ''}
    ${adm || isNew ? `<label for="pp">Phone (optional)</label><input id="pp" value="${esc(p.phone)}">` : ''}
    <label>What they can do${tip('Tick the duties this person is usually able to do. They are offered first when rostering, and are the ones asked when someone needs cover.')}</label>${gsec}
    ${adm ? `<label>Leads these groups${tip('A leader rosters their own group, adds its dates and duties, and writes its how-to guides.')}</label><div class="checks">${groups().map(g => `<label><input type="checkbox" class="pl2" value="${g.id}" ${leadsOf.includes(g.id) ? 'checked' : ''}>${esc(g.name)}</label>`).join('')}</div>
      <label>Church jobs</label><div class="checks">${OFFICES.map(o => `<label title="${esc(o[2])}"><input type="checkbox" class="po" value="${o[0]}" ${offs.includes(o[0]) ? 'checked' : ''} ${o[0] == 'vetting_agent' && !isWeb() ? 'disabled' : ''}>${o[1]}</label>`).join('')}</div>
      <label for="pl">Access</label><select id="pl"><option value="member" ${p.level == 'member' ? 'selected' : ''}>Team member</option><option value="admin" ${p.level == 'admin' ? 'selected' : ''}>Admin (runs every roster, people and groups)</option>${isWeb() ? `<option value="webmaster" ${p.level == 'webmaster' ? 'selected' : ''}>Webmaster</option>` : ''}</select>
      ${isNew ? '' : `<label for="pa">Still with us</label><select id="pa"><option value="1" ${p.active ? 'selected' : ''}>Yes</option><option value="0" ${p.active ? '' : 'selected'}>Has left (login off, history kept)</option></select>`}` : ''}
    <div class="bar"><button class="pri" data-a="saveperson" data-id="${p.id}">Save</button><button data-a="back">Cancel</button></div></div>` }

function vGroups() { const adm = isAdmin();
  const card = g => { const ld = S.group_leaders.filter(l => l.group_id == g.id).map(l => P(l.person_id).name), rs = rolesOf(g.id, true), can = leads(g.id);
    return `<div class="card"><h2>${esc(g.name)}${g.on_sunday ? '<span class="chip">on Sundays</span>' : '<span class="chip">own dates</span>'}${g.active ? '' : '<span class="chip warn">removed</span>'}</h2>
      ${g.blurb ? `<div class="muted small">${esc(g.blurb)}</div>` : ''}<div class="small">${ld.length ? 'Led by ' + esc(ld.join(' and ')) : '<span class="chip warn" style="margin-left:0">no leader yet</span>'}</div>
      ${rs.map(r => `<div class="line"><div>${esc(r.label)}${r.needs_vetting ? '<span class="chip">vetted only</span>' : ''}${r.active ? '' : '<span class="chip warn">removed</span>'}<span class="muted small"> ${(n => n + (n == 1 ? ' person' : ' people'))(S.person_roles.filter(x => x.role_id == r.id && P(x.person_id).active).length)}</span></div>${can ? `<button class="sm" data-a="editduty" data-id="${r.id}">Edit</button>` : ''}</div>`).join('') || '<p class="muted small">No duties yet.</p>'}
      ${can ? `<div class="bar"><button class="sm" data-a="editduty" data-id="new" data-g="${g.id}">Add a duty</button>${adm ? `<button class="sm" data-a="editgroup" data-id="${g.id}">Edit group</button>` : ''}</div>` : ''}</div>` };
  const gone = groups(true).filter(g => !g.active);
  return (adm ? `<div class="bar" style="margin-top:0"><button class="sm pri" data-a="editgroup" data-id="new">Add a group</button></div>` : '') + groups().map(card).join('')
    + (gone.length ? `<details class="fold"><summary>Removed groups (${gone.length})</summary>${gone.map(card).join('')}</details>` : '')
    + `<div class="card"><h2>Places</h2>${S.locations.map(l => `<div class="line"><div>${esc(l.name)}${l.active ? '' : '<span class="chip warn">removed</span>'}<div class="muted small">${esc(l.address || '')}</div></div>${adm ? `<button class="sm" data-a="editplace" data-id="${l.id}">Edit</button>` : ''}</div>`).join('')}${adm ? `<div class="bar"><button class="sm" data-a="editplace" data-id="new">Add a place</button></div>` : ''}</div>` }

function vHall() { const t = today(), run = runsBookings();
  const rows = [...S.bookings.filter(b => b.date >= t).map(b => ({ date: b.date, st: b.start_time, b })), ...S.services.filter(s => s.date >= t && s.location_id).map(s => ({ date: s.date, st: s.start_time, s }))].sort((a, b) => a.date.localeCompare(b.date) || (a.st || '').localeCompare(b.st || ''));
  let h = '', last; for (const x of rows) { if (x.date != last) { h += `<h3>${dstr(x.date)}</h3>`; last = x.date }
    if (x.b) { const b = x.b; h += `<div class="line"><div><b>${esc(b.title)}</b><div class="muted small">${esc([span(b.start_time, b.end_time) || 'All day', (L(b.location_id) || {}).name].filter(Boolean).join(' · '))}</div>${run && (b.contact || b.notes) ? `<div class="muted small">${esc([b.contact, b.notes].filter(Boolean).join(' · '))}</div>` : ''}</div>${run ? `<button class="sm" data-a="editbooking" data-id="${b.id}">Edit</button>` : ''}</div>` }
    else h += `<div class="line"><div class="muted">${esc(evName(x.s))}<div class="small">${esc([span(x.s.start_time, x.s.end_time), (L(x.s.location_id) || {}).name].filter(Boolean).join(' · '))}</div></div><span class="chip">roster</span></div>` }
  return `<div class="card"><h2>Hall diary${tip('Bookings are added by an admin or whoever looks after hall bookings. Rostered services and duties with a place set show here too, in grey.')}</h2>${h || '<p class="muted" style="margin:0">Nothing booked.</p>'}
    ${run ? `<div class="bar"><button class="sm pri" data-a="editbooking" data-id="new">Add a booking</button></div>` : ''}</div>` }

function vVetting() { const agent = seesVetting(), kp = kidsPeople();
  const team = `<div class="card"><h2>Children's workers${tip('Everyone ticked for a duty marked "vetted only". Church policy is police vetting at least every three years. Nobody can be rostered on a vetted duty without current vetting.')}</h2>${kp.map(p => `<div class="line"><div>${esc(p.name)}</div>${vetChip(p.id)}</div>`).join('') || '<p class="muted" style="margin:0">Nobody is ticked for a vetted duty yet.</p>'}</div>`;
  if (!agent) return team + '<p class="muted small">Vetting dates are kept by the vetting agent. Talk to them if someone here needs renewing.</p>';
  const first = n => n.trim().split(/\s+/)[0].toLowerCase(), ex = v => v.processed_on ? addDays(v.processed_on, 1096) : null;
  const un = S.vetting.filter(v => !v.person_id).sort((a, b) => a.name.localeCompare(b.name)), li = S.vetting.filter(v => v.person_id).sort((a, b) => (ex(a) || '').localeCompare(ex(b) || ''));
  const opt = v => { const f = first(v.name), ppl = actives(), near = ppl.filter(p => first(p.name) == f); return [...near, ...ppl.filter(p => !near.includes(p))].map(p => `<option value="${p.id}">${esc(p.name)}${near.includes(p) ? ' (same first name)' : ''}</option>`).join('') };
  const when = v => v.processed_on ? `vetted ${esc(new Date(v.processed_on + 'T12:00:00Z').toLocaleDateString('en-NZ', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' }))}, lasts to ${esc(new Date(ex(v) + 'T12:00:00Z').toLocaleDateString('en-NZ', { month: 'short', year: 'numeric', timeZone: 'UTC' }))}` : 'no date';
  return team + (un.length ? `<div class="card"><h2>Not linked to a person yet${tip('These came from the vetting list by name. Link each one to the right person so the roster knows their vetting. If the person is not in People yet, add them there first.')}</h2>
      ${un.map(v => `<div class="line"><div><b>${esc(v.name)}</b><div class="muted small">${when(v)}${v.note ? ' · ' + esc(v.note) : ''}</div></div><div style="white-space:nowrap"><select data-c="vetlink" data-id="${v.id}" style="width:120px" aria-label="Link ${esc(v.name)} to a person"><option value="">Link to...</option>${opt(v)}</select> <button class="sm" data-a="editvet" data-id="${v.id}">Edit</button></div></div>`).join('')}</div>` : '')
    + `<div class="card"><h2>Vetting records</h2>${li.map(v => `<div class="line"><div><b>${esc(P(v.person_id).name)}</b>${vetChip(v.person_id)}<div class="muted small">${esc(v.name)} · ${when(v)}${v.note ? ' · ' + esc(v.note) : ''}</div></div><button class="sm" data-a="editvet" data-id="${v.id}">Edit</button></div>`).join('') || '<p class="muted" style="margin:0">No linked records yet.</p>'}
      <div class="bar"><button class="sm pri" data-a="editvet" data-id="new">Add a vetting record</button></div></div>` }

function vSettings() { const standalone = matchMedia('(display-mode: standalone)').matches || navigator.standalone;
  return `<div class="card"><h2>Install on your phone or computer</h2>${standalone ? '<p class="muted">You are using the installed app.</p>' : `
    ${installEvt ? '<div class="bar" style="margin-top:0"><button class="pri" data-a="install">Install the app</button></div>' : ''}
    <p class="small"><b>iPhone or iPad:</b> open this page in Safari, tap the Share button, then "Add to Home Screen".</p>
    <p class="small"><b>Android:</b> open this page in Chrome, tap the three dots, then "Install app" or "Add to Home screen".</p>
    <p class="small" style="margin-bottom:0"><b>Computer:</b> in Chrome or Edge, click the install icon at the right of the address bar.</p>`}</div>
    <div class="card"><h2>Signed in</h2><p class="muted">${DEMO ? 'Demo mode.' : esc(myPeople().map(p => p.name).join(' and '))}</p>${DEMO ? '' : '<div class="bar"><button data-a="signout">Sign out</button></div>'}
    <p class="muted small" style="margin-bottom:0">${esc(C.name)} app, version ${esc(C.version)}</p></div>` }

// ---------- actions ----------
async function renumber(list) { let i = { 1: 0, 2: 0 }; for (const x of list) { const pos = ++i[x.bracket == 1 ? 1 : 2]; if (x.position != pos) await api.upd('service_songs', { id: x.id }, { position: pos }) } }
async function setLinks(table, match, key, have, want) { for (const x of have) if (!want.includes(x)) await api.del(table, { ...match, [key]: x }); for (const x of want) if (!have.includes(x)) await api.ins(table, { ...match, [key]: x }) }
const A = {
  tab(e) { view = e.dataset.v; sub = null; ed = null; q = ''; render(); scrollTo(0, 0) },
  go(e) { view = e.dataset.v; sub = e.dataset.s || null; ed = null; q = ''; render(); scrollTo(0, 0) },
  back() { if (ed) ed = ed.t == 'sopedit' && ed.id != 'new' ? { t: 'sop', id: ed.id } : null; else sub = null; q = ''; render(); scrollTo(0, 0) },
  reload() { refresh() },
  filt(e) { filt = e.dataset.g; render() },
  async signout() { await sb.auth.signOut(); session = null; try { localStorage.removeItem(snapKey) } catch (x) { } render() },
  async signin() { const em = $('#em').value.trim().toLowerCase(); if (!/^\S+@\S+\.\S+$/.test(em)) { $('#sim').textContent = 'Enter your email address first.'; return }
    $('#sim').textContent = 'Sending...'; try { const r = await fetch(C.sbUrl + '/functions/v1/' + C.mailFn, { method: 'POST', headers: { 'content-type': 'application/json', apikey: C.sbKey }, body: JSON.stringify({ action: 'signin', email: em, site: location.origin + location.pathname.replace(/[^/]*$/, '') }) });
      const j = await r.json().catch(() => ({})); $('#sim').textContent = j.message || 'If that address is on the church list, a sign-in link is on its way. It can take a minute.' } catch (x) { $('#sim').textContent = 'Could not send just now. Try again shortly.' } },
  async verify(e) { const r = await sb.auth.verifyOtp({ token_hash: e.dataset.t, type: 'magiclink' }); history.replaceState(null, '', location.pathname);
    if (r.error) { toast('That link has expired or was already used. Ask for a new one.'); render(); return } session = r.data.session; refresh() },
  async install() { if (!installEvt) return; installEvt.prompt(); await installEvt.userChoice.catch(() => { }); installEvt = null; render() },
  noinstall() { try { localStorage.setItem('cs_noinstall', '1') } catch (x) { } render() },

  async cant(e) { const r = await sheet({ title: "Can't make it?", text: 'The people who usually do this duty will be asked to cover. First in gets it.', ok: 'Ask for cover', fields: [{ k: 'note', label: 'Note for the team (optional)' }] }); if (!r) return;
    act(() => api.rpc('request_cover', { p_slot: e.dataset.id, p_note: r.note }), 'Thanks. The team has been asked for cover.') },
  take(e) { act(() => api.rpc('take_cover', { p_swap: e.dataset.id, p_as: e.dataset.as }), "You're on. Thank you!") },
  cancelcover(e) { act(() => api.rpc('cancel_cover', { p_swap: e.dataset.id }), 'Request cancelled.') },
  choose(e) { songSvc = e.dataset.id; view = 'more'; sub = 'songs'; ed = null; q = ''; render(); scrollTo(0, 0) },
  edit(e) { ed = { t: 'ev', id: e.dataset.id }; render(); scrollTo(0, 0) },
  newsv(e) { const up = S.services.filter(s => s.kind == 'sunday').map(s => s.date).sort().pop() || today(), date = e.dataset.k == 'sunday' ? addDays(up, 7) : today();
    act(async () => { const r = await api.ins('services', { date, kind: e.dataset.k, title: e.dataset.k == 'special' ? 'Special service' : null }); ed = { t: 'ev', id: r.id } }) },
  async adddates() { const gs = myGroups().filter(g => !g.on_sunday || isAdmin());
    const r = await sheet({ title: 'Add dates for a group', ok: 'Add', fields: [{ k: 'group_id', label: 'Group', type: 'select', options: grpOpts(gs), value: gs.some(g => g.id == filt) ? filt : (gs.find(g => !g.on_sunday) || gs[0]).id },
      { k: 'title', label: 'What is it called?', placeholder: 'For example: Weekly clean' }, { k: 'date', label: 'First date', type: 'date', req: true, value: today() },
      { k: 'n', label: 'Repeat', type: 'select', options: [[1, 'Just this date'], [4, 'Weekly for 4 weeks'], [8, 'Weekly for 8 weeks'], [13, 'Weekly for 13 weeks (a term)'], [26, 'Weekly for 26 weeks']], value: 1 },
      { k: 'start_time', label: 'Starts (optional)', type: 'time' }, { k: 'end_time', label: 'Ends (optional)', type: 'time' }, { k: 'location_id', label: 'Place', type: 'select', options: locOpts() }] }); if (!r) return;
    act(async () => { for (let i = 0; i < +r.n; i++) await api.ins('services', { date: addDays(r.date, 7 * i), kind: 'special', title: r.title || null, group_id: r.group_id, location_id: r.location_id || null, start_time: r.start_time || null, end_time: r.end_time || null }); filt = r.group_id }, +r.n > 1 ? r.n + ' dates added.' : 'Date added.') },
  async delsv(e) { if (await sure('Delete this date?', 'Everyone rostered on it comes off too.', 'Delete')) act(async () => { await api.del('services', { id: e.dataset.id }); ed = null }, 'Deleted.') },
  unslot(e) { act(() => api.del('slots', { id: e.dataset.id })) },

  sop(e) { view = 'sops'; sub = null; ed = { t: 'sop', id: e.dataset.id }; render(); scrollTo(0, 0) },
  newsop() { ed = { t: 'sopedit', id: 'new', g: filt != 'all' ? filt : null }; render(); scrollTo(0, 0) },
  editsop(e) { ed = { t: 'sopedit', id: e.dataset.id }; render(); scrollTo(0, 0) },
  savesop(e) { const id = e.dataset.id, title = $('#st').value.trim(), want = [...document.querySelectorAll('.sr:checked')].map(c => c.value); if (!title) { toast('Give the guide a title first.'); return }
    const row = { title, body: $('#sbd').value.replace(/\r\n/g, '\n').trim(), group_id: $('#sg').value || null, audience: $('#sa').value, author: $('#sau').value.trim() || null, updated_at: new Date().toISOString(), updated_by: me[0] };
    if (row.audience == 'group' && !row.group_id) { toast('Choose a group for a team-only guide.'); return }
    act(async () => { let sid = id; if (id == 'new') sid = (await api.ins('sops', row)).id; else await api.upd('sops', { id }, row);
      await setLinks('sop_roles', { sop_id: sid }, 'role_id', id == 'new' ? [] : S.sop_roles.filter(x => x.sop_id == sid).map(x => x.role_id), want); ed = { t: 'sop', id: sid } }, 'Saved.') },
  async sopactive(e) { const on = !!e.dataset.on; if (!on && !await sure('Remove this guide?', 'It is hidden from the team but kept, and can be put back from the bottom of the How-to page.')) return;
    act(async () => { await api.upd('sops', { id: e.dataset.id }, { active: on }); if (!on) ed = null }, on ? 'Put back.' : 'Removed.') },
  async attach(e) { const r = await sheet({ title: 'Attach a file', text: 'A photo, PDF or Word document, up to 10 MB.', ok: 'Attach', fields: [{ k: 'file', label: 'File', type: 'file', req: true, accept: 'image/*,application/pdf,.doc,.docx,.txt' }] }); if (!r) return;
    act(async () => { const path = await putFile('sop', r.file); await api.ins('sop_files', { sop_id: e.dataset.id, path, name: r.file.name }) }, 'Attached.') },
  async delsopfile(e) { if (await sure('Remove this attachment?', '')) act(() => api.del('sop_files', { id: e.dataset.id }), 'Removed.') },
  async openfile(e) { try { const u = await api.fileUrl(e.dataset.p); if (u) window.open(u, '_blank', 'noopener'); else toast('Files do not open in the demo.') } catch (x) { toast(x.message || 'Could not open that file.') } },

  flag(e) { const low = !!e.dataset.low; act(() => api.rpc('flag_supply', { p_id: e.dataset.id, p_low: low }), low ? 'Flagged. It is on the To buy list.' : 'Marked as restocked.') },
  async editsupply(e) { const isNew = e.dataset.id == 'new', u = isNew ? {} : S.supplies.find(x => x.id == e.dataset.id), gs = myGroups();
    const r = await sheet({ title: isNew ? 'Add an item' : 'Edit item', fields: [{ k: 'name', label: 'Item', req: true, value: u.name }, { k: 'group_id', label: 'Group', type: 'select', options: grpOpts(gs), value: u.group_id },
      { k: 'location_id', label: 'Kept at', type: 'select', options: locOpts(), value: u.location_id }, { k: 'buy_from', label: 'Where to buy it (optional)', value: u.buy_from }, { k: 'keep', label: 'How much to keep on hand (optional)', value: u.keep },
      { k: 'note', label: 'Note, such as which cupboard (optional)', value: u.note }, ...(isNew ? [] : [{ k: 'gone', label: 'Remove this item from the list', type: 'check' }])] }); if (!r) return;
    const row = { name: r.name, group_id: r.group_id || null, location_id: r.location_id || null, buy_from: r.buy_from || null, keep: r.keep || null, note: r.note || null };
    act(() => isNew ? api.ins('supplies', row) : api.upd('supplies', { id: u.id }, r.gone ? { active: false, low: false } : row), r.gone ? 'Removed.' : 'Saved.') },
  async newreceipt() { const who = myPeople();
    const r = await sheet({ title: 'Lodge a receipt', ok: 'Lodge', fields: [...(who.length > 1 ? [{ k: 'person_id', label: 'Who paid', type: 'select', options: who.map(p => [p.id, p.name]) }] : []),
      { k: 'amount', label: 'Amount ($)', type: 'number', step: '0.01', min: 0, inputmode: 'decimal', req: true }, { k: 'what', label: 'What was it for?', req: true, placeholder: 'For example: morning tea biscuits' },
      { k: 'purchased_on', label: 'Date bought', type: 'date', value: today(), req: true }, { k: 'group_id', label: 'For which group (optional)', type: 'select', options: grpOpts(groups(), 'Not sure') },
      { k: 'file', label: 'Photo of the receipt', type: 'file' }], check: o => !(+o.amount > 0) ? 'Enter the amount, such as 12.50.' : o.purchased_on > today() ? 'That date is in the future.' : '' }); if (!r) return;
    act(async () => { const path = r.file ? await putFile('receipt', r.file) : null;
      await api.ins('receipts', { person_id: r.person_id || me[0], amount: +(+r.amount).toFixed(2), what: r.what, purchased_on: r.purchased_on, group_id: r.group_id || null, file_path: path, file_name: r.file ? r.file.name : null, status: 'submitted', created_at: new Date().toISOString() }) }, 'Lodged. The treasurer will see it.') },
  async paid(e) { const x = S.receipts.find(r => r.id == e.dataset.id); if (await sure('Mark as reimbursed?', money(x.amount) + ' to ' + P(x.person_id).name + ' for ' + x.what + '.', 'Reimbursed', false)) act(() => api.upd('receipts', { id: x.id }, { status: 'reimbursed', paid_at: new Date().toISOString(), paid_by: me[0] }), 'Marked as reimbursed.') },
  async query(e) { const x = S.receipts.find(r => r.id == e.dataset.id), r = await sheet({ title: 'Ask about this receipt', text: P(x.person_id).name + ' will see your question beside their receipt.', ok: 'Send', fields: [{ k: 'reply', label: 'Your question', type: 'textarea', req: true, value: x.reply }] }); if (r) act(() => api.upd('receipts', { id: x.id }, { status: 'queried', reply: r.reply }), 'Sent.') },
  async delreceipt(e) { if (await sure('Withdraw this receipt?', 'It will be deleted.', 'Withdraw')) act(() => api.del('receipts', { id: e.dataset.id }), 'Withdrawn.') },

  pick(e) { const pk = picks(songSvc), br = pk.filter(x => x.bracket == 1).length >= 4 ? 2 : 1; act(async () => { await api.ins('service_songs', { service_id: songSvc, song_id: e.dataset.id, bracket: br, position: pk.filter(x => (x.bracket == 1 ? 1 : 2) == br).length + 1 }) }) },
  unpick(e) { act(async () => { await api.del('service_songs', { id: e.dataset.id }); await renumber(picks(songSvc).filter(x => x.id != e.dataset.id)) }) },
  mv(e) { const x = S.service_songs.find(r => r.id == e.dataset.id), grp = picks(songSvc).filter(r => (r.bracket == 1) == (x.bracket == 1)), i = grp.indexOf(x), j = i + +e.dataset.d; if (j < 0 || j >= grp.length) return;
    act(async () => { await api.upd('service_songs', { id: x.id }, { position: grp[j].position }); await api.upd('service_songs', { id: grp[j].id }, { position: x.position }) }) },
  br(e) { const x = S.service_songs.find(r => r.id == e.dataset.id), nb = x.bracket == 1 ? 2 : 1; act(() => api.upd('service_songs', { id: x.id }, { bracket: nb, position: picks(songSvc).filter(r => (r.bracket == 1 ? 1 : 2) == nb).length + 1 })) },
  confirm(e) { act(() => api.rpc('confirm_songs', { p_service: e.dataset.id }), 'Songs confirmed.') },
  async newsong() { const r = await sheet({ title: "Add a song that isn't listed", ok: 'Add', fields: [{ k: 'title', label: 'Song title', req: true }, { k: 'key', label: 'Key (optional)' }] }); if (!r) return;
    act(async () => { const g = await api.ins('songs', { title: r.title, key: r.key || null, preferred: false, active: true, era: null, sheet_url: null }); await api.ins('service_songs', { service_id: songSvc, song_id: g.id, bracket: 1, position: picks(songSvc).filter(x => x.bracket == 1).length + 1 }) }, 'Song added.') },
  async editsong(e) { const g = S.songs.find(x => x.id == e.dataset.id);
    const r = await sheet({ title: g.title, fields: [{ k: 'key', label: 'Key', value: g.key }, { k: 'era', label: 'Modern or old', type: 'select', options: [['', 'Not tagged'], ['modern', 'Modern'], ['old', 'Old']], value: g.era },
      { k: 'sheet_url', label: 'Link to the music (optional)', type: 'url', value: g.sheet_url }, { k: 'preferred', label: 'On the preferred list', type: 'check', value: g.preferred }, { k: 'gone', label: 'Retire this song from the list', type: 'check' }],
      check: o => o.sheet_url && !/^https:\/\//.test(o.sheet_url) ? 'The link should start with https://' : '' }); if (!r) return;
    act(() => api.upd('songs', { id: g.id }, { key: r.key || null, era: r.era || null, sheet_url: r.sheet_url || null, preferred: r.preferred, active: !r.gone }), 'Song updated.') },
  async addaway() { const who = isAdmin() ? actives() : myPeople();
    const r = await sheet({ title: 'Add away dates', ok: 'Add', fields: [...(who.length > 1 ? [{ k: 'person_id', label: 'Who', type: 'select', options: who.map(p => [p.id, p.name]), value: me[0] }] : []),
      { k: 'f', label: 'From', type: 'date', req: true }, { k: 't', label: 'To (leave blank for one day)', type: 'date' }, { k: 'note', label: 'Note (optional)' }], check: o => o.t && o.t < o.f ? 'The end date is before the start date.' : '' }); if (!r) return;
    act(() => api.ins('away', { person_id: r.person_id || me[0], from_date: r.f, to_date: r.t || r.f, note: r.note || null }), 'Away dates added.') },
  delaway(e) { act(() => api.del('away', { id: e.dataset.id })) },
  person(e) { ed = { t: 'person', id: e.dataset.id }; render(); scrollTo(0, 0) },
  saveperson(e) { const id = e.dataset.id, isNew = id == 'new', adm = isAdmin(), name = $('#pn') ? $('#pn').value.trim() : null, roles = [...document.querySelectorAll('.pr:checked')].map(c => c.value);
    const emails = adm ? [...new Set($('#pe').value.toLowerCase().split(/[,\s]+/).filter(Boolean))] : [];
    if ((adm || isNew) && !name) { toast('Add a name first.'); return } if (emails.some(x => !/^\S+@\S+\.\S+$/.test(x))) { toast('One of those email addresses does not look right.'); return }
    act(async () => { let pid = id;
      if (adm) { const active = $('#pa') ? $('#pa').value == '1' : true, row = { name, phone: $('#pp').value.trim() || null, level: $('#pl').value, active, left_on: active ? null : today() };
        if (isNew) pid = (await api.ins('people', row)).id; else await api.upd('people', { id }, row);
        await setLinks('person_emails', { person_id: pid }, 'email', S.person_emails.filter(x => x.person_id == pid).map(x => x.email), emails);
        await setLinks('group_leaders', { person_id: pid }, 'group_id', S.group_leaders.filter(x => x.person_id == pid).map(x => x.group_id), [...document.querySelectorAll('.pl2:checked')].map(c => c.value));
        await setLinks('offices', { person_id: pid }, 'office', S.offices.filter(x => x.person_id == pid).map(x => x.office), [...document.querySelectorAll('.po:checked')].map(c => c.value)) }
      else if (isNew) pid = (await api.ins('people', { name, phone: $('#pp').value.trim() || null, level: 'member', active: true })).id;
      const mine = r => leads(R(r).grp); await setLinks('person_roles', { person_id: pid }, 'role_id', S.person_roles.filter(x => x.person_id == pid && mine(x.role_id)).map(x => x.role_id), roles); ed = null }, 'Saved.') },
  savefolder() { const v = $('#mf').value.trim(); if (v && !/^https:\/\//.test(v)) { toast('The link should start with https://'); return }
    act(async () => { if (S.app_settings.some(x => x.key == 'music_folder_url')) await api.upd('app_settings', { key: 'music_folder_url' }, { value: v || null }); else await api.ins('app_settings', { key: 'music_folder_url', value: v || null }) }, 'Link saved.') },

  async editgroup(e) { const isNew = e.dataset.id == 'new', g = isNew ? { sort: 100, active: true } : G(e.dataset.id), ld = isNew ? [] : S.group_leaders.filter(l => l.group_id == g.id).map(l => l.person_id);
    const r = await sheet({ title: isNew ? 'Add a group' : 'Edit ' + g.name, fields: [{ k: 'name', label: 'Name', req: true, value: g.name }, { k: 'blurb', label: 'One line about it (optional)', value: g.blurb },
      { k: 'on_sunday', label: 'Its duties are part of the Sunday service', type: 'check', value: g.on_sunday, tip: 'Ticked: its duties appear on every Sunday to be filled. Unticked: the group has its own dates, such as a cleaning week or an outreach day.' },
      { k: 'leaders', label: 'Leaders', type: 'checks', options: actives().map(p => [p.id, p.name]), value: ld }, { k: 'sort', label: 'Order in lists (lower comes first)', type: 'number', value: g.sort },
      ...(isNew ? [] : [{ k: 'active', label: 'In use (untick to remove the group; its history is kept)', type: 'check', value: g.active }])] }); if (!r) return;
    act(async () => { const row = { name: r.name, blurb: r.blurb || null, on_sunday: r.on_sunday, sort: +r.sort || 100 }; let gid = g.id;
      if (isNew) { gid = 'g_' + rid(); await api.ins('groups', { id: gid, ...row, active: true }) } else await api.upd('groups', { id: gid }, { ...row, active: r.active });
      await setLinks('group_leaders', { group_id: gid }, 'person_id', ld, r.leaders) }, 'Saved.') },
  async editduty(e) { const isNew = e.dataset.id == 'new', d = isNew ? { grp: e.dataset.g, sort: 50, active: true } : R(e.dataset.id);
    const r = await sheet({ title: isNew ? 'Add a duty to ' + G(d.grp).name : 'Edit ' + d.label, fields: [{ k: 'label', label: 'Duty', req: true, value: d.label },
      { k: 'needs_vetting', label: 'Vetted people only', type: 'check', value: d.needs_vetting, tip: 'For duties with children. Only people with current police vetting can be rostered on. Only an admin can untick this later.' },
      { k: 'sort', label: 'Order in lists (lower comes first)', type: 'number', value: d.sort }, ...(isNew ? [] : [{ k: 'active', label: 'In use (untick to remove the duty; its history is kept)', type: 'check', value: d.active }])] }); if (!r) return;
    const row = { label: r.label, needs_vetting: r.needs_vetting, sort: +r.sort || 50 };
    act(() => isNew ? api.ins('roles', { id: 'r_' + rid(), grp: d.grp, ...row, active: true }) : api.upd('roles', { id: d.id }, { ...row, active: r.active }), 'Saved.') },
  async editplace(e) { const isNew = e.dataset.id == 'new', l = isNew ? { active: true } : L(e.dataset.id);
    const r = await sheet({ title: isNew ? 'Add a place' : 'Edit ' + l.name, fields: [{ k: 'name', label: 'Name', req: true, value: l.name }, { k: 'address', label: 'Address (optional)', value: l.address }, ...(isNew ? [] : [{ k: 'active', label: 'In use', type: 'check', value: l.active }])] }); if (!r) return;
    act(() => isNew ? api.ins('locations', { name: r.name, address: r.address || null, active: true }) : api.upd('locations', { id: l.id }, { name: r.name, address: r.address || null, active: r.active }), 'Saved.') },
  async editbooking(e) { const isNew = e.dataset.id == 'new', b = isNew ? {} : S.bookings.find(x => x.id == e.dataset.id), hall = S.locations.find(l => l.active && /hall/i.test(l.name));
    const r = await sheet({ title: isNew ? 'Add a booking' : 'Edit booking', fields: [{ k: 'title', label: 'What is it?', req: true, value: b.title, placeholder: 'For example: Private hire, birthday party' },
      { k: 'location_id', label: 'Place', type: 'select', options: S.locations.filter(l => l.active).map(l => [l.id, l.name]), value: b.location_id || (hall || {}).id }, { k: 'date', label: 'Date', type: 'date', req: true, value: b.date },
      { k: 'start_time', label: 'Starts (leave blank for all day)', type: 'time', value: (b.start_time || '').slice(0, 5) }, { k: 'end_time', label: 'Ends', type: 'time', value: (b.end_time || '').slice(0, 5) },
      { k: 'contact', label: 'Contact name and phone (only bookers see this)', value: b.contact }, { k: 'notes', label: 'Notes (optional)', value: b.notes }, ...(isNew ? [] : [{ k: 'gone', label: 'Cancel this booking', type: 'check' }])],
      check: o => o.start_time && o.end_time && o.end_time <= o.start_time ? 'The end time is before the start time.' : '' }); if (!r) return;
    const row = { title: r.title, location_id: r.location_id, date: r.date, start_time: r.start_time || null, end_time: r.end_time || null, contact: r.contact || null, notes: r.notes || null };
    const clash = !r.gone && S.bookings.find(x => x.id != b.id && x.location_id == row.location_id && x.date == row.date && (!x.start_time || !row.start_time || ((x.end_time || '24') > row.start_time && (row.end_time || '24') > x.start_time.slice(0, 5))));
    if (clash && !await sure('That overlaps another booking', '"' + clash.title + '" is in the same place on ' + dstr(clash.date) + (clash.start_time ? ', ' + span(clash.start_time, clash.end_time) : ', all day') + '. Save anyway?', 'Save anyway', false)) return;
    act(() => r.gone ? api.del('bookings', { id: b.id }) : isNew ? api.ins('bookings', { ...row, created_by: me[0] }) : api.upd('bookings', { id: b.id }, row), r.gone ? 'Booking cancelled.' : 'Saved.') },
  async editvet(e) { const isNew = e.dataset.id == 'new', v = isNew ? {} : S.vetting.find(x => x.id == e.dataset.id);
    const r = await sheet({ title: isNew ? 'Add a vetting record' : 'Vetting: ' + v.name, fields: [{ k: 'person_id', label: 'Person', type: 'select', options: optNone(actives().map(p => [p.id, p.name]), 'Not linked yet'), value: v.person_id },
      { k: 'name', label: 'Full name, as on the vetting form', value: v.name }, { k: 'processed_on', label: 'Date the vetting came back', type: 'date', value: v.processed_on, tip: 'Vetting lasts three years from this date. For a renewal, just change the date.' },
      { k: 'note', label: 'Note (optional)', value: v.note }, ...(isNew ? [] : [{ k: 'gone', label: 'Delete this record', type: 'check' }])],
      check: o => !o.name && !o.person_id ? 'Add a name or choose a person.' : o.processed_on > today() ? 'That date is in the future.' : '' }); if (!r) return;
    const row = { person_id: r.person_id || null, name: r.name || P(r.person_id).name, processed_on: r.processed_on || null, note: r.note || null, updated_at: new Date().toISOString() };
    act(() => r.gone ? api.del('vetting', { id: v.id }) : isNew ? api.ins('vetting', row) : api.upd('vetting', { id: v.id }, row), r.gone ? 'Deleted.' : 'Saved.') }
};
document.addEventListener('click', e => { if (e.target.closest('select,input,a,textarea,.q')) return; const b = e.target.closest('[data-a]'); if (b && A[b.dataset.a]) { e.preventDefault(); A[b.dataset.a](b) } });
document.addEventListener('change', e => { const c = e.target.dataset.c;
  if (c == 'demoas') { api.as = e.target.value; ed = null; refresh() }
  if (c == 'songsvc') { songSvc = e.target.value; render() }
  if (c == 'slot' && e.target.value) act(() => api.ins('slots', { service_id: e.target.dataset.sv, role_id: e.target.dataset.role, person_id: e.target.value }));
  if (c == 'vetlink' && e.target.value) act(() => api.upd('vetting', { id: e.target.dataset.id }, { person_id: e.target.value }), 'Linked.');
  if (c == 'svf') { const v = e.target.value.trim(); if (e.target.dataset.f == 'date' && !v) return; act(() => api.upd('services', { id: ed.id }, { [e.target.dataset.f]: v || null })) } });
document.addEventListener('input', e => { if (e.target.dataset.c == 'q') { q = e.target.value; const p = e.target.selectionStart; render(); const n = document.querySelector('[data-c=q]'); if (n) { n.focus(); n.setSelectionRange(p, p) } } });
addEventListener('beforeinstallprompt', e => { e.preventDefault(); installEvt = e; if (S.people) render() });
addEventListener('online', () => { if (stale) refresh() });
if ('serviceWorker' in navigator && location.protocol == 'https:') navigator.serviceWorker.register('sw.js').catch(() => { });

(async () => { document.title = C.name; $('#ttl').textContent = C.name; if (DEMO) return refresh();
  sb = window.supabase.createClient(C.sbUrl, C.sbKey, { auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: false } });
  session = (await sb.auth.getSession()).data.session; if (session) refresh(); else render() })();
