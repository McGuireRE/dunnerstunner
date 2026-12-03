// Tests of the dwellhub edge function's request handling (fn/dwellhub_handler.ts, migration 056), with a fake database (the
// functions 056 gives the service role) and a fake DwellHub (its brief's /connect, /token, /sales and /connection). No network.
// Covers: who may call it; the connect round trip (the exact return address both times, S256, the state, a browser only ever sent to
// DwellHub); a declined approval, a wrong or reused state, a code tried once; sending in batches under one send id with DwellHub's
// answers filed; nothing waiting makes no call; a refresh only when the access token is near its end, one at a time, saved before it
// is used, and never tried again after a lost answer (the connection asks for a reconnect); 401 then one renewal; the undertaking
// (waiting, batch kept, no reconnect); busy answers; stop; the cron sweep by its secret; and that no token ever reaches the browser.
const path = require('path');
(async () => {
  const errs = [], out = {};
  const expect = (ok, msg) => { if (!ok) errs.push(msg); };
  const H = await import(path.join(__dirname, '..', '..', 'fn', 'dwellhub_handler.ts'));
  const crypto = require('crypto');
  const TIM = 'agent-test@example.com', SECRET = 'c'.repeat(64);
  const mk = (opt) => {
    opt = opt || {};
    const W = { clock: Date.parse('2026-12-05T08:00:00Z'), slept: 0, nClaim: 0,
      db: { status: 'none', note: '', access: null, refresh: null, accessEnds: 0, refreshEnds: 0, claimed: 0, claim: null, gen: 0, full: null, pending: {}, sent: {}, sends: [], saves: [], dropped: 0 },
      sales: {},            // the library: id -> rec
      dh: { calls: [], held: {}, refreshSeen: [], goodRefresh: null, goodAccess: null, n: 0, mode: '' } };
    const iso = t => new Date(t).toISOString();
    const outbox = (limit, scope) => { const del = Object.keys(W.db.sent).filter(id => W.db.sent[id].held && !W.sales[id]).map(id => ({ id, hash: null, rec: { id, deleted: true } }));
      const up = Object.keys(W.sales).filter(id => W.db.sent[id] ? W.db.sent[id].hash !== JSON.stringify(W.sales[id]) : scope !== 'known').map(id => ({ id, hash: JSON.stringify(W.sales[id]), rec: W.sales[id] }));
      return { waiting: del.length + up.length, items: del.concat(up).slice(0, limit) }; };
    const rpc = async (name, a) => { a = a || {}; const D = W.db;
      if (opt.rpcFail === name) throw new Error('database');
      if (name === 'dwellhub_pending_put') { D.pending[a.p_state] = { v: a.p_verifier, by: a.p_by }; return null; }
      if (name === 'dwellhub_pending_take') { const p = D.pending[a.p_state]; delete D.pending[a.p_state]; return p && p.by === a.p_by ? p.v : null; }
      // as 056: a refresh is saved only under its own current claim while connected or waiting; a fresh connection starts a new generation
      if (name === 'dwellhub_tokens_save') { if (!('p_claim' in a)) throw new Error('tokens_save without p_claim');
        if (!a.p_by && (!['connected', 'waiting'].includes(D.status) || !D.claim || D.claim !== a.p_claim)) { D.dropped++; return false; }
        D.saves.push({ access: a.p_access, at: W.dh.calls.length }); D.access = a.p_access; D.refresh = a.p_refresh; D.accessEnds = W.clock + a.p_access_secs * 1000; D.refreshEnds = W.clock + a.p_refresh_secs * 1000; D.claimed = 0; D.claim = null;
        if (a.p_by) D.gen++; if (a.p_by || !['connected', 'waiting'].includes(D.status)) D.status = 'connected'; return true; }
      if (name === 'dwellhub_tokens_get') return { status: D.status, access: ['connected', 'waiting'].includes(D.status) ? D.access : null, access_expires_at: iso(D.accessEnds), refresh_expires_at: iso(D.refreshEnds), full_sent_at: D.full, refreshing: !!D.claimed, gen: D.gen, now: iso(W.clock) };
      if (name === 'dwellhub_refresh_claim') { if (!['connected', 'waiting'].includes(D.status)) return { ok: false, state: 'reconnect' }; if (!D.claimed) { D.claimed = W.clock; D.claim = 'claim-' + (++W.nClaim); return { ok: true, claim: D.claim, refresh: D.refresh }; } return { ok: false, state: 'busy' }; }
      if (name === 'dwellhub_refresh_release') { if (a.p_claim && a.p_claim === D.claim) { D.claimed = 0; D.claim = null; } return null; }
      if (name === 'dwellhub_set_status') { if (a.p_gen != null && a.p_gen !== D.gen) return false;
        if (['none', 'reconnect', 'stopped'].includes(a.p_status)) { D.status = a.p_status; D.note = a.p_note; D.access = null; D.refresh = null; D.claimed = 0; D.claim = null; D.gen++; return true; }
        if (!['connected', 'waiting'].includes(D.status)) return false; D.status = a.p_status; D.note = a.p_note; return true; }
      if (name === 'dwellhub_outbox') return outbox(a.p_limit, a.p_scope);
      if (name === 'dwellhub_send_begin') { const s = { id: 'L' + (D.sends.length + 1), send_id: 'portal-2026-12-05-0000000' + (D.sends.length + 1), trigger: a.p_trigger, by: a.p_by, n: {}, error: null, full: null }; D.sends.push(s); return { id: s.id, send_id: s.send_id }; }
      if (name === 'dwellhub_mark') { const n = {}; a.p_results.forEach(r => { const it = a.p_items.find(i => String(i.id) === r.id); if (!it) return;
          if (['added', 'changed', 'unchanged'].includes(r.status) && it.hash) D.sent[r.id] = { hash: it.hash, held: it.hash, status: r.status }; else if (r.status === 'rejected') D.sent[r.id] = { hash: it.hash, held: D.sent[r.id] ? D.sent[r.id].held : null, status: 'rejected', reason: r.reason }; else if (['removed', 'not_found'].includes(r.status)) delete D.sent[r.id]; else return;
          n[r.status] = (n[r.status] || 0) + 1; }); const s = D.sends.find(x => x.id === a.p_send); Object.keys(n).forEach(k => { s.n[k] = (s.n[k] || 0) + n[k]; }); return n; }
      if (name === 'dwellhub_send_end') { const s = D.sends.find(x => x.id === a.p_id); s.error = a.p_error; s.full = a.p_full; if (a.p_full && !a.p_error && !outbox(1, 'all').waiting) D.full = D.full || iso(W.clock); return null; }
      throw new Error('unknown rpc ' + name); };
    // DwellHub, as its brief describes it
    const http = async (url, init) => { const X = W.dh, p = url.replace(H.BASE, ''), body = init.body ? JSON.parse(init.body) : null, auth = (init.headers || {}).Authorization || '';
      X.calls.push({ p, method: init.method, body, auth });
      const res = (status, j) => new Response(JSON.stringify(j), { status, headers: { 'Content-Type': 'application/json' } });
      if (!url.startsWith(H.BASE + '/')) throw new Error('a call went somewhere other than DwellHub: ' + url);
      if (X.mode === 'down') throw new Error('fetch failed');
      if (p === '/connect') { if (X.mode === 'notListed') return res(400, { error: 'host_not_listed', message: 'x' }); if (X.mode === 'evilUrl') return res(201, { authorize_url: 'https://www.dwellhub.nz.evil.example/agent/connect/x', expires_in: 600 });
        X.connect = body; return res(201, { authorize_url: 'https://www.dwellhub.nz/agent/connect/dhq_rb1', expires_in: 600 }); }
      const pair = () => { X.n++; X.goodAccess = 'dha_RB' + X.n; X.goodRefresh = 'dhr_RB' + X.n; return { token_type: 'Bearer', access_token: X.goodAccess, expires_in: 3600, refresh_token: X.goodRefresh, refresh_expires_in: 2592000, scope: 'sales' }; };
      if (p === '/token' && body.grant_type === 'authorization_code') { X.tokenBody = body;
        const good = X.connect && body.code === 'dhc_RBCODE' && body.redirect_uri === X.connect.redirect_uri && crypto.createHash('sha256').update(body.code_verifier).digest('base64url') === X.connect.code_challenge && !X.codeUsed;
        X.codeUsed = true; return good ? res(200, pair()) : res(400, { error: 'invalid_grant', message: 'x' }); }
      if (p === '/token' && body.grant_type === 'refresh_token') { X.refreshSeen.push(body.refresh_token);
        if (X.duringRefresh) { const f = X.duringRefresh; X.duringRefresh = null; await f(); }   // something happens while DwellHub is answering
        if (X.mode === 'refreshLost') { pair(); throw new Error('fetch failed'); }   // DwellHub did it; the answer never arrived
        if (X.mode === 'refreshBusy') return res(429, { error: 'rate_limited' });
        return body.refresh_token === X.goodRefresh ? res(200, pair()) : res(400, { error: 'invalid_grant' }); }
      if (auth !== 'Bearer ' + X.goodAccess || X.mode === 'always401') return res(401, { error: 'unauthorized' });
      if (p === '/sales') { if (X.mode === 'undertaking') return res(403, { error: 'undertaking_outdated', message: 'x' }); if (X.mode === 'busy') return res(429, { error: 'rate_limited' }); if (X.mode === 'tooLarge' && body.records.length > 100) return res(413, { error: 'too_large' });
        if (body.records.length > 500 || X.mode === 'alwaysTooLarge') return res(413, { error: 'too_large' });
        const results = body.records.map(r => { if (r.deleted) { const had = !!X.held[r.id]; delete X.held[r.id]; return { id: r.id, status: had ? 'removed' : 'not_found' }; }
          if (r.id === X.rejectId) return { id: r.id, status: 'rejected', reason: X.rejectWhy || 'A sale needs a suburb.' };
          const was = X.held[r.id], s = JSON.stringify(r); X.held[r.id] = s; return { id: r.id, status: !was ? 'added' : was === s ? 'unchanged' : 'changed' }; });
        return res(200, { send_id: body.send_id, results }); }
      if (p === '/connection' && init.method === 'DELETE') { X.deleted = true; return res(200, { ok: true }); }
      return res(404, {}); };
    const h = H.makeHandler({ corsFor: () => ({ 'Access-Control-Allow-Origin': 'https://portal.dunnerstunner.co.nz' }),
      agent: async auth => auth === 'Bearer tim' ? TIM : null, rpc, http,
      random: n => new Uint8Array(crypto.randomBytes(n)), sha256: async t => new Uint8Array(crypto.createHash('sha256').update(t).digest()),
      cronSecret: async () => SECRET, sleep: async ms => { W.slept += ms; W.clock += ms; if (opt.onSleep) opt.onSleep(W); } });
    const post = async (body, auth) => { const r = await h(new Request('https://x.supabase.co/functions/v1/dwellhub', { method: 'POST', headers: Object.assign({ 'Content-Type': 'application/json' }, auth ? { Authorization: auth } : {}), body: JSON.stringify(body) }));
      const text = await r.text(); let j = null; try { j = JSON.parse(text); } catch (_) { } return { status: r.status, j, text, headers: r.headers }; };
    const connect = async () => { const s = await post({ action: 'start' }, 'Bearer tim'); const state = W.dh.connect.state; return post({ action: 'finish', state, code: 'dhc_RBCODE' }, 'Bearer tim'); };
    const sale = (i, x) => { const id = '00000000-0000-4000-8000-' + String(i).padStart(12, '0'); W.sales[id] = Object.assign({ id, street_number: String(i), street: 'Rbrata Street', suburb: 'Rbvale', sale_price: 500000 + i, sale_date: '2026-12-01' }, x || {}); return id; };
    return { W, h, post, connect, sale };
  };
  const noToken = (t, r) => expect(!/dha_|dhr_|RBCODE|verifier/i.test(r.text), t + ': no token, code or verifier in the answer');

  // ── who may call it ──
  { const { W, h, post } = mk();
    let r = await post({ action: 'start' }); expect(r.status === 401, 'no sign-in: 401');
    r = await post({ action: 'start' }, 'Bearer vendor'); expect(r.status === 403, 'a signed-in vendor: 403');
    r = await post({ action: 'send', scope: 'all' }, 'Bearer vendor'); expect(r.status === 403, 'a vendor cannot send');
    r = await post({ action: 'sweep', secret: 'x'.repeat(64) }); expect(r.status === 403, 'sweep with a wrong secret: 403');
    r = await post({ action: 'sweep' }, 'Bearer tim'); expect(r.status === 403, 'sweep with Tim\'s sign-in and no secret: 403');
    r = await post({ action: 'check' }, 'Bearer tim'); expect(r.status === 400, 'an unknown action: 400');
    r = await post({ action: 'send', scope: 'everything' }, 'Bearer tim'); expect(r.status === 400, 'an unknown scope: 400');
    r = await h(new Request('https://x/f', { method: 'GET' })); expect(r.status === 405, 'GET: 405');
    r = await h(new Request('https://x/f', { method: 'POST', body: 'not json' })); expect(r.status === 400, 'not JSON: 400');
    r = await h(new Request('https://x/f', { method: 'OPTIONS' })); expect(r.status === 200 && r.headers.get('Access-Control-Allow-Origin') === 'https://portal.dunnerstunner.co.nz', 'CORS preflight');
    expect(!W.dh.calls.length && !Object.keys(W.db.pending).length, 'none of that reached DwellHub or the database'); }

  // ── the round trip ──
  { const { W, post } = mk();
    let r = await post({ action: 'start' }, 'Bearer tim'); out.start = r.j; noToken('start', r);
    const c = W.dh.connect;
    expect(r.j.ok && r.j.url === 'https://www.dwellhub.nz/agent/connect/dhq_rb1', 'start: the address to send the browser to');
    expect(c.redirect_uri === 'https://portal.dunnerstunner.co.nz/dwellhub/callback' && H.RETURN === c.redirect_uri, 'the exact return address');
    expect(c.system_name === 'dunnerstunner portal' && c.code_challenge_method === 'S256' && /^[A-Za-z0-9_-]{43}$/.test(c.code_challenge) && /^[A-Za-z0-9_-]{43}$/.test(c.state), 'S256, a 43-character challenge and state');
    const pend = W.db.pending[c.state];
    expect(pend && pend.by === TIM && /^[A-Za-z0-9_-]{43,128}$/.test(pend.v) && require('crypto').createHash('sha256').update(pend.v).digest('base64url') === c.code_challenge, 'the verifier is kept in the database, and only its hash went to DwellHub');
    expect(!JSON.stringify(W.dh.calls).includes(pend.v), 'the verifier itself was not sent at start');
    expect(r.headers.get('Cache-Control') === 'no-store', 'answers are not stored');
    // a wrong state spends nothing of Tim's; a state used by nobody stays; the wrong code spends the state
    r = await post({ action: 'finish', state: 'x'.repeat(43), code: 'dhc_RBCODE' }, 'Bearer tim'); expect(!r.j.ok && r.j.state === 'expired' && W.dh.calls.length === 1, 'an unknown state: refused, DwellHub not called');
    r = await post({ action: 'finish', state: c.state, code: 'dhc_RBCODE' }, 'Bearer tim'); noToken('finish', r);
    expect(r.j.ok && r.j.state === 'connected' && W.db.status === 'connected' && W.db.access === 'dha_RB1' && W.db.refresh === 'dhr_RB1', 'finish: connected, the pair saved');
    expect(W.dh.tokenBody.redirect_uri === c.redirect_uri && W.dh.tokenBody.code_verifier === pend.v, 'the same return address, and the verifier, at the swap');
    r = await post({ action: 'finish', state: c.state, code: 'dhc_RBCODE' }, 'Bearer tim'); expect(!r.j.ok && r.j.state === 'expired' && W.dh.calls.filter(x => x.p === '/token').length === 1, 'the same state again: refused, the code is never tried twice'); }
  { const { W, post } = mk();   // declined on DwellHub
    await post({ action: 'start' }, 'Bearer tim'); const st = W.dh.connect.state;
    let r = await post({ action: 'finish', state: st, denied: true }, 'Bearer tim'); expect(!r.j.ok && r.j.state === 'declined' && W.db.status === 'none' && !W.db.pending[st] && W.dh.calls.length === 1, 'declined: nothing changes, the state is spent, no swap');
    // the answer never arrives at the swap: the state is spent, nothing is retried
    await post({ action: 'start' }, 'Bearer tim'); W.dh.mode = 'down';
    r = await post({ action: 'finish', state: W.dh.connect.state, code: 'dhc_RBCODE' }, 'Bearer tim'); expect(!r.j.ok && W.db.status === 'none' && W.dh.calls.filter(x => x.p === '/token').length === 1, 'no answer at the swap: not connected, one try only'); }
  { const { W, post } = mk(); W.dh.mode = 'notListed';
    let r = await post({ action: 'start' }, 'Bearer tim'); expect(!r.j.ok && r.j.state === 'not_listed' && r.j.message.includes('https://portal.dunnerstunner.co.nz/dwellhub/callback'), 'not on DwellHub\'s list: the exact address to add is shown');
    W.dh.mode = 'evilUrl'; r = await post({ action: 'start' }, 'Bearer tim'); expect(!r.j.ok && !r.j.url, 'an address that is not DwellHub\'s own is never passed to the browser');
    W.dh.mode = 'down'; r = await post({ action: 'start' }, 'Bearer tim'); expect(!r.j.ok && r.j.state === 'later', 'DwellHub down at start: try again'); }

  // ── sending ──
  { const { W, post, connect, sale } = mk(); await connect();
    for (let i = 1; i <= 1203; i++) sale(i);
    let r = await post({ action: 'send', scope: 'changes' }, 'Bearer tim'); expect(r.j.ok && r.j.state === 'nothing' && !W.dh.calls.some(x => x.p === '/sales') && !W.db.sends.length, 'before the first full send, "changes" sends nothing new: no call, no log line');
    r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim'); noToken('trial', r); out.trial = r.j;
    let sc = W.dh.calls.filter(x => x.p === '/sales');
    expect(r.j.ok && r.j.sent === 5 && sc.length === 1 && sc[0].body.records.length === 5 && Object.keys(W.dh.held).length === 5 && r.j.waiting === 1198, 'a trial: one batch of five');
    expect(sc[0].auth === 'Bearer dha_RB1' && /^portal-/.test(sc[0].body.send_id) && W.db.sends[0].trigger === 'trial' && W.db.sends[0].by === TIM && W.db.sends[0].n.added === 5 && !W.db.full, 'signed, with the send id, logged as a trial, not the full send');
    // a correction to one of the five, and one of them leaves what is sent
    const ids = Object.keys(W.dh.held); W.sales[ids[0]].bedrooms = 4; delete W.sales[ids[1]];
    r = await post({ action: 'send', scope: 'changes' }, 'Bearer tim'); sc = W.dh.calls.filter(x => x.p === '/sales');
    expect(r.j.ok && r.j.sent === 2 && sc.length === 2 && sc[1].body.records.length === 2 && sc[1].body.records[0].deleted === true && Object.keys(sc[1].body.records[0]).length === 2 && sc[1].body.records[1].bedrooms === 4, 'a correction and a removal go alone: the removal first, as { id, deleted }');
    expect(Object.keys(W.dh.held).length === 4 && !W.db.sent[ids[1]] && W.db.sent[ids[0]].status === 'changed' && W.db.sends[1].trigger === 'changes', 'DwellHub changed one and removed one, and the record of what is held follows');
    // everything: batches of at most 500 under one send id
    W.dh.rejectId = Object.keys(W.sales).find(id => !W.dh.held[id]);
    r = await post({ action: 'send', scope: 'all' }, 'Bearer tim'); sc = W.dh.calls.filter(x => x.p === '/sales').slice(2); out.all = r.j;
    expect(r.j.ok && r.j.sent === 1198 && sc.length === 3 && sc.map(x => x.body.records.length).join() === '500,500,198' && new Set(sc.map(x => x.body.send_id)).size === 1, 'everything: 500, 500 and the rest, one send id');
    expect(Object.keys(W.dh.held).length === 1201 && W.db.sent[W.dh.rejectId].status === 'rejected' && W.db.sent[W.dh.rejectId].reason === 'A sale needs a suburb.' && W.db.sends[2].n.rejected === 1 && W.db.sends[2].n.added === 1197, 'a rejected sale is kept with DwellHub\'s reason; the rest go through');
    expect(!!W.db.full && W.db.sends[2].full === true && W.db.sends[2].error === '', 'the first full send is done');
    r = await post({ action: 'send', scope: 'all' }, 'Bearer tim'); expect(r.j.state === 'nothing' && W.dh.calls.filter(x => x.p === '/sales').length === 5, 'again with nothing changed: nothing sent, the rejected sale is not sent again unchanged');
    // after the full send, "changes" takes a new sale too; the fixed rejected sale goes again
    W.dh.rejectId = null; W.sales[Object.keys(W.sales).find(id => W.db.sent[id].status === 'rejected')].suburb = 'Rbhill'; sale(5000);
    r = await post({ action: 'send', scope: 'changes' }, 'Bearer tim'); expect(r.j.ok && r.j.sent === 2 && Object.keys(W.dh.held).length === 1203, 'after the full send: a new sale and the fixed one go by themselves');
    expect(W.dh.calls.filter(x => x.p === '/token').length === 1, 'no refresh while the access token has time left'); }

  // ── the access token near its end: one refresh, saved before it is used ──
  { const { W, post, connect, sale } = mk(); await connect(); sale(1);
    W.clock += 3600 * 1000 - 60 * 1000;   // a minute left
    let r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim'); noToken('send after refresh', r);
    const seq = W.dh.calls.map(x => x.p + (x.body && x.body.grant_type ? ':' + x.body.grant_type : ''));
    expect(r.j.ok && seq.slice(-2).join() === '/token:refresh_token,/sales' && W.dh.refreshSeen.join() === 'dhr_RB1', 'near its end: one refresh, then the send');
    expect(W.db.access === 'dha_RB2' && W.db.refresh === 'dhr_RB2' && !W.db.claimed && W.dh.calls[W.dh.calls.length - 1].auth === 'Bearer dha_RB2', 'the new pair is saved and used, the claim released');
    expect(W.db.saves[1].at < W.dh.calls.length, 'saved before the new access token was used'); }
  { const { W, post, connect, sale } = mk(); await connect(); sale(1);   // the refresh's answer is lost
    W.clock += 3600 * 1000; W.dh.mode = 'refreshLost';
    let r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim'); noToken('refresh lost', r);
    expect(!r.j.ok && r.j.state === 'reconnect' && W.db.status === 'reconnect' && W.db.refresh === null, 'a refresh with no answer: the connection asks for a reconnect and the token is thrown away');
    W.dh.mode = ''; r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim');
    expect(!r.j.ok && r.j.state === 'reconnect' && W.dh.refreshSeen.length === 1 && !W.dh.calls.some(x => x.p === '/sales'), 'the old refresh token is never tried again, and nothing is sent'); }
  { const { W, post, connect, sale } = mk(); await connect(); sale(1);   // DwellHub says it is busy: the token is still good
    W.clock += 3600 * 1000; W.dh.mode = 'refreshBusy';
    let r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim'); expect(!r.j.ok && r.j.state === 'later' && W.db.status === 'connected' && W.db.refresh === 'dhr_RB1' && !W.db.claimed, 'a refresh told "busy": still connected, the claim released');
    W.dh.mode = ''; r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim'); expect(r.j.ok && r.j.sent === 1, 'and it works later with the same token'); }
  { const { W, post, connect, sale } = mk({ rpcFail: null }); await connect(); sale(1);   // another call is renewing
    W.clock += 3600 * 1000; W.db.claimed = W.clock;
    let r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim'); expect(!r.j.ok && r.j.state === 'later' && !W.dh.refreshSeen.length && W.db.status === 'connected' && W.slept >= 15000, 'while another call renews: wait, never a second refresh, then "later"'); }
  { const o = { onSleep: W => { if (W.slept === 3000) { W.dh.n++; W.dh.goodAccess = 'dha_RB9'; W.dh.goodRefresh = 'dhr_RB9'; W.db.access = 'dha_RB9'; W.db.refresh = 'dhr_RB9'; W.db.accessEnds = W.clock + 3600e3; W.db.claimed = 0; } } };
    const { W, post, connect, sale } = mk(o); await connect(); sale(1);   // the other call finishes while this one waits
    W.clock += 3600 * 1000; W.db.claimed = W.clock;
    let r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim'); expect(r.j.ok && !W.dh.refreshSeen.length && W.dh.calls[W.dh.calls.length - 1].auth === 'Bearer dha_RB9', 'the other call\'s new pair is used, with no refresh of its own'); }
  { const { W, post, connect, sale } = mk(); await connect(); sale(1);   // a 401 with time left: one renewal, one more try
    W.dh.goodAccess = 'dha_ROTATED';   // DwellHub no longer takes dha_RB1
    let r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim');
    expect(r.j.ok && W.dh.calls.filter(x => x.p === '/sales').length === 2 && W.dh.refreshSeen.length === 1, '401: one refresh and one more try');
    W.dh.mode = 'always401'; sale(2); r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim');
    expect(!r.j.ok && r.j.state === 'reconnect' && W.db.status === 'reconnect' && W.dh.refreshSeen.length === 2, 'still 401 after renewing: reconnect, no loop'); }

  // ── the undertaking, busy, too large ──
  { const { W, post, connect, sale } = mk(); await connect(); for (let i = 1; i <= 8; i++) sale(i);
    W.dh.mode = 'undertaking'; let r = await post({ action: 'send', scope: 'all' }, 'Bearer tim');
    expect(!r.j.ok && r.j.state === 'waiting' && W.db.status === 'waiting' && W.db.refresh === 'dhr_RB1' && !Object.keys(W.db.sent).length && /accept the updated undertaking/.test(r.j.message) && !W.db.full, 'undertaking outdated: waiting for Tim, nothing filed, still connected, no reconnect');
    expect(W.db.sends[0].error === r.j.message, 'the log says why it stopped');
    W.dh.mode = ''; r = await post({ action: 'send', scope: 'all' }, 'Bearer tim'); expect(r.j.ok && r.j.sent === 8 && W.db.status === 'connected' && !!W.db.full, 'once he has ticked: the same batch goes, and it is connected again');
    sale(9); W.dh.mode = 'busy'; r = await post({ action: 'send', scope: 'changes' }, 'Bearer tim'); expect(!r.j.ok && r.j.state === 'later' && W.db.status === 'connected' && !W.db.sent[Object.keys(W.sales)[8]], 'DwellHub busy: later, nothing lost');
    W.dh.mode = 'down'; r = await post({ action: 'send', scope: 'changes' }, 'Bearer tim'); expect(!r.j.ok && r.j.state === 'later' && W.db.status === 'connected', 'DwellHub not answering a send: later, still connected (a send can be sent again)'); }
  { const { W, post, connect, sale } = mk(); await connect(); for (let i = 1; i <= 300; i++) sale(i);
    W.dh.mode = 'tooLarge'; const r = await post({ action: 'send', scope: 'all' }, 'Bearer tim');
    expect(r.j.ok && r.j.sent === 300 && Object.keys(W.dh.held).length === 300, 'told "too large": smaller batches, all sent'); }
  { const { W, post, connect, sale } = mk({ rpcFail: 'dwellhub_mark' }); await connect(); sale(1);
    const r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim'); noToken('database error', r);
    expect(r.status === 200 && r.j.ok === false && r.j.state === 'error' && !/database|Error/.test(r.j.message), 'a database refusal: a plain message, nothing of the error itself'); }

  // ── review finding 1: a slow run can never undo Tim's Stop, or touch a newer connection ──
  { const { W, post, connect, sale } = mk(); await connect(); sale(1); await post({ action: 'send', scope: 'all' }, 'Bearer tim');
    sale(2); W.clock += 3600 * 1000;   // the sweep will need a refresh
    // while DwellHub is answering the sweep's refresh, Tim taps Stop (it waits for the refresh, then stops anyway)
    W.dh.duringRefresh = async () => { const r = await post({ action: 'stop' }, 'Bearer tim'); out.stopMid = r.j; };
    const sw = await post({ action: 'sweep', secret: SECRET });
    expect(out.stopMid && out.stopMid.ok && W.db.status === 'stopped' && W.db.refresh === null && W.db.dropped === 1, 'Stop during a refresh: the late pair is dropped, still stopped: ' + JSON.stringify({ status: W.db.status, dropped: W.db.dropped }));
    expect(!sw.j.ok && sw.j.state === 'changed' && W.dh.calls.filter(x => x.p === '/sales').length === 1, 'and the sweep sends nothing after the Stop');
    const r = await post({ action: 'sweep', secret: SECRET }); expect(r.j.state === 'nothing' && W.db.status === 'stopped', 'the next sweep finds it stopped'); }
  { const { W, post, connect, sale } = mk(); await connect(); sale(1); await post({ action: 'send', scope: 'all' }, 'Bearer tim');
    sale(2); W.clock += 3600 * 1000;
    // while the sweep's refresh is out, Tim connects again: the old run's answer must not overwrite or wipe the new connection
    W.dh.mode = 'refreshLost';
    W.dh.duringRefresh = async () => { W.dh.mode = ''; W.dh.codeUsed = false; await post({ action: 'start' }, 'Bearer tim'); await post({ action: 'finish', state: W.dh.connect.state, code: 'dhc_RBCODE' }, 'Bearer tim'); W.dh.mode = 'refreshLost'; };
    await post({ action: 'sweep', secret: SECRET });
    expect(W.db.status === 'connected', 'a lost refresh from the old run leaves the new connection connected: ' + W.db.status);
    expect(W.db.refresh !== null && W.db.gen === 2, 'the new connection\'s tokens are kept (generation 2): ' + JSON.stringify({ gen: W.db.gen, has: !!W.db.refresh })); }
  // ── review finding 3: a change DwellHub refuses leaves the sale held, so a later removal still goes ──
  { const { W, post, connect, sale } = mk(); await connect(); const id = sale(1); await post({ action: 'send', scope: 'all' }, 'Bearer tim');
    W.sales[id].sale_price = 999999; W.dh.rejectId = id; W.dh.rejectWhy = 'Another sale you sent has this address, date, and price.';
    await post({ action: 'send', scope: 'changes' }, 'Bearer tim');
    expect(W.db.sent[id].status === 'rejected' && !!W.db.sent[id].held && !!W.dh.held[id], 'a refused change: still held on DwellHub, and the portal knows it');
    delete W.sales[id]; W.dh.rejectId = null;
    const r = await post({ action: 'send', scope: 'changes' }, 'Bearer tim');
    expect(r.j.ok && !W.dh.held[id] && !W.db.sent[id], 'then removed from the library: the removal is sent, and DwellHub lets it go'); }
  // ── minor: told "too large" for a trial says so, never "Sent 0" quietly ──
  { const { W, post, connect, sale } = mk(); await connect(); sale(1); W.dh.mode = 'alwaysTooLarge';
    const r = await post({ action: 'send', scope: 'trial' }, 'Bearer tim'); expect(!r.j.ok && /too large/.test(r.j.message), 'a trial told "too large": an error, not a quiet nothing'); }

  // ── stop, and the sweep ──
  { const { W, post, connect, sale } = mk(); await connect(); sale(1); await post({ action: 'send', scope: 'all' }, 'Bearer tim');
    // the sweep: only by its secret; sends what changed
    sale(2); let r = await post({ action: 'sweep', secret: SECRET }); expect(r.j.ok && r.j.sent === 1 && W.db.sends[1].trigger === 'sweep' && W.db.sends[1].by === '', 'the sweep sends what changed');
    r = await post({ action: 'sweep', secret: SECRET }); expect(r.j.ok && r.j.state === 'nothing', 'the sweep with nothing changed: nothing');
    // fewer than 10 days left on the refresh token: renewed, so an idle connection never lapses
    W.clock += 21 * 864e5; W.db.accessEnds = W.clock + 3600e3; const before = W.dh.refreshSeen.length;
    r = await post({ action: 'sweep', secret: SECRET }); expect(W.dh.refreshSeen.length === before + 1 && W.db.refreshEnds > W.clock + 29 * 864e5, 'the sweep renews a connection with fewer than 10 days left');
    r = await post({ action: 'stop' }, 'Bearer tim'); expect(r.j.ok && r.j.told && W.dh.deleted && W.db.status === 'stopped' && W.db.refresh === null, 'stop: DwellHub told, tokens thrown away');
    sale(3); r = await post({ action: 'sweep', secret: SECRET }); expect(r.j.state === 'nothing' && !W.db.sent[Object.keys(W.sales)[2]], 'after a stop the sweep sends nothing');
    r = await post({ action: 'send', scope: 'all' }, 'Bearer tim'); expect(!r.j.ok && r.j.state === 'reconnect', 'and a send asks for a reconnect'); }
  { const { W, post, connect, sale } = mk(); await connect(); sale(1);   // before the first full send the sweep does nothing
    const r = await post({ action: 'sweep', secret: SECRET }); expect(r.j.state === 'nothing' && !W.dh.calls.some(x => x.p === '/sales'), 'the sweep sends nothing before Tim\'s first full send'); }
  { const { W, post, connect } = mk(); await connect(); W.dh.mode = 'down';   // stopping when DwellHub can't be told
    const r = await post({ action: 'stop' }, 'Bearer tim'); expect(r.j.ok && r.j.told === false && W.db.status === 'stopped' && /also stop it on DwellHub/.test(W.db.note), 'stop with DwellHub not answering: stopped here, and Tim is told to stop it there too'); }

  console.log(JSON.stringify({ out, errs }, null, 2).replace('"errs": []', '"errs": []'));
})().catch(e => { console.log(JSON.stringify({ errs: ['crashed: ' + (e && e.stack || e)] }, null, 2)); });
